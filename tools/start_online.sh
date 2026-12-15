#!/usr/bin/env bash
# Lance le serveur Magic Echo et le met en ligne.
#
#   tools/start_online.sh               # serveur + Tailscale Funnel (adresse fixe)
#   tools/start_online.sh --cloudflare  # tunnel Cloudflare rapide (adresse qui change)
#   tools/start_online.sh --verify      # exige le code de vérification par email
#   tools/start_online.sh --build       # recompile d'abord la version web
#
# Affiche l'adresse à coller dans l'app (et la copie dans le presse-papiers
# Windows). Si le serveur ou le tunnel s'arrête, il est relancé. Ctrl+C arrête
# tout ce que ce script a lancé.
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DART="${DART:-$HOME/development/flutter/bin/dart}"
FLUTTER="${FLUTTER:-$HOME/development/flutter/bin/flutter}"
CLOUDFLARED="${CLOUDFLARED:-$(command -v cloudflared || echo "$HOME/.local/bin/cloudflared")}"
PORT="${PORT:-8080}"
LOGDIR="${TMPDIR:-/tmp}/magicecho"
SERVER_LOG="$LOGDIR/server.log"
TUNNEL_LOG="$LOGDIR/tunnel.log"
URL_FILE="$ROOT/.server-url"

SKIP_VERIFY=1
BUILD=0
TUNNEL=tailscale
TS="${TAILSCALE:-$HOME/.local/bin/tailscale}"
TSD="${TAILSCALED:-$HOME/.local/bin/tailscaled}"
TS_DIR="$HOME/.local/share/tailscale"
TS_SOCK="$TS_DIR/tailscaled.sock"
TS_LOG_FILE=""
[ -x "$TS" ] || TUNNEL=cloudflare
for a in "$@"; do
  case "$a" in
    --verify) SKIP_VERIFY=0 ;;
    --build) BUILD=1 ;;
    --cloudflare) TUNNEL=cloudflare ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "Option inconnue : $a"; exit 1 ;;
  esac
done

mkdir -p "$LOGDIR"
c_gold=$'\e[1;33m'; c_ok=$'\e[1;32m'; c_err=$'\e[1;31m'; c_dim=$'\e[2m'; c_off=$'\e[0m'
say() { echo "${c_dim}[$(date +%H:%M:%S)]${c_off} $*"; }

[ -x "$DART" ] || { echo "${c_err}Dart introuvable : $DART${c_off}"; exit 1; }
if [ "$TUNNEL" = cloudflare ]; then
  [ -x "$CLOUDFLARED" ] || { echo "${c_err}cloudflared introuvable : $CLOUDFLARED${c_off}"; exit 1; }
fi
TS_LOG_FILE="$LOGDIR/tailscaled.log"
TSD_PID=

SERVER_PID=""
TUNNEL_PID=""
cleanup() {
  echo
  say "Arrêt…"
  [ -n "$TUNNEL_PID" ] && kill "$TUNNEL_PID" 2>/dev/null
  # Tailscale keeps running (the fixed address stays reserved); stop it with:
  #   tailscale --socket=$TS_SOCK down
  [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null
  rm -f "$URL_FILE"
  exit 0
}
trap cleanup INT TERM

if [ "$BUILD" = 1 ]; then
  say "Compilation de la version web…"
  (cd "$ROOT/apps/client" && "$FLUTTER" build web --release --web-renderer canvaskit --pwa-strategy=none) || exit 1
fi

server_up() { curl -s -o /dev/null --max-time 2 "http://localhost:$PORT/"; }

start_server() {
  if server_up; then
    say "Un serveur répond déjà sur le port $PORT : je l'utilise."
    SERVER_PID=""
    return
  fi
  local args=(--port="$PORT")
  [ "$SKIP_VERIFY" = 1 ] && args+=(--skip-verify)
  say "Démarrage du serveur (port $PORT$([ "$SKIP_VERIFY" = 1 ] && echo ', sans code email'))…"
  (cd "$ROOT/apps/server" && exec "$DART" run bin/server.dart "${args[@]}") >>"$SERVER_LOG" 2>&1 &
  SERVER_PID=$!
  for _ in $(seq 1 60); do
    server_up && { say "${c_ok}Serveur prêt.${c_off}"; return; }
    kill -0 "$SERVER_PID" 2>/dev/null || break
    sleep 1
  done
  echo "${c_err}Le serveur n'a pas démarré. Journal : $SERVER_LOG${c_off}"
  tail -n 20 "$SERVER_LOG"
  exit 1
}

# Resolves through Cloudflare DNS (the local resolver may cache "not found"
# for a brand new tunnel name for a while).
tunnel_ok() {
  local host="${1#https://}" ip
  ip=$(curl -s --max-time 5 -H 'accept: application/dns-json' \
    "https://1.1.1.1/dns-query?name=$host&type=A" | grep -o '"data":"[0-9.]*"' | head -1 | cut -d'"' -f4)
  [ -n "$ip" ] && curl -s -o /dev/null --max-time 8 --resolve "$host:443:$ip" "https://$host/"
}

start_tunnel() {
  local attempt=0 url=""
  while :; do
    attempt=$((attempt + 1))
    : >"$TUNNEL_LOG"
    say "Ouverture du tunnel Cloudflare (essai $attempt)…"
    "$CLOUDFLARED" tunnel --no-autoupdate --url "http://localhost:$PORT" >>"$TUNNEL_LOG" 2>&1 &
    TUNNEL_PID=$!
    for _ in $(seq 1 40); do
      url=$(grep -o -m1 -E 'https://[a-z0-9]+(-[a-z0-9]+)+\.trycloudflare\.com' "$TUNNEL_LOG")
      [ -n "$url" ] && break
      kill -0 "$TUNNEL_PID" 2>/dev/null || break
      sleep 1
    done
    if [ -n "$url" ]; then
      for _ in $(seq 1 20); do tunnel_ok "$url" && break; sleep 2; done
      TUNNEL_URL="$url"
      return
    fi
    kill "$TUNNEL_PID" 2>/dev/null
    if grep -q "429" "$TUNNEL_LOG"; then
      say "Cloudflare limite les demandes (429), nouvel essai dans 45 s…"
      sleep 45
    else
      say "${c_err}Le tunnel n'a pas démarré${c_off} (journal : $TUNNEL_LOG), nouvel essai dans 10 s…"
      sleep 10
    fi
  done
}

ts() { "$TS" --socket="$TS_SOCK" "$@"; }

# Tailscale Funnel: fixed https://<machine>.<tailnet>.ts.net address.
start_tailscale() {
  if ! ts status --json >/dev/null 2>&1; then
    say "Démarrage de Tailscale…"
    mkdir -p "$TS_DIR"
    "$TSD" --tun=userspace-networking --statedir="$TS_DIR" --socket="$TS_SOCK" >>"$TS_LOG_FILE" 2>&1 &
    TSD_PID=$!
    for _ in $(seq 1 20); do ts status --json >/dev/null 2>&1 && break; sleep 1; done
  fi
  local state
  state=$(ts status --json 2>/dev/null | python3 -c "import sys,json; print(json.load(sys.stdin).get('BackendState',''))" 2>/dev/null)
  if [ "$state" != "Running" ]; then
    echo "${c_gold}Connecte cette machine à ton compte Tailscale :${c_off}"
    ts up --hostname=magicecho --timeout=600s 2>&1 | grep -o "https://login.tailscale.com/[^ ]*" | head -1
  fi
  # Funnel the game port (prints an approval link the first time).
  if ! ts funnel status 2>/dev/null | grep -q "https://"; then
    say "Activation du Funnel sur le port $PORT…"
    ts funnel --bg "$PORT" 2>&1 | sed 's/^/    /'
  fi
  local dns
  dns=$(ts status --json 2>/dev/null | python3 -c "import sys,json; print((json.load(sys.stdin).get('Self') or {}).get('DNSName','').rstrip('.'))" 2>/dev/null)
  TUNNEL_URL="https://$dns"
  for _ in $(seq 1 20); do
    curl -s -o /dev/null --max-time 8 "$TUNNEL_URL/" && break
    sleep 3
  done
  TUNNEL_PID=""
}

announce() {
  echo "$TUNNEL_URL" >"$URL_FILE"
  command -v clip.exe >/dev/null && printf '%s' "$TUNNEL_URL" | clip.exe
  echo
  echo "${c_gold}══════════════════════════════════════════════════════════════${c_off}"
  echo "${c_gold}  MAGIC ECHO EST EN LIGNE${c_off}"
  echo
  echo "  Adresse du serveur :"
  echo "  ${c_ok}$TUNNEL_URL${c_off}"
  command -v clip.exe >/dev/null && echo "  ${c_dim}(déjà copiée dans le presse-papiers)${c_off}"
  echo
  echo "  Version web (navigateur, paysage) : la même adresse."
  echo "  Ctrl+C pour tout arrêter."
  echo "${c_gold}══════════════════════════════════════════════════════════════${c_off}"
  echo
}

start_server
if [ "$TUNNEL" = tailscale ]; then start_tailscale; else start_tunnel; fi
announce

# Watchdog: restart whatever stops.
while :; do
  sleep 5
  if [ -n "$SERVER_PID" ] && ! kill -0 "$SERVER_PID" 2>/dev/null; then
    say "${c_err}Le serveur s'est arrêté${c_off} (voir $SERVER_LOG) : redémarrage."
    start_server
  elif [ -z "$SERVER_PID" ] && ! server_up; then
    say "Le serveur externe ne répond plus : je lance le mien."
    start_server
  fi
  if [ "$TUNNEL" = tailscale ]; then
    if ! ts status --json >/dev/null 2>&1; then
      say "${c_err}Tailscale s'est arrêté : redémarrage (même adresse).${c_off}"
      start_tailscale
    fi
  elif ! kill -0 "$TUNNEL_PID" 2>/dev/null; then
    say "${c_err}Le tunnel s'est arrêté : réouverture (l'adresse va changer).${c_off}"
    start_tunnel
    announce
  fi
done
