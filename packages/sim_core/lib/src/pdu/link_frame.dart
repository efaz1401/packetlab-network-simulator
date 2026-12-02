import '../model/enums.dart';
import '../net/network_types.dart';

/// Base class for all L2+ protocol payloads carried inside a [LinkFrame].
abstract base class PduPayload {
  const PduPayload();

  ProtocolType get protocolType;

  /// Key-value header fields displayed in Inbound/Outbound PDU Details.
  Map<String, String> toHeaderFields();

  /// Structured multi-layer sections displayed in PDU Details (e.g. IPv4 + UDP + DNS).
  Map<String, Map<String, String>> toHeaderSections() => {
        protocolType.name.toUpperCase(): toHeaderFields(),
      };

  String get shortSummary;
}

/// Simple opaque payload useful in L1/L2 unit tests.
final class RawPayload extends PduPayload {
  final String label;

  const RawPayload(this.label);

  @override
  ProtocolType get protocolType => ProtocolType.ethernet;

  @override
  Map<String, String> toHeaderFields() => {'Payload': label};

  @override
  String get shortSummary => label;
}

/// Sealed L2 link frame transmitted over a wire (`EthernetFrame` for copper, `HdlcFrame` for Serial WAN).
sealed class LinkFrame {
  final int etherType;
  final PduPayload payload;

  const LinkFrame({required this.etherType, required this.payload});

  ProtocolType get protocolType => payload.protocolType;

  Map<String, Map<String, String>> toSectionedHeaderFields();
}

/// Ethernet II frame (optionally 802.1Q VLAN tagged).
final class EthernetFrame extends LinkFrame {
  final MacAddress srcMac;
  final MacAddress dstMac;
  final int? dot1qVlanId;

  const EthernetFrame({
    required this.srcMac,
    required this.dstMac,
    required super.etherType,
    required super.payload,
    this.dot1qVlanId,
  });

  EthernetFrame withVlanTag(int? vlanId) => EthernetFrame(
        srcMac: srcMac,
        dstMac: dstMac,
        etherType: etherType,
        payload: payload,
        dot1qVlanId: vlanId,
      );

  @override
  Map<String, Map<String, String>> toSectionedHeaderFields() {
    final pidHex = '0x${etherType.toRadixString(16).toUpperCase().padLeft(4, '0')}';
    return switch (payload.protocolType) {
      ProtocolType.stp => {
          'IEEE 802.3': _l2Section(
            lengthOrTypeLabel: 'Length',
            lengthOrTypeValue: '0x0026 (38 bytes)',
          ),
          'IEEE 802.2 LLC': {
            'DSAP': '0x42 (STP)',
            'SSAP': '0x42 (STP)',
            'Control': '0x03',
          },
          ...payload.toHeaderSections(),
        },
      ProtocolType.cdp || ProtocolType.dtp => {
          'IEEE 802.3': _l2Section(
            lengthOrTypeLabel: 'Length',
            lengthOrTypeValue: _snapLengthLabel(),
          ),
          'IEEE 802.2 LLC / SNAP': {
            'DSAP': '0xAA',
            'SSAP': '0xAA',
            'Control': '0x03',
            'OUI': '0x00000C (Cisco)',
            'PID': pidHex,
          },
          ...payload.toHeaderSections(),
        },
      _ => {
          'Ethernet II': _l2Section(
            lengthOrTypeLabel: 'Type',
            lengthOrTypeValue: pidHex,
          ),
          ...payload.toHeaderSections(),
        },
    };
  }

  Map<String, String> _l2Section({
    required String lengthOrTypeLabel,
    required String lengthOrTypeValue,
  }) =>
      {
        'Preamble': '10101010...10101011',
        'Destination MAC': dstMac.toCiscoString(),
        'Source MAC': srcMac.toCiscoString(),
        if (dot1qVlanId != null) '802.1Q TPID': '0x8100',
        if (dot1qVlanId != null) '802.1Q VLAN ID': '$dot1qVlanId',
        lengthOrTypeLabel: lengthOrTypeValue,
        'FCS': '0x00000000 (Valid)',
      };

  String _snapLengthLabel() {
    final len = payload.protocolType == ProtocolType.cdp ? 64 : 42;
    final hex = len.toRadixString(16).toUpperCase().padLeft(4, '0');
    return '0x$hex ($len bytes)';
  }
}

/// Point-to-point Cisco HDLC frame used on Serial WAN links (no MAC addresses, no ARP).
final class HdlcFrame extends LinkFrame {
  const HdlcFrame({
    required super.etherType,
    required super.payload,
  });

  @override
  Map<String, Map<String, String>> toSectionedHeaderFields() => {
        'Cisco HDLC': {
          'Flag': '0x7E',
          'Address': '0x0F (Unicast)',
          'Control': '0x00',
          'Protocol': '0x${etherType.toRadixString(16).toUpperCase().padLeft(4, '0')}',
          'FCS': '0x0000 (Valid)',
        },
        ...payload.toHeaderSections(),
      };
}
