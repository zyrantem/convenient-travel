import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/glide_theme.dart';

class GaugeWidget extends StatelessWidget {
  final int value;
  final double size;
  final String gradientId;
  final Color? accentColor;
  final Color? secondaryAccentColor;

  const GaugeWidget({
    super.key,
    required this.value,
    required this.size,
    required this.gradientId,
    this.accentColor,
    this.secondaryAccentColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final sw = (size * 0.072).clamp(6.0, 12.0);
    final r = (size - sw * 2) / 2;
    final center = size / 2;
    final safeValue = value.clamp(0, 100);

    return TweenAnimationBuilder<double>(
      tween: Tween(end: safeValue / 100),
      duration: const Duration(milliseconds: 1100),
      curve: Curves.easeOutCubic,
      builder: (context, animatedValue, _) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _GaugePainter(
            value: animatedValue,
            strokeWidth: sw,
            radius: r,
            center: center,
            lineColor: c.line,
            flowColor: accentColor ?? c.flow,
            rewardColor: secondaryAccentColor ?? c.flow2,
          ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  final double value;
  final double strokeWidth;
  final double radius;
  final double center;
  final Color lineColor;
  final Color flowColor;
  final Color rewardColor;

  _GaugePainter({
    required this.value,
    required this.strokeWidth,
    required this.radius,
    required this.center,
    required this.lineColor,
    required this.flowColor,
    required this.rewardColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final fgPaint = Paint()
      ..shader =
          SweepGradient(
            colors: [flowColor, rewardColor],
            startAngle: -1.5708,
            endAngle: 4.71239,
          ).createShader(
            Rect.fromCircle(center: Offset(center, center), radius: radius),
          )
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(Offset(center, center), radius, bgPaint);

    final sweep = 2 * 3.141592653589793 * value;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(center, center), radius: radius),
      -1.5708,
      sweep,
      false,
      fgPaint,
    );
    if (value > .02) {
      final angle = -1.5708 + sweep;
      final dot = Offset(
        center + radius * math.cos(angle),
        center + radius * math.sin(angle),
      );
      canvas.drawCircle(
        dot,
        strokeWidth * .44,
        Paint()
          ..color = Colors.white
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GaugePainter oldDelegate) =>
      oldDelegate.value != value;
}
