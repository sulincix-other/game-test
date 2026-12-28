#!/usr/bin/env bash
# Real multi-process cross-play transport E2E for the networked skirmish match
# scene (NET-MATCH): WebSocket TCP by default (WebGL/Android/desktop shared
# transport); set NET_MATCH_TEST_TRANSPORT=enet to verify optional ENet UDP.
#
# Launches a headless dedicated server (tests/multiplayer/dedicated_server_runner.gd)
# and two headless client processes (tests/multiplayer/network_skirmish_match_runner.gd).
# Each client drives the real lobby protocol first (DedicatedRoomClient +
# SkirmishRoomClient), then hands the live room context to the real
# `scenes/match/network_skirmish_match.tscn` scene on the same transport peer:
#   alpha - hosts room-1 (four seats, seed 4242, two teams, fog on, heroes on,
#           territory on, AI slot 3, closed slot 4), moves/gathers its worker,
#           trains via the shared SkirmishHud, mounts its hero, verifies views +
#           interpolation + chunk budget, observes beta's reconnect pause/resume
#           and receives the forfeit victory on the shared rich result overlay.
#   beta  - joins slot 2, verifies fog-hidden enemy absence, forged/duplicate/
#           out-of-rate rejections, abrupt-disconnect reconnect + resume snapshot
#           streaming, then forfeits/leaves.
#
# Usage: tests/multiplayer/run_network_skirmish_match_test.sh [port]
# Env: NET_MATCH_TEST_PORT (default 47891), NET_MATCH_TEST_LOG_DIR,
#      NET_MATCH_TEST_TRANSPORT (websocket default | enet), GODOT_BIN,
#      NET_MATCH_TEST_ADDRESS (default 127.0.0.1).
# Exits 0 only when every process passes and all logs are free of engine errors.
set -u

GODOT_BIN="${GODOT_BIN:-/home/a/test/Godot_v4.8-stable_linux.x86_64}"
PROJECT_DIR="${PROJECT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
PORT="${1:-${NET_MATCH_TEST_PORT:-47891}}"
MAX_ROOMS="${NET_MATCH_TEST_MAX_ROOMS:-3}"
ADDRESS="${NET_MATCH_TEST_ADDRESS:-127.0.0.1}"
TRANSPORT="${NET_MATCH_TEST_TRANSPORT:-${WARS_OF_ZURNA_TRANSPORT:-websocket}}"
case "$TRANSPORT" in
	enet|udp) TRANSPORT="enet" ;;
	*) TRANSPORT="websocket" ;;
esac
LOG_DIR="${NET_MATCH_TEST_LOG_DIR:-$(mktemp -d /tmp/opencode/network_match_test.XXXXXX)}"
SERVER_RUNNER="res://tests/multiplayer/dedicated_server_runner.gd"
CLIENT_RUNNER="res://tests/multiplayer/network_skirmish_match_runner.gd"
READY_FILE="$LOG_DIR/ready.txt"
SERVER_LOG="$LOG_DIR/server.log"
ALPHA_LOG="$LOG_DIR/alpha.log"
BETA_LOG="$LOG_DIR/beta.log"
SERVER_PID=""
ALPHA_PID=""
BETA_PID=""

mkdir -p "$LOG_DIR"
rm -f "$READY_FILE"
cleanup() {
	for pid in "$SERVER_PID" "$ALPHA_PID" "$BETA_PID"; do
		if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then kill "$pid" 2>/dev/null; fi
	done
}
trap cleanup EXIT

wait_for_marker_or_exit() {
	local file="$1" marker="$2" pid="$3" tries="$4"
	for _wait in $(seq 1 "$tries"); do
		if grep -q "$marker" "$file" 2>/dev/null; then return 0; fi
		if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then return 1; fi
		sleep 0.1
	done
	return 1
}

LAUNCHED_PID=""
launch_client() {
	local role="$1" log="$2"
	WARS_OF_ZURNA_TRANSPORT="$TRANSPORT" "$GODOT_BIN" --headless --path "$PROJECT_DIR" --script "$CLIENT_RUNNER" -- \
		--role="$role" --address="$ADDRESS" --port="$PORT" >"$log" 2>&1 &
	LAUNCHED_PID=$!
}

echo "== Network skirmish match cross-play transport E2E ($TRANSPORT) =="
echo "godot: $GODOT_BIN"
echo "project: $PROJECT_DIR"
echo "endpoint: $ADDRESS:$PORT | transport: $TRANSPORT | max_rooms: $MAX_ROOMS"
echo "logs: $LOG_DIR"

"$GODOT_BIN" --headless --path "$PROJECT_DIR" --script "$SERVER_RUNNER" -- \
	--role=server --address="$ADDRESS" --port="$PORT" --max-rooms="$MAX_ROOMS" \
	--transport="$TRANSPORT" --ready-file="$READY_FILE" >"$SERVER_LOG" 2>&1 &
SERVER_PID=$!
if ! wait_for_marker_or_exit "$SERVER_LOG" "MARKER dedicated_ready port=$PORT" "$SERVER_PID" 150; then
	echo "MARKER shell FAIL server did not become ready"
	cat "$SERVER_LOG" 2>/dev/null
	exit 1
fi
if [ ! -f "$READY_FILE" ]; then
	echo "MARKER shell FAIL ready file was not written"
	exit 1
fi

launch_client alpha "$ALPHA_LOG"
ALPHA_PID="$LAUNCHED_PID"
if ! wait_for_marker_or_exit "$ALPHA_LOG" "MARKER alpha JOINED_ROOM" "$ALPHA_PID" 200; then
	echo "MARKER shell FAIL alpha did not create the room in time"
fi

launch_client beta "$BETA_LOG"
BETA_PID="$LAUNCHED_PID"

# Wait up to 110 seconds for both clients to finish on their own.
DEADLINE=$((SECONDS + 110))
while [ "$SECONDS" -lt "$DEADLINE" ]; do
	ALPHA_ALIVE=0
	BETA_ALIVE=0
	if [ -n "$ALPHA_PID" ] && kill -0 "$ALPHA_PID" 2>/dev/null; then ALPHA_ALIVE=1; fi
	if [ -n "$BETA_PID" ] && kill -0 "$BETA_PID" 2>/dev/null; then BETA_ALIVE=1; fi
	if [ "$ALPHA_ALIVE" -eq 0 ] && [ "$BETA_ALIVE" -eq 0 ]; then
		break
	fi
	sleep 0.25
done

ALPHA_EXIT="timeout"
BETA_EXIT="timeout"
if [ -n "$ALPHA_PID" ]; then
	if kill -0 "$ALPHA_PID" 2>/dev/null; then
		kill "$ALPHA_PID" 2>/dev/null
		wait "$ALPHA_PID" 2>/dev/null
	else
		wait "$ALPHA_PID"
		ALPHA_EXIT=$?
	fi
	ALPHA_PID=""
fi
if [ -n "$BETA_PID" ]; then
	if kill -0 "$BETA_PID" 2>/dev/null; then
		kill "$BETA_PID" 2>/dev/null
		wait "$BETA_PID" 2>/dev/null
	else
		wait "$BETA_PID"
		BETA_EXIT=$?
	fi
	BETA_PID=""
fi

sleep 0.3
if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
	kill "$SERVER_PID" 2>/dev/null
	wait "$SERVER_PID" 2>/dev/null
fi
SERVER_PID=""

STATUS=0
for name in server alpha beta; do
	log="$LOG_DIR/$name.log"
	echo ""
	echo "--- $name log ($(basename "$log")) ---"
	cat "$log" 2>/dev/null
done

echo ""
echo "--- summary ---"
echo "alpha exit: $ALPHA_EXIT | beta exit: $BETA_EXIT"

if [ "$ALPHA_EXIT" != "0" ]; then echo "MARKER shell FAIL alpha exit code $ALPHA_EXIT"; STATUS=1; fi
if [ "$BETA_EXIT" != "0" ]; then echo "MARKER shell FAIL beta exit code $BETA_EXIT"; STATUS=1; fi
if ! grep -q "MARKER dedicated_ready port=$PORT max_rooms=$MAX_ROOMS" "$SERVER_LOG"; then
	echo "MARKER shell FAIL server missing dedicated_ready marker"; STATUS=1
fi
if ! grep -q "MARKER dedicated_transport transport=$TRANSPORT" "$SERVER_LOG"; then
	echo "MARKER shell FAIL server did not bind transport $TRANSPORT"; STATUS=1
fi
if [ "$(tr -d '\n' <"$READY_FILE" 2>/dev/null)" != "ready port=$PORT max_rooms=$MAX_ROOMS" ]; then
	echo "MARKER shell FAIL ready file content mismatch"; STATUS=1
fi
for role in alpha beta; do
	if ! grep -q "MARKER result role=$role PASS" "$LOG_DIR/$role.log" 2>/dev/null; then
		echo "MARKER shell FAIL missing $role PASS marker"; STATUS=1
	fi
	if ! grep -q "MARKER $role SCENE_READY " "$LOG_DIR/$role.log" 2>/dev/null; then
		echo "MARKER shell FAIL missing $role SCENE_READY marker"; STATUS=1
	fi
	if ! grep -q "MARKER $role TRANSPORT $TRANSPORT" "$LOG_DIR/$role.log" 2>/dev/null; then
		echo "MARKER shell FAIL $role did not connect over transport $TRANSPORT"; STATUS=1
	fi
done
for marker in "MARKER alpha HERO_MOUNTED" "MARKER alpha SYNC " "MARKER alpha RESULT winner=1 team=1 title=VICTORY" "MARKER beta FOG_HIDDEN" "MARKER beta RATE_LIMITED" "MARKER beta RECONNECTED" "MARKER beta LEFT "; do
	log="$ALPHA_LOG"
	case "$marker" in *beta*) log="$BETA_LOG" ;; esac
	if ! grep -q "$marker" "$log" 2>/dev/null; then
		echo "MARKER shell FAIL missing '$marker' marker"; STATUS=1
	fi
done
ALPHA_STATE="$(grep -m1 '^MARKER alpha STATE ' "$ALPHA_LOG" 2>/dev/null | sed 's/^MARKER alpha STATE //')"
BETA_STATE="$(grep -m1 '^MARKER beta STATE ' "$BETA_LOG" 2>/dev/null | sed 's/^MARKER beta STATE //')"
if [ -z "$ALPHA_STATE" ] || [ "$ALPHA_STATE" != "$BETA_STATE" ]; then
	echo "MARKER shell FAIL client state markers differ: alpha='$ALPHA_STATE' beta='$BETA_STATE'"
	STATUS=1
fi
for name in server alpha beta; do
	log="$LOG_DIR/$name.log"
	if grep -nE "SCRIPT ERROR|ERROR:|Parse Error" "$log" >/dev/null 2>&1; then
		echo "MARKER shell FAIL $name log contains engine/script errors"
		grep -nE "SCRIPT ERROR|ERROR:|Parse Error" "$log"
		STATUS=1
	fi
done

if [ "$STATUS" -eq 0 ]; then
	echo "MARKER shell result PASS"
else
	echo "MARKER shell result FAIL"
fi
exit "$STATUS"
