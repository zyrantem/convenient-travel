const { decodeGooglePolyline } = require('./polyline');

const EARTH_R = 6371000;
const PROXIMITY_M = 15;
const WAY_PROXIMITY_M = 25;

let extractCache = null;
let extractLoadedAt = 0;
const EXTRACT_TTL_MS = 24 * 60 * 60 * 1000;

function haversineM(a, b) {
  const rad = (x) => (x * Math.PI) / 180;
  const dLat = rad(b.lat - a.lat);
  const dLng = rad(b.lng - a.lng);
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * EARTH_R * Math.asin(Math.sqrt(h));
}

function bboxFromPoints(points, padDeg = 0.002) {
  let minLat = Infinity;
  let maxLat = -Infinity;
  let minLng = Infinity;
  let maxLng = -Infinity;
  for (const p of points) {
    minLat = Math.min(minLat, p.lat);
    maxLat = Math.max(maxLat, p.lat);
    minLng = Math.min(minLng, p.lng);
    maxLng = Math.max(maxLng, p.lng);
  }
  return {
    south: minLat - padDeg,
    west: minLng - padDeg,
    north: maxLat + padDeg,
    east: maxLng + padDeg,
  };
}

function cumulativeDistances(points) {
  const dist = [0];
  for (let i = 1; i < points.length; i++) {
    dist.push(dist[i - 1] + haversineM(points[i - 1], points[i]));
  }
  return dist;
}

function distanceAlongRoute(points, cumDist, node) {
  let best = Infinity;
  let bestAlong = 0;
  for (let i = 0; i < points.length; i++) {
    const d = haversineM(points[i], node);
    if (d < best) {
      best = d;
      bestAlong = cumDist[i] ?? 0;
    }
  }
  return { distanceM: best, alongRouteM: bestAlong };
}

function countNearRoute(nodes, points) {
  let hits = 0;
  const matched = new Set();
  for (const node of nodes) {
    for (const pt of points) {
      if (haversineM(node, pt) <= PROXIMITY_M) {
        const key = `${node.lat.toFixed(5)},${node.lng.toFixed(5)}`;
        if (!matched.has(key)) {
          matched.add(key);
          hits++;
        }
        break;
      }
    }
  }
  return hits;
}

function positionedNodesNearRoute(nodes, points, cumDist, type) {
  const matched = new Set();
  const out = [];
  for (const node of nodes) {
    const key = `${node.lat.toFixed(5)},${node.lng.toFixed(5)}`;
    if (matched.has(key)) continue;
    const snap = distanceAlongRoute(points, cumDist, node);
    if (snap.distanceM <= PROXIMITY_M) {
      matched.add(key);
      out.push({
        type,
        lat: node.lat,
        lng: node.lng,
        distanceAlongRouteM: Math.round(snap.alongRouteM),
      });
    }
  }
  out.sort((a, b) => a.distanceAlongRouteM - b.distanceAlongRouteM);
  return out;
}

function buildCalmSignals({ trafficSignals, stopSigns, speedBumps, turns, distanceMeters }) {
  const km = distanceMeters > 0 ? distanceMeters / 1000 : 0;
  return {
    trafficSignals,
    stopSigns,
    speedBumps,
    turns,
    signalsPerKm: km > 0 ? Math.round((trafficSignals / km) * 10) / 10 : 0,
  };
}

const POOR_SURFACES = new Set([
  'unpaved',
  'gravel',
  'dirt',
  'ground',
  'sand',
  'mud',
  'grass',
  'compacted',
  'fine_gravel',
  'pebblestone',
]);

const POOR_SMOOTHNESS = new Set(['bad', 'very_bad', 'horrible', 'very_horrible', 'impassable']);

function parseMaxspeed(tags) {
  const raw = tags.maxspeed;
  if (!raw) return null;
  const m = String(raw).match(/(\d+)/);
  return m ? +m[1] : null;
}

function parseLanes(tags) {
  const raw = tags.lanes ?? tags['lanes:forward'];
  if (!raw) return null;
  const m = String(raw).match(/(\d+)/);
  return m ? +m[1] : null;
}

async function queryOverpassNodes(overpassUrl, bbox) {
  const query = `
[out:json][timeout:25];
(
  node["highway"="traffic_signals"](${bbox.south},${bbox.west},${bbox.north},${bbox.east});
  node["highway"="stop"](${bbox.south},${bbox.west},${bbox.north},${bbox.east});
  node["traffic_calming"](${bbox.south},${bbox.west},${bbox.north},${bbox.east});
);
out body;
`;
  const r = await fetch(overpassUrl, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: `data=${encodeURIComponent(query)}`,
  });
  if (!r.ok) throw new Error(`Overpass HTTP ${r.status}`);
  const data = await r.json();
  const signals = [];
  const stops = [];
  const bumps = [];
  for (const el of data.elements ?? []) {
    if (el.type !== 'node') continue;
    const pt = { lat: el.lat, lng: el.lon };
    const tags = el.tags ?? {};
    if (tags.highway === 'traffic_signals') signals.push(pt);
    else if (tags.highway === 'stop') stops.push(pt);
    else if (tags.traffic_calming) bumps.push(pt);
  }
  return { signals, stops, bumps };
}

async function queryOverpassWays(overpassUrl, bbox) {
  const query = `
[out:json][timeout:45];
way["highway"](${bbox.south},${bbox.west},${bbox.north},${bbox.east});
out body;
>;
out skel qt;
`;
  const r = await fetch(overpassUrl, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: `data=${encodeURIComponent(query)}`,
  });
  if (!r.ok) throw new Error(`Overpass ways HTTP ${r.status}`);
  const data = await r.json();
  const nodes = new Map();
  const ways = [];
  for (const el of data.elements ?? []) {
    if (el.type === 'node') nodes.set(el.id, { lat: el.lat, lng: el.lon });
    if (el.type === 'way') ways.push(el);
  }
  const segments = [];
  for (const way of ways) {
    const tags = way.tags ?? {};
    const coords = (way.nodes ?? [])
      .map((id) => nodes.get(id))
      .filter(Boolean);
    if (coords.length < 2) continue;
    segments.push({
      highway: tags.highway,
      surface: tags.surface,
      smoothness: tags.smoothness,
      maxspeed: parseMaxspeed(tags),
      lanes: parseLanes(tags),
      coords,
    });
  }
  return segments;
}

async function queryOverpass(overpassUrl, bbox) {
  const nodes = await queryOverpassNodes(overpassUrl, bbox);
  let waySegments = [];
  try {
    waySegments = await queryOverpassWays(overpassUrl, bbox);
  } catch (e) {
    console.warn('OSM way lookup failed:', e.message);
  }
  return { ...nodes, waySegments };
}

async function loadExtract(extractUrl) {
  const now = Date.now();
  if (extractCache && now - extractLoadedAt < EXTRACT_TTL_MS) return extractCache;
  const r = await fetch(extractUrl);
  if (!r.ok) throw new Error(`OSM extract fetch failed: ${r.status}`);
  extractCache = await r.json();
  extractLoadedAt = now;
  return extractCache;
}

function filterExtractNodes(extract, bbox) {
  const inBox = (p) =>
    p.lat >= bbox.south &&
    p.lat <= bbox.north &&
    p.lng >= bbox.west &&
    p.lng <= bbox.east;
  return {
    signals: (extract.trafficSignals ?? []).filter(inBox),
    stops: (extract.stopSigns ?? []).filter(inBox),
    bumps: (extract.speedBumps ?? []).filter(inBox),
    waySegments: (extract.waySegments ?? []).filter((seg) =>
      seg.coords?.some(inBox),
    ),
  };
}

function pointToSegmentDistanceM(pt, a, b) {
  const dx = b.lng - a.lng;
  const dy = b.lat - a.lat;
  if (dx === 0 && dy === 0) return haversineM(pt, a);
  const t = Math.max(
    0,
    Math.min(
      1,
      ((pt.lng - a.lng) * dx + (pt.lat - a.lat) * dy) / (dx * dx + dy * dy),
    ),
  );
  const proj = { lat: a.lat + t * dy, lng: a.lng + t * dx };
  return haversineM(pt, proj);
}

function matchWaySegmentsToRoute(points, cumDist, waySegments) {
  const matched = [];
  const step = Math.max(1, Math.floor(points.length / 80));
  for (const seg of waySegments ?? []) {
    let nearM = 0;
    let poorSurfaceM = 0;
    let narrowM = 0;
    let lowSpeedM = 0;
    for (let i = 0; i < points.length; i += step) {
      const pt = points[i];
      let minD = Infinity;
      for (let j = 1; j < seg.coords.length; j++) {
        minD = Math.min(minD, pointToSegmentDistanceM(pt, seg.coords[j - 1], seg.coords[j]));
      }
      if (minD > WAY_PROXIMITY_M) continue;
      const segLen = step > 0 ? (cumDist[Math.min(i + step, points.length - 1)] ?? 0) - (cumDist[i] ?? 0) : 0;
      const len = Math.max(segLen, 20);
      nearM += len;
      if (seg.surface && POOR_SURFACES.has(seg.surface)) poorSurfaceM += len;
      if (seg.smoothness && POOR_SMOOTHNESS.has(seg.smoothness)) poorSurfaceM += len;
      if (seg.lanes === 1) narrowM += len;
      const arterial = ['primary', 'secondary', 'tertiary', 'trunk', 'motorway'].includes(seg.highway);
      if (arterial && seg.maxspeed != null && seg.maxspeed < 30) lowSpeedM += len;
    }
    if (nearM > 0) {
      matched.push({ nearM, poorSurfaceM, narrowM, lowSpeedM, highway: seg.highway });
    }
  }
  return matched;
}

function computeRoadQualityPenaltySeconds(matched) {
  let poorM = 0;
  let narrowM = 0;
  let lowSpeedM = 0;
  for (const m of matched) {
    poorM += m.poorSurfaceM;
    narrowM += m.narrowM;
    lowSpeedM += m.lowSpeedM;
  }
  const poorPenalty = (poorM / 100) * 8;
  const narrowPenalty = (narrowM / 100) * 5;
  const lowSpeedPenalty = (lowSpeedM / 100) * 4;
  return Math.round(poorPenalty + narrowPenalty + lowSpeedPenalty);
}

/**
 * Rich feature extraction along a route polyline.
 */
async function featuresAlongRoute(points, turnCount, distanceMeters, opts = {}) {
  const empty = {
    calmSignals: buildCalmSignals({
      trafficSignals: 0,
      stopSigns: 0,
      speedBumps: 0,
      turns: turnCount ?? 0,
      distanceMeters: distanceMeters ?? 0,
    }),
    events: [],
    wayMatches: [],
    roadQualityPenaltySeconds: 0,
  };

  if (!points?.length) return empty;

  const step = Math.max(1, Math.floor(points.length / 200));
  const sampled = points.filter((_, i) => i % step === 0 || i === points.length - 1);
  const cumDist = cumulativeDistances(points);
  const bbox = bboxFromPoints(sampled);

  let nodes;
  try {
    if (opts.mode === 'extract' && opts.extractUrl) {
      const extract = await loadExtract(opts.extractUrl);
      nodes = filterExtractNodes(extract, bbox);
    } else {
      nodes = await queryOverpass(
        opts.overpassUrl ?? 'https://overpass-api.de/api/interpreter',
        bbox,
      );
    }
  } catch (e) {
    console.warn('OSM feature lookup failed:', e.message);
    return {
      ...empty,
      calmSignals: buildCalmSignals({
        trafficSignals: 0,
        stopSigns: 0,
        speedBumps: 0,
        turns: turnCount ?? 0,
        distanceMeters: distanceMeters ?? 0,
      }),
    };
  }

  const lightEvents = positionedNodesNearRoute(nodes.signals, sampled, cumDist, 'light');
  const stopEvents = positionedNodesNearRoute(nodes.stops, sampled, cumDist, 'stop');
  const bumpEvents = positionedNodesNearRoute(nodes.bumps, sampled, cumDist, 'bump');
  const events = [...lightEvents, ...stopEvents, ...bumpEvents].sort(
    (a, b) => a.distanceAlongRouteM - b.distanceAlongRouteM,
  );

  const wayMatches = matchWaySegmentsToRoute(points, cumDist, nodes.waySegments);
  const roadQualitySecs = computeRoadQualityPenaltySeconds(wayMatches);

  return {
    calmSignals: buildCalmSignals({
      trafficSignals: lightEvents.length,
      stopSigns: stopEvents.length,
      speedBumps: bumpEvents.length,
      turns: turnCount ?? 0,
      distanceMeters: distanceMeters ?? 0,
    }),
    events,
    wayMatches,
    roadQualityPenaltySeconds: roadQualitySecs,
  };
}

/**
 * Count OSM calm signals along a route polyline (legacy API).
 */
async function signalsAlongRoute(points, turnCount, distanceMeters, opts = {}) {
  const features = await featuresAlongRoute(points, turnCount, distanceMeters, opts);
  return features.calmSignals;
}

function pointsFromEncodedPolyline(encoded) {
  if (!encoded) return [];
  return decodeGooglePolyline(encoded);
}

module.exports = {
  signalsAlongRoute,
  featuresAlongRoute,
  pointsFromEncodedPolyline,
  buildCalmSignals,
  positionedNodesNearRoute,
  computeRoadQualityPenaltySeconds,
  matchWaySegmentsToRoute,
};
