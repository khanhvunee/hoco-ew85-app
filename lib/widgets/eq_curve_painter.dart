import 'package:flutter/material.dart';

class EqCurvePainter extends CustomPainter {
  final List<int> gains;

  const EqCurvePainter({required this.gains});

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = Colors.white.withOpacity(0.08)
      ..strokeWidth = 1;

    // Horizontal grid lines (-12, 0, +12)
    for (final ratio in [0.15, 0.5, 0.85]) {
      final y = size.height * ratio;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (gains.isEmpty) return;

    final points = <Offset>[];
    final stepX = gains.length > 1 ? size.width / (gains.length - 1) : size.width;
    for (var i = 0; i < gains.length; i++) {
      final x = i * stepX;
      // Map -12..+12 to 0.85..0.15
      final normalized = (12 - gains[i].clamp(-12, 12)) / 24.0;
      final y = size.height * (0.15 + normalized * 0.70);
      points.add(Offset(x, y));
    }

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 1; i++) {
      final midX = (points[i].dx + points[i + 1].dx) / 2;
      path.cubicTo(
        midX,
        points[i].dy,
        midX,
        points[i + 1].dy,
        points[i + 1].dx,
        points[i + 1].dy,
      );
    }

    final fillPath = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF00D2FF).withOpacity(0.32),
          const Color(0xFF00D2FF).withOpacity(0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = const Color(0xFF00D2FF)
      ..strokeWidth = 2.6
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, strokePaint);

    final dotPaint = Paint()..color = Colors.white;
    final dotRingPaint = Paint()..color = const Color(0xFF00D2FF);
    for (final p in points) {
      canvas.drawCircle(p, 5, dotRingPaint);
      canvas.drawCircle(p, 2.5, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant EqCurvePainter oldDelegate) {
    if (oldDelegate.gains.length != gains.length) return true;
    for (var i = 0; i < gains.length; i++) {
      if (oldDelegate.gains[i] != gains[i]) return true;
    }
    return false;
  }
}
