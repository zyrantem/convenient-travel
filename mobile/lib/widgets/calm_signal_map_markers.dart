import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;

import '../core/route_scoring.dart';
import '../theme/glide_theme.dart';
import 'calm_signal_marker_art.dart';

List<Marker> calmSignalMapMarkers(
  List<CalmSignalEvent> events,
  GlideColors colors,
) {
  return [
    for (final event in events)
      Marker(
        point: ll.LatLng(event.lat, event.lng),
        width: 30,
        height: 30,
        alignment: Alignment.bottomCenter,
        child: CalmSignalMarkerWidget(
          kind: event.kind,
          colors: colors,
          size: 28,
        ),
      ),
  ];
}
