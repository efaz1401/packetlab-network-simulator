import '../model/enums.dart';
import '../net/network_types.dart';
import 'link_frame.dart';

/// IPv4 packet payload (EtherType `0x0800`).
final class Ipv4Packet extends PduPayload {
  final Ipv4Address srcIp;
  final Ipv4Address dstIp;
  final int ttl;
  final int protocol; // 1=ICMP, 6=TCP, 17=UDP, 89=OSPF
  final int dscp;
  final PduPayload payload;

  const Ipv4Packet({
    required this.srcIp,
    required this.dstIp,
    required this.ttl,
    required this.protocol,
    required this.payload,
    this.dscp = 0,
  });

  Ipv4Packet copyWith({
    Ipv4Address? srcIp,
    Ipv4Address? dstIp,
    int? ttl,
    PduPayload? payload,
  }) =>
      Ipv4Packet(
        srcIp: srcIp ?? this.srcIp,
        dstIp: dstIp ?? this.dstIp,
        ttl: ttl ?? this.ttl,
        protocol: protocol,
        payload: payload ?? this.payload,
        dscp: dscp,
      );

  Ipv4Packet withTtl(int nextTtl) => copyWith(ttl: nextTtl);

  @override
  ProtocolType get protocolType => payload.protocolType;

  @override
  Map<String, String> toHeaderFields() => {
        'Version': '4',
        'IHL': '5 (20 bytes)',
        'DSCP/ToS': '0x${dscp.toRadixString(16).toUpperCase().padLeft(2, '0')}',
        'TTL': '$ttl',
        'Protocol': '$protocol (${_protoName(protocol)})',
        'Source IP': srcIp.toString(),
        'Destination IP': dstIp.toString(),
      };

  @override
  Map<String, Map<String, String>> toHeaderSections() => {
        'IPv4': toHeaderFields(),
        ...payload.toHeaderSections(),
      };

  static String _protoName(int p) => switch (p) {
        1 => 'ICMP',
        6 => 'TCP',
        17 => 'UDP',
        89 => 'OSPF',
        _ => 'Other',
      };

  @override
  String get shortSummary => 'IPv4 $srcIp -> $dstIp (TTL=$ttl) ${payload.shortSummary}';
}

/// ICMPv4 packet (`protocol == 1`).
final class IcmpPacket extends PduPayload {
  static const int typeEchoReply = 0;
  static const int typeDestUnreachable = 3;
  static const int typeEchoRequest = 8;
  static const int typeTimeExceeded = 11;

  final int type;
  final int code;
  final int identifier;
  final int sequence;
  final Ipv4Address? originalDstIp;

  const IcmpPacket({
    required this.type,
    this.code = 0,
    this.identifier = 0,
    this.sequence = 0,
    this.originalDstIp,
  });

  IcmpPacket copyWith({int? identifier}) => IcmpPacket(
        type: type,
        code: code,
        identifier: identifier ?? this.identifier,
        sequence: sequence,
        originalDstIp: originalDstIp,
      );

  @override
  ProtocolType get protocolType => ProtocolType.icmp;

  String get typeName => switch (type) {
        typeEchoReply => 'Echo Reply (0)',
        typeDestUnreachable => 'Destination Unreachable (3)',
        typeEchoRequest => 'Echo Request (8)',
        typeTimeExceeded => 'Time Exceeded (11)',
        _ => 'Type $type',
      };

  @override
  Map<String, String> toHeaderFields() => {
        'ICMP Type': typeName,
        'Code': '$code',
        'Identifier': '$identifier',
        'Sequence': '$sequence',
      };

  @override
  String get shortSummary => 'ICMP $typeName seq=$sequence';
}
