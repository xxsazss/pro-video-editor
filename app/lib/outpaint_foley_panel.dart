import 'package:flutter/material.dart';

enum OutpaintMode { mirrorFill, ambientBlur, parallaxFill }
enum FoleyType { impact, swipe, footstep, rain }

class OutpaintPreviewPainter extends CustomPainter {
  final OutpaintMode mode;
  OutpaintPreviewPainter({required this.mode});

  @override
  void paint(Canvas canvas, Size size) {
    final extPaint = Paint()
      ..color = mode == OutpaintMode.ambientBlur
          ? const Color(0xFF282E42)
          : const Color(0xFF1F2437);
    canvas.drawRect(Offset.zero & size, extPaint);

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
  bool shouldRepaint(covariant OutpaintPreviewPainter old) => old.mode != mode;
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

    final cuePaint = Paint()..color = const Color(0xFFFFB74D);
    for (final frac in [0.22, 0.50, 0.78]) {
      canvas.drawCircle(Offset(size.width * frac, y), 7, cuePaint);
    }
  }

  @override
  bool shouldRepaint(covariant FoleyTimelinePainter old) => old.selectedFoley != selectedFoley;
}
