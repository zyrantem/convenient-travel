import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Attaches Firebase Auth + App Check tokens to Glide API requests.
class ApiAuth {
  static const _setupHelp = '''
══════════════════════════════════════════════════════════════
Firebase App Check setup (read this if you see error 400/403)

STEP 1 — Register the app (fixes "App not registered"):
  Firebase Console → glide-commute → Build → App Check → Apps
  → select iOS app "com.glide.glideMobile"
  → Register → choose "App Attest" → Save

STEP 2 — Create and pin a debug token:
  Firebase Console → App Check → iOS app → Manage debug tokens → Add
  Copy the UUID into mobile/dart_defines.json as APP_CHECK_DEBUG_TOKEN
  Then run: ./scripts/sync_ios_config.sh
  (Xcode scheme env vars are NOT used by `flutter run`.)

STEP 3 — Full restart:
  Delete the app from the device, then rebuild and run.
  Hot restart is not enough.
══════════════════════════════════════════════════════════════
''';

  static Future<void> bootstrap() async {
    // App Check MUST be activated before any other Firebase service (Auth, etc.).
    // Activate the debug provider before enabling auto-refresh; otherwise iOS may
    // initialize DeviceCheck first and cache the wrong attestation path.
    try {
      await FirebaseAppCheck.instance.activate(
        androidProvider: kDebugMode
            ? AndroidProvider.debug
            : AndroidProvider.playIntegrity,
        appleProvider: kDebugMode
            ? AppleProvider.debug
            : AppleProvider.appAttest,
      );
    } catch (e) {
      debugPrint('Firebase App Check activate failed: $e');
      if (kDebugMode) debugPrint(_setupHelp);
      rethrow;
    }

    await FirebaseAppCheck.instance.setTokenAutoRefreshEnabled(true);

    if (kDebugMode) {
      try {
        await FirebaseAppCheck.instance.getToken(true);
        debugPrint('App Check token exchange succeeded.');
      } catch (e) {
        debugPrint('App Check token exchange failed: $e');
        debugPrint(_setupHelp);
      }
    }

    if (FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signInAnonymously();
    }
  }

  static Future<void> ensureSignedIn() async {
    if (FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signInAnonymously();
    }
  }

  static Future<Map<String, String>> headers({bool includeJson = true}) async {
    await ensureSignedIn();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception('API_AUTH_UNAVAILABLE');
    }

    final idToken = await user.getIdToken();
    String? appCheckToken;
    try {
      appCheckToken = await FirebaseAppCheck.instance.getToken();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('App Check getToken failed: $e');
        debugPrint(_setupHelp);
      }
      rethrow;
    }

    final out = <String, String>{
      if (includeJson) 'Content-Type': 'application/json',
      if (idToken != null) 'Authorization': 'Bearer $idToken',
    };
    if (appCheckToken != null) {
      out['X-Firebase-AppCheck'] = appCheckToken;
    }
    return out;
  }
}
