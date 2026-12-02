import '../engine/frame_event.dart';
import '../engine/sim_constants.dart';
import '../engine/simulation_engine.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/device_runtime.dart';
import '../model/enums.dart';
import '../net/network_types.dart';
import '../pdu/arp_packet.dart';
import '../pdu/link_frame.dart';
import 'protocol_module.dart';

/// ARP resolution, 4-hour cache, and 2-second pending packet queue.
final class ArpModule implements ProtocolModule {
  @override
  void start(DeviceNode device, SimulationEngine engine) {}

  @override
  void stop(DeviceNode device, SimulationEngine engine) {}

  void _purgeExpired(DeviceNode dev, int nowMs) {
    dev.runtime.arp.removeWhere((_, e) => !e.isStatic && nowMs >= e.expiresAtMs);
    dev.runtime.pendingArp.removeWhere((p) => (nowMs - p.createdAtMs) >= SimConstants.arpRetryMs);
  }

  /// Resolves [nextHopIp] via ARP on [ifaceName] and transmits [payload] (with EtherType `0x0800`).
  ///
  /// Returns `true` if sent immediately (ARP cache hit), or `false` if an ARP Request was sent.
  /// Matches Cisco behavior: PCs/Servers buffer the packet while awaiting ARP; Routers/L3 switches
  /// drop the triggering packet and send an ARP Request (producing authentic `.!!!!` cold pings).
  bool resolveAndSend(
    DeviceNode dev,
    String ifaceName,
    Ipv4Address nextHopIp,
    PduPayload payload,
    SimulationEngine engine, {
    List<OsiLayerStep>? upperOutLayers,
    String? pduTagId,
  }) {
    _purgeExpired(dev, engine.clockMs);
    final ifaceCfg = dev.config.interfaces[ifaceName];
    final srcIp = ifaceCfg?.ip;
    final srcMac = dev.macFor(ifaceName);
    final dot1qTag = (ifaceCfg != null && ifaceCfg.isSubInterface && !ifaceCfg.dot1qNative)
        ? ifaceCfg.dot1qVlan
        : null;

    // Broadcast/multicast bypass ARP lookup.
    if (nextHopIp.isBroadcast || nextHopIp.isMulticast) {
      final dstMac = nextHopIp.isBroadcast
          ? MacAddress.broadcast
          : _multicastMacFor(nextHopIp);
      final frame = EthernetFrame(
        srcMac: srcMac,
        dstMac: dstMac,
        etherType: 0x0800,
        payload: payload,
        dot1qVlanId: dot1qTag,
      );
      _emitEthernet(dev, ifaceName, frame, engine, outLayers: upperOutLayers, pduTagId: pduTagId);
      return true;
    }

    final cached = dev.runtime.arp[nextHopIp];
    if (cached != null) {
      final frame = EthernetFrame(
        srcMac: srcMac,
        dstMac: cached.mac,
        etherType: 0x0800,
        payload: payload,
        dot1qVlanId: dot1qTag,
      );
      final layers = <OsiLayerStep>[
        ...?upperOutLayers,
        OsiLayerStep(
          layerNumber: 2,
          summary: 'Ethernet II Header ${srcMac.toCiscoString()} >> ${cached.mac.toCiscoString()}',
          details: ['ARP cache hit for $nextHopIp -> ${cached.mac.toCiscoString()}. Encapsulating in Ethernet II.'],
          action: OsiAction.encapsulate,
        ),
        OsiLayerStep(
          layerNumber: 1,
          summary: 'Port ${ifaceCfg?.parentInterfaceName ?? ifaceName}',
          details: ['Transmitting frame out ${ifaceCfg?.parentInterfaceName ?? ifaceName}.'],
          action: OsiAction.transmit,
        ),
      ];
      _emitEthernet(dev, ifaceName, frame, engine, outLayers: layers, pduTagId: pduTagId);
      return true;
    }

    // ARP cache miss: PC/Server buffers packet; Router/L3 Switch drops triggering packet.
    final isEndHost = dev.role == DeviceRole.pc || dev.role == DeviceRole.server;
    if (isEndHost) {
      final pending = PendingArp(
        interfaceName: ifaceName,
        nextHopIp: nextHopIp,
        queuedPacket: payload,
        createdAtMs: engine.clockMs,
        dot1qVlanId: dot1qTag,
        pduTagId: pduTagId,
      );
      dev.runtime.pendingArp.add(pending);
      engine.schedule(SimConstants.arpRetryMs, () {
        dev.runtime.pendingArp.remove(pending);
      });
    }

    if (srcIp != null) {
      final arpReq = ArpPacket(
        isRequest: true,
        senderMac: srcMac,
        senderIp: srcIp,
        targetMac: MacAddress.zero,
        targetIp: nextHopIp,
      );
      final reqFrame = EthernetFrame(
        srcMac: srcMac,
        dstMac: MacAddress.broadcast,
        etherType: 0x0806,
        payload: arpReq,
        dot1qVlanId: dot1qTag,
      );
      final arpLayers = <OsiLayerStep>[
        OsiLayerStep(
          layerNumber: 2,
          summary: 'ARP Request: Who has $nextHopIp? Tell $srcIp',
          details: [
            'Next-hop IP $nextHopIp is not in ARP table.',
            'Constructing ARP Request broadcast from ${srcMac.toCiscoString()}.',
          ],
          action: OsiAction.encapsulate,
        ),
        OsiLayerStep(
          layerNumber: 1,
          summary: 'Port ${ifaceCfg?.parentInterfaceName ?? ifaceName}',
          details: ['Transmitting ARP Request broadcast.'],
          action: OsiAction.transmit,
        ),
      ];
      _emitEthernet(dev, ifaceName, reqFrame, engine, outLayers: arpLayers);
    }
    return false;
  }

  void handleIngress(
    DeviceNode dev,
    String ifaceName,
    EthernetFrame frame,
    ArpPacket arp,
    SimulationEngine engine,
    List<OsiLayerStep> inLayers,
  ) {
    _purgeExpired(dev, engine.clockMs);
    final ifaceCfg = dev.config.interfaces[ifaceName];
    final myIp = ifaceCfg?.ip;
    final myMac = dev.macFor(ifaceName);
    final physPort = ifaceCfg?.parentInterfaceName ?? ifaceName;
    final peerId = dev.tryPort(physPort) != null
        ? engine.topology.findPeer(PortRef(dev.id, physPort))?.device.id
        : null;

    // Detect duplicate IPv4 address on the LAN (RFC 5227 / Gratuitous ARP check).
    var isConflict = false;
    if (!arp.senderIp.isZero && !arp.senderMac.isZero) {
      for (final cfg in dev.config.interfaces.values) {
        if (!cfg.adminUp || cfg.ip == null) continue;
        if (!dev.runtime.portState(cfg.name).lineProtocolUp) continue;
        if (cfg.ip == arp.senderIp && arp.senderMac != dev.macFor(cfg.name)) {
          isConflict = true;
          dev.runtime.ipConflictWarning =
              'IP address conflict detected for ${arp.senderIp} (other MAC ${arp.senderMac.toCiscoString()})';
          engine.emitSyslog(
            dev.id,
            '%IP-4-DUPADDR: Duplicate address ${arp.senderIp} on $ifaceName, sourced by ${arp.senderMac.toCiscoString()}',
          );
          break;
        }
      }
    }

    // Learn sender's ARP mapping whenever valid and non-conflicting.
    if (!isConflict && !arp.senderIp.isZero && !arp.senderMac.isZero) {
      dev.runtime.arp[arp.senderIp] = ArpEntry(
        ip: arp.senderIp,
        mac: arp.senderMac,
        interfaceName: ifaceName,
        expiresAtMs: engine.clockMs + SimConstants.arpCacheTtlMs,
      );
    }

    if (arp.isRequest) {
      final isNatAlias = ifaceCfg?.natRole == NatRole.outside &&
          (dev.role == DeviceRole.router ||
              (dev.role == DeviceRole.l3Switch && dev.config.ipRouting)) &&
          dev.config.staticNatRules.any((r) => r.insideGlobal == arp.targetIp);
      if ((myIp != null && arp.targetIp == myIp) || isNatAlias) {
        final replyIp = (myIp != null && arp.targetIp == myIp) ? myIp : arp.targetIp;
        final reply = ArpPacket(
          isRequest: false,
          senderMac: myMac,
          senderIp: replyIp,
          targetMac: arp.senderMac,
          targetIp: arp.senderIp,
        );
        final dot1qTag = (ifaceCfg != null && ifaceCfg.isSubInterface && !ifaceCfg.dot1qNative)
            ? ifaceCfg.dot1qVlan
            : null;
        final replyFrame = EthernetFrame(
          srcMac: myMac,
          dstMac: arp.senderMac,
          etherType: 0x0806,
          payload: reply,
          dot1qVlanId: dot1qTag,
        );
        final outLayers = <OsiLayerStep>[
          OsiLayerStep(
            layerNumber: 2,
            summary: 'ARP Reply: $replyIp is at ${myMac.toCiscoString()}',
            details: [
              'Target IP $replyIp matches $ifaceName${isNatAlias ? ' (NAT alias)' : ''}. Sending unicast ARP Reply to ${arp.senderIp}.',
            ],
            action: OsiAction.encapsulate,
          ),
          OsiLayerStep(
            layerNumber: 1,
            summary: 'Port $physPort',
            details: ['Transmitting ARP Reply out $physPort.'],
            action: OsiAction.transmit,
          ),
        ];
        engine.recordFrameEvent(
          protocol: ProtocolType.arp,
          lastDeviceId: peerId,
          atDeviceId: dev.id,
          ingressPortName: physPort,
          egressPortNames: [physPort],
          inboundFrame: frame,
          outboundFrame: replyFrame,
          inLayers: inLayers,
          outLayers: outLayers,
        );
        _emitEthernet(dev, ifaceName, replyFrame, engine, recordOrigin: false);
      } else {
        engine.recordFrameEvent(
          protocol: ProtocolType.arp,
          lastDeviceId: peerId,
          atDeviceId: dev.id,
          ingressPortName: physPort,
          inboundFrame: frame,
          inLayers: [
            ...inLayers,
            OsiLayerStep(
              layerNumber: 2,
              summary: 'ARP Target IP Mismatch',
              details: ['ARP target ${arp.targetIp} is not $myIp; frame dropped.'],
              action: OsiAction.drop,
            ),
          ],
          dropped: true,
          dropReason: 'ARP target IP mismatch',
        );
      }
      return;
    }

    // ARP Reply: accept and flush any buffered packets for senderIp.
    engine.recordFrameEvent(
      protocol: ProtocolType.arp,
      lastDeviceId: peerId,
      atDeviceId: dev.id,
      ingressPortName: physPort,
      inboundFrame: frame,
      inLayers: [
        ...inLayers,
        OsiLayerStep(
          layerNumber: 2,
          summary: 'ARP Reply Accepted',
          details: ['Updated ARP table: ${arp.senderIp} -> ${arp.senderMac.toCiscoString()}.'],
          action: OsiAction.accept,
        ),
      ],
    );

    final ready = dev.runtime.pendingArp
        .where((p) => p.nextHopIp == arp.senderIp && p.interfaceName == ifaceName)
        .toList();
    for (final pending in ready) {
      dev.runtime.pendingArp.remove(pending);
      final pkt = pending.queuedPacket;
      if (pkt is PduPayload) {
        final outFrame = EthernetFrame(
          srcMac: myMac,
          dstMac: arp.senderMac,
          etherType: 0x0800,
          payload: pkt,
          dot1qVlanId: pending.dot1qVlanId,
        );
        final outLayers = <OsiLayerStep>[
          OsiLayerStep(
            layerNumber: 3,
            summary: 'Queued ${pkt.protocolType.name.toUpperCase()} Packet Released',
            details: ['ARP resolved ${arp.senderIp} -> ${arp.senderMac.toCiscoString()}. Dequeuing packet.'],
            action: OsiAction.queue,
          ),
          OsiLayerStep(
            layerNumber: 2,
            summary: 'Ethernet II Header ${myMac.toCiscoString()} >> ${arp.senderMac.toCiscoString()}',
            details: ['Encapsulating dequeued packet into Ethernet II frame.'],
            action: OsiAction.encapsulate,
          ),
          OsiLayerStep(
            layerNumber: 1,
            summary: 'Port $physPort',
            details: ['Transmitting frame out $physPort.'],
            action: OsiAction.transmit,
          ),
        ];
        _emitEthernet(
          dev,
          ifaceName,
          outFrame,
          engine,
          outLayers: outLayers,
          pduTagId: pending.pduTagId,
        );
      }
    }
  }

  void _emitEthernet(
    DeviceNode dev,
    String ifaceName,
    EthernetFrame frame,
    SimulationEngine engine, {
    bool recordOrigin = true,
    List<OsiLayerStep>? outLayers,
    String? pduTagId,
  }) {
    final cfg = dev.config.interfaces[ifaceName];
    if (cfg != null && cfg.isSvi && cfg.sviVlanId != null) {
      engine.stackFor(dev.id).switchMod?.sendFromSvi(dev, cfg.sviVlanId!, frame, engine, outLayers: outLayers);
      return;
    }
    final physPort = cfg?.parentInterfaceName ?? ifaceName;
    engine.transmit(dev, physPort, frame, recordOriginEvent: recordOrigin, outLayers: outLayers, pduTagId: pduTagId);
  }

  static MacAddress _multicastMacFor(Ipv4Address ip) => MacAddress([
        0x01,
        0x00,
        0x5E,
        ip.octet1 & 0x7F,
        ip.octet2,
        ip.octet3,
      ]);
}
