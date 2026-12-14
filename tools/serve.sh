#!/usr/bin/env bash
# Builds the web client (optional) and starts the game server on :8080.
#   tools/serve.sh            -> server only
#   tools/serve.sh --web      -> rebuild the web client first
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FLUTTER="${FLUTTER:-$HOME/development/flutter/bin/flutter}"
DART="${DART:-$HOME/development/flutter/bin/dart}"
if [[ "${1:-}" == "--web" ]]; then
  (cd "$ROOT/apps/client" && "$FLUTTER" build web --release --web-renderer canvaskit --pwa-strategy=none)
fi
cd "$ROOT/apps/server"
exec "$DART" run bin/server.dart --port="${PORT:-8080}"
