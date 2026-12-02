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
    this.modelBadge,
  });

  final DeviceRole role;
  final double size;
  final bool selected;
  final String? modelBadge;

  /// Returns a compact model badge (`1941`, `2911`, `2960`, `3560`) when applicable.
  static String? badgeForModel(String modelId) => switch (modelId) {
    'cisco_1941' => '1941',
    'cisco_2911' => '2911',
    'cisco_2960' => '2960',
    'cisco_3560' => '3560',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isDarkPc = isDark && role == DeviceRole.pc;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _DeviceIconPainter(
          role: role,
          primary: selected
              ? scheme.primary
              : (isDarkPc ? const Color(0xFF607D8B) : _roleColor(role, scheme)),
          onPrimary: Colors.white,
          outline: selected
              ? scheme.tertiary
              : (isDarkPc ? Colors.white38 : scheme.outlineVariant),
          isDark: isDark,
          modelBadge: modelBadge,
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
    required this.isDark,
    this.modelBadge,
  });

  final DeviceRole role;
  final Color primary;
  final Color onPrimary;
  final Color outline;
  final bool isDark;
  final String? modelBadge;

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
          Paint()
            ..color = isDark
                ? Colors.white38
                : onPrimary.withValues(alpha: 0.22),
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

    if (modelBadge != null && modelBadge!.isNotEmpty) {
      final tp = TextPainter(
        text: TextSpan(
          text: modelBadge,
          style: TextStyle(
            fontSize: (w * 0.23).clamp(7.0, 10.5),
            fontWeight: FontWeight.w800,
            color: Colors.white,
            letterSpacing: -0.2,
            height: 1.0,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final padX = (w * 0.08).clamp(2.5, 4.0);
      final padY = (h * 0.05).clamp(1.5, 3.0);
      final pillW = math.min(w, tp.width + padX * 2);
      final pillH = math.min(h, tp.height + padY * 2);
      final pill = RRect.fromRectAndRadius(
        Rect.fromLTWH(w - pillW, h - pillH, pillW, pillH),
        const Radius.circular(4),
      );
      canvas.drawRRect(pill, Paint()..color = const Color(0xEB0F172A));
      canvas.drawRRect(
        pill,
        Paint()
          ..color = Colors.white70
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
      tp.paint(
        canvas,
        Offset(w - pillW + (pillW - tp.width) / 2, h - pillH + (pillH - tp.height) / 2),
      );
    }
  }

  @override
  bool shouldRepaint(_DeviceIconPainter old) =>
      old.role != role ||
      old.primary != primary ||
      old.outline != outline ||
      old.isDark != isDark ||
      old.modelBadge != modelBadge;
}
