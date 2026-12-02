import 'package:sim_core/sim_core.dart';
import 'package:test/test.dart';

import 'support/lab_builder.dart';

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

  test('two_router_cold_arp_dns_and_http_succeed_on_first_request', () {
    final lab = (LabBuilder()
          ..pc('pc0', ip: '10.0.1.10/24', gateway: '10.0.1.1', dns: '10.0.3.10')
          ..router('r1', ifaces: {
            'GigabitEthernet0/0': '10.0.1.1/24',
            'GigabitEthernet0/1': '10.0.12.1/30',
          })
          ..router('r2', ifaces: {
            'GigabitEthernet0/0': '10.0.12.2/30',
            'GigabitEthernet0/1': '10.0.3.1/24',
          })
          ..server('srv0', ip: '10.0.3.10/24', gateway: '10.0.3.1')
          ..route('r1', '10.0.3.0/24', via: '10.0.12.2')
          ..route('r2', '10.0.1.0/24', via: '10.0.12.1')
          ..link('pc0:FastEthernet0', 'r1:GigabitEthernet0/0')
          ..link('r1:GigabitEthernet0/1', 'r2:GigabitEthernet0/0')
          ..link('r2:GigabitEthernet0/1', 'srv0:FastEthernet0'))
        .build();

    lab.dev('srv0').config.services!
      ..dnsEnabled = true
      ..httpEnabled = true
      ..dnsRecords.add(
        DnsRecord(
          name: 'web.lab',
          type: DnsRecordType.a,
          value: '10.0.3.10',
        ),
      )
      ..httpPages['/index.html'] = '<h1>Cold Multi-Hop OK</h1>';

    // Confirm all 4 devices begin with completely empty ARP caches.
    for (final id in ['pc0', 'r1', 'r2', 'srv0']) {
      expect(lab.dev(id).runtime.arp, isEmpty);
    }

    final http = lab.engine.startHttpGet('pc0', 'http://web.lab/index.html');
    lab.engine.runUntil(() => http.isDone, maxMs: 12000);
    expect(http.isDone, isTrue);
    expect(http.response?.statusCode, 200);
    expect(http.response?.body, contains('Cold Multi-Hop OK'));
  });

  test('ospf_router_id_change_purges_old_self_lsa_from_lsdb', () {
    final lab = (LabBuilder()
          ..router('r1', ifaces: {
            'GigabitEthernet0/0': '10.0.12.1/30',
            'GigabitEthernet0/1': '192.168.1.1/24',
          })
          ..router('r2', ifaces: {
            'GigabitEthernet0/0': '10.0.12.2/30',
            'GigabitEthernet0/1': '192.168.2.1/24',
          })
          ..link('r1:GigabitEthernet0/0', 'r2:GigabitEthernet0/0'))
        .build();

    lab.dev('r1').config.ospf = OspfConfig(
      processId: 1,
      networks: [
        OspfNetworkStatement(
          network: Ipv4Address.parse('10.0.12.0'),
          wildcard: Ipv4Address.parse('0.0.0.3'),
          area: 0,
        ),
        OspfNetworkStatement(
          network: Ipv4Address.parse('192.168.1.0'),
          wildcard: Ipv4Address.parse('0.0.0.255'),
          area: 0,
        ),
      ],
    );
    lab.dev('r2').config.ospf = OspfConfig(
      processId: 1,
      networks: [
        OspfNetworkStatement(
          network: Ipv4Address.parse('10.0.12.0'),
          wildcard: Ipv4Address.parse('0.0.0.3'),
          area: 0,
        ),
        OspfNetworkStatement(
          network: Ipv4Address.parse('192.168.2.0'),
          wildcard: Ipv4Address.parse('0.0.0.255'),
          area: 0,
        ),
      ],
    );

    lab.engine.fastForward(15000);
    final oldR1Rid = Ipv4Address.parse('10.0.12.1');
    final r2Rid = Ipv4Address.parse('10.0.12.2');
    final newR1Rid = Ipv4Address.parse('1.1.1.1');
    expect(lab.dev('r1').runtime.ospf.electedRouterId, oldR1Rid);
    expect(lab.dev('r1').runtime.ospf.lsdb.containsKey(oldR1Rid), isTrue);

    lab.dev('r1').config.ospf!.routerId = newR1Rid;
    lab.engine.fastForward(15000);

    expect(lab.dev('r1').runtime.ospf.electedRouterId, newR1Rid);
    expect(lab.dev('r1').runtime.ospf.lsdb.containsKey(oldR1Rid), isFalse);
    expect(lab.dev('r1').runtime.ospf.lsdb.containsKey(newR1Rid), isTrue);
    expect(lab.dev('r1').runtime.ospf.lsdb.keys.toSet(), {
      newR1Rid,
      r2Rid,
    });
  });

  test('dhcp_pool_enforces_max_users_cap', () {
    final lab = (LabBuilder()
          ..pc('pc0', dhcp: true)
          ..pc('pc1', dhcp: true)
          ..pc('pc2', dhcp: true)
          ..server('srv0', ip: '192.168.10.5/24')
          ..switch_('sw0')
          ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
          ..link('pc1:FastEthernet0', 'sw0:FastEthernet0/2')
          ..link('pc2:FastEthernet0', 'sw0:FastEthernet0/3')
          ..link('srv0:FastEthernet0', 'sw0:FastEthernet0/4'))
        .build();

    lab.dev('srv0').config.services!.dhcpEnabled = true;
    lab.dev('srv0').config.dhcpPools.add(
      DhcpPoolConfig(
        name: 'CAP2',
        network: Ipv4Address.parse('192.168.10.0'),
        mask: SubnetMask.fromPrefixLength(24),
        defaultRouter: Ipv4Address.parse('192.168.10.1'),
        startIp: Ipv4Address.parse('192.168.10.10'),
        maxUsers: 2,
      ),
    );
    lab.engine.fastForward(35000);

    final j0 = lab.engine.startDhcpRenew('pc0', 'FastEthernet0');
    lab.engine.runUntil(() => j0.isDone, maxMs: 10000);
    final j1 = lab.engine.startDhcpRenew('pc1', 'FastEthernet0');
    lab.engine.runUntil(() => j1.isDone, maxMs: 10000);
    final j2 = lab.engine.startDhcpRenew('pc2', 'FastEthernet0');
    lab.engine.runUntil(() => j2.isDone, maxMs: 10000);

    expect(j0.succeeded, isTrue);
    expect(
      lab.dev('pc0').config.interfaces['FastEthernet0']!.ip.toString(),
      '192.168.10.10',
    );
    expect(j1.succeeded, isTrue);
    expect(
      lab.dev('pc1').config.interfaces['FastEthernet0']!.ip.toString(),
      '192.168.10.11',
    );
    expect(j2.succeeded, isFalse);
    expect(j2.assignedApipa, isTrue);
    expect(
      lab.dev('pc2').config.interfaces['FastEthernet0']!.ip!.isApipa,
      isTrue,
    );
  });

  test('duplicate_ip_on_same_lan_flags_conflict', () {
    final lab = (LabBuilder()
          ..pc('pc0', ip: '192.168.1.10/24')
          ..pc('pc1', ip: '192.168.1.10/24')
          ..switch_('sw0')
          ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
          ..link('pc1:FastEthernet0', 'sw0:FastEthernet0/2'))
        .build();
    lab.engine.fastForward(35000);

    final ping = lab.engine.startPing(
      'pc0',
      Ipv4Address.parse('192.168.1.10'),
      count: 1,
    );
    lab.engine.runUntil(() => ping.isDone, maxMs: 6000);

    expect(lab.dev('pc1').runtime.ipConflictWarning, isNotNull);
    expect(lab.dev('pc1').runtime.ipConflictWarning, contains('192.168.1.10'));
    expect(
      lab.dev('pc1').runtime.ipConflictWarning,
      contains(lab.dev('pc0').macFor('FastEthernet0').toCiscoString()),
    );

    expect(lab.dev('pc0').runtime.ipConflictWarning, isNotNull);
    expect(lab.dev('pc0').runtime.ipConflictWarning, contains('192.168.1.10'));
    expect(
      lab.dev('pc0').runtime.ipConflictWarning,
      contains(lab.dev('pc1').macFor('FastEthernet0').toCiscoString()),
    );
  });

  test('switch_does_not_emit_stp_dtp_cdp_events_toward_pc_or_server_in_simulation_mode', () {
    final lab = (LabBuilder()
          ..pc('pc0', ip: '10.0.0.1/24')
          ..switch_('sw0', stpPriority: 4096)
          ..switch_('sw1', stpPriority: 32768)
          ..server('srv0', ip: '10.0.0.2/24')
          ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
          ..link('sw0:GigabitEthernet0/1', 'sw1:GigabitEthernet0/1')
          ..link('sw1:FastEthernet0/1', 'srv0:FastEthernet0'))
        .build();

    lab.dev('sw0').config.interfaces['GigabitEthernet0/1']!.mode =
        SwitchportMode.dynamicDesirable;
    lab.engine.mode = SimMode.simulation;

    for (var i = 0; i < 40 && lab.engine.clockMs < 6000; i++) {
      if (lab.engine.stepForward().isEmpty) break;
    }

    expect(lab.engine.clockMs, greaterThanOrEqualTo(5001));
    const controlProtocols = {
      ProtocolType.stp,
      ProtocolType.dtp,
      ProtocolType.cdp,
    };
    for (final ev in lab.engine.historyLog) {
      if (!controlProtocols.contains(ev.protocol)) continue;
      expect(ev.atDeviceId, isNot('pc0'));
      expect(ev.atDeviceId, isNot('srv0'));
      for (final port in ev.egressPortNames) {
        final peer = lab.topology.findPeer(PortRef(ev.atDeviceId, port));
        expect(peer?.device.role, isNot(DeviceRole.pc));
        expect(peer?.device.role, isNot(DeviceRole.server));
      }
    }

    // SW0 <-> SW1 STP/DTP/CDP must still run and converge normally.
    expect(
      lab.engine.historyLog.where((e) => e.protocol == ProtocolType.stp),
      isNotEmpty,
    );
    expect(
      lab.engine.historyLog.where((e) => e.protocol == ProtocolType.dtp),
      isNotEmpty,
    );
    expect(
      lab.engine.historyLog.where((e) => e.protocol == ProtocolType.cdp),
      isNotEmpty,
    );
    expect(lab.dev('sw0').runtime.stp.isRootBridge, isTrue);
    expect(lab.dev('sw1').runtime.stp.isRootBridge, isFalse);
    expect(
      lab.dev('sw0').runtime.portState('GigabitEthernet0/1').switchMode,
      OperationalSwitchMode.trunk,
    );
    expect(
      lab.dev('sw1').runtime.portState('GigabitEthernet0/1').switchMode,
      OperationalSwitchMode.trunk,
    );
    expect(
      lab.dev('sw0').runtime.cdpNeighbors.map((n) => n.deviceId),
      contains('sw1'),
    );
    expect(
      lab.dev('sw1').runtime.cdpNeighbors.map((n) => n.deviceId),
      contains('sw0'),
    );

    // PC/Server access ports must still transition cleanly to STP Forwarding.
    lab.engine.fastForward(30000);
    expect(
      lab.dev('sw0').runtime.stp.portStates['FastEthernet0/1'],
      StpPortState.forwarding,
    );
    expect(
      lab.dev('sw1').runtime.stp.portStates['FastEthernet0/1'],
      StpPortState.forwarding,
    );
  });

  test('constant_delay_mode_produces_deterministic_uniform_hop_timestamps', () {
    List<int> runPingTimestamps({required bool constantDelay, required int seed}) {
      final topo = Topology();
      final pc0 = _makeDev('pc0', DeviceRole.pc, [_copper('pc0', 'FastEthernet0')]);
      final r0 = _makeDev('r0', DeviceRole.router, [
        _copper('r0', 'GigabitEthernet0/0'),
        _copper('r0', 'GigabitEthernet0/1'),
      ]);
      final pc1 = _makeDev('pc1', DeviceRole.pc, [_copper('pc1', 'FastEthernet0')]);

      pc0.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse('10.0.1.10')
        ..mask = SubnetMask.fromPrefixLength(24);
      pc0.config.host!.gateway = Ipv4Address.parse('10.0.1.1');
      r0.config.interfaces['GigabitEthernet0/0']!
        ..ip = Ipv4Address.parse('10.0.1.1')
        ..mask = SubnetMask.fromPrefixLength(24);
      r0.config.interfaces['GigabitEthernet0/1']!
        ..ip = Ipv4Address.parse('10.0.2.1')
        ..mask = SubnetMask.fromPrefixLength(24);
      pc1.config.interfaces['FastEthernet0']!
        ..ip = Ipv4Address.parse('10.0.2.10')
        ..mask = SubnetMask.fromPrefixLength(24);
      pc1.config.host!.gateway = Ipv4Address.parse('10.0.2.1');

      topo
        ..addDevice(pc0)
        ..addDevice(r0)
        ..addDevice(pc1)
        ..connect(
          const PortRef('pc0', 'FastEthernet0'),
          const PortRef('r0', 'GigabitEthernet0/0'),
          CableType.copperCross,
        )
        ..connect(
          const PortRef('r0', 'GigabitEthernet0/1'),
          const PortRef('pc1', 'FastEthernet0'),
          CableType.copperCross,
        );

      final engine = SimulationEngine(topo, seed: seed);
      // Warm ARP on both LANs (first packet triggers router cold ARP miss, second completes).
      final warmup = engine.startPing('pc0', Ipv4Address.parse('10.0.2.10'), count: 2);
      engine.runUntil(() => warmup.isDone, maxMs: 6000);
      expect(warmup.result.received, greaterThanOrEqualTo(1));

      engine.constantDelay = constantDelay;
      engine.mode = SimMode.simulation;
      final job = engine.startPing('pc0', Ipv4Address.parse('10.0.2.10'), count: 4);
      engine.runUntil(() => job.isDone, maxMs: 6000);
      expect(job.result.received, 4);

      return engine.historyLog
          .where((e) => e.protocol == ProtocolType.icmp)
          .map((e) => e.timestampMs)
          .toList();
    }

    final uniformSeed42 = runPingTimestamps(constantDelay: true, seed: 42);
    final uniformSeed999 = runPingTimestamps(constantDelay: true, seed: 999);
    expect(uniformSeed42, isNotEmpty);
    expect(uniformSeed42, uniformSeed999);

    // Every single positive hop delta in constantDelay=true must equal 1ms.
    final uniformHopDeltas = <int>[];
    for (var i = 1; i < uniformSeed42.length; i++) {
      final delta = uniformSeed42[i] - uniformSeed42[i - 1];
      if (delta > 0 && delta <= 4) {
        uniformHopDeltas.add(delta);
      }
    }
    expect(uniformHopDeltas, isNotEmpty);
    expect(uniformHopDeltas.toSet(), {SimConstants.icmpBaseDelayMs});

    // constantDelay=false produces deterministic seeded jitter in 1..4ms across hops.
    final jitterSeed42a = runPingTimestamps(constantDelay: false, seed: 42);
    final jitterSeed42b = runPingTimestamps(constantDelay: false, seed: 42);
    expect(jitterSeed42a, jitterSeed42b);
    expect(jitterSeed42a, isNot(uniformSeed42));

    final jitterHopDeltas = <int>[];
    for (var i = 1; i < jitterSeed42a.length; i++) {
      final delta = jitterSeed42a[i] - jitterSeed42a[i - 1];
      if (delta > 0 && delta <= 10) {
        expect(delta, inInclusiveRange(1, 4));
        jitterHopDeltas.add(delta);
      }
    }
    expect(jitterHopDeltas.toSet().length, greaterThan(1));
  });

  test('deleting_devices_mid_ping_dhcp_http_and_ospf_never_crashes', () {
    final lab = (LabBuilder()
          ..pc('pc0', ip: '10.0.1.10/24', gateway: '10.0.1.1', dns: '10.0.1.2')
          ..pc('pc1', dhcp: true)
          ..router('r0', ifaces: {'GigabitEthernet0/0': '10.0.1.1/24'})
          ..switch_('sw0')
          ..server('srv0', ip: '10.0.1.2/24', gateway: '10.0.1.1')
          ..link('pc0:FastEthernet0', 'sw0:FastEthernet0/1')
          ..link('pc1:FastEthernet0', 'sw0:FastEthernet0/4')
          ..link('r0:GigabitEthernet0/0', 'sw0:FastEthernet0/2')
          ..link('srv0:FastEthernet0', 'sw0:FastEthernet0/3'))
        .build();

    lab.dev('r0').config.ospf = OspfConfig(
      processId: 1,
      networks: [
        OspfNetworkStatement(
          network: Ipv4Address.parse('10.0.1.0'),
          wildcard: Ipv4Address.parse('0.0.0.255'),
          area: 0,
        ),
      ],
    );
    lab.dev('srv0').config.services!
      ..dhcpEnabled = true
      ..httpEnabled = true
      ..httpPages['/index.html'] = '<h1>OK</h1>';
    lab.dev('srv0').config.dhcpPools.add(
      DhcpPoolConfig(
        name: 'LAN',
        network: Ipv4Address.parse('10.0.1.0'),
        mask: SubnetMask.fromPrefixLength(24),
        startIp: Ipv4Address.parse('10.0.1.20'),
      ),
    );

    lab.engine.startPing('pc0', Ipv4Address.parse('10.0.1.2'), count: 4);
    lab.engine.startDhcpRenew('pc1', 'FastEthernet0');
    lab.engine.startHttpGet('pc0', 'http://10.0.1.2/index.html');
    lab.engine.sendSimplePdu('pc0', 'srv0');
    lab.engine.tick(2);

    for (final id in ['pc0', 'pc1', 'r0', 'srv0']) {
      lab.topology.removeDevice(id);
      lab.engine.pruneDeletedDevice(id);
    }

    expect(() => lab.engine.fastForward(10000), returnsNormally);
    expect(
      lab.engine.simplePdus.single.status,
      PduDeliveryStatus.failed,
    );
  });
}
