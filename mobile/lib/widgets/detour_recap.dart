import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_localizations.dart';
import '../core/detour_tracker.dart';
import '../core/format.dart';
import '../core/route_memory.dart';
import '../state/app_state.dart';
import '../theme/glide_theme.dart';
import '../widgets/glide_ui.dart';

class DetourRecapSection extends StatefulWidget {
  final List<DetourSegment> detours;

  const DetourRecapSection({super.key, required this.detours});

  @override
  State<DetourRecapSection> createState() => _DetourRecapSectionState();
}

class _DetourRecapSectionState extends State<DetourRecapSection> {
  final Set<int> _answered = {};

  List<DetourSegment> get _significant =>
      widget.detours.where((d) => d.isSignificant).take(3).toList();

  int get _totalDetourMeters => widget.detours.fold(
    0,
    (sum, d) => sum + d.distanceMeters.round(),
  );

  int get _totalDetourSeconds => widget.detours.fold(
    0,
    (sum, d) => sum + d.durationSeconds,
  );

  @override
  Widget build(BuildContext context) {
    if (_significant.isEmpty) {
      if (widget.detours.isEmpty) return const SizedBox.shrink();
      return _minorSummary(context);
    }
    return _significantSummary(context);
  }

  Widget _minorSummary(BuildContext context) {
    final c = GlideTheme.of(context);
    final l = context.read<AppState>().l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: GlideCard(
        child: Text(
          l.replace('Brief detour noted ({count}).', {
            'count': '${widget.detours.length}',
          }),
          style: TextStyle(color: c.ink2, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  Widget _significantSummary(BuildContext context) {
    final c = GlideTheme.of(context);
    final l = context.read<AppState>().l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: GlideCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.text('Detours'),
              style: sora(
                color: c.ink,
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l.replace('{count} detours · {distance} · {time}', {
                'count': '${_significant.length}',
                'distance': formatDistance(_totalDetourMeters),
                'time': formatMinutes(_totalDetourSeconds.clamp(0, 86400)),
              }),
              style: TextStyle(color: c.ink2, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < _significant.length; i++)
              if (!_answered.contains(i)) _detourQuestions(context, i, _significant[i]),
          ],
        ),
      ),
    );
  }

  Widget _detourQuestions(BuildContext context, int index, DetourSegment detour) {
    final c = GlideTheme.of(context);
    final l = context.read<AppState>().l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.replace('Detour {n}', {'n': '${index + 1}'}),
            style: TextStyle(color: c.ink, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            l.text('Why did you leave the planned route?'),
            style: TextStyle(color: c.ink2, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _reasonChip(context, index, detour, DetourReason.traffic, l.text('Heavy traffic')),
              _reasonChip(context, index, detour, DetourReason.roadClosed, l.text('Road closed')),
              _reasonChip(context, index, detour, DetourReason.shortcut, l.text('Shortcut I know')),
              _reasonChip(context, index, detour, DetourReason.errand, l.text('Errand / stop')),
              _reasonChip(context, index, detour, DetourReason.wrongTurn, l.text('Wrong turn')),
              _reasonChip(context, index, detour, DetourReason.other, l.text('Other')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _reasonChip(
    BuildContext context,
    int index,
    DetourSegment detour,
    DetourReason reason,
    String label,
  ) {
    final l = context.read<AppState>().l10n;
    return ActionChip(
      label: Text(label),
      onPressed: () => _showAgainDialog(context, index, detour, reason, l),
    );
  }

  Future<void> _showAgainDialog(
    BuildContext context,
    int index,
    DetourSegment detour,
    DetourReason reason,
    AppLocalizations l,
  ) async {
    final again = await showDialog<AgainPreference>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.text('Take this way again?')),
        content: Text(l.text('On this same trip, would you choose this detour again?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, AgainPreference.no),
            child: Text(l.text('No')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, AgainPreference.sometimes),
            child: Text(l.text('Sometimes')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, AgainPreference.yes),
            child: Text(l.text('Yes')),
          ),
        ],
      ),
    );
    if (again == null || !context.mounted) return;
    await context.read<AppState>().recordDetourFeedback(
      path: detour.path,
      reason: reason,
      again: again,
    );
    setState(() => _answered.add(index));
  }
}
