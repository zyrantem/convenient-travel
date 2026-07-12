import 'dart:math' as math;

import 'geo.dart';
import 'route_scoring.dart';

/// Soft influence cap — memory never adds more than 15% to calm metric.
const memoryMaxInfluenceFraction = 0.15;

enum DetourReason {
  traffic,
  roadClosed,
  shortcut,
  errand,
  wrongTurn,
  other,
}

enum AgainPreference { yes, sometimes, no }

class PreferredSegment {
  final List<LatLng> path;
  final DetourReason? reason;
  final AgainPreference preference;
  final DateTime updatedAt;

  const PreferredSegment({
    required this.path,
    this.reason,
    required this.preference,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
    'path': path.map((p) => {'lat': p.lat, 'lng': p.lng}).toList(),
    if (reason != null) 'reason': reason!.name,
    'preference': preference.name,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory PreferredSegment.fromJson(Map<String, dynamic> json) {
    final raw = json['path'] as List<dynamic>? ?? [];
    return PreferredSegment(
      path: raw
          .map(
            (e) => LatLng(
              lat: (e['lat'] as num).toDouble(),
              lng: (e['lng'] as num).toDouble(),
            ),
          )
          .toList(),
      reason: _reasonFromName(json['reason'] as String?),
      preference: _againFromName(json['preference'] as String?),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }
}

class AvoidSegment {
  final List<LatLng> path;
  final DetourReason? reason;
  final DateTime updatedAt;

  const AvoidSegment({
    required this.path,
    this.reason,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
    'path': path.map((p) => {'lat': p.lat, 'lng': p.lng}).toList(),
    if (reason != null) 'reason': reason!.name,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory AvoidSegment.fromJson(Map<String, dynamic> json) {
    final raw = json['path'] as List<dynamic>? ?? [];
    return AvoidSegment(
      path: raw
          .map(
            (e) => LatLng(
              lat: (e['lat'] as num).toDouble(),
              lng: (e['lng'] as num).toDouble(),
            ),
          )
          .toList(),
      reason: _reasonFromName(json['reason'] as String?),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }
}

class CorridorMemory {
  final String corridorId;
  final List<PreferredSegment> preferred;
  final List<AvoidSegment> avoided;
  final DateTime updatedAt;

  const CorridorMemory({
    required this.corridorId,
    this.preferred = const [],
    this.avoided = const [],
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
    'corridorId': corridorId,
    'preferred': preferred.map((e) => e.toJson()).toList(),
    'avoided': avoided.map((e) => e.toJson()).toList(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory CorridorMemory.fromJson(Map<String, dynamic> json) => CorridorMemory(
    corridorId: json['corridorId'] as String,
    preferred: (json['preferred'] as List<dynamic>? ?? [])
        .map((e) => PreferredSegment.fromJson(e as Map<String, dynamic>))
        .toList(),
    avoided: (json['avoided'] as List<dynamic>? ?? [])
        .map((e) => AvoidSegment.fromJson(e as Map<String, dynamic>))
        .toList(),
    updatedAt: DateTime.parse(json['updatedAt'] as String),
  );

  CorridorMemory copyWith({
    List<PreferredSegment>? preferred,
    List<AvoidSegment>? avoided,
    DateTime? updatedAt,
  }) => CorridorMemory(
    corridorId: corridorId,
    preferred: preferred ?? this.preferred,
    avoided: avoided ?? this.avoided,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}

DetourReason? _reasonFromName(String? name) {
  if (name == null) return null;
  for (final r in DetourReason.values) {
    if (r.name == name) return r;
  }
  return null;
}

AgainPreference _againFromName(String? name) {
  if (name == null) return AgainPreference.sometimes;
  for (final r in AgainPreference.values) {
    if (r.name == name) return r;
  }
  return AgainPreference.sometimes;
}

String _gridKey(double lat, double lng) {
  const cell = 0.005; // ~500m
  final glat = (lat / cell).floor();
  final glng = (lng / cell).floor();
  return '$glat,$glng';
}

String timeBucket(DateTime when) {
  if (when.weekday >= DateTime.saturday) return 'weekend';
  return when.hour < 12 ? 'weekday_am' : 'weekday_pm';
}

/// Stable corridor id from endpoints (place ids or geohash grid).
String buildCorridorId({
  String? originPlaceId,
  String? destPlaceId,
  LatLng? origin,
  LatLng? dest,
  DateTime? when,
}) {
  final bucket = timeBucket(when ?? DateTime.now());
  if (originPlaceId != null &&
      originPlaceId.isNotEmpty &&
      destPlaceId != null &&
      destPlaceId.isNotEmpty) {
    return '${originPlaceId}|${destPlaceId}|$bucket';
  }
  if (origin != null && dest != null) {
    return '${_gridKey(origin.lat, origin.lng)}|${_gridKey(dest.lat, dest.lng)}|$bucket';
  }
  return 'unknown|$bucket';
}

double _overlapMeters(List<LatLng> routePts, List<LatLng> segment, {double radius = 40}) {
  if (routePts.length < 2 || segment.isEmpty) return 0;
  var overlap = 0.0;
  for (final pt in segment) {
    final snap = snapToRoute(pt, routePts);
    if (snap.distanceFromRoute <= radius) {
      overlap += radius - snap.distanceFromRoute;
    }
  }
  return overlap;
}

double memoryAdjustedMetric(ScoredRoute route, CorridorMemory? memory) {
  if (memory == null) return route.calmMetric;
  var adjusted = route.calmMetric;
  final cap = route.calmMetric * memoryMaxInfluenceFraction + 60;

  for (final pref in memory.preferred) {
    if (pref.path.length < 2) continue;
    final overlap = _overlapMeters(route.pts, pref.path);
    if (overlap <= 0) continue;
    final boost = switch (pref.preference) {
      AgainPreference.yes => math.min(cap, overlap * 2.5),
      AgainPreference.sometimes => math.min(cap * 0.5, overlap * 1.2),
      AgainPreference.no => 0.0,
    };
    adjusted -= boost;
  }

  for (final avoid in memory.avoided) {
    if (avoid.path.length < 2) continue;
    final overlap = _overlapMeters(route.pts, avoid.path);
    if (overlap <= 0) continue;
    adjusted += math.min(cap, overlap * 3.0);
  }

  return adjusted;
}

ScoredRoute pickGlideRoute(
  List<ScoredRoute> pool,
  String pref, {
  CorridorMemory? memory,
}) {
  if (pool.isEmpty) throw StateError('empty pool');
  final alpha = alphaForPref(pref);
  final fastest = pool.first;
  final budget = fastest.seconds * (1 + alpha);
  final eligible = pool.where((r) => r.seconds <= budget).toList();
  if (eligible.isEmpty) return fastest;

  return eligible.reduce((best, r) {
    final bestMetric = memoryAdjustedMetric(best, memory);
    final rMetric = memoryAdjustedMetric(r, memory);
    return rMetric < bestMetric ? r : best;
  });
}

List<ScoredRoute> applyMemoryOrdering(
  List<ScoredRoute> pool,
  String pref, {
  CorridorMemory? memory,
}) {
  if (pool.isEmpty || memory == null) return pool;
  final sorted = [...pool]
    ..sort(
      (a, b) => memoryAdjustedMetric(a, memory)
          .compareTo(memoryAdjustedMetric(b, memory)),
    );
  return sorted;
}

CorridorMemory recordDetourFeedback({
  required CorridorMemory current,
  required List<LatLng> path,
  DetourReason? reason,
  AgainPreference? again,
}) {
  final simplified = _simplifyPath(path);
  if (simplified.length < 2) return current;

  final now = DateTime.now();
  if (again == AgainPreference.no || reason == DetourReason.wrongTurn) {
    return current.copyWith(
      avoided: [
        AvoidSegment(path: simplified, reason: reason, updatedAt: now),
        ...current.avoided,
      ].take(8).toList(),
      updatedAt: now,
    );
  }

  if (again == AgainPreference.yes || again == AgainPreference.sometimes) {
    return current.copyWith(
      preferred: [
        PreferredSegment(
          path: simplified,
          reason: reason,
          preference: again!,
          updatedAt: now,
        ),
        ...current.preferred,
      ].take(8).toList(),
      updatedAt: now,
    );
  }

  return current.copyWith(updatedAt: now);
}

List<LatLng> _simplifyPath(List<LatLng> path) {
  if (path.length <= 6) return List.from(path);
  final step = (path.length / 6).ceil();
  final out = <LatLng>[];
  for (var i = 0; i < path.length; i += step) {
    out.add(path[i]);
  }
  if (out.last != path.last) out.add(path.last);
  return out;
}

/// First [meters] of route polyline for revert-overlap check.
List<LatLng> routePrefix(ScoredRoute route, double meters) {
  final pts = route.pts;
  if (pts.length < 2) return pts;
  var walked = 0.0;
  final out = <LatLng>[pts.first];
  for (var i = 0; i < pts.length - 1; i++) {
    final seg = haversine(pts[i], pts[i + 1]);
    if (walked + seg >= meters) {
      final frac = seg > 0 ? (meters - walked) / seg : 0.0;
      out.add(
        LatLng(
          lat: pts[i].lat + (pts[i + 1].lat - pts[i].lat) * frac,
          lng: pts[i].lng + (pts[i + 1].lng - pts[i].lng) * frac,
        ),
      );
      return out;
    }
    walked += seg;
    out.add(pts[i + 1]);
  }
  return out;
}

double revertOverlapScore(ScoredRoute candidate, ScoredRoute abandoned) {
  final prefix = routePrefix(abandoned, 300);
  return _overlapMeters(candidate.pts, prefix, radius: 50);
}
