#!/usr/bin/env bash
# Exports every Wars of Zurna release artifact into build/.
#
# Usage: tools/export_all.sh [linux] [windows] [server] [web] [android]
#   With no arguments exports all five presets. Individual targets:
#   linux -> build/WarsOfZurna.x86_64, windows -> build/WarsOfZurna.exe,
#   server -> build/WarsOfZurnaServer.x86_64,
#   web -> build/web/index.html (+ build/WarsOfZurna-web.zip),
#   android -> build/android/WarsOfZurna-debug.apk (test-signed debug APK).
# Env: GODOT_BIN, PROJECT_DIR, BF_SKIP_IMPORT=1 (skip headless --import),
#      JAVA_HOME, ANDROID_HOME (Android toolchain for the android target).
# Exit: 0 all requested targets exported | 1 a target failed |
#       2 tool/config error | 3 matching export templates missing (nothing exported).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=tools/export_common.sh
source "$SCRIPT_DIR/export_common.sh"

TARGETS=("$@")
if [ "${#TARGETS[@]}" -eq 0 ]; then
	TARGETS=(linux windows server web android)
fi

REQUIRED_TEMPLATES=()
for target in "${TARGETS[@]}"; do
	case "$target" in
		linux)
			REQUIRED_TEMPLATES+=(linux_release.x86_64 linux_debug.x86_64)
			;;
		windows)
			REQUIRED_TEMPLATES+=(windows_release_x86_64.exe windows_debug_x86_64.exe \
				windows_release_x86_64_console.exe windows_debug_x86_64_console.exe)
			;;
		server)
			REQUIRED_TEMPLATES+=(linux_release.x86_64 linux_debug.x86_64)
			;;
		web)
			REQUIRED_TEMPLATES+=(web_release.zip web_debug.zip web_nothreads_release.zip web_nothreads_debug.zip)
			;;
		android)
			REQUIRED_TEMPLATES+=(android_debug.apk android_release.apk)
			;;
		*)
			bf_err "ERROR: unknown export target '$target' (expected: linux, windows, server, web, android)"
			exit "$BF_EXIT_USAGE"
			;;
	esac
done

bf_init
bf_print_header "Export all (${TARGETS[*]})"
bf_require_templates "${REQUIRED_TEMPLATES[@]}"
bf_import_project

FAILED=0
for target in "${TARGETS[@]}"; do
	script="$SCRIPT_DIR/export_${target}.sh"
	if [ "$target" = "server" ]; then
		script="$SCRIPT_DIR/export_dedicated_server.sh"
	fi
	status=0
	BF_SKIP_IMPORT=1 bash "$script" || status=$?
	if [ "$status" -ne 0 ]; then
		FAILED=$((FAILED + 1))
		bf_err "TARGET FAILED: $target (exit $status)"
	fi
done

bf_log ""
bf_log "== Export summary =="
if [ "$FAILED" -eq 0 ]; then
	for target in "${TARGETS[@]}"; do
		case "$target" in
			linux) bf_print_artifact "build/WarsOfZurna.x86_64" ;;
			windows) bf_print_artifact "build/WarsOfZurna.exe" ;;
			server) bf_print_artifact "build/WarsOfZurnaServer.x86_64" ;;
			web) bf_print_artifact "build/web/index.html"; bf_print_artifact "build/WarsOfZurna-web.zip" ;;
			android) bf_print_artifact "build/android/WarsOfZurna-debug.apk" ;;
		esac
	done
	bf_log "All requested exports succeeded. Next: tools/release_manifest.sh (checksums) and tools/release_smoke.sh"
	exit "$BF_EXIT_OK"
fi

bf_err "$FAILED export target(s) failed. Logs: build/logs/"
exit "$BF_EXIT_FAIL"
