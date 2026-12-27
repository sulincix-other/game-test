# Bannerfall — Next To-Do List (regenerated after every verified work item)

> Standing user rule: "Her iş bitimi oyunu derecelendirip yeni yapılması gerekenler listesi çıkart."
> After each verified landing the lead updates `docs/PROJECT_SCORECARD.md` (score /100) and
> regenerates this file. Rev 3 — snapshot **62.5 / 100** (projected ~72–74 after the in-flight
> wave lands).

## 0. Verify & close what is in flight (P0 — blocking next wave)

- [ ] **UI-POLISH** — verify & commit: theme/font/colour hierarchy, English-only copy, no `...`
      truncation, vertical resource column above minimap + hover tooltips (rolling rate + worker
      counts), idle-worker button, house 2D glyph, menu music hookup, TC-stale HUD fixtures;
      newest layout request: **remove duplicated top ResourceBar**, **remove top-left game-name
      card + map subtitle box**, **add top-right Menu button + chat input**, AoE2 expected-zone
      HUD preserving fantasy theme. Then migrate `tests/integration/test_skirmish_match.gd`
      (stale costs/tiles/pop/TC/fog fixtures) and get all HUD suites green.
- [ ] **HERO-CAM** — verify & commit: GTA-style elevated hero camera, ranged attack/aim/reticle/
      projectile FX; fix `test_hero_camera::test_foliage_behind_hero_is_cut_out_not_jammed_and_restored`.
- [ ] **SKIRMISH-NET** — verify & commit: `SkirmishRoomSimulation`, snapshot/command protocol
      (request-id dedupe, rate limits), room registry up to 8 players; keep duel reconnect flow,
      old ENet scripts green; trim `dedicated_server_bridge.gd` / `room_registry.gd` under the
      hygiene line budget.
- [ ] **AOE2-VISUAL + ENV-AOE2** — verify & commit: AoE2-proportioned trees (3.2–4.2× soldier
      height, overlapping dense woodlines), AoE2-Arabia-style base/resource/edge-forest layout,
      ground/environment AoE2 reference preserving Bannerfall's low-poly golden-hour style
      (layered ground, clustered dressing, shore bands, resource rock clusters, edge forest wall);
      re-run balance loop + map/world/env tests + rendered shots.
- [ ] **COMBAT-TACTICS (P1-01)** — verify & commit: DamageMatrix/CounterRules/MoraleRules/
      SiegeRules/AmphibiousRules wired into world damage pipeline with data-driven types/tags,
      wall breach state, ford landings, counter-hint getter, `test_skirmish_combat_tactics.gd`;
      re-run balance loop after landing.

## 1. Wave 3 remainder (gameplay depth — one writer per hot file)

- [ ] **AI-DIFFICULTY (P1-05)** — difficulty/profile selection persisted to `MatchSetupState`
      with labelled parameters (no hidden cheats), wire `strategic_planner` / `threat_assessor` /
      `counter_production`, AI builds/tends Fields & Farms, counter-composition training, defence/
      retreat reactions, territory site contest, repair/cancel use; difficulty matrix + long-run
      determinism tests.
- [ ] **COMMAND-LAYER (P0-03 / P1-02 / P1-07 remainder)** — attack-move (`R`) with acquire/leash/
      resume/arrive, Shift-queued orders + visible cancellable queue strip, patrol command,
      formations (line/column/wedge/loose) on group moves, verified stance contract, under-attack
      minimap ping + rate-limited cue, selection/idle pruning.
- [ ] **WORKER-TASKS (P1-06)** — `request_repair`, `request_cancel_construction`,
      `request_cancel_train` with refund-once atomic policies, worker repair task, automatic
      retarget/idle feedback on node depletion; HUD/input hooks; AI use; rejection-matrix tests.
- [ ] **HERO-ABILITIES (P1-03/P1-04)** — wire `HeroRpgService` (XP/levels), `AbilityService`
      casting with range/cooldown validation, relic effects live in skirmish, hero level/stats +
      ability slots in HUD, ability VFX/feedback events.

## 2. Wave 4 — UI/UX, match flow, multiplayer client

- [ ] **HUD wiring wave** — territory site/timer/score panel + site markers/minimap, result
      overlay showing reason + stats (duration, gathered, trained, lost, sites), countdown phase
      blocking commands, resign/surrender, clean rematch reset, difficulty selector UI, hero
      ability panel, order queue strip.
- [ ] **SKIRMISH-NET client + lobby UI (contract §6)** — lobby with up to 8 slots, host controls
      (size/seed/players/teams/AI/nations), network client scene (join/resume, interpolation,
      local HUD, fog-respecting snapshots), 2–4 player E2E ENet test, forged/duplicate command
      rejection matrix, reconnect + chat E2E for RTS rooms, interest management.
- [ ] **Offline roster setup UI (contract §5)** — 2–8 slots, teams, AI slots, nation picks.
- [ ] **AoE2-referenced UI/UX polish** — menu UX audit (≤2 clicks to core action, consistent
      Esc/Back, visible default focus, keyboard-only navigation), hotkey labels on buttons/
      tooltips, one-click rematch, no dead-end screens.
- [ ] **Onboarding & help** — help/codex overlay (controls, economy, ages, counters, objective)
      from main menu, pause and first match; first-match hint cards; data-driven "what and why"
      tooltips for units/buildings/techs/abilities.

## 3. Accessibility, audio, performance, release

- [ ] **Accessibility & settings** — key rebinding capture with conflict detection + reset
      defaults (persisted), UI scale / text size option with layout tests, colorblind-safe shapes/
      patterns beyond colour, reduced camera shake / toast duration, accessible tooltip timing.
- [ ] **Audio follow-ups** — verify menu music hookup in all menus, human listening pass, optional
      positional ambience; confirm pause/result ducking and live settings.
- [ ] **Performance fixes** — 4p/8p tick budget (fog-of-war visibility dominates: ~155 ms 8p full
      → ~75 ms fog off → ~5.8 ms all off), snapshot wire size/interest management/delta
      (49 KB vs 16 KB budget), memory after 8p (~358 MB, 36.8k nodes), GPU frame timing; publish
      an updated `docs/PERFORMANCE_BASELINE.md`.
- [ ] **Release readiness** — export presets for Linux + Windows client and headless dedicated
      server (installed templates are 4.1.3 vs Godot 4.8 binary — install/pin 4.8 templates or
      document), `tools/export_*.sh`, packaged build smoke (menu boot, skirmish boot, dedicated
      room), version/build stamp, final README quick-start from clean checkout, cross-platform
      notes, known limitations.

## 4. Final QA & truth reset

- [ ] Full `tests/run_tests.gd` 100% green (0 FAIL, 0 SCRIPT ERROR, no leak warnings), including
      re-baselined `test_skirmish_match.gd`; `tests/unit/test_code_hygiene.gd` LAST.
- [ ] Content validator 0 errors / 0 warnings; determinism + 2-client / dedicated-server checks.
- [ ] Docs truth reset: README, `GAME_DESIGN.md`, `TECHNICAL_DESIGN.md`, `NETWORKING.md`,
      `TESTING.md`, `HUD.md`, `CODEBASE_MAP.md`, building-role docs, balance reports, ADRs
      (incl. 0006 accepted), `ASSET_CREDITS.md` (font/license records).
- [ ] Final combined visual re-shoot ≥ 9/10 every category (fog + building anims + AoE2 layout +
      new HUD theme) and final Turkish report per AGENTS §20.

## Scoring delta log

| Rev | Snapshot | Score | Key verified landings |
|---|---|---|---|
| 1 | 22:30 | 57.0 | initial 10-category rubric |
| 2 | 23:00 | 58.4 (was 57) | 18-category rubric, BALANCE costs/AI/report |
| 3 | 23:40 | 62.5 | CURSOR, POPULATION, VALIDATOR-PERF, IDLE-SELECT, BUILDING-ANIM, AUDIO-MUSIC, TERRITORY, FOW-VISION, GRASS-REMOVE |
