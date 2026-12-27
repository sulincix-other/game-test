# Bannerfall — Project Readiness Scorecard (100-point, expanded rubric)

> Lead evaluation requested by the user: "Evaluate the game overall. Determine what needs to be
> done until it gets 100 out of 100 and do it. Continue until the project is complete." Then:
> "Continue by adding more criteria — add categories like visuals, menu ease of use and
> conventionality." This file is the rolling rubric, current score, criteria checklists and gap
> plan. Update after every verified wave.

## Method

- **Revision 3 (2026-12-27 23:40):** expanded 18 weighted categories (sum 100, ~90 criteria). Snapshot after verified landings: BALANCE (`2639d36`/`94a7107`), CURSOR (`3c5c748`), POPULATION (`a338adb`), VALIDATOR-PERF (`cb22489`), IDLE-SELECT (`019002d`), BUILDING-ANIM (`2690660`), AUDIO-MUSIC (`2f7e770`), TERRITORY (`1cccc74`), FOW-VISION (`bb63a93`), GRASS-REMOVE (`d92d1f4`).
- Scores rise only when evidence is in the repo and verified by the lead (tests, validator, screenshots, E2E logs, measurements). In-flight agent work is listed as projected.
- In flight at snapshot: UI-POLISH (theme/copy/resource column+tooltips/idle button/house glyph/menu music + HUD layout: remove top ResourceBar, remove top-left title/map box, top-right Menu+chat, AoE2 zones), HERO-CAM (GTA camera + ranged attack), SKIRMISH-NET (room sim/protocol/lobby registry), AOE2-VISUAL (AoE2 tree sizes + map layout + env handoff), ENV-AOE2 (ground/environment AoE2 reference in Bannerfall style), COMBAT-TACTICS (P1-01 combat wiring).
- Process: after every verified work item this file is re-scored and `docs/NEXT_TODO.md` is regenerated (user request).

## Score at snapshot: 58 / 100 (projected ~68 after active wave lands)

| # | Category | Weight | Score | Wtd | Snapshot evidence |
|---|---|---|---|---|---|
| 1 | Economy & gathering depth | 6 | 78 | 4.68 | Wood/stone/gold/food (+iron/mana), finite nodes, farms/fields, sheep, fishing, trade, 7 worker specs, passive gold/food income, Town Center drop-off, rolling gather stats pending. Missing: repair/cancel refunds, depletion recovery. |
| 2 | Construction, production & population | 6 | 76 | 4.56 | Ghost placement, terrain/overlap/shore checks, prerequisite enforcement, staged construction, queues, rally + delivery, House (+10 pop, in flight), 36 buildings. Missing: repair, cancel+refund, cancel-train. |
| 3 | Combat system depth | 6 | 52 | 3.12 | Combat works (stances, auto-retaliation, priest conversion, naval) but world damage is flat `_apply_damage_to_entity`; `DamageMatrix`/`CounterRules`/`MoraleRules`/`SiegeRules`/`AmphibiousRules` exist+tested, **unwired** (grep world = 0). |
| 4 | Hero action & RPG | 6 | 55 | 3.30 | Nation hero spawns in skirmish, respawn, third-person GTA camera (in flight), ranged attack + aim UI (in flight), hero HP raised. Missing: XP/levels (`HeroRpgService`), abilities (`AbilityService`), relics — all unwired; hero HUD ability panel absent. |
| 5 | Command & control | 6 | 50 | 3.00 | Move/attack/gather/build/rally/stances/stop/focus live. In flight: idle-worker key, Ctrl+1..5 groups, select-all-army (P1-07 subset), control-group helper, `OrderQueue`/`OrderRules`/`FormationRules` pure modules. Missing: attack-move (`R`), Shift order queue, patrol, formations, under-attack alerts, double-click type select. |
| 6 | AI opponent quality | 8 | 66 | 5.28 | Intent-only AI reaches Feudal/Castle/Imperial; balance loop 5/5 finishes 10–14 min, 0 composite outliers (BALANCE `2639d36`), TC-heart + stalled-attack fixes, 5 profiles + planner/threat/counter helpers. Missing: difficulty selection UI, field tending, counter-composition use, site contest, repair/cancel, sea-map naval AI. |
| 7 | Objectives, match flow & victory | 6 | 35 | 2.10 | Only win = destroy enemy Town Center. TERRITORY in flight (capture sites, score, timer, sudden death, result reasons). Missing: HUD site/timer/score panel, countdown, resign, result stats, clean rematch stats. |
| 8 | Content breadth & identity | 6 | 84 | 5.04 | 68 units, 36 buildings, 4 ages, 20 techs, 4 nations with uniques, 7 hero defs, 9 abilities, 8 relics, 5 map archetypes + 5 size presets, weather/events, 5 AI profiles, 7 worker specs. Strong breadth; depth wiring is categories 3/4/7. |
| 9 | RTS multiplayer | 10 | 30 | 3.00 | World roster/teams layer + seeded multi-spawn maps landed (`test_multiplayer_world` 7/7). SKIRMISH-NET in flight (skirmish room simulation, command intents, snapshots, lobby registry). Missing: lobby UI, skirmish network client scene, reconnect/chat E2E for RTS, interest management. |
| 10 | Dedicated server & online duel rooms | 5 | 72 | 3.60 | Headless multi-room 1v1 duel rooms: lobby/ready/rematch, 60 s reconnect grace + AI takeover, chat relay, server browser, ENet tests. Missing: export presets, skirmish rooms wired to server (in flight), load/latency tooling. |
| 11 | Visual quality & art direction | 6 | 78 | 4.68 | Atmosphere 7–8/10 review, golden-hour lighting, contact shadows, biome ground, ponds/ocean, 5 archetype visuals, black void edge, worker work animations, 36 procedural models. In flight: FOW ghosts/pure black, ambient building animations, hero GTA camera. |
| 12 | UI visual design & readability | 5 | 68 | 3.40 | Icon-first HUD, 3D icon cache, contextual panels, readable colours. In flight: shared `BannerfallTheme`, premium font/colour hierarchy, English-only copy, no-ellipsis wrapping, resource column beside minimap + hover tooltips, idle button. |
| 13 | Menu usability & conventionality | 5 | 62 | 3.10 | Main menu → Nation Select / Game Setup (size/seed/archetype) → Map Select → match; pause menu; Settings in menu + pause; tooltips exist; Esc cancel. Missing: key rebinding, hotkey labels on buttons/tooltips, help access from pause, keyboard/gamepad focus pass, fewer clicks to rematch, consistent Back behaviour audit. |
| 14 | Onboarding & help | 3 | 25 | 0.75 | Objective label and contextual hints only. No help/codex overlay, no controls reference in-match, no first-match hint cards, no counter/age explainer. |
| 15 | Audio & feedback | 3 | 40 | 1.20 | Synthesized SFX cues + Master/Music/SFX buses + settings sliders. AUDIO-MUSIC in flight (procedural music states, ambience, stings, SFX coverage). |
| 16 | Accessibility & settings | 3 | 50 | 1.50 | Settings persist 14 keys (display, camera, audio, HUD, match rules); controls list. Missing: rebinding capture, UI scale/text size, colorblind shape coding, reduced-motion/camera shake options, subtitle/toast duration options. |
| 17 | Engineering quality | 6 | 72 | 4.32 | 254+ scripts, 183+ `.tres`, 195+ suites, content validator (being split/expanded), hygiene suite, ADRs, per-slice integration docs, deterministic balance loop. Missing: full suite 100% green, perf benchmarks (in flight), dedicated export smoke, stale docs. |
| 18 | Release readiness | 4 | 45 | 1.80 | Game runs from main scene, CLI flags, dedicated server launch script, no external assets/licensing risk, `--import` clean. Missing: export presets (Linux/Windows), packaged build smoke, version string, crash/log polish, cross-platform notes, final README. |
| | **Total** | **100** | | **58.4** | |

## Criteria checklists (the "more criteria" layer)

`[x]` = verified in repo by lead; `[~]` = implemented but in-flight/unverified; `[ ]` = missing.

### 1. Economy & gathering depth (weight 6)
- [x] Four core resources (wood/stone/gold/food) + extended iron/mana with server-owned wallet
- [x] Multiple sources per resource: trees, stone/gold nodes, berries, sheep, deer/boar, fishing, farms, fields, passive building income, trade gold
- [x] Worker specializations (7) with real trade-offs and atomic fees
- [x] Drop-off validation, carrying display, delivery feedback
- [~] Rolling gather-rate + worker-per-resource summary API/HUD (UI-POLISH addendum in flight)
- [ ] Worker repair, cancel construction/training with refund-once
- [ ] Depleted node auto-retarget / idle feedback
### 2. Construction, production & population (weight 6)
- [x] Ghost preview with validity, overlap/terrain/shore checks, rotation, drag walls
- [x] Server-validated costs, prerequisites, age locks, build limits
- [x] Staged construction, worker build progress, completion feedback
- [x] Production queues, rally points, worker delivery, population cap/used
- [x] Population building `building.house` (+10 pop, 40 wood, model/registry/age/AI hook) verified (`a338adb`, 21/21; 2D HUD glyph pending UI-POLISH)
- [ ] Cancel construction/queue item with non-exploitable refund; repair
### 3. Combat system depth (weight 6)
- [x] Stances (aggressive/defend/hold/patrol), auto-retaliation, optional auto-attack, fog-aware targeting
- [x] Priest conversion, healing/support, naval combat, tower fire, wall placement
- [ ] Damage types × armor classes via `DamageMatrix` in world (counter triangle: spear>cavalry, archer>light, crossbow>armor, siege>buildings)
- [ ] Morale rout/recover, siege wall breach state, amphibious ford landing wired
- [ ] Combat feedback for every damage/death/breach/ability event; kill/loss stats
### 4. Hero action & RPG (weight 6)
- [x] One nation hero per player in skirmish, respawn timer, hero HP tuned (~5×)
- [x] Third-person hero camera (GTA-style elevated follow in flight), WASD + mouse look, sprint
- [~] Ranged hero attack: data-driven projectile profiles, aim state, reticle, cooldown, hit/miss feedback (HERO-CAM in flight)
- [ ] Hero XP/levels (`HeroRpgService`), ability casting (`AbilityService`) with range/cooldown validation and HUD ability slots
- [ ] Relic effects wired in live skirmish; hero stats/level visible in HUD
### 5. Command & control (weight 6)
- [x] Click/box/Shift-add selection, double-click same-type, focus selection, stop
- [x] Idle-worker key (`.`, Shift+`.` all), Ctrl+1..5 groups (assign/append/recall/prune/double-tap focus/additive), select-all-army (F2/Ctrl+A) verified (`019002d`, 23/23; local client state)
- [ ] Attack-move (`R`) with acquire/leash/resume/arrive
- [ ] Shift-queued orders with visible, cancellable queue strip
- [ ] Patrol command, formations (line/column/wedge/loose) on group moves
- [ ] Under-attack minimap ping + cue (rate-limited); idle/selection pruning
### 6. AI opponent quality (weight 8)
- [x] Intent-only AI (no privileged state), legal prerequisites, ages Feudal/Castle/Imperial reachable
- [x] 5 AI profiles + planner/threat/counter helpers, multi-player AI controllers
- [x] 5/5 balance scenarios finish 10–14 min on 64×58 Test Valley, 0 composite outliers, deterministic repeat (BALANCE)
- [ ] Difficulty/profile selection in setup persisted to `MatchSetupState` with labelled parameters
- [ ] AI builds field/farm when food warrants; uses counter composition; defends/retreats; uses repair/cancel
- [ ] AI contests capture sites; sea-map naval transport or documented map gating
### 7. Objectives, match flow & victory (weight 6)
- [x] Territory capture sites (radius/rate/contest/decay/owner), score+gold trickle, time limit, sudden death, result reasons verified (`1cccc74`, 26 new tests)
- [x] Town Center destruction victory, server-only result, single `match_ended`
- [ ] HUD site/timer/score panel; result overlay shows reason + stats
- [ ] Countdown phase blocking commands; resign/surrender; result stats (duration, gathered, trained, lost, sites)
- [ ] Clean rematch reset of world/AI/sites + return to menu
### 8. Content breadth & identity (weight 6)
- [x] 68 units, 36 buildings, 4 ages, 20 technologies, 4 nations with unique buildings/units
- [x] 7 hero definitions, 9 abilities, 8 relics, 7 worker specs, 5 AI profiles, 9 weather/seasons, 5 map events
- [x] 5 map archetypes (mainland/ponds/island/sea/oasis) + 5 size presets + seeds; procedural previews
- [x] Validator coverage + reachability for abilities/heroes/relics/maps/weather/events/AI profiles/territory verified (`cb22489`, validator 0 errors)
- [ ] Sea/island maps verified playable end-to-end (AI crossing); every shared item reachable
### 9. RTS multiplayer (weight 10)
- [x] Multi-player roster/teams world layer (2–8 slots, team modes, allied vision, shared victory) + multi-spawn seeded maps
- [~] `SkirmishRoomSimulation`: validated command intents, request-id dedupe, rate limits, snapshots, reliable events, AI takeover, pause/reconnect (SKIRMISH-NET in flight)
- [ ] Lobby UI (up to 8 slots, host controls: size/seed/players/teams/AI/nations) + server browser room summary
- [ ] Skirmish network client scene (join/resume, interpolation, local-player HUD, fog-respecting snapshots)
- [ ] 2–4 player E2E ENet test, forged/duplicate command rejection matrix, reconnect + chat E2E for RTS rooms
- [ ] Interest management / snapshot budget; dedicated server export preset

### 10. Dedicated server & online duel rooms (weight 5)
- [x] Headless multi-room dedicated server, room codes, server browser
- [x] 1v1 duel rooms: lobby, ready-up, rematch, 60 s reconnect grace + token resume, AI takeover, forfeit
- [x] Server-relayed lobby/duel chat (ALL/TEAM, rate-limited, sanitized, history resync)
- [x] ENet multi-process tests for dedicated server, reconnect, chat
- [ ] Skirmish rooms routed on the same server (SKIRMISH-NET in flight); export preset + launch docs
### 11. Visual quality & art direction (weight 6)
- [x] Low-poly medieval fantasy identity, readable silhouettes, team colours, 36 distinct structures, weapon/tool rigs
- [x] Golden-hour lighting, shadows + contact shadows, fog/haze, biome ground, pond/lake/ocean water with foam/reeds/puddles
- [x] Map edge pure-black void; scenery LOD + visibility culling; 5 archetype look variations
- [x] Fog of war presentation: units hidden, buildings frozen last-seen ghosts, explored veil vs pure-black shroud, scenery hidden verified (`bb63a93`, 34/34, 9 shots)
- [x] Ambient animation for every constructed building verified (`2690660`, 18/18; name-pattern classifier + spec + neutral decorators, rests unfinished/hidden/culled)
- [x] Worker work animations (chop/mine/forage/farm/build/carry) + unit variation
- [ ] Final combined visual re-shoot ≥ 9/10 every category (after fog + building animations + UI theme)
- [~] AoE2-referenced tree proportions/woodlines/map layout + ground/environment pass preserving Bannerfall's low-poly golden-hour style (AOE2-VISUAL + ENV in flight)
### 12. UI visual design & readability (weight 5)
- [x] Icon-first command menu, 57 3D icon thumbnails, contextual panels, minimap, tooltips with costs/locks
- [~] Shared theme + premium font/colour hierarchy, English-only copy, zero `...` truncation, full wrapped text (UI-POLISH in flight)
- [~] Vertical resource column beside minimap with hover tooltip (production rate + worker counts), idle-worker button (UI-POLISH addendum)
- [ ] Consistent typography scale (titles/body/labels/numerals), contrast check on all panels at 1600×900 + 1280×720
- [ ] Every panel readable at a glance; no overlapping/underlapping widgets in real-mouse probes
- [~] New HUD layout: remove duplicated top ResourceBar, remove top-left game-name/map box, add top-right Menu button + chat input, AoE2 expected-zone HUD with vertical resource column above minimap (UI-POLISH in flight)
### 13. Menu usability & conventionality (weight 5)
- [x] Conventional RTS entry flow: Main Menu (Skirmish / Online Rooms / Settings / Quit) → Nation Select + Game Setup (size/seed/archetype/players) → Match
- [x] Standard RTS mouse/keyboard conventions: LMB select/box, RMB contextual order, WASD/arrows/edge pan, wheel zoom, Q/E rotate, B build, Esc cancel, X stop, V stance, H toggle HUD, Space/F focus
- [x] Settings reachable from main menu and pause menu; audio sliders live; pause resume/restart/main menu
- [x] 1..5 groups, Ctrl+1..5 assign, double-tap focus, `.` idle worker, F2/Ctrl+A all army verified (`019002d`)
- [ ] Menu UX audit: every menu ≤ 2 clicks to core action, Esc/Back consistent on every screen, default focus visible, keyboard-only navigation works
- [ ] Hotkey labels shown on buttons/tooltips and in Settings controls; rebinding capture with conflict detection/reset
- [ ] Rematch/return-to-menu in one click; no dead-end screens; confirm dialogs only where destructive
### 14. Onboarding & help (weight 3)
- [ ] Help/codex overlay (controls, economy, ages, counters, objective) reachable from main menu, pause, first-match hint
- [ ] First-match hint cards for core loop (select workers → gather → build → train → destroy enemy TC / capture sites)
- [ ] Data-driven tooltips for units/buildings/techs/abilities explain what and why, not just costs
- [x] Explicit match objective label + contextual rejection feedback (e.g. "Requires Barracks.", "Cannot build outside the valley.")
### 15. Audio & feedback (weight 3)
- [x] Synthesized SFX cue service wired to match events; Master/Music/SFX buses created + volume sliders + mute at 0
- [x] Procedural music: menu theme (30s), calm/combat (20s crossfade), victory/defeat/age/research stings verified (`2f7e770`, 29/29; menu hookup routed to UI-POLISH)
- [x] Ambience beds (wind/birds/water/campfire) + 9 new cues (32 total 1:1) verified (`2f7e770`)
- [ ] No clipping/clicking in loops; audio stops/ducks on pause/result/menu; settings respected live
### 16. Accessibility & settings (weight 3)
- [x] Persistent settings: display, vsync, camera pan/edge/zoom/rotate, HUD toggles, audio master/music/sfx, match rules
- [x] Controls reference list in Settings (from InputMap)
- [ ] Key rebinding capture with conflict detection + reset defaults (persisted)
- [ ] UI scale / text size option with layout tests at scale presets
- [ ] Colorblind-safe team/selection/validity cues beyond colour (shapes/patterns)
- [ ] Reduced camera shake / toast duration options; accessible tooltip timing
### 17. Engineering quality (weight 6)
- [x] Typed GDScript, server-authority patterns, data-driven `.tres` content, procedural self-authored assets, no addons
- [x] 195+ headless suites (unit/integration/multiplayer), hygiene suite, content validator, ADRs + integration docs per slice
- [x] Deterministic balance loop + report; multi-process ENet tests for dedicated server/chat/reconnect
- [x] Validator split (<1000 ln) + coverage for all data folders + reachability + negative fixtures verified (`cb22489`)
- [x] Performance benchmarks with published baseline verified (`cb22489`) — 2p passes; 4p/8p tick + snapshot budgets FAIL → perf follow-up
- [ ] Full suite 100% green (0 FAIL, 0 SCRIPT ERROR, no leak warnings), hygiene last
- [ ] Docs truth reset (README, GAME_DESIGN, TECHNICAL_DESIGN, NETWORKING, TESTING, HUD, CODEBASE_MAP)
### 18. Release readiness (weight 4)
- [x] Main scene boots clean headless; `--skirmish`/`--gallery` flags; dedicated server launch script; license/credits doc
- [ ] Export presets for Linux (+Windows) client and headless dedicated server; `tools/export_*.sh`
- [ ] Packaged build smoke (menu boot, skirmish boot, dedicated server room) + version/build stamp
- [ ] Final README quick-start verified from a clean checkout; cross-platform notes; known-limitations list

## Execution waves & status (rev 3)

See `docs/NEXT_TODO.md` for the regenerated, prioritized to-do list. Summary:

- **Verified & committed:** BALANCE (`2639d36`,`94a7107`), CURSOR (`3c5c748`), POPULATION (`a338adb`), VALIDATOR-PERF (`cb22489`), IDLE-SELECT (`019002d`), BUILDING-ANIM (`2690660`), AUDIO-MUSIC (`2f7e770`), TERRITORY (`1cccc74`), FOW-VISION (`bb63a93`), GRASS-REMOVE (`d92d1f4`).
- **In flight (wave 1/2 tail):** UI-POLISH (incl. newest HUD layout: top ResourceBar removed, top-left title/map removed, top-right Menu + chat, AoE2 UI zones; plus resource column tooltips, idle button, house glyph, menu music, stale HUD test fixes), HERO-CAM, SKIRMISH-NET (fixing reconnect-flow regression + hygiene size budget).
- **In flight (AoE2 visual wave):** AOE2-VISUAL (tree sizes + map layout + env handoff), ENV-AOE2 (ground/environment AoE2 reference preserving style).
- **In flight (wave 3 start):** COMBAT-TACTICS (P1-01, sole writer of `skirmish_world.gd`).
- **Next waves (queued, dependent on free writers):** AI-DIFFICULTY (P1-05), COMMAND-LAYER (attack-move/queue/patrol/formations/alerts), WORKER-TASKS (repair/cancel/refund/retarget), HERO-ABILITIES/RELICS, wave-4 UI wiring (territory/timer/score HUD, result overlay stats, countdown/resign/rematch, difficulty UI, hero panel, queue strip), SKIRMISH-NET client + lobby UI + E2E + interest mgmt, offline roster setup UI, onboarding/help + rebinding + accessibility, perf budget fixes, release presets/packaged smoke, full-suite green + docs truth reset + final visual re-shoot + final report.
