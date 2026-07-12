import 'package:flutter_test/flutter_test.dart';
import 'package:glide_mobile/core/user_preference_profile.dart';

void main() {
  test('assembleOnboardingProfile applies baseline and category overrides', () {
    final answers = OnboardingPreferenceAnswers()
      ..baselinePhilosophy = 'smoother'
      ..lightsSensitivity = 'lot'
      ..tradeoffChoice = 'strong_b'
      ..bumpsSensitivity = 'quite'
      ..turnsPreference = 'dislike';

    final profile = assembleOnboardingProfile(answers);

    expect(profile.multiplierFor(FrictionCategory.lights), greaterThan(1.4));
    expect(profile.multiplierFor(FrictionCategory.bumps), 1.5);
    expect(profile.multiplierFor(FrictionCategory.turns), 1.8);
    expect(profile.multiplierFor(FrictionCategory.traffic), 1.0);
    expect(profile.source, 'onboarding');
  });

  test('calculateUserFriction scales by profile multipliers', () {
    const features = RouteFrictionFeatures(
      lights: 10,
      stops: 2,
      bumps: 1,
      simpleTurns: 4,
      complexTurns: 1,
      trafficExtraSeconds: 120,
    );

    final neutral = UserPreferenceProfile.defaults();
    final lightSensitive = neutral.copyWith(
      multipliers: {
        ...neutral.multipliers,
        FrictionCategory.lights: 2.0,
      },
    );

    expect(
      calculateUserFriction(features, lightSensitive),
      greaterThan(calculateUserFriction(features, neutral)),
    );
  });

  test('prefFromBaselinePhilosophy maps to legacy route priority', () {
    expect(prefFromBaselinePhilosophy('fastest'), 'fast');
    expect(prefFromBaselinePhilosophy('balanced'), 'moving');
    expect(prefFromBaselinePhilosophy('smoother'), 'moving');
  });

  test('profile round-trips through json', () {
    final original = assembleOnboardingProfile(
      OnboardingPreferenceAnswers()
        ..baselinePhilosophy = 'balanced'
        ..lightsSensitivity = 'little'
        ..tradeoffChoice = 'slight_a'
        ..bumpsSensitivity = 'little'
        ..turnsPreference = 'fewer',
    );
    final restored = UserPreferenceProfile.fromJson(original.toJson());
    expect(
      restored.multiplierFor(FrictionCategory.lights),
      original.multiplierFor(FrictionCategory.lights),
    );
  });
}
