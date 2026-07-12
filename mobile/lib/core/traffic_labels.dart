import 'route_scoring.dart';

/// Human-readable congestion labels that match how [congestedPct] is computed.
String formatCongestionChipLabel(ScoredRoute route, {required bool polish}) {
  if (route.congestedPct <= 0) {
    return polish ? 'Bez dodatkowego opóźnienia' : 'No extra delay';
  }
  if (route.usesDelayProxy) {
    return polish
        ? 'Ruch: +${route.congestedPct}% czasu przejazdu'
        : 'Traffic adds ~${route.congestedPct}% to trip time';
  }
  return polish
      ? '${route.congestedPct}% wolniejszych odcinków'
      : '${route.congestedPct}% slow stretches';
}

/// Comparative traffic timing vs a baseline route.
String? formatTrafficComparisonChip(
  ScoredRoute route,
  ScoredRoute? baseline, {
  required bool polish,
  bool baselineIsSmoother = false,
}) {
  if (baseline == null || identical(route, baseline)) return null;
  final delta = route.congestedPct - baseline.congestedPct;
  if (delta.abs() <= 2) {
    return polish ? 'Podobne opóźnienie czasowe' : 'Similar traffic timing';
  }
  if (baselineIsSmoother) {
    final saved = -delta;
    if (delta < 0) {
      return polish
          ? '$saved% mniej opóźnienia czasowego niż płynniejsza'
          : '$saved% less time delay than smoother route';
    }
    return polish
        ? '+$delta% więcej opóźnienia czasowego niż płynniejsza'
        : '+$delta% more time delay than smoother route';
  }
  if (delta > 0) {
    return polish
        ? '+$delta% opóźnienia czasowego vs najszybsza'
        : '+$delta% traffic time vs fastest';
  }
  final saved = -delta;
  return polish
      ? '$saved% mniej opóźnienia czasowego vs najszybsza'
      : '$saved% less traffic time vs fastest';
}

String formatCongestionBarSummary(ScoredRoute route, {required bool polish}) {
  if (route.congestedPct <= 0) {
    return polish ? 'Płynny ruch na całej trasie' : 'Smooth traffic throughout';
  }
  if (route.usesDelayProxy) {
    return polish
        ? 'Typowe opóźnienie w mieście · ruch wydłuża trasę o ~${route.congestedPct}%'
        : 'Typical urban delay · traffic adds ~${route.congestedPct}% to trip time';
  }
  final total = route.totalM > 0 ? route.totalM : 1.0;
  final slowFrac = route.slowM / total;
  final jamFrac = route.jamM / total;
  final parts = <String>[
    if (slowFrac > 0.05)
      '${(slowFrac * 100).round()}% ${polish ? 'wolniej' : 'slow'}',
    if (jamFrac > 0.05)
      '${(jamFrac * 100).round()}% ${polish ? 'duży ruch' : 'heavy'}',
  ];
  if (parts.isEmpty) {
    return polish ? 'Płynny ruch na całej trasie' : 'Smooth traffic throughout';
  }
  return parts.join(' · ');
}
