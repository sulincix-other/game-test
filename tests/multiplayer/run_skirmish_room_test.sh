#!/usr/bin/env bash
# Real multi-process cross-play transport test for skirmish rooms on the
# dedicated server (WebSocket TCP default; set SKIRMISH_TEST_TRANSPORT=enet to
# verify the optional ENet UDP transport).
#
# Launches a headless dedicated server (scenes/server/dedicated_server.tscn via
# dedicated_server_runner.gd) and three headless client processes
# (skirmish_room_runner.gd) that drive the real DedicatedServerBridge,
# DedicatedRoomClient and SkirmishRoomClient over WebSocket without UI scenes:
#   alpha - creates the room, expands it to map size four, sets seed/teams/
#           nations, adds one AI seat and closes slot 4, readies, enters the
#           match, trains a Worker, receives snapshots/events and the forfeit
#           result.
#   beta  - lists the room, joins slot 2, has a non-host settings request
#           rejected, readies, converges on the authoritative snapshot state,
#           sends forged commands that are rejected, leaves mid-match.
#
# Usage: tests/multiplayer/run_skirmish_room_test.sh [port]
# Env: SKIRMISH_TEST_PORT (default 47870), SKIRMISH_TEST_LOG_DIR,
#      SKIRMISH_TEST_TRANSPORT (websocket default | enet), GODOT_BIN,
#      SKIRMISH_TEST_ADDRESS (default 127.0.0.1).
# Exits 0 only when every process passes and all logs are free of engine errors.
set -u

GODOT_BIN="${GODOT_BIN:-/home/a/test/Godot_v4.8-stable_linux.x86_64}"
PROJECT_DIR="${PROJECT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
PORT="${1:-${SKIRMISH_TEST_PORT:-47870}}"
MAX_ROOMS="${SKIRMISH_TEST_MAX_ROOMS:-3}"
ADDRESS="${SKIRMISH_TEST_ADDRESS:-127.0.0.1}"
TRANSPORT="${SKIRMISH_TEST_TRANSPORT:-${WARS_OF_ZURNA_TRANSPORT:-websocket}}"
case "$TRANSPORT" in
	enet|udp) TRANSPORT="enet" ;;
	*) TRANSPORT="websocket" ;;
esac
LOG_DIR="${SKIRMISH_TEST_LOG_DIR:-$(mktemp -d /tmp/opencode/skirmish_room_test.XXXXXX)}"
SERVER_RUNNER="res://tests/multiplayer/dedicated_server_runner.gd"
CLIENT_RUNNER="res://tests/multiplayer/skirmish_room_runner.gd"
READY_FILE="$LOG_DIR/ready.txt"
SERVER_LOG="$LOG_DIR/server.log"
ALPHA_LOG="$LOG_DIR/alpha.log"
BETA_LOG="$LOG_DIR/beta.log"
GAMMA_LOG="$LOG_DIR/gamma.log"
SERVER_PID=""
ALPHA_PID=""
BETA_PID=""
GAMMA_PID=""

mkdir -p "$LOG_DIR"
rm -f "$READY_FILE"
cleanup() {
	for pid in "$SERVER_PID" "$ALPHA_PID" "$BETA_PID" "$GAMMA_PID"; do
		if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then kill "$pid" 2>/dev/null; fi
	done
}
trap cleanup EXIT

# wait_for_marker_or_exit <log> <marker> <pid> <tries (0.1s each)>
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
# launch_client <role> <log> -> background client, pid stored in LAUNCHED_PID.
launch_client() {
	local role="$1" log="$2"
	WARS_OF_ZURNA_TRANSPORT="$TRANSPORT" "$GODOT_BIN" --headless --path "$PROJECT_DIR" --script "$CLIENT_RUNNER" -- \
		--role="$role" --address="$ADDRESS" --port="$PORT" >"$log" 2>&1 &
	LAUNCHED_PID=$!
}

echo "== Skirmish rooms cross-play transport test ($TRANSPORT) =="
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
echo "ready file: $(tr -d '\n' <"$READY_FILE")"

launch_client alpha "$ALPHA_LOG"
ALPHA_PID="$LAUNCHED_PID"
if ! wait_for_marker_or_exit "$ALPHA_LOG" "MARKER alpha JOINED_ROOM" "$ALPHA_PID" 250; then
	echo "MARKER shell FAIL alpha did not create the room in time"
fi

launch_client beta "$BETA_LOG"
BETA_PID="$LAUNCHED_PID"
launch_client gamma "$GAMMA_LOG"
GAMMA_PID="$LAUNCHED_PID"

# Wait up to 100 seconds for all three clients to finish on their own.
DEADLINE=$((SECONDS + 100))
while [ "$SECONDS" -lt "$DEADLINE" ]; do
	ALPHA_ALIVE=0
	BETA_ALIVE=0
	GAMMA_ALIVE=0
	if [ -n "$ALPHA_PID" ] && kill -0 "$ALPHA_PID" 2>/dev/null; then ALPHA_ALIVE=1; fi
	if [ -n "$BETA_PID" ] && kill -0 "$BETA_PID" 2>/dev/null; then BETA_ALIVE=1; fi
	if [ -n "$GAMMA_PID" ] && kill -0 "$GAMMA_PID" 2>/dev/null; then GAMMA_ALIVE=1; fi
	if [ "$ALPHA_ALIVE" -eq 0 ] && [ "$BETA_ALIVE" -eq 0 ] && [ "$GAMMA_ALIVE" -eq 0 ]; then
		break
	fi
	sleep 0.25
done

ALPHA_EXIT="timeout"
BETA_EXIT="timeout"
GAMMA_EXIT="timeout"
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
if [ -n "$GAMMA_PID" ]; then
	if kill -0 "$GAMMA_PID" 2>/dev/null; then
		kill "$GAMMA_PID" 2>/dev/null
		wait "$GAMMA_PID" 2>/dev/null
	else
		wait "$GAMMA_PID"
		GAMMA_EXIT=$?
	fi
	GAMMA_PID=""
fi

# Give the server a moment to process the last disconnect, then stop it.
sleep 0.3
if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
	kill "$SERVER_PID" 2>/dev/null
	wait "$SERVER_PID" 2>/dev/null
fi
SERVER_PID=""

STATUS=0
for name in server alpha beta gamma; do
	log="$LOG_DIR/$name.log"
	echo ""
	echo "--- $name log ($(basename "$log")) ---"
	cat "$log" 2>/dev/null
done

echo ""
echo "--- summary ---"
echo "alpha exit: $ALPHA_EXIT | beta exit: $BETA_EXIT | gamma exit: $GAMMA_EXIT"

if [ "$ALPHA_EXIT" != "0" ]; then echo "MARKER shell FAIL alpha exit code $ALPHA_EXIT"; STATUS=1; fi
if [ "$BETA_EXIT" != "0" ]; then echo "MARKER shell FAIL beta exit code $BETA_EXIT"; STATUS=1; fi
if [ "$GAMMA_EXIT" != "0" ]; then echo "MARKER shell FAIL gamma exit code $GAMMA_EXIT"; STATUS=1; fi
if ! grep -q "MARKER dedicated_ready port=$PORT max_rooms=$MAX_ROOMS" "$SERVER_LOG"; then
	echo "MARKER shell FAIL server missing dedicated_ready marker"; STATUS=1
fi
if ! grep -q "MARKER dedicated_transport transport=$TRANSPORT" "$SERVER_LOG"; then
	echo "MARKER shell FAIL server did not bind transport $TRANSPORT"; STATUS=1
fi
if [ "$(tr -d '\n' <"$READY_FILE" 2>/dev/null)" != "ready port=$PORT max_rooms=$MAX_ROOMS" ]; then
	echo "MARKER shell FAIL ready file content mismatch"; STATUS=1
fi
for role in alpha beta gamma; do
	if ! grep -q "MARKER result role=$role PASS" "$LOG_DIR/$role.log" 2>/dev/null; then
		echo "MARKER shell FAIL missing $role PASS marker"; STATUS=1
	fi
	if ! grep -q "MARKER $role JOINED_ROOM" "$LOG_DIR/$role.log" 2>/dev/null; then
		echo "MARKER shell FAIL missing $role JOINED_ROOM marker"; STATUS=1
	fi
	if ! grep -q "MARKER $role SETTINGS_APPLIED" "$LOG_DIR/$role.log" 2>/dev/null; then
		echo "MARKER shell FAIL missing $role SETTINGS_APPLIED marker"; STATUS=1
	fi
	if ! grep -q "MARKER $role IN_MATCH" "$LOG_DIR/$role.log" 2>/dev/null; then
		echo "MARKER shell FAIL missing $role IN_MATCH marker"; STATUS=1
	fi
	if ! grep -q "MARKER $role TRANSPORT $TRANSPORT" "$LOG_DIR/$role.log" 2>/dev/null; then
		echo "MARKER shell FAIL $role did not connect over transport $TRANSPORT"; STATUS=1
	fi
done
if ! grep -q "MARKER alpha RESULT winner=1 team=1" "$ALPHA_LOG" 2>/dev/null; then
	echo "MARKER shell FAIL missing alpha RESULT marker"; STATUS=1
fi
if ! grep -q "MARKER beta LEFT" "$BETA_LOG" 2>/dev/null; then
	echo "MARKER shell FAIL missing beta LEFT marker"; STATUS=1
fi
for marker in "MARKER alpha HERO_MOUNTED" "MARKER alpha SYNC " "MARKER beta FOG_HIDDEN" "MARKER beta RECONNECTED" "MARKER beta RATE_LIMITED" "MARKER gamma FOG_HIDDEN" "MARKER gamma RECONNECTED" "MARKER gamma DONE"; do
	log="$ALPHA_LOG"
	case "$marker" in *beta*) log="$BETA_LOG" ;; *gamma*) log="$GAMMA_LOG" ;; esac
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
for name in server alpha beta gamma; do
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
