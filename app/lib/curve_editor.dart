import 'dart:math';
import 'package:flutter/material.dart';

enum EasingPreset {
  linear('Linear', 0.33, 0.67),
  easeIn('Ease In', 0.42, 1.0),
  easeOut('Ease Out', 0.0, 0.58),
  easeInOut('Ease In-Out', 0.42, 0.58),
  elastic('Elastic', 0.2, 1.25);

  final String label;
  final double p1;
  final double p2;
  const EasingPreset(this.label, this.p1, this.p2);

  double eval(double t) {
    final x = t.clamp(0.0, 1.0);
    final u = 1.0 - x;
    return (3 * u * u * x * p1 + 3 * u * x * x * p2 + x * x * x).clamp(0.0, 1.2);
  }
}

class BezierCurvePainter extends CustomPainter {
  final EasingPreset preset;
  BezierCurvePainter(this.preset);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, 0),
      Paint()
        ..color = Colors.white24
        ..strokeWidth = 1,
    );

    final path = Path()..moveTo(0, size.height);
    for (int i = 1; i <= 30; i++) {
      final t = i / 30.0;
      final y = preset.eval(t);
      path.lineTo(t * size.width, size.height * (1.0 - min(y, 1.0)));
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF00E5FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(covariant BezierCurvePainter old) => old.preset != preset;
}

void showCurveEditorSheet(
  BuildContext context,
  EasingPreset current,
  ValueChanged<EasingPreset> onSelect,
) {
  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF161820),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Bezier Curve Editor (${current.label})',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
                ],
              ),
              Container(
                height: 90,
                width: double.infinity,
                margin: const EdgeInsets.symmetric(vertical: 8),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E0F13),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white12),
                ),
                child: CustomPaint(painter: BezierCurvePainter(current)),
              ),
              Wrap(
                spacing: 6,
                children: EasingPreset.values.map((e) => ChoiceChip(
                  label: Text(e.label),
                  selected: current == e,
                  onSelected: (_) {
                    onSelect(e);
                    setSheetState(() => current = e);
                  },
                )).toList(),
              ),
            ],
          ),
        );
      },
    ),
  );
}
