import 'package:flutter/material.dart';

/// Detailed vector tractor emblem for Dharti Agri Rentals headers and sign-in.
class TractorLogo extends StatelessWidget {
  final double size;
  final Color color;
  final Color accentColor;

  const TractorLogo({
    super.key,
    this.size = 64,
    this.color = Colors.white,
    this.accentColor = const Color(0xFF1F6B2E),
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size * 1.35,
      height: size,
      child: CustomPaint(
        painter: _TractorPainter(color: color, accentColor: accentColor),
      ),
    );
  }
}

class _TractorPainter extends CustomPainter {
  final Color color;
  final Color accentColor;

  const _TractorPainter({required this.color, required this.accentColor});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bodyPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.06
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final cutPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.fill;

    // Exhaust stack
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.64, h * 0.14, w * 0.055, h * 0.24),
        Radius.circular(w * 0.02),
      ),
      bodyPaint,
    );

    // ROPS / Cab frame
    final cabPath = Path()
      ..moveTo(w * 0.24, h * 0.44)
      ..lineTo(w * 0.27, h * 0.16)
      ..lineTo(w * 0.48, h * 0.16)
      ..lineTo(w * 0.50, h * 0.44);
    canvas.drawPath(cabPath, strokePaint);

    // Steering wheel
    canvas.drawLine(
      Offset(w * 0.47, h * 0.44),
      Offset(w * 0.42, h * 0.34),
      strokePaint..strokeWidth = h * 0.045,
    );

    // Engine hood + chassis
    final hoodPath = Path()
      ..moveTo(w * 0.20, h * 0.44)
      ..lineTo(w * 0.77, h * 0.40)
      ..quadraticBezierTo(w * 0.84, h * 0.41, w * 0.84, h * 0.50)
      ..lineTo(w * 0.84, h * 0.64)
      ..lineTo(w * 0.20, h * 0.64)
      ..close();
    canvas.drawPath(hoodPath, bodyPaint);

    // Side grille vents
    for (var i = 0; i < 3; i++) {
      final x = w * (0.56 + i * 0.055);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, h * 0.48, w * 0.03, h * 0.10),
          Radius.circular(w * 0.01),
        ),
        cutPaint,
      );
    }

    // Rear mudguard / fender
    canvas.drawArc(
      Rect.fromCircle(center: Offset(w * 0.29, h * 0.65), radius: h * 0.27),
      3.3,
      2.6,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.065
        ..strokeCap = StrokeCap.round,
    );

    // Rear big tire (outer, cutout, rim, hub)
    final rearCenter = Offset(w * 0.29, h * 0.69);
    final rearR = h * 0.23;
    canvas.drawCircle(rearCenter, rearR, bodyPaint);
    canvas.drawCircle(rearCenter, rearR * 0.56, cutPaint);
    canvas.drawCircle(rearCenter, rearR * 0.34, bodyPaint);
    canvas.drawCircle(rearCenter, rearR * 0.14, cutPaint);

    // Front steering tire
    final frontCenter = Offset(w * 0.76, h * 0.75);
    final frontR = h * 0.16;
    canvas.drawCircle(frontCenter, frontR, bodyPaint);
    canvas.drawCircle(frontCenter, frontR * 0.52, cutPaint);
    canvas.drawCircle(frontCenter, frontR * 0.24, bodyPaint);
  }

  @override
  bool shouldRepaint(covariant _TractorPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.accentColor != accentColor;
}
