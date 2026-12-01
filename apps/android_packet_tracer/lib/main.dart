import 'package:flutter/material.dart';

import 'state/workspace_controller.dart';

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
              const Expanded(
                child: Center(
                  child: Text('Topology Workspace Ready'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
