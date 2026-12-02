import 'dart:math';

import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import 'package:vendor_cisco/vendor_cisco.dart';

import '../support/cisco_lab.dart';

void main() {
  group('CLI Fuzzer SQA (deterministic seed 2026)', () {
    CiscoLab buildTestLab() {
      final lab = CiscoLab(seed: 2026)
        ..add('cisco_1941', 'r0')
        ..add('cisco_2960', 'sw0')
        ..add('cisco_3560', 'l3sw')
        ..add('generic_pc', 'pc0')
        ..add('generic_server', 'srv0')
        ..link('r0:GigabitEthernet0/0', 'sw0:FastEthernet0/1')
        ..link('sw0:GigabitEthernet0/1', 'l3sw:GigabitEthernet0/1')
        ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/2')
        ..link('srv0:FastEthernet0', 'l3sw:FastEthernet0/1');
      lab.setHostIp('pc0', '192.168.1.10/24', gateway: '192.168.1.1');
      lab.setHostIp('srv0', '192.168.1.20/24', gateway: '192.168.1.1');
      return lab;
    }

    /// Ensures any running async CliJob is either completed or aborted so
    /// subsequent fuzzed commands are actually dispatched instead of ignored.
    void settleOrAbortJob(
      TerminalSession session,
      SimulationEngine engine,
      Random rng,
    ) {
      if (!session.isJobRunning) return;
      if (rng.nextBool()) {
        engine.runUntil(() => !session.isJobRunning, maxMs: 3000);
      }
      if (session.isJobRunning) {
        if (rng.nextBool()) {
          session.ctrlC();
        } else {
          session.ctrlZ();
        }
      }
    }

    /// Forces recovery to Privileged EXEC so mode transitions remain testable
    /// even if a fuzzed command ran `disable`, `exit`, or `reload`.
    void ensurePrivExec(
      TerminalSession session,
      CiscoIosDialect dialect,
      DeviceNode device,
    ) {
      if (session.isJobRunning) {
        session.ctrlC();
      }
      device.config.enableSecret = null;
      device.config.enablePassword = null;
      device.config.lines['con 0']?.login = false;
      if (dialect.isAwaitingPassword) {
        session.ctrlC();
      }
      if (dialect.mode == IosMode.userExec) {
        session.executeLine('enable');
      }
      if (dialect.mode != IosMode.privExec) {
        session.ctrlZ();
      }
    }

    test('500+ adversarial IOS commands across all modes never crash and always recover to Priv EXEC', () {
      final rng = Random(2026);
      final lab = buildTestLab();
      final r0 = lab.dev('r0');
      final sw0 = lab.dev('sw0');
      final rCli = lab.cli('r0');
      final swCli = lab.cli('sw0');
      final rDialect = rCli.session.dialect as CiscoIosDialect;
      final swDialect = swCli.session.dialect as CiscoIosDialect;

      final fixedAdversarial = <String>[
        // Empty / whitespace / tab floods
        '',
        '   ',
        '\t\t\t\t',
        ' \t \r \t ',
        // 4,096-char garbage lines
        'a' * 4096,
        'show ${'x' * 4091}',
        'ip address ${'9.' * 2040}',
        '${' \t' * 2048}',
        // Unicode & punctuation storms
        'café 🚀 日本語 тест αβγ',
        '!@#\$%^&*()_+-=[]{};:\'",./<>?\\`~',
        '\u0000\u0007\u001b[31mshow\u001b[0m',
        'show — ip – interface “brief”',
        'banner motd ^C',
        'banner motd ^',
        'banner motd 🔥🔥',
        'banner motd ""',
        // Partial / ambiguous abbreviations
        'sh',
        'c',
        'no',
        'ip',
        'ac',
        'sw',
        's',
        'co',
        'ro',
        'do',
        'do ',
        'do sh',
        'do no',
        'no ip',
        'no sw',
        'no ac',
        // Invalid IPs, masks, wildcards, VLANs, ports, metrics
        'ip address 999.999.999.999 255.255.255.0',
        'ip address 10.0.0.1 255.0.255.0',
        'ip address 10.0.0.0 255.255.255.0',
        'ip address 10.0.0.255 255.255.255.0',
        'ip address 010.000.000.001 255.255.255.0',
        'ip address dhcp extra',
        'ip helper-address 256.1.1.1',
        'vlan 99999',
        'vlan -1',
        'vlan 0',
        'vlan abc',
        'switchport access vlan 99999',
        'switchport access vlan -1',
        'switchport trunk native vlan 4095',
        'switchport trunk allowed vlan 0-5000',
        'switchport trunk allowed vlan 50-10',
        'switchport trunk allowed vlan ,,,',
        'switchport trunk allowed vlan a-b-c',
        'switchport port-security maximum 0',
        'switchport port-security maximum 99999',
        'switchport port-security mac-address zzzz.zzzz.zzzz',
        'switchport port-security mac-address sticky 12:34',
        'switchport port-security violation invalidmode',
        'permit tcp any any eq 99999',
        'permit tcp any any eq 0',
        'permit tcp any any eq -1',
        'permit tcp any any eq notaport',
        'deny ip 999.1.1.1 0.0.0.0 any',
        'permit 10.0.0.1 999.0.0.0',
        'no 0',
        'no -10',
        'no 9999999999999999999999999',
        'access-list 999 permit any',
        'access-list 0 permit any',
        'ip access-list standard 100',
        'ip access-list extended 1',
        'ip route 10.0.0.1 255.255.255.0 10.0.0.2',
        'ip route 10.0.0.0 255.255.255.0 missing0/0 999',
        'ip route 10.0.0.0 255.255.255.0 10.0.0.1 -5',
        'ip nat inside source static 999.1.1.1 203.0.113.1',
        'ip nat inside source list 1 interface g9/9 overload',
        'ip nat inside source list 1 interface g 9/9 overload',
        'router ospf 0',
        'router ospf 70000',
        'network 10.0.0.0 0.0.0.255 area -1',
        'network 10.0.0.0 0.0.0.255 area 999999999999999',
        'network 999.0.0.0',
        'passive-interface g9/9',
        'interface g9/9',
        'interface g0/0.0',
        'interface g0/0.99999999999999999999',
        'interface con0',
        'interface range con0',
        'interface range fa0/1 - 999',
        'interface range fa0/10 - 2',
        'interface range ,,,---',
        'clock rate 999999999',
        'clock rate -1',
        'crypto key generate rsa modulus 128',
        'crypto key generate rsa modulus 8192',
        'ip ssh version 3',
        'spanning-tree vlan 1 priority 1000',
        'spanning-tree vlan 5000 priority 4096',
        // Malformed pipe specs
        'show run |',
        'show run |   ',
        'show run | include',
        'show run | include [unclosed',
        'show run | exclude (unclosed',
        'show run | section *bad',
        'show run | begin \\',
        'show run | unknown foo',
        'show ver | | |',
        '| include foo',
        'ping 1.1.1.1 | include x',
        'do show run |',
        'do show run | include [unclosed',
        'do show run | unknown',
      ];

      final randomTokens = <String>[
        '',
        ' ',
        '\t',
        'show',
        'sh',
        'c',
        'no',
        'ip',
        'ac',
        'sw',
        'interface',
        'range',
        'vlan',
        'router',
        'rip',
        'ospf',
        'line',
        'vty',
        'con',
        'permit',
        'deny',
        'any',
        'host',
        'tcp',
        'udp',
        'icmp',
        'eq',
        '99999',
        '999.999.999.999',
        '10.0.0.1',
        '255.255.255.0',
        '255.0.255.0',
        '0.0.0.255',
        '-1',
        '0',
        '1',
        '4095',
        '|',
        'include',
        '[unclosed',
        'unknown',
        'g0/0',
        'fa0/1',
        'do',
        'end',
        'exit',
        'ping',
        '127.0.0.1',
        '!',
        '🚀',
        'x' * 200,
      ];

      String makeRandomCmd() {
        final kind = rng.nextInt(10);
        if (kind == 0) {
          return fixedAdversarial[rng.nextInt(fixedAdversarial.length)];
        }
        if (kind == 1) {
          // Garbage 4,096-char line
          final ch = randomTokens[rng.nextInt(randomTokens.length)];
          final base = ch.isEmpty ? '?' : ch;
          return (base * ((4096 ~/ base.length) + 1)).substring(0, 4096);
        }
        final len = 1 + rng.nextInt(6);
        final sep = rng.nextInt(4) == 0 ? '\t' : ' ';
        return [
          for (var i = 0; i < len; i++)
            randomTokens[rng.nextInt(randomTokens.length)],
        ].join(sep);
      }

      // Per-mode targeted fuzzing + ctrlZ / end recovery verification.
      final routerModeEnters = <({String label, List<String> setup, IosMode expectedMode})>[
        (label: 'userExec', setup: ['disable'], expectedMode: IosMode.userExec),
        (label: 'privExec', setup: ['enable'], expectedMode: IosMode.privExec),
        (label: 'globalConfig', setup: ['enable', 'conf t'], expectedMode: IosMode.globalConfig),
        (label: 'interfaceConfig', setup: ['enable', 'conf t', 'int g0/0'], expectedMode: IosMode.interfaceConfig),
        (label: 'subInterfaceConfig', setup: ['enable', 'conf t', 'int g0/0.10'], expectedMode: IosMode.interfaceConfig),
        (label: 'lineConfig', setup: ['enable', 'conf t', 'line vty 0 4'], expectedMode: IosMode.lineConfig),
        (label: 'dhcpPoolConfig', setup: ['enable', 'conf t', 'ip dhcp pool P1'], expectedMode: IosMode.dhcpPoolConfig),
        (label: 'routerRipConfig', setup: ['enable', 'conf t', 'router rip'], expectedMode: IosMode.routerRipConfig),
        (label: 'routerOspfConfig', setup: ['enable', 'conf t', 'router ospf 1'], expectedMode: IosMode.routerOspfConfig),
        (label: 'stdNacl', setup: ['enable', 'conf t', 'ip access-list standard STD_FUZZ'], expectedMode: IosMode.stdNacl),
        (label: 'extNacl', setup: ['enable', 'conf t', 'ip access-list extended EXT_FUZZ'], expectedMode: IosMode.extNacl),
      ];

      final switchModeEnters = <({String label, List<String> setup, IosMode expectedMode})>[
        (label: 'vlanConfig', setup: ['enable', 'conf t', 'vlan 10'], expectedMode: IosMode.vlanConfig),
        (label: 'interfaceRangeConfig', setup: ['enable', 'conf t', 'int range fa0/1 - 4'], expectedMode: IosMode.interfaceRangeConfig),
      ];

      var totalCommands = 0;
      var totalHelpOrTab = 0;

      void fuzzModeSet(
        CiscoCliRunner cli,
        CiscoIosDialect dialect,
        DeviceNode dev,
        List<({String label, List<String> setup, IosMode expectedMode})> specs,
      ) {
        for (final spec in specs) {
          ensurePrivExec(cli.session, dialect, dev);
          for (final s in spec.setup) {
            cli.session.executeLine(s);
          }
          expect(dialect.mode, spec.expectedMode, reason: 'Failed to enter ${spec.label}');

          for (var i = 0; i < 20; i++) {
            final cmd = i < 10
                ? fixedAdversarial[(i * 11 + spec.label.hashCode).abs() % fixedAdversarial.length]
                : makeRandomCmd();
            // Avoid accidentally exiting/locking out during per-mode isolation.
            final lower = cmd.trim().toLowerCase();
            if (lower == 'exit' ||
                lower == 'logout' ||
                lower == 'disable' ||
                lower == 'reload' ||
                lower == 'end' ||
                lower.startsWith('do rel') ||
                lower.startsWith('do ex') ||
                lower.startsWith('do log')) {
              continue;
            }
            expect(() {
              cli.session.tabComplete(cmd);
              cli.session.contextHelp(cmd);
              totalHelpOrTab += 2;
              cli.session.executeLine(cmd);
              totalCommands++;
            }, returnsNormally, reason: '${spec.label} crashed on "$cmd"');
            settleOrAbortJob(cli.session, lab.engine, rng);
          }

          if (spec.expectedMode != IosMode.userExec &&
              spec.expectedMode != IosMode.privExec) {
            // Ensure ctrlZ() returns cleanly to Priv EXEC and show version succeeds.
            ensurePrivExec(cli.session, dialect, dev);
            for (final s in spec.setup) {
              cli.session.executeLine(s);
            }
            cli.session.ctrlZ();
            expect(dialect.mode, IosMode.privExec, reason: '${spec.label} ctrlZ');
            expect(cli.prompt, endsWith('#'));
            expect(cli.prompt, isNot(contains('(config')));
            expect(cli.session.executeLine('show version'), contains('Simulated IOS Engine'));

            // Ensure `end` also returns cleanly to Priv EXEC.
            for (final s in spec.setup.skip(1)) {
              cli.session.executeLine(s);
            }
            cli.session.executeLine('end');
            expect(dialect.mode, IosMode.privExec, reason: '${spec.label} end');
            expect(cli.prompt, endsWith('#'));
            expect(cli.prompt, isNot(contains('(config')));
            expect(cli.session.executeLine('show version'), contains('Simulated IOS Engine'));
          }
        }
      }

      fuzzModeSet(rCli, rDialect, r0, routerModeEnters);
      fuzzModeSet(swCli, swDialect, sw0, switchModeEnters);

      // Now run a 500+ randomized adversarial storm across router + switch modes
      // with random tabComplete, contextHelp, ctrlC, ctrlZ interleavings.
      final modeEntries = <List<String>>[
        ['conf t'],
        ['conf t', 'int g0/0'],
        ['conf t', 'line con 0'],
        ['conf t', 'ip dhcp pool FUZZPOOL'],
        ['conf t', 'router rip'],
        ['conf t', 'router ospf 1'],
        ['conf t', 'ip access-list standard S1'],
        ['conf t', 'ip access-list extended E1'],
      ];

      for (var i = 0; i < 450; i++) {
        final useSwitch = i % 4 == 0;
        final cli = useSwitch ? swCli : rCli;
        final dialect = useSwitch ? swDialect : rDialect;
        final dev = useSwitch ? sw0 : r0;

        if (i % 25 == 0) {
          ensurePrivExec(cli.session, dialect, dev);
          if (useSwitch) {
            final cmds = i % 8 == 0
                ? ['conf t', 'vlan 20']
                : ['conf t', 'int range fa0/1 - 4'];
            for (final c in cmds) {
              cli.session.executeLine(c);
            }
          } else {
            for (final c in modeEntries[(i ~/ 25) % modeEntries.length]) {
              cli.session.executeLine(c);
            }
          }
        }

        final cmd = i < fixedAdversarial.length
            ? fixedAdversarial[i]
            : makeRandomCmd();

        expect(() {
          if (rng.nextInt(3) == 0) {
            cli.session.tabComplete(cmd);
            totalHelpOrTab++;
          }
          if (rng.nextInt(3) == 0) {
            cli.session.contextHelp(cmd);
            totalHelpOrTab++;
          }
          cli.session.executeLine(cmd);
          totalCommands++;
          if (rng.nextInt(15) == 0) {
            cli.session.historyUp();
            cli.session.historyDown();
          }
          if (rng.nextInt(20) == 0) {
            cli.session.ctrlC();
          } else if (rng.nextInt(20) == 0) {
            cli.session.ctrlZ();
          }
        }, returnsNormally, reason: 'Fuzz iteration $i crashed on "$cmd"');

        settleOrAbortJob(cli.session, lab.engine, rng);
      }

      expect(totalCommands, greaterThanOrEqualTo(500));
      expect(totalHelpOrTab, greaterThanOrEqualTo(200));

      // Final ctrlZ() + end recovery verification on both devices.
      ensurePrivExec(rCli.session, rDialect, r0);
      rCli.session.executeLine('conf t');
      rCli.session.executeLine('int g0/0');
      rCli.session.ctrlZ();
      expect(rCli.prompt, endsWith('#'));
      expect(rDialect.mode, IosMode.privExec);
      expect(rCli.session.executeLine('show version'), contains('Simulated IOS Engine'));

      rCli.session.executeLine('conf t');
      rCli.session.executeLine('ip access-list extended FINAL_CHK');
      rCli.session.executeLine('end');
      expect(rCli.prompt, endsWith('#'));
      expect(rDialect.mode, IosMode.privExec);
      expect(rCli.session.executeLine('show version'), contains('Simulated IOS Engine'));

      ensurePrivExec(swCli.session, swDialect, sw0);
      swCli.session.executeLine('conf t');
      swCli.session.executeLine('vlan 30');
      swCli.session.ctrlZ();
      expect(swCli.prompt, endsWith('#'));
      expect(swDialect.mode, IosMode.privExec);
      expect(swCli.session.executeLine('show version'), contains('Simulated IOS Engine'));

      // Post-fuzz diagnostic show sweep ensures no fuzzed config mutation broke rendering.
      const showSweep = [
        'show running-config',
        'show startup-config',
        'show ip interface brief',
        'show ip route',
        'show interfaces',
        'show interfaces status',
        'show interfaces switchport',
        'show interfaces trunk',
        'show vlan brief',
        'show spanning-tree',
        'show access-lists',
        'show ip dhcp pool',
        'show ip dhcp binding',
        'show ip ospf interface',
        'show ip ospf database',
        'show ip ospf neighbor',
        'show ip protocols',
        'show port-security',
        'show ip nat translations',
        'show ip nat statistics',
        'show ip ssh',
        'show arp',
        'show mac address-table',
        'show cdp neighbors',
        'show cdp neighbors detail',
      ];
      for (final cmd in showSweep) {
        expect(() => rCli.session.executeLine(cmd), returnsNormally, reason: 'r0 $cmd');
        expect(() => swCli.session.executeLine(cmd), returnsNormally, reason: 'sw0 $cmd');
      }
    });

    test('pasteLines handles multi-line adversarial config with blanks, comments, and errors', () {
      final lab = buildTestLab();
      final cli = lab.cli('r0');
      final dialect = cli.session.dialect as CiscoIosDialect;
      cli.run(['enable', 'conf t']);

      final multiline = [
        '',
        '   ',
        '!',
        '! Cisco IOS Paste Fuzz Block',
        '\t! indented comment',
        'hostname R-PASTE',
        'invalid bogus command',
        'ip address 999.999.999.999 255.255.255.0',
        'interface g0/0',
        ' description ${'D' * 500}',
        ' ip address 10.1.1.1 255.255.255.0',
        ' no shutdown',
        'ip access-list extended PASTE_ACL',
        ' permit tcp any any eq 99999',
        ' permit tcp any any eq www',
        ' deny ip any any',
        'do show run | include [unclosed',
        'do show run |',
        '!',
        'end',
        '',
      ].join('\r\n');

      expect(() => cli.session.pasteLines(multiline), returnsNormally);
      expect(dialect.mode, IosMode.privExec);
      expect(cli.prompt, 'R-PASTE#');
      expect(cli.session.executeLine('show version'), contains('Hostname: R-PASTE'));
    });

    test('auth prompt paths (console, enable, vty) survive adversarial password/control fuzzing', () {
      final lab = buildTestLab();
      final r0 = lab.dev('r0');
      r0.config.enableSecret = 's3cr3t';
      r0.config.lines['con 0'] = LineConfig(password: 'conpw', login: true);
      r0.config.localUsers['admin'] = 'admpw';
      r0.config.vtyLoginLocal = true;

      final consoleDialect = CiscoIosDialect(
        device: r0,
        topology: lab.topology,
        engine: lab.engine,
      );
      final consoleSession = TerminalSession(
        dialect: consoleDialect,
        includeBootBanner: true,
      );
      addTearDown(consoleSession.dispose);

      final authFuzz = <String>[
        '',
        '   ',
        '\t',
        'wrong',
        'x' * 4096,
        '🚀🔑',
        'conpw',
        'enable',
        '',
        'bad1',
        'bad2',
        'bad3',
        'enable',
        's3cr3t',
      ];
      for (final line in authFuzz) {
        expect(() {
          consoleSession.tabComplete(line);
          consoleSession.contextHelp(line);
          consoleSession.executeLine(line);
        }, returnsNormally);
      }
      expect(consoleDialect.mode, IosMode.privExec);
      expect(consoleSession.prompt, endsWith('#'));
      expect(consoleSession.executeLine('show version'), contains('Simulated IOS Engine'));

      // Also exercise ctrlC / ctrlZ aborting an active password prompt.
      consoleSession.executeLine('logout');
      expect(consoleDialect.isAwaitingPassword, isTrue);
      consoleSession.ctrlC();
      expect(consoleDialect.isAwaitingPassword, isFalse);

      // Exercise VTY username/password auth fuzzing.
      final vtyDialect = CiscoIosDialect(
        device: r0,
        topology: lab.topology,
        engine: lab.engine,
        isTelnetSession: true,
        requireVtyUsername: true,
      );
      final vtySession = TerminalSession(
        dialect: vtyDialect,
        includeBootBanner: false,
      );
      addTearDown(vtySession.dispose);
      for (final line in ['', 'nobody', 'x' * 1024, 'bad', 'bad']) {
        expect(() => vtySession.executeLine(line), returnsNormally);
      }
      expect(vtyDialect.sessionClosed, isTrue);
    });

    test('HostCliSession survives 120+ malformed ping, tracert, ipconfig, arp, nslookup, telnet, ssh inputs', () {
      final rng = Random(2026);
      final lab = buildTestLab();
      final hostRunner = lab.host('pc0');
      final session = hostRunner.session;
      addTearDown(session.dispose);

      final fixedHostInputs = <String>[
        '',
        '   ',
        '\t\t',
        'help',
        '?',
        'cls',
        'clear',
        'x' * 4096,
        'ping',
        'ping ',
        'ping -n',
        'ping -n abc',
        'ping -n -5 192.168.1.1',
        'ping -n 999999 999.999.999.999',
        'ping 999.999.999.999',
        'ping unknown.host.local',
        'ping 🚀.invalid',
        'tracert',
        'tracert 999.999.999.999',
        'tracert nonexistent.example',
        'tracert ${'a' * 2048}',
        'ipconfig',
        'ipconfig /all',
        'ipconfig /bogus',
        'ipconfig /release',
        'ipconfig /renew',
        'arp',
        'arp -z',
        'arp -a',
        'arp -d',
        'nslookup',
        'nslookup 999.999.999.999',
        'nslookup ..invalid..',
        'nslookup ${'h' * 1024}',
        'telnet',
        'telnet 999.999.999.999',
        'telnet not-an-ip',
        'telnet 192.168.1.99',
        'ssh',
        'ssh -l',
        'ssh -l admin',
        'ssh -l admin 999.999.999.999',
        'ssh @192.168.1.1',
        'ssh user@',
        'ssh @',
        'ssh user@999.999.999.999',
        'ssh -l admin bad.hostname',
        '!@#\$%^&*()',
        'unknowncmd arg1 arg2',
      ];

      final hostCmds = [
        'ping',
        'tracert',
        'ipconfig',
        'arp',
        'nslookup',
        'telnet',
        'ssh',
        'help',
        'unknown',
        '',
        '🚀',
      ];
      final hostArgs = [
        '',
        '-n',
        '-l',
        '-a',
        '-d',
        '/all',
        '/renew',
        '/release',
        '/bad',
        '999.999.999.999',
        '192.168.1.1',
        'user@',
        '@host',
        '-999',
        '999999',
        'x' * 512,
        'café',
      ];

      var executed = 0;
      for (var i = 0; i < 140; i++) {
        final cmd = i < fixedHostInputs.length
            ? fixedHostInputs[i]
            : '${hostCmds[rng.nextInt(hostCmds.length)]} '
                '${hostArgs[rng.nextInt(hostArgs.length)]} '
                '${hostArgs[rng.nextInt(hostArgs.length)]}';

        expect(() {
          if (rng.nextInt(3) == 0) {
            session.tabComplete(cmd);
          }
          if (rng.nextInt(4) == 0) {
            session.contextHelp(cmd);
          }
          session.executeLine(cmd);
          executed++;
          if (session.isJobRunning) {
            if (rng.nextBool()) {
              lab.engine.runUntil(() => !session.isJobRunning, maxMs: 4000);
            }
            if (session.isJobRunning) {
              if (rng.nextBool()) {
                session.ctrlC();
              } else {
                session.ctrlZ();
              }
            }
          }
        }, returnsNormally, reason: 'HostCliSession crashed at $i on "$cmd"');
      }

      // Exercise pasteLines on HostCliSession.
      expect(
        () => session.pasteLines('\n\nipconfig\narp -a\nbadcmd\nhelp\n'),
        returnsNormally,
      );

      expect(executed, greaterThanOrEqualTo(120));
      final out = session.executeLine('ipconfig');
      expect(out, contains('FastEthernet0'));
    });
  });
}
