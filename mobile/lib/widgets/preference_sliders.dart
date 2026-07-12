import 'package:flutter/material.dart';

import '../core/app_localizations.dart';
import '../core/user_preference_profile.dart';
import '../theme/glide_theme.dart';
import 'glide_ui.dart';

typedef FrictionMultiplierChanged = void Function(
  FrictionCategory category,
  double value,
);

class PreferenceSlidersPanel extends StatelessWidget {
  final AppLocalizations l;
  final UserPreferenceProfile profile;
  final ValueChanged<double> onSmoothnessChanged;
  final FrictionMultiplierChanged onCategoryChanged;
  final VoidCallback onReset;

  const PreferenceSlidersPanel({
    super.key,
    required this.l,
    required this.profile,
    required this.onSmoothnessChanged,
    required this.onCategoryChanged,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);

    return GlideCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FrictionSlider(
            colors: c,
            l: l,
            label: l.text('Overall smoothness'),
            hint: l.text(
              'How much stop-start friction should affect your routes',
            ),
            value: profile.averageStopStartMultiplier,
            onChanged: onSmoothnessChanged,
          ),
          Divider(height: 24, color: c.line),
          for (final category in FrictionCategory.values) ...[
            _FrictionSlider(
              colors: c,
              l: l,
              label: l.text(frictionCategoryLabelKey(category)),
              value: profile.multiplierFor(category),
              onChanged: (value) => onCategoryChanged(category, value),
            ),
            if (category != FrictionCategory.traffic) const SizedBox(height: 4),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onReset,
              child: Text(
                l.text('Reset to onboarding preferences'),
                style: TextStyle(
                  color: c.flow,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FrictionSlider extends StatelessWidget {
  final GlideColors colors;
  final AppLocalizations l;
  final String label;
  final String? hint;
  final double value;
  final ValueChanged<double> onChanged;

  const _FrictionSlider({
    required this.colors,
    required this.l,
    required this.label,
    this.hint,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: colors.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
              Text(
                _levelLabel(value),
                style: TextStyle(
                  color: colors.ink3,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(
              hint!,
              style: TextStyle(color: colors.ink3, fontSize: 12, height: 1.3),
            ),
          ],
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              activeTrackColor: colors.flow,
              inactiveTrackColor: colors.line,
              thumbColor: colors.flow,
              overlayColor: colors.flow.withValues(alpha: 0.12),
            ),
            child: Slider(
              min: frictionMultiplierMin,
              max: frictionMultiplierMax,
              value: value.clamp(frictionMultiplierMin, frictionMultiplierMax),
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  String _levelLabel(double multiplier) {
    if (multiplier <= 0.65) return l.text('Low');
    if (multiplier <= 0.95) return l.text('Mild');
    if (multiplier <= 1.15) return l.text('Neutral');
    if (multiplier <= 1.65) return l.text('High');
    return l.text('Strong');
  }
}
