#!/usr/bin/env bash
# Local fast verification gate for Wars of Zurna (mirrors .github/workflows/ci.yml).
#
# Default steps (in order, each timed and logged):
#   1. headless import
#   2. content validator (tools/run_content_validation.gd)
#   3. explicit fast unit suite subset (pure logic; no heavy/scene suites)
#   4. targeted integration smoke (shared HUD parity scene)
#   5. code hygiene (tests/unit/test_code_hygiene.gd) LAST
#
# Targeted rerun mode: when TEST_FILTER is set, runs only tests/run_suites.gd
# with SUITES (or FAST_UNIT_SUITES) and TEST_FILTER, so one failing method can
# be rechecked without running the batch (AGENTS.md section 0.2).
#
# Env:
#   GODOT_BIN             Godot 4.8 binary (default /home/a/test/Godot_v4.8-stable_linux.x86_64)
#   PROJECT_DIR           project root (default parent of tools/)
#   FAST_UNIT_SUITES      override the fast unit SUITES list
#   FAST_INTEGRATION_SUITES override the integration smoke SUITES list
#   FAST_CHECK_LOG_DIR    directory for step logs (default /tmp/opencode/wars_of_zurna_fast_checks)
#   TEST_FILTER           targeted mode: exact/suffix method filter (comma list)
#   SUITES                targeted mode: suite list override (TEST_SUITES alias honored)
#   STEP_TIMEOUT          per-step timeout seconds (default 180; import 240)
# Exit: 0 all selected checks passed | 1 any check failed.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="${PROJECT_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"
GODOT_BIN="${GODOT_BIN:-/home/a/test/Godot_v4.8-stable_linux.x86_64}"
LOG_DIR="${FAST_CHECK_LOG_DIR:-/tmp/opencode/wars_of_zurna_fast_checks}"
STEP_TIMEOUT="${STEP_TIMEOUT:-180}"

FAST_UNIT_SUITES="${FAST_UNIT_SUITES:-res://tests/unit/test_test_runner_filter.gd,res://tests/unit/test_game_settings.gd,res://tests/unit/test_match_setup_state.gd,res://tests/unit/test_order_queue.gd,res://tests/unit/test_order_rules.gd,res://tests/unit/test_combat_rules.gd,res://tests/unit/test_counter_rules.gd,res://tests/unit/test_auto_attack_rules.gd,res://tests/unit/test_network_protocol.gd,res://tests/unit/test_skirmish_definitions.gd,res://tests/unit/test_content_models.gd,res://tests/unit/test_building_prerequisites.gd}"
FAST_INTEGRATION_SUITES="${FAST_INTEGRATION_SUITES:-res://tests/integration/test_shared_hud_parity.gd}"
HYGIENE_SUITE="res://tests/unit/test_code_hygiene.gd"

if [ ! -x "$GODOT_BIN" ]; then
	printf 'ERROR: Godot 4.8 binary not found or not executable: %s\n' "$GODOT_BIN" >&2
	printf '  Set GODOT_BIN=/path/to/Godot_v4.8-stable_linux.x86_64\n' >&2
	exit 1
fi
if [ ! -f "$PROJECT_DIR/project.godot" ]; then
	printf 'ERROR: project.godot not found under %s\n' "$PROJECT_DIR" >&2
	exit 1
fi
rm -rf "$LOG_DIR"
mkdir -p "$LOG_DIR"
PROJECT_DIR="$(cd "$PROJECT_DIR" && pwd)"

PASSED=0
FAILED=0
TOTAL_SECONDS=0

run_step() {
	local label="$1"
	shift
	local timeout_seconds="$1"
	shift
	local log_file="$LOG_DIR/${label}.log"
	local start_time end_time elapsed rc=0
	start_time="$(date +%s)"
	timeout "$timeout_seconds" "$@" >"$log_file" 2>&1 || rc=$?
	end_time="$(date +%s)"
	elapsed=$((end_time - start_time))
	TOTAL_SECONDS=$((TOTAL_SECONDS + elapsed))
	if [ "$rc" -eq 0 ]; then
		PASSED=$((PASSED + 1))
		printf '[PASS] %-20s %3ds  log=%s\n' "$label" "$elapsed" "$log_file"
	else
		FAILED=$((FAILED + 1))
		printf '[FAIL] %-20s %3ds rc=%d  log=%s\n' "$label" "$elapsed" "$rc" "$log_file"
		tail -n 20 "$log_file" | sed 's/^/       /' || true
	fi
}

# Targeted mode: rerun only the filtered test method(s) against the given suites.
if [ -n "${TEST_FILTER:-}" ]; then
	TARGET_SUITES="${SUITES:-${TEST_SUITES:-$FAST_UNIT_SUITES}}"
	printf 'FAST CHECKS (targeted) suites=%s TEST_FILTER=%s\n' "$TARGET_SUITES" "$TEST_FILTER"
	run_step "targeted_tests" "$STEP_TIMEOUT" env \
		"SUITES=$TARGET_SUITES" "TEST_FILTER=$TEST_FILTER" \
		"$GODOT_BIN" --headless --path "$PROJECT_DIR" --script res://tests/run_suites.gd
else
	printf 'FAST CHECKS project=%s godot=%s\n' "$PROJECT_DIR" "$GODOT_BIN"
	run_step "import" 240 "$GODOT_BIN" --headless --path "$PROJECT_DIR" --import
	run_step "validator" "$STEP_TIMEOUT" "$GODOT_BIN" --headless --path "$PROJECT_DIR" \
		--script res://tools/run_content_validation.gd
	run_step "unit_fast" "$STEP_TIMEOUT" env "SUITES=$FAST_UNIT_SUITES" \
		"$GODOT_BIN" --headless --path "$PROJECT_DIR" --script res://tests/run_suites.gd
	run_step "integration_smoke" "$STEP_TIMEOUT" env "SUITES=$FAST_INTEGRATION_SUITES" \
		"$GODOT_BIN" --headless --path "$PROJECT_DIR" --script res://tests/run_suites.gd
	run_step "hygiene" "$STEP_TIMEOUT" env "SUITES=$HYGIENE_SUITE" \
		"$GODOT_BIN" --headless --path "$PROJECT_DIR" --script res://tests/run_suites.gd
fi

if [ "$FAILED" -eq 0 ]; then
	printf 'FAST CHECKS: PASSED (%d passed, 0 failed, %ds)\n' "$PASSED" "$TOTAL_SECONDS"
	exit 0
fi
printf 'FAST CHECKS: FAILED (%d passed, %d failed, %ds)\n' "$PASSED" "$FAILED" "$TOTAL_SECONDS"
exit 1
