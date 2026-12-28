# Wars of Zurna

**Hybrid RTS + Hero Action** — build a forward settlement from nothing, raise an army, level your hero and break the enemy Town Center. Play locally against AI or in 2–8 seat online skirmish rooms. Built with **Godot 4.8** (typed GDScript), low-poly medieval fantasy, 100% self-authored procedural models, audio and UI.

![Wars of Zurna hero-camera HUD](docs/images/readme/hero_camera_hud.webp)

## What you can play

- **Skirmish vs AI** — 4 nations, 4 ages, 22 technologies, 69 units, 46 buildings, 10 map archetypes × 5 sizes, 7 heroes with skills and an RPG relic loop, territory capture, walls/gates, naval transport, 5 AI profiles and difficulty selection.
- **Multiplayer skirmish (2–8 seats)** — self-hosted dedicated server, server browser → 8-slot lobby → networked match with the same HUD, teams/AI seats, reconnects with AI takeover, rematch and host moderation.
- **Hero mode (`T`)** — third-person camera with WASD movement, mouse look, melee strike, aimed ranged shots and 4 hero skills on keys `1`–`4`; paid recall at the Town Center when your hero falls.
- **Cross-play** — browser (WebGL), Android and desktop connect to the same server over **WebSocket** (default), with optional **ENet** for desktop LAN.
- **Touch controls** — one-finger select/box-select, long-press or two-finger tap for the context command, pinch zoom and two-finger camera pan (local and networked matches).
- **Plant saplings** — Workers spend **25 food (meat)** on the Plant tab to plant walk-through saplings; after **3:00** each grows into a harvestable tree (server-authoritative; networked).

## Screenshots

<table>
<tr>
<td width="50%"><img src="docs/images/readme/main_menu.webp" alt="Wars of Zurna main menu"></td>
<td width="50%"><img src="docs/images/readme/battle_economy.webp" alt="Economy, fields and tooltips in a skirmish match"></td>
</tr>
<tr>
<td width="50%"><img src="docs/images/readme/command_army.webp" alt="Army orders, formations and order queue"></td>
<td width="50%"><img src="docs/images/readme/hero_relics.webp" alt="Hero relic pickups in the world"></td>
</tr>
<tr>
<td width="50%"><img src="docs/images/readme/map_select.webp" alt="Map archetype selection"></td>
<td width="50%"><img src="docs/images/readme/multiplayer_lobby.webp" alt="Multiplayer lobby with host controls"></td>
</tr>
<tr>
<td colspan="2"><img src="docs/images/readme/inspect_hero.webp" alt="Hero inspect and progression page"></td>
</tr>
</table>

## Quick start

Requirements: **Godot 4.8 stable** (verified with `4.8.stable.official.6b1d9928d`), GL Compatibility renderer. Desktop builds: Linux x86_64 primary, Windows x86_64 portable export. Web and Android need the matching 4.8 export templates; Android also needs JDK 17 + Android SDK (see [`docs/RELEASE.md`](docs/RELEASE.md)).

```bash
GODOT="${GODOT_BIN:-/home/a/test/Godot_v4.8-stable_linux.x86_64}"

# First run on a clean checkout: refresh import / class cache
timeout 120 "$GODOT" --headless --path . --import

# Play (main menu), or jump straight into a skirmish
"$GODOT" --path .
"$GODOT" --path . -- --skirmish --nation=aurelith --enemy-nation=ironvale

# Dedicated server for Multiplayer (WebSocket default on TCP 7000; add --transport=enet for LAN UDP)
tools/start_dedicated_server.sh 7000 16

# Export builds, write checksums/manifest, run packaged smoke
tools/export_all.sh          # Linux, Windows, server, Web and Android (debug) targets
tools/release_manifest.sh    # build/release/SHA256SUMS + BUILD_INFO.txt
tools/release_smoke.sh       # exported Linux client (menu + skirmish) and server headless
```

- **Multiplayer flow:** start the server, launch the game, open **Multiplayer**, connect to `host:7000`, create or join a skirmish room, ready up and start.
- **Cross-play addresses:** desktop/browser use the host's LAN IP or hostname; the Android emulator reaches the host at `10.0.2.2:7000`. Internet Web hosting must serve the page over `https://` and terminate TLS as `wss://` at a reverse proxy (the client currently dials `ws://`).
- **Exports:** `tools/export_web.sh` → `build/web/index.html` + `build/WarsOfZurna-web.zip`; `tools/export_android.sh` → `build/android/WarsOfZurna-debug.apk` (debug-signed test APK; release signing requires your own keystore, see `docs/RELEASE.md`). Desktop/server outputs include `build/WarsOfZurnaServer.x86_64` (headless dedicated server). The **Windows** `.exe` is an unsigned portable export and remains runtime-unverified.
- **Releases & live WebGL:** tagged builds (Linux, Windows, server, WebGL zip, Android APK + checksums) are published automatically at [github.com/sulincix-other/game-test/releases](https://github.com/sulincix-other/game-test/releases/latest), and the WebGL build is served on GitHub Pages at [sulincix-other.github.io/game-test](https://sulincix-other.github.io/game-test/). Optional server join password/audit flags: `--password` / `WARS_OF_ZURNA_SERVER_PASSWORD`, `--audit-file` / `WARS_OF_ZURNA_AUDIT_FILE`. **Release docs:** full presets, template install, signing/artifact matrix and exit codes live in [`docs/RELEASE.md`](docs/RELEASE.md), [`docs/RELEASE_ARTIFACTS.md`](docs/RELEASE_ARTIFACTS.md), [`docs/integration/release_export.md`](docs/integration/release_export.md) and [`docs/integration/web_android_crossplay.md`](docs/integration/web_android_crossplay.md).

## Controls

| Context | Input |
|---|---|
| Camera (RTS) | WASD / arrows / screen edge, middle-drag pan, wheel zoom, Q/E rotate |
| Select / command | LMB select or box-select, Shift add/queue, RMB context command, Space/F focus |
| Army | R attack-move, P patrol, Shift queue orders, X stop, B build menu, V stance, G garrison alarm, 1–5 control groups |
| Hero mode | `T` toggle, WASD move, mouse look, RMB aim, LMB shoot/strike, Shift sprint, `1`–`4` hero skills, Esc back to RTS |
| Touch | One finger select/box-select, long-press or two-finger tap context command, pinch zoom, two-finger pan |
| Menus | Keyboard, mouse, gamepad navigation; `F1` Help Codex, `H`/`F10` toggle HUD, `L` combat log |

All bindings are rebindable in Settings. See [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md) for the full rules and content overview.

## Release status & known limitations

**Wars of Zurna 1.2.1 (`release`, menu stamp `RELEASE  ·  v1.2.1`)** is a Skirmish-only product: local Skirmish vs AI plus 2–8 seat dedicated-server skirmish rooms. The legacy 1v1 duel mode and its code/tests are removed. 1.2.1 fixes headless music teardown resource leaks and includes the full lag/stutter optimization wave (simulation, AI, presentation, HUD, networking, map loading, audio) plus persisted **Low / Medium / High graphics quality presets** in Settings → Display.

Verified in the 1.2.0 wave: lean unit gate **11 suites / 60 tests / 5174 assertions PASS**, content validator **PASSED (218 `.tres`, 0 errors/warnings)**, hygiene **4/4 PASS**, headless settings/map/audio smoke **SMOKE_OK**, graphics preset API probe **GFX_API_OK**, and fast benchmark world_2p/4p/8p + match_scene_2p within budget (the untouched route_planner 25-sample fast tail was 1.98 ms over its 250 ms P95 target; full baseline remains 163.2 ms PASS). Earlier cross-play evidence (Web main menu in headless Chrome, Android debug APK emulator boot, two-process WebSocket match) remains in `docs/integration/web_android_crossplay.md`.

**Known limitations** (authoritative list: [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md)):

- Android is a **debug-signed test APK** (arm64-v8a + x86_64) verified only on an x86_64 emulator — no physical device test, no release signing/AAB/Play Store upload.
- Web was tested locally over `http://` + `ws://`; browser click-through room join E2E and `https://`/`wss://` reverse-proxy hosting are not automated/verified. WebSocket server load/soak is not profiled.
- Desktop release artifacts are unsigned portable builds; Windows runtime, hosted CI workflows, physical mobile touch feel, screen-reader/virtual keyboard and in-match gamepad commands remain unverified or unimplemented.
- Balance passes with an honest caveat: finishes in the automated 4× batch are AI resignation concessions, and the other 9 map archetypes/transport/garrison AI use are not covered end-to-end. No full-suite green run is recorded at the release commit.
- Manual gate control, unit repair, weather/event VFX wiring, mounted model mesh swap, and full network parity edge cases remain on the post-1.0 roadmap.

## Documentation

- [`docs/RELEASE_NOTES_1.2.1.md`](docs/RELEASE_NOTES_1.2.1.md) — 1.2.1 summary (current)
- [`docs/RELEASE_NOTES_1.2.0.md`](docs/RELEASE_NOTES_1.2.0.md) — 1.2.0 historical summary
- [`docs/RELEASE_NOTES_1.1.0.md`](docs/RELEASE_NOTES_1.1.0.md) — 1.1.0 historical summary
- [`docs/RELEASE_NOTES_1.0.0.md`](docs/RELEASE_NOTES_1.0.0.md) — 1.0.0 historical summary
- [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md) — product boundaries and known gaps
- [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md) · [`docs/TECHNICAL_DESIGN.md`](docs/TECHNICAL_DESIGN.md) — rules, content and architecture
- [`docs/NETWORKING.md`](docs/NETWORKING.md) · [`docs/DEDICATED_SERVER.md`](docs/DEDICATED_SERVER.md) — protocol, authority, server launch and ops
- [`docs/TESTING.md`](docs/TESTING.md) — test commands and verification notes
- [`docs/RELEASE.md`](docs/RELEASE.md) · [`docs/RELEASE_ARTIFACTS.md`](docs/RELEASE_ARTIFACTS.md) · [`docs/RELEASE_CHECKLIST.md`](docs/RELEASE_CHECKLIST.md) · [`docs/CHANGELOG.md`](docs/CHANGELOG.md)
- [`docs/integration/web_android_crossplay.md`](docs/integration/web_android_crossplay.md) · [`docs/integration/mobile_touch_controls.md`](docs/integration/mobile_touch_controls.md) · [`docs/integration/hero_camera_hud_polish.md`](docs/integration/hero_camera_hud_polish.md) · [`docs/integration/ai_tactics_difficulty.md`](docs/integration/ai_tactics_difficulty.md)
- [`docs/ASSET_CREDITS.md`](docs/ASSET_CREDITS.md) — all assets are procedural/self-authored; `assets/` holds only original SVG cursor/app icons
- [`docs/PROJECT_SCORECARD.md`](docs/PROJECT_SCORECARD.md) · [`docs/NEXT_TODO.md`](docs/NEXT_TODO.md) — 40-category rubric and next priorities

Quick validation from a checkout:

```bash
timeout 120 "$GODOT" --headless --path . --import
bash tools/run_fast_checks.sh   # import, validator, lean fast unit subset, hygiene last
```

Use targeted suites and rerun only a failing test method (`TEST_FILTER=...`) after a failure — see [`docs/TESTING.md`](docs/TESTING.md).
