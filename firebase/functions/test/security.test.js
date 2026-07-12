const test = require('node:test');
const assert = require('node:assert/strict');
const {
  isRateLimited,
  pruneTimestamps,
  parseAllowedOrigins,
  MAX_AUTOCOMPLETE_INPUT,
} = require('../security');

test('pruneTimestamps drops expired entries', () => {
  const now = Date.now();
  const pruned = pruneTimestamps([now - 120_000, now - 30_000, now - 1_000], 60_000);
  assert.equal(pruned.length, 2);
});

test('isRateLimited blocks after max requests in window', () => {
  const key = `test-${Date.now()}`;
  assert.equal(isRateLimited(key, 2, 60_000), false);
  assert.equal(isRateLimited(key, 2, 60_000), false);
  assert.equal(isRateLimited(key, 2, 60_000), true);
});

test('parseAllowedOrigins splits comma-separated values', () => {
  const origins = parseAllowedOrigins('https://a.example, https://b.example');
  assert.deepEqual(origins, ['https://a.example', 'https://b.example']);
});

test('autocomplete max input length is enforced server-side', () => {
  assert.equal(MAX_AUTOCOMPLETE_INPUT, 200);
});
