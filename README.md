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

Requirements: **Godot 4.8 stable** (verified with `4.8.stable.official.6b1d9928d`), desktop Forward+ renderer (GL Compatibility for mobile/Web). Desktop builds: Linux x86_64 primary, Windows x86_64 portable export. Web and Android need the matching 4.8 export templates; Android also needs JDK 17 + Android SDK (see [`docs/RELEASE.md`](docs/RELEASE.md)).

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

**Wars of Zurna 1.5.8 (`release`, menu stamp `RELEASE  ·  v1.5.8`)** is a Skirmish-only product: local Skirmish + **Watch AI vs AI** spectator (2–8 seat local lobby with teams, nations, seeds, rules and AI profiles) plus 2–8 seat dedicated-server skirmish rooms. The legacy 1v1 duel mode and its code/tests are removed. 1.5.8 is a **gameplay, AI, pacing and performance patch** on top of 1.5.7 packaging the Rev 121–131 waves: AI doctrine/forward bases/walls, naval task forces and island landings, bridge crossings/army rally, natural CollapseRules finish (removed timed no-TC surrender), territory anti-snowball/site crisis, formation stat identity/resource age locks, weighted stage budget 4/tick + chunked route caches/budgets + live placement deferral, 5+ late closure and pure-combat reveal, Forward+ desktop renderer, sliced animation reconcile/minimap blips and HUD/hero recall/relic/weather parity. 1.5.7 visual fixes and 1.5.6 performance waves remain included; full 3D models and limb/pose animations are preserved — no 2D/impostor/animation-disabling shortcuts.

Verified for 1.5.8: final targeted gate **17 suites / 100 tests / 0 failed** (`/tmp/opencode/t41_targeted_tests.log`), last full suite Rev 128 **107 suites / 793 tests / 792 passed / 1 failed** fixed + filtered rerun **1/1 PASS** (not rerun after Rev 129–131), content validator **PASSED (227 `.tres`, 9 registry maps/182 entries, 0 errors/0 warnings)**, hygiene **4/4**; final 8p seed 4242 ends **717.4 s** with 8p seeds 4242/7/42 = **717.6/731.0/740.7 s** and 4p QA seeds **659–687 s** all collapse. Hosted `v1.5.8` published 2027-01-02T09:37:08Z target `081217e` (release run **53279158900**: export/publish + Linux/server packaged smoke **success**, advisory Windows runtime smoke **cancelled/unverified**; 8 assets), CI **53279159120** success, Pages **53279158901** + gh-pages deploy **53279284968** success (HTTP 200). Rendered 8p GPU/Vulkan smoke remains blocked (no display); 1000v1000 60 FPS target remains open and was not rerun in Rev 124–131. Release notes: [`docs/RELEASE_NOTES_1.5.8.md`](docs/RELEASE_NOTES_1.5.8.md).

**Known limitations** (authoritative list: [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md)):

- 1000v1000 X11 GUI runs ~23–25 FPS (~42–44 ms) on RX 7900 XT OpenGL Compatibility (not the 60 FPS target); worst-hardware/software-renderer optimization continues. WebGL numbers remain SwiftShader software-only.
- Enemy health-bar combat-only filtering, network per-seat hero selection, network exact demolition percent/ETA, heavy map generation speed (`black_forest`/`riverlands`/`badlands` 4p), online lobby/server-browser icon pass, screen-reader/virtual-keyboard and 1280 physical legibility audit remain open.
- Android is a **debug-signed test APK** (arm64-v8a + x86_64, version 1.5.8 / code 16) verified only on an x86_64 emulator — no physical device test, no release signing/AAB/Play Store upload.
- Web was tested locally over `http://` + `ws://`; browser click-through room join E2E and `https://`/`wss://` reverse-proxy hosting are not automated/verified. WebSocket server load/soak is not profiled.
- Desktop release artifacts are unsigned portable builds; Windows interactive runtime, physical mobile touch feel and in-match gamepad commands remain unverified or unimplemented.
- Architecture residuals: two grandfathered facades (world 6,547 / HUD 1,197), manual gate control, unit repair, weather/event VFX wiring, mounted model mesh swap, multi-relic network ownership and full network parity edge cases remain on the roadmap.

## Documentation

- [`docs/RELEASE_NOTES_1.5.8.md`](docs/RELEASE_NOTES_1.5.8.md) — 1.5.8 summary (current)
- [`docs/RELEASE_NOTES_1.5.7.md`](docs/RELEASE_NOTES_1.5.7.md) — 1.5.7 historical summary
- [`docs/RELEASE_NOTES_1.5.6.md`](docs/RELEASE_NOTES_1.5.6.md) — 1.5.6 historical summary
- [`docs/RELEASE_NOTES_1.5.5.md`](docs/RELEASE_NOTES_1.5.5.md) — 1.5.5 historical summary
- [`docs/RELEASE_NOTES_1.5.4.md`](docs/RELEASE_NOTES_1.5.4.md) — 1.5.4 summary
- [`docs/RELEASE_NOTES_1.5.3.md`](docs/RELEASE_NOTES_1.5.3.md) — 1.5.3 summary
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
