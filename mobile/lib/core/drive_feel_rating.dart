import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/glide_theme.dart';
import 'route_memory.dart';
import 'route_scoring.dart';

/// Five-step drive feel scale shown in the UI (flow score stays internal).
class DriveFeelRating {
  final int level;
  final String shortLabelKey;
  final String longLabelKey;

  const DriveFeelRating({
    required this.level,
    required this.shortLabelKey,
    required this.longLabelKey,
  });

  /// 0–100 gauge fill for arc widgets (level 1 → 20%, level 5 → 100%).
  int get gaugeValue => (level * 20).clamp(20, 100);

  Color color(GlideColors palette) => switch (level) {
        1 => palette.hazard,
        2 => palette.choppy,
        3 => palette.flow,
        4 => palette.flow2,
        _ => palette.reward,
      };

  Color secondaryColor(GlideColors palette) => switch (level) {
        1 => palette.hazard,
        2 => palette.choppy,
        3 => palette.flow2,
        4 => palette.reward,
        _ => palette.flow2,
      };
}

/// Absolute mapping from internal [flowScore] — fallback when no route pool exists.
DriveFeelRating computeDriveFeelRating(int flowScore) {
  final level = switch (flowScore) {
    >= 52 => 5,
    >= 42 => 4,
    >= 35 => 3,
    >= 28 => 2,
    _ => 1,
  };
  return driveFeelRatingForLevel(level);
}

/// UI rating: how this route feels **relative to other options on this trip**.
///
/// Urban corridors cluster on high absolute friction; comparing within the pool
/// answers "how good is this among what's available now?" instead of judging
/// against an open-road ideal.
DriveFeelRating computeDriveFeelRatingRelative(
  ScoredRoute route,
  List<ScoredRoute> pool, {
  DateTime? when,
}) {
  final eligible = pool.where((r) => !r.isDisqualified).toList();
  final comparePool = eligible.isNotEmpty ? eligible : pool;
  if (comparePool.length <= 1) {
    return _timeContextAdjustedAbsolute(route, when: when);
  }

  final metrics = comparePool.map((r) => r.calmMetric).toList();
  final minM = metrics.reduce(math.min);
  final maxM = metrics.reduce(math.max);
  if ((maxM - minM).abs() < 1e-6) {
    return driveFeelRatingForLevel(3);
  }

  // Lower calmMetric = calmer = better rank in pool.
  var rank = ((maxM - route.calmMetric) / (maxM - minM)).clamp(0.0, 1.0);

  // Traffic close to HERE typical for this moment → "as usual", small boost.
  if (route.typicalSeconds > 0) {
    final delta =
        (route.seconds - route.typicalSeconds).abs() / route.typicalSeconds;
    if (delta <= 0.08) rank = (rank + 0.12).clamp(0.0, 1.0);
  }

  final level = (1 + rank * 4).round().clamp(1, 5);
  return driveFeelRatingForLevel(level);
}

DriveFeelRating _timeContextAdjustedAbsolute(
  ScoredRoute route, {
  DateTime? when,
}) {
  var rating = computeDriveFeelRating(route.flowScore);
  final bucket = timeBucket(when ?? DateTime.now());

  // Weekend / off-peak: urban routes shouldn't read as "rough" on absolute scale.
  if (bucket == 'weekend' && rating.level < 3) {
    rating = driveFeelRatingForLevel(3);
  }
  return rating;
}

DriveFeelRating driveFeelRatingForLevel(int level) {
  final clamped = level.clamp(1, 5);
  return DriveFeelRating(
    level: clamped,
    shortLabelKey: _shortLabelKey(clamped),
    longLabelKey: _longLabelKey(clamped),
  );
}

/// Commute history may store legacy 0–100 flow scores or new 1–5 levels.
int normalizeCommuteFeelLevel(int storedScore) {
  if (storedScore >= 1 && storedScore <= 5) return storedScore;
  return computeDriveFeelRating(storedScore).level;
}

String _shortLabelKey(int level) => switch (level) {
      1 => 'Rough',
      2 => 'Choppy',
      3 => 'City pace',
      4 => 'Easy',
      _ => 'Smooth',
    };

String _longLabelKey(int level) => switch (level) {
      1 => 'Rough ride',
      2 => 'Stop-start',
      3 => 'Typical city drive',
      4 => 'Easy drive',
      _ => 'Smooth cruise',
    };
