import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/route_scoring.dart';
import '../theme/glide_theme.dart';

const calmSignalMarkerRasterSize = 48;
const _markerPx = 48.0;

Future<Uint8List> rasterizeCalmSignalMarker(
  CalmSignalKind kind,
  GlideColors colors,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final painter = CalmSignalMarkerPainter(kind: kind, colors: colors);
  painter.paint(canvas, const Size(_markerPx, _markerPx));
  final picture = recorder.endRecording();
  final image = await picture.toImage(_markerPx.toInt(), _markerPx.toInt());
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

String mapboxCalmSignalImageId(CalmSignalKind kind) => switch (kind) {
      CalmSignalKind.light => 'glide-signal-light',
      CalmSignalKind.stop => 'glide-signal-stop',
      CalmSignalKind.bump => 'glide-signal-bump',
    };

class CalmSignalMarkerWidget extends StatelessWidget {
  final CalmSignalKind kind;
  final GlideColors colors;
  final double size;

  const CalmSignalMarkerWidget({
    super.key,
    required this.kind,
    required this.colors,
    this.size = 28,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: CalmSignalMarkerPainter(kind: kind, colors: colors),
      ),
    );
  }
}

class CalmSignalMarkerPainter extends CustomPainter {
  final CalmSignalKind kind;
  final GlideColors colors;

  const CalmSignalMarkerPainter({
    required this.kind,
    required this.colors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    switch (kind) {
      case CalmSignalKind.light:
        _paintTrafficLight(canvas, size);
      case CalmSignalKind.stop:
        _paintStopSign(canvas, size);
      case CalmSignalKind.bump:
        _paintSpeedBump(canvas, size);
    }
  }

  void _paintTrafficLight(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final housingW = size.width * 0.36;
    final housingH = size.height * 0.78;
    final top = size.height * 0.1;
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, top + housingH / 2),
        width: housingW,
        height: housingH,
      ),
      Radius.circular(housingW * 0.22),
    );

    canvas.drawRRect(
      rect,
      Paint()
        ..color = const Color(0xFF2B3440)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.06,
    );

    final lensR = housingW * 0.22;
    final lensXs = [cx, cx, cx];
    final lensYs = [
      top + housingH * 0.22,
      top + housingH * 0.5,
      top + housingH * 0.78,
    ];
    final lensColors = [
      colors.hazard,
      colors.choppy,
      const Color(0xFF3FA86B),
    ];

    for (var i = 0; i < 3; i++) {
      final center = Offset(lensXs[i], lensYs[i]);
      canvas.drawCircle(
        center,
        lensR + size.width * 0.03,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
      canvas.drawCircle(center, lensR, Paint()..color = lensColors[i]);
      canvas.drawCircle(
        center,
        lensR,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.03,
      );
    }
  }

  void _paintStopSign(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height * 0.52;
    final radius = size.width * 0.34;
    final path = _octagonPath(Offset(cx, cy), radius);

    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.2)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawPath(path, Paint()..color = colors.hazard);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.07,
    );

    final stopRect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: radius * 1.15,
      height: radius * 0.42,
    );
    final stopPainter = TextPainter(
      text: TextSpan(
        text: 'STOP',
        style: TextStyle(
          color: Colors.white,
          fontSize: size.width * 0.17,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.4,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: stopRect.width);
    stopPainter.paint(
      canvas,
      Offset(
        cx - stopPainter.width / 2,
        cy - stopPainter.height / 2,
      ),
    );
  }

  void _paintSpeedBump(Canvas canvas, Size size) {
    final baseY = size.height * 0.72;
    final roadPaint = Paint()
      ..color = const Color(0xFF4A5568)
      ..strokeWidth = size.height * 0.08
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * 0.08, baseY),
      Offset(size.width * 0.92, baseY),
      roadPaint,
    );

    final bumpPaint = Paint()
      ..color = colors.choppy
      ..style = PaintingStyle.fill;
    final stripePaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.55)
      ..style = PaintingStyle.fill;

    for (final startX in [size.width * 0.2, size.width * 0.58]) {
      final bump = Path()
        ..moveTo(startX, baseY)
        ..quadraticBezierTo(
          startX + size.width * 0.12,
          baseY - size.height * 0.34,
          startX + size.width * 0.24,
          baseY,
        )
        ..close();
      canvas.drawPath(bump, bumpPaint);
      canvas.drawPath(bump, Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.04);

      final stripe = Path()
        ..moveTo(startX + size.width * 0.08, baseY - size.height * 0.02)
        ..lineTo(startX + size.width * 0.11, baseY - size.height * 0.18)
        ..lineTo(startX + size.width * 0.14, baseY - size.height * 0.02)
        ..close();
      canvas.drawPath(stripe, stripePaint);
    }
  }

  Path _octagonPath(Offset center, double radius) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final angle = (i * math.pi / 4) - math.pi / 8;
      final point = Offset(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle),
      );
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant CalmSignalMarkerPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.colors != colors;
}
