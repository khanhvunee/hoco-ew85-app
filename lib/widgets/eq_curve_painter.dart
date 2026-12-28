import 'package:flutter/material.dart';

class EqCurvePainter extends CustomPainter {
  final List<int> gains;

  const EqCurvePainter({required this.gains});

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFFE5E7EB)
      ..strokeWidth = 1;

    for (final ratio in [0.15, 0.5, 0.85]) {
      final y = size.height * ratio;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (gains.isEmpty) return;

    final points = <Offset>[];
    final stepX = gains.length > 1 ? size.width / (gains.length - 1) : size.width;
    for (var i = 0; i < gains.length; i++) {
      final x = i * stepX;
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
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0x1C111827),
          Color(0x00111827),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = const Color(0xFF111827)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, strokePaint);

    final dotOuter = Paint()..color = const Color(0xFF111827);
    final dotInner = Paint()..color = Colors.white;
    for (final p in points) {
      canvas.drawCircle(p, 4.5, dotOuter);
      canvas.drawCircle(p, 2.2, dotInner);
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
