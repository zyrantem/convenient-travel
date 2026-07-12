import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/env.dart';
import 'api_auth.dart';

class PlaceSuggestion {
  final String placeId;
  final String description;
  final String mainText;
  final String secondaryText;

  const PlaceSuggestion({
    required this.placeId,
    required this.description,
    required this.mainText,
    required this.secondaryText,
  });

  factory PlaceSuggestion.fromJson(Map<String, dynamic> json) =>
      PlaceSuggestion(
        placeId: json['placeId'] as String? ?? '',
        description: json['description'] as String? ?? '',
        mainText: json['mainText'] as String? ?? '',
        secondaryText: json['secondaryText'] as String? ?? '',
      );
}

class ReverseGeocodeResult {
  final String address;
  final String mainText;
  final String secondaryText;
  final double lat;
  final double lng;

  const ReverseGeocodeResult({
    required this.address,
    required this.mainText,
    required this.secondaryText,
    required this.lat,
    required this.lng,
  });

  factory ReverseGeocodeResult.fromJson(Map<String, dynamic> json) =>
      ReverseGeocodeResult(
        address: json['address'] as String? ?? '',
        mainText: json['mainText'] as String? ?? '',
        secondaryText: json['secondaryText'] as String? ?? '',
        lat: (json['lat'] as num?)?.toDouble() ?? 0,
        lng: (json['lng'] as num?)?.toDouble() ?? 0,
      );
}

class PlacesApi {
  String get _base => Env.apiBase.replaceAll(RegExp(r'/$'), '');

  Future<List<PlaceSuggestion>> autocomplete(String input) async {
    final trimmed = input.trim();
    if (trimmed.length < 2) return [];

    try {
      final headers = await ApiAuth.headers();
      final res = await http.post(
        Uri.parse('$_base/api/places/autocomplete'),
        headers: headers,
        body: jsonEncode({'input': trimmed}),
      );

      if (res.statusCode >= 400) return [];

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final raw = data['suggestions'] as List<dynamic>? ?? [];
      return raw
          .map((e) => PlaceSuggestion.fromJson(e as Map<String, dynamic>))
          .where((s) => s.description.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<ReverseGeocodeResult?> reverseGeocode(double lat, double lng) async {
    try {
      final headers = await ApiAuth.headers();
      final res = await http.post(
        Uri.parse('$_base/api/places/reverse'),
        headers: headers,
        body: jsonEncode({'lat': lat, 'lng': lng}),
      );

      if (res.statusCode >= 400) return null;

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final address = data['address'] as String? ?? '';
      if (address.isEmpty) return null;
      return ReverseGeocodeResult.fromJson(data);
    } catch (_) {
      return null;
    }
  }
}
