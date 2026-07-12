import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;

import '../core/geo.dart';
import '../core/route_scoring.dart';
import '../theme/glide_theme.dart';
import 'calm_signal_map_markers.dart';
import 'congestion_legend.dart';
import 'flowing_route_overlay.dart';
import 'nav_follow.dart';

export 'nav_follow.dart';

const _tileUrl =
    'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png';
const _wroclaw = ll.LatLng(51.1079, 17.0385);
const _mapInteraction = InteractionOptions(
  flags:
      InteractiveFlag.drag |
      InteractiveFlag.pinchZoom |
      InteractiveFlag.doubleTapZoom,
);

const _distance = ll.Distance();
const _thirdPersonTiltRadians = 0.58;
const _thirdPersonPerspective = 0.0011;
const _thirdPersonScale = 1.16;
const _thirdPersonForwardBias = 0.32;

Color _segmentColor(SpeedBand speed, GlideColors c) {
  switch (speed) {
    case SpeedBand.slow:
      return c.choppy;
    case SpeedBand.trafficJam:
      return c.hazard;
    default:
      return c.flow;
  }
}

List<ll.LatLng> _toMapPoints(List<LatLng> pts) =>
    pts.map((p) => ll.LatLng(p.lat, p.lng)).toList();

class NavMapWidget extends StatefulWidget {
  final ScoredRoute? route;
  final FollowState? follow;
  final List<LatLng> drivenPath;
  final bool drivingMode;
  final bool showLegend;

  const NavMapWidget({
    super.key,
    required this.route,
    this.follow,
    this.drivenPath = const [],
    this.drivingMode = false,
    this.showLegend = false,
  });

  @override
  State<NavMapWidget> createState() => _NavMapWidgetState();
}

class _NavMapWidgetState extends State<NavMapWidget>
    with TickerProviderStateMixin {
  static const _maxSpeedMps = 55.0;

  final _mapController = MapController();
  late final AnimationController _flowController;
  final ValueNotifier<FollowState?> _followDisplay =
      ValueNotifier<FollowState?>(null);
  Ticker? _followTicker;

  bool _autoFollow = true;
  NavCameraMode _cameraMode = NavCameraMode.birdsEye;
  double _lastBearing = 0;
  Size _viewportSize = Size.zero;

  FollowState? _displayFollow;
  bool _extrapolateOnRoute = true;
  double _anchorDistance = 0;
  double _anchorLat = 0;
  double _anchorLng = 0;
  double _anchorSpeed = 0;
  double _displayHeading = 0;
  double _prevAnchorDistance = 0;
  DateTime? _anchorTime;
  LatLng? _prevGpsPoint;
  DateTime? _prevGpsTime;

  FollowState? get _effectiveFollow => _displayFollow ?? widget.follow;

  int get _gpsRouteIndex => widget.follow?.routeIndex ?? 0;

  bool get _needsFlowAnimation =>
      !widget.drivingMode && (widget.route?.pts.length ?? 0) >= 2;

  bool get _needsMarkerPulse =>
      !widget.drivingMode && (widget.drivingMode || widget.follow != null);

  bool get _shouldSmoothFollow =>
      widget.drivingMode && widget.follow != null && _autoFollow;

  @override
  void initState() {
    super.initState();
    if (widget.drivingMode) {
      _cameraMode = NavCameraMode.thirdPerson;
    }
    _flowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    _syncDecorAnimation();
    _syncFollowTicker();
    if (widget.follow != null) {
      _onGpsAnchor(widget.follow!);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleFitRoute());
  }

  @override
  void dispose() {
    _followTicker?.dispose();
    _followDisplay.dispose();
    _flowController.dispose();
    super.dispose();
  }

  void _syncDecorAnimation() {
    if (_needsFlowAnimation || _needsMarkerPulse) {
      if (!_flowController.isAnimating) {
        _flowController.repeat();
      }
    } else {
      _flowController.stop();
    }
  }

  void _syncFollowTicker() {
    if (_shouldSmoothFollow) {
      _followTicker ??= createTicker(_onFollowTick);
      if (!_followTicker!.isActive) {
        _followTicker!.start();
      }
    } else {
      _followTicker?.stop();
    }
  }

  void _resetFollowAnchor() {
    _displayFollow = null;
    _extrapolateOnRoute = true;
    _anchorDistance = 0;
    _anchorLat = 0;
    _anchorLng = 0;
    _anchorSpeed = 0;
    _displayHeading = 0;
    _prevAnchorDistance = 0;
    _anchorTime = null;
    _prevGpsPoint = null;
    _prevGpsTime = null;
    _followDisplay.value = widget.follow;
  }

  double _resolveSpeed({
    required double measuredMps,
    required double? gpsSpeedMps,
  }) {
    var speed = measuredMps;
    if (gpsSpeedMps != null && gpsSpeedMps > 0) {
      if (speed <= 0) {
        speed = gpsSpeedMps;
      } else {
        speed = speed * 0.65 + gpsSpeedMps * 0.35;
      }
    }
    return speed.clamp(0.0, _maxSpeedMps);
  }

  void _onGpsAnchor(FollowState follow) {
    final route = widget.route;
    final now = DateTime.now();
    _extrapolateOnRoute =
        follow.extrapolateOnRoute && route != null && route.pts.length >= 2;
    _displayHeading = follow.heading;

    if (_extrapolateOnRoute) {
      final snap = snapToRoute(
        LatLng(lat: follow.lat, lng: follow.lng),
        route!.pts,
      );
      final newDistance = snap.distanceAlongRoute;

      if (_prevGpsTime != null) {
        final dt = now.difference(_prevGpsTime!).inMilliseconds / 1000.0;
        if (dt > 0.04) {
          var delta = newDistance - _prevAnchorDistance;
          if (delta < -20) delta = 0;
          final measured = delta / dt;
          _anchorSpeed = _resolveSpeed(
            measuredMps: measured,
            gpsSpeedMps: follow.speedMps,
          );
        }
      } else if (follow.speedMps != null && follow.speedMps! > 0) {
        _anchorSpeed = follow.speedMps!.clamp(0.0, _maxSpeedMps);
      }

      _anchorDistance = newDistance;
      _prevAnchorDistance = newDistance;
    } else {
      final point = LatLng(lat: follow.lat, lng: follow.lng);
      if (_prevGpsPoint != null && _prevGpsTime != null) {
        final dt = now.difference(_prevGpsTime!).inMilliseconds / 1000.0;
        if (dt > 0.04) {
          final measured = haversine(_prevGpsPoint!, point) / dt;
          _anchorSpeed = _resolveSpeed(
            measuredMps: measured,
            gpsSpeedMps: follow.speedMps,
          );
        }
      } else if (follow.speedMps != null && follow.speedMps! > 0) {
        _anchorSpeed = follow.speedMps!.clamp(0.0, _maxSpeedMps);
      }
      _anchorLat = follow.lat;
      _anchorLng = follow.lng;
      _prevGpsPoint = point;
    }

    _anchorTime = now;
    _prevGpsTime = now;
    _displayFollow = follow;
    _followDisplay.value = follow;
  }

  ll.LatLng _offsetGps(double lat, double lng, double meters, double heading) {
    return _distance.offset(ll.LatLng(lat, lng), meters, heading);
  }

  void _onFollowTick(Duration _) {
    if (!mounted || !_shouldSmoothFollow) return;

    final gps = widget.follow!;
    final route = widget.route;
    final anchorTime = _anchorTime;

    if (anchorTime == null) {
      _displayFollow = gps;
      _followDisplay.value = gps;
      _applyCameraFollow(gps);
      return;
    }

    final elapsed =
        DateTime.now().difference(anchorTime).inMilliseconds / 1000.0;

    FollowState next;
    if (_extrapolateOnRoute && route != null && route.pts.length >= 2) {
      final projected = _anchorDistance + _anchorSpeed * elapsed;
      final along = pointAtDistanceAlongRoute(route.pts, projected);
      _displayHeading = smoothHeading(_displayHeading, along.heading, 0.18);
      next = FollowState(
        lat: along.point.lat,
        lng: along.point.lng,
        heading: _displayHeading,
        routeIndex: along.index,
        speedMps: _anchorSpeed,
        extrapolateOnRoute: true,
      );
    } else {
      final offset = _offsetGps(
        _anchorLat,
        _anchorLng,
        _anchorSpeed * elapsed,
        _displayHeading,
      );
      next = FollowState(
        lat: offset.latitude,
        lng: offset.longitude,
        heading: _displayHeading,
        routeIndex: gps.routeIndex,
        speedMps: _anchorSpeed,
        extrapolateOnRoute: false,
      );
    }

    _displayFollow = next;
    _followDisplay.value = next;
    _applyCameraFollow(next);
  }

  /// Seamless 0 to 1 to 0 loop. sin(2pi * t) matches at both ends, so there is no flash on repeat.
  double get _breathe =>
      0.5 + 0.5 * math.sin(_flowController.value * math.pi * 2);

  bool _followAnchorChanged(FollowState? previous, FollowState? next) {
    if (previous == null || next == null) return previous != next;
    return !next.sameAnchorAs(previous);
  }

  @override
  void didUpdateWidget(NavMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final routeChanged = oldWidget.route != widget.route;
    final followAnchorChanged = _followAnchorChanged(
      oldWidget.follow,
      widget.follow,
    );
    final followLost = oldWidget.follow != null && widget.follow == null;
    final followGained = oldWidget.follow == null && widget.follow != null;

    _syncDecorAnimation();
    _syncFollowTicker();

    if (routeChanged) {
      _lastBearing = 0;
      _resetFollowAnchor();
      WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleFitRoute());
    }
    if (followGained || followAnchorChanged) {
      if (widget.follow != null) {
        _onGpsAnchor(widget.follow!);
      }
    } else if (followLost) {
      _resetFollowAnchor();
    }
    if (!_shouldSmoothFollow &&
        (followGained ||
            followAnchorChanged ||
            (widget.drivingMode && widget.follow != null && _autoFollow))) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _applyCameraFollow());
    }
  }

  void _onMapReady() {
    _scheduleFitRoute();
    _applyCameraFollow();
  }

  void _onPositionChanged(MapCamera position, bool hasGesture) {
    if (hasGesture) _onUserGesture();
  }

  void _scheduleFitRoute() {
    if (!mounted) return;
    _fitRoute();
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) _fitRoute();
    });
  }

  void _fitRoute() {
    final pts = widget.route?.pts ?? [];
    if (pts.length < 2) return;
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: _boundsForRoute(pts),
        padding: const EdgeInsets.all(48),
      ),
    );
  }

  double _metersPerPixel(double lat, double zoom) =>
      156543.03392 * math.cos(lat * math.pi / 180) / math.pow(2, zoom);

  ll.LatLng _followCenter(FollowState follow, double zoom) {
    final car = ll.LatLng(follow.lat, follow.lng);
    if (_cameraMode != NavCameraMode.thirdPerson || _viewportSize.height <= 0) {
      return car;
    }
    final forwardMeters =
        _metersPerPixel(follow.lat, zoom) *
        _viewportSize.height *
        _thirdPersonForwardBias;
    return _distance.offset(car, forwardMeters, follow.heading);
  }

  Matrix4 _thirdPersonTransform() {
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, _thirdPersonPerspective);
    matrix.multiply(Matrix4.translationValues(0, 56, 0));
    matrix.multiply(Matrix4.diagonal3Values(
      _thirdPersonScale,
      _thirdPersonScale,
      1,
    ));
    matrix.multiply(Matrix4.rotationX(_thirdPersonTiltRadians));
    return matrix;
  }

  void _applyCameraFollow([FollowState? followOverride]) {
    if (!_autoFollow) return;

    final follow = followOverride ?? _effectiveFollow;
    if (follow == null) {
      if (widget.drivingMode && _cameraMode == NavCameraMode.thirdPerson) {
        _mapController.rotate(0);
      }
      return;
    }

    final zoom = widget.drivingMode
        ? (_cameraMode == NavCameraMode.thirdPerson
            ? (follow.routeIndex > 0 ? 18.5 : 17.5)
            : (follow.routeIndex > 0 ? 18.0 : 17.0))
        : (follow.routeIndex > 0 ? 17.0 : 16.0);
    final target = _followCenter(follow, zoom);

    if (widget.drivingMode && _cameraMode == NavCameraMode.thirdPerson) {
      final bearing = follow.heading;
      final smooth =
          _lastBearing + ((bearing - _lastBearing + 540) % 360) - 180;
      _lastBearing = smooth;
      _mapController.rotate(smooth);
    } else {
      _mapController.rotate(0);
    }

    _mapController.move(target, zoom);
  }

  void _onUserGesture() {
    if (!_autoFollow) return;
    setState(() {
      _autoFollow = false;
      _syncFollowTicker();
    });
  }

  void _resumeFollow() {
    setState(() {
      _autoFollow = true;
      _syncFollowTicker();
    });
    if (widget.follow != null) {
      _onGpsAnchor(widget.follow!);
    }
    _applyCameraFollow();
  }

  void _toggleCameraMode() {
    setState(() {
      _cameraMode = _cameraMode == NavCameraMode.birdsEye
          ? NavCameraMode.thirdPerson
          : NavCameraMode.birdsEye;
      if (_cameraMode == NavCameraMode.birdsEye) {
        _mapController.rotate(0);
      }
    });
    _applyCameraFollow();
  }

  List<Polyline> _buildRiverPolylines(
    ScoredRoute route,
    GlideColors c, {
    int traveledThrough = 0,
    required double breathe,
  }) {
    final pts = route.pts;
    if (pts.length < 2) return [];

    final layers = <Polyline>[];
    final split = traveledThrough.clamp(0, pts.length - 1);

    void addRiverBody(int bodyStart, int bodyEnd, {double opacity = 1}) {
      if (bodyEnd <= bodyStart) return;
      final body = pts.sublist(bodyStart, bodyEnd + 1);
      if (body.length < 2) return;
      final latlngs = _toMapPoints(body);
      layers.add(
        Polyline(
          points: latlngs,
          color: Colors.white.withValues(alpha: opacity),
          strokeWidth: 14,
          borderStrokeWidth: 0,
        ),
      );
      layers.add(
        Polyline(
          points: latlngs,
          color: c.flow.withValues(alpha: 0.18 * opacity),
          strokeWidth: 22,
          borderStrokeWidth: 0,
        ),
      );

      var drewSegments = false;
      for (final iv in route.intervals) {
        final s = math.max(iv.startPolylinePointIndex ?? 0, bodyStart);
        final e = math.min(iv.endPolylinePointIndex, bodyEnd);
        if (e <= s) continue;
        final seg = _toMapPoints(pts.sublist(s, e + 1));
        if (seg.length < 2) continue;
        drewSegments = true;
        layers.add(
          Polyline(
            points: seg,
            color: _segmentColor(iv.speed, c).withValues(alpha: opacity),
            strokeWidth: 9,
            borderStrokeWidth: 0,
          ),
        );
      }

      if (!drewSegments) {
        layers.add(
          Polyline(
            points: latlngs,
            color: c.flow.withValues(alpha: opacity),
            strokeWidth: 9,
            borderStrokeWidth: 0,
          ),
        );
      }
    }

    if (split > 0) {
      addRiverBody(0, split, opacity: 0.28);
    }
    if (split < pts.length - 1) {
      addRiverBody(split, pts.length - 1);
    } else {
      addRiverBody(0, pts.length - 1);
    }

    return layers;
  }

  List<Marker> _destinationMarkers(GlideColors c, List<LatLng> pts) {
    if (pts.isEmpty) return const [];
    final dest = pts.last;
    return [
      Marker(
        point: ll.LatLng(dest.lat, dest.lng),
        width: 22,
        height: 22,
        child: Container(
          decoration: BoxDecoration(
            color: c.flow,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
          ),
        ),
      ),
    ];
  }

  Marker _userFollowMarker(GlideColors c, FollowState follow, double breathe) {
    final headingUp =
        widget.drivingMode && _cameraMode == NavCameraMode.thirdPerson;
    final markerRotation = headingUp ? 0.0 : follow.heading * math.pi / 180;
    return Marker(
      point: ll.LatLng(follow.lat, follow.lng),
      width: 52,
      height: 52,
      child: _UserMarker(
        color: c.reward,
        accent: c.flow,
        rotation: markerRotation,
        pulse: breathe,
        driving: widget.drivingMode,
      ),
    );
  }

  Widget _buildPolylineLayer(GlideColors c) {
    final route = widget.route;
    if (route == null) return const SizedBox.shrink();

    final polylines = _buildRiverPolylines(
      route,
      c,
      traveledThrough: _gpsRouteIndex,
      breathe: 0.5,
    );
    if (polylines.isEmpty) return const SizedBox.shrink();
    return PolylineLayer(polylines: polylines);
  }

  Widget _buildFlowLayer(GlideColors c) {
    if (!_needsFlowAnimation) return const SizedBox.shrink();

    return ListenableBuilder(
      listenable: _flowController,
      builder: (context, _) {
        final follow = widget.follow;
        return FlowingRouteLayer(
          route: widget.route,
          traveledThrough: follow?.routeIndex ?? 0,
          flowOrigin: follow == null
              ? null
              : LatLng(lat: follow.lat, lng: follow.lng),
          flowAnimation: _flowController,
          colors: c,
        );
      },
    );
  }

  Widget _buildMarkerLayer(GlideColors c) {
    final pts = widget.route?.pts ?? [];
    final signalMarkers =
        calmSignalMapMarkers(widget.route?.calmSignalEvents ?? const [], c);
    if (pts.isEmpty && widget.follow == null && signalMarkers.isEmpty) {
      return const SizedBox.shrink();
    }

    if (widget.follow == null) {
      return MarkerLayer(
        markers: [...signalMarkers, ..._destinationMarkers(c, pts)],
      );
    }

    if (widget.drivingMode) {
      return ValueListenableBuilder<FollowState?>(
        valueListenable: _followDisplay,
        builder: (context, follow, _) {
          final display = follow ?? widget.follow!;
          return MarkerLayer(
            markers: [
              ...signalMarkers,
              ..._destinationMarkers(c, pts),
              _userFollowMarker(c, display, 0.5),
            ],
          );
        },
      );
    }

    return ListenableBuilder(
      listenable: _flowController,
      builder: (context, _) {
        final follow = widget.follow;
        if (follow == null) {
          return MarkerLayer(
            markers: [...signalMarkers, ..._destinationMarkers(c, pts)],
          );
        }
        final breathe = _needsMarkerPulse ? _breathe : 0.5;
        return MarkerLayer(
          markers: [
            ...signalMarkers,
            ..._destinationMarkers(c, pts),
            _userFollowMarker(c, follow, breathe),
          ],
        );
      },
    );
  }

  Widget _buildDrivenPathLayer(GlideColors c) {
    if (widget.drivingMode || widget.drivenPath.length < 2) {
      return const SizedBox.shrink();
    }
    return PolylineLayer(
      polylines: [
        Polyline(
          points: _toMapPoints(widget.drivenPath),
          color: c.reward.withValues(alpha: 0.9),
          strokeWidth: 6,
        ),
      ],
    );
  }

  Widget _buildMap(GlideColors c, ll.LatLng initial) {
    final map = FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: initial,
        initialZoom: 14,
        interactionOptions: _mapInteraction,
        onPositionChanged: _onPositionChanged,
        onMapReady: _onMapReady,
      ),
      children: [
        const _MapBasemapLayer(),
        _buildPolylineLayer(c),
        _buildDrivenPathLayer(c),
        _buildFlowLayer(c),
        _buildMarkerLayer(c),
      ],
    );

    if (_cameraMode != NavCameraMode.thirdPerson) return map;

    return ClipRect(
      child: Transform(
        alignment: Alignment.center,
        transform: _thirdPersonTransform(),
        child: map,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final pts = widget.route?.pts ?? [];
    final initial = pts.isNotEmpty
        ? ll.LatLng(pts.first.lat, pts.first.lng)
        : _wroclaw;
    final viewport = MediaQuery.sizeOf(context);
    if (_viewportSize != viewport) {
      _viewportSize = viewport;
    }

    return Stack(
      children: [
        _buildMap(c, initial),
        if (widget.drivingMode)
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
        if (widget.showLegend && !widget.drivingMode)
          const Positioned(right: 12, bottom: 12, child: CongestionLegend()),
      ],
    );
  }

  LatLngBounds _boundsForRoute(List<LatLng> pts) {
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
    return LatLngBounds(ll.LatLng(minLat, minLng), ll.LatLng(maxLat, maxLng));
  }
}

class _MapBasemapLayer extends StatelessWidget {
  const _MapBasemapLayer();

  @override
  Widget build(BuildContext context) {
    return TileLayer(
      urlTemplate: _tileUrl,
      subdomains: const ['a', 'b', 'c', 'd'],
      retinaMode: RetinaMode.isHighDensity(context),
      userAgentPackageName: 'com.glide.glide_mobile',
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

class _UserMarker extends StatelessWidget {
  final Color color;
  final Color accent;
  final double rotation;
  final double pulse;
  final bool driving;

  const _UserMarker({
    required this.color,
    required this.accent,
    required this.rotation,
    required this.pulse,
    required this.driving,
  });

  @override
  Widget build(BuildContext context) {
    final ringScale = 1 + pulse * 0.18;
    final ringOpacity = 0.22 + 0.18 * pulse;

    return Transform.rotate(
      angle: rotation,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.scale(
            scale: ringScale,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent.withValues(alpha: ringOpacity),
              ),
            ),
          ),
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.35),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Icon(
              driving ? Icons.navigation_rounded : Icons.circle,
              color: Colors.white,
              size: driving ? 20 : 8,
            ),
          ),
        ],
      ),
    );
  }
}
