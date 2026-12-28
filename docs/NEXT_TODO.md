# Bannerfall — Next To-Do List (regenerated after every verified work item)

> Standing user rule: "Her iş bitimi oyunu derecelendirip yeni yapılması gerekenler listesi çıkart."
> After each verified landing the lead updates `docs/PROJECT_SCORECARD.md` (score /100) and
> regenerates this file. Rev 27 — snapshot **86.4 / 100** (main-menu Multiplayer button + unlimited matches complete).

## 0. Verify & commit what is in flight / completed (P0 — blocking)

- [ ] **BUILDING-SHAKE** (`ses_d46bcb79bffeeoWRZDcm0JR5Wo`) — reported complete: building hit recoil
      removed (`set_hit_recoil_enabled(false)` for building animators, controller skips
      `KIND_BUILDING`, `notify_hit` false for buildings; units/heroes keep recoil; building
      death/pop/damage/burning/rubble unchanged; `test_building_hit_recoil_disabled` 5/5,
      `docs/integration/building_hit_feedback.md`, shots `/tmp/opencode/building_shake/`).
      NOW ACTIVE on follow-ups (commit after they finish): remove construction growth/squash +
      completion scale pop while keeping staged `BuildingConstructionVisual`; fix cavalry and unit
      walking animations (`docs/integration/building_construction_visual.md`,
      `unit_walk_animation.md`).
- [ ] **ENV-AOE2** (`ses_d46fbff1bffekmkIyDjgC2pkLq`) — reported complete: AoE2-referenced ground
      layering/dirt patches, clustered dressing, lake bands/foam/reeds/rocks/lilies, backdrop forest
      wall, resource pile clusters, tree trunk ribbon rings removed (stump growth rings kept),
      `visibility_culling_controller.gd` split + `visibility_culling_ranges.gd`, 55 shots
      `/tmp/opencode/aoe2_environment/`, `docs/integration/aoe2_environment.md`; 111 tests (4
      unrelated map/gallery fails), validator passed, hygiene 4/4. NOW ACTIVE: raise MultiMesh
      ranges to 90/90/95/110 m for 60 m camera zoom + tests/shots — commit after follow-up.
- [ ] **TERRAIN-FEATURES** (`ses_d46a98f2fffe4cVqSoH59lNDwB`) — mountains/elevations: MapDefinition `mountain_*`/`hill_*` fields, TerrainShape height + `is_mountain`/`is_terrain_blocked`/`get_mountain_blockers`/slope APIs, TestValleyMap rocky low-poly mountain + hill visuals/collision/nav, `valley_mountains.gd`, tests, `terrain_features.md`, shots; follow-ups to MAP-FINISH (placement), COMBAT (blocking/pathing), UI-POLISH (minimap/preview).
- [ ] **UI-POLISH** (`ses_d471bcca3ffe7N5dt3NVgDyPT2`) — original pass complete (theme/copy,
      resource column, idle button, house glyph, menu music, HUD layout, map select visuals,
      multi-option upgrade tiles, 16 shots, `ui_polish.md`); follow-ups in progress: remove
      bottom-right CombatLog/Help/HudToggle buttons, enemy action log filtering
      (`test_enemy_log_filtering`, `log_visibility.md`), Town Center paid hero-recall HUD tile
      (`test_hero_recall_hud`), HUD hero skill tiles tab (`test_hud_hero_skills`,
      `hero_skills_hud.md`), starting-age Game Setup row (`starting_age.md`), fixtures. Verify &
      commit all UI files together with theme/models/scenes; `skirmish_match.gd` mixed hunks only
      when all referenced scripts are committed.
- [ ] **HERO-CAM** (`ses_d473e6e54ffeW8Y03OZikZWJst`) — reported: GTA camera + ranged UI + no
      hint chip (`hero_ranged_ui.md`, `HERO_CAMERA_SCORE.md`, shots `/tmp/opencode/hero_ranged_ui/`);
      active follow-ups: recall notice text (no countdown), hero-mode skill keys 1–4
      (`hero_skill_mount/mend/retinue/nation`), overlay skill bar/cooldowns/mounted chip,
      `hero_mount_presenter.gd` horse visual, `hero_skill_vfx.gd`, tests/shots. Commit when idle.
- [ ] **HERO-SKILLS** (`ses_d46b7cd37ffeEeYQS1w5aNJiaf`) — new `hero_skill_rules.gd`,
      `hero_skill_service.gd` (+ helpers; MUST be split ≤999 lines: was 1221), 7 new abilities
      (`warhorse`, `mend_allies`, `call_retinue`, `dawn_benediction`, `sandstorm`, `iron_oath`,
      `hawkeye_volley`), stub + world tests, `hero_skills.md`; content validator currently fails
      `call_retinue.tres` (no effect) — must pass 0 errors.
- [ ] **STARTING-AGE** (`ses_d46b95eeaffeltJlyI25i6Cwp7`) — sim/settings slice committed
      `37c9bb8` (GameSettings 15 keys, MatchSetupState, AgeService starting age, tests, doc).
      Remaining UI/world pending commit: `game_setup.gd` Starting Age row, `match_setup_bar.gd`
      summary, `nation_select.tscn`, UI tests; COMBAT world wiring + `test_starting_age_world.gd`.
- [ ] **MAP-FINISH** (relaunch replacing cancelled MAP-RECOVERY `ses_d46df984fffeZkpLPFmv1dsw8o`) — finish & prove: AoE2 tree proportions
      (3.1–4.1× soldier height), generous buildable open space per base (+metric + placement smoke),
      biome tree density (desert ≪ meadow < forest ≤ swamp), scarce finite resources (home gold
      depletes mid-game, contested neutral gold ≤ ceil(p/2)+1, stone < gold, 2–3 sheep, 1 berry
      patch, 1 boar, 3 deer), preview metadata keys (`biome`, colors, `features`,
      `recommended_players`), tests (`test_resource_scarcity.gd`), balance temp, shots
      `/tmp/opencode/aoe2_maps/`, docs `docs/AOE2_VISUAL_REFERENCE.md` +
      `docs/integration/aoe2_visual_layout.md`.
- [ ] **COMBAT-TACTICS** (`ses_d46f253eeffez68eNk0MCsx0wK`) — huge queue, verify & commit in order:
      1. P1-01 combat wiring (`skirmish_combat_resolver.gd`, DamageMatrix/CounterRules/MoraleRules/
         SiegeRules/AmphibiousRules, data types/tags, `test_skirmish_combat_tactics.gd`).
      2. AoE2-inspired balance: age costs/times, 68 unit stats proportions, 20 tech costs/effects,
         36 building cost/HP/build-time ratios; update stale cost/age fixtures
         (`test_ages` 5 fail, `test_skirmish_world` 17 fail, `test_counter_production` 4,
         `test_auto_attack_world` 1, `test_hero_ranged_attack` expectation, `test_skirmish_hud_*`,
         `test_integrated_command_menu`); `docs/AOE2_BALANCE_REFERENCE.md`,
         `test_aoe2_balance_reference.gd`, balance loop 5/5 (currently 4/5 + 14:54 median),
         `docs/BALANCE_REPORT.md`.
      3. Seamless rotated walls + `siege_only_attack` on stone tiers (`needs_siege`), AI helper.
      4. Wall gates via upgrades: timed state machine (Closed→Opening→Open→Closing→Closed, passable
         by ALL units incl. enemies only when Open, friendly approach triggers, closing delay,
         reverse during closing, siege-only stone gates, breach opens, animated doors).
      5. Multi-option upgrades: stone wall → gate AND tower, wooden wall → gate only
         (`get_upgrade_options`, `can_upgrade_building_to`, `request_upgrade_building(target_id)`).
      6. AoE2 tile-grid building placement (walls exempt): `BuildGrid` (TILE_SIZE = House/2 =
         1.1 m), normalize non-wall footprints to whole tiles (House 2×2=2.2, TC 4×4=4.4,
         production 3×3=3.3, small 2×2, rects per axis), validator rule, server-side snap +
         ghost tile overlay, `test_build_grid.gd`, `build_grid.md`.
      7. Square/rotated-OBB building collision replacing circles: AABB/OBB overlap, bounds full
         half-extents, resource circle-vs-rect, terrain corner/edge sampling, free-spot search on
         grid, unit push-out from completed buildings, model-extent audit; `test_footprint_collision.gd`
         + `test_building_collision_world.gd`, `building_collision.md`.
      8. Owned sheep movement (`request_move_livestock`/`request_stop_livestock`, selection + right-
         click ground, `test_livestock_control.gd`) AND slaughter/carry split: plain right-click =
         slaughter/gather, separate carry action/modifier (`carry_sheep`/tests,
         `sheep_slaughter_carry.md`).
      9. Paid Town Center hero recall (`hero_recall.md`, world API contract, no free auto respawn,
         `test_hero_recall_world.gd`, update `test_nation_hero_world`/hero-mode fixtures).
     10. Starting-age world wiring (`set_match_options` validates `starting_age_id` →
         `AgeService.set_starting_age`, `test_starting_age_world.gd`).
     11. Hero skill world hooks (`_hero_skill_service` configure/reset/tick/signals/delegates,
         `SkirmishUnitEntity.set_mount_speed_multiplier`, `test_hero_skill_hooks_world.gd`).
     12. Unit reachability / pathfinding fix ("birimlerin haritada bazı yerlere gidememe sorunu"): reachable destination resolver, grid A* over water/walls/buildings/natural obstacles/mountains, static grid cache, formation slots, approach points, blocked repath; `test_unit_reachability_world.gd`, `movement_pathfinding.md`.
     13. Natural obstacles impassable for land units (resource node wood/stone/gold/berry radii,
         spatial hash, slide/stop, gather/attack reach compatibility, ships/fish/animals exempt,
         depleted nodes free; `test_natural_obstacles_world.gd`, `natural_obstacles.md`).

## 0a. Lowest-score-first priority queue (Rev 13 — user rule: focus least-scoring parts first)

Full scores: 9 RTS multiplayer **38** (w10) · 18 Release readiness **45** (w4) · 3 Combat **52** (w6) ·
7 Objectives/match flow **55** (w6) · 14 Onboarding/help **55** (w3) · 5 Command & control **62** (w6) ·
4 Hero RPG **70** (w6) · 6 AI **70** (w8) · 16 Accessibility **70** (w3) · 15 Audio **72** (w3) ·
13 Menus **74** (w5) · 1 Economy **78** (w6) · 10 Dedicated server **78** (w5) · 2 Construction **82** (w6) ·
12 UI design **82** (w5) · 8 Content **89** (w6) · 17 Engineering **90** (w6) · 11 Visual **98** (w6).

- [ ] **cat 9 = 38 (LOWEST, weight 10):**
  - **NET-SYNC** (`ses_d464717f3ffernNJM53O1mIUpL`, launched): fog/interest-filtered per-viewer replication
    (never leak hidden enemy positions), compact quantized/delta snapshots under MTU budget (~1.2–1.4 KB),
    client reconstruction/ack/keyframe resync, room settings/command/event coverage incl hero skills/recall/
    mount/livestock/upgrades/gates, multiplayer E2E, docs. Target 38 → 50+.
  - **NET-LOBBY** (`ses_d4646e38bffemS8abzDRw3AGgV`, launched): 8-slot online skirmish lobby UI (roster/teams/
    nations/AI/ready/host map+seed+starting age+rules/chat/start/leave) wired to `SkirmishRoomClient`/server
    browser, tests/shots/doc. Target 38 → 60+ with NET-MATCH.
  - **NEXT after NET-SYNC/LOBBY: NET-MATCH** — network skirmish match scene consuming `SkirmishRoomClient`
    snapshots/events (map/world presentation, interpolation, local HUD, fog-respecting rendering, command input
    routing), 2–4p E2E, reconnect resume; target cat 9 → 75+.
- [ ] **cat 18 = 45: RELEASE-EXPORT** (`ses_d464746dfffeuNrUCVbtuKhexV`, launched): export presets Linux/Windows/
      headless server, export+smoke scripts, template 4.8 handling, BuildInfo version stamp, README clean-checkout
      quick start, release docs; target 45 → 70+.
- [ ] **cat 3 = 52: COMBAT-TACTICS commit gate** (in flight, verify/split-commit): P1-01 combat wiring, AoE2
      balance, walls/gates/upgrades, tile-grid + square collision/building pass-through, livestock/sheep split,
      paid recall, starting-age/hero hooks, natural obstacles, reachability A*, wild animals, fishing, mountain
      blocking; update stale fixtures; target 52 → 80+.
- [ ] **cat 7 = 55: MATCH-FLOW-HUD** (`ses_d471bcca3ffe7N5dt3NVgDyPT2`, launched): territory score/timer/site
      HUD + minimap markers, result overlay reason+stats, surrender confirm, clean rematch/return-to-menu;
      target 55 → 75+ (world resign/stats snippets to COMBAT if missing).
- [ ] **cat 14 = 55: ONBOARDING follow-up** (`ses_d468d67c2ffevPF29XCdfgWi9n`, launched): update Help copy for
      fish/1×1 trees+wood/single gold+stone/mountains/deer+boar/hero mount/fog/health bars, add `toggle_help` (F1)
      to rebinding, dynamic pause footer key; target 55 → 65+.
- [ ] **cat 5 = 62: COMMAND-LAYER** (launch after COMBAT world free): attack-move R, shift queued orders + queue
      strip, patrol, formations line/column/wedge/loose, under-attack minimap ping; target 62 → 80+.
- [ ] Then cat 4/6/16 (70): hero RPG XP/level/relics + abilities; AI-DIFFICULTY (difficulty option + planner/
      counter/field/defense/site/hero recall/AI fishing?); accessibility follow-ups (world palette cues,
      text_size coverage, hero VFX/hint reduced motion, mouse capture).
- [ ] Then cat 15 Audio 72 (hero skill/heal/mount/recall SFX, positional ambience), cat 13 Menus 74, cat 1 Economy 78
      (worker repair/cancel/retarget), cat 10 Dedicated 78 (lobby/network match integration), cat 2 Construction 82
      (cancel/repair once), cat 12 UI 82.

## 0b. Scoring-derived new tasks (rev 7 — highest leverage by category gap)

- [ ] **COMBAT-TACTICS commit gate (P0, lifts cats 3/2/6/8/17):** verify & split-commit the
      in-flight mega slice as soon as the agent reports: P1-01 combat wiring (`skirmish_combat_resolver.gd`,
      DamageMatrix etc.), AoE2 balance (`AOE2_BALANCE_REFERENCE.md`, 5/5 loop, stale fixtures),
      rotated walls/siege-only, wall gates, multi-option upgrades, tile-grid + square collision,
      livestock move + sheep slaughter/carry split, paid TC hero recall world, starting age world,
      hero-skill world hooks, natural obstacles, unit reachability A* pathfinding, mountain
      blocking/slope placement + route blockers. Then update fixtures listed in §4.
- [~] **ONBOARDING-HELP verified `770e104` + `b294174`** (cat 14 25→55; 57/57 tests, 21 shots); remaining follow-ups: F1 in key rebinding action list + pause footer dynamic key, update fish/terrain copy after COMBAT/MAP commits, `test_integrated_command_menu` stale cost fixtures. Original: help/codex overlay (controls, economy,
      ages, counters, objective, hero skills 1–4, sheep carry/slaughter, mountains/terrain) from
      main menu, pause and first match (H/menu; HUD help tile removed), first-match hint cards,
      data-driven "what & why" tooltips for units/buildings/techs/abilities; target 25 → 60+.
- [~] **ACCESSIBILITY-SETTINGS core verified `c1d9716`** (see scorecard rev 9); remaining follow-ups: world/entity palette cues, text_size coverage outside theme, hero VFX/hint reduced motion, mouse-button capture, HUD toast/cue + test_accessibility_options pending ONBOARDING HUD commit. Original scope: persisted key rebinding capture with
      conflict detection + reset defaults (from InputMap, live update), UI scale / text size option
      with layout tests at presets, colorblind-safe team/selection/validity shapes/patterns beyond
      colour, reduced camera shake/toast duration/motion options; target 56 → 75+.
- [ ] **NEW MATCH-FLOW-HUD (cat 7 = 55, cat 12):** territory site/timer/score panel + site
      markers/minimap, result overlay with reason + stats (duration, gathered, trained, lost,
      sites), countdown phase blocking commands, resign/surrender, clean rematch reset/return to
      menu, order queue strip; target 55 → 75+ (needs COMBAT territory/result events committed).
- [ ] **NEW SKIRMISH-NET CLIENT + LOBBY (cat 9 = 38, weight 10 — biggest lever):** lobby 8 slots,
      host controls (size/seed/players/teams/AI/nations/starting age), network match scene
      (DedicatedRoomClient + SkirmishRoomClient, interpolation, local HUD, fog-respecting
      snapshots), 2–4p E2E ENet test, forged/duplicate rejection matrix, RTS reconnect+chat E2E,
      interest management/delta snapshot budget (4.3 KB > MTU); target 38 → 65+.
- [ ] **NEW RELEASE-EXPORT (cat 18 = 45):** export presets for Linux + Windows client and headless
      dedicated server (Godot 4.8 templates issue documented/pinned), `tools/export_*.sh`,
      packaged build smoke (menu, skirmish, dedicated room), version/build stamp, final README
      quick-start from clean checkout, cross-platform notes, known limitations; target 45 → 75+.
- [ ] **NEW AUDIO-FEEDBACK follow-up (cat 15 = 72):** hero skill/heal/mount/recall SFX cues,
      mount/retinue audio, verify menu music in all menus, positional ambience/pause ducking;
      target 72 → 82+.
- [ ] **NEW COMMAND-LAYER + WORKER-TASKS + AI-DIFFICULTY** (existing §1 items; cats 5/1/2/6) —
      attack-move, shift queue strip, patrol, formations; repair/cancel/refund/auto-retarget;
      difficulty selector persisted + AI counter/field/defense/site/hero recall; targets
      5: 62→80, 1: 78→88, 2: 82→90, 6: 70→85.

## 1. Wave 3 remainder (gameplay depth — one writer per hot file)

- [ ] **New map archetypes follow-up** (after MAP-RECOVERY verifies; owner of `scripts/domain/maps/**`
      + `map_type_catalog.gd`): add ~6 distinct playable archetypes → ~11 total (`arabia`,
      `black_forest`/woodland, `marsh`, `highlands`/ridge, `river_crossing`, `archipelago`/ringland),
      each with preview metadata, buildable-space and resource-scarcity invariants, 2–8p fairness,
      AI/balance loop, tests, shots, docs update.
- [ ] **AI-DIFFICULTY (P1-05)** — difficulty/profile selection persisted to `MatchSetupState`
      with labelled parameters (no hidden cheats), wire `strategic_planner` / `threat_assessor` /
      `counter_production`, AI builds/tends Fields & Farms, counter composition, defence/retreat
      (AI hero opening defence verified `8079c85`), territory site contest, repair/cancel use,
      never sends non-siege at stone walls (uses siege/`needs_siege` helper), converts critical
      walls to gates/towers, AI paid hero recall; difficulty matrix + long-run determinism tests.
- [ ] **COMMAND-LAYER (P0-03 / P1-02 / P1-07 remainder)** — attack-move (`R`) with acquire/leash/
      resume/arrive, Shift-queued orders + visible cancellable queue strip, patrol command,
      formations (line/column/wedge/loose) on group moves, verified stance contract, under-attack
      minimap ping + rate-limited cue, selection/idle pruning.
- [ ] **WORKER-TASKS (P1-06)** — `request_repair`, `request_cancel_construction`,
      `request_cancel_train` with refund-once atomic policies, worker repair task, automatic
      retarget/idle feedback on node depletion; HUD/input hooks; AI use; rejection-matrix tests.
- [ ] **HERO-RPG remainder (P1-03/P1-04)** — wire `HeroRpgService` (XP/levels) + relics live in
      skirmish, hero level/stats in HUD, remaining `AbilityService` kit (beyond new hero skills),
      ability VFX/audio feedback events.

## 2. Wave 4 — UI/UX, match flow, multiplayer client

- [ ] **HUD wiring wave** — territory site/timer/score panel + site markers/minimap, result
      overlay showing reason + stats (duration, gathered, trained, lost, sites), countdown phase
      blocking commands, resign/surrender, clean rematch reset, difficulty selector UI, order queue
      strip; verify hero recall/Hero tab/skill bar after COMBAT hooks land.
- [ ] **SKIRMISH-NET client + lobby UI (contract §6 in `docs/integration/skirmish_rooms.md`)** —
      lobby with up to 8 slots, host controls (size/seed/players/teams/AI/nations/starting age),
      network match scene (join/resume via `DedicatedRoomClient` + `SkirmishRoomClient`,
      interpolation, local-player HUD, fog-respecting snapshots), 2–4 player E2E ENet test,
      forged/duplicate command rejection matrix, RTS reconnect + chat E2E, interest management +
      snapshot budget (dictionary snapshot ~4.3 KB exceeds ENet MTU; add delta/interest).
- [ ] **Offline roster setup UI (contract §5)** — 2–8 slots, teams, AI slots, nation picks.
- [ ] **AoE2-referenced UI/UX polish** — menu UX audit (≤2 clicks to core action, consistent
      Esc/Back, visible default focus, keyboard-only navigation), hotkey labels on buttons/
      tooltips, one-click rematch, no dead-end screens; controls/help text for new hero skills &
      sheep carry/slaughter shortcuts.
- [ ] **Onboarding & help** — help/codex overlay (controls, economy, ages, counters, objective)
      from main menu, pause and first match; first-match hint cards; data-driven "what and why"
      tooltips for units/buildings/techs/abilities.

## 3. Accessibility, audio, performance, release

- [ ] **Accessibility & settings** — key rebinding capture with conflict detection + reset
      defaults (persisted), UI scale / text size option with layout tests, colorblind-safe shapes/
      patterns beyond colour, reduced camera shake / toast duration, accessible tooltip timing.
- [ ] **Audio follow-ups** — verify menu music hookup in all menus, human listening pass, optional
      positional ambience; hero skill/heal/mount SFX cues; confirm pause/result ducking.
- [ ] **Performance fixes** — 4p/8p tick budget (fog-of-war visibility dominates ~155 ms 8p full →
      ~75 ms fog off → ~5.8 ms all off), snapshot wire size/interest/delta (49 KB vs 16 KB budget;
      skirmish dictionary snapshot 4.3 KB > MTU), memory after 8p (~358 MB, 36.8k nodes), GPU frame
      timing at new 60 m max zoom (fog-off center ~37–41 fps on noisy shared host; fog-on 75 fps);
      natural obstacle spatial hash cost; publish updated `docs/PERFORMANCE_BASELINE.md`.
- [ ] **Release readiness** — export presets for Linux + Windows client and headless dedicated
      server (installed templates 4.1.3 vs Godot 4.8 binary — install/pin 4.8 templates or
      document), `tools/export_*.sh`, packaged build smoke (menu boot, skirmish boot, dedicated
      room), version/build stamp, final README quick-start from clean checkout, cross-platform
      notes, known limitations.

## 4. Final QA & truth reset

- [ ] Full `tests/run_tests.gd` 100% green (0 FAIL, 0 SCRIPT ERROR, no leak warnings), including
      re-baselined `test_skirmish_match.gd` (stale costs/tiles/pop/TC/fog/HUD fixtures), HUD
      suites, `test_skirmish_world` 17 stale balance fixtures, `test_ages` 5 stale fixtures,
      `test_content_models` gallery fit, `test_skirmish_animations` worker hammer pose,
      `test_skirmish_match_animations`; `tests/unit/test_code_hygiene.gd` LAST.
- [ ] Content validator 0 errors / 0 warnings (currently `call_retinue.tres` mid-work); new abilities
      count 16; determinism + 2-client / dedicated-server checks (duel + skirmish rooms); balance
      loop 5/5 after combat + AoE2 balance + scarcity (currently 4/5, median 14:54).
- [ ] Docs truth reset: README, `GAME_DESIGN.md`, `TECHNICAL_DESIGN.md`, `NETWORKING.md`,
      `TESTING.md`, `HUD.md`, `CODEBASE_MAP.md`, building-role docs (36 → 40 buildings incl. gates),
      balance reports, ADRs (incl. 0006 accepted), `ASSET_CREDITS.md` (font/license records);
      docs for hero skills/recall, starting age, build grid, natural obstacles, sheep control,
      construction visuals, walk animation, camera zoom, log visibility.
- [ ] Final combined visual re-shoot ≥ 9/10 every category (fog + building anims + AoE2 layout +
      new HUD theme + map select + rotated walls/gates + hero mount/skills + 60 m zoom) and final
      Turkish report per AGENTS §20.

## Scoring delta log

| Rev | Snapshot | Score | Key verified landings |
|---|---|---|---|
| 1 | 22:30 | 57.0 | initial 10-category rubric |
| 2 | 23:00 | 58.4 | 18-category rubric, BALANCE costs/AI/report |
| 3 | 23:40 | 62.5 | CURSOR, POPULATION, VALIDATOR-PERF, IDLE-SELECT, BUILDING-ANIM, AUDIO-MUSIC, TERRITORY, FOW-VISION, GRASS-REMOVE (rev-3 table write failed; values carried into rev 4) |
| 4 | 23:45 | 63.7 | + SKIRMISH-NET core verified `c16d453` (77/77 lead-run net unit/reconnect suites, ENet scripts), scorecard table fixed |
| 5 | 02:45 | 64.4 | + CAMERA-ZOOM `a19b60d` (14/14), AI-HERO `8079c85` (8/8), STARTING-AGE sim/settings `37c9bb8`, chore `6a705cf`; big verified wave in flight (BUILDING-SHAKE, ENV-AOE2, UI-POLISH, HERO-CAM, HERO-SKILLS, COMBAT-TACTICS, MAP-RECOVERY) |
| 6 | 03:20 | 65.0 | + visibility/detail-LOD fix + 60 m ranges `4bae4cb` (HEAD clean), ENV ground/water/backdrop `f660d11` (27/27), HERO-SKILLS service/rules/data `22f1010` (validator 16 abilities, 35/35); MAP-RECOVERY cancelled → MAP-FINISH relaunched; mountains/elevations + unit reachability fixed queued |
| 7 | 04:40 | 67.2 | + TERRAIN-FEATURES `5173284` (mountains/hills 12 tests+shots), UI-POLISH `cb392da` (HUD cleanup/log filter/recall+skill tabs/icons/theme/map-select; 50/50 HEAD UI), minimap/preview terrain `c6eda0c`, HERO-CAM `6b8e692` (camera/cutout/ranged/skill bar/mount/VFX); scoring-derived new tasks: ONBOARDING-HELP, ACCESSIBILITY-SETTINGS, MATCH-FLOW-HUD, SKIRMISH-NET CLIENT+LOBBY, RELEASE-EXPORT, AUDIO-FEEDBACK |
| 8 | 05:05 | 67.4 | + BUILDING-SHAKE `5baee57` (no building shake, no construction growth/pop, cavalry+unit walk gait; 61/61 anim tests, clean HEAD 39/39); scorer rev 8 |
| 9 | 05:25 | 67.8 | + ACCESSIBILITY-SETTINGS core `c1d9716` (21 keys, rebinding service+UI, scale/text/colorblind/reduced-motion; 93/93, hygiene 4/4, clean HEAD 50/50); new follow-ups from scoring: world palette cues, text_size coverage, hero VFX/hint reduced motion, mouse capture |
| 10 | 05:50 | 68.8 | + ONBOARDING-HELP `770e104` + fix `b294174` (Help overlay, first-match hints; 57/57, 21 shots) + A11Y HUD toast/cue + test_accessibility_options; new fish request routed (MAP-FINISH/COMBAT/MAP-VERIFY) |
| 11 | 07:00 | 68.9 | + BUILDING-SHAKE wild animal animation `c4e1b8c` (deer/boar 18 tests, 56 shots); in flight: building pass-through, single gold/stone higher value, wood stack 1x1 tile, fog explored visibility + move beyond vision, hero horse animation |
| 12 | 07:30 | 69.2 | + FOG-EXPLORATION `5566f16` (AoE2 explored scenery/static resources visible dimmed, enemies/animals visible-only; instant refresh/UV; 22 fog tests, 4 exploration tests, 5 shot groups); remaining: COMBAT live-animal explored guard snippet, map/world commits for integration tests |
| 13 | 08:00 | 69.4 | + HERO-CAM hero warhorse animation `f98effc` (9 tests, shots; 66/66 hero batch); pending COMBAT world hooks for HEAD integration tests |
| 13 | 08:15 | 69.4 | priority reset: lowest-first queue (cat 9=38 → NET-SYNC/NET-LOBBY; cat 18=45 → RELEASE-EXPORT; cat 7=55 → MATCH-FLOW-HUD; cat 14=55 → ONBOARDING follow-up; cat 3=52 COMBAT gate); full 18-row score reported every turn |
| 14 | 08:55 | 69.5 | + MAP-DOCS `AOE2_VISUAL_REFERENCE.md` + `aoe2_visual_layout.md` (33 shot index, sourced tables, final map values; balance rerun pending COMBAT/map commit) |
| 15 | 09:25 | 70.3 | + RELEASE-EXPORT `ca833df` (3 presets, real exports 77/105/77 MB, client+server smoke PASS, BuildInfo/README/RELEASE docs; 20/20 tests); cat 18 47→66, eng 91→92 |
| 16 | 10:15 | 71.9 | + `f426618` MATCH-FLOW-HUD/chat-focus/health-bars/ONBOARDING follow-up (cat 7 55→72, 12 82→85, 14 55→64, 16 70→71, 17 92→93); new trader Market/Bazaar + half-gold request routed |
| 17 | 10:45 | 73.2 | + NET-LOBBY `c50535d` (8-slot online skirmish lobby UI, 20 tests, 8 shots; cat 9 38→48, cat 10 78→82, cat 13 74→77); next NET-MATCH handoff + NET-SYNC |
| 18 | 12:00 | 73.5 | + MAP-FINISH core + ENV edge flush `1082b02` (1x1 trees/wood, single gold/stone, fish shoals, full-ground/zero edge offset, quadrant coverage; 165-map probe, validator/hygiene; cat 1 78→80, 8 89→90, 11 98→99, 17 93→94); MAP-MOUNTAINS launched |
| 19 | 12:35 | 75.4 | + NET-SYNC `cebb863` (fog/interest delta/keyframe chunked wire 232-856B, 28-command allowlist, E2E PASS, release smoke PASS; cat 9 48→62, 10 82→88, 18 66→70, 17 94→95); NET-MATCH launched |
| 20 | 13:30 | 76.2 | + NET-SYNC follow-up `ace0164` (1–8 seat reconnect 3-client E2E; cat 9 62→64, 10 88→89) + HERO-CAM ballistic arrows `ce14d8e` (cat 4 70→76, 12 85→86, 17 95→96) |
| 21 | 15:00 | 77.1 | + UI-POLISH recovery `1c2be28` (Skirmish-only main menu, wood/food Worker cost HUD, right-click full-screen InspectOverlay; 79 unit + 17 integration PASS, validator/hygiene; cat 5 62→66, 12 86→90, 13 77→83, 14 64→70) |
| 22 | 16:00 | 79.0 | + NET-MATCH `64b2863` (networked skirmish match scene, 2-client E2E, lobby handoff, mirror/interpolation/intents/HUD/result; 78 tests + E2E PASS, hygiene 4/4; cat 9 64→82, 17 96→97) |
| 23 | 17:00 | 79.3 | + NET-SYNC follow-up `c29f114` (restore_match_context, yaw/mounted/queue/pop/age/research extended wire under 1064B, 3-human forfeit broadcast, map_type_id; 22 lead-verified + agent suites, 3-client E2E PASS; cat 9 82→84, 10 89→90) |
| 24 | 18:30 | 85.1 | + COMBAT-TACTICS mega slice `fb61240` (damage/counters/morale, gates+rotated walls, build grid/OBB, obstacles/A*, recall/skills, fishing/wild/livestock, trader/worker wood-food costs, farm/mill, spawn-ring/gather fixes, resign+gathered hooks, 125 models; cat 1 80→91, 2 82→90, 3 52→88, 4 76→82, 5 66→76, 6 70→78, 7 72→80, 8 90→95, 12 90→92) + MAP-MOUNTAINS + MAP-VERIFY `f3e464d` (mirrored mountains/hills across archetypes, sea peaks, authored valley, coverage fixes; cat 11 99→100, 17 97→98); cat 9/10/13/14/15/16/18 unchanged |
| 25 | 19:30 | 86.1 | + NET-HUD-UNIFY `e01d9ed` (network match uses identical single-player SkirmishHud + shared Pause/Inspect/Help/Result/chat; adapter/presenter/glue; parity test 1/1 lead + 14 targeted + 2-client E2E PASS; cat 9 84→90, 12 92→95, 13 83→86, 14 70→73, 17 98→99) |
| 26 | 20:15 | 86.2 | + Main-menu Multiplayer button `eb2c331` (opens server browser/lobby; focus/copy/tests/shots; cat 13 86→88); TIMER-REMOVAL launched |
| 27 | 21:00 | 86.4 | + TIMER-REMOVAL `af01447` (unlimited matches/no time-limit victory/countdown; legacy limit coercion; lobby clock removed; elapsed HUD/help; cat 7 80→82) + map test follow-up `1b10dfe` |
