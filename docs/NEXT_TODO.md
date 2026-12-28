# Wars of Zurna — Next To-Do List (40-category rubric, Rev 69)

> Standing user rules: "Her iş bitimi oyunu derecelendirip yeni yapılması gerekenler listesi çıkart." ·
> "Skorların hepsini 100 yapmaya çalış. en zayıf olandan başla. kategori sayısını arttır ve daha detaylı analiz et." ·
> Always report the FULL 40-row scorecard table; rerun only the failing test/method, never whole passing batches.
> Rev 69 — 40-category rubric, snapshot **94.3 / 100** (weighted 94.32); full table + evidence in `docs/PROJECT_SCORECARD.md`.

## Priority queue (lowest score first)

- [ ] **#38 Architecture, modularity & code quality** — score **84** (w2) · gap: split skirmish_world/skirmish_hud/skirmish_match facades, regenerate CODEBASE_MAP
- [ ] **#10 Stances, morale & auto-combat behavior** — score **89** (w2) · gap: deeper defend/retreat/hold behavior, formation/tactics modifiers, stance readability audit
- [ ] **#13 Siege, fortifications & wall combat** — score **90** (w2) · gap: manual gate control, deeper wall/gate/garrison UX, AI wall-handling evidence
- [ ] **#17 Objectives, match flow, victory, results & rematch** — score **90** (w3) · gap: start countdown, score timeline/graph, live lobby rematch return, full network result parity
- [ ] **#8 Damage, armor, abilities & combat rules** — score **91** (w3) · gap: morale AI awareness, weather/event modifiers, standalone ability/status audit
- [ ] **#5 Repair, cancellation, refunds & queue lifecycle** — score **92** (w2) · gap: manual gate control, unit repair, placement-cost cancel preview parity
- [ ] **#7 Unit roster & counter balance** — score **92** (w3) · gap: balance freshness gate, per-archetype roster proof, pure-elimination policy decision
- [ ] **#15 AI economy & age progression** — score **92** (w3) · gap: balance freshness gate, all-archetype/tech/AI economy verification, pure-elimination finish
- [ ] **#35 Audio, music & cue design** — score **92** (w2) · gap: network completion audio parity, alert dedupe tests, ambience variety/listening pass
- [ ] **#1 Core resource gathering & worker economy** — score **93** (w3) · gap: full worker task-cancel/builder assignment UX, farm auto-reseed, fish/trade/livestock QoL
- [ ] **#14 Naval combat, transport & water playability** — score **93** (w2) · gap: naval balance loop coverage, boarding UX polish, full sea/island AI playability
- [ ] **#16 AI tactics, defense & difficulty UX** — score **93** (w3) · gap: command-layer/garrison AI use, all-archetype tactics proof, manual profile playtest
- [ ] **#19 Map navigation, reachability & playability** — score **93** (w2) · gap: heavy preview/nav suite timing, expansion-cap policy, mask prewarm setup cost
- [ ] **#27 Security hardening, privacy & anti-abuse** — score **93** (w2) · gap: auth/TLS/IP limits (post-1.0 LAN model), moderation/audit persistence, long security soak
- [ ] **#28 Multiplayer E2E, soak & compatibility testing** — score **93** (w1) · gap: browser room-join E2E, 3-surface live match, physical ARM64 device test, hosted CI network run
- [ ] **#6 Transport & amphibious logistics** — score **94** (w2) · gap: boarding UX polish, AI sea play beyond focused crossing tests, naval balance loop coverage
- [ ] **#9 Army command depth: attack-move, patrol, queue & formations** — score **94** (w3) · gap: server formation-preference replication, worker queued-order handling, formation combat modifiers
- [ ] **#11 Hero action, skills & hero combat feel** — score **94** (w3) · gap: mounted mesh swap, aimed ground-skill polish, hero audio cues, hero HUD in network match
- [ ] **#25 Lobby, room browser & Quick Match UX** — score **94** (w3) · gap: click-count/reduced-motion audit, screen-reader E2E, live match-to-lobby handoff
- [ ] **#30 VFX, animation & battlefield feedback** — score **94** (w2) · gap: weather/event VFX, mounted mesh swap, notification matrix test, aura/blip polish
- [ ] **#36 Accessibility & settings** — score **94** (w3) · gap: screen reader, physical mobile text entry verification, 1280 min-text/contrast audit
- [ ] **#39 Testing, CI & verification discipline** — score **94** (w2) · gap: single full-suite green run, hosted CI run, coverage metrics, pixel-diff/screenshot automation
- [ ] **#21 Server authority & command validation** — score **95** (w3) · gap: hosted CI/gameplay fuzz parity, authenticated ops model, bridge/server hardening proof
- [ ] **#24 Reconnect, AI takeover & session lifecycle** — score **95** (w2) · gap: live lobby rematch return, ENet real-scene handoff baseline bug, WAN/long soak, token transport security
- [ ] **#26 Dedicated server runtime, scalability & hosting ops** — score **95** (w2) · gap: WebSocket wss reverse-proxy guide, server load/8-seat WS soak, remote ops/metrics exporter
- [ ] **#2 Trade, passive income & livestock conditions** — score **96** (w2) · gap: farm auto-reseed, overlapping aura style, livestock pen polish
- [ ] **#3 Construction placement & fortification building** — score **96** (w3) · gap: manual gate control, builder assignment/progress UX, cancel/refund polish
- [ ] **#4 Production, population & building tiers** — score **96** (w3) · gap: tier visual distinction at RTS zoom, production UX polish, network preview residuals
- [ ] **#12 Hero RPG progression & relic loop** — score **96** (w3) · gap: multi-relic network ownership, AI progression policy, inspect hero density
- [ ] **#33 Onboarding, guided tutorial & help codex** — score **96** (w2) · gap: multiplayer onboarding/progressive tips, help copy count resync, coverage test
- [ ] **#34 Controls, camera & input ergonomics** — score **96** (w3) · gap: physical-device touch gestures, touch zoom/haptics/rebind settings, in-match gamepad commands
- [ ] **#37 Runtime, network & map performance** — score **96** (w3) · gap: 8p max tick 34.49ms overrun, cold map prewarm 3.3s, lazy-grid first-query sweep, Web/Android perf profile
- [ ] **#40 Release readiness, documentation & packaging** — score **96** (w2) · gap: tagged release export smoke, Android release signing/AAB, Windows runtime verification, installer decision
- [ ] **#20 World environments, biomes & atmosphere** — score **97** (w2) · gap: weather/event gameplay+VFX wiring, prop density polish, mounted mesh swap
- [ ] **#22 Network protocol, wire compactness & delta sync** — score **97** (w3) · gap: legacy snapshot diagnostic warn, adaptive interest radius, field internal state, long protocol soak
- [ ] **#32 Menus, overlays & inspect presentation** — score **97** (w2) · gap: screen reader/virtual keyboard, manual full keyboard/gamepad overlay E2E
- [ ] **#23 Networked match state parity & shared HUD** — score **98** (w3) · gap: hero overlay in network match, placement-cost cancel preview, field internal state, 2-client visual E2E
- [ ] **#29 Visual art direction, models & world dressing** — score **98** (w3) · gap: mounted mesh swap, weather/event VFX, prop density polish, final unified capture
- [ ] **#18 Map generation variety & determinism** — score **99** (w3) · gap: heavy preview-metadata timing, continued archetype data expansion
- [ ] **#31 HUD & in-match interface** — score **99** (w3) · gap: RTS panels in hero mode, final 1280/min-text/contrast audit, dense relic blips

## Active work
- None. Last verified waves: SECURITY-27, NAVAL-14, tree planting, hosted GitHub Release/Pages CI/CD, hero HUD + README (Rev 69).

## Verification commands (AGENTS §0.2 / §15.3)
- Import: `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import`
- Targeted runner: `SUITES="res://tests/..." [TEST_FILTER="method"] timeout 280 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd`
- Validator: `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd`
- Hygiene last: `SUITES="res://tests/unit/test_code_hygiene.gd" timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd`
- Rerun only the failing test/method; never whole passing batches.

## Standing delivery rule
After every verified item: update `docs/PROJECT_SCORECARD.md`, regenerate this file, update `docs/integration/LEAD_CHECKLIST.md`, commit explicit paths only, push `origin master`.
