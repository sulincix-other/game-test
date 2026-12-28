# Release, Export & Packaging

This document covers producing, versioning, smoke-testing and publishing Bannerfall builds. Current version: **0.1.0** (`prototype`), engine **Godot 4.8 stable** (verified with `4.8.stable.official.6b1d9928d`). Historical truth reset 2026-12-28 against HEAD `5aa0160` (scorecard rev 50, 88.0/100); release commands/artifacts remain current, while project status/counts are synced in `README.md`/`KNOWN_LIMITATIONS.md` against HEAD `d3eca32` (runtime/data through `66650da`, scorecard Rev 61 91.4/100). Companion docs: [`RELEASE_ARTIFACTS.md`](RELEASE_ARTIFACTS.md) (artifact matrix, checksums, CI release workflow, rollback), [`RELEASE_CHECKLIST.md`](RELEASE_CHECKLIST.md) (gate + sign-off log), [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md), [`CHANGELOG.md`](CHANGELOG.md), evidence in [`integration/release_readiness.md`](integration/release_readiness.md).

## 1. Requirements

- Godot **4.8 stable** binary (`GODOT_BIN`, default `/home/a/test/Godot_v4.8-stable_linux.x86_64`).
- Export templates matching the engine version exactly: `$XDG_DATA_HOME/godot/export_templates/4.8.stable/` (default `~/.local/share/godot/export_templates/4.8.stable/`). Templates for another version (e.g. `4.1.3.stable`) cannot export 4.8 projects.
- `bash`, `coreutils` (`stat`, `du`, `timeout`, `unzip`, `curl`, `sha256sum` or `shasum`), `python3` (optional, only picks a free TCP port for smoke).
- Release builds write to `build/` (git-ignored); logs go to `build/logs/`; checksum manifest to `build/release/`. Templates/exported binaries/PCKs are never committed. `.gitignore` excludes `.godot/`, `build/`, `dist/`, exported binary names, `*.pck`, logs, editor noise.
- No third-party assets/addons at HEAD (`docs/ASSET_CREDITS.md`): procedural models (126 keys), synthesized audio, self-authored SVG cursors only.

## 2. Versioning policy, changelog & build stamp

**Versioning:** Bannerfall uses **SemVer-style pre-release numbering** during the prototype: `MAJOR.MINOR.PATCH` with label `prototype` (shown `PROTOTYPE · v0.1.0`). While `MAJOR == 0` the game is pre-release: minor bumps (`0.x.0`) mark milestone/wave drops, patch bumps (`0.x.y`) mark verified fix/truth releases; breaking data-format/protocol changes may occur without a major bump. Current `project.godot` `config/version` stays **0.1.0** until the first tagged release; post-baseline work is tracked under `[Unreleased]` in `docs/CHANGELOG.md` (completed items are added there when landed/verified; do not bump version for unreleased commits). Release commits should be tagged `vX.Y.Z-prototype`; **no tags exist yet** at HEAD `5aa0160`.

**Changelog policy:** Keep a Changelog-style sections (`Added`/`Changed`/`Fixed`/`Known limitations`/`Verification`) with commit hashes and dated truth entries; one `[Unreleased]` section for work after the last recorded version; move to a version heading only when a release is cut and verified. Never claim uncommitted/in-progress work (e.g. command-layer/security/lobby workstreams in the working tree) as landed.

**Bump checklist (all in one release commit):**
1. `project.godot` → `application/config/version` (`config/version`).
2. `export_presets.cfg` → Windows preset `application/file_version` / `application/product_version` (`0.1.0.0` form; Linux presets carry no resource metadata because `modify_resources=false`).
3. `tests/unit/test_release_config.gd` → `EXPECTED_VERSION`.
4. `docs/RELEASE.md` (this document), `docs/RELEASE_ARTIFACTS.md` if artifact policy changes, `README.md` status/version, `docs/CHANGELOG.md` new entry (date, version, commit, verification results), `docs/RELEASE_CHECKLIST.md` sign-off log.
5. Re-run import, targeted `test_release_config` + `test_main_menu`, `tools/export_all.sh`, `tools/release_manifest.sh`, `SMOKE_REBUILD=0 tools/release_smoke.sh`, and record evidence.

**Build stamp:** `BuildInfo` (`scripts/infrastructure/build_info.gd`) is the read-only source for version metadata:

| Field | Source | Example |
|---|---|---|
| Version | `ProjectSettings` `application/config/version` | `0.1.0` |
| Build label | `bannerfall/build_label` setting when present, else constant `BUILD_LABEL` (`prototype`) | `prototype` |
| Engine | `Engine.get_version_info().string` | `4.8.stable.official.6b1d9928d` |
| Commit | `BANNERFALL_BUILD_COMMIT` env var (normalized lowercase hex 4–40 chars), else `git rev-parse --short HEAD` when `.git` exists, else `dev` | `5aa0160` / `dev` |

- Main menu top-bar `VersionLabel` uses `BuildInfo.menu_version_text()` (`PROTOTYPE  ·  v0.1.0`); `BuildInfo.summary()` renders `Bannerfall v0.1.0 (prototype) | Godot <engine> | commit <commit>`.
- Export scripts export `BANNERFALL_BUILD_COMMIT` from git when available; exported binaries contain no `.git`, so at runtime they report `dev` unless `BANNERFALL_BUILD_COMMIT` is set in the environment. `tools/release_manifest.sh` records the export commit in `BUILD_INFO.txt`.
- `BuildInfo.is_dedicated_server_build()` checks the `dedicated_server` feature tag; `is_exported_build()` checks `template`. Tests call `BuildInfo.reset_cache()` after env changes.

## 3. Export presets (`export_presets.cfg`)

| Preset | Platform | Output | Notes |
|---|---|---|---|
| `Linux Client` | `Linux` x86_64 | `build/Bannerfall.x86_64` | Single file, embedded PCK, runnable, main scene `res://scenes/menus/main_menu.tscn` |
| `Windows Client` | `Windows Desktop` x86_64 | `build/Bannerfall.exe` | Single file, embedded PCK, `application/modify_resources=false` (no embedded icon/version resources, no `rcedit`), `runnable=false` |
| `Linux Dedicated Server` | `Linux` x86_64 | `build/BannerfallServer.x86_64` | Single file, embedded PCK, `dedicated_server=true`, `custom_features="dedicated_server"` |

Common settings: `export_filter="all_resources"`, `script_export_mode=2`, PCK encryption off, no custom templates, `binary_format/architecture="x86_64"`, `binary_format/embed_pck=true`. `exclude_filter="tests/*,docs/*,tools/*,source_archives/*,*.md,AGENTS.md,export_presets.cfg"` — tests/docs/tools/markdown are not shipped; `data/`, `scenes/`, `scripts/`, `assets/`, `project.godot`/compiled `project.binary` are kept. `application/run/main_scene` is **not** a Godot 4.8 export option; the dedicated-server build carries the `dedicated_server` feature tag and `MainMenu.apply_launch_args()` routes straight to `res://scenes/server/dedicated_server.tscn`, so its user args go directly to `DedicatedServerConfig`.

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
  -d "$DEST"
chmod +x "$DEST/linux_release.x86_64" "$DEST/linux_debug.x86_64"
cat "$DEST/version.txt"   # must print: 4.8.stable
```

- Extracted only into the user template directory, never into the repo. The Godot builds release had no separate `SHA256-SUMS.txt` asset at time of writing; verify source URL and `version.txt` after extraction.
- Export scripts check required template files before invoking Godot; if missing they print the expected dir/missing files/mismatched installed dirs + install steps and exit **3**. Dedicated server uses the same Linux x86_64 template as the Linux client.
- On this host `~/.local/share/godot/export_templates/4.8.stable/` is installed (linux + windows templates, `version.txt` = `4.8.stable`); `4.1.3.stable` also exists and is ignored by the scripts.

## 5. Export commands, manifest & exit codes

```bash
# Export every preset (imports once; Linux + Windows + server) -> build/
tools/export_all.sh
# Single targets: linux | windows | server
tools/export_linux.sh
tools/export_windows.sh
tools/export_dedicated_server.sh
tools/export_all.sh server

# Checksums + BUILD_INFO.txt -> build/release/
tools/release_manifest.sh
(cd build && sha256sum -c release/SHA256SUMS)

# Overrides
GODOT_BIN=/path/to/Godot_v4.8-stable_linux.x86_64 tools/export_all.sh
PROJECT_DIR=/path/to/checkout tools/export_linux.sh
BANNERFALL_BUILD_COMMIT=<sha> tools/export_all.sh
```

Each export script: resolves project root from its location, reads version/commit, validates `GODOT_BIN` + matching templates, runs `godot --headless --path . --import` once (children skip via `BF_SKIP_IMPORT=1`), runs `godot --headless --path . --export-release "<preset>" "<output>"`, fails if artifact missing/empty or log contains `SCRIPT ERROR|ERROR:|Parse Error|Compile Error|Failed to load`, prints sizes. Logs: `build/logs/import.log`, `build/logs/export_<target>.log`.

**Exit codes (export/smoke scripts):** `0` success, `1` export/smoke failure, `2` tool/configuration error (bad `GODOT_BIN`, unknown target, bad project dir), `3` matching export templates missing (with install help; for `release_smoke.sh` the PCK/project fallback may have run — exit 3 is not a full packaged pass). `tools/release_manifest.sh`: `0` manifest written, `1` missing artifact/checksum tool, `2` usage/config.

## 6. Launching exported builds

```bash
# Linux client: main menu
./build/Bannerfall.x86_64

# Linux client: skirmish vs AI directly (user args after --)
./build/Bannerfall.x86_64 -- --skirmish --nation=aurelith --enemy-nation=ironvale

# Headless client checks
./build/Bannerfall.x86_64 --headless --quit-after 45
./build/Bannerfall.x86_64 --headless --quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale

# Exported dedicated server (boots dedicated_server.tscn directly; user args after --)
./build/BannerfallServer.x86_64 --headless -- --port=7000 --max-rooms=16 --max-players=8 --ready-file=/tmp/bannerfall_ready --verbose
```

Dedicated server user args (`DedicatedServerConfig`): `--port=N` (1024–65535, default 7000), `--max-rooms=M` (1–64, default 16), `--max-players=K` / `--max-players-per-room=K` (2–8, default 8), `--server-name=NAME` (≤32 sanitized), `--ready-file=PATH` (atomically writes `ready port=<p> max_rooms=<n>` after bind), `--reconnect-timeout=SECONDS` (default 60, clamped 5–300), `--verbose`. Bind failure exits 1. See `docs/DEDICATED_SERVER.md`; server hosts skirmish rooms (2–8 seats) reachable from **Multiplayer** browser plus legacy 1v1 duel rooms for compatibility/tests.

**Windows artifact:** `build/Bannerfall.exe` is a Windows x86_64 PE32+ GUI executable (embedded PCK). Run on Windows 10/11 x86_64; user arguments use the same `--` convention. It **cannot be executed on this Linux host** (no Wine); Windows runtime verification is a separate gate (§9/§10, `release.yml` advisory job, `RELEASE_CHECKLIST.md` §6).

## 7. Release smoke test

```bash
tools/release_smoke.sh                    # imports + re-exports Linux client + server, then smokes them
SMOKE_REBUILD=0 tools/release_smoke.sh    # reuse existing build/Bannerfall.x86_64 + BannerfallServer.x86_64
```

With matching templates installed, the script:
1. Imports and exports `build/Bannerfall.x86_64` + `build/BannerfallServer.x86_64` (`SMOKE_REBUILD=0` reuses existing binaries — verify they match the commit under test, otherwise re-export).
2. Boots the exported client headless in main menu (`--quit-after 45`) and skirmish (`--quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale`).
3. Starts the exported dedicated server headless on a free port (or `SMOKE_PORT`), waits up to 15 s for `--ready-file`, verifies `ready port=<p>` content (expects `max_rooms=2`) + `listening port=<p>` log line, checks process alive, then stops it.
4. Fails if any process exits non-zero or logs `SCRIPT ERROR`, `ERROR:`, `Parse Error`, `Compile Error`, `Failed to load`. Warnings (e.g. `WARNING: 2 ObjectDB instances were leaked at exit`) are counted/printed but do not fail.
5. Prints `[PASS]`/`[FAIL]` lines, artifact sizes (incl. `Bannerfall.exe` presence note, never executed here) and log dir `build/logs/`.

**Observed clean-checkout smoke (2026-12-28, fresh clone of HEAD `5aa0160` at `/tmp/opencode/release_artifacts/clean_checkout`, `SMOKE_REBUILD=0` after `tools/export_all.sh`):**
- `[PASS] exported client main menu (exit 0, 45 frames, 0 errors, 1 warning line(s))`
- `[PASS] exported client skirmish (exit 0, 180 frames, 0 errors, 1 warning line(s))`
- `[PASS] exported dedicated server (ready 'ready port=33185 max_rooms=2' on port 33185, process alive until stopped, 0 errors)`
- `RELEASE SMOKE PASSED`, exit 0. Artifacts: `Bannerfall.x86_64` 81,502,056 B; `BannerfallServer.x86_64` 81,502,136 B; `Bannerfall.exe` 110,218,856 B; checksums 3× OK. (The 1 warning line per client boot is the known headless `2 ObjectDB instances were leaked at exit` message; warnings are not failures.)

**Missing-templates fallback:** prints template install help, runs headless import → `--export-pack "Linux Client" build/Bannerfall.pck` → PCK boot via editor binary `--main-pack` (menu + skirmish) → project dedicated server scene on free port; reports result and exits **3** so callers distinguish partial verification from a passing packaged smoke. `Windows Client` is exported by `tools/export_windows.sh`/`export_all.sh` but never executed by the Linux smoke script.

## 8. Clean checkout verification

Verified 2026-12-28 on a fresh local clone of HEAD `5aa0160` under `/tmp/opencode/release_artifacts/clean_checkout` with no `.godot/` or `build/` directory (`docs/integration/release_readiness.md` has exact logs/commands):

```bash
git clone /home/a/test/game /tmp/opencode/release_artifacts/clean_checkout
cd /tmp/opencode/release_artifacts/clean_checkout
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --import   # exit 0, 0 error lines
timeout 60  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --quit-after 30  # exit 0, 0 errors, only 2-ObjectDB warning
tools/export_all.sh
tools/release_manifest.sh
(cd build && sha256sum -c release/SHA256SUMS)
SMOKE_REBUILD=0 tools/release_smoke.sh
```

The README quick-start block uses the same clean-checkout import/boot/skirmish/dedicated-server/export/manifest/smoke commands.

## 9. Cross-platform matrix and packaging decisions

| Platform | Preset/build | Runtime verification | Policy |
|---|---|---|---|
| Linux x86_64 client | `Linux Client` → `build/Bannerfall.x86_64` | Exported + headless menu/skirmish smoke **PASS** (clean clone, 2026-12-28) | Primary verified target for v0.1.0 prototype |
| Linux x86_64 dedicated server | `Linux Dedicated Server` → `build/BannerfallServer.x86_64` | Exported + headless ready-file/ENet bind/alive smoke **PASS** | Supported for LAN/self-hosted rooms; no admin/ops hardening yet |
| Windows x86_64 client | `Windows Client` → `build/Bannerfall.exe` | Exported with official 4.8 template; **runtime smoke NOT run locally** (no Wine/Windows host); advisory `windows-smoke` job in `release.yml` untested | Exportable preview artifact only until a real Windows host/CI run passes; do not label Windows "verified" before then |
| macOS | No preset | Not built | Out of scope for v0.1.0; would need macOS template, universal/arch packaging, Developer ID signing + notarization, runtime smoke |
| Consoles | No preset | Not built | Out of scope; architecture does not block later porting, no SDK/certification planned |

- **Windows metadata:** `application/modify_resources=false` keeps CLI exports deterministic on Linux without `rcedit`; Godot ignores other `application/*` metadata options when resource modification is off, so icon/version resources are **not** embedded even though `application/product_name`/`file_description`/version options exist. To embed them: install `rcedit`, point Godot's `rcedit` editor setting at it, set `application/modify_resources=true` in the `Windows Client` preset options, re-export.
- **Installer / code signing / notarization / auto-updater / crash reporter / storefront packaging:** **not implemented; explicitly deferred/out of scope for v0.1.0 prototype.** Ship unsigned portable binaries; no installer, no Authenticode/Linux signing, no macOS notarization, no auto-updater/crash reporter. Full rationale, risk and revisit steps are in [`RELEASE_ARTIFACTS.md`](RELEASE_ARTIFACTS.md) §4. Revisit before public downloadable release: Windows runtime smoke pass + `rcedit` metadata decision + distribution format (zip vs installer) + cost/custody decision for a code-signing certificate stored only in CI secrets. macOS requires preset + Developer ID/notarization; Linux may add a tarball/AppImage/Flatpak wrapper if needed.
- **Backup/rollback:** builds are reproducible from a commit + matching Godot 4.8 templates (`BUILD_INFO.txt`/`BANNERFALL_BUILD_COMMIT` stamp the commit); `build/` is git-ignored and not a source of truth. Keep previous release artifacts + checksums externally; rollback = redeploy previous tagged commit/artifact + matching server binary. No database/persistent server state (rooms/tokens/chat in-memory; client settings in `user://settings.cfg`, `keybinds.cfg`, `onboarding.cfg`, `guided_tutorial.cfg`). Release commits should be tagged; no tags existed at HEAD. Details: `RELEASE_ARTIFACTS.md` §5.

## 10. Known limitations

- Export templates must match engine version exactly; mismatched/missing templates exit 3 with instructions (release_smoke fallback PCK exit 3 is not a packaged pass).
- Exported builds report commit `dev` unless `BANNERFALL_BUILD_COMMIT` is set at runtime; `BUILD_INFO.txt` records the export commit.
- Headless client boots log `WARNING: 2 ObjectDB instances were leaked at exit` (1 warning line); known, not a smoke failure.
- **Windows runtime unverified locally** (no Wine); `build/Bannerfall.exe` is format-checked/presence-noted only. `release.yml` `windows-smoke` is advisory (`continue-on-error`) and awaits its first verified hosted run.
- **Hosted CI runs not verified in repo records:** `.github/workflows/ci.yml` and `.github/workflows/release.yml` exist; YAML parses locally and `release.yml` commands were exercised in a clean clone, but no GitHub-hosted run log is recorded at HEAD. `release.yml` artifacts are GitHub Actions artifacts (14-day retention), not published releases.
- `SMOKE_REBUILD=0` reuses whatever binaries are in `build/` (can be stale relative to HEAD); always re-export or verify checksums/export logs for a real release gate.
- Smoke covers boot + dedicated-server bind only; it does not exercise gameplay, online room joins, Windows runtime, installer or signing.
- Checkout has **355 headless suites** (217 unit + 138 integration) at HEAD `d3eca32` (runtime/data through `66650da`); full-suite green at HEAD is not demonstrated, hosted CI fast-gate job not yet observed on GitHub, balance loop has fresh **5/5 PASS** evidence after `66650da` (`docs/BALANCE_LOOP.md`/`docs/integration/balance_fix_ai.md`; AI `request_resign` concession caveat: all 5 finishes via `request_resign`, not elimination; other 9 archetypes/transport/garrison/command-layer AI/all 22 tech end-to-end effects untested), fixture sweep queued; no perf regression gate enforced in workflows.
- Product/perf/networking/testing gaps live in [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md).

## 11. CI workflows & release pipeline

Workflows exist in `.github/workflows/` (owned by release engineering; verified locally as YAML + real script commands; hosted runs unverified at HEAD):

1. **`ci.yml`** (`push`, `pull_request`, `workflow_dispatch`): `fast-checks` job installs pinned Godot 4.8 stable, runs `bash -n` on export/release scripts, then `tools/run_fast_checks.sh` (import → validator → 12 explicit fast unit suites (102 tests observed in TEST-CI run) → shared-HUD parity integration → `test_code_hygiene.gd` last), uploads fast-check logs. Manual `release-smoke` job (`workflow_dispatch` input `run_release_smoke`) installs Linux templates optionally, runs `tools/release_smoke.sh`, accepts exit 3 only as the documented PCK fallback (prints notice), uploads `build/logs`.
2. **`release.yml`** (`workflow_dispatch` with `run_windows_smoke` input, or `v*` tag pushes): `release-export` job (ubuntu-latest) installs required Linux+Windows 4.8.stable templates, runs `tools/export_all.sh` + `tools/release_manifest.sh` + checksum verification + `file`, uploads `bannerfall-release` (`Bannerfall.x86_64`, `BannerfallServer.x86_64`, `Bannerfall.exe`, `release/SHA256SUMS`, `release/BUILD_INFO.txt`, 14-day retention) and export logs. `linux-server-smoke` job downloads the release artifact, verifies checksums, runs `SMOKE_REBUILD=0 tools/release_smoke.sh`, uploads smoke logs. `windows-smoke` job (windows-latest, dispatch only, **advisory `continue-on-error`**) verifies SHA256 via PowerShell `Get-FileHash` and runs `Bannerfall.exe --headless --quit-after 45` + skirmish `--quit-after 180` on the downloaded `.exe`, uploading Windows logs. See [`RELEASE_ARTIFACTS.md`](RELEASE_ARTIFACTS.md) §3 for exact steps/outputs.
3. **Local equivalent:** `tools/run_fast_checks.sh`, `tools/export_all.sh` → `tools/release_manifest.sh` → checksum verify → `SMOKE_REBUILD=0 tools/release_smoke.sh`, and targeted `SUITES="res://tests/unit/test_release_config.gd" ... --script res://tests/run_suites.gd`.

**Artifact retention:** keep the last N release artifact sets (recommend 5) with checksums/manifest/logs outside git; never commit binaries/PCKs. **Version stamping:** pass `BANNERFALL_BUILD_COMMIT` at export (scripts/workflows do) and at runtime when needed; tag releases `vX.Y.Z-prototype`.

## 12. Related docs

- [`RELEASE_ARTIFACTS.md`](RELEASE_ARTIFACTS.md) — artifacts, checksums, pipeline, installer/signing decision, retention/rollback
- [`RELEASE_CHECKLIST.md`](RELEASE_CHECKLIST.md) — pre-release gate checklist + sign-off log
- [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md) — categorized known gaps
- [`CHANGELOG.md`](CHANGELOG.md) — versioning/changelog history
- [`integration/release_readiness.md`](integration/release_readiness.md) — current truth audit + clean-clone verification evidence
- [`integration/release_export.md`](integration/release_export.md) — original export/smoke implementation record (historical)
- [`integration/release_docs_truth.md`](integration/release_docs_truth.md) — earlier docs truth reset at `f7dad3a` (historical)
- [`DEDICATED_SERVER.md`](DEDICATED_SERVER.md), [`NETWORKING.md`](NETWORKING.md), [`TESTING.md`](TESTING.md), [`ASSET_CREDITS.md`](ASSET_CREDITS.md)
