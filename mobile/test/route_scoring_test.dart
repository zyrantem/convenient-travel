import 'package:flutter_test/flutter_test.dart';
import 'package:glide_mobile/core/route_comparison.dart';
import 'package:glide_mobile/core/route_scoring.dart';
import 'package:glide_mobile/core/user_preference_profile.dart';

ScoredRoute _minimalScored({
  int seconds = 600,
  int typicalSeconds = 580,
  int lights = 0,
  int flowScore = 80,
  double calmMetric = 100,
  int stopStartChains = 0,
  int meters = 5000,
}) {
  return ScoredRoute(
    pts: [],
    intervals: [],
    seconds: seconds,
    typicalSeconds: typicalSeconds,
    effectiveTripSeconds: effectiveTripSecondsForScore(
      durationSeconds: seconds,
      typicalSeconds: typicalSeconds,
    ),
    meters: meters,
    totalM: meters.toDouble(),
    slowM: 0,
    jamM: 0,
    steps: [],
    discomfort: 0,
    trafficDelay: 0,
    usesDelayProxy: false,
    congestedPct: 0,
    calmSignals: CalmSignals(trafficSignals: lights),
    routeFriction: RouteFrictionPayload(stopStartChains: stopStartChains),
    signalDelaySeconds: 0,
    calmMetric: calmMetric,
    flowScore: flowScore,
  );
}

void main() {
  test('CalmSignals and RouteFriction parsed from route JSON', () {
    final route = GoogleRoute.fromJson({
      'duration': '600s',
      'staticDuration': '540s',
      'typicalDuration': '580s',
      'distanceMeters': 5000,
      'polyline': {'encodedPolyline': '_p~iF~ps|U_ulLnnqC_mqNvxq`@'},
      'calmSignals': {
        'trafficSignals': 5,
        'stopSigns': 2,
        'speedBumps': 1,
        'turns': 8,
        'signalsPerKm': 1.0,
      },
      'routeFriction': {
        'version': 1,
        'lightClusters': 1,
        'stopStartChains': 2,
        'clusterPenaltySeconds': 15,
        'sequencePenaltySeconds': 30,
        'roadQualityPenaltySeconds': 8,
        'turnBreakdown': {'unprotectedLeft': 1, 'merge': 1},
      },
      'candidateSource': 'fast',
      'calmSignalEvents': [
        {'type': 'light', 'lat': 51.11, 'lng': 17.04, 'distanceAlongRouteM': 120},
        {'type': 'stop', 'lat': 51.12, 'lng': 17.05, 'distanceAlongRouteM': 340},
      ],
    });
    expect(route.calmSignals.trafficSignals, 5);
    expect(route.calmSignalEvents.length, 2);
    expect(route.calmSignalEvents.first.kind, CalmSignalKind.light);
    expect(route.calmSignalEvents.last.kind, CalmSignalKind.stop);
    expect(route.typicalDuration, '580s');
    expect(route.routeFriction.lightClusters, 1);
    expect(route.candidateSource, 'fast');
  });

  test('blended traffic delay mixes pattern and live anomaly', () {
    final delay = blendedTrafficDelaySeconds(
      durationSeconds: 720,
      staticSeconds: 540,
      typicalSeconds: 680,
      segmentDelay: 50,
      hasSegmentTraffic: true,
    );
    // pattern = 140, live = 50
    expect(delay, closeTo(0.6 * 140 + 0.4 * 50, 0.01));
  });

  test('effective trip time blends typical and duration', () {
    expect(
      effectiveTripSecondsForScore(durationSeconds: 600, typicalSeconds: 500),
      550,
    );
  });

  test('typicalDuration changes flow score for same friction', () {
    final baseJson = {
      'duration': '600s',
      'staticDuration': '540s',
      'distanceMeters': 10000,
      'polyline': {'encodedPolyline': '_p~iF~ps|U_ulLnnqC_mqNvxq`@'},
      'calmSignals': {'trafficSignals': 5, 'stopSigns': 0, 'speedBumps': 0},
    };
    final morning = scoreRoute(
      GoogleRoute.fromJson({...baseJson, 'typicalDuration': '550s'}),
    );
    final evening = scoreRoute(
      GoogleRoute.fromJson({...baseJson, 'typicalDuration': '620s'}),
    );
    expect(evening.flowScore, isNot(equals(morning.flowScore)));
  });

  test('signal delay uses bucket and cycle factor', () {
    const signals = CalmSignals(
      trafficSignals: 10,
      stopSigns: 2,
      speedBumps: 1,
      turns: 4,
    );
    final delay = computeSignalDelaySeconds(signals);
    final raw = 10 * 25 + 2 * 12 + 8 + 4 * 5;
    expect(delay, lessThan(raw));
    expect(delay, greaterThan(raw * 0.3));
  });

  test('pickCalmRoute prefers lower calmMetric within budget', () {
    final fast = _minimalScored(seconds: 600, calmMetric: 160, flowScore: 79);
    final calm = _minimalScored(
      seconds: 630,
      calmMetric: 80,
      flowScore: 89,
      lights: 2,
    );
    final smoother = _minimalScored(
      seconds: 620,
      calmMetric: 45,
      flowScore: 93,
      lights: 1,
    );
    final picked = pickCalmRoute([fast, calm, smoother], 0.05);
    expect(picked.calmMetric, 45);
    expect(picked.flowScore, greaterThan(fast.flowScore));
  });

  test('disqualifyRoute rejects too many lights on short route', () {
    final bad = _minimalScored(lights: 20, meters: 2500, stopStartChains: 0);
    expect(disqualifyRoute(bad), 'too_many_lights_short_route');
  });

  test('disqualifyRoute rejects extreme stop-start chains on short routes', () {
    final bad = _minimalScored(
      lights: 10,
      meters: 3500,
      stopStartChains: 15,
    );
    expect(disqualifyRoute(bad), 'too_many_stop_start_chains');
  });

  test('disqualifyRoute allows typical urban light spacing', () {
    final urban = _minimalScored(
      lights: 34,
      meters: 11000,
      stopStartChains: 8,
    );
    expect(disqualifyRoute(urban), isNull);
  });

  test('rankRoutes puts disqualified routes last', () {
    final good = _minimalScored(calmMetric: 50, flowScore: 90);
    final badBase = _minimalScored(
      calmMetric: 30,
      flowScore: 95,
      lights: 20,
      meters: 2000,
      stopStartChains: 15,
    );
    final bad = ScoredRoute(
      pts: badBase.pts,
      intervals: badBase.intervals,
      seconds: badBase.seconds,
      typicalSeconds: badBase.typicalSeconds,
      effectiveTripSeconds: badBase.effectiveTripSeconds,
      meters: badBase.meters,
      totalM: badBase.totalM,
      slowM: badBase.slowM,
      jamM: badBase.jamM,
      steps: badBase.steps,
      discomfort: badBase.discomfort,
      trafficDelay: badBase.trafficDelay,
      usesDelayProxy: badBase.usesDelayProxy,
      congestedPct: badBase.congestedPct,
      calmSignals: badBase.calmSignals,
      routeFriction: badBase.routeFriction,
      signalDelaySeconds: badBase.signalDelaySeconds,
      calmMetric: badBase.calmMetric,
      flowScore: badBase.flowScore,
      disqualifiedReason: disqualifyRoute(badBase),
    );
    final ranked = rankRoutes([bad, good]);
    expect(ranked.first.route, good);
    expect(ranked.last.disqualifiedReason, isNotNull);
  });

  test('compareRoutes produces trade-off deltas', () {
    final a = _minimalScored(seconds: 600, lights: 10, flowScore: 70);
    final b = _minimalScored(seconds: 630, lights: 4, flowScore: 85);
    final cmp = compareRoutes(a, b);
    expect(cmp.lightsDelta, -6);
    expect(cmp.minutesDelta, greaterThan(0));
    expect(cmp.flowScoreDelta, greaterThan(0));
    expect(formatTradeoffSummary(cmp), contains('fewer lights'));
  });

  test('flowScore is higher when calmMetric is lower for same duration', () {
    expect(computeFlowScore(200, 1000), greaterThan(computeFlowScore(400, 1000)));
  });

  test('personalized profile increases friction for light-sensitive users', () {
    final raw = GoogleRoute.fromJson({
      'duration': '600s',
      'staticDuration': '600s',
      'distanceMeters': 10000,
      'polyline': {'encodedPolyline': '_p~iF~ps|U_ulLnnqC_mqNvxq`@'},
      'calmSignals': {
        'trafficSignals': 10,
        'stopSigns': 0,
        'speedBumps': 0,
        'turns': 0,
      },
    });
    final neutral = scoreRoute(raw);
    final sensitive = scoreRoute(
      raw,
      profile: UserPreferenceProfile.defaults().copyWith(
        multipliers: {
          for (final c in FrictionCategory.values) c: 1.0,
          FrictionCategory.lights: 2.0,
        },
      ),
    );
    expect(sensitive.calmMetric, greaterThan(neutral.calmMetric));
    expect(sensitive.flowScore, lessThan(neutral.flowScore));
  });
}
