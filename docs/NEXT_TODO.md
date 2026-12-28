# Wars of Zurna — Next To-Do List (40-category rubric, Rev 70)

> Standing user rules: "Her iş bitimi oyunu derecelendirip yeni yapılması gerekenler listesi çıkart." ·
> "Skorların hepsini 100 yapmaya çalış. en zayıf olandan başla. kategori sayısını arttır ve daha detaylı analiz et." ·
> Always report the FULL 40-row scorecard table; rerun only the failing test/method, never whole passing batches.
> Rev 70 — 40-category rubric, snapshot **95.0 / 100** (weighted 95.03); full table + evidence in `docs/PROJECT_SCORECARD.md`.

## Priority queue (lowest score first)

- [ ] **#38 Architecture, modularity & code quality** — score **86** (w2) · gap: extracted batching/fish/marker/minimap/queue/section/loading helpers; split skirmish_world/skirmish_hud/skirmish_match facades, CODEBASE_MAP
- [ ] **#10 Stances, morale & auto-combat behavior** — score **89** (w2) · gap: deeper defend/retreat/hold behavior, formation/tactics modifiers, stance readability audit
- [ ] **#13 Siege, fortifications & wall combat** — score **90** (w2) · gap: manual gate control, deeper wall/gate/garrison UX, AI wall-handling evidence
- [ ] **#7 Unit roster & counter balance** — score **92** (w3) · gap: balance freshness gate, per-archetype roster proof, pure-elimination policy decision
- [ ] **#8 Damage, armor, abilities & combat rules** — score **92** (w3) · gap: mounted hero +25% vulnerability, ranged hero +30%; morale AI awareness, weather/event modifiers, standalone ability/status audit
- [ ] **#17 Objectives, match flow, victory, results & rematch** — score **92** (w3) · gap: combat-only victory + capacity/2 sites landed; start countdown, live lobby rematch return, full network result parity
- [ ] **#5 Repair, cancellation, refunds & queue lifecycle** — score **93** (w2) · gap: queue strip cancel/clear parity, prerequisite refresh fix; manual gate control, unit repair, placement-cost cancel preview parity
- [ ] **#15 AI economy & age progression** — score **93** (w3) · gap: AI placed bases spaced 2.2m; balance freshness gate, all-archetype/tech/AI economy verification, pure-elimination finish
- [ ] **#27 Security hardening, privacy & anti-abuse** — score **93** (w2) · gap: auth/TLS/IP limits (post-1.0 LAN model), moderation/audit persistence, long security soak
- [ ] **#28 Multiplayer E2E, soak & compatibility testing** — score **93** (w1) · gap: browser room-join E2E, 3-surface live match, physical ARM64 device test, hosted CI network run
- [ ] **#1 Core resource gathering & worker economy** — score **94** (w3) · gap: worker-walk neutral planting + fish-only model; full task-cancel/builder UX, farm auto-reseed, fish/trade/livestock QoL
- [ ] **#6 Transport & amphibious logistics** — score **94** (w2) · gap: boarding UX polish, AI sea play beyond focused crossing tests, naval balance loop coverage
- [ ] **#9 Army command depth: attack-move, patrol, queue & formations** — score **94** (w3) · gap: server formation-preference replication, worker queued-order handling, formation combat modifiers
- [ ] **#14 Naval combat, transport & water playability** — score **94** (w2) · gap: fish-only animated shoal; naval balance loop coverage, boarding UX polish, full sea/island AI playability
- [ ] **#16 AI tactics, defense & difficulty UX** — score **94** (w3) · gap: AI building spacing gap; command-layer/garrison AI use, all-archetype tactics proof, manual profile playtest
- [ ] **#19 Map navigation, reachability & playability** — score **94** (w2) · gap: fog/minimap ocean fix; map openness/fish-spacing wave pending verification
- [ ] **#25 Lobby, room browser & Quick Match UX** — score **94** (w3) · gap: click-count/reduced-motion audit, screen-reader E2E, live match-to-lobby handoff
- [ ] **#35 Audio, music & cue design** — score **94** (w2) · gap: CC0 sampled audio + crossfade/loop flags/fallback synth 44 tests; human listening pass, network completion audio parity, ambience variety
- [ ] **#36 Accessibility & settings** — score **94** (w3) · gap: screen reader, physical mobile text entry verification, 1280 min-text/contrast audit
- [ ] **#11 Hero action, skills & hero combat feel** — score **95** (w3) · gap: mounted vulnerability, ranged buff, bounded hero cam 58m/fog; mounted mesh swap, aimed ground-skill polish, hero audio cues, hero HUD in network match
- [ ] **#24 Reconnect, AI takeover & session lifecycle** — score **95** (w2) · gap: live lobby rematch return, ENet real-scene handoff baseline bug, WAN/long soak, token transport security
- [ ] **#26 Dedicated server runtime, scalability & hosting ops** — score **95** (w2) · gap: WebSocket wss reverse-proxy guide, server load/8-seat WS soak, remote ops/metrics exporter
- [ ] **#39 Testing, CI & verification discipline** — score **95** (w2) · gap: new suites + stale fixture fixes; full-suite green run, hosted CI run, coverage metrics, pixel-diff/screenshot automation
- [ ] **#2 Trade, passive income & livestock conditions** — score **96** (w2) · gap: farm auto-reseed, overlapping aura style, livestock pen polish
- [ ] **#12 Hero RPG progression & relic loop** — score **96** (w3) · gap: multi-relic network ownership, AI progression policy, inspect hero density
- [ ] **#21 Server authority & command validation** — score **96** (w3) · gap: plant_sapling worker arrival/neutral validation; hosted CI/gameplay fuzz parity, authenticated ops model, bridge/server hardening proof
- [ ] **#30 VFX, animation & battlefield feedback** — score **96** (w2) · gap: fish animator/tracker + behind-building markers; weather/event VFX, mounted mesh swap, notification matrix test
- [ ] **#33 Onboarding, guided tutorial & help codex** — score **96** (w2) · gap: multiplayer onboarding/progressive tips, help copy count resync, coverage test
- [ ] **#3 Construction placement & fortification building** — score **97** (w3) · gap: AI 2.2m base spacing landed; manual gate control, builder assignment/progress UX
- [ ] **#4 Production, population & building tiers** — score **97** (w3) · gap: clickable production queue strip; tier visual distinction at RTS zoom, network preview residuals
- [ ] **#22 Network protocol, wire compactness & delta sync** — score **97** (w3) · gap: legacy snapshot diagnostic warn, adaptive interest radius, field internal state, long protocol soak
- [ ] **#34 Controls, camera & input ergonomics** — score **97** (w3) · gap: Q/E rotation removed fixed-yaw + settings/keybind cleanup; physical-device touch gestures, haptics/rebind settings, in-match gamepad commands
- [ ] **#40 Release readiness, documentation & packaging** — score **97** (w2) · gap: docs synced + release notes; tag v1.0.0 refresh/export smoke, Android release signing/AAB, Windows runtime verification, installer decision
- [ ] **#20 World environments, biomes & atmosphere** — score **98** (w2) · gap: fog keeps ocean/pond water visible + minimap ocean layer + hero-cam depth fog; weather/event gameplay+VFX wiring, prop density polish, mounted mesh swap
- [ ] **#32 Menus, overlays & inspect presentation** — score **98** (w2) · gap: loading screen + settings cleanup; 131 gallery fit; screen reader/virtual keyboard, manual full keyboard/gamepad overlay E2E
- [ ] **#37 Runtime, network & map performance** — score **98** (w3) · gap: static model batching 92-building 12,695→3,833 meshes / 7.73ms + icon cache; 8p max tick, cold map prewarm, lazy-grid first query, Web/Android profile
- [ ] **#18 Map generation variety & determinism** — score **99** (w3) · gap: heavy preview-metadata timing, continued archetype data expansion
- [ ] **#23 Networked match state parity & shared HUD** — score **99** (w3) · gap: shared HUD/queue strip + worker-walk plant network path + behind-building markers; fish network animation, hero overlay in network match, 2-client visual E2E
- [ ] **#29 Visual art direction, models & world dressing** — score **99** (w3) · gap: 131-model gallery/fish-only/single sheep/prerendered icons/behind markers; mounted mesh swap, weather VFX, final unified capture
- [ ] **#31 HUD & in-match interface** — score **99** (w3) · gap: RTS panels in hero mode, final 1280/min-text/contrast audit, dense relic blips

## Active work
- Map resource-density/openness/fish-spacing wave pending owner verification; external release/signing/hosted tag refresh blockers unchanged. Last verified waves: combat-only victory/site scaling, hero balance/cam, worker-walk neutral planting, Q/E rotation removal, behind-building markers, AI building spacing, fish-only animation, single sheep, HUD/loading/audio/batching/fog-minimap fixes (Rev 70).

## Verification commands (AGENTS §0.2 / §15.3)
- Import: `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import`
- Targeted runner: `SUITES="res://tests/..." [TEST_FILTER="method"] timeout 280 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd`
- Validator: `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd`
- Hygiene last: `SUITES="res://tests/unit/test_code_hygiene.gd" timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd`
- Rerun only the failing test/method; never whole passing batches.

## Standing delivery rule
After every verified item: update `docs/PROJECT_SCORECARD.md`, regenerate this file, update `docs/integration/LEAD_CHECKLIST.md`, commit explicit paths only, push `origin master`.
