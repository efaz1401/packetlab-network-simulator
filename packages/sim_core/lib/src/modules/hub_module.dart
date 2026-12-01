import '../engine/frame_event.dart';
import '../engine/simulation_engine.dart';
import '../model/device_node.dart';
import '../model/device_config.dart';
import '../model/enums.dart';
import '../pdu/link_frame.dart';
import 'protocol_module.dart';

/// Layer 1 repeater/hub flooding unaltered frames to every other up port.
final class HubModule implements ProtocolModule {
  @override
  void start(DeviceNode device, SimulationEngine engine) {}

  @override
  void stop(DeviceNode device, SimulationEngine engine) {}

  void handleIngress(
    DeviceNode hub,
    String ingressPort,
    LinkFrame frame,
    SimulationEngine engine,
    List<OsiLayerStep> inLayers,
  ) {
    final egressPorts = <String>[];
    for (final p in hub.ports) {
      if (p.name == ingressPort) continue;
      if (hub.runtime.portState(p.name).lineProtocolUp) {
        egressPorts.add(p.name);
      }
    }
    final outLayers = <OsiLayerStep>[
      if (egressPorts.isNotEmpty)
        OsiLayerStep(
          layerNumber: 1,
          summary: 'Port(s): ${egressPorts.join(', ')}',
          details: ['Hub repeats electrical signal out ${egressPorts.join(', ')}.'],
          action: OsiAction.transmit,
        ),
    ];
    final lastDevId = engine.topology.findPeer(PortRef(hub.id, ingressPort))?.device.id;
    engine.recordFrameEvent(
      protocol: frame.protocolType,
      lastDeviceId: lastDevId,
      atDeviceId: hub.id,
      ingressPortName: ingressPort,
      egressPortNames: egressPorts,
      inboundFrame: frame,
      outboundFrame: egressPorts.isNotEmpty ? frame : null,
      inLayers: inLayers,
      outLayers: outLayers,
      dropped: egressPorts.isEmpty,
      dropReason: egressPorts.isEmpty ? 'No other active ports on hub' : null,
    );
    for (final outPort in egressPorts) {
      engine.transmit(hub, outPort, frame, recordOriginEvent: false);
    }
  }
}
