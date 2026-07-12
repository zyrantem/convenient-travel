import 'route_scoring.dart';

class RouteComparison {
  final int minutesDelta;
  final int lightsDelta;
  final int stopsDelta;
  final int turnsDelta;
  final int flowScoreDelta;
  final int stopStartChainsDelta;

  const RouteComparison({
    required this.minutesDelta,
    required this.lightsDelta,
    required this.stopsDelta,
    required this.turnsDelta,
    required this.flowScoreDelta,
    required this.stopStartChainsDelta,
  });

  bool get isFaster => minutesDelta < 0;
  bool get isSmoother => flowScoreDelta > 0;
}

int _turnCount(ScoredRoute route) {
  final tb = route.routeFriction.turnBreakdown;
  if (tb.total > 0) return tb.total;
  final fromSteps = countTurnTypes(route.steps);
  return fromSteps.simple + fromSteps.complex;
}

RouteComparison compareRoutes(ScoredRoute baseline, ScoredRoute other) {
  final baseTurns = _turnCount(baseline);
  final otherTurns = _turnCount(other);
  return RouteComparison(
    minutesDelta: ((other.seconds - baseline.seconds) / 60).round(),
    lightsDelta: other.calmSignals.trafficSignals -
        baseline.calmSignals.trafficSignals,
    stopsDelta:
        other.calmSignals.stopSigns - baseline.calmSignals.stopSigns,
    turnsDelta: otherTurns - baseTurns,
    flowScoreDelta: other.flowScore - baseline.flowScore,
    stopStartChainsDelta: other.routeFriction.stopStartChains -
        baseline.routeFriction.stopStartChains,
  );
}

String formatTradeoffSummary(RouteComparison cmp, {bool polish = false}) {
  final parts = <String>[];

  if (cmp.lightsDelta != 0) {
    final n = cmp.lightsDelta.abs();
    if (polish) {
      parts.add(cmp.lightsDelta < 0 ? '$n mniej świateł' : '$n więcej świateł');
    } else {
      parts.add(
        cmp.lightsDelta < 0 ? '$n fewer lights' : '$n more lights',
      );
    }
  }

  if (cmp.minutesDelta != 0) {
    final n = cmp.minutesDelta.abs();
    if (polish) {
      parts.add(cmp.minutesDelta > 0 ? '+$n min' : '-$n min');
    } else {
      parts.add(cmp.minutesDelta > 0 ? '+$n min' : '-$n min');
    }
  }

  if (cmp.turnsDelta != 0) {
    final n = cmp.turnsDelta.abs();
    if (polish) {
      parts.add(
        cmp.turnsDelta > 0 ? '$n więcej skrętów' : '$n mniej skrętów',
      );
    } else {
      parts.add(cmp.turnsDelta > 0 ? '$n more turns' : '$n fewer turns');
    }
  }

  if (parts.isEmpty) {
    return polish ? 'Podobna trasa' : 'Similar route';
  }
  return parts.join(' · ');
}

String formatTradeoffVsFastest(ScoredRoute route, ScoredRoute? fastest,
    {bool polish = false}) {
  if (fastest == null) {
    return polish ? 'Najszybsza dostępna trasa' : 'Fastest available route';
  }
  if (identical(route, fastest)) {
    return polish
        ? 'To też najszybsza trasa'
        : 'This is also the fastest route available.';
  }
  return formatTradeoffSummary(compareRoutes(fastest, route), polish: polish);
}
