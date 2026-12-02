import 'dart:async';

import '../engine/sim_constants.dart';
import '../engine/simulation_engine.dart';
import '../model/device_node.dart';
import '../net/network_types.dart';
import '../pdu/ipv4_icmp_packet.dart';

/// Base contract for async virtual-time jobs (Ping, Traceroute, DHCP renew, DNS lookup).
abstract interface class SimJob {
  bool get isDone;
  Stream<String> get lineStream;
  void cancel();
}

final class PingResult {
  final Ipv4Address? resolvedIp;
  final int sent;
  final int received;
  final int lost;
  final int ttlExceededCount;
  final int unreachableCount;
  final List<int?> rttsMs;
  final String pattern; // e.g., '.!!!!'

  const PingResult({
    this.resolvedIp,
    required this.sent,
    required this.received,
    required this.lost,
    required this.ttlExceededCount,
    required this.unreachableCount,
    required this.rttsMs,
    required this.pattern,
  });
}

/// Async virtual-time Ping job streaming IOS (`.!U`) or PC (`Reply from ...`) events.
final class PingJob implements SimJob {
  final SimulationEngine engine;
  final DeviceNode source;
  final Ipv4Address targetIp;
  final int count;
  final bool iosStyle;
  final int _identifier;

  int _sent = 0;
  int _received = 0;
  int _ttlExceeded = 0;
  int _unreachable = 0;
  int _seq = 0;
  int _currentSentAtMs = 0;
  bool _awaitingReply = false;
  bool _done = false;
  final List<int?> _rtts = <int?>[];
  final StringBuffer _patternBuf = StringBuffer();
  final StreamController<String> _lines = StreamController<String>.broadcast(sync: true);
  late final void Function(DeviceNode, Ipv4Packet, IcmpPacket, int) _icmpListener;

  PingJob({
    required this.engine,
    required this.source,
    required this.targetIp,
    required this.count,
    required this.iosStyle,
    required int identifier,
  }) : _identifier = identifier {
    _icmpListener = _onIcmp;
    engine.stackFor(source.id).icmp!.addListener(_icmpListener);
    engine.schedule(0, _sendNext);
  }

  @override
  bool get isDone => _done;

  @override
  Stream<String> get lineStream => _lines.stream;

  PingResult get result => PingResult(
        resolvedIp: targetIp,
        sent: _sent,
        received: _received,
        lost: _sent - _received,
        ttlExceededCount: _ttlExceeded,
        unreachableCount: _unreachable,
        rttsMs: List<int?>.unmodifiable(_rtts),
        pattern: _patternBuf.toString(),
      );

  int get _timeoutMs => iosStyle ? SimConstants.iosEchoTimeoutMs : SimConstants.pcEchoTimeoutMs;

  void _sendNext() {
    if (_done) return;
    if (!engine.topology.devices.containsKey(source.id)) {
      _finish();
      return;
    }
    if (_seq >= count) {
      _finish();
      return;
    }
    _seq++;
    _sent++;
    final seqNum = _seq;
    _currentSentAtMs = engine.clockMs;
    _awaitingReply = true;

    final sent = engine.stackFor(source.id).ipv4!.sendPacket(
          source,
          dstIp: targetIp,
          protocol: 1,
          payload: IcmpPacket(
            type: IcmpPacket.typeEchoRequest,
            identifier: _identifier,
            sequence: seqNum,
          ),
          engine: engine,
        );

    if (!sent) {
      _awaitingReply = false;
      _unreachable++;
      _rtts.add(null);
      _patternBuf.write('U');
      _emit(iosStyle ? 'U' : 'Destination host unreachable.');
      engine.schedule(50, _sendNext);
      return;
    }

    engine.schedule(_timeoutMs, () {
      if (_done || !_awaitingReply || _seq != seqNum) return;
      _awaitingReply = false;
      _rtts.add(null);
      _patternBuf.write('.');
      _emit(iosStyle ? '.' : 'Request timed out.');
      engine.schedule(10, _sendNext);
    });
  }

  void _onIcmp(DeviceNode receiver, Ipv4Packet ipv4, IcmpPacket icmp, int nowMs) {
    if (_done || !_awaitingReply || icmp.identifier != _identifier || icmp.sequence != _seq) {
      return;
    }
    _awaitingReply = false;
    final rtt = (nowMs - _currentSentAtMs).clamp(0, 999999);
    if (icmp.type == IcmpPacket.typeEchoReply) {
      _received++;
      _rtts.add(rtt);
      _patternBuf.write('!');
      _emit(iosStyle ? '!' : 'Reply from ${ipv4.srcIp}: bytes=32 time=${rtt < 1 ? '<1' : '$rtt'}ms TTL=${ipv4.ttl}');
    } else if (icmp.type == IcmpPacket.typeTimeExceeded) {
      _ttlExceeded++;
      _rtts.add(null);
      _patternBuf.write('.');
      _emit(iosStyle ? '.' : 'Reply from ${ipv4.srcIp}: TTL expired in transit.');
    } else if (icmp.type == IcmpPacket.typeDestUnreachable) {
      _unreachable++;
      _rtts.add(null);
      _patternBuf.write('U');
      _emit(iosStyle ? 'U' : 'Reply from ${ipv4.srcIp}: Destination host unreachable.');
    }
    engine.schedule(20, _sendNext);
  }

  void _emit(String line) {
    if (!_lines.isClosed) _lines.add(line);
  }

  void _finish() {
    if (_done) return;
    _done = true;
    if (engine.topology.devices.containsKey(source.id)) {
      engine.stackFor(source.id).icmp?.removeListener(_icmpListener);
    }
    _lines.close();
  }

  @override
  void cancel() => _finish();
}

final class TraceRouteHop {
  final int ttl;
  final Ipv4Address? responderIp;
  final int? rttMs;
  final bool timedOut;

  const TraceRouteHop({
    required this.ttl,
    this.responderIp,
    this.rttMs,
    this.timedOut = false,
  });
}

final class TraceRouteResult {
  final List<TraceRouteHop> hops;
  final bool reachedDestination;

  const TraceRouteResult({required this.hops, required this.reachedDestination});
}

/// Async virtual-time Traceroute job incrementing IPv4 TTL from 1..maxHops.
final class TracerouteJob implements SimJob {
  final SimulationEngine engine;
  final DeviceNode source;
  final Ipv4Address targetIp;
  final int maxHops;
  final int _identifier;

  int _currentTtl = 0;
  int _sentAtMs = 0;
  bool _awaiting = false;
  bool _reached = false;
  bool _done = false;
  final List<TraceRouteHop> _hops = <TraceRouteHop>[];
  final StreamController<String> _lines = StreamController<String>.broadcast(sync: true);
  late final void Function(DeviceNode, Ipv4Packet, IcmpPacket, int) _icmpListener;

  TracerouteJob({
    required this.engine,
    required this.source,
    required this.targetIp,
    this.maxHops = 30,
    required int identifier,
  }) : _identifier = identifier {
    _icmpListener = _onIcmp;
    engine.stackFor(source.id).icmp!.addListener(_icmpListener);
    engine.schedule(0, _probeNext);
  }

  @override
  bool get isDone => _done;

  @override
  Stream<String> get lineStream => _lines.stream;

  TraceRouteResult get result => TraceRouteResult(
        hops: List<TraceRouteHop>.unmodifiable(_hops),
        reachedDestination: _reached,
      );

  void _probeNext() {
    if (_done) return;
    if (!engine.topology.devices.containsKey(source.id)) {
      _finish();
      return;
    }
    if (_reached || _currentTtl >= maxHops) {
      _finish();
      return;
    }
    _currentTtl++;
    final ttl = _currentTtl;
    _sentAtMs = engine.clockMs;
    _awaiting = true;

    final sent = engine.stackFor(source.id).ipv4!.sendPacket(
          source,
          dstIp: targetIp,
          protocol: 1,
          ttl: ttl,
          payload: IcmpPacket(
            type: IcmpPacket.typeEchoRequest,
            identifier: _identifier,
            sequence: ttl,
          ),
          engine: engine,
        );

    if (!sent) {
      _awaiting = false;
      _hops.add(TraceRouteHop(ttl: ttl, timedOut: true));
      _emit('  $ttl   *        *        *     Request timed out.');
      _finish();
      return;
    }

    engine.schedule(2000, () {
      if (_done || !_awaiting || _currentTtl != ttl) return;
      _awaiting = false;
      _hops.add(TraceRouteHop(ttl: ttl, timedOut: true));
      _emit('  $ttl   *        *        *     Request timed out.');
      engine.schedule(10, _probeNext);
    });
  }

  void _onIcmp(DeviceNode receiver, Ipv4Packet ipv4, IcmpPacket icmp, int nowMs) {
    if (_done || !_awaiting || icmp.identifier != _identifier || icmp.sequence != _currentTtl) {
      return;
    }
    _awaiting = false;
    final rtt = (nowMs - _sentAtMs).clamp(0, 999999);
    _hops.add(TraceRouteHop(ttl: _currentTtl, responderIp: ipv4.srcIp, rttMs: rtt));
    _emit('  $_currentTtl   ${rtt < 1 ? '<1' : '$rtt'} ms   ${ipv4.srcIp}');
    if (icmp.type == IcmpPacket.typeEchoReply || ipv4.srcIp == targetIp) {
      _reached = true;
      _finish();
      return;
    }
    if (icmp.type == IcmpPacket.typeDestUnreachable) {
      _finish();
      return;
    }
    engine.schedule(10, _probeNext);
  }

  void _emit(String line) {
    if (!_lines.isClosed) _lines.add(line);
  }

  void _finish() {
    if (_done) return;
    _done = true;
    if (engine.topology.devices.containsKey(source.id)) {
      engine.stackFor(source.id).icmp?.removeListener(_icmpListener);
    }
    _lines.close();
  }

  @override
  void cancel() => _finish();
}
