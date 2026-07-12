import 'package:flutter_test/flutter_test.dart';
import 'package:glide_mobile/core/route_scoring.dart';
import 'package:glide_mobile/core/traffic_labels.dart';

void main() {
  test('proxy mode uses natural delay labels', () {
    final route = ScoredRoute(
      pts: [],
      intervals: [],
      seconds: 1500,
      meters: 11000,
      totalM: 11000,
      slowM: 0,
      jamM: 0,
      steps: [],
      discomfort: 0,
      trafficDelay: 240,
      usesDelayProxy: true,
      congestedPct: 16,
    );
    expect(
      formatCongestionChipLabel(route, polish: true),
      'Ruch: +16% czasu przejazdu',
    );
    expect(
      formatCongestionBarSummary(route, polish: true),
      contains('ruch wydłuża trasę o ~16%'),
    );
  });

  test('traffic comparison vs smoother route', () {
    final calm = ScoredRoute(
      pts: [],
      intervals: [],
      seconds: 1500,
      meters: 11000,
      totalM: 11000,
      slowM: 0,
      jamM: 0,
      steps: [],
      discomfort: 0,
      trafficDelay: 240,
      usesDelayProxy: true,
      congestedPct: 16,
    );
    final fast = ScoredRoute(
      pts: [],
      intervals: [],
      seconds: 1320,
      meters: 11000,
      totalM: 11000,
      slowM: 0,
      jamM: 0,
      steps: [],
      discomfort: 0,
      trafficDelay: 118,
      usesDelayProxy: true,
      congestedPct: 9,
    );
    expect(
      formatTrafficComparisonChip(
        fast,
        calm,
        polish: true,
        baselineIsSmoother: true,
      ),
      '7% mniej opóźnienia czasowego niż płynniejsza',
    );
  });
}
