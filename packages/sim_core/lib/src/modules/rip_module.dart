import '../engine/frame_event.dart';
import '../engine/sim_constants.dart';
import '../engine/simulation_engine.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/device_runtime.dart';
import '../model/enums.dart';
import '../net/network_types.dart';
import '../pdu/ipv4_icmp_packet.dart';
import '../pdu/l4_l7_packets.dart';
import '../pdu/link_frame.dart';
import '../pdu/routing_packets.dart';
import 'protocol_module.dart';

/// RIPv2 dynamic routing module (UDP 520, multicast 224.0.0.9, 30s update, 180s invalid, 240s flush,
/// split horizon, max hop 15, AD = 120).
final class RipModule implements ProtocolModule {
  static final Ipv4Address multicastIp = Ipv4Address.parse('224.0.0.9');
  static const int udpPort = 520;
  static const int adminDistance = 120;
  static const int infinityMetric = 16;

  String _updateTimerKey(DeviceNode dev) => 'rip_upd_${dev.id}';
  String _ageTimerKey(DeviceNode dev) => 'rip_age_${dev.id}';

  @override
  void start(DeviceNode device, SimulationEngine engine) {
    // Early initial advertisement at 1s for fast initial convergence, then every 30s.
    engine.schedule(1000, () => _sendPeriodicUpdates(device, engine));
    engine.scheduleTimer(
      _updateTimerKey(device),
      SimConstants.ripUpdateMs,
      true,
      () => _sendPeriodicUpdates(device, engine),
    );
    engine.scheduleTimer(
      _ageTimerKey(device),
      5000,
      true,
      () => _ageRoutes(device, engine),
    );
  }

  @override
  void stop(DeviceNode device, SimulationEngine engine) {
    engine.cancelTimer(_updateTimerKey(device));
    engine.cancelTimer(_ageTimerKey(device));
  }

  /// Clears all RIP runtime state and removes `RouteSource.rip` entries from `dynamicRoutes`.
  static void clearForDevice(DeviceNode device) {
    device.runtime.rip.clear();
    device.runtime.dynamicRoutes.removeWhere((r) => r.source == RouteSource.rip);
  }

  /// Classful mask for [ip] (Class A /8, Class B /16, Class C /24).
  static SubnetMask classfulMask(Ipv4Address ip) {
    if (ip.octet0 < 128) return SubnetMask.fromPrefixLength(8);
    if (ip.octet0 < 192) return SubnetMask.fromPrefixLength(16);
    return SubnetMask.fromPrefixLength(24);
  }

  /// Classful major network address for [ip].
  static Ipv4Address classfulNetwork(Ipv4Address ip) => classfulMask(ip).networkOf(ip);

  bool _isRoutingEnabled(DeviceNode dev) {
    if (!dev.poweredOn) return false;
    if (dev.config.rip == null) return false;
    if (dev.role == DeviceRole.router) return true;
    return dev.role == DeviceRole.l3Switch && dev.config.ipRouting;
  }

  bool _interfaceMatchesRip(InterfaceConfig cfg, RipConfig rip) {
    final ip = cfg.ip;
    if (ip == null || cfg.mask == null || !cfg.adminUp) return false;
    for (final net in rip.networks) {
      final cm = classfulMask(net);
      if (cm.networkOf(ip) == cm.networkOf(net)) return true;
    }
    return false;
  }

  List<InterfaceConfig> _activeRipInterfaces(DeviceNode dev, RipConfig rip) {
    final result = <InterfaceConfig>[];
    for (final cfg in dev.config.interfaces.values) {
      if (!_interfaceMatchesRip(cfg, rip)) continue;
      if (dev.role == DeviceRole.l3Switch &&
          !cfg.isSvi &&
          !cfg.isLoopback &&
          !cfg.isRoutedPort) {
        continue;
      }
      if (!dev.runtime.portState(cfg.name).lineProtocolUp) continue;
      result.add(cfg);
    }
    return result;
  }

  List<InterfaceConfig> _advertisedConnectedInterfaces(
    DeviceNode dev,
    RipConfig rip,
    SimulationEngine engine,
  ) {
    final result = <InterfaceConfig>[];
    for (final cfg in dev.config.interfaces.values) {
      if (!_interfaceMatchesRip(cfg, rip)) continue;
      if (dev.role == DeviceRole.l3Switch &&
          !cfg.isSvi &&
          !cfg.isLoopback &&
          !cfg.isRoutedPort) {
        continue;
      }
      if (cfg.isLoopback) {
        result.add(cfg);
        continue;
      }
      final physName = cfg.parentInterfaceName ?? cfg.name;
      final hasLink = dev.tryPort(physName) != null &&
          engine.topology.linkAt(PortRef(dev.id, physName)) != null;
      if (hasLink && !dev.runtime.portState(cfg.name).lineProtocolUp) {
        continue;
      }
      result.add(cfg);
    }
    return result;
  }

  void _syncDynamicRoutes(DeviceNode dev) {
    dev.runtime.dynamicRoutes.removeWhere((r) => r.source == RouteSource.rip);
    for (final r in dev.runtime.rip.learned.values) {
      if (r.metric > 0 && r.metric < infinityMetric) {
        // Only keep route active if egress interface is still up.
        if (r.egressInterface != null &&
            !dev.runtime.portState(r.egressInterface!).lineProtocolUp) {
          continue;
        }
        dev.runtime.dynamicRoutes.add(r);
      }
    }
  }

  void _ageRoutes(DeviceNode dev, SimulationEngine engine) {
    if (!_isRoutingEnabled(dev)) {
      if (dev.runtime.rip.learned.isNotEmpty) {
        clearForDevice(dev);
      }
      return;
    }
    final now = engine.clockMs;
    var changed = false;
    final newlyPoisoned = <RipRouteEntry>[];
    final toFlush = <(Ipv4Address, SubnetMask)>[];

    for (final entry in dev.runtime.rip.learned.entries) {
      final route = entry.value;
      final age = now - route.updatedAtMs;
      final egressDown = route.egressInterface != null &&
          !dev.runtime.portState(route.egressInterface!).lineProtocolUp;

      if (age >= SimConstants.ripFlushMs) {
        toFlush.add(entry.key);
        changed = true;
      } else if ((age >= SimConstants.ripTimeoutMs || egressDown) &&
          route.metric < infinityMetric) {
        dev.runtime.rip.learned[entry.key] = RouteEntry(
          network: route.network,
          mask: route.mask,
          nextHop: route.nextHop,
          egressInterface: route.egressInterface,
          source: RouteSource.rip,
          adminDistance: adminDistance,
          metric: infinityMetric,
          updatedAtMs: route.updatedAtMs,
        );
        newlyPoisoned.add(
          RipRouteEntry(
            network: route.network,
            mask: route.mask,
            metric: infinityMetric,
          ),
        );
        changed = true;
      }
    }

    for (final k in toFlush) {
      dev.runtime.rip.learned.remove(k);
    }

    if (changed) {
      _syncDynamicRoutes(dev);
      if (newlyPoisoned.isNotEmpty) {
        _sendTriggeredPoison(dev, newlyPoisoned, engine);
      }
    }
  }

  void _sendTriggeredPoison(
    DeviceNode dev,
    List<RipRouteEntry> poisoned,
    SimulationEngine engine,
  ) {
    final rip = dev.config.rip;
    if (rip == null) return;
    final activeIfaces = _activeRipInterfaces(dev, rip);
    for (final iface in activeIfaces) {
      if (iface.isLoopback || rip.passiveInterfaces.contains(iface.name)) {
        continue;
      }
      final pkt = RipPacket(version: rip.version, entries: poisoned);
      engine.stackFor(dev.id).udp?.sendDatagram(
        dev,
        dstIp: multicastIp,
        srcPort: udpPort,
        dstPort: udpPort,
        payload: pkt,
        srcIpOverride: iface.ip,
        forceEgressInterface: iface.name,
        ttl: 1,
        engine: engine,
        upperOutLayers: [
          OsiLayerStep(
            layerNumber: 7,
            summary: 'RIPv${rip.version} Triggered Poison (${poisoned.length} routes)',
            details: ['Advertising unreachable (metric 16) routes out ${iface.name}.'],
            action: OsiAction.encapsulate,
          ),
        ],
      );
    }
  }

  void _sendPeriodicUpdates(DeviceNode dev, SimulationEngine engine) {
    if (!engine.topology.devices.containsKey(dev.id)) return;
    if (!_isRoutingEnabled(dev)) {
      if (dev.runtime.rip.learned.isNotEmpty) clearForDevice(dev);
      return;
    }
    _ageRoutes(dev, engine);
    final rip = dev.config.rip!;
    final activeIfaces = _activeRipInterfaces(dev, rip);
    if (activeIfaces.isEmpty) return;

    for (final egress in activeIfaces) {
      if (egress.isLoopback || rip.passiveInterfaces.contains(egress.name)) {
        continue;
      }
      final egressClassful = classfulNetwork(egress.ip!);
      final entries = <RipRouteEntry>[];
      final seenKeys = <(Ipv4Address, SubnetMask)>{};

      // 1. Advertise active RIP-participating connected subnets (excluding egress itself).
      for (final other in _advertisedConnectedInterfaces(dev, rip, engine)) {
        if (other.name == egress.name) continue;
        final otherIp = other.ip!;
        var net = other.mask!.networkOf(otherIp);
        var mask = other.mask!;
        final otherClassful = classfulNetwork(otherIp);
        if ((rip.version == 1 || rip.autoSummary) && otherClassful != egressClassful) {
          net = otherClassful;
          mask = classfulMask(otherIp);
        }
        if (seenKeys.add((net, mask))) {
          entries.add(RipRouteEntry(network: net, mask: mask, metric: 1));
        }
      }

      // 2. Advertise RIP-learned routes obeying Split Horizon and max hop 15.
      for (final learned in dev.runtime.rip.learned.values) {
        // Split Horizon: never advertise a route back out the interface it was learned from.
        if (learned.egressInterface == egress.name) continue;
        final int advMetric;
        if (learned.metric >= infinityMetric) {
          advMetric = infinityMetric;
        } else {
          final nextMetric = learned.metric + 1;
          if (nextMetric >= infinityMetric) continue; // Drop >= 16 (max hop 15).
          advMetric = nextMetric;
        }
        var net = learned.network;
        var mask = learned.mask;
        final learnedClassful = classfulNetwork(net);
        if ((rip.version == 1 || rip.autoSummary) &&
            learnedClassful != egressClassful &&
            mask.prefixLength > 0) {
          net = learnedClassful;
          mask = classfulMask(net);
        }
        if (seenKeys.add((net, mask))) {
          entries.add(RipRouteEntry(network: net, mask: mask, metric: advMetric));
        }
      }

      // 3. Default information originate.
      if (rip.defaultInfoOriginate) {
        final defKey = (Ipv4Address.zero, SubnetMask.fromPrefixLength(0));
        if (seenKeys.add(defKey)) {
          entries.add(
            RipRouteEntry(
              network: Ipv4Address.zero,
              mask: SubnetMask.fromPrefixLength(0),
              metric: 1,
            ),
          );
        }
      }

      if (entries.isEmpty) continue;
      final pkt = RipPacket(version: rip.version, entries: entries);
      engine.stackFor(dev.id).udp?.sendDatagram(
        dev,
        dstIp: multicastIp,
        srcPort: udpPort,
        dstPort: udpPort,
        payload: pkt,
        srcIpOverride: egress.ip,
        forceEgressInterface: egress.name,
        ttl: 1,
        engine: engine,
        upperOutLayers: [
          OsiLayerStep(
            layerNumber: 7,
            summary: pkt.shortSummary,
            details: [
              'Sending RIPv${rip.version} update out ${egress.name} (${entries.length} routes).',
            ],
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
    UdpDatagram udp,
    SimulationEngine engine,
    List<OsiLayerStep> inLayers,
  ) {
    if (udp.payload is! RipPacket) return;
    final pkt = udp.payload as RipPacket;
    final rip = dev.config.rip;
    final physPort = dev.config.interfaces[ingressIface]?.parentInterfaceName ?? ingressIface;
    final peerId = dev.tryPort(physPort) != null
        ? engine.topology.findPeer(PortRef(dev.id, physPort))?.device.id
        : null;

    if (!_isRoutingEnabled(dev) || rip == null) {
      return;
    }

    final ingressCfg = dev.config.interfaces[ingressIface];
    if (ingressCfg == null || !_interfaceMatchesRip(ingressCfg, rip)) {
      return;
    }
    // Ignore our own reflected packets if any.
    if (ingressCfg.ip == ipv4.srcIp) return;

    // Collect locally connected networks so RIP never overwrites them.
    final localNets = <(Ipv4Address, SubnetMask)>{};
    for (final cfg in dev.config.interfaces.values) {
      if (cfg.ip != null &&
          cfg.mask != null &&
          cfg.adminUp &&
          dev.runtime.portState(cfg.name).lineProtocolUp) {
        localNets.add((cfg.mask!.networkOf(cfg.ip!), cfg.mask!));
      }
    }

    var changed = false;
    final newlyPoisoned = <RipRouteEntry>[];

    for (final entry in pkt.entries) {
      final net = entry.mask.networkOf(entry.network);
      final key = (net, entry.mask);
      if (localNets.contains(key)) continue;

      final existing = dev.runtime.rip.learned[key];
      if (entry.metric >= infinityMetric) {
        // Route poison from the neighbor we learned this route from: invalidate immediately.
        if (existing != null &&
            existing.nextHop == ipv4.srcIp &&
            existing.metric < infinityMetric) {
          dev.runtime.rip.learned[key] = RouteEntry(
            network: net,
            mask: entry.mask,
            nextHop: existing.nextHop,
            egressInterface: existing.egressInterface,
            source: RouteSource.rip,
            adminDistance: adminDistance,
            metric: infinityMetric,
            updatedAtMs: existing.updatedAtMs,
          );
          newlyPoisoned.add(
            RipRouteEntry(network: net, mask: entry.mask, metric: infinityMetric),
          );
          changed = true;
        }
        continue;
      }

      if (entry.metric <= 0) continue;

      if (existing == null ||
          existing.metric >= infinityMetric ||
          existing.nextHop == ipv4.srcIp ||
          entry.metric < existing.metric) {
        dev.runtime.rip.learned[key] = RouteEntry(
          network: net,
          mask: entry.mask,
          nextHop: ipv4.srcIp,
          egressInterface: ingressIface,
          source: RouteSource.rip,
          adminDistance: adminDistance,
          metric: entry.metric,
          updatedAtMs: engine.clockMs,
        );
        changed = true;
      }
    }

    if (changed) {
      _syncDynamicRoutes(dev);
      if (newlyPoisoned.isNotEmpty) {
        _sendTriggeredPoison(dev, newlyPoisoned, engine);
      }
    }

    engine.recordFrameEvent(
      protocol: ProtocolType.rip,
      lastDeviceId: peerId,
      atDeviceId: dev.id,
      ingressPortName: physPort,
      inboundFrame: frame,
      inLayers: [
        ...inLayers,
        OsiLayerStep(
          layerNumber: 7,
          summary: pkt.shortSummary,
          details: [
            'Processed RIPv${pkt.version} update from ${ipv4.srcIp} on $ingressIface (${pkt.entries.length} entries).',
          ],
          action: OsiAction.accept,
        ),
      ],
    );
  }
}
