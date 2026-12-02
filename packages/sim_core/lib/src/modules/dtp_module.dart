import '../engine/frame_event.dart';
import '../engine/sim_constants.dart';
import '../engine/simulation_engine.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/enums.dart';
import '../pdu/dtp_cdp_bpdu_packet.dart';
import '../pdu/link_frame.dart';
import 'protocol_module.dart';

/// Dynamic Trunking Protocol (DTP) module negotiating Access vs Trunk mode
/// across connected switchports every 30 seconds.
final class DtpModule implements ProtocolModule {
  final Map<String, int> _lastTrunkNegotiatedMs = <String, int>{};

  String _timerKey(DeviceNode dev) => 'dtp_${dev.id}';

  @override
  void start(DeviceNode device, SimulationEngine engine) {
    _syncStaticModes(device, engine.clockMs);
    engine.schedule(100, () => _sendAllHellos(device, engine));
    engine.scheduleTimer(
      _timerKey(device),
      SimConstants.dtpHelloMs,
      true,
      () => _sendAllHellos(device, engine),
    );
  }

  @override
  void stop(DeviceNode device, SimulationEngine engine) {
    engine.cancelTimer(_timerKey(device));
    _lastTrunkNegotiatedMs.clear();
  }

  void _syncStaticModes(DeviceNode dev, int nowMs) {
    for (final p in dev.ports) {
      if (p.media != PortMedia.copper) continue;
      final cfg = dev.config.interfaces[p.name];
      if (cfg == null || cfg.isRoutedPort) continue;
      final st = dev.runtime.portState(p.name);
      if (cfg.mode == SwitchportMode.trunk) {
        st.switchMode = OperationalSwitchMode.trunk;
      } else if (cfg.mode == SwitchportMode.access ||
          cfg.nonegotiate ||
          !st.lineProtocolUp) {
        st.switchMode = OperationalSwitchMode.access;
        _lastTrunkNegotiatedMs.remove(p.name);
      } else if (st.switchMode == OperationalSwitchMode.trunk) {
        final lastMs = _lastTrunkNegotiatedMs[p.name];
        if (lastMs == null || (nowMs - lastMs) >= SimConstants.dtpHelloMs * 2) {
          st.switchMode = OperationalSwitchMode.access;
          _lastTrunkNegotiatedMs.remove(p.name);
        }
      }
    }
  }

  void _sendAllHellos(DeviceNode dev, SimulationEngine engine) {
    if (!dev.poweredOn || !engine.topology.devices.containsKey(dev.id)) return;
    _syncStaticModes(dev, engine.clockMs);
    for (final p in dev.ports) {
      if (p.media != PortMedia.copper) continue;
      final cfg = dev.config.interfaces[p.name];
      if (cfg == null || cfg.isRoutedPort || cfg.nonegotiate) continue;
      if (cfg.mode == SwitchportMode.access) continue;
      final st = dev.runtime.portState(p.name);
      if (!st.lineProtocolUp) continue;
      if (!engine.hasControlPlanePeer(dev, p.name)) continue;

      final pkt = DtpPacket(
        adminMode: cfg.mode,
        nonegotiate: cfg.nonegotiate,
      );
      final frame = EthernetFrame(
        srcMac: dev.macFor(p.name),
        dstMac: DtpPacket.multicastMac,
        etherType: DtpPacket.etherTypeValue,
        payload: pkt,
      );
      engine.transmit(
        dev,
        p.name,
        frame,
        outLayers: [
          OsiLayerStep(
            layerNumber: 2,
            summary: 'DTP Frame (${cfg.mode.name})',
            details: ['Sending DTP advertisement out ${p.name}.'],
            action: OsiAction.encapsulate,
          ),
          OsiLayerStep(
            layerNumber: 1,
            summary: 'Port ${p.name}',
            details: ['Transmitting DTP multicast frame.'],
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
    if (linkFrame is! EthernetFrame || linkFrame.payload is! DtpPacket) return;
    final dtp = linkFrame.payload as DtpPacket;
    final cfg = dev.config.interfaces[ingressPort];
    final peerId =
        engine.topology.findPeer(PortRef(dev.id, ingressPort))?.device.id;
    if (cfg == null || cfg.isRoutedPort) return;

    final st = dev.runtime.portState(ingressPort);
    final prev = st.switchMode;

    if (cfg.mode == SwitchportMode.trunk) {
      st.switchMode = OperationalSwitchMode.trunk;
    } else if (cfg.mode == SwitchportMode.access || cfg.nonegotiate || dtp.nonegotiate) {
      st.switchMode = OperationalSwitchMode.access;
    } else if (cfg.mode == SwitchportMode.dynamicDesirable) {
      st.switchMode = dtp.adminMode == SwitchportMode.access
          ? OperationalSwitchMode.access
          : OperationalSwitchMode.trunk;
    } else if (cfg.mode == SwitchportMode.dynamicAuto) {
      st.switchMode =
          (dtp.adminMode == SwitchportMode.trunk ||
                  dtp.adminMode == SwitchportMode.dynamicDesirable)
              ? OperationalSwitchMode.trunk
              : OperationalSwitchMode.access;
    }

    if (st.switchMode == OperationalSwitchMode.trunk) {
      _lastTrunkNegotiatedMs[ingressPort] = engine.clockMs;
    } else {
      _lastTrunkNegotiatedMs.remove(ingressPort);
    }

    if (st.switchMode != prev) {
      engine.topology.recomputeLinkStates();
    }

    engine.recordFrameEvent(
      protocol: ProtocolType.dtp,
      lastDeviceId: peerId,
      atDeviceId: dev.id,
      ingressPortName: ingressPort,
      inboundFrame: linkFrame,
      inLayers: [
        ...inLayers,
        OsiLayerStep(
          layerNumber: 2,
          summary: 'DTP Received (${dtp.adminMode.name} -> ${st.switchMode.name})',
          details: [
            'Peer advertises ${dtp.adminMode.name}; local ${cfg.mode.name} resolves to ${st.switchMode.name}.',
          ],
          action: OsiAction.accept,
        ),
      ],
    );
  }
}
