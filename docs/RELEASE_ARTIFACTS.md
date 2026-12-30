# Release Artifacts, Checksums & Publishing — Wars of Zurna

Release-engineering reference for what Wars of Zurna produces, how it is built/verified, and how artifacts are published or rolled back. Related: [`RELEASE.md`](RELEASE.md) (policy/commands), [`RELEASE_NOTES_1.5.2.md`](RELEASE_NOTES_1.5.2.md), [`RELEASE_NOTES_1.5.1.md`](RELEASE_NOTES_1.5.1.md), [`RELEASE_NOTES_1.5.0.md`](RELEASE_NOTES_1.5.0.md), [`RELEASE_NOTES_1.4.0.md`](RELEASE_NOTES_1.4.0.md), [`RELEASE_NOTES_1.3.0.md`](RELEASE_NOTES_1.3.0.md), [`RELEASE_NOTES_1.2.2.md`](RELEASE_NOTES_1.2.2.md), [`RELEASE_NOTES_1.2.1.md`](RELEASE_NOTES_1.2.1.md), [`RELEASE_NOTES_1.2.0.md`](RELEASE_NOTES_1.2.0.md), [`RELEASE_NOTES_1.1.0.md`](RELEASE_NOTES_1.1.0.md), [`RELEASE_NOTES_1.0.0.md`](RELEASE_NOTES_1.0.0.md) (historical), [`RELEASE_CHECKLIST.md`](RELEASE_CHECKLIST.md) (gate), [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md), [`CHANGELOG.md`](CHANGELOG.md), evidence in [`integration/release_readiness.md`](integration/release_readiness.md), WebGL benchmark evidence in [`performance/webgl_report.md`](performance/webgl_report.md). Current version: **1.5.2** (`release`), pinned engine **Godot 4.8-stable** (`4.8.stable.official.6b1d9928d`). Release docs synced for **1.5.2** (scorecard Rev 101 snapshot 96.9/100 weighted 96.91; release metadata Rev 102); hosted `release.yml` publishes fresh 1.5.2 artifacts on the version-bump push, while historical local export/checksum/smoke evidence remains `5aa0160`/1.1.0 and the 1.2.0/1.2.1 hosted smoke results are recorded in `RELEASE_CHECKLIST.md` and `integration/github_release_pages.md`.

## 1. Artifact matrix

| Artifact | Preset | Platform / format | Produced by | Verification status |
|---|---|---|---|---|
| `build/WarsOfZurna.x86_64` | `Linux Client` | Linux x86_64 ELF, embedded PCK | `tools/export_linux.sh` / `export_all.sh` | **Verified historically at `5aa0160` (2026-12-28)**: clean-clone export + headless menu 45 frames + skirmish 180 frames smoke PASS (0 errors, 1 known ObjectDB warning each). Not re-exported/re-smoked at HEAD `b9aa354` |
| `build/WarsOfZurnaServer.x86_64` | `Linux Dedicated Server` | Linux x86_64 ELF headless, `dedicated_server` feature tag | `tools/export_dedicated_server.sh` / `export_all.sh` | **Verified historically at `5aa0160` (2026-12-28)**: clean-clone export + ready-file/ENet bind/alive smoke PASS (0 errors). Not re-exported/re-smoked at HEAD `b9aa354` |
| `build/WarsOfZurna.exe` | `Windows Client` | Windows x86_64 PE32+ GUI, embedded PCK | `tools/export_windows.sh` / `export_all.sh` | **Export format verified only at `5aa0160`**; runtime smoke **NOT run locally** (no Wine/Windows host); 1.0.0 Windows is an **unsigned portable export, runtime-unverified**. CI path: advisory `windows-smoke` job in `release.yml` (no recorded hosted pass) |
| `build/WarsOfZurna-web.zip` (+ `build/web/index.html`, `index.wasm`, `index.pck`, sidecars) | `Web` | Single-threaded WebGL 2 bundle (no COOP/COEP requirement) | `tools/export_web.sh` / `export_all.sh web` | **Working-tree build verified 2026-12-28** (uncommitted wave): exported clean, served via `python3 -m http.server`, real main menu rendered in headless Chrome 1600×900 and 1280×720 with no JS/WASM/script errors. Browser click-through join E2E not automated; see [`integration/web_android_crossplay.md`](integration/web_android_crossplay.md) |
| `build/android/WarsOfZurna-debug.apk` (release path `build/android/WarsOfZurna.apk`) | `Android` | APK, `arm64-v8a` + `x86_64`, `com.warsofzurna.game`, version 1.5.5 (code 13) | `tools/export_android.sh` (debug default; `--release` requires owner keystore env) | **Working-tree debug APK verified 2026-12-28** (uncommitted wave): 60,676,846 B, `apksigner` v2/v3 verified (local **debug** keystore), `aapt2` badging checked, installed/launched on x86_64 API 35 emulator, main menu rendered in landscape and touch tap opened nation select. **No physical device test, no owner-signed release APK/AAB** |
| `build/release/SHA256SUMS` | — | `sha256sum`-format checksums (artifact names relative to `build/`; 3 desktop artifacts required, Web zip + Android APK added when present) | `tools/release_manifest.sh` | **Verified historically at `5aa0160`** for 3 desktop artifacts (`sha256sum -c` 3× OK); optional Web/Android inclusion verified 2026-12-28 with simulated files in `/tmp/opencode/manifest_sim` (desktop binaries not re-exported in this pass); rerun for real release artifacts |
| `build/release/BUILD_INFO.txt` | — | Version, label, commit, engine, UTC timestamp, artifact bytes, verify hint | `tools/release_manifest.sh` | **Verified historically at `5aa0160`** (clean-clone manifest inspected); 1.2.1 hosted manifest recorded `version: 1.2.1`; 1.5.2 manifest records `version: 1.5.2`, `build_label: release` when generated |
| `build/logs/*.log` | — | `import.log`, `export_*.log`, `smoke_*.log` | export/smoke scripts | Uploaded by CI (`release-export-logs`, `release-smoke-logs`); git-ignored |

`build/` is git-ignored (`.gitignore`: `build/`, `dist/`, `*.pck`, exported binary names, logs). Templates and exported binaries are never committed.

## 2. Local release build & verification

```bash
# 0. Requirements: Godot 4.8-stable binary (GODOT_BIN) + matching export templates
#    in $XDG_DATA_HOME/godot/export_templates/4.8.stable/ (see docs/RELEASE.md §4)

# 1. Headless import (also run by export_common.sh)
timeout 120 "$GODOT_BIN" --headless --path . --import

# 2. Export all five targets into build/ (or export_linux/windows/dedicated_server/web/android.sh)
#    Default targets: linux windows server web android (web = release bundle; android = debug APK).
#    Android needs JAVA_HOME (JDK 17) + ANDROID_HOME (SDK platform/build-tools) or Godot editor settings.
WARS_OF_ZURNA_BUILD_COMMIT="$(git rev-parse --short HEAD)" tools/export_all.sh
# Web-only / Android-only:
#   bash tools/export_web.sh
#   JAVA_HOME=/path/to/jdk17 ANDROID_HOME=/path/to/sdk bash tools/export_android.sh
#   JAVA_HOME=... ANDROID_HOME=... bash tools/export_android.sh --release   # needs owner release keystore env, else exit 2

# 3. Generate SHA256SUMS + BUILD_INFO.txt
WARS_OF_ZURNA_BUILD_COMMIT="$(git rev-parse --short HEAD)" tools/release_manifest.sh

# 4. Verify checksums
(cd build && sha256sum -c release/SHA256SUMS)

# 5. Packaged Linux client + dedicated-server smoke (reuse just-exported binaries)
SMOKE_REBUILD=0 tools/release_smoke.sh

# 6. Format check (Linux host)
file build/WarsOfZurna.x86_64 build/WarsOfZurnaServer.x86_64 build/WarsOfZurna.exe
```

- `tools/release_manifest.sh [output_dir]` fails (exit 1) if any of the three required desktop artifacts (`WarsOfZurna.x86_64`, `WarsOfZurnaServer.x86_64`, `WarsOfZurna.exe`) is missing/empty or no `sha256sum`/`shasum` tool exists; exit 2 on bad project dir. Optional `WarsOfZurna-web.zip` and the Android APK (`android/WarsOfZurna.apk` release preferred, else `android/WarsOfZurna-debug.apk`) are added to `SHA256SUMS` and listed in `BUILD_INFO.txt` with `web_build` / `android_build` notes when present. It reads version from `project.godot` `config/version` (`1.5.2`), label from `wars_of_zurna/build_label` (default `release`), commit from `WARS_OF_ZURNA_BUILD_COMMIT` (otherwise git short HEAD, otherwise `dev`), engine string from `GODOT_BIN --version` when executable. Manifest note (updated to keep the required phrase): `unsigned portable release build (desktop); Windows runtime smoke is not run on Linux; web/android builds are test artifacts unless verified per docs/integration/web_android_crossplay.md.`
- `SHA256SUMS` lists artifact names relative to `build/`; verify from `build/` (Linux: `sha256sum -c release/SHA256SUMS`; Windows PowerShell: `Get-FileHash -Algorithm SHA256` per file, used in `release.yml`).
- `release_smoke.sh` exits 0 only on full packaged Linux client (menu + skirmish) and exported dedicated-server (ready file + bind + alive) smoke. Missing 4.8.stable templates trigger the PCK/project fallback and exit **3** — that is **not** a packaged release pass.
- **Observed clean-checkout run (historical: 2026-12-28, clone of `5aa0160` at `/tmp/opencode/release_artifacts/clean_checkout`, no `.godot/`/`build/` before start; NOT repeated at HEAD `b9aa354`):** `--import` exit 0 (0 error lines); headless menu boot exit 0 (only known 2-ObjectDB warning); `export_all.sh` exit 0 in ~tens of seconds: `WarsOfZurna.x86_64` 81,502,056 bytes, `WarsOfZurna.exe` 110,218,856 bytes, `WarsOfZurnaServer.x86_64` 81,502,136 bytes; `release_manifest.sh` exit 0; checksum verification 3× OK; `SMOKE_REBUILD=0 release_smoke.sh` exit 0 (`[PASS]` menu 45f 0 err/1 warning, skirmish 180f 0 err/1 warning, server ready `max_rooms=2` + alive 0 err; `RELEASE SMOKE PASSED`). Formats: both Linux binaries ELF 64-bit LSB pie x86-64; Windows exe PE32+ GUI x86-64. Exact logs: [`integration/release_readiness.md`](integration/release_readiness.md).

## 3. CI release workflow (`.github/workflows/release.yml`)

Triggers: `workflow_dispatch` (inputs `tag`, `publish_release`, `run_windows_smoke`), `push` tags `v*`, and `push` branch `master`. Top-level permissions `contents: read`; `release-export` runs with `contents: write` to create tags/releases via `gh release`. Concurrency per workflow/ref (no cancel-in-progress for releases). Pinned Godot `4.8-stable` official Linux binary + `Godot_v4.8-stable_export_templates.tpz` (same URLs as `ci.yml`).

| Job | Runner | What it does | Outputs |
|---|---|---|---|
| `prepare-release` | `ubuntu-latest` | Reads `config/version` from `project.godot`; resolves tag (tag push `v*` → tag; manual → input or `v<version>`; branch push → `v<version>` only when `git ls-remote` shows that tag is missing; existing version tag skips the heavy build). Computes title/prerelease and whether to publish. | Outputs `tag`, `version`, `should_release`, `publish_release`, `release_title`, `prerelease` |
| `release-export` | `ubuntu-latest` | Installs Godot 4.8 + **required** Linux+Windows+Web+Android templates; sets up JDK 17 (`actions/setup-java@v4`), configures Android SDK + Godot editor settings (`export/android/android_sdk_path`, `java_sdk_path`, debug keystore) from the runner image; `bash -n` scripts; exports desktop + Web (`tools/export_all.sh linux windows server web`) and Android (`tools/export_android.sh --release` when `ANDROID_KEYSTORE_BASE64`/`ANDROID_KEY_ALIAS`/`ANDROID_KEYSTORE_PASSWORD` secrets exist, else `--debug` test-signed APK); `bash tools/release_manifest.sh` + flattened `RELEASE_ASSETS_SHA256SUMS`; `(cd build && sha256sum -c release/SHA256SUMS)`; `file` report; builds release notes body; uploads `wars-of-zurna-release` artifact with all build outputs + checksums/manifest; publishes/updates the tagged **latest** GitHub Release (`gh release create ... --latest --target <sha>` or `gh release upload --clobber` + `gh release edit --latest`) with Linux, Windows, server, WebGL zip, Android APK, checksums and manifest | 14-day Actions artifact `wars-of-zurna-release` (`WarsOfZurna.x86_64`, `WarsOfZurnaServer.x86_64`, `WarsOfZurna.exe`, `WarsOfZurna-web.zip`, `build/web/index.{html,wasm,pck}`, `build/android/WarsOfZurna-debug.apk` and/or `WarsOfZurna.apk`, `release/SHA256SUMS`, `release/RELEASE_ASSETS_SHA256SUMS`, `release/BUILD_INFO.txt`) + `release-export-logs` + tagged GitHub Release assets when `publish_release=true` |
| `linux-server-smoke` | `ubuntu-latest` | Downloads `wars-of-zurna-release` into `build/`; verifies SHA256SUMS; runs `SMOKE_REBUILD=0 bash tools/release_smoke.sh` (Linux templates installed for template check) | Uploads `release-smoke-logs` |
| `windows-smoke` | `windows-latest` | Runs on successful release export push (`push`) or manual dispatch when `run_windows_smoke=true`; downloads `wars-of-zurna-release`; verifies SHA256 via PowerShell `Get-FileHash`; runs `WarsOfZurna.exe --headless --quit-after 45` (menu) and `--quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale`, fails on non-zero exit or `SCRIPT ERROR`/`ERROR:`/`Parse Error`/`Compile Error`/`Failed to load` lines | Uploads `windows-smoke-logs` (retention 14 days) |

**Honesty:** `windows-smoke` is marked `continue-on-error: true` (advisory) and has **never been executed locally** (no Wine/Windows host); its first hosted outcome is recorded in `docs/RELEASE_CHECKLIST.md`/`docs/integration/github_release_pages.md`. Remove `continue-on-error` only after a recorded green run with logs. Workflows are validated locally with PyYAML, `actionlint` and `test_release_config.gd`; hosted run results are recorded after push. `ci.yml` remains the per-push fast gate + manual Linux release-smoke workflow (unchanged).

## 3c. GitHub Release publishing & WebGL GitHub Pages (2026-12-28)

- **Automatic tagged latest release:** pushing `master` with a `config/version` whose `v<version>` tag does not exist yet, pushing a `v*` tag, or manual dispatch builds Linux x86_64 client + dedicated server, Windows x86_64 portable client, WebGL bundle and Android APK, uploads checksums/manifest, and publishes/updates the tagged GitHub Release marked latest. Version bumps therefore publish the latest release automatically; ordinary pushes after the tag exists skip the heavy export.
- **WebGL GitHub Pages:** `.github/workflows/pages.yml` exports the single-threaded WebGL build on `master` pushes, uploads the Pages artifact and deploys via `actions/configure-pages@v5` + `actions/deploy-pages@v4` to `https://sulincix-other.github.io/game-test/` when Pages is enabled; it also always force-pushes the fresh WebGL build to the `gh-pages` branch as fallback. Pages is a repository setting: without an owner PAT/App `PAGES_TOKEN` secret the workflow cannot enable Pages via API (`GITHUB_TOKEN` is insufficient), so it warns and updates `gh-pages`; owner must either set Settings → Pages → Source: GitHub Actions or Deploy from a branch: `gh-pages`.
- **Android signing secrets:** optional `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS`, `ANDROID_KEYSTORE_PASSWORD`; without them the attached APK is clearly labeled debug/test-signed.
- Full workflow/secret/Pages runbook and hosted verification evidence: [`docs/integration/github_release_pages.md`](integration/github_release_pages.md).

## 3b. Web & Android packaging decisions (2026-12-28 working-tree wave)

- **Web:** single-threaded `Web` preset (no SharedArrayBuffer/COOP/COEP headers needed), release export to `build/web/`, deterministic zip `build/WarsOfZurna-web.zip`. Serve via any static HTTP server (`python3 -m http.server 8080 --directory build/web` locally). For internet play, serve over HTTPS and reverse-proxy `wss://` to server TCP 7000 — the client currently dials `ws://host:port`, which browsers block from HTTPS pages.
- **Android:** prebuilt APK template (`use_gradle_build=false`, no Gradle/AAB pipeline), ABIs `arm64-v8a` + `x86_64`, package `com.warsofzurna.game`, versionName `1.5.5` / versionCode 13, `INTERNET` permission, landscape via project setting, immersive mode. Default script output is a **debug-signed test APK** (`WarsOfZurna-debug.apk`, local debug keystore); it is not store-ready. `--release` produces `build/android/WarsOfZurna.apk` only when owner release keystore env (`GODOT_ANDROID_KEYSTORE_RELEASE_PATH/USER/PASSWORD` or `ANDROID_KEYSTORE_PATH/ANDROID_KEY_ALIAS/ANDROID_KEYSTORE_PASSWORD`) is provided; otherwise exits 2. No keystore or password is stored in the repo. No Play Store listing/AAB, no Play App Signing.
- **Icon:** `assets/ui/icon.svg` (self-authored SVG) is wired as `application/config/icon` so Android/Web exports include an app icon and do not log `No project icon specified`.
- **Evidence & limits:** `docs/integration/web_android_crossplay.md` (build hashes/bytes, Chrome headless menu screenshots, emulator debug APK install/launch/touch, WebSocket + ENet real-process test results, unverified items). Hosted CI run of the updated workflow is unverified; physical ARM64 device not tested.

## 4. Installer / code-signing decision (v1.0.0 release)

**Decision: ship the portable, unsigned 1.0.0 release bundle (standalone binaries + `SHA256SUMS` + `BUILD_INFO.txt`); do not build an installer or code-sign yet.** No installer (NSIS/MSI/AppImage/Flatpak/tarball wrapper) exists; no Windows Authenticode signing, Linux signing or macOS notarization; no auto-updater or crash reporter. Artifacts are the standalone binaries produced by the scripts above plus checksums/manifest; operators may attach them to a release record or wrap them in a plain zip archive. OS SmartScreen/Gatekeeper warnings are expected for unsigned downloads. This is a deliberate 1.0.0 product-distribution decision, not an unfinished pre-release caveat.

**Rationale:** 1.0.0 is distributed as a self-hosted/LAN-oriented portable release; there is no signed installer pipeline, certificate/key custody process or CI secret store configured, no GitHub-hosted release run verified, and Windows runtime is still unverified. Adding signing/installer infrastructure now would add secret-management and maintenance burden before a verified Windows distribution channel exists.

**Post-1.0 roadmap / revisit triggers:**
1. Windows runtime smoke passes on a real Windows host/CI (`windows-smoke` green, logs recorded in `RELEASE_CHECKLIST.md`); resolve `application/modify_resources=false` / `rcedit` icon/version embedding decision (`docs/RELEASE.md` §9) — note the 1.0.0 preset declares `1.0.0.0` version fields but does not embed them while resource modification is off.
2. Decide post-1.0 distribution format (plain zip of portable binaries vs per-platform installer) and record it here + `RELEASE_CHECKLIST.md`.
3. Only if signing is approved post-1.0: provision certificate in CI secret store, sign `WarsOfZurna.exe` with `signtool` (or Linux artifacts with `gpg`/minisign), verify signature timestamps, store public verification steps; keep unsigned dev builds distinguishable. Never commit certificates or passwords.
4. macOS/consoles remain out of scope for 1.0.0 until presets + Developer ID/notarization or SDK certification are planned (`docs/RELEASE.md` §9).

## 5. Publishing, retention & rollback

- **Artifact store:** GitHub Actions artifact `wars-of-zurna-release` (14-day retention) is a build verification artifact; the tagged **GitHub Release** (`v<version>`, marked latest, created/updated by `release.yml` when publishing is enabled) is the permanent distribution channel for Linux, Windows, server, WebGL zip, Android APK, `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS` and `BUILD_INFO.txt`; **do not commit binaries to the repo**. The WebGL build is also deployed to GitHub Pages (`https://sulincix-other.github.io/game-test/` when Pages is enabled) and mirrored to the `gh-pages` branch.
- **Recommended retention:** keep the last 5 release artifact sets (binaries + checksums + manifest + logs) in external storage/artifact store; rollback = redeploy previous tagged commit artifacts (Linux client + matching server binary) with matching Godot 4.8 templates. Server rooms/tokens/chat are in-memory only; client settings live under `user://` (`settings.cfg`, `keybinds.cfg`, `onboarding.cfg`, `guided_tutorial.cfg`); no database migrations.
- **Tags/versioning:** `release.yml` auto-creates tag `v<project version>` and the latest GitHub Release when `master` is pushed and that tag does not exist yet (or uses a pushed `v*` tag/manual dispatch input); version bump checklist and changelog policy live in `docs/RELEASE.md` §2 and `docs/CHANGELOG.md`.
- **Rollback verification:** confirm the previous commit's `tools/release_smoke.sh`/CI records and checksum manifest before redeploying; record rollback reason + commit in `CHANGELOG.md`/`RELEASE_CHECKLIST.md` sign-off log.

## 6. Known gaps

- Windows runtime smoke not executed locally; `windows-smoke` CI job advisory/untested; no Windows icon/version resources embedded (`modify_resources=false`), so 1.0.0 Windows is an **unsigned portable export, runtime-unverified**.
- Hosted GitHub Actions runs (`ci.yml`, `release.yml`) not yet verified; `release.yml` export job executes real commands validated locally in a clean clone (historical `5aa0160`), not on GitHub-hosted runners.
- Clean-checkout export/checksum/packaged smoke evidence is historical `5aa0160` (2026-12-28), not repeated at 1.0.0 HEAD `b9aa354` in the release-docs pass; smoke covers boot + server bind only (not gameplay/online joins/Windows/installer/signing).
- Full-suite green at HEAD `b9aa354` (419 scripts, 23 scenes, 216 `.tres`, 366 headless suites) is not demonstrated; targeted release suites/validator/hygiene results are logged in `docs/RELEASE_CHECKLIST.md`; perf regression gate is opt-in and not in workflows; balance PASS has the AI `request_resign` concession caveat.
- No installer, code signing, notarization, auto-updater, crash reporter, or storefront packaging — deliberate 1.0.0 portable-unsigned distribution decision, post-1.0 roadmap above.
- **Web/Android working-tree additions:** Web export verified only by local HTTP + headless Chrome main-menu render (no automated browser join E2E, no `https`/`wss` hosting); Android verified only as a debug-signed x86_64 emulator APK (no physical ARM64 device, no owner-signed release APK/AAB/Play Store); updated `release.yml` Web/Android steps are unverified on hosted runners; WebSocket server load/soak and a three-surface browser+phone+desktop match are not profiled/recorded.
- Exported binaries report commit `dev` unless `WARS_OF_ZURNA_BUILD_COMMIT` is set at runtime (env not baked into binary); `BUILD_INFO.txt` records the export commit.
- `SMOKE_REBUILD=0` reuses existing binaries (release workflow verifies checksums but not rebuild determinism).
- macOS/consoles have no presets/builds.
- Full product gaps/product boundaries: [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md); 1.5.5 summary: [`RELEASE_NOTES_1.5.5.md`](RELEASE_NOTES_1.5.5.md); 1.5.4: [`RELEASE_NOTES_1.5.4.md`](RELEASE_NOTES_1.5.4.md); 1.5.3: [`RELEASE_NOTES_1.5.3.md`](RELEASE_NOTES_1.5.3.md); 1.5.2: [`RELEASE_NOTES_1.5.2.md`](RELEASE_NOTES_1.5.2.md); earlier [`RELEASE_NOTES_1.5.1.md`](RELEASE_NOTES_1.5.1.md), [`RELEASE_NOTES_1.5.0.md`](RELEASE_NOTES_1.5.0.md), [`RELEASE_NOTES_1.4.0.md`](RELEASE_NOTES_1.4.0.md), [`RELEASE_NOTES_1.3.0.md`](RELEASE_NOTES_1.3.0.md), [`RELEASE_NOTES_1.2.2.md`](RELEASE_NOTES_1.2.2.md), [`RELEASE_NOTES_1.0.0.md`](RELEASE_NOTES_1.0.0.md) (historical).
