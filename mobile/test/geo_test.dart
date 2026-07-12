import 'package:flutter_test/flutter_test.dart';
import 'package:glide_mobile/core/geo.dart';
import 'package:glide_mobile/core/route_scoring.dart';

void main() {
  group('pointAtDistanceAlongRoute', () {
    final pts = [
      const LatLng(lat: 0, lng: 0),
      const LatLng(lat: 0, lng: 0.001),
      const LatLng(lat: 0, lng: 0.002),
    ];

    test('returns start at zero meters', () {
      final p = pointAtDistanceAlongRoute(pts, 0);
      expect(p.point.lat, pts[0].lat);
      expect(p.point.lng, pts[0].lng);
      expect(p.index, 0);
    });

    test('interpolates within first segment', () {
      final segLen = haversine(pts[0], pts[1]);
      final p = pointAtDistanceAlongRoute(pts, segLen / 2);
      expect(p.index, 0);
      expect(p.point.lng, closeTo(0.0005, 0.0001));
    });

    test('reaches destination at total length', () {
      final total = haversine(pts[0], pts[1]) + haversine(pts[1], pts[2]);
      final p = pointAtDistanceAlongRoute(pts, total);
      expect(p.point.lat, pts[2].lat);
      expect(p.point.lng, pts[2].lng);
    });
  });

  group('smoothHeading', () {
    test('wraps across 360 boundary', () {
      expect(smoothHeading(350, 10, 1), closeTo(10, 0.01));
    });
  });
}
