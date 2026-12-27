# Bannerfall — Next To-Do List (regenerated after every verified work item)

> Standing user rule: "Her iş bitimi oyunu derecelendirip yeni yapılması gerekenler listesi çıkart."
> After each verified landing the lead updates `docs/PROJECT_SCORECARD.md` (score /100) and
> regenerates this file. Rev 4 — snapshot **63.7 / 100** (projected ~77–80 after the in-flight
> wave lands).

## 0. Verify & close what is in flight (P0 — blocking next wave)

- [ ] **MAP-RECOVERY** (`ses_d46df984fffeZkpLPFmv1dsw8o`) — previous map agent errored with broken
      tree; recovery agent must finish & prove: AoE2 tree proportions (3.1–4.1× soldier height),
      generous buildable open space per base (+metric + placement smoke), biome tree density
      (desert ≪ meadow < forest ≤ swamp), scarce finite resources (home gold depletes mid-game,
      contested neutral gold only ≤ ceil(p/2)+1, stone < gold, 2–3 sheep, 1 berry patch), preview
      metadata keys (`biome`, colors, `features`, `recommended_players`), tests
      (`test_resource_scarcity.gd` etc.), balance loop temp, shots `/tmp/opencode/aoe2_maps/`,
      docs `docs/AOE2_VISUAL_REFERENCE.md` + `docs/integration/aoe2_visual_layout.md`.
- [ ] **COMBAT-TACTICS** (`ses_d46f253eeffez68eNk0MCsx0wK`) — verify & commit in order:
      1. P1-01 combat wiring (DamageMatrix/CounterRules/MoraleRules/SiegeRules/AmphibiousRules,
         data types/tags, counter getter, `test_skirmish_combat_tactics.gd`).
      2. AoE2-inspired balance preserving concept: age costs/times (food/gold heavy scaled to
         Bannerfall income), 68 unit stats as AoE2 relative proportions, 20 tech costs/effects,
         36 building costs/HP/build times; gold scarcity respected; `docs/AOE2_BALANCE_REFERENCE.md`,
         `test_aoe2_balance_reference.gd`, balance loop 5/5, cost-dependent fixtures updated.
      3. Seamless rotated walls: wall yaw, projected-extent spacing across angles (45° diagonal
         zero-gap/zero-overlap), rotated validation/blocking/visuals/snapshots; stone walls
         (`stone_wall`/`reinforced_wall`/`great_wall`) `siege_only_attack` enforced everywhere
         (`needs_siege` feedback; wooden wall open), AI helper snippet.
      4. Wall gate: gate defs per wall tier via `upgrades_to`/options, conversion only for built own
         walls via upgrade flow; timed state machine Closed→Opening→Open→Closing→Closed
         (data-driven seconds, progress/signal); passable by ALL units **including enemies** only
         while Open; friendly approach triggers opening; closing delayed while unit in threshold;
         siege-only stone gates; breach/destroy opens; wall chain joint; model + animated doors.
      5. Multi-option upgrades: stone walls → gate **and** defensive tower, wooden wall → gate only
         (NO tower); `get_upgrade_options(entity_id, player_id)`, `can_upgrade_building_to`,
         `request_upgrade_building(player_id, entity_id, target_id)`; converted tower works as
         defensive tower (auto-attack, blocking); legacy single upgrades intact.
      Verify suites, balance loop 5/5, validator, hygiene, shots `/tmp/opencode/walls/`,
      `docs/integration/walls.md`.
- [ ] **UI-POLISH** (`ses_d471bcca3ffe7N5dt3NVgDyPT2`) — verify & commit: theme/copy/English-only,
      vertical resource column above minimap + tooltips, idle button, house glyph, menu music
      hookup, stale HUD fixtures; HUD layout (remove duplicated top ResourceBar, remove top-left
      title/map box, add top-right Menu button + chat input, AoE2 expected zones); map-select
      visuals beautified (layered procedural previews, hero detail panel, premium cards, 5→12+
      scrolling, hover/selected/focus states, 1600×900 + 1280×720 shots); multi-option upgrade
      tiles in HUD (Gate + Tower for stone wall, Gate only for wooden wall, disabled reasons,
      `target_id` payload, fallback to legacy getter). Report HUD node/API deltas for
      `test_skirmish_match.gd` migration.
- [ ] **HERO-CAM** — verify & commit: GTA-style elevated hero camera, ranged attack/aim/reticle/
      projectile FX; fix `test_hero_camera::test_foliage_behind_hero_is_cut_out_not_jammed_and_restored`.
- [ ] **ENV-AOE2** (`ses_d46fbff1bffekmkIyDjgC2pkLq`) — verify & commit: AoE2-referenced ground
      layering/dirt patches/camp clearings, clustered dressing, shoreline/foam/reeds bands, edge
      forest wall, resource rock-pile clusters preserving Bannerfall's low-poly golden-hour style;
      `visibility_culling_controller.gd` under 1000-line hygiene budget; shots
      `/tmp/opencode/aoe2_environment/`; `docs/integration/aoe2_environment.md`.

## 1. Wave 3 remainder (gameplay depth — one writer per hot file)

- [ ] **New map archetypes follow-up** (after MAP-RECOVERY verifies; owner of `scripts/domain/maps/**`
      + `map_type_catalog.gd`): add ~6 distinct playable archetypes → ~11 total (`arabia`,
      `black_forest`/woodland, `marsh`, `highlands`/ridge, `river_crossing`, `archipelago`/ringland),
      each with preview metadata (biome, colors, features, recommended players), buildable-space
      and resource-scarcity invariants, 2–8p fairness, AI/balance loop, tests, shots, docs update.
- [ ] **AI-DIFFICULTY (P1-05)** — difficulty/profile selection persisted to `MatchSetupState`
      with labelled parameters (no hidden cheats), wire `strategic_planner` / `threat_assessor` /
      `counter_production`, AI builds/tends Fields & Farms, counter composition, defence/retreat,
      territory site contest, repair/cancel use, never sends non-siege at stone walls (uses
      siege/`needs_siege` helper), converts critical walls to gates/towers; difficulty matrix +
      long-run determinism tests.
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
- [ ] **SKIRMISH-NET client + lobby UI (contract §6 in `docs/integration/skirmish_rooms.md`)** —
      lobby with up to 8 slots, host controls (size/seed/players/teams/AI/nations), network match
      scene (join/resume via `DedicatedRoomClient` + `SkirmishRoomClient`, interpolation,
      local-player HUD, fog-respecting snapshots), 2–4 player E2E ENet test, forged/duplicate
      command rejection matrix, RTS reconnect + chat E2E, interest management + snapshot budget
      (dictionary snapshot ~4.3 KB exceeds ENet MTU; add delta/interest).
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
      → ~75 ms fog off → ~5.8 ms all off), snapshot wire size/interest/delta (49 KB vs 16 KB
      budget for world snapshots; new skirmish dictionary snapshot 4.3 KB > MTU), memory after 8p
      (~358 MB, 36.8k nodes), GPU frame timing; publish updated `docs/PERFORMANCE_BASELINE.md`.
- [ ] **Release readiness** — export presets for Linux + Windows client and headless dedicated
      server (installed templates 4.1.3 vs Godot 4.8 binary — install/pin 4.8 templates or
      document), `tools/export_*.sh`, packaged build smoke (menu boot, skirmish boot, dedicated
      room), version/build stamp, final README quick-start from clean checkout, cross-platform
      notes, known limitations.

## 4. Final QA & truth reset

- [ ] Full `tests/run_tests.gd` 100% green (0 FAIL, 0 SCRIPT ERROR, no leak warnings), including
      re-baselined `test_skirmish_match.gd` (stale costs/tiles/pop/TC/fog/HUD fixtures) and HUD
      suites; `tests/unit/test_code_hygiene.gd` LAST.
- [ ] Content validator 0 errors / 0 warnings; determinism + 2-client / dedicated-server checks
      (duel + skirmish rooms); balance loop 5/5 after combat + AoE2 balance + scarcity.
- [ ] Docs truth reset: README, `GAME_DESIGN.md`, `TECHNICAL_DESIGN.md`, `NETWORKING.md`,
      `TESTING.md`, `HUD.md`, `CODEBASE_MAP.md`, building-role docs (36 → 40 buildings incl. gates),
      balance reports, ADRs (incl. 0006 accepted), `ASSET_CREDITS.md` (font/license records).
- [ ] Final combined visual re-shoot ≥ 9/10 every category (fog + building anims + AoE2 layout +
      new HUD theme + map select + rotated walls/gates) and final Turkish report per AGENTS §20.

## Scoring delta log

| Rev | Snapshot | Score | Key verified landings |
|---|---|---|---|
| 1 | 22:30 | 57.0 | initial 10-category rubric |
| 2 | 23:00 | 58.4 | 18-category rubric, BALANCE costs/AI/report |
| 3 | 23:40 | 62.5 | CURSOR, POPULATION, VALIDATOR-PERF, IDLE-SELECT, BUILDING-ANIM, AUDIO-MUSIC, TERRITORY, FOW-VISION, GRASS-REMOVE (rev-3 table write failed; values carried into rev 4) |
| 4 | 23:45 | 63.7 | + SKIRMISH-NET core verified `c16d453` (77/77 lead-run net unit/reconnect suites, ENet scripts), scorecard table fixed |
