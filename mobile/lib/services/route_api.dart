import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/env.dart';
import '../core/route_scoring.dart';
import 'api_auth.dart';

class Waypoint {
  final String? address;
  final double? lat;
  final double? lng;

  const Waypoint({this.address, this.lat, this.lng});

  Map<String, dynamic> toJson() {
    if (address != null && address!.trim().isNotEmpty) {
      return {'address': address!.trim()};
    }
    return {'lat': lat, 'lng': lng};
  }
}

class RouteApi {
  String get _base => Env.apiBase.replaceAll(RegExp(r'/$'), '');

  Future<bool> checkHealth() async {
    try {
      final r = await http.get(Uri.parse('$_base/api/health'));
      final ct = r.headers['content-type'] ?? '';
      if (!ct.contains('application/json')) return false;
      final d = jsonDecode(r.body) as Map<String, dynamic>;
      return d['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  String formatApiError(dynamic data) {
    if (data == null) return 'unknown error';
    if (data is Map<String, dynamic>) {
      if (data['error'] is String) return data['error'] as String;
      final e = data['error'];
      if (e is Map<String, dynamic>) {
        final details = e['details'] as List<dynamic>?;
        final detail = details?.isNotEmpty == true
            ? (details!.first as Map<String, dynamic>)['message'] ??
                  (details.first as Map<String, dynamic>)['reason']
            : null;
        if (e['message'] != null && detail != null)
          return '${e['message']} ($detail)';
        if (e['message'] is String) return e['message'] as String;
        if (e['status'] is String) return e['status'] as String;
      }
      if (data['message'] is String) return data['message'] as String;
      return jsonEncode(
        data,
      ).substring(0, data.toString().length.clamp(0, 300));
    }
    return data.toString();
  }

  Future<List<GoogleRoute>> _postRoute(Map<String, dynamic> payload) async {
    final headers = await ApiAuth.headers();
    final res = await http.post(
      Uri.parse('$_base/api/route'),
      headers: headers,
      body: jsonEncode(payload),
    );
    final ct = res.headers['content-type'] ?? '';
    final text = res.body;

    if (!ct.contains('application/json') || text.trimLeft().startsWith('<')) {
      throw Exception('ROUTE_BACKEND_UNAVAILABLE');
    }

    final data = jsonDecode(text);
    if (res.statusCode >= 400) {
      throw Exception(formatApiError(data));
    }

    final routes = (data as Map<String, dynamic>)['routes'] as List<dynamic>?;
    return parseGoogleRoutes(routes);
  }

  Future<List<GoogleRoute>> fetchCommuteRoutes(
    Waypoint origin,
    Waypoint destination, {
    String? departureTime,
  }) async {
    final healthy = await checkHealth();
    if (!healthy) throw Exception('ROUTE_BACKEND_UNAVAILABLE');

    if (departureTime != null) {
      try {
        return await _postRoute({
          'origin': origin.toJson(),
          'destination': destination.toJson(),
          'departureTime': departureTime,
          'trafficModel': 'BEST_GUESS',
        });
      } catch (e) {
        if (e.toString().contains('ROUTE_BACKEND_UNAVAILABLE')) rethrow;
      }
    }

    return _postRoute({
      'origin': origin.toJson(),
      'destination': destination.toJson(),
    });
  }

  Future<List<GoogleRoute>> fetchLiveRoutes(
    Waypoint origin,
    Waypoint destination,
  ) async {
    final healthy = await checkHealth();
    if (!healthy) throw Exception('ROUTE_BACKEND_UNAVAILABLE');

    return _postRoute({
      'origin': origin.toJson(),
      'destination': destination.toJson(),
    });
  }
}
