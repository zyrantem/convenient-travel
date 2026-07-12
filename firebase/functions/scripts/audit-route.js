#!/usr/bin/env node
/**
 * Audit route candidates for confusing metrics / copy.
 * Usage: node scripts/audit-route.js
 */
const { execSync } = require('child_process');
const router = require('../providers/router');

function getKeys() {
  const keys = {};
  if (process.env.HERE_API_KEY) keys.here = process.env.HERE_API_KEY;
  if (process.env.TOMTOM_API_KEY) keys.tomtom = process.env.TOMTOM_API_KEY;
  try {
    if (!keys.here) {
      keys.here = execSync('firebase functions:secrets:access HERE_API_KEY', {
        cwd: `${__dirname}/../..`,
        encoding: 'utf8',
      }).trim();
    }
    if (!keys.tomtom) {
      keys.tomtom = execSync('firebase functions:secrets:access TOMTOM_API_KEY', {
        cwd: `${__dirname}/../..`,
        encoding: 'utf8',
      }).trim();
    }
  } catch {
    throw new Error('Set HERE_API_KEY / TOMTOM_API_KEY or run firebase functions:secrets:access');
  }
  return keys;
}

function parseSec(v) {
  if (!v) return 0;
  const m = String(v).match(/^(\d+)/);
  return m ? +m[1] : 0;
}

function jamToBand(jf) {
  if (jf == null || Number.isNaN(+jf)) return 'NORMAL';
  const j = +jf;
  if (j > 8) return 'TRAFFIC_JAM';
  if (j >= 4) return 'SLOW';
  return 'NORMAL';
}

function congestedPct(route) {
  const seconds = parseSec(route.duration);
  const staticSeconds = parseSec(route.staticDuration);
  const trafficDelay = Math.max(0, seconds - staticSeconds);
  const intervals = route.travelAdvisory?.speedReadingIntervals ?? [];
  let slowJamFrac = 0;
  const hasSlowJam = intervals.some((iv) => iv.speed !== 'NORMAL');
  if (hasSlowJam) {
    // Approximate from intervals without full polyline walk
    const total = intervals.length || 1;
    const busy = intervals.filter((iv) => iv.speed !== 'NORMAL').length;
    slowJamFrac = busy / total;
    return {
      mode: 'segment_proxy',
      congestedPct: Math.round(slowJamFrac * 100),
      usesDelayProxy: false,
    };
  }
  return {
    mode: 'time_delay_proxy',
    congestedPct: seconds > 0 ? Math.round((trafficDelay / seconds) * 100) : 0,
    usesDelayProxy: true,
    trafficDelaySec: trafficDelay,
  };
}

function frictionSummary(friction) {
  if (!friction) return {};
  return {
    lightClusters: friction.lightClusters,
    stopStartChains: friction.stopStartChains,
    sequencePenaltySeconds: friction.sequencePenaltySeconds,
    roadQualityPenaltySeconds: friction.roadQualityPenaltySeconds,
    turnBreakdown: friction.turnBreakdown,
  };
}

async function main() {
  const config = {
    osmMode: process.env.OSM_MODE === 'overpass' ? 'overpass' : 'extract',
    osmExtractUrl:
      process.env.OSM_EXTRACT_URL ||
      'https://storage.googleapis.com/glide-commute-osm-signals/osm/osm-pl-signals.json',
    overpassUrl: process.env.OVERPASS_URL,
    routingProvider: process.env.ROUTING_PROVIDER ?? 'tomtom',
  };

  const body = {
    origin: { address: 'Sienna 4, Wrocław' },
    destination: { address: 'Lelewela 4, Wrocław' },
  };

  const routingProvider = process.env.ROUTING_PROVIDER ?? 'tomtom';
  console.log('Fetching routes:', body.origin.address, '→', body.destination.address);
  console.log('Provider:', routingProvider);
  const t0 = Date.now();
  const result = await router.handleRoute(getKeys(), { routingProvider }, body);
  console.log(`Status ${result.status} in ${Date.now() - t0}ms\n`);

  if (result.status !== 200) {
    console.error(JSON.stringify(result.body, null, 2));
    process.exit(1);
  }

  const routes = result.body.routes ?? [];
  console.log(`Candidates: ${routes.length}\n`);

  const rows = routes.map((r, i) => {
    const seconds = parseSec(r.duration);
    const staticSec = parseSec(r.staticDuration);
    const typicalSec = parseSec(r.typicalDuration);
    const cong = congestedPct(r);
    const cs = r.calmSignals ?? {};
    const fr = r.routeFriction ?? {};
    return {
      rank: i + 1,
      source: r.candidateSource ?? '?',
      durationMin: Math.round(seconds / 60),
      staticMin: Math.round(staticSec / 60),
      typicalMin: Math.round(typicalSec / 60),
      distanceKm: ((r.distanceMeters ?? 0) / 1000).toFixed(1),
      congestedPct: cong.congestedPct,
      congestedMode: cong.mode,
      usesDelayProxy: cong.usesDelayProxy,
      trafficDelaySec: cong.trafficDelaySec ?? null,
      lights: cs.trafficSignals,
      stops: cs.stopSigns,
      bumps: cs.speedBumps,
      turns: cs.turns,
      signalsPerKm: cs.signalsPerKm,
      ...frictionSummary(fr),
    };
  });

  rows.sort((a, b) => a.durationMin - b.durationMin);

  for (const row of rows) {
    console.log('─'.repeat(60));
    console.log(
      `#${row.rank} [${row.source}] ${row.durationMin} min · ${row.distanceKm} km`,
    );
    console.log(
      `  duration/static/typical: ${row.durationMin}/${row.staticMin}/${row.typicalMin} min`,
    );
    console.log(
      `  congested: ${row.congestedPct}% (${row.congestedMode}${row.usesDelayProxy ? ', delay proxy' : ''})`,
    );
    if (row.trafficDelaySec != null) {
      console.log(`  traffic delay vs free-flow: ${row.trafficDelaySec}s`);
    }
    console.log(
      `  calm signals: ${row.lights} lights, ${row.stops} stops, ${row.bumps} bumps, ${row.turns} turns (${row.signalsPerKm}/km)`,
    );
    console.log(
      `  friction: clusters=${row.lightClusters}, chains=${row.stopStartChains}, seqPenalty=${row.sequencePenaltySeconds}s`,
    );
  }

  if (rows.length >= 2) {
    const fastest = rows[0];
    const slowest = rows[rows.length - 1];
    const mostLights = [...rows].sort((a, b) => b.lights - a.lights)[0];
    const leastCongested = [...rows].sort((a, b) => a.congestedPct - b.congestedPct)[0];
    const mostCongested = [...rows].sort((a, b) => b.congestedPct - a.congestedPct)[0];

    console.log('\n' + '='.repeat(60));
    console.log('CONFUSION CHECKS');
    console.log('='.repeat(60));
    if (leastCongested.rank !== mostLights.rank) {
      console.log(
        `⚠ Fewest traffic % (${leastCongested.congestedPct}%, route #${leastCongested.rank}) is NOT the one with fewest lights (${mostLights.lights} lights on route #${mostLights.rank})`,
      );
    }
    if (mostCongested.congestedPct > leastCongested.congestedPct + 5) {
      console.log(
        `⚠ congestedPct spread: ${leastCongested.congestedPct}% (route #${leastCongested.rank}) vs ${mostCongested.congestedPct}% (route #${mostCongested.rank})`,
      );
    }
    console.log(
      `\nFastest: #${fastest.rank} ${fastest.durationMin}min, ${fastest.congestedPct}% congested, ${fastest.lights} lights`,
    );
    console.log(
      `Most lights: #${mostLights.rank} ${mostLights.lights} lights, ${mostLights.congestedPct}% congested, ${mostLights.durationMin}min`,
    );
  }
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
