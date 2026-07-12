import 'package:flutter_test/flutter_test.dart';
import 'package:glide_mobile/core/drive_feel_rating.dart';
import 'package:glide_mobile/core/route_scoring.dart';
import 'package:glide_mobile/core/user_preference_profile.dart';
import 'dart:convert';
import 'dart:io';

void main() {
  test('absolute flow score mapping unchanged as fallback', () {
    expect(computeDriveFeelRating(43).level, 4);
    expect(computeDriveFeelRating(39).level, 3);
    expect(computeDriveFeelRating(55).level, 5);
    expect(computeDriveFeelRating(20).level, 1);
  });

  test('pool-relative rating ranks calm pick above fastest on Sienna corridor', () {
    final file = File('test/fixtures/sienna_lelewela_routes.json');
    final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    final raw = parseGoogleRoutes(data['routes'] as List<dynamic>?);
    final scored = scoreRoutes(raw);
    final calm = pickCalmRoute(scored, 0.15);
    final fastest = scored.first;

    final calmFeel = computeDriveFeelRatingRelative(calm, scored);
    final fastFeel = computeDriveFeelRatingRelative(fastest, scored);

    expect(calmFeel.level, greaterThanOrEqualTo(4));
    expect(calmFeel.level, greaterThan(fastFeel.level));
  });

  test('gauge value tracks level not raw flow score', () {
    expect(computeDriveFeelRating(43).gaugeValue, 80);
    expect(driveFeelRatingForLevel(4).gaugeValue, 80);
  });

  test('normalizes legacy commute history scores', () {
    expect(normalizeCommuteFeelLevel(43), 4);
    expect(normalizeCommuteFeelLevel(4), 4);
  });

  test('prioritized categories follow onboarding weights', () {
    final profile = assembleOnboardingProfile(
      OnboardingPreferenceAnswers()
        ..baselinePhilosophy = 'smoother'
        ..lightsSensitivity = 'lot'
        ..tradeoffChoice = 'strong_b'
        ..bumpsSensitivity = 'little'
        ..turnsPreference = 'none',
    );
    final priorities = prioritizedFrictionCategories(profile);
    expect(priorities.first, FrictionCategory.lights);
    expect(priorities, contains(FrictionCategory.stops));
  });
}
