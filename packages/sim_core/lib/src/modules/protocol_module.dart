import '../engine/frame_event.dart';
import '../engine/simulation_engine.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/enums.dart';
import '../pdu/link_frame.dart';
import 'arp_module.dart';
import 'hub_module.dart';
import 'nic_module.dart';
import 'switch_module.dart';

/// Base contract for pluggable protocol modules on a [DeviceStack].
abstract interface class ProtocolModule {
  void start(DeviceNode device, SimulationEngine engine);
  void stop(DeviceNode device, SimulationEngine engine);
}

typedef FrameHandlerFn = void Function(
  DeviceNode device,
  String ingressPort,
  LinkFrame frame,
  SimulationEngine engine,
  List<OsiLayerStep> inLayers,
);

/// L2/L3/L4-7 protocol pipeline attached to a single [DeviceNode].
final class DeviceStack {
  final DeviceNode device;
  final HubModule? hub;
  final SwitchModule? switchMod;
  final NicModule? nic;
  final ArpModule? arp;
  FrameHandlerFn? onReceiveIpv4;
  FrameHandlerFn? onReceiveStp;
  FrameHandlerFn? onReceiveDtp;
  FrameHandlerFn? onReceiveCdp;
  final List<ProtocolModule> modules;

  DeviceStack({
    required this.device,
    this.hub,
    this.switchMod,
    this.nic,
    this.arp,
    this.onReceiveIpv4,
    this.onReceiveStp,
    this.onReceiveDtp,
    this.onReceiveCdp,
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
    if (switchMod != null) {
      switchMod!.handleIngress(device, ingressPort, frame, engine, inLayers);
      return;
    }
    if (nic != null) {
      nic!.handleIngress(device, ingressPort, frame, engine, inLayers);
      return;
    }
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
  static StackBuilderFn builder = defaultBuilder;

  static DeviceStack createFor(DeviceNode device) => builder(device);

  static DeviceStack defaultBuilder(DeviceNode device) {
    if (device.role == DeviceRole.hub) {
      final hub = HubModule();
      return DeviceStack(device: device, hub: hub, modules: [hub]);
    }
    final nic = NicModule();
    final arp = ArpModule();
    if (device.role == DeviceRole.l2Switch || device.role == DeviceRole.l3Switch) {
      final sw = SwitchModule();
      return DeviceStack(
        device: device,
        switchMod: sw,
        nic: nic,
        arp: arp,
        modules: [sw, nic, arp],
      );
    }
    return DeviceStack(
      device: device,
      nic: nic,
      arp: arp,
      modules: [nic, arp],
    );
  }
}
