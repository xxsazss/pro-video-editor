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

  /// Cubic-bezier easing, normalised to 0.0-1.0.
  ///
  /// The result is clamped: the painters use this value as a 0..1 phase, so an
  /// overshooting "Elastic" value would otherwise drive `sin(phase * pi)` into
  /// negative territory and make the motion run backwards.
  double eval(double t) {
    final double x = t.clamp(0.0, 1.0);
    final double u = 1.0 - x;
    final double y = 3 * u * u * x * p1 + 3 * u * x * x * p2 + x * x * x;
    return y.clamp(0.0, 1.0);
  }
}

class BezierCurvePainter extends CustomPainter {
  final EasingPreset preset;
  BezierCurvePainter(this.preset);

  @override
  void paint(Canvas canvas, Size size) {
    // Frame + grid so the curve reads as a graph, not a stray line.
    final Paint frame = Paint()
      ..color = Colors.white24
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, size.height), Offset(0, 0), frame);
    canvas.drawLine(Offset(0, size.height), Offset(size.width, size.height), frame);
    for (int i = 1; i < 4; i++) {
      final double y = size.height * i / 4.0;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), Paint()..color = Colors.white10);
    }

    final path = Path()..moveTo(0, size.height);
    for (int i = 1; i <= 30; i++) {
      final double t = i / 30.0;
      final double y = preset.eval(t);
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
    builder: (ctx) => _CurveEditorSheet(current: current, onSelect: onSelect),
  );
}

/// Owns the currently highlighted preset so the graph updates immediately.
///
/// This is a real [StatefulWidget] (not a builder closure) because the sheet
/// lives on its own route: the parent rebuilding would not rebuild it, so a
/// local variable inside a builder would reset back to the stale initial value.
class _CurveEditorSheet extends StatefulWidget {
  const _CurveEditorSheet({required this.current, required this.onSelect});

  final EasingPreset current;
  final ValueChanged<EasingPreset> onSelect;

  @override
  State<_CurveEditorSheet> createState() => _CurveEditorSheetState();
}

class _CurveEditorSheetState extends State<_CurveEditorSheet> {
  late EasingPreset selected = widget.current;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Bezier Curve Editor (${selected.label})',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
            ],
          ),
          const Text(
            'Coming soon: this curve previews motion only and is not baked into exports yet.',
            style: TextStyle(fontSize: 11, color: Colors.white54),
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
            child: CustomPaint(painter: BezierCurvePainter(selected)),
          ),
          Wrap(
            spacing: 6,
            children: EasingPreset.values.map((e) => ChoiceChip(
              label: Text(e.label),
              selected: selected == e,
              onSelected: (_) {
                widget.onSelect(e);
                setState(() => selected = e);
              },
            )).toList(),
          ),
        ],
      ),
    );
  }
}
