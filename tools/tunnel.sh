#!/usr/bin/env bash
# Exposes the local game server to the Internet through Cloudflare.
#
#   tools/tunnel.sh                 quick tunnel: random https://xxx.trycloudflare.com
#                                   (changes at every launch, no account needed)
#   TUNNEL=magicecho tools/tunnel.sh
#                                   named tunnel: fixed address on your own domain
#                                   (one-time setup, see README)
#
# The server must be running (tools/serve.sh) on localhost:${PORT:-8080}.
set -euo pipefail
CF="${CLOUDFLARED:-$(command -v cloudflared || echo "$HOME/.local/bin/cloudflared")}"
PORT="${PORT:-8080}"
if ! curl -fs -o /dev/null "http://localhost:$PORT/health" && ! curl -fs -o /dev/null "http://localhost:$PORT/"; then
  echo "Le serveur ne répond pas sur localhost:$PORT. Lance d'abord tools/serve.sh" >&2
  exit 1
fi
if [[ -n "${TUNNEL:-}" ]]; then
  exec "$CF" tunnel run "$TUNNEL"
fi
echo "Tunnel rapide : l'adresse https://....trycloudflare.com s'affiche ci-dessous."
echo "Entre-la dans le jeu : Accueil > SERVEUR."
exec "$CF" tunnel --no-autoupdate --url "http://localhost:$PORT"
