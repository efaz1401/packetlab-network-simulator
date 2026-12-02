import '../engine/frame_event.dart';
import '../engine/sim_constants.dart';
import '../engine/simulation_engine.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/device_runtime.dart';
import '../model/enums.dart';
import '../net/network_types.dart';
import '../pdu/link_frame.dart';
import 'protocol_module.dart';

/// Layer 2 Ethernet switch engine: per-VLAN CAM table learning/aging, 802.1Q tagging,
/// STP port state enforcement, and local SVI delivery.
final class SwitchModule implements ProtocolModule {
  @override
  void start(DeviceNode device, SimulationEngine engine) {}

  @override
  void stop(DeviceNode device, SimulationEngine engine) {}

  void ageCamEntries(DeviceNode sw, int nowMs) {
    sw.runtime.cam.removeWhere(
      (_, entry) => !entry.isStatic && (nowMs - entry.learnedAtMs) >= SimConstants.camAgingMs,
    );
  }

  void handleIngress(
    DeviceNode sw,
    String ingressPort,
    LinkFrame linkFrame,
    SimulationEngine engine,
    List<OsiLayerStep> inLayers,
  ) {
    ageCamEntries(sw, engine.clockMs);
    if (linkFrame is! EthernetFrame) return;
    final frame = linkFrame;
    final peerId = engine.topology.findPeer(PortRef(sw.id, ingressPort))?.device.id;
    final portCfg = sw.config.interfaces[ingressPort];
    final portSt = sw.runtime.portState(ingressPort);

    // L3 Switch `no switchport` routed port bypasses L2 switching directly to NicModule.
    if (portCfg != null && portCfg.isRoutedPort) {
      engine.stackFor(sw.id).nic?.handleIngress(sw, ingressPort, frame, engine, inLayers);
      return;
    }

    // Check STP / DTP / CDP control frames first before STP blocking drop.
    final stack = engine.stackFor(sw.id);
    if (frame.protocolType == ProtocolType.stp && stack.onReceiveStp != null) {
      stack.onReceiveStp!(sw, ingressPort, frame, engine, inLayers);
      return;
    }
    if (frame.protocolType == ProtocolType.dtp && stack.onReceiveDtp != null) {
      stack.onReceiveDtp!(sw, ingressPort, frame, engine, inLayers);
      return;
    }
    if (frame.protocolType == ProtocolType.cdp && stack.onReceiveCdp != null) {
      stack.onReceiveCdp!(sw, ingressPort, frame, engine, inLayers);
      return;
    }

    // Drop user frames if STP state is disabled, blocking, or listening.
    final stpState = sw.runtime.stp.portStates[ingressPort];
    if (stpState != null &&
        stpState != StpPortState.learning &&
        stpState != StpPortState.forwarding) {
      engine.recordFrameEvent(
        protocol: frame.protocolType,
        lastDeviceId: peerId,
        atDeviceId: sw.id,
        ingressPortName: ingressPort,
        inboundFrame: frame,
        inLayers: [
          ...inLayers,
          OsiLayerStep(
            layerNumber: 2,
            summary: 'STP Port $ingressPort (${stpState.name})',
            details: ['Port is in STP ${stpState.name} state; switch drops the frame.'],
            action: OsiAction.drop,
          ),
        ],
        dropped: true,
        dropReason: 'STP ${stpState.name}',
      );
      return;
    }

    // Resolve ingress VLAN.
    final isTrunk = portSt.switchMode == OperationalSwitchMode.trunk;
    final int vlanId;
    if (isTrunk) {
      vlanId = frame.dot1qVlanId ?? (portCfg?.nativeVlan ?? 1);
      if (portCfg != null && !portCfg.allowsVlanOnTrunk(vlanId)) {
        _drop(engine, sw, peerId, ingressPort, frame, inLayers, 'VLAN $vlanId not allowed on trunk $ingressPort');
        return;
      }
    } else {
      vlanId = portCfg?.accessVlan ?? 1;
    }

    if (!sw.config.vlans.containsKey(vlanId)) {
      _drop(engine, sw, peerId, ingressPort, frame, inLayers, 'VLAN $vlanId is not configured on ${sw.config.hostname}');
      return;
    }

    // Port Security check before CAM learning/forwarding.
    if (portSt.errDisabled) {
      return;
    }
    final psec = portCfg?.portSecurity;
    if (psec != null &&
        psec.enabled &&
        !frame.srcMac.isMulticast &&
        !frame.srcMac.isZero) {
      final srcCisco = frame.srcMac.toCiscoString();
      final inAllowed = psec.allowedMacs.any(
        (m) => MacAddress.tryParse(m) == frame.srcMac,
      );
      final inLearned = portSt.secureLearnedMacs.contains(frame.srcMac);
      if (!inAllowed && !inLearned) {
        final uniqueMacs = <MacAddress>{
          for (final m in psec.allowedMacs)
            if (MacAddress.tryParse(m) case final parsed?) parsed,
          ...portSt.secureLearnedMacs,
        };
        if (uniqueMacs.length < psec.maxMacAddresses) {
          if (psec.sticky) {
            psec.allowedMacs.add(srcCisco);
          } else {
            portSt.secureLearnedMacs.add(frame.srcMac);
          }
        } else {
          portSt.lastViolationMac = frame.srcMac;
          switch (psec.violation) {
            case PortSecurityViolation.protect:
              _drop(
                engine,
                sw,
                peerId,
                ingressPort,
                frame,
                inLayers,
                'Port security violation (protect) from $srcCisco on $ingressPort',
              );
              return;
            case PortSecurityViolation.restrict:
              portSt.securityViolations++;
              engine.emitSyslog(
                sw.id,
                '%PORT_SECURITY-2-PSECURE_VIOLATION: Security violation occurred, caused by MAC address $srcCisco on port $ingressPort.',
              );
              _drop(
                engine,
                sw,
                peerId,
                ingressPort,
                frame,
                inLayers,
                'Port security violation (restrict) from $srcCisco on $ingressPort',
              );
              return;
            case PortSecurityViolation.shutdown:
              portSt.securityViolations++;
              portSt.errDisabled = true;
              engine.topology.recomputeLinkStates();
              engine.emitSyslog(
                sw.id,
                '%PM-4-ERR_DISABLE: psecure-violation error detected on $ingressPort, putting $ingressPort in err-disable state',
              );
              _drop(
                engine,
                sw,
                peerId,
                ingressPort,
                frame,
                inLayers,
                'Port security violation (shutdown) from $srcCisco on $ingressPort',
              );
              return;
          }
        }
      }
    }

    // Learn source MAC into per-VLAN CAM table and schedule exact 300s aging.
    if (!frame.srcMac.isMulticast && !frame.srcMac.isZero) {
      sw.runtime.cam[(vlanId, frame.srcMac)] = CamEntry(
        mac: frame.srcMac,
        vlanId: vlanId,
        portName: ingressPort,
        learnedAtMs: engine.clockMs,
      );
      engine.schedule(SimConstants.camAgingMs, () => ageCamEntries(sw, engine.clockMs));
    }

    inLayers.add(
      OsiLayerStep(
        layerNumber: 2,
        summary: 'Ethernet II Header ${frame.srcMac.toCiscoString()} >> ${frame.dstMac.toCiscoString()} (VLAN $vlanId)',
        details: [
          'Frame arrives on $ingressPort (VLAN $vlanId).',
          'Switch learns source MAC ${frame.srcMac.toCiscoString()} on $ingressPort.',
        ],
        action: OsiAction.transfer,
      ),
    );

    if (stpState == StpPortState.learning) {
      // Learning state learns MACs but does not forward yet.
      _drop(engine, sw, peerId, ingressPort, frame, inLayers, 'STP learning state');
      return;
    }

    // Local delivery to switch SVI (`Vlan<vlanId>`) if destination MAC matches SVI or broadcast.
    final sviName = 'Vlan$vlanId';
    final sviCfg = sw.config.interfaces[sviName];
    final sviUp = sviCfg != null &&
        sviCfg.adminUp &&
        sviCfg.ip != null &&
        sw.runtime.portState(sviName).lineProtocolUp;
    final isForSvi = sviUp && frame.dstMac == sw.macFor(sviName);
    if (isForSvi) {
      stack.nic?.handleIngress(sw, sviName, frame.withVlanTag(null), engine, inLayers);
      return;
    }

    // Forwarding lookup in per-VLAN CAM table.
    final egressPorts = <String>[];
    if (!frame.dstMac.isBroadcast && !frame.dstMac.isMulticast) {
      final hit = sw.runtime.cam[(vlanId, frame.dstMac)];
      if (hit != null) {
        if (hit.portName != ingressPort && _canForwardOut(sw, hit.portName, vlanId)) {
          egressPorts.add(hit.portName);
        }
      } else {
        _collectFloodPorts(sw, ingressPort, vlanId, egressPorts);
      }
    } else {
      _collectFloodPorts(sw, ingressPort, vlanId, egressPorts);
    }

    final outLayers = <OsiLayerStep>[
      if (egressPorts.isNotEmpty) ...[
        OsiLayerStep(
          layerNumber: 2,
          summary: 'Ethernet II Header ${frame.srcMac.toCiscoString()} >> ${frame.dstMac.toCiscoString()}',
          details: [
            egressPorts.length == 1
                ? 'Switch forwards frame out ${egressPorts.first} (VLAN $vlanId).'
                : 'Switch floods frame out ${egressPorts.join(', ')} (VLAN $vlanId).',
          ],
          action: OsiAction.encapsulate,
        ),
        OsiLayerStep(
          layerNumber: 1,
          summary: 'Port(s): ${egressPorts.join(', ')}',
          details: ['Transmitting out ${egressPorts.join(', ')}.'],
          action: OsiAction.transmit,
        ),
      ],
    ];

    engine.recordFrameEvent(
      protocol: frame.protocolType,
      lastDeviceId: peerId,
      atDeviceId: sw.id,
      ingressPortName: ingressPort,
      egressPortNames: egressPorts,
      inboundFrame: frame,
      outboundFrame: egressPorts.isNotEmpty ? frame : null,
      inLayers: inLayers,
      outLayers: outLayers,
      dropped: egressPorts.isEmpty && !sviUp,
      dropReason: egressPorts.isEmpty && !sviUp ? 'No eligible egress ports in VLAN $vlanId' : null,
    );

    // Broadcast/multicast also delivered up to local SVI if present (e.g., ARP for SVI IP).
    if (sviUp && (frame.dstMac.isBroadcast || frame.dstMac.isMulticast)) {
      stack.nic?.handleIngress(sw, sviName, frame.withVlanTag(null), engine, List<OsiLayerStep>.of(inLayers));
    }

    for (final outPort in egressPorts) {
      final outFrame = _tagForEgress(sw, outPort, vlanId, frame);
      engine.transmit(sw, outPort, outFrame, recordOriginEvent: false);
    }
  }

  /// Sends a frame originated by an SVI (`Vlan<vlanId>`) out the appropriate switch port(s).
  void sendFromSvi(
    DeviceNode sw,
    int vlanId,
    EthernetFrame frame,
    SimulationEngine engine, {
    List<OsiLayerStep>? outLayers,
  }) {
    final egressPorts = <String>[];
    if (!frame.dstMac.isBroadcast && !frame.dstMac.isMulticast) {
      final hit = sw.runtime.cam[(vlanId, frame.dstMac)];
      if (hit != null && _canForwardOut(sw, hit.portName, vlanId)) {
        egressPorts.add(hit.portName);
      } else {
        _collectFloodPorts(sw, '', vlanId, egressPorts);
      }
    } else {
      _collectFloodPorts(sw, '', vlanId, egressPorts);
    }
    for (final outPort in egressPorts) {
      final tagged = _tagForEgress(sw, outPort, vlanId, frame);
      engine.transmit(sw, outPort, tagged, outLayers: outLayers);
    }
  }

  bool _canForwardOut(DeviceNode sw, String portName, int vlanId) {
    final p = sw.tryPort(portName);
    if (p == null || p.media != PortMedia.copper) return false;
    final cfg = sw.config.interfaces[portName];
    if (cfg != null && cfg.isRoutedPort) return false;
    final st = sw.runtime.portState(portName);
    if (!st.lineProtocolUp) return false;
    final stpState = sw.runtime.stp.portStates[portName];
    if (stpState != null && stpState != StpPortState.forwarding) return false;
    if (st.switchMode == OperationalSwitchMode.trunk) {
      return cfg == null || cfg.allowsVlanOnTrunk(vlanId);
    }
    return (cfg?.accessVlan ?? 1) == vlanId;
  }

  void _collectFloodPorts(DeviceNode sw, String ingressPort, int vlanId, List<String> out) {
    for (final p in sw.ports) {
      if (p.name == ingressPort) continue;
      if (_canForwardOut(sw, p.name, vlanId)) {
        out.add(p.name);
      }
    }
  }

  EthernetFrame _tagForEgress(DeviceNode sw, String outPort, int vlanId, EthernetFrame frame) {
    final cfg = sw.config.interfaces[outPort];
    final st = sw.runtime.portState(outPort);
    if (st.switchMode == OperationalSwitchMode.trunk) {
      final nativeVlan = cfg?.nativeVlan ?? 1;
      return frame.withVlanTag(vlanId == nativeVlan ? null : vlanId);
    }
    return frame.withVlanTag(null);
  }

  void _drop(
    SimulationEngine engine,
    DeviceNode sw,
    String? peerId,
    String ingressPort,
    EthernetFrame frame,
    List<OsiLayerStep> inLayers,
    String reason,
  ) {
    engine.recordFrameEvent(
      protocol: frame.protocolType,
      lastDeviceId: peerId,
      atDeviceId: sw.id,
      ingressPortName: ingressPort,
      inboundFrame: frame,
      inLayers: [
        ...inLayers,
        OsiLayerStep(layerNumber: 2, summary: 'Drop ($reason)', details: [reason], action: OsiAction.drop),
      ],
      dropped: true,
      dropReason: reason,
    );
  }
}
