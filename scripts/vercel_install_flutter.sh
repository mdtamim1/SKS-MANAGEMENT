#!/usr/bin/env bash
set -euo pipefail

FLUTTER_VERSION="3.50.3"
FLUTTER_DIR="/tmp/flutter"

if [ ! -x "$FLUTTER_DIR/bin/flutter" ]; then
  echo "Installing Flutter $FLUTTER_VERSION SDK for Web build..."
  rm -rf "$FLUTTER_DIR"
  git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$FLUTTER_DIR"
fi

export PATH="$FLUTTER_DIR/bin:$PATH"
export CI="true"
export FLUTTER_ROOT="$FLUTTER_DIR"

git config --global --add safe.directory "$FLUTTER_DIR" || true
flutter config --no-analytics >/dev/null 2>&1 || true
flutter precache --web
flutter pub get
