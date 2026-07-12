const test = require('node:test');
const assert = require('node:assert/strict');
const {
  decodeFlexiblePolyline,
  encodeGooglePolyline,
  decodeGooglePolyline,
} = require('../providers/polyline');
const {
  spansToSpeedIntervals,
  jamFactorToSpeed,
  hereActionToManeuver,
} = require('../providers/here');

test('polyline round-trip google encode/decode', () => {
  const pts = [
    { lat: 51.1079, lng: 17.0385 },
    { lat: 51.11, lng: 17.04 },
    { lat: 51.12, lng: 17.05 },
  ];
  const enc = encodeGooglePolyline(pts);
  const dec = decodeGooglePolyline(enc);
  assert.equal(dec.length, pts.length);
  assert.ok(Math.abs(dec[0].lat - pts[0].lat) < 1e-4);
});

test('flexible polyline decodes canonical HERE spec vector', () => {
  // Canonical example from the HERE flexible-polyline spec (precision 5).
  const pts = decodeFlexiblePolyline('BFoz5xJ67i1B1B7PzIhaxL7Y');
  assert.equal(pts.length, 4);
  assert.ok(Math.abs(pts[0].lat - 50.10228) < 1e-5);
  assert.ok(Math.abs(pts[0].lng - 8.69821) < 1e-5);
  assert.ok(Math.abs(pts[3].lat - 50.09878) < 1e-5);
  assert.ok(Math.abs(pts[3].lng - 8.68752) < 1e-5);
});

test('flexible polyline decodes "-"/"_" alphabet chars with correct sign', () => {
  // Real HERE routing polyline (precision 6) that begins with "-"; a wrong
  // alphabet order silently negates latitude, so assert the sign explicitly.
  const pts = decodeFlexiblePolyline('BG-isvhDkq-vgBuBzcnB');
  assert.ok(pts.length >= 2);
  assert.ok(pts[0].lat > 51 && pts[0].lat < 52, `lat was ${pts[0].lat}`);
  assert.ok(pts[0].lng > 17 && pts[0].lng < 18, `lng was ${pts[0].lng}`);
});

test('jamFactor maps to speed bands', () => {
  assert.equal(jamFactorToSpeed(2), 'NORMAL');
  assert.equal(jamFactorToSpeed(5), 'SLOW');
  assert.equal(jamFactorToSpeed(9), 'TRAFFIC_JAM');
});

test('spans->intervals covers full route including leading same-speed spans', () => {
  // span0 NORMAL@0, span1 NORMAL@10, span2 SLOW@20 ; 30 points
  const spans = [
    { offset: 0, dynamicSpeedInfo: { jamFactor: 1 } },
    { offset: 10, dynamicSpeedInfo: { jamFactor: 2 } },
    { offset: 20, dynamicSpeedInfo: { jamFactor: 6 } },
  ];
  const intervals = spansToSpeedIntervals(spans, 30);
  // Leading NORMAL must start at 0 (regression: previously dropped [0,10])
  assert.equal(intervals[0].startPolylinePointIndex, 0);
  assert.equal(intervals[0].speed, 'NORMAL');
  assert.equal(intervals[0].endPolylinePointIndex, 20);
  assert.equal(intervals[1].speed, 'SLOW');
  assert.equal(intervals[1].endPolylinePointIndex, 29);
  // Contiguous coverage: no gaps
  for (let i = 1; i < intervals.length; i++) {
    assert.equal(
      intervals[i].startPolylinePointIndex,
      intervals[i - 1].endPolylinePointIndex,
    );
  }
});

test('spans->intervals falls back to single NORMAL when empty', () => {
  const intervals = spansToSpeedIntervals([], 5);
  assert.equal(intervals.length, 1);
  assert.equal(intervals[0].startPolylinePointIndex, 0);
  assert.equal(intervals[0].endPolylinePointIndex, 4);
  assert.equal(intervals[0].speed, 'NORMAL');
});

test('here action maps to google maneuver', () => {
  assert.equal(hereActionToManeuver('turn-left'), 'TURN_LEFT');
  assert.equal(hereActionToManeuver('roundabout-exit'), 'ROUNDABOUT_LEFT');
  assert.equal(hereActionToManeuver('depart'), 'DEPART');
});

test('here v8 action objects map with direction and severity', () => {
  assert.equal(hereActionToManeuver({ action: 'turn', direction: 'right' }), 'TURN_RIGHT');
  assert.equal(
    hereActionToManeuver({ action: 'turn', direction: 'left', severity: 'slight' }),
    'TURN_SLIGHT_LEFT',
  );
  assert.equal(hereActionToManeuver({ action: 'uTurn', direction: 'left' }), 'UTURN_LEFT');
  assert.equal(hereActionToManeuver({ action: 'roundaboutExit', direction: 'right' }), 'ROUNDABOUT_RIGHT');
  assert.equal(hereActionToManeuver({ action: 'continue' }), 'STRAIGHT');
});

test('buildCalmSignals computes signalsPerKm', () => {
  const { buildCalmSignals } = require('../providers/osmSignals');
  const s = buildCalmSignals({
    trafficSignals: 10,
    stopSigns: 2,
    speedBumps: 1,
    turns: 5,
    distanceMeters: 5000,
  });
  assert.equal(s.trafficSignals, 10);
  assert.equal(s.signalsPerKm, 2);
});

test('positionedNodesNearRoute keeps right-side signals and drops opposite direction', () => {
  const { positionedNodesNearRoute } = require('../providers/osmSignals');

  // Route heading north through an intersection.
  const points = [
    { lat: 51.1, lng: 17.04 },
    { lat: 51.101, lng: 17.04 },
    { lat: 51.102, lng: 17.04 },
  ];
  const cumDist = [0, 111, 222];

  const rightSideLight = { lat: 51.101, lng: 17.04012 }; // ~10 m east
  const leftSideLight = { lat: 51.101, lng: 17.03988 }; // ~10 m west

  const lights = positionedNodesNearRoute(
    [rightSideLight, leftSideLight],
    points,
    cumDist,
    'light',
  );
  assert.equal(lights.length, 1);
  assert.ok(Math.abs(lights[0].lng - rightSideLight.lng) < 1e-6);

  const stops = positionedNodesNearRoute(
    [
      { lat: 51.101, lng: 17.0401 },
      { lat: 51.101, lng: 17.0399 },
    ],
    points,
    cumDist,
    'stop',
  );
  assert.equal(stops.length, 1);
  assert.ok(stops[0].lng > 17.04);
});

test('positionedNodesNearRoute dedupes bidirectional bumps along the same stretch', () => {
  const { positionedNodesNearRoute } = require('../providers/osmSignals');
  const points = [
    { lat: 51.1, lng: 17.04 },
    { lat: 51.101, lng: 17.04 },
    { lat: 51.102, lng: 17.04 },
  ];
  const cumDist = [0, 111, 222];
  const bumps = positionedNodesNearRoute(
    [
      { lat: 51.1005, lng: 17.04005 },
      { lat: 51.10052, lng: 17.03995 },
    ],
    points,
    cumDist,
    'bump',
  );
  assert.equal(bumps.length, 1);
});
