import '../model/device_runtime.dart';
import '../model/enums.dart';
import '../net/network_types.dart';
import 'link_frame.dart';

/// Single route advertisement inside a RIPv2 Response packet.
final class RipRouteEntry {
  final Ipv4Address network;
  final SubnetMask mask;
  final int metric;

  const RipRouteEntry({
    required this.network,
    required this.mask,
    required this.metric,
  });

  @override
  String toString() => '$network/${mask.prefixLength} metric $metric';
}

/// RIPv2 (UDP port 520, multicast 224.0.0.9) PDU payload.
final class RipPacket extends PduPayload {
  final int command; // 1 = Request, 2 = Response
  final int version; // 1 or 2
  final List<RipRouteEntry> entries;

  const RipPacket({
    this.command = 2,
    this.version = 2,
    required this.entries,
  });

  @override
  ProtocolType get protocolType => ProtocolType.rip;

  @override
  String get shortSummary =>
      'RIPv$version ${command == 1 ? 'Request' : 'Response'} (${entries.length} routes)';

  @override
  Map<String, String> toHeaderFields() => {
        'Command': command == 1 ? '1 (Request)' : '2 (Response)',
        'Version': '$version',
        'Entries': entries.isEmpty
            ? 'none'
            : entries.take(6).map((e) => e.toString()).join(', '),
      };
}

enum OspfMessageType { hello, lsu }

/// Single-area P2P OSPF (IP protocol 89, multicast 224.0.0.5) PDU payload.
final class OspfPacket extends PduPayload {
  final OspfMessageType type;
  final Ipv4Address routerId;
  final int areaId;
  final int helloIntervalSec;
  final int deadIntervalSec;
  final List<Ipv4Address> activeNeighbors;
  final List<OspfRouterLsa> lsas;

  const OspfPacket({
    required this.type,
    required this.routerId,
    this.areaId = 0,
    this.helloIntervalSec = 10,
    this.deadIntervalSec = 40,
    this.activeNeighbors = const [],
    this.lsas = const [],
  });

  @override
  ProtocolType get protocolType => ProtocolType.ospf;

  @override
  String get shortSummary => type == OspfMessageType.hello
      ? 'OSPF Hello (RID $routerId, Area $areaId)'
      : 'OSPF LSU (RID $routerId, ${lsas.length} LSA${lsas.length == 1 ? '' : 's'})';

  @override
  Map<String, String> toHeaderFields() => {
        'Type': type == OspfMessageType.hello ? '1 (Hello)' : '4 (LS Update)',
        'Router ID': routerId.toString(),
        'Area ID': '0.0.0.$areaId',
        if (type == OspfMessageType.hello) ...{
          'Hello Interval': '${helloIntervalSec}s',
          'Dead Interval': '${deadIntervalSec}s',
          'Neighbors': activeNeighbors.isEmpty
              ? 'none'
              : activeNeighbors.map((e) => e.toString()).join(', '),
        } else ...{
          'LSA Count': '${lsas.length}',
        },
      };
}
