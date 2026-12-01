import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';

/// Clean-room geometric vector icon painter for network device roles.
class DeviceRoleIcon extends StatelessWidget {
  const DeviceRoleIcon({
    super.key,
    required this.role,
    this.size = 44,
    this.selected = false,
  });

  final DeviceRole role;
  final double size;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _DeviceIconPainter(
          role: role,
          primary: selected ? scheme.primary : _roleColor(role, scheme),
          onPrimary: Colors.white,
          outline: selected ? scheme.tertiary : scheme.outlineVariant,
        ),
      ),
    );
  }

  static Color _roleColor(DeviceRole role, ColorScheme scheme) => switch (role) {
    DeviceRole.router => const Color(0xFF0077B6),
    DeviceRole.l2Switch => const Color(0xFF2A9D8F),
    DeviceRole.l3Switch => const Color(0xFF1B7F79),
    DeviceRole.pc => const Color(0xFF455A64),
    DeviceRole.server => const Color(0xFF5E35B1),
    DeviceRole.hub => const Color(0xFF795548),
  };
}

class _DeviceIconPainter extends CustomPainter {
  _DeviceIconPainter({
    required this.role,
    required this.primary,
    required this.onPrimary,
    required this.outline,
  });

  final DeviceRole role;
  final Color primary;
  final Color onPrimary;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fill = Paint()..color = primary;
    final stroke = Paint()
      ..color = outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final glyph = Paint()
      ..color = onPrimary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (role) {
      case DeviceRole.router:
        final center = Offset(w / 2, h / 2);
        final r = math.min(w, h) * 0.44;
        canvas.drawCircle(center, r, fill);
        canvas.drawCircle(center, r, stroke);
        // Four-way routing arrows
        final d = r * 0.56;
        canvas.drawLine(Offset(center.dx - d, center.dy), Offset(center.dx + d, center.dy), glyph);
        canvas.drawLine(Offset(center.dx, center.dy - d), Offset(center.dx, center.dy + d), glyph);
        canvas.drawCircle(center, 2.2, Paint()..color = onPrimary);

      case DeviceRole.l2Switch:
      case DeviceRole.l3Switch:
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.08, h * 0.18, w * 0.84, h * 0.64),
          const Radius.circular(6),
        );
        canvas.drawRRect(rect, fill);
        canvas.drawRRect(rect, stroke);
        // Bidirectional switching bars
        canvas.drawLine(Offset(w * 0.24, h * 0.39), Offset(w * 0.76, h * 0.39), glyph);
        canvas.drawLine(Offset(w * 0.24, h * 0.61), Offset(w * 0.76, h * 0.61), glyph);
        if (role == DeviceRole.l3Switch) {
          canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.14, fill);
          canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.14, glyph);
        }

      case DeviceRole.pc:
        final screen = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.12, h * 0.12, w * 0.76, h * 0.54),
          const Radius.circular(4),
        );
        canvas.drawRRect(screen, fill);
        canvas.drawRRect(screen, stroke);
        canvas.drawRect(
          Rect.fromLTWH(w * 0.22, h * 0.22, w * 0.56, h * 0.34),
          Paint()..color = onPrimary.withValues(alpha: 0.22),
        );
        canvas.drawLine(Offset(w * 0.5, h * 0.66), Offset(w * 0.5, h * 0.84), Paint()..color = primary..strokeWidth = 3);
        canvas.drawLine(Offset(w * 0.28, h * 0.84), Offset(w * 0.72, h * 0.84), Paint()..color = primary..strokeWidth = 3..strokeCap = StrokeCap.round);

      case DeviceRole.server:
        final tower = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.22, h * 0.08, w * 0.56, h * 0.84),
          const Radius.circular(5),
        );
        canvas.drawRRect(tower, fill);
        canvas.drawRRect(tower, stroke);
        for (final yFrac in [0.28, 0.46, 0.64]) {
          canvas.drawLine(Offset(w * 0.34, h * yFrac), Offset(w * 0.66, h * yFrac), glyph);
        }
        canvas.drawCircle(Offset(w * 0.5, h * 0.80), 2.5, Paint()..color = Colors.lightGreenAccent);

      case DeviceRole.hub:
        final box = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.10, h * 0.28, w * 0.80, h * 0.44),
          const Radius.circular(5),
        );
        canvas.drawRRect(box, fill);
        canvas.drawRRect(box, stroke);
        canvas.drawLine(Offset(w * 0.22, h * 0.5), Offset(w * 0.78, h * 0.5), glyph);
    }
  }

  @override
  bool shouldRepaint(_DeviceIconPainter old) =>
      old.role != role || old.primary != primary || old.outline != outline;
}
