import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:provider/provider.dart';

import '../core/app_localizations.dart';
import '../state/app_state.dart';
import '../theme/glide_theme.dart';
import '../widgets/address_autocomplete_field.dart';
import '../widgets/glide_ui.dart';
import '../widgets/location_picker_screen.dart';

class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final c = GlideTheme.of(context);
    final l = app.l10n;

    return GlideScaffold(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          children: [
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 480),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(.08, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(
                  key: ValueKey(app.onbStep),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: _buildStep(context, app, c),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(AppState.onbTotalSteps, (i) {
                final n = i + 1;
                final active = app.onbStep == n;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active ? c.flow : c.ink3,
                    borderRadius: BorderRadius.circular(999),
                  ),
                );
              }),
            ),
            const SizedBox(height: 20),
            PrimaryButton(
              label: l.text(
                app.onbStep == AppState.onbTotalSteps
                    ? 'Start gliding'
                    : 'Continue',
              ),
              icon: Icons.arrow_forward_rounded,
              onPressed: app.canAdvanceOnboarding ? () => app.onbNext() : null,
            ),
            SecondaryButton(
              label: l.text('Skip for now'),
              onPressed: () => app.onbSkip(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep(BuildContext context, AppState app, GlideColors c) {
    final l = app.l10n;
    return switch (app.onbStep) {
      1 => _welcomeStep(l, c),
      2 => _placesStep(context, app, l, c),
      3 => _preferenceStep(
          l,
          c,
          app,
          title: 'When driving in the city, what matters more to you?',
          options: const [
            ('fastest', 'Get there fastest', 'Shortest time, even if stop-start.'),
            ('balanced', 'Balanced', 'A mix of time and smooth driving.'),
            ('smoother', 'Keep me moving', 'Steadier drive, even if a few minutes longer.'),
          ],
          selected: app.onbAnswers.baselinePhilosophy,
          questionKey: 'baseline',
        ),
      4 => _preferenceStep(
          l,
          c,
          app,
          title: 'How much do you dislike having to stop at red lights?',
          options: const [
            ('none', 'Not at all', 'I barely notice them.'),
            ('little', 'A little', 'I prefer fewer if possible.'),
            ('quite', 'Quite a lot', 'I try to avoid routes with many lights.'),
            ('lot', 'A lot', 'Stopping at lights really frustrates me.'),
          ],
          selected: app.onbAnswers.lightsSensitivity,
          questionKey: 'lights',
        ),
      5 => _preferenceStep(
          l,
          c,
          app,
          title:
              'Route A: 22 min, 14 lights + 3 stops.\nRoute B: 29 min, 4 lights + 1 stop.\nWhich would you choose?',
          options: const [
            ('strong_a', 'Strongly Route A', 'Save time — I accept more stops.'),
            ('slight_a', 'Slightly Route A', 'Lean toward saving time.'),
            ('slight_b', 'Slightly Route B', 'Lean toward fewer stops.'),
            ('strong_b', 'Strongly Route B', 'Fewer stops — extra time is fine.'),
          ],
          selected: app.onbAnswers.tradeoffChoice,
          questionKey: 'tradeoff',
        ),
      6 => _preferenceStep(
          l,
          c,
          app,
          title: 'How much do speed bumps and rough road surfaces bother you?',
          options: const [
            ('none', 'Not at all', 'They do not bother me.'),
            ('little', 'A little', 'I slow down but it is fine.'),
            ('quite', 'Quite a bit', 'I try to avoid them.'),
            ('lot', 'A lot', 'They are genuinely annoying.'),
          ],
          selected: app.onbAnswers.bumpsSensitivity,
          questionKey: 'bumps',
        ),
      7 => _preferenceStep(
          l,
          c,
          app,
          title: 'How do you feel about routes with lots of turns?',
          options: const [
            ('none', 'I do not mind turns', 'Turns do not bother me at all.'),
            ('fewer', 'Prefer fewer turns', 'If the time difference is small.'),
            ('dislike', 'Dislike frequent turning', 'I really prefer straighter routes.'),
          ],
          selected: app.onbAnswers.turnsPreference,
          questionKey: 'turns',
        ),
      _ => _welcomeStep(l, c),
    };
  }

  Widget _welcomeStep(AppLocalizations l, GlideColors c) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const AppIconMark(size: 96, radius: 24),
        const SizedBox(height: 28),
        Text(
          l.text('Get there without\nthe stop-start.'),
          textAlign: TextAlign.center,
          style: sora(
            fontSize: 38,
            fontWeight: FontWeight.w900,
            color: c.ink,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          l.text(
            'Glide looks for the route that keeps you moving, even when it is not the absolute fastest.',
          ),
          textAlign: TextAlign.center,
          style: TextStyle(color: c.ink2, fontSize: 16, height: 1.45),
        ),
      ],
    );
  }

  Widget _placesStep(
    BuildContext context,
    AppState app,
    AppLocalizations l,
    GlideColors c,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          l.text('Save your\nusual places'),
          style: sora(
            fontSize: 36,
            fontWeight: FontWeight.w900,
            color: c.ink,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l.text('Add home and work so planning takes one tap.'),
          style: TextStyle(color: c.ink2),
        ),
        const SizedBox(height: 24),
        _field(
          context,
          c,
          l,
          app,
          l.text('Home'),
          l.text('Add your Home address'),
          Icons.home_outlined,
          app.homeAddress,
          app.setHomeAddress,
          app.commitHomeAddress,
        ),
        const SizedBox(height: 12),
        _field(
          context,
          c,
          l,
          app,
          l.text('Work'),
          l.text('Add your Work address'),
          Icons.work_outline,
          app.workAddress,
          app.setWorkAddress,
          app.commitWorkAddress,
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _preferenceStep(
    AppLocalizations l,
    GlideColors c,
    AppState app, {
    required String title,
    required List<(String, String, String)> options,
    required String? selected,
    required String questionKey,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          l.text(title),
          style: sora(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            color: c.ink,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l.text('Pick what feels most like you. You can change this later.'),
          style: TextStyle(color: c.ink2),
        ),
        const SizedBox(height: 20),
        for (final option in options) ...[
          _optionCard(
            c,
            title: l.text(option.$2),
            desc: l.text(option.$3),
            selected: selected == option.$1,
            onTap: () => app.setOnboardingAnswer(questionKey, option.$1),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _field(
    BuildContext context,
    GlideColors c,
    AppLocalizations l,
    AppState app,
    String label,
    String hintText,
    IconData icon,
    String value,
    ValueChanged<String> onChanged,
    Future<void> Function() onCommitted,
  ) {
    return GlideCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, color: c.flow),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: c.ink3, fontSize: 12)),
                AddressAutocompleteField(
                  value: value,
                  hintText: hintText,
                  dense: true,
                  onChanged: onChanged,
                  onPlaceSelected: (_) => onCommitted(),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: l.text('Pick on map'),
            onPressed: () => _pickOnMap(
              context,
              app: app,
              onPicked: (address) async {
                onChanged(address);
                await onCommitted();
              },
            ),
            style: IconButton.styleFrom(
              minimumSize: const Size(40, 40),
              padding: EdgeInsets.zero,
              backgroundColor: c.card2,
            ),
            icon: Icon(Icons.map_outlined, size: 20, color: c.ink2),
          ),
        ],
      ),
    );
  }

  Future<void> _pickOnMap(
    BuildContext context, {
    required AppState app,
    required Future<void> Function(String address) onPicked,
  }) async {
    ll.LatLng? initial;
    if (app.currentLocation != null) {
      initial = ll.LatLng(app.currentLocation!.lat, app.currentLocation!.lng);
    }

    final result = await Navigator.push<LocationPickResult>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialCenter: initial,
          l10n: app.l10n,
        ),
      ),
    );
    if (result == null) return;
    await onPicked(result.address);
  }

  Widget _optionCard(
    GlideColors c, {
    required String title,
    required String desc,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GlideCard(
      selected: selected,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: selected ? c.flow : c.ink,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 4),
          Text(desc, style: TextStyle(color: c.ink2, height: 1.35, fontSize: 14)),
        ],
      ),
    );
  }
}
