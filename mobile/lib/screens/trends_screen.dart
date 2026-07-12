import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../widgets/drive_feel_badge.dart';
import '../core/drive_feel_rating.dart';
import '../services/storage.dart';
import '../state/app_state.dart';
import '../theme/glide_theme.dart';
import '../widgets/glide_ui.dart';

class TrendsScreen extends StatelessWidget {
  const TrendsScreen({super.key});

  List<List<dynamic>>? _buildTrendData(List<CommuteRecord> history) {
    if (history.isEmpty) return null;

    const dayOrder = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final byDay = <String, List<int>>{};
    for (final h in history) {
      byDay.putIfAbsent(h.day, () => []).add(h.score);
    }

    final chartData = <List<dynamic>>[];
    for (final day in dayOrder) {
      final scores = byDay[day];
      if (scores == null) continue;
      final avg = (
            scores.map(normalizeCommuteFeelLevel).reduce((a, b) => a + b) /
                scores.length
          ).round();
      chartData.add([day, avg]);
    }
    return chartData.isEmpty ? null : chartData;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final c = GlideTheme.of(context);
    final l = app.l10n;
    final chartData = _buildTrendData(app.commuteHistory);
    final hasEnoughHistory = (chartData?.length ?? 0) >= 2;

    String? smoothestDay;
    String? choppiestDay;
    if (hasEnoughHistory) {
      final maxScore = chartData!
          .map((e) => e[1] as int)
          .reduce((a, b) => a > b ? a : b);
      final minScore = chartData
          .map((e) => e[1] as int)
          .reduce((a, b) => a < b ? a : b);
      smoothestDay = chartData.firstWhere((e) => e[1] == maxScore)[0] as String;
      choppiestDay = chartData.firstWhere((e) => e[1] == minScore)[0] as String;
    }

    return GlideScaffold(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => app.go('home'),
                style: IconButton.styleFrom(
                  backgroundColor: c.card2,
                  minimumSize: const Size(48, 48),
                ),
                icon: const Icon(Icons.arrow_back),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.text('Your week'),
                    style: sora(
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      color: c.ink,
                    ),
                  ),
                  Text(
                    l.text('See when driving feels easiest'),
                    style: TextStyle(
                      color: c.ink2,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (!hasEnoughHistory)
            GlideCard(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Column(
                  children: [
                    Icon(Icons.bar_chart_rounded, color: c.ink3, size: 40),
                    const SizedBox(height: 12),
                    Text(
                      app.commuteHistory.isEmpty
                          ? l.text('Finish a few drives to see trends')
                          : l.text(
                              'One more drive and the chart will be ready',
                            ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: c.ink2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            GlideCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.text('Smoothness by day'),
                    style: sora(
                      color: c.ink,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 160,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: chartData!.map((entry) {
                        final day = entry[0] as String;
                        final score = entry[1] as int;
                        final feel = driveFeelRatingForLevel(score);
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  localizedDriveFeelLongLabel(
                                    feel.longLabelKey,
                                    polish: l.isPolish,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: c.ink2,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  height: score * 24.0,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.bottomCenter,
                                      end: Alignment.topCenter,
                                      colors: [
                                        feel.color(c),
                                        feel.secondaryColor(c),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                    boxShadow: [
                                      BoxShadow(
                                        color: feel.color(c).withValues(alpha: .22),
                                        blurRadius: 12,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  l.dayShort(day),
                                  style: TextStyle(color: c.ink3, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
            if (smoothestDay != null &&
                choppiestDay != null &&
                smoothestDay != choppiestDay) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: GlideCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.text('Smoothest'),
                            style: TextStyle(
                              color: c.reward,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            l.dayName(smoothestDay),
                            style: TextStyle(
                              color: c.ink,
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                            ),
                          ),
                          Text(
                            l.text('Best day this week'),
                            style: TextStyle(color: c.ink2, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: GlideCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.text('Choppiest'),
                            style: TextStyle(
                              color: c.choppy,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            l.dayName(choppiestDay),
                            style: TextStyle(
                              color: c.ink,
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                            ),
                          ),
                          Text(
                            l.text('Slowest day this week'),
                            style: TextStyle(color: c.ink2, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}
