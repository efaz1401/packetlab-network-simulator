import '../model/enums.dart';
import '../net/network_types.dart';
import '../pdu/link_frame.dart';

/// Thrown when a single simulation advance exceeds [SimConstants.maxEventsPerStep].
final class SimulationOverloadException implements Exception {
  final int eventCount;
  final String message;

  const SimulationOverloadException(
    this.eventCount, [
    this.message = 'Too many events (possible broadcast storm). Simulation paused.',
  ]);

  @override
  String toString() => 'SimulationOverloadException($eventCount): $message';
}

/// Single OSI layer processing step shown in the PDU Information sheet.
final class OsiLayerStep {
  final int layerNumber; // 1..7
  final String summary;
  final List<String> details;
  final OsiAction action;

  const OsiLayerStep({
    required this.layerNumber,
    required this.summary,
    required this.details,
    required this.action,
  });
}

/// Recorded hop/frame snapshot for Simulation Mode Event List and OSI PDU Inspector.
final class FrameEvent {
  final String id;
  final int timestampMs;
  final ProtocolType protocol;
  final String? lastDeviceId;
  final String atDeviceId;
  final String? ingressPortName;
  final List<String> egressPortNames;
  final LinkFrame? inboundFrame;
  final LinkFrame? outboundFrame;
  final List<OsiLayerStep> inLayers;
  final List<OsiLayerStep> outLayers;
  final bool dropped;
  final String? dropReason;
  final String? pduTagId;

  const FrameEvent({
    required this.id,
    required this.timestampMs,
    required this.protocol,
    required this.lastDeviceId,
    required this.atDeviceId,
    required this.ingressPortName,
    this.egressPortNames = const <String>[],
    this.inboundFrame,
    this.outboundFrame,
    this.inLayers = const <OsiLayerStep>[],
    this.outLayers = const <OsiLayerStep>[],
    this.dropped = false,
    this.dropReason,
    this.pduTagId,
  });
}

/// Tracks a user-created Simple or Complex PDU in the scenario dock.
final class SimplePduStatus {
  final String id;
  final String sourceDeviceId;
  final String destDeviceId;
  final ProtocolType type;
  PduDeliveryStatus status;
  final String colorHex;
  final int createdAtMs;
  final Ipv4Address? destIp;
  final int? srcPort;
  final int? dstPort;
  final int periodicIntervalMs;
  final String? customLabel;

  SimplePduStatus({
    required this.id,
    required this.sourceDeviceId,
    required this.destDeviceId,
    required this.type,
    required this.status,
    required this.colorHex,
    required this.createdAtMs,
    this.destIp,
    this.srcPort,
    this.dstPort,
    this.periodicIntervalMs = 0,
    this.customLabel,
  });
}

/// Console syslog message emitted by a device.
final class SyslogMessage {
  final String deviceId;
  final int timestampMs;
  final String text;

  const SyslogMessage({
    required this.deviceId,
    required this.timestampMs,
    required this.text,
  });
}
