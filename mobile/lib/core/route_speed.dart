import 'route_scoring.dart';

class RouteSpeedEstimate {
  /// Traffic-adjusted average including delays (distance / ETA).
  final double averageMps;

  /// Distance-weighted median from traffic-band segments.
  final double medianMps;

  /// Uncongested cruising speed on normal segments.
  final double freeFlowMps;

  final int segmentCount;

  const RouteSpeedEstimate({
    required this.averageMps,
    required this.medianMps,
    required this.freeFlowMps,
    required this.segmentCount,
  });
}

typedef _SpeedSegment = ({double speedMps, double meters});

List<_SpeedSegment> _segmentSpeeds(ScoredRoute route) {
  final freeFlow = inferredFreeFlowMps(route);
  if (route.usesDelayProxy || route.pts.length < 2) {
    final avg = route.seconds > 0 && route.meters > 0
        ? route.meters / route.seconds
        : freeFlow;
    return [(speedMps: avg, meters: route.totalM)];
  }

  final pts = route.pts;
  final segments = <_SpeedSegment>[];
  for (final iv in route.intervals) {
    final start = iv.startPolylinePointIndex ?? 0;
    final end = iv.endPolylinePointIndex;
    var meters = 0.0;
    for (var k = start + 1; k <= end && k < pts.length; k++) {
      meters += haversineScoring(pts[k - 1], pts[k]);
    }
    if (meters > 0) {
      segments.add((
        speedMps: bandSpeedMps(iv.speed, freeFlow),
        meters: meters,
      ));
    }
  }

  if (segments.isEmpty) {
    final avg = route.seconds > 0 && route.meters > 0
        ? route.meters / route.seconds
        : freeFlow;
    return [(speedMps: avg, meters: route.totalM)];
  }
  return segments;
}

double _distanceWeightedAverage(List<_SpeedSegment> segments) {
  var totalM = 0.0;
  var weighted = 0.0;
  for (final segment in segments) {
    totalM += segment.meters;
    weighted += segment.speedMps * segment.meters;
  }
  return totalM > 0 ? weighted / totalM : 0;
}

double _distanceWeightedMedian(List<_SpeedSegment> segments) {
  if (segments.isEmpty) return 0;
  final sorted = [...segments]
    ..sort((a, b) => a.speedMps.compareTo(b.speedMps));
  final totalM = sorted.fold<double>(0, (sum, s) => sum + s.meters);
  var cumulative = 0.0;
  final half = totalM / 2;
  for (final segment in sorted) {
    cumulative += segment.meters;
    if (cumulative >= half) return segment.speedMps;
  }
  return sorted.last.speedMps;
}

RouteSpeedEstimate computeRouteSpeedEstimate(ScoredRoute route) {
  final freeFlow = inferredFreeFlowMps(route);
  final segments = _segmentSpeeds(route);
  final average = route.seconds > 0 && route.meters > 0
      ? route.meters / route.seconds
      : _distanceWeightedAverage(segments);
  final median = _distanceWeightedMedian(segments);

  return RouteSpeedEstimate(
    averageMps: average,
    medianMps: median > 0 ? median : average,
    freeFlowMps: freeFlow,
    segmentCount: segments.length,
  );
}
