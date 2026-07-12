import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../core/route_scoring.dart';
import '../theme/glide_theme.dart';
import 'mapbox_calm_signal_markers.dart';
import 'mapbox_nav_puck.dart';
import 'mapbox_route_renderer.dart';
import 'mapbox_style.dart';

/// Static birds-eye map for route preview — fits the full route in view.
class MapboxPreviewMapWidget extends StatefulWidget {
  final ScoredRoute? route;

  const MapboxPreviewMapWidget({super.key, required this.route});

  @override
  State<MapboxPreviewMapWidget> createState() => _MapboxPreviewMapWidgetState();
}

class _MapboxPreviewMapWidgetState extends State<MapboxPreviewMapWidget> {
  MapboxMap? _mapboxMap;
  final MapboxRouteRenderer _routeRenderer = MapboxRouteRenderer();
  final MapboxCalmSignalMarkers _calmSignals = MapboxCalmSignalMarkers();
  final MapboxDestinationMarker _destination = MapboxDestinationMarker();
  bool _styleReady = false;

  GlideColors get _colors => GlideTheme.of(context);

  Future<void> _onMapCreated(MapboxMap mapboxMap) async {
    _mapboxMap = mapboxMap;
    await mapboxMap.gestures.updateSettings(
      GesturesSettings(
        scrollEnabled: true,
        pinchToZoomEnabled: true,
        rotateEnabled: false,
        pitchEnabled: false,
        doubleTapToZoomInEnabled: true,
        doubleTouchToZoomOutEnabled: true,
      ),
    );
  }

  Future<void> _onStyleLoaded(StyleLoadedEventData _) async {
    final map = _mapboxMap;
    if (map == null) return;

    await _routeRenderer.attach(map, _colors);
    await _calmSignals.attach(map, _colors);
    await _destination.attach(map);

    if (!mounted) return;
    setState(() => _styleReady = true);
    await _syncOverlays();
    await _fitRoute();
  }

  Future<void> _syncOverlays() async {
    if (!_styleReady) return;
    await _routeRenderer.update(
      route: widget.route,
      traveledThrough: 0,
      drivenPath: const [],
      colors: _colors,
    );
    await _calmSignals.update(
      events: widget.route?.calmSignalEvents ?? const [],
    );
    final dest = widget.route?.pts.isNotEmpty == true
        ? widget.route!.pts.last
        : null;
    await _destination.update(dest, _colors);
  }

  Future<void> _fitRoute() async {
    final map = _mapboxMap;
    final pts = widget.route?.pts ?? [];
    if (map == null || pts.length < 2) return;

    var minLat = pts.first.lat;
    var maxLat = pts.first.lat;
    var minLng = pts.first.lng;
    var maxLng = pts.first.lng;
    for (final p in pts) {
      minLat = minLat < p.lat ? minLat : p.lat;
      maxLat = maxLat > p.lat ? maxLat : p.lat;
      minLng = minLng < p.lng ? minLng : p.lng;
      maxLng = maxLng > p.lng ? maxLng : p.lng;
    }

    final bounds = CoordinateBounds(
      southwest: Point(coordinates: Position(minLng, minLat)),
      northeast: Point(coordinates: Position(maxLng, maxLat)),
      infiniteBounds: false,
    );

    final camera = await map.cameraForCoordinateBounds(
      bounds,
      MbxEdgeInsets(top: 48, left: 48, bottom: 48, right: 48),
      0,
      0,
      null,
      null,
    );
    await map.setCamera(camera);
  }

  @override
  void didUpdateWidget(MapboxPreviewMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.route != widget.route && _styleReady) {
      _syncOverlays();
      _fitRoute();
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pts = widget.route?.pts ?? [];
    final initial = pts.isNotEmpty
        ? Point(coordinates: Position(pts.first.lng, pts.first.lat))
        : Point(coordinates: Position(17.0385, 51.1079));
    final styleUri = GlideMapboxStyles.navigationStyle(
      Theme.of(context).brightness,
    );

    return MapWidget(
      key: ValueKey('glide-mapbox-preview-$styleUri'),
      styleUri: styleUri,
      textureView: true,
      cameraOptions: CameraOptions(center: initial, zoom: 13, pitch: 0),
      onMapCreated: _onMapCreated,
      onStyleLoadedListener: _onStyleLoaded,
    );
  }
}
