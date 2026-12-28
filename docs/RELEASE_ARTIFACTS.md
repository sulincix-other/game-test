# Release Artifacts, Checksums & Publishing — Wars of Zurna

Release-engineering reference for what Wars of Zurna produces, how it is built/verified, and how artifacts are published or rolled back. Related: [`RELEASE.md`](RELEASE.md) (policy/commands), [`RELEASE_NOTES_1.0.0.md`](RELEASE_NOTES_1.0.0.md), [`RELEASE_CHECKLIST.md`](RELEASE_CHECKLIST.md) (gate), [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md), [`CHANGELOG.md`](CHANGELOG.md), evidence in [`integration/release_readiness.md`](integration/release_readiness.md). Current version: **1.0.0** (`release`), pinned engine **Godot 4.8-stable** (`4.8.stable.official.6b1d9928d`). Release docs synced against committed HEAD `b9aa354` (scorecard Rev 67, 92.8/100); local export/checksum/smoke evidence is historical `5aa0160` (2026-12-28) and was not repeated at `b9aa354` — rerun the checklist before tagging.

## 1. Artifact matrix

| Artifact | Preset | Platform / format | Produced by | Verification status |
|---|---|---|---|---|
| `build/WarsOfZurna.x86_64` | `Linux Client` | Linux x86_64 ELF, embedded PCK | `tools/export_linux.sh` / `export_all.sh` | **Verified historically at `5aa0160` (2026-12-28)**: clean-clone export + headless menu 45 frames + skirmish 180 frames smoke PASS (0 errors, 1 known ObjectDB warning each). Not re-exported/re-smoked at HEAD `b9aa354` |
| `build/WarsOfZurnaServer.x86_64` | `Linux Dedicated Server` | Linux x86_64 ELF headless, `dedicated_server` feature tag | `tools/export_dedicated_server.sh` / `export_all.sh` | **Verified historically at `5aa0160` (2026-12-28)**: clean-clone export + ready-file/ENet bind/alive smoke PASS (0 errors). Not re-exported/re-smoked at HEAD `b9aa354` |
| `build/WarsOfZurna.exe` | `Windows Client` | Windows x86_64 PE32+ GUI, embedded PCK | `tools/export_windows.sh` / `export_all.sh` | **Export format verified only at `5aa0160`**; runtime smoke **NOT run locally** (no Wine/Windows host); 1.0.0 Windows is an **unsigned portable export, runtime-unverified**. CI path: advisory `windows-smoke` job in `release.yml` (no recorded hosted pass) |
| `build/release/SHA256SUMS` | — | `sha256sum`-format checksums (artifact names relative to `build/`) | `tools/release_manifest.sh` | **Verified historically at `5aa0160`**: `(cd build && sha256sum -c release/SHA256SUMS)` → 3× OK; rerun for 1.0.0 artifacts |
| `build/release/BUILD_INFO.txt` | — | Version, label, commit, engine, UTC timestamp, artifact bytes, verify hint | `tools/release_manifest.sh` | **Verified historically at `5aa0160`** (clean-clone manifest inspected); 1.0.0 manifest records `version: 1.0.0`, `build_label: release` when generated |
| `build/logs/*.log` | — | `import.log`, `export_*.log`, `smoke_*.log` | export/smoke scripts | Uploaded by CI (`release-export-logs`, `release-smoke-logs`); git-ignored |

`build/` is git-ignored (`.gitignore`: `build/`, `dist/`, `*.pck`, exported binary names, logs). Templates and exported binaries are never committed.

## 2. Local release build & verification

```bash
# 0. Requirements: Godot 4.8-stable binary (GODOT_BIN) + matching export templates
#    in $XDG_DATA_HOME/godot/export_templates/4.8.stable/ (see docs/RELEASE.md §4)

# 1. Headless import (also run by export_common.sh)
timeout 120 "$GODOT_BIN" --headless --path . --import

# 2. Export all three artifacts into build/ (or export_linux/windows/dedicated_server.sh)
WARS_OF_ZURNA_BUILD_COMMIT="$(git rev-parse --short HEAD)" tools/export_all.sh

# 3. Generate SHA256SUMS + BUILD_INFO.txt
WARS_OF_ZURNA_BUILD_COMMIT="$(git rev-parse --short HEAD)" tools/release_manifest.sh

# 4. Verify checksums
(cd build && sha256sum -c release/SHA256SUMS)

# 5. Packaged Linux client + dedicated-server smoke (reuse just-exported binaries)
SMOKE_REBUILD=0 tools/release_smoke.sh

# 6. Format check (Linux host)
file build/WarsOfZurna.x86_64 build/WarsOfZurnaServer.x86_64 build/WarsOfZurna.exe
```

- `tools/release_manifest.sh [output_dir]` fails (exit 1) if any of the three artifacts is missing/empty or no `sha256sum`/`shasum` tool exists; exit 2 on bad project dir. It reads version from `project.godot` `config/version` (`1.0.0`), label from `wars_of_zurna/build_label` (default `release`), commit from `WARS_OF_ZURNA_BUILD_COMMIT` (otherwise git short HEAD, otherwise `dev`), engine string from `GODOT_BIN --version` when executable. Its manifest note reads `unsigned portable release build; Windows runtime smoke is not run on Linux.`
- `SHA256SUMS` lists artifact names relative to `build/`; verify from `build/` (Linux: `sha256sum -c release/SHA256SUMS`; Windows PowerShell: `Get-FileHash -Algorithm SHA256` per file, used in `release.yml`).
- `release_smoke.sh` exits 0 only on full packaged Linux client (menu + skirmish) and exported dedicated-server (ready file + bind + alive) smoke. Missing 4.8.stable templates trigger the PCK/project fallback and exit **3** — that is **not** a packaged release pass.
- **Observed clean-checkout run (historical: 2026-12-28, clone of `5aa0160` at `/tmp/opencode/release_artifacts/clean_checkout`, no `.godot/`/`build/` before start; NOT repeated at HEAD `b9aa354`):** `--import` exit 0 (0 error lines); headless menu boot exit 0 (only known 2-ObjectDB warning); `export_all.sh` exit 0 in ~tens of seconds: `WarsOfZurna.x86_64` 81,502,056 bytes, `WarsOfZurna.exe` 110,218,856 bytes, `WarsOfZurnaServer.x86_64` 81,502,136 bytes; `release_manifest.sh` exit 0; checksum verification 3× OK; `SMOKE_REBUILD=0 release_smoke.sh` exit 0 (`[PASS]` menu 45f 0 err/1 warning, skirmish 180f 0 err/1 warning, server ready `max_rooms=2` + alive 0 err; `RELEASE SMOKE PASSED`). Formats: both Linux binaries ELF 64-bit LSB pie x86-64; Windows exe PE32+ GUI x86-64. Exact logs: [`integration/release_readiness.md`](integration/release_readiness.md).

## 3. CI release workflow (`.github/workflows/release.yml`)

Triggers: `workflow_dispatch` (input `run_windows_smoke`, default true) and `push` tags `v*`. Permissions: `contents: read` only. Concurrency per workflow/ref (no cancel-in-progress for releases). Pinned Godot `4.8-stable` official Linux binary + `Godot_v4.8-stable_export_templates.tpz` (same URLs as `ci.yml`).

| Job | Runner | What it does | Outputs |
|---|---|---|---|
| `release-export` | `ubuntu-latest` | Installs Godot 4.8 + **required** Linux+Windows templates; `bash -n` all export/release scripts; `WARS_OF_ZURNA_BUILD_COMMIT=${{ github.sha }} bash tools/export_all.sh`; `bash tools/release_manifest.sh`; `(cd build && sha256sum -c release/SHA256SUMS)`; `file` format report | Uploads `wars-of-zurna-release` (`WarsOfZurna.x86_64`, `WarsOfZurnaServer.x86_64`, `WarsOfZurna.exe`, `release/SHA256SUMS`, `release/BUILD_INFO.txt`, retention 14 days) + `release-export-logs` (`build/logs`) |
| `linux-server-smoke` | `ubuntu-latest` | Downloads `wars-of-zurna-release` into `build/`; verifies SHA256SUMS; runs `SMOKE_REBUILD=0 bash tools/release_smoke.sh` (Linux templates installed for template check) | Uploads `release-smoke-logs` |
| `windows-smoke` | `windows-latest` | Only on `workflow_dispatch` when `run_windows_smoke=true`; downloads `wars-of-zurna-release`; verifies SHA256 via PowerShell `Get-FileHash`; runs `WarsOfZurna.exe --headless --quit-after 45` (menu) and `--quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale`, fails on non-zero exit or `SCRIPT ERROR`/`ERROR:`/`Parse Error`/`Compile Error`/`Failed to load` lines | Uploads `windows-smoke-logs` (retention 14 days) |

**Honesty:** `windows-smoke` is marked `continue-on-error: true` (advisory) and has **never been executed locally** (no Wine/Windows host); it also awaits its first verified GitHub-hosted run before anyone labels Windows runtime "verified". Remove `continue-on-error` only after a recorded green run with logs. The whole `release.yml` workflow has been YAML-parsed locally and its script commands were exercised in the clean-checkout run above, but the hosted GitHub Actions run itself is **not yet verified** in repo records. `ci.yml` remains the per-push fast gate + manual Linux release-smoke workflow (unchanged).

## 4. Installer / code-signing decision (v1.0.0 release)

**Decision: ship the portable, unsigned 1.0.0 release bundle (standalone binaries + `SHA256SUMS` + `BUILD_INFO.txt`); do not build an installer or code-sign yet.** No installer (NSIS/MSI/AppImage/Flatpak/tarball wrapper) exists; no Windows Authenticode signing, Linux signing or macOS notarization; no auto-updater or crash reporter. Artifacts are the standalone binaries produced by the scripts above plus checksums/manifest; operators may attach them to a release record or wrap them in a plain zip archive. OS SmartScreen/Gatekeeper warnings are expected for unsigned downloads. This is a deliberate 1.0.0 product-distribution decision, not an unfinished pre-release caveat.

**Rationale:** 1.0.0 is distributed as a self-hosted/LAN-oriented portable release; there is no signed installer pipeline, certificate/key custody process or CI secret store configured, no GitHub-hosted release run verified, and Windows runtime is still unverified. Adding signing/installer infrastructure now would add secret-management and maintenance burden before a verified Windows distribution channel exists.

**Post-1.0 roadmap / revisit triggers:**
1. Windows runtime smoke passes on a real Windows host/CI (`windows-smoke` green, logs recorded in `RELEASE_CHECKLIST.md`); resolve `application/modify_resources=false` / `rcedit` icon/version embedding decision (`docs/RELEASE.md` §9) — note the 1.0.0 preset declares `1.0.0.0` version fields but does not embed them while resource modification is off.
2. Decide post-1.0 distribution format (plain zip of portable binaries vs per-platform installer) and record it here + `RELEASE_CHECKLIST.md`.
3. Only if signing is approved post-1.0: provision certificate in CI secret store, sign `WarsOfZurna.exe` with `signtool` (or Linux artifacts with `gpg`/minisign), verify signature timestamps, store public verification steps; keep unsigned dev builds distinguishable. Never commit certificates or passwords.
4. macOS/consoles remain out of scope for 1.0.0 until presets + Developer ID/notarization or SDK certification are planned (`docs/RELEASE.md` §9).

## 5. Publishing, retention & rollback

- **Artifact store:** GitHub Actions artifact `wars-of-zurna-release` (14-day retention) is a build verification artifact, not a permanent distribution channel. For a tagged release, attach the same artifact bundle + `SHA256SUMS` + `BUILD_INFO.txt` + export/smoke logs to the release record outside git; **do not commit binaries to the repo**.
- **Recommended retention:** keep the last 5 release artifact sets (binaries + checksums + manifest + logs) in external storage/artifact store; rollback = redeploy previous tagged commit artifacts (Linux client + matching server binary) with matching Godot 4.8 templates. Server rooms/tokens/chat are in-memory only; client settings live under `user://` (`settings.cfg`, `keybinds.cfg`, `onboarding.cfg`, `guided_tutorial.cfg`); no database migrations.
- **Tags/versioning:** 1.0.0 release commit should be tagged **`v1.0.0`** and pushed per owner policy (no tags exist yet at HEAD `b9aa354`; tagging/pushing is not performed by automated agents); version bump checklist and changelog policy live in `docs/RELEASE.md` §2 and `docs/CHANGELOG.md`.
- **Rollback verification:** confirm the previous commit's `tools/release_smoke.sh`/CI records and checksum manifest before redeploying; record rollback reason + commit in `CHANGELOG.md`/`RELEASE_CHECKLIST.md` sign-off log.

## 6. Known gaps

- Windows runtime smoke not executed locally; `windows-smoke` CI job advisory/untested; no Windows icon/version resources embedded (`modify_resources=false`), so 1.0.0 Windows is an **unsigned portable export, runtime-unverified**.
- Hosted GitHub Actions runs (`ci.yml`, `release.yml`) not yet verified; `release.yml` export job executes real commands validated locally in a clean clone (historical `5aa0160`), not on GitHub-hosted runners.
- Clean-checkout export/checksum/packaged smoke evidence is historical `5aa0160` (2026-12-28), not repeated at 1.0.0 HEAD `b9aa354` in the release-docs pass; smoke covers boot + server bind only (not gameplay/online joins/Windows/installer/signing).
- Full-suite green at HEAD `b9aa354` (419 scripts, 23 scenes, 216 `.tres`, 366 headless suites) is not demonstrated; targeted release suites/validator/hygiene results are logged in `docs/RELEASE_CHECKLIST.md`; perf regression gate is opt-in and not in workflows; balance PASS has the AI `request_resign` concession caveat.
- No installer, code signing, notarization, auto-updater, crash reporter, or storefront packaging — deliberate 1.0.0 portable-unsigned distribution decision, post-1.0 roadmap above.
- Exported binaries report commit `dev` unless `WARS_OF_ZURNA_BUILD_COMMIT` is set at runtime (env not baked into binary); `BUILD_INFO.txt` records the export commit.
- `SMOKE_REBUILD=0` reuses existing binaries (release workflow verifies checksums but not rebuild determinism).
- macOS/consoles have no presets/builds.
- Full product gaps/product boundaries: [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md); 1.0.0 scope summary: [`RELEASE_NOTES_1.0.0.md`](RELEASE_NOTES_1.0.0.md).
