import 'dart:math' as math;

import 'geo.dart';
import 'navigation_engine.dart';
import 'route_scoring.dart';

/// Ignore fixes worse than this — noisy speed readings are dropped.
const speedSampleMaxAccuracyMeters = 35;

/// Speed below this (m/s) is treated as standing still.
const speedSampleMinMps = 0.5;

class SpeedSummary {
  final double averageMps;
  final double medianMps;
  final double? peakMps;
  final int sampleCount;

  const SpeedSummary({
    required this.averageMps,
    required this.medianMps,
    this.peakMps,
    required this.sampleCount,
  });

  bool get hasSamples => sampleCount > 0;

  static const empty = SpeedSummary(
    averageMps: 0,
    medianMps: 0,
    sampleCount: 0,
  );
}

class SpeedTracker {
  final List<double> _samples = [];
  double? _peakMps;
  LatLng? _prevPos;
  DateTime? _prevAt;

  void reset() {
    _samples.clear();
    _peakMps = null;
    _prevPos = null;
    _prevAt = null;
  }

  void onFix({
    required NavFix fix,
    required DateTime at,
    required bool isDriving,
  }) {
    if (!isDriving) return;

    var speed = fix.speed;
    if ((speed == null || speed < 0) && _prevPos != null && _prevAt != null) {
      final dt = at.difference(_prevAt!).inMilliseconds / 1000.0;
      if (dt >= 0.25 && dt <= 12) {
        final dist = haversine(
          _prevPos!,
          LatLng(lat: fix.lat, lng: fix.lng),
        );
        speed = dist / dt;
      }
    }

    _prevPos = LatLng(lat: fix.lat, lng: fix.lng);
    _prevAt = at;

    if (fix.accuracy > speedSampleMaxAccuracyMeters) return;
    if (speed == null || speed < speedSampleMinMps) return;

    final clamped = speed.clamp(0.0, 55.0);
    _samples.add(clamped);
    _peakMps = _peakMps == null ? clamped : math.max(_peakMps!, clamped);
  }

  double? get currentSpeedMps => _samples.isEmpty ? null : _samples.last;

  double? get liveMedianMps => _medianOf(_samples);

  SpeedSummary buildSummary({int? distanceAvgMps}) {
    if (_samples.isEmpty) {
      if (distanceAvgMps != null && distanceAvgMps > 0) {
        return SpeedSummary(
          averageMps: distanceAvgMps.toDouble(),
          medianMps: distanceAvgMps.toDouble(),
          sampleCount: 0,
        );
      }
      return SpeedSummary.empty;
    }

    final median = _medianOf(_samples) ?? _samples.first;
    final average = distanceAvgMps != null && distanceAvgMps > 0
        ? distanceAvgMps.toDouble()
        : _samples.fold<double>(0, (sum, s) => sum + s) / _samples.length;

    return SpeedSummary(
      averageMps: average,
      medianMps: median,
      peakMps: _peakMps,
      sampleCount: _samples.length,
    );
  }
}

double? _medianOf(List<double> values) {
  if (values.isEmpty) return null;
  final sorted = [...values]..sort();
  final mid = sorted.length ~/ 2;
  if (sorted.length.isOdd) return sorted[mid];
  return (sorted[mid - 1] + sorted[mid]) / 2;
}
