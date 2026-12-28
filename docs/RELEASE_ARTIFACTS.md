# Release Artifacts, Checksums & Publishing — Bannerfall

Release-engineering reference for what Bannerfall produces, how it is built/verified, and how artifacts are published or rolled back. Related: [`RELEASE.md`](RELEASE.md) (policy/commands), [`RELEASE_CHECKLIST.md`](RELEASE_CHECKLIST.md) (gate), [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md), [`CHANGELOG.md`](CHANGELOG.md), evidence in [`integration/release_readiness.md`](integration/release_readiness.md). Current version: **0.1.0** (`prototype`), pinned engine **Godot 4.8-stable** (`4.8.stable.official.6b1d9928d`), truth reset against HEAD `5aa0160`.

## 1. Artifact matrix

| Artifact | Preset | Platform / format | Produced by | Verification status |
|---|---|---|---|---|
| `build/Bannerfall.x86_64` | `Linux Client` | Linux x86_64 ELF, embedded PCK | `tools/export_linux.sh` / `export_all.sh` | **Verified 2026-12-28**: clean-clone export + headless menu 45 frames + skirmish 180 frames smoke PASS (0 errors, 1 known ObjectDB warning each) |
| `build/BannerfallServer.x86_64` | `Linux Dedicated Server` | Linux x86_64 ELF headless, `dedicated_server` feature tag | `tools/export_dedicated_server.sh` / `export_all.sh` | **Verified 2026-12-28**: clean-clone export + ready-file/ENet bind/alive smoke PASS (0 errors) |
| `build/Bannerfall.exe` | `Windows Client` | Windows x86_64 PE32+ GUI, embedded PCK | `tools/export_windows.sh` / `export_all.sh` | **Export verified only**; runtime smoke **NOT run locally** (no Wine/Windows host). CI path: advisory `windows-smoke` job in `release.yml` |
| `build/release/SHA256SUMS` | — | `sha256sum`-format checksums (artifact names relative to `build/`) | `tools/release_manifest.sh` | **Verified**: `(cd build && sha256sum -c release/SHA256SUMS)` → 3× OK |
| `build/release/BUILD_INFO.txt` | — | Version, label, commit, engine, UTC timestamp, artifact bytes, verify hint | `tools/release_manifest.sh` | **Verified** (clean-clone manifest inspected) |
| `build/logs/*.log` | — | `import.log`, `export_*.log`, `smoke_*.log` | export/smoke scripts | Uploaded by CI (`release-export-logs`, `release-smoke-logs`); git-ignored |

`build/` is git-ignored (`.gitignore`: `build/`, `dist/`, `*.pck`, exported binary names, logs). Templates and exported binaries are never committed.

## 2. Local release build & verification

```bash
# 0. Requirements: Godot 4.8-stable binary (GODOT_BIN) + matching export templates
#    in $XDG_DATA_HOME/godot/export_templates/4.8.stable/ (see docs/RELEASE.md §4)

# 1. Headless import (also run by export_common.sh)
timeout 120 "$GODOT_BIN" --headless --path . --import

# 2. Export all three artifacts into build/ (or export_linux/windows/dedicated_server.sh)
BANNERFALL_BUILD_COMMIT="$(git rev-parse --short HEAD)" tools/export_all.sh

# 3. Generate SHA256SUMS + BUILD_INFO.txt
BANNERFALL_BUILD_COMMIT="$(git rev-parse --short HEAD)" tools/release_manifest.sh

# 4. Verify checksums
(cd build && sha256sum -c release/SHA256SUMS)

# 5. Packaged Linux client + dedicated-server smoke (reuse just-exported binaries)
SMOKE_REBUILD=0 tools/release_smoke.sh

# 6. Format check (Linux host)
file build/Bannerfall.x86_64 build/BannerfallServer.x86_64 build/Bannerfall.exe
```

- `tools/release_manifest.sh [output_dir]` fails (exit 1) if any of the three artifacts is missing/empty or no `sha256sum`/`shasum` tool exists; exit 2 on bad project dir. It reads version from `project.godot` `config/version`, label from `bannerfall/build_label` (default `prototype`), commit from `BANNERFALL_BUILD_COMMIT` (otherwise git short HEAD, otherwise `dev`), engine string from `GODOT_BIN --version` when executable.
- `SHA256SUMS` lists artifact names relative to `build/`; verify from `build/` (Linux: `sha256sum -c release/SHA256SUMS`; Windows PowerShell: `Get-FileHash -Algorithm SHA256` per file, used in `release.yml`).
- `release_smoke.sh` exits 0 only on full packaged Linux client (menu + skirmish) and exported dedicated-server (ready file + bind + alive) smoke. Missing 4.8.stable templates trigger the PCK/project fallback and exit **3** — that is **not** a packaged release pass.
- **Observed clean-checkout run (2026-12-28, clone of HEAD `5aa0160` at `/tmp/opencode/release_artifacts/clean_checkout`, no `.godot/`/`build/` before start):** `--import` exit 0 (0 error lines); headless menu boot exit 0 (only known 2-ObjectDB warning); `export_all.sh` exit 0 in ~tens of seconds: `Bannerfall.x86_64` 81,502,056 bytes, `Bannerfall.exe` 110,218,856 bytes, `BannerfallServer.x86_64` 81,502,136 bytes; `release_manifest.sh` exit 0; checksum verification 3× OK; `SMOKE_REBUILD=0 release_smoke.sh` exit 0 (`[PASS]` menu 45f 0 err/1 warning, skirmish 180f 0 err/1 warning, server ready `max_rooms=2` + alive 0 err; `RELEASE SMOKE PASSED`). Formats: both Linux binaries ELF 64-bit LSB pie x86-64; Windows exe PE32+ GUI x86-64. Exact logs: [`integration/release_readiness.md`](integration/release_readiness.md).

## 3. CI release workflow (`.github/workflows/release.yml`)

Triggers: `workflow_dispatch` (input `run_windows_smoke`, default true) and `push` tags `v*`. Permissions: `contents: read` only. Concurrency per workflow/ref (no cancel-in-progress for releases). Pinned Godot `4.8-stable` official Linux binary + `Godot_v4.8-stable_export_templates.tpz` (same URLs as `ci.yml`).

| Job | Runner | What it does | Outputs |
|---|---|---|---|
| `release-export` | `ubuntu-latest` | Installs Godot 4.8 + **required** Linux+Windows templates; `bash -n` all export/release scripts; `BANNERFALL_BUILD_COMMIT=${{ github.sha }} bash tools/export_all.sh`; `bash tools/release_manifest.sh`; `(cd build && sha256sum -c release/SHA256SUMS)`; `file` format report | Uploads `bannerfall-release` (`Bannerfall.x86_64`, `BannerfallServer.x86_64`, `Bannerfall.exe`, `release/SHA256SUMS`, `release/BUILD_INFO.txt`, retention 14 days) + `release-export-logs` (`build/logs`) |
| `linux-server-smoke` | `ubuntu-latest` | Downloads `bannerfall-release` into `build/`; verifies SHA256SUMS; runs `SMOKE_REBUILD=0 bash tools/release_smoke.sh` (Linux templates installed for template check) | Uploads `release-smoke-logs` |
| `windows-smoke` | `windows-latest` | Only on `workflow_dispatch` when `run_windows_smoke=true`; downloads `bannerfall-release`; verifies SHA256 via PowerShell `Get-FileHash`; runs `Bannerfall.exe --headless --quit-after 45` (menu) and `--quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale`, fails on non-zero exit or `SCRIPT ERROR`/`ERROR:`/`Parse Error`/`Compile Error`/`Failed to load` lines | Uploads `windows-smoke-logs` (retention 14 days) |

**Honesty:** `windows-smoke` is marked `continue-on-error: true` (advisory) and has **never been executed locally** (no Wine/Windows host); it also awaits its first verified GitHub-hosted run before anyone labels Windows runtime "verified". Remove `continue-on-error` only after a recorded green run with logs. The whole `release.yml` workflow has been YAML-parsed locally and its script commands were exercised in the clean-checkout run above, but the hosted GitHub Actions run itself is **not yet verified** in repo records. `ci.yml` remains the per-push fast gate + manual Linux release-smoke workflow (unchanged).

## 4. Installer / code-signing decision (v0.1.0 prototype)

**Decision: ship portable, unsigned prototype archives; do not build an installer or code-sign yet.** No installer (NSIS/MSI/AppImage/Flatpak/tarball wrapper) exists; no Windows Authenticode signing, Linux signing or macOS notarization; no auto-updater or crash reporter. Artifacts are standalone binaries/zip-style deliverables produced by the scripts above; OS SmartScreen/Gatekeeper warnings are expected for unsigned downloads.

**Rationale:** prototype phase, no release signing certificate/key custody process or CI secret store configured, no public downloadable Windows/Linux release yet, and Windows runtime is unverified. Adding signing/installer infrastructure now would add secret-management and maintenance burden without a verified distribution channel.

**Revisit triggers / steps before any public downloadable release:**
1. Windows runtime smoke passes on a real Windows host/CI (`windows-smoke` green, logs recorded in `RELEASE_CHECKLIST.md`); resolve `application/modify_resources=false` / `rcedit` icon/version embedding decision (`docs/RELEASE.md` §9).
2. Decide distribution format (e.g. zip archive of portable binaries vs per-platform installer) and record it here + `RELEASE_CHECKLIST.md`.
3. Only if signing is approved: provision certificate in CI secret store, sign `Bannerfall.exe` with `signtool` (or Linux artifacts with `gpg`/minisign), verify signature timestamps, store public verification steps; keep unsigned dev builds distinguishable. Never commit certificates or passwords.
4. macOS/consoles remain out of scope until presets + Developer ID/notarization or SDK certification are planned (`docs/RELEASE.md` §9).

## 5. Publishing, retention & rollback

- **Artifact store:** GitHub Actions artifact `bannerfall-release` (14-day retention) is a build verification artifact, not a permanent distribution channel. For a tagged release, attach the same artifact bundle + `SHA256SUMS` + `BUILD_INFO.txt` + export/smoke logs to the release record outside git; **do not commit binaries to the repo**.
- **Recommended retention:** keep the last 5 release artifact sets (binaries + checksums + manifest + logs) in external storage/artifact store; rollback = redeploy previous tagged commit artifacts (Linux client + matching server binary) with matching Godot 4.8 templates. Server rooms/tokens/chat are in-memory only; client settings live under `user://` (`settings.cfg`, `keybinds.cfg`, `onboarding.cfg`, `guided_tutorial.cfg`); no database migrations.
- **Tags/versioning:** release commits should be tagged `vX.Y.Z-prototype` (no tags exist yet at HEAD `5aa0160`); version bump checklist and changelog policy live in `docs/RELEASE.md` §2 and `docs/CHANGELOG.md`.
- **Rollback verification:** confirm the previous commit's `tools/release_smoke.sh`/CI records and checksum manifest before redeploying; record rollback reason + commit in `CHANGELOG.md`/`RELEASE_CHECKLIST.md` sign-off log.

## 6. Known gaps

- Windows runtime smoke not executed locally; `windows-smoke` CI job advisory/untested; no Windows icon/version resources embedded (`modify_resources=false`).
- Hosted GitHub Actions runs (`ci.yml`, `release.yml`) not yet verified; `release.yml` export job executes real commands validated locally in a clean clone.
- No installer, code signing, notarization, auto-updater, crash reporter, or storefront packaging (explicitly deferred above).
- Exported binaries report commit `dev` unless `BANNERFALL_BUILD_COMMIT` is set at runtime (env not baked into binary); `BUILD_INFO.txt` records the export commit.
- Smoke covers boot + server bind only, not gameplay/online joins/Windows; `SMOKE_REBUILD=0` reuses existing binaries (release workflow verifies checksums but not rebuild determinism).
- macOS/consoles have no presets/builds.
