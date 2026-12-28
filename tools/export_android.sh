#!/usr/bin/env bash
# Exports the Android client using the "Android" preset (prebuilt APK template,
# arm64-v8a + x86_64, landscape, package com.warsofzurna.game).
#
# Runs: godot --headless --export-debug "Android" <apk> (debug) or --export-release
#       "Android" <apk> (release, owner-signed), via export_common.sh.
# Usage: tools/export_android.sh [--debug|--release]   (default: --debug)
#   --debug    -> build/android/WarsOfZurna-debug.apk (signed with the Godot
#                 debug keystore; test-only, NOT for store distribution).
#   --release  -> build/android/WarsOfZurna.apk (needs owner release signing
#                 via GODOT_ANDROID_KEYSTORE_RELEASE_{PATH,USER,PASSWORD}, or
#                 the ANDROID_KEYSTORE_PATH/ANDROID_KEY_ALIAS/ANDROID_KEYSTORE_PASSWORD
#                 aliases; refuses to run without a release keystore).
#
# Requirements: matching 4.8.stable Android templates (android_debug.apk /
# android_release.apk), JDK 17, Android SDK (platform + build-tools) configured
# in Godot Editor Settings (export/android/android_sdk_path, java_sdk_path) or
# via JAVA_HOME / ANDROID_HOME. For --debug, an existing debug keystore comes
# from GODOT_ANDROID_KEYSTORE_DEBUG_* env vars, the Godot editor settings
# (export/android/debug_keystore*), or is generated once with keytool.
#
# Env: GODOT_BIN, PROJECT_DIR, BF_SKIP_IMPORT=1, JAVA_HOME, ANDROID_HOME.
# Exit: 0 ok | 1 export failed | 2 usage/config/signing error | 3 templates missing.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=tools/export_common.sh
source "$SCRIPT_DIR/export_common.sh"

MODE="debug"
for arg in "$@"; do
	case "$arg" in
		--debug) MODE="debug" ;;
		--release) MODE="release" ;;
		-h|--help)
			bf_log "Usage: tools/export_android.sh [--debug|--release] (default --debug)"
			exit 0
			;;
		*)
			bf_err "ERROR: unknown argument '$arg' (expected --debug or --release)"
			exit "$BF_EXIT_USAGE"
			;;
	esac
done

# --- Locate toolchain helpers -------------------------------------------------
if [ -n "${JAVA_HOME:-}" ] && [ -d "$JAVA_HOME/bin" ]; then
	PATH="$JAVA_HOME/bin:$PATH"
	export PATH
fi
if [ -z "${ANDROID_HOME:-}" ] && [ -n "${ANDROID_SDK_ROOT:-}" ]; then
	ANDROID_HOME="$ANDROID_SDK_ROOT"
	export ANDROID_HOME
fi

# find_android_build_tool <name>: prints the newest build-tools/<ver>/<name>.
find_android_build_tool() {
	local tool="$1"
	local sdk="${ANDROID_HOME:-}"
	if [ -z "$sdk" ] || [ ! -d "$sdk/build-tools" ]; then
		return 0
	fi
	find "$sdk/build-tools" -maxdepth 2 -type f -name "$tool" 2>/dev/null | sort -V | tail -n 1
}

# editor_setting <key>: reads a string setting from Godot's editor settings.
editor_setting() {
	local key="$1"
	local settings="${XDG_CONFIG_HOME:-$HOME/.config}/godot/editor_settings-4.8.tres"
	if [ -f "$settings" ]; then
		sed -n "s|^${key} = \"\\(.*\\)\"|\\1|p" "$settings" | head -n 1
	fi
}

ensure_debug_keystore() {
	if [ -n "${GODOT_ANDROID_KEYSTORE_DEBUG_PATH:-}" ] && [ -f "$GODOT_ANDROID_KEYSTORE_DEBUG_PATH" ]; then
		return 0
	fi
	local configured=""
	configured="$(editor_setting "export/android/debug_keystore")"
	if [ -n "$configured" ] && [ -f "$configured" ]; then
		return 0
	fi
	local ks_dir="${XDG_CONFIG_HOME:-$HOME/.config}/godot"
	local keystore="$ks_dir/wars_of_zurna_debug.keystore"
	if [ ! -f "$keystore" ]; then
		if ! command -v keytool >/dev/null 2>&1; then
			bf_err "ERROR: no debug keystore configured and keytool is unavailable (set JAVA_HOME to a JDK 17)."
			exit "$BF_EXIT_USAGE"
		fi
		mkdir -p "$ks_dir"
		bf_log "-- generating local debug keystore ($keystore)"
		keytool -keyalg RSA -genkeypair -alias androiddebugkey -keypass android \
			-keystore "$keystore" -storepass android -dname "CN=Android Debug,O=Android,C=US" \
			-validity 10000 -deststoretype PKCS12 >/dev/null 2>&1
	fi
	export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$keystore"
	export GODOT_ANDROID_KEYSTORE_DEBUG_USER="androiddebugkey"
	export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD="android"
}

ensure_release_keystore() {
	if [ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-}" ] && [ -n "${ANDROID_KEYSTORE_PATH:-}" ]; then
		export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$ANDROID_KEYSTORE_PATH"
		export GODOT_ANDROID_KEYSTORE_RELEASE_USER="${ANDROID_KEY_ALIAS:-${GODOT_ANDROID_KEYSTORE_RELEASE_USER:-}}"
		export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="${ANDROID_KEYSTORE_PASSWORD:-${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-}}"
	fi
	if [ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-}" ] || [ ! -f "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" ] \
			|| [ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_USER:-}" ] || [ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-}" ]; then
		bf_err "ERROR: --release needs owner release signing; no release keystore is configured."
		bf_err "  Set GODOT_ANDROID_KEYSTORE_RELEASE_PATH, GODOT_ANDROID_KEYSTORE_RELEASE_USER and"
		bf_err "  GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD (or ANDROID_KEYSTORE_PATH, ANDROID_KEY_ALIAS,"
		bf_err "  ANDROID_KEYSTORE_PASSWORD). Use --debug for a test-signed debug APK."
		bf_err "  This script never signs a release build with the debug keystore."
		return 1
	fi
	return 0
}

bf_init
bf_print_header "Export Android client ($MODE)"
bf_require_templates android_debug.apk android_release.apk
if [ "$MODE" = "debug" ]; then
	ensure_debug_keystore
	OUTPUT_REL="build/android/WarsOfZurna-debug.apk"
	LOG_NAME="export_android_debug"
	bf_import_project
	bf_export_debug "Android" "$OUTPUT_REL" "$LOG_NAME"
else
	if ! ensure_release_keystore; then
		exit "$BF_EXIT_USAGE"
	fi
	OUTPUT_REL="build/android/WarsOfZurna.apk"
	LOG_NAME="export_android_release"
	bf_import_project
	bf_export_release "Android" "$OUTPUT_REL" "$LOG_NAME"
fi

# --- Post-export verification (advisory when SDK tools are unavailable) --------
OUTPUT_ABS="$PROJECT_DIR/$OUTPUT_REL"
if [ -x "$(find_android_build_tool apksigner || true)" ]; then
	APKSIGNER="$(find_android_build_tool apksigner)"
	bf_log "-- apksigner verify --verbose $OUTPUT_REL"
	"$APKSIGNER" verify --verbose "$OUTPUT_ABS" || {
		bf_err "ERROR: apksigner verification failed for $OUTPUT_REL"
		exit "$BF_EXIT_FAIL"
	}
else
	bf_log "NOTE: apksigner not found (set ANDROID_HOME); skipped signature verification."
fi
if [ -x "$(find_android_build_tool aapt2 || true)" ]; then
	AAPT2="$(find_android_build_tool aapt2)"
	bf_log "-- aapt2 dump badging $OUTPUT_REL (package/version/ABIs)"
	"$AAPT2" dump badging "$OUTPUT_ABS" | grep -E "^(package:|sdkVersion:|targetSdkVersion:|application-label:|native-code:|uses-permission:)" || true
fi
if [ "$MODE" = "debug" ]; then
	bf_log "Install on a device/emulator: adb install -r $OUTPUT_REL"
	bf_log "Launch: adb shell monkey -p com.warsofzurna.game 1"
	bf_log "NOTE: debug APK is signed with a local debug keystore for testing only; not store-ready."
else
	bf_log "Release APK signed with the configured owner keystore: $OUTPUT_REL"
fi
