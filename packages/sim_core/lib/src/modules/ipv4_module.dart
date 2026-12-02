import '../engine/frame_event.dart';
import '../engine/sim_constants.dart';
import '../engine/simulation_engine.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/enums.dart';
import '../net/network_types.dart';
import '../pdu/ipv4_icmp_packet.dart';
import '../pdu/link_frame.dart';
import '../routing/routing_table.dart';
import 'acl_evaluator.dart';
import 'nat_module.dart';
import 'protocol_module.dart';

/// Layer 3 IPv4 forwarding, local delivery, Serial HDLC framing bypass, and L4 demultiplexing.
final class Ipv4Module implements ProtocolModule {
  @override
  void start(DeviceNode device, SimulationEngine engine) {}

  @override
  void stop(DeviceNode device, SimulationEngine engine) {}

  int defaultTtlFor(DeviceNode dev) =>
      (dev.role == DeviceRole.pc || dev.role == DeviceRole.server)
          ? SimConstants.hostDefaultTtl
          : SimConstants.ciscoDefaultTtl;

  /// Originates and routes an IPv4 packet from [dev] toward [dstIp].
  /// Returns `false` if no route exists (destination unreachable locally).
  bool sendPacket(
    DeviceNode dev, {
    required Ipv4Address dstIp,
    required int protocol,
    required PduPayload payload,
    Ipv4Address? srcIpOverride,
    String? forceEgressInterface,
    int? ttl,
    String? pduTagId,
    required SimulationEngine engine,
    List<OsiLayerStep>? upperOutLayers,
  }) {
    String egressIface;
    Ipv4Address nextHopIp;
    if (forceEgressInterface != null) {
      egressIface = forceEgressInterface;
      nextHopIp = dstIp;
    } else {
      final rib = RoutingTable.buildFor(dev, engine.topology);
      final resolved = rib.resolve(dstIp);
      if (resolved == null) return false;
      egressIface = resolved.egressInterface;
      nextHopIp = resolved.nextHopIp;
    }

    final egressCfg = dev.config.interfaces[egressIface];
    final srcIp = srcIpOverride ?? egressCfg?.ip ?? Ipv4Address.zero;
    final pkt = Ipv4Packet(
      srcIp: srcIp,
      dstIp: dstIp,
      ttl: ttl ?? defaultTtlFor(dev),
      protocol: protocol,
      payload: payload,
    );

    final outLayers = <OsiLayerStep>[
      ...?upperOutLayers,
      OsiLayerStep(
        layerNumber: 3,
        summary: 'IP Header: Src $srcIp >> Dst $dstIp (TTL=${pkt.ttl})',
        details: ['Originating IPv4 packet toward $dstIp via $egressIface (next-hop $nextHopIp).'],
        action: OsiAction.encapsulate,
      ),
    ];

    _transmitOverInterface(dev, egressIface, nextHopIp, pkt, engine, outLayers: outLayers, pduTagId: pduTagId);
    return true;
  }

  void handleIngress(
    DeviceNode dev,
    String ingressIface,
    LinkFrame frame,
    SimulationEngine engine,
    List<OsiLayerStep> inLayers,
  ) {
    if (frame.payload is! Ipv4Packet) return;
    final pkt = frame.payload as Ipv4Packet;
    final physPort = dev.config.interfaces[ingressIface]?.parentInterfaceName ?? ingressIface;
    final peerId = dev.tryPort(physPort) != null
        ? engine.topology.findPeer(PortRef(dev.id, physPort))?.device.id
        : null;

    // Inbound ACL evaluation (runs before local delivery or forwarding).
    final inCfg = dev.config.interfaces[ingressIface];
    String? inAclPermitNote;
    if (inCfg?.aclIn != null) {
      final res = AclEvaluator.evaluate(dev, inCfg!.aclIn!, pkt);
      if (!res.permitted) {
        engine.recordFrameEvent(
          protocol: pkt.protocolType,
          lastDeviceId: peerId,
          atDeviceId: dev.id,
          ingressPortName: physPort,
          inboundFrame: frame,
          inLayers: [
            ...inLayers,
            OsiLayerStep(
              layerNumber: 3,
              summary: 'Inbound ACL ${inCfg.aclIn} DENIED',
              details: [
                'Packet Src ${pkt.srcIp} -> Dst ${pkt.dstIp} evaluated against inbound ACL ${inCfg.aclIn}.',
                _aclDenyReason(res),
              ],
              action: OsiAction.drop,
            ),
          ],
          dropped: true,
          dropReason: 'Inbound ACL ${inCfg.aclIn} denied',
        );
        return;
      }
      inAclPermitNote = _aclPermitNote('Inbound', res);
    }

    // Outside -> Inside NAT (runs after inbound ACL, before local delivery & routing).
    final natInSteps = <OsiLayerStep>[];
    final inPkt = NatModule.translateOutsideToInside(
      dev,
      ingressIface,
      pkt,
      engine,
      natInSteps,
    );
    final natInDetails = [
      for (final s in natInSteps.where((s) => s.layerNumber == 3)) ...s.details,
    ];
    final natInExtraLayers = [
      for (final s in natInSteps.where((s) => s.layerNumber != 3)) s,
    ];

    // Check local delivery (own interface IP, directed/limited broadcast, or multicast).
    if (_isLocalDestination(dev, ingressIface, inPkt.dstIp)) {
      inLayers.add(
        OsiLayerStep(
          layerNumber: 3,
          summary: 'IP Header: Src ${inPkt.srcIp} >> Dst ${inPkt.dstIp}',
          details: [
            'Destination IP ${inPkt.dstIp} matches ${dev.config.hostname}. Decapsulating to protocol ${inPkt.protocol}.',
            if (inAclPermitNote != null) inAclPermitNote,
            ...natInDetails,
          ],
          action: OsiAction.deEncapsulate,
        ),
      );
      inLayers.addAll(natInExtraLayers);
      _deliverLocal(dev, ingressIface, frame, inPkt, engine, inLayers);
      return;
    }

    final canRoute = dev.role == DeviceRole.router ||
        (dev.role == DeviceRole.l3Switch && dev.config.ipRouting);
    if (!canRoute) {
      engine.recordFrameEvent(
        protocol: inPkt.protocolType,
        lastDeviceId: peerId,
        atDeviceId: dev.id,
        ingressPortName: physPort,
        inboundFrame: frame,
        inLayers: [
          ...inLayers,
          OsiLayerStep(
            layerNumber: 3,
            summary: 'IP Destination Mismatch (Host)',
            details: ['${dev.config.hostname} is not a router; dropping packet for ${inPkt.dstIp}.'],
            action: OsiAction.drop,
          ),
        ],
        dropped: true,
        dropReason: 'Host IP mismatch',
      );
      return;
    }

    // Decrement TTL before routing.
    final nextTtl = inPkt.ttl - 1;
    if (nextTtl <= 0) {
      inLayers.add(
        OsiLayerStep(
          layerNumber: 3,
          summary: 'IP TTL Expired (TTL=0)',
          details: [
            'Packet TTL reached 0 on ${dev.config.hostname}; dropping and sending ICMP Time Exceeded.',
            ...natInDetails,
          ],
          action: OsiAction.drop,
        ),
      );
      inLayers.addAll(natInExtraLayers);
      engine.recordFrameEvent(
        protocol: inPkt.protocolType,
        lastDeviceId: peerId,
        atDeviceId: dev.id,
        ingressPortName: physPort,
        inboundFrame: frame,
        inLayers: inLayers,
        dropped: true,
        dropReason: 'TTL exceeded',
      );
      if (inPkt.payload is IcmpPacket) {
        final orig = inPkt.payload as IcmpPacket;
        if (orig.type != IcmpPacket.typeTimeExceeded && orig.type != IcmpPacket.typeDestUnreachable) {
          final myIp = dev.config.interfaces[ingressIface]?.ip;
          sendPacket(
            dev,
            dstIp: inPkt.srcIp,
            srcIpOverride: myIp,
            protocol: 1,
            payload: IcmpPacket(
              type: IcmpPacket.typeTimeExceeded,
              code: 0,
              identifier: orig.identifier,
              sequence: orig.sequence,
              originalDstIp: inPkt.dstIp,
            ),
            engine: engine,
          );
        }
      }
      return;
    }

    final rib = RoutingTable.buildFor(dev, engine.topology);
    final resolved = rib.resolve(inPkt.dstIp);
    if (resolved == null) {
      inLayers.add(
        OsiLayerStep(
          layerNumber: 3,
          summary: 'No Route to ${inPkt.dstIp}',
          details: [
            'Routing table lookup failed for ${inPkt.dstIp}. Dropping and sending ICMP Unreachable.',
            ...natInDetails,
          ],
          action: OsiAction.drop,
        ),
      );
      inLayers.addAll(natInExtraLayers);
      engine.recordFrameEvent(
        protocol: inPkt.protocolType,
        lastDeviceId: peerId,
        atDeviceId: dev.id,
        ingressPortName: physPort,
        inboundFrame: frame,
        inLayers: inLayers,
        dropped: true,
        dropReason: 'No route to host',
      );
      if (inPkt.payload is IcmpPacket) {
        final orig = inPkt.payload as IcmpPacket;
        if (orig.type == IcmpPacket.typeEchoRequest) {
          final myIp = dev.config.interfaces[ingressIface]?.ip;
          sendPacket(
            dev,
            dstIp: inPkt.srcIp,
            srcIpOverride: myIp,
            protocol: 1,
            payload: IcmpPacket(
              type: IcmpPacket.typeDestUnreachable,
              code: 1,
              identifier: orig.identifier,
              sequence: orig.sequence,
              originalDstIp: inPkt.dstIp,
            ),
            engine: engine,
          );
        }
      }
      return;
    }

    inLayers.add(
      OsiLayerStep(
        layerNumber: 3,
        summary: 'IP Lookup: ${inPkt.dstIp} via ${resolved.egressInterface}',
        details: [
          'Matched ${resolved.route.network}/${resolved.route.mask.prefixLength} (${resolved.route.source.name}).',
          'Decremented TTL to $nextTtl; forwarding to next-hop ${resolved.nextHopIp}.',
          if (inAclPermitNote != null) inAclPermitNote,
          ...natInDetails,
        ],
        action: OsiAction.transfer,
      ),
    );
    inLayers.addAll(natInExtraLayers);

    // Inside -> Outside NAT (runs after routing lookup and before outbound ACL).
    final natOutSteps = <OsiLayerStep>[];
    final forwarded = NatModule.translateInsideToOutside(
      dev,
      ingressIface,
      resolved.egressInterface,
      inPkt.withTtl(nextTtl),
      engine,
      natOutSteps,
    );
    final natOutDetails = [
      for (final s in natOutSteps.where((s) => s.layerNumber == 3)) ...s.details,
    ];
    final natOutExtraLayers = [
      for (final s in natOutSteps.where((s) => s.layerNumber != 3)) s,
    ];

    final egressCfg = dev.config.interfaces[resolved.egressInterface];
    final egressPhys = egressCfg?.parentInterfaceName ?? resolved.egressInterface;

    // Outbound ACL evaluation (transit forwarded traffic only, not locally originated).
    String? outAclPermitNote;
    if (egressCfg?.aclOut != null) {
      final outRes = AclEvaluator.evaluate(dev, egressCfg!.aclOut!, forwarded);
      if (!outRes.permitted) {
        engine.recordFrameEvent(
          protocol: forwarded.protocolType,
          lastDeviceId: peerId,
          atDeviceId: dev.id,
          ingressPortName: physPort,
          inboundFrame: frame,
          inLayers: inLayers,
          outLayers: [
            ...natOutExtraLayers,
            OsiLayerStep(
              layerNumber: 3,
              summary: 'Outbound ACL ${egressCfg.aclOut} DENIED',
              details: [
                'Packet Src ${forwarded.srcIp} -> Dst ${forwarded.dstIp} evaluated against outbound ACL ${egressCfg.aclOut} on ${resolved.egressInterface}.',
                _aclDenyReason(outRes),
                ...natOutDetails,
              ],
              action: OsiAction.drop,
            ),
          ],
          dropped: true,
          dropReason: 'Outbound ACL ${egressCfg.aclOut} denied',
        );
        return;
      }
      outAclPermitNote = _aclPermitNote('Outbound', outRes);
    }

    final outLayers = <OsiLayerStep>[
      ...natOutExtraLayers,
      OsiLayerStep(
        layerNumber: 3,
        summary: 'IP Header: Src ${forwarded.srcIp} >> Dst ${forwarded.dstIp} (TTL=$nextTtl)',
        details: [
          'Forwarding out ${resolved.egressInterface} to ${resolved.nextHopIp}.',
          if (outAclPermitNote != null) outAclPermitNote,
          ...natOutDetails,
        ],
        action: OsiAction.encapsulate,
      ),
    ];

    final egressPortSpec = dev.tryPort(egressPhys);
    final isSerialEgress = egressPortSpec?.media == PortMedia.serial;
    final dot1qTag = (egressCfg != null &&
            egressCfg.isSubInterface &&
            !egressCfg.dot1qNative)
        ? egressCfg.dot1qVlan
        : null;

    if (isSerialEgress) {
      engine.recordFrameEvent(
        protocol: forwarded.protocolType,
        lastDeviceId: peerId,
        atDeviceId: dev.id,
        ingressPortName: physPort,
        egressPortNames: [egressPhys],
        inboundFrame: frame,
        outboundFrame: HdlcFrame(etherType: 0x0800, payload: forwarded),
        inLayers: inLayers,
        outLayers: outLayers,
      );
    } else {
      final arpHit = dev.runtime.arp[resolved.nextHopIp];
      final hasL2Target = resolved.nextHopIp.isBroadcast ||
          resolved.nextHopIp.isMulticast ||
          arpHit != null;
      if (!hasL2Target) {
        engine.recordFrameEvent(
          protocol: forwarded.protocolType,
          lastDeviceId: peerId,
          atDeviceId: dev.id,
          ingressPortName: physPort,
          inboundFrame: frame,
          inLayers: [
            ...inLayers,
            OsiLayerStep(
              layerNumber: 2,
              summary: 'ARP Unresolved for ${resolved.nextHopIp}',
              details: [
                'Next-hop ${resolved.nextHopIp} is not in ARP cache; router drops IPv4 packet and triggers ARP Request.',
              ],
              action: OsiAction.drop,
            ),
          ],
          dropped: true,
          dropReason: 'ARP unresolved (sending ARP Request)',
        );
      } else {
        final dstMac = resolved.nextHopIp.isBroadcast
            ? MacAddress.broadcast
            : (resolved.nextHopIp.isMulticast
                ? MacAddress([
                    0x01,
                    0x00,
                    0x5E,
                    resolved.nextHopIp.octet1 & 0x7F,
                    resolved.nextHopIp.octet2,
                    resolved.nextHopIp.octet3,
                  ])
                : arpHit!.mac);
        engine.recordFrameEvent(
          protocol: forwarded.protocolType,
          lastDeviceId: peerId,
          atDeviceId: dev.id,
          ingressPortName: physPort,
          egressPortNames: [egressPhys],
          inboundFrame: frame,
          outboundFrame: EthernetFrame(
            srcMac: dev.macFor(resolved.egressInterface),
            dstMac: dstMac,
            etherType: 0x0800,
            payload: forwarded,
            dot1qVlanId: dot1qTag,
          ),
          inLayers: inLayers,
          outLayers: outLayers,
        );
      }
    }

    _transmitOverInterface(
      dev,
      resolved.egressInterface,
      resolved.nextHopIp,
      forwarded,
      engine,
      recordOrigin: false,
    );
  }

  static String _aclDenyReason(AclEvalResult res) => res.implicitDeny
      ? 'Denied by implicit deny any on ACL ${res.aclName}.'
      : 'Matched rule: ${res.matchedRuleText} on ACL ${res.aclName}.';

  static String _aclPermitNote(String direction, AclEvalResult res) =>
      res.matchedRuleText != null
          ? '$direction ACL ${res.aclName} PERMITTED (${res.matchedRuleText}).'
          : '$direction ACL ${res.aclName} PERMITTED.';

  void _transmitOverInterface(
    DeviceNode dev,
    String egressIface,
    Ipv4Address nextHopIp,
    Ipv4Packet pkt,
    SimulationEngine engine, {
    bool recordOrigin = true,
    List<OsiLayerStep>? outLayers,
    String? pduTagId,
  }) {
    final physName = dev.config.interfaces[egressIface]?.parentInterfaceName ?? egressIface;
    final physPort = dev.tryPort(physName);
    if (physPort != null && physPort.media == PortMedia.serial) {
      // Serial WAN uses Cisco HDLC point-to-point framing (NO ARP!).
      final hdlc = HdlcFrame(etherType: 0x0800, payload: pkt);
      final layers = <OsiLayerStep>[
        ...?outLayers,
        const OsiLayerStep(
          layerNumber: 2,
          summary: 'Cisco HDLC Point-to-Point',
          details: ['Encapsulating IPv4 packet in HDLC frame (no ARP needed on Serial link).'],
          action: OsiAction.encapsulate,
        ),
        OsiLayerStep(
          layerNumber: 1,
          summary: 'Port $physName',
          details: ['Transmitting HDLC frame out $physName.'],
          action: OsiAction.transmit,
        ),
      ];
      engine.transmit(dev, physName, hdlc, recordOriginEvent: recordOrigin, outLayers: layers, pduTagId: pduTagId);
      return;
    }
    engine.stackFor(dev.id).arp!.resolveAndSend(
          dev,
          egressIface,
          nextHopIp,
          pkt,
          engine,
          upperOutLayers: outLayers,
          pduTagId: pduTagId,
        );
  }

  bool _isLocalDestination(DeviceNode dev, String ingressIface, Ipv4Address dst) {
    if (dst.isBroadcast || dst.isMulticast) return true;
    for (final cfg in dev.config.interfaces.values) {
      if (cfg.ip == null || !cfg.adminUp) continue;
      if (cfg.ip == dst) return true;
      if (cfg.name == ingressIface && cfg.mask != null && cfg.mask!.broadcastOf(cfg.ip!) == dst) {
        return true;
      }
    }
    return false;
  }

  void _deliverLocal(
    DeviceNode dev,
    String ingressIface,
    LinkFrame frame,
    Ipv4Packet pkt,
    SimulationEngine engine,
    List<OsiLayerStep> inLayers,
  ) {
    final stack = engine.stackFor(dev.id);
    if (pkt.protocol == 1 && pkt.payload is IcmpPacket && stack.icmp != null) {
      stack.icmp!.handleIngress(dev, ingressIface, frame, pkt, pkt.payload as IcmpPacket, engine, inLayers);
      return;
    }
    if (pkt.protocol == 17 && stack.onReceiveUdp != null) {
      stack.onReceiveUdp!(dev, ingressIface, frame, pkt, engine, inLayers);
      return;
    }
    if (pkt.protocol == 6 && stack.onReceiveTcp != null) {
      stack.onReceiveTcp!(dev, ingressIface, frame, pkt, engine, inLayers);
      return;
    }
    if (pkt.protocol == 89 && stack.onReceiveOspf != null) {
      stack.onReceiveOspf!(dev, ingressIface, frame, pkt, engine, inLayers);
      return;
    }
  }
}
