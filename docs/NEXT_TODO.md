# Bannerfall — Next To-Do List (regenerated after every verified work item)

> Standing user rules: "Her iş bitimi oyunu derecelendirip yeni yapılması gerekenler listesi çıkart." ·
> "Skorların hepsini 100 yapmaya çalış. en zayıf olandan başla. kategori sayısını arttır ve daha detaylı
> analiz et." · test rule: run only targeted tests; when one fails, rerun **only the failing test**.
> Rev 32 — expanded **28-category** rubric, snapshot **81.5 / 100** (see `docs/PROJECT_SCORECARD.md`).

## 0a. Lowest-score-first priority queue (Rev 28)

Scores: **#7 Hero RPG 55** · **#25 Performance 62** · **#27 Testing/CI 66** · **#23 Accessibility 68** ·
#8 AI 70 · #21 Audio 70 · #24 Controls 72 · #20 Onboarding 74 · #22 Feedback 76 · #4 Balance 78 ·
#12 Lobby 78 · #14 Security 78 · #11 Network match 80 · #26 Architecture 80 · #28 Release/docs 80 ·
#1/#5/#9/#19 84 · #2/#3/#6/#10/#16 86 · #13 88 · #18 90 · #15/#17 94.

### Wave A — active (weakest first)

- [ ] **#7 HERO-RPG (55, w3, LOWEST) — HERO-RPG-PROGRESSION**
  - Server-authoritative hero XP/level curve: XP from kills/objectives, level thresholds, per-level stat or
    ability unlocks, signals, `HeroRpgService`/rules, wired in `SkirmishWorld`.
  - 8 relic definitions live in skirmish: pickup/acquisition source, carry/equip rule, effect hook, drop on
    hero death, HUD/selection display, inspect explanation.
  - Shared HUD selection/hero card + inspect show level, XP bar/progress, next unlock, relic effect; network
    snapshot/events replicate hero level/XP/relic and network HUD shows them.
  - AI hero progression policy (gets XP/levels normally, prefers nearby relic when safe).
  - Tests: pure rules + live world + network snapshot round-trip + HUD; doc `hero_rpg.md`; targeted only.
- [x] **#25 PERFORMANCE (62→74, w4) — PERF-BASELINE COMPLETE `bbfae8f`:** route/A* PASS, 2p tick PASS (spike 2136→78ms), compact frame 1018B PASS, map definition cache 5985→3191ms, CI perf gate+9 tests, baseline doc. Remaining to 100: world-bound 4p/8p tick (world patch snippets: visibility rebuild throttle + auto-attack prefilter/round-robin; world owned by active HERO), 8p interest build, post-MAP-ISLAND map prewarm remeasure, long-detour A* max.
- [x] **#28 RELEASE/DOCS (64→80, w3) — DOCS-TRUTH COMPLETE `e56ec20`:** truth-reset core docs + RELEASE_CHECKLIST/KNOWN_LIMITATIONS/CHANGELOG; clean-checkout import+boot PASS; `SMOKE_REBUILD=0` RELEASE SMOKE PASSED. Remaining to 100: Windows runtime smoke / CI release artifact pipeline, installer/signing docs finalized.
- [x] **#27 TESTING/CI (66→78, w3) — TEST-CI COMPLETE `cc52d38`:** single-test filter TEST_FILTER/TEST_SUITES + 3 tests; GitHub Actions CI + tools/run_fast_checks.sh fast gate (import/validator/102 unit/parity PASS, 69s); fixed auto_attack 1/1, skirmish_match 22/23, skirmish_world 17/20 initial failures; fog 4/4 + HUD resource panel 7/7 verified. Remaining: 3 stale map/AI fixtures deferred, split concurrent `skirmish_room_simulation.gd` 1014 lines (hygiene), hosted CI run/manual release-smoke, balance loop once after HERO-RPG, sync docs TESTING/RELEASE/KNOWN_LIMITATIONS CI wording.

### Wave B — next after/parallel where non-overlapping

- [ ] **#23 ACCESSIBILITY (68, w3):** apply colorblind palette/team shapes to world entities, selection rings,
  validity overlays; text-size coverage audit for major panels/overlays; controller/gamepad focus navigation;
  contrast + 1280×720 audit screenshots; accessible tooltip timing proof.
- [ ] **#8 AI (70, w5):** difficulty/profile selection persisted in setup, counter-composition production,
  defense/retreat/repair/cancel, field/farm use, capture-site contest, sea-map crossing policy; targeted AI
  scenario tests.
- [x] **#21 AUDIO (70→92, w2) — AUDIO-QUALITY COMPLETE `300b86e`:** PCM integrity tool PASS (peak 0.70, 0 clipped, loop seams fixed), 43-cue catalog/matrix/rate limits, positional pool, network audio controller, 66 tests PASS. Remaining: held network hook/test with HERO slice, single-player selection/order cue snippet, main-menu UI click, human listening pass.
- [ ] **#24 CONTROLS (72, w4) — COMMAND-LAYER:** attack-move (`R`) with acquire/leash/resume/arrive, Shift order
  queue + visible cancellable queue strip, patrol, formations (line/column/wedge/loose), under-attack minimap
  ping/alert; input/server/tests/HUD; network intents if supported.
- [ ] **#20 ONBOARDING (74, w2):** guided first-match objective/tutorial flow, progressive tips, multiplayer
  onboarding, help-section coverage test.
- [ ] **#22 FEEDBACK (76, w2):** under-attack alerts + rate-limited minimap ping, event notification matrix,
  network completion audio/feedback parity.

### Wave C — polish & depth

- [ ] **#4 BALANCE (78, w3):** fresh balance loop after HERO-RPG, fix 4/5 issues (Castle timing, match end),
  unit niche/upgrade parity audit, AI/network unique-unit use.
- [ ] **#12 LOBBY UX (78, w3):** quick-match/filter, host transfer/kick, map_type discoverability, empty/error
  state polish, 1280×720 audit.
- [ ] **#14 SECURITY (78, w3):** negative wire/snapshot/settings/chat fuzz corpus, rate-limit category matrix,
  expanded command allowlist, threat-model doc.
- [ ] **#11 NETWORK MATCH (80, w5):** snapshot hero cooldown/mana, mid-join research, full queue/rally/field
  state, local prediction/fog shader, prewarm hitch removal, mounted mesh swap, 3+ human/8-seat soak.
- [ ] **#26 ARCHITECTURE (82, w3):** incremental split of `skirmish_world.gd` (~8.5k) and `skirmish_hud.gd`
  (~5.1k), refresh Technical Design/Codebase Map, remove legacy dead paths.

### Wave D — remaining high scores to 100

- [ ] **#1/#5/#9/#19 (84):** worker repair/cancel/refund-once + depleted-node auto-retarget; formations/tactics
  service/ship boarding UI/morale AI; full live result stats + start countdown + score timeline; hotkey labels
  on buttons/tooltips + Esc/Back audit + live-peer lobby rematch.
- [ ] **#2/#3/#6/#10/#16 (86):** trade/farm/fish/livestock feedback; cancel/refund/repair + builder UI + gate
  manual control; mounted mesh swap + aimed skills + network hero resources; command coverage + full snapshot
  fields + adaptive interest + fuzz/soak; sea/island AI crossing + extra archetypes + heavy-suite speed.
- [ ] **#13 (88):** admin/metrics/drain/log privacy/hosting docs. **#18 (90):** live result values + contrast
  audit + state consistency. **#15/#17 (94):** live relics, extra archetypes, weather/event VFX, unified re-shoot.

## 0b. Standing rules & commands

- Rerun only the failing test/test method (AGENTS §0.2/§15.3); never whole passing batches.
- After every verified item: update `docs/PROJECT_SCORECARD.md`, regenerate this file, update
  `docs/integration/LEAD_CHECKLIST.md`, commit explicit paths only, push origin master.
- Lead verifies critical new behavior once (targeted); commit agent slices explicitly; no `git add -A`.
- Quick commands: import `timeout 100 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import`;
  targeted runner `SUITES="res://tests/...," timeout 280 ... --script /tmp/opencode/run_suite.gd`;
  validator `... --script res://tools/run_content_validation.gd`; shots `DISPLAY=:2 ... --script /tmp/opencode/<script>.gd`.
