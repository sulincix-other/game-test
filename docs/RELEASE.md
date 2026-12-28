# Release, Export & Packaging

This document covers producing, versioning, smoke-testing and publishing Bannerfall builds. Current version: **0.1.0** (`prototype`), engine **Godot 4.8 stable** (verified with `4.8.stable.official.6b1d9928d`). Truth reset 2026-12-28 against baseline commit `26a8a8f` / HEAD `f7dad3a`. Pre-release gate checklist: [`RELEASE_CHECKLIST.md`](RELEASE_CHECKLIST.md); categorized gaps: [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md); change history: [`CHANGELOG.md`](CHANGELOG.md).

## 1. Requirements

- Godot **4.8 stable** binary (`GODOT_BIN`, default `/home/a/test/Godot_v4.8-stable_linux.x86_64`).
- Export templates matching the engine version exactly. Godot resolves templates from `$XDG_DATA_HOME/godot/export_templates/<major>.<minor>.<status>/` (default `~/.local/share/godot/export_templates/4.8.stable/`). Templates for another version (for example `4.1.3.stable`) cannot export 4.8 projects.
- `bash`, `coreutils` (`stat`, `du`, `timeout`, `unzip`, `curl`) and `python3` (optional, used only to pick a free TCP port for the smoke test).
- Release builds write to `build/` (git-ignored). Exported binaries and templates are never committed. `build/Bannerfall.pck` is also git-ignored (`*.pck`); it is produced only by the missing-templates fallback smoke.
- Current repository has no third-party assets/addons (`docs/ASSET_CREDITS.md`); `.gitignore` excludes `.godot/`, `build/`, `dist/`, exported binary names, `*.pck`, logs and editor noise.

## 2. Versioning policy and build stamp

**Policy:** Bannerfall uses **Semantic Versioning-style pre-release numbering** during the prototype: `MAJOR.MINOR.PATCH` with the build label `prototype` (shown as `PROTOTYPE · v0.1.0`). While `MAJOR == 0` the game is pre-release: minor bumps (`0.x.0`) mark milestone/wave drops, patch bumps (`0.x.y`) mark verified fix/truth releases, and breaking save/data-format or protocol changes may happen without a major bump. A `1.0.0` release requires the release checklist gates (including Windows runtime verification where shipped, CI artifacts, known-limitations review and signing decision) to pass. Release commits should be tagged `vX.Y.Z-prototype` (no tags exist yet at baseline). No date-based or build-number scheme is used.

**Bump checklist (all in one commit):**

1. `project.godot` → `application/config/version` (`config/version`).
2. `export_presets.cfg` → Windows preset `application/file_version` / `application/product_version` (`0.1.0.0` form; Linux presets carry no version metadata because `modify_resources=false`).
3. `tests/unit/test_release_config.gd` → `EXPECTED_VERSION`.
4. `docs/RELEASE.md` (this document), `README.md` status/version lines, `docs/CHANGELOG.md` new entry (date, version, commit summary, verification results).
5. Re-run import, targeted `test_release_config` + `test_main_menu`, and `tools/release_smoke.sh`; record evidence in `docs/RELEASE_CHECKLIST.md` sign-off log.

**Build stamp:** `BuildInfo` (`scripts/infrastructure/build_info.gd`) is the single read-only source for version metadata:

| Field | Source | Example |
|---|---|---|
| Version | `ProjectSettings` `application/config/version` (`project.godot` `config/version`) | `0.1.0` |
| Build label | `bannerfall/build_label` setting when present, else constant `BUILD_LABEL` | `prototype` |
| Engine | `Engine.get_version_info().string` | `4.8.stable.official.6b1d9928d` |
| Commit | `BANNERFALL_BUILD_COMMIT` env var, else `git rev-parse --short HEAD` when `.git` is next to the project, else `dev` | `f7dad3a` / `dev` |

- The main menu top-bar `VersionLabel` is refreshed from `BuildInfo.menu_version_text()` (`PROTOTYPE  ·  v0.1.0`).
- `BuildInfo.summary()` renders `Bannerfall v0.1.0 (prototype) | Godot <engine> | commit <commit>` for logs and smoke output.
- `tools/export_*.sh` and `tools/release_smoke.sh` export `BANNERFALL_BUILD_COMMIT` (from git when available) into the build environment. Exported binaries do not contain `.git`, so they report `dev` at runtime unless `BANNERFALL_BUILD_COMMIT` is set in the environment; set it at runtime when you need the commit stamp in a deployed binary.
- `BuildInfo.is_dedicated_server_build()` checks the `dedicated_server` feature tag; `is_exported_build()` checks the `template` feature. Tests call `BuildInfo.reset_cache()` after changing env vars.

## 3. Export presets (`export_presets.cfg`)

| Preset | Platform | Output | Notes |
|---|---|---|---|
| `Linux Client` | `Linux` (x86_64) | `build/Bannerfall.x86_64` | Single file, embedded PCK, runnable, main scene `res://scenes/menus/main_menu.tscn` |
| `Windows Client` | `Windows Desktop` (x86_64) | `build/Bannerfall.exe` | Single file, embedded PCK, `application/modify_resources=false` (no embedded icon/version resources; no `rcedit`) |
| `Linux Dedicated Server` | `Linux` (x86_64) | `build/BannerfallServer.x86_64` | Single file, embedded PCK, `dedicated_server=true`, `custom_features="dedicated_server"` |

Common preset settings:

- `export_filter="all_resources"`, `script_export_mode=2` (compressed binary tokens), PCK encryption off, no custom templates (`custom_template/debug=""`, `custom_template/release=""`).
- `exclude_filter="tests/*,docs/*,tools/*,source_archives/*,*.md,AGENTS.md,export_presets.cfg"`: test, doc, tool and markdown files are not shipped. `data/`, `scenes/`, `scripts/`, `assets/`, `project.godot` and the compiled `project.binary` are kept.
- `application/run/main_scene` is **not** an export option in Godot 4.8, so all presets keep `res://scenes/menus/main_menu.tscn` as the project main scene. The dedicated server binary carries the `dedicated_server` feature tag; `MainMenu.apply_launch_args()` checks `BuildInfo.is_dedicated_server_build()` first and immediately routes to `res://scenes/server/dedicated_server.tscn`, so the server binary needs no `--dedicated-server` flag and its user arguments go straight to `DedicatedServerConfig`.

## 4. Installing matching export templates

Official archive (Godot builds repository, 4.8-stable release, verified reachable on 2026-12-28, ~1.35 GB):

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
  -d "$DEST"
chmod +x "$DEST/linux_release.x86_64" "$DEST/linux_debug.x86_64"
cat "$DEST/version.txt"   # must print: 4.8.stable
```

- The archive is extracted only into the user's template directory, never into the repository.
- The Godot builds release page did not publish a separate `SHA256-SUMS.txt` asset for 4.8-stable at the time of writing; verify you downloaded from `github.com/godotengine/godot-builds` and check `version.txt` after extraction.
- Export scripts check for the required template files before invoking Godot. If they are missing, the scripts print the expected directory, the missing files, any mismatched installed template directories and these install steps, then exit with code **3**.
- The dedicated server preset uses the same Linux x86_64 template as the Linux client.
- On this host, `~/.local/share/godot/export_templates/4.8.stable/` is installed and both `4.1.3.stable` and `4.8.stable` directories exist; only `4.8.stable` is used by these scripts.

## 5. Export commands

```bash
# Export every preset (imports once, ~20 s with warm caches; builds Linux + Windows + server)
tools/export_all.sh

# Export one target (linux | windows | server)
tools/export_linux.sh
tools/export_windows.sh
tools/export_dedicated_server.sh
tools/export_all.sh server

# Overrides
GODOT_BIN=/path/to/Godot_v4.8-stable_linux.x86_64 tools/export_all.sh
PROJECT_DIR=/path/to/checkout tools/export_linux.sh
```

Each script:

1. Resolves the project root from its own location, reads the project version and short git commit.
2. Validates `GODOT_BIN` and the matching template directory.
3. Runs `godot --headless --path . --import` once (skipped for child scripts via `BF_SKIP_IMPORT=1`), logging to `build/logs/import.log`.
4. Runs `godot --headless --path . --export-release "<preset>" "<output>"`, logging to `build/logs/export_<target>.log`.
5. Fails (exit 1) if the artifact is missing/empty or the export log contains engine/script errors, then prints artifact sizes (`du -h` + exact bytes).

**Exit codes:** `0` success, `1` export failure, `2` tool/configuration error (bad `GODOT_BIN`, unknown target), `3` matching export templates missing (with install help).

## 6. Launching exported builds

```bash
# Linux client: main menu
./build/Bannerfall.x86_64

# Linux client: skirmish vs AI directly (user args go after --)
./build/Bannerfall.x86_64 -- --skirmish --nation=aurelith --enemy-nation=ironvale

# Headless client checks (menu and skirmish boot, then quit)
./build/Bannerfall.x86_64 --headless --quit-after 45
./build/Bannerfall.x86_64 --headless --quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale

# Exported dedicated server (boots dedicated_server.tscn directly; user args after --)
./build/BannerfallServer.x86_64 --headless -- --port=7000 --max-rooms=16 --max-players=8 --ready-file=/tmp/bannerfall_ready --verbose
```

Dedicated server user arguments (parsed by `DedicatedServerConfig`): `--port=N` (1024–65535, default 7000), `--max-rooms=M` (1–64, default 16), `--max-players=K` / `--max-players-per-room=K` (2–8, default 8), `--server-name=NAME` (≤32 sanitized), `--ready-file=PATH` (atomically writes `ready port=<p> max_rooms=<n>` after bind), `--reconnect-timeout=SECONDS` (default 60, clamped 5–300), `--verbose`. If binding fails the server exits with code 1. See `docs/DEDICATED_SERVER.md` for protocol details; the server hosts skirmish rooms (2–8 seats) reachable from the client **Multiplayer** browser plus legacy 1v1 duel rooms for compatibility/tests.

**Windows artifact:** `build/Bannerfall.exe` is a Windows x86_64 GUI executable (PE32+) with an embedded PCK. Run it on Windows 10/11 x86_64; user arguments use the same `--` convention. It **cannot be executed on this Linux build host** (no Wine installed); Windows runtime verification is a separate gate (see §9/§11).

## 7. Release smoke test

```bash
tools/release_smoke.sh              # imports + re-exports Linux client + server, then smokes them
SMOKE_REBUILD=0 tools/release_smoke.sh   # reuse existing build/Bannerfall.x86_64 + BannerfallServer.x86_64
```

With matching templates installed, the script:

1. Imports the project and exports `build/Bannerfall.x86_64` and `build/BannerfallServer.x86_64` (export once per run; `SMOKE_REBUILD=0` reuses existing binaries — verify they are fresh enough for the commit under test, otherwise re-export).
2. Boots the exported client headless in the main menu (`--quit-after 45`) and in a skirmish (`--quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale`).
3. Starts the exported dedicated server headless with a free port (or `SMOKE_PORT`), waits up to 15 s for `--ready-file`, verifies the `ready port=<p>` content (expects `max_rooms=2`) and the `listening port=<p>` log line, checks the process is alive, then stops it.
4. Fails if any process exits non-zero or logs `SCRIPT ERROR`, `ERROR:`, `Parse Error`, `Compile Error` or `Failed to load`. Warnings (e.g. `WARNING: 2 ObjectDB instances were leaked at exit`) are counted and printed but do not fail the smoke.
5. Prints per-check `[PASS]`/`[FAIL]` lines, artifact sizes (including `build/Bannerfall.exe` presence note, never executed here) and the log directory `build/logs/`.

**Observed baseline smoke (2026-12-28, `SMOKE_REBUILD=0`, existing builds from 02:55 warm-exported before HEAD `f7dad3a`):**

- `[PASS] exported client main menu (exit 0, 45 frames, 0 errors, 1 warning line(s))`
- `[PASS] exported client skirmish (exit 0, 180 frames, 0 errors, 1 warning line(s))`
- `[PASS] exported dedicated server (ready 'ready port=<free port> max_rooms=2', process alive until stopped, 0 errors)`
- `RELEASE SMOKE PASSED`, exit 0. (The 1 warning line is the known headless `2 ObjectDB instances were leaked at exit` message; the earlier release-export note recorded 0 warnings on the skirmish boot, now observed 1 — both are warnings, not failures.) Logs: `build/logs/smoke_*.log`.

**Missing-templates fallback:** prints template install help, runs a fallback flow (headless import, `--export-pack "Linux Client" build/Bannerfall.pck`, PCK boot through the Godot editor binary via `--main-pack` for menu + skirmish, and the project dedicated server scene from `res://scenes/server/dedicated_server.tscn`), reports the fallback result and exits **3** so callers can distinguish "partial verification only" from a passing packaged smoke. `Windows Client` is exported by `tools/export_windows.sh` / `export_all.sh` but never executed by the Linux smoke test.

## 8. Clean checkout verification

Verified 2026-12-28 on a fresh local clone of `f7dad3a` under `/tmp/opencode/docs_clean_checkout` with no `.godot/` or `build/` directory (`docs/integration/release_docs_truth.md` has exact logs):

```bash
git clone /home/a/test/game /tmp/opencode/docs_clean_checkout
cd /tmp/opencode/docs_clean_checkout
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --import   # exit 0, no errors
timeout 60  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --quit-after 30  # exit 0, 0 errors, only 2-ObjectDB warning

# Release-gate commands on a full checkout:
SUITES="res://tests/unit/test_release_config.gd,res://tests/unit/test_main_menu.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd
tools/export_all.sh
tools/release_smoke.sh
```

The README quick-start block uses the same clean-checkout import/boot/skirmish/export/smoke commands (with `cd` to the checkout path); it is verified against the fresh clone above.

## 9. Cross-platform matrix and packaging decisions

| Platform | Preset/build | Runtime verification | Policy |
|---|---|---|---|
| Linux x86_64 client | `Linux Client` → `build/Bannerfall.x86_64` | Exported + headless menu/skirmish smoke **PASS** on Linux host | Primary verified target for v0.1.0 prototype |
| Linux x86_64 dedicated server | `Linux Dedicated Server` → `build/BannerfallServer.x86_64` | Exported + headless ready-file/ENet bind smoke **PASS** | Supported for LAN/self-hosted rooms; no admin/ops hardening yet |
| Windows x86_64 client | `Windows Client` → `build/Bannerfall.exe` | Exported with official 4.8 template; **runtime smoke NOT run** (no Wine/Windows host here) | Exportable preview artifact only until a Windows 10/11 host or CI runner runs the smoke checklist; do not label Windows "verified" before then |
| macOS | No preset | Not built | Out of scope for v0.1.0 prototype; would need macOS template, universal/arch packaging, Developer ID signing + notarization, and runtime smoke |
| Consoles | No preset | Not built | Out of scope; architecture (Godot 4.8, presentation/domain split, headless server) does not block later porting, but platform SDKs/certification/store services are not planned for prototype |

- **Windows metadata:** `application/modify_resources=false` keeps CLI exports deterministic on Linux without `rcedit`; Godot ignores the other `application/*` metadata options when resource modification is off, so the executable icon and version resources are not embedded even though `application/product_name`/`file_description`/version options are present. To embed them, install `rcedit`, point Godot's `rcedit` editor setting at it, set `application/modify_resources=true` in the `Windows Client` preset options, and re-export.
- **Installer / code signing / notarization / auto-updater / crash reporter / storefront packaging:** **not implemented and deferred/out of scope for the v0.1.0 prototype** (explicit decision). No installer exists (artifacts are portable binaries/PCK embedded); no code signing (Windows Authenticode, Linux signing) or macOS notarization; no auto-updater; no crash reporter. Revisit triggers before any public downloadable release: a Windows distribution requires a Windows runtime smoke pass and an Authenticode signing certificate/decision; macOS requires a preset + Developer ID/notarization; Linux may ship a tarball or AppImage/Flatpak wrapper if users need one. Any such addition must be documented here and added to `RELEASE_CHECKLIST.md`.
- **Backup/rollback:** builds are reproducible from a commit + matching Godot 4.8 templates (`BANNERFALL_BUILD_COMMIT` stamps the commit); `build/` is git-ignored and not a source of truth. Keep previous release artifacts + checksums in external storage/artifact store; rollback = redeploy the previous tagged commit/artifact and matching server binary. There is no database/persistent server state (rooms/tokens/chat are in-memory; client settings live in local `user://settings.cfg`/`keybinds.cfg`/`onboarding.cfg`). Release commits should be tagged; no tags existed at baseline. Server operators should back up config/launch scripts and keep the prior binary until smoke passes.

## 10. Known limitations

- Export templates must match the engine version exactly; a mismatched template directory produces exit code 3 with instructions.
- Exported builds report commit `dev` unless `BANNERFALL_BUILD_COMMIT` is set at runtime.
- The menu/skirmish headless boot logs `WARNING: 2 ObjectDB instances were leaked at exit`; pre-existing and not treated as a smoke failure (warnings are counted and printed).
- Windows runtime (input/rendering/audio/network) is unverified; `build/Bannerfall.exe` is only format-checked and never executed on the Linux host. No Wine is installed.
- No automated CI workflow exists at baseline `f7dad3a`; artifacts must currently be produced manually with `tools/export_all.sh` / `tools/release_smoke.sh`.
- `SMOKE_REBUILD=0` reuses whatever binaries are in `build/`; they can be stale relative to the working tree/HEAD. Always re-export for a real release gate.
- Smoke covers boot + dedicated server bind only; it does not exercise gameplay, online room joins, Windows runtime, installer or signing.
- Full categorized product/engineering limitations (hero RPG/relics, command layer, networking parity, performance, testing fixtures) live in [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md).

## 11. CI artifact recommendation (owned by TEST-CI workflow; no `.github/` in this task)

No `.github/` workflow exists in the repository at baseline `f7dad3a`; the automated CI workflow is owned by the TEST-CI workstream (do not claim CI exists until it lands). Recommended pipeline stages and artifacts for that workflow / any external CI:

1. **Fast gate (every push/PR, Linux, Godot 4.8):** `--headless --import` (0 errors) → content validator (exit 0) → targeted/fast unit+integration selection → `test_code_hygiene.gd` last. On failure, rerun only the failing test/suite per AGENTS §0.2 and publish the log.
2. **Network gate (scheduled/nightly or network changes):** the five `tests/multiplayer/run_*_test.sh` E2E scripts on localhost.
3. **Release job (tag/manual):** install 4.8.stable templates (or cache them) → `tools/export_all.sh` → `tools/release_smoke.sh` (full re-export; `BANNERFALL_BUILD_COMMIT=$GITHUB_SHA`/commit) → publish artifacts with `SHA256SUMS` and logs:
   - `build/Bannerfall.x86_64` (Linux client), `build/BannerfallServer.x86_64` (Linux dedicated server), `build/Bannerfall.exe` (Windows client preview), `build/logs/export_*.log`, `build/logs/smoke_*.log`, plus the commit/version stamp (`git rev-parse HEAD`, `BuildInfo.version()`).
   - Recommended retention: keep the last N release artifact sets (e.g. 5) with checksums and release notes from `docs/CHANGELOG.md`; publish to a release/artifact bucket rather than committing binaries.
4. **Windows runtime job (recommended future gate):** run `build/Bannerfall.exe --headless --quit-after 45` and the skirmish boot + dedicated-server smoke on a Windows runner before labeling a Windows build verified; record result in `RELEASE_CHECKLIST.md`.
5. **Version stamping:** pass the commit via `BANNERFALL_BUILD_COMMIT` at export and runtime (`BuildInfo.summary()` prints it); tag releases as `vX.Y.Z-prototype`.

## 12. Related docs

- [`RELEASE_CHECKLIST.md`](RELEASE_CHECKLIST.md) — pre-release gate checklist + sign-off log
- [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md) — categorized known gaps
- [`CHANGELOG.md`](CHANGELOG.md) — feature waves/commits
- [`integration/release_export.md`](integration/release_export.md) — original export/smoke implementation record (historical details, some pre-fix notes)
- [`integration/release_docs_truth.md`](integration/release_docs_truth.md) — this docs truth reset + clean-checkout verification evidence
- [`DEDICATED_SERVER.md`](DEDICATED_SERVER.md), [`NETWORKING.md`](NETWORKING.md), [`TESTING.md`](TESTING.md), [`ASSET_CREDITS.md`](ASSET_CREDITS.md)
