# Wars of Zurna 1.5.3 — Release Notes

**Release date:** 2026-12-30 · **Version:** `1.5.3` (SemVer patch, build label `release`, menu stamp `RELEASE  ·  v1.5.3`) · **Engine:** Godot 4.8 stable (`4.8.stable.official.6b1d9928d`).

Wars of Zurna is a competitive hybrid **RTS + hero action** game built with typed GDScript and low-poly medieval-fantasy procedural 3D art/audio. 1.5.3 is an **AI, naval-logistics and lighting patch** on top of 1.5.2: same Skirmish-only modes, content, rules, saves/settings and network protocol; no breaking changes. Full 3D models and limb/pose animations remain enabled at every quality level.

## What is new in 1.5.3

### AI decision freezes removed (Rev 103)

- **Navigation:** incremental route block mask (felled tree/new building ~38 ms → ~4–7 ms on 8p maps), certified-clear cells skip exact blocker samples, connected-component ship reachability, coarse-block ship routes.
- **Decision pipeline:** one small decision stage per live 30 Hz tick, sliced threat scan, route planning turns between AIs with deterministic back-off, building search and site creation on separate ticks. Enemy AI events no longer rebuild the local player's HUD (spectator refreshes coalesce to one per frame).
- **Measured AI decision max:** sea 2p **693 → 25.2 ms** (p95 8.8 → 1.76), 1000v1000 **58 → 25.5 ms**, 8p **82 → 39.3 ms**.

### Naval AI and island colonies (Rev 103–104)

- **Voyages:** `AiNavalCrossing` runs per-ship voyages (load → sail → unload) with army and colony missions; squads of 3–5 board together, up to three transports form convoys, landings spread across shore spots and avoid built-up or defended coasts, damaged ships beach early, lost ships are replaced and soldiers stranded on empty islands are picked up. Warships escort loaded transports and only bombard coastal buildings; Merchant Cogs keep trading.
- **Colonization (`AiColonyPlanner`):** AIs send 2–3 worker settler parties by transport to unoccupied islands, reserve wood for and build an overseas Resource Camp, then a Watchtower and later a Town Center, gather and deliver locally, reinforce weak colonies and keep colonists out of the home worker pool. 4-island sea runs build 1–2 overseas camps per AI.
- **Unpredictability:** seeded `AiVariety` varies decision/attack/drill timing, wave force, attack style (frontal, flank, raid, siege), target choice and landing beach. Same seed replays identically; different seeds diverge.

### AI rule audit and quality fixes (Rev 104)

- **No game-impossible orders:** on island maps every island group is commanded on its own island; `AiOrderGate` drops land-unit moves to another island; siege weapons (cannot board by rule) are neither assigned boarding parties nor trained for crossings. A 600 s rejection audit shows only one "Not enough resources" toast per AI and no failed embark/landing/placement spam.
- **Retreat:** only triggered in real battles or by a campaigning field army, with a regroup cooldown (4p FFA retreat time 340–450 s → 0–110 s).
- **Economy deadlocks fixed:** boars no longer block gold/stone/tree nodes; a generic worker mines gold when no Miner exists so the first specialization fee can be earned; first-ship training no longer stalls research/training behind an unaffordable bank; idle specialists fall back to off-role gathering; the worker goal counts colonists.
- **Workers:** inside build reach they drop stale route waypoints and start building instead of standing at the footprint (fixes stalled colony camps and human worker builds).
- **Low graphics lighting parity:** Low/Medium/High now render the same authored lighting (glow, depth fog, volumetric fog, SSAO, SSIL, sun shadows). Presets differ only in cost controls: Low 0.6 render scale, MSAA off, 1024 shadow atlas, 36 m shadow reach, very-low shadow filter, point-light shadows off; adaptive quality unchanged.

## Verification

- Full suite `tests/run_tests.gd`: **88 suites / 740 tests / 740 passed / 0 failed / 20,655 assertions PASS**.
- Content validator: **PASSED** (226 `.tres`, 9 registry maps / 182 entries, 0 errors / 0 warnings). Code hygiene: **4/4 PASS**.
- AI benches (headless): sea 2p 900 s max 25.2 ms; 1000v1000 25 s max 25.5 ms; 8p 240 s max 39.3 ms. Quality probe: `tools/bench_ai_quality.gd`.
- Lighting parity verified by code and unit tests (`test_graphics_settings_low_end.gd`); no visual screenshot comparison was performed.

## Builds and assets

The GitHub Release for `v1.5.3` publishes fresh builds from the version-bump push via `.github/workflows/release.yml`:

- **Linux x86_64 client:** `WarsOfZurna.x86_64` (embedded PCK)
- **Linux x86_64 dedicated server:** `WarsOfZurnaServer.x86_64` (WebSocket TCP 7000 default, optional ENet)
- **Windows x86_64 client:** `WarsOfZurna.exe` (unsigned portable; advisory Windows runtime smoke)
- **WebGL/Web bundle:** `WarsOfZurna-web.zip` (single-threaded WebGL 2; GitHub Pages `https://sulincix-other.github.io/game-test/`)
- **Android APK:** `WarsOfZurna-debug.apk` (or owner-signed when keystore secrets are configured), arm64-v8a + x86_64, version 1.5.3 / code 11
- **Integrity manifests:** `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` (records `version: 1.5.3`)

Hosted release verified: `.github/workflows/release.yml` run 52743353129 **success** published `v1.5.3` (target `65c050e`, published 2026-12-30T11:49:07Z, 8 assets); Linux/server packaged smoke + advisory Windows smoke PASS; CI run 52743353365 success; Pages run 52743353331 success; pages deploy 52743513871 success.

## Known limitations

Authoritative list: [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md). Highlights: 60 FPS target still open (~7–9 FPS at 1000v1000 on the noisy shared host); single long land routes can take 25–45 ms and building site creation ~12–25 ms; siege weapons and heroes cannot board transports (game rule; AI no longer tries); an island AI whose gold runs out cannot buy transports (no resource exchange); remaining loading hitches (fog configure ~669 ms, dressing, menus, prewarm) and Web single-threaded fallback; unsigned portable desktop binaries + debug Android APK; LAN/self-hosted trust model.
