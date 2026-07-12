const { decodeFlexiblePolyline, encodeGooglePolyline } = require('./polyline');

const HERE_ROUTER = 'https://router.hereapi.com/v8/routes';
const HERE_GEOCODE = 'https://geocode.search.hereapi.com/v1/geocode';
const MAX_POOL_SIZE = 6;

function hasCoords(w) {
  return (
    w?.lat != null && w?.lng != null && Number.isFinite(+w.lat) && Number.isFinite(+w.lng)
  );
}

/**
 * Resolve a waypoint to a HERE "lat,lng" string. HERE Routing v8 only accepts
 * coordinates, so free-text addresses are geocoded first via HERE Geocoding.
 * @returns {Promise<string|null>} "lat,lng" or null if it can't be resolved
 */
async function resolveWaypoint(apiKey, w) {
  if (hasCoords(w)) return `${+w.lat},${+w.lng}`;

  const address = typeof w?.address === 'string' ? w.address.trim() : '';
  if (!address) return null;

  const params = new URLSearchParams({ q: address, limit: '1', lang: 'pl-PL', apiKey });
  const r = await fetch(`${HERE_GEOCODE}?${params.toString()}`);
  const data = await r.json().catch(() => ({}));
  if (!r.ok) return null;
  const pos = data?.items?.[0]?.position;
  if (!pos || pos.lat == null || pos.lng == null) return null;
  return `${pos.lat},${pos.lng}`;
}

function jamFactorToSpeed(jamFactor) {
  if (jamFactor == null || Number.isNaN(+jamFactor)) return 'NORMAL';
  const j = +jamFactor;
  if (j > 8) return 'TRAFFIC_JAM';
  if (j >= 4) return 'SLOW';
  return 'NORMAL';
}

function stringActionToManeuver(action) {
  const a = String(action).toLowerCase();
  const map = {
    depart: 'DEPART',
    arrive: 'ARRIVE',
    continue: 'STRAIGHT',
    keep: 'STRAIGHT',
    uturn: 'UTURN_LEFT',
    'uturn-left': 'UTURN_LEFT',
    'uturn-right': 'UTURN_RIGHT',
    'turn-left': 'TURN_LEFT',
    'turn-right': 'TURN_RIGHT',
    'turn-sharp-left': 'TURN_SHARP_LEFT',
    'turn-sharp-right': 'TURN_SHARP_RIGHT',
    'turn-slight-left': 'TURN_SLIGHT_LEFT',
    'turn-slight-right': 'TURN_SLIGHT_RIGHT',
    'ramp-left': 'RAMP_LEFT',
    'ramp-right': 'RAMP_RIGHT',
    merge: 'MERGE',
    'roundabout-left': 'ROUNDABOUT_LEFT',
    'roundabout-right': 'ROUNDABOUT_RIGHT',
    'roundabout-exit': 'ROUNDABOUT_LEFT',
    'enter-highway-left': 'RAMP_LEFT',
    'enter-highway-right': 'RAMP_RIGHT',
    'exit-highway-left': 'RAMP_LEFT',
    'exit-highway-right': 'RAMP_RIGHT',
    ferry: 'FERRY',
  };
  return map[a] ?? a.replace(/-/g, '_').toUpperCase();
}

/**
 * Map a HERE maneuver to a Google-style maneuver string. Accepts either a plain
 * string (legacy/tests) or a HERE v8 action object { action, direction, severity }.
 * HERE v8 encodes turn direction in a separate `direction` field, so the string
 * form alone loses left/right — which the app relies on for icons and turn counts.
 */
function hereActionToManeuver(action) {
  if (!action) return 'STRAIGHT';
  if (typeof action !== 'object') return stringActionToManeuver(action);

  const type = String(action.action ?? '').toLowerCase();
  const side = action.direction === 'right' ? 'RIGHT' : 'LEFT';
  const sev =
    action.severity === 'slight'
      ? 'SLIGHT_'
      : action.severity === 'sharp' || action.severity === 'heavy'
        ? 'SHARP_'
        : '';

  switch (type) {
    case 'depart':
      return 'DEPART';
    case 'arrive':
      return 'ARRIVE';
    case 'continue':
      return 'STRAIGHT';
    case 'turn':
      return `TURN_${sev}${side}`;
    case 'keep':
      return action.direction ? `FORK_${side}` : 'STRAIGHT';
    case 'uturn':
      return `UTURN_${side}`;
    case 'ramp':
    case 'exit':
      return `RAMP_${side}`;
    case 'merge':
      return 'MERGE';
    case 'roundaboutenter':
    case 'roundaboutpass':
    case 'roundaboutexit':
      return `ROUNDABOUT_${side}`;
    case 'ferry':
      return 'FERRY';
    default:
      return stringActionToManeuver(type);
  }
}

function isTurnAction(action) {
  const m = hereActionToManeuver(action);
  const skip = new Set([
    'DEPART',
    'ARRIVE',
    'STRAIGHT',
    'CONTINUE',
    'KEEP',
    'NAME_CHANGE',
    'FERRY',
  ]);
  return !skip.has(m) && !m.includes('ROUNDABOUT');
}

function spansToSpeedIntervals(spans, pointCount) {
  if (!spans?.length || pointCount < 2) {
    return [
      {
        startPolylinePointIndex: 0,
        endPolylinePointIndex: Math.max(0, pointCount - 1),
        speed: 'NORMAL',
      },
    ];
  }

  const sorted = [...spans].sort((a, b) => (a.offset ?? 0) - (b.offset ?? 0));
  const intervals = [];

  for (let i = 0; i < sorted.length; i++) {
    const start = Math.min(sorted[i].offset ?? 0, pointCount - 1);
    const end =
      i + 1 < sorted.length
        ? Math.min(sorted[i + 1].offset ?? start, pointCount - 1)
        : pointCount - 1;
    if (end <= start && i + 1 < sorted.length) continue;
    const speed = jamFactorToSpeed(sorted[i].dynamicSpeedInfo?.jamFactor);

    const last = intervals[intervals.length - 1];
    if (last && last.speed === speed) {
      last.endPolylinePointIndex = end;
    } else {
      intervals.push({
        startPolylinePointIndex: start,
        endPolylinePointIndex: end,
        speed,
      });
    }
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

function mapSectionToGoogleRoute(section) {
  const coords = decodeFlexiblePolyline(section.polyline ?? '');
  const encodedPolyline = encodeGooglePolyline(coords);
  const summary = section.summary ?? {};
  const durationSec = Math.round(summary.duration ?? 0);
  const baseDurationSec = Math.round(summary.baseDuration ?? durationSec);
  const typicalDurationSec = Math.round(
    summary.typicalDuration ?? summary.baseDuration ?? durationSec,
  );
  const distanceMeters = Math.round(summary.length ?? 0);

  const speedReadingIntervals = spansToSpeedIntervals(section.spans, coords.length);

  const steps = (section.actions ?? [])
    .filter((a) => a.instruction)
    .map((a) => {
      const offset = Math.min(a.offset ?? 0, Math.max(0, coords.length - 1));
      const pt = coords[offset] ?? coords[coords.length - 1] ?? { lat: 0, lng: 0 };
      return {
        distanceMeters: Math.round(a.length ?? 0),
        staticDuration: `${Math.round(a.duration ?? 0)}s`,
        endLocation: {
          latLng: { latitude: pt.lat, longitude: pt.lng },
        },
        navigationInstruction: {
          instructions: a.instruction ?? '',
          maneuver: hereActionToManeuver(a),
        },
        _offset: offset,
        _action: a,
      };
    });

  let turns = 0;
  for (const a of section.actions ?? []) {
    if (isTurnAction(a)) turns++;
  }

  const start = coords[0];
  const end = coords[coords.length - 1];

  return {
    duration: `${durationSec}s`,
    staticDuration: `${baseDurationSec}s`,
    typicalDuration: `${typicalDurationSec}s`,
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
        steps: steps.map(({ _offset, _action, ...rest }) => rest),
      },
    ],
    _coords: coords,
    _turnCount: turns,
    _rawActions: (section.actions ?? []).map((a, idx) => ({
      action: a,
      offset: a.offset ?? 0,
      maneuver: hereActionToManeuver(a),
      index: idx,
    })),
  };
}

function mergeSections(sections) {
  if (!sections?.length) return null;
  if (sections.length === 1) return mapSectionToGoogleRoute(sections[0]);

  let allCoords = [];
  let duration = 0;
  let baseDuration = 0;
  let typicalDuration = 0;
  let distanceMeters = 0;
  let allSteps = [];
  let allSpans = [];
  let allRawActions = [];
  let turns = 0;

  for (const section of sections) {
    const mapped = mapSectionToGoogleRoute(section);
    const offset = allCoords.length;
    allCoords = allCoords.concat(mapped._coords ?? []);

    for (const span of section.spans ?? []) {
      allSpans.push({
        ...span,
        offset: (span.offset ?? 0) + offset,
      });
    }

    for (const ra of mapped._rawActions ?? []) {
      allRawActions.push({
        ...ra,
        offset: (ra.offset ?? 0) + offset,
      });
    }

    duration += parseInt(String(mapped.duration).replace(/\D/g, ''), 10) || 0;
    baseDuration += parseInt(String(mapped.staticDuration).replace(/\D/g, ''), 10) || 0;
    typicalDuration += parseInt(String(mapped.typicalDuration).replace(/\D/g, ''), 10) || 0;
    distanceMeters += mapped.distanceMeters ?? 0;
    allSteps = allSteps.concat(mapped.legs[0]?.steps ?? []);
    turns += mapped._turnCount ?? 0;
  }

  const encodedPolyline = encodeGooglePolyline(allCoords);
  const speedReadingIntervals = spansToSpeedIntervals(allSpans, allCoords.length);
  const start = allCoords[0];
  const end = allCoords[allCoords.length - 1];

  return {
    duration: `${duration}s`,
    staticDuration: `${baseDuration}s`,
    typicalDuration: `${typicalDuration}s`,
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
        steps: allSteps,
      },
    ],
    _coords: allCoords,
    _turnCount: turns,
    _rawActions: allRawActions,
  };
}

function stripInternal(route) {
  const { _coords, _turnCount, _rawActions, ...rest } = route;
  return {
    rest,
    coords: _coords,
    turnCount: _turnCount ?? 0,
    rawActions: _rawActions ?? [],
  };
}

function polylineFingerprint(coords) {
  if (!coords?.length) return '';
  const n = coords.length;
  const sample = (i) => {
    const p = coords[Math.min(i, n - 1)];
    return `${p.lat.toFixed(4)},${p.lng.toFixed(4)}`;
  };
  const head = Array.from({ length: Math.min(20, n) }, (_, i) => sample(i)).join('|');
  const tail = Array.from({ length: Math.min(20, n) }, (_, i) => sample(n - 1 - i)).join('|');
  return `${head}::${tail}::${n}`;
}

function haversineM(a, b) {
  const EARTH_R = 6371000;
  const rad = (x) => (x * Math.PI) / 180;
  const dLat = rad(b.lat - a.lat);
  const dLng = rad(b.lng - a.lng);
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * EARTH_R * Math.asin(Math.sqrt(h));
}

function polylineOverlapRatio(a, b) {
  if (!a?.length || !b?.length) return 0;
  const stepA = Math.max(1, Math.floor(a.length / 40));
  const stepB = Math.max(1, Math.floor(b.length / 40));
  const sampledA = a.filter((_, i) => i % stepA === 0 || i === a.length - 1);
  let matched = 0;
  for (const pt of sampledA) {
    let minD = Infinity;
    for (let j = 0; j < b.length; j += stepB) {
      minD = Math.min(minD, haversineM(pt, b[j]));
    }
    if (minD <= 40) matched++;
  }
  return sampledA.length ? matched / sampledA.length : 0;
}

function routesAreSimilar(a, b) {
  if (!a?.coords?.length || !b?.coords?.length) return false;
  const fpA = polylineFingerprint(a.coords);
  const fpB = polylineFingerprint(b.coords);
  if (fpA === fpB) return true;

  const lenA = a.coords.length;
  const lenB = b.coords.length;
  const lenRatio = lenA > lenB ? lenB / lenA : lenA / lenB;
  if (lenRatio >= 0.95 && polylineOverlapRatio(a.coords, b.coords) >= 0.92) return true;

  return polylineOverlapRatio(a.coords, b.coords) >= 0.85;
}

function dedupeRoutePool(candidates, maxSize = MAX_POOL_SIZE) {
  const kept = [];
  for (const c of candidates) {
    if (kept.some((k) => routesAreSimilar(k, c))) continue;
    kept.push(c);
    if (kept.length >= maxSize) break;
  }
  return kept;
}

async function fetchRouteVariant(apiKey, originStr, destStr, opts) {
  const params = new URLSearchParams({
    transportMode: 'car',
    origin: originStr,
    destination: destStr,
    return: 'polyline,summary,actions,instructions',
    spans: 'dynamicSpeedInfo,length,duration',
    routingMode: opts.routingMode ?? 'fast',
    alternatives: String(opts.alternatives ?? 2),
    lang: 'pl-PL',
    apiKey,
  });

  if (opts.departureTime) {
    params.set('departureTime', opts.departureTime);
  }

  const url = `${HERE_ROUTER}?${params.toString()}`;
  const r = await fetch(url);
  const data = await r.json();

  if (!r.ok) {
    const msg =
      data.title ??
      data.cause ??
      data.error_description ??
      data.message ??
      'HERE routing failed';
    return {
      ok: false,
      status: r.status,
      error: msg,
      routes: [],
    };
  }

  const routes = (data.routes ?? [])
    .map((route) => mergeSections(route.sections))
    .filter(Boolean)
    .map((route) => {
      const { rest, coords, turnCount, rawActions } = stripInternal(route);
      return {
        googleRoute: { ...rest, candidateSource: opts.candidateSource ?? 'fast' },
        coords,
        turnCount,
        rawActions,
      };
    });

  return { ok: true, routes };
}

/**
 * Compute a diverse pool of driving routes via HERE Routing v8.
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
      routingMode: 'fast',
      alternatives: 3,
      candidateSource: 'fast',
    }),
    fetchRouteVariant(apiKey, originStr, destStr, {
      ...shared,
      routingMode: 'short',
      alternatives: 1,
      candidateSource: 'short',
    }),
  ]);

  if (!fastResult.ok && !shortResult.ok) {
    return {
      status: fastResult.status ?? 502,
      body: { error: { message: fastResult.error ?? 'HERE routing failed' } },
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

/** @deprecated Use computeRoutePool */
async function computeRoutes(apiKey, origin, destination, opts = {}) {
  return computeRoutePool(apiKey, origin, destination, opts);
}

module.exports = {
  computeRoutes,
  computeRoutePool,
  resolveWaypoint,
  decodeFlexiblePolyline,
  encodeGooglePolyline,
  spansToSpeedIntervals,
  jamFactorToSpeed,
  hereActionToManeuver,
  polylineFingerprint,
  polylineOverlapRatio,
  routesAreSimilar,
  dedupeRoutePool,
};
