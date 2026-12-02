import 'dart:async';
import 'dart:math';

import 'package:collection/collection.dart';

import '../jobs/ping_traceroute_jobs.dart';
import '../model/device_config.dart';
import '../model/device_node.dart';
import '../model/enums.dart';
import '../model/topology.dart';
import '../modules/dhcp_module.dart';
import '../modules/dns_module.dart';
import '../modules/protocol_module.dart';
import '../modules/tcp_http_module.dart';
import '../net/network_types.dart';
import '../pdu/ipv4_icmp_packet.dart';
import '../pdu/l4_l7_packets.dart';
import '../pdu/link_frame.dart';
import 'frame_event.dart';
import 'sim_constants.dart';

final class _ScheduledEvent implements Comparable<_ScheduledEvent> {
  final int timestampMs;
  final int seq;
  final String? timerKey;
  final void Function() action;
  bool cancelled = false;

  _ScheduledEvent({
    required this.timestampMs,
    required this.seq,
    required this.action,
    this.timerKey,
  });

  @override
  int compareTo(_ScheduledEvent other) {
    final c = timestampMs.compareTo(other.timestampMs);
    return c != 0 ? c : seq.compareTo(other.seq);
  }
}

/// Deterministic discrete-event network simulation engine.
final class SimulationEngine {
  final Topology topology;
  final Random _rng;

  int _clockMs = 0;
  int _nextSeq = 1;
  int _nextEventId = 1;
  int _nextJobId = 1;
  int _stateRevision = 0;
  SimMode _mode = SimMode.realtime;
  bool constantDelay = true;
  bool _bufferFull = false;
  int _cursorIndex = -1;

  final PriorityQueue<_ScheduledEvent> _queue = PriorityQueue<_ScheduledEvent>();
  final Map<String, _ScheduledEvent> _timers = <String, _ScheduledEvent>{};
  final Map<String, DeviceStack> _stacks = <String, DeviceStack>{};
  final List<FrameEvent> _historyLog = <FrameEvent>[];
  List<FrameEvent>? _stepCollector;
  final List<SimplePduStatus> simplePdus = <SimplePduStatus>[];
  final Set<ProtocolType> visibleFilters = Set<ProtocolType>.of(ProtocolType.values);
  final List<void Function(DeviceNode, Ipv4Packet, UdpDatagram)> _udpComplexListeners =
      <void Function(DeviceNode, Ipv4Packet, UdpDatagram)>[];

  final StreamController<SyslogMessage> _syslogController =
      StreamController<SyslogMessage>.broadcast();
  final StreamController<void> _stateChangedController =
      StreamController<void>.broadcast();

  SimulationEngine(this.topology, {int seed = 42}) : _rng = Random(seed) {
    topology.recomputeLinkStates();
    syncStacks();
  }

  int get clockMs => _clockMs;
  int get stateRevision => _stateRevision;
  SimMode get mode => _mode;
  bool get bufferFull => _bufferFull;
  int get cursorIndex => _cursorIndex;
  List<FrameEvent> get historyLog => List<FrameEvent>.unmodifiable(_historyLog);
  Stream<SyslogMessage> get syslogStream => _syslogController.stream;
  Stream<void> get onStateChanged => _stateChangedController.stream;

  set mode(SimMode next) {
    if (_mode == next) return;
    _mode = next;
    resetSimulation();
  }

  /// Ensures every device in [topology] has an active [DeviceStack] and removes stale ones.
  void syncStacks() {
    final stale = _stacks.keys.where((id) => !topology.devices.containsKey(id)).toList();
    for (final id in stale) {
      _stacks.remove(id)?.stopAll(this);
    }
    for (final dev in topology.devices.values) {
      if (!_stacks.containsKey(dev.id)) {
        final stack = StackFactory.createFor(dev);
        _stacks[dev.id] = stack;
        if (dev.poweredOn) {
          stack.startAll(this);
        }
      }
    }
  }

  /// Stops protocol timers/jobs and fails any in-progress Simple PDUs for a
  /// device that has been removed from [topology].
  void pruneDeletedDevice(String deviceId) {
    _stacks.remove(deviceId)?.stopAll(this);
    for (final pdu in simplePdus) {
      if (pdu.sourceDeviceId == deviceId || pdu.destDeviceId == deviceId) {
        cancelTimer('complex_pdu_${pdu.id}');
        if (pdu.status == PduDeliveryStatus.inProgress) {
          pdu.status = PduDeliveryStatus.failed;
        }
      }
    }
    syncStacks();
    _stateRevision++;
    notifyChanged();
  }

  static bool _isEndHost(DeviceNode device) =>
      device.role == DeviceRole.pc || device.role == DeviceRole.server;

  /// Returns `true` when [portName] on [sender] connects to a control-plane
  /// peer (i.e. linked and not a PC or Server end-host).
  bool hasControlPlanePeer(DeviceNode sender, String portName) {
    final peer = topology.findPeer(PortRef(sender.id, portName));
    return peer != null && !_isEndHost(peer.device);
  }

  DeviceStack stackFor(String deviceId) {
    syncStacks();
    final stack = _stacks[deviceId];
    if (stack == null) {
      throw StateError('No stack for device "$deviceId"');
    }
    return stack;
  }

  void emitSyslog(String deviceId, String text) {
    if (!_syslogController.isClosed) {
      _syslogController.add(SyslogMessage(deviceId: deviceId, timestampMs: _clockMs, text: text));
    }
  }

  void notifyChanged() {
    if (!_stateChangedController.isClosed) {
      _stateChangedController.add(null);
    }
  }

  void schedule(int delayMs, void Function() action) {
    final d = delayMs < 0 ? 0 : delayMs;
    _queue.add(_ScheduledEvent(timestampMs: _clockMs + d, seq: _nextSeq++, action: action));
  }

  void scheduleTimer(
    String key,
    int intervalMs,
    bool repeating,
    void Function() callback,
  ) {
    cancelTimer(key);
    void fire() {
      if (_timers[key]?.cancelled ?? true) return;
      if (repeating) {
        final next = _ScheduledEvent(
          timestampMs: _clockMs + intervalMs,
          seq: _nextSeq++,
          timerKey: key,
          action: fire,
        );
        _timers[key] = next;
        _queue.add(next);
      } else {
        _timers.remove(key);
      }
      callback();
    }

    final ev = _ScheduledEvent(
      timestampMs: _clockMs + intervalMs,
      seq: _nextSeq++,
      timerKey: key,
      action: fire,
    );
    _timers[key] = ev;
    _queue.add(ev);
  }

  void cancelTimer(String key) {
    final existing = _timers.remove(key);
    if (existing != null) existing.cancelled = true;
  }

  int _hopDelayMs() => constantDelay ? SimConstants.icmpBaseDelayMs : (1 + _rng.nextInt(4));

  /// Transmits [frame] out [sender]'s [portName] to the connected peer after hop delay.
  void transmit(
    DeviceNode sender,
    String portName,
    LinkFrame frame, {
    bool recordOriginEvent = true,
    List<OsiLayerStep>? outLayers,
    String? pduTagId,
  }) {
    if (!sender.poweredOn) return;
    final st = sender.runtime.portState(portName);
    if (!st.lineProtocolUp) return;
    final peer = topology.findPeer(PortRef(sender.id, portName));
    if (peer == null || !peer.device.poweredOn) return;
    final peerSt = peer.device.runtime.portState(peer.port.name);
    if (!peerSt.lineProtocolUp) return;

    st.txPackets++;
    _stateRevision++;
    if (recordOriginEvent) {
      recordFrameEvent(
        protocol: frame.protocolType,
        lastDeviceId: null,
        atDeviceId: sender.id,
        ingressPortName: null,
        egressPortNames: [portName],
        inboundFrame: null,
        outboundFrame: frame,
        outLayers: outLayers ??
            [
              OsiLayerStep(
                layerNumber: 1,
                summary: 'Port $portName',
                details: ['$portName sends out the frame.'],
                action: OsiAction.transmit,
              ),
            ],
        pduTagId: pduTagId,
      );
    }

    schedule(_hopDelayMs(), () {
      if (!topology.devices.containsKey(sender.id) ||
          !topology.devices.containsKey(peer.device.id) ||
          !topology.links.containsKey(peer.link.id)) {
        return;
      }
      if (!peer.device.poweredOn) return;
      if (!peer.device.runtime.portState(peer.port.name).lineProtocolUp) return;
      final isSwitchControl = frame.protocolType == ProtocolType.stp ||
          frame.protocolType == ProtocolType.dtp ||
          frame.protocolType == ProtocolType.cdp;
      if (_isEndHost(peer.device) && isSwitchControl) return;
      peer.device.runtime.portState(peer.port.name).rxPackets++;
      stackFor(peer.device.id).receive(peer.port.name, frame, this);
    });
  }

  FrameEvent recordFrameEvent({
    required ProtocolType protocol,
    required String? lastDeviceId,
    required String atDeviceId,
    required String? ingressPortName,
    List<String> egressPortNames = const <String>[],
    LinkFrame? inboundFrame,
    LinkFrame? outboundFrame,
    List<OsiLayerStep> inLayers = const <OsiLayerStep>[],
    List<OsiLayerStep> outLayers = const <OsiLayerStep>[],
    bool dropped = false,
    String? dropReason,
    String? pduTagId,
  }) {
    final evt = FrameEvent(
      id: 'ev_${_nextEventId++}',
      timestampMs: _clockMs,
      protocol: protocol,
      lastDeviceId: lastDeviceId,
      atDeviceId: atDeviceId,
      ingressPortName: ingressPortName,
      egressPortNames: egressPortNames,
      inboundFrame: inboundFrame,
      outboundFrame: outboundFrame,
      inLayers: inLayers,
      outLayers: outLayers,
      dropped: dropped,
      dropReason: dropReason,
      pduTagId: pduTagId,
    );
    if (_historyLog.length >= SimConstants.maxHistoryEvents) {
      _historyLog.removeAt(0);
      _bufferFull = true;
      if (_cursorIndex > 0) _cursorIndex--;
    }
    _historyLog.add(evt);
    _stepCollector?.add(evt);
    _cursorIndex = _historyLog.length - 1;
    _stateRevision++;
    return evt;
  }

  /// Convenience helper for testing ring-buffer capacity and UI event drawers.
  FrameEvent recordTestEvent(
    ProtocolType protocol,
    String lastDeviceId,
    String atDeviceId,
  ) =>
      recordFrameEvent(
        protocol: protocol,
        lastDeviceId: lastDeviceId,
        atDeviceId: atDeviceId,
        ingressPortName: null,
      );

  /// Advances virtual clock by [deltaMs], draining all scheduled events up to `clockMs + deltaMs`.
  void tick(int deltaMs) {
    if (deltaMs < 0) return;
    syncStacks();
    final targetMs = _clockMs + deltaMs;
    var processed = 0;
    while (_queue.isNotEmpty) {
      final next = _queue.first;
      if (next.cancelled) {
        _queue.removeFirst();
        continue;
      }
      if (next.timestampMs > targetMs) break;
      _queue.removeFirst();
      _clockMs = next.timestampMs;
      processed++;
      if (processed > SimConstants.maxEventsPerStep) {
        _drainNonTimerEvents();
        throw SimulationOverloadException(processed);
      }
      _stateRevision++;
      next.action();
    }
    _clockMs = targetMs;
    notifyChanged();
  }

  void fastForward([int deltaMs = 30000]) => tick(deltaMs);

  /// Advances virtual time until [condition] is true or [maxMs] elapses.
  bool runUntil(bool Function() condition, {int maxMs = 60000}) {
    syncStacks();
    final deadline = _clockMs + maxMs;
    var processed = 0;
    while (!condition()) {
      while (_queue.isNotEmpty && _queue.first.cancelled) {
        _queue.removeFirst();
      }
      if (_queue.isEmpty) return condition();
      final next = _queue.first;
      if (next.timestampMs > deadline) {
        _clockMs = deadline;
        return condition();
      }
      _queue.removeFirst();
      _clockMs = next.timestampMs;
      processed++;
      if (processed > SimConstants.maxEventsPerStep * 4) {
        _drainNonTimerEvents();
        throw SimulationOverloadException(processed);
      }
      _stateRevision++;
      next.action();
    }
    return true;
  }

  /// Executes simulation forward until the next visible event timestamp batch occurs.
  List<FrameEvent> stepForward() {
    syncStacks();
    // If stepped backward earlier, replay forward through already-captured history first.
    if (_cursorIndex < _historyLog.length - 1) {
      _cursorIndex++;
      final ts = _historyLog[_cursorIndex].timestampMs;
      final batch = <FrameEvent>[];
      while (_cursorIndex < _historyLog.length && _historyLog[_cursorIndex].timestampMs == ts) {
        final e = _historyLog[_cursorIndex];
        if (visibleFilters.contains(e.protocol)) batch.add(e);
        _cursorIndex++;
      }
      _cursorIndex--;
      _stateRevision++;
      notifyChanged();
      return batch;
    }

    final startClock = _clockMs;
    var processed = 0;
    while (_queue.isNotEmpty) {
      while (_queue.isNotEmpty && _queue.first.cancelled) {
        _queue.removeFirst();
      }
      if (_queue.isEmpty) break;
      final batchTs = _queue.first.timestampMs;
      if (batchTs - startClock > SimConstants.cdpHelloMs) break;
      final collected = <FrameEvent>[];
      _stepCollector = collected;
      try {
        while (_queue.isNotEmpty && _queue.first.timestampMs == batchTs) {
          final ev = _queue.removeFirst();
          if (ev.cancelled) continue;
          _clockMs = ev.timestampMs;
          processed++;
          if (processed > SimConstants.maxEventsPerStep) {
            _drainNonTimerEvents();
            throw SimulationOverloadException(processed);
          }
          _stateRevision++;
          ev.action();
        }
      } finally {
        _stepCollector = null;
      }
      final visible = collected.where((e) => visibleFilters.contains(e.protocol)).toList();
      if (visible.isNotEmpty) {
        notifyChanged();
        return visible;
      }
    }
    notifyChanged();
    return const <FrameEvent>[];
  }

  int stepBackward() {
    if (_cursorIndex < 0 || _historyLog.isEmpty) {
      _cursorIndex = -1;
      _stateRevision++;
      notifyChanged();
      return _cursorIndex;
    }
    final curTs = _historyLog[_cursorIndex].timestampMs;
    while (_cursorIndex >= 0 && _historyLog[_cursorIndex].timestampMs == curTs) {
      _cursorIndex--;
    }
    _stateRevision++;
    notifyChanged();
    return _cursorIndex;
  }

  void resetSimulation() {
    _historyLog.clear();
    _bufferFull = false;
    _cursorIndex = -1;
    _stateRevision++;
    notifyChanged();
  }

  /// Starts an async virtual-time Ping job from [srcDeviceId] to [targetIp].
  PingJob startPing(
    String srcDeviceId,
    Ipv4Address targetIp, {
    int count = 4,
    bool? iosStyle,
  }) {
    syncStacks();
    final src = topology.devices[srcDeviceId];
    if (src == null) throw ArgumentError('Unknown device "$srcDeviceId"');
    final isIos = iosStyle ??
        (src.role == DeviceRole.router ||
            src.role == DeviceRole.l2Switch ||
            src.role == DeviceRole.l3Switch);
    return PingJob(
      engine: this,
      source: src,
      targetIp: targetIp,
      count: count,
      iosStyle: isIos,
      identifier: _nextJobId++,
    );
  }

  /// Starts an async virtual-time Traceroute job from [srcDeviceId] to [targetIp].
  TracerouteJob startTraceroute(
    String srcDeviceId,
    Ipv4Address targetIp, {
    int maxHops = 30,
  }) {
    syncStacks();
    final src = topology.devices[srcDeviceId];
    if (src == null) throw ArgumentError('Unknown device "$srcDeviceId"');
    return TracerouteJob(
      engine: this,
      source: src,
      targetIp: targetIp,
      maxHops: maxHops,
      identifier: _nextJobId++,
    );
  }

  /// Starts an async DHCP DORA renew on [devId]'s [ifaceName] with APIPA fallback.
  DhcpRenewJob startDhcpRenew(String devId, String ifaceName) {
    syncStacks();
    final dev = topology.devices[devId];
    if (dev == null) throw ArgumentError('Unknown device "$devId"');
    return stackFor(devId).dhcp!.startRenew(dev, ifaceName, this);
  }

  /// Resolves [hostname] via DNS (UDP/53) using [srcDeviceId]'s configured DNS server.
  DnsLookupJob startDnsLookup(String srcDeviceId, String hostname) {
    syncStacks();
    final dev = topology.devices[srcDeviceId];
    if (dev == null) throw ArgumentError('Unknown device "$srcDeviceId"');
    return stackFor(srcDeviceId).dns!.startLookup(dev, hostname, this);
  }

  /// Performs an HTTP GET (with DNS + simplified TCP 3-way handshake).
  HttpGetJob startHttpGet(
    String srcDeviceId,
    String url, {
    int? srcPortOverride,
    int? dstPortOverride,
    String? pduTagId,
  }) {
    syncStacks();
    final dev = topology.devices[srcDeviceId];
    if (dev == null) throw ArgumentError('Unknown device "$srcDeviceId"');
    return stackFor(srcDeviceId).tcpHttp!.startHttpGet(
          dev,
          url,
          this,
          srcPortOverride: srcPortOverride,
          dstPortOverride: dstPortOverride,
          pduTagId: pduTagId,
        );
  }

  /// Verifies L3 + TCP/23 reachability to [targetIp] for simulated Telnet.
  TelnetConnectJob startTelnetProbe(String srcDeviceId, Ipv4Address targetIp) {
    syncStacks();
    final dev = topology.devices[srcDeviceId];
    if (dev == null) throw ArgumentError('Unknown device "$srcDeviceId"');
    return stackFor(srcDeviceId).tcpHttp!.startTelnetProbe(dev, targetIp, this);
  }

  /// Verifies L3 + TCP/22 reachability to [targetIp] for simulated SSH.
  SshConnectJob startSshProbe(
    String srcDeviceId,
    Ipv4Address targetIp, {
    String? username,
  }) {
    syncStacks();
    final dev = topology.devices[srcDeviceId];
    if (dev == null) throw ArgumentError('Unknown device "$srcDeviceId"');
    return stackFor(srcDeviceId).tcpHttp!.startSshProbe(
      dev,
      targetIp,
      this,
      username: username,
    );
  }

  /// Notifies active UDP Complex PDU listeners when [udp] is delivered at [receiver].
  void notifyUdpDelivered(DeviceNode receiver, Ipv4Packet ipv4, UdpDatagram udp) {
    for (final cb in List<void Function(DeviceNode, Ipv4Packet, UdpDatagram)>.of(
      _udpComplexListeners,
    )) {
      cb(receiver, ipv4, udp);
    }
  }

  /// Pings either a literal IPv4 or a DNS hostname (resolving via DNS first).
  HostPingJob startPingTarget(
    String srcDeviceId,
    String ipOrHostname, {
    int count = 4,
    bool? iosStyle,
  }) {
    syncStacks();
    return HostPingJob(
      engine: this,
      sourceDeviceId: srcDeviceId,
      targetHost: ipOrHostname,
      count: count,
      iosStyle: iosStyle,
    );
  }

  /// Launches a one-shot Simple PDU (ICMP Echo) between two configured devices.
  SimplePduStatus sendSimplePdu(String srcId, String dstId, {String colorHex = '#4CAF50'}) {
    syncStacks();
    final src = topology.devices[srcId];
    final dst = topology.devices[dstId];
    if (src == null || dst == null) throw ArgumentError('Unknown device in Simple PDU');
    if (_firstActiveIp(src) == null) {
      throw StateError('${src.displayName} has no functional IP address.');
    }
    final dstIp = _firstActiveIp(dst);
    if (dstIp == null) {
      throw StateError('${dst.displayName} has no functional IP address.');
    }
    final status = SimplePduStatus(
      id: 'pdu_${_nextJobId++}',
      sourceDeviceId: srcId,
      destDeviceId: dstId,
      type: ProtocolType.icmp,
      status: PduDeliveryStatus.inProgress,
      colorHex: colorHex,
      createdAtMs: _clockMs,
      destIp: dstIp,
    );
    simplePdus.add(status);
    _dispatchPduStatus(status);
    _stateRevision++;
    notifyChanged();
    return status;
  }

  /// Creates and dispatches a Complex PDU (ICMP, TCP, UDP, DNS, or HTTP),
  /// optionally repeating on [periodicIntervalMs].
  SimplePduStatus sendComplexPdu({
    required String srcId,
    String? dstId,
    Ipv4Address? dstIp,
    required ProtocolType protocol,
    int srcPort = 50000,
    int? dstPort,
    String? queryName,
    String? httpPath,
    int periodicIntervalMs = 0,
    String colorHex = '#2196F3',
  }) {
    syncStacks();
    final src = topology.devices[srcId];
    if (src == null) throw ArgumentError('Unknown source device "$srcId"');
    if (_firstActiveIp(src) == null) {
      throw StateError('${src.displayName} has no functional IP address.');
    }
    Ipv4Address? resolvedIp = dstIp;
    var resolvedDstId = dstId;
    if (resolvedDstId != null) {
      final dst = topology.devices[resolvedDstId];
      if (dst == null) throw ArgumentError('Unknown destination device "$resolvedDstId"');
      resolvedIp ??= _firstActiveIp(dst);
      if (resolvedIp == null) {
        throw StateError('${dst.displayName} has no functional IP address.');
      }
    } else if (resolvedIp != null) {
      resolvedDstId = _deviceIdForIp(resolvedIp) ?? resolvedIp.toString();
    } else {
      throw ArgumentError('Destination device or IP is required');
    }

    final effectiveDstPort = switch (protocol) {
      ProtocolType.tcp => dstPort ?? 80,
      ProtocolType.udp => dstPort ?? 5000,
      ProtocolType.dns => dstPort ?? 53,
      ProtocolType.http => dstPort ?? 80,
      _ => dstPort,
    };
    final label = switch (protocol) {
      ProtocolType.dns => queryName ?? 'web.lab.local',
      ProtocolType.http => _normalizeHttpPath(httpPath),
      _ => null,
    };

    final status = SimplePduStatus(
      id: 'pdu_${_nextJobId++}',
      sourceDeviceId: srcId,
      destDeviceId: resolvedDstId,
      type: protocol,
      status: PduDeliveryStatus.inProgress,
      colorHex: colorHex,
      createdAtMs: _clockMs,
      destIp: resolvedIp,
      srcPort: srcPort,
      dstPort: effectiveDstPort,
      periodicIntervalMs: periodicIntervalMs,
      customLabel: label,
    );
    simplePdus.add(status);
    _dispatchPduStatus(status);
    if (periodicIntervalMs > 0) {
      _armPeriodicPduTimer(status);
    }
    _stateRevision++;
    notifyChanged();
    return status;
  }

  /// Re-fires an existing PDU entry in [simplePdus] at [index].
  void replaySimplePdu(int index) {
    if (index < 0 || index >= simplePdus.length) return;
    syncStacks();
    final status = simplePdus[index];
    status.status = PduDeliveryStatus.inProgress;
    _dispatchPduStatus(status);
    if (status.periodicIntervalMs > 0) {
      _armPeriodicPduTimer(status);
    }
    _stateRevision++;
    notifyChanged();
  }

  void _armPeriodicPduTimer(SimplePduStatus status) {
    scheduleTimer(
      'complex_pdu_${status.id}',
      status.periodicIntervalMs,
      true,
      () {
        if (!simplePdus.contains(status) ||
            !topology.devices.containsKey(status.sourceDeviceId)) {
          cancelTimer('complex_pdu_${status.id}');
          return;
        }
        status.status = PduDeliveryStatus.inProgress;
        _dispatchPduStatus(status);
        _stateRevision++;
        notifyChanged();
      },
    );
  }

  static String _normalizeHttpPath(String? rawPath) {
    final trimmed = rawPath?.trim() ?? '';
    if (trimmed.isEmpty) return '/index.html';
    return trimmed.startsWith('/') ? trimmed : '/$trimmed';
  }

  /// Deletes the PDU entry at [index] and cancels any periodic timer.
  void deleteSimplePdu(int index) {
    if (index < 0 || index >= simplePdus.length) return;
    final removed = simplePdus.removeAt(index);
    cancelTimer('complex_pdu_${removed.id}');
    _stateRevision++;
    notifyChanged();
  }

  void _dispatchPduStatus(SimplePduStatus status) {
    final src = topology.devices[status.sourceDeviceId];
    if (src == null || _firstActiveIp(src) == null) {
      status.status = PduDeliveryStatus.failed;
      return;
    }
    final dstDev = topology.devices[status.destDeviceId];
    final targetIp = status.destIp ?? (dstDev != null ? _firstActiveIp(dstDev) : null);
    if (targetIp == null) {
      status.status = PduDeliveryStatus.failed;
      return;
    }

    switch (status.type) {
      case ProtocolType.icmp:
        final pduId = _nextJobId++;
        void onIcmp(DeviceNode receiver, Ipv4Packet ipv4, IcmpPacket icmp, int nowMs) {
          if (icmp.identifier != pduId) return;
          status.status = icmp.type == IcmpPacket.typeEchoReply
              ? PduDeliveryStatus.successful
              : PduDeliveryStatus.failed;
          if (topology.devices.containsKey(status.sourceDeviceId)) {
            stackFor(status.sourceDeviceId).icmp?.removeListener(onIcmp);
          }
          _stateRevision++;
          notifyChanged();
        }

        stackFor(status.sourceDeviceId).icmp!.addListener(onIcmp);
        final sent = stackFor(status.sourceDeviceId).ipv4!.sendPacket(
              src,
              dstIp: targetIp,
              protocol: 1,
              payload: IcmpPacket(
                type: IcmpPacket.typeEchoRequest,
                identifier: pduId,
                sequence: 1,
              ),
              pduTagId: status.id,
              engine: this,
            );
        if (!sent) {
          status.status = PduDeliveryStatus.failed;
          stackFor(status.sourceDeviceId).icmp?.removeListener(onIcmp);
        } else {
          schedule(SimConstants.pcEchoTimeoutMs, () {
            if (status.status == PduDeliveryStatus.inProgress) {
              status.status = PduDeliveryStatus.failed;
              if (topology.devices.containsKey(status.sourceDeviceId)) {
                stackFor(status.sourceDeviceId).icmp?.removeListener(onIcmp);
              }
              _stateRevision++;
              notifyChanged();
            }
          });
        }
      case ProtocolType.tcp:
        final sent = stackFor(status.sourceDeviceId).tcpHttp!.sendTcpProbe(
              src,
              dstIp: targetIp,
              srcPort: status.srcPort ?? 50000,
              dstPort: status.dstPort ?? 80,
              pduTagId: status.id,
              engine: this,
              onResult: (ok) {
                status.status = ok
                    ? PduDeliveryStatus.successful
                    : PduDeliveryStatus.failed;
                _stateRevision++;
                notifyChanged();
              },
            );
        if (!sent) {
          status.status = PduDeliveryStatus.failed;
        }
      case ProtocolType.udp:
        final dstPort = status.dstPort ?? 5000;
        final srcPort = status.srcPort ?? 50000;
        var resolved = false;
        late final void Function(DeviceNode, Ipv4Packet, UdpDatagram) onUdp;
        onUdp = (receiver, ipv4, udp) {
          if (resolved || udp.dstPort != dstPort) return;
          final matchesTarget = receiver.id == status.destDeviceId ||
              receiver.config.interfaces.values.any((c) => c.ip == targetIp);
          if (!matchesTarget) return;
          resolved = true;
          _udpComplexListeners.remove(onUdp);
          status.status = PduDeliveryStatus.successful;
          _stateRevision++;
          notifyChanged();
        };
        _udpComplexListeners.add(onUdp);
        final sent = stackFor(status.sourceDeviceId).udp!.sendDatagram(
              src,
              dstIp: targetIp,
              srcPort: srcPort,
              dstPort: dstPort,
              payload: ComplexDataPacket(
                protocolType: ProtocolType.udp,
                label: 'UDP :$dstPort',
              ),
              pduTagId: status.id,
              engine: this,
            );
        if (!sent) {
          resolved = true;
          _udpComplexListeners.remove(onUdp);
          status.status = PduDeliveryStatus.failed;
        } else {
          schedule(SimConstants.pcEchoTimeoutMs, () {
            if (!resolved && status.status == PduDeliveryStatus.inProgress) {
              resolved = true;
              _udpComplexListeners.remove(onUdp);
              status.status = PduDeliveryStatus.failed;
              _stateRevision++;
              notifyChanged();
            }
          });
        }
      case ProtocolType.dns:
        final job = stackFor(status.sourceDeviceId).dns!.startLookup(
              src,
              status.customLabel ?? 'web.lab.local',
              this,
              serverIpOverride: targetIp,
              srcPortOverride: status.srcPort,
              pduTagId: status.id,
            );
        job.lineStream.listen(
          (_) {},
          onDone: () {
            status.status = !job.timedOut
                ? PduDeliveryStatus.successful
                : PduDeliveryStatus.failed;
            _stateRevision++;
            notifyChanged();
          },
        );
      case ProtocolType.http:
        final normPath = _normalizeHttpPath(status.customLabel);
        final job = startHttpGet(
          status.sourceDeviceId,
          'http://$targetIp$normPath',
          srcPortOverride: status.srcPort,
          dstPortOverride: status.dstPort,
          pduTagId: status.id,
        );
        job.lineStream.listen(
          (_) {},
          onDone: () {
            status.status = job.response?.statusCode == 200
                ? PduDeliveryStatus.successful
                : PduDeliveryStatus.failed;
            _stateRevision++;
            notifyChanged();
          },
        );
      default:
        status.status = PduDeliveryStatus.failed;
    }
  }

  String? _deviceIdForIp(Ipv4Address ip) {
    for (final dev in topology.devices.values) {
      for (final cfg in dev.config.interfaces.values) {
        if (cfg.ip == ip && cfg.adminUp) return dev.id;
      }
    }
    return null;
  }

  Ipv4Address? _firstActiveIp(DeviceNode dev) {
    for (final cfg in dev.config.interfaces.values) {
      if (cfg.ip != null && cfg.adminUp && dev.runtime.portState(cfg.name).lineProtocolUp) {
        return cfg.ip;
      }
    }
    return null;
  }

  /// Stops and recreates the protocol stack for a single device (e.g. after IOS `reload`).
  void restartStack(String deviceId) {
    final prev = _stacks.remove(deviceId);
    prev?.stopAll(this);
    topology.recomputeLinkStates();
    syncStacks();
    _stateRevision++;
    notifyChanged();
  }

  void powerCycleAll() {
    for (final stack in _stacks.values) {
      stack.stopAll(this);
    }
    _stacks.clear();
    _udpComplexListeners.clear();
    for (final key in _timers.keys.toList()) {
      cancelTimer(key);
    }
    _queue.clear();
    _historyLog.clear();
    _bufferFull = false;
    _cursorIndex = -1;
    _clockMs = 0;
    for (final dev in topology.devices.values) {
      dev.reload();
    }
    topology.recomputeLinkStates();
    syncStacks();
    _stateRevision++;
    notifyChanged();
  }

  void _drainNonTimerEvents() {
    final kept = <_ScheduledEvent>[];
    while (_queue.isNotEmpty) {
      final ev = _queue.removeFirst();
      if (!ev.cancelled && ev.timerKey != null) {
        kept.add(ev);
      }
    }
    for (final ev in kept) {
      _queue.add(ev);
    }
  }

  void dispose() {
    for (final stack in _stacks.values) {
      stack.stopAll(this);
    }
    _syslogController.close();
    _stateChangedController.close();
  }
}
