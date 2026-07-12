import 'package:flutter/material.dart';

/// Mapbox basemap styles for driving. Standard styles keep the map clean;
/// route guidance is rendered by the app overlay layers.
class GlideMapboxStyles {
  static const navigationDay = 'mapbox://styles/mapbox/light-v11';
  static const navigationNight = 'mapbox://styles/mapbox/dark-v11';

  static String navigationStyle(Brightness brightness) =>
      brightness == Brightness.dark ? navigationNight : navigationDay;
}
