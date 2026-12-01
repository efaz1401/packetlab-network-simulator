import '../engine/frame_event.dart';
import '../engine/simulation_engine.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/enums.dart';
import '../pdu/link_frame.dart';
import 'hub_module.dart';

/// Base contract for pluggable protocol modules on a [DeviceStack].
abstract interface class ProtocolModule {
  void start(DeviceNode device, SimulationEngine engine);
  void stop(DeviceNode device, SimulationEngine engine);
}

/// L2/L3/L4-7 protocol pipeline attached to a single [DeviceNode].
final class DeviceStack {
  final DeviceNode device;
  final HubModule? hub;
  final void Function(DeviceNode, String, LinkFrame, SimulationEngine, List<OsiLayerStep>)? onReceiveL2;
  final List<ProtocolModule> modules;

  DeviceStack({
    required this.device,
    this.hub,
    this.onReceiveL2,
    List<ProtocolModule>? modules,
  }) : modules = modules ?? <ProtocolModule>[];

  void startAll(SimulationEngine engine) {
    for (final m in modules) {
      m.start(device, engine);
    }
  }

  void stopAll(SimulationEngine engine) {
    for (final m in modules) {
      m.stop(device, engine);
    }
  }

  void receive(String ingressPort, LinkFrame frame, SimulationEngine engine) {
    final inLayers = <OsiLayerStep>[
      OsiLayerStep(
        layerNumber: 1,
        summary: 'Port $ingressPort',
        details: ['$ingressPort receives the frame.'],
        action: OsiAction.deEncapsulate,
      ),
    ];
    if (hub != null) {
      hub!.handleIngress(device, ingressPort, frame, engine, inLayers);
      return;
    }
    if (onReceiveL2 != null) {
      onReceiveL2!(device, ingressPort, frame, engine, inLayers);
      return;
    }
    // Endpoint with no L2 handler yet: record arrival cleanly.
    engine.recordFrameEvent(
      protocol: frame.protocolType,
      lastDeviceId: engine.topology.findPeer(PortRef(device.id, ingressPort))?.device.id,
      atDeviceId: device.id,
      ingressPortName: ingressPort,
      inboundFrame: frame,
      inLayers: inLayers,
    );
  }
}

/// Builds the [DeviceStack] for any [DeviceNode] based on its [DeviceRole].
typedef StackBuilderFn = DeviceStack Function(DeviceNode device);

final class StackFactory {
  static StackBuilderFn builder = _defaultBuilder;

  static DeviceStack createFor(DeviceNode device) => builder(device);

  static DeviceStack _defaultBuilder(DeviceNode device) {
    if (device.role == DeviceRole.hub) {
      final hub = HubModule();
      return DeviceStack(device: device, hub: hub, modules: [hub]);
    }
    return DeviceStack(device: device);
  }
}
