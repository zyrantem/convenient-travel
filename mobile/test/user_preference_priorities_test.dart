import 'package:flutter_test/flutter_test.dart';
import 'package:glide_mobile/core/user_preference_profile.dart';

void main() {
  test('prioritizedFrictionCategories returns top weighted categories', () {
    final profile = UserPreferenceProfile.defaults().copyWith(
      multipliers: {
        for (final c in FrictionCategory.values) c: 1.0,
        FrictionCategory.lights: 2.0,
        FrictionCategory.bumps: 1.5,
      },
    );
    final priorities = prioritizedFrictionCategories(profile);
    expect(priorities.first, FrictionCategory.lights);
    expect(priorities, contains(FrictionCategory.bumps));
    expect(priorities, isNot(contains(FrictionCategory.traffic)));
  });
}
