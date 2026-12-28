# Wars of Zurna 1.1.0 — Release Notes

**Release date:** 2026-12-29 · **Version:** `1.1.0` (SemVer, build label `release`, menu stamp `RELEASE  ·  v1.1.0`) · **Engine:** Godot 4.8 stable (`4.8.stable.official.6b1d9928d`).

Wars of Zurna is a competitive hybrid **RTS + hero action** game: build a settlement from a minimal Town Center foothold, gather and manage an economy, raise counter-based armies, capture territory sites, and directly control a nation hero in third-person hero mode. It is a Skirmish-only product (local **Skirmish vs AI** plus dedicated-server **2–8 seat skirmish rooms** in **Multiplayer**) built with typed GDScript, low-poly medieval-fantasy procedural art/audio and no third-party assets/addons.

## What is new in 1.1.0

This release packages the post-1.0.0 waves verified through scorecard Rev 74:

- **World rules and units:** worker-only drill conversion, one-worker-per-tree gathering, soldier/ship spacing separation, ship land-click rerouting to navigable water, shared shore approach with auto-embark/cargo manifest/unload, garrison occupants and release action, neutral destructible water-only **Wooden Bridge** (`building.wooden_bridge`, 47 authored buildings / 31 buildable), wall-line skip-and-build for blocked cells, open-gate route replanning, sandy shores, passive production rate HUD, steady-hull ship animation and hero-cam golden-hour sky with bounded depth fog.
- **Combat and hero balance:** combat-only victory (score/tie/capture/time finishes removed; site count scales with player capacity), mounted hero +25% incoming damage, ranged hero +30% damage, bounded hero camera with depth fog, behind-building character markers for local and network matches, AI building spacing and worker-walk sapling planting.
- **Maps and resources (AoE2 Arabia reference):** richer resource density (8 sheep/player, 2 boars, berry patches, deer herds, 3-node home gold/stone, contested mines, wood stacks 80–110, tree yields 95–135, fish shoals 300 food at 4.5 m spacing), mirrored wild groves and extra hills; fish-only animated shoal redesign with five-fish school and realistic underwater models; single-ewe sheep model.
- **Naval, security and operations:** naval attack routing in the naval domain, 10-archetype/40-map naval geometry and counter coverage, optional shared-secret join password (`--password`/`WARS_OF_ZURNA_SERVER_PASSWORD`) with lockout, persistent sanitized audit log, IPv6/URL transport fuzzing; GitHub Release auto-tagging and WebGL GitHub Pages CI/CD.
- **UI, performance and content:** HUD framed command sections and clickable production queue strip, prerendered icons/thumbnails, loading screen, static model batching, sampled CC0 audio with crossfade/fallback synth, fog-safe ocean/pond water and minimap ocean layer, 131-model gallery fit, guided tutorial polish, accessibility/gamepad fixes, plus test-fixture alignment for the 47 authored buildings/31 buildable roster.

## Builds and assets

The GitHub Release for `v1.1.0` publishes fresh builds of this version:

- **Linux x86_64 client:** `WarsOfZurna.x86_64` (embedded PCK)
- **Linux x86_64 dedicated server:** `WarsOfZurnaServer.x86_64` (WebSocket TCP 7000 default, optional ENet)
- **Windows x86_64 client:** `WarsOfZurna.exe` (unsigned portable; advisory Windows runtime smoke)
- **WebGL/Web bundle:** `WarsOfZurna-web.zip` (single-threaded WebGL 2; also served at `https://sulincix-other.github.io/game-test/`)
- **Android APK:** `WarsOfZurna-debug.apk` (or owner-signed `WarsOfZurna.apk` when release keystore secrets are configured); version `1.1.0`, version code `2`, arm64-v8a + x86_64
- **Integrity manifests:** `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` (records `version: 1.1.0`)

Metadata updated for this release: `project.godot` `config/version="1.1.0"`, Windows preset `file_version`/`product_version="1.1.0.0"`, Android `version/code=2` / `version/name="1.1.0"`, main menu `RELEASE  ·  v1.1.0` / `Release 1.1`, and the release workflow now reads `docs/RELEASE_NOTES_<version>.md` so each release body shows its own notes.

## Controls and modes summary

- **Skirmish vs AI:** choose nation, map type (10 archetypes × 5 sizes), seed, starting age, fog/auto-attack options; start with Town Center, Workers, Militia and your nation hero; unlimited combat-only matches end by elimination/Town Center destruction/resign; Pause/Help/Inspect/Settings/result/rematch/guided tutorial.
- **Multiplayer:** server browser → 8-slot lobby → networked skirmish match sharing the single-player `SkirmishHud` with fog-filtered compact snapshots, reconnect/resume + AI takeover, forfeit, in-place rematch, room/lobby chat, host moderation, optional join password and audit logging. Intended for LAN/self-hosted trusted communities (no accounts/TLS-in-server/NAT traversal).
- **Controls:** WASD/edge/middle-drag/wheel camera (fixed yaw), select LMB/drag/Shift, command RMB, stop `X`, attack-move `R`, patrol `P`, Shift queue, formations/Orders tab, control groups 1–5, build `B`, pause/cancel `Esc`, idle worker `.`, all army Ctrl+A/F2, stance `V`, garrison alarm `G`, hero mode `T`, hero skills 1–4, combat log `L`, Help `F1`, HUD `H`/F10. Inputs are rebindable in Settings → Controls.

## Known limitations

The authoritative list is [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md); highlights:

- **Security/distribution:** self-hosted/LAN trust model, optional join password but no accounts/TLS-inside-server/matchmaking/NAT traversal/anti-cheat/per-IP limits; unsigned portable desktop binaries (no installer/code signing/auto-updater/crash reporter/storefront); Android APK is debug-signed unless owner signing secrets are configured; Windows interactive runtime remains advisory/unverified locally; macOS/consoles out of scope.
- **Gameplay/content residuals:** manual gate control and unit repair absent; some worker/economy QoL, command-layer, hero RPG, AI profile/archetype coverage, audio listening/accessibility and network-parity residuals remain as tracked in the scorecard; full-suite green at a single commit and real WAN 8-seat human soak are not claimed.
- **Release notes accuracy:** historical 1.0.0 release notes remain in [`RELEASE_NOTES_1.0.0.md`](RELEASE_NOTES_1.0.0.md); hosted workflow results are recorded in [`integration/github_release_pages.md`](integration/github_release_pages.md).

## Verification summary

- Fast-check fixture alignment (Rev 74): failing/affected building-count methods rerun PASS; content validator PASSED (218 `.tres`, 0 errors/warnings); code hygiene 4/4 PASS.
- Release metadata/config suite: `tests/unit/test_release_config.gd` and `tests/unit/test_main_menu.gd` rerun after the 1.1.0 bump (see `docs/RELEASE_CHECKLIST.md` sign-off).
- Hosted `release.yml` on the version-bump push builds Linux/Windows/server/Web/Android artifacts, verifies checksums, runs Linux/server packaged smoke + advisory Windows smoke, and publishes/updates the latest GitHub Release (`v1.1.0`); `pages.yml` rebuilds GitHub Pages WebGL from the same commit.
