import 'package:flutter_test/flutter_test.dart';
import 'package:glide_mobile/core/navigation_engine.dart';
import 'package:glide_mobile/core/route_scoring.dart';
import 'package:glide_mobile/core/trip_tracker.dart';

NavFix _fix({double speed = 0}) => NavFix(
  lat: 52.0,
  lng: 21.0,
  accuracy: 10,
  speed: speed,
);

ScoredRoute _route({int meters = 10000}) {
  final raw = GoogleRoute.fromJson({
    'duration': '600s',
    'staticDuration': '540s',
    'distanceMeters': meters,
    'polyline': {'encodedPolyline': '_p~iF~ps|U_ulLnnqC_mqNvxq`@'},
    'calmSignals': {
      'trafficSignals': 10,
      'stopSigns': 4,
    },
  });
  return scoreRoutes([raw]).first;
}

void main() {
  group('TripTracker', () {
    test('does not start until sustained driving speed', () {
      final tracker = TripTracker();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      for (var i = 0; i < 4; i++) {
        tracker.onNavUpdate(
          fix: _fix(speed: 5),
          at: t0.add(Duration(seconds: i)),
          remainingMeters: 9000,
          arrived: false,
        );
      }

      expect(tracker.isDriving, isFalse);
    });

    test('starts driving after sustained speed threshold', () {
      final tracker = TripTracker();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      for (var i = 0; i <= 5; i++) {
        tracker.onNavUpdate(
          fix: _fix(speed: 5),
          at: t0.add(Duration(seconds: i)),
          remainingMeters: 9000 - (i * 20),
          arrived: false,
        );
      }

      expect(tracker.isDriving, isTrue);
      expect(tracker.drivingStartedAt, t0.add(const Duration(seconds: 5)));
    });

    test('starts driving after enough progress along route', () {
      final tracker = TripTracker();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      tracker.onNavUpdate(
        fix: _fix(speed: 0),
        at: t0,
        remainingMeters: 9000,
        arrived: false,
      );
      tracker.onNavUpdate(
        fix: _fix(speed: 0),
        at: t0.add(const Duration(seconds: 30)),
        remainingMeters: 8850,
        arrived: false,
      );

      expect(tracker.isDriving, isTrue);
    });

    test('reports partial progress when ended early', () {
      final tracker = TripTracker();
      final route = _route();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      for (var i = 0; i <= 5; i++) {
        tracker.onNavUpdate(
          fix: _fix(speed: 5),
          at: t0.add(Duration(seconds: i)),
          remainingMeters: 8000,
          arrived: false,
        );
      }
      tracker.onNavUpdate(
        fix: _fix(speed: 5),
        at: t0.add(const Duration(minutes: 10)),
        remainingMeters: 5000,
        arrived: false,
      );

      final progress = tracker.buildProgress(
        route: route,
        arrived: false,
        endedAt: t0.add(const Duration(minutes: 10)),
      );

      expect(progress.endedEarly, isTrue);
      expect(progress.drivenMeters, 3000);
      expect(progress.drivenSeconds, 595);
      expect(progress.completionFraction, closeTo(0.3, 0.01));
    });

    test('reports completed trip on arrival', () {
      final tracker = TripTracker();
      final route = _route();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      for (var i = 0; i <= 5; i++) {
        tracker.onNavUpdate(
          fix: _fix(speed: 5),
          at: t0.add(Duration(seconds: i)),
          remainingMeters: 8000,
          arrived: false,
        );
      }
      tracker.onNavUpdate(
        fix: _fix(speed: 0),
        at: t0.add(const Duration(minutes: 20)),
        remainingMeters: 10,
        arrived: true,
      );

      final progress = tracker.buildProgress(
        route: route,
        arrived: true,
        endedAt: t0.add(const Duration(minutes: 20)),
      );

      expect(progress.completed, isTrue);
      expect(progress.completionFraction, 1.0);
      expect(progress.drivenMeters, greaterThan(7000));
    });

    test('never started when ended before driving', () {
      final tracker = TripTracker();
      final route = _route();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      tracker.onNavUpdate(
        fix: _fix(speed: 0),
        at: t0,
        remainingMeters: 9000,
        arrived: false,
      );

      final progress = tracker.buildProgress(
        route: route,
        arrived: false,
        endedAt: t0.add(const Duration(minutes: 2)),
      );

      expect(progress.neverStarted, isTrue);
      expect(progress.drivenMeters, 0);
    });
  });

  group('scalePredictedSignals', () {
    test('scales predicted stops for partial route', () {
      expect(scalePredictedSignals(10, 0.3), 3);
      expect(scalePredictedSignals(4, 1.0), 4);
    });
  });
}
