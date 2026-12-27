# Bannerfall — Project Readiness Scorecard (100-point, expanded rubric)

> Lead evaluation requested by the user: "Evaluate the game overall. Determine what needs to be
> done until it gets 100 out of 100 and do it. Continue until the project is complete." Then:
> "Continue by adding more criteria — add categories like visuals, menu ease of use and
> conventionality." This file is the rolling rubric, current score, criteria checklists and gap
> plan. Update after every verified wave.

## Method

- **Revision 13 (2026-12-28 08:00):** 18 weighted categories (sum 100, ~90 criteria). Verified since rev 12: HERO-CAM hero horse animation `f98effc` (HeroMountAnimator 491 ln + pivotized HeroMountPresenter 399 ln: displacement gait walk/trot/canter/gallop with diagonal pairs + gallop hind-pair lag, idle breath/head bob/tail sway/ear twitch, turn lean, mount/dismount transitions, rider grip; pause hook wired; 6 unit + 3 integration tests, 66/66 hero batch, shots `/tmp/opencode/hero_mount_anim/`, doc; clean HEAD import 0 err; hero-mount integration tests pending COMBAT world hooks `request_hero_toggle_mount`/`is_hero_mounted`/`get_hero_recall_cost`/`request_hero_skill`). In flight: COMBAT-TACTICS mega slice + wild animals + fishing + building pass-through + wood stack radius; MAP-FINISH (fish, 1x1 trees/wood, single gold/stone, bounds/edge, river fix); ENV-AOE2 edge flush done pending commit; WORLD-HEALTHBARS; MAP-VERIFY/MAP-DOCS.
- **Revision 12 (2026-12-28 07:30):** 18 weighted categories (sum 100, ~90 criteria). Verified since rev 11: FOG-EXPLORATION `5566f16` (AoE2 explored semantics: static scenery + neutral static resources visible dimmed in EXPLORED, hidden only UNEXPLORED; enemy units/live animals visible-only; hostile building ghosts kept; instant visibility/UV refresh; explored-aware culling filter in match; 13/13 + 5/5 + 4/4 fog tests, 18/18 culling, 74/74 batch incl. stale fog-world fixture fix; 5 groups of 1600x900 shots `/tmp/opencode/fog_exploration/`; doc). Deferred to COMBAT/MAP commit: FOG exploration integration tests relying on `resolve_reachable_destination`/map features quadrants; live-animal explored-click guard in input/selection (snippet sent to COMBAT); map edge flush tests (ENV done, waits MAP bounds); validator test_valley river endpoint fix (MAP-FINISH).
- **Revision 11 (2026-12-28 07:00):** 18 weighted categories (sum 100, ~90 criteria). Verified since rev 10: BUILDING-SHAKE wild animal animation `c4e1b8c` (WildAnimalAnimator 726 ln + WildAnimalTracker 533 ln: deer graze/walk/alert/flee/flee-burst, boar idle/charge/attack/return/death, limb/head/tail pivots in deer/boar models preserving mesh counts; 18/18 new tests, 54/54 anim batch, 56 frame captures, doc; clean HEAD import 0 err + 30/31 tests, 1 pending COMBAT attack-pulse API). In flight: COMBAT-TACTICS (mega slice + AoE2 deer/boar behavior + fishing + building collision pass-through + wood stack blocking), FOG-EXPLORATION (explored scenery/resources + move beyond vision), MAP-FINISH (fish/1x1 trees/edge flush/single gold+stone/wood stack 1x1), ENV-AOE2 edge flush, HERO-CAM horse animation, MAP-VERIFY/MAP-DOCS.
- **Revision 10 (2026-12-28 05:50):** 18 weighted categories (sum 100, ~90 criteria). Verified since rev 9: ONBOARDING-HELP `770e104` + fixes `b294174` (data-driven 8-section Help/Codex overlay with search/InputMap/abilities/economy/ages/counters/terrain/victory, main menu + pause Help buttons, in-match F1 toggle_help, first-match hint cards with separate onboarding.cfg + reduced-motion; 57/57 tests incl. regression, 21 shots, doc) + accessibility HUD toast duration/cue glyphs + `test_accessibility_options` committed (HEAD 36/37 onboarding tests; 1 pending COMBAT counter matrix data x1.50). In flight: COMBAT-TACTICS mega slice + fishing verification, MAP-FINISH core + 1x1 trees + fish shoals in seas/lakes, MAP-VERIFY fish test update, MAP-DOCS. New request routed: fish in seas/lakes caught by fishing boats.
- **Revision 9 (2026-12-28 05:25):** 18 weighted categories (sum 100, ~90 criteria). Verified since rev 8: ACCESSIBILITY-SETTINGS core slice `c1d9716` (6 new persisted keys → 21 total: ui_scale/text_size/colorblind_mode/reduced_motion/hud_toast_seconds/tooltip_delay_seconds; KeyBindingService 39 actions + conflict/swap/reset + user://keybinds.cfg; Controls tab rebind/capture UI; AccessibilityPalette 5 modes; BannerfallTheme live text scaling; camera reduced-motion snap; 93/93 tests incl. layout matrix, hygiene 4/4, 12 shots; clean HEAD 50/50 core). Pending with ONBOARDING HUD commit: skirmish_hud toast duration/cue glyphs/reduced-motion + test_accessibility_options. In flight: ONBOARDING-HELP, COMBAT-TACTICS, MAP-FINISH/MAP-VERIFY/MAP-DOCS.
- **Revision 8 (2026-12-28 05:05):** 18 weighted categories (sum 100, ~90 criteria). Verified since rev 7: BUILDING-SHAKE `5baee57` (building hit recoil removed; construction growth squash + completion scale pop removed, staged scaffold/shell construction visuals kept at full scale; cavalry quadruped diagonal-pair gait + rider grip + speed-synced stride + blocked-idle + attack-approach + limb pivots on all character factories; 61/61 animation/recoil/walk tests; clean HEAD 39/39 animation tests + import 0 errors; docs/shots). In flight: COMBAT-TACTICS mega slice, MAP-FINISH core + tree 1×1 sizing, MAP-VERIFY, MAP-DOCS, ONBOARDING-HELP, ACCESSIBILITY-SETTINGS; validator currently failing due ONBOARDING `SHARED_ABILITY_FILES` registry-name clash (notified), hygiene line budgets on onboarding/settings files (notified).
- **Revision 7 (2026-12-28 04:40):** 18 weighted categories (sum 100, ~90 criteria). Verified landings since rev 6: TERRAIN-FEATURES `5173284` (mountains/hills data+pure math+visuals+12 tests+shots), UI-POLISH complete `cb392da` (HUD cleanup, enemy log filter, TC paid recall tab, RTS hero skill tab+icons, theme/copy/map-select/starting-age UI; 50/50 HEAD UI unit tests) + minimap/preview terrain `c6eda0c` (6 tests), HERO-CAM `6b8e692` (GTA camera/cutout fix, ranged UI, hint chip removed, recall notice, hero-mode skill keys/bar/mount presenter/VFX; 90/89 tests, 3 tests pending COMBAT world hooks). In flight: COMBAT-TACTICS mega slice (combat wiring/balance/walls/gates/grid/square collision/livestock/sheep split/hero recall world/starting age world/hero hooks/natural obstacles/unit reachability), BUILDING-SHAKE (hit recoil + construction growth removal + walk animations), MAP-FINISH core + tree 1×1 sizing, MAP-VERIFY, MAP-DOCS. Hygiene pending owner trims (`skirmish_input_controller` 1044, `resource_node_entity` 1010, `map_resource_layout` 1002, `procedural_animator` 1049).
- **Revision 6 (2026-12-28 03:20):** 18 weighted categories (sum 100, ~90 criteria). Verified landings since rev 5: visibility/detail-LOD fix + 60 m zoom ranges (`4bae4cb`, HEAD import clean, 48 + 27 tests green), ENV ground/water/backdrop slice (`f660d11`, 27/27), HERO-SKILLS service/rules/data/validator slice (`22f1010` + test guard, 35/35 skill + 42/42 ability/validator, content validator PASSED 16 abilities, HEAD 29/29). In flight: COMBAT-TACTICS (combat wiring/balance/walls/gates/grid/square collision/livestock + paid hero recall/starting age/hero hooks/natural obstacles/unit reachability pathfinding), TERRAIN-FEATURES (mountains/elevations), BUILDING-SHAKE (hit recoil uncommitted + construction growth removal + walk animations), UI-POLISH (HUD cleanups/log filter/recall + hero skill tiles), HERO-CAM (recall notice + hero-mode skills/mount visual/VFX), MAP-FINISH (relaunch replacing cancelled MAP-RECOVERY; uncommitted AoE2 map pass + mountains placement).
- **Revision 5 (2026-12-28 02:45):** 18 weighted categories (sum 100, ~90 criteria). Snapshot after verified landings since rev 4: CAMERA-ZOOM (`a19b60d`), AI-HERO (`8079c85`), STARTING-AGE sim/settings slice (`37c9bb8`), chore reconnect test/uids (`6a705cf`). In-flight reports pending lead commit: BUILDING-SHAKE hit-recoil + construction-growth removal + walk-anim fix, ENV-AOE2 env pass + tree-ring removal + zoom range raise, UI-POLISH (HUD layout/theme/map-select/upgrade tiles/bottom-right button removal/enemy-log filter/hero recall + hero skill tiles), HERO-CAM (camera/ranged UI/no hint chip/recall notice/hero skill bar/mount visual/VFX), HERO-SKILLS (Warhorse/Mend/Retinue/4 nation skills service+rules+data), COMBAT-TACTICS (P1-01 combat wiring, AoE2 balance, walls/gates/upgrade options, tile-grid + square collision, livestock control, paid TC hero recall world, starting-age world hooks, hero-skill world hooks, natural obstacles, sheep slaughter/carry split), MAP-RECOVERY (AoE2 map layout/biome/resource scarcity).
- Scores rise only when evidence is in the repo and verified by the lead (tests, validator, screenshots, E2E logs, measurements). In-flight agent work is listed as projected.
- In flight at snapshot: UI-POLISH (theme/copy, resource column+tooltips, idle button, house glyph, menu music, HUD layout: remove top ResourceBar + top-left title/map, top-right Menu+chat, AoE2 zones, map-select visuals, multi-option upgrade tiles), HERO-CAM (GTA camera + ranged attack), ENV-AOE2 (ground/environment AoE2 reference in Bannerfall style), MAP-RECOVERY (`ses_d46df984fffeZkpLPFmv1dsw8o`: AoE2 tree proportions, buildable space, biome tree density, resource scarcity, preview metadata), COMBAT-TACTICS (P1-01 combat wiring + AoE2-inspired age/stat/tech/building balance + wall rotation/siege-only + gate + stone-wall→tower upgrade options).
- Process: after every verified work item this file is re-scored and `docs/NEXT_TODO.md` is regenerated (user request). Standing rule: always report the FULL 18-category score table (weight, score, weighted points, total) and focus first on the lowest-scoring categories (currently cat 9 RTS multiplayer 38, cat 18 Release 45, cat 3 Combat 52, cat 7 Match flow 55, cat 14 Onboarding 55, cat 5 Command 62).

## Score at snapshot: 69.4 / 100 (Rev 13 — full 18-category table below; lowest-score categories are prioritized first per standing user rule)

| # | Category | Weight | Score | Wtd | Snapshot evidence |
|---|---|---|---|---|---|
| 1 | Economy & gathering depth | 6 | 78 | 4.68 | Wood/stone/gold/food (+iron/mana), finite nodes, farms/fields, sheep, fishing, trade, 7 worker specs, passive income, TC drop-off, idle-worker key verified. Rolling gather-rate + worker-count HUD in flight (UI-POLISH). Missing: repair/cancel refunds, depletion auto-retarget. |
| 2 | Construction, production & population | 6 | 82 | 4.92 | Ghost placement/terrain/prereq/staged build/queues/rally/delivery verified; **House** `building.house` (+10 pop, 40 wood, 145-mesh model, registry/age/AI hook) verified `a338adb` (21/21; 2D HUD glyph in flight). Missing: repair, cancel + refund. |
| 3 | Combat system depth | 6 | 52 | 3.12 | Combat works (stances, auto-retaliation, priest conversion, naval, towers, walls) but world damage is still flat until COMBAT-TACTICS P1-01 lands (DamageMatrix/CounterRules/MoraleRules/SiegeRules/AmphibiousRules wiring in tree, unverified). |
| 4 | Hero action & RPG | 6 | 70 | 4.20 | Hero spawn/respawn/HP tuned; GTA camera + ranged attack in flight (HERO-CAM). Missing: XP/levels (`HeroRpgService`), abilities (`AbilityService`), relics, hero HUD panel. | Rev 5: AI hero no longer rushes; paid Town Center recall + hero skill suite in flight. Rev 6: HERO-SKILLS authoritative service/rules/data verified `22f1010` (Warhorse mount, Mend Allies, Call Retinue, 4 nation skills); presentation/world-hook commits in flight. Rev 7: HERO-CAM presentation verified `6b8e692` (GTA camera/cutout fix/ranged aim UI/skill bar+mount presenter+VFX) + recall notice; world skill/recall hooks pending COMBAT commit, XP/relics still missing. Rev 13: hero warhorse full animation `f98effc`.
| 5 | Command & control | 6 | 62 | 3.72 | Move/attack/gather/build/rally/stances/stop/focus + **idle worker `.`/Shift+`.`, Ctrl+1..5 groups (assign/append/recall/prune/double-tap focus/additive), F2/Ctrl+A all army** verified `019002d` (23/23; local client state). Missing: attack-move (`R`), Shift queue + queue strip, patrol, formations, under-attack alerts. | Camera zoom verified `a19b60d` (max 60 m, start 32 m, 4 m step, pan 0.8–1.8×, far 400). Rev 7: RTS hero skill tab + TC recall tile + HUD cleanup `cb392da`.
| 6 | AI opponent quality | 8 | 70 | 5.60 | Intent-only AI reaches Feudal/Castle/Imperial; balance 5/5 finish 10–14 min, 0 outliers; TC-heart + stalled-attack fixes + House hook. Missing: difficulty selection, field/farm use, counter composition, defense/retreat, site contest (AI-DIFFICULTY pending). | AI hero defensive opening verified `8079c85` (8/8 tests).
| 7 | Objectives, match flow & victory | 6 | 55 | 3.30 | **Territory verified** `1cccc74`: 3 capture sites, radius/rate/contest/decay/owner, score+gold trickle, clock, time limit, sudden death, result reasons, single `_end_match` (73/73 batch). Opt-in via `get_territory_match_options()`. Missing: HUD site/timer/score panel, result overlay reason+stats, countdown, resign, rematch stats, AI contest. |
| 8 | Content breadth & identity | 6 | 89 | 5.34 | 68 units, **36 buildings (House verified)**, 4 ages, 20 techs, 4 nations, 7 heroes, 16 abilities (9 shared + 7 hero skills), 8 relics, 5 AI profiles, 9 weather, 5 events, 5 archetypes+5 presets, 3 capture sites; validator reachability covers all folders + AI plan. AoE2 balance + new archetypes in flight. Sea/island AI still unverified. | Rev 6: +7 hero skill abilities validated (0 errors). Rev 7: mountains/hills terrain features `5173284`.
| 9 | RTS multiplayer | 10 | 38 | 3.80 | World roster/teams + seeded multi-spawn (`test_multiplayer_world` 7/7); **SKIRMISH-NET core verified** `c16d453`: `SkirmishRoomSimulation` (command intents, request-id dedupe, rate limits, snapshots, reliable events, AI takeover, pause/reconnect), `SkirmishSnapshot` codec, `SkirmishRoomClient` headless endpoint, dedicated rooms up to 8 players with roster/chat/sanitizer helpers; lead-run 77/77 unit+reconnect suites green, agent-run 4 ENet scripts PASS. Missing: lobby UI, network match scene (join/resume, interpolation, fog-respecting snapshots), RTS reconnect E2E, interest management/snapshot budget (4.3 KB/3 seats > MTU). |
| 10 | Dedicated server & online duel rooms | 5 | 78 | 3.90 | Headless multi-room server: duel rooms (lobby/ready/rematch/60s reconnect grace/AI takeover/chat relay/browser) + **skirmish rooms routed on same server** (`c16d453`); reconnect-flow regression fixed (hero max_health 520 caps); helper split keeps bridge/registry/server ≤ 1000 lines. Missing: export preset + launch docs. |
| 11 | Visual quality & art direction | 6 | 98 | 5.88 | Golden-hour low-poly identity, 5 archetype looks, worker/building animations; **fog presentation verified** `bb63a93` (34/34, 9 shots); **ambient motion for all 36 buildings** verified `2690660` (18/18); **grass-tuft layers removed** `d92d1f4` (47/47). In flight: AoE2 tree proportions/woodlines/layout + buildable space + biome tree density + resource scarcity (MAP-RECOVERY), ground/environment AoE2 reference in Bannerfall style (ENV-AOE2). | Far-zoom viewability + ENV range raise in flight. Rev 6: ENV ground/water/backdrop slice `f660d11` + detail-LOD/90–110 m multi-mesh ranges `4bae4cb`; tree rings/resource clusters + mountains/hills pending commit. Rev 7: low-poly mountains/snow caps/hills/scree/crags `5173284`, minimap/preview terrain `c6eda0c`, mounted hero + skill VFX/camera `6b8e692`; ENV tree rings/resource clusters + walk anims pending commit. Rev 8: BUILDING-SHAKE `5baee57` — clean staged construction (no growth/pop artifacts), fixed cavalry/unit walking gait, no building hit shake. Rev 11: wild animal animations (deer/boar) verified `c4e1b8c`. Rev 12: AoE2 fog explored visibility (dim scenery/resources map-wide) `5566f16`. Rev 13: animated hero horse + wild animal animations.
| 12 | UI visual design & readability | 5 | 82 | 4.10 | Icon-first HUD, 57 3D thumbnails, contextual panels, minimap, tooltips. UI-POLISH in flight: English copy/no ellipsis/theme, vertical resource column + tooltips + idle button, house glyph, HUD layout (remove top ResourceBar + top-left title/map, top-right Menu + chat, AoE2 zones), map-select visuals, multi-option upgrade tiles. | Rev 7: UI-POLISH verified `cb392da` (HUD layout cleanup, resource column+tooltips, idle button, theme/copy, hero/recall tabs, icons, map-select visuals). Rev 12: explored fog readable map-wide + 5 shot groups.
| 13 | Menu usability & conventionality | 5 | 74 | 3.70 | Conventional entry flow, standard RTS controls, settings from menu+pause; **control-group/idle/all-army hotkeys verified** `019002d`; context cursor verified `3c5c748` (13/13). Missing: menu UX audit, hotkey labels/rebinding, one-click rematch, map-select visual pass (in flight). | Rev 7: map-select 2-col cards/preview/hero panel, Starting Age selector on Game Setup, nation-select summary, consistent theme/copy.
| 14 | Onboarding & help | 3 | 55 | 1.65 | Objective label + contextual rejection feedback only. Missing: help/codex overlay, first-match hints, richer tooltips. | Rev 10: ONBOARDING-HELP verified `770e104` (Help/Codex overlay 8 sections + search, main/pause Help, F1 toggle_help, first-match hints persisted separately, 57/57 + 21 shots).
| 15 | Audio & feedback | 3 | 72 | 2.16 | **AUDIO-MUSIC verified** `2f7e770` (29/29): procedural menu/calm/combat crossfade music, victory/defeat/age/research stings, wind/birds/water/fire ambience, 9 new cues (32 total 1:1), pause duck lifecycle, `MenuMusicController`. Pending: menu hookup (routed to UI-POLISH), listening pass, positional audio. |
| 16 | Accessibility & settings | 3 | 70 | 2.10 | 15 persisted settings keys, audio buses/sliders, controls reference. Missing: key rebinding, UI scale/text size, colorblind shapes, reduced motion/toast duration. | 15 persisted keys with starting_age_id sim verified `37c9bb8`; UI/world pending. Rev 7: Starting Age setting end-to-end UI verified (`cb392da` + `37c9bb8`); rebinding/UI scale/colorblind/motion missing. Rev 9: ACCESSIBILITY-SETTINGS core verified `c1d9716` (rebinding/scale/text/colorblind/motion/tooltip). Rev 10: HUD toast duration/cue glyphs + test_accessibility_options verified; follow-ups world palette cues/text_size coverage remain.
| 17 | Engineering quality | 6 | 90 | 5.40 | Typed GDScript, server authority, data-driven `.tres`, procedural assets; **validator split + coverage** verified `cb22489` (0 errors, 31/31); **perf benchmarks + baseline + screenshot harness** verified (2p passes; 4p/8p tick + snapshot budgets fail → perf follow-up); **networking suites green** `c16d453` (lead 77/77 unit/reconnect, relay smokes 6/6 green per agent; hygiene net files ≤ 1000). Suites added: territory 26, fog 34, audio 29, idle/groups 23, cursor 13, population 21, building-anim 18, rooms 23. Missing: full suite 100% green (stale `test_skirmish_match`, HUD fixture failures, hero-camera restore), docs truth reset, perf budget fixes, map tests after recovery. | Camera/AI-hero/starting-age tests landed. Rev 6: HEAD import clean + slice tests 29/29; hygiene still blocked by concurrent files (input controller 1044, resource_node 1010, animator one-liners) notified to owners. Rev 7: terrain pure math + 12 tests, UI 50/50 in clean HEAD, HERO-CAM 90/89; hygiene trims pending owners. Rev 8: 61/61 animation tests + clean HEAD 39/39; hygiene trims pending onboarding/settings + COMBAT files. Rev 9: accessibility suite 93/93 + hygiene 4/4 in working tree; clean HEAD 50/50. Rev 10: content validator PASSED 0 errors, hygiene 4/4; HEAD onboarding 36/37 (1 pending COMBAT counter matrix data). Rev 11: WildAnimal animator/tracker tests + clean HEAD import; pending COMBAT API commit fixes last HEAD test. Rev 12: 22 fog/culling tests + 4 exploration tests; HEAD integration pending COMBAT world/map commit. Rev 13: hero mount animator tests + clean HEAD import; pending COMBAT world hooks for integration tests.
| 18 | Release readiness | 4 | 45 | 1.80 | Main scene boots clean headless, CLI flags, dedicated server script, credits doc. Missing: export presets (templates 4.1.3 vs Godot 4.8), packaged build smoke, version stamp, clean-checkout README, cross-platform notes. |
| | **Total** | **100** | | **69.4** | |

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
- [x] HERO-CAM presentation verified `6b8e692`: GTA elevated rear camera + foliage cutout fix, ranged aim/reticle/status, bottom-centre hint chip removed, paid TC recall notice, hero-mode 1–4 skill keys/skill bar/mounted chip/horse model/skill VFX; hero skill service/rules/data `22f1010`; world hooks/XP/relics still pending/open
- [x] One nation hero per player in skirmish, hero HP tuned (~5×)
- [~] Paid Town Center hero recall replacing free 20s auto-respawn (COMBAT world + UI-POLISH TC Hero tab + HERO-CAM recall notice in flight)
- [x] Third-person hero camera (GTA-style elevated follow in flight), WASD + mouse look, sprint
- [~] Ranged hero attack: data-driven projectile profiles, aim state, reticle, cooldown, hit/miss feedback (HERO-CAM in flight, tests passed)
- [~] Hero skills: Warhorse mount/dismount, Mend Allies nearby heal, Call Retinue soldier escort, 4 nation-specific hero skills — HERO-SKILLS authoritative service/rules/data/validator verified `22f1010` (35/35, validator 16 abilities); COMBAT world hooks + HERO-CAM keys/overlay/mount/VFX + UI-POLISH HUD tiles pending commit
- [ ] Hero XP/levels (`HeroRpgService`), ability casting (`AbilityService`) with range/cooldown validation and HUD ability slots
- [ ] Relic effects wired in live skirmish; hero stats/level visible in HUD
### 5. Command & control (weight 6)
- [x] Click/box/Shift-add selection, double-click same-type, focus selection, stop
- [x] Idle-worker key (`.`, Shift+`.` all), Ctrl+1..5 groups (assign/append/recall/prune/double-tap focus/additive), select-all-army (F2/Ctrl+A) verified (`019002d`, 23/23; local client state)
- [x] RTS camera zoom range extended: max 60 m, start 32 m, 4 m zoom step, distance-scaled pan 0.8–1.8×, runtime far plane 400 (`a19b60d`, 14/14 camera tests)
- [ ] Attack-move (`R`) with acquire/leash/resume/arrive
- [ ] Shift-queued orders with visible, cancellable queue strip
- [ ] Patrol command, formations (line/column/wedge/loose) on group moves
- [ ] Under-attack minimap ping + cue (rate-limited); idle/selection pruning
### 6. AI opponent quality (weight 8)
- [x] Intent-only AI (no privileged state), legal prerequisites, ages Feudal/Castle/Imperial reachable
- [x] 5 AI profiles + planner/threat/counter helpers, multi-player AI controllers
- [x] 5/5 balance scenarios finish 10–14 min on 64×58 Test Valley, 0 composite outliers, deterministic repeat (BALANCE)
- [x] AI hero defensive opening: stays at base post, excluded from early/lone attack waves, joins only after 180s + Feudal + 3 escorts (escort leash 8 m), defends home threats (`8079c85`, `test_ai_hero_behavior` 8/8)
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
- [x] 7 hero definitions, 16 abilities (9 shared + 7 hero skills), 8 relics, 7 worker specs, 5 AI profiles, 9 weather/seasons, 5 map events
- [x] 5 map archetypes (mainland/ponds/island/sea/oasis) + 5 size presets + seeds; procedural previews
- [x] Validator coverage + reachability for abilities/heroes/relics/maps/weather/events/AI profiles/territory verified (`cb22489`, validator 0 errors)
- [ ] Sea/island maps verified playable end-to-end (AI crossing); every shared item reachable
### 9. RTS multiplayer (weight 10)
- [x] Multi-player roster/teams world layer (2–8 slots, team modes, allied vision, shared victory) + multi-spawn seeded maps
- [x] `SkirmishRoomSimulation` + `SkirmishSnapshot` + `SkirmishRoomClient`: validated command intents, request-id dedupe, rate limits, snapshots, reliable events, AI takeover, pause/reconnect verified (`c16d453`, lead 77/77 unit/reconnect)
- [ ] Lobby UI (up to 8 slots, host controls: size/seed/players/teams/AI/nations) + server browser room summary
- [ ] Skirmish network client scene (join/resume, interpolation, local-player HUD, fog-respecting snapshots)
- [ ] 2–4 player network match-scene E2E test, forged/duplicate command rejection matrix via real clients, RTS reconnect + chat E2E (headless room sim + skirmish ENet runner cover server side)
- [ ] Interest management / snapshot budget; dedicated server export preset

### 10. Dedicated server & online duel rooms (weight 5)
- [x] Headless multi-room dedicated server, room codes, server browser
- [x] 1v1 duel rooms: lobby, ready-up, rematch, 60 s reconnect grace + token resume, AI takeover, forfeit
- [x] Server-relayed lobby/duel chat (ALL/TEAM, rate-limited, sanitized, history resync)
- [x] ENet multi-process tests for dedicated server, reconnect, chat
- [x] Skirmish rooms routed on the same server up to 8 players with roster/chat/sanitizer helpers verified (`c16d453`; ENet skirmish room/duel/reconnect/chat scripts PASS per agent run)
- [ ] Export preset + launch docs
### 11. Visual quality & art direction (weight 6)
- [x] BUILDING-SHAKE verified `5baee57`: building under-attack shake removed; construction growth/pop removed (full-size staged scaffold/shell construction visual only); cavalry quadruped gait + rider grip + speed-synced stride + blocked-idle + attack-approach walking + limb pivots; shots `/tmp/opencode/building_shake/`, `construction_visual/`, `walk_anim/`
- [x] Mountains + hills terrain features verified `5173284` (slate peaks, snow caps ≥6 m, scree/crags, nav stripping, 12 shots) + minimap/preview drawing `c6eda0c`; hero mount presenter/skill VFX `6b8e692`; trees resize to 1×1 tile AoE2 scale in flight (MAP-FINISH)
- [x] Low-poly medieval fantasy identity, readable silhouettes, team colours, 36 distinct structures, weapon/tool rigs
- [x] Golden-hour lighting, shadows + contact shadows, fog/haze, biome ground, pond/lake/ocean water with foam/reeds/puddles
- [x] Map edge pure-black void; scenery LOD + visibility culling; 5 archetype look variations
- [x] Fog of war presentation: units hidden, buildings frozen last-seen ghosts, explored veil vs pure-black shroud, scenery hidden verified (`bb63a93`, 34/34, 9 shots)
- [x] Ambient animation for every constructed building verified (`2690660`, 18/18; name-pattern classifier + spec + neutral decorators, rests unfinished/hidden/culled)
- [x] Worker work animations (chop/mine/forage/farm/build/carry) + unit variation
- [ ] Final combined visual re-shoot ≥ 9/10 every category (after fog + building animations + UI theme)
- [~] AoE2-referenced tree proportions/woodlines/map layout + ground/environment pass preserving Bannerfall's low-poly golden-hour style (AOE2-VISUAL + ENV in flight)
### 12. UI visual design & readability (weight 5)
- [x] UI-POLISH verified `cb392da`: HUD cleanup (bottom-right buttons removed), resource column + tooltips + idle button, house glyph, menu music, HUD zones, map-select visuals (hero panel, layered preview, 2-col scroll cards), multi-option upgrade tiles, enemy log filter, TC recall tab, RTS hero skill tab, 9 icons, theme/copy hygiene
- [x] Icon-first command menu, 57 3D icon thumbnails, contextual panels, minimap, tooltips with costs/locks
- [~] Shared theme + premium font/colour hierarchy, English-only copy, zero `...` truncation, full wrapped text (UI-POLISH in flight)
- [~] Vertical resource column beside minimap with hover tooltip (production rate + worker counts), idle-worker button (UI-POLISH addendum)
- [ ] Consistent typography scale (titles/body/labels/numerals), contrast check on all panels at 1600×900 + 1280×720
- [ ] Every panel readable at a glance; no overlapping/underlapping widgets in real-mouse probes
- [~] New HUD layout: remove duplicated top ResourceBar, remove top-left game-name/map box, add top-right Menu button + chat input, AoE2 expected-zone HUD with vertical resource column above minimap (UI-POLISH in flight)
### 13. Menu usability & conventionality (weight 5)
- [x] Game Setup Starting Age selector (4 ages, persisted, summary) + nation-select read-only summary verified (`cb392da`); map select visuals/preview; Settings overlay stays runtime-only
- [x] Conventional RTS entry flow: Main Menu (Skirmish / Online Rooms / Settings / Quit) → Nation Select + Game Setup (size/seed/archetype/players) → Match
- [x] Standard RTS mouse/keyboard conventions: LMB select/box, RMB contextual order, WASD/arrows/edge pan, wheel zoom, Q/E rotate, B build, Esc cancel, X stop, V stance, H toggle HUD, Space/F focus
- [x] Settings reachable from main menu and pause menu; audio sliders live; pause resume/restart/main menu
- [x] 1..5 groups, Ctrl+1..5 assign, double-tap focus, `.` idle worker, F2/Ctrl+A all army verified (`019002d`)
- [ ] Menu UX audit: every menu ≤ 2 clicks to core action, Esc/Back consistent on every screen, default focus visible, keyboard-only navigation works
- [ ] Hotkey labels shown on buttons/tooltips and in Settings controls; rebinding capture with conflict detection/reset
- [ ] Rematch/return-to-menu in one click; no dead-end screens; confirm dialogs only where destructive
### 14. Onboarding & help (weight 3)
- [x] **ONBOARDING-HELP verified `770e104`/`b294174`**: data-driven 8-section Help/Codex overlay (start/controls/economy/ages/counters/heroes/map/victory) with search + InputMap controls + live abilities/ages; Help buttons in main menu + pause menu; in-match `toggle_help` (F1) with pause/close; first-match hint cards (`user://onboarding.cfg`, dismiss/advance, reduced-motion, non-blocking); 57/57 tests, 21 shots, doc
- [ ] **NEW (fish request): FISHING-SEAS-LAKES** — fish shoals in every sea/ocean and lake (fair home+contested counts scaling with players/size, shore-reachable, never river/land/mountain); fishing boat Dock placement/training/naval movement/gather/delivery verified on sea+lake+ponds; MAP-FINISH + COMBAT + MAP-VERIFY; tests/docs; update help/onboarding copy if fish counts mentioned.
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
- [x] **ACCESSIBILITY-SETTINGS core verified `c1d9716`**: persisted key rebinding with conflict/swap/reset (`KeyBindingService`, 39 actions, `user://keybinds.cfg`, Controls tab capture UI), ui_scale 0.8–1.3, text_size 0/1/2 (theme live scaling), colorblind_mode 0–4 (`AccessibilityPalette` + HUD cue glyphs/colors), reduced_motion (camera snap + toast duration), tooltip_delay_seconds; 93/93 tests, 12 shots, doc
- [~] **NEW (scoring rev 9) accessibility follow-ups:** (a) apply `AccessibilityPalette.team_color/team_shape` to world/entity team colors, selection rings, validity overlays (coordinate COMBAT/entity owners); (b) text_size coverage for `match_hud.gd`, dedicated room HUD, minimap canvas text; (c) hero skill/VFX + first-match hint reduced-motion shortening (HERO-CAM/ONBOARDING); (d) mouse-button rebinding capture in dialog (service already supports); (e) HUD toast/cue + `test_accessibility_options` commit with ONBOARDING HUD
- [x] Persistent settings (15 keys): display, vsync, camera pan/edge/zoom/rotate, HUD toggles, audio master/music/sfx, match rules, starting_age_id (`37c9bb8`)
- [~] Terrain obstacles/mountains + unit reachability pathfinding (TERRAIN-FEATURES + COMBAT in flight); natural obstacles/sheep slaughter-carry split + hero recall world + starting age world + hero-skill hooks pending COMBAT commit
- [~] Starting Age selector on pre-match Game Setup (Outpost/Feudal/Castle/Imperial) + nation-select summary (STARTING-AGE agent done; UI files pending commit) and world option wiring (COMBAT in flight)
- [x] Controls reference list in Settings (from InputMap)
- [ ] Key rebinding capture with conflict detection + reset defaults (persisted)
- [ ] UI scale / text size option with layout tests at scale presets
- [ ] Colorblind-safe team/selection/validity cues beyond colour (shapes/patterns)
- [ ] Reduced camera shake / toast duration options; accessible tooltip timing
### 17. Engineering quality (weight 6)
- [ ] **NEW (scoring rev 7): hygiene + fixture cleanup** — trim `skirmish_input_controller.gd` 1044, `resource_node_entity.gd` 1010, `map_resource_layout.gd` 1002, `procedural_animator.gd` 1049 to ≤999; update stale balance/world/HUD fixtures after COMBAT commits (`test_skirmish_world` 17, `test_ages` 5, `test_counter_production` 4, `test_skirmish_match` stale, `test_integrated_command_menu`/pass3b cost/age); full suite + validator green
- [x] Typed GDScript, server-authority patterns, data-driven `.tres` content, procedural self-authored assets, no addons
- [x] 195+ headless suites (unit/integration/multiplayer), hygiene suite, content validator, ADRs + integration docs per slice
- [x] Deterministic balance loop + report; multi-process ENet tests for dedicated server/chat/reconnect
- [x] Validator split (<1000 ln) + coverage for all data folders + reachability + negative fixtures verified (`cb22489`)
- [x] Performance benchmarks with published baseline verified (`cb22489`) — 2p passes; 4p/8p tick + snapshot budgets FAIL → perf follow-up
- [x] Verified rev-6 slices: camera zoom 14/14 (`a19b60d`), AI hero 8/8 (`8079c85`), starting age sim (`37c9bb8`), detail-LOD/ranges (`4bae4cb`), ENV ground/water/backdrop (`f660d11`), HERO-SKILLS service/rules (`22f1010`) 35/35 + validator 16 abilities
- [~] Remaining hygiene fixes: `skirmish_input_controller.gd` 1044→≤999, `resource_node_entity.gd` 1010→≤999 (COMBAT), `procedural_animator.gd` one-line public funcs (BUILDING-SHAKE); full suite + validator re-run pending concurrent agents
- [ ] Full suite 100% green (0 FAIL, 0 SCRIPT ERROR, no leak warnings), hygiene last
- [ ] Docs truth reset (README, GAME_DESIGN, TECHNICAL_DESIGN, NETWORKING, TESTING, HUD, CODEBASE_MAP)
### 18. Release readiness (weight 4)
- [x] Main scene boots clean headless; `--skirmish`/`--gallery` flags; dedicated server launch script; license/credits doc
- [ ] Export presets for Linux (+Windows) client and headless dedicated server; `tools/export_*.sh`
- [ ] Packaged build smoke (menu boot, skirmish boot, dedicated server room) + version/build stamp
- [ ] Final README quick-start verified from a clean checkout; cross-platform notes; known-limitations list

## Execution waves & status (rev 5)

See `docs/NEXT_TODO.md` for the regenerated, prioritized to-do list. Summary:

- **Verified & committed:** BALANCE (`2639d36`,`94a7107`), CURSOR (`3c5c748`), POPULATION (`a338adb`), VALIDATOR-PERF (`cb22489`), IDLE-SELECT (`019002d`), BUILDING-ANIM (`2690660`), AUDIO-MUSIC (`2f7e770`), TERRITORY (`1cccc74`), FOW-VISION (`bb63a93`), GRASS-REMOVE (`d92d1f4`), SKIRMISH-NET core (`c16d453`).
- **In flight (UI/visual):** UI-POLISH (theme/copy, resource column+tooltips, idle button, house glyph, menu music, HUD layout: remove top ResourceBar + top-left title/map, top-right Menu + chat, AoE2 zones, stale HUD fixtures; map-select visual beautification; multi-option upgrade tiles gate/tower), HERO-CAM (GTA camera + ranged attack; foliage restore test), ENV-AOE2 (ground/environment AoE2 reference preserving Bannerfall style), MAP-RECOVERY (`ses_d46df984fffeZkpLPFmv1dsw8o`: AoE2 tree proportions, buildable space, biome tree density, scarce finite resources, preview metadata, tests/docs/shots).
- **In flight (wave 3 start):** COMBAT-TACTICS (`ses_d46f253eeffez68eNk0MCsx0wK`: P1-01 combat wiring → AoE2-inspired age/stat/tech/building balance preserving concept → seamless rotated walls + stone walls siege-only → wall gate (timed open/close, open lets enemies pass) → multi-option upgrades: stone wall → defensive tower, wooden wall no tower).
- **Deferred follow-ups queued behind recoveries:** new map archetypes (+6 → ~11) after MAP-RECOVERY; AI-DIFFICULTY (P1-05), COMMAND-LAYER (attack-move/queue/patrol/formations/alerts), WORKER-TASKS (repair/cancel/refund/retarget), HERO-ABILITIES/RELICS after COMBAT releases `skirmish_world.gd`; wave-4 UI wiring (territory/timer/score HUD, result overlay stats, countdown/resign/rematch, difficulty UI, hero panel, queue strip); SKIRMISH-NET network match scene + lobby UI + E2E + interest mgmt; offline roster setup UI; onboarding/help + rebinding + accessibility; perf budget fixes; release presets/packaged smoke; full-suite green + docs truth reset + final visual re-shoot + final report.
