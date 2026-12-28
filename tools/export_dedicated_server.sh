#!/usr/bin/env bash
# Exports the headless Linux x86_64 dedicated server using the
# "Linux Dedicated Server" preset. Output: build/WarsOfZurnaServer.x86_64.
#
# The preset tags the build with the `dedicated_server` custom feature, so the
# exported binary boots res://scenes/server/dedicated_server.tscn directly (the
# main-menu router skips the menu when that feature is present).
# Env: GODOT_BIN, PROJECT_DIR, BF_SKIP_IMPORT=1 (skip headless --import).
# Exit: 0 ok | 1 export failed | 2 tool/config error | 3 matching export templates missing.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=tools/export_common.sh
source "$SCRIPT_DIR/export_common.sh"

bf_init
bf_print_header "Export Linux dedicated server"
bf_require_templates linux_release.x86_64 linux_debug.x86_64
bf_import_project
bf_export_release "Linux Dedicated Server" "build/WarsOfZurnaServer.x86_64" "export_dedicated_server"
bf_log "Run: ./build/WarsOfZurnaServer.x86_64 --headless -- --port=7000 --max-rooms=16 [--ready-file=/tmp/ready] [--verbose]"
