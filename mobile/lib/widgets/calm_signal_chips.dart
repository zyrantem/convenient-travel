import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/route_scoring.dart';
import '../core/traffic_labels.dart';
import '../core/user_preference_profile.dart';
import '../state/app_state.dart';
import '../theme/glide_theme.dart';

class CalmSignalChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final bool highlighted;

  const CalmSignalChip({
    super.key,
    required this.icon,
    required this.label,
    this.color,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final chipColor = color ?? c.ink2;
    final accent = highlighted ? (color ?? c.flow) : chipColor;

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 19, color: accent),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            color: c.ink,
            fontSize: 13,
            fontWeight: FontWeight.w900,
          ),
        ),
        if (highlighted) ...[
          const SizedBox(width: 6),
          Icon(Icons.star_rounded, size: 14, color: accent),
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(right: 8, bottom: 6),
      child: highlighted
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: content,
              ),
            )
          : content,
    );
  }
}

class CalmSignalChips extends StatelessWidget {
  final ScoredRoute route;
  /// When false, hides the traffic timing chip (use on recommended cards).
  final bool showTrafficChip;
  /// When set with [showTrafficChip], shows comparative traffic vs baseline.
  final ScoredRoute? trafficCompareBaseline;
  final bool baselineIsSmoother;
  final bool highlightPriorities;

  const CalmSignalChips({
    super.key,
    required this.route,
    this.showTrafficChip = true,
    this.trafficCompareBaseline,
    this.baselineIsSmoother = false,
    this.highlightPriorities = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final app = context.watch<AppState>();
    final l = app.l10n;
    final s = route.calmSignals;
    final priorities = highlightPriorities
        ? prioritizedFrictionCategories(app.preferenceProfile)
        : const <FrictionCategory>[];
    final stats = <Widget>[];

    bool isPriority(String kind) {
      final category = frictionCategoryForCalmSignal(kind);
      return category != null && priorities.contains(category);
    }

    if (s.trafficSignals > 0) {
      stats.add(
        CalmSignalChip(
          icon: Icons.traffic,
          label: l.signalCount(s.trafficSignals, 'light'),
          color: c.choppy,
          highlighted: isPriority('light'),
        ),
      );
    }
    if (s.stopSigns > 0) {
      stats.add(
        CalmSignalChip(
          icon: Icons.stop_circle_outlined,
          label: l.signalCount(s.stopSigns, 'stop'),
          color: c.hazard,
          highlighted: isPriority('stop'),
        ),
      );
    }
    if (s.speedBumps > 0) {
      stats.add(
        CalmSignalChip(
          icon: Icons.speed,
          label: l.signalCount(s.speedBumps, 'bump'),
          color: c.choppy,
          highlighted: isPriority('bump'),
        ),
      );
    }
    if (s.turns > 0) {
      stats.add(
        CalmSignalChip(
          icon: Icons.turn_right,
          label: l.signalCount(s.turns, 'turn'),
          color: c.ink2,
          highlighted: isPriority('turn'),
        ),
      );
    }

    if (showTrafficChip) {
      final compareLabel = trafficCompareBaseline != null
          ? formatTrafficComparisonChip(
              route,
              trafficCompareBaseline,
              polish: l.isPolish,
              baselineIsSmoother: baselineIsSmoother,
            )
          : null;
      if (compareLabel != null) {
        stats.add(
          CalmSignalChip(
            icon: Icons.compare_arrows_rounded,
            label: compareLabel,
            color: c.ink2,
          ),
        );
      } else if (route.congestedPct > 0) {
        stats.add(
          CalmSignalChip(
            icon: Icons.schedule_rounded,
            label: formatCongestionChipLabel(route, polish: l.isPolish),
            color: route.congestedPct >= 25 ? c.hazard : c.choppy,
            highlighted: isPriority('traffic'),
          ),
        );
      }
    }

    if (stats.isEmpty) {
      stats.add(
        CalmSignalChip(
          icon: Icons.waves,
          label: l.text('Open road'),
          color: c.flow,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (priorities.isNotEmpty && highlightPriorities) ...[
          Text(
            l.text('What matters to you on this route'),
            style: TextStyle(
              color: c.ink2,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
        ],
        Wrap(spacing: 8, runSpacing: 8, children: stats),
      ],
    );
  }
}
