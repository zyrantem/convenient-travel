import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/env.dart';
import '../core/drive_feel_rating.dart';
import '../core/format.dart';
import '../core/route_scoring.dart';
import '../core/route_speed.dart';
import '../core/route_stats.dart';
import '../state/app_state.dart';
import '../theme/glide_theme.dart';
import '../widgets/drive_feel_badge.dart';
import '../widgets/glide_ui.dart';
import '../widgets/calm_signal_chips.dart';
import '../widgets/congestion_legend.dart';
import '../widgets/mapbox_preview_map.dart';
import '../widgets/nav_map.dart';

class RoutePreviewScreen extends StatefulWidget {
  const RoutePreviewScreen({super.key});

  @override
  State<RoutePreviewScreen> createState() => _RoutePreviewScreenState();
}

class _RoutePreviewOption {
  final String pick;
  final ScoredRoute route;
  final String title;
  final String subtitle;
  final String pillLabel;
  final Color pillColor;
  final ScoredRoute? trafficCompareBaseline;
  final bool baselineIsSmoother;
  final bool showTrafficChip;

  const _RoutePreviewOption({
    required this.pick,
    required this.route,
    required this.title,
    required this.subtitle,
    required this.pillLabel,
    required this.pillColor,
    this.trafficCompareBaseline,
    this.baselineIsSmoother = false,
    this.showTrafficChip = true,
  });
}

class _RoutePreviewScreenState extends State<RoutePreviewScreen> {
  PageController? _pageController;
  int _pageCount = 0;
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  void _ensurePageController(int count, int initialPage) {
    if (_pageController != null && _pageCount == count) return;
    _pageController?.dispose();
    _pageController = PageController(
      initialPage: initialPage.clamp(0, count - 1),
    );
    _pageCount = count;
    _currentPage = initialPage.clamp(0, count - 1);
  }

  int _initialPageIndex(List<_RoutePreviewOption> options, String pick) {
    final idx = options.indexWhere((o) => o.pick == pick);
    return idx >= 0 ? idx : 0;
  }

  void _selectOption(AppState app, _RoutePreviewOption option) {
    switch (option.pick) {
      case 'fast':
        app.selectFastRoute();
      case 'alternate':
        app.selectAlternateRoute(option.route);
      default:
        app.selectSmoothRoute();
    }
  }

  List<_RoutePreviewOption> _buildOptions(AppState app) {
    final l = app.l10n;
    final c = GlideTheme.of(context);
    final calm = app.calmRoute!;
    final fastest = app.fastestRoute;
    final third = app.thirdRouteOption;
    final calmMin = formatMinutes(calm.seconds);
    final calmArrival = formatArrivalFromSeconds(calm.seconds);

    if (app.previewState == 'tradeoff' && fastest != null) {
      final fastMin = formatMinutes(fastest.seconds);
      final minutesDelta =
          (int.tryParse(fastMin) ?? 0) - (int.tryParse(calmMin) ?? 0);

      final options = <_RoutePreviewOption>[
        _RoutePreviewOption(
          pick: 'smooth',
          route: calm,
          title: l.text('Smoother route'),
          subtitle: l.isPolish
              ? '$calmMin min, na miejscu o $calmArrival'
              : '$calmMin min, arrives $calmArrival',
          pillLabel: l.text('Recommended'),
          pillColor: c.reward,
          showTrafficChip: false,
        ),
        _RoutePreviewOption(
          pick: 'fast',
          route: fastest,
          title: l.isPolish
              ? 'Najszybsza trasa, $fastMin min'
              : 'Fastest route, $fastMin min',
          subtitle: minutesDelta > 0
              ? (l.isPolish
                    ? 'O $minutesDelta min szybciej, ale ruch będzie znacznie bardziej rwany.'
                    : '$minutesDelta min quicker, but a lot more stop-and-go.')
              : l.text('About the same time, with more stop-and-go.'),
          pillLabel: l.text('Time first'),
          pillColor: c.choppy,
          trafficCompareBaseline: calm,
          baselineIsSmoother: true,
        ),
      ];

      if (third != null) {
        final thirdFeel = computeDriveFeelRatingRelative(third, app.routes);
        final thirdFeelLabel = localizedDriveFeelLongLabel(
          thirdFeel.longLabelKey,
          polish: l.isPolish,
        );
        options.add(
          _RoutePreviewOption(
            pick: 'alternate',
            route: third,
            title: l.text('Another option'),
            subtitle:
                '${formatMinutes(third.seconds)} min · $thirdFeelLabel',
            pillLabel: l.text('Alternative'),
            pillColor: c.flow2,
            trafficCompareBaseline: calm,
            baselineIsSmoother: true,
          ),
        );
      }
      return options;
    }

    return [
      _RoutePreviewOption(
        pick: 'smooth',
        route: calm,
        title: l.text('Best route right now'),
        subtitle: l.isPolish
            ? '$calmMin min, na miejscu o $calmArrival, przez większość drogi płynnie'
            : '$calmMin min, arrives $calmArrival, steady most of the way',
        pillLabel: l.text('Recommended'),
        pillColor: c.reward,
        showTrafficChip: false,
      ),
    ];
  }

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

    final options = _buildOptions(app);
    final initialPage = _initialPageIndex(options, app.previewPick);
    _ensurePageController(options.length, initialPage);

    final activeOption = options[_currentPage.clamp(0, options.length - 1)];
    final activeRoute = activeOption.route;
    final activeMin = formatMinutes(activeRoute.seconds);
    final activeArrival = formatArrivalFromSeconds(activeRoute.seconds);
    final activeSpeed = computeRouteSpeedEstimate(activeRoute);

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
                    '${formatDistance(activeRoute.meters)} · $activeMin min · ${formatSpeedKmh(activeSpeed.averageMps)}',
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
          if (options.length > 1) ...[
            const SizedBox(height: 10),
            _RoutePageDots(
              count: options.length,
              index: _currentPage,
              labels: options.map((o) => o.pillLabel).toList(),
              colors: options.map((o) => o.pillColor).toList(),
            ),
            const SizedBox(height: 4),
            Text(
              l.isPolish
                  ? 'Przesuń, aby porównać trasy'
                  : l.text('Swipe to compare routes'),
              style: TextStyle(
                color: c.ink3,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: options.length,
              onPageChanged: (index) {
                setState(() => _currentPage = index);
                _selectOption(app, options[index]);
              },
              itemBuilder: (context, index) {
                final option = options[index];
                final route = option.route;
                final feel = computeDriveFeelRatingRelative(route, app.routes);
                final stats = computeRouteStats(route);
                final speed = computeRouteSpeedEstimate(route);
                final feelLabel = localizedDriveFeelLongLabel(
                  feel.longLabelKey,
                  polish: l.isPolish,
                );
                final min = formatMinutes(route.seconds);

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  children: [
                    _RouteSummaryCard(
                      badgeSize: 92,
                      feel: feel,
                      title: option.title,
                      subtitle: option.subtitle,
                      accentColor: option.pick == 'smooth' ? c.flow : c.ink3,
                      metrics: option.pick == 'smooth' &&
                              app.previewState != 'tradeoff'
                          ? [
                              _MetricData(
                                value: '$min min',
                                label: l.text('travel time'),
                                icon: Icons.schedule_rounded,
                              ),
                              _MetricData(
                                value: formatDistance(route.meters),
                                label: l.text('distance'),
                                icon: Icons.route_rounded,
                                color: c.flow2,
                              ),
                              _MetricData(
                                value: feelLabel,
                                label: l.text('drive feel'),
                                icon: Icons.waves_rounded,
                                color: feel.color(c),
                              ),
                            ]
                          : [
                              _MetricData(
                                value: '$min min',
                                label: l.text('travel time'),
                                icon: option.pick == 'fast'
                                    ? Icons.bolt_rounded
                                    : Icons.schedule_rounded,
                                color: option.pick == 'fast' ? c.choppy : null,
                              ),
                              _MetricData(
                                value: feelLabel,
                                label: l.text('drive feel'),
                                icon: Icons.waves_rounded,
                                color: feel.color(c),
                              ),
                              _MetricData(
                                value: '${stats.slowStretches}',
                                label: l.text('slow patches'),
                                icon: Icons.traffic_rounded,
                                color: option.pick == 'fast' ? c.hazard : c.choppy,
                              ),
                            ],
                      description: stats.slowStretches == 0
                          ? (route.usesDelayProxy
                                ? l.text('Urban route with fewer stops.')
                                : l.text('Steady traffic for the full route.'))
                          : l.isPolish
                          ? '${l.slowPatches(stats.slowStretches)} w jednym miejscu; poza tym płynnie.'
                          : '${stats.slowStretches} concentrated slow ${stats.slowStretches == 1 ? 'patch' : 'patches'}; otherwise steady.',
                      route: route,
                      showTrafficChip: option.showTrafficChip,
                      trafficCompareBaseline: option.trafficCompareBaseline,
                      baselineIsSmoother: option.baselineIsSmoother,
                      avgSpeedLabel: formatSpeedKmh(speed.averageMps),
                      medianSpeedLabel: formatSpeedKmh(speed.medianMps),
                    ),
                  ],
                );
              },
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
                        '${activeOption.title} · $activeMin min · $activeArrival',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    PremiumPill(
                      label: activeOption.pillLabel,
                      color: activeOption.pillColor,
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

class _RoutePageDots extends StatelessWidget {
  final int count;
  final int index;
  final List<String> labels;
  final List<Color> colors;

  const _RoutePageDots({
    required this.count,
    required this.index,
    required this.labels,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (i) {
        final active = i == index;
        final color = colors[i];
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: active ? 22 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: active ? color : c.ink3.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(99),
          ),
        );
      }),
    );
  }
}

class _MetricData {
  final String value;
  final String label;
  final IconData icon;
  final Color? color;

  const _MetricData({
    required this.value,
    required this.label,
    required this.icon,
    this.color,
  });
}

class _RouteSummaryCard extends StatelessWidget {
  final double badgeSize;
  final DriveFeelRating feel;
  final String title;
  final String subtitle;
  final Color accentColor;
  final List<_MetricData> metrics;
  final String description;
  final ScoredRoute route;
  final bool showTrafficChip;
  final ScoredRoute? trafficCompareBaseline;
  final bool baselineIsSmoother;
  final String avgSpeedLabel;
  final String medianSpeedLabel;

  const _RouteSummaryCard({
    required this.badgeSize,
    required this.feel,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.metrics,
    required this.description,
    required this.route,
    required this.showTrafficChip,
    this.trafficCompareBaseline,
    this.baselineIsSmoother = false,
    required this.avgSpeedLabel,
    required this.medianSpeedLabel,
  });

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final l = context.read<AppState>().l10n;

    return GlideCard(
      selected: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: badgeSize,
                height: badgeSize,
                child: DriveFeelBadge(
                  rating: feel,
                  size: badgeSize,
                  showScale: false,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: accentColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: c.ink2,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (var i = 0; i < metrics.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                MetricTile(
                  value: metrics[i].value,
                  label: metrics[i].label,
                  icon: metrics[i].icon,
                  color: metrics[i].color,
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              MetricTile(
                value: avgSpeedLabel,
                label: l.text('avg speed'),
                icon: Icons.speed_rounded,
                color: c.flow,
              ),
              const SizedBox(width: 10),
              MetricTile(
                value: medianSpeedLabel,
                label: l.text('median speed'),
                icon: Icons.show_chart_rounded,
                color: c.flow2,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            description,
            style: TextStyle(
              color: c.ink2,
              height: 1.4,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          CongestionBreakdownBar(route: route),
          const SizedBox(height: 10),
          CalmSignalChips(
            route: route,
            showTrafficChip: showTrafficChip,
            trafficCompareBaseline: trafficCompareBaseline,
            baselineIsSmoother: baselineIsSmoother,
          ),
        ],
      ),
    );
  }
}
