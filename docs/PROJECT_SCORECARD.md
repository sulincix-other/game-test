# Bannerfall — Project Readiness Scorecard (100-point)

> Lead evaluation requested by the user (2026-12-27 22:30): "Evaluate the game overall.
> Determine what needs to be done until it gets 100 out of 100 and do it. Continue until the
> project is complete." This file is the rolling rubric, current score, gap map and exit
> criteria. Update it after every verified wave.

## Method

- Ten weighted categories sum to 100. Each category is scored 0–100 against its **exit
  criteria** (what a finished, shippable version of Bannerfall needs), not against a
  relative "good for a prototype" baseline.
- Scores are only raised when the evidence is in the repo and verified by the lead (tests,
  validator, screenshots, E2E logs). In-flight work is listed separately as "projected".
- Snapshot: **2026-12-27 22:30**, immediately after commits `d8fb06e` (worker animations,
  atmosphere), `dd93786` (construction wobble fix), `60d2f92`/`ec9727f` (visibility +
  multiplayer-world test migrations). Active agents at snapshot: UI-POLISH, FOW-VISION,
  HERO-CAM, BALANCE, CURSOR, POPULATION, BUILDING-ANIM.

## Score at snapshot: 57 / 100

| # | Category | Weight | Score | Weighted | Snapshot evidence |
|---|---|---|---|---|---|
| 1 | Core RTS loop & economy | 15 | 78 | 11.7 | Town Center start, 36 buildings, 68 units, 4 ages, 20 techs, 7 worker specs, prerequisites server-enforced, rally + delivery, fields/farms/naval. Missing: repair, cancel/refund, depletion recovery, House still landing. |
| 2 | Combat depth & hero action | 10 | 55 | 5.5 | Flat `_apply_damage_to_entity` in world: `DamageMatrix`, `CounterRules`, `MoraleRules`, `SiegeRules`, `AmphibiousRules` exist+tested but are **not wired** (grep world = 0). Hero exists in skirmish (respawn, ranged attack pending HERO-CAM aim UI) but `HeroRpgService`, `AbilityService`, relics are **not wired** (no XP/levels/abilities in live skirmish). |
| 3 | Command & control (orders/QoL) | 10 | 48 | 4.8 | Move/attack/gather/build/rally/stances/stop live; `OrderQueue`, `OrderRules`, `ControlGroups`, `FormationRules` exist+tested but **unwired**; attack-move (`R`), Shift-queue, control groups 1–5, patrol, formations, idle-worker cycle, under-attack alerts missing. `skirmish_input_controller.gd` at 978/1000 lines. |
| 4 | Objectives, match flow & victory | 10 | 35 | 3.5 | Only win condition = destroy enemy Town Center. No territory sites, capture/contest, score, match clock/time-limit, sudden death, resign, countdown, result stats/rematch reset. No `territory` code exists. |
| 5 | AI opponent | 10 | 62 | 6.2 | Intent-only AI builds, gathers, trains, researches, attacks, defends; 5 profiles + planner/threat/counter helpers; multi-player AI controllers landed. Missing: difficulty selection in setup, field tending, counter-composition use, site contest, repair/cancel use; balance loop mid-rebalance. |
| 6 | Multiplayer & networking | 15 | 38 | 5.7 | Dedicated **1v1 hero duel rooms** are solid (lobby, ready, rematch, 60 s reconnect grace + AI takeover, chat relay, server browser, ENet tests). RTS multiplayer is **absent**: roster/team world layer + map-size presets landed, but no dedicated skirmish rooms, no command/snapshot protocol, no lobby for 2–8 players, no skirmish network client, no server export preset. |
| 7 | UX, HUD, onboarding & accessibility | 10 | 68 | 6.8 | Main menu, 5-archetype map select, Game Setup, nation select, settings (usage/audio), pause, icon-first HUD, 3D icons, contextual panels. In flight: English-only copy, no-ellipsis wrapping, premium theme/font/colour. Missing: help/codex overlay, key rebinding UI, tooltips from defs, UI scale/text size, colorblind shape coding, first-match hints. |
| 8 | Audio (music & SFX) | 5 | 40 | 2.0 | Synthesized `AudioCueService` SFX + Master/Music/SFX buses exist. **No music, no ambience loop**, no menu theme, no dynamic combat intensity. |
| 9 | Visuals & animation | 5 | 78 | 3.9 | Atmosphere review 7–8/10 categories, golden-hour lighting, contact shadows, biome ground, water, fog presentation (in flight), worker work animations, map-edge void, 5 map archetypes. In flight: fog last-seen ghosts/pure-black, FOW cursor, hero GTA camera, ambient animations for all 36 buildings. |
| 10 | Engineering quality & readiness | 10 | 66 | 6.6 | 254 scripts, 183 `.tres`, 195 test suites, content validator, 6 ADRs, integration docs per slice, hygiene suite. Gaps: full suite not green at snapshot, HUD/`test_skirmish_match` migrations pending, validator covers only some folders (991-line file), no performance benchmarks, no dedicated-server export, docs drift (README/GAME_DESIGN still say Campfire start / 34 buildings). |
| | **Total** | **100** | | **56.7 → 57** | |

Projected after the 7 active agents land (est. +6): **~63 / 100**.

## Gap map — what "100/100" requires

Each category reaches 100 only when every exit criterion is met, tested and documented.

### 1. Core RTS loop & economy (78 → 100; weight 15)
- [ ] House / population building landed, shown in HUD build grid, AI builds housing. (POPULATION, in flight)
- [ ] P1-06: worker repair, cancel construction with refund-once, cancel training queue with refund-once, depletion auto-retarget / idle feedback, atomic spend validation.
- [ ] Selection/control QoL feeding economy: idle-worker cycle + count (P1-07).
- [ ] Validator reachability: every shared unit/building obtainable in some age/nation, AI can use it.

### 2. Combat depth & hero action (55 → 100; weight 10)
- [ ] P1-01: route skirmish damage through `DamageMatrix` + `CounterRules` (data-driven sliders), wire `MoraleRules` (opt-in), `SiegeRules` wall breach state, `AmphibiousRules` ford landing; world integration test for each counter pair.
- [ ] P1-03: hero in skirmish gets XP/levels (`HeroRpgService`), ability casting via `AbilityService` (targeting, cooldown, cost, server validation, reject reasons), relic effects, hero HUD panel (portrait, HP, XP bar, ability slots + cooldowns), AI hero behavior.
- [ ] Hero ranged aim UX verified in hero mode (HERO-CAM, in flight); hero death/respawn documented + tested.
- [ ] Combat feedback coverage: every hit/death/breach/ability has a cue + VFX; kill/loss stats in result.

### 3. Command & control (48 → 100; weight 10)
- [ ] P0-03: world-authoritative attack-move (`R`, acquire/leash/resume/arrive), Shift order queue (visible, cancellable, stop clears), rally already live; input + HUD queue strip.
- [ ] P1-02: patrol (two-point loop), formation ids (line/column/wedge/loose) on group orders, stance readout/control (cycle_stance verified for all stances), hold/stand-ground semantics.
- [ ] P1-07: control groups 1–5 (Ctrl+digit assign, digit recall, double-tap center, prunes dead), idle-worker cycle `.` + button, double-click type select, under-attack minimap ping + cue (rate-limited), selection prune on death/vision loss.
- [ ] `skirmish_input_controller.gd` split so it stays under the 1000-line budget after new actions.

### 4. Objectives, match flow & victory (35 → 100; weight 10)
- [ ] P0-04: data-driven capture sites placed per map archetype, server capture radius/rate/contest/hold, team ownership, income + score, HUD panel (site state, capture progress, clock, score), result reasons.
- [ ] Victory: score target, time-limit highest score, sudden death, Town Center destruction (existing). Server-only result.
- [ ] P1-08: countdown phase blocking commands, resign/surrender intent, result stats (duration, gathered, trained, lost, sites captured), clean rematch reset, return to menu.
- [ ] AI contests/captures sites; balance target 8–15 min matches confirmed by simulator.

### 5. AI opponent (62 → 100; weight 10)
- [ ] P1-05: difficulty selection (Easy/Normal/Hard or profile) in setup persisted to `MatchSetupState`, wired to `AiProfileDefinition` + planner/threat/counter helpers; no hidden cheats except labelled bonuses.
- [ ] AI builds Field/Farm when food warrants, uses counter production vs observed composition, defends/reacts, uses repair/cancel, captures sites, plays legal prerequisite chains, reaches Feudal+ reliably; deterministic with fixed seed.
- [ ] Long-run headless determinism test + balance loop green on 64×58 Test Valley.

### 6. Multiplayer & networking (38 → 100; weight 15)
- [ ] P0-05 / contract §6: `SkirmishRoomSimulation` (authoritative `SkirmishWorld` per room, fixed tick, AI slots, teams), command-intent endpoint with request IDs, dedupe + per-peer rate limits, compact snapshots, reliable discrete events, result broadcast.
- [ ] Lobby: up to 8 slots, host controls (map size, seed, players, teams, AI, nations), roster broadcast, lobby chat, server browser room summary.
- [ ] Skirmish network client scene: join/resume, interpolated entity rendering, HUD for local player, fog-respecting snapshots (no hidden enemy leaks).
- [ ] Reconnect policy (60 s grace, token resume, AI takeover) + chat team filtering for RTS rooms (contract §8).
- [ ] P1-09: 2–4 player E2E ENet tests, duplicate/forged command rejection matrix, rate-limit flood, disconnect/reconnect, snapshot budget, interest management; dedicated server export preset + launch docs; existing duel rooms stay green.

### 7. UX, HUD, onboarding & accessibility (68 → 100; weight 10)
- [ ] UI-POLISH (in flight): English-only copy, zero `...`/ellipsis truncation, shared `BannerfallTheme` (font/colour hierarchy), 1600×900 + 1280×720 shots self-scored 10/10.
- [ ] HUD surfaces for every new command (queue, attack-move/patrol/formation/stance, repair/cancel, hero panel, territory/timer/score, difficulty, roster/lobby), disabled reasons, real-mouse click tests.
- [ ] P2-03: help/codex overlay (controls, economy, ages, counters, objective) + first-match hints, reachable from menu/pause.
- [ ] P2-02: key rebinding capture UI with conflict detection, reset defaults, persisted InputMap; hotkey labels reflect bindings.
- [ ] P2-08: UI scale/text size setting, colorblind-safe shapes/markers, layout tests at scale presets.

### 8. Audio (40 → 100; weight 5)
- [ ] Procedural/self-authored music: menu theme, calm match layer, combat intensity layer, victory/defeat sting, age-up fanfare.
- [ ] Ambience: wind/birds day, water near coast, battle rumble; respects Master/Music/SFX buses and Settings sliders live.
- [ ] SFX coverage audit for every feedback event (build, train, gather, attack, death, ability, capture, alert, UI clicks); pause mutes/ducks properly; headless-safe tests.

### 9. Visuals & animation (78 → 100; weight 5)
- [ ] FOW-VISION (in flight): units hidden in fog, buildings stay as last-seen ghosts, unexplored pure black; minimap fog consistent.
- [ ] CURSOR (in flight): context-sensitive cursor (axe on trees, pickaxe on stone/gold, sword on enemies, hammer on own buildings, etc.).
- [ ] BUILDING-ANIM (in flight): every constructed building has visible ambient animation (mill sails, flags, smoke, forge flames, signs, bells, crystals, water wheels...), none on unfinished sites, culled buildings skipped.
- [ ] HERO-CAM (in flight): GTA-style elevated follow camera + ranged aiming reticle/cooldown; camera perf within budget.
- [ ] Final visual scorecard re-shoot ≥ 9/10 every category with building animations + fog + UI theme combined.

### 10. Engineering quality & readiness (66 → 100; weight 10)
- [ ] Full headless suite 100% green (all suites, hygiene last), 0 SCRIPT ERROR; validator 0 errors; import clean.
- [ ] P1-11: validator split under 1000 lines; covers abilities, ai_profiles, events, heroes, maps, relics, weather + reachability + negative-fixture tests.
- [ ] P2-06: repeatable headless benchmarks (2/4/8 players, max units/buildings, tick time, frame time, memory, snapshot bytes) with published baseline.
- [ ] P2-07: screenshot/visual harness + icon/model coverage tests; manual checklist executed.
- [ ] Docs truth reset: README, GAME_DESIGN, TECHNICAL_DESIGN, NETWORKING, TESTING, HUD, CODEBASE_MAP, ADRs (0006 accepted, territory/hero/audio ADRs) match behavior; no stale Campfire/34-building claims.
- [ ] No print/TODO/FIXME/HACK; new scripts ≤ 1000 lines; `LEGACY_LARGE_SCRIPTS` truthful.

## Execution waves

- **Wave 1 (in flight at snapshot):** UI-POLISH, FOW-VISION, HERO-CAM, BALANCE, CURSOR, POPULATION, BUILDING-ANIM.
- **User-request add-ons (22:45–22:55):** IDLE-SELECT (idle-worker key `.` + control groups Ctrl+1..5 + select-all-army F2/Ctrl+A, P1-07 subset); UI-POLISH addendum (vertical resource column beside minimap with hover tooltips: production rate + worker counts; idle-worker button/count); BUILDING-ANIM relaunched with name-convention + decorator strategy.
- **Wave 2 (launched 22:35):** TERRITORY (P0-04 world/domain + tests; HUD wiring deferred), SKIRMISH-NET (P0-05 server core: room simulation, protocol, lobby registry, ENet test), AUDIO-MUSIC (music/ambience/SFX inside audio service), VALIDATOR-PERF (P1-11 + P2-06 + P2-07).
- **Wave 3 (after world file frees):** COMBAT-TACTICS (P1-01) + HERO-ABILITIES (P1-03, after combat), COMMAND-LAYER (P0-03/P1-02/P1-07), WORKER-TASKS (P1-06), AI-DIFFICULTY (P1-05).
- **Wave 4 (after UI-POLISH lands menus/HUD):** onboarding/help overlay + key rebinding + accessibility, HUD wiring for territory/hero/queue/difficulty, offline roster setup UI (contract §5), skirmish network client + lobby UI (contract §4/§6 client), result stats/resign/countdown (P1-08).
- **Wave 5:** full-suite stabilisation, docs truth reset, visual re-shoot, performance baseline, validator, dedicated export, final Turkish report.
