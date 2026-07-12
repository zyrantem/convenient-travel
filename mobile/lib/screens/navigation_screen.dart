import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/navigation_engine.dart';
import '../core/reroute.dart';
import '../core/route_speed.dart';
import '../services/geolocation.dart';
import '../services/route_api.dart';
import '../state/app_state.dart';
import '../core/trip_tracker.dart';
import '../state/live_navigation.dart';
import '../state/reroute_monitor.dart';
import '../theme/glide_theme.dart';
import '../widgets/glide_ui.dart';
import '../widgets/mapbox_nav_map.dart';
import '../widgets/nav_map.dart';
import '../config/env.dart';

class NavigationScreen extends StatefulWidget {
  const NavigationScreen({super.key});

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen> {
  late final LiveNavigationController _live;
  late final RerouteMonitor _reroute;

  @override
  void initState() {
    super.initState();
    _live = LiveNavigationController(GeolocationService());
    _reroute = RerouteMonitor(RouteApi());
    _live.addListener(_onLiveUpdate);
    _reroute.addListener(() => setState(() {}));

    _reroute.onRecoveryApplied = (newRoute, previousRoute) {
      final app = context.read<AppState>();
      app.switchNavRoute(newRoute);
      _live.onRouteRecovered(automatic: true);
      _live.start(newRoute, () => _finishTrip(app));
    };
    _reroute.onRecoveryUndone = (restoredRoute) {
      final app = context.read<AppState>();
      _live.onRecoveryUndone();
      app.switchNavRoute(restoredRoute);
      _live.start(restoredRoute, () => _finishTrip(app));
    };

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final app = context.read<AppState>();
      final route = app.selectedRoute ?? app.calmRoute;
      _live.start(route, () => _finishTrip(app));
    });
  }

  void _finishTrip(AppState app) {
    app.endDrive(tripResult: _live.buildTripResult());
  }

  void _onLiveUpdate() {
    final app = context.read<AppState>();
    _reroute.configure(
      activeRoute: app.selectedRoute ?? app.calmRoute,
      fix: _live.fix,
      gpsActive: _live.gpsStatus == GpsStatus.active,
      pref: app.pref,
      workAddress: app.workAddress,
      corridorMemory: app.activeCorridorMemory,
      preferenceProfile: app.preferenceProfile,
    );
    _live.syncOffRouteState(_reroute.offRouteState);
    setState(() {});
  }

  @override
  void dispose() {
    _live.removeListener(_onLiveUpdate);
    _live.dispose();
    _reroute.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final c = GlideTheme.of(context);
    final l = app.l10n;
    final route = app.selectedRoute ?? app.calmRoute;
    final offer = _reroute.offer;
    final recovery = _reroute.recoveryBanner;

    FollowState? follow;
    if (_live.gpsStatus == GpsStatus.active && _live.snapped != null) {
      follow = FollowState(
        lat: _live.snapped!.lat,
        lng: _live.snapped!.lng,
        heading: _live.heading,
        routeIndex: _live.routeIndex,
        speedMps: _live.fix?.speed,
        extrapolateOnRoute: _live.navMode == NavMode.followingPlan,
      );
    }

    final mins = _live.gpsStatus == GpsStatus.active
        ? formatMinutes(_live.remainingSeconds.round())
        : route != null
        ? formatMinutes(route.seconds)
        : '--';
    final dist = _live.gpsStatus == GpsStatus.active
        ? formatDistance(_live.remainingMeters.round())
        : route != null
        ? formatDistance(route.meters)
        : '--';
    final arrival = _live.gpsStatus == GpsStatus.active
        ? _live.arrivalTime
        : route != null
        ? formatArrivalFromSeconds(route.seconds)
        : '--:--';

    final speedEstimate =
        route != null ? computeRouteSpeedEstimate(route) : null;
    final showLiveSpeed =
        _live.isDriving && _live.gpsStatus == GpsStatus.active;
    final currentSpeed = _live.currentSpeedMps;
    final liveMedian = _live.liveMedianSpeedMps;

    final currentStep =
        route != null &&
            _live.stepIndex >= 0 &&
            _live.stepIndex < route.steps.length
        ? route.steps[_live.stepIndex]
        : null;
    final maneuver = currentStep?.navigationInstruction?.maneuver ?? '';
    final maneuverIcon = _maneuverIcon(maneuver);
    final showKeepMyWay =
        _reroute.offRouteState == OffRouteState.offRoutePending ||
        _reroute.offRouteState == OffRouteState.offRouteRecovering;

    return GlideScaffold(
      safeArea: false,
      child: Column(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: c.bg,
              border: Border(
                bottom: BorderSide(color: c.line.withValues(alpha: 0.55)),
              ),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                22,
                MediaQuery.paddingOf(context).top + 14,
                22,
                18,
              ),
              child: Row(
                children: [
                  ShaderMask(
                    shaderCallback: (bounds) => LinearGradient(
                      colors: [c.flow, c.flow2],
                    ).createShader(bounds),
                    child: Icon(maneuverIcon, color: Colors.white, size: 52),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _live.distanceLabel,
                          style: TextStyle(
                            color: c.ink2,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          l.text(_live.instruction),
                          style: sora(
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            color: c.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Env.hasMapboxToken
                      ? MapboxNavMapWidget(
                          route: route,
                          follow: follow,
                          drivenPath: _live.drivenPath,
                        )
                      : NavMapWidget(
                          route: route,
                          follow: follow,
                          drivenPath: _live.drivenPath,
                          drivingMode: true,
                        ),
                ),
                if (!app.hasValidRoute)
                  _mapBanner(
                    l.text('Route not loaded. Go back and tap Check route.'),
                    c.hazard,
                  ),
                if (_live.gpsStatus == GpsStatus.searching && app.hasValidRoute)
                  _mapBanner(l.text('Finding your location...'), c.card),
                if (_live.gpsStatus == GpsStatus.active &&
                    _live.tripPhase == TripPhase.waitingToDrive &&
                    app.hasValidRoute)
                  _mapBanner(
                    l.text("We'll start tracking once you're moving."),
                    c.flow2,
                  ),
                if (_live.gpsStatus == GpsStatus.denied)
                  _mapBanner(
                    l.text(
                      'Allow location in Settings > Glide > Location > While Using',
                    ),
                    c.hazard,
                  ),
                if (_live.gpsStatus == GpsStatus.unavailable)
                  _mapBanner(
                    l.text('GPS unavailable on this device.'),
                    c.hazard,
                  ),
                if (recovery != null && !recovery.isExpired)
                  Positioned(
                    left: 16,
                    right: 16,
                    top: 12,
                    child: Material(
                      color: c.flow2.withValues(alpha: 0.96),
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                l.text(
                                  'Updated route — finding a smoother way forward',
                                ),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: _reroute.undoRecovery,
                              child: Text(
                                l.text('Undo'),
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (showKeepMyWay)
                  Positioned(
                    left: 16,
                    right: 16,
                    top: 12,
                    child: OutlinedButton(
                      onPressed: () => _reroute.markDetouringIntentionally(),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: c.card.withValues(alpha: 0.94),
                      ),
                      child: Text(l.text('Keep going my way')),
                    ),
                  ),
                if (offer != null)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 12,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: c.card,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .18),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.text('A smoother route is available'),
                            style: TextStyle(
                              color: c.ink,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            formatRerouteSubtitle(offer, l),
                            style: TextStyle(color: c.ink2),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: _reroute.dismissOffer,
                                  child: Text(l.text('Not now')),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton(
                                  onPressed: () {
                                    app.switchNavRoute(offer.route);
                                    _live.start(
                                      offer.route,
                                      () => _finishTrip(app),
                                    );
                                    _reroute.clearOffer();
                                  },
                                  style: FilledButton.styleFrom(
                                    backgroundColor: c.flow,
                                  ),
                                  child: Text(l.text('Switch')),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: c.bg,
              border: Border(
                top: BorderSide(color: c.line.withValues(alpha: 0.55)),
              ),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                14,
                20,
                MediaQuery.paddingOf(context).bottom + 14,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          arrival,
                          style: sora(
                            fontSize: 36,
                            fontWeight: FontWeight.w900,
                            color: c.ink,
                          ),
                        ),
                        Text(
                          l.isPolish
                              ? 'Pozostało $mins min  ·  $dist'
                              : '$mins min left  ·  $dist',
                          style: TextStyle(
                            color: c.ink2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (showLiveSpeed && currentSpeed != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            speedEstimate == null
                                ? formatSpeedKmh(currentSpeed)
                                : l.replace(
                                    '{current} now · avg {median} · est {estimate}',
                                    {
                                      'current': formatSpeedKmh(currentSpeed),
                                      'median': formatSpeedKmh(
                                        liveMedian ?? currentSpeed,
                                      ),
                                      'estimate': formatSpeedKmh(
                                        speedEstimate.averageMps,
                                      ),
                                    },
                                  ),
                            style: TextStyle(
                              color: c.flow2,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: () => _finishTrip(app),
                    style: FilledButton.styleFrom(
                      backgroundColor: c.hazard,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 52),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.stop_rounded, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          l.text('End trip'),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _maneuverIcon(String maneuver) {
    final m = maneuver.toUpperCase();
    if (m.contains('LEFT')) return Icons.turn_left_rounded;
    if (m.contains('RIGHT')) return Icons.turn_right_rounded;
    if (m.contains('UTURN')) return Icons.u_turn_left_rounded;
    if (m.contains('ROUNDABOUT')) return Icons.roundabout_left_rounded;
    if (m.contains('MERGE') || m.contains('FORK')) {
      return Icons.call_merge_rounded;
    }
    return Icons.straight_rounded;
  }

  Widget _mapBanner(String text, Color bg) {
    return Positioned(
      left: 16,
      right: 16,
      top: 12,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
