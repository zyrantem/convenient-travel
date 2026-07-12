#!/usr/bin/env node
/** Dump route JSON for Dart scoring audit */
const { execSync } = require('child_process');
const fs = require('fs');
const path = require('path');
const router = require('../providers/router');

function getSecret(name) {
  if (process.env[name]) return process.env[name];
  return execSync(`firebase functions:secrets:access ${name}`, {
    cwd: `${__dirname}/../..`,
    encoding: 'utf8',
  }).trim();
}

function parseArgs() {
  const args = process.argv.slice(2);
  let provider = 'tomtom';
  let outName = 'sienna_lelewela_routes.json';
  for (let i = 0; i < args.length; i++) {
    if (args[i] === '--provider' && args[i + 1]) {
      provider = args[i + 1].toLowerCase() === 'here' ? 'here' : 'tomtom';
      i++;
    } else if (args[i] === '--out' && args[i + 1]) {
      outName = args[i + 1];
      i++;
    }
  }
  if (provider === 'here' && outName === 'sienna_lelewela_routes.json') {
    outName = 'sienna_lelewela_routes_here.json';
  }
  return { provider, outName };
}

async function main() {
  const { provider, outName } = parseArgs();
  const keys = {
    here: getSecret('HERE_API_KEY'),
    tomtom: getSecret('TOMTOM_API_KEY'),
  };
  const result = await router.handleRoute(
    keys,
    {
      routingProvider: provider,
      osmMode: 'extract',
      osmExtractUrl:
        process.env.OSM_EXTRACT_URL ||
        'https://storage.googleapis.com/glide-commute-osm-signals/osm/osm-pl-signals.json',
    },
    {
      origin: { address: 'Sienna 4, Wrocław' },
      destination: { address: 'Lelewela 4, Wrocław' },
    },
  );
  if (result.status !== 200) {
    console.error(JSON.stringify(result.body, null, 2));
    process.exit(1);
  }
  const out = path.join(__dirname, '../../../mobile/test/fixtures', outName);
  fs.mkdirSync(path.dirname(out), { recursive: true });
  fs.writeFileSync(out, JSON.stringify(result.body, null, 2));
  console.log('Provider:', provider);
  console.log('Wrote', out, 'routes:', result.body.routes?.length);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
