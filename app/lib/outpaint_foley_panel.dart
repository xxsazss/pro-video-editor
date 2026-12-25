import 'package:flutter/material.dart';

enum OutpaintMode { mirrorFill, ambientBlur, parallaxFill }
enum FoleyType { impact, swipe, footstep, rain }

class OutpaintPreviewPainter extends CustomPainter {
  final OutpaintMode mode;

  /// Painted when there is no video behind the effect. When false only the
  /// frame/mask is drawn so real footage stays visible.
  final bool showBackground;

  OutpaintPreviewPainter({required this.mode, this.showBackground = true});

  @override
  void paint(Canvas canvas, Size size) {
    if (showBackground) {
      final extPaint = Paint()
        ..color = mode == OutpaintMode.ambientBlur
            ? const Color(0xFF282E42)
            : const Color(0xFF1F2437);
      canvas.drawRect(Offset.zero & size, extPaint);
    }

    final inner = Rect.fromCenter(
      center: Offset(size.width * 0.5, size.height * 0.5),
      width: size.width * 0.55,
      height: size.height * 0.65,
    );
    canvas.drawRect(inner, Paint()..color = const Color(0xFF6C63FF).withOpacity(0.35));
    canvas.drawRect(
      inner,
      Paint()
        ..color = const Color(0xFF00E5FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant OutpaintPreviewPainter old) =>
      old.mode != mode || old.showBackground != showBackground;
}

class FoleyTimelinePainter extends CustomPainter {
  final FoleyType selectedFoley;

  FoleyTimelinePainter({required this.selectedFoley});

  @override
  void paint(Canvas canvas, Size size) {
    final trackPaint = Paint()
      ..color = Colors.white24
      ..strokeWidth = 2;
    final y = size.height * 0.5;
    canvas.drawLine(Offset(16, y), Offset(size.width - 16, y), trackPaint);

    // Each cue type gets its own rhythm so the timeline reflects the selected
    // detector instead of drawing the same three dots every time.
    final List<double> fracs;
    final double radius;
    final Color color;
    switch (selectedFoley) {
      case FoleyType.impact:
        fracs = const <double>[0.22, 0.50, 0.78];
        radius = 8.0;
        color = const Color(0xFFFF5252);
        break;
      case FoleyType.swipe:
        fracs = const <double>[0.30, 0.68];
        radius = 6.0;
        color = const Color(0xFF00E5FF);
        break;
      case FoleyType.footstep:
        fracs = const <double>[0.18, 0.36, 0.54, 0.72];
        radius = 5.0;
        color = const Color(0xFFFFB74D);
        break;
      case FoleyType.rain:
        fracs = const <double>[0.12, 0.24, 0.36, 0.48, 0.60, 0.72, 0.84];
        radius = 3.5;
        color = const Color(0xFF8C9EFF);
        break;
    }

    final cuePaint = Paint()..color = color;
    for (final double frac in fracs) {
      canvas.drawCircle(Offset(size.width * frac, y), radius, cuePaint);
    }
  }

  @override
  bool shouldRepaint(covariant FoleyTimelinePainter old) => old.selectedFoley != selectedFoley;
}
