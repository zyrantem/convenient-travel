#!/usr/bin/env bash
# Writes ios/Flutter/AppCheckDebugToken.xcconfig from APP_CHECK_DEBUG_TOKEN in dart_defines.json.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEFINES_FILE="$ROOT/dart_defines.json"
OUTPUT_FILE="$ROOT/ios/Flutter/AppCheckDebugToken.xcconfig"

if [[ ! -f "$DEFINES_FILE" ]]; then
  rm -f "$OUTPUT_FILE"
  exit 0
fi

TOKEN="$(
  /usr/bin/python3 - <<'PY' "$DEFINES_FILE"
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    data = json.load(handle)

print(str(data.get("APP_CHECK_DEBUG_TOKEN", "")).strip())
PY
)"

if [[ -z "$TOKEN" ]]; then
  rm -f "$OUTPUT_FILE"
  exit 0
fi

printf 'APP_CHECK_DEBUG_TOKEN=%s\n' "$TOKEN" > "$OUTPUT_FILE"
