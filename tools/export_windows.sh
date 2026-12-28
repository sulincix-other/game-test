#!/usr/bin/env bash
# Exports the Windows x86_64 client using the "Windows Client" preset.
# Output: build/WarsOfZurna.exe (single file, embedded PCK).
#
# Windows executable metadata/icon embedding is disabled in the preset
# (application/modify_resources=false) so exports are deterministic without
# rcedit; see docs/RELEASE.md to enable it.
# Env: GODOT_BIN, PROJECT_DIR, BF_SKIP_IMPORT=1 (skip headless --import).
# Exit: 0 ok | 1 export failed | 2 tool/config error | 3 matching export templates missing.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=tools/export_common.sh
source "$SCRIPT_DIR/export_common.sh"

bf_init
bf_print_header "Export Windows client"
bf_require_templates windows_release_x86_64.exe windows_debug_x86_64.exe \
	windows_release_x86_64_console.exe windows_debug_x86_64_console.exe
bf_import_project
bf_export_release "Windows Client" "build/WarsOfZurna.exe" "export_windows"
bf_log "Run on Windows x86_64: build\\WarsOfZurna.exe  (not executable on this Linux host)"
