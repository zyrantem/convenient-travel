const { encodeGooglePolyline } = require('./polyline');
const { dedupeRoutePool, MAX_POOL_SIZE } = require('./routePool');

const TOMTOM_GEOCODE = 'https://api.tomtom.com/search/2/geocode';
const TOMTOM_ROUTER = 'https://api.tomtom.com/routing/1/calculateRoute';

function hasCoords(w) {
  return (
    w?.lat != null && w?.lng != null && Number.isFinite(+w.lat) && Number.isFinite(+w.lng)
  );
}

/**
 * Resolve a waypoint to a TomTom "lat,lon" string.
 * @returns {Promise<string|null>}
 */
async function resolveWaypoint(apiKey, w) {
  if (hasCoords(w)) return `${+w.lat},${+w.lng}`;

  const address = typeof w?.address === 'string' ? w.address.trim() : '';
  if (!address) return null;

  const params = new URLSearchParams({
    key: apiKey,
    limit: '1',
    countrySet: 'PL',
    language: 'pl-PL',
  });
  const url = `${TOMTOM_GEOCODE}/${encodeURIComponent(address)}.json?${params}`;
  const r = await fetch(url);
  const data = await r.json().catch(() => ({}));
  if (!r.ok) return null;
  const pos = data?.results?.[0]?.position;
  if (!pos || pos.lat == null || pos.lon == null) return null;
  return `${pos.lat},${pos.lon}`;
}

/**
 * Map TomTom guidance instruction to Google-style maneuver string.
 */
function tomtomInstructionToManeuver(instruction) {
  if (!instruction) return 'STRAIGHT';

  const raw = String(instruction.maneuver ?? instruction.maneuverType ?? '').toUpperCase();
  const map = {
    DEPART: 'DEPART',
    ARRIVE: 'ARRIVE',
    ARRIVE_LEFT: 'ARRIVE',
    ARRIVE_RIGHT: 'ARRIVE',
    STRAIGHT: 'STRAIGHT',
    FOLLOW: 'STRAIGHT',
    KEEP_STRAIGHT: 'STRAIGHT',
    TURN_LEFT: 'TURN_LEFT',
    TURN_RIGHT: 'TURN_RIGHT',
    SHARP_LEFT: 'TURN_SHARP_LEFT',
    SHARP_RIGHT: 'TURN_SHARP_RIGHT',
    SLIGHT_LEFT: 'TURN_SLIGHT_LEFT',
    SLIGHT_RIGHT: 'TURN_SLIGHT_RIGHT',
    BEAR_LEFT: 'TURN_SLIGHT_LEFT',
    BEAR_RIGHT: 'TURN_SLIGHT_RIGHT',
    KEEP_LEFT: 'FORK_LEFT',
    KEEP_RIGHT: 'FORK_RIGHT',
    MERGE: 'MERGE',
    MERGE_LEFT: 'MERGE',
    MERGE_RIGHT: 'MERGE',
    ENTER_MOTORWAY: 'RAMP_RIGHT',
    ENTER_FREEWAY: 'RAMP_RIGHT',
    EXIT_MOTORWAY: 'RAMP_RIGHT',
    EXIT_FREEWAY: 'RAMP_RIGHT',
    MOTORWAY_EXIT_LEFT: 'RAMP_LEFT',
    MOTORWAY_EXIT_RIGHT: 'RAMP_RIGHT',
    ROUNDABOUT_CROSS: 'ROUNDABOUT_LEFT',
    ROUNDABOUT_LEFT: 'ROUNDABOUT_LEFT',
    ROUNDABOUT_RIGHT: 'ROUNDABOUT_RIGHT',
    ROUNDABOUT_BACK: 'ROUNDABOUT_LEFT',
    ENTER_ROUNDABOUT: 'ROUNDABOUT_LEFT',
    EXIT_ROUNDABOUT: 'ROUNDABOUT_LEFT',
    U_TURN: 'UTURN_LEFT',
    UTURN: 'UTURN_LEFT',
    SWITCH_PARALLEL_ROAD: 'STRAIGHT',
    TAKE_FERRY: 'FERRY',
    ENTER_FERRY: 'FERRY',
  };

  if (map[raw]) return map[raw];

  if (raw.includes('ROUNDABOUT')) {
    return raw.includes('RIGHT') ? 'ROUNDABOUT_RIGHT' : 'ROUNDABOUT_LEFT';
  }
  if (raw.includes('UTURN') || raw.includes('U_TURN')) return 'UTURN_LEFT';

  return raw.replace(/-/g, '_') || 'STRAIGHT';
}

function trafficSectionToSpeed(section) {
  const category = String(section.simpleCategory ?? '').toUpperCase();
  if (category === 'JAM' || category === 'ROAD_CLOSURE') return 'TRAFFIC_JAM';

  const magnitude = section.magnitudeOfDelay ?? section.magnitudeOfDelayValue;
  if (magnitude != null && !Number.isNaN(+magnitude)) {
    const m = +magnitude;
    if (m >= 3) return 'TRAFFIC_JAM';
    if (m >= 1) return 'SLOW';
  }

  const delay = section.delayInSeconds ?? section.delay ?? 0;
  if (+delay >= 120) return 'TRAFFIC_JAM';
  if (+delay >= 30) return 'SLOW';

  return 'NORMAL';
}

/**
 * Map TomTom TRAFFIC sections to Google-style speedReadingIntervals.
 */
function tomtomTrafficToSpeedIntervals(sections, pointCount) {
  if (pointCount < 1) {
    return [{ startPolylinePointIndex: 0, endPolylinePointIndex: 0, speed: 'NORMAL' }];
  }

  const trafficSections = (sections ?? [])
    .filter((s) => String(s.sectionType ?? '').toUpperCase() === 'TRAFFIC')
    .map((s) => ({
      start: Math.min(s.startPointIndex ?? 0, pointCount - 1),
      end: Math.min(s.endPointIndex ?? s.startPointIndex ?? 0, pointCount - 1),
      speed: trafficSectionToSpeed(s),
    }))
    .filter((s) => s.end >= s.start)
    .sort((a, b) => a.start - b.start);

  if (!trafficSections.length) {
    return [
      {
        startPolylinePointIndex: 0,
        endPolylinePointIndex: pointCount - 1,
        speed: 'NORMAL',
      },
    ];
  }

  const intervals = [];
  let cursor = 0;

  for (const seg of trafficSections) {
    if (seg.start > cursor) {
      intervals.push({
        startPolylinePointIndex: cursor,
        endPolylinePointIndex: seg.start,
        speed: 'NORMAL',
      });
    }
    const last = intervals[intervals.length - 1];
    if (last && last.speed === seg.speed && last.endPolylinePointIndex === seg.start) {
      last.endPolylinePointIndex = seg.end;
    } else {
      intervals.push({
        startPolylinePointIndex: seg.start,
        endPolylinePointIndex: seg.end,
        speed: seg.speed,
      });
    }
    cursor = Math.max(cursor, seg.end + 1);
  }

  if (cursor < pointCount) {
    intervals.push({
      startPolylinePointIndex: cursor,
      endPolylinePointIndex: pointCount - 1,
      speed: 'NORMAL',
    });
  }

  return intervals.length
    ? intervals
    : [
        {
          startPolylinePointIndex: 0,
          endPolylinePointIndex: pointCount - 1,
          speed: 'NORMAL',
        },
      ];
}

function isTurnManeuver(maneuver) {
  const skip = new Set(['DEPART', 'ARRIVE', 'STRAIGHT', 'CONTINUE', 'KEEP', 'FERRY']);
  return !skip.has(maneuver) && !maneuver.includes('ROUNDABOUT');
}

function collectRoutePoints(route) {
  const coords = [];
  for (const leg of route.legs ?? []) {
    for (const pt of leg.points ?? []) {
      if (pt?.latitude != null && pt?.longitude != null) {
        coords.push({ lat: pt.latitude, lng: pt.longitude });
      }
    }
  }
  return coords;
}

function instructionPointIndex(instruction, coordsLength) {
  if (instruction.pointIndex != null) {
    return Math.min(Math.max(0, instruction.pointIndex), Math.max(0, coordsLength - 1));
  }
  return Math.min(Math.max(0, coordsLength - 1), 0);
}

function mapTomTomRoute(route, candidateSource) {
  const coords = collectRoutePoints(route);
  const summary = route.summary ?? {};
  const travelTime = Math.round(summary.travelTimeInSeconds ?? 0);
  const noTraffic = Math.round(
    summary.noTrafficTravelTimeInSeconds ??
      Math.max(0, travelTime - (summary.trafficDelayInSeconds ?? 0)),
  );
  const typical = Math.round(
    summary.historicTrafficTravelTimeInSeconds ?? noTraffic ?? travelTime,
  );
  const distanceMeters = Math.round(summary.lengthInMeters ?? 0);
  const encodedPolyline = encodeGooglePolyline(coords);
  const speedReadingIntervals = tomtomTrafficToSpeedIntervals(route.sections, coords.length);

  const instructions = (route.guidance?.instructions ?? []).filter(
    (ins) => ins.message || ins.maneuver,
  );

  const steps = [];
  const rawActions = [];
  let turns = 0;

  for (let i = 0; i < instructions.length; i++) {
    const ins = instructions[i];
    const next = instructions[i + 1];
    const maneuver = tomtomInstructionToManeuver(ins);
    const offset = instructionPointIndex(ins, coords.length);
    const pt = coords[offset] ?? coords[coords.length - 1] ?? { lat: 0, lng: 0 };

    const distEnd = next?.routeOffsetInMeters ?? distanceMeters;
    const distStart = ins.routeOffsetInMeters ?? 0;
    const distanceStep = Math.max(0, Math.round(distEnd - distStart));

    const timeEnd = next?.travelTimeInSeconds ?? travelTime;
    const timeStart = ins.travelTimeInSeconds ?? 0;
    const durationStep = Math.max(0, Math.round(timeEnd - timeStart));

    if (isTurnManeuver(maneuver)) turns++;

    steps.push({
      distanceMeters: distanceStep,
      staticDuration: `${durationStep}s`,
      endLocation: {
        latLng: { latitude: pt.lat, longitude: pt.lng },
      },
      navigationInstruction: {
        instructions: ins.message ?? '',
        maneuver,
      },
    });

    rawActions.push({
      maneuver,
      offset,
      index: i,
      action: ins,
    });
  }

  const start = coords[0];
  const end = coords[coords.length - 1];

  return {
    googleRoute: {
      duration: `${travelTime}s`,
      staticDuration: `${noTraffic}s`,
      typicalDuration: `${typical}s`,
      distanceMeters,
      polyline: { encodedPolyline },
      travelAdvisory: { speedReadingIntervals },
      legs: [
        {
          startLocation: start
            ? { latLng: { latitude: start.lat, longitude: start.lng } }
            : undefined,
          endLocation: end
            ? { latLng: { latitude: end.lat, longitude: end.lng } }
            : undefined,
          steps,
        },
      ],
      candidateSource,
    },
    coords,
    turnCount: turns,
    rawActions,
  };
}

async function fetchRouteVariant(apiKey, originStr, destStr, opts) {
  const params = new URLSearchParams({
    key: apiKey,
    travelMode: 'car',
    traffic: 'true',
    language: 'pl-PL',
    instructionsType: 'text',
    sectionType: 'traffic',
    avoid: 'unpavedRoads',
    routeType: opts.routeType ?? 'fastest',
    maxAlternatives: String(opts.maxAlternatives ?? 2),
  });

  if (opts.departureTime) {
    params.set('departAt', opts.departureTime);
  }

  const url = `${TOMTOM_ROUTER}/${originStr}:${destStr}/json?${params}`;
  const r = await fetch(url);
  const data = await r.json().catch(() => ({}));

  if (!r.ok) {
    const err =
      data?.detailedError?.message ??
      data?.errorText ??
      data?.formatVersion ??
      'TomTom routing failed';
    return {
      ok: false,
      status: r.status,
      error: err,
      routes: [],
    };
  }

  const routes = (data.routes ?? [])
    .map((route) => mapTomTomRoute(route, opts.candidateSource ?? 'fast'))
    .filter((mapped) => mapped.coords.length >= 2);

  return { ok: true, routes };
}

/**
 * Compute a diverse pool of driving routes via TomTom Routing API v1.
 */
async function computeRoutePool(apiKey, origin, destination, opts = {}) {
  let originStr;
  let destStr;
  try {
    [originStr, destStr] = await Promise.all([
      resolveWaypoint(apiKey, origin),
      resolveWaypoint(apiKey, destination),
    ]);
  } catch (e) {
    return { status: 502, body: { error: { message: `Geocoding failed: ${e.message ?? e}` } } };
  }
  if (!originStr) {
    return { status: 400, body: { error: { message: 'Could not resolve origin address.' } } };
  }
  if (!destStr) {
    return { status: 400, body: { error: { message: 'Could not resolve destination address.' } } };
  }

  const shared = { departureTime: opts.departureTime };
  const [fastResult, shortResult] = await Promise.all([
    fetchRouteVariant(apiKey, originStr, destStr, {
      ...shared,
      routeType: 'fastest',
      maxAlternatives: 3,
      candidateSource: 'fast',
    }),
    fetchRouteVariant(apiKey, originStr, destStr, {
      ...shared,
      routeType: 'shortest',
      maxAlternatives: 1,
      candidateSource: 'short',
    }),
  ]);

  if (!fastResult.ok && !shortResult.ok) {
    return {
      status: fastResult.status ?? 502,
      body: { error: { message: fastResult.error ?? 'TomTom routing failed' } },
    };
  }

  const combined = [...(fastResult.routes ?? []), ...(shortResult.routes ?? [])];
  const deduped = dedupeRoutePool(combined, MAX_POOL_SIZE);

  return {
    status: 200,
    body: { routes: deduped.map((a) => a.googleRoute) },
    meta: deduped,
  };
}

module.exports = {
  computeRoutePool,
  resolveWaypoint,
  tomtomInstructionToManeuver,
  tomtomTrafficToSpeedIntervals,
  trafficSectionToSpeed,
  mapTomTomRoute,
};
