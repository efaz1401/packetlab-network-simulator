import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

void main() {
  DeviceNode makeHub(String id) {
    final ports = [
      for (var i = 0; i < 6; i++)
        PortSpec(
          name: 'FastEthernet$i',
          shortName: 'Fa$i',
          media: PortMedia.copper,
          bandwidthBps: 100000000,
          mac: MacAddress.forPort(id, 'FastEthernet$i'),
        ),
    ];
    final cfg = DeviceConfig(
      hostname: id,
      interfaces: {for (final p in ports) p.name: InterfaceConfig(name: p.name, adminUp: true)},
    );
    return DeviceNode(id: id, vendorId: 'cisco', modelId: 'generic_hub', role: DeviceRole.hub, displayName: id, x: 0, y: 0, ports: ports, factoryConfig: cfg);
  }

  DeviceNode makePc(String id, String ipCidr) {
    final parts = ipCidr.split('/');
    final ports = [
      PortSpec(name: 'FastEthernet0', shortName: 'Fa0', media: PortMedia.copper, bandwidthBps: 100000000, mac: MacAddress.forPort(id, 'FastEthernet0')),
    ];
    final cfg = DeviceConfig(
      hostname: id,
      host: HostIpConfig(),
      interfaces: {
        'FastEthernet0': InterfaceConfig(
          name: 'FastEthernet0',
          adminUp: true,
          ip: Ipv4Address.parse(parts[0]),
          mask: SubnetMask.fromPrefixLength(int.parse(parts[1])),
        ),
      },
    );
    return DeviceNode(id: id, vendorId: 'cisco', modelId: 'generic_pc', role: DeviceRole.pc, displayName: id, x: 0, y: 0, ports: ports, factoryConfig: cfg);
  }

  test('priority queue orders events deterministically and fastForward advances 30s', () {
    final engine = SimulationEngine(Topology());
    final seen = <String>[];
    engine.schedule(2000, () => seen.add('b'));
    engine.schedule(500, () => seen.add('a'));
    engine.schedule(35000, () => seen.add('c'));
    engine.fastForward(30000);
    expect(engine.clockMs, 30000);
    expect(seen, ['a', 'b']);
  });

  test('hub floods frame to all other up ports except ingress', () {
    final topo = Topology();
    final h0 = makeHub('h0');
    final pc0 = makePc('pc0', '10.0.0.1/24');
    final pc1 = makePc('pc1', '10.0.0.2/24');
    topo..addDevice(h0)..addDevice(pc0)..addDevice(pc1);
    topo.connect(const PortRef('pc0', 'FastEthernet0'), const PortRef('h0', 'FastEthernet0'), CableType.copperStraight);
    topo.connect(const PortRef('pc1', 'FastEthernet0'), const PortRef('h0', 'FastEthernet1'), CableType.copperStraight);

    final engine = SimulationEngine(topo);
    final frame = EthernetFrame(
      srcMac: pc0.macFor('FastEthernet0'),
      dstMac: MacAddress.broadcast,
      etherType: 0x0806,
      payload: const RawPayload('test'),
    );
    engine.transmit(pc0, 'FastEthernet0', frame);
    engine.tick(10);
    expect(pc1.runtime.portState('FastEthernet0').rxPackets, 1);
    expect(pc0.runtime.portState('FastEthernet0').rxPackets, 0);
  });

  test('hub_loop_trips_overload_guard', () {
    final topo = Topology();
    final h0 = makeHub('h0');
    final h1 = makeHub('h1');
    topo..addDevice(h0)..addDevice(h1);
    topo.connect(const PortRef('h0', 'FastEthernet0'), const PortRef('h1', 'FastEthernet0'), CableType.copperCross);
    topo.connect(const PortRef('h0', 'FastEthernet1'), const PortRef('h1', 'FastEthernet1'), CableType.copperCross);

    final engine = SimulationEngine(topo);
    final frame = EthernetFrame(
      srcMac: MacAddress.forPort('h0', 'FastEthernet0'),
      dstMac: MacAddress.broadcast,
      etherType: 0x0806,
      payload: const RawPayload('loop'),
    );
    engine.transmit(h0, 'FastEthernet0', frame);
    expect(() => engine.tick(6000), throwsA(isA<SimulationOverloadException>()));
  });
}
