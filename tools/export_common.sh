#!/usr/bin/env bash
# Shared helpers for Wars of Zurna export and release-smoke scripts.
# Sourced, not executed directly. Requires bash, coreutils, grep, awk and Godot.
#
# Environment overrides:
#   GODOT_BIN    Godot 4.8 editor/export binary (default /home/a/test/Godot_v4.8-stable_linux.x86_64)
#   PROJECT_DIR  project root (default parent of this tools/ folder)
#   SMOKE_PORT   fixed dedicated-server port for release_smoke.sh (default: free ephemeral port)
#   SMOKE_TIMEOUT  per-process timeout in seconds for release_smoke.sh (default 90)
#
# Exit codes shared by export scripts:
#   0 ok | 1 export/smoke failure | 2 usage/config error | 3 matching export templates missing
set -euo pipefail

BF_EXIT_OK=0
BF_EXIT_FAIL=1
BF_EXIT_USAGE=2
BF_EXIT_NO_TEMPLATES=3
BF_DEFAULT_GODOT_BIN="/home/a/test/Godot_v4.8-stable_linux.x86_64"
BF_TEMPLATES_URL="https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz"

BF_TOOLS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"


bf_log() {
	printf '%s\n' "$*"
}


bf_err() {
	printf '%s\n' "$*" >&2
}


bf_git_commit() {
	local commit=""
	if command -v git >/dev/null 2>&1; then
		commit="$(git -C "$PROJECT_DIR" rev-parse --short HEAD 2>/dev/null || true)"
	fi
	if [ -z "$commit" ]; then
		commit="dev"
	fi
	printf '%s' "$commit"
}


bf_project_version() {
	local version=""
	if [ -f "$PROJECT_DIR/project.godot" ]; then
		version="$(sed -n 's/^config\/version="\([^"]*\)".*/\1/p' "$PROJECT_DIR/project.godot" | head -n 1)"
	fi
	if [ -z "$version" ]; then
		version="0.0.0"
	fi
	printf '%s' "$version"
}


# Resolves PROJECT_DIR, GODOT_BIN, TEMPLATE_DIR, ENGINE_VERSION, TEMPLATE_VERSION,
# PROJECT_VERSION, COMMIT_SHORT; creates build/logs and exports WARS_OF_ZURNA_BUILD_COMMIT.
bf_init() {
	PROJECT_DIR="${PROJECT_DIR:-$(cd "$BF_TOOLS_DIR/.." && pwd)}"
	if [ ! -d "$PROJECT_DIR" ]; then
		bf_err "ERROR: project directory not found: $PROJECT_DIR"
		exit "$BF_EXIT_USAGE"
	fi
	PROJECT_DIR="$(cd "$PROJECT_DIR" && pwd)"
	GODOT_BIN="${GODOT_BIN:-$BF_DEFAULT_GODOT_BIN}"
	BUILD_DIR="$PROJECT_DIR/build"
	LOG_DIR="$BUILD_DIR/logs"
	PRESETS_FILE="$PROJECT_DIR/export_presets.cfg"
	PROJECT_VERSION="$(bf_project_version)"
	COMMIT_SHORT="$(bf_git_commit)"

	if [ ! -x "$GODOT_BIN" ]; then
		bf_err "ERROR: Godot binary not found or not executable: $GODOT_BIN"
		bf_err "  Wars of Zurna requires Godot 4.8 stable. Set GODOT_BIN=/path/to/Godot_v4.8-stable_linux.x86_64."
		exit "$BF_EXIT_USAGE"
	fi
	if [ ! -f "$PRESETS_FILE" ]; then
		bf_err "ERROR: export_presets.cfg not found at $PRESETS_FILE"
		exit "$BF_EXIT_USAGE"
	fi

	local raw_version
	raw_version="$("$GODOT_BIN" --version 2>/dev/null | head -n 1 | tr -d '\r' || true)"
	ENGINE_VERSION="$raw_version"
	# "4.8.stable.official.6b1d9928d" -> "4.8.stable" (matches export_templates/<dir>).
	TEMPLATE_VERSION="$(printf '%s' "$raw_version" | awk -F. 'NF >= 3 { print $1"."$2"."$3 }')"
	if [ -z "$TEMPLATE_VERSION" ]; then
		bf_err "ERROR: could not parse the Godot version from '$raw_version'."
		exit "$BF_EXIT_USAGE"
	fi

	XDG_DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}"
	TEMPLATE_ROOT="$XDG_DATA_DIR/godot/export_templates"
	TEMPLATE_DIR="$TEMPLATE_ROOT/$TEMPLATE_VERSION"
	mkdir -p "$LOG_DIR"
	WARS_OF_ZURNA_BUILD_COMMIT="${WARS_OF_ZURNA_BUILD_COMMIT:-$COMMIT_SHORT}"
	export WARS_OF_ZURNA_BUILD_COMMIT
}


bf_print_header() {
	bf_log "== $1 =="
	bf_log "project:   $PROJECT_DIR (v$PROJECT_VERSION, commit $COMMIT_SHORT)"
	bf_log "godot:     $GODOT_BIN ($ENGINE_VERSION)"
	bf_log "templates: $TEMPLATE_DIR"
}


bf_installed_template_dirs() {
	if [ -d "$TEMPLATE_ROOT" ]; then
		find "$TEMPLATE_ROOT" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null | sort | tr '\n' ' ' | sed 's/ *$//'
	fi
}


# Prints the space-separated subset of required template files that are missing.
# Always exits 0 so callers under `set -e` can capture the result.
bf_missing_templates() {
	local required=("$@")
	local missing=()
	local file
	local has_version=0
	for file in "${required[@]}"; do
		if [ "$file" = "version.txt" ]; then
			has_version=1
		fi
	done
	if [ "$has_version" -eq 0 ]; then
		required=("version.txt" "${required[@]}")
	fi
	for file in "${required[@]}"; do
		if [ ! -f "$TEMPLATE_DIR/$file" ]; then
			missing+=("$file")
		fi
	done
	printf '%s' "${missing[*]:-}"
}


bf_print_template_help() {
	local missing_files="$1"
	local installed=""
	installed="$(bf_installed_template_dirs)"
	bf_err ""
	bf_err "ERROR: Godot export templates for $TEMPLATE_VERSION are not installed."
	bf_err "  engine:        $ENGINE_VERSION"
	bf_err "  expected dir:  $TEMPLATE_DIR"
	bf_err "  missing files: $missing_files"
	if [ -n "$installed" ]; then
		bf_err "  installed dirs: $installed (a different version cannot be used with this engine)"
	fi
	bf_err "  Install the official Godot $TEMPLATE_VERSION export templates (docs/RELEASE.md):"
	bf_err "    curl -fL -o /tmp/Godot_v4.8-stable_export_templates.tpz '$BF_TEMPLATES_URL'"
	bf_err "    mkdir -p '$TEMPLATE_DIR'"
	bf_err "    unzip -j -o /tmp/Godot_v4.8-stable_export_templates.tpz 'templates/version.txt' \\"
	bf_err "      'templates/linux_release.x86_64' 'templates/linux_debug.x86_64' \\"
	bf_err "      'templates/windows_release_x86_64.exe' 'templates/windows_debug_x86_64.exe' \\"
	bf_err "      'templates/windows_release_x86_64_console.exe' 'templates/windows_debug_x86_64_console.exe' \\"
	bf_err "      'templates/icudt_godot.dat' -d '$TEMPLATE_DIR'"
	bf_err "    # Web + Android exports additionally need:"
	bf_err "    #   templates/web_release.zip web_debug.zip web_nothreads_release.zip web_nothreads_debug.zip"
	bf_err "    #   templates/android_debug.apk android_release.apk"
	bf_err "    # templates/version.txt must contain: $TEMPLATE_VERSION"
	bf_err "  Without templates, tools/release_smoke.sh falls back to a PCK + project-level smoke."
}


# bf_require_templates <file> [file...]: returns 3 with actionable help when missing.
bf_require_templates() {
	local missing_files=""
	missing_files="$(bf_missing_templates "$@")"
	if [ -n "$missing_files" ]; then
		bf_print_template_help "$missing_files"
		return "$BF_EXIT_NO_TEMPLATES"
	fi
	return 0
}


bf_import_project() {
	if [ "${BF_SKIP_IMPORT:-0}" = "1" ]; then
		return 0
	fi
	local log="$LOG_DIR/import.log"
	bf_log "-- importing project (refresh .godot cache) -> build/logs/import.log"
	if ! "$GODOT_BIN" --headless --path "$PROJECT_DIR" --import >"$log" 2>&1; then
		bf_err "ERROR: headless import failed. Last log lines ($log):"
		tail -n 20 "$log" >&2 || true
		return "$BF_EXIT_FAIL"
	fi
	return 0
}


bf_artifact_report() {
	local rel="$1"
	local abs="$PROJECT_DIR/$rel"
	local bytes="0"
	local size="missing"
	if [ -f "$abs" ]; then
		bytes="$(stat -c '%s' "$abs" 2>/dev/null || wc -c <"$abs" | tr -d ' ')"
		size="$(du -h "$abs" | awk '{print $1}')"
	fi
	printf '%s\t%s\t%s' "$rel" "$size" "$bytes"
}


bf_print_artifact() {
	local rel="$1"
	local abs="$PROJECT_DIR/$rel"
	if [ ! -s "$abs" ]; then
		bf_log "MISSING artifact: $rel"
		return 0
	fi
	local report
	IFS=$'\t' read -r _ size bytes <<<"$(bf_artifact_report "$rel")"
	bf_log "OK artifact: $rel ($size, $bytes bytes)"
}


# bf_export_mode <release|debug> <preset> <output_rel> <log_name>
bf_export_mode() {
	local mode="$1"
	local preset="$2"
	local output_rel="$3"
	local log_name="${4:-export}"
	local flag="--export-release"
	if [ "$mode" = "debug" ]; then
		flag="--export-debug"
	fi
	local output_abs="$PROJECT_DIR/$output_rel"
	local log="$LOG_DIR/${log_name}.log"
	mkdir -p "$(dirname "$output_abs")"
	rm -f "$output_abs"
	bf_log "-- exporting preset '$preset' ($mode) -> $output_rel"
	if ! "$GODOT_BIN" --headless --path "$PROJECT_DIR" "$flag" "$preset" "$output_abs" >"$log" 2>&1; then
		bf_err "ERROR: export failed for preset '$preset'. Last log lines ($log):"
		tail -n 25 "$log" | sed 's/\x1b\[[0-9;]*m//g' >&2 || true
		return "$BF_EXIT_FAIL"
	fi
	if [ ! -s "$output_abs" ]; then
		bf_err "ERROR: export reported success but the artifact is missing or empty: $output_abs (log: $log)"
		tail -n 25 "$log" | sed 's/\x1b\[[0-9;]*m//g' >&2 || true
		return "$BF_EXIT_FAIL"
	fi
	local log_errors
	log_errors="$(bf_log_errors "$log")"
	if [ -n "$log_errors" ]; then
		bf_err "ERROR: export log contains engine/script errors ($log):"
		printf '%s\n' "$log_errors" | sed 's/^/  /' >&2
		return "$BF_EXIT_FAIL"
	fi
	bf_print_artifact "$output_rel"
	return 0
}


# bf_export_release <preset> <output_rel> <log_name>
bf_export_release() {
	bf_export_mode release "$1" "$2" "${3:-export}"
}


# bf_export_debug <preset> <output_rel> <log_name>
bf_export_debug() {
	bf_export_mode debug "$1" "$2" "${3:-export_debug}"
}


# bf_export_pack <preset> <output_rel> <log_name>: PCK-only fallback used by release_smoke.sh.
bf_export_pack() {
	local preset="$1"
	local output_rel="$2"
	local log_name="${3:-export_pack}"
	local output_abs="$PROJECT_DIR/$output_rel"
	local log="$LOG_DIR/${log_name}.log"
	mkdir -p "$(dirname "$output_abs")"
	rm -f "$output_abs"
	bf_log "-- exporting PCK for preset '$preset' -> $output_rel"
	if ! "$GODOT_BIN" --headless --path "$PROJECT_DIR" --export-pack "$preset" "$output_abs" >"$log" 2>&1; then
		bf_err "ERROR: PCK export failed for preset '$preset'. Last log lines ($log):"
		tail -n 25 "$log" | sed 's/\x1b\[[0-9;]*m//g' >&2 || true
		return "$BF_EXIT_FAIL"
	fi
	if [ ! -s "$output_abs" ]; then
		bf_err "ERROR: PCK export produced no artifact: $output_abs (log: $log)"
		return "$BF_EXIT_FAIL"
	fi
	bf_print_artifact "$output_rel"
	return 0
}


# Prints engine/script error lines found in a Godot log (empty when clean).
bf_log_errors() {
	local log="$1"
	if [ ! -f "$log" ]; then
		return 0
	fi
	grep -n -E 'SCRIPT ERROR|ERROR:|Parse Error|Compile Error|Failed to load' "$log" | head -n 20 || true
}


bf_count_log_lines() {
	local log="$1"
	local pattern="$2"
	if [ ! -f "$log" ]; then
		printf '0'
		return 0
	fi
	grep -c -E "$pattern" "$log" || true
}


bf_pick_free_port() {
	local port=""
	if [ -n "${SMOKE_PORT:-}" ]; then
		printf '%s' "$SMOKE_PORT"
		return 0
	fi
	if command -v python3 >/dev/null 2>&1; then
		port="$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()' 2>/dev/null || true)"
	fi
	if ! [[ "$port" =~ ^[0-9]+$ ]] || [ "$port" -lt 1024 ] || [ "$port" -gt 65535 ]; then
		port="47917"
	fi
	printf '%s' "$port"
}
