#!/usr/bin/env bash
# Regenerates ios/Flutter/Generated.xcconfig with dart defines from dart_defines.json.
# Run manually before Xcode, or rely on the Runner scheme pre-action.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ ! -f dart_defines.json ]]; then
  echo "Missing dart_defines.json — copy dart_defines.json.example and fill in your tokens." >&2
  exit 1
fi

if [[ -f "$ROOT/ios/Flutter/flutter_export_environment.sh" ]]; then
  # shellcheck source=/dev/null
  source "$ROOT/ios/Flutter/flutter_export_environment.sh"
fi
FLUTTER_BIN="${FLUTTER_ROOT:-}/bin/flutter"
if [[ ! -x "$FLUTTER_BIN" ]]; then
  FLUTTER_BIN="$(command -v flutter || true)"
fi
if [[ -z "$FLUTTER_BIN" ]]; then
  echo "flutter not found — add it to PATH or run 'flutter build ios --config-only' from the mobile directory." >&2
  exit 127
fi
"$FLUTTER_BIN" build ios --config-only --dart-define-from-file=dart_defines.json
"$ROOT/scripts/write_app_check_debug_token.sh"
echo "Synced Dart defines into ios/Flutter/Generated.xcconfig"
