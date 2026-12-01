import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';

import 'canvas/topology_canvas.dart';
import 'desktop/pc_desktop_sheet.dart';
import 'sheets/cable_inspect_sheet.dart';
import 'sheets/component_drawer_sheet.dart';
import 'sheets/port_picker_sheet.dart';
import 'simulation/event_list_drawer.dart';
import 'simulation/packet_animation_layer.dart';
import 'simulation/pdu_inspector_sheet.dart';
import 'simulation/simulation_bar.dart';
import 'state/workspace_controller.dart';
import 'terminal/ios_terminal_sheet.dart';

void main() {
  runApp(const AndroidPacketTracerApp());
}

class AndroidPacketTracerApp extends StatelessWidget {
  const AndroidPacketTracerApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seedColor = Color(0xFF0077B6);
    return MaterialApp(
      title: 'Android Packet Tracer Beta',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: Brightness.light,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: Brightness.dark,
        ),
      ),
      home: const WorkspaceScreen(),
    );
  }
}

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key, this.controller});

  final WorkspaceController? controller;

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  late final WorkspaceController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? WorkspaceController();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  Future<void> _openComponentDrawer() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ComponentDrawerSheet(
        controller: _controller,
        onPicked: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  Future<void> _handleStartWire(DeviceNode device) async {
    final cable = _controller.activeCableType;
    final port = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => PortPickerSheet(
        device: device,
        topology: _controller.topology,
        cableType: cable,
      ),
    );
    if (port == null || !mounted) return;
    final ref = PortRef(device.id, port);

    if (_controller.pendingWireStart == null) {
      _controller.pendingWireStart = ref;
      _controller.setActiveTool(WorkspaceTool.wire, cableType: cable);
      return;
    }

    final start = _controller.pendingWireStart!;
    if (start.deviceId == ref.deviceId) {
      _showMessage('Select a port on a different device.');
      return;
    }
    try {
      _controller.connectPorts(start, ref, cable);
      _controller.setActiveTool(WorkspaceTool.select);
    } catch (e) {
      _showMessage('Cannot connect: $e');
      _controller.setActiveTool(WorkspaceTool.select);
    }
  }

  Future<void> _handleTapCable(Link link) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => CableInspectSheet(
        link: link,
        topology: _controller.topology,
        onDisconnect: () {
          _controller.disconnectLink(link.id);
          Navigator.of(ctx).pop();
        },
      ),
    );
  }

  void _handleDeleteDevice(DeviceNode dev) {
    _controller.deleteDeviceWithUndo(dev.id);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('Deleted ${dev.displayName}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: _controller.undoLastDelete,
          ),
        ),
      );
  }

  Future<void> _handleTapNote(CanvasNote note) async {
    final ctrl = TextEditingController(text: note.text);
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Note'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('delete'),
            child: const Text('Delete'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('cancel'),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop('save'),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (action == 'delete') {
      _controller.deleteNote(note.id);
    } else if (action == 'save') {
      _controller.updateNoteText(note.id, ctrl.text);
    }
    ctrl.dispose();
  }

  Future<void> _openCli(DeviceNode device) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.88,
        child: IosTerminalSheet(controller: _controller, device: device),
      ),
    );
  }

  Future<void> _openDesktop(DeviceNode device) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: PcDesktopSheet(controller: _controller, device: device),
      ),
    );
  }

  void _handleSimplePduTap(DeviceNode device) {
    final srcId = _controller.pendingPduSourceId;
    if (srcId == null) {
      _controller.pendingPduSourceId = device.id;
      _controller.selectDevice(device.id);
      _showMessage(
        'Simple PDU source: ${device.displayName}. Tap destination device.',
      );
      return;
    }
    final err = _controller.triggerSimplePdu(srcId, device.id);
    _controller.setActiveTool(WorkspaceTool.select);
    if (err != null) {
      _showMessage(err);
    } else {
      _showMessage('Simple PDU sent to ${device.displayName}.');
    }
  }

  Future<void> _openPduInspector(FrameEvent event) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: PduInspectorSheet(event: event),
      ),
    );
  }

  Future<void> _openEventList() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.78,
        child: EventListDrawer(
          controller: _controller,
          onInspectEvent: _openPduInspector,
        ),
      ),
    );
  }

  void _showMessage(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final warning = _controller.overloadWarning;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Android Packet Tracer Beta'),
            actions: [
              IconButton(
                tooltip: 'Add Note',
                icon: Icon(
                  _controller.activeTool == WorkspaceTool.note
                      ? Icons.sticky_note_2
                      : Icons.sticky_note_2_outlined,
                ),
                onPressed: () => _controller.setActiveTool(
                  _controller.activeTool == WorkspaceTool.note
                      ? WorkspaceTool.select
                      : WorkspaceTool.note,
                ),
              ),
              IconButton(
                tooltip: 'Toggle Port Labels',
                icon: Icon(
                  _controller.showPortLabels
                      ? Icons.label
                      : Icons.label_off_outlined,
                ),
                onPressed: _controller.togglePortLabels,
              ),
              IconButton(
                tooltip: 'Fast Forward +30s',
                icon: const Icon(Icons.fast_forward),
                onPressed: () => _controller.fastForward(30000),
              ),
              IconButton(
                tooltip: 'Power Cycle Devices',
                icon: const Icon(Icons.restart_alt),
                onPressed: _controller.powerCycleAll,
              ),
            ],
          ),
          body: Column(
            children: [
              if (warning != null)
                MaterialBanner(
                  backgroundColor: Theme.of(context).colorScheme.errorContainer,
                  content: Text(
                    warning,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: _controller.resumeFromOverload,
                      child: const Text('Resume'),
                    ),
                  ],
                ),
              Expanded(
                child: TopologyCanvas(
                  controller: _controller,
                  onOpenCli: _openCli,
                  onOpenDesktop: _openDesktop,
                  onStartWire: _handleStartWire,
                  onTapCable: _handleTapCable,
                  onDeleteDevice: _handleDeleteDevice,
                  onTapNote: _handleTapNote,
                  onSimplePduTap: _handleSimplePduTap,
                  overlay: AnimatedPacketOverlay(
                    envelopes: _controller.activeEnvelopes,
                    generation: _controller.envelopeGeneration,
                    playbackSpeed: _controller.playbackSpeed,
                    onTapEnvelope: _openPduInspector,
                  ),
                ),
              ),
              SimulationBar(
                controller: _controller,
                onOpenEvents: _openEventList,
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _openComponentDrawer,
            icon: const Icon(Icons.add),
            label: const Text('Devices'),
          ),
        );
      },
    );
  }
}
