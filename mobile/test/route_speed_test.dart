import 'package:flutter_test/flutter_test.dart';
import 'package:glide_mobile/core/navigation_engine.dart';
import 'package:glide_mobile/core/route_scoring.dart';
import 'package:glide_mobile/core/route_speed.dart';
import 'package:glide_mobile/core/speed_tracker.dart';

ScoredRoute _routeWithIntervals({
  int meters = 10000,
  int seconds = 600,
  int staticSeconds = 540,
  List<Map<String, dynamic>> intervals = const [],
}) {
  final raw = GoogleRoute.fromJson({
    'duration': '${seconds}s',
    'staticDuration': '${staticSeconds}s',
    'distanceMeters': meters,
    'polyline': {'encodedPolyline': '_p~iF~ps|U_ulLnnqC_mqNvxq`@'},
    'calmSignals': {
      'trafficSignals': 10,
      'stopSigns': 4,
    },
    if (intervals.isNotEmpty)
      'travelAdvisory': {
        'speedReadingIntervals': intervals,
      },
  });
  return scoreRoutes([raw]).first;
}

NavFix _fix({double speed = 8, double accuracy = 10}) => NavFix(
  lat: 52.0,
  lng: 21.0,
  accuracy: accuracy,
  speed: speed,
);

void main() {
  group('computeRouteSpeedEstimate', () {
    test('uses distance over duration for average', () {
      final route = _routeWithIntervals(meters: 10000, seconds: 500);
      final estimate = computeRouteSpeedEstimate(route);

      expect(estimate.averageMps, closeTo(20, 0.01));
      expect(estimate.segmentCount, greaterThan(0));
    });

    test('computes lower median when slow segments dominate distance', () {
      final route = _routeWithIntervals(
        meters: 10000,
        seconds: 700,
        staticSeconds: 500,
        intervals: [
          {
            'startPolylinePointIndex': 0,
            'endPolylinePointIndex': 4,
            'speed': 'SLOW',
          },
          {
            'startPolylinePointIndex': 4,
            'endPolylinePointIndex': 8,
            'speed': 'NORMAL',
          },
        ],
      );
      final estimate = computeRouteSpeedEstimate(route);

      expect(estimate.medianMps, lessThan(estimate.freeFlowMps));
      expect(estimate.averageMps, lessThan(estimate.freeFlowMps));
    });
  });

  group('SpeedTracker', () {
    test('records samples only while driving', () {
      final tracker = SpeedTracker();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      tracker.onFix(fix: _fix(speed: 10), at: t0, isDriving: false);
      tracker.onFix(fix: _fix(speed: 12), at: t0.add(const Duration(seconds: 1)), isDriving: true);

      expect(tracker.currentSpeedMps, 12);
      expect(tracker.liveMedianMps, 12);

      final summary = tracker.buildSummary();
      expect(summary.sampleCount, 1);
      expect(summary.medianMps, 12);
    });

    test('prefers distance-based average when provided', () {
      final tracker = SpeedTracker();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      for (var i = 0; i < 5; i++) {
        tracker.onFix(
          fix: _fix(speed: 10.0 + i),
          at: t0.add(Duration(seconds: i)),
          isDriving: true,
        );
      }

      final summary = tracker.buildSummary(distanceAvgMps: 15);
      expect(summary.averageMps, 15);
      expect(summary.sampleCount, 5);
    });

    test('drops noisy fixes', () {
      final tracker = SpeedTracker();
      tracker.onFix(
        fix: _fix(speed: 12, accuracy: 80),
        at: DateTime(2026, 1, 1),
        isDriving: true,
      );

      expect(tracker.buildSummary().sampleCount, 0);
    });
  });
}
