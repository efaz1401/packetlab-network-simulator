import '../engine/frame_event.dart';
import '../engine/simulation_engine.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/enums.dart';
import '../net/network_types.dart';
import '../pdu/ipv4_icmp_packet.dart';
import '../pdu/l4_l7_packets.dart';
import '../pdu/link_frame.dart';
import 'protocol_module.dart';

typedef UdpPortHandler = void Function(
  DeviceNode device,
  String ingressIface,
  LinkFrame frame,
  Ipv4Packet ipv4,
  UdpDatagram udp,
  SimulationEngine engine,
  List<OsiLayerStep> inLayers,
);

/// Layer 4 UDP multiplexer/demultiplexer (DHCP 67/68, DNS 53, RIPv2 520).
final class UdpModule implements ProtocolModule {
  final Map<int, UdpPortHandler> _handlers = <int, UdpPortHandler>{};
  UdpPortHandler? onDhcp;
  UdpPortHandler? onDns;
  UdpPortHandler? onRip;

  @override
  void start(DeviceNode device, SimulationEngine engine) {}

  @override
  void stop(DeviceNode device, SimulationEngine engine) {}

  void registerPort(int port, UdpPortHandler handler) {
    _handlers[port] = handler;
  }

  bool sendDatagram(
    DeviceNode dev, {
    required Ipv4Address dstIp,
    required int srcPort,
    required int dstPort,
    required PduPayload payload,
    Ipv4Address? srcIpOverride,
    String? forceEgressInterface,
    int? ttl,
    String? pduTagId,
    required SimulationEngine engine,
    List<OsiLayerStep>? upperOutLayers,
  }) {
    final udp = UdpDatagram(
      srcPort: srcPort,
      dstPort: dstPort,
      payload: payload,
    );
    final outLayers = <OsiLayerStep>[
      ...?upperOutLayers,
      OsiLayerStep(
        layerNumber: 4,
        summary: 'UDP Src Port: $srcPort, Dst Port: $dstPort',
        details: ['Encapsulating ${payload.shortSummary} into UDP datagram.'],
        action: OsiAction.encapsulate,
      ),
    ];
    return engine.stackFor(dev.id).ipv4!.sendPacket(
      dev,
      dstIp: dstIp,
      protocol: 17,
      payload: udp,
      srcIpOverride: srcIpOverride,
      forceEgressInterface: forceEgressInterface,
      ttl: ttl,
      pduTagId: pduTagId,
      upperOutLayers: outLayers,
      engine: engine,
    );
  }

  void handleIngress(
    DeviceNode dev,
    String ingressIface,
    LinkFrame frame,
    Ipv4Packet ipv4,
    SimulationEngine engine,
    List<OsiLayerStep> inLayers,
  ) {
    if (ipv4.payload is! UdpDatagram) return;
    final udp = ipv4.payload as UdpDatagram;
    inLayers.add(
      OsiLayerStep(
        layerNumber: 4,
        summary: 'UDP Src Port: ${udp.srcPort}, Dst Port: ${udp.dstPort}',
        details: ['Decapsulating UDP datagram (${udp.payload.shortSummary}).'],
        action: OsiAction.deEncapsulate,
      ),
    );

    if ((udp.dstPort == 67 || udp.dstPort == 68) && onDhcp != null) {
      onDhcp!(dev, ingressIface, frame, ipv4, udp, engine, inLayers);
      return;
    }
    if ((udp.dstPort == 53 || udp.srcPort == 53) && onDns != null) {
      onDns!(dev, ingressIface, frame, ipv4, udp, engine, inLayers);
      return;
    }
    if (udp.dstPort == 520 && onRip != null) {
      onRip!(dev, ingressIface, frame, ipv4, udp, engine, inLayers);
      return;
    }
    final custom = _handlers[udp.dstPort];
    if (custom != null) {
      custom(dev, ingressIface, frame, ipv4, udp, engine, inLayers);
    } else {
      final physPort =
          dev.config.interfaces[ingressIface]?.parentInterfaceName ??
          ingressIface;
      final peerId = dev.tryPort(physPort) != null
          ? engine.topology.findPeer(PortRef(dev.id, physPort))?.device.id
          : null;
      engine.recordFrameEvent(
        protocol: udp.protocolType,
        lastDeviceId: peerId,
        atDeviceId: dev.id,
        ingressPortName: physPort,
        inboundFrame: frame,
        inLayers: inLayers,
      );
    }
    engine.notifyUdpDelivered(dev, ipv4, udp);
  }
}
