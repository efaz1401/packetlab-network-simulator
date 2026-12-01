import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';
import 'package:vendor_cisco/vendor_cisco.dart';

/// Minimal second vendor plugin proving `sim_core` and `cli_framework` have zero
/// Cisco lock-in and two different vendors interoperate over the shared engine.
class _FakeMicroOsDialect implements CliDialect {
  _FakeMicroOsDialect(this._device, this._topology);

  final DeviceNode _device;
  final Topology _topology;

  @override
  String get prompt => '[admin@${_device.config.hostname}] > ';

  @override
  bool get isAwaitingPassword => false;

  @override
  String get bootBanner => 'MicroOS Educational Router';

  @override
  String execute(String line, TerminalSession session) {
    final parts = line.trim().split(RegExp(r'\s+'));
    if (parts.length == 4 && parts[0] == 'set' && parts[1] == 'ip') {
      final iface = _device.config.interfaces[parts[2]];
      if (iface == null) return 'unknown interface';
      final cidr = parts[3].split('/');
      iface
        ..ip = Ipv4Address.parse(cidr[0])
        ..mask = SubnetMask.fromPrefixLength(int.parse(cidr[1]))
        ..adminUp = true;
      _topology.recomputeLinkStates();
      return 'ok';
    }
    return 'syntax error';
  }

  @override
  TabCompleteResult tabComplete(String input) =>
      TabCompleteResult(completedText: input);

  @override
  List<CliHelpItem> contextHelp(String input) => const [];

  @override
  void ctrlZ(TerminalSession session) {}

  @override
  void ctrlC(TerminalSession session) {}

  @override
  void reset() {}
}

class _FakeMicroOsPlugin implements VendorPlugin {
  @override
  String get vendorId => 'micro_os';

  @override
  String get displayName => 'MicroOS';

  @override
  List<DeviceTemplate> get deviceTemplates => const [
    DeviceTemplate(
      id: 'micro_r1',
      vendorId: 'micro_os',
      displayName: 'MicroOS Router 1',
      category: 'Routers',
      role: DeviceRole.router,
      description: 'Minimal second-vendor router',
      defaultPorts: [
        PortSpec(
          name: 'eth0',
          shortName: 'eth0',
          media: PortMedia.copper,
          bandwidthBps: 1000000000,
          mac: MacAddress.zero,
        ),
        PortSpec(
          name: 'eth1',
          shortName: 'eth1',
          media: PortMedia.copper,
          bandwidthBps: 1000000000,
          mac: MacAddress.zero,
        ),
      ],
    ),
  ];

  @override
  DeviceNode instantiate(
    String templateId, {
    required String id,
    required String displayName,
    required double x,
    required double y,
  }) {
    final tmpl = deviceTemplates.firstWhere((t) => t.id == templateId);
    final ports = [
      for (final p in tmpl.defaultPorts)
        PortSpec(
          name: p.name,
          shortName: p.shortName,
          media: p.media,
          bandwidthBps: p.bandwidthBps,
          mac: MacAddress.forPort(id, p.name),
        ),
    ];
    final factoryConfig = DeviceConfig(
      hostname: displayName,
      ipRouting: true,
      interfaces: {
        for (final p in ports)
          p.name: InterfaceConfig(name: p.name, adminUp: false),
      },
    );
    return DeviceNode(
      id: id,
      vendorId: vendorId,
      modelId: templateId,
      displayName: displayName,
      role: tmpl.role,
      ports: ports,
      x: x,
      y: y,
      factoryConfig: factoryConfig,
    );
  }

  @override
  CliDialect? createCliDialect(
    DeviceNode device,
    Topology topology,
    SimulationEngine engine,
  ) => _FakeMicroOsDialect(device, topology);

  @override
  String renderRunningConfig(DeviceNode device) =>
      '# MicroOS config for ${device.config.hostname}\n';
}

void main() {
  test(
    'Cisco catalog instantiates 7 templates with deterministic MACs and pre-installed Serial ports',
    () {
      final cisco = CiscoVendorPlugin();
      expect(cisco.deviceTemplates.length, 7);
      final r0 = cisco.instantiate(
        'cisco_1941',
        id: 'r0',
        displayName: 'Router0',
        x: 0,
        y: 0,
      );
      expect(
        r0.ports.map((p) => p.name),
        [
          'GigabitEthernet0/0',
          'GigabitEthernet0/1',
          'Serial0/0/0',
          'Serial0/0/1',
          'Console0',
        ],
      );
      expect(r0.config.interfaces['GigabitEthernet0/0']!.adminUp, isFalse);
      expect(CiscoInterfaceParser.resolve(r0, 'g0/0'), 'GigabitEthernet0/0');
      expect(CiscoInterfaceParser.resolve(r0, 's0/0/0'), 'Serial0/0/0');
      expect(CiscoInterfaceParser.resolve(r0, 'g0/9'), isNull);

      final sw0 = cisco.instantiate(
        'cisco_2960',
        id: 'sw0',
        displayName: 'Switch0',
        x: 0,
        y: 0,
      );
      expect(
        CiscoInterfaceParser.resolveRange(sw0, 'fa0/1 - 3, g0/1'),
        [
          'FastEthernet0/1',
          'FastEthernet0/2',
          'FastEthernet0/3',
          'GigabitEthernet0/1',
        ],
      );

      r0.config
        ..hostname = 'R1'
        ..passwordEncryption = true
        ..enablePassword = 'cisco';
      final rendered = CiscoRunningConfigRenderer.render(r0);
      expect(rendered, contains('hostname R1'));
      expect(rendered, contains('service password-encryption'));
      expect(rendered, contains('enable password 7 '));
      expect(rendered, isNot(contains('enable password cisco')));
    },
  );

  test('second_vendor_router_pings_cisco_router_through_sim_core', () {
    final registry = VendorRegistry()
      ..register(CiscoVendorPlugin())
      ..register(_FakeMicroOsPlugin());
    final topo = Topology();
    final rCisco = registry.instantiate(
      'cisco',
      'cisco_1941',
      id: 'r0',
      displayName: 'CiscoR0',
      x: 0,
      y: 0,
    );
    final rMicro = registry.instantiate(
      'micro_os',
      'micro_r1',
      id: 'm0',
      displayName: 'MicroR0',
      x: 100,
      y: 0,
    );
    topo
      ..addDevice(rCisco)
      ..addDevice(rMicro);
    topo.connect(
      const PortRef('r0', 'GigabitEthernet0/0'),
      const PortRef('m0', 'eth0'),
      CableType.autoChoose,
    );
    rCisco.config.interfaces['GigabitEthernet0/0']!
      ..ip = Ipv4Address.parse('10.0.0.1')
      ..mask = SubnetMask.fromPrefixLength(24)
      ..adminUp = true;

    final engine = SimulationEngine(topo);
    final microSession = TerminalSession(
      dialect: registry.byId('micro_os')!.createCliDialect(rMicro, topo, engine)!,
    );
    expect(microSession.executeLine('set ip eth0 10.0.0.2/24'), 'ok');

    final job = engine.startPing('m0', Ipv4Address.parse('10.0.0.1'), count: 4);
    engine.runUntil(() => job.isDone);
    expect(job.result.received, greaterThanOrEqualTo(3));
    microSession.dispose();
  });
}
