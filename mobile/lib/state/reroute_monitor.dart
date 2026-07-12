import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/geo.dart';
import '../core/navigation_engine.dart';
import '../core/reroute.dart';
import '../core/route_memory.dart';
import '../core/route_scoring.dart';
import '../core/user_preference_profile.dart';
import '../services/route_api.dart';

enum OffRouteState {
  onRoute,
  offRoutePending,
  offRouteRecovering,
  detouringIntentionally,
}

class RecoveryBanner {
  final ScoredRoute newRoute;
  final ScoredRoute previousRoute;
  final DateTime expiresAt;

  const RecoveryBanner({
    required this.newRoute,
    required this.previousRoute,
    required this.expiresAt,
  });

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

typedef RecoveryAppliedCallback =
    void Function(ScoredRoute newRoute, ScoredRoute previousRoute);
typedef RecoveryUndoneCallback = void Function(ScoredRoute restoredRoute);

class RerouteMonitor extends ChangeNotifier {
  RerouteMonitor(this._routeApi);

  final RouteApi _routeApi;

  RerouteOffer? offer;
  RecoveryBanner? recoveryBanner;
  OffRouteState offRouteState = OffRouteState.onRoute;

  RecoveryAppliedCallback? onRecoveryApplied;
  RecoveryUndoneCallback? onRecoveryUndone;

  String? _dismissedFingerprint;
  DateTime? _dismissedUntil;
  DateTime? _lastCalmCheckAt;
  DateTime? _lastRecoveryCheckAt;
  DateTime? _offRouteSince;
  DateTime? _stoppedSince;
  bool _checking = false;
  Timer? _calmPollTimer;
  Timer? _recoveryPollTimer;
  Timer? _initialCalmTimer;
  Timer? _undoTimer;

  ScoredRoute? _activeRoute;
  NavFix? _fix;
  bool _gpsActive = false;
  String _pref = 'moving';
  String _workAddress = '';
  CorridorMemory? _corridorMemory;
  UserPreferenceProfile _preferenceProfile = UserPreferenceProfile.defaults();

  void configure({
    required ScoredRoute? activeRoute,
    required NavFix? fix,
    required bool gpsActive,
    required String pref,
    required String workAddress,
    CorridorMemory? corridorMemory,
    UserPreferenceProfile? preferenceProfile,
  }) {
    final routeChanged = _activeRoute != activeRoute;
    _activeRoute = activeRoute;
    _fix = fix;
    _gpsActive = gpsActive;
    _pref = pref;
    _workAddress = workAddress;
    _corridorMemory = corridorMemory;
    if (preferenceProfile != null) _preferenceProfile = preferenceProfile;

    if (routeChanged) {
      _dismissedFingerprint = null;
      _dismissedUntil = null;
      if (offRouteState != OffRouteState.detouringIntentionally) {
        offRouteState = OffRouteState.onRoute;
        _offRouteSince = null;
      }
    }

    if (!gpsActive || activeRoute == null) {
      _stopTimers();
      offer = null;
      notifyListeners();
      return;
    }

    _ensureTimers();
    _updateOffRouteState();
    _checkTrafficStop();
  }

  void markDetouringIntentionally() {
    offRouteState = OffRouteState.detouringIntentionally;
    _offRouteSince = null;
    notifyListeners();
  }

  void undoRecovery() {
    final banner = recoveryBanner;
    if (banner == null || banner.isExpired) return;
    recoveryBanner = null;
    _undoTimer?.cancel();
    onRecoveryUndone?.call(banner.previousRoute);
    notifyListeners();
  }

  void clearRecoveryBanner() {
    recoveryBanner = null;
    _undoTimer?.cancel();
    notifyListeners();
  }

  void _ensureTimers() {
    _calmPollTimer ??= Timer.periodic(
      const Duration(milliseconds: calmPollMs),
      (_) => runCalmCheck('interval'),
    );
    _recoveryPollTimer ??= Timer.periodic(
      const Duration(milliseconds: recoveryPollMs),
      (_) => _maybeRunRecovery('interval'),
    );
    _initialCalmTimer ??= Timer(
      const Duration(seconds: 45),
      () => runCalmCheck('initial'),
    );
  }

  void _stopTimers() {
    _calmPollTimer?.cancel();
    _calmPollTimer = null;
    _recoveryPollTimer?.cancel();
    _recoveryPollTimer = null;
    _initialCalmTimer?.cancel();
    _initialCalmTimer = null;
    _undoTimer?.cancel();
    _undoTimer = null;
  }

  void dismissOffer() {
    if (offer != null) {
      _dismissedFingerprint = routeFingerprint(offer!.route);
      _dismissedUntil = DateTime.now().add(
        const Duration(milliseconds: rerouteCooldownMs),
      );
    }
    offer = null;
    notifyListeners();
  }

  void clearOffer() {
    offer = null;
    notifyListeners();
  }

  Future<void> runCalmCheck(String reason) async {
    if (offRouteState != OffRouteState.onRoute) return;
    final activeRoute = _activeRoute;
    final fix = _fix;
    if (activeRoute == null ||
        activeRoute.pts.isEmpty ||
        fix == null ||
        _checking) {
      return;
    }
    if (_dismissedUntil != null && DateTime.now().isBefore(_dismissedUntil!)) {
      return;
    }
    if (_lastCalmCheckAt != null &&
        DateTime.now().difference(_lastCalmCheckAt!) <
            const Duration(milliseconds: calmCheckMinGapMs)) {
      return;
    }

    _checking = true;
    _lastCalmCheckAt = DateTime.now();

    try {
      final pool = await _fetchPool(activeRoute, fix);
      if (pool == null || pool.isEmpty) return;

      final next = evaluateRerouteOffer(pool, _pref, _dismissedFingerprint);
      if (next == null) return;
      if (routeFingerprint(next.route) == routeFingerprint(activeRoute)) {
        return;
      }
      if (!shouldReplaceRerouteOffer(current: offer, next: next)) {
        return;
      }

      offer = next;
      notifyListeners();
    } catch (_) {
      // ignore calm reroute failures
    } finally {
      _checking = false;
    }
  }

  Future<void> _maybeRunRecovery(String reason) async {
    if (offRouteState == OffRouteState.onRoute ||
        offRouteState == OffRouteState.detouringIntentionally) {
      return;
    }
    if (offRouteState == OffRouteState.offRoutePending) {
      final since = _offRouteSince;
      if (since == null ||
          DateTime.now().difference(since).inSeconds < offRoutePendingSec) {
        return;
      }
      offRouteState = OffRouteState.offRouteRecovering;
      notifyListeners();
    }
    if (offRouteState != OffRouteState.offRouteRecovering) return;

    if (_lastRecoveryCheckAt != null &&
        DateTime.now().difference(_lastRecoveryCheckAt!) <
            const Duration(seconds: 8)) {
      return;
    }
    await runRecoveryCheck(reason);
  }

  Future<void> runRecoveryCheck(String reason) async {
    final activeRoute = _activeRoute;
    final fix = _fix;
    if (activeRoute == null ||
        activeRoute.pts.isEmpty ||
        fix == null ||
        _checking) {
      return;
    }

    _checking = true;
    _lastRecoveryCheckAt = DateTime.now();

    try {
      final pool = await _fetchPool(activeRoute, fix);
      if (pool == null || pool.isEmpty) return;

      final recovery = evaluateRecoveryRoute(
        pool,
        _pref,
        activeRoute,
        memory: _corridorMemory,
      );
      if (recovery == null) return;
      if (routeFingerprint(recovery.route) == routeFingerprint(activeRoute)) {
        return;
      }

      final previous = activeRoute;
      recoveryBanner = RecoveryBanner(
        newRoute: recovery.route,
        previousRoute: previous,
        expiresAt: DateTime.now().add(
          const Duration(milliseconds: recoveryUndoMs),
        ),
      );
      onRecoveryApplied?.call(recovery.route, previous);
      offRouteState = OffRouteState.onRoute;
      _offRouteSince = null;
      notifyListeners();

      _undoTimer?.cancel();
      _undoTimer = Timer(
        const Duration(milliseconds: recoveryUndoMs),
        () {
          if (recoveryBanner?.isExpired == true) {
            recoveryBanner = null;
            notifyListeners();
          }
        },
      );
    } catch (_) {
      // ignore recovery failures
    } finally {
      _checking = false;
    }
  }

  Future<List<ScoredRoute>?> _fetchPool(
    ScoredRoute activeRoute,
    NavFix fix,
  ) async {
    final dest = _destination(activeRoute);
    if (dest == null) return null;

    final snap = snapToRoute(
      LatLng(lat: fix.lat, lng: fix.lng),
      activeRoute.pts,
    );
    final origin = snap.distanceFromRoute > 30
        ? Waypoint(lat: fix.lat, lng: fix.lng)
        : Waypoint(lat: fix.lat, lng: fix.lng);

    final raw = await _routeApi.fetchLiveRoutes(origin, dest);
    return scoreRoutes(raw, profile: _preferenceProfile);
  }

  Waypoint? _destination(ScoredRoute activeRoute) {
    if (_workAddress.trim().isNotEmpty) {
      return Waypoint(address: _workAddress.trim());
    }
    final end = activeRoute.pts.last;
    return Waypoint(lat: end.lat, lng: end.lng);
  }

  void _updateOffRouteState() {
    if (offRouteState == OffRouteState.detouringIntentionally) return;

    final activeRoute = _activeRoute;
    final fix = _fix;
    if (!_gpsActive || activeRoute == null || fix == null) return;

    final snap = snapToRoute(
      LatLng(lat: fix.lat, lng: fix.lng),
      activeRoute.pts,
    );
    final off = snap.distanceFromRoute > offRouteMeters;

    if (!off) {
      if (offRouteState != OffRouteState.onRoute) {
        offRouteState = OffRouteState.onRoute;
        _offRouteSince = null;
        notifyListeners();
      }
      return;
    }

    _offRouteSince ??= DateTime.now();
    if (offRouteState == OffRouteState.onRoute) {
      offRouteState = OffRouteState.offRoutePending;
      notifyListeners();
      unawaited(_maybeRunRecovery('off-route'));
    }
  }

  void _checkTrafficStop() {
    if (offRouteState != OffRouteState.onRoute) return;
    final fix = _fix;
    if (!_gpsActive || fix == null) {
      _stoppedSince = null;
      return;
    }
    final slow = fix.speed == null || fix.speed! < 1.5;
    if (slow) {
      _stoppedSince ??= DateTime.now();
      if (DateTime.now().difference(_stoppedSince!) >=
          const Duration(milliseconds: trafficStopMs)) {
        runCalmCheck('traffic-stop');
        _stoppedSince = DateTime.now();
      }
    } else {
      _stoppedSince = null;
    }
  }

  @override
  void dispose() {
    _stopTimers();
    super.dispose();
  }
}
