#!/usr/bin/env node
/**
 * Compare HERE vs TomTom routing for known test corridors.
 * Usage: node scripts/compare-routing-providers.js
 */
const { execSync } = require('child_process');
const here = require('../providers/here');
const tomtomRouting = require('../providers/tomtomRouting');

function getKey(name) {
  if (process.env[name]) return process.env[name];
  const secret = name === 'HERE_API_KEY' ? 'HERE_API_KEY' : 'TOMTOM_API_KEY';
  return execSync(`firebase functions:secrets:access ${secret}`, {
    cwd: `${__dirname}/../..`,
    encoding: 'utf8',
  }).trim();
}

const CORRIDORS = [
  {
    name: 'Sienna 4 → Lelewela 4, Wrocław',
    origin: { address: 'Sienna 4, Wrocław' },
    destination: { address: 'Lelewela 4, Wrocław' },
  },
];

function summarizeProvider(label, result) {
  console.log(`\n${'='.repeat(60)}`);
  console.log(label);
  console.log('='.repeat(60));
  if (result.status !== 200) {
    console.error('ERROR', result.status, result.body?.error?.message ?? result.body);
    return;
  }
  const routes = result.body.routes ?? [];
  console.log(`Candidates: ${routes.length}`);
  for (let i = 0; i < routes.length; i++) {
    const r = routes[i];
    const sec = parseInt(String(r.duration).replace(/\D/g, ''), 10) || 0;
    console.log(
      `\n#${i + 1} [${r.candidateSource ?? '?'}] ${Math.round(sec / 60)} min · ${((r.distanceMeters ?? 0) / 1000).toFixed(1)} km`,
    );
    const steps = r.legs?.[0]?.steps ?? [];
    for (let j = 0; j < Math.min(8, steps.length); j++) {
      const step = steps[j];
      const text = step.navigationInstruction?.instructions ?? '';
      const maneuver = step.navigationInstruction?.maneuver ?? '';
      console.log(`  ${j + 1}. [${maneuver}] ${text.replace(/\s+/g, ' ').slice(0, 90)}`);
    }
    if (steps.length > 8) console.log(`  ... +${steps.length - 8} more steps`);
  }
}

async function main() {
  const hereKey = getKey('HERE_API_KEY');
  const tomtomKey = getKey('TOMTOM_API_KEY');

  for (const corridor of CORRIDORS) {
    console.log('\n' + '#'.repeat(60));
    console.log(corridor.name);
    console.log('#'.repeat(60));

    const [hereResult, tomtomResult] = await Promise.all([
      here.computeRoutePool(hereKey, corridor.origin, corridor.destination),
      tomtomRouting.computeRoutePool(tomtomKey, corridor.origin, corridor.destination),
    ]);

    if (hereResult.status === 200) {
      summarizeProvider('HERE', hereResult);
    } else {
      summarizeProvider('HERE (error)', hereResult);
    }
    if (tomtomResult.status === 200) {
      summarizeProvider('TomTom', tomtomResult);
    } else {
      summarizeProvider('TomTom (error)', tomtomResult);
    }
  }
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
