# GitHub CI/CD — tagged latest Release + WebGL GitHub Pages

Repository: `sulincix-other/game-test` · default branch `master` · Pages target: `https://sulincix-other.github.io/game-test/`.

## Workflows

| Workflow | File | Trigger | Result |
|---|---|---|---|
| CI | `.github/workflows/ci.yml` | push / PR / manual | Fast gate: import, validator, fast tests, shared-HUD parity, hygiene last; optional manual Linux release smoke. |
| Release | `.github/workflows/release.yml` | tag `v*`, push to `master` (auto-tag when `v<project version>` is missing), manual dispatch | Exports Linux x86_64 client + dedicated server, Windows x86_64 client, WebGL/Web bundle, Android APK; writes `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt`; publishes/updates the tagged **latest** GitHub Release with all assets; runs Linux packaged smoke and advisory Windows smoke. |
| Pages (WebGL) | `.github/workflows/pages.yml` | push to `master` (relevant paths) / manual | Exports single-threaded WebGL build, uploads Pages artifact, deploys via GitHub Pages (`actions/configure-pages` + `actions/deploy-pages`) when Pages is enabled, and always publishes the fresh build to the `gh-pages` branch as fallback. |

### Automatic tag/release decision (`prepare-release`)

- **Tag push `v*`:** always builds and publishes/updates the release for that tag (`--latest` for non-prerelease tags; tags containing `-` are marked prerelease).
- **Push to `master`:** reads `config/version` from `project.godot` (currently `1.5.8`), derives `v1.5.8`, and checks `git ls-remote --tags origin refs/tags/v1.5.8`. If the tag does not exist, the same run builds all platforms and runs `gh release create v1.5.8 ... --latest --target <sha>` (which creates the tag and marks the release latest). If the tag already exists, the heavy export is skipped so ordinary pushes do not republish the same version.
- **Manual dispatch:** optional `tag` input (empty = `v<project version>`), `publish_release` (default true) and `run_windows_smoke` (default true).

### Published Release assets

- `WarsOfZurna.x86_64` — Linux client (embedded PCK)
- `WarsOfZurnaServer.x86_64` — headless dedicated server (WebSocket TCP 7000 default, optional ENet)
- `WarsOfZurna.exe` — Windows x86_64 portable client (unsigned; runtime smoke is advisory)
- `WarsOfZurna-web.zip` — single-threaded WebGL 2 bundle (`build/web/index.html` served via Pages/any static host)
- Android APK:
  - `WarsOfZurna-debug.apk` when no owner release keystore secrets are configured (test-signed debug APK, arm64-v8a + x86_64), or
  - `WarsOfZurna.apk` when repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS`, `ANDROID_KEYSTORE_PASSWORD` are set (base64-encoded JKS/PKCS12 release keystore; never logged).
- `SHA256SUMS` (paths relative to `build/`), `RELEASE_ASSETS_SHA256SUMS` (flattened filenames for downloaded assets), `BUILD_INFO.txt`.
- The workflow also uploads the same files as the 14-day Actions artifact `wars-of-zurna-release` plus logs (`release-export-logs`, `release-smoke-logs`, `windows-smoke-logs`).

### Android release signing secrets (optional)

| Secret | Content |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | Base64 of the release keystore file |
| `ANDROID_KEY_ALIAS` | Release key alias |
| `ANDROID_KEYSTORE_PASSWORD` | Release keystore/key password |

Without these secrets the workflow honestly builds and publishes a debug/test-signed APK; it never signs a release build with the debug keystore.

## WebGL on GitHub Pages (github.io)

`pages.yml` builds the WebGL export with `tools/export_web.sh`, strips stray `*.import` files from `build/web`, adds `.nojekyll`, checks `index.html`/`index.wasm`/`index.pck`, uploads the Pages artifact (`actions/upload-pages-artifact@v3`), and deploys with `actions/configure-pages@v5` + `actions/deploy-pages@v4` (`environment: github-pages`, URL `https://sulincix-other.github.io/game-test/`).

**Pages enablement:** GitHub Pages is a repository setting. When Pages is not enabled, `actions/configure-pages` with `GITHUB_TOKEN` cannot turn it on (GitHub requires a PAT/GitHub App token for enablement). The workflow therefore:

1. Checks `GET /repos/{owner}/{repo}/pages` with `GITHUB_TOKEN`.
2. If Pages is already enabled: configures and deploys directly.
3. If disabled and repository secret `PAGES_TOKEN` (PAT/PAT fine-grained/App token with Pages + Administration write) exists: calls `POST /repos/{owner}/{repo}/pages` with `{"build_type":"workflow"}`, then configures and deploys.
4. If disabled and no `PAGES_TOKEN`: emits a warning, skips the Pages deploy step (workflow stays honest), and still pushes the fresh WebGL build to the **`gh-pages` branch** via `publish-gh-pages`. The owner has two one-time options:
   - Repository **Settings → Pages → Build and deployment → Source: GitHub Actions**, then re-run `Pages (WebGL)` (or push next commit); still add `PAGES_TOKEN` if automatic enablement is desired.
   - Or set Source to **Deploy from a branch → `gh-pages` / (root)**; the site goes live from the branch push immediately.

The WebGL build is single-threaded (`variant/thread_support=false`), uses relative asset paths, and needs no COOP/COEP headers. Browser clients dial `ws://host:7000`; internet multiplayer from an `https://` Pages site needs an external TLS-terminating `wss://` reverse proxy (see `docs/WEB_ANDROID_CROSSPLAY`).

## Local verification & limitations

- Workflows are validated locally with PyYAML, `bash -n` for scripts and `tests/unit/test_release_config.gd` assertions.
- Hosted GitHub Actions runs are executed by pushing to `master`/tags; results are checked after push via the public GitHub API (`/actions/runs`, `/releases/latest`). Local runs cannot reproduce GitHub-hosted Windows/Android SDK runner setup exactly.
- Windows runtime smoke job is advisory (`continue-on-error: true`); Android export on the hosted runner depends on the image's preinstalled Android SDK/build-tools + JDK 17 and the editor-settings configuration step in `release.yml`.
- The release APK is debug-signed unless owner signing secrets are configured; no Play Store/AAB publishing.
- GitHub Pages may remain disabled until the repository owner enables it as described above; the `gh-pages` branch is maintained automatically by the workflow.

## Hosted verification (2026-12-28)

- **Release v1.0.0 (latest) published** at `https://github.com/sulincix-other/game-test/releases/tag/v1.0.0` (title `Wars of Zurna 1.0.0`, non-draft/non-prerelease, `releases/latest` returns it). Assets (8): `WarsOfZurna.x86_64` 81,842,736 B, `WarsOfZurnaServer.x86_64` 81,842,800 B, `WarsOfZurna.exe` 110,559,536 B, `WarsOfZurna-web.zip` 15,037,586 B, `WarsOfZurna-debug.apk` 60,673,192 B (test-signed; no owner secrets configured), `SHA256SUMS` 440 B, `RELEASE_ASSETS_SHA256SUMS` 432 B, `BUILD_INFO.txt` 788 B. Hosted `release-export` step log showed every export/checksum/upload step green (Linux/Windows/server/Web + Android debug APK via runner JDK17 + Android SDK/editor-settings configuration) on the first full run (`edb743d`), and the Windows advisory smoke job completed green (headless main-menu + skirmish boots, checksum verify) on that run. Subsequent pushes with the existing tag correctly skipped the heavy export (`prepare-release` output `should_release=false`).
- **Workflow fixes found/verified during hosted runs:** artifact downloads drop executable bits, so `linux-server-smoke` now runs `chmod +x build/WarsOfZurna.x86_64 build/WarsOfZurnaServer.x86_64` before `SMOKE_REBUILD=0 tools/release_smoke.sh`; `windows-smoke` is gated on `needs.release-export.result == 'success'` so tag-skipped pushes do not run it without artifacts; branch-triggered Releases are path-filtered to `project.godot` / `release.yml` so ordinary commits do not rebuild while the version tag exists. `gh release` commands pass `--repo` and surface failures via `::error` annotations. The Linux hosted smoke rerun is executed when the final tag is refreshed.
- **Pages (WebGL) live:** `https://sulincix-other.github.io/game-test/` returns HTTP 200 (`index.html` 5,443 B, `index.wasm` 32,012,415 B and `index.pck` fetched successfully). GitHub auto-enabled legacy branch-based Pages when the `gh-pages` branch was seeded; the `Pages (WebGL)` workflow builds fresh WebGL on `master` pushes and force-pushes it to `gh-pages` (publish jobs succeeded), while the `Deploy WebGL to GitHub Pages` Actions job is skipped cleanly when Pages uses branch mode (it previously failed on the `github-pages` environment protection rule, fixed by moving detection to `build-web` outputs and job-level gating in `e83fb1c`). Direct Actions Pages deployment activates automatically if the owner switches Settings → Pages → Source to **GitHub Actions** or provides the `PAGES_TOKEN` secret (PAT/App with Pages+Administration write), which the workflow uses to enable/switch via API.
- **CI:** `.github/workflows/ci.yml` fast-checks completed green on hosted pushes (`edb743d`, `36221db`, `6a88bdb`, `a24f00d`, `c3a043a`).
- **Tag refresh note:** `v1.0.0` historically points to `36221db`; **`v1.2.2`** is the current version and its fresh release is auto-created by the version-bump push to `master` (`project.godot` version `1.2.2` + `release.yml` dynamic `docs/RELEASE_NOTES_${VERSION}.md`). The release body includes the 1.2.2 notes and build-output table for Linux client/server, Windows, WebGL and Android APK; `BUILD_INFO.txt` records `version: 1.2.2`. Earlier `v1.2.1` release on `690a7f0` published all 8 assets with hosted Linux/server smoke and advisory Windows smoke successful; `v1.2.0` on `2100d11` failed hosted Linux smoke on headless OGG teardown (`ERROR: 2 resources still in use at exit`) and is superseded; `v1.1.0`/`v1.0.0` remain historical.


## Hosted verification (2026-12-29, v1.2.1)

- **Release v1.2.1 (latest at time of run) published** at `https://github.com/sulincix-other/game-test/releases/tag/v1.2.1` (title `Wars of Zurna 1.2.1`, non-draft/non-prerelease, tag target `690a7f026107746526bdbd35310056e6244dff7f`). Hosted `release.yml` run [52393441531](https://github.com/sulincix-other/game-test/actions/runs/52393441531) completed **success**: `prepare-release` resolved v1.2.1 (tag missing → auto release), `release-export` built Linux/Windows/server/Web/Android debug APK + checksums + manifest and published the release, `linux-server-smoke` packaged Linux client menu/skirmish + dedicated server passed, and advisory `windows-smoke` completed success.
- Assets (8): `WarsOfZurna.x86_64` 88,709,064 B, `WarsOfZurnaServer.x86_64` 88,709,128 B, `WarsOfZurna.exe` 117,425,864 B, `WarsOfZurna-web.zip` 21,275,531 B, `WarsOfZurna-debug.apk` 67,293,024 B (test-signed), `SHA256SUMS` 440 B, `RELEASE_ASSETS_SHA256SUMS` 432 B, `BUILD_INFO.txt` 788 B (`version: 1.2.1`).
- **CI** run [52393441527](https://github.com/sulincix-other/game-test/actions/runs/52393441527) completed **success**; **Pages (WebGL)** run [52393441695](https://github.com/sulincix-other/game-test/actions/runs/52393441695) completed **success** (fresh WebGL build exported and `gh-pages` fallback published; Actions deploy skipped cleanly while Pages remains branch source).
- **v1.2.0 superseded:** its `release.yml` run [52391811042](https://github.com/sulincix-other/game-test/actions/runs/52391811042) published assets but `linux-server-smoke` failed on `ERROR: 2 resources still in use at exit` (headless dummy-driver `AudioStreamPlaybackOggVorbis` for `menu_theme.ogg`). Fix: `MusicDirector` skips `AudioStreamPlayer.play()` in headless (`690a7f0`), verified with local project menu 8/8 + skirmish 4/4 clean, full `tools/release_smoke.sh` PASS and exported repeat checks 4/4 menu + 2/2 skirmish clean; hosted v1.2.1 smoke passed.

## Hosted verification (2026-12-29, v1.2.2)

- **Release v1.2.2 (latest) published** at `https://github.com/sulincix-other/game-test/releases/tag/v1.2.2` (title `Wars of Zurna 1.2.2`, target commit `9c5b30ffe9656d88354c67153cf578bd51380d08`). Hosted `release.yml` run [52481876661](https://github.com/sulincix-other/game-test/actions/runs/52481876661) completed **success**: auto-tag/release `v1.2.2` published as latest with fresh Linux/Windows/server/Web/Android artifacts, checksums, manifest, packaged Linux/server smoke and advisory Windows smoke.
- Assets (8): `WarsOfZurna.x86_64` 89,065,384 B, `WarsOfZurnaServer.x86_64` 89,065,448 B, `WarsOfZurna.exe` 117,782,184 B, `WarsOfZurna-web.zip` 21,572,159 B, `WarsOfZurna-debug.apk` 67,678,922 B (test-signed), `SHA256SUMS` 440 B, `RELEASE_ASSETS_SHA256SUMS` 432 B, `BUILD_INFO.txt` 788 B (`version: 1.2.2`).
- **CI** run [52481876829](https://github.com/sulincix-other/game-test/actions/runs/52481876829) completed **success**.
- **Pages (WebGL)** run [52481876648](https://github.com/sulincix-other/game-test/actions/runs/52481876648) completed **success**; Pages build and deployment [52482033803](https://github.com/sulincix-other/game-test/actions/runs/52482033803) completed **success**.
- **Local release validation (commit `9c5b30f`):** fast checks **4/4 PASS** (19 s); full tests **11 suites / 60 tests / 60 passed / 5,410 assertions PASS**; content validator **PASS** (218 `.tres`, 0 errors / 0 warnings); hygiene **4/4 PASS**; headless menu boot **20 frames, 0 errors**; `git diff --check` clean.


## Hosted verification (2026-12-29, v1.3.0)

- **Release v1.3.0 (latest) published** at `https://github.com/sulincix-other/game-test/releases/tag/v1.3.0` (title `Wars of Zurna 1.3.0`, target commit `bab7e75876fd5a4aaa652b2971b0740b5aa1bb31`, published `2026-12-29T16:24:30Z`). Hosted `release.yml` run [52562836589](https://github.com/sulincix-other/game-test/actions/runs/52562836589) completed **success**: prepare-release/resolve, export all platforms, checksums/manifest, GitHub Release publish, Linux client + dedicated server packaged smoke, and advisory Windows client runtime smoke all succeeded.
- **Assets (8):** `WarsOfZurna.x86_64` 87,317,472 B, `WarsOfZurnaServer.x86_64` 87,317,536 B, `WarsOfZurna.exe` 116,034,272 B, `WarsOfZurna-web.zip` 19,920,310 B, `WarsOfZurna-debug.apk` 65,799,793 B (test-signed), `SHA256SUMS` 440 B, `RELEASE_ASSETS_SHA256SUMS` 432 B, `BUILD_INFO.txt` 788 B (`version: 1.3.0`).
- **CI:** run [52562836584](https://github.com/sulincix-other/game-test/actions/runs/52562836584) completed **success** on `bab7e75`.
- **Pages (WebGL):** run [52562836705](https://github.com/sulincix-other/game-test/actions/runs/52562836705) completed **success** on `bab7e75`; `pages build and deployment` run [52563046702](https://github.com/sulincix-other/game-test/actions/runs/52563046702) completed **success**; `https://sulincix-other.github.io/game-test/` returned HTTP 200.
- **Windows advisory smoke:** `Windows client runtime smoke` job completed **success** (hosted headless main-menu + skirmish boot passed on `windows-latest`); interactive Windows desktop play remains manually unverified.
- Local release gate on `bab7e75`: full suite 52 suites/541 tests/11,078 assertions PASS; validator 220 `.tres` 0/0; hygiene 4/4; editor import exit 0; 500v500 X11 GUI benchmark 7.43 FPS / 144.6 ms / 701.5 draws / 1 light; screenshot inspected.

## Hosted verification (2026-12-29, v1.4.0)

- **Release v1.4.0 (latest) published** at `https://github.com/sulincix-other/game-test/releases/tag/v1.4.0` (title `Wars of Zurna 1.4.0`, target commit `f905fdf41f024e7017e8816de8f9617032fdf2cd`, published `2026-12-29T20:35:44Z`, non-draft/non-prerelease). Hosted `release.yml` run [52607971457](https://github.com/sulincix-other/game-test/actions/runs/52607971457) completed **success**: prepare-release resolved `v1.4.0` (tag missing → auto release), release-export built Linux/Windows/server/Web/Android debug APK + checksums + manifest and published the release, Linux client + dedicated server packaged smoke passed, and advisory `Windows client runtime smoke` passed on `windows-latest`.
- **Assets (8):** `WarsOfZurna.x86_64` 87,987,464 B, `WarsOfZurnaServer.x86_64` 87,987,528 B, `WarsOfZurna.exe` 116,704,264 B, `WarsOfZurna-web.zip` 20,299,530 B, `WarsOfZurna-debug.apk` 66,213,407 B (test-signed), `SHA256SUMS` 440 B, `RELEASE_ASSETS_SHA256SUMS` 432 B, `BUILD_INFO.txt` 788 B (`version: 1.4.0`, `build_label: release`, commit `f905fdf41f024e7017e8816de8f9617032fdf2cd`).
- **CI:** run [52607971505](https://github.com/sulincix-other/game-test/actions/runs/52607971505) completed **success** on `f905fdf` (fast checks import/validator/fast tests/hygiene success; manual release smoke skipped).
- **Pages (WebGL):** run [52607971465](https://github.com/sulincix-other/game-test/actions/runs/52607971465) completed **success** on `f905fdf` (WebGL export + `gh-pages` publish success; Actions deploy skipped cleanly while Pages remains branch source); `pages build and deployment` run [52608168537](https://github.com/sulincix-other/game-test/actions/runs/52608168537) completed **success**; `https://sulincix-other.github.io/game-test/` returned HTTP 200.
- **Local release gate on `f905fdf`:** editor class-cache import exit 0; full `tests/run_tests.gd` **70 suites / 655 tests / 655 passed / 17,296 assertions PASS**; content validator **226 `.tres` 0 errors/0 warnings** (9 registry maps/182 entries); code hygiene **4/4**; version-string greps + `git diff --check` clean; CODEBASE_MAP `--check` clean; X11 screenshots inspected (main menu, local lobby/AI spectator, nation/hero picker, pause, help legend, settings, HUD, 15-card map selector, Rev 92 benches).

## Hosted verification (2026-12-29, v1.5.0)

- **Release v1.5.0 (latest at time of writing) published** at `https://github.com/sulincix-other/game-test/releases/tag/v1.5.0` (title `Wars of Zurna 1.5.0`, target commit `91fc1a67e551c812cbfa139209c0b5f88a4a4d0c`, published `2026-12-29T21:43:23Z`, non-draft/non-prerelease). Hosted `release.yml` run [52619689642](https://github.com/sulincix-other/game-test/actions/runs/52619689642) completed **success**: auto-tag/release + all exports + checksums/manifest + packaged smoke + advisory Windows smoke.
- **Assets (8):** `WarsOfZurna.x86_64` 88,021,792 B, `WarsOfZurnaServer.x86_64` 88,021,856 B, `WarsOfZurna.exe` 116,738,592 B, `WarsOfZurna-web.zip` 20,330,376 B, `WarsOfZurna-debug.apk` 66,251,543 B (test-signed, version code 8 / name 1.5.0), `SHA256SUMS` 440 B, `RELEASE_ASSETS_SHA256SUMS` 432 B, `BUILD_INFO.txt` 788 B (`version: 1.5.0`).
- **CI:** run [52619689751](https://github.com/sulincix-other/game-test/actions/runs/52619689751) completed **success** on `91fc1a6`; **Pages (WebGL):** run [52619689759](https://github.com/sulincix-other/game-test/actions/runs/52619689759) completed **success** on `91fc1a6`.
- **Local release gate (Rev 94 wave `2bb2869` + Rev 95 metadata):** full `tests/run_tests.gd` **79 suites / 703 tests / 703 passed / 18,724 assertions PASS**; content validator **226 `.tres` 0 errors/0 warnings** (9 registry maps/182 entries); code hygiene **4/4**; `git diff --check` clean; `docs/CODEBASE_MAP.md` regenerated (`2bb2869-rev95`, `--check` clean).

## Hosted verification (2026-12-30, v1.5.1)

- **Release v1.5.1 (latest) published** at `https://github.com/sulincix-other/game-test/releases/tag/v1.5.1` (title `Wars of Zurna 1.5.1`, target commit `c5fb509ff5795be9cbc07b8f9e18c0be2af88f64`, published `2026-12-30T08:38:57Z`, non-draft/non-prerelease). Hosted `release.yml` run [52713225660](https://github.com/sulincix-other/game-test/actions/runs/52713225660) completed **success**: prepare-release resolved `v1.5.1` (tag missing → auto release), release-export built Linux/Windows/server/Web/Android debug APK + checksums + manifest and published the release, Linux client + dedicated server packaged smoke passed, and advisory `Windows client runtime smoke` passed.
- **Assets (8):** `WarsOfZurna.x86_64` 88,038,168 B, `WarsOfZurnaServer.x86_64` 88,038,232 B, `WarsOfZurna.exe` 116,754,968 B, `WarsOfZurna-web.zip` 20,346,402 B, `WarsOfZurna-debug.apk` 66,268,092 B (test-signed, version code 9 / name 1.5.1), `SHA256SUMS` 440 B, `RELEASE_ASSETS_SHA256SUMS` 432 B, `BUILD_INFO.txt` 788 B (`version: 1.5.1`, `build_label: release`).
- **CI:** run [52713225757](https://github.com/sulincix-other/game-test/actions/runs/52713225757) completed **success** on `c5fb509`; **Pages (WebGL):** run [52713225772](https://github.com/sulincix-other/game-test/actions/runs/52713225772) completed **success** on `c5fb509`; `pages build and deployment` run [52713394129](https://github.com/sulincix-other/game-test/actions/runs/52713394129) completed **success**.
- **Local release gate (Rev 99 `b13460c` + Rev 100 metadata):** full `tests/run_tests.gd` **81 suites / 714 tests / 714 passed / 0 failed / 18,819 assertions PASS**; content validator **226 `.tres` 0 errors/0 warnings**; code hygiene **4/4**; version-string greps + `git diff --check` clean; `docs/CODEBASE_MAP.md` regenerated (`b13460c-rev100`, `--check` clean).

## Hosted verification (2026-12-30, v1.5.2)

- **Release v1.5.2 (latest) published** at `https://github.com/sulincix-other/game-test/releases/tag/v1.5.2` (title `Wars of Zurna 1.5.2`, target commit `9f3d973e855771b017c924f429e5e40c252c1aba`, published `2026-12-30T09:10:25Z`, non-draft/non-prerelease). Hosted `release.yml` run [52718020417](https://github.com/sulincix-other/game-test/actions/runs/52718020417) completed **success**: prepare-release resolved `v1.5.2` (tag missing → auto release), release-export built Linux/Windows/server/Web/Android debug APK + checksums + manifest and published the release, Linux client + dedicated server packaged smoke passed, advisory `Windows client runtime smoke` passed.
- **Assets (8):** `WarsOfZurna.x86_64` 88,047,032 B, `WarsOfZurnaServer.x86_64` 88,047,096 B, `WarsOfZurna.exe` 116,763,832 B, `WarsOfZurna-web.zip` 20,354,301 B, `WarsOfZurna-debug.apk` 66,276,467 B (test-signed, version code 10 / name 1.5.2), `SHA256SUMS` 440 B, `RELEASE_ASSETS_SHA256SUMS` 432 B, `BUILD_INFO.txt` 788 B (`version: 1.5.2`, `build_label: release`).
- **CI:** run [52718020221](https://github.com/sulincix-other/game-test/actions/runs/52718020221) completed **success** on `9f3d973`; **Pages (WebGL):** run [52718020203](https://github.com/sulincix-other/game-test/actions/runs/52718020203) completed **success** on `9f3d973`; `pages build and deployment` run [52718198735](https://github.com/sulincix-other/game-test/actions/runs/52718198735) completed **success**.
- **Local release gate (Rev 101 `54bf64c` + Rev 102 metadata):** full `tests/run_tests.gd` **83 suites / 719 tests / 719 passed / 0 failed / 18,867 assertions PASS**; content validator **226 `.tres` 0 errors/0 warnings**; code hygiene **4/4**; staged-load max gap 1751.5→649.4 ms + deterministic parity; `CODEBASE_MAP` `54bf64c-rev102` `--check` clean.

## Hosted verification (2026-12-30, v1.5.5)

- **Release v1.5.5 (latest) published** at `https://github.com/sulincix-other/game-test/releases/tag/v1.5.5` (target commit `37fd585b2408930a057db13982c2198315197282`, published `2026-12-30T17:36:55Z`, non-draft/non-prerelease). Hosted `release.yml` run [52803643216](https://github.com/sulincix-other/game-test/actions/runs/52803643216) completed **success**: prepare-release resolved `v1.5.5` (tag missing → auto release), release-export built Linux/Windows/server/Web/Android debug APK + checksums/manifest and published the release, Linux client + dedicated server packaged smoke passed, and advisory `Windows client runtime smoke` passed.
- **Assets (8):** `WarsOfZurna.x86_64` 88,155,768 B, `WarsOfZurnaServer.x86_64` 88,155,832 B, `WarsOfZurna.exe` 116,872,568 B, `WarsOfZurna-web.zip` 20,458,545 B, `WarsOfZurna-debug.apk` 66,389,266 B (test-signed, version code 13 / name 1.5.5), `SHA256SUMS` 440 B, `RELEASE_ASSETS_SHA256SUMS` 432 B, `BUILD_INFO.txt` 788 B (`version: 1.5.5`, `build_label: release`).
- **CI:** run [52803643055](https://github.com/sulincix-other/game-test/actions/runs/52803643055) completed **success** on `37fd585`; **Pages (WebGL):** run [52803643433](https://github.com/sulincix-other/game-test/actions/runs/52803643433) completed **success**; `pages build and deployment` run [52803892248](https://github.com/sulincix-other/game-test/actions/runs/52803892248) completed **success**.
- **Local release gate (Rev 110 `1fb318d` + Rev 111 metadata):** full suite **88 suites / 717 tests / 717 passed / 0 failed**; final targeted rerun **65 tests / 0 failed**; validator **227 `.tres` 0 errors / 0 warnings**; hygiene **4/4**; `git diff --check` clean; headless boot exit 0 with 0 errors; `CODEBASE_MAP` `1fb318d-rev111` `--check` clean.

## Hosted verification (2026-12-30, v1.5.4)

- **Release v1.5.4 (latest) published** at `https://github.com/sulincix-other/game-test/releases/tag/v1.5.4` (target commit `2caaa08bd23e625290f6b4ba14f581dddc2d9e39`, published `2026-12-30T14:10:38Z`, non-draft/non-prerelease). `release.yml` run [52766538291](https://github.com/sulincix-other/game-test/actions/runs/52766538291): prepare-release + export + checksums/manifest + GitHub Release publish success, Linux client + dedicated server packaged smoke success; Windows advisory smoke still in_progress at verification time.
- **Assets (8):** `WarsOfZurna.x86_64` 88,108,656 B, `WarsOfZurnaServer.x86_64` 88,108,720 B, `WarsOfZurna.exe` 116,825,456 B, `WarsOfZurna-web.zip` 20,415,287 B, `WarsOfZurna-debug.apk` 66,338,487 B (test-signed, version code 12 / name 1.5.4), `SHA256SUMS` 440 B, `RELEASE_ASSETS_SHA256SUMS` 432 B, `BUILD_INFO.txt` 788 B (`version: 1.5.4`, `build_label: release`).
- **CI:** run [52766538234](https://github.com/sulincix-other/game-test/actions/runs/52766538234) success. **Pages (WebGL):** run [52766538262](https://github.com/sulincix-other/game-test/actions/runs/52766538262) success.

## Hosted verification (2026-12-30, v1.5.3)

- **Release v1.5.3 (latest) published** at `https://github.com/sulincix-other/game-test/releases/tag/v1.5.3` (target commit `65c050ef723d229a30001954ce4129dea7a52153`, published `2026-12-30T11:49:07Z`, non-draft/non-prerelease). `release.yml` run [52743353129](https://github.com/sulincix-other/game-test/actions/runs/52743353129) completed **success**: prepare-release auto-created tag/release `v1.5.3`, export built Linux/Windows/server/Web/Android + checksums + manifest, Linux client + server packaged smoke passed, advisory Windows client runtime smoke passed.
- **Assets (8):** `WarsOfZurna.x86_64` 88,097,056 B, `WarsOfZurnaServer.x86_64` 88,097,120 B, `WarsOfZurna.exe` 116,813,856 B, `WarsOfZurna-web.zip` 20,403,554 B, `WarsOfZurna-debug.apk` 66,326,536 B (test-signed, version code 11 / name 1.5.3), `SHA256SUMS` 440 B, `RELEASE_ASSETS_SHA256SUMS` 432 B, `BUILD_INFO.txt` 788 B (`version: 1.5.3`, `build_label: release`).
- **CI:** run [52743353365](https://github.com/sulincix-other/game-test/actions/runs/52743353365) **success** on `65c050e`; **Pages (WebGL):** run [52743353331](https://github.com/sulincix-other/game-test/actions/runs/52743353331) **success**; `pages build and deployment` run [52743513871](https://github.com/sulincix-other/game-test/actions/runs/52743513871) **success**.
- **Local release gate (Rev 104 `4ecf4e6` + Rev 105 metadata):** full suite **88 suites / 740 tests / 740 passed / 20,655 assertions PASS**; validator **226 `.tres` 0/0**; hygiene **4/4**; `CODEBASE_MAP` `c9b5475-rev105` check clean.

## Hosted verification (2026-12-31, v1.5.6)

- **Release v1.5.6 (latest) published** at `https://github.com/sulincix-other/game-test/releases/tag/v1.5.6` (title `Wars of Zurna 1.5.6`, target commit `831d2ad1a79723e366108b9ed5f48d6ed5fc7cd8`, published `2026-12-31T15:37:57Z`, non-draft/non-prerelease). Hosted `release.yml` run [52991850661](https://github.com/sulincix-other/game-test/actions/runs/52991850661) completed **cancelled** overall: `Resolve release tag and release decision`, `Release export (Linux + Windows + server + Web + Android, checksums, GitHub Release)` and `Linux client + dedicated server packaged smoke` all completed **success**; the advisory `Windows client runtime smoke (advisory; unverified until first green run)` job was cancelled at `2026-12-31T15:58:06Z` after ~20 min (unverified; does not block the published release).
- **Assets (8):** `WarsOfZurna.x86_64` 88,225,768 B, `WarsOfZurnaServer.x86_64` 88,225,832 B, `WarsOfZurna.exe` 116,942,568 B, `WarsOfZurna-web.zip` 20,522,573 B, `WarsOfZurna-debug.apk` 66,461,094 B (test-signed, version code 14 / name 1.5.6), `SHA256SUMS` 440 B, `RELEASE_ASSETS_SHA256SUMS` 432 B, `BUILD_INFO.txt` 788 B (`version: 1.5.6`, `build_label: release`).
- **CI:** run [52991850580](https://github.com/sulincix-other/game-test/actions/runs/52991850580) completed **success** on `831d2ad`; **Pages (WebGL):** run [52991850599](https://github.com/sulincix-other/game-test/actions/runs/52991850599) completed **success** on `831d2ad`; `pages build and deployment` run [52992002823](https://github.com/sulincix-other/game-test/actions/runs/52992002823) completed **success**.
- **Local release gate (Rev 118 `11142b7` + 1.5.6 metadata):** full suite **91 suites / 729 tests / 729 passed / 0 failed / 23,978 assertions PASS**; validator **227 `.tres` 0 errors / 0 warnings**; hygiene **4/4**; version greps + `git diff --check` + `CODEBASE_MAP` `11142b7-rev118` `--check` clean.
- **Post-release Rev 119 (unreleased after v1.5.6):** visual batching/construction fixes + removal of the expensive optional behind-building marker layer; full suite **92 suites / 733 tests / 733 passed / 0 failed / 24,041 assertions PASS**; validator **227 `.tres` 0/0**; hygiene **4/4**; `CODEBASE_MAP` `831d2ad-rev119`. Not included in `v1.5.6` artifacts; requires next patch bump (1.5.7) to publish.

## Hosted verification (2026-12-31, v1.5.7)

- **Release v1.5.7 (latest) published** at `https://github.com/sulincix-other/game-test/releases/tag/v1.5.7` (title `Wars of Zurna 1.5.7`, target commit `0b5f64e1b5bb6f966cc129f5d230d401c5baa143`, published `2026-12-31T16:31:48Z`, non-draft/non-prerelease). Hosted `release.yml` run [52999741818](https://github.com/sulincix-other/game-test/actions/runs/52999741818) completed **success** — all 4 jobs success: Resolve release tag/release decision, Release export (Linux + Windows + server + Web + Android, checksums, GitHub Release), **advisory Windows client runtime smoke (first green hosted run)**, and Linux client + dedicated server packaged smoke.
- **Assets (8):** `WarsOfZurna.x86_64` 88,196,056 B, `WarsOfZurnaServer.x86_64` 88,196,120 B, `WarsOfZurna.exe` 116,912,856 B, `WarsOfZurna-web.zip` 20,494,694 B, `WarsOfZurna-debug.apk` 66,427,629 B (test-signed, version code 15 / name 1.5.7), `SHA256SUMS` 440 B, `RELEASE_ASSETS_SHA256SUMS` 432 B, `BUILD_INFO.txt` 788 B (`version: 1.5.7`, `build_label: release`).
- **CI:** run [52999741714](https://github.com/sulincix-other/game-test/actions/runs/52999741714) completed **success** on `0b5f64e`; **Pages (WebGL):** run [52999741866](https://github.com/sulincix-other/game-test/actions/runs/52999741866) completed **success** on `0b5f64e`; `pages build and deployment` run [52999887172](https://github.com/sulincix-other/game-test/actions/runs/52999887172) completed **success**; Pages URL HTTP 200.
- **Local release gate (Rev 119 `9ff896d` + 1.5.7 metadata):** full suite **92 suites / 733 tests / 733 passed / 0 failed / 24,041 assertions PASS**; validator **227 `.tres` 0 errors / 0 warnings**; hygiene **4/4**; version-string greps + `git diff --check` + `CODEBASE_MAP` `9ff896d-rev120` `--check` clean.

## Pending hosted verification (2027-01-02, v1.5.8)

- **Release v1.5.8:** version-bump commit pushed to `master` after source commit `1482a59` (Rev 121–131); `release.yml` auto-tag/release, CI and Pages outcomes to be recorded here after verification.
- **Local release gate (Rev 131 `1482a59` + 1.5.8 metadata):** final targeted **17 suites / 100 tests / 0 failed** (`/tmp/opencode/t41_targeted_tests.log`); validator **227 `.tres` 0 errors / 0 warnings**; hygiene **4/4**; final 8p seed 4242 ends 717.4 s (tick avg 4.488/p95 7.701/p99 9.410/max 16.860; decision avg 0.654/p95 3.349/p99 3.968/max 8.466; burst avg 1.108/p95 3.930/p99 5.016/max 10.284/over8 4); 8p probes seeds 4242/7/42 = 717.6/731.0/740.7 s; 4p QA territory 1/7/42 = 675.9/686.9/682.0 s, pure = 663.4/659.2/671.0 s all collapse; last full suite Rev 128 107/793/792 + 1 fail fixed (filtered rerun 1/1 PASS), not rerun after Rev 129–131; `CODEBASE_MAP` `1482a59-rev132` check clean; `git diff --check` clean.
- **Not run / blocked:** rendered 8p GPU/Vulkan visual/frame smoke blocked (no display); optional 1000v1000 stress not run; 60 FPS target open; pure-combat 8p multi-seed sweep not run.
