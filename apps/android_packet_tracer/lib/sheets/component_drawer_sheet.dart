import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';

import '../canvas/device_icons_painter.dart';
import '../state/workspace_controller.dart';

/// Searchable bottom sheet for placing Cisco devices or choosing cable tools.
class ComponentDrawerSheet extends StatefulWidget {
  const ComponentDrawerSheet({
    super.key,
    required this.controller,
    required this.onPicked,
    this.spawnPosition,
  });

  final WorkspaceController controller;
  final VoidCallback onPicked;
  final Offset? spawnPosition;

  @override
  State<ComponentDrawerSheet> createState() => _ComponentDrawerSheetState();
}

class _ComponentDrawerSheetState extends State<ComponentDrawerSheet> {
  String _query = '';
  String _selectedCategory = 'All';

  static const _categories = [
    'All',
    'Cables',
    'Routers',
    'Switches',
    'End Devices',
    'Hubs',
  ];

  static const _cables = [
    (CableType.autoChoose, 'Auto-Choose Connection', 'Automatically picks straight/cross/serial'),
    (CableType.copperStraight, 'Copper Straight-Through', 'Connects dissimilar Ethernet devices'),
    (CableType.copperCross, 'Copper Cross-Over', 'Connects like Ethernet devices'),
    (CableType.serialDce, 'Serial DCE', 'WAN serial cable with DCE clock end'),
    (CableType.console, 'Console Cable', 'Connects PC RS232 to Router/Switch Console0'),
  ];

  Offset _nextSpawnOffset() {
    if (widget.spawnPosition != null) return widget.spawnPosition!;
    final count = widget.controller.topology.devices.length;
    final col = count % 4;
    final row = count ~/ 4;
    return Offset(140.0 + col * 140.0, 140.0 + row * 130.0);
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final templates = widget.controller.registry.allTemplates.where((t) {
      if (_selectedCategory == 'Cables') return false;
      if (_selectedCategory != 'All' && t.category != _selectedCategory) {
        return false;
      }
      if (q.isEmpty) return true;
      return t.displayName.toLowerCase().contains(q) ||
          t.id.toLowerCase().contains(q) ||
          t.category.toLowerCase().contains(q) ||
          t.description.toLowerCase().contains(q);
    }).toList();

    final showCables =
        _selectedCategory == 'All' || _selectedCategory == 'Cables';
    final filteredCables = showCables
        ? _cables.where((c) {
            if (q.isEmpty) return true;
            return c.$2.toLowerCase().contains(q) ||
                c.$3.toLowerCase().contains(q);
          }).toList()
        : const <(CableType, String, String)>[];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Add Device or Cable',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search Cisco 1941, 2960, PC, Serial...',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final cat in _categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(cat),
                        selected: _selectedCategory == cat,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = cat),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final tmpl in templates)
                    ListTile(
                      leading: DeviceRoleIcon(
                        role: tmpl.role,
                        size: 36,
                        modelBadge: DeviceRoleIcon.badgeForModel(tmpl.id),
                      ),
                      title: Text(tmpl.displayName),
                      subtitle: Text(
                        tmpl.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () {
                        widget.controller.addDeviceFromTemplate(
                          tmpl.vendorId,
                          tmpl.id,
                          _nextSpawnOffset(),
                        );
                        widget.onPicked();
                      },
                    ),
                  if (filteredCables.isNotEmpty) ...[
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: Text(
                        'Cables',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                    for (final cable in filteredCables)
                      ListTile(
                        leading: _CableGlyph(cableType: cable.$1, size: 36),
                        title: Text(cable.$2),
                        subtitle: Text(cable.$3),
                        onTap: () {
                          widget.controller.setActiveTool(
                            WorkspaceTool.wire,
                            cableType: cable.$1,
                          );
                          widget.onPicked();
                        },
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CableGlyph extends StatelessWidget {
  const _CableGlyph({required this.cableType, this.size = 36});

  final CableType cableType;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: CustomPaint(
        painter: _CableGlyphPainter(
          cableType: cableType,
          neutralColor: scheme.onSurface,
        ),
      ),
    );
  }
}

class _CableGlyphPainter extends CustomPainter {
  _CableGlyphPainter({
    required this.cableType,
    required this.neutralColor,
  });

  final CableType cableType;
  final Color neutralColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    switch (cableType) {
      case CableType.autoChoose:
        // Amber lightning bolt
        final bolt = Path()
          ..moveTo(w * 0.56, h * 0.16)
          ..lineTo(w * 0.30, h * 0.54)
          ..lineTo(w * 0.49, h * 0.54)
          ..lineTo(w * 0.43, h * 0.84)
          ..lineTo(w * 0.70, h * 0.46)
          ..lineTo(w * 0.51, h * 0.46)
          ..close();
        canvas.drawPath(bolt, Paint()..color = const Color(0xFFF59E0B));

      case CableType.copperStraight:
        final paint = Paint()
          ..color = neutralColor
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(w * 0.18, h * 0.72), Offset(w * 0.82, h * 0.28), paint);
        canvas.drawCircle(Offset(w * 0.18, h * 0.72), 2.3, Paint()..color = neutralColor);
        canvas.drawCircle(Offset(w * 0.82, h * 0.28), 2.3, Paint()..color = neutralColor);

      case CableType.copperCross:
        final paint = Paint()
          ..color = neutralColor
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round;
        final p1 = Offset(w * 0.18, h * 0.72);
        final p2 = Offset(w * 0.82, h * 0.28);
        const segs = 4;
        for (var i = 0; i < segs; i++) {
          final t1 = i / segs;
          final t2 = (i + 0.55) / segs;
          canvas.drawLine(Offset.lerp(p1, p2, t1)!, Offset.lerp(p1, p2, t2)!, paint);
        }

      case CableType.serialDce:
      case CableType.serialDte:
        final paint = Paint()
          ..color = const Color(0xFFD32F2F)
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        final path = Path()
          ..moveTo(w * 0.16, h * 0.68)
          ..lineTo(w * 0.42, h * 0.40)
          ..lineTo(w * 0.58, h * 0.60)
          ..lineTo(w * 0.84, h * 0.32);
        canvas.drawPath(path, paint);

      case CableType.console:
        final paint = Paint()
          ..color = const Color(0xFF29B6F6)
          ..strokeWidth = 2.6
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
        final path = Path()
          ..moveTo(w * 0.18, h * 0.68)
          ..cubicTo(w * 0.34, h * 0.22, w * 0.66, h * 0.78, w * 0.82, h * 0.32);
        canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_CableGlyphPainter old) =>
      old.cableType != cableType || old.neutralColor != neutralColor;
}
