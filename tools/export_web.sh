#!/usr/bin/env bash
# Exports the WebGL/Web client using the "Web" preset (WebSocket transport,
# single-threaded variant so no COOP/COEP shared-memory headers are required).
# Output: build/web/index.html + index.wasm + index.pck + sidecar files,
#         plus build/WarsOfZurna-web.zip (portable bundle when python3 exists).
#
# Runs: godot --headless --export-release "Web" build/web/index.html (via export_common.sh).
# Serve locally with:  python3 -m http.server 8080 --directory build/web
# then open http://localhost:8080/ (deploy over HTTPS for wss:// servers).
#
# Env: GODOT_BIN, PROJECT_DIR, BF_SKIP_IMPORT=1 (skip headless --import).
# Exit: 0 ok | 1 export failed | 2 tool/config error | 3 matching export templates missing.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=tools/export_common.sh
source "$SCRIPT_DIR/export_common.sh"

WEB_DIR="build/web"
WEB_INDEX="$WEB_DIR/index.html"
WEB_ZIP="build/WarsOfZurna-web.zip"

bf_init
bf_print_header "Export Web client"
bf_require_templates web_release.zip web_debug.zip web_nothreads_release.zip web_nothreads_debug.zip
bf_import_project
rm -rf "$PROJECT_DIR/$WEB_DIR"
bf_export_release "Web" "$WEB_INDEX" "export_web"

for companion in "$WEB_DIR/index.wasm" "$WEB_DIR/index.pck"; do
	if [ ! -s "$PROJECT_DIR/$companion" ]; then
		bf_err "ERROR: Web export is incomplete: missing or empty $companion (log: $LOG_DIR/export_web.log)"
		exit "$BF_EXIT_FAIL"
	fi
	bf_print_artifact "$companion"
done

if command -v python3 >/dev/null 2>&1; then
	rm -f "$PROJECT_DIR/$WEB_ZIP"
	python3 - "$PROJECT_DIR/$WEB_DIR" "$PROJECT_DIR/$WEB_ZIP" <<'PY'
import os
import sys
import zipfile

src, dst = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(dst, "w", compression=zipfile.ZIP_DEFLATED) as archive:
    for name in sorted(os.listdir(src)):
        path = os.path.join(src, name)
        if os.path.isfile(path):
            info = zipfile.ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            with open(path, "rb") as handle:
                archive.writestr(info, handle.read())
PY
	bf_print_artifact "$WEB_ZIP"
fi
bf_log "Run: python3 -m http.server 8080 --directory build/web  # then open http://localhost:8080/"
bf_log "Note: single-threaded Web build (variant/thread_support=false); no shared-memory headers needed."
