# Glide Firebase Backend

Cloud Functions proxy for Glide routing and search. Keeps vendor API keys server-side.

**Providers:**
- **TomTom Routing v1** — default traffic-aware driving routes with alternatives (`ROUTING_PROVIDER=tomtom`)
- **HERE Routing v8** — optional debug/comparison routing (`ROUTING_PROVIDER=here`)
- **TomTom Search** — address autocomplete (Poland-biased)
- **OSM (Overpass / prebuilt extract)** — calm-signal enrichment (traffic lights, stops, speed bumps)

**Security (production):**
- Firebase Auth ID tokens (`Authorization: Bearer …`) — anonymous sign-in from the mobile app
- Firebase App Check (`X-Firebase-AppCheck`) — requests must come from your registered app
- Per-user rate limits — 12 route requests/min, 40 autocomplete requests/min
- Tight CORS — browser origins must be on the allowlist

## One-time setup

1. Create a Firebase project at https://console.firebase.google.com (e.g. `glide-commute`).
2. Update `.firebaserc` with your project ID if different.
3. Enable Blaze (pay-as-you-go) billing — required for Cloud Functions + secrets.
4. Install dependencies:

```bash
cd firebase/functions && npm install
```

5. Set API keys:

```bash
cd firebase
firebase login
firebase use glide-commute   # or your project ID
firebase functions:secrets:set HERE_API_KEY
firebase functions:secrets:set TOMTOM_API_KEY
```

6. (Optional) Production OSM extract — faster than live Overpass:

```bash
cd firebase/functions
node scripts/build-osm-extract.js --bbox 50.95,16.85,51.25,17.25 --out osm-pl-signals.json
# Upload to Cloud Storage, then set env vars on deploy:
# OSM_MODE=extract
# OSM_EXTRACT_URL=https://storage.googleapis.com/YOUR_BUCKET/osm-pl-signals.json
```

## Secure the API (required before deploy)

### 1. Enable Anonymous Authentication

Firebase Console → **Build → Authentication → Sign-in method** → enable **Anonymous**.

The mobile app signs in anonymously on launch and sends a short-lived ID token with every API call.

### 2. Enable App Check

Firebase Console → **Build → App Check → Apps** → select your app → **Register**.

| Platform | Provider to register in Console |
|---|---|
| iOS (`com.glide.glideMobile`) | **App Attest** |
| Android | **Play Integrity** |

> **Important:** Registering in Console is required *before* the app can obtain tokens. If you see `App not registered` / `FAILED_PRECONDITION` in logs, this step was skipped.

#### Debug builds (simulator / Xcode)

1. Complete the Console registration above (App Attest for iOS).
2. Run the app from Xcode or `flutter run`.
3. Open the **Xcode debug console** (not the Dart `debugPrint` output). Look for:
   ```
   [Firebase/AppCheck][I-FAA001001] Firebase App Check Debug Token: <UUID>
   ```
4. Firebase Console → App Check → your iOS app → **⋮** → **Manage debug tokens** → paste that UUID.
5. **Stop and re-run** the app (hot restart is not enough).

Without a registered debug token, API calls from debug builds return **401**.

### 3. Confirm environment variables

`firebase/functions/.env` (deployed automatically with the function):

```env
REQUIRE_AUTH=true
REQUIRE_APP_CHECK=true
ALLOWED_ORIGINS=https://glide-commute.web.app,https://glide-commute.firebaseapp.com
ROUTING_PROVIDER=tomtom
```

Set `ROUTING_PROVIDER=here` to use HERE routing for debugging/comparison (requires `HERE_API_KEY` secret). Default is `tomtom`.

To temporarily relax protection (not recommended in production):

```env
REQUIRE_AUTH=false
REQUIRE_APP_CHECK=false
CORS_ALLOW_ALL=true
```

## Deploy

```bash
cd firebase
firebase deploy --only functions,hosting
```

After deploy, verify:

```bash
# Public health check (no auth)
curl https://glide-commute.web.app/api/health

# Protected route — should return 401 without tokens
curl -X POST https://glide-commute.web.app/api/route \
  -H "Content-Type: application/json" \
  -d '{"origin":{"lat":51.1079,"lng":17.0385},"destination":{"lat":51.11,"lng":17.04}}'
```

Expected: `{"error":{"message":"Missing or invalid Authorization header."}}`

### Deploy the mobile app

After the backend is deployed:

```bash
cd mobile
flutter pub get
flutter run   # debug — register App Check debug token first
# or
flutter build ios --release
flutter build apk --release
```

The app default API base is `https://glide-commute.web.app` (see `mobile/lib/config/env.dart`). Override at build time if needed:

```bash
flutter build ios --dart-define=API_BASE=https://glide-commute.web.app
```

## Test

```bash
cd firebase/functions && npm test
```

Authenticated requests require tokens from a real client. Use the mobile app or mint tokens via the Firebase Auth REST API after enabling Anonymous auth.

## Run backend tests

```bash
cd firebase/functions && npm test
```
