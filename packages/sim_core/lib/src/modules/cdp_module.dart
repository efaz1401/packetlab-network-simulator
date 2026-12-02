import '../engine/frame_event.dart';
import '../engine/sim_constants.dart';
import '../engine/simulation_engine.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/device_runtime.dart';
import '../model/enums.dart';
import '../pdu/dtp_cdp_bpdu_packet.dart';
import '../pdu/link_frame.dart';
import 'protocol_module.dart';

/// Cisco Discovery Protocol (CDP) neighbor discovery (60s Hello, 180s Holdtime).
final class CdpModule implements ProtocolModule {
  String _timerKey(DeviceNode dev) => 'cdp_${dev.id}';

  @override
  void start(DeviceNode device, SimulationEngine engine) {
    engine.schedule(5000, () => _sendAllHellos(device, engine));
    engine.scheduleTimer(
      _timerKey(device),
      SimConstants.cdpHelloMs,
      true,
      () => _sendAllHellos(device, engine),
    );
  }

  @override
  void stop(DeviceNode device, SimulationEngine engine) {
    engine.cancelTimer(_timerKey(device));
  }

  void _pruneExpired(DeviceNode dev, int nowMs) {
    dev.runtime.cdpNeighbors.removeWhere(
      (n) => (nowMs - n.lastSeenMs) > SimConstants.cdpHoldMs,
    );
  }

  void _sendAllHellos(DeviceNode dev, SimulationEngine engine) {
    if (!dev.poweredOn || !engine.topology.devices.containsKey(dev.id)) return;
    _pruneExpired(dev, engine.clockMs);
    for (final p in dev.ports) {
      if (p.media != PortMedia.copper) continue;
      if (!dev.runtime.portState(p.name).lineProtocolUp) continue;
      if (!engine.hasControlPlanePeer(dev, p.name)) continue;
      final pkt = CdpPacket(
        deviceId: dev.id,
        hostname: dev.config.hostname,
        portId: p.name,
        platform: dev.modelId,
      );
      final frame = EthernetFrame(
        srcMac: dev.macFor(p.name),
        dstMac: CdpPacket.multicastMac,
        etherType: CdpPacket.etherTypeValue,
        payload: pkt,
      );
      engine.transmit(
        dev,
        p.name,
        frame,
        outLayers: [
          OsiLayerStep(
            layerNumber: 2,
            summary: 'CDP Announcement (${dev.config.hostname})',
            details: ['Sending CDP advertisement out ${p.name}.'],
            action: OsiAction.encapsulate,
          ),
          OsiLayerStep(
            layerNumber: 1,
            summary: 'Port ${p.name}',
            details: ['Transmitting CDP multicast frame.'],
            action: OsiAction.transmit,
          ),
        ],
      );
    }
  }

  void handleIngress(
    DeviceNode dev,
    String ingressPort,
    LinkFrame linkFrame,
    SimulationEngine engine,
    List<OsiLayerStep> inLayers,
  ) {
    if (linkFrame is! EthernetFrame || linkFrame.payload is! CdpPacket) return;
    final cdp = linkFrame.payload as CdpPacket;
    _pruneExpired(dev, engine.clockMs);

    dev.runtime.cdpNeighbors.removeWhere(
      (n) => n.localPort == ingressPort && n.deviceId == cdp.deviceId,
    );
    dev.runtime.cdpNeighbors.add(
      CdpNeighbor(
        deviceId: cdp.deviceId,
        localPort: ingressPort,
        remotePort: cdp.portId,
        platform: cdp.platform,
        lastSeenMs: engine.clockMs,
      ),
    );

    final peerId =
        engine.topology.findPeer(PortRef(dev.id, ingressPort))?.device.id;
    engine.recordFrameEvent(
      protocol: ProtocolType.cdp,
      lastDeviceId: peerId,
      atDeviceId: dev.id,
      ingressPortName: ingressPort,
      inboundFrame: linkFrame,
      inLayers: [
        ...inLayers,
        OsiLayerStep(
          layerNumber: 2,
          summary: 'CDP Neighbor ${cdp.hostname} (${cdp.portId})',
          details: ['Recorded CDP neighbor ${cdp.hostname} on $ingressPort.'],
          action: OsiAction.accept,
        ),
      ],
    );
  }
}
