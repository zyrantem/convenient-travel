import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../core/route_scoring.dart';
import '../theme/glide_theme.dart';

/// Style-layer route overlay with Glide river styling and congestion colors.
class MapboxRouteRenderer {
  static const _srcTraveled = 'glide-route-traveled';
  static const _srcAhead = 'glide-route-ahead';

  MapboxMap? _map;
  bool _installed = false;

  Future<void> attach(MapboxMap map, GlideColors colors) async {
    _map = map;
    if (_installed) return;
    await _install(colors);
    _installed = true;
  }

  Future<void> update({
    required ScoredRoute? route,
    required int traveledThrough,
    required List<LatLng> drivenPath,
    required GlideColors colors,
  }) async {
    final map = _map;
    if (map == null || !_installed || route == null || route.pts.length < 2) {
      return;
    }

    final split = traveledThrough.clamp(0, route.pts.length - 1);
    final traveledPts = route.pts.sublist(0, split + 1);
    final aheadFeatures = _aheadFeatures(route, split);

    await _setSource(_srcTraveled, _featureCollection([
      if (traveledPts.length >= 2) _lineFeature(traveledPts),
    ]));
    await _setSource(_srcAhead, _featureCollection(aheadFeatures));
  }

  Future<void> _install(GlideColors colors) async {
    final style = _map!.style;
    const empty = '{"type":"FeatureCollection","features":[]}';

    await style.addSource(GeoJsonSource(id: _srcTraveled, data: empty));
    await style.addSource(GeoJsonSource(id: _srcAhead, data: empty));

    await style.addLayer(
      LineLayer(
        id: 'glide-traveled-line',
        sourceId: _srcTraveled,
        lineWidth: 10,
        lineColor: colors.flow.withValues(alpha: 0.28).toARGB32(),
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
      ),
    );

    await style.addLayer(
      LineLayer(
        id: 'glide-ahead-glow',
        sourceId: _srcAhead,
        lineWidth: 22,
        lineColor: colors.flow.withValues(alpha: 0.16).toARGB32(),
        lineBlur: 4,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
      ),
    );

    await style.addLayer(
      LineLayer(
        id: 'glide-ahead-casing',
        sourceId: _srcAhead,
        lineWidth: 15,
        lineColor: Colors.white.toARGB32(),
        lineOpacity: 0.94,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
      ),
    );

    await style.addLayer(
      LineLayer(
        id: 'glide-ahead-segments',
        sourceId: _srcAhead,
        lineWidth: 9,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
        lineColorExpression: [
          'match',
          ['get', 'band'],
          'slow',
          _rgba(colors.choppy),
          'trafficJam',
          _rgba(colors.hazard),
          _rgba(colors.flow),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _aheadFeatures(ScoredRoute route, int split) {
    final pts = route.pts;
    final features = <Map<String, dynamic>>[];
    var drewSegments = false;

    for (final iv in route.intervals) {
      final start = math.max(iv.startPolylinePointIndex ?? 0, split);
      final end = math.min(iv.endPolylinePointIndex, pts.length - 1);
      if (end <= start) continue;
      final seg = pts.sublist(start, end + 1);
      if (seg.length < 2) continue;
      drewSegments = true;
      features.add(_lineFeature(seg, band: _bandName(iv.speed)));
    }

    if (!drewSegments) {
      final ahead = pts.sublist(split);
      if (ahead.length >= 2) {
        features.add(_lineFeature(ahead, band: 'normal'));
      }
    }

    return features;
  }

  String _bandName(SpeedBand band) => switch (band) {
        SpeedBand.slow => 'slow',
        SpeedBand.trafficJam => 'trafficJam',
        SpeedBand.normal => 'normal',
      };

  List<Object> _rgba(Color color) => [
        'rgba',
        (color.r * 255).round(),
        (color.g * 255).round(),
        (color.b * 255).round(),
        color.a,
      ];

  Map<String, dynamic> _lineFeature(List<LatLng> pts, {String band = 'normal'}) {
    return {
      'type': 'Feature',
      'properties': {'band': band},
      'geometry': {
        'type': 'LineString',
        'coordinates': pts.map((p) => [p.lng, p.lat]).toList(),
      },
    };
  }

  String _featureCollection(List<Map<String, dynamic>> features) => jsonEncode({
        'type': 'FeatureCollection',
        'features': features,
      });

  Future<void> _setSource(String id, String geoJson) async {
    final source = await _map!.style.getSource(id);
    if (source is GeoJsonSource) {
      await source.updateGeoJSON(geoJson);
    }
  }
}
