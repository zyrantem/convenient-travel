import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/route_scoring.dart';
import '../state/app_state.dart';
import '../theme/glide_theme.dart';

class CongestionLegend extends StatelessWidget {
  const CongestionLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final l = context.watch<AppState>().l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l.text('Traffic'),
            style: TextStyle(
              color: c.ink2,
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          _LegendRow(color: c.flow, label: l.text('Smooth')),
          const SizedBox(height: 4),
          _LegendRow(color: c.choppy, label: l.text('Slow')),
          const SizedBox(height: 4),
          _LegendRow(color: c.hazard, label: l.text('Heavy')),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendRow({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 4,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            color: c.ink,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class CongestionBreakdownBar extends StatelessWidget {
  final ScoredRoute route;

  const CongestionBreakdownBar({super.key, required this.route});

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final l = context.watch<AppState>().l10n;
    final total = route.totalM > 0 ? route.totalM : 1.0;
    final smooth = (total - route.slowM - route.jamM).clamp(0, total);
    final slowFrac = route.slowM / total;
    final jamFrac = route.jamM / total;
    final smoothFrac = smooth / total;

    if (route.usesDelayProxy && route.congestedPct > 0) {
      final busy = route.congestedPct / 100.0;
      return _Bar(
        c: c,
        segments: [
          _Seg(fraction: 1 - busy, color: c.flow),
          _Seg(fraction: busy, color: c.choppy),
        ],
        labels: [
          l.text('Smooth'),
          l.isPolish
              ? 'Opóźnienie ${route.congestedPct}%'
              : 'Delayed ${route.congestedPct}%',
        ],
      );
    }

    return _Bar(
      c: c,
      segments: [
        _Seg(fraction: smoothFrac, color: c.flow),
        _Seg(fraction: slowFrac, color: c.choppy),
        _Seg(fraction: jamFrac, color: c.hazard),
      ],
      labels: [
        if (smoothFrac > 0.05)
          '${(smoothFrac * 100).round()}% ${l.isPolish ? 'płynnie' : 'smooth'}',
        if (slowFrac > 0.05)
          '${(slowFrac * 100).round()}% ${l.isPolish ? 'wolniej' : 'slow'}',
        if (jamFrac > 0.05)
          '${(jamFrac * 100).round()}% ${l.isPolish ? 'duży ruch' : 'heavy'}',
      ],
    );
  }
}

class _Seg {
  final double fraction;
  final Color color;
  const _Seg({required this.fraction, required this.color});
}

class _Bar extends StatelessWidget {
  final GlideColors c;
  final List<_Seg> segments;
  final List<String> labels;

  const _Bar({required this.c, required this.segments, required this.labels});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 10,
            child: Row(
              children: segments
                  .where((s) => s.fraction > 0.01)
                  .map(
                    (s) => Expanded(
                      flex: (s.fraction * 1000).round().clamp(1, 1000),
                      child: ColoredBox(color: s.color),
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
        if (labels.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            labels.join(' · '),
            style: TextStyle(
              color: c.ink2,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ],
    );
  }
}
