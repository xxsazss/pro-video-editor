import 'dart:math';

import 'package:flutter/material.dart';

enum VoiceTone { radioWarm, studioCrisp, dramaticDeep }

class VoiceStudioPainter extends CustomPainter {
  final VoiceTone tone;
  final bool lipSyncEnabled;

  VoiceStudioPainter({required this.tone, required this.lipSyncEnabled});

  @override
  void paint(Canvas canvas, Size size) {
    final wavePaint = Paint()
      ..color = tone == VoiceTone.dramaticDeep
          ? const Color(0xFFFF6584)
          : const Color(0xFF00E5FF)
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    const int bars = 24;
    final double step = size.width / (bars + 1);
    final double midY = size.height * 0.45;
    final double gain = tone == VoiceTone.studioCrisp ? 0.85 : 1.0;
    // Never let a bar run past the canvas on a short preview area.
    final double maxH = size.height * 0.42;

    for (int i = 1; i <= bars; i++) {
      final double raw = (sin(i * 0.7).abs() * 0.3 + 0.08) * size.height * gain;
      final double h = min(raw, maxH);
      final double x = i * step;
      canvas.drawLine(Offset(x, midY - h), Offset(x, midY + h), wavePaint);
    }

    if (lipSyncEnabled) {
      final mouthPaint = Paint()
        ..color = Colors.white70
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(size.width * 0.5, size.height * 0.78),
          width: 36,
          height: 16,
        ),
        mouthPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant VoiceStudioPainter old) =>
      old.tone != tone || old.lipSyncEnabled != lipSyncEnabled;
}
