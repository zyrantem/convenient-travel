import 'dart:math' as math;

import 'route_memory.dart';
import 'user_preference_profile.dart';

/// Blend weight for historical (pattern) vs live traffic anomaly delay.
const trafficPatternBlendAlpha = 0.6;

/// Blend weight for typical vs actual trip time in flow score denominator.
const tripTimeBlendBeta = 0.5;


const signalBucketMultipliers = {
  'weekday_am': 1.15,
  'weekday_pm': 1.35,
  'weekend': 0.9,
};

enum SpeedBand { normal, slow, trafficJam }

SpeedBand speedBandFromApi(String? s) {
  switch (s) {
    case 'SLOW':
      return SpeedBand.slow;
    case 'TRAFFIC_JAM':
      return SpeedBand.trafficJam;
    default:
      return SpeedBand.normal;
  }
}

class LatLng {
  final double lat;
  final double lng;

  const LatLng({required this.lat, required this.lng});
}

class RouteStep {
  final int? distanceMeters;
  final dynamic staticDuration;
  final double? endLat;
  final double? endLng;
  final NavInstruction? navigationInstruction;

  const RouteStep({
    this.distanceMeters,
    this.staticDuration,
    this.endLat,
    this.endLng,
    this.navigationInstruction,
  });
}

class NavInstruction {
  final String? instructions;
  final String? maneuver;

  const NavInstruction({this.instructions, this.maneuver});
}

class SpeedInterval {
  final int? startPolylinePointIndex;
  final int endPolylinePointIndex;
  final SpeedBand speed;

  const SpeedInterval({
    this.startPolylinePointIndex,
    required this.endPolylinePointIndex,
    required this.speed,
  });
}

class TurnBreakdown {
  final int unprotectedLeft;
  final int merge;
  final int roundabout;
  final int simpleRight;
  final int simple;
  final int complex;

  const TurnBreakdown({
    this.unprotectedLeft = 0,
    this.merge = 0,
    this.roundabout = 0,
    this.simpleRight = 0,
    this.simple = 0,
    this.complex = 0,
  });

  factory TurnBreakdown.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const TurnBreakdown();
    return TurnBreakdown(
      unprotectedLeft: (json['unprotectedLeft'] as num?)?.toInt() ?? 0,
      merge: (json['merge'] as num?)?.toInt() ?? 0,
      roundabout: (json['roundabout'] as num?)?.toInt() ?? 0,
      simpleRight: (json['simpleRight'] as num?)?.toInt() ?? 0,
      simple: (json['simple'] as num?)?.toInt() ?? 0,
      complex: (json['complex'] as num?)?.toInt() ?? 0,
    );
  }

  int get total =>
      unprotectedLeft + merge + roundabout + simpleRight + simple + complex;
}

class RouteFrictionPayload {
  final int version;
  final int lightClusters;
  final int stopClusters;
  final int stopStartChains;
  final double clusterPenaltySeconds;
  final double sequencePenaltySeconds;
  final double roadQualityPenaltySeconds;
  final TurnBreakdown turnBreakdown;

  const RouteFrictionPayload({
    this.version = 1,
    this.lightClusters = 0,
    this.stopClusters = 0,
    this.stopStartChains = 0,
    this.clusterPenaltySeconds = 0,
    this.sequencePenaltySeconds = 0,
    this.roadQualityPenaltySeconds = 0,
    this.turnBreakdown = const TurnBreakdown(),
  });

  factory RouteFrictionPayload.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const RouteFrictionPayload();
    return RouteFrictionPayload(
      version: (json['version'] as num?)?.toInt() ?? 1,
      lightClusters: (json['lightClusters'] as num?)?.toInt() ?? 0,
      stopClusters: (json['stopClusters'] as num?)?.toInt() ?? 0,
      stopStartChains: (json['stopStartChains'] as num?)?.toInt() ?? 0,
      clusterPenaltySeconds:
          (json['clusterPenaltySeconds'] as num?)?.toDouble() ?? 0,
      sequencePenaltySeconds:
          (json['sequencePenaltySeconds'] as num?)?.toDouble() ?? 0,
      roadQualityPenaltySeconds:
          (json['roadQualityPenaltySeconds'] as num?)?.toDouble() ?? 0,
      turnBreakdown: TurnBreakdown.fromJson(
        json['turnBreakdown'] as Map<String, dynamic>?,
      ),
    );
  }

  bool get isEmpty =>
      lightClusters == 0 &&
      stopStartChains == 0 &&
      clusterPenaltySeconds == 0 &&
      sequencePenaltySeconds == 0 &&
      roadQualityPenaltySeconds == 0 &&
      turnBreakdown.total == 0;
}

enum CalmSignalKind { light, stop, bump }

CalmSignalKind? calmSignalKindFromApi(String? value) => switch (value) {
      'light' => CalmSignalKind.light,
      'stop' => CalmSignalKind.stop,
      'bump' => CalmSignalKind.bump,
      _ => null,
    };

class CalmSignalEvent {
  final CalmSignalKind kind;
  final double lat;
  final double lng;
  final int distanceAlongRouteM;

  const CalmSignalEvent({
    required this.kind,
    required this.lat,
    required this.lng,
    this.distanceAlongRouteM = 0,
  });

  factory CalmSignalEvent.fromJson(Map<String, dynamic> json) {
    final kind = calmSignalKindFromApi(json['type'] as String?) ??
        CalmSignalKind.light;
    return CalmSignalEvent(
      kind: kind,
      lat: (json['lat'] as num?)?.toDouble() ?? 0,
      lng: (json['lng'] as num?)?.toDouble() ?? 0,
      distanceAlongRouteM:
          (json['distanceAlongRouteM'] as num?)?.toInt() ?? 0,
    );
  }
}

List<CalmSignalEvent> parseCalmSignalEvents(dynamic raw) {
  if (raw is! List) return const [];
  return [
    for (final item in raw)
      if (item is Map<String, dynamic>) CalmSignalEvent.fromJson(item),
  ];
}

class CalmSignals {
  final int trafficSignals;
  final int stopSigns;
  final int speedBumps;
  final int turns;
  final double signalsPerKm;

  const CalmSignals({
    this.trafficSignals = 0,
    this.stopSigns = 0,
    this.speedBumps = 0,
    this.turns = 0,
    this.signalsPerKm = 0,
  });

  factory CalmSignals.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const CalmSignals();
    return CalmSignals(
      trafficSignals: (json['trafficSignals'] as num?)?.toInt() ?? 0,
      stopSigns: (json['stopSigns'] as num?)?.toInt() ?? 0,
      speedBumps: (json['speedBumps'] as num?)?.toInt() ?? 0,
      turns: (json['turns'] as num?)?.toInt() ?? 0,
      signalsPerKm: (json['signalsPerKm'] as num?)?.toDouble() ?? 0,
    );
  }

  bool get isEmpty =>
      trafficSignals == 0 && stopSigns == 0 && speedBumps == 0 && turns == 0;
}

class GoogleRoute {
  final dynamic duration;
  final dynamic staticDuration;
  final dynamic typicalDuration;
  final int? distanceMeters;
  final String? encodedPolyline;
  final List<SpeedInterval> speedReadingIntervals;
  final List<RouteStep> steps;
  final CalmSignals calmSignals;
  final List<CalmSignalEvent> calmSignalEvents;
  final RouteFrictionPayload routeFriction;
  final String? candidateSource;

  GoogleRoute({
    this.duration,
    this.staticDuration,
    this.typicalDuration,
    this.distanceMeters,
    this.encodedPolyline,
    this.speedReadingIntervals = const [],
    this.steps = const [],
    this.calmSignals = const CalmSignals(),
    this.calmSignalEvents = const [],
    this.routeFriction = const RouteFrictionPayload(),
    this.candidateSource,
  });

  factory GoogleRoute.fromJson(Map<String, dynamic> json) {
    final polyline = json['polyline'] as Map<String, dynamic>?;
    final advisory = json['travelAdvisory'] as Map<String, dynamic>?;
    final intervalsRaw =
        advisory?['speedReadingIntervals'] as List<dynamic>? ?? [];
    final intervals = intervalsRaw.map((iv) {
      final m = iv as Map<String, dynamic>;
      return SpeedInterval(
        startPolylinePointIndex: m['startPolylinePointIndex'] as int?,
        endPolylinePointIndex: m['endPolylinePointIndex'] as int? ?? 0,
        speed: speedBandFromApi(m['speed'] as String?),
      );
    }).toList();

    final steps = <RouteStep>[];
    final legs = json['legs'] as List<dynamic>? ?? [];
    for (final leg in legs) {
      final legSteps =
          (leg as Map<String, dynamic>)['steps'] as List<dynamic>? ?? [];
      for (final s in legSteps) {
        final sm = s as Map<String, dynamic>;
        final ni = sm['navigationInstruction'] as Map<String, dynamic>?;
        final endLoc = sm['endLocation']?['latLng'] as Map<String, dynamic>?;
        steps.add(
          RouteStep(
            distanceMeters: sm['distanceMeters'] as int?,
            staticDuration: sm['staticDuration'],
            endLat: (endLoc?['latitude'] as num?)?.toDouble(),
            endLng: (endLoc?['longitude'] as num?)?.toDouble(),
            navigationInstruction: ni == null
                ? null
                : NavInstruction(
                    instructions: ni['instructions'] as String?,
                    maneuver: ni['maneuver'] as String?,
                  ),
          ),
        );
      }
    }

    return GoogleRoute(
      duration: json['duration'],
      staticDuration: json['staticDuration'],
      typicalDuration: json['typicalDuration'],
      distanceMeters: json['distanceMeters'] as int?,
      encodedPolyline: polyline?['encodedPolyline'] as String?,
      speedReadingIntervals: intervals,
      steps: steps,
      calmSignals: CalmSignals.fromJson(
        json['calmSignals'] as Map<String, dynamic>?,
      ),
      calmSignalEvents: parseCalmSignalEvents(json['calmSignalEvents']),
      routeFriction: RouteFrictionPayload.fromJson(
        json['routeFriction'] as Map<String, dynamic>?,
      ),
      candidateSource: json['candidateSource'] as String?,
    );
  }
}

class ScoredRoute {
  final List<LatLng> pts;
  final List<SpeedInterval> intervals;
  final int seconds;
  final int typicalSeconds;
  final int effectiveTripSeconds;
  final int meters;
  final double totalM;
  final double slowM;
  final double jamM;
  final List<RouteStep> steps;
  final double discomfort;
  final int trafficDelay;
  final bool usesDelayProxy;
  final int congestedPct;
  final CalmSignals calmSignals;
  final List<CalmSignalEvent> calmSignalEvents;
  final RouteFrictionPayload routeFriction;
  final String? candidateSource;
  final double signalDelaySeconds;
  final double calmMetric;
  final int flowScore;
  final String? disqualifiedReason;

  const ScoredRoute({
    required this.pts,
    required this.intervals,
    required this.seconds,
    this.typicalSeconds = 0,
    this.effectiveTripSeconds = 0,
    required this.meters,
    required this.totalM,
    required this.slowM,
    required this.jamM,
    required this.steps,
    required this.discomfort,
    required this.trafficDelay,
    required this.usesDelayProxy,
    required this.congestedPct,
    this.calmSignals = const CalmSignals(),
    this.calmSignalEvents = const [],
    this.routeFriction = const RouteFrictionPayload(),
    this.candidateSource,
    this.signalDelaySeconds = 0,
    this.calmMetric = 0,
    this.flowScore = 0,
    this.disqualifiedReason,
  });

  bool get isDisqualified => disqualifiedReason != null;
}

const _segmentSlowSpeedFactor = 0.55;
const _segmentJamSpeedFactor = 0.15;
const _defaultFreeFlowMps = 11.0;

bool isComplexTurnManeuver(String? maneuver) {
  if (maneuver == null) return false;
  const complex = {
    'TURN_LEFT',
    'TURN_RIGHT',
    'TURN_SHARP_LEFT',
    'TURN_SHARP_RIGHT',
    'UTURN_LEFT',
    'UTURN_RIGHT',
    'ROUNDABOUT_LEFT',
    'ROUNDABOUT_RIGHT',
  };
  return complex.contains(maneuver);
}

bool isSimpleTurnManeuver(String? maneuver) {
  if (maneuver == null) return false;
  const simple = {
    'TURN_SLIGHT_LEFT',
    'TURN_SLIGHT_RIGHT',
    'FORK_LEFT',
    'FORK_RIGHT',
    'RAMP_LEFT',
    'RAMP_RIGHT',
    'MERGE',
  };
  return simple.contains(maneuver);
}

({int simple, int complex}) countTurnTypes(List<RouteStep> steps) {
  var simple = 0;
  var complex = 0;
  for (final step in steps) {
    final maneuver = step.navigationInstruction?.maneuver;
    if (isComplexTurnManeuver(maneuver)) {
      complex++;
    } else if (isSimpleTurnManeuver(maneuver)) {
      simple++;
    }
  }
  return (simple: simple, complex: complex);
}

double signalBucketMultiplier(DateTime? departureTime) {
  final bucket = timeBucket(departureTime ?? DateTime.now());
  return signalBucketMultipliers[bucket] ?? 1.0;
}

double blendedTrafficDelaySeconds({
  required int durationSeconds,
  required int staticSeconds,
  required int typicalSeconds,
  required double segmentDelay,
  required bool hasSegmentTraffic,
}) {
  final typical = typicalSeconds > 0 ? typicalSeconds : durationSeconds;
  final patternDelay = math.max(0, typical - staticSeconds).toDouble();
  final liveFromDuration = math.max(0, durationSeconds - typical).toDouble();
  final liveAnomaly = hasSegmentTraffic ? segmentDelay : liveFromDuration;

  if (typicalSeconds <= 0 && staticSeconds > 0) {
    final proxy = math.max(0, durationSeconds - staticSeconds).toDouble();
    return proxy;
  }

  return trafficPatternBlendAlpha * patternDelay +
      (1 - trafficPatternBlendAlpha) * liveAnomaly;
}

int effectiveTripSecondsForScore({
  required int durationSeconds,
  required int typicalSeconds,
}) {
  final typical = typicalSeconds > 0 ? typicalSeconds : durationSeconds;
  return (tripTimeBlendBeta * typical + (1 - tripTimeBlendBeta) * durationSeconds)
      .round();
}

RouteFrictionFeatures frictionFeaturesFromRoute({
  required CalmSignals signals,
  required List<RouteStep> steps,
  required double trafficExtraSeconds,
  RouteFrictionPayload? friction,
  DateTime? departureTime,
}) {
  final payload = friction ?? const RouteFrictionPayload();
  final turns = countTurnTypes(steps);
  var simpleTurns = turns.simple;
  var complexTurns = turns.complex;

  if (payload.turnBreakdown.total > 0) {
    simpleTurns = payload.turnBreakdown.simple +
        payload.turnBreakdown.simpleRight +
        payload.turnBreakdown.roundabout;
    complexTurns = payload.turnBreakdown.complex +
        payload.turnBreakdown.unprotectedLeft +
        payload.turnBreakdown.merge;
  } else if (simpleTurns + complexTurns == 0 && signals.turns > 0) {
    simpleTurns = signals.turns;
  }

  final bucketMul = signalBucketMultiplier(departureTime);

  return RouteFrictionFeatures(
    lights: signals.trafficSignals,
    stops: signals.stopSigns,
    bumps: signals.speedBumps,
    simpleTurns: simpleTurns,
    complexTurns: complexTurns,
    trafficExtraSeconds: trafficExtraSeconds,
    signalBucketMultiplier: bucketMul,
    clusterPenaltySeconds: payload.clusterPenaltySeconds,
    sequencePenaltySeconds: payload.sequencePenaltySeconds,
    roadQualityPenaltySeconds: payload.roadQualityPenaltySeconds,
    unprotectedLeftTurns: payload.turnBreakdown.unprotectedLeft,
    mergeTurns: payload.turnBreakdown.merge,
  );
}

double computeSignalDelaySeconds(
  CalmSignals s, {
  List<RouteStep> steps = const [],
  RouteFrictionPayload? friction,
  DateTime? departureTime,
}) {
  final features = frictionFeaturesFromRoute(
    signals: s,
    steps: steps,
    trafficExtraSeconds: 0,
    friction: friction,
    departureTime: departureTime,
  );
  return calculateUserFriction(
    features,
    UserPreferenceProfile.defaults(),
  );
}

double freeFlowMps(double totalM, int staticSeconds) {
  if (staticSeconds > 0 && totalM > 0) return totalM / staticSeconds;
  return _defaultFreeFlowMps;
}

/// Implied uncongested speed for a scored route.
double inferredFreeFlowMps(ScoredRoute route) {
  final staticSeconds = route.trafficDelay > 0
      ? route.seconds - route.trafficDelay
      : route.seconds;
  return freeFlowMps(route.totalM, staticSeconds);
}

/// Approximate speed for a traffic band relative to free-flow.
double bandSpeedMps(SpeedBand band, double freeFlow) {
  switch (band) {
    case SpeedBand.slow:
      return freeFlow * _segmentSlowSpeedFactor;
    case SpeedBand.trafficJam:
      return freeFlow * _segmentJamSpeedFactor;
    case SpeedBand.normal:
      return freeFlow;
  }
}

double segmentDelaySeconds(double slowM, double jamM, double freeFlowMps) {
  final speed = freeFlowMps <= 0 ? _defaultFreeFlowMps : freeFlowMps;
  var extra = 0.0;
  if (slowM > 0) {
    extra += slowM / (speed * _segmentSlowSpeedFactor) - slowM / speed;
  }
  if (jamM > 0) {
    extra += jamM / (speed * _segmentJamSpeedFactor) - jamM / speed;
  }
  return extra;
}

int computeFlowScore(double calmMetricSeconds, int tripSeconds) {
  if (tripSeconds <= 0) return 0;
  return (100 * tripSeconds / (tripSeconds + calmMetricSeconds))
      .round()
      .clamp(0, 100);
}

const _weight = {
  SpeedBand.normal: 0,
  SpeedBand.slow: 1,
  SpeedBand.trafficJam: 3,
};

int parseDurationSec(dynamic d) {
  if (d == null) return 0;
  if (d is num) return d.round();
  final s = d.toString().trim();
  final match = RegExp(r'^(\d+)').firstMatch(s);
  if (match != null) return int.parse(match.group(1)!);
  return int.tryParse(s) ?? 0;
}

List<LatLng> decodePolyline(String str) {
  var i = 0;
  var lat = 0;
  var lng = 0;
  final out = <LatLng>[];
  const f = 1e5;
  while (i < str.length) {
    var r = 1;
    var s = 0;
    int b;
    do {
      b = str.codeUnitAt(i++) - 63 - 1;
      r += b << s;
      s += 5;
    } while (b >= 0x1f);
    lat += (r & 1) != 0 ? ~(r >> 1) : (r >> 1);
    r = 1;
    s = 0;
    do {
      b = str.codeUnitAt(i++) - 63 - 1;
      r += b << s;
      s += 5;
    } while (b >= 0x1f);
    lng += (r & 1) != 0 ? ~(r >> 1) : (r >> 1);
    out.add(LatLng(lat: lat / f, lng: lng / f));
  }
  return out;
}

double haversineScoring(LatLng a, LatLng b) {
  const r = 6371000.0;
  double rad(double x) => x * math.pi / 180;
  final dLat = rad(b.lat - a.lat);
  final dLng = rad(b.lng - a.lng);
  final h =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(a.lat)) *
          math.cos(rad(b.lat)) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return 2 * r * math.asin(math.sqrt(h));
}

String? disqualifyRoute(ScoredRoute route) {
  final km = route.meters / 1000;
  if (route.calmSignals.trafficSignals > 15 && km > 0 && km < 3) {
    return 'too_many_lights_short_route';
  }
  final lights = route.calmSignals.trafficSignals;
  final chains = route.routeFriction.stopStartChains;
  final chainLimit = math.max(12, (lights * 0.55).ceil());
  if (chains >= chainLimit && km > 0 && km < 4) {
    return 'too_many_stop_start_chains';
  }
  return null;
}

ScoredRoute scoreRoute(
  GoogleRoute route, {
  UserPreferenceProfile? profile,
  DateTime? departureTime,
}) {
  final frictionProfile = profile ?? UserPreferenceProfile.defaults();
  final encoded = route.encodedPolyline ?? '';
  final pts = decodePolyline(encoded);
  final intervals = route.speedReadingIntervals.isNotEmpty
      ? route.speedReadingIntervals
      : [
          SpeedInterval(
            startPolylinePointIndex: 0,
            endPolylinePointIndex: pts.length - 1,
            speed: SpeedBand.normal,
          ),
        ];

  var discomfort = 0.0;
  var slow = 0.0;
  var jam = 0.0;
  var total = 0.0;
  for (var k = 1; k < pts.length; k++) {
    total += haversineScoring(pts[k - 1], pts[k]);
  }

  for (final iv in intervals) {
    final s = iv.startPolylinePointIndex ?? 0;
    final e = iv.endPolylinePointIndex;
    var d = 0.0;
    for (var k = s + 1; k <= e && k < pts.length; k++) {
      d += haversineScoring(pts[k - 1], pts[k]);
    }
    discomfort += d * (_weight[iv.speed] ?? 0);
    if (iv.speed == SpeedBand.slow) slow += d;
    if (iv.speed == SpeedBand.trafficJam) jam += d;
  }

  final seconds = parseDurationSec(route.duration);
  final staticSeconds = route.staticDuration != null
      ? parseDurationSec(route.staticDuration)
      : seconds;
  final typicalSeconds = route.typicalDuration != null
      ? parseDurationSec(route.typicalDuration)
      : 0;
  final trafficDelay = math.max(0, seconds - staticSeconds);
  final hasSegmentTraffic = slow + jam > 0;
  if (!hasSegmentTraffic && trafficDelay > 0) {
    discomfort = trafficDelay.toDouble();
  }

  final steps = route.steps
      .where((s) => s.navigationInstruction?.instructions != null)
      .toList();

  final signals = route.calmSignals;
  final friction = route.routeFriction;
  final flowSpeed = freeFlowMps(total, staticSeconds);
  final segmentDelay = hasSegmentTraffic
      ? segmentDelaySeconds(slow, jam, flowSpeed)
      : trafficDelay.toDouble();
  final trafficDelaySeconds = blendedTrafficDelaySeconds(
    durationSeconds: seconds,
    staticSeconds: staticSeconds,
    typicalSeconds: typicalSeconds,
    segmentDelay: segmentDelay,
    hasSegmentTraffic: hasSegmentTraffic,
  );
  final frictionFeatures = frictionFeaturesFromRoute(
    signals: signals,
    steps: steps,
    trafficExtraSeconds: trafficDelaySeconds,
    friction: friction,
    departureTime: departureTime,
  );
  final signalDelay = calculateUserFriction(
    RouteFrictionFeatures(
      lights: frictionFeatures.lights,
      stops: frictionFeatures.stops,
      bumps: frictionFeatures.bumps,
      simpleTurns: frictionFeatures.simpleTurns,
      complexTurns: frictionFeatures.complexTurns,
      trafficExtraSeconds: 0,
      signalBucketMultiplier: frictionFeatures.signalBucketMultiplier,
      clusterPenaltySeconds: frictionFeatures.clusterPenaltySeconds,
      sequencePenaltySeconds: frictionFeatures.sequencePenaltySeconds,
      roadQualityPenaltySeconds: frictionFeatures.roadQualityPenaltySeconds,
      unprotectedLeftTurns: frictionFeatures.unprotectedLeftTurns,
      mergeTurns: frictionFeatures.mergeTurns,
    ),
    frictionProfile,
  );
  final calmMetric = calculateUserFriction(frictionFeatures, frictionProfile);
  final effectiveTrip = effectiveTripSecondsForScore(
    durationSeconds: seconds,
    typicalSeconds: typicalSeconds,
  );
  final flowScore = computeFlowScore(calmMetric, effectiveTrip);

  final scored = ScoredRoute(
    pts: pts,
    intervals: intervals,
    seconds: seconds,
    typicalSeconds: typicalSeconds > 0 ? typicalSeconds : seconds,
    effectiveTripSeconds: effectiveTrip,
    meters: route.distanceMeters ?? 0,
    totalM: total,
    slowM: slow,
    jamM: jam,
    steps: steps,
    discomfort: discomfort,
    trafficDelay: trafficDelay,
    usesDelayProxy: !hasSegmentTraffic && trafficDelay > 0,
    congestedPct: hasSegmentTraffic
        ? (total > 0 ? ((slow + jam) / total * 100).round() : 0)
        : (seconds > 0 ? (trafficDelay / seconds * 100).round() : 0),
    calmSignals: signals,
    calmSignalEvents: route.calmSignalEvents,
    routeFriction: friction,
    candidateSource: route.candidateSource,
    signalDelaySeconds: signalDelay,
    calmMetric: calmMetric,
    flowScore: flowScore,
  );

  return ScoredRoute(
    pts: scored.pts,
    intervals: scored.intervals,
    seconds: scored.seconds,
    typicalSeconds: scored.typicalSeconds,
    effectiveTripSeconds: scored.effectiveTripSeconds,
    meters: scored.meters,
    totalM: scored.totalM,
    slowM: scored.slowM,
    jamM: scored.jamM,
    steps: scored.steps,
    discomfort: scored.discomfort,
    trafficDelay: scored.trafficDelay,
    usesDelayProxy: scored.usesDelayProxy,
    congestedPct: scored.congestedPct,
    calmSignals: scored.calmSignals,
    calmSignalEvents: scored.calmSignalEvents,
    routeFriction: scored.routeFriction,
    candidateSource: scored.candidateSource,
    signalDelaySeconds: scored.signalDelaySeconds,
    calmMetric: scored.calmMetric,
    flowScore: scored.flowScore,
    disqualifiedReason: disqualifyRoute(scored),
  );
}

double rankMetric(ScoredRoute r) => r.calmMetric;

int poolRelativeScore(ScoredRoute r, List<ScoredRoute> pool) {
  final vals = pool.map(rankMetric).toList();
  final minV = vals.reduce(math.min);
  final maxV = vals.reduce(math.max);
  if (maxV == minV) return 100;
  return ((100 * (maxV - rankMetric(r))) / (maxV - minV)).round();
}

@Deprecated('Use flowScore for UI; poolRelativeScore for internal comparisons.')
int calmScore(ScoredRoute r, List<ScoredRoute> pool) =>
    poolRelativeScore(r, pool);

ScoredRoute pickCalmRoute(List<ScoredRoute> routes, double alpha) {
  final eligible = routes.where((r) => !r.isDisqualified).toList();
  final pool = eligible.isNotEmpty ? eligible : routes;
  final sorted = [...pool]..sort((a, b) => a.seconds.compareTo(b.seconds));
  final fastest = sorted.first;
  final budget = fastest.seconds * (1 + alpha);
  final inBudget = sorted.where((r) => r.seconds <= budget).toList();
  return inBudget.reduce(
    (best, r) => r.calmMetric < best.calmMetric ? r : best,
  );
}

double alphaForPref(String pref) => pref == 'moving' ? 0.15 : 0.04;

List<ScoredRoute> scoreRoutes(
  List<GoogleRoute> rawRoutes, {
  UserPreferenceProfile? profile,
  DateTime? departureTime,
}) {
  return rawRoutes
      .where((r) => r.encodedPolyline != null && r.encodedPolyline!.isNotEmpty)
      .map((r) => scoreRoute(r, profile: profile, departureTime: departureTime))
      .where((r) => r.seconds > 0)
      .toList()
    ..sort((a, b) => a.seconds.compareTo(b.seconds));
}

class RankedRoute {
  final ScoredRoute route;
  final int rank;
  final String? disqualifiedReason;

  const RankedRoute({
    required this.route,
    required this.rank,
    this.disqualifiedReason,
  });
}

List<RankedRoute> rankRoutes(List<ScoredRoute> pool) {
  final eligible = pool.where((r) => !r.isDisqualified).toList();
  final disqualified = pool.where((r) => r.isDisqualified).toList();
  final sorted = [...eligible]..sort((a, b) {
    final cmp = a.calmMetric.compareTo(b.calmMetric);
    if (cmp != 0) return cmp;
    return a.seconds.compareTo(b.seconds);
  });
  final ranked = <RankedRoute>[];
  var i = 1;
  for (final r in sorted) {
    ranked.add(RankedRoute(route: r, rank: i++));
  }
  for (final r in disqualified) {
    ranked.add(
      RankedRoute(
        route: r,
        rank: ranked.length + 1,
        disqualifiedReason: r.disqualifiedReason,
      ),
    );
  }
  return ranked;
}

List<ScoredRoute> topRankedRoutes(List<ScoredRoute> pool, {int count = 3}) {
  return rankRoutes(pool)
      .where((r) => r.disqualifiedReason == null)
      .take(count)
      .map((r) => r.route)
      .toList();
}

String previewStateFromRoutes(
  ScoredRoute fastest,
  ScoredRoute calm,
  List<ScoredRoute> pool,
) {
  if (identical(fastest, calm)) return 'agree';
  if ((calm.flowScore - fastest.flowScore).abs() <= 3) return 'agree';
  return 'tradeoff';
}

List<GoogleRoute> parseGoogleRoutes(List<dynamic>? routes) {
  if (routes == null) return [];
  return routes
      .map((r) => GoogleRoute.fromJson(r as Map<String, dynamic>))
      .toList();
}
