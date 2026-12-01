import 'dart:async';

import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';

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

  @override
  String get prompt => r'C:\>';

  @override
  bool get isAwaitingPassword => false;

  @override
  String get bootBanner =>
      'Android Packet Tracer Beta — PC Command Line 1.0\n'
      'Type "help" for available commands.';

  @override
  String execute(String line, TerminalSession session) {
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
        return _ipconfig(tokens);
      case 'arp':
        return _arp(tokens);
      case 'ping':
        return _ping(tokens, session);
      case 'tracert':
        return _tracert(tokens, session);
      default:
        return "'${tokens.first}' is not recognized as an internal or external command.";
    }
  }

  String _helpText() =>
      'Available commands:\n'
      '  ipconfig [/all]       Display IPv4 configuration\n'
      '  ping <ip> [-n count]  Send ICMP echo requests\n'
      '  tracert <ip>          Trace route to destination\n'
      '  arp -a | -d           Display or clear ARP cache\n'
      '  cls                   Clear screen\n'
      '  help                  Show this help message';

  String _ipconfig(List<String> tokens) {
    final all = tokens.length > 1 && tokens[1].toLowerCase() == '/all';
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
    final nicIp = host.config.interfaces['FastEthernet0']?.ip?.toString() ?? '0.0.0.0';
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
    if (tokens.length < 2) return 'Usage: ping <ip> [-n count]';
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
    if (targetStr == null) return 'Usage: ping <ip> [-n count]';
    final target = Ipv4Address.tryParse(targetStr);
    if (target == null) {
      return 'Ping request could not find host $targetStr. Please check the name and try again.';
    }

    final pingJob = engine.startPing(
      host.id,
      target,
      count: count,
      iosStyle: false,
    );
    late final StreamSubscription<String> sub;
    final cliJob = CliJob(
      onCancel: () {
        pingJob.cancel();
        sub.cancel();
      },
    );
    cliJob.emitLine('');
    cliJob.emitLine('Pinging $target with 32 bytes of data:');
    cliJob.emitLine('');

    sub = pingJob.lineStream.listen(
      (line) => cliJob.emitLine(line),
      onDone: () {
        final r = pingJob.result;
        final lossPct = r.sent == 0 ? 0 : ((r.lost * 100) ~/ r.sent);
        cliJob.emitLine('');
        cliJob.emitLine('Ping statistics for $target:');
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
        cliJob.complete();
      },
    );
    session.startJob(cliJob);
    return '';
  }

  String _tracert(List<String> tokens, TerminalSession session) {
    if (tokens.length < 2) return 'Usage: tracert <ip>';
    final target = Ipv4Address.tryParse(tokens[1]);
    if (target == null) {
      return 'Unable to resolve target system name ${tokens[1]}.';
    }
    final traceJob = engine.startTraceroute(host.id, target);
    late final StreamSubscription<String> sub;
    final cliJob = CliJob(
      onCancel: () {
        traceJob.cancel();
        sub.cancel();
      },
    );
    cliJob.emitLine('');
    cliJob.emitLine('Tracing route to $target over a maximum of 30 hops:');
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

  @override
  TabCompleteResult tabComplete(String input) {
    const cmds = ['ipconfig', 'ping', 'tracert', 'arp', 'cls', 'help'];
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
  List<CliHelpItem> contextHelp(String input) => const [
    CliHelpItem('ipconfig', 'Display IPv4 configuration'),
    CliHelpItem('ping', 'Send ICMP echo requests'),
    CliHelpItem('tracert', 'Trace route to destination'),
    CliHelpItem('arp', 'Display or clear ARP table'),
    CliHelpItem('cls', 'Clear screen'),
  ];

  @override
  void ctrlZ(TerminalSession session) {}

  @override
  void ctrlC(TerminalSession session) {}

  @override
  void reset() {}
}
