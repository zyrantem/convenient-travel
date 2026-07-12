const here = require('./here');
const tomtomRouting = require('./tomtomRouting');
const tomtom = require('./tomtom');
const osm = require('./osmSignals');
const routeFriction = require('./routeFriction');

function toWaypoint(w) {
  const address = typeof w?.address === 'string' ? w.address.trim() : '';
  if (address) return { address };
  if (w?.lat != null && w?.lng != null && Number.isFinite(+w.lat) && Number.isFinite(+w.lng)) {
    return { lat: +w.lat, lng: +w.lng };
  }
  return null;
}

function normalizeRoutingProvider(value) {
  const p = String(value ?? 'tomtom').toLowerCase();
  return p === 'here' ? 'here' : 'tomtom';
}

function getRoutingProvider(config) {
  return normalizeRoutingProvider(config?.routingProvider);
}

async function handleAutocomplete(keys, input) {
  if (!keys.tomtom) {
    return { status: 500, body: { error: { message: 'TOMTOM_API_KEY not configured' } } };
  }
  try {
    const body = await tomtom.autocomplete(keys.tomtom, input);
    return { status: 200, body };
  } catch (e) {
    return { status: 502, body: { error: { message: String(e.message ?? e) } } };
  }
}

async function handleReverseGeocode(keys, lat, lng) {
  if (!keys.tomtom) {
    return { status: 500, body: { error: { message: 'TOMTOM_API_KEY not configured' } } };
  }
  try {
    const body = await tomtom.reverseGeocode(keys.tomtom, lat, lng);
    return { status: 200, body };
  } catch (e) {
    return { status: 502, body: { error: { message: String(e.message ?? e) } } };
  }
}

async function handleRoute(keys, config, body) {
  const provider = getRoutingProvider(config);

  const origin = toWaypoint(body.origin);
  const destination = toWaypoint(body.destination);
  if (!origin || !destination) {
    return {
      status: 400,
      body: { error: { message: 'Provide origin and destination as address or lat/lng.' } },
    };
  }

  if (body.departureTime) {
    const when = new Date(body.departureTime);
    if (Number.isNaN(when.getTime()) || when <= new Date()) {
      return {
        status: 400,
        body: {
          error: {
            message:
              'departureTime must be in the future for driving routes (past replay is not supported).',
          },
        },
      };
    }
  }

  let result;
  if (provider === 'here') {
    if (!keys.here) {
      return { status: 500, body: { error: { message: 'HERE_API_KEY not configured' } } };
    }
    result = await here.computeRoutePool(keys.here, origin, destination, {
      departureTime: body.departureTime,
    });
  } else {
    if (!keys.tomtom) {
      return { status: 500, body: { error: { message: 'TOMTOM_API_KEY not configured' } } };
    }
    result = await tomtomRouting.computeRoutePool(keys.tomtom, origin, destination, {
      departureTime: body.departureTime,
    });
  }

  if (result.status !== 200) return result;

  const osmOpts = {
    mode: config.osmMode ?? 'overpass',
    overpassUrl: config.overpassUrl,
    extractUrl: config.osmExtractUrl,
  };

  const enrichedRoutes = [];
  for (let i = 0; i < result.body.routes.length; i++) {
    const route = result.body.routes[i];
    const meta = result.meta?.[i];
    const coords = meta?.coords ?? osm.pointsFromEncodedPolyline(route.polyline?.encodedPolyline);
    const turnCount = meta?.turnCount ?? 0;
    const rawActions = meta?.rawActions ?? [];

    const features = await osm.featuresAlongRoute(
      coords,
      turnCount,
      route.distanceMeters ?? 0,
      osmOpts,
    );

    const friction = routeFriction.buildRouteFriction({
      events: features.events,
      rawActions,
      roadQualityPenaltySeconds: features.roadQualityPenaltySeconds,
    });

    enrichedRoutes.push({
      ...route,
      calmSignals: features.calmSignals,
      calmSignalEvents: features.events,
      routeFriction: friction,
    });
  }

  return { status: 200, body: { routes: enrichedRoutes, routingProvider: provider } };
}

module.exports = {
  handleAutocomplete,
  handleReverseGeocode,
  handleRoute,
  toWaypoint,
  getRoutingProvider,
  normalizeRoutingProvider,
};
