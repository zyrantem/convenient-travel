const express = require('express');
const router = require('./providers/router');
const { createSecurityMiddleware } = require('./security');

/**
 * Shared Express app for Firebase Functions and local dev server.
 * @param {object} config
 * @param {() => string} config.getHereKey
 * @param {() => string} config.getTomtomKey
 * @param {'tomtom'|'here'} [config.routingProvider]
 * @param {'overpass'|'extract'} [config.osmMode]
 * @param {string} [config.overpassUrl]
 * @param {string} [config.osmExtractUrl]
 * @param {{ requireAuth?: boolean, requireAppCheck?: boolean }} [config.security]
 */
function createApp(config) {
  const app = express();
  const security = createSecurityMiddleware(config.security);

  app.disable('x-powered-by');

  app.use((req, res, next) => {
    security.applyCors(req, res);
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization, X-Firebase-AppCheck');
    if (req.method === 'OPTIONS') return res.sendStatus(204);
    next();
  });

  app.use(express.json({ limit: '32kb' }));

  app.get('/api/health', (_req, res) => {
    res.json({
      ok: true,
      service: 'glide-route-api',
      providers: ['here', 'tomtom', 'osm'],
      routingProvider: config.routingProvider ?? 'tomtom',
      authRequired: security.requireAuth,
      appCheckRequired: security.requireAppCheck,
    });
  });

  app.post('/api/places/autocomplete', security.secureAutocomplete, async (req, res) => {
    const input = typeof req.body?.input === 'string' ? req.body.input.trim() : '';
    if (input.length < 2) return res.json({ suggestions: [] });
    if (input.length > security.maxAutocompleteInput) {
      return res.status(400).json({
        error: { message: `input must be at most ${security.maxAutocompleteInput} characters.` },
      });
    }

    const keys = { tomtom: config.getTomtomKey?.() };
    const result = await router.handleAutocomplete(keys, input);
    res.status(result.status).json(result.body);
  });

  app.post('/api/places/reverse', security.secureReverseGeocode, async (req, res) => {
    const lat = Number(req.body?.lat);
    const lng = Number(req.body?.lng);
    if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
      return res.status(400).json({
        error: { message: 'Provide numeric lat and lng.' },
      });
    }

    const keys = { tomtom: config.getTomtomKey?.() };
    const result = await router.handleReverseGeocode(keys, lat, lng);
    res.status(result.status).json(result.body);
  });

  app.post('/api/route', security.secureRoute, async (req, res) => {
    const keys = { here: config.getHereKey?.(), tomtom: config.getTomtomKey?.() };
    const result = await router.handleRoute(keys, config, req.body);
    res.status(result.status).json(result.body);
  });

  return app;
}

module.exports = { createApp };
