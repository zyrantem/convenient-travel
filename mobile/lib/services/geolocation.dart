import 'dart:io';

import 'package:geolocator/geolocator.dart';

class GeoCoords {
  final double lat;
  final double lng;

  const GeoCoords({required this.lat, required this.lng});
}

enum LocationPermissionResult {
  granted,
  denied,
  deniedForever,
  serviceDisabled,
}

class GeolocationService {
  Future<LocationPermissionResult> requestPermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationPermissionResult.serviceDisabled;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.deniedForever) {
      return LocationPermissionResult.deniedForever;
    }
    if (permission == LocationPermission.denied) {
      return LocationPermissionResult.denied;
    }
    return LocationPermissionResult.granted;
  }

  Future<bool> ensurePermission() async {
    final result = await requestPermission();
    return result == LocationPermissionResult.granted;
  }

  Future<GeoCoords> getCurrentPosition({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final result = await requestPermission();
    if (result == LocationPermissionResult.serviceDisabled) {
      throw Exception('Location services disabled');
    }
    if (result != LocationPermissionResult.granted) {
      throw Exception('Location permission denied');
    }

    final pos = await Geolocator.getCurrentPosition(
      locationSettings: LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        timeLimit: timeout,
      ),
    );

    return GeoCoords(lat: pos.latitude, lng: pos.longitude);
  }

  Future<Stream<Position>> watchPosition() async {
    final result = await requestPermission();
    if (result != LocationPermissionResult.granted) {
      throw Exception('Location permission denied');
    }

    final settings = Platform.isAndroid
        ? AndroidSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            distanceFilter: 0,
            intervalDuration: const Duration(milliseconds: 200),
          )
        : AppleSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            distanceFilter: 0,
            activityType: ActivityType.automotiveNavigation,
            pauseLocationUpdatesAutomatically: false,
            showBackgroundLocationIndicator: true,
          );

    return Geolocator.getPositionStream(locationSettings: settings);
  }
}
