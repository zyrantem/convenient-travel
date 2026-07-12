const MAX_POOL_SIZE = 6;

function polylineFingerprint(coords) {
  if (!coords?.length) return '';
  const n = coords.length;
  const sample = (i) => {
    const p = coords[Math.min(i, n - 1)];
    return `${p.lat.toFixed(4)},${p.lng.toFixed(4)}`;
  };
  const head = Array.from({ length: Math.min(20, n) }, (_, i) => sample(i)).join('|');
  const tail = Array.from({ length: Math.min(20, n) }, (_, i) => sample(n - 1 - i)).join('|');
  return `${head}::${tail}::${n}`;
}

function haversineM(a, b) {
  const EARTH_R = 6371000;
  const rad = (x) => (x * Math.PI) / 180;
  const dLat = rad(b.lat - a.lat);
  const dLng = rad(b.lng - a.lng);
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * EARTH_R * Math.asin(Math.sqrt(h));
}

function polylineOverlapRatio(a, b) {
  if (!a?.length || !b?.length) return 0;
  const stepA = Math.max(1, Math.floor(a.length / 40));
  const stepB = Math.max(1, Math.floor(b.length / 40));
  const sampledA = a.filter((_, i) => i % stepA === 0 || i === a.length - 1);
  let matched = 0;
  for (const pt of sampledA) {
    let minD = Infinity;
    for (let j = 0; j < b.length; j += stepB) {
      minD = Math.min(minD, haversineM(pt, b[j]));
    }
    if (minD <= 40) matched++;
  }
  return sampledA.length ? matched / sampledA.length : 0;
}

function routesAreSimilar(a, b) {
  if (!a?.coords?.length || !b?.coords?.length) return false;
  const fpA = polylineFingerprint(a.coords);
  const fpB = polylineFingerprint(b.coords);
  if (fpA === fpB) return true;

  const lenA = a.coords.length;
  const lenB = b.coords.length;
  const lenRatio = lenA > lenB ? lenB / lenA : lenA / lenB;
  if (lenRatio >= 0.95 && polylineOverlapRatio(a.coords, b.coords) >= 0.92) return true;

  return polylineOverlapRatio(a.coords, b.coords) >= 0.85;
}

function dedupeRoutePool(candidates, maxSize = MAX_POOL_SIZE) {
  const kept = [];
  for (const c of candidates) {
    if (kept.some((k) => routesAreSimilar(k, c))) continue;
    kept.push(c);
    if (kept.length >= maxSize) break;
  }
  return kept;
}

module.exports = {
  MAX_POOL_SIZE,
  polylineFingerprint,
  haversineM,
  polylineOverlapRatio,
  routesAreSimilar,
  dedupeRoutePool,
};
