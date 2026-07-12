class Env {
  static const apiBase = String.fromEnvironment(
    'API_BASE',
    defaultValue: 'https://glide-commute.web.app',
  );

  /// Public Mapbox token (pk.*). Baked in at compile time via:
  /// - `dart_defines.json` + `--dart-define-from-file=dart_defines.json`, or
  /// - `flutter run --dart-define=MAPBOX_ACCESS_TOKEN=pk...`
  static const mapboxAccessToken = String.fromEnvironment(
    'MAPBOX_ACCESS_TOKEN',
  );

  static bool get hasMapboxToken => mapboxAccessToken.isNotEmpty;
}
