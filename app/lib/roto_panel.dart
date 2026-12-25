import 'package:flutter/material.dart';

enum RotoEffect { glow, motionTrail, bwBackground }

class SmartRotoPainter extends CustomPainter {
  final RotoEffect effect;
  final double feather;

  /// Painted when there is no video behind the effect (fallback preview).
  /// When false the painter only draws the effect itself so the footage shows
  /// through.
  final bool showBackground;

  /// Low-end devices skip `MaskFilter.blur`, which is the most expensive thing
  /// this painter does.
  final bool lowEnd;

  SmartRotoPainter({
    required this.effect,
    required this.feather,
    this.showBackground = true,
    this.lowEnd = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (showBackground) {
      final bgPaint = Paint()
        ..color = effect == RotoEffect.bwBackground
            ? const Color(0xFF22242A)
            : const Color(0xFF141824);
      canvas.drawRect(Offset.zero & size, bgPaint);
    }

    final subjectRect = Rect.fromCenter(
      center: Offset(size.width * 0.5, size.height * 0.52),
      width: size.width * 0.34,
      height: size.height * 0.62,
    );

    if (effect == RotoEffect.motionTrail) {
      for (int i = 2; i >= 1; i--) {
        final trailPaint = Paint()
          ..color = const Color(0xFF6C63FF).withOpacity(0.18 / i);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            subjectRect.shift(Offset(-i * 14.0, 0)),
            const Radius.circular(24),
          ),
          trailPaint,
        );
      }
    }

    if (effect == RotoEffect.glow) {
      if (lowEnd) {
        // Cheap rim stroke instead of a blurred mask.
        final strokePaint = Paint()
          ..color = const Color(0xFF00E5FF).withOpacity(0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 + feather * 4.0;
        canvas.drawRRect(
          RRect.fromRectAndRadius(subjectRect.inflate(4), const Radius.circular(26)),
          strokePaint,
        );
      } else {
        final glowPaint = Paint()
          ..color = const Color(0xFF00E5FF).withOpacity(0.45)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 + feather * 14);
        canvas.drawRRect(
          RRect.fromRectAndRadius(subjectRect.inflate(4), const Radius.circular(26)),
          glowPaint,
        );
      }
    }

    final subjectPaint = Paint()..color = const Color(0xFF7C73FF);
    if (!lowEnd && feather > 0.05) {
      subjectPaint.maskFilter = MaskFilter.blur(BlurStyle.normal, feather * 4);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(subjectRect, const Radius.circular(24)),
      subjectPaint,
    );
  }

  @override
  bool shouldRepaint(covariant SmartRotoPainter old) =>
      old.effect != effect ||
      old.feather != feather ||
      old.showBackground != showBackground ||
      old.lowEnd != lowEnd;
}
