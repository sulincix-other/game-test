# Wars of Zurna — Next To-Do List (40-category rubric, Rev 81)

> Standing user rules: "Her iş bitimi oyunu derecelendirip yeni yapılması gerekenler listesi çıkart." ·
> "Skorların hepsini 100 yapmaya çalış. en zayıf olandan başla. kategori sayısını arttır ve daha detaylı analiz et." ·
> Always report the FULL 40-row scorecard table; rerun only the failing test/method, never whole passing batches.
> Rev 81 — 40-category rubric, snapshot **95.7 / 100** (weighted 95.71); full table + evidence in `docs/PROJECT_SCORECARD.md`.
> Rev 81 note: long-file refactor + dedupe + X11 100v100 render optimization wave — 10 monoliths split into ~70 focused modules with behavior/determinism snapshots (skirmish_world 13,051→10,068, hud 6,702→6,048, ai 4,768→2,060, match 4,009→2,651, icons 2,212→54, model/VFX/map factories split, 203/203 icons + 161/161 + 35/35 snapshots identical, map hashes identical; LEGACY_LARGE_SCRIPTS trimmed to 4); X11 llvmpipe 100v100 avg frame 258.2→180.0 ms (-30.3%), FPS 3.91→5.61 (+43.5%), draw calls 20,690→10,637 (-48.6%), unique meshes 20,062→1,927 (-90.4%), sim hash 1684493161 preserved; final_rev81 FPS avg 5.623 (P50 5.730/P95 6.309), draws avg 10,635.9 max 12,587, 1871/1927 unique meshes; #38 89→92, #37 stays 99 (llvmpipe/GPU residual); fast checks 4/4 + 60/60 tests PASS.
> Rev 80 — 40-category rubric, snapshot **95.7 / 100** (weighted 95.65); full table + evidence in `docs/PROJECT_SCORECARD.md`.
> Rev 80 note: 100v100 mixed-army benchmark + optimization wave — new `world_100v100` scenario fast 32.687/38.469/42.379 ms FAIL → 18.473/28.128/32.736 ms PASS; full matrix world_100v100 17.188/25.534 P95 PASS (90 samples), world_8p 11.396/12.915; #37 98→99, #38 88→89 (new `AnimalBehaviorBridge`, `resource_node_entity` 984 lines); `bash tools/run_fast_checks.sh` PASS 4/4.
> Rev 79 — 40-category rubric, snapshot **95.6 / 100** (weighted 95.62); full table + evidence in `docs/PROJECT_SCORECARD.md`.
> Rev 79 note: 1.2.1 patch release fixes headless OGG music teardown leak exposed by hosted `v1.2.0` smoke; local menu 8/8 + skirmish 4/4 + full `release_smoke.sh` PASS; push triggers hosted `v1.2.1` release + Pages refresh.
> Rev 78 note: 1.2.0 release metadata + `docs/RELEASE_NOTES_1.2.0.md`; version-bump push triggers hosted `v1.2.0` release and Pages WebGL refresh; code unchanged from Rev 77.
> Rev 77 note: parallel lag/stutter optimization wave landed across simulation/AI/presentation/HUD/network/map/audio + persisted Low/Medium/High graphics quality preset (#36 94→95); fast bench world_8p 24.61/26.10 avg/P95 PASS; full slow bench not re-run.
> Rev 76 — 40-category rubric, snapshot **95.6 / 100** (weighted 95.59); full table + evidence in `docs/PROJECT_SCORECARD.md`.
> Rev 76 note: test suite ruthlessly pruned per user request — 388 headless suites → 11 pure-logic unit suites / 60 tests; integration/scene/UI/multiplayer/visual/fixture tests deleted; fast gate is import → validator → 10 unit suites → hygiene.
> Rev 75 — version bumped to **1.1.0**; `release.yml` publishes fresh builds to a new `v1.1.0` GitHub Release with dynamic `docs/RELEASE_NOTES_${VERSION}.md` notes. Rev 74 note: fast-check fixture alignment for `building.wooden_bridge` (47 authored buildings / 31 buildable / Outpost 13 unlocks).
> Rev 75 note: version bumped to **1.1.0**; `release.yml` publishes fresh builds to a new `v1.1.0` GitHub Release with dynamic `docs/RELEASE_NOTES_${VERSION}.md` notes. Rev 74 note: fast-check fixture alignment for `building.wooden_bridge` (47 authored buildings / 31 buildable / Outpost 13 unlocks).

## Priority queue (lowest score first)

- [ ] **#10 Stances, morale & auto-combat behavior** — score **90** (w2) · gap: deeper defend/retreat/hold behavior, formation/tactics modifiers, stance readability audit
- [ ] **#7 Unit roster & counter balance** — score **92** (w3) · gap: balance freshness gate, per-archetype roster proof, pure-elimination policy decision
- [ ] **#8 Damage, armor, abilities & combat rules** — score **92** (w3) · gap: mounted hero +25% vulnerability, ranged hero +30%; morale AI awareness, weather/event modifiers, standalone ability/status audit
- [ ] **#17 Objectives, match flow, victory, results & rematch** — score **92** (w3) · gap: combat-only victory + capacity/2 sites landed; start countdown, live lobby rematch return, full network result parity
- [ ] **#38 Architecture, modularity & code quality** — score **92** (w2) · gap: 10 monoliths split into ~70 focused modules + legacy list trimmed to 4 (world 10,068 / hud 6,048 / match 2,651 / ai 2,060 still >1000 and grandfathered); CODEBASE_MAP/Technical Design refresh, dead-path cleanup, files near 999-line ceiling
- [ ] **#15 AI economy & age progression** — score **93** (w3) · gap: AI placed bases spaced 2.2m; balance freshness gate, all-archetype/tech/AI economy verification, pure-elimination finish
- [ ] **#5 Repair, cancellation, refunds & queue lifecycle** — score **93** (w2) · gap: queue strip cancel/clear parity, prerequisite refresh fix; manual gate control, unit repair, placement-cost cancel preview parity
- [ ] **#27 Security hardening, privacy & anti-abuse** — score **93** (w2) · gap: auth/TLS/IP limits (post-1.0 LAN model), moderation/audit persistence, long security soak
- [ ] **#28 Multiplayer E2E, soak & compatibility testing** — score **93** (w1) · gap: browser room-join E2E, 3-surface live match, physical ARM64 device test, hosted CI network run
- [ ] **#9 Army command depth: attack-move, patrol, queue & formations** — score **94** (w3) · gap: server formation-preference replication, worker queued-order handling, formation combat modifiers
- [ ] **#16 AI tactics, defense & difficulty UX** — score **94** (w3) · gap: AI building spacing gap; command-layer/garrison AI use, all-archetype tactics proof, manual profile playtest
- [ ] **#25 Lobby, room browser & Quick Match UX** — score **94** (w3) · gap: click-count/reduced-motion audit, screen-reader E2E, live match-to-lobby handoff
- [ ] **#13 Siege, fortifications & wall combat** — score **94** (w2) · gap: manual gate control, unit repair, deeper wall/gate/garrison UX
- [ ] **#35 Audio, music & cue design** — score **94** (w2) · gap: CC0 sampled audio + crossfade/loop flags/fallback synth 44 tests; human listening pass, network completion audio parity, ambience variety
- [ ] **#39 Testing, CI & verification discipline** — score **98** (w2) · gap: lean 11-unit-suite core (60 tests) after Rev 76 pruning; no integration/E2E automated coverage; external CI evidence
- [ ] **#11 Hero action, skills & hero combat feel** — score **95** (w3) · gap: mounted vulnerability, ranged buff, bounded hero cam 58m/fog; mounted mesh swap, aimed ground-skill polish, hero audio cues, hero HUD in network match
- [ ] **#19 Map navigation, reachability & playability** — score **95** (w2) · gap: verify map owner resource-density/openness/fish-spacing wave
- [ ] **#24 Reconnect, AI takeover & session lifecycle** — score **95** (w2) · gap: live lobby rematch return, ENet real-scene handoff baseline bug, WAN/long soak, token transport security
- [ ] **#26 Dedicated server runtime, scalability & hosting ops** — score **95** (w2) · gap: WebSocket wss reverse-proxy guide, server load/8-seat WS soak, remote ops/metrics exporter
- [ ] **#36 Accessibility & settings** — score **95** (w3) · gap: Low/Medium/High graphics quality preset landed (Rev 77); screen reader, physical mobile text entry verification, 1280 min-text/contrast audit
- [ ] **#1 Core resource gathering & worker economy** — score **97** (w3) · gap: remaining worker QoL/farm reseed/fish yield feedback; fish visual now 10/10 underwater target
- [ ] **#12 Hero RPG progression & relic loop** — score **96** (w3) · gap: multi-relic network ownership, AI progression policy, inspect hero density
- [ ] **#21 Server authority & command validation** — score **96** (w3) · gap: plant_sapling worker arrival/neutral validation; hosted CI/gameplay fuzz parity, authenticated ops model, bridge/server hardening proof
- [ ] **#2 Trade, passive income & livestock conditions** — score **96** (w2) · gap: farm auto-reseed, overlapping aura style, livestock pen polish
- [ ] **#33 Onboarding, guided tutorial & help codex** — score **96** (w2) · gap: multiplayer onboarding/progressive tips, help copy count resync, coverage test
- [ ] **#4 Production, population & building tiers** — score **97** (w3) · gap: clickable production queue strip; tier visual distinction at RTS zoom, network preview residuals
- [ ] **#22 Network protocol, wire compactness & delta sync** — score **97** (w3) · gap: legacy snapshot diagnostic warn, adaptive interest radius, field internal state, long protocol soak
- [ ] **#34 Controls, camera & input ergonomics** — score **97** (w3) · gap: Q/E rotation removed fixed-yaw + settings/keybind cleanup; physical-device touch gestures, haptics/rebind settings, in-match gamepad commands
- [ ] **#6 Transport & amphibious logistics** — score **97** (w2) · gap: multi-ship mixed fleet UX and AI sea logistics evidence
- [ ] **#14 Naval combat, transport & water playability** — score **97** (w2) · gap: naval balance loop coverage and AI sea full playability
- [ ] **#3 Construction placement & fortification building** — score **98** (w3) · gap: manual bridge repair/ownership policy; wall-line UX edge cases
- [ ] **#20 World environments, biomes & atmosphere** — score **99** (w2) · gap: fog keeps ocean/pond water visible + minimap ocean layer + hero-cam depth fog; weather/event gameplay+VFX wiring, prop density polish, mounted mesh swap
- [ ] **#37 Runtime, network & map performance** — score **99** (w3) · gap: world_100v100 scenario + big world tick gains (fast 18.47/28.13 PASS; full matrix world_100v100 17.19/25.53 PASS, world_8p 11.40/12.92); X11 rendered 100v100 benchmark (`tools/bench_100v100_x11.gd`, report `docs/performance/bench_100v100_x11.md`) 258.2→180.0 ms avg frame, FPS 3.91→5.61, draws 20,690→10,637, unique meshes 20,062→1,927, final_rev81 FPS 5.623; residual llvmpipe ~105 ms render CPU, no hardware GPU claim, remaining draws need MultiMesh/vertex-color/shadow LOD/HUD batching, first AI decision/first building spawn spike ~43–61 ms, visual spawn mesh cache/pooling, route 25-sample tail noise, cold map prewarm, Web/Android profile
- [ ] **#30 VFX, animation & battlefield feedback** — score **98** (w2) · gap: mounted mesh swap/aimed ground-skill polish, hero audio
- [ ] **#32 Menus, overlays & inspect presentation** — score **98** (w2) · gap: loading screen + settings cleanup; 131 gallery fit; screen reader/virtual keyboard, manual full keyboard/gamepad overlay E2E
- [ ] **#40 Release readiness, documentation & packaging** — score **99** (w2) · gap: v1.1.0 hosted release verification, Android signing/device, Windows interactive runtime, WAN/TLS soak, human audio
- [ ] **#18 Map generation variety & determinism** — score **99** (w3) · gap: heavy preview-metadata timing, continued archetype data expansion
- [ ] **#23 Networked match state parity & shared HUD** — score **99** (w3) · gap: shared HUD/queue strip + worker-walk plant network path + behind-building markers; fish network animation, hero overlay in network match, 2-client visual E2E
- [ ] **#29 Visual art direction, models & world dressing** — score **99** (w3) · gap: 131-model gallery/fish-only/single sheep/prerendered icons/behind markers; mounted mesh swap, weather VFX, final unified capture
- [ ] **#31 HUD & in-match interface** — score **99** (w3) · gap: RTS panels in hero mode, final 1280/min-text/contrast audit, dense relic blips

## Next agent handoff

- [ ] **Read `docs/HANDOFF.md` first** — full prioritized handoff list, exact commands, known traps, current commit `0f2f166`.
- [ ] **P0:** Hosted `v1.1.0` release triggered by the version-bump push to `master` (fresh Linux/Windows/server/Web/Android builds published as latest release; old `v1.0.0` tag remains on `36221db`). Monitor `release.yml` via public GitHub API and record exact run/release asset results in `docs/integration/github_release_pages.md`.
- [ ] **P1:** Superseded by Rev 76 pruning — long map/integration suites deleted; run `bash tools/run_fast_checks.sh` (lean unit core + validator + hygiene) instead.
- [ ] **P2:** Work the lowest scorecard categories first (#10 stances/morale 90, #7 balance 92, #8 combat rules 92, #17 match flow 92, #38 architecture 92, #15 AI economy 93, #5 repair/queue 93, #27 security 93, #28 multiplayer E2E 93).
- [ ] **P3/P4:** Visual/UX polish (#13/#14/#6/#30/#20/#31/#1/#2/#4/#33/#36/#35/#32) and external release blockers (Android signing/device, Windows interactive, WAN/TLS soak, human audio).
- [ ] **Delivery:** Update `docs/PROJECT_SCORECARD.md` (new revision + full table), `docs/NEXT_TODO.md`, `docs/integration/LEAD_CHECKLIST.md`; validator + hygiene last; stage explicit paths only; commit + push `origin master`; report FULL 40-row scorecard table.
