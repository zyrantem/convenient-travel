String formatMinutes(int seconds) => (seconds / 60).round().toString();

String formatDistance(int meters) {
  if (meters >= 1000) return '${(meters / 1000).toStringAsFixed(1)} km';
  return '$meters m';
}

String formatArrivalFromSeconds(int seconds, [DateTime? from]) {
  final base = from ?? DateTime.now();
  final eta = base.add(Duration(seconds: seconds));
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(eta.hour)}:${p(eta.minute)}';
}

String formatClock([DateTime? d]) {
  final now = d ?? DateTime.now();
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(now.hour)}:${p(now.minute)}';
}

String greeting([DateTime? d]) {
  final h = (d ?? DateTime.now()).hour;
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}

String shortAddress(String addr) {
  final trimmed = addr.trim();
  if (trimmed.isEmpty) return '';
  return trimmed.split(',').first.trim();
}

String formatSpeedKmh(double mps) {
  final kmh = (mps * 3.6).round();
  return '$kmh km/h';
}

String formatSpeedDeltaKmh(double deltaMps) {
  final kmh = (deltaMps * 3.6).round();
  if (kmh > 0) return '+$kmh km/h';
  if (kmh < 0) return '$kmh km/h';
  return '±0 km/h';
}

String formatSignedMinutes(int deltaSeconds) {
  final mins = (deltaSeconds / 60).round();
  if (mins > 0) return '+$mins min';
  if (mins < 0) return '$mins min';
  return '±0 min';
}
