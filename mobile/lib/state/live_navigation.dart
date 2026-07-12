import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/detour_tracker.dart';
import '../core/geo.dart';
import '../core/navigation_engine.dart';
import '../core/route_scoring.dart';
import '../core/speed_tracker.dart';
import '../core/stop_tracker.dart';
import '../core/trip_tracker.dart';
import '../services/geolocation.dart';
import '../state/reroute_monitor.dart';

class LiveNavigationController extends ChangeNotifier {
  LiveNavigationController(this._geo);

  final GeolocationService _geo;
  final StopTracker _stopTracker = StopTracker();
  final TripTracker _tripTracker = TripTracker();
  final DetourTracker _detourTracker = DetourTracker();
  final SpeedTracker _speedTracker = SpeedTracker();

  ScoredRoute? _route;
  bool _active = false;
  VoidCallback? _onArrived;

  GpsStatus gpsStatus = GpsStatus.idle;
  NavFix? fix;
  int stepIndex = 0;
  List<StepAnchor> anchors = [];
  bool _arrivedFired = false;
  NavMode navMode = NavMode.followingPlan;

  StreamSubscription<Position>? _sub;
  LatLng? _prevPos;

  String instruction = 'Waiting for GPS...';
  String distanceLabel = '--';
  LatLng? snapped;
  int routeIndex = 0;
  double heading = 0;
  double remainingMeters = 0;
  double remainingSeconds = 0;
  String arrivalTime = '--:--';
  bool arrived = false;

  TripPhase get tripPhase => _tripTracker.phase;
  bool get isDriving => _tripTracker.isDriving;
  double? get currentSpeedMps => _speedTracker.currentSpeedMps;
  double? get liveMedianSpeedMps => _speedTracker.liveMedianMps;
  DetourTracker get detourTracker => _detourTracker;
  List<LatLng> get drivenPath => List.unmodifiable(_detourTracker.drivenPath);

  void setNavMode(NavMode mode) {
    if (navMode == mode) return;
    navMode = mode;
    _updateNav();
  }

  void syncOffRouteState(OffRouteState state) {
    final next = switch (state) {
      OffRouteState.onRoute => NavMode.followingPlan,
      OffRouteState.offRoutePending => NavMode.offRoute,
      OffRouteState.offRouteRecovering => NavMode.recalculating,
      OffRouteState.detouringIntentionally => NavMode.detouring,
    };
    setNavMode(next);
  }

  void onRouteRecovered({required bool automatic}) {
    final fix = this.fix;
    if (fix != null) {
      _detourTracker.onReroute(
        automatic: automatic,
        at: DateTime.now(),
        point: LatLng(lat: fix.lat, lng: fix.lng),
      );
    }
    navMode = NavMode.followingPlan;
    notifyListeners();
  }

  void onRecoveryUndone() {
    final fix = this.fix;
    if (fix != null) {
      _detourTracker.onUndoRecovery(
        DateTime.now(),
        LatLng(lat: fix.lat, lng: fix.lng),
      );
    }
  }

  TripResult? buildTripResult() {
    if (_route == null) return null;
    final nearDestination =
        arrived || remainingMeters <= stopDestinationRadiusMeters;
    _stopTracker.finalize(nearDestination: nearDestination);
    _detourTracker.finalize(
      at: DateTime.now(),
      point: fix == null ? null : LatLng(lat: fix!.lat, lng: fix!.lng),
    );
    final progress = _tripTracker.buildProgress(
      route: _route!,
      arrived: arrived,
    );
    final stops = TripStopSummary.fromRoute(
      _route!,
      _stopTracker,
      completionFraction: progress.completionFraction,
    );
    final distanceAvgMps = progress.drivenSeconds > 0
        ? progress.drivenMeters / progress.drivenSeconds
        : null;
    final speed = _speedTracker.buildSummary(
      distanceAvgMps: distanceAvgMps?.round(),
    );
    return TripResult(
      progress: progress,
      stops: stops,
      detours: List.unmodifiable(_detourTracker.segments),
      drivenPath: List.unmodifiable(_detourTracker.drivenPath),
      speed: speed,
    );
  }

  void start(ScoredRoute? route, VoidCallback? onArrived) {
    _route = route;
    _onArrived = onArrived;
    _active = true;
    stepIndex = 0;
    _arrivedFired = false;
    navMode = NavMode.followingPlan;
    _stopTracker.reset();
    _tripTracker.reset();
    _detourTracker.reset();
    _speedTracker.reset();
    anchors = buildAnchorsForRoute(route);

    if (route == null || route.pts.length < 2) {
      instruction = 'No route loaded';
      gpsStatus = GpsStatus.unavailable;
      notifyListeners();
      return;
    }

    instruction = 'Waiting for GPS...';
    unawaited(_beginWatch());
    notifyListeners();
  }

  void stop() {
    _active = false;
    _sub?.cancel();
    _sub = null;
    gpsStatus = GpsStatus.idle;
    fix = null;
    _prevPos = null;
    WakelockPlus.disable();
    notifyListeners();
  }

  Future<void> _beginWatch() async {
    gpsStatus = GpsStatus.searching;
    notifyListeners();

    try {
      await WakelockPlus.enable();
    } catch (_) {}

    final permission = await _geo.requestPermission();
    if (permission == LocationPermissionResult.serviceDisabled) {
      gpsStatus = GpsStatus.unavailable;
      instruction = 'Turn on Location Services';
      notifyListeners();
      return;
    }
    if (permission == LocationPermissionResult.deniedForever) {
      gpsStatus = GpsStatus.denied;
      instruction = 'Allow location in Settings';
      notifyListeners();
      return;
    }
    if (permission == LocationPermissionResult.denied) {
      gpsStatus = GpsStatus.denied;
      instruction = 'Location access is required';
      notifyListeners();
      return;
    }

    try {
      final initial = await _geo.getCurrentPosition(
        timeout: const Duration(seconds: 15),
      );
      _applyFix(
        Position(
          latitude: initial.lat,
          longitude: initial.lng,
          timestamp: DateTime.now(),
          accuracy: 20,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        ),
      );
    } catch (_) {}

    _sub?.cancel();
    try {
      final stream = await _geo.watchPosition();
      _sub = stream.listen(
        _applyFix,
        onError: (_) {
          gpsStatus = GpsStatus.unavailable;
          instruction = 'GPS signal unavailable';
          notifyListeners();
        },
      );
    } catch (_) {
      gpsStatus = GpsStatus.denied;
      instruction = 'Location access is required';
      notifyListeners();
    }
  }

  void _applyFix(Position pos) {
    var computedHeading = pos.heading;
    if ((computedHeading.isNaN || computedHeading < 0) && _prevPos != null) {
      final dist = math.sqrt(
        math.pow(pos.latitude - _prevPos!.lat, 2) +
            math.pow(pos.longitude - _prevPos!.lng, 2),
      );
      if (dist > 0.00005) {
        computedHeading = bearing(
          _prevPos!,
          LatLng(lat: pos.latitude, lng: pos.longitude),
        );
      }
    }

    _prevPos = LatLng(lat: pos.latitude, lng: pos.longitude);
    fix = NavFix(
      lat: pos.latitude,
      lng: pos.longitude,
      heading: computedHeading.isNaN ? null : computedHeading,
      accuracy: pos.accuracy,
      speed: pos.speed >= 0 ? pos.speed : null,
    );
    gpsStatus = GpsStatus.active;
    _updateNav();
  }

  void _updateNav() {
    if (!_active || _route == null) return;
    final now = DateTime.now();
    final computed = computeLiveNav(
      _route,
      fix,
      stepIndex,
      anchors,
      navMode: navMode,
    );
    stepIndex = computed.nextStepIndex;
    instruction = computed.instruction;
    distanceLabel = computed.distanceLabel;
    snapped = computed.snapped;
    routeIndex = computed.routeIndex;
    heading = computed.heading;
    remainingMeters = computed.remainingMeters;
    remainingSeconds = computed.remainingSeconds;
    arrivalTime = computed.arrivalTime;
    arrived = computed.arrived;

    if (fix != null) {
      _detourTracker.onFix(
        fix: fix!,
        at: now,
        route: _route,
        isDriving: _tripTracker.isDriving,
      );

      _tripTracker.onNavUpdate(
        fix: fix!,
        at: now,
        remainingMeters: computed.remainingMeters,
        arrived: computed.arrived,
      );

      _speedTracker.onFix(
        fix: fix!,
        at: now,
        isDriving: _tripTracker.isDriving,
      );

      if (_tripTracker.isDriving) {
        _stopTracker.onFix(
          fix: fix!,
          at: now,
          nearDestination:
              computed.arrived ||
              computed.remainingMeters <= stopDestinationRadiusMeters,
        );
      }
    }

    if (arrived && !_arrivedFired) {
      _arrivedFired = true;
      _onArrived?.call();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
