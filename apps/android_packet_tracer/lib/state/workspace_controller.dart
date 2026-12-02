import 'dart:async';

import 'package:cli_framework/cli_framework.dart';
import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';

import '../simulation/packet_animation_layer.dart';

/// Active canvas interaction tool.
enum WorkspaceTool { select, wire, delete, note, simplePdu }

/// Captures a deleted device and its incident links so Undo restores everything.
class UndoAction {
  const UndoAction({
    required this.device,
    required this.incidentLinks,
  });

  final DeviceNode device;
  final List<Link> incidentLinks;
}

/// Central workspace state owner kept alive across device rotations by the
/// root screen `StatefulWidget`.
class WorkspaceController extends ChangeNotifier {
  WorkspaceController({
    VendorRegistry? registry,
    Topology? topology,
    int seed = 42,
    bool startTicker = true,
  }) : registry = registry ?? (VendorRegistry()..register(CiscoVendorPlugin())),
       topology = topology ?? Topology() {
    engine = SimulationEngine(this.topology, seed: seed);
    if (startTicker) {
      _realtimeTimer = Timer.periodic(
        const Duration(milliseconds: 50),
        (_) => _onRealtimeTick(),
      );
    }
  }

  final VendorRegistry registry;
  Topology topology;
  late SimulationEngine engine;

  WorkspaceTool activeTool = WorkspaceTool.select;
  CableType activeCableType = CableType.autoChoose;
  String? selectedDeviceId;
  PortRef? pendingWireStart;
  String? pendingPduSourceId;
  bool showPortLabels = true;
  bool isDirty = false;
  String? overloadWarning;
  bool _realtimePaused = false;
  bool _disposed = false;
  final ValueNotifier<int> clockMsNotifier = ValueNotifier<int>(0);
  int _paintRevision = 0;
  int _viewportFitGeneration = 0;

  Timer? _realtimeTimer;
  Timer? _autoPlayTimer;
  bool _isAutoPlaying = false;
  double _playbackSpeed = 1.0;
  List<ActiveEnvelope> _activeEnvelopes = const [];
  List<_TrackedEnvelope> _trackedEnvelopes = const [];
  int _envelopeGeneration = 0;
  String? labTitle;
  String? labInstructions;
  final List<UndoAction> _undoStack = [];
  final Map<String, TerminalSession> _terminals = {};
  final Map<String, HostCliSession> _hostClis = {};
  final Map<String, int> _idCounters = {};
  int _noteCounter = 0;

  bool get isRealtimePaused => _realtimePaused;
  bool get canUndoDelete => _undoStack.isNotEmpty;
  bool get isAutoPlaying => _isAutoPlaying;
  double get playbackSpeed => _playbackSpeed;
  bool get constantDelay => engine.constantDelay;
  List<ActiveEnvelope> get activeEnvelopes => _activeEnvelopes;
  int get envelopeGeneration => _envelopeGeneration;
  int get paintRevision => _paintRevision;
  int get viewportFitGeneration => _viewportFitGeneration;

  /// Requests [TopologyCanvas] to auto-fit and center the active topology.
  void requestFitToScreen() {
    _viewportFitGeneration++;
    notifyListeners();
  }

  /// Returns the user-facing hostname for [dev] (custom CLI `hostname` if
  /// changed from factory default, otherwise `dev.displayName`).
  static String friendlyNameOf(DeviceNode dev) =>
      dev.config.hostname != dev.factoryConfig.hostname
      ? dev.config.hostname
      : dev.displayName;

  /// Resolves [deviceId] to its friendly hostname inside [topology], falling
  /// back to [deviceId] when unavailable.
  static String friendlyDeviceNameFor(Topology topology, String deviceId) {
    final dev = topology.devices[deviceId];
    return dev == null ? deviceId : friendlyNameOf(dev);
  }

  /// Resolves [deviceId] to its friendly hostname in the active topology.
  String friendlyDeviceName(String deviceId) =>
      friendlyDeviceNameFor(topology, deviceId);

  /// User-facing cable label for [cable].
  static String friendlyCableName(CableType cable) => switch (cable) {
    CableType.autoChoose => 'Auto-Choose',
    CableType.copperStraight => 'Copper Straight-Through',
    CableType.copperCross => 'Copper Cross-Over',
    CableType.serialDce => 'Serial DCE',
    CableType.serialDte => 'Serial DTE',
    CableType.console => 'Console',
  };

  void toggleConstantDelay() {
    engine.constantDelay = !engine.constantDelay;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    _paintRevision++;
    super.notifyListeners();
  }

  void _onRealtimeTick() {
    if (_disposed || _realtimePaused) return;
    if (engine.mode != SimMode.realtime) return;
    if (topology.devices.isEmpty) return;
    tickOnce(50);
  }

  /// Advances virtual engine clock by [deltaMs], guarding against runaway storms.
  void tickOnce(int deltaMs) {
    if (_disposed || topology.devices.isEmpty) return;
    final prevRev = engine.stateRevision;
    final prevClock = engine.clockMs;
    final prevWarning = overloadWarning;
    try {
      engine.tick(deltaMs);
    } on SimulationOverloadException {
      _realtimePaused = true;
      overloadWarning =
          'Too many events (possible broadcast storm). Simulation paused.';
    }
    if ((engine.clockMs ~/ 200) != (prevClock ~/ 200)) {
      clockMsNotifier.value = engine.clockMs;
    }
    if (engine.stateRevision != prevRev || overloadWarning != prevWarning) {
      notifyListeners();
    }
  }

  void resumeFromOverload() {
    overloadWarning = null;
    _realtimePaused = false;
    notifyListeners();
  }

  void fastForward([int deltaMs = 30000]) {
    if (_disposed) return;
    try {
      engine.fastForward(deltaMs);
    } on SimulationOverloadException {
      _realtimePaused = true;
      overloadWarning =
          'Too many events (possible broadcast storm). Simulation paused.';
    }
    clockMsNotifier.value = engine.clockMs;
    notifyListeners();
  }

  void fastForward30s() => fastForward(30000);

  void setMode(SimMode next) {
    if (engine.mode == next) return;
    setAutoPlay(false);
    _clearEnvelopes();
    engine.mode = next;
    clockMsNotifier.value = engine.clockMs;
    notifyListeners();
  }

  void setPlaybackSpeed(double speed) {
    _playbackSpeed = speed.clamp(0.5, 3.0);
    if (_isAutoPlaying) {
      setAutoPlay(false);
      setAutoPlay(true);
    } else {
      notifyListeners();
    }
  }

  void setAutoPlay(bool playing) {
    _autoPlayTimer?.cancel();
    _autoPlayTimer = null;
    _isAutoPlaying = playing && engine.mode == SimMode.simulation;
    if (_isAutoPlaying) {
      final intervalMs = (900 / _playbackSpeed).round().clamp(300, 1800);
      _autoPlayTimer = Timer.periodic(
        Duration(milliseconds: intervalMs),
        (_) {
          if (_disposed || !_isAutoPlaying) return;
          final batch = stepForward();
          if (batch.isEmpty) {
            setAutoPlay(false);
          }
        },
      );
    }
    notifyListeners();
  }

  List<FrameEvent> stepForward() {
    if (_disposed) return const [];
    List<FrameEvent> batch;
    try {
      batch = engine.stepForward();
    } on SimulationOverloadException {
      setAutoPlay(false);
      overloadWarning =
          'Too many events (possible broadcast storm). Simulation paused.';
      clockMsNotifier.value = engine.clockMs;
      notifyListeners();
      return const [];
    }
    clockMsNotifier.value = engine.clockMs;
    _setEnvelopesFor(batch);
    notifyListeners();
    return batch;
  }

  void stepBackward() {
    setAutoPlay(false);
    engine.stepBackward();
    clockMsNotifier.value = engine.clockMs;
    _clearEnvelopes();
    notifyListeners();
  }

  void resetSimulation() {
    setAutoPlay(false);
    _clearEnvelopes();
    engine.resetSimulation();
    clockMsNotifier.value = engine.clockMs;
    notifyListeners();
  }

  /// Launches a Simple PDU from [srcId] to [dstId]. Returns `null` on success
  /// or a friendly error message if either device lacks a functional IP.
  String? triggerSimplePdu(String srcId, String dstId) {
    try {
      engine.sendSimplePdu(srcId, dstId);
    } on StateError catch (e) {
      return e.message;
    } on ArgumentError catch (e) {
      return e.message.toString();
    }
    if (engine.mode == SimMode.simulation && engine.historyLog.isNotEmpty) {
      _setEnvelopesFor([engine.historyLog.last]);
    }
    pendingPduSourceId = null;
    notifyListeners();
    return null;
  }

  /// Creates and sends a Complex PDU (ICMP, TCP, UDP, DNS, HTTP).
  /// Returns `null` on success or a friendly error message.
  String? triggerComplexPdu({
    required String srcId,
    String? dstId,
    Ipv4Address? dstIp,
    required ProtocolType protocol,
    int srcPort = 50000,
    int? dstPort,
    String? queryName,
    String? httpPath,
    int periodicIntervalMs = 0,
  }) {
    try {
      engine.sendComplexPdu(
        srcId: srcId,
        dstId: dstId,
        dstIp: dstIp,
        protocol: protocol,
        srcPort: srcPort,
        dstPort: dstPort,
        queryName: queryName,
        httpPath: httpPath,
        periodicIntervalMs: periodicIntervalMs,
      );
    } on StateError catch (e) {
      return e.message;
    } on ArgumentError catch (e) {
      return e.message.toString();
    }
    if (engine.mode == SimMode.simulation && engine.historyLog.isNotEmpty) {
      _setEnvelopesFor([engine.historyLog.last]);
    }
    notifyListeners();
    return null;
  }

  /// Re-fires an existing scenario PDU at [index].
  void replaySimplePdu(int index) {
    engine.replaySimplePdu(index);
    if (engine.mode == SimMode.simulation && engine.historyLog.isNotEmpty) {
      _setEnvelopesFor([engine.historyLog.last]);
    }
    notifyListeners();
  }

  /// Removes the scenario PDU at [index] and cancels any periodic timer.
  void deleteSimplePdu(int index) {
    engine.deleteSimplePdu(index);
    notifyListeners();
  }

  /// Replaces restored scenario PDUs after loading a `.apt.json` document.
  void restoreScenarios(List<SimplePduStatus> pdus) {
    for (final p in engine.simplePdus) {
      engine.cancelTimer('complex_pdu_${p.id}');
    }
    engine.simplePdus
      ..clear()
      ..addAll(pdus);
    notifyListeners();
  }

  void toggleProtocolFilter(ProtocolType protocol) {
    if (engine.visibleFilters.contains(protocol)) {
      engine.visibleFilters.remove(protocol);
    } else {
      engine.visibleFilters.add(protocol);
    }
    notifyListeners();
  }

  void setAllProtocolFilters(bool enabled) {
    engine.visibleFilters.clear();
    if (enabled) {
      engine.visibleFilters.addAll(ProtocolType.values);
    }
    notifyListeners();
  }

  void _clearEnvelopes() {
    _trackedEnvelopes = const [];
    _activeEnvelopes = const [];
    _envelopeGeneration++;
  }

  void _setEnvelopesFor(List<FrameEvent> events) {
    _trackedEnvelopes = _buildTrackedEnvelopesFor(events);
    _activeEnvelopes = _trackedEnvelopes
        .map((t) => t.envelope)
        .toList(growable: false);
    _envelopeGeneration++;
  }

  void _pruneEnvelopesWhere(bool Function(_TrackedEnvelope) shouldRemove) {
    if (_trackedEnvelopes.isEmpty) return;
    final kept = _trackedEnvelopes
        .where((t) => !shouldRemove(t))
        .toList(growable: false);
    if (kept.length != _trackedEnvelopes.length) {
      _trackedEnvelopes = kept;
      _activeEnvelopes = kept.map((t) => t.envelope).toList(growable: false);
      _envelopeGeneration++;
    }
  }

  List<_TrackedEnvelope> _buildTrackedEnvelopesFor(List<FrameEvent> events) {
    final result = <_TrackedEnvelope>[];
    for (final ev in events) {
      final atDev = topology.devices[ev.atDeviceId];
      if (atDev == null) continue;
      final atPos = Offset(atDev.x, atDev.y);
      final color = _colorForProtocol(ev.protocol);
      if (ev.egressPortNames.isNotEmpty) {
        for (final port in ev.egressPortNames) {
          final peer = topology.findPeer(PortRef(ev.atDeviceId, port));
          if (peer == null) continue;
          result.add(
            _TrackedEnvelope(
              envelope: ActiveEnvelope(
                event: ev,
                fromPos: atPos,
                toPos: Offset(peer.device.x, peer.device.y),
                color: color,
              ),
              fromDeviceId: ev.atDeviceId,
              toDeviceId: peer.device.id,
              linkId: peer.link.id,
            ),
          );
        }
      } else if (ev.lastDeviceId != null) {
        final fromDev = topology.devices[ev.lastDeviceId!];
        if (fromDev != null) {
          final link = ev.ingressPortName == null
              ? null
              : topology.linkAt(PortRef(ev.atDeviceId, ev.ingressPortName!));
          result.add(
            _TrackedEnvelope(
              envelope: ActiveEnvelope(
                event: ev,
                fromPos: Offset(fromDev.x, fromDev.y),
                toPos: atPos,
                color: color,
              ),
              fromDeviceId: ev.lastDeviceId!,
              toDeviceId: ev.atDeviceId,
              linkId: link?.id,
            ),
          );
        }
      }
    }
    return result;
  }

  static Color _colorForProtocol(ProtocolType p) => switch (p) {
    ProtocolType.icmp => const Color(0xFF2E7D32),
    ProtocolType.arp => const Color(0xFF1565C0),
    ProtocolType.stp => const Color(0xFFEF6C00),
    ProtocolType.dtp => const Color(0xFF6A1B9A),
    ProtocolType.cdp => const Color(0xFF00838F),
    ProtocolType.dhcp => const Color(0xFF283593),
    ProtocolType.dns => const Color(0xFF00695C),
    ProtocolType.http || ProtocolType.tcp => const Color(0xFFAD1457),
    ProtocolType.ssh => const Color(0xFF00897B),
    ProtocolType.udp => const Color(0xFF5E35B1),
    ProtocolType.rip => const Color(0xFF558B2F),
    ProtocolType.ospf => const Color(0xFFD84315),
    _ => const Color(0xFF455A64),
  };

  void powerCycleAll() {
    setAutoPlay(false);
    _clearEnvelopes();
    overloadWarning = null;
    _realtimePaused = false;
    engine.powerCycleAll();
    clockMsNotifier.value = engine.clockMs;
    for (final session in _terminals.values) {
      session.reset();
    }
    notifyListeners();
  }

  void setActiveTool(WorkspaceTool tool, {CableType? cableType}) {
    activeTool = tool;
    if (cableType != null) activeCableType = cableType;
    if (tool != WorkspaceTool.wire) pendingWireStart = null;
    if (tool != WorkspaceTool.simplePdu) pendingPduSourceId = null;
    notifyListeners();
  }

  void selectDevice(String? deviceId) {
    selectedDeviceId = deviceId;
    notifyListeners();
  }

  void togglePortLabels() {
    showPortLabels = !showPortLabels;
    notifyListeners();
  }

  void markDirty() {
    isDirty = true;
    notifyListeners();
  }

  void markClean() {
    isDirty = false;
    notifyListeners();
  }

  String _nextIdFor(DeviceRole role) {
    final prefix = switch (role) {
      DeviceRole.router => 'r',
      DeviceRole.l2Switch || DeviceRole.l3Switch => 'sw',
      DeviceRole.pc => 'pc',
      DeviceRole.server => 'srv',
      DeviceRole.hub => 'hub',
    };
    var n = _idCounters[prefix] ?? 0;
    while (topology.devices.containsKey('$prefix$n')) {
      n++;
    }
    _idCounters[prefix] = n + 1;
    return '$prefix$n';
  }

  String _nextDisplayNameFor(DeviceRole role, String id) {
    final numSuffix = id.replaceAll(RegExp(r'[^0-9]'), '');
    final base = switch (role) {
      DeviceRole.router => 'Router',
      DeviceRole.l2Switch || DeviceRole.l3Switch => 'Switch',
      DeviceRole.pc => 'PC',
      DeviceRole.server => 'Server',
      DeviceRole.hub => 'Hub',
    };
    return '$base$numSuffix';
  }

  DeviceNode addDeviceFromTemplate(
    String vendorId,
    String templateId,
    Offset position,
  ) {
    final tmpl = registry.findTemplate(vendorId, templateId);
    if (tmpl == null) {
      throw ArgumentError('Unknown template $vendorId/$templateId');
    }
    final id = _nextIdFor(tmpl.role);
    final displayName = _nextDisplayNameFor(tmpl.role, id);
    final node = registry.instantiate(
      vendorId,
      templateId,
      id: id,
      displayName: displayName,
      x: position.dx,
      y: position.dy,
    );
    topology.addDevice(node);
    topology.recomputeLinkStates();
    selectedDeviceId = id;
    isDirty = true;
    notifyListeners();
    return node;
  }

  void moveDevice(String deviceId, Offset position) {
    final dev = topology.devices[deviceId];
    if (dev == null) return;
    dev
      ..x = position.dx
      ..y = position.dy;
    isDirty = true;
    notifyListeners();
  }

  UndoAction? deleteDeviceWithUndo(String deviceId) {
    final dev = topology.devices[deviceId];
    if (dev == null) return null;
    final incident = topology.links.values
        .where((l) => l.a.deviceId == deviceId || l.b.deviceId == deviceId)
        .toList();
    for (final link in incident) {
      topology.disconnect(link.id);
    }
    topology.removeDevice(deviceId);
    topology.recomputeLinkStates();
    engine.pruneDeletedDevice(deviceId);
    if (selectedDeviceId == deviceId) selectedDeviceId = null;
    if (pendingWireStart?.deviceId == deviceId) pendingWireStart = null;
    if (pendingPduSourceId == deviceId) pendingPduSourceId = null;
    _pruneEnvelopesWhere(
      (t) =>
          t.fromDeviceId == deviceId ||
          t.toDeviceId == deviceId ||
          t.envelope.event.atDeviceId == deviceId ||
          t.envelope.event.lastDeviceId == deviceId,
    );
    final action = UndoAction(device: dev, incidentLinks: incident);
    _undoStack.add(action);
    isDirty = true;
    notifyListeners();
    return action;
  }

  bool undoLastDelete() {
    if (_undoStack.isEmpty) return false;
    final action = _undoStack.removeLast();
    topology.addDevice(action.device);
    for (final link in action.incidentLinks) {
      if (topology.devices.containsKey(link.a.deviceId) &&
          topology.devices.containsKey(link.b.deviceId)) {
        try {
          topology.connect(link.a, link.b, link.cable);
        } on StateError {
          // Port was occupied while device was deleted; skip cleanly.
        }
      }
    }
    topology.recomputeLinkStates();
    engine.syncStacks();
    selectedDeviceId = action.device.id;
    isDirty = true;
    notifyListeners();
    return true;
  }

  Link connectPorts(PortRef a, PortRef b, CableType cableType) {
    final link = topology.connect(a, b, cableType);
    pendingWireStart = null;
    isDirty = true;
    notifyListeners();
    return link;
  }

  void disconnectLink(String linkId) {
    final removed = topology.disconnect(linkId);
    if (removed != null) {
      final aId = removed.a.deviceId;
      final bId = removed.b.deviceId;
      _pruneEnvelopesWhere(
        (t) =>
            t.linkId == removed.id ||
            (t.linkId == null &&
                ((t.fromDeviceId == aId && t.toDeviceId == bId) ||
                    (t.fromDeviceId == bId && t.toDeviceId == aId))),
      );
    }
    isDirty = true;
    notifyListeners();
  }

  CanvasNote addNote(
    Offset position,
    String text, {
    String colorHex = '#FFF59D',
  }) {
    do {
      _noteCounter++;
    } while (topology.notes.any((n) => n.id == 'note_$_noteCounter'));
    final note = CanvasNote(
      id: 'note_$_noteCounter',
      x: position.dx,
      y: position.dy,
      text: text,
      colorHex: colorHex,
    );
    topology.notes.add(note);
    isDirty = true;
    notifyListeners();
    return note;
  }

  void moveNote(String noteId, Offset position) {
    for (final n in topology.notes) {
      if (n.id == noteId) {
        n
          ..x = position.dx
          ..y = position.dy;
        isDirty = true;
        notifyListeners();
        return;
      }
    }
  }

  void updateNoteText(String noteId, String text) {
    for (final n in topology.notes) {
      if (n.id == noteId) {
        n.text = text;
        isDirty = true;
        notifyListeners();
        return;
      }
    }
  }

  void deleteNote(String noteId) {
    topology.notes.removeWhere((n) => n.id == noteId);
    isDirty = true;
    notifyListeners();
  }

  /// Replaces the active topology (e.g., when loading a `.apt.json` lab or starting fresh).
  void replaceTopology(
    Topology nextTopology, {
    int seed = 42,
    String? title,
    String? instructions,
  }) {
    setAutoPlay(false);
    _clearEnvelopes();
    for (final t in _terminals.values) {
      t.dispose();
    }
    for (final h in _hostClis.values) {
      h.dispose();
    }
    _terminals.clear();
    _hostClis.clear();
    _undoStack.clear();
    selectedDeviceId = null;
    pendingWireStart = null;
    pendingPduSourceId = null;
    overloadWarning = null;
    _realtimePaused = false;
    labTitle = title;
    labInstructions = instructions;
    _noteCounter = 0;
    for (final n in nextTopology.notes) {
      final m = RegExp(r'^note_(\d+)$').firstMatch(n.id);
      if (m != null) {
        final parsed = int.parse(m.group(1)!);
        if (parsed > _noteCounter) _noteCounter = parsed;
      }
    }
    final prevConstantDelay = engine.constantDelay;
    engine.dispose();
    topology = nextTopology;
    topology.recomputeLinkStates();
    engine = SimulationEngine(topology, seed: seed)
      ..constantDelay = prevConstantDelay;
    clockMsNotifier.value = engine.clockMs;
    isDirty = false;
    _viewportFitGeneration++;
    notifyListeners();
  }

  TerminalSession terminalFor(String deviceId) =>
      _terminals.putIfAbsent(deviceId, () {
        final dev = topology.devices[deviceId]!;
        final plugin = registry.byId(dev.vendorId);
        final dialect = plugin?.createCliDialect(dev, topology, engine);
        if (dialect == null) {
          throw StateError(
            'Device ${dev.id} (${dev.modelId}) has no CLI dialect',
          );
        }
        return TerminalSession(dialect: dialect);
      });

  HostCliSession hostCliFor(String deviceId) =>
      _hostClis.putIfAbsent(deviceId, () {
        final dev = topology.devices[deviceId]!;
        return HostCliSession(dev, topology, engine);
      });

  @override
  void dispose() {
    _disposed = true;
    _realtimeTimer?.cancel();
    _autoPlayTimer?.cancel();
    for (final t in _terminals.values) {
      t.dispose();
    }
    for (final h in _hostClis.values) {
      h.dispose();
    }
    engine.dispose();
    clockMsNotifier.dispose();
    super.dispose();
  }
}

final class _TrackedEnvelope {
  const _TrackedEnvelope({
    required this.envelope,
    required this.fromDeviceId,
    required this.toDeviceId,
    this.linkId,
  });

  final ActiveEnvelope envelope;
  final String fromDeviceId;
  final String toDeviceId;
  final String? linkId;
}
