import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/env.dart';
import '../core/format.dart';
import '../core/route_comparison.dart';
import '../core/route_stats.dart';
import '../state/app_state.dart';
import '../theme/glide_theme.dart';
import '../widgets/gauge.dart';
import '../widgets/glide_ui.dart';
import '../widgets/calm_signal_chips.dart';
import '../widgets/congestion_legend.dart';
import '../widgets/mapbox_preview_map.dart';
import '../widgets/nav_map.dart';

class RoutePreviewScreen extends StatelessWidget {
  const RoutePreviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final c = GlideTheme.of(context);
    final l = app.l10n;

    if (!app.hasValidRoute) {
      return GlideScaffold(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  onPressed: () => app.go('home'),
                  icon: const Icon(Icons.arrow_back),
                ),
              ),
              const Spacer(),
              Icon(Icons.route_outlined, color: c.ink3, size: 48),
              const SizedBox(height: 16),
              Text(
                l.text(app.routeError ?? 'No route loaded'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: c.hazard,
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l.text('Go back and choose a different trip.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: c.ink2),
              ),
              const Spacer(),
              PrimaryButton(
                label: l.text('Back to home'),
                onPressed: () => app.go('home'),
              ),
            ],
          ),
        ),
      );
    }

    final calm = app.calmRoute!;
    final fastest = app.fastestRoute;
    final third = app.thirdRouteOption;
    final calmStats = computeRouteStats(calm);
    final calmFlowScore = calm.flowScore;
    final fastStats = fastest != null ? computeRouteStats(fastest) : calmStats;
    final fastFlowScore = fastest?.flowScore ?? calmFlowScore;
    final calmMin = formatMinutes(calm.seconds);
    final fastMin = fastest != null ? formatMinutes(fastest.seconds) : calmMin;
    final calmArrival = formatArrivalFromSeconds(calm.seconds);
    final activeRoute = app.previewPick == 'fast' && fastest != null
        ? fastest
        : app.previewPick == 'alternate' && app.selectedRoute != null
        ? app.selectedRoute!
        : calm;
    final activeMin = formatMinutes(activeRoute.seconds);
    final activeArrival = formatArrivalFromSeconds(activeRoute.seconds);
    final minutesDelta =
        (int.tryParse(fastMin) ?? 0) - (int.tryParse(calmMin) ?? 0);

    return GlideScaffold(
      safeArea: false,
      child: Column(
        children: [
          SizedBox(
            height: 300,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Env.hasMapboxToken
                      ? MapboxPreviewMapWidget(
                          key: ObjectKey(activeRoute),
                          route: activeRoute,
                        )
                      : NavMapWidget(
                          key: ObjectKey(activeRoute),
                          route: activeRoute,
                        ),
                ),
                Positioned(
                  top: MediaQuery.paddingOf(context).top + 8,
                  left: 12,
                  child: IconButton.filledTonal(
                    onPressed: () => app.go('home'),
                    icon: const Icon(Icons.arrow_back),
                  ),
                ),
                Positioned(
                  left: 20,
                  bottom: 16,
                  child: Text(
                    '${formatDistance(activeRoute.meters)} · $activeMin min',
                    style: sora(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const Positioned(
                  right: 12,
                  bottom: 16,
                  child: CongestionLegend(),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (app.previewState == 'tradeoff' && fastest != null) ...[
                  GlideCard(
                    selected: app.previewPick == 'smooth',
                    onTap: app.selectSmoothRoute,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            SizedBox(
                              width: 74,
                              height: 74,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  GaugeWidget(
                                    value: calmFlowScore,
                                    size: 74,
                                    gradientId: 'pvs',
                                  ),
                                  Text(
                                    '$calmFlowScore',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: c.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l.text('Smoother route'),
                                    style: TextStyle(
                                      color: c.flow,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    l.text('Easier drive'),
                                    style: TextStyle(
                                      color: c.ink,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 17,
                                    ),
                                  ),
                                  Text(
                                    l.isPolish
                                        ? '$calmMin min, na miejscu o $calmArrival'
                                        : '$calmMin min, arrives $calmArrival',
                                    style: TextStyle(color: c.ink2),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            MetricTile(
                              value: '$calmMin min',
                              label: l.text('travel time'),
                              icon: Icons.schedule_rounded,
                            ),
                            const SizedBox(width: 10),
                            MetricTile(
                              value: '$calmFlowScore',
                              label: l.text('flow score'),
                              icon: Icons.waves_rounded,
                              color: c.reward,
                            ),
                            const SizedBox(width: 10),
                            MetricTile(
                              value: '${calmStats.slowStretches}',
                              label: l.text('slow patches'),
                              icon: Icons.traffic_rounded,
                              color: c.choppy,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          calmStats.slowStretches == 0
                              ? l.text('Steady traffic for the full route.')
                              : l.isPolish
                              ? '${l.slowPatches(calmStats.slowStretches)} w jednym miejscu; poza tym płynnie.'
                              : '${calmStats.slowStretches} concentrated slow ${calmStats.slowStretches == 1 ? 'patch' : 'patches'}; otherwise steady.',
                          style: TextStyle(
                            color: c.ink2,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 12),
                        CongestionBreakdownBar(route: calm),
                        const SizedBox(height: 10),
                        CalmSignalChips(route: calm),
                      ],
                    ),
                  ),
                  const SectionDivider(),
                  GlideCard(
                    selected: app.previewPick == 'fast',
                    onTap: app.selectFastRoute,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            SizedBox(
                              width: 74,
                              height: 74,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  GaugeWidget(
                                    value: fastFlowScore,
                                    size: 74,
                                    gradientId: 'pvf',
                                  ),
                                  Text(
                                    '$fastFlowScore',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: c.ink2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l.isPolish
                                        ? 'Najszybsza trasa, $fastMin min'
                                        : 'Fastest route, $fastMin min',
                                    style: TextStyle(
                                      color: c.ink3,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    minutesDelta > 0
                                        ? l.isPolish
                                              ? 'O $minutesDelta min szybciej, ale ruch będzie znacznie bardziej rwany.'
                                              : '$minutesDelta min quicker, but a lot more stop-and-go.'
                                        : l.text(
                                            'About the same time, with more stop-and-go.',
                                          ),
                                    style: TextStyle(color: c.ink2),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            MetricTile(
                              value: '$fastMin min',
                              label: l.text('travel time'),
                              icon: Icons.bolt_rounded,
                              color: c.choppy,
                            ),
                            const SizedBox(width: 10),
                            MetricTile(
                              value: '$fastFlowScore',
                              label: l.text('flow score'),
                              icon: Icons.waves_rounded,
                              color: c.flow,
                            ),
                            const SizedBox(width: 10),
                            MetricTile(
                              value: '${fastStats.slowStretches}',
                              label: l.text('slow patches'),
                              icon: Icons.traffic_rounded,
                              color: c.hazard,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        CongestionBreakdownBar(route: fastest),
                        const SizedBox(height: 10),
                        CalmSignalChips(route: fastest),
                      ],
                    ),
                  ),
                  if (third != null) ...[
                    const SectionDivider(),
                    GlideCard(
                      selected: app.previewPick == 'alternate',
                      onTap: () => app.selectAlternateRoute(third),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.text('Another option'),
                            style: TextStyle(
                              color: c.ink2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            formatTradeoffSummary(
                              compareRoutes(calm, third),
                              polish: l.isPolish,
                            ),
                            style: TextStyle(
                              color: c.ink,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            l.isPolish
                                ? '${formatMinutes(third.seconds)} min · flow ${third.flowScore}'
                                : '${formatMinutes(third.seconds)} min · flow score ${third.flowScore}',
                            style: TextStyle(color: c.ink2),
                          ),
                          const SizedBox(height: 10),
                          CalmSignalChips(route: third),
                        ],
                      ),
                    ),
                  ],
                ] else
                  GlideCard(
                    selected: true,
                    onTap: app.selectSmoothRoute,
                    child: Column(
                      children: [
                        Text(
                          l.text('This one looks good'),
                          style: TextStyle(
                            color: c.flow,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: 88,
                          height: 88,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              GaugeWidget(
                                value: calmFlowScore,
                                size: 88,
                                gradientId: 'agr',
                              ),
                              Text(
                                '$calmFlowScore',
                                style: sora(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: c.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          l.text('Best route right now'),
                          style: TextStyle(
                            color: c.ink,
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                        Text(
                          l.isPolish
                              ? '$calmMin min, na miejscu o $calmArrival, przez większość drogi płynnie'
                              : '$calmMin min, arrives $calmArrival, steady most of the way',
                          style: TextStyle(color: c.ink2),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            MetricTile(
                              value: '$calmMin min',
                              label: l.text('travel time'),
                              icon: Icons.schedule_rounded,
                            ),
                            const SizedBox(width: 10),
                            MetricTile(
                              value: formatDistance(calm.meters),
                              label: l.text('distance'),
                              icon: Icons.route_rounded,
                              color: c.flow2,
                            ),
                            const SizedBox(width: 10),
                            MetricTile(
                              value: '$calmFlowScore',
                              label: l.text('flow score'),
                              icon: Icons.waves_rounded,
                              color: c.reward,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        CongestionBreakdownBar(route: calm),
                        const SizedBox(height: 10),
                        CalmSignalChips(route: calm),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
            decoration: BoxDecoration(
              color: c.card,
              border: Border(top: BorderSide(color: c.line)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${l.text(app.previewPick == 'fast' ? 'Fastest' : app.previewPick == 'alternate' ? 'Alternative' : 'Smoothest')} · $activeMin min · $activeArrival',
                        style: TextStyle(
                          color: c.ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    PremiumPill(
                      label: app.previewPick == 'fast'
                          ? l.text('Time first')
                          : app.previewPick == 'alternate'
                          ? l.text('Alternative')
                          : l.text('Recommended'),
                      color: app.previewPick == 'fast'
                          ? c.choppy
                          : app.previewPick == 'alternate'
                          ? c.flow2
                          : c.reward,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                PrimaryButton(
                  label: l.text('Start navigation'),
                  icon: Icons.navigation_rounded,
                  onPressed: app.startDriving,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
