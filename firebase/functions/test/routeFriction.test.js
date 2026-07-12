const test = require('node:test');
const assert = require('node:assert/strict');
const {
  buildRouteFriction,
  countClusters,
  countStopStartChains,
  classifyTurn,
} = require('../providers/routeFriction');
const { dedupeRoutePool, routesAreSimilar } = require('../providers/routePool');

test('countClusters finds light clusters within window', () => {
  const events = [
    { type: 'light', distanceAlongRouteM: 100 },
    { type: 'light', distanceAlongRouteM: 200 },
    { type: 'light', distanceAlongRouteM: 800 },
  ];
  assert.equal(countClusters(events, 'light', 300), 1);
  assert.equal(countClusters(events, 'light', 50), 0);
});

test('countStopStartChains detects tight triple stop sequences', () => {
  const events = [
    { type: 'light', distanceAlongRouteM: 0 },
    { type: 'stop', distanceAlongRouteM: 80 },
    { type: 'light', distanceAlongRouteM: 150 },
  ];
  assert.equal(countStopStartChains(events), 1);
});

test('countStopStartChains ignores sparse urban lights', () => {
  const events = [
    { type: 'light', distanceAlongRouteM: 0 },
    { type: 'light', distanceAlongRouteM: 200 },
    { type: 'light', distanceAlongRouteM: 400 },
  ];
  assert.equal(countStopStartChains(events), 0);
});

test('buildRouteFriction includes sequence and cluster penalties', () => {
  const events = [
    { type: 'light', distanceAlongRouteM: 0 },
    { type: 'stop', distanceAlongRouteM: 50 },
    { type: 'light', distanceAlongRouteM: 90 },
  ];
  const friction = buildRouteFriction({
    events,
    rawActions: [
      { maneuver: 'TURN_LEFT' },
      { maneuver: 'MERGE' },
    ],
    roadQualityPenaltySeconds: 12,
  });
  assert.equal(friction.version, 1);
  assert.ok(friction.lightClusters >= 1);
  assert.ok(friction.clusterPenaltySeconds > 0);
  assert.equal(friction.stopStartChains, 1);
  assert.equal(friction.sequencePenaltySeconds, 10);
  assert.equal(friction.roadQualityPenaltySeconds, 12);
  assert.equal(friction.turnBreakdown.unprotectedLeft, 1);
  assert.equal(friction.turnBreakdown.merge, 1);
});

test('classifyTurn maps maneuvers', () => {
  assert.equal(classifyTurn('TURN_LEFT'), 'unprotectedLeft');
  assert.equal(classifyTurn('MERGE'), 'merge');
  assert.equal(classifyTurn('ROUNDABOUT_RIGHT'), 'roundabout');
});

test('dedupeRoutePool removes similar polylines', () => {
  const mk = (latOffset) => ({
    googleRoute: { duration: '600s' },
    coords: [
      { lat: 51.1 + latOffset, lng: 17.0 },
      { lat: 51.11 + latOffset, lng: 17.01 },
      { lat: 51.12 + latOffset, lng: 17.02 },
    ],
    turnCount: 2,
    rawActions: [],
  });
  const a = mk(0);
  const b = mk(0.0001);
  const c = mk(0.05);
  assert.equal(routesAreSimilar(a, b), true);
  assert.equal(routesAreSimilar(a, c), false);
  const pool = dedupeRoutePool([a, b, c], 6);
  assert.equal(pool.length, 2);
});
