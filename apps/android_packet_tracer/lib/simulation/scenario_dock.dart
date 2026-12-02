import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';

import '../state/workspace_controller.dart';

/// Persistent collapsible Scenario PDU strip rendered above [SimulationBar]
/// in both Realtime and Simulation modes.
class ScenarioDock extends StatelessWidget {
  const ScenarioDock({
    super.key,
    required this.controller,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onOpenComplexPdu,
    this.onCloseEmpty,
  });

  final WorkspaceController controller;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final VoidCallback onOpenComplexPdu;
  final VoidCallback? onCloseEmpty;

  static String _typeBadge(SimplePduStatus pdu) {
    final base = pdu.type.name.toUpperCase();
    final port = pdu.dstPort;
    final withPort = port != null && pdu.type != ProtocolType.icmp
        ? '$base:$port'
        : base;
    return pdu.periodicIntervalMs > 0 ? '$withPort ⟳' : withPort;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pdus = controller.engine.simplePdus;
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;

    return Material(
      elevation: 1,
      color: scheme.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Row(
                  children: [
                    Icon(Icons.layers_outlined, size: 16, color: scheme.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Scenario PDUs (${pdus.length})',
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 30),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: onOpenComplexPdu,
                      child: const Text('+ Complex'),
                    ),
                    if (pdus.isNotEmpty)
                      IconButton(
                        tooltip: expanded
                            ? 'Collapse Scenario Dock'
                            : 'Expand Scenario Dock',
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        icon: Icon(
                          expanded ? Icons.expand_more : Icons.expand_less,
                        ),
                        onPressed: onToggleExpanded,
                      )
                    else if (onCloseEmpty != null)
                      IconButton(
                        tooltip: 'Hide Scenario Dock',
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        padding: EdgeInsets.zero,
                        iconSize: 16,
                        icon: const Icon(Icons.close),
                        onPressed: onCloseEmpty,
                      ),
                  ],
                ),
              ),
              if (expanded && pdus.isNotEmpty)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: isLandscape ? 78 : 118,
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                    itemCount: pdus.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final pdu = pdus[index];
                      final (statusIcon, statusColor) = switch (pdu.status) {
                        PduDeliveryStatus.successful => (
                            Icons.check_circle,
                            Colors.green.shade600,
                          ),
                        PduDeliveryStatus.failed => (
                            Icons.cancel,
                            Colors.red.shade600,
                          ),
                        PduDeliveryStatus.inProgress => (
                            Icons.hourglass_top,
                            Colors.amber.shade700,
                          ),
                      };
                      final srcName = controller.friendlyDeviceName(
                        pdu.sourceDeviceId,
                      );
                      final dstName = controller.friendlyDeviceName(
                        pdu.destDeviceId,
                      );
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Icon(statusIcon, size: 16, color: statusColor),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '$srcName -> $dstName',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                _typeBadge(pdu),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Fire PDU',
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              padding: EdgeInsets.zero,
                              iconSize: 18,
                              icon: const Icon(Icons.play_arrow_rounded),
                              onPressed: () => controller.replaySimplePdu(index),
                            ),
                            IconButton(
                              tooltip: 'Delete PDU',
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              padding: EdgeInsets.zero,
                              iconSize: 17,
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => controller.deleteSimplePdu(index),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
