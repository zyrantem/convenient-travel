/**
 * Google encoded polyline (precision 5) and HERE flexible polyline decode.
 */

// HERE Flexible Polyline uses a base64url-style alphabet (NOT Google's
// `charCode - 63` scheme). Build a char -> value lookup from it.
const HERE_ALPHABET =
  'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
const HERE_DECODE = (() => {
  const table = {};
  for (let i = 0; i < HERE_ALPHABET.length; i++) table[HERE_ALPHABET[i]] = i;
  return table;
})();

function decodeUnsignedVarint(str, indexRef) {
  let result = 0;
  let shift = 0;
  let value;
  do {
    value = HERE_DECODE[str[indexRef.value++]] ?? 0;
    result |= (value & 0x1f) << shift;
    shift += 5;
  } while (value >= 0x20);
  return result;
}

function decodeSignedVarint(str, indexRef) {
  const u = decodeUnsignedVarint(str, indexRef);
  return u & 1 ? ~(u >> 1) : u >> 1;
}

/** Decode HERE flexible polyline -> [{ lat, lng }, ...] */
function decodeFlexiblePolyline(encoded) {
  if (!encoded || typeof encoded !== 'string') return [];
  const indexRef = { value: 0 };

  // The header is two separate varints: the format version, followed by the
  // header content (2D precision in the low 4 bits, third-dimension flags above).
  const version = decodeUnsignedVarint(encoded, indexRef);
  if (version !== 1) return [];
  const header = decodeUnsignedVarint(encoded, indexRef);
  const precision = header & 15;
  const thirdDim = (header >> 4) & 7;
  const factor = Math.pow(10, precision);

  const out = [];
  let lat = 0;
  let lng = 0;

  while (indexRef.value < encoded.length) {
    lat += decodeSignedVarint(encoded, indexRef);
    lng += decodeSignedVarint(encoded, indexRef);
    if (thirdDim !== 0) decodeSignedVarint(encoded, indexRef);
    out.push({ lat: lat / factor, lng: lng / factor });
  }
  return out;
}

function encodeSigned(value) {
  let s = value << 1;
  if (value < 0) s = ~s;
  return s;
}

function encodeUnsigned(value) {
  let chunks = [];
  let v = value;
  while (v >= 0x20) {
    chunks.push(String.fromCharCode((0x20 | (v & 0x1f)) + 63));
    v >>= 5;
  }
  chunks.push(String.fromCharCode(v + 63));
  return chunks.join('');
}

/** Encode [{ lat, lng }] as Google polyline precision 5. */
function encodeGooglePolyline(coordinates) {
  let lastLat = 0;
  let lastLng = 0;
  let out = '';
  for (const c of coordinates) {
    const lat = Math.round(c.lat * 1e5);
    const lng = Math.round(c.lng * 1e5);
    out += encodeUnsigned(encodeSigned(lat - lastLat));
    out += encodeUnsigned(encodeSigned(lng - lastLng));
    lastLat = lat;
    lastLng = lng;
  }
  return out;
}

function decodeGooglePolyline(str) {
  let i = 0;
  let lat = 0;
  let lng = 0;
  const out = [];
  const f = 1e5;
  while (i < str.length) {
    let r = 1;
    let s = 0;
    let b;
    do {
      b = str.charCodeAt(i++) - 63 - 1;
      r += b << s;
      s += 5;
    } while (b >= 0x1f);
    lat += r & 1 ? ~(r >> 1) : r >> 1;
    r = 1;
    s = 0;
    do {
      b = str.charCodeAt(i++) - 63 - 1;
      r += b << s;
      s += 5;
    } while (b >= 0x1f);
    lng += r & 1 ? ~(r >> 1) : r >> 1;
    out.push({ lat: lat / f, lng: lng / f });
  }
  return out;
}

module.exports = {
  decodeFlexiblePolyline,
  encodeGooglePolyline,
  decodeGooglePolyline,
};
