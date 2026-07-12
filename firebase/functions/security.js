const admin = require('firebase-admin');

const WINDOW_MS = 60_000;
const ROUTE_LIMIT = 12;
const AUTOCOMPLETE_LIMIT = 40;
const MAX_AUTOCOMPLETE_INPUT = 200;

class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function parseBool(value, defaultValue) {
  if (value == null || value === '') return defaultValue;
  return value === 'true' || value === '1';
}

function parseAllowedOrigins(raw) {
  return (raw ?? 'https://glide-commute.web.app,https://glide-commute.firebaseapp.com')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);
}

function initAdmin() {
  if (!admin.apps.length) admin.initializeApp();
}

/** @type {Map<string, number[]>} */
const rateBuckets = new Map();

function pruneTimestamps(timestamps, windowMs) {
  const cutoff = Date.now() - windowMs;
  return timestamps.filter((t) => t > cutoff);
}

function isRateLimited(key, max, windowMs = WINDOW_MS) {
  const now = Date.now();
  const existing = pruneTimestamps(rateBuckets.get(key) ?? [], windowMs);
  if (existing.length >= max) {
    rateBuckets.set(key, existing);
    return true;
  }
  existing.push(now);
  rateBuckets.set(key, existing);
  if (rateBuckets.size > 10_000) {
    for (const [k, v] of rateBuckets) {
      const pruned = pruneTimestamps(v, windowMs);
      if (!pruned.length) rateBuckets.delete(k);
      else rateBuckets.set(k, pruned);
    }
  }
  return false;
}

/**
 * @param {import('express').Request} req
 * @param {{ requireAuth: boolean, requireAppCheck: boolean }} options
 */
async function authenticateRequest(req, options) {
  if (!options.requireAuth && !options.requireAppCheck) {
    return { uid: 'dev', authProvider: 'none' };
  }

  initAdmin();

  let decoded = null;
  if (options.requireAuth) {
    const header = req.headers.authorization ?? '';
    const match = header.match(/^Bearer (.+)$/i);
    if (!match?.[1]) {
      throw new HttpError(401, 'Missing or invalid Authorization header.');
    }
    try {
      decoded = await admin.auth().verifyIdToken(match[1]);
    } catch {
      throw new HttpError(401, 'Invalid or expired auth token.');
    }
  }

  if (options.requireAppCheck) {
    const appCheckToken = req.headers['x-firebase-appcheck'];
    if (!appCheckToken || typeof appCheckToken !== 'string') {
      throw new HttpError(401, 'Missing App Check token.');
    }
    try {
      await admin.appCheck().verifyToken(appCheckToken);
    } catch {
      throw new HttpError(401, 'Invalid App Check token.');
    }
  }

  return {
    uid: decoded?.uid ?? 'unknown',
    authProvider: decoded?.firebase?.sign_in_provider ?? 'unknown',
  };
}

function createSecurityMiddleware(config = {}) {
  const requireAuth = parseBool(config.requireAuth ?? process.env.REQUIRE_AUTH, true);
  const requireAppCheck = parseBool(config.requireAppCheck ?? process.env.REQUIRE_APP_CHECK, true);
  const allowAllOrigins = parseBool(process.env.CORS_ALLOW_ALL, false);
  const allowedOrigins = parseAllowedOrigins(process.env.ALLOWED_ORIGINS);

  function applyCors(req, res) {
    const origin = req.headers.origin;
    if (!origin) return;
    if (allowAllOrigins || allowedOrigins.includes(origin)) {
      res.setHeader('Access-Control-Allow-Origin', origin);
      res.setHeader('Vary', 'Origin');
    }
  }

  function requireSecure(bucket, maxRequests) {
    return async (req, res, next) => {
      try {
        req.auth = await authenticateRequest(req, { requireAuth, requireAppCheck });
        const key = `${req.auth.uid}:${bucket}`;
        if (isRateLimited(key, maxRequests)) {
          return res.status(429).json({ error: { message: 'Too many requests. Try again shortly.' } });
        }
        return next();
      } catch (err) {
        const status = err instanceof HttpError ? err.status : 401;
        const message = err instanceof HttpError ? err.message : 'Unauthorized.';
        return res.status(status).json({ error: { message } });
      }
    };
  }

  return {
    requireAuth,
    requireAppCheck,
    applyCors,
    secureRoute: requireSecure('route', ROUTE_LIMIT),
    secureAutocomplete: requireSecure('autocomplete', AUTOCOMPLETE_LIMIT),
    secureReverseGeocode: requireSecure('reverse', AUTOCOMPLETE_LIMIT),
    maxAutocompleteInput: MAX_AUTOCOMPLETE_INPUT,
  };
}

module.exports = {
  HttpError,
  createSecurityMiddleware,
  isRateLimited,
  pruneTimestamps,
  parseAllowedOrigins,
  MAX_AUTOCOMPLETE_INPUT,
};
