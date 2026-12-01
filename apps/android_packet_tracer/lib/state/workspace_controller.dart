import 'dart:async';
import 'dart:ui';

import 'package:cli_framework/cli_framework.dart';
import 'package:flutter/foundation.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';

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

  Timer? _realtimeTimer;
  final List<UndoAction> _undoStack = [];
  final Map<String, TerminalSession> _terminals = {};
  final Map<String, HostCliSession> _hostClis = {};
  final Map<String, int> _idCounters = {};
  int _noteCounter = 0;

  bool get isRealtimePaused => _realtimePaused;
  bool get canUndoDelete => _undoStack.isNotEmpty;

  void _onRealtimeTick() {
    if (_disposed || _realtimePaused) return;
    if (engine.mode != SimMode.realtime) return;
    tickOnce(50);
  }

  /// Advances virtual engine clock by [deltaMs], guarding against runaway storms.
  void tickOnce(int deltaMs) {
    if (_disposed) return;
    try {
      engine.tick(deltaMs);
    } on SimulationOverloadException {
      _realtimePaused = true;
      overloadWarning =
          'Too many events (possible broadcast storm). Simulation paused.';
    }
    notifyListeners();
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
    notifyListeners();
  }

  void powerCycleAll() {
    overloadWarning = null;
    _realtimePaused = false;
    engine.powerCycleAll();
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
    if (selectedDeviceId == deviceId) selectedDeviceId = null;
    if (pendingWireStart?.deviceId == deviceId) pendingWireStart = null;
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
    topology.disconnect(linkId);
    isDirty = true;
    notifyListeners();
  }

  CanvasNote addNote(
    Offset position,
    String text, {
    String colorHex = '#FFF59D',
  }) {
    _noteCounter++;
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
  void replaceTopology(Topology nextTopology, {int seed = 42}) {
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
    topology = nextTopology;
    topology.recomputeLinkStates();
    engine = SimulationEngine(topology, seed: seed);
    isDirty = false;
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
    for (final t in _terminals.values) {
      t.dispose();
    }
    for (final h in _hostClis.values) {
      h.dispose();
    }
    super.dispose();
  }
}
