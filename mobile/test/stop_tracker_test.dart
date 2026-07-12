import 'package:flutter_test/flutter_test.dart';
import 'package:glide_mobile/core/navigation_engine.dart';
import 'package:glide_mobile/core/route_scoring.dart';
import 'package:glide_mobile/core/stop_tracker.dart';

NavFix _fix({double speed = 0, double accuracy = 10}) => NavFix(
  lat: 52.0,
  lng: 21.0,
  accuracy: accuracy,
  speed: speed,
);

void main() {
  group('StopTracker', () {
    test('ignores short pauses below minimum duration', () {
      final tracker = StopTracker();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      tracker.onFix(fix: _fix(speed: 0), at: t0, nearDestination: false);
      tracker.onFix(
        fix: _fix(speed: 0),
        at: t0.add(const Duration(seconds: 8)),
        nearDestination: false,
      );
      tracker.onFix(
        fix: _fix(speed: 4),
        at: t0.add(const Duration(seconds: 10)),
        nearDestination: false,
      );
      tracker.finalize(nearDestination: false, at: t0.add(const Duration(seconds: 10)));

      expect(tracker.stops, isEmpty);
    });

    test('records a stop after minimum duration and resume speed', () {
      final tracker = StopTracker();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      tracker.onFix(fix: _fix(speed: 0), at: t0, nearDestination: false);
      tracker.onFix(
        fix: _fix(speed: 0),
        at: t0.add(const Duration(seconds: 15)),
        nearDestination: false,
      );
      tracker.onFix(
        fix: _fix(speed: 4),
        at: t0.add(const Duration(seconds: 40)),
        nearDestination: false,
      );
      tracker.finalize(nearDestination: false, at: t0.add(const Duration(seconds: 40)));

      expect(tracker.stops, hasLength(1));
      expect(tracker.stops.first.durationSeconds, 40);
      expect(tracker.totalStoppedSeconds, 40);
    });

    test('counts multiple stops separated by movement', () {
      final tracker = StopTracker();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      void stopAt(int startSec, int endSec) {
        tracker.onFix(
          fix: _fix(speed: 0),
          at: t0.add(Duration(seconds: startSec)),
          nearDestination: false,
        );
        tracker.onFix(
          fix: _fix(speed: 0),
          at: t0.add(Duration(seconds: startSec + stopMinDurationSec)),
          nearDestination: false,
        );
        tracker.onFix(
          fix: _fix(speed: 5),
          at: t0.add(Duration(seconds: endSec)),
          nearDestination: false,
        );
      }

      stopAt(0, 30);
      stopAt(60, 90);
      tracker.finalize(nearDestination: false, at: t0.add(const Duration(seconds: 90)));

      expect(tracker.stops, hasLength(2));
    });

    test('excludes stops that begin near destination', () {
      final tracker = StopTracker();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      tracker.onFix(fix: _fix(speed: 0), at: t0, nearDestination: true);
      tracker.onFix(
        fix: _fix(speed: 0),
        at: t0.add(const Duration(seconds: 30)),
        nearDestination: true,
      );
      tracker.finalize(nearDestination: true);

      expect(tracker.stops, isEmpty);
    });

    test('finalizes in-progress stop before destination zone', () {
      final tracker = StopTracker();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      tracker.onFix(fix: _fix(speed: 0), at: t0, nearDestination: false);
      tracker.onFix(
        fix: _fix(speed: 0),
        at: t0.add(const Duration(seconds: 20)),
        nearDestination: false,
      );
      tracker.onFix(
        fix: _fix(speed: 0),
        at: t0.add(const Duration(seconds: 35)),
        nearDestination: true,
      );
      tracker.finalize(nearDestination: true);

      expect(tracker.stops, hasLength(1));
      expect(tracker.stops.first.durationSeconds, 35);
    });

    test('drops fixes with poor accuracy', () {
      final tracker = StopTracker();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      tracker.onFix(
        fix: _fix(speed: 0, accuracy: 80),
        at: t0,
        nearDestination: false,
      );
      tracker.onFix(
        fix: _fix(speed: 0, accuracy: 80),
        at: t0.add(const Duration(seconds: 30)),
        nearDestination: false,
      );
      tracker.finalize(nearDestination: false, at: t0.add(const Duration(seconds: 30)));

      expect(tracker.stops, isEmpty);
    });

    test('hysteresis ignores brief speed spikes during a stop', () {
      final tracker = StopTracker();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      tracker.onFix(fix: _fix(speed: 0), at: t0, nearDestination: false);
      tracker.onFix(
        fix: _fix(speed: 0),
        at: t0.add(const Duration(seconds: 15)),
        nearDestination: false,
      );
      tracker.onFix(
        fix: _fix(speed: 1.8),
        at: t0.add(const Duration(seconds: 20)),
        nearDestination: false,
      );
      tracker.onFix(
        fix: _fix(speed: 0),
        at: t0.add(const Duration(seconds: 25)),
        nearDestination: false,
      );
      tracker.onFix(
        fix: _fix(speed: 4),
        at: t0.add(const Duration(seconds: 50)),
        nearDestination: false,
      );
      tracker.finalize(nearDestination: false, at: t0.add(const Duration(seconds: 50)));

      expect(tracker.stops, hasLength(1));
      expect(tracker.stops.first.durationSeconds, 50);
    });
  });

  group('TripStopSummary', () {
    test('predicted count combines lights and stop signs', () {
      final route = GoogleRoute.fromJson({
        'duration': '600s',
        'staticDuration': '540s',
        'distanceMeters': 5000,
        'polyline': {'encodedPolyline': '_p~iF~ps|U_ulLnnqC_mqNvxq`@'},
        'calmSignals': {
          'trafficSignals': 5,
          'stopSigns': 2,
          'speedBumps': 1,
          'turns': 8,
        },
      });
      final scored = scoreRoutes([route]).first;
      final tracker = StopTracker();
      final summary = TripStopSummary.fromRoute(scored, tracker);

      expect(summary.predictedCount, 7);
      expect(summary.predictedLights, 5);
      expect(summary.predictedStopSigns, 2);
    });
  });
}
