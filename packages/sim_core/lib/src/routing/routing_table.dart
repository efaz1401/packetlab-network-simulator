import '../model/device_node.dart';
import '../model/device_runtime.dart';
import '../model/enums.dart';
import '../model/topology.dart';
import '../net/network_types.dart';

typedef ResolvedRoute = ({RouteEntry route, String egressInterface, Ipv4Address nextHopIp});

/// Vendor-neutral IPv4 Routing Information Base (RIB) with LPM + AD + recursive lookup.
final class RoutingTable {
  final List<RouteEntry> entries;

  const RoutingTable(this.entries);

  static RoutingTable buildFor(DeviceNode dev, Topology topology) {
    final list = <RouteEntry>[];
    final isRouter = dev.role == DeviceRole.router ||
        (dev.role == DeviceRole.l3Switch && dev.config.ipRouting);

    // 1. Connected routes for all active up/up interfaces with IP+mask.
    for (final cfg in dev.config.interfaces.values) {
      if (cfg.ip == null || cfg.mask == null || !cfg.adminUp) continue;
      if (dev.role == DeviceRole.l3Switch &&
          !cfg.isSvi &&
          !cfg.isLoopback &&
          !cfg.isRoutedPort) {
        continue;
      }
      final st = dev.runtime.portState(cfg.name);
      if (!st.lineProtocolUp) continue;
      list.add(
        RouteEntry(
          network: cfg.mask!.networkOf(cfg.ip!),
          mask: cfg.mask!,
          egressInterface: cfg.name,
          source: RouteSource.connected,
          adminDistance: 0,
          metric: 0,
        ),
      );
    }

    if (isRouter) {
      // 2. Static routes (only install if exitInterface is up or nextHop resolves).
      for (final sr in dev.config.staticRoutes) {
        if (sr.exitInterface != null) {
          if (!dev.runtime.portState(sr.exitInterface!).lineProtocolUp) continue;
        }
        list.add(
          RouteEntry(
            network: sr.mask.networkOf(sr.network),
            mask: sr.mask,
            nextHop: sr.nextHop,
            egressInterface: sr.exitInterface,
            source: RouteSource.staticRoute,
            adminDistance: sr.ad,
            metric: 0,
          ),
        );
      }

      // 3. Dynamic routes (RIP / OSPF) from runtime (only if egress interface is up).
      for (final dr in dev.runtime.dynamicRoutes) {
        if (dr.egressInterface != null &&
            !dev.runtime.portState(dr.egressInterface!).lineProtocolUp) {
          continue;
        }
        list.add(dr);
      }
    } else {
      // End host / L2 switch default gateway.
      final gw = dev.config.host?.gateway ?? dev.config.defaultGateway;
      if (gw != null) {
        final egress = _findConnectedInterfaceFor(list, gw);
        if (egress != null) {
          list.add(
            RouteEntry(
              network: Ipv4Address.zero,
              mask: SubnetMask.fromPrefixLength(0),
              nextHop: gw,
              egressInterface: egress,
              source: RouteSource.staticRoute,
              adminDistance: 1,
              metric: 0,
            ),
          );
        }
      }
    }

    // Deduplicate identical (network, mask): pick lowest AD, then lowest metric.
    final best = <(Ipv4Address, SubnetMask), RouteEntry>{};
    for (final r in list) {
      final key = (r.network, r.mask);
      final cur = best[key];
      if (cur == null ||
          r.adminDistance < cur.adminDistance ||
          (r.adminDistance == cur.adminDistance && r.metric < cur.metric)) {
        best[key] = r;
      }
    }

    final sorted = best.values.toList()
      ..sort((a, b) {
        final p = b.mask.prefixLength.compareTo(a.mask.prefixLength);
        if (p != 0) return p;
        return a.network.compareTo(b.network);
      });
    return RoutingTable(sorted);
  }

  static String? _findConnectedInterfaceFor(List<RouteEntry> connected, Ipv4Address ip) {
    for (final r in connected) {
      if (r.source == RouteSource.connected && r.mask.contains(r.network, ip)) {
        return r.egressInterface;
      }
    }
    return null;
  }

  /// Longest-prefix match returning the best matching [RouteEntry].
  RouteEntry? lookup(Ipv4Address dst) {
    for (final r in entries) {
      if (r.mask.contains(r.network, dst)) return r;
    }
    return null;
  }

  /// Resolves [dst] recursively (max depth 8) to concrete `(route, egressInterface, nextHopIp)`.
  ResolvedRoute? resolve(Ipv4Address dst) {
    final top = lookup(dst);
    if (top == null) return null;
    var current = top;
    var target = dst;
    for (var depth = 0; depth < 8; depth++) {
      if (current.egressInterface != null) {
        final nextHop = current.source == RouteSource.connected
            ? target
            : (current.nextHop ?? target);
        return (route: top, egressInterface: current.egressInterface!, nextHopIp: nextHop);
      }
      final nh = current.nextHop;
      if (nh == null) return null;
      final nhRoute = lookup(nh);
      if (nhRoute == null) return null;
      if (nhRoute.source == RouteSource.connected && nhRoute.egressInterface != null) {
        return (route: top, egressInterface: nhRoute.egressInterface!, nextHopIp: nh);
      }
      target = nh;
      current = nhRoute;
    }
    return null;
  }

  /// Checks whether assigning [ip]/[mask] on [ifaceName] overlaps another configured interface on [dev].
  /// Returns the conflicting interface name, or `null` if no overlap exists.
  static String? validateNoOverlap(
    DeviceNode dev,
    String ifaceName,
    Ipv4Address ip,
    SubnetMask mask,
  ) {
    for (final entry in dev.config.interfaces.entries) {
      if (entry.key == ifaceName) continue;
      final other = entry.value;
      if (other.ip == null || other.mask == null) continue;
      if (SubnetMask.overlaps(ip, mask, other.ip!, other.mask!)) {
        return entry.key;
      }
    }
    return null;
  }
}
