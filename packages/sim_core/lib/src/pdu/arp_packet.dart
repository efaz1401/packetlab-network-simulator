import '../model/enums.dart';
import '../net/network_types.dart';
import 'link_frame.dart';

/// ARP Request or Reply payload (EtherType `0x0806`).
final class ArpPacket extends PduPayload {
  final bool isRequest;
  final MacAddress senderMac;
  final Ipv4Address senderIp;
  final MacAddress targetMac;
  final Ipv4Address targetIp;

  const ArpPacket({
    required this.isRequest,
    required this.senderMac,
    required this.senderIp,
    required this.targetMac,
    required this.targetIp,
  });

  @override
  ProtocolType get protocolType => ProtocolType.arp;

  @override
  Map<String, String> toHeaderFields() => {
        'Hardware Type': '0x0001 (Ethernet)',
        'Protocol Type': '0x0800 (IPv4)',
        'Opcode': isRequest ? '0x0001 (ARP Request)' : '0x0002 (ARP Reply)',
        'Source MAC': senderMac.toCiscoString(),
        'Source IP': senderIp.toString(),
        'Target MAC': targetMac.toCiscoString(),
        'Target IP': targetIp.toString(),
      };

  @override
  String get shortSummary => isRequest
      ? 'ARP Request: Who has $targetIp? Tell $senderIp'
      : 'ARP Reply: $senderIp is at ${senderMac.toCiscoString()}';
}
