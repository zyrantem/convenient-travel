import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/drive_feel_rating.dart';
import '../core/format.dart';
import '../core/app_localizations.dart';
import '../core/profile_from_route.dart';
import '../core/route_speed.dart';
import '../core/stop_tracker.dart';
import '../core/route_stats.dart';
import '../core/speed_tracker.dart';
import '../core/trip_speed_report.dart';
import '../core/trip_tracker.dart';
import '../state/app_state.dart';
import '../theme/glide_theme.dart';
import '../widgets/detour_recap.dart';
import '../widgets/drive_feel_badge.dart';
import '../widgets/glide_ui.dart';

String formatStopComparison(TripStopSummary summary, AppLocalizations l) {
  final total = formatStoppedDuration(summary.totalStoppedSeconds);

  if (!summary.hasActual && !summary.hasPredicted) {
    return l.text('No full stops detected along the way.');
  }
  if (summary.hasPredicted && summary.hasActual) {
    if (summary.actualCount == summary.predictedCount) {
      return l.replace('About {predicted} stops as expected, {total} total.', {
        'predicted': summary.predictedCount,
        'total': total,
      });
    }
    if (summary.actualCount > summary.predictedCount) {
      return l.replace(
        'Route expected about {predicted} stops; you stopped {actual} times for {total}.',
        {
          'predicted': summary.predictedCount,
          'actual': summary.actualCount,
          'total': total,
        },
      );
    }
    return l.replace(
      'Only {actual} stops for {total} — smoother than the {predicted} we expected.',
      {
        'actual': summary.actualCount,
        'total': total,
        'predicted': summary.predictedCount,
      },
    );
  }
  if (summary.hasActual) {
    return l.replace('You stopped {actual} times for {total}.', {
      'actual': summary.actualCount,
      'total': total,
    });
  }
  return l.text('No stops predicted on this route.');
}

String _statusLabel(TripProgress? progress, AppLocalizations l) {
  if (progress == null || progress.completed) return l.text('Arrived');
  if (progress.neverStarted) {
    return l.text('Trip ended before driving started');
  }
  if (progress.endedEarly) return l.text('Trip ended early');
  return l.text('Trip complete');
}

String _headlineLabel(DriveFeelRating rating, TripProgress? progress, AppLocalizations l) {
  if (progress?.neverStarted == true) {
    return l.text('No drive recorded.');
  }
  return localizedDriveFeelLongLabel(
    rating.longLabelKey,
    polish: l.isPolish,
  );
}

class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final c = GlideTheme.of(context);
    final l = app.l10n;
    final route = app.selectedRoute;
    final trip = app.lastTripResult;
    final progress = trip?.progress;
    final stopSummary = trip?.stops;

    if (route == null || app.routes.isEmpty) {
      return GlideScaffold(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.text('Arrived'),
                style: TextStyle(color: c.flow, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                l.text('Trip complete'),
                style: sora(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l.text("Couldn't load the route details for this drive."),
                style: TextStyle(color: c.ink2),
              ),
              const Spacer(),
              PrimaryButton(
                label: l.text('Done'),
                onPressed: () => app.go('home'),
              ),
            ],
          ),
        ),
      );
    }

    final usedLiveProgress = progress?.hasStartedDriving == true;
    final drivenMeters = usedLiveProgress ? progress!.drivenMeters : route.meters;
    final drivenSeconds = usedLiveProgress ? progress!.drivenSeconds : route.seconds;
    final completionPct = progress == null
        ? 100
        : (progress.completionFraction * 100).round().clamp(0, 100);

    final routeFeel = computeDriveFeelRatingRelative(route, app.routes);
    final displayGauge =
        (app.animScore > 0 ? app.animScore : routeFeel.gaugeValue).clamp(0, 100);
    final originLabel = shortAddress(
      app.originMode == 'current'
          ? l.text('Start')
          : l.placeLabel(
              app.originPlace?.label ?? app.originPlace?.address ?? 'Start',
            ),
    );
    final destLabel = shortAddress(
      app.destinationAddress.isNotEmpty
          ? app.destinationAddress
          : l.text('Destination'),
    );
    final choppyLabel = choppyLocationHint(route);
    final minutesSaved = progress?.completed == true ? app.minutesSaved : 0;
    final streak = app.smoothCommuteStreak;
    final stats = computeRouteStats(route);
    final feelRating = routeFeel;
    final stops =
        stopSummary ??
        TripStopSummary.fromRoute(
          route,
          StopTracker(),
          completionFraction: progress?.completionFraction ?? 1.0,
        );
    final detours = trip?.detours ?? const [];
    final speedEstimate = computeRouteSpeedEstimate(route);
    final actualSpeed = trip?.speed ?? SpeedSummary.empty;
    final timeDeltaSeconds = usedLiveProgress
        ? drivenSeconds - progress!.routeSeconds
        : 0;
    final avgSpeedDelta = usedLiveProgress && actualSpeed.averageMps > 0
        ? actualSpeed.averageMps - speedEstimate.averageMps
        : 0.0;
    final medianSpeedDelta = usedLiveProgress && actualSpeed.medianMps > 0
        ? actualSpeed.medianMps - speedEstimate.medianMps
        : 0.0;

    return GlideScaffold(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            _statusLabel(progress, l),
            style: TextStyle(
              color: c.flow,
              fontWeight: FontWeight.w900,
              letterSpacing: .3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _headlineLabel(feelRating, progress, l),
            style: sora(
              fontSize: 34,
              fontWeight: FontWeight.w900,
              color: c.ink,
            ),
          ),
          if (progress?.endedEarly == true) ...[
            const SizedBox(height: 8),
            Text(
              l.replace('{pct}% of route completed', {'pct': completionPct}),
              style: TextStyle(color: c.ink2, fontWeight: FontWeight.w700),
            ),
          ],
          if (progress?.neverStarted == true) ...[
            const SizedBox(height: 8),
            Text(
              l.text("We'll start tracking once you're moving."),
              style: TextStyle(color: c.ink2),
            ),
          ],
          if (progress?.neverStarted != true) ...[
            const SizedBox(height: 18),
            SizedBox(
              height: 204,
              child: DriveFeelBadge(
                rating: routeFeel,
                size: 194,
                captionKey: 'GLIDE SCORE',
                gaugeOverride: displayGauge,
              ),
            ),
          ],
          if (minutesSaved > 0) ...[
            const SizedBox(height: 20),
            Text.rich(
              TextSpan(
                style: TextStyle(color: c.ink, fontSize: 18, height: 1.35),
                children: [
                  TextSpan(text: l.text('Saved about\n')),
                  TextSpan(
                    text: l.aboutMinutes(minutesSaved),
                    style: TextStyle(
                      color: c.reward,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  TextSpan(text: l.text(' of stop-and-go.')),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l.text('Compared with the fastest route available.'),
              style: TextStyle(color: c.ink2),
            ),
          ],
          const SizedBox(height: 24),
          GlideCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.text('What happened'),
                        style: sora(
                          color: c.ink,
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (progress?.neverStarted != true)
                      PremiumPill(
                        icon: feelRating.level >= 4
                            ? null
                            : Icons.insights_rounded,
                        label: localizedDriveFeelLongLabel(
                          feelRating.longLabelKey,
                          polish: l.isPolish,
                        ),
                        color: feelRating.color(c),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                if (progress?.neverStarted == true)
                  Text(
                    l.text('Trip ended before driving started'),
                    style: TextStyle(
                      color: c.ink2,
                      height: 1.45,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else ...[
                  Row(
                    children: [
                      MetricTile(
                        value: '${formatMinutes(drivenSeconds)} min',
                        label: l.text('travel time'),
                        icon: Icons.schedule_rounded,
                      ),
                      const SizedBox(width: 10),
                      MetricTile(
                        value: formatDistance(drivenMeters),
                        label: l.text('distance'),
                        icon: Icons.route_rounded,
                        color: c.flow2,
                      ),
                      const SizedBox(width: 10),
                      MetricTile(
                        value: usedLiveProgress
                            ? formatSignedMinutes(timeDeltaSeconds)
                            : '${stats.slowStretches}',
                        label: usedLiveProgress
                            ? l.text('vs estimate')
                            : l.text('slow patches'),
                        icon: usedLiveProgress
                            ? Icons.compare_arrows_rounded
                            : Icons.traffic_rounded,
                        color: usedLiveProgress
                            ? (timeDeltaSeconds <= 0 ? c.reward : c.choppy)
                            : (stats.slowStretches == 0 ? c.reward : c.choppy),
                      ),
                    ],
                  ),
                  if (progress?.endedEarly == true) ...[
                    const SizedBox(height: 10),
                    Text(
                      l.replace('Ended with {distance} left.', {
                        'distance': formatDistance(progress!.remainingMeters),
                      }),
                      style: TextStyle(color: c.ink2, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Text(
                    l.text('Speed along the route'),
                    style: TextStyle(
                      color: c.ink,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      MetricTile(
                        value: formatSpeedKmh(speedEstimate.averageMps),
                        label: l.text('est. avg'),
                        icon: Icons.speed_outlined,
                        color: c.ink2,
                      ),
                      const SizedBox(width: 10),
                      MetricTile(
                        value: usedLiveProgress && actualSpeed.averageMps > 0
                            ? formatSpeedKmh(actualSpeed.averageMps)
                            : '—',
                        label: l.text('actual avg'),
                        icon: Icons.speed_rounded,
                        color: usedLiveProgress
                            ? (avgSpeedDelta >= 0 ? c.flow2 : c.choppy)
                            : c.ink3,
                      ),
                      const SizedBox(width: 10),
                      MetricTile(
                        value: usedLiveProgress && actualSpeed.averageMps > 0
                            ? formatSpeedDeltaKmh(avgSpeedDelta)
                            : '—',
                        label: l.text('avg delta'),
                        icon: Icons.trending_flat_rounded,
                        color: usedLiveProgress
                            ? (avgSpeedDelta.abs() < 0.4
                                  ? c.reward
                                  : avgSpeedDelta > 0
                                  ? c.flow2
                                  : c.choppy)
                            : c.ink3,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      MetricTile(
                        value: formatSpeedKmh(speedEstimate.medianMps),
                        label: l.text('est. median'),
                        icon: Icons.show_chart_outlined,
                        color: c.ink2,
                      ),
                      const SizedBox(width: 10),
                      MetricTile(
                        value: usedLiveProgress && actualSpeed.medianMps > 0
                            ? formatSpeedKmh(actualSpeed.medianMps)
                            : '—',
                        label: l.text('actual median'),
                        icon: Icons.show_chart_rounded,
                        color: usedLiveProgress
                            ? (medianSpeedDelta >= 0 ? c.flow2 : c.choppy)
                            : c.ink3,
                      ),
                      const SizedBox(width: 10),
                      MetricTile(
                        value: usedLiveProgress && actualSpeed.medianMps > 0
                            ? formatSpeedDeltaKmh(medianSpeedDelta)
                            : '—',
                        label: l.text('median delta'),
                        icon: Icons.trending_flat_rounded,
                        color: usedLiveProgress
                            ? (medianSpeedDelta.abs() < 0.4
                                  ? c.reward
                                  : medianSpeedDelta > 0
                                  ? c.flow2
                                  : c.choppy)
                            : c.ink3,
                      ),
                    ],
                  ),
                  if (usedLiveProgress) ...[
                    const SizedBox(height: 8),
                    Text(
                      formatTimeDeviation(
                        drivenSeconds,
                        progress!.routeSeconds,
                        l,
                      ),
                      style: TextStyle(color: c.ink2, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    formatSpeedComparison(
                      estimate: speedEstimate,
                      actual: actualSpeed,
                      hasLiveProgress: usedLiveProgress,
                      l: l,
                    ),
                    style: TextStyle(
                      color: c.ink2,
                      height: 1.45,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    l.text('Stops along the way'),
                    style: TextStyle(
                      color: c.ink,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      MetricTile(
                        value: '${stops.predictedCount}',
                        label: l.text('predicted'),
                        icon: Icons.traffic_outlined,
                        color: c.ink2,
                      ),
                      const SizedBox(width: 10),
                      MetricTile(
                        value: '${stops.actualCount}',
                        label: l.text('actual'),
                        icon: Icons.pause_circle_outline_rounded,
                        color: stops.actualCount <= stops.predictedCount
                            ? c.reward
                            : c.choppy,
                      ),
                      const SizedBox(width: 10),
                      MetricTile(
                        value: stops.totalStoppedSeconds > 0
                            ? formatStoppedDuration(stops.totalStoppedSeconds)
                            : '0s',
                        label: l.text('stopped'),
                        icon: Icons.timer_outlined,
                        color: c.flow2,
                      ),
                    ],
                  ),
                  if (stops.predictedLights > 0 ||
                      stops.predictedStopSigns > 0) ...[
                    const SizedBox(height: 8),
                    Text(
                      l.replace('Forecast: {lights}, {stops}', {
                        'lights': l.signalCount(stops.predictedLights, 'light'),
                        'stops': l.signalCount(stops.predictedStopSigns, 'stop'),
                      }),
                      style: TextStyle(color: c.ink2, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    formatStopComparison(stops, l),
                    style: TextStyle(
                      color: c.ink2,
                      height: 1.45,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    progress?.completed == true
                        ? stats.slowStretches == 0
                              ? l.text(
                                  'You stayed in free-flowing traffic for the whole drive.',
                                )
                              : l.isPolish
                              ? 'Najwolniejszy odcinek był w pobliżu ${choppyLabel ?? destLabel}. Pozostała część trasy była płynna.'
                              : 'The slowest part was near ${choppyLabel ?? destLabel}. The rest of the drive stayed steady.'
                        : l.replace('You covered {distance} in {time}.', {
                            'distance': formatDistance(drivenMeters),
                            'time': l.minutes(
                              (drivenSeconds / 60).round().clamp(1, 9999),
                            ),
                          }),
                    style: TextStyle(
                      color: c.ink2,
                      height: 1.45,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Text(
                  '$originLabel  →  $destLabel',
                  style: TextStyle(
                    color: c.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          DetourRecapSection(detours: detours),
          if (streak >= 2 && progress?.completed == true) ...[
            const SizedBox(height: 16),
            GlideCard(
              child: Row(
                children: [
                  Icon(Icons.waves, color: c.flow2),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.isPolish
                              ? '${l.commutes(streak)} z rzędu'
                              : '${l.commutes(streak)} in a row',
                          style: TextStyle(
                            color: c.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          l.text('Nice streak.'),
                          style: TextStyle(color: c.ink2),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (progress?.neverStarted != true) ...[
            const SizedBox(height: 20),
            Text(
              l.text('How did that drive feel?'),
              style: sora(
                color: c.ink,
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),
            Text(
              l.text('This helps tune your routes.'),
              style: TextStyle(color: c.ink2),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: app.thumbUp,
                    icon: const Icon(Icons.thumb_up_outlined),
                    label: Text(l.text('Good')),
                    style: FilledButton.styleFrom(
                      foregroundColor: app.thumb == 'up' ? Colors.white : c.ink,
                      minimumSize: const Size(0, 60),
                      backgroundColor: app.thumb == 'up' ? c.flow : c.card2,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: app.thumbDown,
                    icon: const Icon(Icons.thumb_down_outlined),
                    label: Text(l.text('Rough')),
                    style: FilledButton.styleFrom(
                      foregroundColor: app.thumb == 'down' ? Colors.white : c.ink,
                      minimumSize: const Size(0, 60),
                      backgroundColor: app.thumb == 'down' ? c.choppy : c.card2,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 24),
          PrimaryButton(label: l.text('Done'), onPressed: () => app.go('home')),
        ],
      ),
    );
  }
}
