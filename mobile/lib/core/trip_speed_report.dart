import 'app_localizations.dart';
import 'format.dart';
import 'route_speed.dart';
import 'speed_tracker.dart';
import 'trip_tracker.dart';

String formatTimeDeviation(
  int drivenSeconds,
  int routeSeconds,
  AppLocalizations l,
) {
  final delta = drivenSeconds - routeSeconds;
  final signed = formatSignedMinutes(delta);
  if (delta == 0) return l.text('Right on the estimated time.');
  if (delta > 0) {
    return l.replace(
      '{delta} longer than the {estimate} min estimate.',
      {
        'delta': signed,
        'estimate': formatMinutes(routeSeconds),
      },
    );
  }
  return l.replace(
    '{delta} faster than the {estimate} min estimate.',
    {
      'delta': signed,
      'estimate': formatMinutes(routeSeconds),
    },
  );
}

String formatSpeedComparison({
  required RouteSpeedEstimate estimate,
  required SpeedSummary actual,
  required bool hasLiveProgress,
  required AppLocalizations l,
}) {
  if (!hasLiveProgress) {
    return l.replace(
      'Estimated {avg} avg · {median} median along this route.',
      {
        'avg': formatSpeedKmh(estimate.averageMps),
        'median': formatSpeedKmh(estimate.medianMps),
      },
    );
  }

  if (!actual.hasSamples && actual.averageMps <= 0) {
    return l.text('Not enough speed samples to compare with the estimate.');
  }

  final avgDelta = actual.averageMps - estimate.averageMps;
  final medianDelta = actual.medianMps - estimate.medianMps;
  final avgSigned = formatSpeedDeltaKmh(avgDelta);
  final medianSigned = formatSpeedDeltaKmh(medianDelta);

  if (avgDelta.abs() < 0.4 && medianDelta.abs() < 0.4) {
    return l.replace(
      'You drove close to the estimate — {avg} avg and {median} median.',
      {
        'avg': formatSpeedKmh(actual.averageMps),
        'median': formatSpeedKmh(actual.medianMps),
      },
    );
  }

  if (avgDelta < -0.4 && medianDelta < -0.4) {
    return l.replace(
      'Slower than expected — {avg} avg ({avgDelta}) and {median} median ({medianDelta}).',
      {
        'avg': formatSpeedKmh(actual.averageMps),
        'avgDelta': avgSigned,
        'median': formatSpeedKmh(actual.medianMps),
        'medianDelta': medianSigned,
      },
    );
  }

  if (avgDelta > 0.4 && medianDelta > 0.4) {
    return l.replace(
      'Faster than expected — {avg} avg ({avgDelta}) and {median} median ({medianDelta}).',
      {
        'avg': formatSpeedKmh(actual.averageMps),
        'avgDelta': avgSigned,
        'median': formatSpeedKmh(actual.medianMps),
        'medianDelta': medianSigned,
      },
    );
  }

  return l.replace(
    'Mixed pace — {avg} avg ({avgDelta}), {median} median ({medianDelta}).',
    {
      'avg': formatSpeedKmh(actual.averageMps),
      'avgDelta': avgSigned,
      'median': formatSpeedKmh(actual.medianMps),
      'medianDelta': medianSigned,
    },
  );
}
