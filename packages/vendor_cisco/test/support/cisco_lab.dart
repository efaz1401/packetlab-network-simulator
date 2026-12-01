import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';

/// Convenient test harness wrapping [CiscoVendorPlugin], [Topology],
/// [SimulationEngine], and per-device [TerminalSession]s.
class CiscoLab {
  CiscoLab({int seed = 42})
    : plugin = CiscoVendorPlugin(),
      topology = Topology() {
    engine = SimulationEngine(topology, seed: seed);
  }

  final CiscoVendorPlugin plugin;
  final Topology topology;
  late final SimulationEngine engine;
  final Map<String, CiscoCliRunner> _clis = {};
  final Map<String, CiscoCliRunner> _hosts = {};

  DeviceNode add(
    String templateId,
    String id, {
    String? displayName,
    double x = 0,
    double y = 0,
  }) {
    final dev = plugin.instantiate(
      templateId,
      id: id,
      displayName: displayName ?? id,
      x: x,
      y: y,
    );
    topology.addDevice(dev);
    topology.recomputeLinkStates();
    return dev;
  }

  void link(
    String a,
    String b, {
    CableType cable = CableType.autoChoose,
  }) {
    topology.connect(PortRef.parse(a), PortRef.parse(b), cable);
  }

  DeviceNode dev(String id) => topology.devices[id]!;

  void setHostIp(
    String id,
    String ipCidr, {
    String? gateway,
    String? dns,
    String iface = 'FastEthernet0',
  }) {
    final d = dev(id);
    final parts = ipCidr.split('/');
    d.config.interfaces[iface]!
      ..ip = Ipv4Address.parse(parts[0])
      ..mask = SubnetMask.fromPrefixLength(int.parse(parts[1]))
      ..adminUp = true;
    d.config.host ??= HostIpConfig();
    d.config.host!
      ..dhcp = false
      ..gateway = gateway == null ? null : Ipv4Address.parse(gateway)
      ..dns = dns == null ? null : Ipv4Address.parse(dns);
    topology.recomputeLinkStates();
  }

  CiscoCliRunner cli(String id) => _clis.putIfAbsent(id, () {
    final d = dev(id);
    final dialect = plugin.createCliDialect(d, topology, engine);
    if (dialect == null) {
      throw StateError('Device $id (${d.modelId}) has no IOS CLI dialect');
    }
    final session = TerminalSession(dialect: dialect, includeBootBanner: false);
    return CiscoCliRunner(session, engine);
  });

  CiscoCliRunner host(String id) => _hosts.putIfAbsent(id, () {
    final session = HostCliSession(dev(id), topology, engine);
    return CiscoCliRunner(session, engine);
  });

  String normalizeIos(String raw) => raw
      .replaceAll('\r\n', '\n')
      .split('\n')
      .map((line) => line.trimRight())
      .join('\n')
      .trim();
}

class CiscoCliRunner {
  CiscoCliRunner(this.session, this.engine);

  final TerminalSession session;
  final SimulationEngine engine;

  String get prompt => session.prompt;

  List<String> run(List<String> commands) {
    final outputs = <String>[];
    for (final cmd in commands) {
      outputs.add(session.executeLine(cmd));
    }
    return outputs;
  }

  List<String> runJob(String command, {int maxMs = 60000}) {
    final startIdx = session.outputLines.length;
    session.executeLine(command);
    if (session.isJobRunning) {
      engine.runUntil(() => !session.isJobRunning, maxMs: maxMs);
    }
    return session.outputLines.sublist(startIdx);
  }
}
