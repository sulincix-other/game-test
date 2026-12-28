# WebGL + Android Builds & Cross-Play Transport — Integration Record

Date: 2026-12-28 · Version: **Wars of Zurna 1.0.0** (`release`) · Engine: `Godot 4.8.stable.official.6b1d9928d` · Working-tree commit base `75d548b` (changes described here are **uncommitted working-tree work**; builds are git-ignored under `build/`).

This record covers the cross-platform transport switch (WebSocket default, optional ENet), mobile touch controls in the networked match, mobile/Web project settings, Web + Android export presets/scripts, actual builds produced locally, and exactly what was and was not runtime-tested.

## 1. Cross-play transport design

| Piece | Change |
|---|---|
| `scripts/networking/network_transport.gd` (`NetworkTransport`) | Pure helper + peer factories. Canonical transports `websocket` (default) and `enet`. `WARS_OF_ZURNA_TRANSPORT=websocket\|enet` env override; explicit request (client arg / server `--transport`) wins over env; **Web exports always resolve to `websocket`**. `sanitize_address()` accepts IPv4/hostname/localhost/bracketed or plain IPv6 and rejects whitespace/scheme/path/control/oversized input; `build_ws_url()` returns `ws://host:port` or `ws://[ipv6]:port`; ports clamped to `1024..65535`; `create_server_peer()` / `create_client_peer()` return `{peer, error, transport, message}` and never return a half-created peer. |
| `DedicatedServer` | `_peer: MultiplayerPeer`; binds via `NetworkTransport.create_server_peer(config.transport, port, max_clients)`. WebSocket binds TCP `*:7000` (`create_server(port, "*")` — Godot's WebSocket server has no max-clients argument, so capacity stays enforced by `RoomRegistry`/bridge lobby limits); ENet optionally binds UDP with the previous peer limit. Verbose line is now `[dedicated] listening port=<p> max_rooms=<n> max_clients=<n> transport=<websocket\|enet>`; ready-file format stays exactly `ready port=<p> max_rooms=<n>`. |
| `DedicatedServerConfig` | New `transport` field (default `websocket`), `--transport=websocket\|enet` (also spaced form), env `WARS_OF_ZURNA_TRANSPORT` fallback, invalid values normalize back to `websocket`. Wrapper `tools/start_dedicated_server.sh` accepts `DEDICATED_SERVER_TRANSPORT` (or `WARS_OF_ZURNA_TRANSPORT`). Main-menu `--dedicated-server --transport=...` parser accepts/validates the flag. |
| `DedicatedRoomClient` / `DedicatedConnectionState` | Client keeps `_transport`; `connect_to_server(address, port, name, requested_transport = "")` resolves explicit → persisted state → env → default (Web forced ws), stores the sanitized host and effective transport. Auto-reconnect (`_start_reconnect_attempt`) redials with the same `_transport` through the same factory (so WebSocket reconnects create a fresh WebSocket peer). `DedicatedConnectionState.transport` persists across browser → lobby → match scene hand-offs and is copied from `client.get_transport()`. Browser server label shows the transport. |
| Touch in networked match | New `TouchCommandController` base (`scripts/presentation/input/touch_command_controller.gd`); local `SkirmishInputController` and networked `NetworkMatchInput` both extend it. `NetworkMatchInput` gains `are_commands_enabled()`, `cancel_pointer_press()`, `handle_command(screen_pos, queued)` (right-click routing/cancel-placement/command-mode → existing `NetworkMatchIntents` + `SkirmishRoomClient.send_action`). `NetworkSkirmishMatch` auto-attaches `SkirmishTouchControls` as `SkirmishTouch` (PAUSABLE) through the `NetworkMatchTouch` helper (`scripts/presentation/match/network_match_touch.gd`), gated by live match + transport + pause/settings menu + Help/Inspect scene-tree pause + reconnect/AI-takeover/match-over. One-finger emulated mouse selection/drag remains in `NetworkMatchInput`; long-press/two-finger tap issue network move/attack/gather intents; pinch/two-finger pan drive the shared camera. |
| Project settings | `input_devices/pointing/emulate_mouse_from_touch=true`, `emulate_touch_from_mouse=false`; `display/window/handheld/orientation=0` (landscape); `display/window/energy_saving/keep_screen_on=true`; `rendering/textures/vram_compression/import_etc2_astc=true`; `application/config/icon="res://assets/ui/icon.svg"` (self-authored SVG, needed so Android export has a launcher/app icon instead of logging `No project icon specified`); renderer stays `gl_compatibility` for desktop/mobile; Web preset uses single-threaded (`variant/thread_support=false`) so no COOP/COEP headers are required. |

All five presets now exclude `build/*,dist/*` in `exclude_filter` so Web export icons can never be pulled into a later export's PCK.

## 2. Export presets & scripts

| Preset | Platform | Output | Notes |
|---|---|---|---|
| `Web` | `Web` | `build/web/index.html` (+ `build/WarsOfZurna-web.zip`) | `variant/thread_support=false`, `variant/extensions_support=false`, desktop VRAM compression on / mobile off, canvas resize policy 2, focus canvas on start, experimental virtual keyboard on, icon export on, PWA disabled |
| `Android` | `Android` | `build/android/WarsOfZurna.apk` (release) / `build/android/WarsOfZurna-debug.apk` (debug) | prebuilt APK template (`gradle_build/use_gradle_build=false`), `arm64-v8a` + `x86_64`, version code 1 / name `1.0.0`, `com.warsofzurna.game`, label `Wars of Zurna`, signed, immersive, `INTERNET` permission |

Scripts: `tools/export_web.sh` (templates check → import → release export → verifies `index.html`/`index.wasm`/`index.pck` → deterministic zip via python3), `tools/export_android.sh [--debug|--release] (default --debug)` (debug keystore from `GODOT_ANDROID_KEYSTORE_DEBUG_*`, Godot editor settings, or auto-generated once via `keytool`; `--release` requires `GODOT_ANDROID_KEYSTORE_RELEASE_PATH/USER/PASSWORD` or `ANDROID_KEYSTORE_PATH/ANDROID_KEY_ALIAS/ANDROID_KEYSTORE_PASSWORD` and exits 2 without them — it never signs a release APK with the debug key; post-export runs `apksigner verify --verbose` and `aapt2 dump badging` when SDK tools are found). `tools/export_all.sh` defaults to `linux windows server web android`; `tools/release_manifest.sh` keeps the three desktop artifacts required and includes `WarsOfZurna-web.zip` and the Android APK (release preferred, else debug) in `SHA256SUMS`/`BUILD_INFO.txt` when present.

## 3. Exact build commands & outputs (this host)

```bash
# Web (release, single-threaded)
bash tools/export_web.sh
# Android (debug APK; JAVA_HOME/ANDROID_HOME point at JDK 17 + Android SDK)
JAVA_HOME=/tmp/opencode/android_tools/jdk17 ANDROID_HOME=/tmp/opencode/android_tools/sdk \
  bash tools/export_android.sh
# Release-signing refusal check (no owner keystore configured)
JAVA_HOME=... ANDROID_HOME=... bash tools/export_android.sh --release   # exit 2, clear message
```

Observed artifacts (export logs `build/logs/export_web.log` / `export_android_debug.log`, 0 engine/script error lines; `WARS_OF_ZURNA_BUILD_COMMIT` resolved to `75d548b`):

| Artifact | Bytes | SHA-256 |
|---|---|---|
| `build/web/index.html` | 5,443 | `2583af06385ce7993f2db77309b3c764e678aef5afcb5f3bedc278f700d3447b` |
| `build/web/index.wasm` | 32,012,415 | `ff9a6dd128625680e56144c68144397c3ae8118f7b4af23ade85e5adee4446e0` |
| `build/web/index.pck` | 5,990,884 | `2faf9c5a6599969fd31019e020a63a0a39cbc5794893d5ad47dc247e9144938a` |
| `build/web/index.js` | 282,807 | `c430d0e8fbfdbb756b1809ef7b5bb5a3131325ed100bd23c8ff9f353129bbd16` |
| `build/WarsOfZurna-web.zip` (9 files, no stray `.import`) | 15,022,565 | `38930d9b00d39f10db2c0f2d3c54d6cb896cea8072888f24ee805e6281d9e63d` |
| `build/android/WarsOfZurna-debug.apk` | 60,651,852 | `94df270d74b1d81392d3ae7d174f90d6cd58da4c33cf22ee02b96571a40d9f0a` |

Final artifacts were re-exported after the last code edits (helper extraction/line-budget trims); the Chrome and emulator runtime smokes below were re-run against these exact final bytes (screenshots are byte-identical for Web; Android screenshots listed with final hashes).

Web zip also contains `index.apple-touch-icon.png` 14,756 B, `index.icon.png` 20,038 B, `index.png` 21,443 B, `index.audio.worklet.js` 7,298 B, `index.audio.position.worklet.js` 2,968 B. `build/logs` and `build/` stay git-ignored; no keystore is in the repo (debug keystore is the local test key `/tmp/opencode/android_tools/debug.keystore`).

Android badging/signature:

```text
package: name='com.warsofzurna.game' versionCode='1' versionName='1.0.0'
targetSdkVersion:'36'  compileSdkVersion='36'
application-label:'Wars of Zurna'
uses-permission: name='android.permission.INTERNET'
native-code: 'arm64-v8a' 'x86_64'
apksigner: Verifies; v2 scheme: true; v3 scheme: true; Number of signers: 1   # debug key androiddebugkey
aapt2 note: prebuilt-template warning about themed_icon anydpi-v26 file reference (template quirk, app installs/launches)
```

Release APK was **not** built (no owner release keystore on this host); `--release` correctly refuses with exit 2. No AAB/Play Store artifact.

## 4. Runtime tests actually run

### 4.1 Web build in local HTTP server + headless Chrome (software WebGL)

```bash
python3 -m http.server 8099 --bind 127.0.0.1 --directory build/web &
CHROME=/tmp/opencode/chrome/chrome-headless-shell-linux64/chrome-headless-shell
"$CHROME" --no-sandbox --use-gl=angle --use-angle=swiftshader --enable-unsafe-swiftshader \
  --disable-dev-shm-usage --screenshot=/tmp/opencode/web_android_test/web_main_menu_1600x900.png \
  --window-size=1600,900 --virtual-time-budget=90000 http://127.0.0.1:8099/index.html
# same with --window-size=1280,720 -> web_main_menu_1280x720.png
```

- Both screenshots show the real **Wars of Zurna** main menu: `RELEASE · v1.0.0`, title, `Skirmish vs AI`, `Multiplayer`, Help/Settings/Quit (not only the Godot splash; `--virtual-time-budget=25000` was too short and captured the splash, `90000` captured the menu).
- Console log: `Godot Engine v4.8.stable.official.6b1d9928d`, `OpenGL API OpenGL ES 3.0 (WebGL 2.0 ...) - Compatibility`, `Build configuration: Emscripten 6.0.12, single-threaded, no GDExtension support.`; no JS/WASM/WebGL/script errors; only the expected headless autoplay warning (`AudioContext was not allowed to start... user gesture`).
- Screenshots (re-captured against final build bytes): `/tmp/opencode/web_android_test/web_main_menu_1600x900.png` (162,847 B, sha256 `364a0795…`), `web_main_menu_1280x720.png` (166,556 B, sha256 `1ebb7c84…`).
- **Not automated:** clicking through Multiplayer → server browser → join room inside the browser (no CDP/browser automation script). The Web build contains the same `NetworkTransport`/`DedicatedRoomClient` WebSocket path verified by the native multi-process test below; Web always resolves to `ws://host:port`.

### 4.2 Android debug APK on the running emulator (`bf_api35`, x86_64, software GPU)

```bash
ANDROID_HOME=/tmp/opencode/android_tools/sdk
$ANDROID_HOME/platform-tools/adb install -r build/android/WarsOfZurna-debug.apk   # Success
adb shell monkey -p com.warsofzurna.game -c android.intent.category.LAUNCHER 1
# activity: com.warsofzurna.game/com.godot.game.GodotAppLauncher
adb shell wm size 1280x720; adb shell wm density 213   # clearer screenshot (default AVD 320x640 forced to 640x320 landscape)
adb exec-out screencap -p > /tmp/opencode/web_android_test/android_main_menu_1280x720.png
adb shell input tap 640 512   # "Skirmish vs AI" -> nation select screen (touch/emulated mouse works)
```

- Activity resumed, process alive, landscape orientation enforced (`cur=640x320` on default 320×640 AVD in the first run; `cur=1280x720` after `wm size 1280x720` + `wm density 213` override for the final screenshots), app boots to the real main menu (`WARS OF ZURNA`, `RELEASE · v1.0.0`, buttons) — final screenshot `android_main_menu_1280x720.png` (177,753 B, sha256 `0004e675…`; an earlier 640×320 run `android_main_menu.png` 57,273 B showed the same menu).
- Touch smoke: `adb shell input tap` on **Skirmish vs AI** opened the nation selection / "Start Skirmish" screen (`android_after_tap.png`, 259,780 B, sha256 `483735d3…`), confirming the exported APK receives touch and the emulated-mouse path works. No `SCRIPT ERROR` / `FATAL EXCEPTION` in logcat during launch or tap.
- Emulator residual: on the emulator's SwiftShader GLES3 driver Godot logs one non-fatal shader-program link error at boot — `SceneShaderGLES3: Program linking failed: Fragment shader active uniforms exceed GL_MAX_FRAGMENT_UNIFORM_VECTORS (261)` + `shader failed to compile, unable to bind shader`. The menu and nation-select render fine; this is the software-GL emulator's uniform-vector limit, not a project script error. Physical ARM64 device testing was **not** performed.

### 4.3 Real multi-process cross-play transport tests (native/server processes)

WebSocket default — real match scene + lobby + chat + reconnect:

```bash
NET_MATCH_TEST_PORT=47891 bash tests/multiplayer/run_network_skirmish_match_test.sh   # default websocket
```

Result: **PASS** — server `MARKER dedicated_transport transport=websocket`; alpha `TRANSPORT websocket`, `SCENE_READY slot=1 room=room-1`, `SYNC keyframes=223 deltas=183 max_frame=645 resources=42`, `RESULT winner=1 team=1 title=VICTORY`, **59 checks PASS**; beta `TRANSPORT websocket`, `SCENE_READY slot=2`, `RECONNECTED seq=264`, `LEFT title=DEFEAT`, **51 checks PASS**; `MARKER shell result PASS`; no engine/script errors in any log. This exercises: WebSocket server bind + ready file, two native client processes connecting through `DedicatedRoomClient` over `ws://127.0.0.1:47891`, create/join/ready/start, real `network_skirmish_match.tscn` scene hand-off on the same WebSocket peer, snapshots/deltas/commands/training/hero mount, server-relayed chat (`alpha_ready`), abrupt transport drop + auto-reconnect/resume over a fresh WebSocket peer, forged/rate-limit rejections, forfeit result. Logs: `/tmp/opencode/ws_net_match_logs/`.

Optional ENet UDP — 3-client room test:

```bash
SKIRMISH_TEST_TRANSPORT=enet SKIRMISH_TEST_PORT=47894 bash tests/multiplayer/run_skirmish_room_test.sh
```

Result: **PASS** — server `transport=enet`; alpha `TRANSPORT enet` **45 checks**, beta `TRANSPORT enet` **50 checks** (reconnect/resume, fog, rate limit, leave), gamma `TRANSPORT enet` **23 checks** (reconnect, forfeit broadcast); `MARKER shell result PASS`; no engine errors. Logs: `/tmp/opencode/enet_room_logs/`.

Honest transport residual: running `run_network_skirmish_match_test.sh` with `NET_MATCH_TEST_TRANSPORT=enet` fails at the real-scene hand-off (`BOOT_ERROR last_error='Reconnect token is invalid.' code='invalid_token'`; server log `Unable to send packet on channel 0, max channels: 0`). The same failure was reproduced on a clean worktree of baseline HEAD (`e2b3e92`, default ENet) — it is pre-existing ENet scene-handoff behavior, not introduced by this change. WebSocket (the new cross-play default) passes the same test; ENet still passes the room/create/join/ready/match-command/reconnect/forfeit flow.

### 4.4 Targeted automated suites (run once each; failing methods only rerun)

| Command / suite | Result |
|---|---|
| `SUITES=res://tests/unit/test_network_transport.gd,res://tests/unit/test_dedicated_server_config.gd` | 10 tests, 0 failed (transport normalization/env precedence, address/IPv6/URL sanitization, peer factories, WebSocket/ENet peer types, server/client defaults) |
| `SUITES=res://tests/integration/test_network_touch_controls.gd` | 2 tests, 0 failed (touch layer attached in `NetworkSkirmishMatch`; one-finger select; two-finger tap → network move/attack intents; long-press → one move intent; two-finger pan; HUD minimap ignored; PauseMenu/Help/reconnect pause block touch) |
| `SUITES=res://tests/integration/test_touch_controls.gd,res://tests/unit/test_dedicated_ui_scenes.gd` | 12 tests, 0 failed (local touch layer unchanged; dedicated UI scenes config/connection-state helpers) |
| `SUITES=res://tests/unit/test_main_menu.gd,res://tests/integration/test_server_browser_ux_ui.gd` | 16 tests, 0 failed |
| `SUITES=res://tests/integration/test_network_skirmish_match.gd` | 5 tests, 0 failed |
| `SUITES=res://tests/unit/test_release_config.gd` | **12 tests, 0 failed** (five presets incl. Web/Android + options, project mobile/Web settings, script/preset/artifact checks, manifest/workflow/docs/README tokens) |
| `tools/run_content_validation.gd` | **RESULT: PASSED (0 error(s), 0 warning(s))** — scanned 216 `.tres` (216 loaded), 9 registries / 172 entries |
| `SUITES=res://tests/unit/test_code_hygiene.gd` (LAST) | **4 tests, 0 failed** (typed public funcs, size budget, discoverability, no debug/unfinished markers); fixed `network_skirmish_match.gd`/`network_match_input.gd`/`main_menu.gd` over-budget lines via `NetworkMatchTouch` helper + trims and reran hygiene only |
| `test_main_menu.gd` parse/apply methods (re-run after final trim) | 2 tests, 0 failed |
| `bash -n` all export/release/multiplayer shell scripts + `git diff --check` | OK |

`tools/release_manifest.sh` optional artifact logic was exercised in `/tmp/opencode/manifest_sim` with simulated desktop files: `SHA256SUMS` listed the 3 desktop artifacts + `WarsOfZurna-web.zip` + `android/WarsOfZurna-debug.apk`, `sha256sum -c` OK for all, `BUILD_INFO.txt` recorded `web_build`/`android_build` notes. Real desktop binaries were not re-exported in this pass (only Web + Android debug were requested/produced here).

## 5. Known limitations / not verified

- **Android release APK / AAB / Play Store**: not built, not signed with an owner keystore, no store listing, no Play signing/upload. `build/android/WarsOfZurna-debug.apk` is signed with a local **debug** keystore and is for testing only.
- **Physical Android device (ARM64)**: not tested; runtime evidence is the x86_64 API 35 emulator with software GL. The boot shader uniform-limit warning above is emulator-specific.
- **iOS / macOS / consoles**: no presets or builds.
- **Browser UI cross-play click-through**: not automated in Chrome; Web main menu rendering and console cleanliness were verified, and the shared WebSocket transport/client code was verified with real multi-process native clients. A three-surface Web↔Android↔desktop manual match is still needed.
- **Web serving / TLS**: the Web build is served over plain HTTP locally (`python3 -m http.server`). Browsers block `ws://` from an `https://` page; an internet-facing deployment must serve the Web build over HTTPS and put a TLS-terminating reverse proxy in front of the WebSocket server so clients dial `wss://` (this preset/helper currently builds `ws://`). No TLS/auth/accounts; LAN/trusted-community use only (same security posture as before, now over WebSocket TCP 7000 instead of ENet UDP 7000).
- **WebSocket server load/soak**: no 8-seat or long-duration WebSocket soak/latency profile; server max-clients is enforced by registry/bridge limits rather than the WebSocket bind call. ENet real-scene hand-off still fails as noted above (pre-existing at baseline).
- **Hosted CI**: `.github/workflows/release.yml` was updated to install Web/Android templates, set up JDK 17, export all targets and upload the Web zip/wasm/pck and Android debug APK alongside desktop artifacts, but the hosted run is **unverified** (same as before).
- **Touch UI**: virtual keyboard helper is enabled for Web, but mobile text entry (chat/seed fields) still depends on the platform keyboard; no gamepad touch overlay, no multi-touch gesture remapping. Touch hint/ripple are cosmetic; gameplay authority stays on the server.
- **Windows runtime / installer / code signing / auto-updater** remain as documented in `docs/KNOWN_LIMITATIONS.md`.
