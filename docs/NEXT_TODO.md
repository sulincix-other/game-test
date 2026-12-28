# Bannerfall — Next To-Do List (regenerated after every verified work item)

> Standing user rules: "Her iş bitimi oyunu derecelendirip yeni yapılması gerekenler listesi çıkart." ·
> "Skorların hepsini 100 yapmaya çalış. en zayıf olandan başla. kategori sayısını arttır ve daha detaylı
> analiz et." · test rule: run only targeted tests; when one fails, rerun **only the failing test**.
> Rev 28 — expanded **28-category** rubric, snapshot **79.6 / 100** (see `docs/PROJECT_SCORECARD.md`).

## 0a. Lowest-score-first priority queue (Rev 28)

Scores: **#7 Hero RPG 55** · **#25 Performance 62** · **#28 Release/docs 64** · **#27 Testing/CI 66** ·
**#23 Accessibility 68** · #8 AI 70 · #21 Audio 70 · #24 Controls 72 · #20 Onboarding 74 ·
#22 Feedback 76 · #4 Balance 78 · #12 Lobby 78 · #14 Security 78 · #11 Network match 80 ·
#26 Architecture 82 · #1/#5/#9/#19 84 · #2/#3/#6/#10/#16 86 · #13 88 · #18 90 · #15/#17 94.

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
- [ ] **#25 PERFORMANCE (62, w4) — PERF-BASELINE**
  - Re-run existing performance benchmark after COMBAT/AI/mountains/net waves; publish new baseline.
  - Fix measured 4p/8p tick + snapshot budget failures; reduce map generation/lobby prewarm hitch (~3s);
    profile A* pathfinding at 100–200 units; add CI-friendly perf regression check/report.
  - No unverified claims; numbers + logs committed to docs.
- [ ] **#28 RELEASE/DOCS (64, w3) — DOCS-TRUTH**
  - Truth-reset README, docs/GAME_DESIGN.md, TECHNICAL_DESIGN.md, NETWORKING.md, TESTING.md; counts/systems
    match repo (68 units, 40 buildings, 4 ages, 20 techs, 7 heroes, 16 abilities, 8 relics, unlimited matches,
    28-cat rubric, unified HUD, Multiplayer button).
  - Clean-checkout/quick-start verification (fresh worktree import + boot smoke), Windows runtime smoke
    policy/CI path, release checklist/known limitations/changelog/versioning/signing decision.
- [ ] **#27 TESTING/CI (66, w3) — TEST-CI**
  - Fix known stale/failing fixtures (`test_auto_attack_world`, `test_skirmish_world`,
    `test_fog_exploration_world`, `test_skirmish_hud_resource_panel`, `test_skirmish_match`); rerun only failing
    tests per AGENTS rule. Add single-test method filter to runner.
  - Add automated CI workflow (import, validator, hygiene, fast unit/integration sets, release smoke path).
  - Re-run balance loop once and refresh `docs/BALANCE_REPORT.md` (coordinate with active world edits; after
    HERO-RPG lands) or document exact deferral.

### Wave B — next after/parallel where non-overlapping

- [ ] **#23 ACCESSIBILITY (68, w3):** apply colorblind palette/team shapes to world entities, selection rings,
  validity overlays; text-size coverage audit for major panels/overlays; controller/gamepad focus navigation;
  contrast + 1280×720 audit screenshots; accessible tooltip timing proof.
- [ ] **#8 AI (70, w5):** difficulty/profile selection persisted in setup, counter-composition production,
  defense/retreat/repair/cancel, field/farm use, capture-site contest, sea-map crossing policy; targeted AI
  scenario tests.
- [ ] **#21 AUDIO (70, w2):** waveform/loop-seam/clipping verification script, positional audio for combat and
  buildings, full event→cue matrix test incl network match, pause/result duck audit.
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
