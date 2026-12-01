import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';

import '../state/workspace_controller.dart';

/// Compact bottom bar switching Realtime/Simulation Mode, triggering Simple PDU,
/// Fast Forward, Power Cycle, and Simulation playback controls.
class SimulationBar extends StatelessWidget {
  const SimulationBar({
    super.key,
    required this.controller,
    required this.onOpenEvents,
  });

  final WorkspaceController controller;
  final VoidCallback onOpenEvents;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final isSim = controller.engine.mode == SimMode.simulation;
        final scheme = Theme.of(context).colorScheme;

        return Material(
          elevation: 2,
          color: scheme.surfaceContainer,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SegmentedButton<SimMode>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      segments: const [
                        ButtonSegment(
                          value: SimMode.realtime,
                          label: Text('Realtime'),
                        ),
                        ButtonSegment(
                          value: SimMode.simulation,
                          label: Text('Simulation'),
                        ),
                      ],
                      selected: {controller.engine.mode},
                      onSelectionChanged: (s) => controller.setMode(s.first),
                    ),
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: Icon(
                        Icons.mail_outline,
                        size: 16,
                        color: controller.activeTool == WorkspaceTool.simplePdu
                            ? scheme.onPrimaryContainer
                            : null,
                      ),
                      backgroundColor:
                          controller.activeTool == WorkspaceTool.simplePdu
                              ? scheme.primaryContainer
                              : null,
                      label: const Text('Simple PDU'),
                      onPressed: () => controller.setActiveTool(
                        controller.activeTool == WorkspaceTool.simplePdu
                            ? WorkspaceTool.select
                            : WorkspaceTool.simplePdu,
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (!isSim) ...[
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: controller.fastForward30s,
                        icon: const Icon(Icons.fast_forward, size: 16),
                        label: const Text('+30s'),
                      ),
                      const SizedBox(width: 6),
                      ValueListenableBuilder<int>(
                        valueListenable: controller.clockMsNotifier,
                        builder: (context, clockMs, _) {
                          final clockSec =
                              (clockMs / 1000.0).toStringAsFixed(1);
                          return Text(
                            '${clockSec}s',
                            style: Theme.of(context).textTheme.labelSmall,
                          );
                        },
                      ),
                    ] else ...[
                      IconButton(
                        tooltip: 'Step Back',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.skip_previous),
                        onPressed: controller.stepBackward,
                      ),
                      IconButton(
                        tooltip: controller.isAutoPlaying ? 'Pause' : 'Play',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          controller.isAutoPlaying
                              ? Icons.pause_circle
                              : Icons.play_circle,
                        ),
                        onPressed: () =>
                            controller.setAutoPlay(!controller.isAutoPlaying),
                      ),
                      IconButton(
                        tooltip: 'Step Forward',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.skip_next),
                        onPressed: controller.stepForward,
                      ),
                      IconButton(
                        tooltip: 'Reset Simulation',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.replay),
                        onPressed: controller.resetSimulation,
                      ),
                      SizedBox(
                        width: 90,
                        child: Slider(
                          value: controller.playbackSpeed,
                          min: 0.5,
                          max: 3.0,
                          divisions: 5,
                          label: '${controller.playbackSpeed.toStringAsFixed(1)}x',
                          onChanged: controller.setPlaybackSpeed,
                        ),
                      ),
                      Badge(
                        label: Text('${controller.engine.historyLog.length}'),
                        isLabelVisible: controller.engine.historyLog.isNotEmpty,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: onOpenEvents,
                          icon: const Icon(Icons.list_alt, size: 16),
                          label: const Text('Events'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
