import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

import '../support/cisco_lab.dart';

void main() {
  test('port_security_sticky_and_shutdown_violation_err_disables_port', () {
    final lab = CiscoLab()
      ..add('generic_pc', 'pc1')
      ..add('generic_pc', 'pc2')
      ..add('generic_pc', 'pc3')
      ..add('generic_hub', 'hub0')
      ..add('cisco_2960', 'sw0')
      ..link('pc1:FastEthernet0', 'hub0:FastEthernet0')
      ..link('pc2:FastEthernet0', 'hub0:FastEthernet1')
      ..link('hub0:FastEthernet2', 'sw0:FastEthernet0/1')
      ..link('pc3:FastEthernet0', 'sw0:FastEthernet0/2');

    lab.setHostIp('pc1', '192.168.1.11/24');
    lab.setHostIp('pc2', '192.168.1.12/24');
    lab.setHostIp('pc3', '192.168.1.13/24');

    final swCli = lab.cli('sw0');
    swCli.run([
      'en',
      'conf t',
      'int fa0/1',
      'switchport mode access',
      'switchport port-security',
      'switchport port-security maximum 1',
      'switchport port-security mac-address sticky',
      'switchport port-security violation shutdown',
      'spanning-tree portfast',
      'exit',
      'int fa0/2',
      'switchport mode access',
      'spanning-tree portfast',
      'end',
    ]);

    lab.engine.fastForward(5000);

    // 1. Authorized PC1 learns its sticky MAC on Fa0/1.
    final pc1Ping = lab.engine.startPing('pc1', Ipv4Address.parse('192.168.1.13'), count: 2);
    lab.engine.runUntil(() => pc1Ping.isDone);
    expect(pc1Ping.result.received, 2);

    final pc1Mac = lab.dev('pc1').macFor('FastEthernet0').toCiscoString();
    expect(
      swCli.run(['show running-config']).single,
      contains('switchport port-security mac-address sticky $pc1Mac'),
    );

    // 2. Unauthorized PC2 on the same switch port triggers violation shutdown -> err-disabled.
    final pc2Ping = lab.engine.startPing('pc2', Ipv4Address.parse('192.168.1.13'), count: 2);
    lab.engine.runUntil(() => pc2Ping.isDone);
    expect(pc2Ping.result.received, 0);

    expect(lab.topology.linkLight(const PortRef('sw0', 'FastEthernet0/1')), LinkLight.down);
    final statusBefore = swCli.run(['show interfaces status']).single;
    expect(statusBefore, contains('Fa0/1'));
    expect(statusBefore, contains('err-disabled'));

    final psecSummary = swCli.run(['show port-security']).single;
    expect(psecSummary, contains('Fa0/1'));
    expect(psecSummary, contains('Shutdown'));

    final psecDetail = swCli.run(['show port-security interface fa0/1']).single;
    expect(psecDetail, contains('Secure-shutdown'));
    expect(psecDetail, contains('Security Violation Count   : 1'));

    // `no shutdown` alone does not clear err-disabled; `shutdown` + `no shutdown` recovers.
    swCli.run(['conf t', 'int fa0/1', 'no shutdown', 'end']);
    expect(lab.topology.linkLight(const PortRef('sw0', 'FastEthernet0/1')), LinkLight.down);

    swCli.run(['conf t', 'int fa0/1', 'shutdown', 'no shutdown', 'end']);
    lab.engine.fastForward(3000);

    expect(lab.topology.linkLight(const PortRef('sw0', 'FastEthernet0/1')), LinkLight.up);
    final statusAfter = swCli.run(['show interfaces status']).single;
    expect(statusAfter, isNot(contains('err-disabled')));
    expect(statusAfter, contains('connected'));

    // PC1 (still sticky-authorized) can ping PC3 again after recovery.
    final pc1RecoverPing = lab.engine.startPing('pc1', Ipv4Address.parse('192.168.1.13'), count: 2);
    lab.engine.runUntil(() => pc1RecoverPing.isDone);
    expect(pc1RecoverPing.result.received, 2);
  });

  test('dhcp_relay_ip_helper_address_leases_ip_across_routed_subnet', () {
    final lab = CiscoLab()
      ..add('generic_pc', 'pc0')
      ..add('cisco_2960', 'sw0')
      ..add('cisco_1941', 'r0')
      ..add('generic_server', 'srv0')
      ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
      ..link('sw0:GigabitEthernet0/1', 'r0:GigabitEthernet0/0')
      ..link('r0:GigabitEthernet0/1', 'srv0:FastEthernet0');

    lab.setHostIp('srv0', '192.168.20.5/24', gateway: '192.168.20.1');
    lab.dev('srv0').config.services!.dhcpEnabled = true;
    lab.dev('srv0').config.dhcpExcluded.add((
      Ipv4Address.parse('192.168.10.1'),
      Ipv4Address.parse('192.168.10.10'),
    ));
    lab.dev('srv0').config.dhcpPools.add(
      DhcpPoolConfig(
        name: 'LAN_A',
        network: Ipv4Address.parse('192.168.10.0'),
        mask: SubnetMask.fromPrefixLength(24),
        defaultRouter: Ipv4Address.parse('192.168.10.1'),
        dnsServer: Ipv4Address.parse('192.168.20.5'),
      ),
    );

    lab.cli('r0').run([
      'en',
      'conf t',
      'int g0/0',
      'ip add 192.168.10.1 255.255.255.0',
      'ip helper-address 192.168.20.5',
      'no shut',
      'int g0/1',
      'ip add 192.168.20.1 255.255.255.0',
      'no shut',
      'end',
    ]);

    lab.engine.fastForward(35000);

    final renewOut = lab.host('pc0').runJob('ipconfig /renew').join('\n');
    expect(renewOut, contains('192.168.10.11'));
    expect(
      lab.dev('pc0').config.interfaces['FastEthernet0']!.ip.toString(),
      '192.168.10.11',
    );
    expect(lab.dev('pc0').config.host!.gateway.toString(), '192.168.10.1');

    final ping = lab.engine.startPing('pc0', Ipv4Address.parse('192.168.20.5'), count: 3);
    lab.engine.runUntil(() => ping.isDone);
    expect(ping.result.received, greaterThanOrEqualTo(2));
  });

  test('ios_output_pipes_filter_show_running_config_and_handle_invalid_regex', () {
    final lab = CiscoLab()..add('cisco_1941', 'r0');
    final cli = lab.cli('r0');
    cli.run([
      'en',
      'conf t',
      'hostname EdgeR1',
      'int g0/0',
      'description Link [core]',
      'ip add 10.1.1.1 255.255.255.0',
      'no shut',
      'line con 0',
      'login',
      'end',
    ]);

    final inc = cli.run(['show running-config | include hostname']).single;
    expect(inc, 'hostname EdgeR1');

    final incAbbr = cli.run(['sh run | i ^hostname']).single;
    expect(incAbbr, 'hostname EdgeR1');

    final exc = cli.run(['show running-config | exclude !']).single;
    expect(exc, contains('hostname EdgeR1'));
    expect(exc.split('\n'), isNot(contains('!')));

    final sec = cli.run(['show running-config | section interface']).single;
    expect(sec, contains('interface GigabitEthernet0/0'));
    expect(sec, contains('ip address 10.1.1.1 255.255.255.0'));
    expect(sec, isNot(contains('hostname EdgeR1')));
    expect(sec, isNot(contains('line con 0')));

    final beg = cli.run(['show running-config | begin line']).single;
    expect(beg.split('\n').first, startsWith('line con 0'));
    expect(beg, contains('end'));
    expect(beg, isNot(contains('hostname EdgeR1')));

    // `do show ... | ...` inside config mode
    final doOut = cli.run(['conf t', 'do show running-config | include hostname', 'end']);
    expect(doOut[1], 'hostname EdgeR1');

    // Malformed regex `[` must NOT throw and falls back to literal substring matching.
    final badRegex = cli.run(['show running-config | include [']).single;
    expect(badRegex, contains('description Link [core]'));
  });

  test('extended_show_commands_ospf_cost_override_and_ip_host', () {
    final lab = CiscoLab()
      ..add('cisco_2911', 'r1')
      ..add('cisco_1941', 'r2')
      ..add('cisco_2911', 'r3')
      ..add('cisco_2960', 'sw0')
      ..add('generic_pc', 'pc0')
      ..add('generic_pc', 'pc1')
      ..link('r1:GigabitEthernet0/0', 'r3:GigabitEthernet0/0')
      ..link('r1:GigabitEthernet0/1', 'r2:GigabitEthernet0/0')
      ..link('r2:GigabitEthernet0/1', 'r3:GigabitEthernet0/1')
      ..link('r1:GigabitEthernet0/2', 'sw0:GigabitEthernet0/1')
      ..link('sw0:FastEthernet0/1', 'pc0:FastEthernet0')
      ..link('r3:GigabitEthernet0/2', 'pc1:FastEthernet0');

    lab.setHostIp('pc0', '192.168.10.10/24', gateway: '192.168.10.1');

    final r1 = lab.cli('r1');
    final r2 = lab.cli('r2');
    final r3 = lab.cli('r3');
    final sw0 = lab.cli('sw0');

    sw0.run([
      'en',
      'conf t',
      'hostname SW-ACCESS',
      'int fa0/1',
      'switchport mode access',
      'spanning-tree portfast',
      'end',
    ]);

    r1.run([
      'en',
      'conf t',
      'hostname R1',
      'int g0/0',
      'ip add 10.13.0.1 255.255.255.252',
      'ip ospf cost 50',
      'ip ospf priority 10',
      'no shut',
      'int g0/1',
      'ip add 10.12.0.1 255.255.255.252',
      'no shut',
      'int g0/2',
      'ip add 192.168.10.1 255.255.255.0',
      'no shut',
      'router ospf 1',
      'router-id 1.1.1.1',
      'network 10.0.0.0 0.255.255.255 area 0',
      'network 192.168.10.0 0.0.0.255 area 0',
      'exit',
      'ip host server-lan 192.168.30.1',
      'end',
    ]);

    r2.run([
      'en',
      'conf t',
      'hostname R2',
      'int g0/0',
      'ip add 10.12.0.2 255.255.255.252',
      'no shut',
      'int g0/1',
      'ip add 10.23.0.1 255.255.255.252',
      'no shut',
      'router ospf 1',
      'router-id 2.2.2.2',
      'network 10.0.0.0 0.255.255.255 area 0',
      'end',
    ]);

    r3.run([
      'en',
      'conf t',
      'hostname R3',
      'ip dhcp excluded-address 192.168.30.1 192.168.30.5',
      'ip dhcp pool LAN30',
      'network 192.168.30.0 255.255.255.0',
      'default-router 192.168.30.1',
      'exit',
      'int g0/0',
      'ip add 10.13.0.2 255.255.255.252',
      'no shut',
      'int g0/1',
      'ip add 10.23.0.2 255.255.255.252',
      'no shut',
      'int g0/2',
      'ip add 192.168.30.1 255.255.255.0',
      'no shut',
      'router ospf 1',
      'router-id 3.3.3.3',
      'network 10.0.0.0 0.255.255.255 area 0',
      'network 192.168.30.0 0.0.0.255 area 0',
      'end',
    ]);

    lab.engine.fastForward(45000);

    // 1. OSPF cost 50 on R1 g0/0 steers R1 -> R2 -> R3 (cost 3) over direct R1 -> R3 (cost 51).
    final route = RoutingTable.buildFor(lab.dev('r1'), lab.topology)
        .lookup(Ipv4Address.parse('192.168.30.50'));
    expect(route?.source, RouteSource.ospf);
    expect(route?.nextHop.toString(), '10.12.0.2');
    expect(route?.metric, 3);

    // 2. `ip host` resolution in IOS `ping`.
    final pingByName = r1.runJob('ping server-lan').join('\n');
    expect(pingByName, contains('192.168.30.1'));
    expect(pingByName, contains('!'));

    // 3. Lease a DHCP IP on pc1 so `show ip dhcp pool` reflects active lease.
    final dhcpJob = lab.engine.startDhcpRenew('pc1', 'FastEthernet0');
    lab.engine.runUntil(() => dhcpJob.isDone);
    expect(dhcpJob.succeeded, isTrue);

    // 4. Essential `show` commands.
    final swSwitchport = sw0.run(['show interfaces switchport']).single;
    expect(swSwitchport, contains('Name: Fa0/1'));
    expect(swSwitchport, contains('Switchport: Enabled'));
    expect(swSwitchport, contains('Access Mode VLAN: 1'));

    final swStatus = sw0.run(['show interfaces status']).single;
    expect(swStatus, contains('Fa0/1'));
    expect(swStatus, contains('connected'));
    expect(swStatus, contains('notconnect'));

    final cdpDetail = sw0.run(['show cdp neighbors detail']).single;
    expect(cdpDetail, contains('Device ID: R1'));
    expect(cdpDetail, contains('192.168.10.1'));
    expect(cdpDetail, contains('cisco_2911'));

    final ospfDb = r1.run(['show ip ospf database']).single;
    expect(ospfDb, contains('Router Link States'));
    expect(ospfDb, contains('1.1.1.1'));
    expect(ospfDb, contains('3.3.3.3'));

    final ospfIface = r1.run(['show ip ospf interface']).single;
    expect(ospfIface, contains('GigabitEthernet0/0'));
    expect(ospfIface, contains('Cost: 50'));
    expect(ospfIface, contains('Priority 10'));

    final dhcpPool = r3.run(['show ip dhcp pool']).single;
    expect(dhcpPool, contains('Pool LAN30'));
    expect(dhcpPool, contains('Leased addresses               : 1'));

    final ipProtocols = r1.run(['show ip protocols']).single;
    expect(ipProtocols, contains('ospf 1'));

    // 5. `copy startup-config running-config` restores saved startup config.
    r1.run(['copy running-config startup-config', 'conf t', 'hostname TEMP_R1', 'end']);
    expect(lab.dev('r1').config.hostname, 'TEMP_R1');
    final copyOut = r1.run(['copy startup-config running-config']).single;
    expect(copyOut, contains('running-config'));
    expect(lab.dev('r1').config.hostname, 'R1');
  });

  test('port_security_protect_and_restrict_modes_and_negations', () async {
    final lab = CiscoLab()
      ..add('generic_pc', 'pc1')
      ..add('generic_pc', 'pc2')
      ..add('generic_pc', 'pc3')
      ..add('generic_pc', 'pc4')
      ..add('generic_pc', 'pc5')
      ..add('generic_hub', 'hubA')
      ..add('generic_hub', 'hubB')
      ..add('cisco_2960', 'sw0')
      ..link('pc1:FastEthernet0', 'hubA:FastEthernet0')
      ..link('pc2:FastEthernet0', 'hubA:FastEthernet1')
      ..link('hubA:FastEthernet2', 'sw0:FastEthernet0/1')
      ..link('pc3:FastEthernet0', 'hubB:FastEthernet0')
      ..link('pc4:FastEthernet0', 'hubB:FastEthernet1')
      ..link('hubB:FastEthernet2', 'sw0:FastEthernet0/2')
      ..link('pc5:FastEthernet0', 'sw0:FastEthernet0/3');

    lab.setHostIp('pc1', '10.0.0.11/24');
    lab.setHostIp('pc2', '10.0.0.12/24');
    lab.setHostIp('pc3', '10.0.0.13/24');
    lab.setHostIp('pc4', '10.0.0.14/24');
    lab.setHostIp('pc5', '10.0.0.15/24');

    final pc1Mac = lab.dev('pc1').macFor('FastEthernet0').toCiscoString();
    final pc3Mac = lab.dev('pc3').macFor('FastEthernet0').toCiscoString();

    final swCli = lab.cli('sw0');
    swCli.run([
      'en',
      'conf t',
      'int fa0/1',
      'switchport mode access',
      'switchport port-security',
      'switchport port-security mac-address $pc1Mac',
      'switchport port-security violation protect',
      'spanning-tree portfast',
      'int fa0/2',
      'switchport mode access',
      'switchport port-security',
      'switchport port-security mac-address $pc3Mac',
      'switchport port-security violation restrict',
      'spanning-tree portfast',
      'int fa0/3',
      'switchport mode access',
      'spanning-tree portfast',
      'end',
    ]);

    final syslogs = <String>[];
    final sub = lab.engine.syslogStream.listen((m) => syslogs.add(m.text));

    lab.engine.fastForward(3000);

    // Protect mode drops unauthorized PC2 without incrementing violation count or emitting syslog.
    final p2 = lab.engine.startPing('pc2', Ipv4Address.parse('10.0.0.15'), count: 2);
    lab.engine.runUntil(() => p2.isDone);
    expect(p2.result.received, 0);
    expect(lab.dev('sw0').runtime.portState('FastEthernet0/1').securityViolations, 0);
    expect(lab.dev('sw0').runtime.portState('FastEthernet0/1').errDisabled, isFalse);

    // Restrict mode drops unauthorized PC4, increments violation count, and emits syslog while staying up.
    final p4 = lab.engine.startPing('pc4', Ipv4Address.parse('10.0.0.15'), count: 2);
    lab.engine.runUntil(() => p4.isDone);
    expect(p4.result.received, 0);
    expect(
      lab.dev('sw0').runtime.portState('FastEthernet0/2').securityViolations,
      greaterThanOrEqualTo(1),
    );
    expect(lab.dev('sw0').runtime.portState('FastEthernet0/2').errDisabled, isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(
      syslogs.any((s) => s.contains('%PORT_SECURITY-2-PSECURE_VIOLATION')),
      isTrue,
    );
    await sub.cancel();

    // Disabling port-security allows previously blocked PC2 to ping PC5.
    swCli.run(['conf t', 'int fa0/1', 'no switchport port-security', 'end']);
    final p2After = lab.engine.startPing('pc2', Ipv4Address.parse('10.0.0.15'), count: 2);
    lab.engine.runUntil(() => p2After.isDone);
    expect(p2After.result.received, 2);
  });

  test('pipe_error_handling_banner_safety_and_running_config_rendering', () {
    final lab = CiscoLab()
      ..add('cisco_1941', 'r0')
      ..add('cisco_1941', 'r1')
      ..link('r0:GigabitEthernet0/0', 'r1:GigabitEthernet0/0');

    final r0 = lab.cli('r0');
    r0.run([
      'en',
      'conf t',
      'hostname R-PIPE',
      'banner motd ^C Authorized | Only ^C',
      'ip host peer-r1 10.0.0.2',
      'int g0/0',
      'ip add 10.0.0.1 255.255.255.0',
      'ip helper-address 10.0.0.99',
      'ip ospf cost 40',
      'ip ospf priority 5',
      'no shut',
      'end',
    ]);
    lab.cli('r1').run([
      'en',
      'conf t',
      'int g0/0',
      'ip add 10.0.0.2 255.255.255.0',
      'no shut',
      'end',
    ]);

    expect(lab.dev('r0').config.bannerMotd, ' Authorized | Only ');
    final runCfg = r0.run(['show running-config']).single;
    expect(runCfg, contains('ip host peer-r1 10.0.0.2'));
    expect(runCfg, contains('ip helper-address 10.0.0.99'));
    expect(runCfg, contains('ip ospf cost 40'));
    expect(runCfg, contains('ip ospf priority 5'));

    // `traceroute <hostname>` resolves `ip host`.
    final traceOut = r0.runJob('traceroute peer-r1').join('\n');
    expect(traceOut, contains('10.0.0.2'));

    // Pipe edge cases in User EXEC and malformed pipe operators.
    r0.run(['disable']);
    expect(r0.run(['show version | include Hostname']).single, contains('R-PIPE'));
    expect(r0.run(['show version |']).single, '% Incomplete command.');
    expect(
      r0.run(['show version | bogus foo']).single,
      contains('% Invalid input detected'),
    );

    // Negations clear OSPF cost/priority, helper-address, and ip host cleanly.
    r0.run([
      'en',
      'conf t',
      'no ip host peer-r1',
      'int g0/0',
      'no ip helper-address',
      'no ip ospf cost',
      'no ip ospf priority',
      'end',
    ]);
    expect(lab.dev('r0').config.ipHosts, isEmpty);
    final g00 = lab.dev('r0').config.interfaces['GigabitEthernet0/0']!;
    expect(g00.helperAddress, isNull);
    expect(g00.ospfCost, isNull);
    expect(g00.ospfPriority, isNull);
  });
}
