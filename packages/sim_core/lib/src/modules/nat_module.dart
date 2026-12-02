import '../engine/frame_event.dart';
import '../engine/sim_constants.dart';
import '../engine/simulation_engine.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/device_runtime.dart';
import '../model/enums.dart';
import '../net/network_types.dart';
import '../pdu/ipv4_icmp_packet.dart';
import '../pdu/l4_l7_packets.dart';
import '../pdu/link_frame.dart';
import 'acl_evaluator.dart';

typedef _L4Tuple = ({
  String proto,
  int srcPort,
  int dstPort,
  bool isIcmpError,
});

/// Cisco IOS Static NAT (`ip nat inside source static`) and Dynamic PAT
/// Overload (`ip nat inside source list <acl> interface <if> overload`).
final class NatModule {
  NatModule._();

  /// Removes expired dynamic NAT/PAT translations at [nowMs].
  static void pruneExpired(DeviceNode dev, int nowMs) {
    dev.runtime.natTranslations.removeWhere(
      (e) => !e.isStatic && nowMs >= e.expiresAtMs,
    );
  }

  /// Translates an outside-to-inside packet before local delivery / routing lookup.
  static Ipv4Packet translateOutsideToInside(
    DeviceNode dev,
    String inIface,
    Ipv4Packet pkt,
    SimulationEngine engine,
    List<OsiLayerStep> steps,
  ) {
    final inCfg = dev.config.interfaces[inIface];
    if (inCfg == null || inCfg.natRole != NatRole.outside) return pkt;

    pruneExpired(dev, engine.clockMs);
    final l4 = _extractL4(pkt);

    // 1. Check dynamic PAT/NAT table before static rules.
    if (l4 != null) {
      NatTranslationEntry? matched;
      for (final e in dev.runtime.natTranslations) {
        if (e.protocol == l4.proto &&
            e.insideGlobal == pkt.dstIp &&
            e.insideGlobalPort == l4.dstPort &&
            e.outsideLocal == pkt.srcIp &&
            (l4.proto == 'icmp' || e.outsidePort == l4.srcPort)) {
          matched = e;
          break;
        }
      }
      // Allow ICMP Time Exceeded / Dest Unreachable replies from intermediate hops.
      if (matched == null && l4.isIcmpError) {
        for (final e in dev.runtime.natTranslations) {
          if (e.protocol == 'icmp' &&
              e.insideGlobal == pkt.dstIp &&
              e.insideGlobalPort == l4.dstPort) {
            matched = e;
            break;
          }
        }
      }
      if (matched != null) {
        if (!matched.isStatic) {
          matched.expiresAtMs = engine.clockMs + _ttlForProtocol(l4.proto);
        }
        dev.runtime.natHits++;
        final newPayload = _rewriteDstPort(pkt.payload, matched.insideLocalPort);
        final out = pkt.copyWith(dstIp: matched.insideLocal, payload: newPayload);
        steps.addAll([
          OsiLayerStep(
            layerNumber: 3,
            summary: 'NAT Outside->Inside: ${pkt.dstIp} -> ${out.dstIp}',
            details: [
              'NAT Outside->Inside (PAT ${l4.proto}): translated Dst ${pkt.dstIp}:${l4.dstPort} -> ${out.dstIp}:${matched.insideLocalPort}.',
            ],
            action: OsiAction.transfer,
          ),
          OsiLayerStep(
            layerNumber: 4,
            summary: 'PAT Restore (${l4.proto.toUpperCase()}): ${l4.dstPort} -> ${matched.insideLocalPort}',
            details: [
              'Restored ${l4.proto.toUpperCase()} destination port/ID ${l4.dstPort} -> ${matched.insideLocalPort} for ${out.dstIp}.',
            ],
            action: OsiAction.transfer,
          ),
        ]);
        return out;
      }
    }

    // 2. Check static 1:1 NAT rules (`insideGlobal == pkt.dstIp`).
    for (final r in dev.config.staticNatRules) {
      if (r.insideGlobal == pkt.dstIp) {
        dev.runtime.natHits++;
        final out = pkt.copyWith(dstIp: r.insideLocal);
        steps.add(
          OsiLayerStep(
            layerNumber: 3,
            summary: 'NAT Outside->Inside: ${pkt.dstIp} -> ${out.dstIp}',
            details: [
              'NAT Outside->Inside (Static): translated Dst ${pkt.dstIp} -> ${out.dstIp}.',
            ],
            action: OsiAction.transfer,
          ),
        );
        return out;
      }
    }

    return pkt;
  }

  /// Translates an inside-to-outside packet after routing lookup and before outbound ACL.
  static Ipv4Packet translateInsideToOutside(
    DeviceNode dev,
    String inIface,
    String outIface,
    Ipv4Packet pkt,
    SimulationEngine engine,
    List<OsiLayerStep> steps,
  ) {
    final inCfg = dev.config.interfaces[inIface];
    final outCfg = dev.config.interfaces[outIface];
    if (inCfg == null ||
        outCfg == null ||
        inCfg.natRole != NatRole.inside ||
        outCfg.natRole != NatRole.outside) {
      return pkt;
    }

    pruneExpired(dev, engine.clockMs);

    // 1. Static NAT rules take precedence (`insideLocal == pkt.srcIp`).
    for (final r in dev.config.staticNatRules) {
      if (r.insideLocal == pkt.srcIp) {
        dev.runtime.natHits++;
        final out = pkt.copyWith(srcIp: r.insideGlobal);
        steps.add(
          OsiLayerStep(
            layerNumber: 3,
            summary: 'NAT Inside->Outside: ${pkt.srcIp} -> ${out.srcIp}',
            details: [
              'NAT Inside->Outside (Static): translated Src ${pkt.srcIp} -> ${out.srcIp}.',
            ],
            action: OsiAction.transfer,
          ),
        );
        return out;
      }
    }

    // 2. Dynamic PAT Overload rules matching `outIface`.
    final l4 = _extractL4(pkt);
    final hasRuleForOut = dev.config.patRules.any(
      (r) => r.outsideInterface == outIface,
    );
    if (l4 == null) {
      if (hasRuleForOut) dev.runtime.natMisses++;
      return pkt;
    }

    final globalIp = outCfg.ip;
    if (globalIp != null) {
      for (final rule in dev.config.patRules) {
        if (rule.outsideInterface != outIface) continue;
        if (!dev.config.accessLists.containsKey(rule.aclName)) continue;
        if (!AclEvaluator.evaluate(dev, rule.aclName, pkt).permitted) continue;

        NatTranslationEntry? entry;
        for (final e in dev.runtime.natTranslations) {
          if (!e.isStatic &&
              e.protocol == l4.proto &&
              e.insideLocal == pkt.srcIp &&
              e.insideLocalPort == l4.srcPort &&
              e.insideGlobal == globalIp &&
              e.outsideLocal == pkt.dstIp &&
              (l4.proto == 'icmp' || e.outsidePort == l4.dstPort)) {
            entry = e;
            break;
          }
        }

        final ttlMs = _ttlForProtocol(l4.proto);
        if (entry != null) {
          entry.expiresAtMs = engine.clockMs + ttlMs;
        } else {
          final mappedPort = _allocateFreePort(dev, l4.proto, globalIp);
          if (mappedPort == null) {
            dev.runtime.natMisses++;
            return pkt;
          }
          entry = NatTranslationEntry(
            protocol: l4.proto,
            insideLocal: pkt.srcIp,
            insideLocalPort: l4.srcPort,
            insideGlobal: globalIp,
            insideGlobalPort: mappedPort,
            outsideLocal: pkt.dstIp,
            outsidePort: l4.proto == 'icmp' ? l4.srcPort : l4.dstPort,
            expiresAtMs: engine.clockMs + ttlMs,
            isStatic: false,
          );
          dev.runtime.natTranslations.add(entry);
        }

        dev.runtime.natHits++;
        final newPayload = _rewriteSrcPort(pkt.payload, entry.insideGlobalPort);
        final out = pkt.copyWith(srcIp: globalIp, payload: newPayload);
        steps.addAll([
          OsiLayerStep(
            layerNumber: 4,
            summary: 'PAT Translate (${l4.proto.toUpperCase()}): ${l4.srcPort} -> ${entry.insideGlobalPort}',
            details: [
              'Translated ${l4.proto.toUpperCase()} source port/ID ${l4.srcPort} -> ${entry.insideGlobalPort} on $outIface (ACL ${rule.aclName}).',
            ],
            action: OsiAction.transfer,
          ),
          OsiLayerStep(
            layerNumber: 3,
            summary: 'NAT Inside->Outside: ${pkt.srcIp} -> ${out.srcIp}',
            details: [
              'NAT Inside->Outside (PAT ${l4.proto}): translated Src ${pkt.srcIp}:${l4.srcPort} -> ${out.srcIp}:${entry.insideGlobalPort}.',
            ],
            action: OsiAction.transfer,
          ),
        ]);
        return out;
      }
    }

    if (dev.config.staticNatRules.isNotEmpty || hasRuleForOut) {
      dev.runtime.natMisses++;
    }
    return pkt;
  }

  static int? _allocateFreePort(
    DeviceNode dev,
    String proto,
    Ipv4Address globalIp,
  ) {
    const totalPorts = 65535 - 1024 + 1;
    for (var i = 0; i < totalPorts; i++) {
      final candidate = dev.runtime.allocatePatPort();
      final used = dev.runtime.natTranslations.any(
        (e) =>
            e.protocol == proto &&
            e.insideGlobal == globalIp &&
            e.insideGlobalPort == candidate,
      );
      if (!used) return candidate;
    }
    return null;
  }

  static _L4Tuple? _extractL4(Ipv4Packet pkt) {
    final p = pkt.payload;
    if (pkt.protocol == 1 && p is IcmpPacket) {
      final isError = p.type == IcmpPacket.typeTimeExceeded ||
          p.type == IcmpPacket.typeDestUnreachable;
      return (
        proto: 'icmp',
        srcPort: p.identifier,
        dstPort: p.identifier,
        isIcmpError: isError,
      );
    }
    if (pkt.protocol == 6 && p is TcpSegment) {
      return (
        proto: 'tcp',
        srcPort: p.srcPort,
        dstPort: p.dstPort,
        isIcmpError: false,
      );
    }
    if (pkt.protocol == 17 && p is UdpDatagram) {
      return (
        proto: 'udp',
        srcPort: p.srcPort,
        dstPort: p.dstPort,
        isIcmpError: false,
      );
    }
    return null;
  }

  static PduPayload _rewriteSrcPort(PduPayload payload, int newPort) {
    if (payload is IcmpPacket) return payload.copyWith(identifier: newPort);
    if (payload is TcpSegment) return payload.copyWith(srcPort: newPort);
    if (payload is UdpDatagram) return payload.copyWith(srcPort: newPort);
    return payload;
  }

  static PduPayload _rewriteDstPort(PduPayload payload, int newPort) {
    if (payload is IcmpPacket) return payload.copyWith(identifier: newPort);
    if (payload is TcpSegment) return payload.copyWith(dstPort: newPort);
    if (payload is UdpDatagram) return payload.copyWith(dstPort: newPort);
    return payload;
  }

  static int _ttlForProtocol(String proto) => switch (proto) {
        'icmp' => SimConstants.natIcmpTimeoutMs,
        'udp' => SimConstants.natUdpTimeoutMs,
        'tcp' => SimConstants.natTcpTimeoutMs,
        _ => SimConstants.natUdpTimeoutMs,
      };
}
