import '../model/enums.dart';
import '../net/network_types.dart';
import 'link_frame.dart';

/// Layer 4 UDP datagram carrying DHCP, DNS, or RIPv2 payloads.
final class UdpDatagram extends PduPayload {
  const UdpDatagram({
    required this.srcPort,
    required this.dstPort,
    required this.payload,
  });

  final int srcPort;
  final int dstPort;
  final PduPayload payload;

  UdpDatagram copyWith({int? srcPort, int? dstPort, PduPayload? payload}) =>
      UdpDatagram(
        srcPort: srcPort ?? this.srcPort,
        dstPort: dstPort ?? this.dstPort,
        payload: payload ?? this.payload,
      );

  @override
  ProtocolType get protocolType => payload.protocolType == ProtocolType.ethernet
      ? ProtocolType.udp
      : payload.protocolType;

  @override
  String get shortSummary => 'UDP $srcPort -> $dstPort (${payload.shortSummary})';

  @override
  Map<String, String> toHeaderFields() => {
        'Source Port': '$srcPort',
        'Destination Port': '$dstPort',
        'Payload': payload.shortSummary,
      };

  @override
  Map<String, Map<String, String>> toHeaderSections() => {
        'UDP': toHeaderFields(),
        ...payload.toHeaderSections(),
      };
}

/// Simplified Layer 4 TCP segment for HTTP (port 80) and Telnet (port 23).
final class TcpSegment extends PduPayload {
  const TcpSegment({
    required this.srcPort,
    required this.dstPort,
    this.syn = false,
    this.ack = false,
    this.fin = false,
    this.rst = false,
    this.seq = 1,
    this.ackNum = 0,
    this.payload,
  });

  final int srcPort;
  final int dstPort;
  final bool syn;
  final bool ack;
  final bool fin;
  final bool rst;
  final int seq;
  final int ackNum;
  final PduPayload? payload;

  TcpSegment copyWith({int? srcPort, int? dstPort, PduPayload? payload}) =>
      TcpSegment(
        srcPort: srcPort ?? this.srcPort,
        dstPort: dstPort ?? this.dstPort,
        syn: syn,
        ack: ack,
        fin: fin,
        rst: rst,
        seq: seq,
        ackNum: ackNum,
        payload: payload ?? this.payload,
      );

  String get flagsText {
    final f = <String>[
      if (syn) 'SYN',
      if (ack) 'ACK',
      if (fin) 'FIN',
      if (rst) 'RST',
    ];
    return f.isEmpty ? 'PSH' : f.join(',');
  }

  @override
  ProtocolType get protocolType => payload?.protocolType ?? ProtocolType.tcp;

  @override
  String get shortSummary =>
      'TCP $srcPort -> $dstPort [$flagsText]${payload != null ? ' ${payload!.shortSummary}' : ''}';

  @override
  Map<String, String> toHeaderFields() => {
        'Source Port': '$srcPort',
        'Destination Port': '$dstPort',
        'Flags': flagsText,
        'Seq': '$seq',
        'Ack': '$ackNum',
      };

  @override
  Map<String, Map<String, String>> toHeaderSections() => {
        'TCP': toHeaderFields(),
        if (payload != null) ...payload!.toHeaderSections(),
      };
}

enum DhcpMessageType { discover, offer, request, ack, nak, release }

/// Layer 7 DHCP DORA message payload.
final class DhcpPacket extends PduPayload {
  const DhcpPacket({
    required this.messageType,
    required this.xid,
    required this.clientMac,
    this.offeredIp,
    this.mask,
    this.routerIp,
    this.dnsIp,
    this.serverIp,
    this.giaddr,
  });

  final DhcpMessageType messageType;
  final int xid;
  final MacAddress clientMac;
  final Ipv4Address? offeredIp;
  final SubnetMask? mask;
  final Ipv4Address? routerIp;
  final Ipv4Address? dnsIp;
  final Ipv4Address? serverIp;
  final Ipv4Address? giaddr;

  @override
  ProtocolType get protocolType => ProtocolType.dhcp;

  @override
  String get shortSummary =>
      'DHCP ${messageType.name.toUpperCase()}${offeredIp != null ? ' $offeredIp' : ''}';

  @override
  Map<String, String> toHeaderFields() => {
        'Message Type': messageType.name.toUpperCase(),
        'Transaction ID': '0x${xid.toRadixString(16).toUpperCase()}',
        'Client MAC': clientMac.toCiscoString(),
        if (offeredIp != null) 'Your IP': offeredIp.toString(),
        if (mask != null) 'Subnet Mask': mask.toString(),
        if (routerIp != null) 'Default Router': routerIp.toString(),
        if (dnsIp != null) 'DNS Server': dnsIp.toString(),
        if (serverIp != null) 'Server IP': serverIp.toString(),
        if (giaddr != null) 'Relay GIADDR': giaddr.toString(),
      };
}

/// Layer 7 DNS Query / Response payload.
final class DnsPacket extends PduPayload {
  const DnsPacket({
    required this.queryId,
    required this.isResponse,
    required this.queryName,
    this.answerIp,
    this.canonicalName,
    this.nxDomain = false,
  });

  final int queryId;
  final bool isResponse;
  final String queryName;
  final Ipv4Address? answerIp;
  final String? canonicalName;
  final bool nxDomain;

  @override
  ProtocolType get protocolType => ProtocolType.dns;

  @override
  String get shortSummary => isResponse
      ? 'DNS Resp $queryName -> ${nxDomain ? 'NXDOMAIN' : (answerIp ?? '?')}'
      : 'DNS Query A $queryName';

  @override
  Map<String, String> toHeaderFields() => {
        'Query ID': '$queryId',
        'Type': isResponse ? 'Response' : 'Query',
        'Name': queryName,
        if (canonicalName != null) 'CNAME': canonicalName!,
        if (answerIp != null) 'Answer A': answerIp.toString(),
        if (nxDomain) 'Status': 'NXDOMAIN',
      };
}

/// Layer 7 HTTP Request / Response payload.
final class HttpPacket extends PduPayload {
  const HttpPacket({
    required this.isResponse,
    this.method = 'GET',
    this.path = '/index.html',
    this.host = '',
    this.statusCode = 200,
    this.body = '',
  });

  final bool isResponse;
  final String method;
  final String path;
  final String host;
  final int statusCode;
  final String body;

  @override
  ProtocolType get protocolType => ProtocolType.http;

  @override
  String get shortSummary =>
      isResponse ? 'HTTP/1.1 $statusCode' : 'HTTP $method $path';

  @override
  Map<String, String> toHeaderFields() => {
        if (!isResponse) 'Request': '$method $path HTTP/1.1',
        if (!isResponse && host.isNotEmpty) 'Host': host,
        if (isResponse) 'Status': 'HTTP/1.1 $statusCode',
        if (isResponse) 'Content-Length': '${body.length}',
      };
}

/// Layer 7 lightweight simulated Telnet control packet.
final class TelnetPacket extends PduPayload {
  const TelnetPacket({required this.text});

  final String text;

  @override
  ProtocolType get protocolType => ProtocolType.telnet;

  @override
  String get shortSummary => 'TELNET $text';

  @override
  Map<String, String> toHeaderFields() => {'Data': text};
}

/// Layer 7 lightweight simulated SSHv2 control packet.
final class SshPacket extends PduPayload {
  const SshPacket({required this.text, this.version = 2});

  final String text;
  final int version;

  @override
  ProtocolType get protocolType => ProtocolType.ssh;

  @override
  String get shortSummary => 'SSHv$version $text';

  @override
  Map<String, String> toHeaderFields() => {
        'Version': 'SSH-$version.0',
        'Data': text,
      };
}

/// Generic application payload used for custom Complex PDU UDP/TCP probes.
final class ComplexDataPacket extends PduPayload {
  const ComplexDataPacket({
    required this.protocolType,
    this.label = 'Data',
  });

  @override
  final ProtocolType protocolType;
  final String label;

  @override
  String get shortSummary => label;

  @override
  Map<String, String> toHeaderFields() => {'Payload': label};
}
