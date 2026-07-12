import 'geo.dart';
import 'navigation_engine.dart';
import 'route_scoring.dart';
import 'reroute.dart';

const detourStartMeters = offRouteMeters;
const detourRejoinMeters = 50;
const detourStartMinSec = 15;
const detourRejoinMinSec = 10;
const detourPathSampleSec = 3;
const significantDetourMeters = 150;
const significantDetourSec = 45;

enum DetourEndReason {
  rejoined,
  rerouted,
  tripEnded,
  undo,
}

class DetourSegment {
  final DateTime startedAt;
  final DateTime endedAt;
  final LatLng start;
  final LatLng end;
  final List<LatLng> path;
  final double distanceMeters;
  final double maxDistanceFromRoute;
  final DetourEndReason endReason;
  final bool wasAutomaticRecovery;

  const DetourSegment({
    required this.startedAt,
    required this.endedAt,
    required this.start,
    required this.end,
    required this.path,
    required this.distanceMeters,
    required this.maxDistanceFromRoute,
    required this.endReason,
    this.wasAutomaticRecovery = false,
  });

  int get durationSeconds => endedAt.difference(startedAt).inSeconds;

  bool get isSignificant =>
      distanceMeters >= significantDetourMeters ||
      durationSeconds >= significantDetourSec;
}

class DetourTracker {
  final List<DetourSegment> segments = [];
  final List<LatLng> drivenPath = [];

  DateTime? _offSince;
  DateTime? _rejoinSince;
  DateTime? _activeStart;
  LatLng? _activeStartPoint;
  double _activeMaxDist = 0;
  final List<LatLng> _activePath = [];
  DateTime? _lastPathSample;
  DateTime? _lastDrivenSample;

  void reset() {
    segments.clear();
    drivenPath.clear();
    _offSince = null;
    _rejoinSince = null;
    _activeStart = null;
    _activeStartPoint = null;
    _activeMaxDist = 0;
    _activePath.clear();
    _lastPathSample = null;
    _lastDrivenSample = null;
  }

  bool get isDetouring => _activeStart != null;

  void onFix({
    required NavFix fix,
    required DateTime at,
    required ScoredRoute? route,
    required bool isDriving,
  }) {
    final point = LatLng(lat: fix.lat, lng: fix.lng);
    _appendDriven(point, at);

    if (!isDriving || route == null || route.pts.length < 2) {
      return;
    }

    final snap = snapToRoute(point, route.pts);
    final dist = snap.distanceFromRoute;

    if (_activeStart != null) {
      _activeMaxDist = dist > _activeMaxDist ? dist : _activeMaxDist;
      _appendActive(point, at);
      if (dist <= detourRejoinMeters) {
        _rejoinSince ??= at;
        if (at.difference(_rejoinSince!).inSeconds >= detourRejoinMinSec) {
          _finalizeActive(at, point, reason: DetourEndReason.rejoined);
        }
      } else {
        _rejoinSince = null;
      }
      return;
    }

    if (dist > detourStartMeters) {
      _offSince ??= at;
      if (at.difference(_offSince!).inSeconds >= detourStartMinSec) {
        _beginActive(at, point);
        _activeMaxDist = dist;
      }
    } else {
      _offSince = null;
    }
  }

  void onReroute({required bool automatic, required DateTime at, LatLng? point}) {
    if (_activeStart == null) return;
    _finalizeActive(
      at,
      point ?? (_activePath.isNotEmpty ? _activePath.last : _activeStartPoint!),
      reason: DetourEndReason.rerouted,
      automaticRecovery: automatic,
    );
  }

  void onUndoRecovery(DateTime at, LatLng point) {
    if (_activeStart == null) return;
    _finalizeActive(at, point, reason: DetourEndReason.undo, automaticRecovery: true);
  }

  void finalize({required DateTime at, LatLng? point}) {
    if (_activeStart == null) return;
    _finalizeActive(
      at,
      point ?? (_activePath.isNotEmpty ? _activePath.last : _activeStartPoint!),
      reason: DetourEndReason.tripEnded,
    );
  }

  void _beginActive(DateTime at, LatLng point) {
    _activeStart = at;
    _activeStartPoint = point;
    _activePath
      ..clear()
      ..add(point);
    _lastPathSample = at;
    _offSince = null;
    _rejoinSince = null;
  }

  void _appendActive(LatLng point, DateTime at) {
    if (_lastPathSample == null ||
        at.difference(_lastPathSample!).inSeconds >= detourPathSampleSec) {
      _activePath.add(point);
      _lastPathSample = at;
    }
  }

  void _appendDriven(LatLng point, DateTime at) {
    if (drivenPath.isEmpty) {
      drivenPath.add(point);
      _lastDrivenSample = at;
      return;
    }
    final last = drivenPath.last;
    if (haversine(last, point) < 8) return;
    if (_lastDrivenSample == null ||
        at.difference(_lastDrivenSample!).inSeconds >= detourPathSampleSec) {
      drivenPath.add(point);
      _lastDrivenSample = at;
    }
  }

  void _finalizeActive(
    DateTime at,
    LatLng end, {
    required DetourEndReason reason,
    bool automaticRecovery = false,
  }) {
    final start = _activeStart!;
    final startPoint = _activeStartPoint ?? end;
    final path = List<LatLng>.from(_activePath);
    if (path.isEmpty) path.add(startPoint);
    if (path.last != end) path.add(end);

    var dist = 0.0;
    for (var i = 1; i < path.length; i++) {
      dist += haversine(path[i - 1], path[i]);
    }

    segments.add(
      DetourSegment(
        startedAt: start,
        endedAt: at,
        start: startPoint,
        end: end,
        path: path,
        distanceMeters: dist,
        maxDistanceFromRoute: _activeMaxDist,
        endReason: reason,
        wasAutomaticRecovery: automaticRecovery,
      ),
    );

    _activeStart = null;
    _activeStartPoint = null;
    _activeMaxDist = 0;
    _activePath.clear();
    _offSince = null;
    _rejoinSince = null;
  }
}
