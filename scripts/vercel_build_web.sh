#!/usr/bin/env bash
set -euo pipefail

export PATH="/tmp/flutter/bin:$PATH"
export CI="true"
export FLUTTER_ROOT="/tmp/flutter"

flutter gen-l10n
flutter build web --release -t lib/main_web.dart
