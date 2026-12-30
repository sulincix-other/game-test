# Wars of Zurna

**Hybrid RTS + Hero Action** — build a forward settlement from nothing, raise an army, level your hero and break the enemy Town Center. Play locally against AI or in 2–8 seat online skirmish rooms. Built with **Godot 4.8** (typed GDScript), low-poly medieval fantasy, 100% self-authored procedural models, audio and UI.

![Wars of Zurna — Aurelith hero commanding an army with relic pickup in the world](docs/images/readme/hero_camera_hud.webp)

## What you can play

- **Local Skirmish + Watch AI vs AI** — local lobby configures 2–8 seats, human/AI slots, teams/team modes, nations, map type/size/seed, starting age/resources, rules and AI profile; **Watch AI vs AI** spectates an all-AI match (player input locked, camera/pause available). 4 nations, 4 ages, 22 technologies, 69 units, 49 buildings, 15 selectable map types (13 concrete + unknown/random) × 5 sizes, 8 heroes with skills and an RPG relic loop, territory capture, walls/gates, ditch/bridge placement + worker demolition, naval transport, 5 AI profiles and seeded combined-arms AI armies.
- **Multiplayer skirmish (2–8 seats)** — self-hosted dedicated server, server browser → 8-slot lobby → networked match with the same HUD, teams/AI seats, reconnects with AI takeover, rematch and host moderation.
- **Hero mode (`T`)** — third-person camera with WASD movement, mouse look, melee strike, aimed ranged shots and 4 hero skills on keys `1`–`4`; paid recall at the Town Center when your hero falls. `NationSelect` includes an 8-hero **Your Hero** start picker (Rev 92 adds Stormcaller); hero models are human-scale `.80`.
- **Icon-first UI & language-independent help** — procedural icon glyphs across menus, local lobby, pause/settings/help and HUD (keycap hints, resource/command/tile icons, short captions + tooltips), plus a **Help Codex Icon Legend / Quick Reference** (F1) for resources, unit roles, commands, map rules, stances and ages.
- **Cross-play** — browser (WebGL), Android and desktop connect to the same server over **WebSocket** (default), with optional **ENet** for desktop LAN.
- **Touch controls** — one-finger select/box-select, long-press or two-finger tap for the context command, pinch zoom and two-finger camera pan (local and networked matches).
- **Plant saplings** — Workers spend **25 food (meat)** via **Plant Sapling** in the Worker tab to plant walk-through saplings; after **3:00** each grows into a harvestable tree (server-authoritative; networked).

## Screenshots & UI tour

<table>
<tr>
<td width="50%"><strong>Main menu (v1.2.2)</strong><br><img src="docs/images/readme/main_menu.webp" alt="Wars of Zurna main menu — Skirmish vs AI and Multiplayer modes"></td>
<td width="50%"><strong>Economy and terrain</strong><br><img src="docs/images/readme/battle_economy.webp" alt="Economy, fields and tooltips in a skirmish match"></td>
</tr>
<tr>
<td width="50%"><strong>Army orders and formations</strong><br><img src="docs/images/readme/command_army.webp" alt="Army orders, formations and order queue — attack-move, patrol, stance"></td>
<td width="50%"><strong>Hero relics and progression</strong><br><img src="docs/images/readme/hero_relics.webp" alt="Relic pickup notification — Aegis Shard +10% armor; hero skills and stat panel"></td>
</tr>
<tr>
<td width="50%"><strong>Map selection</strong><br><img src="docs/images/readme/map_select.webp" alt="Map archetype selection — 15 selectable types (13 concrete + unknown/random), 5 sizes each, diorama preview"></td>
<td width="50%"><strong>Multiplayer lobby</strong><br><img src="docs/images/readme/multiplayer_lobby.webp" alt="8-slot room lobby with roster, team assignment, map/age/rules sync, host controls"></td>
</tr>
<tr>
<td colspan="2"><strong>Hero inspection & progression</strong><br><img src="docs/images/readme/inspect_hero.webp" alt="Hero sheet — identity, progression curve, XP sources, relics, combat stats, abilities unlock progression"></td>
</tr>
</table>

**Screenshots snapshot:**  
Current gallery (v1.2.2 captures; not recaptured for 1.3.0) covers main menu, skirmish economy, army commands, hero relics, multiplayer lobby, map selection and hero progression. Screenshots use **Aurelith Compact** (Dawnmarshal hero), **Mainland Valley** map and **Outpost Age**.
**Missing from gallery (candidates for next refresh):** WebGL/Web mode, mobile touch UI, Settings menu (graphics quality / control rebinding), deathmatch/hero mode selection, gameplay tutorial hints, end-of-match results screen.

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

**Wars of Zurna 1.5.3 (`release`, menu stamp `RELEASE  ·  v1.5.3`)** is a Skirmish-only product: local Skirmish + **Watch AI vs AI** spectator (2–8 seat local lobby with teams, nations, seeds, rules and AI profiles) plus 2–8 seat dedicated-server skirmish rooms. The legacy 1v1 duel mode and its code/tests are removed. 1.5.2 is a loading-responsiveness/freeze-prevention patch on top of 1.5.1: **async/thread staged loading** (`AsyncJob` worker map generation, worker terrain mesh arrays/collision faces, threaded navigation bake, ~8 ms-frame time-sliced world resource spawning; whole staged-load max single-frame gap 1751.5→649.4 ms; deterministic map/world parity preserved; Web single-thread deferred fallback; strategy/roadmap in `docs/ASYNC_AND_THREADING.md`). 1.5.1 content remains included: **AI scan-request cooldowns + 1000v1000 AI/threat/planner cuts** (threat scan 50.6→13.7 ms avg in the 25 s AI bench, deterministic hashes unchanged), **presentation frame-pipeline cuts** (FogGrid bitset commit/diff, animation stagger/idle fast paths/4-phase LOD, marker/VFX/health visibility stagger, multimesh cache), **world-tick spike fixes** (fine threat grid, large-battle spacing bounds-only pass, solid pushout typed scan, mass-death HUD coalescing), **verified idle animation advance + cached attack pose keys**, **hover-pick visibility revalidation + picking pixel-radius broadphase**, **fog-filtered culling fast path + position cache**, and a **fog out-of-grid/edge parity fix**. No gameplay/content/protocol changes; 1.5.0 content (15 map types, 8 heroes, wall→gate conversion, upgrade-only building lineage, cannon VFX, AI conversion/order gate, merged Worker tab + `C` sheep carry, network allowlist 38 actions) remains included. Full 3D models and limb/pose animations are preserved — no 2D/impostor/animation-disabling shortcuts.

Verified for 1.5.3: full `tests/run_tests.gd` **88 suites / 740 tests / 740 passed / 0 failed / 20,655 assertions**, content validator **PASSED (226 `.tres`, 9 registry maps/182 entries, 0 errors/0 warnings)**, hygiene **4/4**. Deterministic hashes unchanged (`1588333385` X11 1000v1000, `855348440` AI bench). 60 FPS is **not yet reached** (1000v1000 X11 ~7–9 FPS on the noisy shared host); optimization continues toward the 60 FPS target under the strict 3D/animation rule. Release notes: [`docs/RELEASE_NOTES_1.5.2.md`](docs/RELEASE_NOTES_1.5.2.md).

**Known limitations** (authoritative list: [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md)):

- 1000v1000 X11 GUI runs ~8.5 FPS and 500v500 ~12.8 FPS on RX 7900 XT OpenGL Compatibility (not the 60 FPS target); worst-hardware/software-renderer optimization continues. WebGL numbers remain SwiftShader software-only.
- Enemy health-bar combat-only filtering, network per-seat hero selection, network exact demolition percent/ETA, heavy map generation speed (`black_forest`/`riverlands`/`badlands` 4p), online lobby/server-browser icon pass, screen-reader/virtual-keyboard and 1280 physical legibility audit remain open.
- Android is a **debug-signed test APK** (arm64-v8a + x86_64, version 1.5.3 / code 11) verified only on an x86_64 emulator — no physical device test, no release signing/AAB/Play Store upload.
- Web was tested locally over `http://` + `ws://`; browser click-through room join E2E and `https://`/`wss://` reverse-proxy hosting are not automated/verified. WebSocket server load/soak is not profiled.
- Desktop release artifacts are unsigned portable builds; Windows interactive runtime, physical mobile touch feel and in-match gamepad commands remain unverified or unimplemented.
- Architecture residuals: two grandfathered facades (world 6,547 / HUD 1,197), manual gate control, unit repair, weather/event VFX wiring, mounted model mesh swap, multi-relic network ownership and full network parity edge cases remain on the roadmap.

## Documentation

- [`docs/RELEASE_NOTES_1.5.3.md`](docs/RELEASE_NOTES_1.5.3.md) — 1.5.3 summary (current)
- [`docs/RELEASE_NOTES_1.5.2.md`](docs/RELEASE_NOTES_1.5.2.md) — 1.5.2 summary
- [`docs/RELEASE_NOTES_1.5.1.md`](docs/RELEASE_NOTES_1.5.1.md) — 1.5.1 summary
- [`docs/RELEASE_NOTES_1.5.0.md`](docs/RELEASE_NOTES_1.5.0.md) — 1.5.0 summary
- [`docs/RELEASE_NOTES_1.4.0.md`](docs/RELEASE_NOTES_1.4.0.md) — 1.4.0 historical summary
- [`docs/RELEASE_NOTES_1.3.0.md`](docs/RELEASE_NOTES_1.3.0.md) — 1.3.0 historical summary
- [`docs/RELEASE_NOTES_1.2.2.md`](docs/RELEASE_NOTES_1.2.2.md) — 1.2.2 historical summary
- [`docs/RELEASE_NOTES_1.2.1.md`](docs/RELEASE_NOTES_1.2.1.md) — 1.2.1 historical summary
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
