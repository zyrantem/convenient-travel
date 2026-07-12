import 'format.dart';
import 'route_scoring.dart';

class RouteStats {
  final int slowStretches;
  final int turns;
  final int roundabouts;
  final int congestedPct;
  final int stopAndGoMeters;
  final int distanceMeters;
  final int durationSeconds;

  const RouteStats({
    required this.slowStretches,
    required this.turns,
    required this.roundabouts,
    required this.congestedPct,
    required this.stopAndGoMeters,
    required this.distanceMeters,
    required this.durationSeconds,
  });
}

bool _isRoundaboutManeuver(String? maneuver) {
  return maneuver?.toUpperCase().contains('ROUNDABOUT') ?? false;
}

bool _isTurnManeuver(String? maneuver) {
  if (maneuver == null || maneuver.isEmpty) return false;
  final m = maneuver.toUpperCase();
  const skip = {
    'STRAIGHT',
    'DEPART',
    'NAME_CHANGE',
    'MANEUVER_UNSPECIFIED',
    'FERRY',
    'FERRY_TRAIN',
  };
  if (skip.contains(m) || _isRoundaboutManeuver(m)) return false;
  return true;
}

RouteStats computeRouteStats(ScoredRoute route) {
  var slowStretches = 0;
  if (route.usesDelayProxy) {
    if (route.trafficDelay > 0 && route.congestedPct >= 5) slowStretches = 1;
  } else {
    slowStretches = route.intervals
        .where((iv) => iv.speed != SpeedBand.normal)
        .length;
  }

  var turns = 0;
  var roundabouts = 0;
  for (final step in route.steps) {
    final maneuver = step.navigationInstruction?.maneuver;
    if (_isRoundaboutManeuver(maneuver)) {
      roundabouts++;
    } else if (_isTurnManeuver(maneuver)) {
      turns++;
    }
  }

  return RouteStats(
    slowStretches: slowStretches,
    turns: turns,
    roundabouts: roundabouts,
    congestedPct: route.congestedPct,
    stopAndGoMeters: (route.slowM + route.jamM).round(),
    distanceMeters: route.meters,
    durationSeconds: route.seconds,
  );
}

String _plural(int n, String one, String many) =>
    n == 1 ? '1 $one' : '$n $many';

String formatRouteStatsPrimary(RouteStats stats) {
  final parts = <String>[
    stats.slowStretches == 0
        ? 'No slow stretches'
        : _plural(stats.slowStretches, 'slow stretch', 'slow stretches'),
    _plural(stats.turns, 'turn', 'turns'),
    if (stats.roundabouts > 0)
      _plural(stats.roundabouts, 'roundabout', 'roundabouts'),
    formatDistance(stats.distanceMeters),
    '~${formatMinutes(stats.durationSeconds)} min',
  ];
  return parts.join(' · ');
}

String? formatRouteStatsSecondary(RouteStats stats) {
  final parts = <String>[];
  if (stats.congestedPct > 0) {
    parts.add('${stats.congestedPct}% congested');
  }
  if (stats.stopAndGoMeters >= 50) {
    parts.add('${formatDistance(stats.stopAndGoMeters)} stop-and-go');
  }
  return parts.isEmpty ? null : parts.join(' · ');
}
