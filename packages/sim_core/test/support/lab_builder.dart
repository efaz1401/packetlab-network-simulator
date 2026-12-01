import 'package:sim_core/sim_core.dart';

/// Shared pure-Dart test topology builder used across `sim_core` tests.
final class LabBuilder {
  final Topology _topo = Topology();
  final List<({PortRef a, PortRef b, CableType cable})> _pendingLinks = [];

  static (Ipv4Address, SubnetMask) parseCidr(String cidr) {
    final parts = cidr.split('/');
    return (Ipv4Address.parse(parts[0]), SubnetMask.fromPrefixLength(int.parse(parts[1])));
  }

  LabBuilder pc(String id, {String? ip, String? gateway, String? dns, bool dhcp = false}) {
    final ports = [
      PortSpec(name: 'FastEthernet0', shortName: 'Fa0', media: PortMedia.copper, bandwidthBps: 100000000, mac: MacAddress.forPort(id, 'FastEthernet0')),
      PortSpec(name: 'RS232', shortName: 'RS232', media: PortMedia.console, bandwidthBps: 9600, mac: MacAddress.forPort(id, 'RS232')),
    ];
    final iface = InterfaceConfig(name: 'FastEthernet0', adminUp: true);
    if (ip != null) {
      final (addr, mask) = parseCidr(ip);
      iface..ip = addr..mask = mask;
    }
    final cfg = DeviceConfig(
      hostname: id,
      host: HostIpConfig(
        dhcp: dhcp,
        gateway: gateway == null ? null : Ipv4Address.parse(gateway),
        dns: dns == null ? null : Ipv4Address.parse(dns),
      ),
      interfaces: {'FastEthernet0': iface},
    );
    _topo.addDevice(DeviceNode(id: id, vendorId: 'cisco', modelId: 'generic_pc', role: DeviceRole.pc, displayName: id, x: 0, y: 0, ports: ports, factoryConfig: cfg));
    return this;
  }

  LabBuilder server(String id, {String? ip, String? gateway, String? dns}) {
    final ports = [
      PortSpec(name: 'FastEthernet0', shortName: 'Fa0', media: PortMedia.copper, bandwidthBps: 100000000, mac: MacAddress.forPort(id, 'FastEthernet0')),
    ];
    final iface = InterfaceConfig(name: 'FastEthernet0', adminUp: true);
    if (ip != null) {
      final (addr, mask) = parseCidr(ip);
      iface..ip = addr..mask = mask;
    }
    final cfg = DeviceConfig(
      hostname: id,
      host: HostIpConfig(
        gateway: gateway == null ? null : Ipv4Address.parse(gateway),
        dns: dns == null ? null : Ipv4Address.parse(dns),
      ),
      services: ServerServicesConfig(),
      interfaces: {'FastEthernet0': iface},
    );
    _topo.addDevice(DeviceNode(id: id, vendorId: 'cisco', modelId: 'generic_server', role: DeviceRole.server, displayName: id, x: 0, y: 0, ports: ports, factoryConfig: cfg));
    return this;
  }

  LabBuilder hub(String id) {
    final ports = [
      for (var i = 0; i < 6; i++)
        PortSpec(name: 'FastEthernet$i', shortName: 'Fa$i', media: PortMedia.copper, bandwidthBps: 100000000, mac: MacAddress.forPort(id, 'FastEthernet$i')),
    ];
    final cfg = DeviceConfig(
      hostname: id,
      interfaces: {for (final p in ports) p.name: InterfaceConfig(name: p.name, adminUp: true)},
    );
    _topo.addDevice(DeviceNode(id: id, vendorId: 'cisco', modelId: 'generic_hub', role: DeviceRole.hub, displayName: id, x: 0, y: 0, ports: ports, factoryConfig: cfg));
    return this;
  }

  LabBuilder switch_(String id, {bool l3 = false, Map<int, String>? vlans, int stpPriority = 32768}) {
    final ports = [
      for (var i = 1; i <= 24; i++)
        PortSpec(name: 'FastEthernet0/$i', shortName: 'Fa0/$i', media: PortMedia.copper, bandwidthBps: 100000000, mac: MacAddress.forPort(id, 'FastEthernet0/$i')),
      for (var i = 1; i <= 2; i++)
        PortSpec(name: 'GigabitEthernet0/$i', shortName: 'Gig0/$i', media: PortMedia.copper, bandwidthBps: 1000000000, mac: MacAddress.forPort(id, 'GigabitEthernet0/$i')),
      PortSpec(name: 'Console0', shortName: 'Con0', media: PortMedia.console, bandwidthBps: 9600, mac: MacAddress.forPort(id, 'Console0')),
    ];
    final cfg = DeviceConfig(
      hostname: id,
      ipRouting: l3,
      vlans: vlans ?? {1: 'default'},
      stpPriority: stpPriority,
      interfaces: {
        for (final p in ports)
          if (p.media != PortMedia.console) p.name: InterfaceConfig(name: p.name, adminUp: true),
      },
    );
    _topo.addDevice(DeviceNode(
      id: id,
      vendorId: 'cisco',
      modelId: l3 ? 'cisco_3560' : 'cisco_2960',
      role: l3 ? DeviceRole.l3Switch : DeviceRole.l2Switch,
      displayName: id,
      x: 0,
      y: 0,
      ports: ports,
      factoryConfig: cfg,
    ));
    return this;
  }

  LabBuilder router(
    String id, {
    Map<String, String?> ifaces = const {},
    Map<String, int> clockRates = const {},
  }) {
    final ports = [
      PortSpec(name: 'GigabitEthernet0/0', shortName: 'Gig0/0', media: PortMedia.copper, bandwidthBps: 1000000000, mac: MacAddress.forPort(id, 'GigabitEthernet0/0')),
      PortSpec(name: 'GigabitEthernet0/1', shortName: 'Gig0/1', media: PortMedia.copper, bandwidthBps: 1000000000, mac: MacAddress.forPort(id, 'GigabitEthernet0/1')),
      PortSpec(name: 'Serial0/0/0', shortName: 'Se0/0/0', media: PortMedia.serial, bandwidthBps: 1544000, mac: MacAddress.forPort(id, 'Serial0/0/0')),
      PortSpec(name: 'Serial0/0/1', shortName: 'Se0/0/1', media: PortMedia.serial, bandwidthBps: 1544000, mac: MacAddress.forPort(id, 'Serial0/0/1')),
      PortSpec(name: 'Console0', shortName: 'Con0', media: PortMedia.console, bandwidthBps: 9600, mac: MacAddress.forPort(id, 'Console0')),
    ];
    final cfgIfaces = <String, InterfaceConfig>{
      for (final p in ports)
        if (p.media != PortMedia.console) p.name: InterfaceConfig(name: p.name, adminUp: false),
    };
    for (final e in ifaces.entries) {
      final ic = cfgIfaces.putIfAbsent(e.key, () => InterfaceConfig(name: e.key, adminUp: true));
      ic.adminUp = true;
      if (e.value != null) {
        final (addr, mask) = parseCidr(e.value!);
        ic..ip = addr..mask = mask;
      }
    }
    for (final e in clockRates.entries) {
      cfgIfaces[e.key]?.clockRate = e.value;
    }
    final cfg = DeviceConfig(hostname: id, ipRouting: true, interfaces: cfgIfaces);
    _topo.addDevice(DeviceNode(id: id, vendorId: 'cisco', modelId: 'cisco_1941', role: DeviceRole.router, displayName: id, x: 0, y: 0, ports: ports, factoryConfig: cfg));
    return this;
  }

  LabBuilder route(String routerId, String netCidr, {String? via, String? exitInterface, int ad = 1}) {
    final (net, mask) = parseCidr(netCidr);
    _topo.devices[routerId]!.config.staticRoutes.add(
      StaticRoute(
        network: net,
        mask: mask,
        nextHop: via == null ? null : Ipv4Address.parse(via),
        exitInterface: exitInterface,
        ad: ad,
      ),
    );
    return this;
  }

  LabBuilder link(String a, String b, {CableType cable = CableType.autoChoose}) {
    _pendingLinks.add((a: PortRef.parse(a), b: PortRef.parse(b), cable: cable));
    return this;
  }

  static DeviceNode reconstructDevice(Map<String, Object?> json) {
    final id = json['id']! as String;
    final modelId = (json['modelId'] as String?) ?? 'generic_pc';
    final displayName = (json['displayName'] as String?) ?? id;
    final x = ((json['x'] as num?) ?? 0).toDouble();
    final y = ((json['y'] as num?) ?? 0).toDouble();
    final builder = LabBuilder();
    switch (modelId) {
      case 'cisco_1941':
      case 'cisco_2911':
        builder.router(id);
      case 'cisco_2960':
        builder.switch_(id);
      case 'cisco_3560':
        builder.switch_(id, l3: true);
      case 'generic_server':
        builder.server(id);
      case 'generic_hub':
        builder.hub(id);
      default:
        builder.pc(id);
    }
    final dev = builder._topo.devices[id]!;
    dev
      ..displayName = displayName
      ..x = x
      ..y = y;
    return dev;
  }

  Lab build() {
    for (final l in _pendingLinks) {
      _topo.connect(l.a, l.b, l.cable);
    }
    _topo.recomputeLinkStates();
    final engine = SimulationEngine(_topo);
    return Lab(_topo, engine);
  }
}

final class Lab {
  final Topology topology;
  final SimulationEngine engine;

  Lab(this.topology, this.engine);

  DeviceNode dev(String id) => topology.devices[id]!;
}
