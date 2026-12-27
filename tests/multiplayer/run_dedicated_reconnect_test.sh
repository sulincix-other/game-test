#!/usr/bin/env bash
# Real multi-process ENet test for pause-on-disconnect + reconnect + AI takeover.
#
# Launches a headless dedicated server with --reconnect-timeout=6 and two real
# client processes driving the actual ServerBrowser + DedicatedDuelClient scenes:
#   alpha - creates room-1, enters the duel and stays connected. Observes the
#           pause overlay + frozen simulation when beta drops, resume when beta
#           auto-reconnects, a second pause, the AI takeover notice when the
#           grace expires, the AI hero chasing/damaging alpha, and the notice
#           auto-hiding.
#   beta  - joins room-1, drops its ENet peer abruptly, auto-reconnects and
#           resumes the same slot, drops again and stays down past the 6 s
#           grace, then reconnects and attempts a late resume that the server
#           rejects with reconnect_expired.
#
# Usage: tests/multiplayer/run_dedicated_reconnect_test.sh [port]
# Env: DEDICATED_RECONNECT_TEST_PORT (or DEDICATED_TEST_PORT, default 47862),
#      DEDICATED_RECONNECT_LOG_DIR (or DEDICATED_TEST_LOG_DIR),
#      GODOT_BIN, DEDICATED_TEST_ADDRESS (default 127.0.0.1).
# Exits 0 only when every process passes and all logs are free of engine errors.
set -u

GODOT_BIN="${GODOT_BIN:-/home/a/test/Godot_v4.8-stable_linux.x86_64}"
PROJECT_DIR="${PROJECT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
PORT="${1:-${DEDICATED_RECONNECT_TEST_PORT:-${DEDICATED_TEST_PORT:-47862}}}"
ADDRESS="${DEDICATED_TEST_ADDRESS:-127.0.0.1}"
LOG_DIR="${DEDICATED_RECONNECT_LOG_DIR:-${DEDICATED_TEST_LOG_DIR:-$(mktemp -d /tmp/opencode/dedicated_reconnect_test.XXXXXX)}}"
RUNNER="res://tests/multiplayer/dedicated_reconnect_runner.gd"
GRACE_SECONDS=6
SERVER_LOG="$LOG_DIR/server.log"
ALPHA_LOG="$LOG_DIR/alpha.log"
BETA_LOG="$LOG_DIR/beta.log"
SERVER_PID=""
ALPHA_PID=""
BETA_PID=""

mkdir -p "$LOG_DIR"
cleanup() {
	for pid in "$SERVER_PID" "$ALPHA_PID" "$BETA_PID"; do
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
	"$GODOT_BIN" --headless --path "$PROJECT_DIR" --script "$RUNNER" -- \
		--role="$role" --address="$ADDRESS" --port="$PORT" >"$log" 2>&1 &
	LAUNCHED_PID=$!
}

echo "== Dedicated server reconnect ENet test =="
echo "godot: $GODOT_BIN"
echo "project: $PROJECT_DIR"
echo "endpoint: $ADDRESS:$PORT | grace: ${GRACE_SECONDS}s"
echo "logs: $LOG_DIR"

SERVER_ARGS=("--role=server" "--address=$ADDRESS" "--port=$PORT" "--max-rooms=1" "--reconnect-timeout=$GRACE_SECONDS")
if [ -n "${DEDICATED_TEST_VERBOSE:-}" ]; then SERVER_ARGS+=("--verbose"); fi
"$GODOT_BIN" --headless --path "$PROJECT_DIR" --script "$RUNNER" -- \
	"${SERVER_ARGS[@]}" >"$SERVER_LOG" 2>&1 &
SERVER_PID=$!
if ! wait_for_marker_or_exit "$SERVER_LOG" "MARKER dedicated_ready port=$PORT" "$SERVER_PID" 150; then
	echo "MARKER shell FAIL server did not become ready"
	cat "$SERVER_LOG" 2>/dev/null
	exit 1
fi
if ! grep -q "MARKER dedicated_ready port=$PORT max_rooms=1 grace=${GRACE_SECONDS}.0" "$SERVER_LOG"; then
	echo "MARKER shell FAIL server did not apply --reconnect-timeout=$GRACE_SECONDS"
	cat "$SERVER_LOG" 2>/dev/null
	exit 1
fi
echo "server ready: $(grep 'MARKER dedicated_ready' "$SERVER_LOG")"

launch_client alpha "$ALPHA_LOG"
ALPHA_PID="$LAUNCHED_PID"
if ! wait_for_marker_or_exit "$ALPHA_LOG" "MARKER alpha JOINED_ROOM" "$ALPHA_PID" 250; then
	echo "MARKER shell FAIL alpha did not create room-1 in time"
fi

launch_client beta "$BETA_LOG"
BETA_PID="$LAUNCHED_PID"
if ! wait_for_marker_or_exit "$BETA_LOG" "MARKER beta IN_MATCH" "$BETA_PID" 350; then
	echo "MARKER shell FAIL beta did not reach the duel in time"
fi

# Wait up to 80 seconds for alpha and beta to finish on their own.
DEADLINE=$((SECONDS + 80))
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

sleep 0.3
if kill -0 "$SERVER_PID" 2>/dev/null; then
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
for role in alpha beta; do
	if ! grep -q "MARKER result role=$role PASS" "$LOG_DIR/$role.log" 2>/dev/null; then
		echo "MARKER shell FAIL missing $role PASS marker"; STATUS=1
	fi
done
for marker in "MARKER alpha PAUSED" "MARKER alpha RESUMED" "MARKER alpha PAUSED_AGAIN" "MARKER alpha AI_TAKEOVER" "MARKER alpha AI_ACTS"; do
	if ! grep -q "$marker" "$ALPHA_LOG" 2>/dev/null; then
		echo "MARKER shell FAIL missing marker: $marker"; STATUS=1
	fi
done
for marker in "MARKER beta SELF_RECONNECT" "MARKER beta RESUMED" "MARKER beta STAYING_DOWN" "MARKER beta LATE_REJECTED"; do
	if ! grep -q "$marker" "$BETA_LOG" 2>/dev/null; then
		echo "MARKER shell FAIL missing marker: $marker"; STATUS=1
	fi
done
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
