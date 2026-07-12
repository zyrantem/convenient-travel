import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/profile_from_route.dart';
import '../theme/glide_theme.dart';

class FlowProfileWidget extends StatelessWidget {
  final List<ProfileSegment> segments;
  final double width;
  final double height;
  final double thick;

  const FlowProfileWidget({
    super.key,
    required this.segments,
    this.width = 320,
    this.height = 62,
    this.thick = 3.6,
  });

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _FlowProfilePainter(
          segments: segments,
          thick: thick,
          flowColor: c.flow,
          choppyColor: c.choppy,
        ),
      ),
    );
  }
}

class _FlowProfilePainter extends CustomPainter {
  final List<ProfileSegment> segments;
  final double thick;
  final Color flowColor;
  final Color choppyColor;

  _FlowProfilePainter({
    required this.segments,
    required this.thick,
    required this.flowColor,
    required this.choppyColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 6.0;
    final mid = size.height * 0.54;
    final uw = size.width - pad * 2;
    final total = segments.fold<double>(0, (a, s) => a + s.weight);

    final bounds = <({ProfileSegmentType t, double x1})>[];
    var acc = pad;
    for (final s in segments) {
      final sw = uw * (s.weight / total);
      bounds.add((t: s.type, x1: acc + sw));
      acc += sw;
    }

    ProfileSegmentType typeAt(double x) {
      for (final b in bounds) {
        if (x <= b.x1 + 0.001) return b.t;
      }
      return bounds.last.t;
    }

    final pts = <({double x, double y, ProfileSegmentType t})>[];
    for (var x = pad; x <= size.width - pad + 0.01; x += 2.4) {
      final t = typeAt(x);
      final y = t == ProfileSegmentType.smooth
          ? mid + math.sin(x / 17) * (size.height * 0.11)
          : mid +
                math.sin(x / 5.5) * (size.height * 0.23) +
                math.sin(x / 2.1) * (size.height * 0.07);
      pts.add((x: math.min(x, size.width - pad), y: y, t: t));
    }

    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final p = pts[i];
      if (i == 0) {
        path.moveTo(p.x, p.y);
      } else {
        path.lineTo(p.x, p.y);
      }
    }

    final fillPath = Path.from(path)
      ..lineTo(size.width - pad, size.height)
      ..lineTo(pad, size.height)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            flowColor.withValues(alpha: 0.2),
            flowColor.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    ProfileSegmentType? cur;
    Path segPath = Path();
    for (final p in pts) {
      if (cur != p.t) {
        if (cur != null) {
          _strokePath(
            canvas,
            segPath,
            cur == ProfileSegmentType.smooth ? flowColor : choppyColor,
          );
        }
        segPath = Path()..moveTo(p.x, p.y);
        cur = p.t;
      } else {
        segPath.lineTo(p.x, p.y);
      }
    }
    if (cur != null) {
      _strokePath(
        canvas,
        segPath,
        cur == ProfileSegmentType.smooth ? flowColor : choppyColor,
      );
    }

    _strokePath(
      canvas,
      path,
      Colors.white.withValues(alpha: 0.5),
      width: thick,
    );
  }

  void _strokePath(Canvas canvas, Path path, Color color, {double? width}) {
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width ?? thick
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _FlowProfilePainter oldDelegate) => true;
}
