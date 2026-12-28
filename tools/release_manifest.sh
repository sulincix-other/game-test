#!/usr/bin/env bash
# Generates build/release/SHA256SUMS and build/release/BUILD_INFO.txt for the
# exported Wars of Zurna release artifacts.
#
# Usage: tools/release_manifest.sh [output_dir]
#   output_dir defaults to <project>/build/release.
# Required artifacts (produced by tools/export_all.sh):
#   build/WarsOfZurna.x86_64  build/WarsOfZurnaServer.x86_64  build/WarsOfZurna.exe
# Optional artifacts included in the manifest when present:
#   build/WarsOfZurna-web.zip (Web export bundle) and the Android APK
#   (build/android/WarsOfZurna.apk release, else WarsOfZurna-debug.apk debug).
#
# Checksum paths in SHA256SUMS are relative to build/ so they can be verified
# with:  (cd build && sha256sum -c release/SHA256SUMS)
#
# Env: PROJECT_DIR (default parent of tools/), WARS_OF_ZURNA_BUILD_COMMIT,
#      GODOT_BIN (optional, only used to record the engine version string).
# Exit: 0 manifest written | 1 missing artifact/checksum tool | 2 usage/config.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="${PROJECT_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"
if [ ! -d "$PROJECT_DIR" ] || [ ! -f "$PROJECT_DIR/project.godot" ]; then
	printf 'ERROR: project directory not found: %s\n' "$PROJECT_DIR" >&2
	exit 2
fi
PROJECT_DIR="$(cd "$PROJECT_DIR" && pwd)"
BUILD_DIR="$PROJECT_DIR/build"
OUT_DIR="${1:-$BUILD_DIR/release}"

ARTIFACTS=("WarsOfZurna.x86_64" "WarsOfZurnaServer.x86_64" "WarsOfZurna.exe")
for name in "${ARTIFACTS[@]}"; do
	if [ ! -s "$BUILD_DIR/$name" ]; then
		printf 'ERROR: missing or empty release artifact: %s (run tools/export_all.sh first)\n' "$BUILD_DIR/$name" >&2
		exit 1
	fi
done

HASH_CMD=()
if command -v sha256sum >/dev/null 2>&1; then
	HASH_CMD=(sha256sum)
elif command -v shasum >/dev/null 2>&1; then
	HASH_CMD=(shasum -a 256)
else
	printf 'ERROR: neither sha256sum nor shasum is available for checksum generation\n' >&2
	exit 1
fi

VERSION="$(sed -n 's/^config\/version="\([^"]*\)".*/\1/p' "$PROJECT_DIR/project.godot" | head -n 1)"
VERSION="${VERSION:-0.0.0}"
BUILD_LABEL="$(sed -n 's/^wars_of_zurna\/build_label="\([^"]*\)".*/\1/p' "$PROJECT_DIR/project.godot" | head -n 1)"
BUILD_LABEL="${BUILD_LABEL:-release}"
COMMIT="${WARS_OF_ZURNA_BUILD_COMMIT:-}"
if [ -z "$COMMIT" ] && command -v git >/dev/null 2>&1; then
	COMMIT="$(git -C "$PROJECT_DIR" rev-parse --short HEAD 2>/dev/null || true)"
fi
COMMIT="${COMMIT:-dev}"
if ! [[ "$COMMIT" =~ ^[0-9a-f]{4,40}$ ]]; then
	COMMIT="dev"
fi
GODOT_BIN="${GODOT_BIN:-/home/a/test/Godot_v4.8-stable_linux.x86_64}"
ENGINE="unavailable"
if [ -x "$GODOT_BIN" ]; then
	ENGINE="$("$GODOT_BIN" --version 2>/dev/null | head -n 1 | tr -d '\r' || true)"
	ENGINE="${ENGINE:-unavailable}"
fi
DATE_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

mkdir -p "$OUT_DIR"
rm -f "$OUT_DIR/SHA256SUMS" "$OUT_DIR/BUILD_INFO.txt"

EXTRA_ARTIFACTS=()
if [ -s "$BUILD_DIR/WarsOfZurna-web.zip" ]; then
	EXTRA_ARTIFACTS+=("WarsOfZurna-web.zip")
fi
ANDROID_NOTE="not built"
if [ -s "$BUILD_DIR/android/WarsOfZurna.apk" ]; then
	EXTRA_ARTIFACTS+=("android/WarsOfZurna.apk")
	ANDROID_NOTE="release APK (owner-signed)"
elif [ -s "$BUILD_DIR/android/WarsOfZurna-debug.apk" ]; then
	EXTRA_ARTIFACTS+=("android/WarsOfZurna-debug.apk")
	ANDROID_NOTE="debug APK (test-signed with debug keystore)"
fi
WEB_NOTE="not built"
if [ -s "$BUILD_DIR/WarsOfZurna-web.zip" ]; then
	WEB_NOTE="present (single-threaded WebGL bundle)"
fi

TMP_SUMS="$OUT_DIR/.SHA256SUMS.tmp"
: >"$TMP_SUMS"
for name in "${ARTIFACTS[@]}"; do
	(
		cd "$BUILD_DIR"
		"${HASH_CMD[@]}" "$name"
	) >>"$TMP_SUMS"
done
for name in "${EXTRA_ARTIFACTS[@]}"; do
	(
		cd "$BUILD_DIR"
		"${HASH_CMD[@]}" "$name"
	) >>"$TMP_SUMS"
done
mv "$TMP_SUMS" "$OUT_DIR/SHA256SUMS"

{
	printf 'Wars of Zurna release manifest\n'
	printf 'version: %s\n' "$VERSION"
	printf 'build_label: %s\n' "$BUILD_LABEL"
	printf 'commit: %s\n' "$COMMIT"
	printf 'engine: %s\n' "$ENGINE"
	printf 'generated_utc: %s\n' "$DATE_UTC"
	printf 'artifacts:\n'
	for name in "${ARTIFACTS[@]}"; do
		bytes="$(wc -c <"$BUILD_DIR/$name" | tr -d ' ')"
		printf '  %s %s bytes\n' "$name" "$bytes"
	done
	for name in "${EXTRA_ARTIFACTS[@]}"; do
		bytes="$(wc -c <"$BUILD_DIR/$name" | tr -d ' ')"
		printf '  %s %s bytes\n' "$name" "$bytes"
	done
	printf 'web_build: %s\n' "$WEB_NOTE"
	printf 'android_build: %s\n' "$ANDROID_NOTE"
	printf 'checksums_file: release/SHA256SUMS\n'
	printf 'verify: (cd build && sha256sum -c release/SHA256SUMS)\n'
	printf 'note: unsigned portable release build (desktop); Windows runtime smoke is not run on Linux; web/android builds are test artifacts unless verified per docs/integration/web_android_crossplay.md.\n'
} >"$OUT_DIR/BUILD_INFO.txt"

printf 'OK manifest: %s\n' "$OUT_DIR/SHA256SUMS"
printf 'OK manifest: %s\n' "$OUT_DIR/BUILD_INFO.txt"
cat "$OUT_DIR/SHA256SUMS"
