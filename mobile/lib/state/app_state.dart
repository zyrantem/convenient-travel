import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/drive_feel_rating.dart';
import '../core/format.dart';
import '../core/app_localizations.dart';
import '../core/profile_from_route.dart';
import '../core/route_memory.dart' as route_memory;
import '../core/route_scoring.dart';
import '../core/stop_tracker.dart';
import '../core/user_preference_profile.dart';
import '../services/geolocation.dart';
import '../services/route_api.dart';
import '../services/storage.dart';

typedef ScreenId = String;
typedef OriginMode = String;
typedef LocationStatus = String;
typedef PreviewPick = String;

class AppState extends ChangeNotifier {
  AppState({
    required StorageService storage,
    required RouteApi routeApi,
    required GeolocationService geolocation,
  }) : _storage = storage,
       _routeApi = routeApi,
       _geolocation = geolocation;

  final StorageService _storage;
  final RouteApi _routeApi;
  final GeolocationService _geolocation;

  static const brand = 'Glide';

  static const onbTotalSteps = 7;

  bool _initialized = false;
  ScreenId screen = 'onb';
  int onbStep = 1;
  final OnboardingPreferenceAnswers onbAnswers = OnboardingPreferenceAnswers();
  String previewState = 'tradeoff';
  PreviewPick previewPick = 'smooth';
  Pref pref = 'moving';
  UserPreferenceProfile preferenceProfile = UserPreferenceProfile.defaults();
  UserPreferenceProfile? baselinePreferenceProfile;
  Voice voice = 'balanced';
  GlideThemeMode themeMode = 'system';
  String languageCode = 'en';
  String homeAddress = '';
  String workAddress = '';
  String destinationAddress = '';
  OriginMode originMode = 'current';
  SavedPlace? originPlace;
  GeoCoords? currentLocation;
  LocationStatus locationStatus = 'idle';
  List<SavedPlace> savedPlaces = [];
  List<ScoredRoute> routes = [];
  ScoredRoute? selectedRoute;
  bool loading = false;
  bool routesAvailable = false;
  String? routeError;
  int animScore = 0;
  String? thumb;
  List<CommuteRecord> commuteHistory = [];
  List<route_memory.CorridorMemory> corridorMemories = [];
  TripResult? lastTripResult;
  String? choppyHint;
  String clock = formatClock();

  AppLocalizations get l10n => AppLocalizations(languageCode);

  Ticker? _clockTicker;
  Ticker? _scoreTicker;

  ScoredRoute? get fastestRoute => routes.isNotEmpty ? routes.first : null;
  ScoredRoute? get calmRoute => routes.isNotEmpty
      ? route_memory.pickGlideRoute(
          routes,
          pref,
          memory: activeCorridorMemory,
        )
      : null;
  List<ScoredRoute> get rankedRoutes => topRankedRoutes(routes, count: 3);
  ScoredRoute? get thirdRouteOption {
    final ranked = rankedRoutes;
    if (ranked.length < 3) return null;
    final calm = calmRoute;
    final fastest = fastestRoute;
    for (final r in ranked) {
      if (r != calm && r != fastest) return r;
    }
    return ranked.length > 2 ? ranked[2] : null;
  }
  int get homeScore => calmRoute == null
      ? 0
      : computeDriveFeelRatingRelative(calmRoute!, routes).gaugeValue;

  bool get hasCommuteForecast =>
      destinationAddress.trim().isNotEmpty &&
      routesAvailable &&
      calmRoute != null;

  bool get hasValidRoute {
    final r = selectedRoute ?? calmRoute ?? fastestRoute;
    return r != null && r.pts.length >= 2 && r.seconds > 0;
  }

  int get minutesSaved {
    final fastest = fastestRoute;
    final active = selectedRoute ?? calmRoute;
    if (fastest != null && active != null) {
      return ((fastest.trafficDelay - active.trafficDelay) / 60).round().clamp(
        0,
        999,
      );
    }
    return 0;
  }

  String get arrivalTime {
    final active = selectedRoute ?? calmRoute;
    if (active == null) return '--:--';
    return formatArrivalFromSeconds(active.seconds);
  }

  int get smoothCommuteStreak {
    var streak = 0;
    for (var i = commuteHistory.length - 1; i >= 0; i--) {
      if (normalizeCommuteFeelLevel(commuteHistory[i].score) >= 4) {
        streak++;
      } else {
        break;
      }
    }
    return streak;
  }

  String get currentCorridorId => route_memory.buildCorridorId(
    originPlaceId: _originPlaceId(),
    destPlaceId: _destPlaceId(),
    origin: currentLocation == null
        ? null
        : LatLng(lat: currentLocation!.lat, lng: currentLocation!.lng),
    when: DateTime.now(),
  );

  route_memory.CorridorMemory? get activeCorridorMemory {
    for (final m in corridorMemories) {
      if (m.corridorId == currentCorridorId) return m;
    }
    return null;
  }

  String? _originPlaceId() {
    if (originMode == 'current') return 'current';
    if (originPlace != null) return originPlace!.id;
    if (homeAddress.trim().isNotEmpty) {
      return homeAddress.trim().toLowerCase();
    }
    return null;
  }

  String? _destPlaceId() {
    if (destinationAddress.trim().isNotEmpty) {
      return destinationAddress.trim().toLowerCase();
    }
    if (workAddress.trim().isNotEmpty) return workAddress.trim().toLowerCase();
    return null;
  }

  Future<void> recordDetourFeedback({
    required List<LatLng> path,
    route_memory.DetourReason? reason,
    route_memory.AgainPreference? again,
  }) async {
    final id = currentCorridorId;
    final existing = activeCorridorMemory ??
        route_memory.CorridorMemory(corridorId: id, updatedAt: DateTime.now());
    final updated = route_memory.recordDetourFeedback(
      current: existing,
      path: path,
      reason: reason,
      again: again,
    );
    final saved = await _storage.saveCorridorMemory(updated);
    corridorMemories = [
      saved,
      ...corridorMemories.where((m) => m.corridorId != saved.corridorId),
    ];
    notifyListeners();
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    final settings = await _storage.loadSettings();
    screen = settings.hasCompletedOnboarding ? 'home' : 'onb';
    pref = settings.pref;
    preferenceProfile = settings.preferenceProfile;
    baselinePreferenceProfile = settings.baselinePreferenceProfile;
    voice = settings.voice;
    themeMode = settings.theme;
    languageCode = settings.languageCode;
    homeAddress = settings.homeAddress;
    workAddress = settings.workAddress;
    destinationAddress = settings.lastDestination.isNotEmpty
        ? settings.lastDestination
        : settings.workAddress;
    savedPlaces = StorageService.pruneSavedPlaces(
      settings.savedPlaces,
      homeAddress: settings.homeAddress,
      workAddress: settings.workAddress,
    );
    commuteHistory = settings.commuteHistory;
    corridorMemories = settings.corridorMemories;

    if (savedPlaces != settings.savedPlaces) {
      await _storage.updateSettings(
        (s) => s.copyWith(savedPlaces: savedPlaces),
      );
    } else if (savedPlaces.isEmpty) {
      if (homeAddress.trim().isNotEmpty) {
        await _storage.rememberPlace(homeAddress, label: 'Home');
      }
      if (workAddress.trim().isNotEmpty) {
        await _storage.rememberPlace(workAddress, label: 'Work');
      }
      savedPlaces = (await _storage.loadSettings()).savedPlaces;
    }

    _clockTicker = Ticker((_) {
      clock = formatClock();
      notifyListeners();
    })..start();

    // Defer GPS + route fetch until after the first frame so startup never blocks
    // on iOS permission UI.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (originMode == 'current') {
        await refreshLocation();
      }
      if ((screen == 'home' || screen == 'preview') &&
          destinationAddress.trim().isNotEmpty) {
        await refreshCommute();
      }
    });

    notifyListeners();
  }

  @override
  void dispose() {
    _clockTicker?.dispose();
    _scoreTicker?.dispose();
    super.dispose();
  }

  bool resolveDark(Brightness platform) =>
      resolveThemeDark(themeMode, platform);

  void go(ScreenId next) {
    _scoreTicker?.stop();
    screen = next;
    if (next != 'report') animScore = 0;
    if (next == 'report' && selectedRoute != null && routes.isNotEmpty) {
      _countUp(
        computeDriveFeelRatingRelative(selectedRoute!, routes).gaugeValue,
      );
    }
    notifyListeners();
    if (next == 'home' || next == 'preview') {
      refreshCommute();
    }
  }

  void _countUp(int target) {
    _scoreTicker?.dispose();
    final safeTarget = target.clamp(0, 100);
    _scoreTicker = Ticker((elapsed) {
      final t = (elapsed.inMilliseconds / 1700).clamp(0.0, 1.0);
      final e = 1 - (1 - t) * (1 - t) * (1 - t);
      animScore = (safeTarget * e).round().clamp(0, 100);
      notifyListeners();
      if (t >= 1) _scoreTicker?.stop();
    })..start();
  }

  Future<void> refreshLocation() async {
    locationStatus = 'searching';
    notifyListeners();
    try {
      currentLocation = await _geolocation.getCurrentPosition();
      locationStatus = 'ready';
    } on Exception catch (e) {
      locationStatus = e.toString().contains('denied')
          ? 'denied'
          : 'unavailable';
    } catch (_) {
      locationStatus = 'unavailable';
    }
    notifyListeners();
  }

  Future<void> refreshCommute() async {
    final dest = destinationAddress.trim();
    if (dest.isEmpty) {
      routes = [];
      routesAvailable = false;
      routeError = null;
      notifyListeners();
      return;
    }

    final useCurrent = originMode == 'current';
    final originAddress = originPlace?.address.trim() ?? '';

    if (!useCurrent && originAddress.isEmpty) {
      routes = [];
      routesAvailable = false;
      routeError = 'Choose an origin or enable current location.';
      notifyListeners();
      return;
    }

    if (useCurrent &&
        currentLocation == null &&
        (locationStatus == 'searching' || locationStatus == 'idle')) {
      await refreshLocation();
    }

    loading = true;
    routeError = null;
    notifyListeners();

    try {
      List<GoogleRoute> raw;
      if (useCurrent && currentLocation != null) {
        raw = await _routeApi.fetchLiveRoutes(
          Waypoint(lat: currentLocation!.lat, lng: currentLocation!.lng),
          Waypoint(address: dest),
        );
      } else if (useCurrent && locationStatus != 'ready') {
        final fallbackOrigin = homeAddress.trim();
        if (fallbackOrigin.isEmpty) {
          routeError = locationStatus == 'denied'
              ? 'Location denied. Allow access in Settings, or pick a saved place as origin.'
              : 'Waiting for GPS. Try again or pick a saved place as origin.';
          routes = [];
          routesAvailable = false;
          return;
        }
        raw = await _routeApi.fetchCommuteRoutes(
          Waypoint(address: fallbackOrigin),
          Waypoint(address: dest),
        );
      } else {
        raw = await _routeApi.fetchCommuteRoutes(
          Waypoint(address: originAddress),
          Waypoint(address: dest),
        );
      }

      final scored = scoreRoutes(raw, profile: preferenceProfile);
      if (scored.isEmpty) {
        routes = [];
        routesAvailable = false;
        routeError = 'No routes found for this trip.';
        selectedRoute = null;
      } else {
        routes = scored;
        routesAvailable = true;
        routeError = null;
        final calm = route_memory.pickGlideRoute(
          scored,
          pref,
          memory: activeCorridorMemory,
        );
        final fastest = scored.first;
        previewState = previewStateFromRoutes(fastest, calm, scored);
        previewPick = 'smooth';
        selectedRoute = calm;
        choppyHint = choppyLocationHint(calm);
      }
    } catch (e) {
      routes = [];
      routesAvailable = false;
      selectedRoute = null;
      final msg = e.toString();
      routeError = msg.contains('ROUTE_BACKEND_UNAVAILABLE')
          ? 'Cannot reach route server. Check your connection.'
          : msg.contains('API_AUTH_UNAVAILABLE') ||
                msg.contains('App Check') ||
                msg.contains('Authorization') ||
                msg.contains('Unauthorized') ||
                msg.contains('Invalid App Check') ||
                msg.contains('401')
          ? 'App security check failed. Reinstall with a debug build, or enable App Attest in Firebase.'
          : 'Could not load routes. Try again.';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> setPreferenceProfile(UserPreferenceProfile profile) async {
    preferenceProfile = profile;
    await _storage.updateSettings(
      (s) => s.copyWith(preferenceProfile: profile),
    );
    notifyListeners();
    if (screen == 'home' || screen == 'preview') refreshCommute();
  }

  Future<void> setFrictionMultiplier(
    FrictionCategory category,
    double value,
  ) async {
    await setPreferenceProfile(
      preferenceProfile.withMultiplier(category, value),
    );
  }

  Future<void> setStopStartSmoothness(double value) async {
    await setPreferenceProfile(
      preferenceProfile.withStopStartMultipliers(value),
    );
  }

  Future<void> resetPreferenceProfile() async {
    final restored =
        baselinePreferenceProfile ?? UserPreferenceProfile.defaults();
    preferenceProfile = restored;
    await _storage.updateSettings(
      (s) => s.copyWith(preferenceProfile: restored),
    );
    notifyListeners();
    if (screen == 'home' || screen == 'preview') refreshCommute();
  }

  Future<void> setPref(Pref p) async {
    pref = p;
    await _storage.updateSettings((s) => s.copyWith(pref: p));
    notifyListeners();
    if (screen == 'home' || screen == 'preview') refreshCommute();
  }

  Future<void> setVoice(Voice v) async {
    voice = v;
    await _storage.updateSettings((s) => s.copyWith(voice: v));
    notifyListeners();
  }

  Future<void> setThemeMode(GlideThemeMode mode) async {
    themeMode = mode;
    await _storage.updateSettings((s) => s.copyWith(theme: mode));
    notifyListeners();
  }

  Future<void> setLanguage(String code) async {
    languageCode = code == 'pl' ? 'pl' : 'en';
    await _storage.updateSettings(
      (s) => s.copyWith(languageCode: languageCode),
    );
    notifyListeners();
  }

  Future<void> setHomeAddress(String v) async {
    homeAddress = v;
    await _storage.updateSettings((s) => s.copyWith(homeAddress: v));
    notifyListeners();
  }

  Future<void> setWorkAddress(String v) async {
    workAddress = v;
    await _storage.updateSettings((s) => s.copyWith(workAddress: v));
    notifyListeners();
  }

  Future<void> setDestinationAddress(String v) async {
    destinationAddress = v;
    await _storage.updateSettings((s) => s.copyWith(lastDestination: v));
    notifyListeners();
    if (screen == 'home' || screen == 'preview') refreshCommute();
  }

  Future<void> commitHomeAddress() async {
    final v = homeAddress.trim();
    if (v.isEmpty) return;
    savedPlaces = await _storage.rememberPlace(v, label: 'Home');
    notifyListeners();
  }

  Future<void> commitWorkAddress() async {
    final v = workAddress.trim();
    if (v.isEmpty) return;
    savedPlaces = await _storage.rememberPlace(v, label: 'Work');
    notifyListeners();
  }

  Future<void> commitDestination(
    String address, {
    String? label,
    double? lat,
    double? lng,
  }) async {
    final v = address.trim();
    if (v.isEmpty) return;
    savedPlaces = await _storage.rememberPlace(
      v,
      label: label,
      lat: lat,
      lng: lng,
    );
    notifyListeners();
  }

  Future<void> setDestinationFromMap(
    double lat,
    double lng,
    String address,
  ) async {
    final v = address.trim();
    if (v.isEmpty) return;
    destinationAddress = v;
    await _storage.updateSettings((s) => s.copyWith(lastDestination: v));
    savedPlaces = await _storage.rememberPlace(
      v,
      lat: lat,
      lng: lng,
    );
    notifyListeners();
    if (screen == 'home' || screen == 'preview') refreshCommute();
  }

  Future<void> setOriginFromMap(
    double lat,
    double lng,
    String address,
  ) async {
    final v = address.trim();
    if (v.isEmpty) return;
    originMode = 'saved';
    originPlace = SavedPlace(
      id: v.toLowerCase(),
      label: v,
      address: v,
      lat: lat,
      lng: lng,
    );
    savedPlaces = await _storage.rememberPlace(v, lat: lat, lng: lng);
    notifyListeners();
    if (screen == 'home' || screen == 'preview') refreshCommute();
  }

  Future<void> setOriginCurrent() async {
    originMode = 'current';
    originPlace = null;
    notifyListeners();
    await refreshLocation();
    if (screen == 'home' || screen == 'preview') refreshCommute();
  }

  void setOriginPlace(SavedPlace place) {
    originMode = 'saved';
    originPlace = place;
    notifyListeners();
    if (screen == 'home' || screen == 'preview') refreshCommute();
  }

  bool get canAdvanceOnboarding {
    return switch (onbStep) {
      1 || 2 => true,
      3 => onbAnswers.baselinePhilosophy != null,
      4 => onbAnswers.lightsSensitivity != null,
      5 => onbAnswers.tradeoffChoice != null,
      6 => onbAnswers.bumpsSensitivity != null,
      7 => onbAnswers.turnsPreference != null,
      _ => false,
    };
  }

  void setOnboardingAnswer(String question, String value) {
    switch (question) {
      case 'baseline':
        onbAnswers.baselinePhilosophy = value;
        pref = prefFromBaselinePhilosophy(value);
      case 'lights':
        onbAnswers.lightsSensitivity = value;
      case 'tradeoff':
        onbAnswers.tradeoffChoice = value;
      case 'bumps':
        onbAnswers.bumpsSensitivity = value;
      case 'turns':
        onbAnswers.turnsPreference = value;
    }
    notifyListeners();
  }

  Future<void> onbNext() async {
    if (onbStep < onbTotalSteps) {
      onbStep++;
      notifyListeners();
      return;
    }

    final profile = onbAnswers.isComplete
        ? assembleOnboardingProfile(onbAnswers)
        : UserPreferenceProfile.defaults(source: 'default');
    preferenceProfile = profile;
    baselinePreferenceProfile = profile;

    await _storage.updateSettings(
      (s) => s.copyWith(
        hasCompletedOnboarding: true,
        pref: pref,
        homeAddress: homeAddress,
        workAddress: workAddress,
        preferenceProfile: profile,
        baselinePreferenceProfile: profile,
      ),
    );
    if (workAddress.trim().isNotEmpty) await setDestinationAddress(workAddress);
    if (homeAddress.trim().isNotEmpty) {
      savedPlaces = await _storage.rememberPlace(homeAddress, label: 'Home');
    }
    if (workAddress.trim().isNotEmpty) {
      savedPlaces = await _storage.rememberPlace(workAddress, label: 'Work');
    }
    go('home');
  }

  Future<void> onbSkip() async {
    await _storage.updateSettings(
      (s) => s.copyWith(hasCompletedOnboarding: true),
    );
    go('home');
  }

  void startDrive() {
    if (!hasValidRoute) return;
    selectedRoute = calmRoute ?? fastestRoute;
    go('preview');
  }

  void selectSmoothRoute() {
    previewPick = 'smooth';
    if (calmRoute != null) selectedRoute = calmRoute;
    notifyListeners();
  }

  void selectFastRoute() {
    previewPick = 'fast';
    if (fastestRoute != null) selectedRoute = fastestRoute;
    notifyListeners();
  }

  void selectAlternateRoute(ScoredRoute route) {
    previewPick = 'alternate';
    selectedRoute = route;
    notifyListeners();
  }

  void startDriving() {
    if (!hasValidRoute) return;
    lastTripResult = null;
    if (previewPick == 'fast' && fastestRoute != null) {
      selectedRoute = fastestRoute;
    } else if (previewPick == 'alternate' && selectedRoute != null) {
      // keep user-selected alternate
    } else if (calmRoute != null) {
      selectedRoute = calmRoute;
    }
    go('nav');
  }

  void switchNavRoute(ScoredRoute route) {
    selectedRoute = route;
    notifyListeners();
  }

  Future<void> endDrive({TripResult? tripResult}) async {
    lastTripResult = tripResult;
    final progress = tripResult?.progress;
    final shouldRecord =
        progress != null &&
        progress.hasStartedDriving &&
        (progress.completed || progress.completionFraction >= 0.4);
    if (shouldRecord && selectedRoute != null && routes.isNotEmpty) {
      commuteHistory = await _storage.recordCommute(
        selectedRoute!,
        pool: routes,
      );
    }
    go('report');
  }

  void thumbUp() {
    thumb = thumb == 'up' ? null : 'up';
    notifyListeners();
  }

  void thumbDown() {
    thumb = thumb == 'down' ? null : 'down';
    notifyListeners();
  }
}
