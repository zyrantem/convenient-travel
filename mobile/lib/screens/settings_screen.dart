import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../state/app_state.dart';
import '../theme/glide_theme.dart';
import '../widgets/glide_ui.dart';
import '../widgets/preference_sliders.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final c = GlideTheme.of(context);
    final l = app.l10n;

    final homeLabel = shortAddress(app.homeAddress).isNotEmpty
        ? shortAddress(app.homeAddress)
        : l.text('Not set');
    final workLabel = shortAddress(app.workAddress).isNotEmpty
        ? shortAddress(app.workAddress)
        : l.text('Not set');

    return GlideScaffold(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => app.go('home'),
                icon: const Icon(Icons.arrow_back),
              ),
              const SizedBox(width: 8),
              Text(
                l.text('Your Glide'),
                style: sora(
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  color: c.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            l.text('Route priority'),
            style: TextStyle(color: c.ink2, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          _segment(
            context,
            c,
            [
              ('moving', l.text('Keep me moving')),
              ('fast', l.text('Get there fastest')),
            ],
            app.pref,
            (v) => app.setPref(v),
          ),
          const SizedBox(height: 20),
          Text(
            l.text('Driving preferences'),
            style: TextStyle(color: c.ink2, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            l.text(
              'Fine-tune how much each type of interruption affects your drive feel and route picks.',
            ),
            style: TextStyle(color: c.ink3, fontSize: 13, height: 1.35),
          ),
          const SizedBox(height: 12),
          PreferenceSlidersPanel(
            l: l,
            profile: app.preferenceProfile,
            onSmoothnessChanged: app.setStopStartSmoothness,
            onCategoryChanged: app.setFrictionMultiplier,
            onReset: app.resetPreferenceProfile,
          ),
          const SizedBox(height: 20),
          Text(
            l.text('Guidance style'),
            style: TextStyle(color: c.ink2, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          _segment(
            context,
            c,
            [
              ('quiet', l.text('Quiet')),
              ('balanced', l.text('Balanced')),
              ('chatty', l.text('Chatty')),
            ],
            app.voice,
            (v) => app.setVoice(v),
          ),
          const SizedBox(height: 20),
          Text(
            l.text('Appearance'),
            style: TextStyle(color: c.ink2, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          _segment(
            context,
            c,
            [
              ('system', l.text('Auto')),
              ('light', l.text('Light')),
              ('dark', l.text('Dark')),
            ],
            app.themeMode,
            app.setThemeMode,
          ),
          const SizedBox(height: 20),
          Text(
            l.text('Language'),
            style: TextStyle(color: c.ink2, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          _segment(
            context,
            c,
            [('en', l.text('English')), ('pl', l.text('Polish'))],
            app.languageCode,
            app.setLanguage,
          ),
          const SizedBox(height: 20),
          Text(
            l.text('Saved places'),
            style: TextStyle(color: c.ink2, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          GlideCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _listRow(
                  c,
                  Icons.home_rounded,
                  l.text('Home'),
                  homeLabel,
                  c.flow,
                ),
                Divider(height: 1, color: c.line),
                _listRow(
                  c,
                  Icons.work_rounded,
                  l.text('Work'),
                  workLabel,
                  c.flow2,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l.text('Saved places can be changed during route planning.'),
            style: TextStyle(color: c.ink2, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _segment(
    BuildContext context,
    GlideColors c,
    List<(String, String)> options,
    String selected,
    ValueChanged<String> onSelect,
  ) {
    return Padding(
      padding: EdgeInsets.zero,
      child: Row(
        children: options.map((opt) {
          final active = selected == opt.$1;
          return Expanded(
            child: GestureDetector(
              onTap: () => onSelect(opt.$1),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  children: [
                    Text(
                      opt.$2,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: active ? c.flow : c.ink,
                        fontWeight: FontWeight.w900,
                        fontSize: options.length > 2 ? 13 : 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      height: 3,
                      width: active ? 30 : 0,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [c.flow, c.flow2]),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _listRow(
    GlideColors c,
    IconData icon,
    String key,
    String value,
    Color accent,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Row(
        children: [
          Icon(icon, color: accent, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  key,
                  style: TextStyle(color: c.ink, fontWeight: FontWeight.w800),
                ),
                Text(value, style: TextStyle(color: c.ink2, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
