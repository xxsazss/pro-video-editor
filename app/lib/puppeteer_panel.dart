import 'dart:math';
import 'package:flutter/material.dart';

enum MotionPreset { headNod, eyeBlink, hairWind, breathing }

class PuppeteerMeshPainter extends CustomPainter {
  final MotionPreset preset;
  final double intensity;
  final double phase;

  PuppeteerMeshPainter({
    required this.preset,
    required this.intensity,
    required this.phase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF6C63FF)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    const int cols = 5;
    const int rows = 5;
    final List<List<Offset>> grid = [];

    for (int r = 0; r < rows; r++) {
      final ny = r / (rows - 1);
      final rowPts = <Offset>[];
      for (int c = 0; c < cols; c++) {
        final nx = c / (cols - 1);
        double dx = 0;
        double dy = 0;
        // These constants mirror PuppeteerRig::deform_frame in src/lib.rs so
        // the painted preview matches what the native rig produces.
        switch (preset) {
          case MotionPreset.headNod:
            dy = sin(phase * pi) * 0.08 * intensity * (1 - ny);
            break;
          case MotionPreset.eyeBlink:
            if (ny >= 0.25 && ny <= 0.45) {
              dy = sin(phase * pi) * 0.05 * intensity;
            }
            break;
          case MotionPreset.hairWind:
            dx = sin(phase * 2 * pi + ny * 3.0) * 0.06 * intensity * (1 - ny * 0.5);
            break;
          case MotionPreset.breathing:
            dy = (ny - 0.5) * sin(phase * pi) * 0.04 * intensity;
            break;
        }
        rowPts.add(Offset((nx + dx) * size.width, (ny + dy) * size.height));
      }
      grid.add(rowPts);
    }

    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        if (c + 1 < cols) canvas.drawLine(grid[r][c], grid[r][c + 1], paint);
        if (r + 1 < rows) canvas.drawLine(grid[r][c], grid[r + 1][c], paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant PuppeteerMeshPainter old) =>
      old.preset != preset || old.intensity != intensity || old.phase != phase;
}
