import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/drive_feel_rating.dart';
import '../core/route_scoring.dart';
import '../core/app_localizations.dart';
import '../core/route_memory.dart';
import '../core/user_preference_profile.dart';

typedef Pref = String;
typedef Voice = String;
typedef GlideThemeMode = String;

class CommuteRecord {
  final String date;
  final int score;
  final String day;

  const CommuteRecord({
    required this.date,
    required this.score,
    required this.day,
  });

  factory CommuteRecord.fromJson(Map<String, dynamic> json) => CommuteRecord(
    date: json['date'] as String,
    score: json['score'] as int,
    day: json['day'] as String,
  );

  Map<String, dynamic> toJson() => {'date': date, 'score': score, 'day': day};
}

class SavedPlace {
  final String id;
  final String label;
  final String address;
  final double? lat;
  final double? lng;

  const SavedPlace({
    required this.id,
    required this.label,
    required this.address,
    this.lat,
    this.lng,
  });

  factory SavedPlace.fromJson(Map<String, dynamic> json) => SavedPlace(
    id: json['id'] as String,
    label: json['label'] as String,
    address: json['address'] as String,
    lat: (json['lat'] as num?)?.toDouble(),
    lng: (json['lng'] as num?)?.toDouble(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'address': address,
    if (lat != null) 'lat': lat,
    if (lng != null) 'lng': lng,
  };
}

class StoredSettings {
  final bool hasCompletedOnboarding;
  final String homeAddress;
  final String workAddress;
  final String lastDestination;
  final List<SavedPlace> savedPlaces;
  final Pref pref;
  final Voice voice;
  final GlideThemeMode theme;
  final String languageCode;
  final List<CommuteRecord> commuteHistory;
  final List<CorridorMemory> corridorMemories;
  final UserPreferenceProfile preferenceProfile;
  final UserPreferenceProfile? baselinePreferenceProfile;

  const StoredSettings({
    required this.hasCompletedOnboarding,
    required this.homeAddress,
    required this.workAddress,
    required this.lastDestination,
    required this.savedPlaces,
    required this.pref,
    required this.voice,
    required this.theme,
    required this.languageCode,
    required this.commuteHistory,
    this.corridorMemories = const [],
    required this.preferenceProfile,
    this.baselinePreferenceProfile,
  });

  StoredSettings copyWith({
    bool? hasCompletedOnboarding,
    String? homeAddress,
    String? workAddress,
    String? lastDestination,
    List<SavedPlace>? savedPlaces,
    Pref? pref,
    Voice? voice,
    GlideThemeMode? theme,
    String? languageCode,
    List<CommuteRecord>? commuteHistory,
    List<CorridorMemory>? corridorMemories,
    UserPreferenceProfile? preferenceProfile,
    UserPreferenceProfile? baselinePreferenceProfile,
  }) {
    return StoredSettings(
      hasCompletedOnboarding:
          hasCompletedOnboarding ?? this.hasCompletedOnboarding,
      homeAddress: homeAddress ?? this.homeAddress,
      workAddress: workAddress ?? this.workAddress,
      lastDestination: lastDestination ?? this.lastDestination,
      savedPlaces: savedPlaces ?? this.savedPlaces,
      pref: pref ?? this.pref,
      voice: voice ?? this.voice,
      theme: theme ?? this.theme,
      languageCode: languageCode ?? this.languageCode,
      commuteHistory: commuteHistory ?? this.commuteHistory,
      corridorMemories: corridorMemories ?? this.corridorMemories,
      preferenceProfile: preferenceProfile ?? this.preferenceProfile,
      baselinePreferenceProfile:
          baselinePreferenceProfile ?? this.baselinePreferenceProfile,
    );
  }

  factory StoredSettings.defaults() => StoredSettings(
    hasCompletedOnboarding: false,
    homeAddress: '',
    workAddress: '',
    lastDestination: '',
    savedPlaces: [],
    pref: 'moving',
    voice: 'balanced',
    theme: 'system',
    languageCode: defaultLanguageCode(
      PlatformDispatcher.instance.locale.toLanguageTag(),
    ),
    commuteHistory: [],
    preferenceProfile: UserPreferenceProfile.defaults(),
  );

  factory StoredSettings.fromJson(Map<String, dynamic> json) {
    final defaults = StoredSettings.defaults();
    return StoredSettings(
      hasCompletedOnboarding:
          json['hasCompletedOnboarding'] as bool? ??
          defaults.hasCompletedOnboarding,
      homeAddress: json['homeAddress'] as String? ?? defaults.homeAddress,
      workAddress: json['workAddress'] as String? ?? defaults.workAddress,
      lastDestination:
          json['lastDestination'] as String? ?? defaults.lastDestination,
      savedPlaces: (json['savedPlaces'] as List<dynamic>? ?? [])
          .map((e) => SavedPlace.fromJson(e as Map<String, dynamic>))
          .toList(),
      pref: json['pref'] as String? ?? defaults.pref,
      voice: json['voice'] as String? ?? defaults.voice,
      theme: json['theme'] as String? ?? defaults.theme,
      languageCode: json['languageCode'] as String? ?? defaults.languageCode,
      commuteHistory: (json['commuteHistory'] as List<dynamic>? ?? [])
          .map((e) => CommuteRecord.fromJson(e as Map<String, dynamic>))
          .toList(),
      corridorMemories: (json['corridorMemories'] as List<dynamic>? ?? [])
          .map((e) => CorridorMemory.fromJson(e as Map<String, dynamic>))
          .toList(),
      preferenceProfile: UserPreferenceProfile.fromJson(
        json['preferenceProfile'] as Map<String, dynamic>?,
      ),
      baselinePreferenceProfile: json['baselinePreferenceProfile'] != null
          ? UserPreferenceProfile.fromJson(
              json['baselinePreferenceProfile'] as Map<String, dynamic>,
            )
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'hasCompletedOnboarding': hasCompletedOnboarding,
    'homeAddress': homeAddress,
    'workAddress': workAddress,
    'lastDestination': lastDestination,
    'savedPlaces': savedPlaces.map((p) => p.toJson()).toList(),
    'pref': pref,
    'voice': voice,
    'theme': theme,
    'languageCode': languageCode,
    'commuteHistory': commuteHistory.map((c) => c.toJson()).toList(),
    'corridorMemories': corridorMemories.map((c) => c.toJson()).toList(),
    'preferenceProfile': preferenceProfile.toJson(),
    if (baselinePreferenceProfile != null)
      'baselinePreferenceProfile': baselinePreferenceProfile!.toJson(),
  };
}

const _key = 'glide-settings-v1';

class StorageService {
  SharedPreferences? _prefs;

  Future<SharedPreferences> get prefs async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<StoredSettings> loadSettings() async {
    try {
      final p = await prefs;
      final raw = p.getString(_key);
      if (raw == null) return StoredSettings.defaults();
      return StoredSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return StoredSettings.defaults();
    }
  }

  Future<StoredSettings> updateSettings(
    StoredSettings Function(StoredSettings) updater,
  ) async {
    final current = await loadSettings();
    final next = updater(current);
    final p = await prefs;
    await p.setString(_key, jsonEncode(next.toJson()));
    return next;
  }

  Future<List<CommuteRecord>> recordCommute(
    ScoredRoute route, {
    List<ScoredRoute> pool = const [],
  }) async {
    const days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    final d = DateTime.now();
    final record = CommuteRecord(
      date: d.toIso8601String(),
      score: computeDriveFeelRatingRelative(
        route,
        pool.isNotEmpty ? pool : [route],
      ).level,
      day: days[d.weekday % 7],
    );
    final settings = await loadSettings();
    final history = [...settings.commuteHistory, record];
    final trimmed = history.length > 30
        ? history.sublist(history.length - 30)
        : history;
    await updateSettings((s) => s.copyWith(commuteHistory: trimmed));
    return trimmed;
  }

  Future<CorridorMemory?> loadCorridorMemory(String corridorId) async {
    final settings = await loadSettings();
    for (final m in settings.corridorMemories) {
      if (m.corridorId == corridorId) return m;
    }
    return null;
  }

  Future<CorridorMemory> saveCorridorMemory(CorridorMemory memory) async {
    final settings = await loadSettings();
    final next = [
      memory,
      ...settings.corridorMemories.where((m) => m.corridorId != memory.corridorId),
    ].take(24).toList();
    await updateSettings((s) => s.copyWith(corridorMemories: next));
    return memory;
  }

  String _placeId(String address) => address.trim().toLowerCase();

  Future<List<SavedPlace>> rememberPlace(
    String address, {
    String? label,
    double? lat,
    double? lng,
  }) async {
    final trimmed = address.trim();
    if (trimmed.isEmpty) return (await loadSettings()).savedPlaces;

    final settings = await loadSettings();
    final id = _placeId(trimmed);
    final next = SavedPlace(
      id: id,
      label: label?.trim().isNotEmpty == true ? label!.trim() : trimmed,
      address: trimmed,
      lat: lat,
      lng: lng,
    );
    final savedPlaces = [
      next,
      ...settings.savedPlaces.where((p) => p.id != id),
    ].take(12).toList();
    await updateSettings((s) => s.copyWith(savedPlaces: savedPlaces));
    return savedPlaces;
  }

  /// Drops duplicate ids and partial onboarding leftovers (many "Work" rows).
  static List<SavedPlace> pruneSavedPlaces(
    List<SavedPlace> places, {
    required String homeAddress,
    required String workAddress,
  }) {
    final seen = <String>{};
    final result = <SavedPlace>[];

    void add(SavedPlace place) {
      final trimmed = place.address.trim();
      if (trimmed.isEmpty || seen.contains(place.id)) return;
      seen.add(place.id);
      result.add(place);
    }

    final home = homeAddress.trim();
    final work = workAddress.trim();
    if (home.isNotEmpty) {
      add(SavedPlace(id: _placeIdStatic(home), label: 'Home', address: home));
    }
    if (work.isNotEmpty) {
      add(SavedPlace(id: _placeIdStatic(work), label: 'Work', address: work));
    }

    for (final place in places) {
      final trimmed = place.address.trim();
      if (trimmed.isEmpty || trimmed == home || trimmed == work) continue;
      add(place);
      if (result.length >= 8) break;
    }
    return result;
  }

  static String _placeIdStatic(String address) => address.trim().toLowerCase();

  static List<SavedPlace> uniquePlaces(List<SavedPlace> places) {
    final seen = <String>{};
    return places.where((p) {
      if (p.address.trim().isEmpty || seen.contains(p.id)) return false;
      seen.add(p.id);
      return true;
    }).toList();
  }
}

bool resolveThemeDark(GlideThemeMode mode, Brightness platformBrightness) {
  if (mode == 'light') return false;
  if (mode == 'dark') return true;
  return platformBrightness == Brightness.dark;
}

String appearanceLabel(GlideThemeMode mode) {
  if (mode == 'system') return 'Match system';
  return mode == 'light' ? 'Light' : 'Dark';
}
