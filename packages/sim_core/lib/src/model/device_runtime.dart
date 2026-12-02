import '../net/network_types.dart';
import 'enums.dart';

final class OperationalPortState {
  bool carrierUp;
  bool lineProtocolUp;
  int rxPackets;
  int txPackets;
  OperationalSwitchMode switchMode;
  bool errDisabled;
  int securityViolations;
  Set<MacAddress> secureLearnedMacs;
  MacAddress? lastViolationMac;

  OperationalPortState({
    this.carrierUp = false,
    this.lineProtocolUp = false,
    this.rxPackets = 0,
    this.txPackets = 0,
    this.switchMode = OperationalSwitchMode.access,
    this.errDisabled = false,
    this.securityViolations = 0,
    Set<MacAddress>? secureLearnedMacs,
    this.lastViolationMac,
  }) : secureLearnedMacs = secureLearnedMacs ?? <MacAddress>{};
}

final class CamEntry {
  final MacAddress mac;
  final int vlanId;
  final String portName;
  int learnedAtMs;
  final bool isStatic;

  CamEntry({
    required this.mac,
    required this.vlanId,
    required this.portName,
    required this.learnedAtMs,
    this.isStatic = false,
  });
}

final class ArpEntry {
  final Ipv4Address ip;
  final MacAddress mac;
  final String interfaceName;
  int expiresAtMs;
  final bool isStatic;

  ArpEntry({
    required this.ip,
    required this.mac,
    required this.interfaceName,
    required this.expiresAtMs,
    this.isStatic = false,
  });
}

final class PendingArp {
  final String interfaceName;
  final Ipv4Address nextHopIp;
  final Object queuedPacket;
  final int createdAtMs;
  final int? dot1qVlanId;
  final String? pduTagId;

  PendingArp({
    required this.interfaceName,
    required this.nextHopIp,
    required this.queuedPacket,
    required this.createdAtMs,
    this.dot1qVlanId,
    this.pduTagId,
  });
}

final class RouteEntry {
  final Ipv4Address network;
  final SubnetMask mask;
  final Ipv4Address? nextHop;
  final String? egressInterface;
  final RouteSource source;
  final int adminDistance;
  final int metric;
  int updatedAtMs;

  RouteEntry({
    required this.network,
    required this.mask,
    this.nextHop,
    this.egressInterface,
    required this.source,
    required this.adminDistance,
    required this.metric,
    this.updatedAtMs = 0,
  });
}

final class StpRuntime {
  int rootPriority = 32769;
  MacAddress rootMac = MacAddress.zero;
  int rootCost = 0;
  String? rootPortName;
  bool isRootBridge = true;
  final Map<String, StpPortState> portStates = <String, StpPortState>{};
  final Map<String, String> portRoles = <String, String>{};
  final Map<String, int> stateEnteredAtMs = <String, int>{};

  void clear() {
    rootCost = 0;
    rootPortName = null;
    isRootBridge = true;
    portStates.clear();
    portRoles.clear();
    stateEnteredAtMs.clear();
  }
}

final class CdpNeighbor {
  final String deviceId;
  final String localPort;
  final String remotePort;
  final String platform;
  int lastSeenMs;

  CdpNeighbor({
    required this.deviceId,
    required this.localPort,
    required this.remotePort,
    required this.platform,
    required this.lastSeenMs,
  });
}

final class DhcpBinding {
  final Ipv4Address ip;
  final MacAddress clientMac;
  final String poolName;
  final int leasedAtMs;

  DhcpBinding({
    required this.ip,
    required this.clientMac,
    required this.poolName,
    required this.leasedAtMs,
  });
}

final class HostLease {
  final Ipv4Address ip;
  final SubnetMask mask;
  final Ipv4Address? gateway;
  final Ipv4Address? dns;
  final Ipv4Address serverIp;

  const HostLease({
    required this.ip,
    required this.mask,
    this.gateway,
    this.dns,
    required this.serverIp,
  });
}

final class OspfNeighbor {
  final Ipv4Address routerId;
  final Ipv4Address peerIp;
  final String interfaceName;
  String state; // 'FULL/  -'
  int lastHelloMs;

  OspfNeighbor({
    required this.routerId,
    required this.peerIp,
    required this.interfaceName,
    this.state = 'FULL/  -',
    required this.lastHelloMs,
  });
}

final class OspfLsaLink {
  final Ipv4Address network;
  final SubnetMask mask;
  final int cost;
  final Ipv4Address? neighborRouterId;
  final Ipv4Address? peerIp;

  const OspfLsaLink({
    required this.network,
    required this.mask,
    required this.cost,
    this.neighborRouterId,
    this.peerIp,
  });
}

final class OspfRouterLsa {
  final Ipv4Address routerId;
  final int seq;
  final List<OspfLsaLink> links;

  const OspfRouterLsa({required this.routerId, required this.seq, required this.links});
}

final class OspfRuntime {
  Ipv4Address? electedRouterId;
  Ipv4Address? selfLsaRouterId;
  int lsaSeq = 0;
  final Map<Ipv4Address, OspfNeighbor> neighbors = <Ipv4Address, OspfNeighbor>{};
  final Map<Ipv4Address, OspfRouterLsa> lsdb = <Ipv4Address, OspfRouterLsa>{};
  final Set<Ipv4Address> retiredRouterIds = <Ipv4Address>{};

  void clear() {
    electedRouterId = null;
    selfLsaRouterId = null;
    lsaSeq = 0;
    neighbors.clear();
    lsdb.clear();
    retiredRouterIds.clear();
  }
}

final class RipRuntime {
  final Map<(Ipv4Address, SubnetMask), RouteEntry> learned = <(Ipv4Address, SubnetMask), RouteEntry>{};

  void clear() => learned.clear();
}

/// Active dynamic/static NAT translation table row.
final class NatTranslationEntry {
  final String protocol;
  final Ipv4Address insideLocal;
  final int insideLocalPort;
  final Ipv4Address insideGlobal;
  final int insideGlobalPort;
  final Ipv4Address outsideLocal;
  final int outsidePort;
  int expiresAtMs;
  final bool isStatic;

  NatTranslationEntry({
    required this.protocol,
    required this.insideLocal,
    required this.insideLocalPort,
    required this.insideGlobal,
    required this.insideGlobalPort,
    required this.outsideLocal,
    required this.outsidePort,
    required this.expiresAtMs,
    this.isStatic = false,
  });
}

/// Volatile runtime state of a device. Never serialized to `.apt.json`.
final class DeviceRuntime {
  final Map<String, OperationalPortState> ports = <String, OperationalPortState>{};
  final Map<(int, MacAddress), CamEntry> cam = <(int, MacAddress), CamEntry>{};
  final Map<Ipv4Address, ArpEntry> arp = <Ipv4Address, ArpEntry>{};
  final List<PendingArp> pendingArp = <PendingArp>[];
  final StpRuntime stp = StpRuntime();
  final List<CdpNeighbor> cdpNeighbors = <CdpNeighbor>[];
  final List<RouteEntry> dynamicRoutes = <RouteEntry>[];
  final Map<MacAddress, DhcpBinding> dhcpBindings = <MacAddress, DhcpBinding>{};
  HostLease? hostLease;
  final RipRuntime rip = RipRuntime();
  final OspfRuntime ospf = OspfRuntime();
  final Map<String, Map<int, int>> aclHits = <String, Map<int, int>>{};
  final List<NatTranslationEntry> natTranslations = <NatTranslationEntry>[];
  int natHits = 0;
  int natMisses = 0;
  int _nextPatPort = 1024;
  String? ipConflictWarning;

  int allocatePatPort() {
    final port = _nextPatPort++;
    if (_nextPatPort > 65535) _nextPatPort = 1024;
    return port;
  }

  OperationalPortState portState(String name) =>
      ports.putIfAbsent(name, OperationalPortState.new);

  void clear() {
    ports.clear();
    cam.clear();
    arp.clear();
    pendingArp.clear();
    stp.clear();
    cdpNeighbors.clear();
    dynamicRoutes.clear();
    dhcpBindings.clear();
    hostLease = null;
    rip.clear();
    ospf.clear();
    aclHits.clear();
    natTranslations.clear();
    natHits = 0;
    natMisses = 0;
    _nextPatPort = 1024;
    ipConflictWarning = null;
  }
}
