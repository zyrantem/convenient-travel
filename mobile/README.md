# Glide - Flutter iOS App

Native Flutter port of the Glide calm-commute navigator. Uses Firebase Cloud Functions for HERE routing, TomTom search, and OSM calm-signals.

## Prerequisites

- Flutter 3.35+ and Xcode
- Apple Developer Program membership (for TestFlight)
- Firebase project with Blaze billing
- HERE + TomTom API keys stored in Firebase Secrets (server-side only)

---

## 1. Deploy Firebase backend

```bash
cd firebase/functions && npm install
cd ..
firebase login
firebase use glide-commute   # or your project ID - update .firebaserc
firebase functions:secrets:set HERE_API_KEY
firebase functions:secrets:set TOMTOM_API_KEY
firebase deploy --only functions,hosting
```

Note your deployed URL, e.g. `https://glide-commute.web.app`.

Test:

```bash
curl https://YOUR-PROJECT.web.app/api/health
```

See [firebase/README.md](../firebase/README.md) for details.

---

## 2. Configure the Flutter app

### Firebase client config (required, not in git)

Firebase API keys and platform config files are gitignored. Generate them locally:

```bash
cd mobile
dart pub global activate flutterfire_cli
flutterfire configure --project=glide-commute   # or your Firebase project ID
```

This creates `lib/firebase_options.dart`, `ios/Runner/GoogleService-Info.plist`, `android/app/google-services.json`, and the macOS plist. See `*.example` files if you prefer to copy placeholders manually.

Map tiles use Carto/OSM via `flutter_map` — no Google Maps SDK key required.

Navigation uses the **Mapbox Maps SDK** when a public token (`pk.*`) is present at **build time**. Without it, navigation falls back to `flutter_map` (no 3rd-person camera).

### Local secrets file (recommended)

Copy the example and fill in your values:

```bash
cd mobile
cp dart_defines.json.example dart_defines.json
# edit dart_defines.json — add MAPBOX_ACCESS_TOKEN and API_BASE
```

`dart_defines.json` is gitignored. It is read at compile time (not runtime).

| Key | Purpose |
|-----|---------|
| `MAPBOX_ACCESS_TOKEN` | Mapbox public token for the driving map |
| `API_BASE` | Firebase hosting URL (default: `https://glide-commute.web.app`) |

---

## 3. Run on a connected iPhone

### Option A — Flutter CLI

```bash
cd mobile
flutter pub get
flutter devices
flutter run --dart-define-from-file=dart_defines.json
```

### Option B — Xcode ▶ Run (cable-connected phone)

1. Create `dart_defines.json` as above (one-time)
2. Open `ios/Runner.xcworkspace` in Xcode
3. Press **Run**

The Runner scheme runs a pre-build step that syncs `dart_defines.json` into `ios/Flutter/Generated.xcconfig` before each build. If the Mapbox map is missing after a Run, run `./scripts/sync_ios_config.sh` once manually, then rebuild.

First run: trust the developer cert on iPhone → **Settings → General → VPN & Device Management**.

---

## 4. TestFlight - end to end

### A. App Store Connect (one-time)

1. Open [App Store Connect](https://appstoreconnect.apple.com)
2. **Apps → + → New App**
   - Platform: **iOS**
   - Name: **Glide**
   - Bundle ID: **com.glide.glideMobile** (create in [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/identifiers/list) if needed)
   - SKU: `glide-mobile-001`
3. **App Information** → Category: **Navigation**
4. For external testers later: add a privacy policy URL

### B. Xcode signing

**Before archiving**, complete these in your Apple Developer account:

1. Sign in at [developer.apple.com](https://developer.apple.com) and **accept the latest Program License Agreement** (required; archive fails with "PLA Update available" until you do)
2. **Identifiers → + → App IDs** → register `com.glide.glideMobile` (explicit App ID)
3. In App Store Connect, create the app with the same bundle ID

Then in Xcode:

1. Open `ios/Runner.xcworkspace` in Xcode
2. Select **Runner** target → **Signing & Capabilities**
3. Team: your Apple Developer team
4. Bundle Identifier: `com.glide.glideMobile`
5. Enable **Automatically manage signing**

### C. Build and upload

**Option 1 - Xcode (recommended first time)**

1. Select destination: **Any iOS Device (arm64)**
2. **Product → Archive**
3. **Organizer → Distribute App → App Store Connect → Upload**

**Option 2 - Flutter CLI**

```bash
cd mobile
flutter build ipa --release \
  --dart-define-from-file=dart_defines.json \
  --export-options-plist=ios/ExportOptions.plist
```

If you archive from **Xcode** instead, the same pre-build sync applies — keep `dart_defines.json` on the machine that archives.

Upload `build/ios/ipa/glide_mobile.ipa` via Xcode Organizer or Transporter.

### D. TestFlight setup

1. App Store Connect → **Glide → TestFlight**
2. Wait 5–30 minutes for processing
3. Answer **Export Compliance**: typically **No** (HTTPS only, no custom encryption)
4. **Internal Testing**:
   - Create a group → add build → add testers by Apple ID email
   - Testers install the **TestFlight** app, accept invite, install Glide
5. **External Testing** (optional):
   - Requires Beta App Review (~24–48h)
   - Add test notes: GPS navigation app, location used during active drive

### E. Subsequent builds

Increment build number in `pubspec.yaml`:

```yaml
version: 1.0.0+2   # +2 is the build number
```

Re-archive and upload. TestFlight notifies testers automatically.

---

## Project structure

```
mobile/lib/
├── main.dart / app.dart       # Entry + screen router
├── config/env.dart            # API_BASE, MAPS_API_KEY
├── core/                      # Route scoring, nav engine, geo
├── services/                  # API client, storage, geolocation
├── state/                     # AppState, live navigation, reroute
├── screens/                   # 7 screens (onboarding → settings)
└── widgets/                   # Gauge, flow profile, map, UI kit
```

---

## Troubleshooting

| Issue | Fix |
|-------|-----|
| Routes fail / health check fails | Deploy Firebase backend; set `API_BASE` to your `.web.app` URL |
| Blank map | Check network; Carto tiles require internet |
| Mapbox nav map missing (flutter_map fallback) | Add `MAPBOX_ACCESS_TOKEN` to `dart_defines.json`; rebuild or re-archive |
| Location denied | Settings → Glide → Location → While Using |
| Archive fails signing | Open Xcode, select team, ensure bundle ID matches App Store Connect |
| Firebase cold start slow | First request after idle may take 2-5s; normal on free tier |
