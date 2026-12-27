#!/usr/bin/env bash
# Real multi-process ENet test for server-authoritative team/global chat.
#
# Launches a headless dedicated server (scenes/server/dedicated_server.tscn via
# dedicated_server_runner.gd) and two real client processes (chat_runner.gd)
# that drive the actual ServerBrowser + DedicatedDuelClient scenes:
#   alpha - creates "Chat Room", sees join system lines, sends through the lobby
#           card, sends a raw control-char payload and a 200-char payload through
#           the bridge (server sanitizes / truncates to 160), triggers the rate
#           limit (notice shown, line never stored), waits out the cooldown,
#           receives beta's reply, readies into the duel, opens chat with Enter,
#           chats in-match, sees the forfeit result, returns to the lobby and
#           verifies the filtered history resync (submit_chat_history).
#   beta  - joins room-1, sees both join lines, receives alpha's sanitized /
#           truncated / cooldown messages and never the rate-limited one, replies
#           through the lobby card, enters the duel, sees the unread badge on the
#           closed panel, opens via Enter (clears unread), replies "well played"
#           and leaves mid-match to trigger the forfeit.
#
# Usage: tests/multiplayer/run_chat_network_test.sh [port]
# Env: CHAT_TEST_PORT (default 47880), CHAT_TEST_LOG_DIR,
#      GODOT_BIN, CHAT_TEST_ADDRESS (default 127.0.0.1).
# Exits 0 only when both clients pass and all logs are free of engine errors.
set -u

GODOT_BIN="${GODOT_BIN:-/home/a/test/Godot_v4.8-stable_linux.x86_64}"
PROJECT_DIR="${PROJECT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
PORT="${1:-${CHAT_TEST_PORT:-47880}}"
MAX_ROOMS="${CHAT_TEST_MAX_ROOMS:-2}"
ADDRESS="${CHAT_TEST_ADDRESS:-127.0.0.1}"
LOG_DIR="${CHAT_TEST_LOG_DIR:-$(mktemp -d /tmp/opencode/chat_network_test.XXXXXX)}"
SERVER_RUNNER="res://tests/multiplayer/dedicated_server_runner.gd"
CLIENT_RUNNER="res://tests/multiplayer/chat_runner.gd"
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

echo "== Dedicated server chat ENet test =="
echo "godot: $GODOT_BIN"
echo "project: $PROJECT_DIR"
echo "endpoint: $ADDRESS:$PORT"
echo "logs: $LOG_DIR"

SERVER_ARGS=("--role=server" "--address=$ADDRESS" "--port=$PORT" "--max-rooms=$MAX_ROOMS" "--ready-file=$READY_FILE")
if [ -n "${CHAT_TEST_VERBOSE:-}" ]; then SERVER_ARGS+=("--verbose"); fi
"$GODOT_BIN" --headless --path "$PROJECT_DIR" --script "$SERVER_RUNNER" -- \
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

"$GODOT_BIN" --headless --path "$PROJECT_DIR" --script "$CLIENT_RUNNER" -- \
	--role=alpha --address="$ADDRESS" --port="$PORT" >"$ALPHA_LOG" 2>&1 &
ALPHA_PID=$!
if ! wait_for_marker_or_exit "$ALPHA_LOG" "MARKER alpha JOINED_ROOM" "$ALPHA_PID" 200; then
	echo "MARKER shell FAIL alpha did not create room-1 in time"
fi

"$GODOT_BIN" --headless --path "$PROJECT_DIR" --script "$CLIENT_RUNNER" -- \
	--role=beta --address="$ADDRESS" --port="$PORT" >"$BETA_LOG" 2>&1 &
BETA_PID=$!

# Wait up to 90 seconds for alpha and beta to finish on their own.
DEADLINE=$((SECONDS + 90))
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
if ! grep -q "MARKER dedicated_ready port=$PORT max_rooms=$MAX_ROOMS" "$SERVER_LOG"; then
	echo "MARKER shell FAIL server missing dedicated_ready marker"; STATUS=1
fi
for role in alpha beta; do
	if ! grep -q "MARKER result role=$role PASS" "$LOG_DIR/$role.log" 2>/dev/null; then
		echo "MARKER shell FAIL missing $role PASS marker"; STATUS=1
	fi
done
for marker in "MARKER alpha RATE_LIMITED" "MARKER alpha HISTORY_RESENT" "MARKER beta RECEIVED_GLOBAL" "MARKER beta UNREAD_BADGE" "MARKER beta DUEL_CHAT_SENT" "MARKER alpha DUEL_ENDED"; do
	if ! grep -q "$marker" "$ALPHA_LOG" "$BETA_LOG" 2>/dev/null; then
		echo "MARKER shell FAIL missing progress marker: $marker"; STATUS=1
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
