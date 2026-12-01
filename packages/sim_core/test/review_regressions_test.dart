import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

DeviceNode _makeDev(
  String id,
  DeviceRole role,
  List<PortSpec> ports, {
  bool adminUp = true,
}) {
  final cfg = DeviceConfig(
    hostname: id.toUpperCase(),
    ipRouting: role == DeviceRole.router || role == DeviceRole.l3Switch,
    host: (role == DeviceRole.pc || role == DeviceRole.server) ? HostIpConfig() : null,
    interfaces: {
      for (final p in ports)
        if (p.media != PortMedia.console)
          p.name: InterfaceConfig(name: p.name, adminUp: adminUp),
    },
  );
  return DeviceNode(
    id: id,
    vendorId: 'test',
    modelId: role.name,
    role: role,
    displayName: id,
    x: 0,
    y: 0,
    ports: ports,
    factoryConfig: cfg.copy(),
    config: cfg,
  );
}

PortSpec _copper(String devId, String name) => PortSpec(
      name: name,
      shortName: name,
      media: PortMedia.copper,
      bandwidthBps: 100000000,
      mac: MacAddress.forPort(devId, name),
    );

PortSpec _serial(String devId, String name) => PortSpec(
      name: name,
      shortName: name,
      media: PortMedia.serial,
      bandwidthBps: 1544000,
      mac: MacAddress.forPort(devId, name),
    );

void main() {
  test('connecting_new_link_after_apt_json_load_never_overwrites_existing_links', () {
    final topo = Topology();
    final pc1 = _makeDev('pc1', DeviceRole.pc, [_copper('pc1', 'FastEthernet0')]);
    final pc2 = _makeDev('pc2', DeviceRole.pc, [_copper('pc2', 'FastEthernet0')]);
    final pc3 = _makeDev('pc3', DeviceRole.pc, [_copper('pc3', 'FastEthernet0')]);
    final sw = _makeDev('sw0', DeviceRole.l2Switch, [
      _copper('sw0', 'FastEthernet0/1'),
      _copper('sw0', 'FastEthernet0/2'),
      _copper('sw0', 'FastEthernet0/3'),
    ]);
    topo
      ..addDevice(pc1)
      ..addDevice(pc2)
      ..addDevice(pc3)
      ..addDevice(sw)
      ..connect(const PortRef('pc1', 'FastEthernet0'), const PortRef('sw0', 'FastEthernet0/1'), CableType.copperStraight)
      ..connect(const PortRef('pc2', 'FastEthernet0'), const PortRef('sw0', 'FastEthernet0/2'), CableType.copperStraight);

    final encoded = AptJsonSerializer.encode(AptDocument(title: 'Test', topology: topo));
    final decoded = AptJsonSerializer.decode(
      encoded,
      deviceFactory: (m) {
        final id = m['id']! as String;
        if (id == 'sw0') {
          return _makeDev(id, DeviceRole.l2Switch, [
            _copper(id, 'FastEthernet0/1'),
            _copper(id, 'FastEthernet0/2'),
            _copper(id, 'FastEthernet0/3'),
          ]);
        }
        return _makeDev(id, DeviceRole.pc, [_copper(id, 'FastEthernet0')]);
      },
    );
    expect(decoded.topology.links.length, 2);

    // Connect a third cable after load — must NOT overwrite lnk_1!
    final added = decoded.topology.connect(
      const PortRef('pc3', 'FastEthernet0'),
      const PortRef('sw0', 'FastEthernet0/3'),
      CableType.copperStraight,
    );
    expect(decoded.topology.links.length, 3);
    expect(added.id, 'lnk_3');
  });

  test('ipv4_frames_preserve_ipv4_and_upper_layer_sections_without_collision', () {
    final icmpFrame = EthernetFrame(
      srcMac: MacAddress.forPort('pc0', 'FastEthernet0'),
      dstMac: MacAddress.forPort('pc1', 'FastEthernet0'),
      etherType: 0x0800,
      payload: Ipv4Packet(
        srcIp: Ipv4Address.parse('10.0.0.1'),
        dstIp: Ipv4Address.parse('10.0.0.2'),
        ttl: 128,
        protocol: 1,
        payload: const IcmpPacket(type: IcmpPacket.typeEchoRequest, identifier: 1, sequence: 1),
      ),
    );
    final sections = icmpFrame.toSectionedHeaderFields();
    expect(sections.keys, containsAll(['Ethernet II', 'IPv4', 'ICMP']));
    expect(sections['IPv4']!['Source IP'], '10.0.0.1');
    expect(sections['IPv4']!['Destination IP'], '10.0.0.2');
    expect(sections['IPv4']!['TTL'], '128');
    expect(sections['ICMP']!['ICMP Type'], contains('Echo Request'));

    final dhcpFrame = EthernetFrame(
      srcMac: MacAddress.forPort('pc0', 'FastEthernet0'),
      dstMac: MacAddress.broadcast,
      etherType: 0x0800,
      payload: Ipv4Packet(
        srcIp: Ipv4Address.zero,
        dstIp: Ipv4Address.broadcast,
        ttl: 128,
        protocol: 17,
        payload: UdpDatagram(
          srcPort: 68,
          dstPort: 67,
          payload: DhcpPacket(
            messageType: DhcpMessageType.discover,
            xid: 42,
            clientMac: MacAddress.forPort('pc0', 'FastEthernet0'),
          ),
        ),
      ),
    );
    final dhcpSections = dhcpFrame.toSectionedHeaderFields();
    expect(dhcpSections.keys, containsAll(['Ethernet II', 'IPv4', 'UDP', 'DHCP']));
  });

  test('router_forwarding_records_hdlc_on_serial_egress_and_drops_on_cold_arp_miss', () {
    final topo = Topology();
    final pc0 = _makeDev('pc0', DeviceRole.pc, [_copper('pc0', 'FastEthernet0')]);
    final r0 = _makeDev('r0', DeviceRole.router, [
      _copper('r0', 'GigabitEthernet0/0'),
      _serial('r0', 'Serial0/0/0'),
    ]);
    final r1 = _makeDev('r1', DeviceRole.router, [
      _serial('r1', 'Serial0/0/0'),
      _copper('r1', 'GigabitEthernet0/0'),
    ]);
    final pc1 = _makeDev('pc1', DeviceRole.pc, [_copper('pc1', 'FastEthernet0')]);

    pc0.config.interfaces['FastEthernet0']!
      ..ip = Ipv4Address.parse('10.0.1.10')
      ..mask = SubnetMask.fromPrefixLength(24);
    pc0.config.host!.gateway = Ipv4Address.parse('10.0.1.1');
    r0.config.interfaces['GigabitEthernet0/0']!
      ..ip = Ipv4Address.parse('10.0.1.1')
      ..mask = SubnetMask.fromPrefixLength(24);
    r0.config.interfaces['Serial0/0/0']!
      ..ip = Ipv4Address.parse('10.0.12.1')
      ..mask = SubnetMask.fromPrefixLength(30)
      ..clockRate = 64000;
    r0.config.staticRoutes.add(
      StaticRoute(
        network: Ipv4Address.parse('10.0.2.0'),
        mask: SubnetMask.fromPrefixLength(24),
        nextHop: Ipv4Address.parse('10.0.12.2'),
      ),
    );
    r1.config.interfaces['Serial0/0/0']!
      ..ip = Ipv4Address.parse('10.0.12.2')
      ..mask = SubnetMask.fromPrefixLength(30);
    r1.config.interfaces['GigabitEthernet0/0']!
      ..ip = Ipv4Address.parse('10.0.2.1')
      ..mask = SubnetMask.fromPrefixLength(24);
    r1.config.staticRoutes.add(
      StaticRoute(
        network: Ipv4Address.parse('10.0.1.0'),
        mask: SubnetMask.fromPrefixLength(24),
        nextHop: Ipv4Address.parse('10.0.12.1'),
      ),
    );
    pc1.config.interfaces['FastEthernet0']!
      ..ip = Ipv4Address.parse('10.0.2.10')
      ..mask = SubnetMask.fromPrefixLength(24);
    pc1.config.host!.gateway = Ipv4Address.parse('10.0.2.1');

    topo
      ..addDevice(pc0)
      ..addDevice(r0)
      ..addDevice(r1)
      ..addDevice(pc1)
      ..connect(const PortRef('pc0', 'FastEthernet0'), const PortRef('r0', 'GigabitEthernet0/0'), CableType.copperCross)
      ..connect(const PortRef('r0', 'Serial0/0/0'), const PortRef('r1', 'Serial0/0/0'), CableType.serialDce)
      ..connect(const PortRef('r1', 'GigabitEthernet0/0'), const PortRef('pc1', 'FastEthernet0'), CableType.copperCross);

    final engine = SimulationEngine(topo);
    engine.mode = SimMode.simulation;
    engine.startPing('pc0', Ipv4Address.parse('10.0.2.10'), count: 1);
    for (var i = 0; i < 15; i++) {
      if (engine.stepForward().isEmpty) break;
    }

    // r0 forwarded Ethernet -> Serial: outboundFrame must be HdlcFrame!
    final r0Fwd = engine.historyLog.firstWhere(
      (e) => e.atDeviceId == 'r0' && e.protocol == ProtocolType.icmp && !e.dropped,
    );
    expect(r0Fwd.outboundFrame, isA<HdlcFrame>());

    // r1 forwarded Serial -> Ethernet with cold ARP for pc1: must record dropped with null outboundFrame!
    final r1ColdDrop = engine.historyLog.firstWhere(
      (e) => e.atDeviceId == 'r1' && e.protocol == ProtocolType.icmp,
    );
    expect(r1ColdDrop.dropped, isTrue);
    expect(r1ColdDrop.outboundFrame, isNull);
  });

  test('powerCycleAll_preserves_pc_and_server_config_while_reloading_routers', () {
    final topo = Topology();
    final pc = _makeDev('pc0', DeviceRole.pc, [_copper('pc0', 'FastEthernet0')]);
    final rtr = _makeDev('r0', DeviceRole.router, [_copper('r0', 'GigabitEthernet0/0')]);
    pc.config.interfaces['FastEthernet0']!
      ..ip = Ipv4Address.parse('192.168.1.10')
      ..mask = SubnetMask.fromPrefixLength(24);
    pc.config.host!.gateway = Ipv4Address.parse('192.168.1.1');
    rtr.config.hostname = 'UnsavedRtr';
    topo
      ..addDevice(pc)
      ..addDevice(rtr);

    final engine = SimulationEngine(topo);
    engine.powerCycleAll();
    expect(pc.config.interfaces['FastEthernet0']!.ip.toString(), '192.168.1.10');
    expect(pc.config.host!.gateway.toString(), '192.168.1.1');
    expect(rtr.config.hostname, 'R0'); // reverted to factoryConfig since startupConfig == null
  });

  test('dtp_negotiated_trunk_reverts_to_access_on_disconnect_or_nonegotiate', () {
    final topo = Topology();
    final sw1 = _makeDev('sw1', DeviceRole.l2Switch, [_copper('sw1', 'GigabitEthernet0/1')]);
    final sw2 = _makeDev('sw2', DeviceRole.l2Switch, [_copper('sw2', 'GigabitEthernet0/1')]);
    sw1.config.interfaces['GigabitEthernet0/1']!.mode = SwitchportMode.dynamicDesirable;
    sw2.config.interfaces['GigabitEthernet0/1']!.mode = SwitchportMode.dynamicAuto;
    topo
      ..addDevice(sw1)
      ..addDevice(sw2);
    final link = topo.connect(
      const PortRef('sw1', 'GigabitEthernet0/1'),
      const PortRef('sw2', 'GigabitEthernet0/1'),
      CableType.copperCross,
    );
    final engine = SimulationEngine(topo);
    engine.fastForward(1000);
    expect(sw2.runtime.portState('GigabitEthernet0/1').switchMode, OperationalSwitchMode.trunk);

    topo.disconnect(link.id);
    expect(sw2.runtime.portState('GigabitEthernet0/1').switchMode, OperationalSwitchMode.access);
  });

  test('traceroute_stops_immediately_on_icmp_destination_unreachable', () {
    final topo = Topology();
    final pc0 = _makeDev('pc0', DeviceRole.pc, [_copper('pc0', 'FastEthernet0')]);
    final r0 = _makeDev('r0', DeviceRole.router, [_copper('r0', 'GigabitEthernet0/0')]);
    pc0.config.interfaces['FastEthernet0']!
      ..ip = Ipv4Address.parse('10.0.1.10')
      ..mask = SubnetMask.fromPrefixLength(24);
    pc0.config.host!.gateway = Ipv4Address.parse('10.0.1.1');
    r0.config.interfaces['GigabitEthernet0/0']!
      ..ip = Ipv4Address.parse('10.0.1.1')
      ..mask = SubnetMask.fromPrefixLength(24);
    topo
      ..addDevice(pc0)
      ..addDevice(r0)
      ..connect(const PortRef('pc0', 'FastEthernet0'), const PortRef('r0', 'GigabitEthernet0/0'), CableType.copperCross);

    final engine = SimulationEngine(topo);
    final trace = engine.startTraceroute('pc0', Ipv4Address.parse('172.16.99.99'));
    engine.runUntil(() => trace.isDone, maxMs: 10000);
    expect(trace.isDone, isTrue);
    expect(trace.result.reachedDestination, isFalse);
    // Hop 1 triggers TTL=0 Time Exceeded at r0; Hop 2 (TTL=2) hits No Route -> Dest Unreachable and stops immediately (NOT 30 hops)!
    expect(trace.result.hops.length, 2);
    expect(trace.result.hops.last.responderIp.toString(), '10.0.1.1');
  });

  test('stepBackward_steps_back_an_entire_timestamp_batch', () {
    final topo = Topology();
    final pc0 = _makeDev('pc0', DeviceRole.pc, [_copper('pc0', 'FastEthernet0')]);
    topo.addDevice(pc0);
    final engine = SimulationEngine(topo);
    engine.mode = SimMode.simulation;
    // Record two events at timestamp 10 and two events at timestamp 20.
    engine.fastForward(10);
    engine.recordTestEvent(ProtocolType.icmp, 'pc0', 'pc0');
    engine.recordTestEvent(ProtocolType.icmp, 'pc0', 'pc0');
    engine.fastForward(10);
    engine.recordTestEvent(ProtocolType.icmp, 'pc0', 'pc0');
    engine.recordTestEvent(ProtocolType.icmp, 'pc0', 'pc0');

    expect(engine.cursorIndex, 3);
    expect(engine.stepBackward(), 1); // jumped back over both ts=20 events!
    final replayed = engine.stepForward();
    expect(replayed.length, 2); // replays full ts=20 batch!
    expect(engine.cursorIndex, 3);
  });
}
