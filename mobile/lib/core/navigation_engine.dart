import 'dart:math' as math;

import 'geo.dart';
import 'route_scoring.dart';

enum NavMode { followingPlan, offRoute, detouring, recalculating }

enum GpsStatus { idle, searching, active, denied, unavailable }

class NavFix {
  final double lat;
  final double lng;
  final double? heading;
  final double accuracy;
  final double? speed;

  const NavFix({
    required this.lat,
    required this.lng,
    this.heading,
    required this.accuracy,
    this.speed,
  });
}

class LiveNavState {
  final GpsStatus gpsStatus;
  final int stepIndex;
  final String instruction;
  final String distanceLabel;
  final LatLng? snapped;
  final int routeIndex;
  final double heading;
  final double remainingMeters;
  final double remainingSeconds;
  final String arrivalTime;
  final bool arrived;

  const LiveNavState({
    required this.gpsStatus,
    required this.stepIndex,
    required this.instruction,
    required this.distanceLabel,
    this.snapped,
    required this.routeIndex,
    required this.heading,
    required this.remainingMeters,
    required this.remainingSeconds,
    required this.arrivalTime,
    required this.arrived,
  });
}

class StepAnchor {
  final int stepIndex;
  final int polylineIndex;
  final LatLng? end;
  final double distanceAlongRoute;

  const StepAnchor({
    required this.stepIndex,
    required this.polylineIndex,
    this.end,
    required this.distanceAlongRoute,
  });
}

LatLng? parseStepEnd(RouteStep step) {
  if (step.endLat != null && step.endLng != null) {
    return LatLng(lat: step.endLat!, lng: step.endLng!);
  }
  return null;
}

List<StepAnchor> buildStepAnchors(ScoredRoute route) {
  final pts = route.pts;
  if (route.steps.isEmpty || pts.length < 2) return [];

  final totalLen = polylineLength(pts);
  var stepDist = 0.0;
  final anchors = <StepAnchor>[];

  for (var i = 0; i < route.steps.length; i++) {
    stepDist += route.steps[i].distanceMeters ?? 0;
    final target = math.min(stepDist, totalLen);
    var walked = 0.0;
    var polyIdx = 0;
    for (var j = 0; j < pts.length - 1; j++) {
      final seg = haversine(pts[j], pts[j + 1]);
      if (walked + seg >= target) {
        polyIdx = j;
        break;
      }
      walked += seg;
      polyIdx = j + 1;
    }
    anchors.add(
      StepAnchor(
        stepIndex: i,
        polylineIndex: polyIdx,
        end: parseStepEnd(route.steps[i]),
        distanceAlongRoute: target,
      ),
    );
  }
  return anchors;
}

double etaFromRemaining(
  double meters,
  double? speedMps,
  double totalMeters,
  int totalSeconds,
) {
  if (speedMps != null && speedMps > 2) {
    return math.max(30, meters / speedMps);
  }
  if (totalMeters > 0)
    return math.max(30, (meters / totalMeters) * totalSeconds);
  return totalSeconds.toDouble();
}

String formatArrival(double seconds) {
  final eta = DateTime.now().add(Duration(seconds: seconds.round()));
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(eta.hour)}:${p(eta.minute)}';
}

class ComputedNav {
  final int stepIndex;
  final int nextStepIndex;
  final String instruction;
  final String distanceLabel;
  final LatLng? snapped;
  final int routeIndex;
  final double heading;
  final double remainingMeters;
  final double remainingSeconds;
  final String arrivalTime;
  final bool arrived;

  const ComputedNav({
    required this.stepIndex,
    required this.nextStepIndex,
    required this.instruction,
    required this.distanceLabel,
    this.snapped,
    required this.routeIndex,
    required this.heading,
    required this.remainingMeters,
    required this.remainingSeconds,
    required this.arrivalTime,
    required this.arrived,
  });
}

ComputedNav computeLiveNav(
  ScoredRoute? route,
  NavFix? fix,
  int stepIndex,
  List<StepAnchor> anchors, {
  NavMode navMode = NavMode.followingPlan,
}) {
  final fallbackInstruction =
      route?.steps
          .elementAtOrNull(stepIndex)
          ?.navigationInstruction
          ?.instructions ??
      'Continue on route';

  final fallback = ComputedNav(
    stepIndex: stepIndex,
    nextStepIndex: stepIndex,
    instruction: fallbackInstruction,
    distanceLabel: '--',
    snapped: null,
    routeIndex: 0,
    heading: fix?.heading ?? 0,
    remainingMeters: route?.meters.toDouble() ?? 0,
    remainingSeconds: route?.seconds.toDouble() ?? 0,
    arrivalTime: formatArrival(route?.seconds.toDouble() ?? 0),
    arrived: false,
  );

  if (route == null || route.pts.isEmpty || fix == null) return fallback;

  final snap = snapToRoute(LatLng(lat: fix.lat, lng: fix.lng), route.pts);
  final offRoute = snap.distanceFromRoute > 80;
  final useGpsPosition =
      navMode == NavMode.offRoute ||
      navMode == NavMode.recalculating ||
      navMode == NavMode.detouring;

  var nextStep = stepIndex;
  if (anchors.isNotEmpty) {
    for (var i = stepIndex + 1; i < anchors.length; i++) {
      final anchor = anchors[i];
      final nearEnd = anchor.end != null
          ? haversine(snap.point, anchor.end!) < 35
          : false;
      final passed =
          snap.index >= anchor.polylineIndex - 1 ||
          snap.distanceAlongRoute >= anchor.distanceAlongRoute - 20;
      if (nearEnd || passed) {
        nextStep = i;
      } else {
        break;
      }
    }
  }

  final currentStep =
      route.steps.elementAtOrNull(nextStep) ?? route.steps.firstOrNull;
  final instruction =
      currentStep?.navigationInstruction?.instructions ?? 'Continue on route';

  var distToManeuver = 0.0;
  final anchor = anchors.elementAtOrNull(nextStep);
  if (anchor?.end != null) {
    distToManeuver = haversine(snap.point, anchor!.end!);
  } else if (anchor != null) {
    distToManeuver = math.max(
      0,
      anchor.distanceAlongRoute - snap.distanceAlongRoute,
    );
  } else {
    distToManeuver = polylineLength(route.pts, snap.index);
  }

  final dest = route.pts.last;
  final remainingMeters = useGpsPosition
      ? haversine(LatLng(lat: fix.lat, lng: fix.lng), dest)
      : polylineLength(route.pts, snap.index);
  final remainingSeconds = etaFromRemaining(
    remainingMeters,
    fix.speed,
    route.meters.toDouble(),
    route.seconds,
  );
  final onRoute = snap.distanceFromRoute < 40;
  final nearDestPoint = haversine(snap.point, dest) < 55;
  final onFinalLeg = remainingMeters < 50;
  final creeping = (fix.speed ?? 0) < 5;
  final arrived =
      (onFinalLeg && onRoute) ||
      (nearDestPoint && creeping && onRoute) ||
      (remainingMeters < 25 && onRoute);

  var heading = fix.heading ?? 0;
  if ((fix.heading == null || fix.heading! < 0) &&
      !useGpsPosition &&
      snap.index < route.pts.length - 1) {
    heading = bearing(snap.point, route.pts[snap.index + 1]);
  }

  String displayInstruction;
  if (arrived) {
    displayInstruction = 'You have arrived';
  } else if (navMode == NavMode.recalculating) {
    displayInstruction = 'Recalculating…';
  } else if (navMode == NavMode.detouring) {
    displayInstruction = 'Following your route';
  } else if (offRoute) {
    displayInstruction = 'Recalculating…';
  } else {
    displayInstruction = instruction;
  }

  // Keep the puck on the route line whenever GPS is close enough to snap.
  final displayPoint = useGpsPosition && snap.distanceFromRoute > 40
      ? LatLng(lat: fix.lat, lng: fix.lng)
      : snap.point;

  return ComputedNav(
    stepIndex: nextStep,
    nextStepIndex: nextStep,
    instruction: displayInstruction,
    distanceLabel: arrived ? '0 m' : formatMeters(distToManeuver),
    snapped: displayPoint,
    routeIndex: useGpsPosition ? 0 : snap.index,
    heading: heading,
    remainingMeters: remainingMeters,
    remainingSeconds: remainingSeconds,
    arrivalTime: formatArrival(remainingSeconds),
    arrived: arrived,
  );
}

List<StepAnchor> buildAnchorsForRoute(ScoredRoute? route) {
  if (route == null) return [];
  return buildStepAnchors(route);
}

extension _FirstOrNull<E> on List<E> {
  E? get firstOrNull => isEmpty ? null : first;
}

extension _ElementAtOrNull<E> on List<E> {
  E? elementAtOrNull(int index) =>
      index >= 0 && index < length ? this[index] : null;
}
