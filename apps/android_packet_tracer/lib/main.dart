import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sim_core/sim_core.dart';

import 'app/about_dialog.dart';
import 'canvas/topology_canvas.dart';
import 'desktop/pc_desktop_sheet.dart';
import 'labs/starter_labs_sheet.dart';
import 'sheets/cable_inspect_sheet.dart';
import 'sheets/component_drawer_sheet.dart';
import 'sheets/device_config_sheet.dart';
import 'sheets/device_tables_sheet.dart';
import 'sheets/port_picker_sheet.dart';
import 'simulation/event_list_drawer.dart';
import 'simulation/packet_animation_layer.dart';
import 'simulation/pdu_inspector_sheet.dart';
import 'simulation/simulation_bar.dart';
import 'state/workspace_controller.dart';
import 'storage/lab_storage_service.dart';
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
  const WorkspaceScreen({super.key, this.controller, this.storageService});

  final WorkspaceController? controller;
  final LabStorageService? storageService;

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen>
    with WidgetsBindingObserver {
  late final WorkspaceController _controller;
  late final bool _ownsController;
  LabStorageService? _storage;
  Timer? _autosaveTimer;
  bool _instructionsExpanded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? WorkspaceController();
    _initStorage();
    _autosaveTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (_controller.isDirty && _controller.topology.devices.isNotEmpty) {
        _storage?.writeAutosave(_controller);
      }
    });
  }

  Future<void> _initStorage() async {
    try {
      _storage = widget.storageService ?? await LabStorageService.createDefault();
      if (!mounted) return;
      if (_controller.topology.devices.isEmpty &&
          await _storage!.hasAutosave()) {
        final raw = await _storage!.readAutosave();
        if (!mounted || raw == null) return;
        final restore = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Restore Previous Lab?'),
            content: const Text(
              'An autosaved network topology was found from your last session.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Discard'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Restore'),
              ),
            ],
          ),
        );
        if (restore == true && mounted) {
          final err = _storage!.loadFromJsonString(_controller, raw);
          if (err != null) _showMessage(err);
        } else {
          await _storage!.clearAutosave();
        }
      }
    } catch (_) {
      // Headless widget tests without platform path_provider plugin ignore cleanly.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.inactive ||
            state == AppLifecycleState.detached) &&
        _controller.topology.devices.isNotEmpty) {
      _storage?.writeAutosave(_controller);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autosaveTimer?.cancel();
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
          behavior: SnackBarBehavior.floating,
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
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: isLandscape ? 0.98 : 0.88,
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

  Future<void> _openConfig(DeviceNode device) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: DeviceConfigSheet(controller: _controller, device: device),
      ),
    );
  }

  Future<void> _openTables(DeviceNode device) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.8,
        child: DeviceTablesSheet(controller: _controller, device: device),
      ),
    );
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

  Future<void> _saveLabDialog() async {
    final titleCtrl = TextEditingController(
      text: _controller.labTitle ?? 'My_Network_Lab',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save Lab (.apt.json)'),
        content: TextField(
          controller: titleCtrl,
          decoration: const InputDecoration(
            labelText: 'Lab Title',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final title = titleCtrl.text.trim();
    titleCtrl.dispose();
    if (ok == true && title.isNotEmpty && _storage != null) {
      final file = await _storage!.exportToFile(_controller, title);
      _showMessage('Saved ${file.path.split(RegExp(r'[\\/]')).last}');
    }
  }

  Future<void> _openStarterLabs() async {
    final assetPath = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StarterLabsSheet(
        onSelectAsset: (path) => Navigator.of(ctx).pop(path),
      ),
    );
    if (assetPath == null || !mounted) return;
    try {
      final raw = await rootBundle.loadString(assetPath);
      final loader = _storage ?? LabStorageService(Directory.systemTemp);
      final err = loader.loadFromJsonString(_controller, raw);
      if (err != null) {
        _showMessage(err);
      } else {
        setState(() => _instructionsExpanded = true);
        _showMessage('Loaded ${_controller.labTitle ?? 'Starter Lab'}');
      }
    } catch (e) {
      _showMessage('Failed to load starter lab: $e');
    }
  }

  Future<void> _handleMenuAction(String action) async {
    switch (action) {
      case 'starter_labs':
        await _openStarterLabs();
      case 'new':
        _controller.replaceTopology(Topology());
        await _storage?.clearAutosave();
      case 'open':
        if (_storage == null) return;
        final err = await _storage!.pickAndImportLab(_controller);
        if (err != null) _showMessage(err);
      case 'save':
        await _saveLabDialog();
      case 'share':
        if (_storage == null) return;
        await _storage!.shareLab(
          _controller,
          _controller.labTitle ?? 'Network_Lab',
        );
      case 'about':
        await showAptAboutDialog(context);
    }
  }

  Future<void> _handleUnsavedBack() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unsaved Lab Changes'),
        content: const Text('Save your lab before leaving?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('stay'),
            child: const Text('Stay'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('discard'),
            child: const Text('Discard'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop('save'),
            child: const Text('Save & Exit'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'save') {
      await _storage?.writeAutosave(_controller);
      _controller.markClean();
      SystemNavigator.pop();
    } else if (choice == 'discard') {
      _controller.markClean();
      SystemNavigator.pop();
    }
  }

  void _showMessage(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(msg),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final warning = _controller.overloadWarning;
        final isLandscape =
            MediaQuery.orientationOf(context) == Orientation.landscape;
        return PopScope(
          canPop: !_controller.isDirty,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _handleUnsavedBack();
          },
          child: Scaffold(
          appBar: AppBar(
            toolbarHeight: isLandscape ? 44 : null,
            title: Text(
              _controller.labTitle ?? 'Android Packet Tracer Beta',
              overflow: TextOverflow.ellipsis,
            ),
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
                tooltip: 'Power Cycle Devices',
                icon: const Icon(Icons.restart_alt),
                onPressed: _controller.powerCycleAll,
              ),
              PopupMenuButton<String>(
                onSelected: _handleMenuAction,
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'starter_labs',
                    child: Text('Starter Labs'),
                  ),
                  PopupMenuDivider(),
                  PopupMenuItem(value: 'new', child: Text('New Lab')),
                  PopupMenuItem(value: 'open', child: Text('Open .apt.json')),
                  PopupMenuItem(value: 'save', child: Text('Save .apt.json')),
                  PopupMenuItem(value: 'share', child: Text('Share .apt.json')),
                  PopupMenuDivider(),
                  PopupMenuItem(value: 'about', child: Text('About')),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              if (_controller.labInstructions != null &&
                  _controller.labInstructions!.isNotEmpty)
                Material(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  child: InkWell(
                    onTap: () => setState(
                      () => _instructionsExpanded = !_instructionsExpanded,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.menu_book_outlined,
                                size: 16,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSecondaryContainer,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Lab Instructions',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelLarge
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSecondaryContainer,
                                      ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Icon(
                                _instructionsExpanded
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                size: 18,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSecondaryContainer,
                              ),
                            ],
                          ),
                          if (_instructionsExpanded) ...[
                            const SizedBox(height: 4),
                            Text(
                              _controller.labInstructions!,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSecondaryContainer,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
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
                  onOpenConfig: _openConfig,
                  onOpenTables: _openTables,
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
            ],
          ),
          bottomNavigationBar: SimulationBar(
            controller: _controller,
            onOpenEvents: _openEventList,
          ),
          floatingActionButton: _controller.selectedDeviceId != null
              ? null
              : FloatingActionButton.extended(
                  onPressed: _openComponentDrawer,
                  icon: const Icon(Icons.add),
                  label: const Text('Devices'),
                ),
        ),
        );
      },
    );
  }
}
