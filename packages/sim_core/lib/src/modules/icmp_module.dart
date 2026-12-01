import '../engine/frame_event.dart';
import '../engine/simulation_engine.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/enums.dart';
import '../pdu/ipv4_icmp_packet.dart';
import '../pdu/link_frame.dart';
import 'protocol_module.dart';

typedef IcmpReceiveCallback = void Function(
  DeviceNode receiver,
  Ipv4Packet ipv4,
  IcmpPacket icmp,
  int timestampMs,
);

/// Handles ICMP Echo Request/Reply, Time Exceeded, and Destination Unreachable.
final class IcmpModule implements ProtocolModule {
  final List<IcmpReceiveCallback> _listeners = <IcmpReceiveCallback>[];

  @override
  void start(DeviceNode device, SimulationEngine engine) {}

  @override
  void stop(DeviceNode device, SimulationEngine engine) {
    _listeners.clear();
  }

  void addListener(IcmpReceiveCallback cb) => _listeners.add(cb);
  void removeListener(IcmpReceiveCallback cb) => _listeners.remove(cb);

  void handleIngress(
    DeviceNode dev,
    String ingressIface,
    LinkFrame frame,
    Ipv4Packet ipv4,
    IcmpPacket icmp,
    SimulationEngine engine,
    List<OsiLayerStep> inLayers,
  ) {
    final physPort = dev.config.interfaces[ingressIface]?.parentInterfaceName ?? ingressIface;
    final peerId = dev.tryPort(physPort) != null
        ? engine.topology.findPeer(PortRef(dev.id, physPort))?.device.id
        : null;

    if (icmp.type == IcmpPacket.typeEchoRequest) {
      inLayers.add(
        OsiLayerStep(
          layerNumber: 3,
          summary: 'ICMP Echo Request (seq=${icmp.sequence})',
          details: ['Received ICMP Echo Request from ${ipv4.srcIp}. Preparing Echo Reply.'],
          action: OsiAction.accept,
        ),
      );
      final reply = IcmpPacket(
        type: IcmpPacket.typeEchoReply,
        code: 0,
        identifier: icmp.identifier,
        sequence: icmp.sequence,
      );
      final outLayers = <OsiLayerStep>[
        OsiLayerStep(
          layerNumber: 3,
          summary: 'ICMP Echo Reply (seq=${icmp.sequence})',
          details: ['Sending ICMP Echo Reply to ${ipv4.srcIp}.'],
          action: OsiAction.encapsulate,
        ),
      ];
      engine.recordFrameEvent(
        protocol: ProtocolType.icmp,
        lastDeviceId: peerId,
        atDeviceId: dev.id,
        ingressPortName: physPort,
        egressPortNames: [physPort],
        inboundFrame: frame,
        inLayers: inLayers,
        outLayers: outLayers,
      );
      engine.stackFor(dev.id).ipv4!.sendPacket(
            dev,
            dstIp: ipv4.srcIp,
            srcIpOverride: ipv4.dstIp.isBroadcast || ipv4.dstIp.isMulticast
                ? dev.config.interfaces[ingressIface]?.ip
                : ipv4.dstIp,
            protocol: 1,
            payload: reply,
            engine: engine,
          );
      return;
    }

    // Reply / Time Exceeded / Dest Unreachable -> accept and notify waiting Ping/Traceroute/SimplePDU jobs.
    inLayers.add(
      OsiLayerStep(
        layerNumber: 3,
        summary: 'ICMP ${icmp.typeName}',
        details: ['Accepted ICMP ${icmp.typeName} from ${ipv4.srcIp}.'],
        action: OsiAction.accept,
      ),
    );
    engine.recordFrameEvent(
      protocol: ProtocolType.icmp,
      lastDeviceId: peerId,
      atDeviceId: dev.id,
      ingressPortName: physPort,
      inboundFrame: frame,
      inLayers: inLayers,
    );
    for (final cb in List<IcmpReceiveCallback>.of(_listeners)) {
      cb(dev, ipv4, icmp, engine.clockMs);
    }
  }
}
