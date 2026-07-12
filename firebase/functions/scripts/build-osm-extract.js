#!/usr/bin/env node
/**
 * Build a compact OSM calm-signals extract for Poland (or a bbox).
 * Requires: osmium-tool + overpass or osmium export from Geofabrik PBF.
 *
 * Quick dev path — fetch from Overpass for Wrocław metro bbox:
 *   node scripts/build-osm-extract.js --bbox 51.0,16.8,51.3,17.3 --out osm-pl-signals.json
 *
 * Upload osm-pl-signals.json to Cloud Storage and set OSM_EXTRACT_URL + OSM_MODE=extract.
 */

const fs = require('fs');
const path = require('path');

// Public Overpass endpoints, tried in order. The main instance is busiest and
// most likely to return 429/504; the mirrors act as fallbacks.
const DEFAULT_ENDPOINTS = [
  'https://overpass-api.de/api/interpreter',
  'https://overpass.kumi.systems/api/interpreter',
  'https://maps.mail.ru/osm/tools/overpass/api/interpreter',
];

// Overpass blocks requests without a descriptive User-Agent (returns 406).
const USER_AGENT = 'glide-osm-extract/1.0 (calm-commute; +https://github.com/glide)';

function parseArgs() {
  const args = process.argv.slice(2);
  const out = { bbox: null, out: 'osm-pl-signals.json', overpass: null };
  for (let i = 0; i < args.length; i++) {
    if (args[i] === '--bbox' && args[i + 1]) {
      const [s, w, n, e] = args[++i].split(',').map(Number);
      out.bbox = { south: s, west: w, north: n, east: e };
    } else if (args[i] === '--out' && args[i + 1]) {
      out.out = args[++i];
    } else if (args[i] === '--overpass' && args[i + 1]) {
      out.overpass = args[++i];
    }
  }
  if (!out.bbox) {
    // Default: greater Wrocław area
    out.bbox = { south: 50.95, west: 16.85, north: 51.25, east: 17.25 };
  }
  // A single --overpass override wins; otherwise fall back through the mirrors.
  out.endpoints = out.overpass ? [out.overpass] : DEFAULT_ENDPOINTS;
  return out;
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function fetchOnce(url, query) {
  const r = await fetch(url, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/x-www-form-urlencoded',
      Accept: 'application/json',
      'User-Agent': USER_AGENT,
    },
    body: `data=${encodeURIComponent(query)}`,
  });
  if (!r.ok) {
    const body = await r.text().catch(() => '');
    throw new Error(`Overpass ${r.status} ${r.statusText}${body ? `: ${body.slice(0, 200)}` : ''}`);
  }
  return r.json();
}

async function fetchOverpass(bbox, endpoints) {
  const nodeQuery = `
[out:json][timeout:120];
(
  node["highway"="traffic_signals"](${bbox.south},${bbox.west},${bbox.north},${bbox.east});
  node["highway"="stop"](${bbox.south},${bbox.west},${bbox.north},${bbox.east});
  node["traffic_calming"](${bbox.south},${bbox.west},${bbox.north},${bbox.east});
);
out body;
`;
  const wayQuery = `
[out:json][timeout:120];
way["highway"](${bbox.south},${bbox.west},${bbox.north},${bbox.east});
out body;
>;
out skel qt;
`;
  let lastErr;
  for (const url of endpoints) {
    for (let attempt = 1; attempt <= 3; attempt++) {
      try {
        console.log(`Requesting nodes from ${url} (attempt ${attempt}/3)...`);
        const nodeData = await fetchOnce(url, nodeQuery);
        let wayData = { elements: [] };
        try {
          console.log(`Requesting ways from ${url}...`);
          wayData = await fetchOnce(url, wayQuery);
        } catch (e) {
          console.warn(`  Way query failed: ${e.message}`);
        }
        return { nodeData, wayData };
      } catch (e) {
        lastErr = e;
        console.warn(`  ${e.message}`);
        if (attempt < 3) await sleep(attempt * 3000);
      }
    }
  }
  throw lastErr ?? new Error('Overpass request failed');
}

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

function buildWaySegments(wayData) {
  const nodes = new Map();
  const ways = [];
  for (const el of wayData.elements ?? []) {
    if (el.type === 'node') nodes.set(el.id, { lat: el.lat, lng: el.lon });
    if (el.type === 'way') ways.push(el);
  }
  const segments = [];
  for (const way of ways) {
    const tags = way.tags ?? {};
    const coords = (way.nodes ?? []).map((id) => nodes.get(id)).filter(Boolean);
    if (coords.length < 2) continue;
    segments.push({
      highway: tags.highway,
      surface: tags.surface ?? null,
      smoothness: tags.smoothness ?? null,
      maxspeed: parseMaxspeed(tags),
      lanes: parseLanes(tags),
      coords,
    });
  }
  return segments;
}

async function main() {
  const { bbox, out, endpoints } = parseArgs();
  console.log('Fetching OSM nodes and ways for bbox', bbox);
  const data = await fetchOverpass(bbox, endpoints);

  const extract = {
    version: 2,
    generatedAt: new Date().toISOString(),
    bbox,
    trafficSignals: [],
    stopSigns: [],
    speedBumps: [],
    waySegments: [],
  };

  for (const el of data.nodeData.elements ?? []) {
    if (el.type !== 'node') continue;
    const pt = { lat: el.lat, lng: el.lon };
    const tags = el.tags ?? {};
    if (tags.highway === 'traffic_signals') extract.trafficSignals.push(pt);
    else if (tags.highway === 'stop') extract.stopSigns.push(pt);
    else if (tags.traffic_calming) extract.speedBumps.push(pt);
  }

  extract.waySegments = buildWaySegments(data.wayData);

  const outPath = path.resolve(out);
  fs.writeFileSync(outPath, JSON.stringify(extract));
  console.log(
    `Wrote ${outPath}: ${extract.trafficSignals.length} signals, ${extract.stopSigns.length} stops, ${extract.speedBumps.length} bumps, ${extract.waySegments.length} way segments`,
  );
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
