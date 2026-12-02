import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';

import '../state/workspace_controller.dart';

/// Responsive full-width bottom simulation control bar switching Realtime /
/// Simulation Mode, Simple PDU tool, Fast Forward, and playback controls.
class SimulationBar extends StatelessWidget {
  const SimulationBar({
    super.key,
    required this.controller,
    required this.onOpenEvents,
  });

  final WorkspaceController controller;
  final VoidCallback onOpenEvents;

  static const _speedSteps = <double>[0.5, 1.0, 2.0, 3.0];

  void _cyclePlaybackSpeed() {
    final current = controller.playbackSpeed;
    final next = _speedSteps.firstWhere(
      (s) => s > current + 0.01,
      orElse: () => _speedSteps.first,
    );
    controller.setPlaybackSpeed(next);
  }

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
            child: SizedBox(
              width: double.infinity,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isLandscape = constraints.maxWidth >= 600;
                  final horizontalPad = isLandscape ? 8.0 : 6.0;
                  final innerWidth =
                      (constraints.maxWidth - horizontalPad * 2).clamp(
                    0.0,
                    double.infinity,
                  );

                  if (isLandscape) {
                    return Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPad,
                        vertical: 4,
                      ),
                      child: _fitFullWidthRow(innerWidth, [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildModeToggle(context),
                            const SizedBox(width: 8),
                            _buildSimplePduButton(context, scheme),
                          ],
                        ),
                        if (!isSim)
                          _buildRealtimeTrailing(context)
                        else ...[
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: _buildPlaybackControls(context, scheme),
                          ),
                          _buildEventsButton(context),
                        ],
                      ]),
                    );
                  }

                  if (!isSim) {
                    return Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPad,
                        vertical: 4,
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 2,
                        children: [
                          _buildModeToggle(context),
                          _buildSimplePduButton(context, scheme),
                          _buildRealtimeTrailing(context),
                        ],
                      ),
                    );
                  }

                  return Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPad,
                      vertical: 4,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 2,
                          children: [
                            _buildModeToggle(context),
                            _buildSimplePduButton(context, scheme),
                            _buildEventsButton(context),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 2,
                          runSpacing: 2,
                          children: _buildPlaybackControls(
                            context,
                            scheme,
                            isLandscape: false,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _fitFullWidthRow(double minWidth, List<Widget> children) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: minWidth),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: children,
        ),
      ),
    );
  }

  Widget _buildModeToggle(BuildContext context) {
    return SegmentedButton<SimMode>(
      showSelectedIcon: false,
      style: ButtonStyle(
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.padded,
        minimumSize: const WidgetStatePropertyAll(Size(48, 38)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 6),
        ),
        textStyle: WidgetStatePropertyAll(
          Theme.of(context).textTheme.labelMedium,
        ),
      ),
      segments: const [
        ButtonSegment(value: SimMode.realtime, label: Text('Realtime')),
        ButtonSegment(value: SimMode.simulation, label: Text('Simulation')),
      ],
      selected: {controller.engine.mode},
      onSelectionChanged: (s) => controller.setMode(s.first),
    );
  }

  Widget _buildSimplePduButton(BuildContext context, ColorScheme scheme) {
    final isActive = controller.activeTool == WorkspaceTool.simplePdu;
    return ActionChip(
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      labelPadding: const EdgeInsets.only(left: 2, right: 4),
      avatar: Icon(
        Icons.mail_outline,
        size: 16,
        color: isActive ? scheme.onPrimaryContainer : null,
      ),
      backgroundColor: isActive ? scheme.primaryContainer : null,
      label: Text(
        'Simple PDU',
        style: Theme.of(context).textTheme.labelMedium,
      ),
      onPressed: () => controller.setActiveTool(
        isActive ? WorkspaceTool.select : WorkspaceTool.simplePdu,
      ),
    );
  }

  Widget _buildRealtimeTrailing(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.padded,
            minimumSize: const Size(48, 36),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          onPressed: controller.fastForward30s,
          icon: const Icon(Icons.fast_forward, size: 15),
          label: Text(
            '+30s',
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ),
        const SizedBox(width: 4),
        ValueListenableBuilder<int>(
          valueListenable: controller.clockMsNotifier,
          builder: (context, clockMs, _) {
            final clockSec = (clockMs / 1000.0).toStringAsFixed(1);
            return Text(
              '${clockSec}s',
              style: Theme.of(context).textTheme.labelSmall,
            );
          },
        ),
      ],
    );
  }

  Widget _buildEventsButton(BuildContext context) {
    return Badge(
      label: Text('${controller.engine.historyLog.length}'),
      isLabelVisible: controller.engine.historyLog.isNotEmpty,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.padded,
          minimumSize: const Size(48, 36),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
        onPressed: onOpenEvents,
        icon: const Icon(Icons.list_alt, size: 15),
        label: Text(
          'Events',
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ),
    );
  }

  List<Widget> _buildPlaybackControls(
    BuildContext context,
    ColorScheme scheme, {
    bool isLandscape = true,
  }) {
    final density =
        isLandscape ? VisualDensity.compact : VisualDensity.standard;
    final boxConstraints = isLandscape
        ? null
        : const BoxConstraints(minWidth: 48, minHeight: 48);
    return [
      IconButton(
        tooltip: 'Step Back',
        visualDensity: density,
        constraints: boxConstraints,
        icon: const Icon(Icons.skip_previous),
        onPressed: controller.stepBackward,
      ),
      IconButton(
        tooltip: controller.isAutoPlaying ? 'Pause' : 'Play',
        visualDensity: density,
        constraints: boxConstraints,
        icon: Icon(
          controller.isAutoPlaying ? Icons.pause_circle : Icons.play_circle,
        ),
        onPressed: () => controller.setAutoPlay(!controller.isAutoPlaying),
      ),
      IconButton(
        tooltip: 'Step Forward',
        visualDensity: density,
        constraints: boxConstraints,
        icon: const Icon(Icons.skip_next),
        onPressed: controller.stepForward,
      ),
      IconButton(
        tooltip: 'Reset Simulation',
        visualDensity: density,
        constraints: boxConstraints,
        icon: const Icon(Icons.replay),
        onPressed: controller.resetSimulation,
      ),
      Tooltip(
        message: 'Playback Speed',
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            visualDensity: density,
            tapTargetSize: MaterialTapTargetSize.padded,
            minimumSize: const Size(48, 36),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          onPressed: _cyclePlaybackSpeed,
          child: Text(
            '${controller.playbackSpeed.toStringAsFixed(1)}×',
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ),
      ),
      IconButton(
        tooltip: 'Constant Delay',
        visualDensity: density,
        constraints: boxConstraints,
        isSelected: controller.constantDelay,
        style: IconButton.styleFrom(
          backgroundColor:
              controller.constantDelay ? scheme.primaryContainer : null,
          foregroundColor:
              controller.constantDelay ? scheme.onPrimaryContainer : null,
        ),
        icon: const Icon(Icons.speed, size: 20),
        onPressed: controller.toggleConstantDelay,
      ),
    ];
  }
}
