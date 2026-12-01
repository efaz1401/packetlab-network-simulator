import 'package:flutter/material.dart';
import 'package:sim_core/sim_core.dart';

/// Represents a single flying packet envelope on the canvas during Simulation Mode.
class ActiveEnvelope {
  const ActiveEnvelope({
    required this.event,
    required this.fromPos,
    required this.toPos,
    required this.color,
  });

  final FrameEvent event;
  final Offset fromPos;
  final Offset toPos;
  final Color color;
}

/// Stateless renderer positioning packet envelopes at interpolation [progress] (`0.0..1.0`).
class PacketAnimationLayer extends StatelessWidget {
  const PacketAnimationLayer({
    super.key,
    required this.envelopes,
    required this.progress,
    required this.onTapEnvelope,
  });

  final List<ActiveEnvelope> envelopes;
  final double progress;
  final void Function(FrameEvent event) onTapEnvelope;

  @override
  Widget build(BuildContext context) {
    if (envelopes.isEmpty) return const SizedBox.shrink();
    final t = progress.clamp(0.0, 1.0);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final env in envelopes)
          Positioned(
            left: Offset.lerp(env.fromPos, env.toPos, t)!.dx - 16,
            top: Offset.lerp(env.fromPos, env.toPos, t)!.dy - 14,
            child: GestureDetector(
              onTap: () => onTapEnvelope(env.event),
              child: Material(
                elevation: 3,
                borderRadius: BorderRadius.circular(6),
                color: env.event.dropped ? Colors.red.shade700 : env.color,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        env.event.dropped ? Icons.close : Icons.mail_outline,
                        size: 14,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        env.event.protocol.name.toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Animated canvas overlay driven by an [AnimationController] that cleanly stops
/// and resets whenever envelopes clear or mode switches back to Realtime.
class AnimatedPacketOverlay extends StatefulWidget {
  const AnimatedPacketOverlay({
    super.key,
    required this.envelopes,
    required this.generation,
    required this.playbackSpeed,
    required this.onTapEnvelope,
  });

  final List<ActiveEnvelope> envelopes;
  final int generation;
  final double playbackSpeed;
  final void Function(FrameEvent event) onTapEnvelope;

  @override
  State<AnimatedPacketOverlay> createState() => _AnimatedPacketOverlayState();
}

class _AnimatedPacketOverlayState extends State<AnimatedPacketOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  Duration _durationForSpeed(double speed) {
    final ms = (800 / speed.clamp(0.5, 3.0)).round().clamp(300, 1400);
    return Duration(milliseconds: ms);
  }

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: _durationForSpeed(widget.playbackSpeed),
    );
    if (widget.envelopes.isNotEmpty) {
      _anim.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(AnimatedPacketOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    _anim.duration = _durationForSpeed(widget.playbackSpeed);
    if (widget.envelopes.isEmpty) {
      _anim
        ..stop()
        ..reset();
    } else if (widget.generation != oldWidget.generation) {
      _anim.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.envelopes.isEmpty) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, _) => PacketAnimationLayer(
        envelopes: widget.envelopes,
        progress: _anim.value,
        onTapEnvelope: widget.onTapEnvelope,
      ),
    );
  }
}
