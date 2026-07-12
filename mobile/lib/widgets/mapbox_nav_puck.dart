import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../core/route_scoring.dart';
import '../theme/glide_theme.dart';
import 'nav_follow.dart';

/// Custom heading-aware navigation puck rendered as a point annotation.
class MapboxNavPuck {
  PointAnnotationManager? _manager;
  PointAnnotation? _annotation;
  Uint8List? _cachedImage;

  Future<void> attach(MapboxMap map) async {
    _manager ??= await map.annotations.createPointAnnotationManager();
  }

  Future<void> dispose() async {
    if (_annotation != null) {
      await _manager?.delete(_annotation!);
      _annotation = null;
    }
  }

  Future<void> update({
    required FollowState follow,
    required GlideColors colors,
    required bool headingUp,
  }) async {
    final manager = _manager;
    if (manager == null) return;

    _cachedImage ??= await _buildPuckImage(colors);
    final point = Point(coordinates: Position(follow.lng, follow.lat));
    final rotation = headingUp ? 0.0 : follow.heading;

    if (_annotation == null) {
      _annotation = await manager.create(
        PointAnnotationOptions(
          geometry: point,
          image: _cachedImage,
          iconSize: 1.35,
          iconRotate: rotation,
          iconAnchor: IconAnchor.CENTER,
        ),
      );
      return;
    }

    _annotation!
      ..geometry = point
      ..iconRotate = rotation;
    await manager.update(_annotation!);
  }

  Future<Uint8List> _buildPuckImage(GlideColors colors) async {
    const size = 96.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final center = Offset(size / 2, size / 2);

    // Soft halo
    final halo = Paint()
      ..color = colors.flow.withValues(alpha: 0.22)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    canvas.drawCircle(center, 36, halo);

    // Body
    canvas.drawCircle(
      center,
      30,
      Paint()
        ..color = colors.reward
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      center,
      30,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5,
    );

    // Chevron pointing up (map bearing handles rotation in birds-eye mode)
    final chevron = Path()
      ..moveTo(center.dx, center.dy - 16)
      ..lineTo(center.dx + 12, center.dy + 10)
      ..lineTo(center.dx, center.dy + 3)
      ..lineTo(center.dx - 12, center.dy + 10)
      ..close();
    canvas.drawPath(chevron, Paint()..color = Colors.white);

    final picture = recorder.endRecording();
    final image = await picture.toImage(size.toInt(), size.toInt());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  }
}

class MapboxDestinationMarker {
  CircleAnnotationManager? _manager;
  CircleAnnotation? _annotation;

  Future<void> attach(MapboxMap map) async {
    _manager ??= await map.annotations.createCircleAnnotationManager();
  }

  Future<void> update(LatLng? destination, GlideColors colors) async {
    final manager = _manager;
    if (manager == null) return;

    if (destination == null) {
      if (_annotation != null) {
        await manager.delete(_annotation!);
        _annotation = null;
      }
      return;
    }

    final point = Point(
      coordinates: Position(destination.lng, destination.lat),
    );

    if (_annotation == null) {
      _annotation = await manager.create(
        CircleAnnotationOptions(
          geometry: point,
          circleRadius: 7,
          circleColor: colors.flow.toARGB32(),
          circleStrokeColor: Colors.white.toARGB32(),
          circleStrokeWidth: 3,
        ),
      );
      return;
    }

    _annotation!.geometry = point;
    await manager.update(_annotation!);
  }
}
