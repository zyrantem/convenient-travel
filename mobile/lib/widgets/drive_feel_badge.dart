import 'package:flutter/material.dart';

import '../core/drive_feel_rating.dart';
import '../theme/glide_theme.dart';
import 'gauge.dart';

class DriveFeelBadge extends StatelessWidget {
  final DriveFeelRating rating;
  final double size;
  final String captionKey;
  final bool showScale;
  final int? gaugeOverride;

  const DriveFeelBadge({
    super.key,
    required this.rating,
    required this.size,
    this.captionKey = 'DRIVE FEEL',
    this.showScale = true,
    this.gaugeOverride,
  });

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final l = Localizations.localeOf(context).languageCode == 'pl';
    final label = _localizedLabel(rating.shortLabelKey, polish: l);
    final caption = _localizedCaption(captionKey, polish: l);
    final accent = rating.color(c);
    final fontSize = size >= 100 ? 15.0 : size >= 88 ? 12.5 : size >= 74 ? 11.5 : 10.5;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          GaugeWidget(
            value: gaugeOverride ?? rating.gaugeValue,
            size: size,
            gradientId: 'feel-${rating.level}',
            accentColor: accent,
            secondaryAccentColor: rating.secondaryColor(c),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: size * 0.14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: sora(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w900,
                      color: accent,
                      height: 1.05,
                      letterSpacing: -.2,
                    ),
                  ),
                ),
                if (caption.isNotEmpty) ...[
                  SizedBox(height: size * 0.03),
                  Text(
                    caption,
                    textAlign: TextAlign.center,
                    style: sora(
                      fontSize: size >= 100 ? 7 : 6,
                      fontWeight: FontWeight.w900,
                      color: c.ink2,
                      letterSpacing: .7,
                    ),
                  ),
                ],
                if (showScale) ...[
                  SizedBox(height: size * 0.05),
                  _FeelScaleDots(level: rating.level, palette: c),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeelScaleDots extends StatelessWidget {
  final int level;
  final GlideColors palette;

  const _FeelScaleDots({required this.level, required this.palette});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final dotLevel = i + 1;
        final active = dotLevel == level;
        final color = switch (dotLevel) {
          1 => palette.hazard,
          2 => palette.choppy,
          3 => palette.flow,
          4 => palette.flow2,
          _ => palette.reward,
        };
        return Container(
          width: active ? 7 : 5,
          height: active ? 7 : 5,
          margin: const EdgeInsets.symmetric(horizontal: 1.5),
          decoration: BoxDecoration(
            color: active ? color : color.withValues(alpha: .22),
            shape: BoxShape.circle,
            border: active
                ? Border.all(color: color.withValues(alpha: .55), width: 1)
                : null,
          ),
        );
      }),
    );
  }
}

String _localizedLabel(String key, {required bool polish}) => switch (key) {
      'Rough' => polish ? 'Uciążliwa' : 'Rough',
      'Choppy' => polish ? 'Rwana' : 'Choppy',
      'City pace' => polish ? 'Miejska' : 'City pace',
      'Easy' => polish ? 'Lekka' : 'Easy',
      'Smooth' => polish ? 'Płynna' : 'Smooth',
      _ => key,
    };

String localizedDriveFeelLongLabel(String key, {required bool polish}) =>
    switch (key) {
      'Rough ride' => polish ? 'Uciążliwy przejazd' : 'Rough ride',
      'Stop-start' => polish ? 'Jazda z postojami' : 'Stop-start drive',
      'Typical city drive' =>
        polish ? 'Typowa miejska trasa' : 'Typical city drive',
      'Easy drive' => polish ? 'Lekki przejazd' : 'Easy drive',
      'Smooth cruise' => polish ? 'Płynna jazda' : 'Smooth cruise',
      _ => key,
    };

String _localizedCaption(String key, {required bool polish}) => switch (key) {
      'DRIVE FEEL' => polish ? 'ODCZUCIE JAZDY' : 'DRIVE FEEL',
      'GLIDE SCORE' => polish ? 'ODCZUCIE JAZDY' : 'DRIVE FEEL',
      _ => key,
    };
