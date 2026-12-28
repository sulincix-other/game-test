#!/usr/bin/env bash
# Release smoke test for Wars of Zurna.
#
# Full path (matching Godot export templates installed):
#   1. imports the project, exports build/WarsOfZurna.x86_64 and build/WarsOfZurnaServer.x86_64
#      (set SMOKE_REBUILD=0 to reuse existing artifacts),
#   2. boots the exported Linux client headless into the main menu (--quit-after 45),
#   3. boots it into a skirmish (--quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale),
#   4. boots the exported dedicated server headless, waits for its ready file and
#      verifies the ENet port bind,
#   5. fails when any process exits non-zero or logs engine/script errors.
#
# Fallback path (templates for the engine version missing):
#   imports, exports a PCK via --export-pack, boots the PCK through the Godot
#   editor binary (menu + skirmish) and the project dedicated server scene,
#   reports the fallback result and exits 3 (BF_EXIT_NO_TEMPLATES).
#
# Presets exercised here: "Linux Client" (embedded-PCK binary and fallback PCK)
# and "Linux Dedicated Server" (server binary). "Windows Client" is produced by
# tools/export_windows.sh and is not executed on Linux.
#
# Env: GODOT_BIN, PROJECT_DIR, SMOKE_PORT, SMOKE_TIMEOUT (default 90),
#      SMOKE_REBUILD=0 (reuse existing Linux binaries instead of re-exporting).
# Exit: 0 full smoke passed | 1 smoke failed | 2 tool/config error |
#       3 templates missing (fallback smoke ran; 0 fallback failures -> PCK/project checks passed).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=tools/export_common.sh
source "$SCRIPT_DIR/export_common.sh"

bf_init

SMOKE_TIMEOUT="${SMOKE_TIMEOUT:-90}"
TMP_DIR="$LOG_DIR/smoke_tmp"
rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"

CLIENT_BIN="$BUILD_DIR/WarsOfZurna.x86_64"
SERVER_BIN="$BUILD_DIR/WarsOfZurnaServer.x86_64"
CLIENT_PCK="$BUILD_DIR/WarsOfZurna.pck"
FAILURES=0
SERVER_PID=""

cleanup() {
	if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
		kill "$SERVER_PID" 2>/dev/null || true
		wait "$SERVER_PID" 2>/dev/null || true
	fi
}
trap cleanup EXIT

smoke_pass() {
	bf_log "[PASS] $1"
}

smoke_fail() {
	bf_log "[FAIL] $1"
	FAILURES=$((FAILURES + 1))
}

smoke_note() {
	bf_log "[INFO] $1"
}


# run_boot <label> <log> <frames> [-- <user args...>]
# Boots "$BOOT_CMD[@]" headless with --quit-after <frames> and checks exit + log.
run_boot() {
	local label="$1"
	local log="$2"
	local frames="$3"
	shift 3
	local -a cmd=("${BOOT_CMD[@]}" --headless --quit-after "$frames")
	if [ "$#" -gt 0 ]; then
		cmd+=(-- "$@")
	fi
	local rc=0
	timeout "$SMOKE_TIMEOUT" "${cmd[@]}" >"$log" 2>&1 || rc=$?
	if [ "$rc" -ne 0 ]; then
		smoke_fail "$label exited with code $rc (log: $log)"
		tail -n 15 "$log" | sed 's/^/    /' || true
		return 1
	fi
	local errors=""
	errors="$(bf_log_errors "$log")"
	if [ -n "$errors" ]; then
		smoke_fail "$label logged engine/script errors (log: $log)"
		printf '%s\n' "$errors" | sed 's/^/    /'
		return 1
	fi
	local warnings=""
	warnings="$(bf_count_log_lines "$log" 'WARNING:')"
	smoke_pass "$label (exit 0, $frames frames, 0 errors, $warnings warning line(s))"
	return 0
}


# smoke_dedicated_server <label> <log> -- <launch command...>
# Launches the server headless, waits up to 15 s for the ready file, verifies
# the bind line in the log and that the process stayed alive, then stops it.
smoke_dedicated_server() {
	local label="$1"
	local log="$2"
	shift 2
	if [ "${1:-}" = "--" ]; then
		shift
	fi
	local ready_file="$TMP_DIR/ready.txt"
	local port=""
	port="$(bf_pick_free_port)"
	rm -f "$ready_file"
	"$@" --headless -- --port="$port" --max-rooms=2 --ready-file="$ready_file" --verbose >"$log" 2>&1 &
	SERVER_PID=$!
	local waited=0
	local ready=0
	while [ "$waited" -lt 150 ]; do
		if [ -f "$ready_file" ]; then
			ready=1
			break
		fi
		if ! kill -0 "$SERVER_PID" 2>/dev/null; then
			break
		fi
		sleep 0.1
		waited=$((waited + 1))
	done
	if [ "$ready" -ne 1 ]; then
		smoke_fail "$label did not publish a ready file within 15 s on port $port (log: $log)"
		tail -n 20 "$log" | sed 's/^/    /' || true
		if kill -0 "$SERVER_PID" 2>/dev/null; then
			kill "$SERVER_PID" 2>/dev/null || true
		fi
		wait "$SERVER_PID" 2>/dev/null || true
		SERVER_PID=""
		return 1
	fi
	local ready_text=""
	ready_text="$(tr -d '\r\n' <"$ready_file")"
	local alive=0
	if kill -0 "$SERVER_PID" 2>/dev/null; then
		alive=1
	fi
	kill "$SERVER_PID" 2>/dev/null || true
	wait "$SERVER_PID" 2>/dev/null || true
	SERVER_PID=""
	if [ "$alive" -ne 1 ]; then
		smoke_fail "$label exited immediately after publishing its ready file (log: $log)"
		tail -n 15 "$log" | sed 's/^/    /' || true
		return 1
	fi
	if ! printf '%s' "$ready_text" | grep -q "ready port=$port"; then
		smoke_fail "$label ready file content unexpected: '$ready_text' (expected 'ready port=$port max_rooms=2')"
		return 1
	fi
	if ! grep -q "listening port=$port" "$log"; then
		smoke_fail "$label log is missing 'listening port=$port' (log: $log)"
		tail -n 15 "$log" | sed 's/^/    /' || true
		return 1
	fi
	local errors=""
	errors="$(bf_log_errors "$log")"
	if [ -n "$errors" ]; then
		smoke_fail "$label logged engine/script errors (log: $log)"
		printf '%s\n' "$errors" | sed 's/^/    /'
		return 1
	fi
	smoke_pass "$label (ready '$ready_text' on port $port, process alive until stopped, 0 errors)"
	return 0
}


print_artifact_summary() {
	bf_log "Artifacts in build/:"
	local rel=""
	for rel in build/WarsOfZurna.x86_64 build/WarsOfZurnaServer.x86_64 build/WarsOfZurna.exe build/WarsOfZurna.pck; do
		if [ -s "$PROJECT_DIR/$rel" ]; then
			bf_print_artifact "$rel" | sed 's/^OK artifact: /  /'
		fi
	done
}


run_fallback_smoke() {
	bf_log ""
	bf_log "== Fallback smoke (PCK + project-level; packaged binaries skipped) =="
	if ! bf_import_project; then
		smoke_fail "headless import failed"
		return 1
	fi
	if bf_export_pack "Linux Client" "build/WarsOfZurna.pck" "pck_client"; then
		BOOT_CMD=("$GODOT_BIN" --main-pack "$CLIENT_PCK")
		run_boot "PCK main menu boot" "$LOG_DIR/smoke_pck_menu.log" 45 || true
		run_boot "PCK skirmish boot" "$LOG_DIR/smoke_pck_skirmish.log" 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale || true
	else
		smoke_fail "PCK fallback export (--export-pack 'Linux Client') failed"
	fi
	smoke_dedicated_server "project dedicated server boot" "$LOG_DIR/smoke_project_server.log" -- \
		"$GODOT_BIN" --path "$PROJECT_DIR" res://scenes/server/dedicated_server.tscn || true
	return 0
}


bf_print_header "Release smoke"
if [ "$SMOKE_TIMEOUT" != "90" ]; then
	smoke_note "SMOKE_TIMEOUT=$SMOKE_TIMEOUT"
fi

MISSING_TEMPLATES="$(bf_missing_templates linux_release.x86_64 linux_debug.x86_64)"
if [ -n "$MISSING_TEMPLATES" ]; then
	bf_print_template_help "$MISSING_TEMPLATES"
	run_fallback_smoke
	print_artifact_summary
	bf_log ""
	if [ "$FAILURES" -eq 0 ]; then
		bf_log "FALLBACK SMOKE PASSED (PCK menu + skirmish boot and project dedicated server are clean),"
		bf_log "but packaged-binary smoke was skipped: templates for $TEMPLATE_VERSION are missing (exit $BF_EXIT_NO_TEMPLATES)."
	else
		bf_log "FALLBACK SMOKE FAILED: $FAILURES check(s) failed (exit $BF_EXIT_FAIL). Logs: build/logs/"
		exit "$BF_EXIT_FAIL"
	fi
	exit "$BF_EXIT_NO_TEMPLATES"
fi

if [ "${SMOKE_REBUILD:-1}" = "1" ]; then
	bf_log ""
	bf_log "== Exporting Linux client + Linux dedicated server =="
	if ! bf_import_project; then
		smoke_fail "headless import failed"
	fi
	export_failed=0
	BF_SKIP_IMPORT=1 bash "$SCRIPT_DIR/export_linux.sh" || export_failed=1
	BF_SKIP_IMPORT=1 bash "$SCRIPT_DIR/export_dedicated_server.sh" || export_failed=1
	if [ "$export_failed" -ne 0 ]; then
		smoke_fail "exporting the Linux client/server failed (see build/logs/export_*.log)"
	fi
else
	smoke_note "SMOKE_REBUILD=0: reusing existing build/WarsOfZurna.x86_64 and build/WarsOfZurnaServer.x86_64"
fi

bf_log ""
bf_log "== Smoke: exported Linux client =="
if [ -s "$CLIENT_BIN" ]; then
	BOOT_CMD=("$CLIENT_BIN")
	run_boot "exported client main menu" "$LOG_DIR/smoke_client_menu.log" 45 || true
	run_boot "exported client skirmish" "$LOG_DIR/smoke_client_skirmish.log" 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale || true
else
	smoke_fail "exported client binary missing: $CLIENT_BIN"
fi

bf_log ""
bf_log "== Smoke: exported Linux dedicated server =="
if [ -s "$SERVER_BIN" ]; then
	smoke_dedicated_server "exported dedicated server" "$LOG_DIR/smoke_server.log" -- "$SERVER_BIN" || true
else
	smoke_fail "exported dedicated server binary missing: $SERVER_BIN"
fi

if [ -s "$BUILD_DIR/WarsOfZurna.exe" ]; then
	smoke_note "build/WarsOfZurna.exe present ($(du -h "$BUILD_DIR/WarsOfZurna.exe" | awk '{print $1}')); Windows binaries are not executed on this Linux host."
else
	smoke_note "build/WarsOfZurna.exe not built (run tools/export_windows.sh); Windows binaries are not executed on this Linux host."
fi

print_artifact_summary
bf_log ""
if [ "$FAILURES" -eq 0 ]; then
	bf_log "RELEASE SMOKE PASSED: exported Linux client (menu + skirmish) and exported dedicated server are clean."
	exit "$BF_EXIT_OK"
fi
bf_log "RELEASE SMOKE FAILED: $FAILURES check(s) failed. Logs: build/logs/"
exit "$BF_EXIT_FAIL"
