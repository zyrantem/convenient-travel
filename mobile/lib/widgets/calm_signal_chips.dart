import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/route_scoring.dart';
import '../state/app_state.dart';
import '../theme/glide_theme.dart';

class CalmSignalChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;

  const CalmSignalChip({
    super.key,
    required this.icon,
    required this.label,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final chipColor = color ?? c.ink2;
    return Padding(
      padding: const EdgeInsets.only(right: 12, bottom: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 19, color: chipColor),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              color: c.ink,
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class CalmSignalChips extends StatelessWidget {
  final ScoredRoute route;

  const CalmSignalChips({super.key, required this.route});

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final l = context.watch<AppState>().l10n;
    final s = route.calmSignals;
    final stats = <Widget>[];

    if (s.trafficSignals > 0) {
      stats.add(
        CalmSignalChip(
          icon: Icons.traffic,
          label: l.signalCount(s.trafficSignals, 'light'),
          color: c.choppy,
        ),
      );
    }
    if (s.stopSigns > 0) {
      stats.add(
        CalmSignalChip(
          icon: Icons.stop_circle_outlined,
          label: l.signalCount(s.stopSigns, 'stop'),
          color: c.hazard,
        ),
      );
    }
    if (s.speedBumps > 0) {
      stats.add(
        CalmSignalChip(
          icon: Icons.speed,
          label: l.signalCount(s.speedBumps, 'bump'),
          color: c.choppy,
        ),
      );
    }
    if (s.turns > 0) {
      stats.add(
        CalmSignalChip(
          icon: Icons.turn_right,
          label: l.signalCount(s.turns, 'turn'),
          color: c.ink2,
        ),
      );
    }
    if (route.congestedPct > 0) {
      stats.add(
        CalmSignalChip(
          icon: Icons.show_chart,
          label: l.isPolish
              ? '${route.congestedPct}% w korku'
              : '${route.congestedPct}% busy',
          color: route.congestedPct >= 25 ? c.hazard : c.choppy,
        ),
      );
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

    return Wrap(spacing: 8, runSpacing: 8, children: stats);
  }
}
