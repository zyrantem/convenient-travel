import 'package:flutter/material.dart';

import '../theme/glide_theme.dart';
import 'app_localizations.dart';
import 'drive_feel_rating.dart';
import '../widgets/drive_feel_badge.dart';
import 'route_comparison.dart';
import 'route_scoring.dart';

/// Top-of-card status — must match the drive-feel gauge, not generic "flowing".
String forecastStatusLabel(DriveFeelRating feel, {required bool polish}) =>
    switch (feel.level) {
      5 => polish ? 'Płynna trasa' : 'Smooth route',
      4 => polish ? 'Lekka trasa' : 'Easy route',
      3 => polish ? 'Trasa miejska' : 'City route',
      2 => polish ? 'Sporo postojów' : 'Stop-start route',
      _ => polish ? 'Uciążliwa trasa' : 'Rough route',
    };

Color forecastStatusColor(DriveFeelRating feel, GlideColors palette) =>
    feel.color(palette);

IconData forecastStatusIcon(DriveFeelRating feel) => switch (feel.level) {
      >= 4 => Icons.waves_rounded,
      3 => Icons.traffic_rounded,
      _ => Icons.pause_circle_outline_rounded,
    };

String calmPickReasonTitle(
  ScoredRoute route,
  ScoredRoute? fastest, {
  required bool polish,
  List<ScoredRoute> pool = const [],
}) {
  if (fastest != null && !identical(route, fastest)) {
    return polish
        ? 'Najspokojniejsza z dostępnych'
        : 'Smoothest available';
  }
  return localizedDriveFeelLongLabel(
    computeDriveFeelRatingRelative(
      route,
      pool.isNotEmpty ? pool : [route],
    ).longLabelKey,
    polish: polish,
  );
}

String calmPickReasonDetail(
  ScoredRoute route,
  ScoredRoute? fastest,
  AppLocalizations l, {
  List<ScoredRoute> pool = const [],
}) {
  if (fastest != null && !identical(route, fastest)) {
    final tradeoff = formatTradeoffSummary(
      compareRoutes(fastest, route),
      polish: l.isPolish,
    );
    return l.isPolish
        ? 'W porównaniu z najszybszą trasą: $tradeoff.'
        : 'Compared with the fastest route: $tradeoff.';
  }

  final feel = computeDriveFeelRatingRelative(
    route,
    pool.isNotEmpty ? pool : [route],
  );
  return switch (feel.level) {
    >= 4 => l.text('Steady driving for most of the trip.'),
    3 => l.text('Typical city driving with lights and turns.'),
    _ => l.text(
        'Frequent stops expected — still the best calm option right now.',
      ),
  };
}

String timeTradeoffTitle(int extraMinutes, AppLocalizations l) {
  if (extraMinutes <= 0) return l.text('No time trade-off');
  if (l.isPolish) {
    return extraMinutes == 1
        ? '+1 min za spokojniejszą jazdę'
        : '+$extraMinutes min za spokojniejszą jazdę';
  }
  return extraMinutes == 1
      ? '+1 min for a calmer drive'
      : '+$extraMinutes min for a calmer drive';
}
