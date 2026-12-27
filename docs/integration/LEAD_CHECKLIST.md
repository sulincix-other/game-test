# Lead Integration Checklist (rolling)

Pending wiring tasks collected from agent reports; do them when the owning files are stale/free, then tick off.

## Core / presentation hooks
- [x] `TreeFellingFxController` wired into `SkirmishMatch`; `test_tree_felling_fx` passes. Harvest agent fixed `test_visibility_culling_runtime` 8/8. Harvest logic LANDED (`harvest_state.gd`, carcass/log stages, signals, EventBus, tests 40/40; notes `docs/integration/harvest_logic.md`); remaining `test_skirmish_world` 2 failures + `test_skirmish_match` 6 are concurrent roster/HUD/minimap edits. Carcass model keys use primitive fallback; `iron` not placed on map layout.
- [x] `ValleyWater.build(...)` wired into `TestValleyMap._build_water_polish()` + legacy `WaterSurface`/`RiverSurface`/`FordMarkers`/`RidgeRocks` hidden; water/biome/env/map/hygiene suites 32/32 pass.
- [x] `ValleyGround` hook + `MapDefinition.biome` + `MapGenerator` biome assignment + `TestValleyMap._apply_biome_ground()` landed; `test_biome_grounds` 11/11.
- [ ] `HeroRpgService`: wired into `prototype_match.gd` (service child, attach both heroes, hit XP 25% dmg, +150 win XP, `get_rpg_service()`) — `test_prototype_match`/`duel` 11/11 pass. PENDING: skirmish world hooks (service, mana, relic gold income, pickups, command aura, relic bonuses), level health bonus into `HeroState` start.
- [ ] AI `ThreatAssessor`/`CounterProduction`/`StrategicPlanner` into `skirmish_ai_controller.gd` after roster wave 2 (`docs/integration/ai_strategy.md`).
- [ ] Dedicated server main-menu "Online Odalar" entry + `-- --dedicated-server` / `-- --online=<addr>:<port>` CLI shortcut (`docs/integration/dedicated_server.md`).
- [ ] Expansion agents' integration notes (all 7 agents COMPLETE): data_progression wired mostly; `combat_tactics.md` (damage pipeline/morale/formations/abilities/wall breach/amphibious -> skirmish_world), `hero_rpg.md` (world hooks: service, mana, relic income/pickups, command aura, relic bonuses; level HP in HeroState), `world_sim.md` (WorldSimService weather/seasons/events/trade/diplomacy/terrain into skirmish_world + swamp zones), `ai_strategy.md` (ThreatAssessor/CounterProduction/StrategicPlanner into skirmish_ai_controller), `ui_feedback.md` (HUD agent wiring in pass 3b). Combine with roster wave 2 serially because world/AI are shared.
- [ ] HUD pass 3b (rally marker, ages/research/upgrade/stance tiles, dock/minimap water + seed subtitle, tech tree provider, counter hints, combat log, minimap threat markers, audio cues) after core + expansion APIs settle.

## Content / tests
- [x] `test_forest_visuals`: budget raised to 1200 nodes/zone for detailed `resource.tree_*` placeholders (41–56 meshes/tree) and auto-name ids normalized in the determinism signature; 5/5 pass. Optional later: merged low-detail forest meshes for draw-call savings.
- [ ] Roster wave 2 core (docs/ROSTER_WAVE_2_CONTRACT.md) LAUNCHED 18:26 (data x15 units/x8 buildings, income_food, registry 54/29, AI, tests). Wave-2 models already in 100-key factory; HUD icons/build bar 21 tiles wait for HUD pass.
- [ ] Stance/rally core (docs/STANCE_AND_RALLY_CONTRACT.md), spatial audit, balance audit cycles (docs/BALANCE_AUDIT_CONTRACT.md).
- [ ] Maintainability refactor splits (docs/MAINTAINABILITY_CONTRACT.md) — shrink `LEGACY_LARGE_SCRIPTS` allowlist (`map_generator.gd`, `skirmish_ai_controller.gd` added temporarily; biome dressing split).
- [ ] QA Round 2 after HUD P0 click fix + each wave; final QA sweep before delivery.
- [ ] Final docs rewrite (README, GAME_DESIGN, TECHNICAL_DESIGN, NETWORKING, TESTING, ASSET_CREDITS, ADR), archive contracts, final import + full suite + ENet duel + dedicated ENet + screenshots.

## Nations request (TR: uluslar, ozel binalar/askerler, baslangic secimi + rastgele, iyi/kotu yanlar, gercek disi isimler)
- [ ] Nations agent LAUNCHED 18:33 (`docs/NATIONS_CONTRACT.md`): 4 fictional nations (Aurelith Compact, Ironvale Clans, Thornwood Wardens, Dunescar Nomads), 12 unique content defs (8 units + 4 buildings), NationDefinition/NationRegistry, MatchSetupState, SkirmishWorld nation gating + stat/income/gather/research/HP/speed/damage modifiers, AI unique usage, nation select scene (cards + random + enemy picker), main menu/skirmish routing, validator nation coverage, tests, docs/NATIONS.md, screenshots.
- [ ] Models follow-up LAUNCHED 18:33: 12 nation unique model keys -> 112-key factory/gallery/tests.
- [ ] After HUD 3b + dedicated server finish: apply main_menu/nation_select routing + skirmish_match nation wiring if left as integration snippets; HUD pass 3c (build bar filter via get_buildable_building_ids_for_player, nation badge/subtitle, 12 new icons, update HUD build-bar count tests 22 tiles per nation).

- [ ] Harvest presentation wiring (after HUD/roster settle): carcass model keys `resource.*_carcass` assets or keep fallback; wire `animal_killed`/`harvest_strike`/berry signals to VFX/audio/tree FX if not already; verify `TreeFellingFxController` listens to new `tree_felled`/logs semantics.

## Priest & unit conversion request (TR: "Bir rahip ile birim ele geçirme ekle")
- [ ] Priest agent LAUNCHED 18:39 (`docs/PRIEST_CONVERSION_CONTRACT.md`): `unit.priest` (Monastery/Castle, shared), conversion profile fields on UnitDefinition, ConversionRules + ConversionService (channel 2.5 s, range 7 m, 30 s temporary conversion, 16 s cooldown, 3 s interrupt cooldown), SkirmishWorld ownership transfer/revert + signals/EventBus/feedback, AI conversion, player right-click/HUD/recolor integration, tests, docs/PRIEST_CONVERSION.md + integration note.
- [ ] Follow-ups after models agent finishes: add `unit.priest` model key (113th) + gallery/test update; HUD pass 3c: convert status tile/line, right-click convert flow + recolor, nation-filtered build bar (22 tiles), nation badge/subtitle, 12+1 icons.

- [x] Hero arrival fix (lead, 18:43): `HeroEntity._update_movement` no longer finishes on `NavigationAgent3D.is_navigation_finished()` (trips in 3D within path_desired_distance 1.0 m); finishes on flat XZ arrival to final path point/destination. `test_qa_hero_arrival` 2/2 PASS; existing listen-server ENet duel rerun PASS (host 48/0, client 57/0).
- [x] Models agent follow-up LAUNCHED 18:44: `unit.priest` model (113th key) + gallery/tests.

## Building visual review & polish request (TR: barrack/workshop modelleri begenilmedi; tum binalarin ekran goruntusu + 10/10'a kadar duzeltme)
- [ ] Harness (lead, 18:40): `scenes/bootstrap/building_review.tscn` + `scripts/presentation/content/building_review.gd` (close-up auto-framed 1600x900, `--building=<short> [--view=front]`; capture via capture_scene.gd). Contract `docs/BUILDING_VISUAL_PASS_CONTRACT.md` (rubric 5x2). 3 agents LAUNCHED 18:43: Core 14 (`structure_model_factory.gd`; barracks + workshop complete redesigns), Frontier+Wave2 15 (`frontier_structure_factory.gd` bldgs + `wave2_structure_factory.gd`), Nation 4 (`nation_structure_factory.gd`). Final PNGs `/tmp/opencode/building_review/final/`, review docs `docs/BUILDING_VISUAL_REVIEW_{CORE,FRONTIER,NATION}.md`; lead merges into `docs/BUILDING_VISUAL_REVIEW.md` + 33 contact sheet.

## Tools/weapon hand-rig request (TR: iscilerin aletleri ise gore + animasyonda elde; askerlerde de benzer kontrol)
- [ ] B1 agent LAUNCHED 18:44 (`docs/TOOLS_AND_WEAPONS_RIG_CONTRACT.md`): `equipment_profiles.gd` (55 humanoid keys), `hand_attachment_rig.gd` (weapons/shields/books -> HandAnchor under ArmLeft/ArmRight), `PlaceholderModelFactory.build_character_model` integration, ProceduralAnimator weapon-kind ATTACK poses + tool-kind GATHER/BUILD poses + skip attached nodes, binder/controller wiring, 4 new tests, screenshots `/tmp/opencode/tools_review/`, docs `docs/TOOLS_AND_WEAPONS.md`.
- [ ] B2 follow-up after B1: job-aware worker tools (`worker_tool_rules.gd`, `worker_tool_factory.gd` axe/pickaxe/hammer/knife/sickle/hoe/rod/net/scroll/ledger, `worker_tool_rig.gd`, SkirmishAnimationController job resolution from world target resource kind + specialization + carried kind, live switching) + tests/screenshots. Then re-run `test_content_models` (rig hierarchy changes) and gallery screenshot.

## Ship expansion request (TR: gemi turlerini arttir)
- [ ] Ships agent LAUNCHED 18:44 (`docs/SHIP_EXPANSION_CONTRACT.md`): +5 shared ships (scout_skiff, merchant_cog [trade_gold_per_second 0.5 + world tick], ballista_galley, turtle_ship, bombard_galleon [shipyard-only Imperial]) -> 10 ships / 60 shared units; ages/dock/shipyard trains; registry/world/AI; 5 new models (`naval_expansion_factory.gd`) + gallery 118 keys + `test_content_models`; new/updated tests; validator; docs `docs/SHIP_EXPANSION.md`.
- [ ] HUD pass 3c: ship icons for 5 new keys; nations build bar filter; conversion status tile; priest icon. After nations/priest/ships/Roster land: reconcile registry counts (shared 60 units / 33 buildings / 25 buildable; +8 nation uniques = 68 units / 37 buildings; 118 model keys) across `test_roster_wave2`, `test_nations*`, `test_content_models`, `test_qa_content_integrity`, validator age coverage.

## QA Round 2 (REPORTED 18:50)
- [x] QA-R2-01 hero arrival: lead fixed `HeroEntity._update_movement` 18:43 (finish on flat arrival, not `is_navigation_finished()`); `test_qa_hero_arrival` 2/2 PASS; listen-server ENet duel PASS (host 48/0, client 57/0); dedicated ENet role checks PASS (alpha 67/beta 49/gamma 34) — shell grep only tripped on transient B1 parse error `hand_attachment_rig.gd:367`; rerun dedicated ENet once B1 compiles.
- [x] QA-R2-02 root-scene leak: lead patched `tests/unit/test_dedicated_ui_scenes.gd` (tracks + frees navigated MainMenu, clears `current_scene`); verify with `test_dedicated_ui_scenes + test_qa_menu_clicks + test_qa_hud_real_clicks` once B1 compiles.
- [ ] QA-R2-03 count failures (roster/nations/priest/ships/HUD) -> reconcile after agents land.
- [ ] QA-R2-05 B1 transient parse error: messaged B1 18:50.
- [ ] QA Round 3 after all current waves land: full suite + real-mouse sweep + both ENet scripts + dedicated launch smoke.

## Field plot request (TR: kaynak uretimi icin tarla ekle; isciler tarlada yiyecek uretsin; kapasite bitince odun harcanarak otomatik yenilensin)
- [ ] Field agent LAUNCHED 18:55 (`docs/FIELD_PLOT_CONTRACT.md`): `building.field` (Outpost, 50 wood, 10 s build, 150 food capacity, 20 wood auto-renew, 12 s regrow), workers tend via TASK_GATHER/DELIVER loop, `FieldState` pure class, world `request_work_field`/`handle_field_depleted`/`_tick_fields`/`get_field_state` + signals/EventBus, right-click input, selection status, HUD icon + format lists, farmer `&"farm"` bonus, `FieldStructureFactory` model (119th key, FieldCrops/FieldStubble groups), tests `test_field_state` + `test_skirmish_field`, docs `docs/FIELD_PLOT.md` + `docs/integration/field.md`.
- [ ] After field + ship + building models land: reconcile gallery/test_content_models (119 keys = 72 chars + 47 structures; 34 buildings), count tests (34 buildings / 26 global buildable), capture field review + 34-building contact sheet. HUD 3c: field icon/tooltip + field status.

## Priest & conversion (REPORTED 18:57)
- [x] Priest agent complete: `unit.priest` (data, model 113th key by models follow-up), `conversion_rules.gd`, `conversion_service.gd`, world API/signals, input right-click convert, AI <=2 priests, tests `test_conversion_rules` + `test_priest_conversion_world` 17/17 pass, docs `docs/PRIEST_CONVERSION.md` + `docs/integration/priest_conversion.md`.
- [ ] Lead verify: priest suites in QA Round 3; optional channel VFX bar later (low priority).
- [ ] Hygiene: `building_core_kit.gd:165 add_smoke` default-param typing flagged (core building visual agent's helper, active) -> re-check after building agents land; fix param type if still flagged.

## Building visual polish progress
- [x] Nation group REPORTED 19:00: all 4 = 10/10 (Dawnspire 6.5, Forgehold 5.5, Wardengrove 5.5, Caravanserai 7.5 -> 10.0). New helpers `nation_{sanctum,lodge,caravanserai}_visuals.gd` + `nation_structure_visuals_factory.gd`; `nation_structure_factory.gd` delegates; review `docs/BUILDING_VISUAL_REVIEW_NATION.md`; finals in `/tmp/opencode/building_review/final/`.
- [ ] Core 14 (running): barracks/workshop redesigns; `building_core_kit.gd:165 add_smoke` typing hygiene fix needed.
- [ ] Frontier+Wave2 15 (running): `building_frontier_models_{a,b,c}.gd` helpers; check transient parse errors + follow-up test feedback (mesh/footprint overflows listed by nation agent).
- [ ] Lead: build 33/34 contact sheet, merge review docs into `docs/BUILDING_VISUAL_REVIEW.md`, re-run `test_content_models` after field key lands (119 keys), check all 34 finals (field model by field agent).

## B1 rig REPORTED 19:04
- [x] B1 complete: `equipment_profiles.gd` (55 humanoid profiles), `hand_attachment_rig.gd`, `ProceduralAnimator` weapon/tool pose families + attached-node skip (997L), binder/controller sync, 4 new tests; 9-suite run 52/52 PASS; screenshots `/tmp/opencode/tools_review/b1_*.png` inspected. `test_team_colors` 4/4. `test_content_models` 15/20 (5 cross-agent field/gallery/building mesh failures). Hygiene 3/4 (cross-agent `building_core_kit.gd add_smoke`).
- [ ] B2 (job-aware worker tools) follow-up launched 19:05 on B1 API (`docs/TOOLS_AND_WEAPONS_RIG_CONTRACT.md` B2 section): `worker_tool_rules.gd`, `worker_tool_rig.gd`, controller wiring, `test_worker_tool_rules` + `test_worker_tool_rig`, screenshots `b2_*.png`.

## HUD contextual auto show/hide + minimap-height layout request (TR 19:03: build menusu ve diger menusleri otomatik goster/gizle; isci secili degilken build menusu gorunmesin; menu yuksekligi minimap yuksekligine gore; ekran goruntusu ile degerlendir)
- [ ] Contract `docs/HUD_CONTEXTUAL_LAYOUT_CONTRACT.md` (pass 3d): BuildBar visible only with own worker selected (API + SkirmishMatch wiring), verify/harden Train/Worker/Selection contextual visibility, bottom-row panels (BuildBar, TrainPanel, WorkerPanel, SelectionPanel cap) height governed by minimap height (216 px; bottom aligned, top aligned with minimap top, internal scroll, wheel handling, no overlaps at 1600x900 + 1280x720), tests + screenshots `/tmp/opencode/hud_pass3d/` inspected with Read. Sent as follow-up to HUD agent (pass 3b) 19:05.

## Ship expansion (REPORTED 19:05)
- [x] Ships agent complete: +5 shared ships (scout_skiff, merchant_cog [trade_gold_per_second 0.5 + world tick], ballista_galley, turtle_ship, bombard_galleon [shipyard-only imperial]); data/registry/ages/dock(9)/shipyard(10); world trade income; AI warship rotation + merchant cog; `naval_expansion_factory.gd` (47/99/109/95/109 meshes) + gallery 118 keys (2x5 ship rows, `/tmp/opencode/vis_gallery_118.png`); `test_ship_expansion` 8/8, `test_naval` 5/5, `test_economy_layers` 4/4, `test_skirmish_naval` 6/6, `test_skirmish_world` 33/33. Docs `docs/SHIP_EXPANSION.md` + integration.
- [ ] HUD 3c later: 5 ship icons + trade readout; BALANCE_REPORT regen.
- [ ] Lead: gallery/test_content_models reconcile with `building.field` (119 keys = 72 chars + 47 structures; 34 buildings) once Field agent lands; count tests `test_ages`/`test_progression_conditions` building.field expected counts.

## Building visual polish: Core REPORTED 19:06
- [x] Core 14 all 10/10 (campfire 6, barracks 4 [redesign], archery_range 5, stable 5, workshop 4 [redesign], watchtower 6, resource_camp 5, blacksmith 5, healing_shrine 5, wooden_wall 6, stone_wall 5, reinforced_wall 5, guard_tower 6, ballista_tower 6 -> 10.0). New `building_core_kit.gd` (add_smoke typing fixed; hygiene 4/4 PASS), `building_core_fort_factory.gd`, `building_core_hall_factory.gd`; `structure_model_factory.gd` dispatch only. Review `docs/BUILDING_VISUAL_REVIEW_CORE.md`; 28 finals.
- [ ] Frontier+Wave2 15 still running (remaining `test_content_models` failures listed: tavern, command_post, grand_bastion, dock, farm, mill, hunting_lodge, grand_armory + field key/gallery).
- [ ] Lead: contact sheet all 34 (33 + field) once frontier+field land; merge review docs.

## Field plot REPORTED 19:12
- [x] Field agent complete: `building.field` (Outpost, 50w, 10s, 240 HP, 3.0x2.6, 150 food, 20w replant, 12s regrow), `FieldState`, world API/signals/EventBus, worker service field gather/deliver/resume, farmer `&"farm"` bonus, input right-click, selection field status line (`skirmish_match._field_status_line`), HUD icon/format, `FieldStructureFactory` (141 meshes, 3.18x3.11x2.63, FieldCrops/FieldStubble, 119th key), gallery/test_content_models updated (119 keys/47 structures/34 buildings).
- [x] Tests: `test_field_state` 7 + `test_skirmish_field` 7 + `test_worker_specialization` 3 = 17/17 PASS; batch A 116/116 PASS; hygiene 4/4 PASS; validator PASS (176 resources, building=34, 0 errors). Screenshots `/tmp/opencode/building_review/field_model.png` (+front).
- [ ] Optional: AI build/tend field hook in `docs/integration/field.md` (AI file was active; apply in lead merge if simple, then rerun AI suites).
- [ ] Note: workers go idle after depletion and must be re-ordered after renewal (documented limitation; auto-resume could be future polish).
- [ ] Lead: verify HUD agent's pass 3d edits did not clobber `_field_status_line` / `skirmish_hud_format` field entries; rerun field tests in QA R3.

## B2 job-aware worker tools REPORTED 19:14
- [x] B2 complete: `worker_tool_rules.gd` + `worker_tool_rig.gd`, `skirmish_animation_controller.gd` tool-kind cache (`_update_worker_tool`), `hand_attachment_rig.gd` worker explicit-axe keeps authored FellingAxe + hidden JobTool_axe; mapping tree/logs/wood->axe, stone/gold/iron->pickaxe, berry->sickle, animals->knife, field->hoe, fish->rod, build/repair->hammer, deliver by cargo, idle by specialization; tests `test_worker_tool_rules` 7 + `test_worker_tool_rig` 7 + 6 animation suites = 49/49 PASS; hygiene 4/4 PASS; screenshots `/tmp/opencode/tools_review/b2_*.png` inspected (tools in right hand, animate, live switch axe->pickaxe->hammer->axe).
- [x] Tools/weapons request (TR) fully delivered (B1 + B2).
- [x] Lead spot-check B2 screenshots at final review.

## Nations REPORTED 19:15
- [x] Nations agent complete: 4 fictional nations (Aurelith Compact, Ironvale Clans, Thornwood Wardens, Dunescar Nomads), 8 unique units + 4 unique buildings, NationRegistry/MatchSetupState, nation select scene (4 cards + Random, enemy selector), main menu Skirmish -> nation_select, CLI `--nation/--enemy-nation`, world modifiers/gating, AI unique planning, validator nation kind; docs `docs/NATIONS.md` + `docs/integration/nations.md`.
- [x] Tests: new suites 37/37 PASS; affected suites PASS; validator PASS (176 resources, 0 errors); hygiene 4/4.
- [ ] Lead apply integration snippets after HUD agent finishes: `skirmish_match.gd` read `MatchSetupState.consume()`, `world.configure(_map, {1: player_nation, 2: enemy_nation})` before `start_match()`, nation subtitle + `get_player_nation_id()/get_enemy_nation_id()`; HUD build bar uses `get_buildable_building_ids_for_player(1)` (23 tiles baseline with field), nation badge/subtitle + icons if not already.
- [ ] Re-run `test_nation_select`, `test_nation_world`, `test_main_menu`, `test_skirmish_match`, QA menu clicks after wiring.

## Lead actions
- [x] 19:14 Applied optional AI Field hook (`docs/integration/field.md`) to `scripts/ai/skirmish_ai_controller.gd`: BUILD_PLAN + farm->field after farm, NEW_BUILDING_IDS, FIELD_BUILDING_ID/MAX_FIELD_TENDING_WORKERS, `_is_tended_field_target`, `_ready_field_slots`, `_assign_worker_to_field`, idle loop field slots. Verified: import clean; 7 AI-enabled suites (skirmish_world, skirmish_naval, priest_conversion_world, ship_expansion, skirmish_field, nation_world, harvest_world) 84/84 PASS.

## Integrated paged menu + building-hosted progression request (TR 19:21: menulerde yazi azalt/gorsel; scroll yok sayfali; butunlesik tek menu dinamik; hicbir menu minimapin yukarisinda olmasin; cag gecmek ve teknoloji gelistirmesi binalarin icinde, kaynakla ilgili olanlar ilgili kaynak binasinda)
- [x] Contract `docs/INTEGRATED_MENU_AND_BUILDING_PROGRESSION_CONTRACT.md` written 19:24 (section A progression hosts/APIs, section B integrated paged CommandMenu + nations wiring + screenshots/tests).
- [ ] HUD agent pass 3e (follow-up sent 19:25 to `ses_d48508cf3ffeokAbCSMT4moIlF`, supersedes pass 3d scroll layout): single CommandMenu in minimap band (top==minimap.top, bottom==minimap.bottom), no ScrollContainer, paged lists, icon-first/minimal text, dynamic contexts, combat log paged, building-hosted research/age UI, nations wiring in `skirmish_match.gd`, HUD tests rewritten, screenshots `/tmp/opencode/hud_pass3e/`.
- [ ] Progression agent LAUNCHED 19:25 (`ses_d47b01bbfffeXRtcpRd0W0qwAz`): remap 20 tech `required_building` hosts (resource_camp: agriculture/toolmaking/imperial_logistics/imperial_administration; workshop: masonry/castle_engineering/engineering_corps; blacksmith: bronze/iron/chain/scale; barracks: conscription/arms_mastery/veteran_arms/imperial_guard; archery_range: fletching/bodkin/volley; stable: husbandry; hunting_lodge: hunting_tactics), `AgeDefinition.host_building_id` = campfire + gating, pause/resume progress when host absent, helpers `get_technologies_for_building`/`get_technology_host_building_id`/`get_age_host_building_id`, validator checks, `test_building_progression`, affected tests update; no AI/HUD edits (AI snippet -> `docs/integration/progression_hosts.md`).
- [ ] Lead after both land: apply AI host-building tweak if test_skirmish_ages AI research fails; reconcile test_skirmish_match/nation wiring; QA Round 3 full suite; verify frontier+wave2 building visuals + contact sheet; final docs.
- [ ] AI field probe 19:21 (threshold 110): 600s probe still no field build (AI buildings: barracks 15s, farm 202s, hunting_lodge 253s, resource_camp 404s, healing_shrine 529s; research completed ~125s) — optional AI hook revisit later; AI suites stayed 68/68 PASS with threshold 110.

## Menu dimming addendum (TR 19:31: yapimi icin yeterli kaynak veya gereksinimi olmayan ogeleri menulerde kisik/dim goster)
- [x] Contract addendum added to `docs/INTEGRATED_MENU_AND_BUILDING_PROGRESSION_CONTRACT.md` 19:34; follow-up sent 19:34 to HUD agent (`ses_d48508cf3ffeokAbCSMT4moIlF`): all option tiles (build/train/research/age/upgrade/worker) stay visible but dimmed when unaffordable/unmet requirements, tooltip reason, dimmed click no-op, live brighten, tests + dimmed screenshots.

## Vision/fog + auto-attack + start settings request (TR 19:29: askerler yakindaki (gorus alanindaki) birimlere otomatik saldirsin; gorus disi sisli, harita baslangicta kesfedilmemis; oyun baslangic ayarlarina ekle ayarlanabilir)
- [x] Contract `docs/VISION_FOG_AUTO_ATTACK_CONTRACT.md` written 19:37 (settings keys/UI, vision_range data, FogGrid/VisibilityService/AutoAttackRules, FogOfWarController + shader + culling filter + minimap fog + selection guards, world integration phase 2, tests/screenshots, ownership).
- [ ] Agent V phase 1 LAUNCHED 19:38 (`ses_d47accaf6ffeF3eBeT71gSItgb`): vision_range exports + bulk unit/building .tres, `fog_grid.gd`, `visibility_service.gd`, `auto_attack_rules.gd`, `fog_of_war_controller.gd` + shader, culling filter, minimap fog, selection/input guards, unit/presentation tests, `docs/integration/vision_fog.md`; NO edits to `skirmish_world.gd`/`skirmish_match.gd`/HUD in phase 1. Phase 2 after Progression agent finishes (lead resume): world options/visibility tick/auto-attack in `_tick_units`/query APIs/request_attack guard, world integration tests, match wiring, screenshots.
- [ ] Settings agent LAUNCHED 19:38 (`ses_d47accaf5ffe0PBH2iDZcwOFHi`): GameSettings keys `auto_attack_enabled=true`, `fog_of_war_enabled=true`, `fog_start_explored=false` + `get_match_options()`, SettingsOverlay MATCH RULES group, NationSelect pre-match Start Settings toggle chips, tests + screenshots `/tmp/opencode/fog_settings/`; no HUD/skirmish/world edits.
- [ ] Lead: phase-2 wiring `skirmish_match.gd` passes `GameSettings.get_match_options()` as 3rd arg to `world.configure(_map, nations, options)` (after HUD 3e + Progression land), add FogOfWarController child + culling/minimap/pause hooks; QA Round 3.

## Building unique roles + construction prerequisites request (TR 19:41: her binanin kendine ozel gorevi/islevi olsun; bir bina insa etmeden digeri insa edilebilir olmasin, or. siege workshop icin once odun kampi)
- [x] Contract `docs/BUILDING_ROLES_AND_PREREQUISITES_CONTRACT.md` written 19:44 (role_summary + prerequisite_buildings on BuildingDefinition; 34-building role/prereq table; resource_camp raw dropoff + monastery heal 0; validator rules; world `can_build_building`/`get_missing_prerequisites` + `can_place_building` missing_prerequisite; HUD dimming + tooltip; AI prerequisite resolution; phase 2 test/helper updates).
- [ ] Agent B phase 1 LAUNCHED (`ses_d47aa92d3ffe1xBLOZ7Rzx4P4b`): BuildingDefinition fields/validation, all 34 building .tres role_summary/prereqs/distinctness tweaks, registry + content validator prerequisite graph checks, new unit test `test_building_prerequisites`, docs; NO world/AI/HUD/active tests in phase 1. Phase 2 after Progression (and HUD) finish: world enforcement + build placer feedback + AI + update ~19 test files/helpers + integration tests.
- [x] HUD follow-up sent: build tiles dim + non-clickable on unmet building prerequisites with "Requires X" tooltip via `world.can_build_building` / `get_missing_prerequisites` / `get_building_role_summary` (graceful until world lands); tests + dimmed screenshot.

## RTS completeness audit + gap checklist request (TR 19:46: RTS oyununda olmasi gereken tum mekanikleri/eksikleri tespit eden subagent; Battle Realms/AoE referans, internet arastirmasi, ozellik listesi + checklist; rapor uzerinden eksik kalmayana kadar devam; amac disi/oynanisi bozacak ekleme yok)
- [ ] Audit subagent LAUNCHED 19:47 (`ses_d47a98f32ffeD2Y3UFG0g3rngd`), phase 1 = audit/report only (no shared code edits while other agents active): deliverables `docs/RTS_GAP_AUDIT.md` (reference research + full feature list/status/evidence/priority), `docs/RTS_GAP_CHECKLIST.md` (P0/P1/P2 checkboxes + acceptance/tests + Not-doing list), `docs/integration/rts_gap_notes.md` (conflict/sequencing map). Lead resumes same session for implementation batches after phase-1 report / as shared files free up; iterate until no open P0/P1 items.
- [ ] Active parallel agents at 19:47: HUD 3e (`ses_d48508cf3ffeokAbCSMT4moIlF`), Progression (`ses_d47b01bbfffeXRtcpRd0W0qwAz`), Agent V vision/fog/auto-attack phase 1 (`ses_d47accaf6ffeF3eBeT71gSItgb`), Settings (`ses_d47accaf5ffe0PBH2iDZcwOFHi`), Agent B building roles/prereqs phase 1 (`ses_d47aa92d3ffe1xBLOZ7Rzx4P4b`), Frontier+Wave2 building visuals (`ses_d47d5db46ffd3j4Z1ReOyv77lb`).
- [x] Settings agent REPORTED 19:47: GameSettings 3 new keys + `get_match_options()`; SettingsOverlay MATCH RULES 2-column Game tab; NationSelect Start Settings chips (`StartSetting_<key>`, `press_start_setting`, `start_setting_changed`); docs/integration/match_start_settings.md; tests 21/21 (settings/settings_menu/nation_select), combined 46/46, pause 5/5, hygiene 4/4; screenshots `/tmp/opencode/fog_settings/*` inspected (agent). Pending lead wiring: SkirmishMatch passes `GameSettings.get_match_options()` to world configure (Agent V phase 2).

## Map sizes / player count / teams / lobby AI / seeded maps request (TR 19:52)
- [x] Contract `docs/MAP_SIZES_PLAYERS_TEAMS_MULTIPLAYER_CONTRACT.md` written 19:56: presets duel(2)/four(4)/six(6)/eight(8)/huge(8, 132x124); `MapSizePreset`; `MapDefinition.spawn_points/map_size_id/player_capacity`; `MapGenerator.generate_for_match` + multi-spawn resources + validator; `MatchRoster` (8 slots, human/ai/open/closed, teams/team modes, to_dict/from_dict, validate_for_start); world multi-player/team diplomacy/AI per player; offline NationSelect setup UI + MatchSetupState + SkirmishMatch; online lobby host settings (AI slots/teams/size/seed) + DedicatedServer skirmish rooms; tests/screenshots; ownership/phases.
- [ ] Agent M phase 1 LAUNCHED 19:56 (`ses_d47a4fec1ffeLeC3aN5mxZuKw3`): new map_size_preset.gd, match_roster.gd, MapDefinition spawn_points, multi-spawn MapGenerator (legacy 2p byte-identical), TestValleyMap spawn helpers, tests, docs/integration/map_sizes_rosters.md. Phase 2 (world+AI multi-player) after Agent V + Agent B world passes.
- [x] Progression agent REPORTED (19:47): remap 20 techs, age host_building_id, host pause/resume, helpers, validator PASS, 196 tests 1 failed (AI Feudal research). Lead applied BUILD_PLAN swap (resource_camp before barracks) in `skirmish_ai_controller.gd` → `test_skirmish_ages` 7/7 PASS 19:35.
- [x] Agent B phase 1 REPORTED (19:47): BuildingDefinition role_summary/prerequisite_buildings, 34 .tres roles+prereqs, resource_camp raw dropoff, monastery heal 0, registry/validator graph rules, validator PASS 0 errors, 72 tests PASS; docs/integration/building_prerequisites.md. Phase 2 split: 2a (AI resolver + build placer + test helper updates + patch prep) LAUNCHED 19:57; world enforcement after Agent V phase 2.
- [x] Agent V phase 1 REPORTED (19:49): fog_grid/visibility_service/auto_attack_rules, fog_of_war_controller+shader, culling filters, selection/input/minimap guards, vision_range on 68 units+34 buildings, 65 tests PASS, docs/integration/vision_fog.md. Phase 2 (world integration + world tests) RESUMED 19:50 on `skirmish_world.gd`; match wiring after HUD 3e.
- [x] RTS audit agent phase 1 REPORTED (19:48): `docs/RTS_GAP_AUDIT.md`, `docs/RTS_GAP_CHECKLIST.md` (7 P0 / 12 P1 / 9 P2 / Not doing), `docs/integration/rts_gap_notes.md`. Batch 1 RESUMED 19:57: P0-07 docs truth reset, P0-03 pure command modules (order_queue/order_rules/formation) + tests + integration doc, P2-01 audio settings, P1-07 prep; P0-05 aligned with dedicated skirmish rooms (Agent N).
- [ ] World file queue: Agent V phase 2 (active) → Agent B phase 2b (prereq enforcement) → Agent M phase 2 (multi-player/teams/AI per player) → Agent U/N + audit world batches.
- [ ] `skirmish_match.gd`/HUD queue: HUD 3e (active) → Agent U phase 3 (offline match setup UI + fog/fog-of-war match wiring + vision/fog/auto-attack screenshots) → Agent N phase 4 (lobby + dedicated skirmish rooms).

## Building visuals merged (19:38)
- [x] Frontier+Wave2 visuals agent REPORTED: 15 buildings all 10/10, 30 finals + `docs/BUILDING_VISUAL_REVIEW_FRONTIER.md`, `test_content_models`+`test_team_colors` 24/24, hygiene 4/4.
- [x] Lead merge: re-captured `final/field.png` + `final/field_front.png` (141 meshes, 3.18×3.11×2.63) from harness 19:37; 68 finals = 34 buildings; `contact_sheet_34.png` generated + inspected; `docs/BUILDING_VISUAL_REVIEW.md` merged (34/34 = 10/10, harness clip + bloom limitations); `test_content_models` + `test_code_hygiene` 24 tests 0 failed.

## Multiplayer reconnect / pause / AI takeover request (TR 19:45)
- [x] Contract `docs/MULTIPLAYER_RECONNECT_POLICY_CONTRACT.md` written 19:57: `ReconnectPolicy` pure policy (60s grace default, tokens, pause state, countdown), RoomRegistry connected/is_ai/token/resume/takeover, bridge RPCs, DedicatedServer clock + pause/grace/AI takeover, DuelRoomSimulation pause/rebind/AI (`DuelAiController`), DedicatedRoomClient auto-reconnect, `ReconnectOverlay` UI, in-process + ENet tests, skirmish-room adoption note.
- [ ] Agent R LAUNCHED 19:58 (`ses_d479c2c99ffeGDjUNJed2SJ738`): owns reconnect_policy.gd, networking/dedicated/*, dedicated_room_client/connection_state, dedicated_duel_client + reconnect_overlay, tests + ENet reconnect runner, docs. Phase-2 chat (Agent C) + Agent N skirmish lobby/rooms launch after Agent R reports.

## Team + global chat request (TR 19:47)
- [x] Contract `docs/TEAM_AND_GLOBAL_CHAT_CONTRACT.md` written 19:59: ChatPolicy (global/team/system channels, sanitize, `/t` `/a` prefixes, no_team rule, deliver rules, line format), ChatHistory (ring 60, dedupe, team filtering, bounded serialization), rate limiter, bridge/registry/server/client relay + system messages + filtered history, ChatPanel UI (ALL/TEAM chips, 7-line bounded log, input, unread badge, band rect never above minimap, no ScrollContainer), lobby/duel/offline-skirmish wiring, tests/screenshots/ENet.
- [ ] Agent C phase 1 LAUNCHED 19:59 (`ses_d479c2c99ffdO9T5HGZ1qE9Osi`): new `scripts/domain/chat/*`, `chat_panel.gd`, unit + panel tests, docs/integration/chat.md; NO edits to networking/lobby/HUD/match/world. Phase 2 (relay + lobby/duel wiring + ENet + skirmish HUD wiring) after Agent R reports.
- [x] `MAP_SIZES_PLAYERS_TEAMS_MULTIPLAYER_CONTRACT.md` §8 addendum: skirmish rooms must adopt reconnect policy + chat; Agent N launches after Agent R + Agent C phase 2.

## Vision/fog/auto-attack phase 2 (Agent V) REPORTED 20:03
- [x] `skirmish_world.gd`: `configure(map, nations, match_options)` 3rd dict + `set_match_options/get_match_options`; legacy defaults off; visibility tick + `visibility_updated`; auto-attack state machine in `_tick_units` (idle combat units, vision range, leash 1.5×, return to anchor, explicit order clearing); `request_attack` hidden guard; read-only APIs (`is_entity_visible_to`, `is_position_visible_to`, `get_fog_state_at`, `get_entity_vision_range`, `get_visible_enemy_unit_ids`, etc.). New tests `test_fog_of_war_world` (8) + `test_auto_attack_world` (8); combined 84 tests 0 failed; hygiene 4/4. Docs `docs/integration/vision_fog.md` §2 match wiring ready.
- [ ] Pending: `skirmish_match.gd` match wiring (fog controller child, culling filters, minimap, pause, `GameSettings.get_match_options()` 3rd arg) + fog/auto-attack screenshots + `test_skirmish_match` fog-on adjustments → after HUD 3e (Agent U phase 3).
- [ ] `skirmish_world.gd` now free: next queued is Agent B phase 2b (prereq enforcement) once Agent B 2a reports; then Agent M phase 2 (multi-player/teams/AI per player).

## Agent M phase 1 REPORTED 20:05 (map sizes, multi-spawn seeded maps, roster)
- [x] New `map_size_preset.gd` (duel/four/six/eight/huge), `multiplayer_map_builder.gd`, `multiplayer_map_validator.gd`, `match_roster.gd`; `MapDefinition.spawn_points/map_size_id/player_capacity`; `MapGenerator.generate_for_match` + `validate_multiplayer_definition` + multi resource layout (duel legacy 55-node layout unchanged); `TestValleyMap` spawn API; tests `test_map_size_presets`, `test_match_roster`, `test_multiplayer_map_generation` (154-map sweep valid/deterministic/connected), `test_multiplayer_map_runtime` (4/6/8/huge rebuild, nav paths); perf huge rebuild+nav 1.75 s; docs `MAP_SIZES_AND_ROSTERS.md` + `docs/integration/map_sizes_rosters.md`. Lead rerun of 4 new suites PASS.
- [ ] Phase 2 (world+AI multi-player/teams) waits for Agent B 2a/2b (AI + world) — then resume Agent M for phase 2.

## Sheep idle animation + domestication + owner carrying request (TR 19:50)
- [x] Contract `docs/SHEEP_DOMESTICATION_AND_CARRY_CONTRACT.md` written 19:52: LivestockRules (claim nearest player w/ radius 9 m + hysteresis, friendly carry/gather matrix, drop offset), sheep model pivots + `SheepAnimator` (graze/look/walk/alert/carried/carcass), ResourceNodeEntity owner/carried hooks, SkirmishUnitEntity TASK_CARRY + 0.8× carry speed, SkirmishAnimationController animal tracking, review harness; phase 2 world ownership tick + `request_carry_sheep` + carry tick/drop + gather ownership guard + input (right-click carry, Ctrl+right-click butcher).
- [ ] Phase 1 LAUNCHED 19:52 (Agent S `ses_d479665b5ffejGnz0dKBR76twM`): LivestockRules, model rebuild, SheepAnimator, entity hooks, animation controller, tests, sheep_review screenshots, docs/integration/sheep.md. Phase 2 queued on `skirmish_world.gd` after Agent B 2b (before Agent M phase 2).

## RTS audit batch 1 REPORTED 20:10 (P2-01 audio settings, P0-03/P1-07 pure command modules, P0-07 docs truth reset + ADRs 0003-0006, run_suites.gd)
- [x] Audio settings: `audio_settings_applier.gd`, GameSettings master/music/sfx (14 keys), SettingsOverlay AUDIO card, screenshots /tmp/opencode/audio_settings inspected by agent; targeted 43 tests 0 failed; menu suites 28/0; validator PASS 0 errors/7 warnings; docs rewritten (README, TECHNICAL_DESIGN, TESTING, GAME_DESIGN, NETWORKING, ASSET_CREDITS, CODEBASE_MAP 188 scripts/18 scenes/176 tres), ADRs 0003-0006, `tests/run_suites.gd`, `docs/integration/rts_command_layer.md`.
- [ ] Pending wiring after world/HUD free: P0-03 (order queue/attack-move/rally/formation into world+input+HUD), P1-07 control groups/idle worker/alert, P0-01 prereqs (overlaps Agent B 2b), P0-02 match options pass-through (Agent U 3).
- [ ] Owner fixes noted: `chat_panel.gd` 1005 lines (hygiene size budget; Agent C to split), `test_integrated_command_menu.gd` content_scale leak (audit to fix or lead), full suite 994/1020 at 19:48 with in-flight agents' expected reds.

## Building heights + map-edge backdrop request (TR 19:52)
- [x] Contract `docs/BUILDING_GROUNDING_AND_MAP_EDGE_CONTRACT.md` written 19:56. Evidence screenshots `/tmp/opencode/map_edge/edge_duel_nw_wide.png` etc.: flat dull-green apron + giant grey cones + hard bright seam beyond terrain; building center-only anchoring with corner deltas up to 0.55 m.
- [ ] Agent G launched 19:56 (`ses_d4793028affeJPt5fI4yWjSSfk`): BuildingGrounding foundation slab+1.0 m skirt in BuildingEntity (skip field/dock/campfire), tests, screenshots `/tmp/opencode/building_grounding/`, docs/integration/building_grounding.md (placer/world snippets; placer owned by Agent B 2a, world queued B 2b).
- [ ] Agent E launched 19:56 (`ses_d47930289ffenoxH0maMGZUfqi`): ValleyBackdrop rewrite (seamless border ring, rolling forested hills, mixed tree belt, distant hazy peaks, horizon skirt), ValleyGround backdrop palette/tint alignment, test_backdrop_edge, screenshots `/tmp/opencode/map_edge_after/` (duel/four/huge + biomes), keep test_environment_visuals/test_biome_grounds green.
## HUD building tiles: 3D render + name under button (TR 19:55)
- [x] Contract `docs/HUD_BUILDING_TILES_3D_NAMES_CONTRACT.md` written 19:56: building tiles show display_name label under button; new `BuildingThumbnailCache` renders real 3D model via SubViewport into cached texture (icon fallback headless), dimmed states keep name, tests + screenshots `/tmp/opencode/hud_building_tiles/`.
- [ ] QUEUED for HUD agent right after HUD 3e report (owns command_menu/hud/hud_icons/hud scene), then Agent U phase 3 keeps it.

## Team/global chat phase 1 (Agent C) REPORTED 20:14
- [x] New `scripts/domain/chat/chat_policy.gd`, `chat_history.gd`, `chat_rate_limiter.gd`; `scripts/presentation/hud/chat_panel.gd` (997 lines, ALL/TEAM chips, 7-line log no ScrollContainer, unread 9+, band-rect); `scenes/bootstrap/chat_review.tscn` + `chat_review.gd`; tests `test_chat_policy/history/rate_limiter` + `test_chat_panel` (41 tests 0 failed, lead rerun PASS); screenshots `/tmp/opencode/chat/` inspected by agent; docs `TEAM_AND_GLOBAL_CHAT.md` + `docs/integration/chat.md` phase-2 snippets.
- [ ] Phase 2 (bridge/registry/server/client relay, lobby card via `set_embedded`/`set_line_limit`, duel wiring, offline skirmish band-rect, ENet test, screenshots) waits for Agent R to report → resume session `ses_d479c2c99ffdO9T5HGZ1qE9Osi`. Snippets must be re-anchored to Agent R's reworked files.
- [ ] Hygiene note: `chat_panel.gd` 997/1000 lines (near cap; split if phase 2 grows it); `resource_node_entity.gd` 1046 lines mid-edit by Agent S (must end < 1000 or be split before QA).

## Sheep phase 1 (Agent S) REPORTED 20:16 — lead verified 42 tests 0 failed (livestock_rules, sheep_animator, sheep_presentation, harvest_world, hygiene 4/4) + review PNGs inspected
- [x] `LivestockRules` (169 ln), `SheepModelBuilder` (153 ln, 68 meshes live / 23 carcass, 15 required pivots + 4 ear pivots), `SheepAnimator` (565 ln, graze/look/walk/alert/carried/carcass), `sheep_review.tscn` + screenshots `/tmp/opencode/sheep_review/` (all 5 poses read clearly; graze head at grass, carried on shoulder, carcass grounded); `resource_node_entity.gd` 997 ln (owner/carried/behavior/visual hooks), `skirmish_unit_entity.gd` TASK_CARRY + 0.8× carry speed, `SkirmishAnimationController` `_animals` tracking; `docs/integration/sheep.md` phase-2 snippets.
- [ ] Phase 2 RESUMED 20:04 (Agent S `ses_d478ac09dffe8sxqbcm7NIz6Hh`) with ownership of `skirmish_world.gd` (mtime 19:38:21 stale, free) + `skirmish_input_controller.gd` + `project.godot` (`force_gather` action) + tests + `test_battlefield_visuals.gd` owner-tint fix; AI controller stays Agent B (snippet only). After S reports → release world to Agent B 2b (AI prerequisite enforcement), then Agent M phase 2.

## Building prerequisites phase 2a (Agent B) REPORTED 20:05
- [x] AI prereq resolver in `skirmish_ai_controller.gd` (build/plan/age/nation/field paths, banking for first incomplete plan entry or resolved prereq, `_dock_rush_active`); `skirmish_build_placer.gd` failure text via `get_placement_error_message`/missing prerequisites; NEW `tests/fixtures/building_prerequisite_fixture.gd`; NEW `tests/integration/test_building_prerequisites_world.gd` (8 tests, fails live until 2B); 17 existing suites updated for prereq setup + 4-key placement result; prepared diff `docs/integration/building_prerequisites_world.patch` (183 ln) + docs §A/§D/§F. Verified in throwaway copy with patch: 168 tests 0 failed; live pre-enforcement 180/0; validator PASS 0 errors; hygiene 4/4.
- [ ] Phase 2b QUEUED for `skirmish_world.gd` immediately after Agent S sheep phase 2 reports (S active since 20:04, session `ses_d478ac09dffe8sxqbcm7NIz6Hh`): resume Agent B (`ses_d47aa92d3ffe1xBLOZ7Rzx4P4b`), verify world unchanged since S, apply patch, run new test + affected suites + hygiene. Then world → Agent M phase 2.
- [ ] HUD follow-up after HUD 3e report: `test_skirmish_hud_*`, `test_qa_hud_real_clicks`, `test_skirmish_match` direct placements need prereq fixture setup; also HUD 3D building tiles + names request queued (`HUD_BUILDING_TILES_3D_NAMES_CONTRACT.md`).

## Agent G building grounding REPORTED 20:15
- [x] `building_grounding.gd` (SKIRT_DEPTH 1.0, SLAB_MARGIN 0.12, WALL_MARGIN 0.06, SLAB_TOP 0.02, SKIP campfire/field/requires_water; unified 84-tri ArrayMesh: slab+inset skirt+corner stones, neutral `building_foundation_stone`), `building_entity.gd` `_insert_foundation` in `_ensure_visuals`+`_rebuild_visuals`; tests `test_building_grounding` (6) + `test_building_entity_foundation` (5), snippets `docs/integration/building_grounding.md` (§1 `_spawn_building` anchor, §2 `_create_ghost` foundation for Agent B 2a — placer now free); screenshots `/tmp/opencode/building_grounding/` before/after inspected by agent (caravanserai/workshop/grand_bastion/tavern/barracks/walls). 2 expected failures in `test_building_prerequisites_world` until B 2b patch lands.
- [ ] Lead to inspect key after PNGs + rerun tests after B 2b. Optional later: placer ghost foundation snippet.

## Agent E map-edge backdrop REPORTED 20:18
- [x] `valley_backdrop.gd` rewritten (779 ln): BackdropHills 31 rings×128 seg to 395 m (ring 0 hugs terrain border -0.02, edge grass color), BackdropTreeLine mixed clump belt 3.6–92 m (duel 48.6k verts / 16.2k tris, huge 86k/28.7k), BackdropPeaks 55 layered mountains 91–253 m out 16–42 m + snow caps, 7 size-aware clouds; `valley_ground.gd` backdrop gradient stops retuned for 4 biomes + cloud/snow tint caching; NEW `test_backdrop_edge.gd` (6), `docs/integration/backdrop_edge.md`; agent ran 49 tests 0 failed. Lead viewed after_duel_nw_wide/se_opposite/center_wide/huge_edge/horizon_far/desert_edge: massive improvement — seamless meadow + mixed forest belt + far snow peaks; biome desert consistent; real-match edge shot + lead test rerun pending.

## Reconnect ENet rerun (lead, 20:12–20:19)
- `run_dedicated_reconnect_test.sh` (port 47872) → alpha/beta exit 0, shell PASS (after lead overlay wording fix).
- `run_duel_network_test.sh` (port 47874) → host/client exit 0, shell PASS.
- `run_dedicated_server_test.sh` initially failed on alpha rematch phase: beta left mid-rematch before alpha finished the rematch scene hand-off → alpha received forfeit/room_waiting while still loading. Lead fixed test race in `tests/multiplayer/dedicated_client_runner.gd`: alpha writes `user://dedicated_rematch_sync_<port>.ready` once live in rematch, beta waits for it before leaving. Port 47877 → alpha/beta/gamma exit 0, shell PASS. All 3 ENet suites green.

## Agent S sheep phase 2 REPORTED 20:10 (lead verified)
- [x] `skirmish_world.gd` livestock ownership tick (nearest active player within 9 m, hysteresis, 0.5 s), tint/signal/feedback, `request_carry_sheep`, `_tick_carry_task`, `_sync_carried_livestock_nodes`, `_drop_carried_sheep`/`_drop_all_carried_sheep` wired to move-arrival/stop/re-task/death/conversion/match-end, hostile sheep gather guard, own/allied/carried sheep attack protection, placement ignores carried sheep, APIs `get_livestock_owner`/`get_owned_sheep_ids`/`is_sheep_carried`/`get_carrying_worker_id`; `skirmish_input_controller.gd` right-click carry + Ctrl (`force_gather` in project.godot) butcher; NEW `test_sheep_domestication_world.gd` (15), legacy updates in `test_harvest_world`/`test_battlefield_visuals`/`test_skirmish_match`; `docs/integration/sheep.md` phase-2 notes. Agent ran 120/0. Lead reran combined 64 tests 0 failed (suites: backdrop_edge, environment_visuals, biome_grounds, sheep_domestication_world, livestock_rules, sheep_presentation, building_grounding, building_entity_foundation). `resource_node_entity.gd` untouched (997).
- [ ] Remaining: AI hostile-sheep filter (assigned to B 2b), HUD selection card sheep owner/hint + "Carrying sheep" (snippet §5/§7 → Agent U).

## Building grounding + backdrop lead verification (20:20)
- Lead viewed `/tmp/opencode/building_grounding/before_low_caravanserai.png` vs `after_low_caravanserai.png`: plinth fills gap, no floating corner. Foundation math/entity tests pass in combined run.
- Lead ran real-match edge harness (`/tmp/opencode/diag_map_edge_real.gd` → `/tmp/opencode/map_edge_real/edge_duel_nw_wide.png`, `duel_center_wide.png`) on `skirmish_match.tscn`: seamless meadow→forest belt→far hazy peaks, no flat apron/seam/cones; RTS camera framing clean. Combined run green.

## Launched 20:20
- Agent B phase 2b (`ses_d477b4563ffeIEU65FcsAJJDtO`): OWNS `skirmish_world.gd` + `skirmish_build_placer.gd` + `skirmish_ai_controller.gd`: apply prereq world patch (adapt to sheep code), `_spawn_building` `BuildingGrounding.sample_anchor_y`, placer ghost foundation, AI hostile-sheep gather filter, tests + docs. Then world goes to Agent M phase 2.
- Agent C phase 2 (`ses_d4779d7b9ffewRth0BchL4qevb`): chat relay/registry/bridge/server/client + lobby card + dedicated duel panel, `ChatPanel` split to ≤~940 lines, tests + ENet + shots `/tmp/opencode/chat/phase2/`. OWNS networking/lobby/duel/chat files; NOT skirmish HUD/match.
- HUD 3e still ACTIVE (`ses_d48508cf3ffeokAbCSMT4moIlF`); on report → verify → HUD follow-up 3D building tiles + names → Agent U phase 3 (offline match setup + fog/auto-attack wiring + sheep HUD text + offline chat band rect + screenshots).

## Agent B phase 2b REPORTED 20:24 (lead verified)
- [x] World: prereq enforcement live (`can_build_building`, `get_building_prerequisites`, `get_missing_prerequisites`, `has_building_prerequisites`, `get_building_role_summary`, 4-key placement result `missing_prerequisites`, error messages; no spend on blocked), sheep guard preserved in `can_place_building`; `_spawn_building` anchors via `_building_anchor_y` → `BuildingGrounding.sample_anchor_y` (center fallback). Placer: ghost `Foundation` first child (skips field/water/campfire, ghost material, shadows off) + ghost Y matches anchor. AI: `_is_hostile_owned_live_sheep` filter in `_node_matches_kind`/`_nearest_node_matching`/`_assign_idle_workers` (neutral/own/allied/carcass valid; no carry AI). Docs §G + sheep §7 updated.
- Lead reran: 71 tests 0 failed (`test_building_prerequisites_world` 8, `test_sheep_domestication_world`, `test_building_grounding`, `test_building_entity_foundation`, `test_harvest_world`, `test_auto_attack_world`, `test_fog_of_war_world`, `test_building_prerequisites` unit, `test_code_hygiene` 4/4) + validator PASSED 0 errors/7 warnings. Agent B ran broader sets 0 failed incl. `test_skirmish_match` 23/0.
- [ ] Lead: rerun grounding screenshot harness with anchored spawn to visually confirm heights; then Agent M phase 2 launched (`skirmish_world.gd` + AI + placer free).

## Launched 20:27
- Agent M phase 2 (`ses_d4776cec8ffegzQ1VdehopA8Tv`): OWNS `skirmish_world.gd`, `skirmish_ai_controller.gd`, `skirmish_build_placer.gd` (if needed) + new `test_multiplayer_world.gd`; 4p FFA/2v2/8p huge, active-player loops, diplomacy, shared allied vision, elimination/team victory, AI per player, preserve sheep/prereq/visibility/auto-attack; tests + docs. After M → Agent N phase 4 (needs Agent C phase 2 done too).
- Lead anchored-grounding screenshots (20:29): reran Agent G harness with new `_spawn_building` anchor → `/tmp/opencode/building_grounding_anchored/anchored_*.png`. All 7 test buildings bury=0.00 (anchor = highest footprint sample), gap_down 0.12–0.67 m covered by 1.0 m skirt; inspected `anchored_low_caravanserai`, `anchored_low_grand_bastion`, `anchored_rts_cluster`: plinths seated, no floating/sunk corners, natural stone base on slopes.


## Agent C chat phase 2 REPORTED 20:45 (lead verified 20:55)
- [x] Chat relay/history resync, lobby + duel chat UI, ENet `run_chat_network_test.sh` PASS (agent), docs/integration/chat.md rewritten.
- [x] Lead re-ran 10 suites (corrected 2 paths: test_chat_panel is in tests/integration, test_dedicated_reconnect_flow in tests/integration): 76 tests, 0 failed. ENet suites re-run in QA round 3.

## Lead nation hero mode (in progress 20:56)
- [x] Data/rules/catalog/validator + 37 tests green; input actions `toggle_hero_mode` (T), `hero_sprint` (Shift), `hero_attack` (LMB); `hero_third_person_controller.gd` + `hero_mode_overlay.gd` (probe green, shots `/tmp/opencode/hero_mode/nation_select_1600.png`); `tests/integration/test_nation_hero_world.gd`, `tests/integration/test_hero_mode.gd` written.
- [ ] PENDING APPLY (blocked on Agent M `skirmish_world.gd`): `/tmp/opencode/hero_world_patch.py` then run hero world/match suites.
- [ ] PENDING APPLY (blocked on HUD agent `skirmish_match.gd`): `/tmp/opencode/hero_match_patch.py` (+ `heroes_enabled: true` option).

## Lead ordered wall construction (Age-of-Empires-style chained walls) (in progress 20:56)
- [x] `scripts/domain/construction/wall_line_planner.gd` + `tests/unit/test_wall_line_planner.gd` (6 tests green).
- [x] Tests written (not run yet): `tests/integration/test_wall_line_building.gd`, `tests/integration/test_wall_line_match.gd`.
- [x] Dry-run verified patch scripts: `/tmp/opencode/wall_line_world_patch.py` (after hero patch), `/tmp/opencode/wall_line_placer_patch.py`, `/tmp/opencode/wall_line_input_match_patch.py` (`DRYRUN_ROOT` supported).
- [ ] PENDING APPLY after Agent M: wall world patch (batch `request_build_wall_line`, wall join tolerance 0.05, chain auto-continue, push-out on wall completion).
- [ ] PENDING APPLY after HUD agent: placer + input + match patches (drag = line, click = single wall, hint text, wall_line_placed refresh).


## Sheep movement audit (Agent S) REPORTED 21:00, lead verified 21:03
- [x] `SheepBehavior` domain FSM (378 ln), entity/animator/livestock hooks; sheep suites 64 tests (agent), lead re-ran 46 domain/presentation tests 0 failed.
- [x] Snippet 4 applied to `skirmish_animation_controller.gd` (gait ratio via `get_behavior_speed_ratio`).
- [ ] PENDING APPLY after Agent M: `/tmp/opencode/sheep_world_patch.py` (ground_height context, `note_threat` on damage, distressed sheep skip ownership tick) — dry-run verified after hero+wall patches.
- [ ] Concurrent `data/ages` + `data/worker_specializations` edits caused red tests in `test_battlefield_visuals`, `test_skirmish_match`, `test_skirmish_world` — re-run after Balance + WorkerSpec report.


## HUD 3D building tiles + names (HUD agent) REPORTED 20:58, lead verified 21:01
- [x] `BuildingThumbnailCache`, `SkirmishCommandMenuTiles`, 72x80 tiles with 3D thumbnails + names + cost strips; tests `test_building_thumbnail_cache` (5), `test_hud_building_tiles` (5), `test_skirmish_hud_icons` (6), `test_match_hud` (6), `test_skirmish_hud_roster` (5), `test_skirmish_hud_visibility` (10), `test_skirmish_hud_pass3b` unit (3), `test_skirmish_hud_contextual` (3), `test_qa_hud_real_clicks` (3), hygiene (4) green per agent.
- [x] Lead inspected `/tmp/opencode/hud_building_tiles/worker_build1_1600.png` + `watchtower_upgrade_1600.png`: 3D building thumbs, names under tiles, cost strips, upgrade tile good.
- [x] Lead ran hygiene + pause_menu + building_thumbnail_cache + hud_building_tiles + qa_hud_real_clicks + match_animations: 23 tests 0 failed.
- [ ] Stale-data integration failures (`test_integrated_command_menu` 1, `test_skirmish_hud_pass3b` 2, `test_skirmish_match` 3, `test_nation_world` 1) — fix after Balance + WorkerSpec settle.

## Duel removal (Agent D) REPORTED 21:00
- [x] Menu entries/scenes/scripts/flags/tests removed; dedicated flow + shared duel services kept; 31 targeted + 191 related tests green (agent), dedicated/reconnect ENet PASS (agent), screenshots `/tmp/opencode/duel_removal/menu_*.png`.
- [ ] Lead verify main_menu/qa clicks/hygiene in QA round 3.

## Worker specialization pending HUD patches APPLIED by lead 21:04
- [x] `skirmish_hud_format.gd`: `format_specialization_drawback`, `format_specialization_terms`.
- [x] `skirmish_match.gd`: `_worker_specialization_definition`, `_specialization_drawback_summary`, `_worker_specialization_tradeoff_text`, `drawback_summary` in options, tradeoff line in `_unit_status_text`.
- [x] `skirmish_hud.gd`: `_fill_worker_tab` spec tiles show Advantage/Drawback terms, fee cost, unaffordable dim + hint.
- [x] Lead ran worker-spec suites + hud_icons + hygiene + match_animations: 31 tests 0 failed.


## Worker specializations paid + drawbacks (Agent W) REPORTED 21:02, lead verified 21:04
- [x] 7 specs have fees + drawbacks; `worker_specialization_definition.gd`, `.tres`, `skirmish_unit_entity.gd`, `skirmish_tech_bonuses.gd`; new `test_worker_specialization_costs.gd` (12).
- [x] Lead applied `/tmp/opencode/worker_spec_hud_patch.py` (skirmish_match/hud/hud_format) and ran spec suites + hygiene: 31 tests 0 failed.
- [ ] Known gaps: Scholar research speed + Trader trade bonus not consumed by live world; AI pays fees without budgeting (Ironvale AI trains Ironbreaker after 300 s horizon — probe passed at 700 s; revisit with Balance/M).

## Stale age-data tests fixed by lead 21:03-21:05 (data-driven expected values)
- [x] `test_skirmish_match.gd` age cap 70 s → 23/23 green.
- [x] `test_integrated_command_menu.gd` reads Feudal cost/time from `get_next_age_definition` → 5/5 green.
- [x] `test_skirmish_hud_pass3b.gd` (integration) data-driven age/upgrade costs + top-up → 7/7 green.
- [ ] `test_nation_world.gd::test_ironvale_ai_builds_forgehold_and_trains_ironbreaker` fails at 300 s (passes at 700 s) — AI pacing after spec fees; decide AI budget fix vs horizon after Agent M + Balance.

## Hero match patch APPLIED 21:05 (skirmish_match.gd; wall placer/input/match already applied 20:58)
- [x] `skirmish_match.gd` 2126 ln, `--import` + `--check-only` clean; `test_skirmish_match` + `test_pause_menu` + `test_code_hygiene` 32 tests 0 failed.


## Agent M phase 2 REPORTED 21:09, world patches APPLIED 21:12
- [x] Agent M: roster multiplayer world + per-player AI + allied-safe combat/vision + elimination/victory; `test_multiplayer_world.gd` (7); world 5016 ln after lead patches.
- [x] Lead applied in order: `/tmp/opencode/hero_world_patch.py`, `wall_line_world_patch.py`, `sheep_world_patch.py` to `skirmish_world.gd`; `--import` + `--check-only` clean.
- [x] Hero match patch applied to `skirmish_match.gd` (2126 ln). Wall placer/input/match patches applied 20:58.
- [x] `test_hero_mode.gd` + `test_wall_line_match.gd`: 9 tests 0 failed. `test_nation_hero_world.gd`: 8 tests 0 failed (fixed signal connect order + `_ground_height_at`). `test_wall_line_match`: `_ground_height_at` call fixed. `WallLinePlanner.MAX_WALL_LINE_SEGMENTS` alias added.
- [x] `test_code_hygiene` green; `skirmish_match` 23/23 (after data-driven age cap 70 s); `test_integrated_command_menu` 5/5, `test_skirmish_hud_pass3b` integration 7/7 (data-driven age/upgrade costs).
- [x] Wall chain single-worker bug fixed 21:22: `request_build_wall_line` only calls `assign_build` for a worker's first site; remaining sites go through `_wall_chain_queues`/`_continue_wall_chains` (previously last site got assigned, breaking sequential order).
- [x] `test_fog_of_war_world.gd` DEFAULT_OPTIONS updated with `heroes_enabled: false`; `test_wall_line_building` locked-batch wood expectation data-driven (was hard-coded 400, start wood 200).
- [x] 21:25 wall chain fix verified: `test_wall_line_building.gd` 7/7 green (also fixed `_tick_build` in `skirmish_worker_service.gd` stopping the worker after `handle_building_completed` reassigned it to the next chain site). `test_fog_of_war_world.gd` 7/7 green.
- [x] Hero screenshots taken 21:20 (`/tmp/opencode/hero_mode/01..05*.png`, inspected 01 + 04).
- [x] Wall screenshots taken 21:24 (`/tmp/opencode/wall_line/01_wall_drag_preview.png` 4 green ghosts, `04_wall_line_done.png` built chain; inspected). Minor: placement-start feedback banner still says old "left-click valid ground" wording for walls while detail hint says drag a line — polish after RALLY.
- [x] Docs: `docs/integration/hero_mode.md`, `docs/integration/ordered_walls.md` created; GAME_DESIGN/TESTING updates pending (avoid concurrent Balance edits).

## Git (user request 21:21 "arada git commit ve git push yap")
- [x] Repo `/home/a/test/game/.git` has no commits; initial commit `88122e6` created (all files, `.godot/` ignored).
- [ ] `git push` fails: no remote configured (`git remote -v` empty). Need remote URL from user; commit periodically in the meantime.

## NEW USER REQUEST WAVE (21:19-21:21) — 6 agents launched
- RALLY `ses_d474549dbffetwTvNSMNMntQea`: rally points (select building + RMB ground → produced units move there) + worker inventory display + RMB drop-off deliver. Owns skirmish_world.gd, skirmish_input_controller.gd, skirmish_match.gd, skirmish_worker_service.gd, new scripts/tests, docs/integration/rally_and_delivery.md.
- VISUALS `ses_d47453a81ffeNaIJfxhhA0fdJA`: aura visuals for has_aura() buildings + staged construction models changing with progress. Owns building_entity.gd + new presentation scripts/tests, docs/integration/building_visuals_aura_construction.md.
- ANIM `ses_d47452a13ffeB6O6Gjh7SYOU9o`: worker work animations fix, screenshot-verified to 10/10. Owns procedural_animator.gd (<=1000, extract), skirmish_animation_controller.gd, worker_tool_rig.gd, new worker_work_animator.gd, docs/integration/worker_work_animations.md.
- ICONS `ses_d47450d7cffe4Gx2nngKr0PjNZ`: all command-menu icons 3D-rendered + prettier upgrade tiles. Owns building_thumbnail_cache.gd, new icon cache, skirmish_command_menu_tiles.gd, skirmish_command_menu.gd, skirmish_hud.gd, skirmish_hud_icons.gd, HUD tests, docs/integration/all_3d_icons.md.
- SETUP `ses_d4744f3f4ffekBvZHhotwJjinc`: game setup settings page (fog only there, not changeable in-match) + map size & seed on nation select. Owns nation_select*, new game_setup scene/script, game_settings.gd, match_setup_state.gd, settings_overlay.gd, main_menu if needed, tests, docs/integration/game_setup.md; match snippet for lead (skirmish_match.gd owned by RALLY).
- BALANCE `ses_d476cad88ffeGIUVWvvbguflhV` (resumed): user "çağ geçme ve asker üretim maliyetlerini düzelt" — tune age costs + unit production costs + AI pacing + remaining red tests (test_battlefield_visuals, test_nation_world, test_skirmish_naval, test_spawn_position_avoids_completed_walls). Owns data/ages, data/units costs, skirmish_ai_controller.gd, balance tools/tests/docs.
- Lead next: wait for RALLY -> apply SETUP match snippet + verify hero/wall regressions; verify each agent's tests+shots; docs GAME_DESIGN/TESTING; QA round 3; commits.

- ATMOSPHERE `ses_d47408ebdffe56wqvRVP9xSlnx` (launched 21:27, user "oyun atmosferi ve hissiyatına ekran görüntüsü ayarak puan ver. 10 farklı kategori aç ve puanla. hepsinden 10/10 alana kadar güzelleştir."): 10-category screenshot audit + atmosphere polish. Owns scenes/match/skirmish_match.tscn (env/sun), scripts/presentation/environment/*, effects/*, fog/*, camera, audio, content model factories, battlefield_vfx/combat feedback/tree felling FX, test_valley_map; docs/ATMOSPHERE_REVIEW.md + docs/integration/atmosphere_polish.md; shots /tmp/opencode/atmosphere/. Do NOT edit HUD/menu/match.gd/entity/animator files. Final combined re-shoot after other agents land (lead follow-up).
- HERO-CAM `ses_d473e6e54ffeW8Y03OZikZWJst` (launched 21:30, user "hero modunda performans düşüşü sorunlarını azalt. ve kamera açısını düzelt. ekran görüntüsü alarak puanla ve 10/10 olana kadar iyileştir"): benchmark RTS vs hero FPS/draw calls, optimize hero controller/overlay/visibility culling, redesign third-person camera framing, screenshot scoring until 10/10. Owns hero_third_person_controller.gd, hero_mode_overlay.gd, visibility_culling_controller.gd, new perf/camera scripts, test_hero_mode.gd + new tests, docs/integration/hero_camera_performance.md + docs/HERO_CAMERA_SCORE.md; shots /tmp/opencode/hero_camera/. skirmish_match.gd owned by RALLY -> lead applies snippet after RALLY.
- OPEN-MAP `ses_d473c1082ffe4zL3cLUWzt8Cnj` (launched 21:34, user "haritaları daha açık alan muharebesi yapmaya uygun hale getir. kaynakları azaltma harita boyutlarını arttır."): bigger presets + default Test Valley, open-field layouts (fewer/smaller edge forests, wide lanes, fewer chokepoints, broad fords), resources NOT reduced and scaled up with size, openness metric + tests, overview shots /tmp/opencode/open_maps/, docs/integration/open_field_maps.md. Owns scripts/domain/maps/*, data/maps/test_valley.tres, map tests. ATMOSPHERE told not to edit map layout files; Balance final re-baseline needed after Test Valley grows; world legacy fallback bounds/camera zoom snippet -> lead.


## VISUALS (aura + construction stages) REPORTED 21:34, lead verified 21:38
- [x] `building_aura_visual.gd` (503 ln) + `building_construction_visual.gd` (426 ln) + `building_entity.gd` (565 ln); data: `healing_shrine.tres` & `dawnspire_sanctum.tres` get `aura_ability_id = &"ability.healing_aura"` (lead approved).
- [x] New tests `test_building_aura_visual` (8) + `test_building_construction_stages` (5) → 13/13 green; lead re-ran 13/13. `test_building_entity_foundation`, `test_building_grounding`, `test_procedural_animation_binder` green.
- [x] Lead inspected `/tmp/opencode/building_aura_construction/aura_03_both_rts.png` (green aura rings around Healing Shrine + Dawnspire Sanctum, none on barracks) and `constr_45_pct.png` (low plaster walls + wooden scaffold/ladders) — looks good.
- [x] Lead fixed validator regression introduced by VISUALS `const ABILITY_PATHS` dict (validator treated it as a content registry covering data/abilities → 6 `registry_unregistered_file` errors): removed const, canonical path resolved in `_resolve_ability_definition()`; validator PASSED (0 errors, 6 pre-existing warnings); `test_qa_content_integrity` + aura tests + hygiene 16/16 green.
- [ ] `test_building_progression.gd` red from Balance's concurrent age/research changes (Balance owns).


## SETUP REPORTED 21:35, lead verified 21:40
- [x] Game Setup page (`scenes/menus/game_setup.tscn` + `game_setup.gd`), `match_setup_bar.gd` (nation_select header: Game Setup button, 2P/4P/6P/8P/HUGE chips, seed field + Roll, rule summary), `settings_overlay.gd` MATCH RULES removed. Fog only changeable in Game Setup; match gets Start-time snapshot through `MatchSetupState`.
- [x] Tests: lead ran `test_match_setup_state`, `test_game_settings`, `test_settings_menu`, `test_nation_select`, `test_game_setup_page`, `test_main_menu`, `test_qa_menu_clicks`, `test_pause_menu` → 63/63 green. Agent ran 66/66 incl. menu visuals + hygiene 4/4. Shots `/tmp/opencode/game_setup/*.png` (6) inspected.
- [ ] PENDING: apply `docs/integration/game_setup.md` section "Wiring skirmish_match.gd" (field `_match_options`, `resolve_match_plan` + conditional `MapGenerator.generate_for_match`/`rebuild_for_definition`/camera bounds, `configure(..., _match_options)`, optional map-size HUD title) AFTER RALLY reports (RALLY currently owns skirmish_match.gd).

## RALLY status 21:40
- [x] Doc `docs/integration/rally_and_delivery.md` landed (21:32): rally point (server validated, 3D flag marker, produced units move on spawn, naval land/water rules), worker Carrying line + world-space carry badges, right-click drop-off delivery with resume; wall placement banner mentions drag line. Wall chain guard still present (world line 2751 + worker service).
- [x] Lead ran rally suites `test_rally_point_world` + `test_rally_and_delivery_match` → 9/9 green. Waiting for RALLY's formal completion message before applying SETUP match snippet.


## 21:37 NEW USER REQUEST: "gölge shader ve ışıklandırmaları iyileştir. ekran görüntüsü alarak puanla ve 10/10 olana kadar devam et. Oyunun genel olarak görselliğini arttırmaya çalış."
- Routed as follow-up to ATMOSPHERE agent (`ses_d47408ebdffe56wqvRVP9xSlnx`) since it owns scenes/match/skirmish_match.tscn env/sun, scripts/presentation/environment/*, effects/*, content model factories and docs/ATMOSPHERE_REVIEW.md.
- Requested: 10-category scorecard must explicitly include "Shadow quality & grounding" (directional shadow settings/splits/bias/blur/fade, contact shadow shader under units/buildings/trees, no acne/peter-panning/popping) + "Lighting & sky mood" (tonemap/ambient/SSAO/glow/fog); custom contact shadow shader under scripts/presentation/effects/; shadow max distance scaled to growing maps; overall visual boost; keep hero-mode perf acceptable (HERO-CAM); re-shoot every round into /tmp/opencode/atmosphere/.
- Agent already editing scene + valley_ground/water/backdrop (21:35-21:36); baseline shots 22 in /tmp/opencode/atmosphere/. Final combined re-shoot after other agents land.


## 21:41-21:44 NEW USER REQUESTS (2)
### A) "harita dışına çıkma hatalarını gider. haritanın bittiği yerde siyah hiçlik olsun ve gidilemesin."
- Confirmed real bug: `SkirmishWorld.request_hero_move_input` (~4820) has no bounds clamp → third-person hero walks off map; per-tick movement via `advance_towards` also unguarded.
- BOUNDS agent `ses_d47324ed2ffeHhGqdjooXoHmkm` launched 21:40: authoritative bounds clamp (hero input + per-tick all units/sheep/ships), new `scripts/presentation/bounds/map_edge_void.gd` pure-black unshaded void ring from playable_bounds perimeter outward + hides map `Backdrop`, attached from skirmish_match.gd after map rebuild; tests `test_map_bounds_void.gd`; shots `/tmp/opencode/map_void/`. Owns skirmish_world/worker_service/input/build_placer/match.gd/new bounds scripts. Preserve SETUP wiring + wall-chain fixes.

### B) "harita oluşturma türleri oluştur ve harita seçim ekranı olsun. bu seçilen türe göre adalı göletli denizli vb haritalar oluştur. haritaları genişletilebilir şekilde modüler yapıya bağla."
- Contract: `MapArchetype` base + `MapArchetypeRegistry` (get_ids/get_archetype/normalize/get_label/get_description/get_tags/get_preview) in scripts/domain/maps/; archetypes: mainland (default), ponds, island, sea, + extra (desert/marsh); MapDefinition new fields `map_type_id`, `extra_water_centers/radii`, `land_centers/radii` (ocean outside islands), helpers `has_ocean()`, `get_water_bodies()`; `MapGenerator.generate_for_match(seed,size,players,base,map_type_id)`.
- OPEN-MAP `ses_d473c1082ffe4zL3cLUWzt8Cnj` resumed 21:42: domain archetypes/modular architecture + MapDefinition+TerrainShape extension + tests + overview shots `/tmp/opencode/map_types/` + `docs/integration/map_archetypes.md` (after its current open-field/larger-map work).
- SETUP `ses_d4744f3f4ffekBvZHhotwJjinc` resumed 21:43: `MatchSetupState.map_type_id` + NEW full-screen `scenes/menus/map_select.tscn` + procedural preview cards + Game Setup/header integration + tests + shots `/tmp/opencode/map_select/`.
- ATMOSPHERE notified 21:44: render ocean plane + multiple ponds + island shores in valley_water.gd (split under 1000 lines; currently 1011), read new MapDefinition fields defensively; map edge void hides Backdrop in-match.
- BOUNDS notified: keep MapEdgeVoid archetype-agnostic (void at playable_bounds for all types), leave SETUP match wiring block for lead's later map_type_id patch.

## Lead integration/verification 21:41-21:44
- SETUP `skirmish_match.gd` wiring applied 21:38 (import clean): `_match_options` field, `MatchSetupState.resolve_match_plan` + conditional `MapGenerator.generate_for_match`/`rebuild_for_definition`/camera bounds, `configure(..., _match_options)`. Optional HUD title change SKIPPED (would break tests expecting "Test Valley #317 | ..." format).
- RALLY reported 21:39: rally + delivery landed; 9/9 new tests, lead verified 9/9 earlier; wall-chain fix intact; input controller 978 ln.
- ICONS reported 21:36 + lead verified 21:39: all command-menu icons 3D via new `icon_thumbnail_cache.gd`(123)/`icon_prop_factory.gd`(335)/`icon_prop_emblem_factory.gd`(539) + premium upgrade tile; `test_all_icon_thumbnails` etc. green; shots `/tmp/opencode/all_3d_icons/` (57 PNGs).
- Fixed `test_skirmish_hud_contextual.gd` fixture: fog disabled in `_spawn_match` (new bigger Test Valley puts enemy spawns beyond vision so selection rejected enemy) → suite green again.
- Known test breakage from bigger map/balance costs (in triage): `test_skirmish_match.gd` stale cost/label/count expectations + fog-hidden enemy fixtures + 1280×720 isolation; `test_wall_line_match` single-confirm fixture overlaps chain end on open ground; `test_nation_select` 1280×720 isolation leak after `test_integrated_command_menu`; HERO-CAM told `test_hero_mode` LMB-strike test failing mid-iteration; `test_skirmish_world` AI/drill/map bounds assertion (Balance owns).


## 21:48 NEW USER REQUEST: "başlangıçtaki kamp ateşi yerine town center koy. kamp ateşi ayrı yapı olarak devam etsin ve farklı bir amacı olsun."
- TOWN-CENTER agent (resumed ICONS session `ses_d47450d7cffe4Gx2nngKr0PjNZ`) launched 21:48: NEW `data/buildings/town_center.tres` (start & victory building, trains workers, drop-off all, hosts ages, pop +15, HP ~1600, cost ~350w/120s); `campfire.tres` repurposed as cheap forward heal/vision outpost (heal_per_second 3.0 via existing world building heal tick, aura_ability_id `ability.campfire_warmth` + new `data/abilities/campfire_warmth.tres`, prerequisite town_center, no drop-off/train/age); registry ROOT_BUILDING_ID→town_center + TC path entry; age_definition default host→town_center; new Town Center low-poly model wired into structure/core-hall/placeholder factories; HUD format/icons/thumbnail support; tests `test_town_center_world.gd` + content count tests 34→35; shots `/tmp/opencode/town_center/`.
- Hot files owned by active agents → TOWN-CENTER writes exact anchored patches in `docs/integration/town_center_and_campfire.md`: `skirmish_world.gd` start spawn line ~867 + victory check ~4475 (BOUNDS active), `skirmish_ai_controller.gd` heart/rebuild/protect/victory/assault + optional campfire (BALANCE active), `data/ages/*.tres` host_building_id (BALANCE active), stale tests list.
- BALANCE notified 21:49: switch data/ages host to town_center, AI heart logic to town_center (+ optional campfire forward post), update owned 34-building/host/prereq tests.
- ATMOSPHERE notified 21:49: don't revert TOWN-CENTER's model-factory/aura entries.
- Test triage 21:47: `test_skirmish_match.gd` alone = 23 tests, 10 failed: stale unit costs/counts (Militia 50/15 etc.), fog-hidden enemy fixtures on bigger map, minimap/resource-count/bounds assertions pinned to old Test Valley. Deferred to one consolidated test-fixture repair pass AFTER TOWN-CENTER + BOUNDS + OPEN-MAP land (avoid fixing twice). `test_skirmish_hud_contextual` fixed (fog off) and green. `test_wall_line_match` single-click fixture fix delegated to OPEN-MAP; `test_nation_select` isolation leak delegated to SETUP.


## 21:53 NEW USER REQUEST: "heroların ranged saldırı yeteneği olsun (ok atma gibi) hero modunda nişan alarak kullanabilelim."
- HERO-RANGED agent `ses_d472f40ffffeB81e9ymFhdxOBk` launched 21:53: data-driven ranged fields on HeroDefinition + all 7 hero .tres (arrow/bolt/dagger/javelin variants), `scripts/domain/heroes/skirmish_hero_ranged_rules.gd`, authoritative `scripts/application/services/hero_ranged_attack_service.gd` (cooldown, aim-cone/hostile pick, in-flight shots, delayed damage via world pipeline, signals), new `scripts/presentation/heroes/hero_ranged_projectile_fx.gd` (pooled projectile + trail FX), project.godot `hero_ranged_aim` action (RMB), tests `test_hero_ranged_rules.gd` + `test_hero_ranged_attack.gd`, doc `docs/integration/hero_ranged_attack.md` (exact skirmish_world.gd hook patch + HERO-CAM controller/overlay contract), shots `/tmp/opencode/hero_ranged/`.
- Integration plan: world hook patch applied by lead (or BOUNDS) after BOUNDS reports (world currently owned by BOUNDS); hero-mode aiming input/crosshair/cooldown UI wired by HERO-CAM after its current camera/perf report (resume session `ses_d473e6e54ffeW8Y03OZikZWJst` with HERO-RANGED contract); match.gd adds FX node.


## 21:55 User follow-up to HERO-CAM: "hero modunun kamera açısını gta tarzı hare getir. arkasından bakak yerine arka üstten baksın."
- Routed to active HERO-CAM session (`ses_d473e6e54ffeW8Y03OZikZWJst`): elevated above-behind GTA-style follow camera (boom raised, default pitch ~-22..-32° downward, hero lower-third/lower-center, look-ahead, FOV ~65-75, zoom/pitch clamp/collision safe), add scoring category + re-shoot before/after until 10/10; keep perf benchmark + test_hero_mode green in scope.


## 21:50-21:57 SETUP map selection screen REPORTED 21:51, lead verified 21:57
- [x] `MatchSetupState.map_type_id` (+ `MapTypeCatalog` adapter, default mainland), `resolve_match_plan(..., map_type_id)` returns `map_type_id`; NEW `scenes/menus/map_select.tscn` + `map_select.gd` + `map_preview.gd` (procedural schematic cards for 5 archetypes: Mainland Valley, Ponds Plain, Island, Sea Archipelago, Desert Oasis); Game Setup "HARİTA TÜRÜ" card + summary; Nation Select header summary/status; layout tests hardened against stretch leak.
- [x] Lead verified: `test_map_select` (8) + `test_match_setup_state` (14) + `test_game_setup_page` (7) + `test_nation_select` (10) = 39/39 green. Agent ran 77/77 incl. menus, hygiene 4/4. Shots `/tmp/opencode/map_select/` (8 PNGs); lead inspected `map_select_1600x900.png` — polished card grid, Turkish labels, tags, selected highlight. Minor polish note: archetype preview land colors all greenish (desert preview not sandy) — optional.
- [x] OPEN-MAP registry + 5 archetype modules landed on disk (`map_archetype.gd`, `map_archetype_registry.gd`, `map_archetype_builder.gd`, `scripts/domain/maps/archetypes/{mainland,ponds,island,sea,oasis}_archetype.gd` 21:46-21:52); map_archetypes.md + overview shots still pending OPEN-MAP report.
- [ ] PENDING lead patch: `skirmish_match.gd` map_type_id wiring per updated snippet in `docs/integration/game_setup.md` (4th resolve_match_plan arg, 5th generate_for_match arg, `match_type_id != MapArchetypeRegistry.DEFAULT_ID` rebuild condition) — apply AFTER BOUNDS reports (BOUNDS currently owns skirmish_match.gd for MapEdgeVoid attach).
- Note: SETUP leak-order check saw 4 failures in non-owned `test_integrated_command_menu.gd` ("null campfire controls from other in-progress work") — triage after TOWN-CENTER lands.


## 21:56 HERO-RANGED REPORTED 21:55, lead verified unit/FX/validator; world hook pending BOUNDS
- [x] Files: `hero_definition.gd` + 7 `data/heroes/*.tres` ranged profiles (Knight bolt 26/16m/2.0s, Crimson Knight bolt 28/18/2.1, Ironvale Warden bolt 16/14/2.2, Thornwood Huntmaster arrow 24/26/1.25, Dunescar Sandblade dagger 18/13/0.7, Aurelith Dawnmarshal javelin 19/17/1.5, Vanguard javelin 12/15/1.4; all pierce); NEW `skirmish_hero_ranged_rules.gd`, `hero_ranged_attack_service.gd` (cooldown, aim-cone pick with fog check, miss allowed, delayed damage via `apply_hero_ranged_damage`), `scripts/presentation/heroes/hero_ranged_fx_factory.gd` + `hero_ranged_projectile_fx.gd` (pooled arrow/bolt/dagger/javelin + additive trail + impact, binds `world.get_hero_ranged_service()`), `project.godot` `hero_ranged_aim` (RMB/button 2; fire reuses `hero_attack` LMB). Tests `test_hero_ranged_rules.gd` (11), `test_hero_ranged_attack.gd` (8: 7 world + 1 FX pool). Doc `docs/integration/hero_ranged_attack.md` §3 world patch, §4 HERO-CAM contract.
- [x] Lead verified now: `test_hero_ranged_rules` 11/11 green; content validator PASSED 0 errors (6 warnings; abilities now 9 resources); shot `/tmp/opencode/hero_ranged/01_projectiles_midflight.png` inspected (4 distinct projectiles + impact flashes + labels). Agent verified isolated world-patch copy 19/19 and hygiene 16/16.
- [x] Prepared `/tmp/opencode/apply_hero_ranged_world_patch.py` (6 anchored edits: 2 signals, `_hero_ranged_service` member, `_init` create/connect, `start_match` reset, `advance` tick after `_tick_hero_respawns`, API block `get_hero_ranged_service`/`is_match_live`/`request_hero_ranged_attack`/`apply_hero_ranged_damage`/signal mirrors); tested on temp copy — 21 occurrences, anchors clean. Apply to real `skirmish_world.gd` after BOUNDS reports.
- [ ] PENDING: HERO-CAM resume after its camera/perf report to implement §4 (RMB aim state, LMB fires ranged when aiming else melee, aim reticle/cooldown/range hint, hit/miss toast, add HeroRangedProjectileFx to match `configure(_world)`, update `test_hero_mode.gd`), then run `test_hero_ranged_attack` live (expect 19/19 incl. unit).
- Note: agent saw `test_nation_hero_world` 7/8 — `find_hero_attack_target` picks a sheep 2.79 m from Ironvale hero spawn (livestock too near spawn on new Test Valley layout); tell OPEN-MAP/consolidated test pass.
- [ ] PENDING lead patch: `skirmish_match.gd` map_type_id wiring (SETUP doc) + TOWN-CENTER world start/victory patch + HERO-RANGED world patch — all wait on BOUNDS finishing `skirmish_world.gd`/`skirmish_match.gd`.


## 22:01 OPEN-MAP REPORTED 22:00 (open-field bigger maps + modular archetypes), lead verified
- [x] Presets grown: duel 72x66 ground/64x58 playable ... huge 176x162; Test Valley = seed 317 mainland (72x66 ground, 64x58 playable, 55 nodes, 3 compact forests, 2 fords).
- [x] Modular architecture: `map_archetype.gd`, `map_archetype_registry.gd` (order mainland, ponds, island, sea, oasis; DEFAULT mainland), `archetypes/{mainland,ponds,island,sea,oasis}_archetype.gd`, `map_archetype_builder.gd` (484 ln). `MapDefinition`: `map_type_id`, `extra_water_centers/radii`, `land_centers/radii`, `land_elevation`, helpers; TerrainShape pond/ocean/island heights + `is_land`/`is_naval_water`; MapGenerator `generate_for_match(..., map_type_id)` dispatch (mainland body `generate_mainland`); validators per archetype; MapOpenness water-aware; resources not reduced.
- [x] Lead ran `test_map_archetypes` (11) + `test_map_select` (8) + `test_map_bounds_void` (8) + `test_map_size_presets` (4) = **31/31 green**; lead inspected `/tmp/opencode/map_types/island_four.png` and `sea_four.png` — ocean water + islands + foam + black void corners look great. Agent: archetype probe 150 maps 0 invalid, validator PASSED 0 errors, forest/water visuals green.
- [x] OPEN-MAP fixed `test_wall_line_match` chain-end single-click fixture (offset clear spot) and `test_multiplayer_world::_worker_trainer` (town center fallback campfire). Docs `docs/integration/map_archetypes.md`, `open_field_maps.md`, `docs/MAP_SIZES_AND_ROSTERS.md`; shots `/tmp/opencode/map_types/` (11) + `/tmp/opencode/open_maps/`.
- [ ] PENDING lead patch: `skirmish_match.gd` pass `nation_setup map_type_id` into resolve_match_plan 4th arg + generate_for_match 5th arg + rebuild condition `match_type_id != MapArchetypeRegistry.DEFAULT_ID` (snippet in docs/integration/game_setup.md) — after BOUNDS reports.
- External/known: `test_forests.gd` 2 failures (old expectations radius 5-8 / >=10 trees per zone) → consolidated test repair; wall integration tests blocked by pre-world-patch town center/age state; `test_multiplayer_world` AI-economy failure pre-world-patch; sea maps naval-only crossing (AI needs naval transport — documented limitation); Balance re-baseline on 64x58 Test Valley pending.
