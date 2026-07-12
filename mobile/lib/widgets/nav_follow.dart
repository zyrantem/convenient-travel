import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:latlong2/latlong.dart' as ll;

import '../core/geo.dart';
import '../core/route_scoring.dart';

enum NavCameraMode { birdsEye, thirdPerson }

class FollowState {
  final double lat;
  final double lng;
  final double heading;
  final int routeIndex;
  final double? speedMps;
  final bool extrapolateOnRoute;

  const FollowState({
    required this.lat,
    required this.lng,
    required this.heading,
    required this.routeIndex,
    this.speedMps,
    this.extrapolateOnRoute = true,
  });

  bool sameAnchorAs(FollowState? other) {
    if (other == null) return false;
    return extrapolateOnRoute == other.extrapolateOnRoute &&
        (lat - other.lat).abs() < 1e-7 &&
        (lng - other.lng).abs() < 1e-7 &&
        routeIndex == other.routeIndex;
  }
}

/// Interpolates vehicle position between GPS fixes at display refresh rate.
class NavFollowEngine {
  NavFollowEngine(this._vsync);

  static const _maxSpeedMps = 55.0;

  final TickerProvider _vsync;
  final ValueNotifier<FollowState?> display = ValueNotifier<FollowState?>(null);
  final ll.Distance _distance = const ll.Distance();

  Ticker? _ticker;
  List<LatLng> _routePts = const [];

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

  FollowState? _widgetFollow;
  bool _active = false;

  void setRoutePoints(List<LatLng> pts) {
    _routePts = pts;
  }

  void reset() {
    display.value = _widgetFollow;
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
  }

  void bindFollow(FollowState? follow, {required bool smooth}) {
    _widgetFollow = follow;
    if (follow == null) {
      stop();
      reset();
      return;
    }
    if (smooth) {
      onGpsAnchor(follow);
      start();
    } else {
      stop();
      display.value = follow;
    }
  }

  void start() {
    if (_active || _widgetFollow == null) return;
    _active = true;
    _ticker ??= _vsync.createTicker(_onTick);
    if (!_ticker!.isActive) {
      _ticker!.start();
    }
  }

  void stop() {
    _active = false;
    _ticker?.stop();
  }

  void dispose() {
    _ticker?.dispose();
    display.dispose();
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

  void onGpsAnchor(FollowState follow) {
    final now = DateTime.now();
    _extrapolateOnRoute =
        follow.extrapolateOnRoute && _routePts.length >= 2;
    _displayHeading = follow.heading;

    if (_extrapolateOnRoute) {
      final snap = snapToRoute(
        LatLng(lat: follow.lat, lng: follow.lng),
        _routePts,
      );
      final newDistance = snap.distanceAlongRoute;

      if (_prevGpsTime != null) {
        final dt = now.difference(_prevGpsTime!).inMilliseconds / 1000.0;
        if (dt > 0.04) {
          var delta = newDistance - _prevAnchorDistance;
          if (delta < -20) delta = 0;
          _anchorSpeed = _resolveSpeed(
            measuredMps: delta / dt,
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
          _anchorSpeed = _resolveSpeed(
            measuredMps: haversine(_prevGpsPoint!, point) / dt,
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
    display.value = follow;
  }

  void _onTick(Duration _) {
    if (!_active) return;
    final gps = _widgetFollow;
    if (gps == null) return;

    final anchorTime = _anchorTime;
    if (anchorTime == null) {
      display.value = gps;
      return;
    }

    final elapsed =
        DateTime.now().difference(anchorTime).inMilliseconds / 1000.0;

    if (_extrapolateOnRoute && _routePts.length >= 2) {
      final projected = _anchorDistance + _anchorSpeed * elapsed;
      final along = pointAtDistanceAlongRoute(_routePts, projected);
      _displayHeading = smoothHeading(_displayHeading, along.heading, 0.18);
      display.value = FollowState(
        lat: along.point.lat,
        lng: along.point.lng,
        heading: _displayHeading,
        routeIndex: along.index,
        speedMps: _anchorSpeed,
        extrapolateOnRoute: true,
      );
      return;
    }

    final offset = _distance.offset(
      ll.LatLng(_anchorLat, _anchorLng),
      _anchorSpeed * elapsed,
      _displayHeading,
    );
    display.value = FollowState(
      lat: offset.latitude,
      lng: offset.longitude,
      heading: _displayHeading,
      routeIndex: gps.routeIndex,
      speedMps: _anchorSpeed,
      extrapolateOnRoute: false,
    );
  }

  bool followAnchorChanged(FollowState? previous, FollowState? next) {
    if (previous == null || next == null) return previous != next;
    return !next.sameAnchorAs(previous);
  }
}
