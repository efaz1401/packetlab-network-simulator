import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';

import '../state/workspace_controller.dart';

/// 3-tab Packet Tracer-style PDU Inspector (`OSI Model`, conditional `Inbound PDU`,
/// conditional `Outbound PDU`) with `<< Prev Layer` / `Next Layer >>` navigation
/// and interactive `Challenge Me` OSI action quiz.
class PduInspectorSheet extends StatefulWidget {
  const PduInspectorSheet({
    super.key,
    required this.event,
    this.topology,
    this.deviceDisplayName,
  });

  final FrameEvent event;
  final Topology? topology;
  final String? deviceDisplayName;

  @override
  State<PduInspectorSheet> createState() => _PduInspectorSheetState();
}

class _PduInspectorSheetState extends State<PduInspectorSheet> {
  late final List<({String direction, OsiLayerStep step})> _orderedSteps;
  int _selectedIdx = 0;
  bool _challengeMode = false;
  final Set<int> _unlockedSteps = {};
  String? _quizFeedback;

  static const _actionLabels = [
    (OsiAction.encapsulate, 'Encapsulate'),
    (OsiAction.deEncapsulate, 'De-encapsulate'),
    (OsiAction.transfer, 'Transfer'),
    (OsiAction.accept, 'Accept'),
    (OsiAction.queue, 'Queue'),
    (OsiAction.drop, 'Drop'),
    (OsiAction.transmit, 'Transmit'),
  ];

  @override
  void initState() {
    super.initState();
    _orderedSteps = [
      for (final s in widget.event.inLayers) (direction: 'In', step: s),
      for (final s in widget.event.outLayers) (direction: 'Out', step: s),
    ];
  }

  String _labelForAction(OsiAction action) =>
      _actionLabels.firstWhere((e) => e.$1 == action).$2;

  String get _deviceLabel {
    final explicit = widget.deviceDisplayName;
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final topo = widget.topology;
    if (topo != null) {
      return WorkspaceController.friendlyDeviceNameFor(
        topo,
        widget.event.atDeviceId,
      );
    }
    return widget.event.atDeviceId;
  }

  @override
  Widget build(BuildContext context) {
    final hasIn = widget.event.inboundFrame != null;
    final hasOut = widget.event.outboundFrame != null;
    final tabs = <Tab>[
      const Tab(text: 'OSI Model'),
      if (hasIn) const Tab(text: 'Inbound PDU'),
      if (hasOut) const Tab(text: 'Outbound PDU'),
    ];
    final views = <Widget>[
      _buildOsiTab(context),
      if (hasIn) _buildPduDetailsTab(context, widget.event.inboundFrame!),
      if (hasOut) _buildPduDetailsTab(context, widget.event.outboundFrame!),
    ];

    return DefaultTabController(
      length: tabs.length,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'PDU Info — $_deviceLabel (${widget.event.protocol.name.toUpperCase()})',
                      style: Theme.of(context).textTheme.titleMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close PDU Inspector',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
            ),
            TabBar(tabs: tabs),
            Expanded(child: TabBarView(children: views)),
          ],
        ),
      ),
    );
  }

  Widget _buildOsiTab(BuildContext context) {
    final current =
        _orderedSteps.isEmpty ? null : _orderedSteps[_selectedIdx];
    final unlocked = !_challengeMode || _unlockedSteps.contains(_selectedIdx);

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 600) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildOsiControls(compact: true),
                const SizedBox(height: 8),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 5,
                        child: SingleChildScrollView(
                          child: _buildLayerStacks(context),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 6,
                        child: SingleChildScrollView(
                          child: current == null
                              ? const SizedBox.shrink()
                              : _buildLayerDetailsCard(
                                  context,
                                  current,
                                  unlocked,
                                  compact: true,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            _buildOsiControls(),
            const SizedBox(height: 10),
            _buildLayerStacks(context),
            const SizedBox(height: 12),
            if (current != null)
              _buildLayerDetailsCard(context, current, unlocked),
          ],
        );
      },
    );
  }

  Widget _buildOsiControls({bool compact = false}) {
    final buttonStyle = compact
        ? OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          )
        : null;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilterChip(
          label: const Text('Challenge Me'),
          visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
          materialTapTargetSize: compact
              ? MaterialTapTargetSize.shrinkWrap
              : MaterialTapTargetSize.padded,
          selected: _challengeMode,
          onSelected: (v) => setState(() {
            _challengeMode = v;
            _quizFeedback = null;
          }),
        ),
        if (_orderedSteps.length > 1) ...[
          OutlinedButton(
            style: buttonStyle,
            onPressed: _selectedIdx > 0
                ? () => setState(() {
                    _selectedIdx--;
                    _quizFeedback = null;
                  })
                : null,
            child: const Text('<< Prev Layer'),
          ),
          OutlinedButton(
            style: buttonStyle,
            onPressed: _selectedIdx < _orderedSteps.length - 1
                ? () => setState(() {
                    _selectedIdx++;
                    _quizFeedback = null;
                  })
                : null,
            child: const Text('Next Layer >>'),
          ),
        ],
      ],
    );
  }

  Widget _buildLayerStacks(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: _buildLayerColumn(
          context,
          title: 'In Layers',
          direction: 'In',
          steps: widget.event.inLayers,
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _buildLayerColumn(
          context,
          title: 'Out Layers',
          direction: 'Out',
          steps: widget.event.outLayers,
        ),
      ),
    ],
  );

  Widget _buildLayerDetailsCard(
    BuildContext context,
    ({String direction, OsiLayerStep step}) current,
    bool unlocked, {
    bool compact = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: EdgeInsets.all(compact ? 10 : 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${current.direction} Layer ${current.step.layerNumber}: ${current.step.summary}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            SizedBox(height: compact ? 4 : 6),
            if (unlocked) ...[
              Chip(
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(
                  'Action: ${_labelForAction(current.step.action)}',
                ),
              ),
              SizedBox(height: compact ? 4 : 6),
              for (final line in current.step.details)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('• '),
                      Expanded(child: Text(line)),
                    ],
                  ),
                ),
            ] else ...[
              Text(
                'Quiz: What action does $_deviceLabel take at Layer ${current.step.layerNumber}?',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (act, label) in _actionLabels)
                    FilledButton.tonal(
                      onPressed: () {
                        if (act == current.step.action) {
                          setState(() {
                            _unlockedSteps.add(_selectedIdx);
                            _quizFeedback = 'Correct! ($label)';
                          });
                        } else {
                          setState(() {
                            _quizFeedback =
                                'Not quite ($label). Try another OSI action.';
                          });
                        }
                      },
                      child: Text(label),
                    ),
                ],
              ),
            ],
            if (_quizFeedback != null) ...[
              const SizedBox(height: 8),
              Text(
                _quizFeedback!,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: unlocked ? Colors.green.shade700 : scheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLayerColumn(
    BuildContext context, {
    required String title,
    required String direction,
    required List<OsiLayerStep> steps,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final byLayer = <int, OsiLayerStep>{for (final s in steps) s.layerNumber: s};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 6),
        for (var layer = 7; layer >= 1; layer--)
          Builder(
            builder: (context) {
              final step = byLayer[layer];
              final stepIndex = step == null
                  ? -1
                  : _orderedSteps.indexWhere(
                      (e) => e.direction == direction && identical(e.step, step),
                    );
              final selected = stepIndex >= 0 && stepIndex == _selectedIdx;
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: InkWell(
                  onTap: stepIndex >= 0
                      ? () => setState(() {
                            _selectedIdx = stepIndex;
                            _quizFeedback = null;
                          })
                      : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? scheme.primaryContainer
                          : (step != null
                                ? scheme.secondaryContainer.withValues(
                                    alpha: 0.7,
                                  )
                                : scheme.surfaceContainerHighest.withValues(
                                    alpha: 0.25,
                                  )),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        width: selected ? 1.5 : 1.0,
                        color: selected
                            ? scheme.primary
                            : (step != null
                                  ? scheme.outline.withValues(alpha: 0.55)
                                  : scheme.outlineVariant.withValues(
                                      alpha: 0.45,
                                    )),
                      ),
                    ),
                    child: Text(
                      step != null ? 'Layer $layer: ${step.summary}' : 'Layer $layer',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: selected
                            ? FontWeight.w700
                            : (step != null ? FontWeight.w500 : FontWeight.normal),
                        color: step != null
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildPduDetailsTab(BuildContext context, LinkFrame frame) {
    final sections = frame.toSectionedHeaderFields();

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        for (final entry in sections.entries)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.key,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Divider(),
                  for (final field in entry.value.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 130,
                            child: Text(
                              field.key,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Expanded(
                            child: SelectableText(
                              field.value,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
