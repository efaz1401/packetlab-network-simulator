import '../model/enums.dart';
import '../net/network_types.dart';
import 'link_frame.dart';

/// Dynamic Trunking Protocol (DTP) advertisement frame payload.
final class DtpPacket extends PduPayload {
  const DtpPacket({
    required this.adminMode,
    required this.nonegotiate,
  });

  static final MacAddress multicastMac = MacAddress.parse('01:00:0C:CC:CC:CC');
  static const int etherTypeValue = 0x2004;

  final SwitchportMode adminMode;
  final bool nonegotiate;

  @override
  ProtocolType get protocolType => ProtocolType.dtp;

  @override
  String get shortSummary => 'DTP (${adminMode.name})';

  @override
  Map<String, String> toHeaderFields() => {
        'Admin Mode': adminMode.name,
        'No Negotiate': nonegotiate ? 'Yes' : 'No',
      };
}

/// Cisco Discovery Protocol (CDP) neighbor advertisement frame payload.
final class CdpPacket extends PduPayload {
  const CdpPacket({
    required this.deviceId,
    required this.hostname,
    required this.portId,
    required this.platform,
    this.holdTimeSec = 180,
  });

  static final MacAddress multicastMac = MacAddress.parse('01:00:0C:CC:CC:CC');
  static const int etherTypeValue = 0x2000;

  final String deviceId;
  final String hostname;
  final String portId;
  final String platform;
  final int holdTimeSec;

  @override
  ProtocolType get protocolType => ProtocolType.cdp;

  @override
  String get shortSummary => 'CDP ($hostname / $portId)';

  @override
  Map<String, String> toHeaderFields() => {
        'Device ID': hostname,
        'Port ID': portId,
        'Platform': platform,
        'Holdtime': '${holdTimeSec}s',
      };
}

/// IEEE 802.1D Spanning Tree Bridge Protocol Data Unit (BPDU) payload.
final class BpduPacket extends PduPayload {
  const BpduPacket({
    required this.rootPriority,
    required this.rootMac,
    required this.rootPathCost,
    required this.senderPriority,
    required this.senderMac,
    required this.senderPortIndex,
    this.maxAgeSec = 20,
    this.helloTimeSec = 2,
    this.forwardDelaySec = 15,
  });

  static final MacAddress multicastMac = MacAddress.parse('01:80:C2:00:00:00');
  static const int etherTypeValue = 0x4242;

  final int rootPriority;
  final MacAddress rootMac;
  final int rootPathCost;
  final int senderPriority;
  final MacAddress senderMac;
  final int senderPortIndex;
  final int maxAgeSec;
  final int helloTimeSec;
  final int forwardDelaySec;

  @override
  ProtocolType get protocolType => ProtocolType.stp;

  @override
  String get shortSummary =>
      'STP BPDU Root=$rootPriority:${rootMac.toCiscoString()} Cost=$rootPathCost';

  @override
  Map<String, String> toHeaderFields() => {
        'Root Bridge ID': '$rootPriority.${rootMac.toCiscoString()}',
        'Root Path Cost': '$rootPathCost',
        'Sender Bridge ID': '$senderPriority.${senderMac.toCiscoString()}',
        'Port ID': '128.$senderPortIndex',
        'Hello Time': '${helloTimeSec}s',
        'Max Age': '${maxAgeSec}s',
        'Forward Delay': '${forwardDelaySec}s',
      };
}
