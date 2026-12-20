#!/usr/bin/env bash
# Build the production Android APK for TripThread.
# Usage:
#   ./scripts/distribute_apk.sh
#   ./scripts/distribute_apk.sh --distribute
#
# The default only builds. --distribute uploads with the Firebase CLI when
# FIREBASE_APP_ID is set. MAPBOX_ACCESS_TOKEN and GOOGLE_CLIENT_ID must already
# be in mobile/.env. This script points the build at https://tripthrd.com.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MOBILE_DIR="$(dirname "$SCRIPT_DIR")"
ENV_FILE="$MOBILE_DIR/.env"
NOTES_FILE="$MOBILE_DIR/release_notes/1.0.0.txt"
DIST_DIR="$MOBILE_DIR/dist"
DISTRIBUTE=0

if [[ "${1:-}" == "--distribute" ]]; then
  DISTRIBUTE=1
fi

if [[ ! -f "$ENV_FILE" ]]; then
  echo "mobile/.env is missing. Copy .env.example and fill MAPBOX_ACCESS_TOKEN and GOOGLE_CLIENT_ID."
  exit 1
fi

update_env_var() {
  local key="$1"
  local value="$2"
  if grep -q "^${key}=" "$ENV_FILE"; then
    sed -i.bak "s|^${key}=.*|${key}=${value}|" "$ENV_FILE"
    rm -f "${ENV_FILE}.bak"
  else
    echo "${key}=${value}" >> "$ENV_FILE"
  fi
}

require_env() {
  local key="$1"
  local value
  value="$(grep -E "^${key}=" "$ENV_FILE" | tail -n 1 | cut -d= -f2-)"
  if [[ -z "$value" || "$value" == your-* ]]; then
    echo "$key is empty in mobile/.env"
    exit 1
  fi
}

update_env_var "API_BASE_URL" "https://tripthrd.com/api"
update_env_var "SHARE_LINK_BASE_URL" "https://tripthrd.com"
update_env_var "ENVIRONMENT" "production"
require_env "MAPBOX_ACCESS_TOKEN"
require_env "GOOGLE_CLIENT_ID"

if [[ ! -f "$MOBILE_DIR/android/key.properties" ]]; then
  echo "mobile/android/key.properties is missing. Copy it and the keystore from whoever holds the release key."
  echo "An APK signed with a debug key cannot update the app testers already have."
  exit 1
fi

VERSION="$(grep -E '^version:' "$MOBILE_DIR/pubspec.yaml" | awk '{print $2}')"
VERSION_NAME="${VERSION%%+*}"
VERSION_CODE="${VERSION##*+}"
APK_NAME="tripthrd-${VERSION_NAME}-${VERSION_CODE}.apk"

cd "$MOBILE_DIR"
if [[ ! -f "$MOBILE_DIR/android/app/google-services.json" ]]; then
  echo "google-services.json is not in mobile/android/app. The APK will still build."
fi

# permission_handler_android 14 compiles against API 37. The SDK publishes that
# platform as android-37.0, while Gradle looks for android-37.
SDK_ROOT="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [[ -z "$SDK_ROOT" && -d "$HOME/Library/Android/sdk" ]]; then
  SDK_ROOT="$HOME/Library/Android/sdk"
fi
if [[ -z "$SDK_ROOT" && -d "$HOME/Android/Sdk" ]]; then
  SDK_ROOT="$HOME/Android/Sdk"
fi
if [[ -n "$SDK_ROOT" && ! -d "$SDK_ROOT/platforms/android-37.0" && ! -e "$SDK_ROOT/platforms/android-37" ]]; then
  SDKMANAGER=""
  for candidate in \
    "$SDK_ROOT/cmdline-tools/latest/bin/sdkmanager" \
    "$SDK_ROOT/cmdline-tools/bin/sdkmanager" \
    "$SDK_ROOT/tools/bin/sdkmanager"; do
    if [[ -x "$candidate" ]]; then
      SDKMANAGER="$candidate"
      break
    fi
  done
  if [[ -z "$SDKMANAGER" ]]; then
    echo "Android SDK platform 37 is missing, and sdkmanager was not found under $SDK_ROOT."
    echo "Install Android SDK Platform 37.0, then rerun this script."
    exit 1
  fi
  echo "Installing Android SDK platform 37.0"
  # sdkmanager closes stdin when it finishes. That makes yes exit from SIGPIPE,
  # and pipefail would treat a successful install as a failed script.
  set +o pipefail
  yes | "$SDKMANAGER" "platforms;android-37.0"
  sdk_status=${PIPESTATUS[1]}
  set -o pipefail
  if [[ "$sdk_status" -ne 0 ]]; then
    echo "sdkmanager could not install platforms;android-37.0"
    exit 1
  fi
fi
if [[ -n "$SDK_ROOT" && -d "$SDK_ROOT/platforms/android-37.0" && ! -e "$SDK_ROOT/platforms/android-37" ]]; then
  cp -a "$SDK_ROOT/platforms/android-37.0" "$SDK_ROOT/platforms/android-37"
  python3 - "$SDK_ROOT/platforms/android-37" <<'PY'
from pathlib import Path
import sys
root = Path(sys.argv[1])
pkg = root / "package.xml"
if pkg.exists():
    text = pkg.read_text()
    text = text.replace('path="platforms;android-37.0"', 'path="platforms;android-37"')
    text = text.replace("<api-level>37.0</api-level>", "<api-level>37</api-level>")
    pkg.write_text(text)
props = root / "source.properties"
if props.exists():
    props.write_text(props.read_text().replace("AndroidVersion.ApiLevel=37.0", "AndroidVersion.ApiLevel=37"))
PY
  echo "Registered Android SDK platform android-37 from android-37.0"
fi
if [[ -n "$SDK_ROOT" && ! -e "$SDK_ROOT/platforms/android-37" && ! -d "$SDK_ROOT/platforms/android-37.0" ]]; then
  echo "Android SDK platform 37 is still missing under $SDK_ROOT."
  exit 1
fi

sh "$SCRIPT_DIR/linux_mapbox_pub_get.sh"
flutter build apk --release \
  --dart-define=API_BASE_URL=https://tripthrd.com/api \
  --dart-define=SHARE_LINK_BASE_URL=https://tripthrd.com \
  --dart-define=ENVIRONMENT=production

mkdir -p "$DIST_DIR"
cp "$MOBILE_DIR/build/app/outputs/flutter-apk/app-release.apk" "$DIST_DIR/$APK_NAME"
cp "$NOTES_FILE" "$DIST_DIR/release-notes-${VERSION_NAME}.txt"

echo "APK: $DIST_DIR/$APK_NAME"
echo "Release notes: $DIST_DIR/release-notes-${VERSION_NAME}.txt"
echo "API: https://tripthrd.com/api"
echo "Web: https://app.tripthrd.com"
echo "Share links: https://tripthrd.com/share"

if [[ "$DISTRIBUTE" -eq 1 ]]; then
  if [[ -z "${FIREBASE_APP_ID:-}" ]]; then
    echo "Set FIREBASE_APP_ID to the Android app id from Firebase, then rerun with --distribute."
    exit 1
  fi
  if ! command -v firebase >/dev/null 2>&1; then
    echo "Install the Firebase CLI and sign in, then rerun with --distribute."
    exit 1
  fi
  GROUP_ARGS=()
  if [[ -n "${FIREBASE_TESTER_GROUP:-}" ]]; then
    GROUP_ARGS=(--groups "$FIREBASE_TESTER_GROUP")
  fi
  firebase appdistribution:distribute "$DIST_DIR/$APK_NAME" \
    --app "$FIREBASE_APP_ID" \
    --release-notes-file "$DIST_DIR/release-notes-${VERSION_NAME}.txt" \
    "${GROUP_ARGS[@]}"
fi
