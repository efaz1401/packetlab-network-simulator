import 'dart:async';
import 'dart:convert';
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
import 'sheets/workspace_list_sheet.dart';
import 'simulation/complex_pdu_sheet.dart';
import 'simulation/event_list_drawer.dart';
import 'simulation/packet_animation_layer.dart';
import 'simulation/pdu_inspector_sheet.dart';
import 'simulation/scenario_dock.dart';
import 'simulation/simulation_bar.dart';
import 'state/workspace_controller.dart';
import 'storage/lab_storage_service.dart';
import 'terminal/ios_terminal_sheet.dart';

void main() {
  runApp(const AndroidPacketTracerApp());
}

class AndroidPacketTracerApp extends StatefulWidget {
  const AndroidPacketTracerApp({super.key});

  @override
  State<AndroidPacketTracerApp> createState() => _AndroidPacketTracerAppState();
}

class _AndroidPacketTracerAppState extends State<AndroidPacketTracerApp> {
  final ValueNotifier<ThemeMode> _themeModeNotifier =
      ValueNotifier<ThemeMode>(ThemeMode.system);

  @override
  void dispose() {
    _themeModeNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const seedColor = Color(0xFF0077B6);
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: _themeModeNotifier,
      builder: (context, themeMode, _) => MaterialApp(
        title: 'Android Packet Tracer Beta',
        debugShowCheckedModeBanner: false,
        themeMode: themeMode,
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
        home: WorkspaceScreen(themeModeNotifier: _themeModeNotifier),
      ),
    );
  }
}

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({
    super.key,
    this.controller,
    this.storageService,
    this.themeModeNotifier,
  });

  final WorkspaceController? controller;
  final LabStorageService? storageService;
  final ValueNotifier<ThemeMode>? themeModeNotifier;

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen>
    with WidgetsBindingObserver {
  late final WorkspaceController _controller;
  late final bool _ownsController;
  late final ValueNotifier<ThemeMode> _themeModeNotifier;
  late final bool _ownsThemeModeNotifier;
  LabStorageService? _storage;
  Timer? _autosaveTimer;
  bool _instructionsExpanded = false;
  bool _scenarioDockExpanded = true;
  bool _showScenarioDock = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? WorkspaceController();
    _ownsThemeModeNotifier = widget.themeModeNotifier == null;
    _themeModeNotifier =
        widget.themeModeNotifier ?? ValueNotifier<ThemeMode>(ThemeMode.system);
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
        final summary = _describeAutosave(raw);
        final restore = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Restore Previous Lab?'),
            content: Text(summary),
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

  String _describeAutosave(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final rawTitle = decoded['title'];
        final title = (rawTitle is String && rawTitle.trim().isNotEmpty)
            ? rawTitle.trim()
            : 'Autosaved Lab';
        final devices = decoded['devices'];
        if (devices is List) {
          final count = devices.length;
          final noun = count == 1 ? 'device' : 'devices';
          return "Found '$title' ($count $noun) from your last session.";
        }
        return "Found '$title' from your last session.";
      }
    } catch (_) {
      // Fall back to generic description when autosave payload is malformed.
    }
    return 'An autosaved network topology was found from your last session.';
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
    if (_ownsThemeModeNotifier) {
      _themeModeNotifier.dispose();
    }
    super.dispose();
  }

  Future<T?> _showAppBottomSheet<T>({
    required WidgetBuilder builder,
    bool showDragHandle = true,
    Color? backgroundColor,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: showDragHandle,
      backgroundColor: backgroundColor,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: builder,
    );
  }

  Future<void> _openComponentDrawer() async {
    await _showAppBottomSheet<void>(
      builder: (ctx) => ComponentDrawerSheet(
        controller: _controller,
        onPicked: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  Future<void> _handleStartWire(DeviceNode device) async {
    final cable = _controller.activeCableType;
    final port = await _showAppBottomSheet<String>(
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
    await _showAppBottomSheet<void>(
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
    final name = WorkspaceController.friendlyNameOf(dev);
    _controller.deleteDeviceWithUndo(dev.id);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Deleted $name'),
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
    await _showAppBottomSheet<void>(
      showDragHandle: false,
      backgroundColor: const Color(0xFF0D1117),
      builder: (_) => FractionallySizedBox(
        heightFactor: isLandscape ? 0.98 : 0.88,
        child: IosTerminalSheet(controller: _controller, device: device),
      ),
    );
  }

  Future<void> _openDesktop(DeviceNode device) async {
    await _showAppBottomSheet<void>(
      showDragHandle: false,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: PcDesktopSheet(controller: _controller, device: device),
      ),
    );
  }

  void _handleSimplePduTap(DeviceNode device) {
    final srcId = _controller.pendingPduSourceId;
    final devName = WorkspaceController.friendlyNameOf(device);
    if (srcId == null) {
      _controller.pendingPduSourceId = device.id;
      _controller.selectDevice(device.id);
      _showMessage(
        'Simple PDU source: $devName. Tap destination device.',
      );
      return;
    }
    final err = _controller.triggerSimplePdu(srcId, device.id);
    _controller.setActiveTool(WorkspaceTool.select);
    if (err != null) {
      _showMessage(err);
    } else {
      _showMessage('Simple PDU sent to $devName.');
    }
  }

  Future<void> _openConfig(DeviceNode device) async {
    await _showAppBottomSheet<void>(
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: DeviceConfigSheet(controller: _controller, device: device),
      ),
    );
  }

  Future<void> _openTables(DeviceNode device) async {
    await _showAppBottomSheet<void>(
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.8,
        child: DeviceTablesSheet(controller: _controller, device: device),
      ),
    );
  }

  Future<void> _openPduInspector(FrameEvent event) async {
    await _showAppBottomSheet<void>(
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: PduInspectorSheet(
          event: event,
          topology: _controller.topology,
        ),
      ),
    );
  }

  Future<void> _openEventList() async {
    await _showAppBottomSheet<void>(
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.78,
        child: EventListDrawer(
          controller: _controller,
          onInspectEvent: _openPduInspector,
        ),
      ),
    );
  }

  Future<void> _openComplexPdu() async {
    final sent = await _showAppBottomSheet<bool>(
      builder: (_) => ComplexPduSheet(controller: _controller),
    );
    if (sent == true && mounted) {
      setState(() {
        _showScenarioDock = true;
        _scenarioDockExpanded = true;
      });
    }
  }

  Future<void> _openWorkspaceList() async {
    await _showAppBottomSheet<void>(
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.78,
        child: WorkspaceListSheet(
          controller: _controller,
          onSelectDevice: (_) => Navigator.of(ctx).pop(),
        ),
      ),
    );
  }

  Future<bool> _confirmDiscardDirtyIfNeeded() async {
    if (!_controller.isDirty) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard Unsaved Changes?'),
        content: const Text(
          'Your current lab has unsaved changes. Discard them and continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return confirmed == true;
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
      final savedPath = await _storage!.saveWithPicker(_controller, title);
      if (savedPath != null) {
        _showMessage('Saved ${savedPath.split(RegExp(r'[\\/]')).last}');
      }
    }
  }

  Future<void> _openStarterLabs() async {
    final assetPath = await _showAppBottomSheet<String>(
      builder: (ctx) => StarterLabsSheet(
        onSelectAsset: (path) => Navigator.of(ctx).pop(path),
      ),
    );
    if (assetPath == null || !mounted) return;
    if (!await _confirmDiscardDirtyIfNeeded() || !mounted) return;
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

  void _cycleThemeMode() {
    _themeModeNotifier.value = switch (_themeModeNotifier.value) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };
  }

  static (IconData, String) _themeMenuPresentation(ThemeMode mode) =>
      switch (mode) {
        ThemeMode.system => (Icons.brightness_auto_outlined, 'Theme: System'),
        ThemeMode.light => (Icons.light_mode_outlined, 'Theme: Light'),
        ThemeMode.dark => (Icons.dark_mode_outlined, 'Theme: Dark'),
      };

  static PopupMenuItem<String> _menuItem(
    String value,
    IconData icon,
    String label,
  ) =>
      PopupMenuItem<String>(
        value: value,
        child: Row(
          children: [
            Icon(icon, size: 20),
            const SizedBox(width: 12),
            Flexible(child: Text(label)),
          ],
        ),
      );

  Future<void> _handleMenuAction(String action) async {
    switch (action) {
      case 'starter_labs':
        await _openStarterLabs();
      case 'workspace_list':
        await _openWorkspaceList();
      case 'complex_pdu':
        await _openComplexPdu();
      case 'scenario_dock':
        setState(() {
          _showScenarioDock = !_showScenarioDock;
          if (_showScenarioDock) _scenarioDockExpanded = true;
        });
      case 'new':
        if (!await _confirmDiscardDirtyIfNeeded() || !mounted) return;
        _controller.replaceTopology(Topology());
        await _storage?.clearAutosave();
      case 'open':
        if (_storage == null) return;
        if (!await _confirmDiscardDirtyIfNeeded() || !mounted) return;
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
      case 'theme':
        _cycleThemeMode();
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
            titleSpacing: 12,
            title: Text(
              _controller.labTitle ?? 'Packet Tracer Beta',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              IconButton(
                tooltip: 'Add Note',
                visualDensity: isLandscape
                    ? VisualDensity.compact
                    : VisualDensity.standard,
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
                visualDensity: isLandscape
                    ? VisualDensity.compact
                    : VisualDensity.standard,
                icon: Icon(
                  _controller.showPortLabels
                      ? Icons.label
                      : Icons.label_off_outlined,
                ),
                onPressed: _controller.togglePortLabels,
              ),
              IconButton(
                tooltip: 'Power Cycle Devices',
                visualDensity: isLandscape
                    ? VisualDensity.compact
                    : VisualDensity.standard,
                icon: const Icon(Icons.restart_alt),
                onPressed: _controller.powerCycleAll,
              ),
              PopupMenuButton<String>(
                onSelected: _handleMenuAction,
                itemBuilder: (_) {
                  final (themeIcon, themeLabel) =
                      _themeMenuPresentation(_themeModeNotifier.value);
                  return [
                    _menuItem(
                      'starter_labs',
                      Icons.school_outlined,
                      'Starter Labs',
                    ),
                    _menuItem(
                      'workspace_list',
                      Icons.list_alt_outlined,
                      'Workspace List',
                    ),
                    _menuItem(
                      'complex_pdu',
                      Icons.send_outlined,
                      'Complex PDU',
                    ),
                    _menuItem(
                      'scenario_dock',
                      Icons.layers_outlined,
                      _showScenarioDock
                          ? 'Hide Scenario Dock'
                          : 'Scenario PDU Dock',
                    ),
                    const PopupMenuDivider(),
                    _menuItem('new', Icons.note_add_outlined, 'New Lab'),
                    _menuItem(
                      'open',
                      Icons.folder_open_outlined,
                      'Open .apt.json',
                    ),
                    _menuItem('save', Icons.save_outlined, 'Save .apt.json'),
                    _menuItem('share', Icons.share_outlined, 'Share .apt.json'),
                    const PopupMenuDivider(),
                    _menuItem('theme', themeIcon, themeLabel),
                    _menuItem('about', Icons.info_outline, 'About'),
                  ];
                },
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
                child: Stack(
                  children: [
                    TopologyCanvas(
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
                    if (_controller.topology.devices.isEmpty)
                      _EmptyWorkspaceOnboardingCard(
                        isLandscape: isLandscape,
                        onBrowseStarterLabs: _openStarterLabs,
                        onAddFirstDevice: _openComponentDrawer,
                      ),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_controller.engine.simplePdus.isNotEmpty || _showScenarioDock)
                ScenarioDock(
                  controller: _controller,
                  expanded: _scenarioDockExpanded,
                  onToggleExpanded: () => setState(
                    () => _scenarioDockExpanded = !_scenarioDockExpanded,
                  ),
                  onOpenComplexPdu: _openComplexPdu,
                  onCloseEmpty: _controller.engine.simplePdus.isEmpty
                      ? () => setState(() => _showScenarioDock = false)
                      : null,
                ),
              SimulationBar(
                controller: _controller,
                onOpenEvents: _openEventList,
              ),
            ],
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

class _EmptyWorkspaceOnboardingCard extends StatelessWidget {
  const _EmptyWorkspaceOnboardingCard({
    required this.isLandscape,
    required this.onBrowseStarterLabs,
    required this.onAddFirstDevice,
  });

  final bool isLandscape;
  final VoidCallback onBrowseStarterLabs;
  final VoidCallback onAddFirstDevice;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Align(
      alignment: Alignment.center,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, isLandscape ? 12 : 68),
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isLandscape ? 460 : 340),
            child: Card(
              elevation: 2,
              color: scheme.surfaceContainerLow.withValues(alpha: 0.96),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: scheme.outlineVariant),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isLandscape ? 20 : 22,
                  vertical: isLandscape ? 14 : 20,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: isLandscape ? 40 : 48,
                      height: isLandscape ? 40 : 48,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.hub_outlined,
                        color: scheme.onPrimaryContainer,
                        size: isLandscape ? 22 : 26,
                      ),
                    ),
                    SizedBox(height: isLandscape ? 8 : 12),
                    Text(
                      'Start a Network Lab',
                      textAlign: TextAlign.center,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Load a guided CCNA-style topology or place routers, switches, and PCs to build from scratch.',
                      textAlign: TextAlign.center,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    SizedBox(height: isLandscape ? 12 : 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        FilledButton.icon(
                          onPressed: onBrowseStarterLabs,
                          icon: const Icon(Icons.school_outlined, size: 18),
                          label: const Text('Browse Starter Labs'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: onAddFirstDevice,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add First Device'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
