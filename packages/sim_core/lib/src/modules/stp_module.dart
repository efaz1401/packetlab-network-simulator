import '../engine/frame_event.dart';
import '../engine/sim_constants.dart';
import '../engine/simulation_engine.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/enums.dart';
import '../net/network_types.dart';
import '../pdu/dtp_cdp_bpdu_packet.dart';
import '../pdu/link_frame.dart';
import 'protocol_module.dart';

final class _ReceivedBpdu {
  final BpduPacket bpdu;
  final int receivedAtMs;

  const _ReceivedBpdu(this.bpdu, this.receivedAtMs);
}

/// Shared single-instance IEEE 802.1D Spanning Tree Protocol (VLAN0001, D6).
///
/// Default bridge priority is `32768 + 1 = 32769`, timers match Packet Tracer
/// 9.0.1 (`Hello 2s`, `Forward Delay 15s`, `Max Age 20s`), and `portFast` ports
/// transition immediately to `forwarding`.
final class StpModule implements ProtocolModule {
  final Map<String, _ReceivedBpdu> _received = <String, _ReceivedBpdu>{};

  String _timerKey(DeviceNode dev) => 'stp_${dev.id}';

  static int portPathCost(PortSpec spec) {
    if (spec.bandwidthBps >= 1000000000) return 4;
    if (spec.bandwidthBps >= 100000000) return 19;
    return 100;
  }

  static int _portIndex(DeviceNode dev, String portName) {
    for (var i = 0; i < dev.ports.length; i++) {
      if (dev.ports[i].name == portName) return i + 1;
    }
    return 999;
  }

  static int _compareBridgeId(
    int prioA,
    MacAddress macA,
    int prioB,
    MacAddress macB,
  ) {
    final p = prioA.compareTo(prioB);
    return p != 0 ? p : macA.compareTo(macB);
  }

  /// Compares two BPDU priority vectors `(rootId, cost, senderId, senderPort)`.
  /// Returns `< 0` if vector A is superior (lower) than vector B.
  static int _compareVectors({
    required int rootPrioA,
    required MacAddress rootMacA,
    required int costA,
    required int senderPrioA,
    required MacAddress senderMacA,
    required int senderPortA,
    required int rootPrioB,
    required MacAddress rootMacB,
    required int costB,
    required int senderPrioB,
    required MacAddress senderMacB,
    required int senderPortB,
  }) {
    var c = _compareBridgeId(rootPrioA, rootMacA, rootPrioB, rootMacB);
    if (c != 0) return c;
    c = costA.compareTo(costB);
    if (c != 0) return c;
    c = _compareBridgeId(senderPrioA, senderMacA, senderPrioB, senderMacB);
    if (c != 0) return c;
    return senderPortA.compareTo(senderPortB);
  }

  @override
  void start(DeviceNode device, SimulationEngine engine) {
    _received.clear();
    _initPortStates(device, engine.clockMs);
    // Run an early election tick at 50ms so PortFast & Root election happen quickly.
    engine.schedule(50, () => _tickStp(device, engine, sendBpdus: true));
    engine.scheduleTimer(
      _timerKey(device),
      SimConstants.stpHelloMs,
      true,
      () => _tickStp(device, engine, sendBpdus: true),
    );
  }

  @override
  void stop(DeviceNode device, SimulationEngine engine) {
    engine.cancelTimer(_timerKey(device));
    _received.clear();
  }

  void _initPortStates(DeviceNode dev, int nowMs) {
    final stp = dev.runtime.stp;
    stp.rootPriority = dev.config.stpPriority + 1;
    stp.rootMac = dev.baseMac;
    stp.rootCost = 0;
    stp.rootPortName = null;
    stp.isRootBridge = true;
    for (final p in dev.ports) {
      if (p.media != PortMedia.copper) continue;
      final cfg = dev.config.interfaces[p.name];
      if (cfg == null || cfg.isRoutedPort) continue;
      final st = dev.runtime.portState(p.name);
      if (!st.lineProtocolUp) {
        stp.portStates[p.name] = StpPortState.disabled;
        stp.portRoles[p.name] = 'Dis';
      } else if (cfg.portFast) {
        stp.portStates[p.name] = StpPortState.forwarding;
        stp.portRoles[p.name] = 'Desg';
        stp.stateEnteredAtMs[p.name] = nowMs;
      } else {
        stp.portStates[p.name] = StpPortState.listening;
        stp.portRoles[p.name] = 'Desg';
        stp.stateEnteredAtMs[p.name] = nowMs;
      }
    }
  }

  void _tickStp(
    DeviceNode dev,
    SimulationEngine engine, {
    required bool sendBpdus,
  }) {
    if (!dev.poweredOn || !engine.topology.devices.containsKey(dev.id)) return;
    final now = engine.clockMs;
    final stp = dev.runtime.stp;
    final ownPrio = dev.config.stpPriority + 1;
    final ownMac = dev.baseMac;

    // 1. Prune expired BPDUs or BPDUs from down/routed ports.
    _received.removeWhere((portName, rec) {
      final cfg = dev.config.interfaces[portName];
      if (cfg == null || cfg.isRoutedPort) return true;
      if (!dev.runtime.portState(portName).lineProtocolUp) return true;
      return (now - rec.receivedAtMs) > SimConstants.stpMaxAgeMs;
    });

    // 2. Elect Root Bridge and Root Port.
    var bestRootPrio = ownPrio;
    var bestRootMac = ownMac;
    var bestRootCost = 0;
    var bestSenderPrio = ownPrio;
    var bestSenderMac = ownMac;
    var bestSenderPort = 0;
    String? bestRootPort;
    var bestLocalPortIdx = 0;

    for (final entry in _received.entries) {
      final portName = entry.key;
      final bpdu = entry.value.bpdu;
      final spec = dev.tryPort(portName);
      if (spec == null) continue;
      final candidateCost = bpdu.rootPathCost + portPathCost(spec);
      final localIdx = _portIndex(dev, portName);

      var cmp = _compareVectors(
        rootPrioA: bpdu.rootPriority,
        rootMacA: bpdu.rootMac,
        costA: candidateCost,
        senderPrioA: bpdu.senderPriority,
        senderMacA: bpdu.senderMac,
        senderPortA: bpdu.senderPortIndex,
        rootPrioB: bestRootPrio,
        rootMacB: bestRootMac,
        costB: bestRootCost,
        senderPrioB: bestSenderPrio,
        senderMacB: bestSenderMac,
        senderPortB: bestSenderPort,
      );
      if (cmp == 0 && bestRootPort != null) {
        cmp = localIdx.compareTo(bestLocalPortIdx);
      }
      if (cmp < 0) {
        bestRootPrio = bpdu.rootPriority;
        bestRootMac = bpdu.rootMac;
        bestRootCost = candidateCost;
        bestSenderPrio = bpdu.senderPriority;
        bestSenderMac = bpdu.senderMac;
        bestSenderPort = bpdu.senderPortIndex;
        bestRootPort = portName;
        bestLocalPortIdx = localIdx;
      }
    }

    stp.rootPriority = bestRootPrio;
    stp.rootMac = bestRootMac;
    stp.rootCost = bestRootCost;
    stp.rootPortName = bestRootPort;
    stp.isRootBridge = bestRootPort == null;

    // 3. Assign per-port roles and advance 802.1D state machine.
    var changed = false;
    for (final p in dev.ports) {
      if (p.media != PortMedia.copper) continue;
      final cfg = dev.config.interfaces[p.name];
      if (cfg == null || cfg.isRoutedPort) {
        if (stp.portStates.remove(p.name) != null) changed = true;
        stp.portRoles.remove(p.name);
        stp.stateEnteredAtMs.remove(p.name);
        continue;
      }
      final st = dev.runtime.portState(p.name);
      final prevState = stp.portStates[p.name];

      if (!st.lineProtocolUp) {
        stp.portStates[p.name] = StpPortState.disabled;
        stp.portRoles[p.name] = 'Dis';
        stp.stateEnteredAtMs.remove(p.name);
        if (prevState != StpPortState.disabled) changed = true;
        continue;
      }

      String role;
      if (p.name == bestRootPort) {
        role = 'Root';
      } else {
        final peerRec = _received[p.name];
        if (peerRec == null) {
          role = 'Desg';
        } else {
          final peerBpdu = peerRec.bpdu;
          final myPortIdx = _portIndex(dev, p.name);
          final cmp = _compareVectors(
            rootPrioA: stp.rootPriority,
            rootMacA: stp.rootMac,
            costA: stp.rootCost,
            senderPrioA: ownPrio,
            senderMacA: ownMac,
            senderPortA: myPortIdx,
            rootPrioB: peerBpdu.rootPriority,
            rootMacB: peerBpdu.rootMac,
            costB: peerBpdu.rootPathCost,
            senderPrioB: peerBpdu.senderPriority,
            senderMacB: peerBpdu.senderMac,
            senderPortB: peerBpdu.senderPortIndex,
          );
          role = cmp <= 0 ? 'Desg' : 'Altn';
        }
      }
      stp.portRoles[p.name] = role;

      if (role == 'Altn') {
        stp.portStates[p.name] = StpPortState.blocking;
        stp.stateEnteredAtMs[p.name] = now;
        if (prevState != StpPortState.blocking) changed = true;
        continue;
      }

      // Root or Designated port: PortFast jumps straight to Forwarding.
      if (cfg.portFast && role == 'Desg') {
        stp.portStates[p.name] = StpPortState.forwarding;
        stp.stateEnteredAtMs.putIfAbsent(p.name, () => now);
        if (prevState != StpPortState.forwarding) changed = true;
        continue;
      }

      var cur = prevState;
      if (cur == null ||
          cur == StpPortState.disabled ||
          cur == StpPortState.blocking) {
        cur = StpPortState.listening;
        stp.portStates[p.name] = cur;
        stp.stateEnteredAtMs[p.name] = now;
        changed = true;
      } else if (cur == StpPortState.listening) {
        final entered = stp.stateEnteredAtMs[p.name] ?? now;
        if (now - entered >= SimConstants.stpForwardDelayMs) {
          stp.portStates[p.name] = StpPortState.learning;
          stp.stateEnteredAtMs[p.name] = now;
          changed = true;
        }
      } else if (cur == StpPortState.learning) {
        final entered = stp.stateEnteredAtMs[p.name] ?? now;
        if (now - entered >= SimConstants.stpForwardDelayMs) {
          stp.portStates[p.name] = StpPortState.forwarding;
          stp.stateEnteredAtMs[p.name] = now;
          changed = true;
        }
      }
    }

    if (changed) {
      engine.topology.recomputeLinkStates();
    }

    // 4. Transmit BPDUs out all active Designated ports.
    if (sendBpdus) {
      for (final p in dev.ports) {
        if (p.media != PortMedia.copper) continue;
        final cfg = dev.config.interfaces[p.name];
        if (cfg == null || cfg.isRoutedPort) continue;
        if (!dev.runtime.portState(p.name).lineProtocolUp) continue;
        if (stp.portRoles[p.name] != 'Desg') continue;
        if (!engine.hasControlPlanePeer(dev, p.name)) continue;

        final bpdu = BpduPacket(
          rootPriority: stp.rootPriority,
          rootMac: stp.rootMac,
          rootPathCost: stp.rootCost,
          senderPriority: ownPrio,
          senderMac: ownMac,
          senderPortIndex: _portIndex(dev, p.name),
        );
        final frame = EthernetFrame(
          srcMac: dev.macFor(p.name),
          dstMac: BpduPacket.multicastMac,
          etherType: BpduPacket.etherTypeValue,
          payload: bpdu,
        );
        engine.transmit(
          dev,
          p.name,
          frame,
          outLayers: [
            OsiLayerStep(
              layerNumber: 2,
              summary: 'STP BPDU (Root ${stp.rootPriority}.${stp.rootMac.toCiscoString()})',
              details: ['Sending 802.1D Configuration BPDU out ${p.name} (cost=${stp.rootCost}).'],
              action: OsiAction.encapsulate,
            ),
            OsiLayerStep(
              layerNumber: 1,
              summary: 'Port ${p.name}',
              details: ['Transmitting STP BPDU multicast frame.'],
              action: OsiAction.transmit,
            ),
          ],
        );
      }
    }
  }

  void handleIngress(
    DeviceNode dev,
    String ingressPort,
    LinkFrame linkFrame,
    SimulationEngine engine,
    List<OsiLayerStep> inLayers,
  ) {
    if (linkFrame is! EthernetFrame || linkFrame.payload is! BpduPacket) return;
    final bpdu = linkFrame.payload as BpduPacket;
    final peerId =
        engine.topology.findPeer(PortRef(dev.id, ingressPort))?.device.id;

    _received[ingressPort] = _ReceivedBpdu(bpdu, engine.clockMs);
    _tickStp(dev, engine, sendBpdus: false);

    engine.recordFrameEvent(
      protocol: ProtocolType.stp,
      lastDeviceId: peerId,
      atDeviceId: dev.id,
      ingressPortName: ingressPort,
      inboundFrame: linkFrame,
      inLayers: [
        ...inLayers,
        OsiLayerStep(
          layerNumber: 2,
          summary: 'STP BPDU Received (${dev.runtime.stp.portRoles[ingressPort] ?? '?'})',
          details: [
            'Received BPDU advertising Root ${bpdu.rootPriority}.${bpdu.rootMac.toCiscoString()} (cost ${bpdu.rootPathCost}).',
            'Port $ingressPort role is ${dev.runtime.stp.portRoles[ingressPort] ?? '?'} (${dev.runtime.stp.portStates[ingressPort]?.name ?? '?'}).',
          ],
          action: OsiAction.accept,
        ),
      ],
    );
  }
}
