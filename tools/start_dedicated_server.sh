#!/usr/bin/env bash
# Launches the headless Wars of Zurna dedicated server scene.
#
# Usage: tools/start_dedicated_server.sh [port] [max_rooms]
# Env overrides:
#   GODOT_BIN   Godot 4.8 binary (default /home/a/test/Godot_v4.8-stable_linux.x86_64)
#   READY_FILE  publish `ready port=<p> max_rooms=<n>` atomically after bind
#   SERVER_NAME display name shown in the server browser
#   DEDICATED_SERVER_TRANSPORT  websocket (default, TCP) | enet (optional, UDP)
#   WARS_OF_ZURNA_TRANSPORT     same value if DEDICATED_SERVER_TRANSPORT is unset
#   WARS_OF_ZURNA_SERVER_PASSWORD optional shared join password (empty = open LAN)
#   WARS_OF_ZURNA_AUDIT_FILE    optional persistent sanitized audit log path
#   PROJECT_DIR project root (defaults to the parent of this script's folder)
set -euo pipefail

GODOT_BIN="${GODOT_BIN:-/home/a/test/Godot_v4.8-stable_linux.x86_64}"
PROJECT_DIR="${PROJECT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
PORT="${1:-${DEDICATED_SERVER_PORT:-7000}}"
MAX_ROOMS="${2:-${DEDICATED_SERVER_MAX_ROOMS:-16}}"

ARGS=("--port=$PORT" "--max-rooms=$MAX_ROOMS")
if [ -n "${READY_FILE:-}" ]; then
	ARGS+=("--ready-file=$READY_FILE")
fi
if [ -n "${SERVER_NAME:-}" ]; then
	ARGS+=("--server-name=$SERVER_NAME")
fi
if [ -n "${DEDICATED_SERVER_VERBOSE:-}" ]; then
	ARGS+=("--verbose")
fi
TRANSPORT_CHOICE="${DEDICATED_SERVER_TRANSPORT:-${WARS_OF_ZURNA_TRANSPORT:-}}"
if [ -n "$TRANSPORT_CHOICE" ]; then
	ARGS+=("--transport=$TRANSPORT_CHOICE")
fi

exec "$GODOT_BIN" --headless --path "$PROJECT_DIR" \
	res://scenes/server/dedicated_server.tscn -- "${ARGS[@]}"
