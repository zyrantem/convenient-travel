import 'route_scoring.dart';

enum ProfileSegmentType { smooth, choppy }

class ProfileSegment {
  final ProfileSegmentType type;
  final double weight;

  const ProfileSegment({required this.type, required this.weight});
}

List<ProfileSegment> profileSegmentsFromRoute(ScoredRoute route) {
  if (route.usesDelayProxy) {
    final delayRatio = route.seconds > 0
        ? route.trafficDelay / route.seconds
        : 0.0;
    if (delayRatio < 0.05)
      return [const ProfileSegment(type: ProfileSegmentType.smooth, weight: 1)];
    if (delayRatio > 0.25) {
      return const [
        ProfileSegment(type: ProfileSegmentType.smooth, weight: 3),
        ProfileSegment(type: ProfileSegmentType.choppy, weight: 2),
        ProfileSegment(type: ProfileSegmentType.smooth, weight: 2),
      ];
    }
    return const [
      ProfileSegment(type: ProfileSegmentType.smooth, weight: 5),
      ProfileSegment(type: ProfileSegmentType.choppy, weight: 1.3),
      ProfileSegment(type: ProfileSegmentType.smooth, weight: 2.2),
    ];
  }

  final segs = <ProfileSegment>[];
  for (final iv in route.intervals) {
    final s = iv.startPolylinePointIndex ?? 0;
    final e = iv.endPolylinePointIndex;
    final len = (e - s + 1).clamp(1, 999999).toDouble();
    final t = iv.speed == SpeedBand.normal
        ? ProfileSegmentType.smooth
        : ProfileSegmentType.choppy;
    if (segs.isNotEmpty && segs.last.type == t) {
      final last = segs.removeLast();
      segs.add(ProfileSegment(type: t, weight: last.weight + len));
    } else {
      segs.add(ProfileSegment(type: t, weight: len));
    }
  }
  return segs.isNotEmpty
      ? segs
      : [const ProfileSegment(type: ProfileSegmentType.smooth, weight: 1)];
}

String? choppyLocationHint(ScoredRoute route) {
  if (route.usesDelayProxy) return null;
  SpeedInterval? choppy;
  for (final iv in route.intervals) {
    if (iv.speed != SpeedBand.normal) {
      choppy = iv;
      break;
    }
  }
  if (choppy == null) return null;
  final baseIdx = choppy.startPolylinePointIndex ?? 0;
  final maxStep = route.steps.length - 1;
  if (maxStep < 0) return null;
  final stepIndices = <int>{
    baseIdx.clamp(0, maxStep),
    (baseIdx - 1).clamp(0, maxStep),
    (baseIdx + 1).clamp(0, maxStep),
  };
  for (final stepIdx in stepIndices) {
    final instr = route.steps
        .elementAtOrNull(stepIdx)
        ?.navigationInstruction
        ?.instructions;
    if (instr == null) continue;
    final hint = locationHintFromInstruction(instr);
    if (hint != null) return hint;
  }
  return null;
}

String? locationHintFromInstruction(String instr) {
  final patterns = <RegExp>[
    RegExp(r'ul(?:ica|icy|icę|icą)?\.?\s+([^,\.]+)', caseSensitive: false),
    RegExp(r'(?:na ulicę|ulicą|w ulicę)\s+([^,\.]+)', caseSensitive: false),
    RegExp(r'(?:na alei|aleją|w aleję)\s+([^,\.]+)', caseSensitive: false),
    RegExp(r'(?:w kierunku)\s+([^,\.]+)', caseSensitive: false),
    RegExp(r'\b(?:onto|on|via|at)\s+([^,\.]+)', caseSensitive: false),
    RegExp(r'(?:na|w)\s+([A-ZĄĆĘŁŃÓŚŹŻ][^,\.]{2,})', caseSensitive: false),
  ];
  for (final pattern in patterns) {
    final match = pattern.firstMatch(instr);
    final hint = _cleanLocationHint(match?.group(1)?.trim());
    if (hint != null && !_isMeaninglessLocationHint(hint)) return hint;
  }
  return null;
}

String? _cleanLocationHint(String? hint) {
  if (hint == null || hint.isEmpty) return null;
  var cleaned = hint.replaceFirst(
    RegExp(r'^ul\.?\s*', caseSensitive: false),
    '',
  );
  cleaned = cleaned.trim();
  return cleaned.isEmpty ? null : cleaned;
}

bool _isMeaninglessLocationHint(String hint) {
  final normalized = hint.toLowerCase().trim();
  const blocked = {
    'prawej stronie',
    'lewej stronie',
    'po prawej stronie',
    'po lewej stronie',
    'prawo',
    'lewo',
    'prawej',
    'lewej',
    'stronie',
    'prosto',
    'straight',
    'kierunku',
  };
  if (blocked.contains(normalized)) return true;
  if (RegExp(r'^(po\s+)?(prawej|lewej)(\s+stronie)?$').hasMatch(normalized)) {
    return true;
  }
  return false;
}

extension _ElementAtOrNull<E> on List<E> {
  E? elementAtOrNull(int index) =>
      index >= 0 && index < length ? this[index] : null;
}
