/// Personalized friction weights for route scoring (Phase 1: static onboarding).
enum FrictionCategory {
  lights,
  stops,
  bumps,
  turns,
  traffic,
}

extension FrictionCategoryKey on FrictionCategory {
  String get storageKey => name;
}

/// Default base costs in seconds before user multipliers are applied.
class FrictionBaseCosts {
  static const lights = 25.0;
  static const stops = 12.0;
  static const bumps = 8.0;
  static const turnSimple = 5.0;
  static const turnComplex = 12.0;
  static const turnUnprotectedLeft = 18.0;
  static const turnMerge = 15.0;
  static const traffic = 1.0;
}

const frictionMultiplierMin = 0.4;
const frictionMultiplierMax = 2.5;

/// Random-arrival heuristic for signal delay (half typical cycle).
const signalCycleFactor = 0.5;

class UserPreferenceProfile {
  final int version;
  final Map<FrictionCategory, double> multipliers;
  final DateTime lastUpdated;
  final String source;

  const UserPreferenceProfile({
    this.version = 1,
    required this.multipliers,
    required this.lastUpdated,
    this.source = 'onboarding',
  });

  factory UserPreferenceProfile.defaults({String source = 'default'}) {
    return UserPreferenceProfile(
      multipliers: {
        for (final c in FrictionCategory.values) c: 1.0,
      },
      lastUpdated: DateTime.now(),
      source: source,
    );
  }

  double multiplierFor(FrictionCategory category) =>
      multipliers[category] ?? 1.0;

  UserPreferenceProfile copyWith({
    Map<FrictionCategory, double>? multipliers,
    DateTime? lastUpdated,
    String? source,
  }) {
    return UserPreferenceProfile(
      version: version,
      multipliers: multipliers != null
          ? Map<FrictionCategory, double>.from(multipliers)
          : Map<FrictionCategory, double>.from(this.multipliers),
      lastUpdated: lastUpdated ?? this.lastUpdated,
      source: source ?? this.source,
    );
  }

  UserPreferenceProfile withMultiplier(
    FrictionCategory category,
    double value, {
    String source = 'adjusted',
  }) {
    final next = Map<FrictionCategory, double>.from(multipliers);
    next[category] = clampMultiplier(value);
    return copyWith(
      multipliers: next,
      lastUpdated: DateTime.now(),
      source: source,
    );
  }

  UserPreferenceProfile withStopStartMultipliers(
    double value, {
    String source = 'adjusted',
  }) {
    final clamped = clampMultiplier(value);
    final next = Map<FrictionCategory, double>.from(multipliers);
    for (final category in [
      FrictionCategory.lights,
      FrictionCategory.stops,
      FrictionCategory.bumps,
      FrictionCategory.turns,
    ]) {
      next[category] = clamped;
    }
    return copyWith(
      multipliers: next,
      lastUpdated: DateTime.now(),
      source: source,
    );
  }

  /// Average multiplier across stop/start categories (for smoothness slider).
  double get averageStopStartMultiplier {
    const categories = [
      FrictionCategory.lights,
      FrictionCategory.stops,
      FrictionCategory.bumps,
      FrictionCategory.turns,
    ];
    var sum = 0.0;
    for (final category in categories) {
      sum += multiplierFor(category);
    }
    return sum / categories.length;
  }

  factory UserPreferenceProfile.fromJson(Map<String, dynamic>? json) {
    if (json == null) return UserPreferenceProfile.defaults();
    final raw = json['multipliers'] as Map<String, dynamic>? ?? {};
    final multipliers = <FrictionCategory, double>{};
    for (final category in FrictionCategory.values) {
      final value = raw[category.storageKey];
      multipliers[category] = (value as num?)?.toDouble() ?? 1.0;
    }
    return UserPreferenceProfile(
      version: json['version'] as int? ?? 1,
      multipliers: multipliers,
      lastUpdated: DateTime.tryParse(json['lastUpdated'] as String? ?? '') ??
          DateTime.now(),
      source: json['source'] as String? ?? 'onboarding',
    );
  }

  Map<String, dynamic> toJson() => {
    'version': version,
    'multipliers': {
      for (final entry in multipliers.entries) entry.key.storageKey: entry.value,
    },
    'lastUpdated': lastUpdated.toIso8601String(),
    'source': source,
  };
}

class RouteFrictionFeatures {
  final int lights;
  final int stops;
  final int bumps;
  final int simpleTurns;
  final int complexTurns;
  final double trafficExtraSeconds;
  final double signalBucketMultiplier;
  final double clusterPenaltySeconds;
  final double sequencePenaltySeconds;
  final double roadQualityPenaltySeconds;
  final int unprotectedLeftTurns;
  final int mergeTurns;

  const RouteFrictionFeatures({
    this.lights = 0,
    this.stops = 0,
    this.bumps = 0,
    this.simpleTurns = 0,
    this.complexTurns = 0,
    this.trafficExtraSeconds = 0,
    this.signalBucketMultiplier = 1.0,
    this.clusterPenaltySeconds = 0,
    this.sequencePenaltySeconds = 0,
    this.roadQualityPenaltySeconds = 0,
    this.unprotectedLeftTurns = 0,
    this.mergeTurns = 0,
  });
}

double calculateUserFriction(
  RouteFrictionFeatures features,
  UserPreferenceProfile profile,
) {
  var total = 0.0;
  final bucket = features.signalBucketMultiplier * signalCycleFactor;

  total += features.lights *
      FrictionBaseCosts.lights *
      bucket *
      profile.multiplierFor(FrictionCategory.lights);

  total += features.stops *
      FrictionBaseCosts.stops *
      bucket *
      profile.multiplierFor(FrictionCategory.stops);

  total += features.bumps *
      FrictionBaseCosts.bumps *
      profile.multiplierFor(FrictionCategory.bumps);

  final turnCost = features.simpleTurns * FrictionBaseCosts.turnSimple +
      features.complexTurns * FrictionBaseCosts.turnComplex +
      features.unprotectedLeftTurns * FrictionBaseCosts.turnUnprotectedLeft +
      features.mergeTurns * FrictionBaseCosts.turnMerge;
  total += turnCost * profile.multiplierFor(FrictionCategory.turns);

  total += features.trafficExtraSeconds *
      FrictionBaseCosts.traffic *
      profile.multiplierFor(FrictionCategory.traffic);

  total += features.clusterPenaltySeconds *
      profile.multiplierFor(FrictionCategory.lights);
  total += features.sequencePenaltySeconds *
      profile.multiplierFor(FrictionCategory.stops);
  total += features.roadQualityPenaltySeconds *
      profile.multiplierFor(FrictionCategory.bumps);

  return total;
}

double clampMultiplier(double value) =>
    value.clamp(frictionMultiplierMin, frictionMultiplierMax);

/// Raw answers collected during onboarding (before assembly).
class OnboardingPreferenceAnswers {
  String? baselinePhilosophy;
  String? lightsSensitivity;
  String? tradeoffChoice;
  String? bumpsSensitivity;
  String? turnsPreference;

  bool get isComplete =>
      baselinePhilosophy != null &&
      lightsSensitivity != null &&
      tradeoffChoice != null &&
      bumpsSensitivity != null &&
      turnsPreference != null;
}

/// Maps onboarding answers into a [UserPreferenceProfile] per spec §2.
UserPreferenceProfile assembleOnboardingProfile(OnboardingPreferenceAnswers answers) {
  final baselineBias = switch (answers.baselinePhilosophy) {
    'fastest' => 0.7,
    'smoother' => 1.3,
    _ => 1.0,
  };

  final multipliers = {
    for (final c in FrictionCategory.values) c: 1.0,
  };

  for (final category in [
    FrictionCategory.lights,
    FrictionCategory.stops,
    FrictionCategory.bumps,
    FrictionCategory.turns,
  ]) {
    multipliers[category] = baselineBias;
  }

  multipliers[FrictionCategory.lights] = switch (answers.lightsSensitivity) {
    'none' => 0.60,
    'little' => 0.85,
    'quite' => 1.40,
    'lot' => 2.00,
    _ => baselineBias,
  };

  final tradeoff = switch (answers.tradeoffChoice) {
    'strong_a' => (0.75, -0.15),
    'slight_a' => (0.90, -0.08),
    'slight_b' => (1.15, 0.10),
    'strong_b' => (1.45, 0.25),
    _ => (1.0, 0.0),
  };
  final combinedBias = tradeoff.$1;
  final lightsAdj = tradeoff.$2;

  for (final category in [
    FrictionCategory.lights,
    FrictionCategory.stops,
    FrictionCategory.bumps,
  ]) {
    multipliers[category] = multipliers[category]! * combinedBias;
  }
  multipliers[FrictionCategory.lights] =
      multipliers[FrictionCategory.lights]! * (1 + lightsAdj);

  multipliers[FrictionCategory.bumps] = switch (answers.bumpsSensitivity) {
    'none' => 0.50,
    'little' => 0.85,
    'quite' => 1.50,
    'lot' => 2.10,
    _ => multipliers[FrictionCategory.bumps]!,
  };

  multipliers[FrictionCategory.turns] = switch (answers.turnsPreference) {
    'none' => 0.70,
    'fewer' => 1.15,
    'dislike' => 1.80,
    _ => multipliers[FrictionCategory.turns]!,
  };

  for (final category in FrictionCategory.values) {
    multipliers[category] = clampMultiplier(multipliers[category]!);
  }

  return UserPreferenceProfile(
    multipliers: multipliers,
    lastUpdated: DateTime.now(),
    source: 'onboarding',
  );
}

const frictionPriorityThreshold = 1.08;

/// Categories the user weighted highest during onboarding / settings.
List<FrictionCategory> prioritizedFrictionCategories(
  UserPreferenceProfile profile, {
  int max = 3,
}) {
  final ranked = [
    for (final category in FrictionCategory.values)
      (category, profile.multiplierFor(category)),
  ]..sort((a, b) => b.$2.compareTo(a.$2));

  return [
    for (final entry in ranked)
      if (entry.$2 >= frictionPriorityThreshold) entry.$1,
  ].take(max).toList();
}

FrictionCategory? frictionCategoryForCalmSignal(String signalKind) =>
    switch (signalKind) {
      'light' => FrictionCategory.lights,
      'stop' => FrictionCategory.stops,
      'bump' => FrictionCategory.bumps,
      'turn' => FrictionCategory.turns,
      'traffic' => FrictionCategory.traffic,
      _ => null,
    };

/// User-facing label keys for each friction category (pass through l10n).
String frictionCategoryLabelKey(FrictionCategory category) => switch (category) {
  FrictionCategory.lights => 'Avoid red lights',
  FrictionCategory.stops => 'Avoid stop signs',
  FrictionCategory.bumps => 'Avoid speed bumps',
  FrictionCategory.turns => 'Avoid frequent turns',
  FrictionCategory.traffic => 'Avoid slow traffic',
};

/// Derives legacy route-priority pref from baseline philosophy answer.
String prefFromBaselinePhilosophy(String? baselinePhilosophy) =>
    baselinePhilosophy == 'fastest' ? 'fast' : 'moving';
