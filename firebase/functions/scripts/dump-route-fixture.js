#!/usr/bin/env node
/** Dump route JSON for Dart scoring audit */
const { execSync } = require('child_process');
const fs = require('fs');
const path = require('path');
const router = require('../providers/router');

function getHereKey() {
  if (process.env.HERE_API_KEY) return process.env.HERE_API_KEY;
  return execSync('firebase functions:secrets:access HERE_API_KEY', {
    cwd: `${__dirname}/../..`,
    encoding: 'utf8',
  }).trim();
}

async function main() {
  const result = await router.handleRoute(
    { here: getHereKey() },
    {
      osmMode: 'extract',
      osmExtractUrl:
        'https://storage.googleapis.com/glide-commute-osm-signals/osm/osm-pl-signals.json',
    },
    {
      origin: { address: 'Sienna 4, Wrocław' },
      destination: { address: 'Lelewela 4, Wrocław' },
    },
  );
  const out = path.join(__dirname, '../../../mobile/test/fixtures/sienna_lelewela_routes.json');
  fs.mkdirSync(path.dirname(out), { recursive: true });
  fs.writeFileSync(out, JSON.stringify(result.body, null, 2));
  console.log('Wrote', out, 'routes:', result.body.routes?.length);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
