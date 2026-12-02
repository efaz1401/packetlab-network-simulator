import '../model/device_config.dart';
import '../model/device_node.dart';
import '../net/network_types.dart';
import '../pdu/ipv4_icmp_packet.dart';
import '../pdu/l4_l7_packets.dart';

/// Result of evaluating an IPv4 packet against a Cisco Standard or Extended ACL.
final class AclEvalResult {
  final bool permitted;
  final int? matchedRuleIndex;
  final String? matchedRuleText;
  final bool implicitDeny;
  final String aclName;

  const AclEvalResult({
    required this.permitted,
    this.matchedRuleIndex,
    this.matchedRuleText,
    required this.implicitDeny,
    required this.aclName,
  });
}

/// Evaluates IPv4 packets top-down against [DeviceConfig.accessLists] and
/// increments per-rule hit counters on [DeviceRuntime.aclHits].
final class AclEvaluator {
  AclEvaluator._();

  static AclEvalResult evaluate(DeviceNode dev, String aclName, Ipv4Packet pkt) {
    final acl = dev.config.accessLists[aclName];
    if (acl == null) {
      // Cisco IOS permits traffic when an applied ACL ID/name is undefined.
      return AclEvalResult(
        permitted: true,
        implicitDeny: false,
        aclName: aclName,
      );
    }

    final isExtended = acl.type == AclType.extended;
    for (var i = 0; i < acl.entries.length; i++) {
      final entry = acl.entries[i];
      if (_matches(entry, isExtended, pkt)) {
        final hits = dev.runtime.aclHits.putIfAbsent(aclName, () => <int, int>{});
        hits[i] = (hits[i] ?? 0) + 1;
        return AclEvalResult(
          permitted: entry.action == AclAction.permit,
          matchedRuleIndex: i,
          matchedRuleText: entry.toCiscoLine(isExtended),
          implicitDeny: false,
          aclName: aclName,
        );
      }
    }

    return AclEvalResult(
      permitted: false,
      matchedRuleText: isExtended ? 'deny ip any any' : 'deny any',
      implicitDeny: true,
      aclName: aclName,
    );
  }

  static bool _matches(AclEntry entry, bool isExtended, Ipv4Packet pkt) {
    if (entry.srcIp != null &&
        !SubnetMask.matchesWildcard(
          entry.srcIp!,
          entry.srcWildcard ?? Ipv4Address.zero,
          pkt.srcIp,
        )) {
      return false;
    }
    if (!isExtended) return true;

    final protoOk = switch (entry.protocol) {
      AclProtocol.ip => true,
      AclProtocol.icmp => pkt.protocol == 1,
      AclProtocol.tcp => pkt.protocol == 6,
      AclProtocol.udp => pkt.protocol == 17,
    };
    if (!protoOk) return false;

    if (entry.dstIp != null &&
        !SubnetMask.matchesWildcard(
          entry.dstIp!,
          entry.dstWildcard ?? Ipv4Address.zero,
          pkt.dstIp,
        )) {
      return false;
    }

    if (entry.dstPortEq != null) {
      final payload = pkt.payload;
      if (entry.protocol == AclProtocol.tcp) {
        if (payload is! TcpSegment || payload.dstPort != entry.dstPortEq) {
          return false;
        }
      } else if (entry.protocol == AclProtocol.udp) {
        if (payload is! UdpDatagram || payload.dstPort != entry.dstPortEq) {
          return false;
        }
      } else {
        return false;
      }
    }
    return true;
  }
}
