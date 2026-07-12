import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glide_mobile/core/route_comparison.dart';
import 'package:glide_mobile/core/route_scoring.dart';
import 'package:glide_mobile/core/route_stats.dart';
import 'package:glide_mobile/core/traffic_labels.dart';

void main() {
  test('audit Sienna 4 → Lelewela 4 route copy and metrics', () {
    final file = File('test/fixtures/sienna_lelewela_routes.json');
    expect(file.existsSync(), isTrue, reason: 'Run dump-route-fixture.js first');
    final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    final raw = parseGoogleRoutes(data['routes'] as List<dynamic>?);
    final scored = scoreRoutes(raw);

    expect(scored.length, greaterThan(1));

    final fastest = scored.first;
    final calm = pickCalmRoute(scored, 0.15);
    final ranked = topRankedRoutes(scored, count: 3);

    void printRoute(String label, ScoredRoute r) {
      // ignore: avoid_print
      print('\n=== $label ===');
      print(
        '${r.seconds ~/ 60} min · ${(r.meters / 1000).toStringAsFixed(1)} km · flow ${r.flowScore}',
      );
      print(
        'congestedPct=${r.congestedPct}% usesDelayProxy=${r.usesDelayProxy} slowM=${r.slowM.round()} jamM=${r.jamM.round()}',
      );
      print(
        'lights=${r.calmSignals.trafficSignals} stops=${r.calmSignals.stopSigns} bumps=${r.calmSignals.speedBumps} turns=${r.calmSignals.turns}',
      );
      print(
        'calmMetric=${r.calmMetric.round()}s signalDelay=${r.signalDelaySeconds.round()}s',
      );
      print(
        'chains=${r.routeFriction.stopStartChains} clusters=${r.routeFriction.lightClusters}',
      );
      print('UI chip: ${formatCongestionChipLabel(r, polish: true)}');
      print('vs fastest: ${formatTradeoffSummary(compareRoutes(calm, r), polish: true)}');
    }

    print('\n--- ROUTE AUDIT: Sienna 4 → Lelewela 4 ---');
    printRoute('FASTEST', fastest);
    printRoute('PICKED CALM (moving pref)', calm);
    for (var i = 0; i < ranked.length; i++) {
      printRoute('TOP ${i + 1}', ranked[i]);
    }

    if (calm.congestedPct > fastest.congestedPct) {
      print(
        '\n⚠ CONFUSION: Calm pick has HIGHER congestedPct (${calm.congestedPct}% vs ${fastest.congestedPct}%)',
      );
      print('  Home tradeoff: ${formatTradeoffVsFastest(calm, fastest, polish: true)}');
      print('  Calm chip: ${formatCongestionChipLabel(calm, polish: true)}');
      print('  Fast chip: ${formatCongestionChipLabel(fastest, polish: true)}');
    }

    if (calm.flowScore < fastest.flowScore) {
      print(
        '\n⚠ CONFUSION: Calm pick has LOWER flow score (${calm.flowScore} vs ${fastest.flowScore})',
      );
    }

    for (final r in scored) {
      if (r.isDisqualified) {
        print('\nDisqualified: ${r.disqualifiedReason} (${r.seconds ~/ 60} min)');
      }
    }

    expect(scored.every((r) => !r.isDisqualified), isTrue,
        reason: 'Urban corridor routes should not be mass-disqualified');

    for (final r in scored.where((r) => r.usesDelayProxy)) {
      expect(r.slowM, 0);
      expect(computeRouteStats(r).slowStretches, 0);
      expect(
        formatCongestionBarSummary(r, polish: true),
        isNot(contains('w korku')),
      );
    }

    final savedDelayPct = calm.congestedPct - fastest.congestedPct;
    if (savedDelayPct > 2) {
      expect(
        formatTrafficComparisonChip(
          fastest,
          calm,
          polish: true,
          baselineIsSmoother: true,
        ),
        '$savedDelayPct% mniej opóźnienia czasowego niż płynniejsza',
      );
    }

    if (calm.congestedPct <= 0) {
      expect(
        formatCongestionChipLabel(calm, polish: true),
        'Bez dodatkowego opóźnienia',
      );
    } else {
      expect(
        formatCongestionChipLabel(calm, polish: true),
        'Ruch: +${calm.congestedPct}% czasu przejazdu',
      );
    }
  });
}
