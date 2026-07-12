import 'dart:math' as math;

import 'detour_tracker.dart';
import 'geo.dart';
import 'navigation_engine.dart';
import 'route_scoring.dart';
import 'speed_tracker.dart';
import 'trip_tracker.dart';

/// Minimum time below the stop speed before a pause counts as a stop.
const stopMinDurationSec = 12;

/// Speed below this (m/s) starts a potential stop. ~4.3 km/h.
const stopEnterSpeedMps = 1.2;

/// Speed above this (m/s) ends a stop. Hysteresis reduces GPS flicker.
const stopExitSpeedMps = 2.5;

/// Ignore fixes worse than this — noisy speed readings are dropped.
const stopMaxAccuracyMeters = 35;

/// Stops that begin within this distance of the destination are excluded.
const stopDestinationRadiusMeters = 50;

class TripResult {
  final TripProgress progress;
  final TripStopSummary stops;
  final List<DetourSegment> detours;
  final List<LatLng> drivenPath;
  final SpeedSummary speed;

  const TripResult({
    required this.progress,
    required this.stops,
    this.detours = const [],
    this.drivenPath = const [],
    this.speed = SpeedSummary.empty,
  });
}

class RecordedStop {
  final DateTime startedAt;
  final DateTime endedAt;
  final int durationSeconds;

  const RecordedStop({
    required this.startedAt,
    required this.endedAt,
    required this.durationSeconds,
  });
}

class TripStopSummary {
  final int predictedCount;
  final int predictedLights;
  final int predictedStopSigns;
  final int actualCount;
  final int totalStoppedSeconds;
  final List<RecordedStop> stops;

  const TripStopSummary({
    required this.predictedCount,
    required this.predictedLights,
    required this.predictedStopSigns,
    required this.actualCount,
    required this.totalStoppedSeconds,
    required this.stops,
  });

  factory TripStopSummary.fromRoute(
    ScoredRoute route,
    StopTracker tracker, {
    double completionFraction = 1.0,
  }) {
    final signals = route.calmSignals;
    final fraction = completionFraction.clamp(0.0, 1.0);
    final predictedLights = scalePredictedSignals(signals.trafficSignals, fraction);
    final predictedStopSigns = scalePredictedSignals(signals.stopSigns, fraction);
    return TripStopSummary(
      predictedCount: predictedLights + predictedStopSigns,
      predictedLights: predictedLights,
      predictedStopSigns: predictedStopSigns,
      actualCount: tracker.stops.length,
      totalStoppedSeconds: tracker.totalStoppedSeconds,
      stops: List.unmodifiable(tracker.stops),
    );
  }

  bool get hasPredicted => predictedCount > 0;
  bool get hasActual => actualCount > 0;
}

int predictedStopCount(CalmSignals signals) =>
    signals.trafficSignals + signals.stopSigns;

String formatStoppedDuration(int seconds) {
  if (seconds < 60) return '${seconds}s';
  final mins = (seconds / 60).round();
  return mins == 1 ? '1 min' : '$mins min';
}

class StopTracker {
  final List<RecordedStop> stops = [];

  DateTime? _pendingSince;
  DateTime? _activeSince;
  NavFix? _prevFix;
  DateTime? _prevAt;
  bool _wasMoving = true;

  void reset() {
    stops.clear();
    _pendingSince = null;
    _activeSince = null;
    _prevFix = null;
    _prevAt = null;
    _wasMoving = true;
  }

  int get totalStoppedSeconds =>
      stops.fold(0, (sum, stop) => sum + stop.durationSeconds);

  void onFix({
    required NavFix fix,
    required DateTime at,
    required bool nearDestination,
  }) {
    if (fix.accuracy > stopMaxAccuracyMeters) return;

    final speed = _effectiveSpeed(fix, at);
    final slow = speed == null || speed < stopEnterSpeedMps;
    final moving = speed != null && speed >= stopExitSpeedMps;

    if (nearDestination) {
      _discardPending();
      if (_activeSince != null) {
        _finalizeActive(at);
      }
      _prevFix = fix;
      _prevAt = at;
      _wasMoving = false;
      return;
    }

    if (moving) {
      _wasMoving = true;
      if (_activeSince != null) {
        _finalizeActive(at);
      } else {
        _discardPending();
      }
    } else if (slow) {
      if (_activeSince != null) {
        // Still in a confirmed stop; wait for moving signal.
      } else if (_pendingSince == null) {
        _pendingSince = at;
      } else {
        final elapsed = at.difference(_pendingSince!).inSeconds;
        if (elapsed >= stopMinDurationSec) {
          _activeSince = _pendingSince;
          _pendingSince = null;
        }
      }
      _wasMoving = false;
    } else {
      // Speed between enter/exit thresholds — hold state to avoid flicker.
      if (_activeSince == null && _pendingSince != null && !_wasMoving) {
        // Keep pending timer running.
      } else if (_activeSince == null) {
        _discardPending();
      }
    }

    _prevFix = fix;
    _prevAt = at;
  }

  void finalize({required bool nearDestination, DateTime? at}) {
    final now = at ?? DateTime.now();
    if (nearDestination) {
      _discardPending();
      if (_activeSince != null) {
        _finalizeActive(now);
      }
      return;
    }
    if (_activeSince != null) {
      _finalizeActive(now);
      return;
    }
    if (_pendingSince != null) {
      final elapsed = now.difference(_pendingSince!).inSeconds;
      if (elapsed >= stopMinDurationSec) {
        _activeSince = _pendingSince;
        _pendingSince = null;
        _finalizeActive(now);
      } else {
        _discardPending();
      }
    }
  }

  double? _effectiveSpeed(NavFix fix, DateTime at) {
    final gps = fix.speed != null && fix.speed! >= 0 ? fix.speed : null;

    double? inferred;
    if (_prevFix != null && _prevAt != null) {
      final dt = at.difference(_prevAt!).inMilliseconds / 1000.0;
      if (dt > 0.5 && dt <= 25) {
        inferred = haversine(
              LatLng(lat: _prevFix!.lat, lng: _prevFix!.lng),
              LatLng(lat: fix.lat, lng: fix.lng),
            ) /
            dt;
      }
    }

    if (gps != null && gps >= stopExitSpeedMps) return gps;
    if (gps != null && gps < stopEnterSpeedMps) {
      if (inferred == null) return gps;
      return math.min(gps, inferred);
    }
    return inferred ?? gps;
  }

  void _discardPending() {
    _pendingSince = null;
  }

  void _finalizeActive(DateTime endedAt) {
    final started = _activeSince;
    if (started == null) return;
    final duration = endedAt.difference(started).inSeconds;
    if (duration >= stopMinDurationSec) {
      stops.add(
        RecordedStop(
          startedAt: started,
          endedAt: endedAt,
          durationSeconds: duration,
        ),
      );
    }
    _activeSince = null;
    _pendingSince = null;
  }
}
