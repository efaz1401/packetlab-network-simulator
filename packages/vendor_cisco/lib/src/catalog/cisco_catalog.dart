import 'package:cli_framework/cli_framework.dart';
import 'package:sim_core/sim_core.dart';

import '../ios/cisco_ios_dialect.dart';
import '../ios/cisco_running_config.dart';

/// Cisco vendor plugin providing the 7 MVP hardware templates (2 routers,
/// 2 switches, PC, Server, Hub) and running-config rendering.
class CiscoVendorPlugin implements VendorPlugin {
  CiscoVendorPlugin({CliDialectFactory? cliDialectFactory})
    : _cliDialectFactory = cliDialectFactory;

  final CliDialectFactory? _cliDialectFactory;

  @override
  String get vendorId => 'cisco';

  @override
  String get displayName => 'Cisco';

  static List<PortSpec> _switchPorts() => [
    for (var i = 1; i <= 24; i++)
      PortSpec(
        name: 'FastEthernet0/$i',
        shortName: 'Fa0/$i',
        media: PortMedia.copper,
        bandwidthBps: 100000000,
        mac: MacAddress.zero,
      ),
    for (var i = 1; i <= 2; i++)
      PortSpec(
        name: 'GigabitEthernet0/$i',
        shortName: 'Gig0/$i',
        media: PortMedia.copper,
        bandwidthBps: 1000000000,
        mac: MacAddress.zero,
      ),
    const PortSpec(
      name: 'Console0',
      shortName: 'Con0',
      media: PortMedia.console,
      bandwidthBps: 9600,
      mac: MacAddress.zero,
    ),
  ];

  static final List<DeviceTemplate> _templates = [
    const DeviceTemplate(
      id: 'cisco_1941',
      vendorId: 'cisco',
      displayName: 'Cisco 1941',
      category: 'Routers',
      role: DeviceRole.router,
      description: 'ISR Router with 2× GigabitEthernet + pre-installed HWIC-2T Serial ports',
      defaultPorts: [
        PortSpec(
          name: 'GigabitEthernet0/0',
          shortName: 'Gig0/0',
          media: PortMedia.copper,
          bandwidthBps: 1000000000,
          mac: MacAddress.zero,
        ),
        PortSpec(
          name: 'GigabitEthernet0/1',
          shortName: 'Gig0/1',
          media: PortMedia.copper,
          bandwidthBps: 1000000000,
          mac: MacAddress.zero,
        ),
        PortSpec(
          name: 'Serial0/0/0',
          shortName: 'Se0/0/0',
          media: PortMedia.serial,
          bandwidthBps: 1544000,
          mac: MacAddress.zero,
        ),
        PortSpec(
          name: 'Serial0/0/1',
          shortName: 'Se0/0/1',
          media: PortMedia.serial,
          bandwidthBps: 1544000,
          mac: MacAddress.zero,
        ),
        PortSpec(
          name: 'Console0',
          shortName: 'Con0',
          media: PortMedia.console,
          bandwidthBps: 9600,
          mac: MacAddress.zero,
        ),
      ],
    ),
    const DeviceTemplate(
      id: 'cisco_2911',
      vendorId: 'cisco',
      displayName: 'Cisco 2911',
      category: 'Routers',
      role: DeviceRole.router,
      description: 'ISR Router with 3× GigabitEthernet + pre-installed HWIC-2T Serial ports',
      defaultPorts: [
        PortSpec(
          name: 'GigabitEthernet0/0',
          shortName: 'Gig0/0',
          media: PortMedia.copper,
          bandwidthBps: 1000000000,
          mac: MacAddress.zero,
        ),
        PortSpec(
          name: 'GigabitEthernet0/1',
          shortName: 'Gig0/1',
          media: PortMedia.copper,
          bandwidthBps: 1000000000,
          mac: MacAddress.zero,
        ),
        PortSpec(
          name: 'GigabitEthernet0/2',
          shortName: 'Gig0/2',
          media: PortMedia.copper,
          bandwidthBps: 1000000000,
          mac: MacAddress.zero,
        ),
        PortSpec(
          name: 'Serial0/0/0',
          shortName: 'Se0/0/0',
          media: PortMedia.serial,
          bandwidthBps: 1544000,
          mac: MacAddress.zero,
        ),
        PortSpec(
          name: 'Serial0/0/1',
          shortName: 'Se0/0/1',
          media: PortMedia.serial,
          bandwidthBps: 1544000,
          mac: MacAddress.zero,
        ),
        PortSpec(
          name: 'Console0',
          shortName: 'Con0',
          media: PortMedia.console,
          bandwidthBps: 9600,
          mac: MacAddress.zero,
        ),
      ],
    ),
    DeviceTemplate(
      id: 'cisco_2960',
      vendorId: 'cisco',
      displayName: 'Catalyst 2960',
      category: 'Switches',
      role: DeviceRole.l2Switch,
      description: '24-port FastEthernet + 2-port GigabitEthernet Layer-2 Switch',
      defaultPorts: _switchPorts(),
    ),
    DeviceTemplate(
      id: 'cisco_3560',
      vendorId: 'cisco',
      displayName: 'Catalyst 3560',
      category: 'Switches',
      role: DeviceRole.l3Switch,
      description: '24-port FastEthernet + 2-port GigabitEthernet Layer-3 Multilayer Switch',
      defaultPorts: _switchPorts(),
    ),
    const DeviceTemplate(
      id: 'generic_pc',
      vendorId: 'cisco',
      displayName: 'PC',
      category: 'End Devices',
      role: DeviceRole.pc,
      description: 'End-host workstation with FastEthernet0 and RS232 Console port',
      defaultPorts: [
        PortSpec(
          name: 'FastEthernet0',
          shortName: 'Fa0',
          media: PortMedia.copper,
          bandwidthBps: 100000000,
          mac: MacAddress.zero,
        ),
        PortSpec(
          name: 'RS232',
          shortName: 'RS232',
          media: PortMedia.console,
          bandwidthBps: 9600,
          mac: MacAddress.zero,
        ),
      ],
    ),
    const DeviceTemplate(
      id: 'generic_server',
      vendorId: 'cisco',
      displayName: 'Server',
      category: 'End Devices',
      role: DeviceRole.server,
      description: 'Network server with DHCP, DNS, and HTTP services',
      defaultPorts: [
        PortSpec(
          name: 'FastEthernet0',
          shortName: 'Fa0',
          media: PortMedia.copper,
          bandwidthBps: 100000000,
          mac: MacAddress.zero,
        ),
      ],
    ),
    DeviceTemplate(
      id: 'generic_hub',
      vendorId: 'cisco',
      displayName: 'Hub',
      category: 'Hubs',
      role: DeviceRole.hub,
      description: '6-port Layer-1 Ethernet repeater hub',
      defaultPorts: [
        for (var i = 0; i < 6; i++)
          PortSpec(
            name: 'FastEthernet$i',
            shortName: 'Fa$i',
            media: PortMedia.copper,
            bandwidthBps: 100000000,
            mac: MacAddress.zero,
          ),
      ],
    ),
  ];

  @override
  List<DeviceTemplate> get deviceTemplates => _templates;

  @override
  DeviceNode instantiate(
    String templateId, {
    required String id,
    required String displayName,
    required double x,
    required double y,
  }) {
    final tmpl = _templates.firstWhere(
      (t) => t.id == templateId,
      orElse: () => throw ArgumentError('Unknown Cisco templateId: $templateId'),
    );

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

    final isRouter = tmpl.role == DeviceRole.router;
    final isSwitch =
        tmpl.role == DeviceRole.l2Switch || tmpl.role == DeviceRole.l3Switch;
    final isHost = tmpl.role == DeviceRole.pc || tmpl.role == DeviceRole.server;

    final interfaces = <String, InterfaceConfig>{};
    for (final p in ports) {
      if (p.media == PortMedia.console) continue;
      interfaces[p.name] = InterfaceConfig(
        name: p.name,
        adminUp: !isRouter, // Routers start shutdown; switches/hosts/hubs start up.
        mode: isSwitch ? SwitchportMode.dynamicAuto : SwitchportMode.access,
      );
    }
    if (isSwitch) {
      interfaces['Vlan1'] = InterfaceConfig(name: 'Vlan1', adminUp: false);
    }

    final defaultHostname = switch (tmpl.role) {
      DeviceRole.router => 'Router',
      DeviceRole.l2Switch || DeviceRole.l3Switch => 'Switch',
      _ => displayName,
    };

    final factoryConfig = DeviceConfig(
      hostname: defaultHostname,
      ipRouting: isRouter, // Catalyst 3560 starts with ipRouting=false until `ip routing`.
      interfaces: interfaces,
      host: isHost ? HostIpConfig() : null,
      services: tmpl.role == DeviceRole.server ? ServerServicesConfig() : null,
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
  ) {
    if (_cliDialectFactory != null) {
      return _cliDialectFactory(device, topology, engine);
    }
    if (device.role == DeviceRole.router ||
        device.role == DeviceRole.l2Switch ||
        device.role == DeviceRole.l3Switch) {
      return CiscoIosDialect(
        device: device,
        topology: topology,
        engine: engine,
      );
    }
    return null;
  }

  @override
  String renderRunningConfig(DeviceNode device) =>
      CiscoRunningConfigRenderer.render(device);
}

typedef CliDialectFactory = CliDialect? Function(
  DeviceNode device,
  Topology topology,
  SimulationEngine engine,
);
