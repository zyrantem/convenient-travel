import 'dart:math' as math;

import 'route_scoring.dart';

const _r = 6371000.0;

double rad(double x) => x * math.pi / 180;

double haversine(LatLng a, LatLng b) {
  final dLat = rad(b.lat - a.lat);
  final dLng = rad(b.lng - a.lng);
  final h =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(a.lat)) *
          math.cos(rad(b.lat)) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return 2 * _r * math.asin(math.sqrt(h));
}

double bearing(LatLng a, LatLng b) {
  final lat1 = rad(a.lat);
  final lat2 = rad(b.lat);
  final dLng = rad(b.lng - a.lng);
  final y = math.sin(dLng) * math.cos(lat2);
  final x =
      math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

String formatMeters(double m) {
  if (m >= 1000) return '${(m / 1000).toStringAsFixed(1)} km';
  if (m >= 100) return '${(m / 10).round() * 10} m';
  return '${math.max(0, m.round())} m';
}

class SnapResult {
  final LatLng point;
  final int index;
  final double distanceFromRoute;
  final double distanceAlongRoute;

  const SnapResult({
    required this.point,
    required this.index,
    required this.distanceFromRoute,
    required this.distanceAlongRoute,
  });
}

LatLng projectOnSegment(LatLng p, LatLng a, LatLng b) {
  final dx = b.lng - a.lng;
  final dy = b.lat - a.lat;
  if (dx == 0 && dy == 0) return a;
  final t = math.max(
    0,
    math.min(
      1,
      ((p.lng - a.lng) * dx + (p.lat - a.lat) * dy) / (dx * dx + dy * dy),
    ),
  );
  return LatLng(lat: a.lat + t * dy, lng: a.lng + t * dx);
}

SnapResult snapToRoute(LatLng position, List<LatLng> pts) {
  if (pts.isEmpty) {
    return SnapResult(
      point: position,
      index: 0,
      distanceFromRoute: 0,
      distanceAlongRoute: 0,
    );
  }
  if (pts.length == 1) {
    return SnapResult(
      point: pts[0],
      index: 0,
      distanceFromRoute: haversine(position, pts[0]),
      distanceAlongRoute: 0,
    );
  }

  var bestDist = double.infinity;
  var bestPoint = pts[0];
  var bestIndex = 0;
  var bestAlong = 0.0;
  var along = 0.0;

  for (var i = 0; i < pts.length - 1; i++) {
    final a = pts[i];
    final b = pts[i + 1];
    final segLen = haversine(a, b);
    final projected = projectOnSegment(position, a, b);
    final d = haversine(position, projected);
    final frac = segLen > 0 ? haversine(a, projected) / segLen : 0.0;
    final alongHere = along + frac * segLen;

    if (d < bestDist) {
      bestDist = d;
      bestPoint = projected;
      bestIndex = i;
      bestAlong = alongHere;
    }
    along += segLen;
  }

  return SnapResult(
    point: bestPoint,
    index: bestIndex,
    distanceFromRoute: bestDist,
    distanceAlongRoute: bestAlong,
  );
}

double polylineLength(List<LatLng> pts, [int fromIndex = 0]) {
  var total = 0.0;
  for (var i = fromIndex; i < pts.length - 1; i++) {
    total += haversine(pts[i], pts[i + 1]);
  }
  return total;
}

double distanceAlongPolyline(List<LatLng> pts, int fromIndex, int toIndex) {
  var total = 0.0;
  final end = math.min(toIndex, pts.length - 1);
  for (var i = fromIndex; i < end; i++) {
    total += haversine(pts[i], pts[i + 1]);
  }
  return total;
}

class AlongRoutePoint {
  final LatLng point;
  final int index;
  final double heading;

  const AlongRoutePoint({
    required this.point,
    required this.index,
    required this.heading,
  });
}

/// Point [meters] from the start of [pts], constrained to the polyline.
AlongRoutePoint pointAtDistanceAlongRoute(List<LatLng> pts, double meters) {
  if (pts.isEmpty) {
    return const AlongRoutePoint(
      point: LatLng(lat: 0, lng: 0),
      index: 0,
      heading: 0,
    );
  }
  if (pts.length == 1 || meters <= 0) {
    final h = pts.length > 1 ? bearing(pts[0], pts[1]) : 0.0;
    return AlongRoutePoint(point: pts[0], index: 0, heading: h);
  }

  var remaining = meters;
  for (var i = 0; i < pts.length - 1; i++) {
    final a = pts[i];
    final b = pts[i + 1];
    final segLen = haversine(a, b);
    if (remaining <= segLen || i == pts.length - 2) {
      final frac = segLen > 0 ? (remaining / segLen).clamp(0.0, 1.0) : 0.0;
      return AlongRoutePoint(
        point: LatLng(
          lat: a.lat + (b.lat - a.lat) * frac,
          lng: a.lng + (b.lng - a.lng) * frac,
        ),
        index: i,
        heading: bearing(a, b),
      );
    }
    remaining -= segLen;
  }

  final last = pts.length - 1;
  return AlongRoutePoint(
    point: pts[last],
    index: last - 1,
    heading: bearing(pts[last - 1], pts[last]),
  );
}

double smoothHeading(double from, double to, double factor) {
  final delta = ((to - from + 540) % 360) - 180;
  return (from + delta * factor + 360) % 360;
}

double metersPerPixel(double lat, double zoom) =>
    156543.03392 * math.cos(rad(lat)) / math.pow(2, zoom);

/// Move [origin] [meters] along [headingDeg] (clockwise from north).
LatLng offsetByHeading(LatLng origin, double meters, double headingDeg) {
  if (meters == 0) return origin;
  final bearingRad = rad(headingDeg);
  final angular = meters / _r;
  final lat1 = rad(origin.lat);
  final lng1 = rad(origin.lng);
  final lat2 = math.asin(
    math.sin(lat1) * math.cos(angular) +
        math.cos(lat1) * math.sin(angular) * math.cos(bearingRad),
  );
  final lng2 = lng1 +
      math.atan2(
        math.sin(bearingRad) * math.sin(angular) * math.cos(lat1),
        math.cos(angular) - math.sin(lat1) * math.sin(lat2),
      );
  return LatLng(lat: lat2 * 180 / math.pi, lng: lng2 * 180 / math.pi);
}
