import 'dart:convert';

import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../core/route_scoring.dart';
import '../theme/glide_theme.dart';
import 'calm_signal_marker_art.dart';
class MapboxCalmSignalMarkers {
  static const _sourceId = 'glide-calm-signals';
  static const _layerId = 'glide-calm-signals-layer';

  MapboxMap? _map;
  bool _installed = false;

  Future<void> attach(MapboxMap map, GlideColors colors) async {
    _map = map;
    if (_installed) return;
    await _registerImages(colors);
    await _install();
    _installed = true;
  }

  Future<void> update({
    required List<CalmSignalEvent> events,
  }) async {
    final map = _map;
    if (map == null || !_installed) return;

    final features = [
      for (final event in events)
        {
          'type': 'Feature',
          'properties': {'kind': event.kind.name},
          'geometry': {
            'type': 'Point',
            'coordinates': [event.lng, event.lat],
          },
        },
    ];

    await _setSource(_featureCollection(features));
  }

  Future<void> _registerImages(GlideColors colors) async {
    final style = _map!.style;
    for (final kind in CalmSignalKind.values) {
      final bytes = await rasterizeCalmSignalMarker(kind, colors);
      await style.addStyleImage(
        mapboxCalmSignalImageId(kind),
        1.0,
        MbxImage(
          width: calmSignalMarkerRasterSize,
          height: calmSignalMarkerRasterSize,
          data: bytes,
        ),
        false,
        [],
        [],
        null,
      );
    }
  }

  Future<void> _install() async {
    final style = _map!.style;
    const empty = '{"type":"FeatureCollection","features":[]}';

    await style.addSource(GeoJsonSource(id: _sourceId, data: empty));

    await style.addLayer(
      SymbolLayer(
        id: _layerId,
        sourceId: _sourceId,
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        iconAnchor: IconAnchor.BOTTOM,
        iconSize: 0.62,
        iconImageExpression: [
          'match',
          ['get', 'kind'],
          'light',
          mapboxCalmSignalImageId(CalmSignalKind.light),
          'stop',
          mapboxCalmSignalImageId(CalmSignalKind.stop),
          'bump',
          mapboxCalmSignalImageId(CalmSignalKind.bump),
          mapboxCalmSignalImageId(CalmSignalKind.light),
        ],
      ),
    );
  }

  Future<void> _setSource(String geoJson) async {
    final source = await _map!.style.getSource(_sourceId);
    if (source is! GeoJsonSource) return;
    await source.updateGeoJSON(geoJson);
  }

  String _featureCollection(List<Map<String, dynamic>> features) => jsonEncode({
        'type': 'FeatureCollection',
        'features': features,
      });
}
