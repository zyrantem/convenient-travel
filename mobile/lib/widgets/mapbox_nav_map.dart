import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../core/geo.dart';
import '../core/route_scoring.dart';
import '../theme/glide_theme.dart';
import 'mapbox_calm_signal_markers.dart';
import 'mapbox_nav_puck.dart';
import 'mapbox_route_renderer.dart';
import 'mapbox_style.dart';
import 'nav_follow.dart';

const _thirdPersonPitch = 58.0;
const _birdsEyePitch = 0.0;
const _navZoom = 17.8;
const _thirdPersonForwardBias = 0.32;
const _puckBottomBias = 0.22;

class MapboxNavMapWidget extends StatefulWidget {
  final ScoredRoute? route;
  final FollowState? follow;
  final List<LatLng> drivenPath;

  const MapboxNavMapWidget({
    super.key,
    required this.route,
    this.follow,
    this.drivenPath = const [],
  });

  @override
  State<MapboxNavMapWidget> createState() => _MapboxNavMapWidgetState();
}

class _MapboxNavMapWidgetState extends State<MapboxNavMapWidget>
    with TickerProviderStateMixin {
  MapboxMap? _mapboxMap;
  late final NavFollowEngine _followEngine;
  final MapboxRouteRenderer _routeRenderer = MapboxRouteRenderer();
  final MapboxCalmSignalMarkers _calmSignals = MapboxCalmSignalMarkers();
  final MapboxNavPuck _navPuck = MapboxNavPuck();
  final MapboxDestinationMarker _destination = MapboxDestinationMarker();

  bool _styleReady = false;
  bool _autoFollow = true;
  NavCameraMode _cameraMode = NavCameraMode.thirdPerson;
  double _lastBearing = 0;
  double _viewportHeight = 0;

  @override
  void initState() {
    super.initState();
    _followEngine = NavFollowEngine(this);
    _followEngine.display.addListener(_onDisplayFollowChanged);
    _syncFollowBinding();
  }

  @override
  void dispose() {
    _followEngine.display.removeListener(_onDisplayFollowChanged);
    _followEngine.dispose();
    _navPuck.dispose();
    super.dispose();
  }

  void _onDisplayFollowChanged() {
    _updateOverlays();
    if (_autoFollow) {
      _applyCamera(_followEngine.display.value);
    }
  }

  GlideColors get _colors => GlideTheme.of(context);

  Future<void> _syncFollowBinding() async {
    final pts = widget.route?.pts ?? [];
    _followEngine.setRoutePoints(pts);
    _followEngine.bindFollow(
      widget.follow,
      smooth: _autoFollow && widget.follow != null,
    );
    if (_styleReady) {
      await _syncRouteOverlay();
      await _updateOverlays();
      if (_autoFollow) {
        _applyCamera(_followEngine.display.value ?? widget.follow);
      }
    }
  }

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
    await _navPuck.attach(map);
    await _destination.attach(map);

    if (!mounted) return;
    setState(() => _styleReady = true);
    await _syncFollowBinding();
  }

  Future<void> _syncRouteOverlay() async {
    await _routeRenderer.update(
      route: widget.route,
      traveledThrough: widget.follow?.routeIndex ?? 0,
      drivenPath: widget.drivenPath,
      colors: _colors,
    );
    await _calmSignals.update(
      events: widget.route?.calmSignalEvents ?? const [],
    );
  }

  Future<void> _updateOverlays() async {
    if (!_styleReady) return;
    final follow = _followEngine.display.value ?? widget.follow;
    if (follow != null) {
      await _navPuck.update(
        follow: follow,
        colors: _colors,
        headingUp: _cameraMode == NavCameraMode.thirdPerson,
      );
    }
    final dest = widget.route?.pts.isNotEmpty == true
        ? widget.route!.pts.last
        : null;
    await _destination.update(dest, _colors);
  }

  void _applyCamera(FollowState? follow) {
    final map = _mapboxMap;
    if (map == null || follow == null) return;

    final pitch = _cameraMode == NavCameraMode.thirdPerson
        ? _thirdPersonPitch
        : _birdsEyePitch;
    final bearing = follow.heading;
    final smooth = _lastBearing + ((bearing - _lastBearing + 540) % 360) - 180;
    _lastBearing = smooth;

    final car = LatLng(lat: follow.lat, lng: follow.lng);
    final center = _cameraMode == NavCameraMode.thirdPerson && _viewportHeight > 0
        ? offsetByHeading(
            car,
            metersPerPixel(follow.lat, _navZoom) *
                _viewportHeight *
                _thirdPersonForwardBias,
            smooth,
          )
        : car;

    map.setCamera(
      CameraOptions(
        center: Point(coordinates: Position(center.lng, center.lat)),
        zoom: _navZoom,
        bearing: smooth,
        pitch: pitch,
        padding: MbxEdgeInsets(
          top: 0,
          left: 0,
          right: 0,
          bottom: _viewportHeight > 0 ? _viewportHeight * _puckBottomBias : 0,
        ),
      ),
    );
  }

  void _syncViewportHeight(double viewportHeight) {
    if (_viewportHeight == viewportHeight) return;
    _viewportHeight = viewportHeight;

    if (_autoFollow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _applyCamera(_followEngine.display.value ?? widget.follow);
      });
    }
  }

  void _onUserGesture() {
    if (!_autoFollow) return;
    setState(() {
      _autoFollow = false;
      _followEngine.bindFollow(widget.follow, smooth: false);
    });
  }

  void _resumeFollow() {
    setState(() {
      _autoFollow = true;
      _syncFollowBinding();
    });
  }

  void _toggleCameraMode() {
    setState(() {
      _cameraMode = _cameraMode == NavCameraMode.birdsEye
          ? NavCameraMode.thirdPerson
          : NavCameraMode.birdsEye;
    });
    _updateOverlays();
    _applyCamera(_followEngine.display.value ?? widget.follow);
  }

  @override
  void didUpdateWidget(MapboxNavMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    final routeChanged = oldWidget.route != widget.route;
    final followChanged = _followEngine.followAnchorChanged(
      oldWidget.follow,
      widget.follow,
    );
    final drivenChanged = oldWidget.drivenPath != widget.drivenPath;

    if (routeChanged) {
      _lastBearing = 0;
      _followEngine.reset();
    }

    if (routeChanged || followChanged) {
      _syncFollowBinding();
    }

    if (_styleReady && (routeChanged || followChanged || drivenChanged)) {
      _syncRouteOverlay();
    }
    if (_styleReady && drivenChanged && !routeChanged && !followChanged) {
      _syncRouteOverlay();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _colors;
    final pts = widget.route?.pts ?? [];
    final initial = pts.isNotEmpty
        ? Point(coordinates: Position(pts.first.lng, pts.first.lat))
        : Point(coordinates: Position(17.0385, 51.1079));
    final styleUri = GlideMapboxStyles.navigationStyle(
      Theme.of(context).brightness,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        _syncViewportHeight(constraints.maxHeight);

        return Stack(
          children: [
            MapWidget(
              key: ValueKey('glide-mapbox-nav-$styleUri'),
              styleUri: styleUri,
              textureView: true,
              cameraOptions: CameraOptions(
                center: initial,
                zoom: 14,
                pitch: _thirdPersonPitch,
              ),
              onMapCreated: _onMapCreated,
              onStyleLoadedListener: _onStyleLoaded,
              onScrollListener: (_) => _onUserGesture(),
              onZoomListener: (_) => _onUserGesture(),
            ),
            Positioned(
              right: 12,
              bottom: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (!_autoFollow) ...[
                    _MapIconButton(
                      icon: Icons.my_location_rounded,
                      onPressed: _resumeFollow,
                      color: c.flow,
                    ),
                    const SizedBox(height: 10),
                  ],
                  _MapIconButton(
                    icon: _cameraMode == NavCameraMode.birdsEye
                        ? Icons.map_rounded
                        : Icons.navigation_rounded,
                    onPressed: _toggleCameraMode,
                    color: c.card,
                    foreground: c.ink,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MapIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final Color color;
  final Color? foreground;

  const _MapIconButton({
    required this.icon,
    required this.onPressed,
    required this.color,
    this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.96),
      elevation: 4,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(
            icon,
            size: 22,
            color: foreground ?? Colors.white,
          ),
        ),
      ),
    );
  }
}
