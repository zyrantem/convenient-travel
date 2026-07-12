import 'package:flutter_test/flutter_test.dart';
import 'package:glide_mobile/core/detour_tracker.dart';
import 'package:glide_mobile/core/navigation_engine.dart';
import 'package:glide_mobile/core/route_scoring.dart';
import 'package:glide_mobile/core/reroute.dart';

NavFix _fix(double lat, double lng, {double speed = 8}) => NavFix(
  lat: lat,
  lng: lng,
  accuracy: 10,
  speed: speed,
);

ScoredRoute _scoredFromPts(List<LatLng> pts, {double calmMetric = 1000}) {
  final raw = GoogleRoute.fromJson({
    'duration': '600s',
    'staticDuration': '540s',
    'distanceMeters': 5000,
    'polyline': {'encodedPolyline': '_p~iF~ps|U_ulLnnqC_mqNvxq`@'},
    'calmSignals': {'trafficSignals': 2, 'stopSigns': 1},
  });
  final base = scoreRoutes([raw]).first;
  return ScoredRoute(
    pts: pts,
    intervals: base.intervals,
    seconds: base.seconds,
    meters: base.meters,
    totalM: base.totalM,
    slowM: base.slowM,
    jamM: base.jamM,
    steps: base.steps,
    discomfort: base.discomfort,
    trafficDelay: base.trafficDelay,
    usesDelayProxy: base.usesDelayProxy,
    congestedPct: base.congestedPct,
    calmSignals: base.calmSignals,
    signalDelaySeconds: base.signalDelaySeconds,
    calmMetric: calmMetric,
    flowScore: computeFlowScore(calmMetric, base.seconds),
  );
}

void main() {
  group('DetourTracker', () {
    test('does not start detour from brief GPS noise', () {
      final tracker = DetourTracker();
      final route = _scoredFromPts([
        const LatLng(lat: 51.1, lng: 17.0),
        const LatLng(lat: 51.11, lng: 17.01),
      ]);
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      for (var i = 0; i < 5; i++) {
        tracker.onFix(
          fix: _fix(51.1005, 17.0005),
          at: t0.add(Duration(seconds: i)),
          route: route,
          isDriving: true,
        );
      }
      expect(tracker.segments, isEmpty);
    });

    test('records detour after sustained off-route driving', () {
      final tracker = DetourTracker();
      final route = _scoredFromPts([
        const LatLng(lat: 51.1, lng: 17.0),
        const LatLng(lat: 51.11, lng: 17.0),
      ]);
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      for (var i = 0; i < 20; i++) {
        tracker.onFix(
          fix: _fix(51.105, 17.05 + i * 0.0001),
          at: t0.add(Duration(seconds: i)),
          route: route,
          isDriving: true,
        );
      }
      expect(tracker.isDetouring || tracker.segments.isNotEmpty, isTrue);
    });
  });

  group('evaluateRecoveryRoute', () {
    test('rejects same route fingerprint', () {
      final pts = [
        const LatLng(lat: 51.1, lng: 17.0),
        const LatLng(lat: 51.2, lng: 17.1),
      ];
      final active = _scoredFromPts(pts);
      final result = evaluateRecoveryRoute([active], 'moving', active);
      expect(result, isNull);
    });

    test('picks alternate glide route', () {
      final active = _scoredFromPts([
        const LatLng(lat: 51.1, lng: 17.0),
        const LatLng(lat: 51.2, lng: 17.1),
      ]);
      final alt = _scoredFromPts(
        [
          const LatLng(lat: 51.15, lng: 17.05),
          const LatLng(lat: 51.25, lng: 17.15),
        ],
        calmMetric: active.calmMetric + 50,
      );
      final result = evaluateRecoveryRoute([alt, active], 'moving', active);
      expect(result, isNotNull);
      expect(result!.route.pts.first.lat, closeTo(51.15, 0.01));
    });
  });
}
