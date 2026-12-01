import '../engine/frame_event.dart';
import '../engine/simulation_engine.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/enums.dart';
import '../pdu/arp_packet.dart';
import '../pdu/link_frame.dart';
import 'protocol_module.dart';

/// Layer 2 NIC framing & EtherType demultiplexer for PCs, Servers, Routers, and L3 Switch SVIs/routed ports.
final class NicModule implements ProtocolModule {
  @override
  void start(DeviceNode device, SimulationEngine engine) {}

  @override
  void stop(DeviceNode device, SimulationEngine engine) {}

  void handleIngress(
    DeviceNode dev,
    String ingressIface,
    LinkFrame frame,
    SimulationEngine engine,
    List<OsiLayerStep> inLayers,
  ) {
    final stack = engine.stackFor(dev.id);
    final peerId = dev.tryPort(ingressIface) != null
        ? engine.topology.findPeer(PortRef(dev.id, ingressIface))?.device.id
        : null;

    if (frame is HdlcFrame) {
      inLayers.add(
        OsiLayerStep(
          layerNumber: 2,
          summary: 'Cisco HDLC Point-to-Point',
          details: ['Serial interface $ingressIface decapsulates HDLC frame.'],
          action: OsiAction.deEncapsulate,
        ),
      );
      if (frame.etherType == 0x0800 && stack.onReceiveIpv4 != null) {
        stack.onReceiveIpv4!(dev, ingressIface, frame, engine, inLayers);
      }
      return;
    }

    final eth = frame as EthernetFrame;

    // Handle CDP on routers too.
    if (eth.protocolType == ProtocolType.cdp && stack.onReceiveCdp != null) {
      stack.onReceiveCdp!(dev, ingressIface, eth, engine, inLayers);
      return;
    }

    // Resolve Router-on-a-Stick 802.1Q sub-interface if tagged (or native sub-interface).
    final effectiveIface = _resolveSubInterface(dev, ingressIface, eth.dot1qVlanId);
    if (effectiveIface == null) {
      engine.recordFrameEvent(
        protocol: eth.protocolType,
        lastDeviceId: peerId,
        atDeviceId: dev.id,
        ingressPortName: ingressIface,
        inboundFrame: eth,
        inLayers: [
          ...inLayers,
          OsiLayerStep(
            layerNumber: 2,
            summary: '802.1Q VLAN ${eth.dot1qVlanId} Dropped',
            details: ['No sub-interface configured on $ingressIface for VLAN ${eth.dot1qVlanId}.'],
            action: OsiAction.drop,
          ),
        ],
        dropped: true,
        dropReason: 'Unmatched dot1Q VLAN ${eth.dot1qVlanId}',
      );
      return;
    }

    final myMac = dev.macFor(effectiveIface);
    if (eth.dstMac != myMac && !eth.dstMac.isBroadcast && !eth.dstMac.isMulticast) {
      engine.recordFrameEvent(
        protocol: eth.protocolType,
        lastDeviceId: peerId,
        atDeviceId: dev.id,
        ingressPortName: ingressIface,
        inboundFrame: eth,
        inLayers: [
          ...inLayers,
          OsiLayerStep(
            layerNumber: 2,
            summary: 'Ethernet II MAC Mismatch',
            details: ['Destination MAC ${eth.dstMac.toCiscoString()} does not match ${myMac.toCiscoString()}. Frame dropped.'],
            action: OsiAction.drop,
          ),
        ],
        dropped: true,
        dropReason: 'Destination MAC mismatch',
      );
      return;
    }

    inLayers.add(
      OsiLayerStep(
        layerNumber: 2,
        summary: 'Ethernet II Header ${eth.srcMac.toCiscoString()} >> ${eth.dstMac.toCiscoString()}',
        details: ['Destination MAC matches ${dev.config.hostname} ($effectiveIface). Decapsulating.'],
        action: OsiAction.deEncapsulate,
      ),
    );

    if (eth.etherType == 0x0806 && eth.payload is ArpPacket) {
      stack.arp?.handleIngress(dev, effectiveIface, eth, eth.payload as ArpPacket, engine, inLayers);
      return;
    }
    if (eth.etherType == 0x0800 && stack.onReceiveIpv4 != null) {
      stack.onReceiveIpv4!(dev, effectiveIface, eth, engine, inLayers);
      return;
    }

    // Unhandled EtherType: record accept/arrival.
    engine.recordFrameEvent(
      protocol: eth.protocolType,
      lastDeviceId: peerId,
      atDeviceId: dev.id,
      ingressPortName: ingressIface,
      inboundFrame: eth,
      inLayers: inLayers,
    );
  }

  String? _resolveSubInterface(DeviceNode dev, String ingressIface, int? dot1qVlanId) {
    if (dot1qVlanId == null) {
      // Check if there is a native dot1q sub-interface on this parent port.
      for (final cfg in dev.config.interfaces.values) {
        if (cfg.parentInterfaceName == ingressIface && cfg.dot1qNative && cfg.adminUp) {
          return cfg.name;
        }
      }
      return ingressIface;
    }
    for (final cfg in dev.config.interfaces.values) {
      if (cfg.parentInterfaceName == ingressIface && cfg.dot1qVlan == dot1qVlanId && cfg.adminUp) {
        return cfg.name;
      }
    }
    return null;
  }
}
