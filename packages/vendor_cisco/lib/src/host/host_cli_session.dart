import 'dart:async';

import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';

import '../ios/cisco_ios_dialect.dart';
import '../ios/exec_commands.dart';

/// Packet Tracer-style PC/Server Command Prompt session (`C:\>`).
class HostCliSession extends TerminalSession {
  HostCliSession(
    DeviceNode host,
    Topology topology,
    SimulationEngine engine, {
    super.includeBootBanner = true,
  }) : super(dialect: HostCliDialect(host, topology, engine));
}

class HostCliDialect implements CliDialect {
  HostCliDialect(this.host, this.topology, this.engine);

  final DeviceNode host;
  final Topology topology;
  final SimulationEngine engine;

  CiscoIosDialect? _telnetDialect;

  @override
  String get prompt => _telnetDialect?.prompt ?? r'C:\>';

  @override
  bool get isAwaitingPassword => _telnetDialect?.isAwaitingPassword ?? false;

  @override
  String get bootBanner =>
      'Android Packet Tracer Beta — PC Command Line 1.0\n'
      'Type "help" for available commands.';

  @override
  String execute(String line, TerminalSession session) {
    if (_telnetDialect != null) {
      final out = _telnetDialect!.execute(line, session);
      if (_telnetDialect!.sessionClosed) {
        _telnetDialect = null;
      }
      return out;
    }

    final tokens = CommandTree.tokenize(line);
    if (tokens.isEmpty) return '';
    final cmd = tokens.first.toLowerCase();

    switch (cmd) {
      case 'help':
      case '?':
        return _helpText();
      case 'cls':
      case 'clear':
        session.clearOutput();
        return '';
      case 'ipconfig':
        return _ipconfig(tokens, session);
      case 'arp':
        return _arp(tokens);
      case 'ping':
        return _ping(tokens, session);
      case 'tracert':
        return _tracert(tokens, session);
      case 'nslookup':
        return _nslookup(tokens, session);
      case 'telnet':
        return _telnet(tokens, session);
      case 'ssh':
        return _ssh(tokens, session);
      default:
        return "'${tokens.first}' is not recognized as an internal or external command.";
    }
  }

  String _helpText() =>
      'Available commands:\n'
      '  ipconfig [/all|/renew|/release]  IPv4 configuration & DHCP\n'
      '  ping <ip|host> [-n count]        Send ICMP echo requests\n'
      '  tracert <ip|host>                Trace route to destination\n'
      '  nslookup <host>                  Query DNS A/CNAME records\n'
      '  telnet <ip>                      Open remote VTY session\n'
      '  ssh -l <user> <ip>               Open secure SSHv2 VTY session\n'
      '  arp -a | -d                      Display or clear ARP cache\n'
      '  cls                              Clear screen\n'
      '  help                             Show this help message';

  String _ipconfig(List<String> tokens, TerminalSession session) {
    final arg = tokens.length > 1 ? tokens[1].toLowerCase() : '';
    if (arg == '/release') {
      engine.stackFor(host.id).dhcp?.release(host, 'FastEthernet0');
      topology.recomputeLinkStates();
      return _formatIpconfig(all: false);
    }
    if (arg == '/renew') {
      final dhcpJob = engine.startDhcpRenew(host.id, 'FastEthernet0');
      late final StreamSubscription<String> sub;
      final cliJob = CliJob(
        onCancel: () {
          dhcpJob.cancel();
          sub.cancel();
        },
      );
      cliJob.emitLine('Requesting IP address via DHCP...');
      sub = dhcpJob.lineStream.listen(
        (line) => cliJob.emitLine(line),
        onDone: () {
          cliJob.emitLine(_formatIpconfig(all: false));
          cliJob.complete();
        },
      );
      session.startJob(cliJob);
      return '';
    }
    return _formatIpconfig(all: arg == '/all');
  }

  String _formatIpconfig({required bool all}) {
    final nic = host.config.interfaces['FastEthernet0'];
    final hostCfg = host.config.host ?? HostIpConfig();
    final ip = nic?.ip?.toString() ?? '0.0.0.0';
    final mask = nic?.mask?.toString() ?? '0.0.0.0';
    final gw = hostCfg.gateway?.toString() ?? '0.0.0.0';
    final dns = hostCfg.dns?.toString() ?? '0.0.0.0';
    final b = StringBuffer();
    b.writeln('FastEthernet0 Connection:(default port)');
    if (all) {
      b.writeln(
        '   Physical Address................: ${host.macFor('FastEthernet0').toCiscoString()}',
      );
      b.writeln(
        '   DHCP Enabled....................: ${hostCfg.dhcp ? 'Yes' : 'No'}',
      );
    }
    b.writeln('   IPv4 Address....................: $ip');
    b.writeln('   Subnet Mask.....................: $mask');
    b.writeln('   Default Gateway.................: $gw');
    if (all || hostCfg.dns != null) {
      b.writeln('   DNS Servers.....................: $dns');
    }
    return b.toString().trimRight();
  }

  String _arp(List<String> tokens) {
    if (tokens.length >= 2 && tokens[1].toLowerCase() == '-d') {
      host.runtime.arp.clear();
      return '';
    }
    if (tokens.length < 2 || tokens[1].toLowerCase() != '-a') {
      return 'Usage: arp -a | arp -d';
    }
    if (host.runtime.arp.isEmpty) {
      return 'No ARP Entries Found';
    }
    final nicIp =
        host.config.interfaces['FastEthernet0']?.ip?.toString() ?? '0.0.0.0';
    final b = StringBuffer();
    b.writeln('Interface: $nicIp --- 0x1');
    b.writeln('  Internet Address      Physical Address      Type');
    final entries = host.runtime.arp.values.toList()
      ..sort((a, b) => a.ip.compareTo(b.ip));
    for (final e in entries) {
      b.writeln(
        '  ${e.ip.toString().padRight(22)}'
        '${e.mac.toCiscoString().padRight(22)}'
        '${e.isStatic ? 'static' : 'dynamic'}',
      );
    }
    return b.toString().trimRight();
  }

  String _ping(List<String> tokens, TerminalSession session) {
    if (tokens.length < 2) return 'Usage: ping <ip|hostname> [-n count]';
    var count = 4;
    String? targetStr;
    for (var i = 1; i < tokens.length; i++) {
      if (tokens[i].toLowerCase() == '-n' && i + 1 < tokens.length) {
        count = (int.tryParse(tokens[i + 1]) ?? 4).clamp(1, 50);
        i++;
      } else {
        targetStr ??= tokens[i];
      }
    }
    if (targetStr == null) return 'Usage: ping <ip|hostname> [-n count]';

    final hostJob = engine.startPingTarget(
      host.id,
      targetStr,
      count: count,
      iosStyle: false,
    );
    late final StreamSubscription<String> sub;
    final cliJob = CliJob(
      onCancel: () {
        hostJob.cancel();
        sub.cancel();
      },
    );
    cliJob.emitLine('');
    cliJob.emitLine('Pinging $targetStr with 32 bytes of data:');
    cliJob.emitLine('');

    sub = hostJob.lineStream.listen(
      (line) => cliJob.emitLine(line),
      onDone: () {
        final r = hostJob.result;
        if (hostJob.resolvedIp != null) {
          final lossPct = r.sent == 0 ? 0 : ((r.lost * 100) ~/ r.sent);
          cliJob.emitLine('');
          cliJob.emitLine('Ping statistics for ${hostJob.resolvedIp}:');
          cliJob.emitLine(
            '    Packets: Sent = ${r.sent}, Received = ${r.received}, Lost = ${r.lost} ($lossPct% loss),',
          );
          final valid = r.rttsMs.whereType<int>().toList();
          if (valid.isNotEmpty) {
            valid.sort();
            final avg = valid.reduce((a, b) => a + b) ~/ valid.length;
            cliJob.emitLine('Approximate round trip times in milli-seconds:');
            cliJob.emitLine(
              '    Minimum = ${valid.first}ms, Maximum = ${valid.last}ms, Average = ${avg}ms',
            );
          }
        }
        cliJob.complete();
      },
    );
    session.startJob(cliJob);
    return '';
  }

  String _tracert(List<String> tokens, TerminalSession session) {
    if (tokens.length < 2) return 'Usage: tracert <ip|hostname>';
    final targetStr = tokens[1];
    final direct = Ipv4Address.tryParse(targetStr);

    if (direct != null) {
      final traceJob = engine.startTraceroute(host.id, direct);
      late final StreamSubscription<String> sub;
      final cliJob = CliJob(
        onCancel: () {
          traceJob.cancel();
          sub.cancel();
        },
      );
      cliJob.emitLine('');
      cliJob.emitLine('Tracing route to $direct over a maximum of 30 hops:');
      cliJob.emitLine('');
      sub = traceJob.lineStream.listen(
        (line) => cliJob.emitLine(line),
        onDone: () {
          cliJob.emitLine('');
          cliJob.emitLine('Trace complete.');
          cliJob.complete();
        },
      );
      session.startJob(cliJob);
      return '';
    }

    final dns = engine.startDnsLookup(host.id, targetStr);
    void Function() cancelActive = dns.cancel;
    StreamSubscription<String>? traceSub;
    late final StreamSubscription<String> dnsSub;
    var cancelled = false;
    final cliJob = CliJob(
      onCancel: () {
        cancelled = true;
        cancelActive();
        dnsSub.cancel();
        traceSub?.cancel();
      },
    );
    dnsSub = dns.lineStream.listen(
      (_) {},
      onDone: () {
        if (cancelled) return;
        if (dns.resolvedIp == null) {
          cliJob.emitLine('Unable to resolve target system name $targetStr.');
          cliJob.complete();
        } else {
          final target = dns.resolvedIp!;
          final traceJob = engine.startTraceroute(host.id, target);
          cancelActive = traceJob.cancel;
          cliJob.emitLine('');
          cliJob.emitLine('Tracing route to $target over a maximum of 30 hops:');
          cliJob.emitLine('');
          traceSub = traceJob.lineStream.listen(
            (line) => cliJob.emitLine(line),
            onDone: () {
              cliJob.emitLine('');
              cliJob.emitLine('Trace complete.');
              cliJob.complete();
            },
          );
        }
      },
    );
    session.startJob(cliJob);
    return '';
  }

  String _nslookup(List<String> tokens, TerminalSession session) {
    if (tokens.length < 2) return 'Usage: nslookup <hostname>';
    final query = tokens[1];
    final dnsJob = engine.startDnsLookup(host.id, query);
    final cliJob = CliJob(onCancel: dnsJob.cancel);
    cliJob.emitLine(
      'Server:  ${host.config.host?.dns?.toString() ?? 'UnKnown'}',
    );
    dnsJob.lineStream.listen(
      (_) {},
      onDone: () {
        if (dnsJob.resolvedIp != null) {
          cliJob.emitLine('Name:    ${dnsJob.canonicalName ?? query}');
          cliJob.emitLine('Address: ${dnsJob.resolvedIp}');
          if (dnsJob.canonicalName != null) {
            cliJob.emitLine('Aliases: $query');
          }
        } else {
          cliJob.emitLine('*** Can\'t find $query: Non-existent domain');
        }
        cliJob.complete();
      },
    );
    session.startJob(cliJob);
    return '';
  }

  String _telnet(List<String> tokens, TerminalSession session) {
    if (tokens.length < 2) return 'Usage: telnet <ip>';
    final targetIp = Ipv4Address.tryParse(tokens[1]);
    if (targetIp == null) return 'Invalid IPv4 address: ${tokens[1]}';
    CiscoExecCommands.connectRemoteVty(
      sourceDevice: host,
      targetIp: targetIp,
      topology: topology,
      engine: engine,
      session: session,
      isSsh: false,
      onAttach: (remote) => _telnetDialect = remote,
    );
    return '';
  }

  String _ssh(List<String> tokens, TerminalSession session) {
    String? username;
    String? targetStr;
    if (tokens.length >= 4 && tokens[1].toLowerCase() == '-l') {
      username = tokens[2];
      targetStr = tokens[3];
    } else if (tokens.length >= 2 && tokens[1].contains('@')) {
      final idx = tokens[1].indexOf('@');
      if (idx > 0 && idx < tokens[1].length - 1) {
        username = tokens[1].substring(0, idx);
        targetStr = tokens[1].substring(idx + 1);
      }
    }
    if (username == null || targetStr == null) {
      return 'Usage: ssh -l <username> <ip|hostname>';
    }

    final directIp = Ipv4Address.tryParse(targetStr);
    if (directIp != null) {
      CiscoExecCommands.connectRemoteVty(
        sourceDevice: host,
        targetIp: directIp,
        topology: topology,
        engine: engine,
        session: session,
        isSsh: true,
        username: username,
        onAttach: (remote) => _telnetDialect = remote,
      );
      return '';
    }

    final dns = engine.startDnsLookup(host.id, targetStr);
    void Function() cancelActive = dns.cancel;
    StreamSubscription<String>? probeSub;
    late final StreamSubscription<String> dnsSub;
    var cancelled = false;
    final cliJob = CliJob(
      onCancel: () {
        cancelled = true;
        cancelActive();
        dnsSub.cancel();
        probeSub?.cancel();
      },
    );
    dnsSub = dns.lineStream.listen(
      (_) {},
      onDone: () {
        if (cancelled) return;
        if (dns.resolvedIp == null) {
          cliJob.emitLine('Could not resolve host "$targetStr".');
          cliJob.complete();
          return;
        }
        final targetIp = dns.resolvedIp!;
        cliJob.emitLine('Trying $targetIp ...');
        final probe = engine.startSshProbe(host.id, targetIp, username: username);
        cancelActive = probe.cancel;
        probeSub = probe.lineStream.listen(
          (_) {},
          onDone: () {
            if (!probe.connected || probe.targetDeviceId == null) {
              cliJob.emitLine(
                probe.error ?? '% Connection timed out; remote host not responding',
              );
              cliJob.complete();
              return;
            }
            final targetDev = topology.devices[probe.targetDeviceId!];
            if (targetDev == null) {
              cliJob.emitLine('% Connection closed by foreign host');
              cliJob.complete();
              return;
            }
            final remote = CiscoExecCommands.openVtyDialect(
              targetDev,
              topology,
              engine,
              targetIp: targetIp,
              isSsh: true,
              username: username,
              emitLine: cliJob.emitLine,
            );
            if (remote != null) {
              _telnetDialect = remote;
            }
            cliJob.complete();
          },
        );
      },
    );
    session.startJob(cliJob);
    return '';
  }

  @override
  TabCompleteResult tabComplete(String input) {
    if (_telnetDialect != null) return _telnetDialect!.tabComplete(input);
    const cmds = [
      'ipconfig',
      'ping',
      'tracert',
      'nslookup',
      'telnet',
      'ssh',
      'arp',
      'cls',
      'help',
    ];
    final lower = input.trim().toLowerCase();
    final matches = cmds.where((c) => c.startsWith(lower)).toList();
    if (matches.length == 1) {
      return TabCompleteResult(
        completedText: '${matches.single} ',
        candidates: matches,
      );
    }
    return TabCompleteResult(
      completedText: input,
      candidates: matches,
      ambiguous: matches.length > 1,
    );
  }

  @override
  List<CliHelpItem> contextHelp(String input) {
    if (_telnetDialect != null) return _telnetDialect!.contextHelp(input);
    return const [
      CliHelpItem('ipconfig', 'Display or renew IPv4 configuration'),
      CliHelpItem('ping', 'Send ICMP echo requests'),
      CliHelpItem('tracert', 'Trace route to destination'),
      CliHelpItem('nslookup', 'Resolve hostname via DNS'),
      CliHelpItem('telnet', 'Open remote VTY session'),
      CliHelpItem('ssh', 'Open secure SSHv2 VTY session'),
      CliHelpItem('arp', 'Display or clear ARP table'),
    ];
  }

  @override
  void ctrlZ(TerminalSession session) => _telnetDialect?.ctrlZ(session);

  @override
  void ctrlC(TerminalSession session) => _telnetDialect?.ctrlC(session);

  @override
  void reset() {
    _telnetDialect = null;
  }
}
