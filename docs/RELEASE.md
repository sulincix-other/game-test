# Release, Export & Packaging

This document covers producing, versioning, smoke-testing and publishing Wars of Zurna builds. Current version: **1.5.8** (`release`), engine **Godot 4.8 stable** (verified with `4.8.stable.official.6b1d9928d`). Release docs are synced against the 1.5.8 release (scorecard Rev 132 snapshot 96.9/100 weighted 96.91); cross-platform evidence (Web + Android presets/scripts, WebSocket default transport, network touch) is in [`integration/web_android_crossplay.md`](integration/web_android_crossplay.md), WebGL benchmark evidence in [`performance/webgl_report.md`](performance/webgl_report.md). Hosted `release.yml` publishes fresh `v1.5.8` builds on the version-bump push (prior hosted releases are history); local historical clean-clone evidence `5aa0160` remains in [`integration/release_readiness.md`](integration/release_readiness.md). Companion docs: [`RELEASE_NOTES_1.5.8.md`](RELEASE_NOTES_1.5.8.md), [`RELEASE_NOTES_1.5.7.md`](RELEASE_NOTES_1.5.7.md), [`RELEASE_NOTES_1.5.6.md`](RELEASE_NOTES_1.5.6.md), [`RELEASE_NOTES_1.5.5.md`](RELEASE_NOTES_1.5.5.md), [`RELEASE_NOTES_1.5.4.md`](RELEASE_NOTES_1.5.4.md), [`RELEASE_NOTES_1.5.3.md`](RELEASE_NOTES_1.5.3.md), [`RELEASE_NOTES_1.5.2.md`](RELEASE_NOTES_1.5.2.md), [`RELEASE_NOTES_1.5.1.md`](RELEASE_NOTES_1.5.1.md), [`RELEASE_NOTES_1.5.0.md`](RELEASE_NOTES_1.5.0.md), [`RELEASE_NOTES_1.4.0.md`](RELEASE_NOTES_1.4.0.md), [`RELEASE_NOTES_1.3.0.md`](RELEASE_NOTES_1.3.0.md), [`RELEASE_NOTES_1.2.2.md`](RELEASE_NOTES_1.2.2.md), [`RELEASE_NOTES_1.2.1.md`](RELEASE_NOTES_1.2.1.md), [`RELEASE_NOTES_1.2.0.md`](RELEASE_NOTES_1.2.0.md), [`RELEASE_NOTES_1.1.0.md`](RELEASE_NOTES_1.1.0.md), [`RELEASE_NOTES_1.0.0.md`](RELEASE_NOTES_1.0.0.md), [`RELEASE_ARTIFACTS.md`](RELEASE_ARTIFACTS.md) (artifact matrix, checksums, CI release workflow, rollback), [`RELEASE_CHECKLIST.md`](RELEASE_CHECKLIST.md) (gate + sign-off log), [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md), [`CHANGELOG.md`](CHANGELOG.md), evidence in [`integration/release_readiness.md`](integration/release_readiness.md) (historical release-engineering audit).

## 1. Requirements

- Godot **4.8 stable** binary (`GODOT_BIN`, default `/home/a/test/Godot_v4.8-stable_linux.x86_64`).
- Export templates matching the engine version exactly: `$XDG_DATA_HOME/godot/export_templates/4.8.stable/` (default `~/.local/share/godot/export_templates/4.8.stable/`). Templates for another version (e.g. `4.1.3.stable`) cannot export 4.8 projects.
- `bash`, `coreutils` (`stat`, `du`, `timeout`, `unzip`, `curl`, `sha256sum` or `shasum`), `python3` (optional, only picks a free TCP port for smoke).
- Release builds write to `build/` (git-ignored); logs go to `build/logs/`; checksum manifest to `build/release/`. Templates/exported binaries/PCKs are never committed. `.gitignore` excludes `.godot/`, `build/`, `dist/`, exported binary names, `*.pck`, logs, editor noise.
- No third-party assets/addons at committed HEAD (`docs/ASSET_CREDITS.md`): procedural models (126 keys), synthesized audio, self-authored SVG cursors only.

## 2. Versioning policy, changelog & build stamp

**Versioning:** Wars of Zurna uses **Semantic Versioning** (`MAJOR.MINOR.PATCH`) for product releases. **1.0.0** is the first product release (2026-12-31): no pre-release suffix, build label `release`, shown as `RELEASE  ·  v1.0.0`. Post-1.0 rules: breaking data-format/protocol or player-facing compatibility changes bump `MAJOR`; new content/features bump `MINOR`; verified fixes bump `PATCH` (pre-release suffixes such as `-rc.1` are allowed before a tagged release). `project.godot` `config/version` is **1.5.8**; post-1.5.8 work is tracked in `docs/CHANGELOG.md`. Current release tag: **`v1.5.8`** (auto-created by `.github/workflows/release.yml` on the version-bump push to `master`; `v1.5.7`, `v1.5.6`, `v1.5.5`, `v1.5.4`, `v1.5.3`, `v1.5.2`, `v1.5.1`, `v1.5.0`, `v1.4.0`, `v1.3.0`, `v1.2.2`, `v1.2.1`, `v1.2.0`, `v1.1.0` and `v1.0.0` remain history).

**Changelog policy:** Keep a Changelog-style sections (`Added`/`Changed`/`Fixed`/`Known limitations`/`Verification`) with commit hashes and dated truth entries; one current `[Unreleased after 1.0.0]` section plus the latest released heading (`[1.0.0] — 2026-12-31`); historical pre-1.0 wave entries stay below as history. Move items to a version heading only when a release is cut and verified. Never claim uncommitted/in-progress worktree work (including active AI/UI waves) as landed.

**Bump checklist (all in one release commit):**
1. `project.godot` → `application/config/version` (`config/version`) and product `config/description`.
2. `export_presets.cfg` → Windows preset `application/file_version` / `application/product_version` (`1.0.0.0` form; Linux presets carry no resource metadata because `modify_resources=false`).
3. `scripts/infrastructure/build_info.gd` → `BUILD_LABEL` / doc examples if the channel changes; `scenes/menus/main_menu.tscn` fallback `VersionLabel`/`SubtitleLabel`.
4. No dedicated release-config/menu unit suites remain after Rev 76 pruning; verify version strings (`project.godot`, presets, `BuildInfo`, menu stamp) and boot/release smoke manually.
5. `docs/RELEASE.md` (this document), `docs/RELEASE_ARTIFACTS.md` if artifact policy changes, `docs/RELEASE_NOTES_<version>.md`, `README.md` status/version, `docs/CHANGELOG.md` new entry (date, version, commit, verification results), `docs/RELEASE_CHECKLIST.md` sign-off log, `docs/KNOWN_LIMITATIONS.md` truth refresh.
6. Re-run import, validator/hygiene, `tools/export_all.sh`, `tools/release_manifest.sh`, `SMOKE_REBUILD=0 tools/release_smoke.sh` (or full `tools/release_smoke.sh`), and record evidence.

**Build stamp:** `BuildInfo` (`scripts/infrastructure/build_info.gd`) is the read-only source for version metadata:

| Field | Source | Example (1.5.8) |
|---|---|---|
| Version | `ProjectSettings` `application/config/version` (fallback `0.0.0`) | `1.5.8` |
| Build label | `wars_of_zurna/build_label` setting when present, else constant `BUILD_LABEL` (`release`) | `release` |
| Engine | `Engine.get_version_info().string` | `4.8.stable.official.6b1d9928d` |
| Commit | `WARS_OF_ZURNA_BUILD_COMMIT` env var (normalized lowercase hex 4–40 chars), else `git rev-parse --short HEAD` when `.git` exists, else `dev` | `b9aa354` / `dev` |

- Main menu top-bar `VersionLabel` uses `BuildInfo.menu_version_text()` (`RELEASE  ·  v1.5.8`) and falls back to the same text in `main_menu.tscn`; `BuildInfo.summary()` renders `Wars of Zurna v1.5.8 (release) | Godot <engine> | commit <commit>`.
- Export scripts export `WARS_OF_ZURNA_BUILD_COMMIT` from git when available; exported binaries contain no `.git`, so at runtime they report `dev` unless `WARS_OF_ZURNA_BUILD_COMMIT` is set in the environment. `tools/release_manifest.sh` records the export commit in `BUILD_INFO.txt`.
- `BuildInfo.is_dedicated_server_build()` checks the `dedicated_server` feature tag; `is_exported_build()` checks `template`. Tests call `BuildInfo.reset_cache()` after env changes.

## 3. Export presets (`export_presets.cfg`)

| Preset | Platform | Output | Notes |
|---|---|---|---|
| `Linux Client` | `Linux` x86_64 | `build/WarsOfZurna.x86_64` | Single file, embedded PCK, runnable, main scene `res://scenes/menus/main_menu.tscn` |
| `Windows Client` | `Windows Desktop` x86_64 | `build/WarsOfZurna.exe` | Single file, embedded PCK, `application/modify_resources=false` (no embedded icon/version resources, no `rcedit`; preset declares `file_version`/`product_version` `1.5.8.0` but Godot ignores them while resource modification is off), `runnable=false` |
| `Linux Dedicated Server` | `Linux` x86_64 | `build/WarsOfZurnaServer.x86_64` | Single file, embedded PCK, `dedicated_server=true`, `custom_features="dedicated_server"`; listens with WebSocket TCP by default (`--transport=enet` optional UDP) |
| `Web` | `Web` (WebGL 2 / single-threaded) | `build/web/index.html` (+ `build/WarsOfZurna-web.zip`) | `variant/thread_support=false` (no COOP/COEP headers), `variant/extensions_support=false`, desktop VRAM compression on, mobile off, resize policy 2, focus canvas on start, experimental virtual keyboard on, icon export on, PWA off |
| `Android` | `Android` (prebuilt APK template) | `build/android/WarsOfZurna.apk` (release) / `build/android/WarsOfZurna-debug.apk` (debug) | `gradle_build/use_gradle_build=false`, ABIs `arm64-v8a` + `x86_64`, version code 16 / name `1.5.8`, package `com.warsofzurna.game`, label `Wars of Zurna`, signed, immersive, `INTERNET` permission; landscape via `display/window/handheld/orientation=0` |

Common settings: `export_filter="all_resources"`, `script_export_mode=2`, PCK encryption off, no custom templates; desktop presets use `binary_format/architecture="x86_64"` and `binary_format/embed_pck=true`. `exclude_filter="tests/*,docs/*,tools/*,source_archives/*,build/*,dist/*,*.md,AGENTS.md,export_presets.cfg"` — tests/docs/tools/build output/markdown are not shipped; `data/`, `scenes/`, `scripts/`, `assets/`, `project.godot`/compiled `project.binary` are kept. `project.godot` sets `config/icon="res://assets/ui/icon.svg"` (self-authored SVG) so Android/Web icons export without an engine error; mobile/Web settings: `emulate_mouse_from_touch=true`, `emulate_touch_from_mouse=false`, handheld orientation `0` (landscape), keep screen on, `import_etc2_astc=true`; desktop renderer default is `forward_plus` (Rev 123) while mobile/Web keep `gl_compatibility` feature overrides. `application/run/main_scene` is **not** a Godot 4.8 export option; the dedicated-server build carries the `dedicated_server` feature tag and `MainMenu.apply_launch_args()` routes straight to `res://scenes/server/dedicated_server.tscn`, so its user args go directly to `DedicatedServerConfig`.

## 4. Installing matching export templates

Official archive (Godot builds repository, 4.8-stable, ~1.35 GB):

```bash
curl -fL -o /tmp/Godot_v4.8-stable_export_templates.tpz \
  "https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz"
DEST="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/4.8.stable"
mkdir -p "$DEST"
unzip -j -o /tmp/Godot_v4.8-stable_export_templates.tpz \
  'templates/version.txt' 'templates/icudt_godot.dat' \
  'templates/linux_release.x86_64' 'templates/linux_debug.x86_64' \
  'templates/windows_release_x86_64.exe' 'templates/windows_debug_x86_64.exe' \
  'templates/windows_release_x86_64_console.exe' 'templates/windows_debug_x86_64_console.exe' \
  'templates/web_release.zip' 'templates/web_debug.zip' \
  'templates/web_nothreads_release.zip' 'templates/web_nothreads_debug.zip' \
  'templates/android_debug.apk' 'templates/android_release.apk' \
  -d "$DEST"
chmod +x "$DEST/linux_release.x86_64" "$DEST/linux_debug.x86_64"
cat "$DEST/version.txt"   # must print: 4.8.stable
```

- Extracted only into the user template directory, never into the repo. The Godot builds release had no separate `SHA256-SUMS.txt` asset at time of writing; verify source URL and `version.txt` after extraction.
- Export scripts check required template files before invoking Godot; if missing they print the expected dir/missing files/mismatched installed dirs + install steps and exit **3**. Dedicated server uses the same Linux x86_64 template as the Linux client.
- On this host `~/.local/share/godot/export_templates/4.8.stable/` is installed (linux + windows templates, `version.txt` = `4.8.stable`); `4.1.3.stable` also exists and is ignored by the scripts.

## 5. Export commands, manifest & exit codes

```bash
# Export every preset (imports once; Linux + Windows + server + Web + Android debug) -> build/
tools/export_all.sh
# Single targets: linux | windows | server | web | android
tools/export_linux.sh
tools/export_windows.sh
tools/export_dedicated_server.sh
tools/export_web.sh              # build/web/* + build/WarsOfZurna-web.zip
JAVA_HOME=/path/to/jdk17 ANDROID_HOME=/path/to/android-sdk tools/export_android.sh   # debug APK
JAVA_HOME=... ANDROID_HOME=... tools/export_android.sh --release   # requires owner release keystore env; exits 2 otherwise
tools/export_all.sh web android

# Checksums + BUILD_INFO.txt -> build/release/ (version 1.5.8, label release)
tools/release_manifest.sh
(cd build && sha256sum -c release/SHA256SUMS)

# Overrides
GODOT_BIN=/path/to/Godot_v4.8-stable_linux.x86_64 tools/export_all.sh
PROJECT_DIR=/path/to/checkout tools/export_linux.sh
WARS_OF_ZURNA_BUILD_COMMIT=<sha> tools/export_all.sh
```

Each export script: resolves project root from its location, reads version/commit, validates `GODOT_BIN` + matching templates, runs `godot --headless --path . --import` once (children skip via `BF_SKIP_IMPORT=1`), runs `godot --headless --path . --export-release "<preset>" "<output>"`, fails if artifact missing/empty or log contains `SCRIPT ERROR|ERROR:|Parse Error|Compile Error|Failed to load`, prints sizes. Logs: `build/logs/import.log`, `build/logs/export_<target>.log`.

**Exit codes (export/smoke scripts):** `0` success, `1` export/smoke failure, `2` tool/configuration error (bad `GODOT_BIN`, unknown target, bad project dir), `3` matching export templates missing (with install help; for `release_smoke.sh` the PCK/project fallback may have run — exit 3 is not a full packaged pass). `tools/release_manifest.sh`: `0` manifest written, `1` missing artifact/checksum tool, `2` usage/config.

## 6. Launching exported builds

```bash
# Linux client: main menu
./build/WarsOfZurna.x86_64

# Linux client: skirmish vs AI directly (user args after --)
./build/WarsOfZurna.x86_64 -- --skirmish --nation=aurelith --enemy-nation=ironvale

# Headless client checks
./build/WarsOfZurna.x86_64 --headless --quit-after 45
./build/WarsOfZurna.x86_64 --headless --quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale

# Exported dedicated server (boots dedicated_server.tscn directly; user args after --)
# Default listener: WebSocket TCP on port 7000 (shared by Web, Android and desktop clients).
./build/WarsOfZurnaServer.x86_64 --headless -- --port=7000 --max-rooms=16 --max-players=8 --ready-file=/tmp/wars_of_zurna_ready --verbose
# Optional ENet UDP LAN listener (desktop/Android native clients using WARS_OF_ZURNA_TRANSPORT=enet):
./build/WarsOfZurnaServer.x86_64 --headless -- --port=7000 --transport=enet --verbose

# Web build: serve build/web over plain HTTP locally (https + wss reverse proxy for internet play)
python3 -m http.server 8080 --directory build/web    # open http://localhost:8080/

# Android debug APK (test-signed with a local debug keystore; not store-ready)
adb install -r build/android/WarsOfZurna-debug.apk
adb shell monkey -p com.warsofzurna.game -c android.intent.category.LAUNCHER 1
```

**Transport:** server and clients default to **WebSocket TCP** (`--transport=websocket`, env `WARS_OF_ZURNA_TRANSPORT=websocket`), so WebGL, Android and desktop clients join the same rooms. ENet UDP stays available for desktop/LAN via `--transport=enet` on the server and `WARS_OF_ZURNA_TRANSPORT=enet` on native clients; Web exports always use WebSocket. Android emulator reaches a host-run server at `10.0.2.2` (e.g. `10.0.2.2:7000`); physical devices need the host's LAN IP. See `docs/integration/web_android_crossplay.md`.

Dedicated server user args (`DedicatedServerConfig`): `--port=N` (1024–65535, default 7000), `--max-rooms=M` (1–64, default 16), `--max-players=K` / `--max-players-per-room=K` (2–8, default 8), `--server-name=NAME` (≤32 sanitized), `--ready-file=PATH` (atomically writes `ready port=<p> max_rooms=<n>` after bind), `--reconnect-timeout=SECONDS` (default 60, clamped 5–300), `--transport=websocket|enet` (default `websocket`, env `WARS_OF_ZURNA_TRANSPORT` fallback), `--kick-cooldown=SECONDS` (0–60, default 3, transient peer-id advisory), `--password=<value>` / `WARS_OF_ZURNA_SERVER_PASSWORD` (optional shared join password, ≤128 sanitized, empty = open LAN; plaintext on ws/ENet, not accounts/TLS), `--audit-file=PATH` / `WARS_OF_ZURNA_AUDIT_FILE` (optional persistent allowlist-redacted audit log with `--audit-max-bytes`/`--audit-max-backups`; disabled by default), `--log-file=PATH` / `DEDICATED_LOG_FILE` (optional redacted event log), `--log-max-bytes`, `--log-max-backups`, `--verbose`. Bind failure exits 1. See `docs/DEDICATED_SERVER.md` and `docs/integration/server_auth_and_audit.md`; server hosts **skirmish rooms (2–8 seats)** reachable from **Multiplayer** browser. **1.0.0 is Skirmish-only:** legacy 1v1 duel mode/rooms and their legacy code/scenes/UI/tests are removed in the 1.0.0 productization wave.

**Windows artifact:** `build/WarsOfZurna.exe` is a Windows x86_64 PE32+ GUI executable (embedded PCK). Run on Windows 10/11 x86_64; user arguments use the same `--` convention. It **cannot be executed on this Linux host** (no Wine); Windows runtime verification is a separate gate (§9/§10, `release.yml` advisory job, `RELEASE_CHECKLIST.md` §6). Because `application/modify_resources=false`, the `.exe` has no embedded icon/version resource despite the preset's `1.5.1.0` metadata fields.

## 7. Release smoke test

```bash
tools/release_smoke.sh                    # imports + re-exports Linux client + server, then smokes them
SMOKE_REBUILD=0 tools/release_smoke.sh    # reuse existing build/WarsOfZurna.x86_64 + WarsOfZurnaServer.x86_64
```

With matching templates installed, the script:
1. Imports and exports `build/WarsOfZurna.x86_64` + `build/WarsOfZurnaServer.x86_64` (`SMOKE_REBUILD=0` reuses existing binaries — verify they match the commit under test, otherwise re-export).
2. Boots the exported client headless in main menu (`--quit-after 45`) and skirmish (`--quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale`).
3. Starts the exported dedicated server headless on a free port (or `SMOKE_PORT`), waits up to 15 s for `--ready-file`, verifies `ready port=<p>` content (expects `max_rooms=2`) + `listening port=<p>` log line, checks process alive, then stops it.
4. Fails if any process exits non-zero or logs `SCRIPT ERROR`, `ERROR:`, `Parse Error`, `Compile Error`, `Failed to load`. Warnings (e.g. `WARNING: 2 ObjectDB instances were leaked at exit`) are counted/printed but do not fail.
5. Prints `[PASS]`/`[FAIL]` lines, artifact sizes (incl. `WarsOfZurna.exe` presence note, never executed here) and log dir `build/logs/`.

**Observed clean-checkout smoke (2026-12-28, fresh clone of historical HEAD `5aa0160` at `/tmp/opencode/release_artifacts/clean_checkout`, `SMOKE_REBUILD=0` after `tools/export_all.sh`; not repeated at `b9aa354`):**
- `[PASS] exported client main menu (exit 0, 45 frames, 0 errors, 1 warning line(s))`
- `[PASS] exported client skirmish (exit 0, 180 frames, 0 errors, 1 warning line(s))`
- `[PASS] exported dedicated server (ready 'ready port=33185 max_rooms=2' on port 33185, process alive until stopped, 0 errors)`
- `RELEASE SMOKE PASSED`, exit 0. Historical artifact sizes: `WarsOfZurna.x86_64` 81,502,056 B; `WarsOfZurnaServer.x86_64` 81,502,136 B; `WarsOfZurna.exe` 110,218,856 B; checksums 3× OK. (The 1 warning line per client boot is the known headless `2 ObjectDB instances were leaked at exit` message; warnings are not failures.)

**Missing-templates fallback:** prints template install help, runs headless import → `--export-pack "Linux Client" build/WarsOfZurna.pck` → PCK boot via editor binary `--main-pack` (menu + skirmish) → project dedicated server scene on free port; reports result and exits **3** so callers distinguish partial verification from a passing packaged smoke. `Windows Client` is exported by `tools/export_windows.sh`/`export_all.sh` but never executed by the Linux smoke script.

## 8. Clean checkout verification

Verified 2026-12-28 on a fresh local clone of historical HEAD `5aa0160` under `/tmp/opencode/release_artifacts/clean_checkout` with no `.godot/` or `build/` directory (`docs/integration/release_readiness.md` has exact logs/commands). **Not repeated at 1.0.0 HEAD `b9aa354`** — rerun before tagging:

```bash
git clone /home/a/test/game /tmp/opencode/release_clean
cd /tmp/opencode/release_clean
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --import   # exit 0, 0 error lines
timeout 60  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --quit-after 30  # exit 0, 0 errors, only 2-ObjectDB warning
tools/export_all.sh
tools/release_manifest.sh
(cd build && sha256sum -c release/SHA256SUMS)
SMOKE_REBUILD=0 tools/release_smoke.sh
```

The README quick-start block uses the same clean-checkout import/boot/skirmish/dedicated-server/export/manifest/smoke commands.

## 9. Cross-platform support matrix and packaging decisions (1.0.0)

| Platform | Preset/build | Runtime verification | 1.0.0 policy |
|---|---|---|---|
| Linux x86_64 client | `Linux Client` → `build/WarsOfZurna.x86_64` | Exported + headless menu/skirmish smoke **PASS** historically at `5aa0160` (2026-12-28); not rerun at `b9aa354` | **Primary supported release target**; rerun clean-checkout smoke before tagging |
| Linux x86_64 dedicated server | `Linux Dedicated Server` → `build/WarsOfZurnaServer.x86_64` | Exported + headless ready-file/ENet bind/alive smoke **PASS** historically at `5aa0160` | **Supported for LAN/self-hosted community rooms**; no auth/TLS/per-IP limits/admin console (see `KNOWN_LIMITATIONS.md`) |
| Windows x86_64 client | `Windows Client` → `build/WarsOfZurna.exe` | Exported with official 4.8 template; **runtime smoke NOT run locally** (no Wine/Windows host); advisory `windows-smoke` job in `release.yml` has no recorded pass | **Unsigned portable export, runtime-unverified**; do not label Windows verified before a recorded real-host/CI pass |
| WebGL/Web | `Web` → `build/web/index.html` + `build/WarsOfZurna-web.zip` | **Working-tree build produced 2026-12-28**: exported single-threaded (0 errors), served locally, main menu rendered in headless Chrome at 1600×900 and 1280×720 (WebGL 2 compatibility, no JS/WASM/script errors); browser click-through join E2E **not automated** | Web client shares the WebSocket transport default; serve over HTTPS + `wss://` reverse proxy for internet play |
| Android (`arm64-v8a` + `x86_64`) | `Android` → debug `build/android/WarsOfZurna-debug.apk`; release `build/android/WarsOfZurna.apk` requires owner keystore | **Working-tree debug APK produced 2026-12-28** (60,676,846 B, v2/v3 debug-signed, badging verified): installed/launched on x86_64 API 35 emulator, main menu rendered in landscape and touch tap opened nation select. **No physical device test, no release-signed APK/AAB** | Debug APK is a test artifact (local debug keystore); owner release signing + Play packaging not configured; emulator software-GL logs one non-fatal SceneShader uniform-limit warning |
| iOS / macOS | No preset | Not built | Out of scope; needs macOS/Xcode templates, signing + notarization |
| Consoles | No preset | Not built | Out of scope; architecture does not block later porting, no SDK/certification planned |

- **Windows metadata:** `application/modify_resources=false` keeps CLI exports deterministic on Linux without `rcedit`; Godot ignores other `application/*` metadata options when resource modification is off, so icon/version resources are **not** embedded even though `application/product_name`/`file_description`/`file_version`/`product_version` (`1.0.0.0`) options exist. To embed them: install `rcedit`, point Godot's `rcedit` editor setting at it, set `application/modify_resources=true` in the `Windows Client` preset options, re-export.
- **Installer / code signing / notarization / auto-updater / crash reporter / storefront packaging:** **not implemented; explicitly deferred for 1.0.0.** Distribution is a **portable unsigned release** (standalone binaries + `SHA256SUMS` + `BUILD_INFO.txt`); no installer, no Authenticode/Linux signing, no macOS notarization, no auto-updater/crash reporter/storefront upload. Full rationale, risk and revisit steps are in [`RELEASE_ARTIFACTS.md`](RELEASE_ARTIFACTS.md) §4. Post-1.0 roadmap: Windows runtime smoke pass + `rcedit` metadata decision + distribution format (zip vs installer) + cost/custody decision for a code-signing certificate stored only in CI secrets. macOS requires preset + Developer ID/notarization; Linux may add a tarball/AppImage/Flatpak wrapper if needed.
- **Backup/rollback:** builds are reproducible from a commit + matching Godot 4.8 templates (`BUILD_INFO.txt`/`WARS_OF_ZURNA_BUILD_COMMIT` stamp the commit); `build/` is git-ignored and not a source of truth. Keep previous release artifacts + checksums externally; rollback = redeploy previous tagged commit/artifact + matching server binary. No database/persistent server state (rooms/tokens/chat in-memory; client settings in `user://settings.cfg`, `keybinds.cfg`, `onboarding.cfg`, `guided_tutorial.cfg`). Details: `RELEASE_ARTIFACTS.md` §5.

## 10. Known limitations

- Export templates must match engine version exactly; mismatched/missing templates exit 3 with instructions (`release_smoke.sh` fallback PCK exit 3 is not a packaged pass).
- Exported builds report commit `dev` unless `WARS_OF_ZURNA_BUILD_COMMIT` is set at runtime; `BUILD_INFO.txt` records the export commit.
- Headless client boots log `WARNING: 2 ObjectDB instances were leaked at exit` (1 warning line); known, not a smoke failure.
- **Windows runtime unverified locally** (no Wine); `build/WarsOfZurna.exe` is format-checked/presence-noted only and exports without embedded icon/version resources (`modify_resources=false`). `release.yml` `windows-smoke` is advisory (`continue-on-error`) and awaits its first verified hosted run.
- **Hosted CI runs not verified in repo records:** `.github/workflows/ci.yml` and `.github/workflows/release.yml` exist; YAML parses locally and `release.yml` commands were exercised in a clean clone at `5aa0160`, but no GitHub-hosted run log is recorded at HEAD `b9aa354`. `release.yml` artifacts are GitHub Actions artifacts (14-day retention), not published releases.
- `SMOKE_REBUILD=0` reuses whatever binaries are in `build/` (can be stale relative to HEAD); always re-export or verify checksums/export logs for a real release gate.
- Smoke covers boot + dedicated-server bind only; it does not exercise gameplay, online room joins, Windows runtime, installer or signing.
- Committed checkout has **419 scripts / 23 scenes / 216 `.tres` / 366 headless suites** (223 unit + 143 integration) at HEAD `b9aa354`; a fresh full-suite green run at HEAD is **not demonstrated**; hosted CI fast-gate job not observed on GitHub; balance loop has fresh **5/5 PASS** evidence after `66650da` (`docs/BALANCE_LOOP.md`/`docs/integration/balance_fix_ai.md`) but all 5 finishes are AI `request_resign` concessions (not elimination; FFA/2v2 first-resign policy caveat); other 9 archetypes/transport/garrison/command-layer AI/all 22 tech end-to-end effects untested; perf gate is opt-in and not in workflows.
- **Not distributed with installer/signing/auto-updater/crash reporter** (explicitly deferred); iOS/macOS/consoles out of scope.
- **Web/Android evidence scope:** Web build was only smoke-rendered in headless Chrome (no automated browser click-through join); Android evidence is an x86_64 software-GL emulator debug APK (no physical ARM device, no owner-signed release APK/AAB, no Play Store); WebSocket cross-play is verified by native real-process tests over `ws://`, not a three-surface browser+phone+desktop match. WebSocket has no built-in TLS/auth: internet play needs an `https`/`wss` reverse proxy. Details/limits: [`integration/web_android_crossplay.md`](integration/web_android_crossplay.md).
- Full product/perf/networking/testing gaps live in [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md); release summary in [`RELEASE_NOTES_1.5.2.md`](RELEASE_NOTES_1.5.2.md).

## 11. CI workflows & release pipeline

Workflows exist in `.github/workflows/` (release-engineering owned; verified locally as YAML + real script commands at `5aa0160`; hosted runs **unverified** at HEAD `b9aa354`):

1. **`ci.yml`** (`push`, `pull_request`, `workflow_dispatch`): `fast-checks` job installs pinned Godot 4.8 stable, runs `bash -n` on export/release scripts, then `tools/run_fast_checks.sh` (import → validator → 10 explicit fast unit suites → `test_code_hygiene.gd` last), uploads fast-check logs. Manual `release-smoke` job (`workflow_dispatch` input `run_release_smoke`) installs Linux templates optionally, runs `tools/release_smoke.sh`, accepts exit 3 only as the documented PCK fallback (prints notice), uploads `build/logs`.
2. **`release.yml`** (`workflow_dispatch` with `run_windows_smoke` input, or `v*` tag pushes): `release-export` job (ubuntu-latest) installs required Linux+Windows+Web+Android 4.8.stable templates, sets up JDK 17 (Android SDK from the runner image), runs `tools/export_all.sh` (all five targets) + `tools/release_manifest.sh` + checksum verification + `file`, uploads `wars-of-zurna-release` (`WarsOfZurna.x86_64`, `WarsOfZurnaServer.x86_64`, `WarsOfZurna.exe`, `WarsOfZurna-web.zip`, `build/web/index.{html,wasm,pck}`, `build/android/WarsOfZurna-debug.apk`, `release/SHA256SUMS`, `release/BUILD_INFO.txt`, 14-day retention) and export logs. Hosted run of this updated workflow is **unverified**. `linux-server-smoke` job downloads the release artifact, verifies checksums, runs `SMOKE_REBUILD=0 tools/release_smoke.sh`, uploads smoke logs. `windows-smoke` job (windows-latest, dispatch only, **advisory `continue-on-error`**) verifies SHA256 via PowerShell `Get-FileHash` and runs `WarsOfZurna.exe --headless --quit-after 45` + skirmish `--quit-after 180` on the downloaded `.exe`, uploading Windows logs. See [`RELEASE_ARTIFACTS.md`](RELEASE_ARTIFACTS.md) §3 for exact steps/outputs.
3. **Local equivalent:** `tools/run_fast_checks.sh`, `tools/export_all.sh` → `tools/release_manifest.sh` → checksum verify → `SMOKE_REBUILD=0 tools/release_smoke.sh`, and targeted `SUITES="res://tests/unit/test_combat_rules.gd" ... --script res://tests/run_suites.gd` (lean suite after Rev 76 pruning).

**Artifact retention:** keep the last N release artifact sets (recommend 5) with checksums/manifest/logs outside git; never commit binaries/PCKs. **Version stamping:** pass `WARS_OF_ZURNA_BUILD_COMMIT` at export (scripts/workflows do) and at runtime when needed; tag releases `vX.Y.Z` (current `v1.5.2`; `v1.4.0`, `v1.3.0`, `v1.2.2`, `v1.2.1`, `v1.2.0`, `v1.1.0` and `v1.0.0` are history).

## 12. Related docs

- [`RELEASE_NOTES_1.5.2.md`](RELEASE_NOTES_1.5.2.md) — player/operator-facing 1.5.2 release notes (current)
- [`RELEASE_NOTES_1.5.1.md`](RELEASE_NOTES_1.5.1.md) — 1.5.1 release notes
- [`RELEASE_NOTES_1.5.0.md`](RELEASE_NOTES_1.5.0.md) — 1.5.0 release notes
- [`RELEASE_NOTES_1.4.0.md`](RELEASE_NOTES_1.4.0.md) — historical 1.4.0 release notes
- [`RELEASE_NOTES_1.3.0.md`](RELEASE_NOTES_1.3.0.md) — historical 1.3.0 release notes
- [`RELEASE_NOTES_1.2.2.md`](RELEASE_NOTES_1.2.2.md) — historical 1.2.2 release notes
- [`RELEASE_NOTES_1.2.1.md`](RELEASE_NOTES_1.2.1.md) · [`RELEASE_NOTES_1.2.0.md`](RELEASE_NOTES_1.2.0.md) · [`RELEASE_NOTES_1.1.0.md`](RELEASE_NOTES_1.1.0.md) — historical 1.2.1/1.2.0/1.1.0 release notes
- [`RELEASE_NOTES_1.0.0.md`](RELEASE_NOTES_1.0.0.md) — historical 1.0.0 release notes
- [`RELEASE_ARTIFACTS.md`](RELEASE_ARTIFACTS.md) — artifacts, checksums, pipeline, installer/signing decision, retention/rollback
- [`RELEASE_CHECKLIST.md`](RELEASE_CHECKLIST.md) — pre-release gate checklist + sign-off log
- [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md) — authoritative 1.0.0 categorized gaps/product boundaries
- [`CHANGELOG.md`](CHANGELOG.md) — versioning/changelog history
- [`integration/release_readiness.md`](integration/release_readiness.md) — historical release-engineering audit + clean-clone verification evidence
- [`integration/release_export.md`](integration/release_export.md) — original export/smoke implementation record (historical)
- [`integration/release_docs_truth.md`](integration/release_docs_truth.md) — earlier docs truth reset at `f7dad3a` (historical)
- [`DEDICATED_SERVER.md`](DEDICATED_SERVER.md), [`NETWORKING.md`](NETWORKING.md), [`TESTING.md`](TESTING.md), [`ASSET_CREDITS.md`](ASSET_CREDITS.md)
