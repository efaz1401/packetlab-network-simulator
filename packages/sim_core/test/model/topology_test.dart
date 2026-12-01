import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

void main() {
  DeviceNode makeRouter(String id) {
    final ports = [
      PortSpec(name: 'GigabitEthernet0/0', shortName: 'Gig0/0', media: PortMedia.copper, bandwidthBps: 1000000000, mac: MacAddress.forPort(id, 'GigabitEthernet0/0')),
      PortSpec(name: 'GigabitEthernet0/1', shortName: 'Gig0/1', media: PortMedia.copper, bandwidthBps: 1000000000, mac: MacAddress.forPort(id, 'GigabitEthernet0/1')),
      PortSpec(name: 'Serial0/0/0', shortName: 'Se0/0/0', media: PortMedia.serial, bandwidthBps: 1544000, mac: MacAddress.forPort(id, 'Serial0/0/0')),
    ];
    final cfg = DeviceConfig(
      hostname: id,
      ipRouting: true,
      interfaces: {for (final p in ports) p.name: InterfaceConfig(name: p.name, adminUp: false)},
    );
    return DeviceNode(id: id, vendorId: 'cisco', modelId: '1941', role: DeviceRole.router, displayName: id, x: 0, y: 0, ports: ports, factoryConfig: cfg);
  }

  DeviceNode makeSwitch(String id) {
    final ports = [
      PortSpec(name: 'FastEthernet0/1', shortName: 'Fa0/1', media: PortMedia.copper, bandwidthBps: 100000000, mac: MacAddress.forPort(id, 'FastEthernet0/1')),
      PortSpec(name: 'FastEthernet0/2', shortName: 'Fa0/2', media: PortMedia.copper, bandwidthBps: 100000000, mac: MacAddress.forPort(id, 'FastEthernet0/2')),
    ];
    final cfg = DeviceConfig(
      hostname: id,
      ipRouting: false,
      interfaces: {for (final p in ports) p.name: InterfaceConfig(name: p.name, adminUp: true)},
    );
    return DeviceNode(id: id, vendorId: 'cisco', modelId: '2960', role: DeviceRole.l2Switch, displayName: id, x: 0, y: 0, ports: ports, factoryConfig: cfg);
  }

  test('auto-choose picks straight vs cross-over, enforces single link per port, and computes link lights', () {
    final topo = Topology();
    final r0 = makeRouter('r0');
    final sw0 = makeSwitch('sw0');
    final sw1 = makeSwitch('sw1');
    topo..addDevice(r0)..addDevice(sw0)..addDevice(sw1);
    final l1 = topo.connect(const PortRef('r0', 'GigabitEthernet0/0'), const PortRef('sw0', 'FastEthernet0/1'), CableType.autoChoose);
    final l2 = topo.connect(const PortRef('sw0', 'FastEthernet0/2'), const PortRef('sw1', 'FastEthernet0/1'), CableType.autoChoose);
    expect(l1.cable, CableType.copperStraight);
    expect(l2.cable, CableType.copperCross);
    expect(topo.linkLight(const PortRef('r0', 'GigabitEthernet0/0')), LinkLight.down);

    r0.config.interfaces['GigabitEthernet0/0']!.adminUp = true;
    topo.recomputeLinkStates();
    expect(topo.linkLight(const PortRef('r0', 'GigabitEthernet0/0')), LinkLight.up);
    expect(
      () => topo.connect(const PortRef('r0', 'GigabitEthernet0/0'), const PortRef('sw1', 'FastEthernet0/2'), CableType.autoChoose),
      throwsStateError,
    );
  });

  test('serial DCE requires clockRate for lineProtocolUp', () {
    final topo = Topology();
    final r0 = makeRouter('r0');
    final r1 = makeRouter('r1');
    r0.config.interfaces['Serial0/0/0']!.adminUp = true;
    r1.config.interfaces['Serial0/0/0']!.adminUp = true;
    topo..addDevice(r0)..addDevice(r1);
    topo.connect(const PortRef('r0', 'Serial0/0/0'), const PortRef('r1', 'Serial0/0/0'), CableType.serialDce);
    expect(topo.linkLight(const PortRef('r0', 'Serial0/0/0')), LinkLight.down);

    r0.config.interfaces['Serial0/0/0']!.clockRate = 64000;
    topo.recomputeLinkStates();
    expect(topo.linkLight(const PortRef('r0', 'Serial0/0/0')), LinkLight.up);
    expect(topo.linkLight(const PortRef('r1', 'Serial0/0/0')), LinkLight.up);
  });

  test('DeviceNode saveStartup and reload restore startupConfig and clear runtime', () {
    final r0 = makeRouter('r0');
    r0.config.hostname = 'SAVED';
    r0.saveStartup();
    r0.config.hostname = 'UNSAVED';
    r0.runtime.ports['GigabitEthernet0/0'] = OperationalPortState(rxPackets: 7);
    r0.reload();
    expect(r0.config.hostname, 'SAVED');
    expect(r0.runtime.ports, isEmpty);
  });
}
