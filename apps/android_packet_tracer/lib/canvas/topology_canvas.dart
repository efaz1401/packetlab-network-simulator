import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';
import 'package:vendor_cisco/vendor_cisco.dart';

import '../state/workspace_controller.dart';
import 'device_icons_painter.dart';

/// Interactive pan/zoom topology canvas with draggable devices, link lights,
/// port labels, tap-a-cable hit testing, movable notes, and action pill.
class TopologyCanvas extends StatefulWidget {
  const TopologyCanvas({
    super.key,
    required this.controller,
    required this.onOpenCli,
    required this.onOpenDesktop,
    required this.onStartWire,
    required this.onTapCable,
    this.onOpenConfig,
    this.onOpenTables,
    this.onDeleteDevice,
    this.onTapNote,
    this.onSimplePduTap,
    this.overlay,
  });

  final WorkspaceController controller;
  final void Function(DeviceNode device) onOpenCli;
  final void Function(DeviceNode device) onOpenDesktop;
  final void Function(DeviceNode device) onStartWire;
  final void Function(Link link) onTapCable;
  final void Function(DeviceNode device)? onOpenConfig;
  final void Function(DeviceNode device)? onOpenTables;
  final void Function(DeviceNode device)? onDeleteDevice;
  final void Function(CanvasNote note)? onTapNote;
  final void Function(DeviceNode device)? onSimplePduTap;
  final Widget? overlay;

  static const double canvasWidth = 2400;
  static const double canvasHeight = 1600;
  static const double nodeWidth = 88;
  static const double nodeHeight = 76;

  @override
  State<TopologyCanvas> createState() => _TopologyCanvasState();
}

class _TopologyCanvasState extends State<TopologyCanvas> {
  final TransformationController _transform = TransformationController();
  bool _draggingItem = false;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  double get _scale {
    final s = _transform.value.getMaxScaleOnAxis();
    return s <= 0 ? 1.0 : s;
  }

  void _handleBackgroundTap(TapUpDetails details) {
    final pos = details.localPosition;
    final ctrl = widget.controller;

    if (ctrl.activeTool == WorkspaceTool.note) {
      ctrl.addNote(pos, 'Note');
      ctrl.setActiveTool(WorkspaceTool.select);
      return;
    }

    // Hit-test links within 18 dp slop.
    final hit = _hitTestLink(pos, ctrl.topology);
    if (hit != null) {
      widget.onTapCable(hit);
      return;
    }

    ctrl.selectDevice(null);
  }

  Link? _hitTestLink(Offset point, Topology topology) {
    Link? closest;
    var bestDist = 18.0;
    final segments = _computeLinkSegments(topology);
    for (final link in topology.links.values) {
      final seg = segments[link.id];
      if (seg == null) continue;
      final d = _pointToSegmentDistance(point, seg.$1, seg.$2);
      if (d <= bestDist) {
        bestDist = d;
        closest = link;
      }
    }
    return closest;
  }

  /// Computes visual/hit-test endpoints `(p1, p2)` for every link, applying a
  /// perpendicular offset when multiple parallel cables connect the same pair.
  static Map<String, (Offset, Offset)> _computeLinkSegments(Topology topology) {
    final groups = <(String, String), List<Link>>{};
    for (final link in topology.links.values) {
      final a = link.a.deviceId;
      final b = link.b.deviceId;
      final key = a.compareTo(b) <= 0 ? (a, b) : (b, a);
      groups.putIfAbsent(key, () => <Link>[]).add(link);
    }
    final result = <String, (Offset, Offset)>{};
    for (final entry in groups.entries) {
      final group = entry.value..sort((x, y) => x.id.compareTo(y.id));
      final firstDev = topology.devices[entry.key.$1];
      final secondDev = topology.devices[entry.key.$2];
      if (firstDev == null || secondDev == null) continue;
      final dir = Offset(secondDev.x - firstDev.x, secondDev.y - firstDev.y);
      final len = dir.distance == 0 ? 1.0 : dir.distance;
      final unitPerp = Offset(-dir.dy / len, dir.dx / len);

      for (var i = 0; i < group.length; i++) {
        final link = group[i];
        final aDev = topology.devices[link.a.deviceId];
        final bDev = topology.devices[link.b.deviceId];
        if (aDev == null || bDev == null) continue;
        final shift = group.length == 1
            ? Offset.zero
            : unitPerp * ((i - (group.length - 1) / 2.0) * 20.0);
        result[link.id] = (
          Offset(aDev.x, aDev.y) + shift,
          Offset(bDev.x, bDev.y) + shift,
        );
      }
    }
    return result;
  }

  static double _pointToSegmentDistance(Offset p, Offset a, Offset b) {
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final lenSq = dx * dx + dy * dy;
    if (lenSq == 0) return (p - a).distance;
    final t = (((p.dx - a.dx) * dx + (p.dy - a.dy) * dy) / lenSq).clamp(0.0, 1.0);
    final proj = Offset(a.dx + t * dx, a.dy + t * dy);
    return (p - proj).distance;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final topo = ctrl.topology;
        final selected = ctrl.selectedDeviceId == null
            ? null
            : topo.devices[ctrl.selectedDeviceId!];

        return Stack(
          children: [
            InteractiveViewer(
              transformationController: _transform,
              constrained: false,
              panEnabled: !_draggingItem,
              boundaryMargin: const EdgeInsets.all(200),
              minScale: 0.4,
              maxScale: 2.5,
              child: SizedBox(
                width: TopologyCanvas.canvasWidth,
                height: TopologyCanvas.canvasHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Grid + cable lines + link lights + port labels
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: _handleBackgroundTap,
                        child: CustomPaint(
                          painter: _TopologyLinksPainter(
                            topology: topo,
                            showPortLabels: ctrl.showPortLabels,
                            colorScheme: Theme.of(context).colorScheme,
                            revision: ctrl.paintRevision,
                          ),
                        ),
                      ),
                    ),
                    // Movable notes
                    for (final note in topo.notes)
                      Positioned(
                        left: note.x,
                        top: note.y,
                        child: _CanvasNotePill(
                          note: note,
                          onDrag: (delta) => ctrl.moveNote(
                            note.id,
                            Offset(
                              note.x + delta.dx / _scale,
                              note.y + delta.dy / _scale,
                            ),
                          ),
                          onTap: () => widget.onTapNote?.call(note),
                        ),
                      ),
                    // Draggable device nodes
                    for (final dev in topo.devices.values)
                      Positioned(
                        left: dev.x - TopologyCanvas.nodeWidth / 2,
                        top: dev.y - TopologyCanvas.nodeHeight / 2,
                        child: _DeviceNodeWidget(
                          key: ValueKey('device_node_${dev.id}'),
                          device: dev,
                          selected: ctrl.selectedDeviceId == dev.id,
                          isWireSource: ctrl.pendingWireStart?.deviceId == dev.id,
                          scale: _scale,
                          onTap: () => _handleDeviceTap(dev),
                          onDragActiveChanged: (active) {
                            if (_draggingItem != active) {
                              setState(() => _draggingItem = active);
                            }
                          },
                          onMoveTo: (nextPos) => ctrl.moveDevice(
                            dev.id,
                            Offset(
                              nextPos.dx.clamp(
                                40,
                                TopologyCanvas.canvasWidth - 40,
                              ),
                              nextPos.dy.clamp(
                                40,
                                TopologyCanvas.canvasHeight - 40,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (widget.overlay != null) Positioned.fill(child: widget.overlay!),
                  ],
                ),
              ),
            ),
            // Wiring prompt chip when first end is selected
            if (ctrl.pendingWireStart != null)
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: Center(
                  child: Material(
                    elevation: 3,
                    borderRadius: BorderRadius.circular(24),
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.cable, size: 18),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Connecting from ${ctrl.pendingWireStart} — tap target device',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          InkWell(
                            onTap: () => ctrl.setActiveTool(WorkspaceTool.select),
                            child: const Icon(Icons.close, size: 18),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            // Contextual floating action pill for selected device
            if (selected != null && ctrl.pendingWireStart == null)
              Positioned(
                bottom: 12,
                left: 8,
                right: 8,
                child: Center(
                  child: _DeviceActionPill(
                    device: selected,
                    onCli: () => widget.onOpenCli(selected),
                    onDesktop: () => widget.onOpenDesktop(selected),
                    onWire: () => widget.onStartWire(selected),
                    onConfig: widget.onOpenConfig == null
                        ? null
                        : () => widget.onOpenConfig!(selected),
                    onTables: widget.onOpenTables == null
                        ? null
                        : () => widget.onOpenTables!(selected),
                    onDelete: () {
                      if (widget.onDeleteDevice != null) {
                        widget.onDeleteDevice!(selected);
                      } else {
                        ctrl.deleteDeviceWithUndo(selected.id);
                      }
                    },
                    onDismiss: () => ctrl.selectDevice(null),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  void _handleDeviceTap(DeviceNode dev) {
    final ctrl = widget.controller;
    if (ctrl.activeTool == WorkspaceTool.simplePdu) {
      widget.onSimplePduTap?.call(dev);
      return;
    }
    if (ctrl.activeTool == WorkspaceTool.delete) {
      if (widget.onDeleteDevice != null) {
        widget.onDeleteDevice!(dev);
      } else {
        ctrl.deleteDeviceWithUndo(dev.id);
      }
      return;
    }
    if (ctrl.activeTool == WorkspaceTool.wire || ctrl.pendingWireStart != null) {
      widget.onStartWire(dev);
      return;
    }
    ctrl.selectDevice(dev.id);
  }
}

class _DeviceNodeWidget extends StatefulWidget {
  const _DeviceNodeWidget({
    super.key,
    required this.device,
    required this.selected,
    required this.isWireSource,
    required this.scale,
    required this.onTap,
    required this.onDragActiveChanged,
    required this.onMoveTo,
  });

  final DeviceNode device;
  final bool selected;
  final bool isWireSource;
  final double scale;
  final VoidCallback onTap;
  final void Function(bool active) onDragActiveChanged;
  final void Function(Offset pos) onMoveTo;

  @override
  State<_DeviceNodeWidget> createState() => _DeviceNodeWidgetState();
}

class _DeviceNodeWidgetState extends State<_DeviceNodeWidget> {
  Offset? _downGlobal;
  Offset? _startNodePos;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final borderColor = widget.isWireSource
        ? scheme.tertiary
        : (widget.selected ? scheme.primary : Colors.transparent);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      dragStartBehavior: DragStartBehavior.down,
      onTap: widget.onTap,
      onPanDown: (d) {
        _downGlobal = d.globalPosition;
        _startNodePos = Offset(widget.device.x, widget.device.y);
      },
      onPanStart: (_) => widget.onDragActiveChanged(true),
      onPanUpdate: (d) {
        if (_downGlobal != null && _startNodePos != null) {
          final totalDelta = (d.globalPosition - _downGlobal!) / widget.scale;
          widget.onMoveTo(_startNodePos! + totalDelta);
        }
      },
      onPanEnd: (_) {
        _downGlobal = null;
        _startNodePos = null;
        widget.onDragActiveChanged(false);
      },
      onPanCancel: () {
        _downGlobal = null;
        _startNodePos = null;
        widget.onDragActiveChanged(false);
      },
      child: Container(
        width: TopologyCanvas.nodeWidth,
        height: TopologyCanvas.nodeHeight,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: widget.selected
              ? scheme.primaryContainer.withValues(alpha: 0.35)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor, width: 2),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            DeviceRoleIcon(
              role: widget.device.role,
              size: 42,
              selected: widget.selected,
            ),
            const SizedBox(height: 2),
            Flexible(
              child: Text(
                widget.device.config.hostname !=
                        widget.device.factoryConfig.hostname
                    ? widget.device.config.hostname
                    : widget.device.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CanvasNotePill extends StatelessWidget {
  const _CanvasNotePill({
    required this.note,
    required this.onDrag,
    required this.onTap,
  });

  final CanvasNote note;
  final void Function(Offset delta) onDrag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onPanUpdate: (d) => onDrag(d.delta),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF59D),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFFBC02D)),
          boxShadow: const [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Text(
          note.text,
          style: const TextStyle(fontSize: 12, color: Colors.black87),
        ),
      ),
    );
  }
}

class _DeviceActionPill extends StatelessWidget {
  const _DeviceActionPill({
    required this.device,
    required this.onCli,
    required this.onDesktop,
    required this.onWire,
    required this.onDelete,
    required this.onDismiss,
    this.onConfig,
    this.onTables,
  });

  final DeviceNode device;
  final VoidCallback onCli;
  final VoidCallback onDesktop;
  final VoidCallback onWire;
  final VoidCallback onDelete;
  final VoidCallback onDismiss;
  final VoidCallback? onConfig;
  final VoidCallback? onTables;

  @override
  Widget build(BuildContext context) {
    final isIos =
        device.role == DeviceRole.router ||
        device.role == DeviceRole.l2Switch ||
        device.role == DeviceRole.l3Switch;
    final isHost =
        device.role == DeviceRole.pc || device.role == DeviceRole.server;
    final scheme = Theme.of(context).colorScheme;

    final actions = <({IconData icon, String label, VoidCallback onPressed})>[
      if (isIos) (icon: Icons.terminal, label: 'CLI', onPressed: onCli),
      if (isHost) (icon: Icons.computer, label: 'Desktop', onPressed: onDesktop),
      if (onConfig != null && isIos)
        (icon: Icons.tune, label: 'Config', onPressed: onConfig!),
      if (onTables != null && device.role != DeviceRole.hub)
        (
          icon: Icons.table_chart_outlined,
          label: 'Tables',
          onPressed: onTables!,
        ),
      (icon: Icons.cable, label: 'Connect', onPressed: onWire),
    ];

    final deleteButton = IconButton(
      tooltip: 'Delete Device',
      visualDensity: VisualDensity.compact,
      icon: Icon(Icons.delete_outline, color: scheme.error),
      onPressed: onDelete,
    );

    final dismissButton = IconButton(
      tooltip: 'Close',
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      icon: const Icon(Icons.close),
      onPressed: onDismiss,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 540) {
          return Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(20),
            color: scheme.surfaceContainerHigh,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 4, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          device.displayName,
                          style: Theme.of(context).textTheme.labelLarge,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      dismissButton,
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                  child: Row(
                    children: [
                      for (final action in actions)
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: action.onPressed,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 6,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(action.icon, size: 18),
                                  const SizedBox(height: 2),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      action.label,
                                      maxLines: 1,
                                      softWrap: false,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      deleteButton,
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(28),
          color: scheme.surfaceContainerHigh,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      device.displayName,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  for (final action in actions)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: action.onPressed,
                      icon: Icon(action.icon, size: 18),
                      label: Text(action.label),
                    ),
                  deleteButton,
                  dismissButton,
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TopologyLinksPainter extends CustomPainter {
  _TopologyLinksPainter({
    required this.topology,
    required this.showPortLabels,
    required this.colorScheme,
    required this.revision,
  });

  final Topology topology;
  final bool showPortLabels;
  final ColorScheme colorScheme;
  final int revision;

  static final Float32List _gridPoints = _buildGridPoints();

  static Float32List _buildGridPoints() {
    const step = 40.0;
    final coords = <double>[];
    for (var x = step; x < TopologyCanvas.canvasWidth; x += step) {
      for (var y = step; y < TopologyCanvas.canvasHeight; y += step) {
        coords.add(x);
        coords.add(y);
      }
    }
    return Float32List.fromList(coords);
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle dot grid drawn in one single GPU call.
    final gridPaint = Paint()
      ..color = colorScheme.outlineVariant.withValues(alpha: 0.35)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawRawPoints(PointMode.points, _gridPoints, gridPaint);

    final segments = _TopologyCanvasState._computeLinkSegments(topology);
    for (final link in topology.links.values) {
      final seg = segments[link.id];
      if (seg == null) continue;
      final p1 = seg.$1;
      final p2 = seg.$2;

      _drawCable(canvas, p1, p2, link.cable);
      _drawLinkLight(
        canvas,
        Offset.lerp(p1, p2, 0.24)!,
        topology.linkLight(link.a),
      );
      _drawLinkLight(
        canvas,
        Offset.lerp(p1, p2, 0.76)!,
        topology.linkLight(link.b),
      );

      if (showPortLabels) {
        _drawPortLabel(
          canvas,
          Offset.lerp(p1, p2, 0.24)! + const Offset(0, -14),
          CiscoInterfaceParser.abbreviate(link.a.port),
        );
        _drawPortLabel(
          canvas,
          Offset.lerp(p1, p2, 0.76)! + const Offset(0, -14),
          CiscoInterfaceParser.abbreviate(link.b.port),
        );
      }
    }
  }

  void _drawCable(Canvas canvas, Offset p1, Offset p2, CableType cable) {
    final color = switch (cable) {
      CableType.serialDce || CableType.serialDte => const Color(0xFFD32F2F),
      CableType.console => const Color(0xFF29B6F6),
      _ => colorScheme.onSurface.withValues(alpha: 0.75),
    };
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke;

    if (cable == CableType.copperCross) {
      _drawDashedLine(canvas, p1, p2, paint);
    } else if (cable == CableType.serialDce || cable == CableType.serialDte) {
      // Lightning bolt kink at midpoint
      final mid = Offset.lerp(p1, p2, 0.5)!;
      final dir = p2 - p1;
      final len = dir.distance == 0 ? 1.0 : dir.distance;
      final perp = Offset(-dir.dy / len, dir.dx / len) * 8;
      final path = Path()
        ..moveTo(p1.dx, p1.dy)
        ..lineTo(Offset.lerp(p1, mid, 0.85)!.dx + perp.dx, Offset.lerp(p1, mid, 0.85)!.dy + perp.dy)
        ..lineTo(Offset.lerp(mid, p2, 0.15)!.dx - perp.dx, Offset.lerp(mid, p2, 0.15)!.dy - perp.dy)
        ..lineTo(p2.dx, p2.dy);
      canvas.drawPath(path, paint);
    } else {
      canvas.drawLine(p1, p2, paint);
    }
  }

  void _drawDashedLine(Canvas canvas, Offset p1, Offset p2, Paint paint) {
    final total = (p2 - p1).distance;
    const dash = 8.0;
    const gap = 5.0;
    var dist = 0.0;
    while (dist < total) {
      final t1 = dist / total;
      final t2 = math.min(dist + dash, total) / total;
      canvas.drawLine(Offset.lerp(p1, p2, t1)!, Offset.lerp(p1, p2, t2)!, paint);
      dist += dash + gap;
    }
  }

  void _drawLinkLight(Canvas canvas, Offset pos, LinkLight light) {
    final color = switch (light) {
      LinkLight.up => const Color(0xFF2E7D32),
      LinkLight.down => const Color(0xFFC62828),
      LinkLight.blocking => const Color(0xFFF57C00),
      LinkLight.console => Colors.black87,
    };
    canvas.drawCircle(pos, 5.5, Paint()..color = color);
    canvas.drawCircle(
      pos,
      5.5,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  void _drawPortLabel(Canvas canvas, Offset pos, String label) {
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontSize: 10,
          color: colorScheme.onSurface,
          backgroundColor: colorScheme.surface.withValues(alpha: 0.78),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_TopologyLinksPainter old) =>
      old.revision != revision ||
      old.showPortLabels != showPortLabels ||
      old.colorScheme != colorScheme;
}
