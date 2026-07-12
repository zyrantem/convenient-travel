import 'dart:math' as math;

import 'navigation_engine.dart';
import 'route_scoring.dart';

/// Speed that distinguishes driving from walking (~14 km/h).
const driveStartSpeedMps = 4.0;

/// Sustained driving speed required before the trip clock starts.
const driveStartMinDurationSec = 5;

/// Fallback: this much progress along the route also starts the trip.
const driveStartAlongRouteMeters = 120;

enum TripOutcome {
  /// Navigation open but no driving movement detected yet.
  neverStarted,

  /// User ended navigation before reaching the destination.
  endedEarly,

  /// Reached the destination.
  completed,
}

enum TripPhase {
  waitingToDrive,
  driving,
}

class TripProgress {
  final TripOutcome outcome;
  final TripPhase phaseAtEnd;
  final DateTime? drivingStartedAt;
  final DateTime? endedAt;
  final int drivenMeters;
  final int drivenSeconds;
  final int routeMeters;
  final int routeSeconds;
  final double completionFraction;

  const TripProgress({
    required this.outcome,
    required this.phaseAtEnd,
    this.drivingStartedAt,
    this.endedAt,
    required this.drivenMeters,
    required this.drivenSeconds,
    required this.routeMeters,
    required this.routeSeconds,
    required this.completionFraction,
  });

  bool get hasStartedDriving => drivingStartedAt != null;
  bool get completed => outcome == TripOutcome.completed;
  bool get endedEarly => outcome == TripOutcome.endedEarly;
  bool get neverStarted => outcome == TripOutcome.neverStarted;

  int get remainingMeters =>
      (routeMeters - drivenMeters).clamp(0, routeMeters);
}

class TripTracker {
  TripPhase phase = TripPhase.waitingToDrive;
  DateTime? drivingStartedAt;
  double? _remainingAtDriveStart;
  double? _lastRemaining;
  double? _initialRemaining;
  DateTime? _movingSince;
  TripOutcome? _outcome;

  void reset() {
    phase = TripPhase.waitingToDrive;
    drivingStartedAt = null;
    _remainingAtDriveStart = null;
    _lastRemaining = null;
    _initialRemaining = null;
    _movingSince = null;
    _outcome = null;
  }

  bool get isDriving => phase == TripPhase.driving;

  void onNavUpdate({
    required NavFix fix,
    required DateTime at,
    required double remainingMeters,
    required bool arrived,
  }) {
    _initialRemaining ??= remainingMeters;
    _lastRemaining = remainingMeters;

    if (phase == TripPhase.waitingToDrive) {
      _tryStartDriving(fix, at, remainingMeters);
    }

    if (arrived && phase == TripPhase.driving) {
      _outcome = TripOutcome.completed;
      _lastRemaining = 0;
    }
  }

  TripProgress buildProgress({
    required ScoredRoute route,
    required bool arrived,
    DateTime? endedAt,
  }) {
    final now = endedAt ?? DateTime.now();
    final outcome = _resolveOutcome(arrived);
    final drivenMeters = _drivenMeters(route.meters.toDouble(), arrived);
    final drivenSeconds = drivingStartedAt == null
        ? 0
        : now.difference(drivingStartedAt!).inSeconds.clamp(0, 86400);
    final completionFraction = route.meters > 0
        ? (drivenMeters / route.meters).clamp(0.0, 1.0)
        : 0.0;

    return TripProgress(
      outcome: outcome,
      phaseAtEnd: phase,
      drivingStartedAt: drivingStartedAt,
      endedAt: now,
      drivenMeters: drivenMeters.round(),
      drivenSeconds: drivenSeconds,
      routeMeters: route.meters,
      routeSeconds: route.seconds,
      completionFraction: arrived ? 1.0 : completionFraction,
    );
  }

  TripOutcome _resolveOutcome(bool arrived) {
    if (_outcome == TripOutcome.completed || arrived) {
      return TripOutcome.completed;
    }
    if (phase == TripPhase.waitingToDrive) {
      return TripOutcome.neverStarted;
    }
    return TripOutcome.endedEarly;
  }

  double _drivenMeters(double routeMeters, bool arrived) {
    if (drivingStartedAt == null || _remainingAtDriveStart == null) return 0;
    final endRemaining = arrived ? 0.0 : (_lastRemaining ?? _remainingAtDriveStart!);
    return (_remainingAtDriveStart! - endRemaining).clamp(0, routeMeters);
  }

  void _tryStartDriving(
    NavFix fix,
    DateTime at,
    double remainingMeters,
  ) {
    final speed = _effectiveSpeed(fix);
    if (speed != null && speed >= driveStartSpeedMps) {
      _movingSince ??= at;
      if (at.difference(_movingSince!).inSeconds >= driveStartMinDurationSec) {
        _beginDriving(at, remainingMeters);
        return;
      }
    } else {
      _movingSince = null;
    }

    final initialRemaining = _initialRemaining;
    if (initialRemaining != null) {
      final alongRoute = initialRemaining - remainingMeters;
      if (alongRoute >= driveStartAlongRouteMeters) {
        _beginDriving(at, remainingMeters);
      }
    }
  }

  void _beginDriving(DateTime at, double remainingMeters) {
    if (phase == TripPhase.driving) return;
    phase = TripPhase.driving;
    drivingStartedAt = at;
    _remainingAtDriveStart = remainingMeters;
    _movingSince = null;
  }

  double? _effectiveSpeed(NavFix fix) {
    if (fix.speed != null && fix.speed! >= 0) return fix.speed;
    return null;
  }
}

int scalePredictedSignals(int count, double completionFraction) {
  if (count <= 0) return 0;
  if (completionFraction >= 1.0) return count;
  return math.max(0, (count * completionFraction).round());
}
