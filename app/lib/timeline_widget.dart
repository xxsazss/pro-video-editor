import 'package:flutter/material.dart';

class MultiTrackTimeline extends StatelessWidget {
  final double playheadSec;
  final double maxDurationSec;
  final List<double> keyframes;

  const MultiTrackTimeline({
    super.key,
    required this.playheadSec,
    required this.maxDurationSec,
    required this.keyframes,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 82,
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xFF12141B),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      child: CustomPaint(
        painter: _TimelinePainter(
          playheadFrac: (playheadSec / maxDurationSec).clamp(0.0, 1.0),
          keyframeFracs: keyframes.map((k) => (k / maxDurationSec).clamp(0.0, 1.0)).toList(),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Video', style: TextStyle(fontSize: 10, color: Colors.white70)),
            Text('AI FX', style: TextStyle(fontSize: 10, color: Color(0xFF00E5FF))),
            Text('Audio', style: TextStyle(fontSize: 10, color: Color(0xFFFFB74D))),
          ],
        ),
      ),
    );
  }
}

class _TimelinePainter extends CustomPainter {
  final double playheadFrac;
  final List<double> keyframeFracs;

  _TimelinePainter({required this.playheadFrac, required this.keyframeFracs});

  @override
  void paint(Canvas canvas, Size size) {
    const double leftPad = 38;
    final double trackW = (size.width - leftPad - 6).clamp(10, size.width);

    final trackColors = [
      const Color(0xFF6C63FF).withOpacity(0.35),
      const Color(0xFF00E5FF).withOpacity(0.28),
      const Color(0xFFFFB74D).withOpacity(0.28),
    ];

    for (int i = 0; i < 3; i++) {
      final y = 4.0 + i * 22.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(leftPad, y, trackW, 16), const Radius.circular(4)),
        Paint()..color = trackColors[i],
      );
    }

    final kfPaint = Paint()..color = Colors.amberAccent;
    for (final f in keyframeFracs) {
      final cx = leftPad + f * trackW;
      const cy = 34.0;
      final path = Path()
        ..moveTo(cx, cy - 5)
        ..lineTo(cx + 5, cy)
        ..lineTo(cx, cy + 5)
        ..lineTo(cx - 5, cy)
        ..close();
      canvas.drawPath(path, kfPaint);
    }

    final px = leftPad + playheadFrac * trackW;
    canvas.drawLine(
      Offset(px, 0),
      Offset(px, size.height),
      Paint()
        ..color = Colors.redAccent
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _TimelinePainter old) =>
      old.playheadFrac != playheadFrac || old.keyframeFracs.length != keyframeFracs.length;
}
