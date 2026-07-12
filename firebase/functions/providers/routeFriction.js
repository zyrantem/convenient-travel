const { hereActionToManeuver } = require('./here');

const LIGHT_CLUSTER_WINDOW_M = 300;
const STOP_CLUSTER_WINDOW_M = 200;
const SEQUENCE_GAP_M = 100;
const CLUSTER_SURCHARGE_PER_EXTRA = 15;
const SEQUENCE_PENALTY_PER_CHAIN = 10;

const STOP_START_TYPES = new Set(['light', 'stop']);

function countClusters(events, type, windowM) {
  const filtered = events.filter((e) => e.type === type);
  if (filtered.length < 2) return 0;
  let clusters = 0;
  let i = 0;
  while (i < filtered.length) {
    let j = i + 1;
    while (
      j < filtered.length &&
      filtered[j].distanceAlongRouteM - filtered[i].distanceAlongRouteM <= windowM
    ) {
      j++;
    }
    const size = j - i;
    if (size >= 2) clusters++;
    i = j;
  }
  return clusters;
}

function clusterSurchargeSeconds(events, type, windowM) {
  const filtered = events.filter((e) => e.type === type);
  if (filtered.length < 2) return 0;
  let surcharge = 0;
  let i = 0;
  while (i < filtered.length) {
    let j = i + 1;
    while (
      j < filtered.length &&
      filtered[j].distanceAlongRouteM - filtered[i].distanceAlongRouteM <= windowM
    ) {
      j++;
    }
    const size = j - i;
    if (size >= 2) surcharge += (size - 1) * CLUSTER_SURCHARGE_PER_EXTRA;
    i = j;
  }
  return surcharge;
}

function countStopStartChains(events) {
  const stops = events.filter((e) => STOP_START_TYPES.has(e.type));
  if (stops.length < 3) return 0;
  let chains = 0;
  for (let i = 0; i < stops.length - 2; i++) {
    const gap1 = stops[i + 1].distanceAlongRouteM - stops[i].distanceAlongRouteM;
    const gap2 = stops[i + 2].distanceAlongRouteM - stops[i + 1].distanceAlongRouteM;
    if (gap1 > 0 && gap1 < SEQUENCE_GAP_M && gap2 > 0 && gap2 < SEQUENCE_GAP_M) {
      chains++;
      i += 1;
    }
  }
  return chains;
}

function classifyTurn(maneuver) {
  if (!maneuver) return null;
  const m = maneuver.toUpperCase();
  if (m.includes('ROUNDABOUT')) return 'roundabout';
  if (m === 'MERGE') return 'merge';
  if (m === 'TURN_LEFT' || m === 'TURN_SHARP_LEFT') return 'unprotectedLeft';
  if (m === 'TURN_RIGHT' || m === 'TURN_SLIGHT_RIGHT') return 'simpleRight';
  if (m.startsWith('TURN_') || m.startsWith('FORK_') || m.startsWith('RAMP_') || m.startsWith('UTURN_')) {
    return 'complex';
  }
  if (m === 'TURN_SLIGHT_LEFT' || m === 'FORK_LEFT' || m === 'RAMP_LEFT') return 'simple';
  return null;
}

function turnBreakdownFromActions(rawActions) {
  const breakdown = {
    unprotectedLeft: 0,
    merge: 0,
    roundabout: 0,
    simpleRight: 0,
    simple: 0,
    complex: 0,
  };
  for (const ra of rawActions ?? []) {
    const maneuver = ra.maneuver ?? hereActionToManeuver(ra.action);
    const kind = classifyTurn(maneuver);
    if (!kind) continue;
    breakdown[kind] = (breakdown[kind] ?? 0) + 1;
  }
  return breakdown;
}

/**
 * Build versioned route friction payload from OSM events and HERE actions.
 */
function buildRouteFriction({ events = [], rawActions = [], roadQualityPenaltySeconds = 0 }) {
  const lightClusters = countClusters(events, 'light', LIGHT_CLUSTER_WINDOW_M);
  const stopClusters = countClusters(events, 'stop', STOP_CLUSTER_WINDOW_M);
  const stopStartChains = countStopStartChains(events);
  const clusterPenalty =
    clusterSurchargeSeconds(events, 'light', LIGHT_CLUSTER_WINDOW_M) +
    clusterSurchargeSeconds(events, 'stop', STOP_CLUSTER_WINDOW_M);
  const sequencePenaltySeconds = stopStartChains * SEQUENCE_PENALTY_PER_CHAIN;
  const turnBreakdown = turnBreakdownFromActions(rawActions);

  return {
    version: 1,
    lightClusters,
    stopClusters,
    stopStartChains,
    clusterPenaltySeconds: clusterPenalty,
    sequencePenaltySeconds,
    roadQualityPenaltySeconds: roadQualityPenaltySeconds ?? 0,
    turnBreakdown,
  };
}

module.exports = {
  buildRouteFriction,
  countClusters,
  countStopStartChains,
  classifyTurn,
  turnBreakdownFromActions,
  LIGHT_CLUSTER_WINDOW_M,
  SEQUENCE_GAP_M,
};
