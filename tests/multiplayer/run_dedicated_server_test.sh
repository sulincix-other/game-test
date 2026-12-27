#!/usr/bin/env bash
# Real multi-process ENet test for the dedicated server and online rooms.
#
# Launches a headless dedicated server (scenes/server/dedicated_server.tscn via
# dedicated_server_runner.gd) and three real client processes that drive the
# actual ServerBrowser + DedicatedDuelClient scenes:
#   alpha - connects, sees an empty list, creates "Alpha's Room", readies, enters
#           duel 1, gets out-of-bounds feedback, moves, loses to beta, readies
#           for a rematch, wins duel 2 by forfeit when beta leaves, returns to
#           the browser lobby, leaves, disconnects and returns to the main menu.
#   beta  - connects, sees room-1, joins, readies, walks up to alpha and attacks
#           until KO, readies for the rematch, leaves mid-rematch, returns to the
#           browser and disconnects.
#   gamma - connects during the match, sees the room list, triggers lobby errors
#           (not_found / room_in_match), creates room-2, leaves, sees room-1
#           remain, disconnects.
#
# Usage: tests/multiplayer/run_dedicated_server_test.sh [port] [max_rooms]
# Env: DEDICATED_TEST_PORT (default 47860), DEDICATED_TEST_LOG_DIR,
#      GODOT_BIN, DEDICATED_TEST_ADDRESS (default 127.0.0.1).
# Exits 0 only when every process passes and all logs are free of engine errors.
set -u

GODOT_BIN="${GODOT_BIN:-/home/a/test/Godot_v4.8-stable_linux.x86_64}"
PROJECT_DIR="${PROJECT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
PORT="${1:-${DEDICATED_TEST_PORT:-47860}}"
MAX_ROOMS="${2:-${DEDICATED_TEST_MAX_ROOMS:-2}}"
ADDRESS="${DEDICATED_TEST_ADDRESS:-127.0.0.1}"
LOG_DIR="${DEDICATED_TEST_LOG_DIR:-$(mktemp -d /tmp/opencode/dedicated_server_test.XXXXXX)}"
RUNNER="res://tests/multiplayer/dedicated_server_runner.gd"
CLIENT_RUNNER="res://tests/multiplayer/dedicated_client_runner.gd"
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
# launch_client <role> <log> -> background client, pid stored in LAUNCHED_PID
# (not a subshell, so `wait <pid>` works in the main shell).
launch_client() {
	local role="$1" log="$2"
	"$GODOT_BIN" --headless --path "$PROJECT_DIR" --script "$CLIENT_RUNNER" -- \
		--role="$role" --address="$ADDRESS" --port="$PORT" >"$log" 2>&1 &
	LAUNCHED_PID=$!
}

echo "== Dedicated server rooms ENet test =="
echo "godot: $GODOT_BIN"
echo "project: $PROJECT_DIR"
echo "endpoint: $ADDRESS:$PORT | max_rooms: $MAX_ROOMS"
echo "logs: $LOG_DIR"

SERVER_ARGS=("--role=server" "--address=$ADDRESS" "--port=$PORT" "--max-rooms=$MAX_ROOMS" "--ready-file=$READY_FILE")
if [ -n "${DEDICATED_TEST_VERBOSE:-}" ]; then SERVER_ARGS+=("--verbose"); fi
"$GODOT_BIN" --headless --path "$PROJECT_DIR" --script "$RUNNER" -- \
	"${SERVER_ARGS[@]}" >"$SERVER_LOG" 2>&1 &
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
	echo "MARKER shell FAIL alpha did not create room-1 in time"
fi

launch_client beta "$BETA_LOG"
BETA_PID="$LAUNCHED_PID"
if ! wait_for_marker_or_exit "$BETA_LOG" "MARKER beta IN_MATCH" "$BETA_PID" 350; then
	echo "MARKER shell FAIL beta did not reach duel 1 in time"
fi

# Gamma runs while room-1 is mid-match (or briefly finished before rematch).
launch_client gamma "$GAMMA_LOG"
GAMMA_PID="$LAUNCHED_PID"
GAMMA_EXIT="timeout"
GAMMA_DEADLINE=$((SECONDS + 40))
while [ "$SECONDS" -lt "$GAMMA_DEADLINE" ]; do
	if ! kill -0 "$GAMMA_PID" 2>/dev/null; then
		wait "$GAMMA_PID"
		GAMMA_EXIT=$?
		GAMMA_PID=""
		break
	fi
	sleep 0.2
done
if [ -n "$GAMMA_PID" ] && kill -0 "$GAMMA_PID" 2>/dev/null; then
	kill "$GAMMA_PID" 2>/dev/null
	wait "$GAMMA_PID" 2>/dev/null
	GAMMA_PID=""
fi

# Wait up to 100 seconds for alpha and beta to finish on their own.
DEADLINE=$((SECONDS + 100))
while [ "$SECONDS" -lt "$DEADLINE" ]; do
	ALPHA_ALIVE=0
	BETA_ALIVE=0
	if kill -0 "$ALPHA_PID" 2>/dev/null; then ALPHA_ALIVE=1; fi
	if kill -0 "$BETA_PID" 2>/dev/null; then BETA_ALIVE=1; fi
	if [ "$ALPHA_ALIVE" -eq 0 ] && [ "$BETA_ALIVE" -eq 0 ]; then
		break
	fi
	sleep 0.25
done

ALPHA_EXIT="timeout"
BETA_EXIT="timeout"
if kill -0 "$ALPHA_PID" 2>/dev/null; then
	kill "$ALPHA_PID" 2>/dev/null
	wait "$ALPHA_PID" 2>/dev/null
else
	wait "$ALPHA_PID"
	ALPHA_EXIT=$?
fi
if kill -0 "$BETA_PID" 2>/dev/null; then
	kill "$BETA_PID" 2>/dev/null
	wait "$BETA_PID" 2>/dev/null
else
	wait "$BETA_PID"
	BETA_EXIT=$?
fi
ALPHA_PID=""
BETA_PID=""

# Give the server a moment to process the last disconnects, then stop it.
sleep 0.3
if kill -0 "$SERVER_PID" 2>/dev/null; then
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
if [ "$(tr -d '\n' <"$READY_FILE" 2>/dev/null)" != "ready port=$PORT max_rooms=$MAX_ROOMS" ]; then
	echo "MARKER shell FAIL ready file content mismatch"; STATUS=1
fi
for role in alpha beta gamma; do
	if ! grep -q "MARKER result role=$role PASS" "$LOG_DIR/$role.log" 2>/dev/null; then
		echo "MARKER shell FAIL missing $role PASS marker"; STATUS=1
	fi
done
if ! grep -q "MARKER alpha IN_MATCH" "$ALPHA_LOG" || ! grep -q "MARKER beta FIRST_HIT" "$BETA_LOG"; then
	echo "MARKER shell FAIL missing duel progress markers"; STATUS=1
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
