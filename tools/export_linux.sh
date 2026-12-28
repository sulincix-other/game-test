#!/usr/bin/env bash
# Exports the Linux x86_64 client using the "Linux Client" preset.
# Output: build/WarsOfZurna.x86_64 (single file, embedded PCK).
#
# Env: GODOT_BIN, PROJECT_DIR, BF_SKIP_IMPORT=1 (skip headless --import).
# Exit: 0 ok | 1 export failed | 2 tool/config error | 3 matching export templates missing.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=tools/export_common.sh
source "$SCRIPT_DIR/export_common.sh"

bf_init
bf_print_header "Export Linux client"
bf_require_templates linux_release.x86_64 linux_debug.x86_64
bf_import_project
bf_export_release "Linux Client" "build/WarsOfZurna.x86_64" "export_linux"
bf_log "Run: ./build/WarsOfZurna.x86_64"
bf_log "     ./build/WarsOfZurna.x86_64 -- --skirmish --nation=aurelith --enemy-nation=ironvale"
