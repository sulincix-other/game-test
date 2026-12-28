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
- **Push to `master`:** reads `config/version` from `project.godot` (currently `1.0.0`), derives `v1.0.0`, and checks `git ls-remote --tags origin refs/tags/v1.0.0`. If the tag does not exist, the same run builds all platforms and runs `gh release create v1.0.0 ... --latest --target <sha>` (which creates the tag and marks the release latest). If the tag already exists, the heavy export is skipped so ordinary pushes do not republish the same version.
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
