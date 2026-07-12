import 'geo.dart';
import 'app_localizations.dart';
import 'route_memory.dart';
import 'route_scoring.dart';

class RerouteOffer {
  final ScoredRoute route;
  final int deltaMinutes;
  final int scoreDelta;
  final String smootherLabel;

  const RerouteOffer({
    required this.route,
    required this.deltaMinutes,
    required this.scoreDelta,
    required this.smootherLabel,
  });
}

class RecoveryRouteResult {
  final ScoredRoute route;

  const RecoveryRouteResult({required this.route});
}

const minFlowScoreDelta = 6;
const strongFlowScoreDelta = 9;
const calmPollMs = 180000;
const calmCheckMinGapMs = 60000;
const recoveryPollMs = 10000;
const rerouteCooldownMs = 10 * 60000;
const offerReplaceScoreDelta = 2;
const offRouteMeters = 80;
const offRoutePendingSec = 12;
const recoveryUndoMs = 8000;
const trafficStopMs = 120000;

// Legacy alias for any external references.
const reroutePollMs = calmPollMs;

bool routesSimilar(ScoredRoute a, ScoredRoute b) {
  if ((a.seconds - b.seconds).abs() < 25 && (a.meters - b.meters).abs() < 250) {
    final aEnd = a.pts.last;
    final bEnd = b.pts.last;
    final aStart = a.pts.first;
    final bStart = b.pts.first;
    if (haversine(aStart, bStart) < 120 && haversine(aEnd, bEnd) < 120) {
      return true;
    }
  }
  return false;
}

String routeFingerprint(ScoredRoute r) {
  if (r.pts.isEmpty) return '';
  final s = r.pts.first;
  final e = r.pts.last;
  return '${s.lat.toStringAsFixed(3)},${s.lng.toStringAsFixed(3)}|'
      '${e.lat.toStringAsFixed(3)},${e.lng.toStringAsFixed(3)}|'
      '${r.seconds}|${r.meters.round()}';
}

/// Pick a glide-forward recovery route when off the planned path.
RecoveryRouteResult? evaluateRecoveryRoute(
  List<ScoredRoute> pool,
  String pref,
  ScoredRoute activeRoute, {
  CorridorMemory? memory,
}) {
  if (pool.isEmpty) return null;

  final activeFp = routeFingerprint(activeRoute);
  final candidates = pool
      .where((r) => routeFingerprint(r) != activeFp)
      .where((r) => r.pts.length >= 2)
      .toList();
  if (candidates.isEmpty) return null;

  candidates.sort((a, b) {
    final aMetric = memoryAdjustedMetric(a, memory);
    final bMetric = memoryAdjustedMetric(b, memory);
    final aRevert = revertOverlapScore(a, activeRoute);
    final bRevert = revertOverlapScore(b, activeRoute);
    final aScore = aMetric + aRevert * 8;
    final bScore = bMetric + bRevert * 8;
    return aScore.compareTo(bScore);
  });

  final best = pickGlideRoute(candidates, pref, memory: memory);
  if (routeFingerprint(best) == activeFp) return null;
  return RecoveryRouteResult(route: best);
}

RerouteOffer? evaluateRerouteOffer(
  List<ScoredRoute> pool,
  String pref,
  String? dismissedFingerprint,
) {
  if (pool.isEmpty) return null;

  final alpha = alphaForPref(pref);
  final fastest = pool.first;
  final candidate = pickCalmRoute(pool, alpha);

  if (routesSimilar(candidate, fastest)) return null;

  final fp = routeFingerprint(candidate);
  if (fp.isNotEmpty && fp == dismissedFingerprint) return null;

  final scoreDelta = candidate.flowScore - fastest.flowScore;

  if (scoreDelta < minFlowScoreDelta) return null;
  if (rankMetric(candidate) >= rankMetric(fastest)) return null;

  final deltaSec = candidate.seconds - fastest.seconds;
  final deltaMinutes = deltaSec <= 15
      ? 0
      : (deltaSec / 60).round().clamp(1, 999);

  if (deltaSec > 45 && scoreDelta < strongFlowScoreDelta) return null;

  final smootherLabel = scoreDelta >= strongFlowScoreDelta
      ? 'much smoother from here'
      : 'smoother from here';

  return RerouteOffer(
    route: candidate,
    deltaMinutes: deltaMinutes,
    scoreDelta: scoreDelta,
    smootherLabel: smootherLabel,
  );
}

/// Keep a visible offer unless a new candidate is materially smoother.
bool shouldReplaceRerouteOffer({
  required RerouteOffer? current,
  required RerouteOffer next,
}) {
  if (current == null) return true;
  if (routeFingerprint(current.route) == routeFingerprint(next.route)) {
    return false;
  }
  return next.scoreDelta >= current.scoreDelta + offerReplaceScoreDelta;
}

String formatRerouteSubtitle(RerouteOffer offer, AppLocalizations l) {
  final smoother = offer.scoreDelta >= strongFlowScoreDelta
      ? (l.isPolish
            ? 'dalej będzie znacznie płynniej'
            : 'much smoother from here')
      : (l.isPolish ? 'dalej będzie płynniej' : 'smoother from here');
  if (offer.deltaMinutes <= 0) {
    return l.isPolish
        ? '$smoother, a czas przejazdu pozostaje niemal taki sam.'
        : '$smoother, about the same time.';
  }
  return l.isPolish
      ? '${l.longerByMinutes(offer.deltaMinutes)}, ale $smoother.'
      : '${offer.deltaMinutes} min longer, but $smoother.';
}
