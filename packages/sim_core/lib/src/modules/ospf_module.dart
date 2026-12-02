import 'dart:math';

import '../engine/frame_event.dart';
import '../engine/sim_constants.dart';
import '../engine/simulation_engine.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/device_runtime.dart';
import '../model/enums.dart';
import '../net/network_types.dart';
import '../pdu/ipv4_icmp_packet.dart';
import '../pdu/link_frame.dart';
import '../pdu/routing_packets.dart';
import 'protocol_module.dart';

/// Single-area (Area 0) point-to-point OSPF module (Decision D7):
/// IP protocol 89, multicast 224.0.0.5, Hello 10s, Dead 40s,
/// Router-ID precedence (`router-id` -> highest active Loopback -> highest active physical IP),
/// Router-LSA flooding with sequence numbers, Dijkstra SPF cost `max(1, 10^8 ~/ bandwidthBps)`,
/// `%OSPF-5-ADJCHG` syslog, and `AD = 110`.
final class OspfModule implements ProtocolModule {
  static final Ipv4Address multicastIp = Ipv4Address.parse('224.0.0.5');
  static const int ipProtocol = 89;
  static const int adminDistance = 110;
  static const int referenceBandwidthBps = 100000000;

  String _helloTimerKey(DeviceNode dev) => 'ospf_hello_${dev.id}';
  String _deadTimerKey(DeviceNode dev) => 'ospf_dead_${dev.id}';

  @override
  void start(DeviceNode device, SimulationEngine engine) {
    engine.schedule(1000, () => _sendHellos(device, engine));
    engine.scheduleTimer(
      _helloTimerKey(device),
      SimConstants.ospfHelloMs,
      true,
      () => _sendHellos(device, engine),
    );
    engine.scheduleTimer(
      _deadTimerKey(device),
      5000,
      true,
      () => _checkDeadNeighbors(device, engine),
    );
  }

  @override
  void stop(DeviceNode device, SimulationEngine engine) {
    engine.cancelTimer(_helloTimerKey(device));
    engine.cancelTimer(_deadTimerKey(device));
  }

  /// Immediately clears OSPF runtime state and removes `RouteSource.ospf` dynamic routes.
  static void clearForDevice(DeviceNode device) {
    device.runtime.ospf.clear();
    device.runtime.dynamicRoutes.removeWhere((r) => r.source == RouteSource.ospf);
  }

  /// Computes OSPF interface cost (`ospfCost` override, else `max(1, 100000000 ~/ bandwidthBps)`).
  static int interfaceCost(DeviceNode dev, String ifaceName) {
    final cfg = dev.config.interfaces[ifaceName];
    if (cfg?.ospfCost != null) return cfg!.ospfCost!;
    if (cfg != null && cfg.isLoopback) return 1;
    final physName = cfg?.parentInterfaceName ?? ifaceName;
    final spec = dev.tryPort(physName);
    final bw = spec?.bandwidthBps ?? 1000000000;
    if (bw <= 0) return 1;
    return max(1, referenceBandwidthBps ~/ bw);
  }

  /// Elects Router-ID: explicit `ospf.routerId` -> highest active Loopback -> highest active physical IP.
  static Ipv4Address? electRouterId(DeviceNode dev) {
    final ospf = dev.config.ospf;
    if (ospf == null) return null;
    if (ospf.routerId != null) return ospf.routerId;

    Ipv4Address? bestLoopback;
    Ipv4Address? bestPhysical;
    for (final cfg in dev.config.interfaces.values) {
      final ip = cfg.ip;
      if (ip == null || !cfg.adminUp) continue;
      if (cfg.isLoopback) {
        if (bestLoopback == null || ip.compareTo(bestLoopback) > 0) {
          bestLoopback = ip;
        }
      } else {
        final st = dev.runtime.portState(cfg.name);
        if (!st.lineProtocolUp) continue;
        if (bestPhysical == null || ip.compareTo(bestPhysical) > 0) {
          bestPhysical = ip;
        }
      }
    }
    return bestLoopback ?? bestPhysical;
  }

  bool _isEnabled(DeviceNode dev) {
    if (!dev.poweredOn || dev.config.ospf == null) return false;
    if (dev.role == DeviceRole.router) return true;
    return dev.role == DeviceRole.l3Switch && dev.config.ipRouting;
  }

  bool _matchesArea0(Ipv4Address ip, OspfConfig ospf) {
    for (final stmt in ospf.networks) {
      if (stmt.area != 0) continue;
      final invMask = (~stmt.wildcard.raw) & 0xFFFFFFFF;
      if ((ip.raw & invMask) == (stmt.network.raw & invMask)) {
        return true;
      }
    }
    return false;
  }

  /// Active interfaces participating in OSPF Hello/LSU exchange (must have live line protocol).
  List<InterfaceConfig> _activeTransitInterfaces(DeviceNode dev, OspfConfig ospf) {
    final result = <InterfaceConfig>[];
    for (final cfg in dev.config.interfaces.values) {
      if (cfg.ip == null || cfg.mask == null || !cfg.adminUp || cfg.isLoopback) {
        continue;
      }
      if (dev.role == DeviceRole.l3Switch && !cfg.isSvi && !cfg.isRoutedPort) {
        continue;
      }
      if (!dev.runtime.portState(cfg.name).lineProtocolUp) continue;
      if (!_matchesArea0(cfg.ip!, ospf)) continue;
      result.add(cfg);
    }
    return result;
  }

  /// Interfaces whose stub prefix should be advertised in this router's Router-LSA.
  /// Connected interfaces require `lineProtocolUp`; configured `adminUp` stub interfaces
  /// with no attached cable are also advertised so router-only stub LANs appear in SPF.
  List<InterfaceConfig> _advertisedInterfaces(
    DeviceNode dev,
    OspfConfig ospf,
    SimulationEngine engine,
  ) {
    final result = <InterfaceConfig>[];
    for (final cfg in dev.config.interfaces.values) {
      if (cfg.ip == null || cfg.mask == null || !cfg.adminUp) continue;
      if (dev.role == DeviceRole.l3Switch &&
          !cfg.isSvi &&
          !cfg.isLoopback &&
          !cfg.isRoutedPort) {
        continue;
      }
      if (!_matchesArea0(cfg.ip!, ospf)) continue;
      if (cfg.isLoopback) {
        result.add(cfg);
        continue;
      }
      final physName = cfg.parentInterfaceName ?? cfg.name;
      final hasLink = dev.tryPort(physName) != null &&
          engine.topology.linkAt(PortRef(dev.id, physName)) != null;
      if (hasLink) {
        if (!dev.runtime.portState(cfg.name).lineProtocolUp) continue;
      }
      result.add(cfg);
    }
    return result;
  }

  void _checkDeadNeighbors(DeviceNode dev, SimulationEngine engine) {
    if (!_isEnabled(dev)) {
      if (dev.runtime.ospf.neighbors.isNotEmpty ||
          dev.runtime.ospf.lsdb.isNotEmpty ||
          dev.runtime.dynamicRoutes.any((r) => r.source == RouteSource.ospf)) {
        clearForDevice(dev);
      }
      return;
    }
    final ospf = dev.config.ospf!;
    final now = engine.clockMs;
    final expired = <Ipv4Address>[];
    for (final entry in dev.runtime.ospf.neighbors.entries) {
      final n = entry.value;
      final ifaceDown = !dev.runtime.portState(n.interfaceName).lineProtocolUp;
      final timedOut = (now - n.lastHelloMs) >= SimConstants.ospfDeadMs;
      if (ifaceDown || timedOut) {
        expired.add(entry.key);
      }
    }
    if (expired.isEmpty) return;

    for (final rid in expired) {
      final n = dev.runtime.ospf.neighbors.remove(rid)!;
      engine.emitSyslog(
        dev.id,
        '%OSPF-5-ADJCHG: Process ${ospf.processId}, Nbr $rid on ${n.interfaceName} from FULL to DOWN, Neighbor Down: Dead timer expired',
      );
    }
    _refreshSelfLsaAndRunSpf(dev, engine, forceFlood: true);
  }

  void _sendHellos(DeviceNode dev, SimulationEngine engine) {
    if (!engine.topology.devices.containsKey(dev.id)) return;
    if (!_isEnabled(dev)) {
      if (dev.runtime.ospf.neighbors.isNotEmpty ||
          dev.runtime.ospf.lsdb.isNotEmpty) {
        clearForDevice(dev);
      }
      return;
    }
    _checkDeadNeighbors(dev, engine);
    final ospf = dev.config.ospf!;
    final rid = electRouterId(dev);
    if (rid == null) return;

    // Ensure self LSA reflects any interface / config / Router-ID changes.
    _refreshSelfLsaAndRunSpf(dev, engine, forceFlood: false);

    final activeIfaces = _activeTransitInterfaces(dev, ospf);
    for (final iface in activeIfaces) {
      if (ospf.passiveInterfaces.contains(iface.name)) continue;
      final knownOnIface = dev.runtime.ospf.neighbors.values
          .where((n) => n.interfaceName == iface.name)
          .map((n) => n.routerId)
          .toList();
      final hello = OspfPacket(
        type: OspfMessageType.hello,
        routerId: rid,
        areaId: 0,
        helloIntervalSec: SimConstants.ospfHelloMs ~/ 1000,
        deadIntervalSec: SimConstants.ospfDeadMs ~/ 1000,
        activeNeighbors: knownOnIface,
      );
      engine.stackFor(dev.id).ipv4?.sendPacket(
        dev,
        dstIp: multicastIp,
        protocol: ipProtocol,
        payload: hello,
        srcIpOverride: iface.ip,
        forceEgressInterface: iface.name,
        ttl: 1,
        engine: engine,
        upperOutLayers: [
          OsiLayerStep(
            layerNumber: 3,
            summary: hello.shortSummary,
            details: ['Sending OSPF Hello out ${iface.name} (Area 0).'],
            action: OsiAction.encapsulate,
          ),
        ],
      );
    }
  }

  void handleIngress(
    DeviceNode dev,
    String ingressIface,
    LinkFrame frame,
    Ipv4Packet ipv4,
    SimulationEngine engine,
    List<OsiLayerStep> inLayers,
  ) {
    if (ipv4.payload is! OspfPacket) return;
    final pkt = ipv4.payload as OspfPacket;
    if (!_isEnabled(dev)) return;
    final ospf = dev.config.ospf!;
    if (pkt.areaId != 0) return;

    final ingressCfg = dev.config.interfaces[ingressIface];
    if (ingressCfg == null ||
        ingressCfg.ip == null ||
        !ingressCfg.adminUp ||
        !dev.runtime.portState(ingressIface).lineProtocolUp) {
      return;
    }
    if (!_matchesArea0(ingressCfg.ip!, ospf)) return;
    if (ospf.passiveInterfaces.contains(ingressIface)) return;
    if (ingressCfg.ip == ipv4.srcIp) return;

    final selfRid = electRouterId(dev);
    if (selfRid == null || pkt.routerId == selfRid) return;
    if (dev.runtime.ospf.electedRouterId != selfRid ||
        dev.runtime.ospf.selfLsaRouterId != selfRid) {
      _refreshSelfLsaAndRunSpf(dev, engine, forceFlood: false);
    }

    final physPort = ingressCfg.parentInterfaceName ?? ingressIface;
    final peerId = dev.tryPort(physPort) != null
        ? engine.topology.findPeer(PortRef(dev.id, physPort))?.device.id
        : null;

    if (pkt.type == OspfMessageType.hello) {
      _handleHello(dev, ingressIface, ipv4, pkt, selfRid, ospf, engine);
    } else if (pkt.type == OspfMessageType.lsu) {
      _handleLsu(dev, ingressIface, pkt, selfRid, engine);
    }

    engine.recordFrameEvent(
      protocol: ProtocolType.ospf,
      lastDeviceId: peerId,
      atDeviceId: dev.id,
      ingressPortName: physPort,
      inboundFrame: frame,
      inLayers: [
        ...inLayers,
        OsiLayerStep(
          layerNumber: 3,
          summary: pkt.shortSummary,
          details: [
            'Processed ${pkt.shortSummary} from ${ipv4.srcIp} on $ingressIface.',
          ],
          action: OsiAction.accept,
        ),
      ],
    );
  }

  void _handleHello(
    DeviceNode dev,
    String ingressIface,
    Ipv4Packet ipv4,
    OspfPacket pkt,
    Ipv4Address selfRid,
    OspfConfig ospf,
    SimulationEngine engine,
  ) {
    final existing = dev.runtime.ospf.neighbors[pkt.routerId];
    if (existing == null) {
      // If the same peer IP on this interface re-elected its Router-ID, replace the stale RID.
      final supersededRids = <Ipv4Address>[
        for (final entry in dev.runtime.ospf.neighbors.entries)
          if (entry.value.interfaceName == ingressIface &&
              entry.value.peerIp == ipv4.srcIp &&
              entry.key != pkt.routerId)
            entry.key,
      ];
      for (final oldRid in supersededRids) {
        dev.runtime.ospf.neighbors.remove(oldRid);
        dev.runtime.ospf.lsdb.remove(oldRid);
      }
      dev.runtime.ospf.neighbors[pkt.routerId] = OspfNeighbor(
        routerId: pkt.routerId,
        peerIp: ipv4.srcIp,
        interfaceName: ingressIface,
        state: 'FULL/  -',
        lastHelloMs: engine.clockMs,
      );
      engine.emitSyslog(
        dev.id,
        '%OSPF-5-ADJCHG: Process ${ospf.processId}, Nbr ${pkt.routerId} on $ingressIface from LOADING to FULL, Loading Done',
      );
      _refreshSelfLsaAndRunSpf(dev, engine, forceFlood: false);
      // Sync entire LSDB with newly adjacent neighbor (and flood self LSA).
      final allLsas = dev.runtime.ospf.lsdb.values.toList();
      if (allLsas.isNotEmpty) {
        _floodLsas(dev, allLsas, engine);
      }
    } else {
      existing.lastHelloMs = engine.clockMs;
      // If parallel link had a strictly lower cost, keep the better direct interface.
      if (existing.interfaceName != ingressIface &&
          interfaceCost(dev, ingressIface) <
              interfaceCost(dev, existing.interfaceName)) {
        dev.runtime.ospf.neighbors[pkt.routerId] = OspfNeighbor(
          routerId: pkt.routerId,
          peerIp: ipv4.srcIp,
          interfaceName: ingressIface,
          state: 'FULL/  -',
          lastHelloMs: engine.clockMs,
        );
        _refreshSelfLsaAndRunSpf(dev, engine, forceFlood: true);
      }
    }
  }

  void _handleLsu(
    DeviceNode dev,
    String ingressIface,
    OspfPacket pkt,
    Ipv4Address selfRid,
    SimulationEngine engine,
  ) {
    final updated = <OspfRouterLsa>[];
    for (final lsa in pkt.lsas) {
      if (lsa.routerId == selfRid ||
          dev.runtime.ospf.retiredRouterIds.contains(lsa.routerId)) {
        continue;
      }
      final cur = dev.runtime.ospf.lsdb[lsa.routerId];
      if (cur == null || lsa.seq > cur.seq) {
        dev.runtime.ospf.lsdb[lsa.routerId] = lsa;
        updated.add(lsa);
      }
    }
    if (updated.isNotEmpty) {
      _runDijkstraSpf(dev, selfRid, engine);
      _floodLsas(dev, updated, engine, excludeIface: ingressIface);
    }
  }

  void _refreshSelfLsaAndRunSpf(
    DeviceNode dev,
    SimulationEngine engine, {
    required bool forceFlood,
  }) {
    final ospf = dev.config.ospf;
    if (ospf == null) return;
    final selfRid = electRouterId(dev);
    if (selfRid == null) return;
    final prevRid = dev.runtime.ospf.electedRouterId;
    final prevSelfRid = dev.runtime.ospf.selfLsaRouterId;
    for (final oldRid in [prevRid, prevSelfRid]) {
      if (oldRid != null && oldRid != selfRid) {
        dev.runtime.ospf.lsdb.remove(oldRid);
        dev.runtime.ospf.retiredRouterIds.add(oldRid);
        forceFlood = true;
      }
    }
    dev.runtime.ospf.retiredRouterIds.remove(selfRid);
    dev.runtime.ospf.electedRouterId = selfRid;

    final links = <OspfLsaLink>[];
    for (final cfg in _advertisedInterfaces(dev, ospf, engine)) {
      final ip = cfg.ip!;
      final mask = cfg.mask!;
      final cost = interfaceCost(dev, cfg.name);
      // Stub network link for this OSPF interface.
      links.add(
        OspfLsaLink(
          network: mask.networkOf(ip),
          mask: mask,
          cost: cost,
        ),
      );
      // P2P router links to FULL neighbors on this interface.
      for (final n in dev.runtime.ospf.neighbors.values) {
        if (n.interfaceName == cfg.name) {
          links.add(
            OspfLsaLink(
              network: mask.networkOf(ip),
              mask: mask,
              cost: cost,
              neighborRouterId: n.routerId,
              peerIp: n.peerIp,
            ),
          );
        }
      }
    }
    if (ospf.defaultInfoOriginate) {
      links.add(
        OspfLsaLink(
          network: Ipv4Address.zero,
          mask: SubnetMask.fromPrefixLength(0),
          cost: 1,
        ),
      );
    }

    final prev = dev.runtime.ospf.lsdb[selfRid];
    final linksChanged = prev == null || !_sameLinks(prev.links, links);
    if (linksChanged || forceFlood) {
      dev.runtime.ospf.lsaSeq++;
      final selfLsa = OspfRouterLsa(
        routerId: selfRid,
        seq: dev.runtime.ospf.lsaSeq,
        links: links,
      );
      dev.runtime.ospf.lsdb[selfRid] = selfLsa;
      dev.runtime.ospf.selfLsaRouterId = selfRid;
      _runDijkstraSpf(dev, selfRid, engine);
      _floodLsas(dev, [selfLsa], engine);
    } else {
      dev.runtime.ospf.selfLsaRouterId = selfRid;
      _runDijkstraSpf(dev, selfRid, engine);
    }
  }

  bool _sameLinks(List<OspfLsaLink> a, List<OspfLsaLink> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i];
      final y = b[i];
      if (x.network != y.network ||
          x.mask != y.mask ||
          x.cost != y.cost ||
          x.neighborRouterId != y.neighborRouterId ||
          x.peerIp != y.peerIp) {
        return false;
      }
    }
    return true;
  }

  void _floodLsas(
    DeviceNode dev,
    List<OspfRouterLsa> lsas,
    SimulationEngine engine, {
    String? excludeIface,
  }) {
    final ospf = dev.config.ospf;
    final selfRid = dev.runtime.ospf.electedRouterId;
    if (ospf == null || selfRid == null || lsas.isEmpty) return;

    final activeIfaces = _activeTransitInterfaces(dev, ospf);
    for (final iface in activeIfaces) {
      if (iface.name == excludeIface) continue;
      if (ospf.passiveInterfaces.contains(iface.name)) continue;
      final hasAdj = dev.runtime.ospf.neighbors.values
          .any((n) => n.interfaceName == iface.name);
      if (!hasAdj) continue;
      final pkt = OspfPacket(
        type: OspfMessageType.lsu,
        routerId: selfRid,
        areaId: 0,
        lsas: lsas,
      );
      engine.stackFor(dev.id).ipv4?.sendPacket(
        dev,
        dstIp: multicastIp,
        protocol: ipProtocol,
        payload: pkt,
        srcIpOverride: iface.ip,
        forceEgressInterface: iface.name,
        ttl: 1,
        engine: engine,
        upperOutLayers: [
          OsiLayerStep(
            layerNumber: 3,
            summary: pkt.shortSummary,
            details: ['Flooding ${lsas.length} Router-LSA(s) out ${iface.name}.'],
            action: OsiAction.encapsulate,
          ),
        ],
      );
    }
  }

  void _runDijkstraSpf(
    DeviceNode dev,
    Ipv4Address selfRid,
    SimulationEngine engine,
  ) {
    final lsdb = dev.runtime.ospf.lsdb;
    final selfLsa = lsdb[selfRid];
    if (selfLsa == null) {
      dev.runtime.dynamicRoutes.removeWhere((r) => r.source == RouteSource.ospf);
      return;
    }

    // Dijkstra shortest-path tree rooted at selfRid.
    final dist = <Ipv4Address, int>{selfRid: 0};
    final firstHop = <Ipv4Address, ({Ipv4Address nextHop, String egressIface})>{};
    final visited = <Ipv4Address>{};

    while (true) {
      Ipv4Address? u;
      var bestDist = 1 << 30;
      for (final entry in dist.entries) {
        if (!visited.contains(entry.key) && entry.value < bestDist) {
          bestDist = entry.value;
          u = entry.key;
        }
      }
      if (u == null) break;
      visited.add(u);

      final uLsa = lsdb[u];
      if (uLsa == null) continue;

      for (final link in uLsa.links) {
        final v = link.neighborRouterId;
        if (v == null || v == u) continue;
        // Two-way consistency check: peer LSA must also link back to u.
        final vLsa = lsdb[v];
        if (vLsa == null) continue;
        final hasReverse = vLsa.links.any((rl) => rl.neighborRouterId == u);
        if (!hasReverse) continue;

        final alt = bestDist + link.cost;
        final curV = dist[v];
        if (curV == null || alt < curV) {
          ({Ipv4Address nextHop, String egressIface})? hop;
          if (u == selfRid) {
            final nbr = dev.runtime.ospf.neighbors[v];
            if (nbr == null) continue;
            if (!dev.runtime.portState(nbr.interfaceName).lineProtocolUp) {
              continue;
            }
            hop = (nextHop: nbr.peerIp, egressIface: nbr.interfaceName);
          } else {
            hop = firstHop[u];
          }
          if (hop == null) continue;
          dist[v] = alt;
          firstHop[v] = hop;
        }
      }
    }

    // Locally connected active prefixes (do not duplicate as OSPF routes).
    final localNets = <(Ipv4Address, SubnetMask)>{};
    for (final cfg in dev.config.interfaces.values) {
      if (cfg.ip != null &&
          cfg.mask != null &&
          cfg.adminUp &&
          dev.runtime.portState(cfg.name).lineProtocolUp) {
        localNets.add((cfg.mask!.networkOf(cfg.ip!), cfg.mask!));
      }
    }

    final bestRoutes = <(Ipv4Address, SubnetMask), RouteEntry>{};
    for (final entry in dist.entries) {
      final rid = entry.key;
      if (rid == selfRid) continue;
      final hop = firstHop[rid];
      final lsa = lsdb[rid];
      if (hop == null || lsa == null) continue;

      for (final link in lsa.links) {
        // Stub links carry every advertised prefix of router `rid`.
        if (link.neighborRouterId != null) continue;
        final net = link.mask.networkOf(link.network);
        final key = (net, link.mask);
        if (localNets.contains(key)) continue;

        final totalCost = entry.value + link.cost;
        final cur = bestRoutes[key];
        if (cur == null || totalCost < cur.metric) {
          bestRoutes[key] = RouteEntry(
            network: net,
            mask: link.mask,
            nextHop: hop.nextHop,
            egressInterface: hop.egressIface,
            source: RouteSource.ospf,
            adminDistance: adminDistance,
            metric: totalCost,
            updatedAtMs: engine.clockMs,
          );
        }
      }
    }

    dev.runtime.dynamicRoutes.removeWhere((r) => r.source == RouteSource.ospf);
    dev.runtime.dynamicRoutes.addAll(bestRoutes.values);
  }
}
