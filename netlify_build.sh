#!/usr/bin/env bash
# Netlify build: install Flutter, build the web app into build/web.
# If anything in the Flutter build fails, deploy the prebuilt copy in
# prebuilt_web/ instead so the site never goes down.
#
# Optional Netlify environment variables (Site configuration > Environment variables):
#   COACH_URL          URL of the deployed coach_server, only needed for a coach hosted
#                      outside this site (without it, the app uses the site's own
#                      coach at /api/coach once ANTHROPIC_API_KEY is set)
#   COACH_ACCESS_CODE  the access code set on coach_server, if any
#   USE_PREBUILT=1     skip the Flutter build and deploy prebuilt_web/ directly
set -uo pipefail

FLUTTER_VERSION="${FLUTTER_VERSION:-3.47.8}"
FLUTTER_DIR="${NETLIFY_CACHE_DIR:-$HOME/.cache}/flutter-$FLUTTER_VERSION"

use_prebuilt() {
  echo "==> $1"
  echo "==> Deploying the prebuilt web app from prebuilt_web/"
  rm -rf build/web && mkdir -p build && cp -R prebuilt_web build/web
  exit 0
}

[ "${USE_PREBUILT:-}" = "1" ] && use_prebuilt "USE_PREBUILT=1 is set"

if [ ! -x "$FLUTTER_DIR/bin/flutter" ]; then
  echo "==> Installing Flutter $FLUTTER_VERSION"
  rm -rf "$FLUTTER_DIR" && mkdir -p "$FLUTTER_DIR"
  curl -fsSL "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
    | tar -xJ -C "$FLUTTER_DIR" --strip-components=1 \
    || use_prebuilt "Could not download Flutter"
fi
export PATH="$FLUTTER_DIR/bin:$PATH"
git config --global --add safe.directory "$FLUTTER_DIR" || true

flutter config --no-analytics >/dev/null 2>&1 || true
flutter --version || use_prebuilt "Flutter did not start"
flutter pub get || use_prebuilt "flutter pub get failed"

DEFINES=()
[ -n "${COACH_URL:-}" ] && DEFINES+=("--dart-define=COACH_URL=$COACH_URL")
[ -n "${COACH_ACCESS_CODE:-}" ] && DEFINES+=("--dart-define=COACH_ACCESS_CODE=$COACH_ACCESS_CODE")

flutter build web --release --no-web-resources-cdn "${DEFINES[@]}" \
  || use_prebuilt "flutter build web failed"
echo "==> Built build/web with Flutter $FLUTTER_VERSION"
