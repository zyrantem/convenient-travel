import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;

import '../core/route_scoring.dart';
import '../theme/glide_theme.dart';

/// Animated highlight streaks drawn over the route polyline inside [FlutterMap].
class FlowingRouteLayer extends StatelessWidget {
  final ScoredRoute? route;
  final int traveledThrough;
  final LatLng? flowOrigin;
  final Animation<double> flowAnimation;
  final GlideColors colors;

  const FlowingRouteLayer({
    super.key,
    required this.route,
    required this.traveledThrough,
    this.flowOrigin,
    required this.flowAnimation,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final route = this.route;
    if (route == null || route.pts.length < 2) {
      return const SizedBox.shrink();
    }

    return AnimatedBuilder(
      animation: flowAnimation,
      builder: (context, _) {
        final camera = MapCamera.of(context);
        return MobileLayerTransformer(
          child: CustomPaint(
            painter: _FlowingRoutePainter(
              camera: camera,
              route: route,
              traveledThrough: traveledThrough,
              flowOrigin: flowOrigin,
              flowPhase: flowAnimation.value,
              colors: colors,
            ),
            size: Size(camera.size.x, camera.size.y),
            isComplex: true,
          ),
        );
      },
    );
  }
}

class _FlowingRoutePainter extends CustomPainter {
  final MapCamera camera;
  final ScoredRoute route;
  final int traveledThrough;
  final LatLng? flowOrigin;
  final double flowPhase;
  final GlideColors colors;

  _FlowingRoutePainter({
    required this.camera,
    required this.route,
    required this.traveledThrough,
    this.flowOrigin,
    required this.flowPhase,
    required this.colors,
  });

  List<LatLng> _activePoints() {
    final split = traveledThrough.clamp(0, route.pts.length - 1);
    if (flowOrigin != null) {
      final ahead = route.pts.sublist(math.min(split + 1, route.pts.length));
      if (ahead.isEmpty) return [flowOrigin!];
      return [flowOrigin!, ...ahead];
    }
    return route.pts.sublist(split);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final activePts = _activePoints();
    if (activePts.length < 2) return;

    final offsets = activePts
        .map((p) => camera.getOffsetFromOrigin(ll.LatLng(p.lat, p.lng)))
        .toList();

    final path = Path();
    path.moveTo(offsets.first.dx, offsets.first.dy);
    for (var i = 1; i < offsets.length; i++) {
      path.lineTo(offsets[i].dx, offsets[i].dy);
    }

    final breathe = 0.5 + 0.5 * math.sin(flowPhase * math.pi * 2);

    canvas.drawPath(
      path,
      Paint()
        ..color = colors.flow.withValues(alpha: 0.08 + 0.05 * breathe)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 24
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );

    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(
          offsets.first,
          offsets.last,
          [
            colors.flow.withValues(alpha: 0.35),
            colors.flow2.withValues(alpha: 0.55),
            colors.flow.withValues(alpha: 0.35),
          ],
          [0, 0.5, 1],
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5 + breathe
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    _paintFlowStreaks(
      canvas,
      path,
      color: Colors.white.withValues(alpha: 0.55),
      dashLength: 22,
      gapLength: 34,
      strokeWidth: 3.2,
      speed: 1,
      forward: flowOrigin == null,
    );
    _paintFlowStreaks(
      canvas,
      path,
      color: colors.flow2.withValues(alpha: 0.75),
      dashLength: 14,
      gapLength: 48,
      strokeWidth: 2,
      speed: 1.35,
      forward: flowOrigin == null,
    );
    _paintFlowStreaks(
      canvas,
      path,
      color: Colors.white.withValues(alpha: 0.28),
      dashLength: 8,
      gapLength: 56,
      strokeWidth: 1.4,
      speed: 0.7,
      forward: flowOrigin == null,
    );
  }

  void _paintFlowStreaks(
    Canvas canvas,
    Path path, {
    required Color color,
    required double dashLength,
    required double gapLength,
    required double strokeWidth,
    required double speed,
    required bool forward,
  }) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final cycle = dashLength + gapLength;
    final direction = forward ? 1.0 : -1.0;
    final scroll = flowPhase * cycle * 2.4 * speed * direction;

    for (final metric in path.computeMetrics()) {
      var distance = -scroll % cycle;
      while (distance < metric.length + cycle) {
        if (distance >= 0) {
          final end = math.min(distance + dashLength, metric.length);
          if (end > distance) {
            canvas.drawPath(metric.extractPath(distance, end), paint);
          }
        }
        distance += cycle;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FlowingRoutePainter oldDelegate) {
    return oldDelegate.flowPhase != flowPhase ||
        oldDelegate.traveledThrough != traveledThrough ||
        oldDelegate.flowOrigin != flowOrigin ||
        oldDelegate.route != route ||
        oldDelegate.camera != camera;
  }
}
