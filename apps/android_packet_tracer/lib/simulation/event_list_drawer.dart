import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';

import '../state/workspace_controller.dart';

/// Filterable Simulation Mode Event List drawer with protocol chips,
/// ring-buffer overflow banner, and Simple PDU scenario status strip.
class EventListDrawer extends StatelessWidget {
  const EventListDrawer({
    super.key,
    required this.controller,
    required this.onInspectEvent,
  });

  final WorkspaceController controller;
  final void Function(FrameEvent event) onInspectEvent;

  static const _filterProtocols = [
    (ProtocolType.icmp, 'ICMP'),
    (ProtocolType.arp, 'ARP'),
    (ProtocolType.stp, 'STP'),
    (ProtocolType.dtp, 'DTP'),
    (ProtocolType.cdp, 'CDP'),
    (ProtocolType.dhcp, 'DHCP'),
    (ProtocolType.dns, 'DNS'),
    (ProtocolType.http, 'HTTP'),
    (ProtocolType.tcp, 'TCP'),
    (ProtocolType.udp, 'UDP'),
    (ProtocolType.ssh, 'SSH'),
    (ProtocolType.rip, 'RIP'),
    (ProtocolType.ospf, 'OSPF'),
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final engine = controller.engine;
        final visibleEvents = engine.historyLog
            .where((e) => engine.visibleFilters.contains(e.protocol))
            .toList();
        final scheme = Theme.of(context).colorScheme;
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        Widget filterAction(String label, VoidCallback onPressed) => TextButton(
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: onPressed,
          child: Text(label),
        );
        final showAllButton = filterAction(
          'Show All',
          () => controller.setAllProtocolFilters(true),
        );
        final noneButton = filterAction(
          'None',
          () => controller.setAllProtocolFilters(false),
        );

        return SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final wrapHeaderActions =
                      textScale >= 1.4 && constraints.maxWidth < 480;
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Simulation Event List (${visibleEvents.length})',
                                style: Theme.of(context).textTheme.titleMedium,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (!wrapHeaderActions) ...[
                              showAllButton,
                              noneButton,
                            ],
                            IconButton(
                              tooltip: 'Close Event List',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.of(context).maybePop(),
                            ),
                          ],
                        ),
                        if (wrapHeaderActions)
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [showAllButton, noneButton],
                          ),
                      ],
                    ),
                  );
                },
              ),
              if (engine.bufferFull)
                Container(
                  color: scheme.errorContainer,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: scheme.onErrorContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Simulation Buffer Full (showing latest 1,000 events).',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              SizedBox(
                height: math.max(
                  44.0,
                  MediaQuery.textScalerOf(context).scale(20.0) + 24.0,
                ),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final (proto, label) in _filterProtocols)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: Text(label),
                          selected: engine.visibleFilters.contains(proto),
                          onSelected: (_) =>
                              controller.toggleProtocolFilter(proto),
                        ),
                      ),
                  ],
                ),
              ),
              if (engine.simplePdus.isNotEmpty)
                Container(
                  color: scheme.surfaceContainerHighest,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final pdu in engine.simplePdus)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Chip(
                              visualDensity: VisualDensity.compact,
                              avatar: Icon(
                                switch (pdu.status) {
                                  PduDeliveryStatus.successful =>
                                    Icons.check_circle,
                                  PduDeliveryStatus.failed => Icons.cancel,
                                  PduDeliveryStatus.inProgress =>
                                    Icons.hourglass_top,
                                },
                                size: 16,
                                color: switch (pdu.status) {
                                  PduDeliveryStatus.successful =>
                                    Colors.green.shade700,
                                  PduDeliveryStatus.failed =>
                                    Colors.red.shade700,
                                  PduDeliveryStatus.inProgress =>
                                    Colors.orange.shade700,
                                },
                              ),
                              label: Text(
                                '${controller.friendlyDeviceName(pdu.sourceDeviceId)} -> ${controller.friendlyDeviceName(pdu.destDeviceId)} (${pdu.status.name})',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              const Divider(height: 1),
              // Column header
              Container(
                color: scheme.surfaceContainerLow,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: const Row(
                  children: [
                    SizedBox(
                      width: 58,
                      child: Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Text(
                          'Time',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'Last -> At',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 58,
                      child: Text(
                        'Type',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: visibleEvents.isEmpty
                    ? const Center(
                        child: Text(
                          'No captured events yet.\nUse Simple PDU or CLI ping and tap Step Forward.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.separated(
                        itemCount: visibleEvents.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, idx) {
                          final ev = visibleEvents[idx];
                          final timeSec = (ev.timestampMs / 1000.0)
                              .toStringAsFixed(3);
                          final isCurrent =
                              engine.cursorIndex >= 0 &&
                              engine.cursorIndex < engine.historyLog.length &&
                              engine.historyLog[engine.cursorIndex].id == ev.id;
                          final fromName = ev.lastDeviceId == null
                              ? '--'
                              : controller.friendlyDeviceName(ev.lastDeviceId!);
                          final atName = controller.friendlyDeviceName(
                            ev.atDeviceId,
                          );
                          final portLabel = ev.ingressPortName != null
                              ? CiscoInterfaceParser.abbreviate(
                                  ev.ingressPortName!,
                                )
                              : (ev.egressPortNames.isNotEmpty
                                    ? CiscoInterfaceParser.abbreviate(
                                        ev.egressPortNames.first,
                                      )
                                    : null);
                          final packetSummary =
                              ev.outboundFrame?.payload.shortSummary ??
                              ev.inboundFrame?.payload.shortSummary;
                          final subtitleText = [
                            if (portLabel != null && portLabel.isNotEmpty)
                              portLabel,
                            if (packetSummary != null &&
                                packetSummary.isNotEmpty)
                              packetSummary,
                          ].join(' • ');
                          return InkWell(
                            onTap: () => onInspectEvent(ev),
                            child: Container(
                              color: isCurrent
                                  ? scheme.primaryContainer.withValues(
                                      alpha: 0.4,
                                    )
                                  : null,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 58,
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: Text(
                                        timeSec,
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '$fromName -> $atName'
                                          '${ev.dropped ? ' [DROP]' : ''}',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: ev.dropped
                                                ? scheme.error
                                                : null,
                                          ),
                                        ),
                                        if (subtitleText.isNotEmpty)
                                          Text(
                                            subtitleText,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  fontSize: 11,
                                                  color:
                                                      scheme.onSurfaceVariant,
                                                ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  SizedBox(
                                    width: 58,
                                    child: Text(
                                      ev.protocol.name.toUpperCase(),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 11,
                                        color: scheme.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
