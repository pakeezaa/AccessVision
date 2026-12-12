import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class EyeLogo extends StatelessWidget {
  final double width;
  final double scan; // 0.0 to 1.0 (controls scan line vertical position)

  const EyeLogo({super.key, this.width = 160, this.scan = 0.5});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(width, width * 0.6),
      painter: _EyePainter(scan),
    );
  }
}

class _EyePainter extends CustomPainter {
  final double scan;
  _EyePainter(this.scan);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, h / 2);

    // 1. Define the outer eye shape (Almond shape)
    final eyePath = Path()
      ..moveTo(0, h / 2)
      ..quadraticBezierTo(w / 2, -h * 0.25, w, h / 2)
      ..quadraticBezierTo(w / 2, h * 1.25, 0, h / 2)
      ..close();

    // 2. Draw the white sclera (background of the eye)
    canvas.drawPath(eyePath, Paint()..color = Colors.white);

    // 3. Draw the Teal Iris and Pupil (clipped to the eye shape)
    canvas.save();
    canvas.clipPath(eyePath); // Ensures iris doesn't bleed outside the eye

    // Iris (large teal circle)
    canvas.drawCircle(center, h * 0.32, Paint()..color = AppColors.teal);

    // Pupil (smaller teal circle) - using the background splash color to match image
    canvas.drawCircle(center, h * 0.16, Paint()..color = AppColors.splash);

    // 4. Draw the yellow scan line sweeping across
    // It spans the width of the eye, moving vertically based on `scan` value
    final topLimit = h * 0.2;
    final bottomLimit = h * 0.8;
    final yPos = topLimit + (bottomLimit - topLimit) * scan;

    canvas.drawLine(
      Offset(0, yPos),
      Offset(w, yPos),
      Paint()
        ..color = AppColors.accent
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );

    canvas.restore(); // Stop clipping
  }

  @override
  bool shouldRepaint(covariant _EyePainter old) => old.scan != scan;
}