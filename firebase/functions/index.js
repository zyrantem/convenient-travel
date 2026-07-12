const { onRequest } = require('firebase-functions/v2/https');
const { defineSecret } = require('firebase-functions/params');
const { createApp } = require('./app');

const hereApiKey = defineSecret('HERE_API_KEY');
const tomtomApiKey = defineSecret('TOMTOM_API_KEY');

exports.api = onRequest(
  {
    secrets: [hereApiKey, tomtomApiKey],
    cors: false,
    region: 'europe-west1',
    memory: '512MiB',
    timeoutSeconds: 60,
  },
  createApp({
    getHereKey: () => hereApiKey.value(),
    getTomtomKey: () => tomtomApiKey.value(),
    routingProvider: process.env.ROUTING_PROVIDER ?? 'tomtom',
    osmMode: process.env.OSM_MODE === 'extract' ? 'extract' : 'overpass',
    overpassUrl: process.env.OVERPASS_URL,
    osmExtractUrl: process.env.OSM_EXTRACT_URL,
  }),
);
