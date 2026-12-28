# Bannerfall — Project Readiness Scorecard (28-category detailed rubric)

> Rolling lead evaluation. User standing rules: “Her iş bitimi oyunu derecelendirip yeni
> yapılması gerekenler listesi çıkart.” · “Skorların hepsini 100 yapmaya çalış. en zayıf
> olandan başla. kategori sayısını arttır ve daha detaylı analiz et.” · always report the
> FULL table; test rule: rerun only the failing test, never whole passing batches.

## Revision 43 — GUIDED-TUTORIAL landed (2026-12-29 19:00)

- **Since Rev 42:** GUIDED-TUTORIAL complete (addition from `ADDITION_RESEARCH.md`) + lead committed `ce06a8e`: new pure `GuidedTutorialModel` (561 ln; 10-step catalog filtered by heroes/territory options; deterministic snapshot predicates/cascade/out-of-order/no rollback; skip/resume/restart/complete), `GuidedTutorialState` (`user://guided_tutorial.cfg` completed/skipped separate from OnboardingHints/GameSettings), `GuidedTutorialPanel` (394 ln CanvasLayer card right-top, theme, Hide chip, Skip→Tutorial chip, completion card auto-dismiss 4s), `SkirmishMatch` read-only snapshot adapter updating 0.25s/events with public APIs (open/collapse/expand/skip/get state), pause/help/inspect/HUD-hidden/result interplay, Help Codex onboarding row; no new InputMap actions, no rewards/balance/server-authority changes; shared HUD/network match/parity untouched. Validation: pure model 6/6, real SkirmishMatch integration 5/5 (real chop/building/tier/Feudal/train/skill/site capture/win chain, layout 1600×900+1280×720, immutability, persistence, headless hide, isolation), help overlay 9/9, copy hygiene 3/3, HUD parity 1/1, validator PASSED; 6 shots `/tmp/opencode/guided_tutorial/`, doc `guided_tutorial.md`. Hygiene 3/4 at agent run only due concurrent ACCESSIBILITY-active `accessibility_palette.gd:319` parameter typing (being fixed by its owner). Added `docs/ADDITION_RESEARCH.md` (`98e4f86`): gap/web research + selected non-repetitive additions (guided tutorial, accessibility/gamepad, maps/config base, command layer planned) and rejected bloat/modes/meta. Category #18 +1 (98→99), #20 +10 (84→94), total +0.23 → 86.8. Still active: ACCESSIBILITY-WORLD-GAMEPAD, AI-RECOVERY, MAP-ARCHETYPES-CONFIG.

## Revision 42 — FIXTURE-SWEEP landed (2026-12-29 17:30)

- **Since Rev 41:** FIXTURE-SWEEP complete + lead committed `788347f`: fixed stale non-map fixtures data-driven — `test_roster_expansion` shared roster counts from registry (61 units/42 buildings) + Grand Bastion range positioning; `test_ages` food-weighted costs/times + gate unlocks; `test_skirmish_ages` cumulative unlock counts 27/13, 53/19, 61/22 + transport/gate/tech unlocks; `test_ship_expansion`/`test_naval` updated ship/Dock cost/time/trade tables + shoreline placement; `test_skirmish_drill` data-driven costs/times incl food; `test_livestock_control` robust carry worker position; `test_skirmish_field` definition-derived costs; `test_hero_rpg_world` eliminated precedence; `test_skirmish_net_sync` 29th action garrison_alarm codec matrix; `test_network_skirmish_match` tile wall-line expectation via get_wall_points; `test_skirmish_world` robust move/gather/barracks upgrade fixtures; `test_nation_world` definition-derived HP/research/counter multiplier/stone gather/Feudal sanctum probe. Production gap fixed: 10 distinct HUD icons for 6 tier buildings + 4 gates. Target failing-method-only reruns PASS; validator PASSED; hygiene 4/4; docs `testing_ci.md` §8. Deferred: 2 AI pacing failures (Feudal/Castle research, Barracks/army by 250s, specialization snapshot) + map-dependent fixtures (old bounds/nodes/fog scout/minimap/resource panel/trader map) -> AI-RECOVERY launched (`ses_d4450984bffeh76s4F373qx4Ng`); map-dependent fixtures after MAP-ARCHETYPES-CONFIG lands. Category #18 +1 (97→98), #27 +4 (78→82), total +0.15 → 86.6.

## Revision 41 — PERF-WORLD follow-up landed (2026-12-29 16:00)

- **Since Rev 40:** PERF-WORLD follow-up complete + lead committed `697de01`: `FogGrid` incremental pass/visible tracking, `VisibilityService` per-viewer source-list cache skipping unchanged grid commits, `_tick_auto_attack` owner candidate list + visibility cache + vision² prefilter preserving acquisition timing, single passive-income breakdown per tick, static resource-node behavior skip + livestock ownership owner-position snapshot + deer distance², tower per-owner unit snapshot, blocker OBB tick cache, `get_alive_entities_by_owner`, `SkirmishInterest` owner snapshot + sorted resource fast path. Clean `39fbaf1` benchmark: 2p tick avg 23.8→5.80 ms / P95 5.45 (PASS), 4p 59.9→9.15 / P95 10.33 (PASS), 8p 169.2→22.72 / P95 24.73 / max 28.84 (ALL PASS; was FAIL), 8p attribution all_on 22.12 ms (fog ~4.4, auto-attack ~3.1); 8p net keyframe 57→40.95 ms, delta 59→42.81 ms (50 ms budget PASS), `build_state` 33→23 ms, `collect_resource_records` 17→11 ms, compact max 1018 B≤1064 PASS; route P95 146.55 ms PASS; gate passed=true (only legacy diagnostic + map prewarm warnings). Targeted tests: fog_grid 6/6, visibility 5/5, auto_attack_world 8/8, fog_exploration 4/4, passive_income_world 6/6, sheep_domestication 18/18, combat_tactics 7/7, harvest 8/8, garrison_alarm_world 9/9 PASS; two pre-existing stale fixtures found (`test_skirmish_net_sync` 29th action garrison_alarm key; `test_livestock_control` validation feedback) -> FIXTURE-SWEEP launched (`ses_d4463190bffeUQb11SiXoI7p49`) for all non-map stale fixtures; validator PASSED 216 tres; hygiene 4/4. Remaining: map prewarm 4p ~3.2s needs one remeasure after MAP-ARCHETYPES lands; 60-tick extended probe tick 54/55 AI/_tick_units spike needs follow-up; live animal behavior ~7 ms/8p; legacy full snapshot 49.5 KB diagnostic. MAP-ARCHETYPES-CONFIG active. Category #25 +18 (74→92), total +0.72 → 86.4.

## Revision 40 — MAP-ISLAND-EXPAND landed (2026-12-29 14:00)

- **Since Rev 39:** MAP-ISLAND-EXPAND complete + lead committed `7177bc9`: preset sizes 2× linear / 4× area — duel/Test Valley **144×132** default, four 180×164, six 220×200, eight 272×248, huge 352×324 (subdivisions 40/48/60/72/84, feature_scale 2.0, resources 1.0–2.0); **island counts fixed by size preset, not player count**: Sea 2/4/6/8/9 islands (spawn radii 30–31 m, huge 40 m + 34 m central contested; unused primary islands neutral with woodline+fish+contested resources), Island 1/2/3/4/5 islands (shared main radius 45–90 m land-connected spawns + 0/1/2/3/4 neutral satellites 26–34 m); all island centers/radii identical for 2..capacity players on same seed+size; **open-space guarantee** via `MapOpenness.OPEN_SPACE_THRESHOLDS`/`open_space_report`/`validate_open_space` + `MultiplayerMapValidator` + generator retry (spawn clearing ≥8 m/open ≥0.80/≥30 build slots; land open ≥0.78/blocked ≤0.10/forest ≤0.22/buildable small≥0.30/structure≥0.25/large≥0.20/center≥0.30/lane≥10 m; island radius ≥24 m/open ≥0.55/buildable ≥0.22/blocked ≤0.12/combat circle ≥18 m; measured spawns 9–14.5 m clearing, 148–441 slots, islands open 0.71–0.98); 2× trees (meadow 54/player, forest 92, swamp 100, desert 26; 16-tree 8×2 blocks), 2× fish budget/min12 + neutral island fish, 2× water/mountains; `test_valley.tres` regenerated 144×132 seed-317 (158 nodes, 2 peaks+2 hills); new `test_map_island_expansion` 7/7 + map suites (size/domain/generation/multiplayer/mountains/coverage/scarcity/forests/nav/bounds/archetypes/preview) targeted PASS, validator PASSED 206 tres, hygiene 4/4, 8 shots `/tmp/opencode/map_island_expanded/`, doc `map_island_expansion.md`. Pending notes: world/HUD/camera hardcoded old-size fixtures to sweep (many gameplay tests assume old bounds/seed), camera max zoom/fog budget profile on huge maps, map archetype count/configurable base follow-up now running, sea/island AI crossing playability unverified. Category #16 +8 (86→94), #17 +1 (96→97), total +0.37 → 85.7.

## Revision 39 — BUILDING-TIERS world/AI/Inspect landed (2026-12-29 12:30)

- **Since Rev 38:** BUILDING-TIERS follow-up complete + lead committed `39fbaf1`: world/TechnologyService/AgeService family-aware checks (Veteran/Elite Barracks/Archery/Stable satisfy base family prerequisites, Castle/Imperial age requirements and host-tech research; no cross-family); AI `_try_upgrade_production_buildings()` upgrades one production building at a time by priority/age/affordability/new-unit unlock, family-aware building counts/military production/hero defense, deterministic training rotation trains Swordsman/Crossbowman/Man-at-Arms/Longbowman/Lancer/Dragoon after tier upgrades; Inspect tier info via new `InspectBuildingTierInfo` (184 ln) — `Building · Tier II of III`, tier path, next tier cost/time, unlocks, next tier unlocks, family researches (preserves upgrade/ECONOMY/GARRISON rows); fixtures `test_skirmish_match`/`test_skirmish_world`/`test_skirmish_hud_contextual` updated to upgrade base Barracks through real `request_upgrade_building`; new tier tests 9/9, inspect 10/10 + HUD inspect 2/2, targeted world/match/HUD/tech PASS, validator PASSED 206 tres/46 buildings, hygiene 4/4. Known pre-existing stale tests remain (`test_roster_expansion` counts/Grand Bastion, `test_roster_wave2` income, `test_ages` costs, `test_skirmish_ages` counts, 2 old AI timing tests). Follow-ups sent: PERF apply world visibility/auto-attack optimizations + remeasure; MAP-ISLAND nudge to converge 4× maps/islands/open-space slice for map-count/configurable-base follow-up. Category #3 +4 (92→96), #4 +2 (78→80), #8 +5 (74→79), #15 +1 (98→99), #18 +1 (96→97), #20 +1 (83→84), total +0.60.

## Revision 38 — GARRISON-ALARM + BUILDING-TIERS slices landed (2026-12-29 11:00)

- **Since Rev 37:** GARRISON-ALARM follow-up complete + lead committed `a9e2142`: world alarm state/APIs/signals (`request_garrison_alarm` toggle/force, `can_call_garrison`, `get_garrison_hosts/effective_aura/state/garrisoned_worker_ids/worker_garrison_host`), workers inside effective transitive tower aura (TC 12m/10, Watchtower 7m/4, Guard/Ballista 8m/6, Grand Bastion 9m/8) sheltered preserving unit/health/cargo/spec/task/target, safe-spot release resuming valid tasks else idle, danger radius max(10, aura+2)/3s damage memory/5s calm auto-release tick, host destroyed workers lost, match end/elimination resets; 29th network action `garrison_alarm` codec/executor; G key input + network input/intent; shared HUD Garrison tab/tile (`Call Workers`/`Dismiss Workers`), status text (`Garrison X / Y · Alarm active · Danger/Calm N.N s/Alarm off`), selection-only `GarrisonAuraVisualLayer` hooked in match (hidden unless own live constructed host selected; gold anchor + blue linked tower rings); inspect/help rows; tests world 9 + UI 1 + network 2 + input/control/parity/combat/passive/inspect/help targeted PASS, validator PASSED, hygiene 4/4. Known limits: network snapshot has no remote garrison occupancy/aura state (network tile sends intent; status fallback catalog); newly produced/entering workers while alarm active not auto-sheltered until next call/force=1. BUILDING-TIERS standalone data/domain/model slice committed `58f47d3`: 6 upgrade-only tier defs (Barracks/Archery Range/Stable Veteran Feudal + Elite Castle; 46 buildings, 206 tres; gating matrix and per-instance independent Tier I→II→III upgrades verified; tier banner heights 2.80/3.25/3.70); world family-aware research/age checks, AI production-building upgrade policy, Inspect tier rows and stale strong-unit fixtures follow-up now running. Category #5 +3 (86→89), #18 +1 (95→96), #24 +3 (75→78), total +0.30 → 84.7.

## Revision 37 — ECONOMY-CONDITIONS world/UI landed (2026-12-29 09:00)

- **Since Rev 36:** ECONOMY-CONDITIONS follow-up complete + lead committed `133b6b1`: world uses `PassiveIncomeRules` breakdown/effective rates in `get_player_food/gold/trade_gold_income_per_second` and `_tick_income` (inactive sources pay 0, accumulators untouched; field-count aura scaling; Market/Bazaar/Caravanserai require living Trader or Merchant Cog; Cog requires own Market/Bazaar/Caravanserai hub; Shipyard requires living Fishing Boat; territory owned+alive+not contested; Sunstone/Mana only living hero confirmed in world/service; reloaded `get_passive_income_breakdown` deterministic rows + `get_building_effective_*` + `get_farm_field_count`); HUD resource tooltip passive lines; inspect building pages show condition/aura table (0 Fields 0/s → 1 base → 2 1.5× → 3 2× → 4+ 2.5×) + relic/field/cog conditions; Help Codex "Passive income conditions" card; AI builds Fields inside Farm/Mill aura and maintains trade network (Trader/Cog). Tests: new `test_passive_income_world` 6/6 + pure `test_passive_income_rules` 10/10 PASS, updated targeted world/income tests PASS (economy_layers, worker_spec_costs, nation_world, ship_expansion, resign_gathered, trader_delivery, HUD tooltip, AI deterministic), inspect 9/9, help 9/9, guide 7/7, validator PASSED 200 tres, hygiene 4/4. Mixed `test_roster_wave2`/`test_roster_expansion` changes held for BUILDING-TIERS slice. Category #1 +4 (84→88), #2 +10 (86→96), #8 +4 (70→74), #18 +1 (94→95), #20 +1 (82→83), total +0.75. GARRISON-ALARM world/HUD/input/network follow-up now running (world freed).

## Revision 36 — TRANSPORT-SHIP world/UI landed (2026-12-29 07:15)

- **Since Rev 35:** TRANSPORT-SHIP follow-up complete + lead committed `a4c90e5`: per-ship dynamic capacity (transport ship base 5 / legacy 4 + researched +3/+4 via Dock techs 5→8→12, cap 20, owner-scoped, immediate on existing ships, reset on configure); `request_embark_unit` rejects all siege weapons (7 explicit + role/tag) with clear feedback while accepting non-siege land units, dynamic full message; APIs (`get_transport_capacity_bonus`, `get_ship_transport_capacity`, `get_ship_max_capacity`, `get_ship_free_transport_slots`, `can_embark_unit_on_ship`); new `SkirmishTransportInput` right-click own transport with selected land units embarks up to free slots; selected ship right-click valid shore/dock/ford lands one passenger; selection status `Cargo X / Y` live incl. `Troop transport · Cargo 3 / 8`; tests `test_transport_ship_world` 6/6 + real SkirmishMatch UI 1/1 + amphibious/hero-RPG targeted PASS, validator PASSED, hygiene 4/4. Known limits: network HUD cargo X/Y needs snapshot/wire field (server embark/land codec exists), local landing lands one passenger per click, inspect capacity rows snippet not yet applied (optional follow-up), AI transport policy not added. ECONOMY-CONDITIONS domain/data slice committed `0140542` (PassiveIncomeRules field-aura/conditions, Trader gold-mining bonus removed; pure/unit tests PASS; world/UI/AI follow-up now running). Category #5 +2 (84→86), #15 +1 (97→98), #24 +3 (72→75), total +0.26.

## Revision 35 — INSPECT-GUIDE landed (2026-12-29 06:00)

- **Since Rev 34:** INSPECT-GUIDE complete + lead committed `63d9e9f`: new `InspectCharacterGuide` (948 ln) + `InspectGuideFormat` (509 ln) hooked into unit/hero inspect pages: `COMMAND TILES & ACTIONS` (worker build tiles/gather/specs/drill, military orders/stances/auto-attack/formation/bonuses/convert/heal/trade/transport, hero skills/mount/ranged/recall), `HOW TO GET & TRAIN` (hosts/age/prereqs/costs/time/pop), `HOW TO COUNTER IT` (DamageMatrix + tag/naval bonus ranked top-5 counters + reasons), `COUNTER PLAY & DEFENCE`, `HOW TO UPGRADE & IMPROVE` (techs affecting unit, ages, host upgrades, specializations, transport capacity, hero progression/relics via existing HERO pages preserved); overlay chips/tone coloring; 15 screenshots 1600×900+1280×720 inspected; agent tests guide 7/7, builder 9/9, hero_rpg_hud 2/2, HUD inspect 4/4, validator PASSED 200 tres, copy 3/3, hygiene 4/4. Remaining: formation toggle HUD absent (documented honestly), healer/monk heal ability not implemented so guide says none, transport capacity live world patch pending TRANSPORT follow-up. Category #18 +2 (92→94), #20 +8 (74→82), total +0.22.

## Revision 34 — WALL-CONTINUITY world patch landed (2026-12-29 05:00)

- **Since Rev 33:** WALL-CONTINUITY follow-up complete + lead committed `a6baa8f`: `skirmish_world.gd` world patch applied (MAX 64; wall/gate 1.1m tile-center snap; tile axis yaws; `request_build_wall_line` snaps to cells, validates 4-adjacency and stops at first invalid cell placing only contiguous prefix from start — no skipped interior holes, reject if first cell invalid, spawn at snapped validation.position; feedback count); 17-tile seamless world test 4/4 (17 walls covering 17 cells continuous), wall_line_building 7/7, wall_rotation 5/5, wall_line_match 3/3 PASS, validator PASSED, hygiene 4/4, docs walls/ordered_walls/build_grid/tile_walls updated. TRANSPORT-SHIP data/model slice committed `e05dea5` (unit.transport_ship 69th unit, TransportRules non-siege cargo/legacy 4/cap 20, reinforced_transports +3 & armored_transports +4 Dock techs 5→8→12, model/icon/gallery 126; pure/data tests PASS, validator PASSED, hygiene 4/4); TRANSPORT world/UI follow-up now running (world freed after WALL). Category #3 +6 (86→92), #15 +1 (96→97), total +0.34.

## Revision 33 — HERO-RPG + hooks landed (2026-12-29 03:15)

- **Since Rev 32:** HERO-RPG-PROGRESSION complete + lead committed `01f3f34` (includes held MAP-PREVIEW-3D Claim Spire match/network hooks+test and AUDIO NetworkMatchAudioController hook+test): hero XP/levels 1–10 (`xp_to_next=max(round(100*1.35^(l-1)),1)`, total 3968; XP sources kill_unit 25 / kill_building 60 / site_capture 50 / objective 75; +12 max HP/+2 damage/+1 armor per level preserving HP gap and recall continuity; invalid/dead/eliminated/refund/cheat rejected), 8 live relics (Sunstone +10% gold, Wolf Totem +8% speed, Storm Feather +1m hero range, Iron Seal +12% building HP, Aegis Shard incoming damage /1.10, Mana Crystal +1 mana/s, Blood Chalice 15% hero lifesteal, Ancient Crown aura radius ×1.15 + aura damage bonus) with deterministic dry-land pickup spawns/channel/pickup API/drop on hero death/slots/AI policy; FLAG_HERO_RPG compact snapshot (hero_level/xp/relic id) + `hero_leveled_up`/`relic_picked_up`/`relic_dropped` events + `get_hero_progression`; shared HUD hero card Lv/XP/relic + Inspect HERO PROGRESSION/RELICS & LOOT/relic pages; AI hero policy; `skirmish_room_simulation.gd` trimmed to 999 lines (hygiene 4/4, validator PASS 200 resources). Agent targeted tests: hero_rpg_rules 6/6, hero_rpg_world 5/5, hero_rpg_network 3/3, hero_rpg_hud 2/2 + regressions (hero_progression 8, rpg_service 10, relic defs 6, ability tree 8, skill rules 9, nation hero 8, recall 6, AI hero 8, ranged 8, skills world 6, service 14, HUD inspect/skills/recall/worker-cost PASS) + network mirror/snapshot budget/semantic PASS. Remaining limits: snapshot only primary equipped relic, relic pickups lack 3D mesh/minimap marker, command aura morale bonus API/inspect only not wired to resolver, live 2-client E2E not rerun, 2 unrelated concurrent failures logged (`test_network_skirmish_match` wall-line count 3 vs 2 needs follow-up after WALL patch; `test_skirmish_net_sync` fog scout visibility after map expansion). With held hooks landed: MAP-PREVIEW-3D Claim Spire (TerritorySiteVisualLayer local/network) + AUDIO network controller + tests now in HEAD; WALL world patch follow-up running; INSPECT-GUIDE hook follow-up running; TRANSPORT-SHIP finishing data/model then world patch. Category #7 +30 (55→85), #4 +4 (86→90), #15 +2 (94→96), #9 +3 (84→87), #18 +2 (90→92), #17 +2 (94→96).

## Revision 32 — AUDIO-QUALITY landed (2026-12-29 02:15)

- **Since Rev 31:** AUDIO-QUALITY complete (standalone slice committed `300b86e`): measured PCM verification (`tools/verify_audio_integrity.gd` PASS: 7 tracks/3 beds/43 cues, peak 0.7000, 0 clipped, music RMS -15.7/-15.2/-18.8 dB, ambience -19.1/-19.8/-16.2, seam jumps fixed wind 0.3003→0.0020, water 0.2086→0.0051, fire 0.1666→0.0605, all cues start/end 0.0 with fades); fixed shared-noise seed/DC bias, cue voices routed to SFX bus, pause `stream_paused`; 43-cue catalog + event→cue matrix + rate limits; `AudioStreamPlayer3D` positional pool; `AudioWorldBridge` + `NetworkMatchAudioController`; 66 audio/settings tests PASS, validator PASSED, docs/audio_polish.md. Held for active HERO files: +7-line network match audio hook (`network_skirmish_match.gd`) + `test_audio_network_match.gd` 2/2 (mixed HERO event routing), single-player selection/order-ack cue snippet in audio_polish.md §6, main-menu UI click cue absent (only match HUD/pause/settings/network), human listening test not done (headless measurements). Category #21 +22 (70→92), #22 +4 (76→80), total +0.52. Also partial slices committed since Rev 31: MAP-PREVIEW-3D standalone `1059a17` (3D map preview/site spacing/Claim Spire; match hooks held), WALL-CONTINUITY standalone `d490143` (1×1 tile walls/17-tile planner/data/models; world no-hole patch + 3 tests held), both pending score adjustment in next rubric sync after HERO world slice.

## Revision 31 — PERF-BASELINE landed (2026-12-29 00:15)

- **Since Rev 30:** PERF-BASELINE complete + lead committed `bbfae8f`: clean-HEAD `26a8a8f` re-profile + optimizations — `RoutePlanner` lazy tri-state grid/2-bit edge clearance/flat-index A* with inline heap (8p grid build 6016 ms → 0.2 ms; 2p tick max spike 2136 ms → 78 ms; route 100-query P95 149 ms PASS; 2p tick avg 23.8/P95 23.9 PASS); `SkirmishViewSync` resource ops optimization (keyframe build 68→57 ms, delta 67→59 ms; compact frame max 1018 B ≤1064 PASS); `NetworkMatchMapCache` definition cache (4p prewarm cold 5985 ms → warm 3191 ms); extended benchmark (`route_planner`, `map_prewarm_4p`, `world_8p.net_sync`, breakdown, `PERF_FAST`), new CI regression gate `tools/check_perf_regression.gd` (passed=true: route/compact frame/2p tick; 4p/8p/legacy/prewarm WARN) + 9 bench tests, rewritten `docs/PERFORMANCE_BASELINE.md` + bench_latest.json. Remaining gaps for 100: world-bound 4p tick P95 64 ms / 8p 191 ms (fog ~41%, auto-attack ~41%, base sim ~18% — exact `skirmish_world.gd` patch snippets in baseline: visibility rebuild throttling + auto-attack O(N²)/visibility filter/round-robin; world owned by active HERO), 8p interest/snapshot build ~33 ms (HERO file), map prewarm/rebuild needs one re-measure after MAP-ISLAND-EXPAND lands (current 4p 3.2 s warm), long-detour A* max ~0.5 s. Category #25 +12 (62→74), total +0.48. Test/validator PASS; agent hygiene own files clean (concurrent HERO room_simulation 1014 lines pending).

## Revision 30 — TEST-CI landed (2026-12-28 23:30)

- **Since Rev 29:** TEST-CI complete + lead committed `cc52d38`: repo runner `TEST_FILTER`/`TEST_SUITES` exact/suffix single-test method filter (`tests/framework/test_selection.gd`, `tests/run_suites.gd`, 3 filter tests); `.github/workflows/ci.yml` (push/PR fast-checks pinned Godot 4.8 + manual release-smoke with template fallback) and executable `tools/run_fast_checks.sh`; fixed stale fixtures in `test_auto_attack_world` (1/1 filtered rerun), `test_skirmish_match` (22/23), `test_skirmish_world` (17/20 initial failures), verified `test_fog_exploration_world` 4/4 + `test_skirmish_hud_resource_panel` 7/7; `docs/integration/testing_ci.md`. Agent-measured fast gate 69s: import 7s, validator PASSED, 102 fast unit tests PASS, parity integration PASS; hygiene 3/4 blocked only by concurrent-workstream `scripts/networking/skirmish/skirmish_room_simulation.gd` 1014 lines (active HERO/PERF). Remaining stale: 1 `test_skirmish_match` minimap blip/bounds (map wave), `test_skirmish_world` scenario bounds/2 AI pacing (MAP/AI wave); hosted CI run + manual release-smoke dispatch not executed; core docs still say CI absent (follow-up docs sync). Category #27 +12 (66→78), #28 +2 (80→82), total +0.42.

## Revision 29 — DOCS-TRUTH landed (2026-12-28 22:45)

- **Since Rev 28:** DOCS-TRUTH complete + lead committed `e56ec20`: truth-reset `README.md`, `docs/GAME_DESIGN.md`, `docs/TECHNICAL_DESIGN.md`, `docs/NETWORKING.md`, `docs/TESTING.md`, `docs/CONTRIBUTING.md`, `docs/RELEASE.md`, `docs/ASSET_CREDITS.md` (68 units/40 buildings incl 4 gates/197 `.tres`/40 InputMap actions/21 settings keys/unlimited matches/network 2–8 shared-HUD match/Multiplayer button; removed stale 34–36 building, no-network, Campfire, timer claims); added `docs/RELEASE_CHECKLIST.md`, `docs/KNOWN_LIMITATIONS.md`, `docs/CHANGELOG.md`, `docs/integration/release_docs_truth.md`. Clean checkout `/tmp/opencode/docs_clean_checkout` at `f7dad3a`: `--import` exit 0, headless main-menu boot exit 0; `SMOKE_REBUILD=0 tools/release_smoke.sh` -> `RELEASE SMOKE PASSED` (menu + skirmish + dedicated server); `test_release_config` 8/8 PASS. Remaining for 100 in this category: Windows runtime smoke/CI release artifact pipeline (CI workflow owned by TEST-CI, Windows runtime needs Windows/Wine host), installer/signing decision documented as deferred. Category #28 +16 (64→80), total +0.48.

## Revision 28 — rubric expansion (2026-12-28 22:00)

- **Why the headline number dropped from 86.4 (18 categories) to 79.6 (28 categories):**
  this is **not a regression**. The old rubric bundled several unfinished disciplines inside
  broad categories (e.g. Accessibility inside Command, CI/stale tests and performance inside
  Engineering, docs/packaging inside Release, RPG progression inside Hero action). Rev 28
  splits those into standalone weighted categories and re-scores them honestly against the
  repository evidence. Every previously verified capability remains credited.
- **Evidence base:** commits through `0a13e1e` — COMBAT-TACTICS `fb61240`, MAP-MOUNTAINS +
  MAP-VERIFY `f3e464d`, NET-SYNC follow-up `c29f114`, NET-MATCH `64b2863`, NET-HUD-UNIFY
  `e01d9ed`, UI-POLISH recovery `1c2be28`, main-menu Multiplayer button `eb2c331`,
  TIMER-REMOVAL unlimited matches `af01447`, release export + smoke `ca833df`, dedicated
  server `free()->queue_free()` fix, AGENTS.md test-efficiency rule `0a13e1e`.
- **Scale:** 0–100 per category; weighted total uses weights summing to 100. A category is
  100 only when every listed criterion is implemented, verified and documented with no
  material known limitation. Current total: **86.8 / 100** (Rev 43).

## Score at Rev 43 — 28 categories (weight sum 100, weighted total 86.8)

| # | Category | Weight | Score | Wtd | Detailed analysis (evidence → gaps to 100) |
|---:|---|---:|---:|---:|---|
| 1 | Core economy & gathering | 5 | 88 | 4.40 | 4 resources + iron/mana, finite trees/single gold/stone/berry/sheep/deer/boar/fish, 7 worker specs, drop-off, carry, idle button, worker counts/rates, nation wood/food Worker costs, gather-after-collision fix verified. Gap: worker repair, cancel construction/training with refund-once, depleted-node auto-retarget + idle alert, full worker task cancel UX. |  |  Rev 37: Trader gold-mining bonus removed, farm/mill field-aura economy + passive breakdown + HUD tooltip/AI integration `133b6b1`; repair/cancel/refund/depletion retarget remain. |
| 2 | Trade, passive income & livestock | 3 | 96 | 2.88 | Trader only deposits at own Market/Bazaar, half of wood/stone/food converted to gold +15% bonus, gold 1:1; farm 0.35/s, mill 0.6/s, fields, fish shoals + fishing boats, owned sheep move + slaughter/carry split, wild deer/boar AI; tests pass. Gap: trade route/price UI, automatic farm reseed, livestock pen/follow QoL, fish depletion/regrowth rules shown in inspect. |  |  Rev 37: every passive source conditioned — farm/mill 8m Field aura 0→0 / 1→base / +50% per extra cap 4 (farm 0.35–0.875, mill 0.6–1.5), Market/Bazaar/Caravanserai need Trader or Cog, Cog needs hub, Shipyard needs Fishing Boat, territory owned+not contested, Sunstone/Mana only living hero; breakdown + HUD/inspect/help + AI field/trade network `133b6b1`. |
| 3 | Construction, production & population | 5 | 96 | 4.80 | 1.1m tile grid + whole-tile footprints, OBB collision + unit push-out, rotated walls + 4 timed gates, multi-option upgrades, queue/rally/house pop, spawn-ring fix, prerequisites/ages verified. Gap: cancel building/queue with atomic refund, repair, builder assignment UI, gate manual hold/open controls. |  |  Rev 34: 1×1 tile walls/gates + 17-tile seamless world placement (no skipped holes; contiguous prefix stop-at-first-invalid) + fitted models/scaled data verified `a6baa8f`; cancel/refund/repair remaining. |  Rev 39: Barracks/Archery Range/Stable 3-tier families (Veteran Feudal / Elite Castle, 46 buildings), per-instance Tier I→II→III upgrades with HP/cost/time/vision + tier banner, family-aware research/age/tech hosts and Inspect tier path/unlocks `39fbaf1`; cancel/refund/repair remain. |
| 4 | Military balance & unit roster | 3 | 80 | 2.40 | 68 units with AoE2-inspired data (costs/hp/damage/armor/tags), damage matrix/counters/tags, 0 composite outliers in last agent balance check, data-driven tests. Gap: post-COMBAT/post-map balance loop was interrupted and not rerun; Castle timing + match-end target in last known run 4/5; unit niches and upgrade parity need fresh measured evidence. |  |  Rev 39: tier gating ensures strong units require appropriate production tier + age (full 3-line training matrix verified `58f47d3`/`39fbaf1`); balance loop refresh pending. |
| 5 | Combat mechanics & abilities | 5 | 89 | 4.45 | Server-authoritative damage pipeline, armor types/tag bonuses, opt-in morale/rout, siege-only stone walls + breach thresholds, towers, naval, priest conversion, healing, amphibious landing/transport API, counter hints, determinism. Gap: formations/tactics modifiers, standalone active AbilityService, ship boarding UI, morale AI awareness, combat event coverage audit. |  |  Rev 36: troop transport ship live with dynamic capacity 5→8→12 + siege-weapon cargo exclusion + right-click embark/land verified (`a4c90e5`). |  Rev 38: raid garrison alarm — workers inside TC/tower effective aura shelter in TC/defensive towers, capacity/eligibility, 3s damage memory/5s calm auto-return resuming tasks, preserved health/cargo/spec (`a9e2142`); formations/ability service remain. |
| 6 | Hero action & combat feel | 4 | 90 | 3.60 | Third-person hero camera, ballistic exact-crosshair arrows with arc/range clamp/reticle marker, hit/miss FX, 7 hero skills (warhorse/mend/retinue/4 nation skills), paid TC recall, horse gait animation, hero HUD/skill bar, VFX. Gap: mounted model mesh swap, aimed ground-target skills, hero cooldown/mana replication for network HUD, hero combat SFX depth. | Rev 33: hero XP/levels/stat growth/relic power growth live (`01f3f34`). |
| 7 | Hero RPG progression & relics | 3 | 85 | 2.55 | Nation heroes, skills and recall exist, but there is **no XP/level progression**, no live relic pickup/equip/effect loop in skirmish, no level/XP HUD or relic inventory, and no tests for hero growth. `AbilityService`/`HeroRpgService` were planned but never wired. **Lowest category — start here.** Rev 33: XP/levels 1–10 + live 8 relic effects/pickup/drop/AI + FLAG_HERO_RPG snapshot/events + HUD/Inspect pages verified `01f3f34`; multi-relic snapshot/3D pickup markers/morale aura wire pending. | Rev 33: XP/levels 1–10 + 8 live relic effects/pickup/drop/AI + FLAG_HERO_RPG snapshot/events + HUD/Inspect pages verified (`01f3f34`); multi-relic snapshot/3D pickup markers/morale aura wire pending. |
| 8 | AI opponent quality | 5 | 79 | 3.95 | Intent-only AI, 5 profiles, ages reachable, hero defensive opening, nation-aware Worker affordability, build/train/research/attack plans. Gap: difficulty/profile selection in setup persisted to MatchSetupState, counter-composition production, defense/retreat/repair/cancel, field/farm use, capture-site contest, naval maps crossing policy, fresh balance evidence. |  |  Rev 37: AI builds Fields inside Farm/Mill 8m aura and keeps Trader/Cog trade network under passive conditions `133b6b1`; difficulty/counter/site/naval gaps remain. |  Rev 39: AI upgrades Barracks/Archery/Stable to Veteran/Elite by age/affordability and trains unlocked tier strong units, family-aware building counts/production/hero defense `39fbaf1`; difficulty/counter/site/naval gaps remain. |
| 9 | Objectives, territory & match flow | 3 | 87 | 2.61 | Unlimited matches (no time-limit victory/countdown, legacy limits coerced to 0), score-target victory + tie sudden death, 3 territory sites with contested/decay/trickle, surrender (`request_resign`) + result stats (`get_match_resources_gathered`), rematch, shared result panel. Gap: full result stat coverage (trained/lost/buildings/heroes) in live network end screen, match-start countdown option, post-match score timeline. Rev 33: capture sites spread far apart (min max(0.40×short edge,28m); duel 67–71m, huge 168m) + Claim Spire landmark visual local/network `1059a17`/`01f3f34`; full live result stats pending. | Rev 33: capture sites spread far apart (min max(0.40×short edge,28m); duel 67–71m, huge 168m) + Claim Spire landmark visual local/network (`1059a17`/`01f3f34`). |
| 10 | Multiplayer networking & authority | 5 | 86 | 4.30 | Per-viewer fog/interest filtering (hidden enemies absent from bytes), compact chunked wire ≤1064 B (keyframes 516–924 B, delta 232–236 B), delta/ack/keyframe/resync, 28-action strict command allowlist + rate limit, context restore, multi-human forfeit broadcast, map_type_id. Gap: command coverage for cancel/repair/manual deliver, snapshot hero cooldown/mana + full queue/rally/field state, adaptive interest radius, protocol fuzz/soak tests. |  |
| 11 | Networked match experience & shared HUD | 5 | 80 | 4.00 | Network match uses the **identical single-player `SkirmishHud`** + shared Pause/Settings/Inspect/Help/MatchResultPanel/chat; parity test (scene/script/layout/rects 1600×900+1280×720); mirror interpolation, input intents, lobby handoff, 2-client E2E (59+51 checks). Gap: snapshot lacks hero skill cooldown/mana, mid-join research history, full production queue/rally/field state; no local prediction or fog shader; map prewarm hitches lobby ~3s; mounted mesh not swapped; 8-seat human E2E not run. |  |
| 12 | Lobby, room browser & session UX | 3 | 78 | 2.34 | 8-slot lobby UI, host map size/seed/teams/nations/AI/age/fog/territory settings, ready/chat/start/leave, server browser, map prewarm cache, reconnect overlay, match clock removed. Gap: quick-match/filter, map_type & rules discoverability audit, kick/host transfer UX, lobby error/empty states polish, 1280×720 full lobby audit. |  |
| 13 | Dedicated server & multiplayer ops | 3 | 88 | 2.64 | Headless multi-room server, duel + skirmish rooms, reconnect/resume, AI takeover, chat relay, rate limits, room registry, export preset + real smoke PASS after `queue_free` fix. Gap: admin/kick/metrics/observability, graceful shutdown drain tests, log rotation/privacy audit, headless hosting docs refresh. |  |
| 14 | Security, validation & anti-cheat | 3 | 78 | 2.34 | Server authority everywhere, command intent model, strict codec rejects forged ids/non-finite/>limits, per-peer rate limits, bridge sanitizer allowlists, payload/MTU bounds, auth-less LAN-appropriate model documented. Gap: negative fuzz corpus for wire/snapshot/settings/chat, rate-limit category matrix tests, expanded command allowlist coverage, explicit threat model doc. |  |
| 15 | Content breadth & faction identity | 4 | 99 | 3.96 | 68 units, 40 buildings (4 gates), 4 ages, 20 techs, 4 nations with unique units/buildings/heroes/passives, 7 heroes, 16 abilities, 8 relics (data), 5 AI profiles, 9 weather, 5 events, 5 map archetypes, 5 sizes, 3 sites, 125 models, validator 197 `.tres`. Gap: relics not live (see #7), additional map archetypes planned, some unique units/buildings underused by AI/network. Rev 33: 8 relics now live mechanics/pickups/network; transport ship + new map archetypes landing pending. | Rev 33: 8 relic definitions now live mechanics/pickups/network (`01f3f34`); transport ship + new map archetypes pending. |  Rev 34: 69th unit transport ship + 2 transport techs + 126 models data/model slice `e05dea5` (world cargo pending). |  Rev 36: 69th unit Troop Transport fully wired world/UI + 22 techs + model; 126 models (`a4c90e5`). |  Rev 39: 46 buildings incl 6 tier variants, 69 units, 22 techs, 206 tres; 126 models (`39fbaf1`). |
| 16 | Map generation & environments | 4 | 94 | 3.76 | Deterministic 5 archetypes × 5 presets, full-ground playable==ground, 1.1m tile trees/wood stacks, single high-value gold/stone, fish shoals all water, 4-quadrant coverage, mirrored snow-capped mountains + walkable hills across all maps, tiered clearances, preview metadata, 200-map probe valid. Gap: sea/island AI crossing playability proof, more archetypes, nav/perf cost of mountain heavy maps, preview metadata heavy suite speed. |  |  Rev 40: MAP-ISLAND-EXPAND `7177bc9` — all presets 4× area (duel/Test Valley 144×132 default, four 180×164, six 220×200, eight 272×248, huge 352×324), size-based large islands independent of player count (Sea 2/4/6/8/9 islands r30-40m + huge central; Island 1/2/3/4/5 main r45-90m + satellites), enforced open-space thresholds (spawn clearing ≥8m/open≥0.80/≥30 slots, land/island open+buildable+combat circle), 2× tree/fish/water/mountain scaling, neutral island resources; map tests + validator/hygiene PASS; new map archetypes/configurable base follow-up running. |
| 17 | Visual quality & art direction | 5 | 97 | 4.85 | Coherent low-poly golden-hour identity, procedural primitives, AoE2-scale trees/buildings, snow peaks/hills, terrain/water/foam/reeds, night/fog explored veil, 40 distinct buildings incl gates, unit variation, construction staging, building ambient animation, worker/deer/boar/horse gait, VFX, pure-black map edge. Gap: mounted model swap, weather/event VFX coverage, final unified re-shoot after latest terrain/HUD waves, some distant prop density. Rev 33: 3D golden-hour map diorama + Claim Spire landmark/site rings + fitted 1.1m wall/gate models `1059a17`/`01f3f34`; mounted mesh swap/weather VFX/reshoot pending. | Rev 33: 3D golden-hour map diorama + Claim Spire landmark/site rings + fitted 1.1m wall/gate models (`1059a17`/`01f3f34`). |  Rev 40: larger 144–352m golden-hour maps + large open settlement islands/sea channels + neutral island scenery verified `7177bc9`; weather/event VFX/mounted mesh/final reshoot remain. |
| 18 | UI visual design & readability | 3 | 99 | 2.97 | Unified single/multiplayer HUD, gold-slate theme, resource column, minimap terrain/objectives, command menu with 3D thumbnails, selection/hero cards, contextual health bars, territory panel, full-screen inspect, Help overlay, result panel, no ellipsis/Turkish chars, 1600×900+1280×720 shots. Gap: result panel rows without live data show “—”, contrast audit across all overlays/text sizes, empty/disabled state consistency. Rev 33: real 3D bird's-eye map picker diorama (cards/hero, reduced motion) `1059a17`; character inspect enrich + contrast audit pending. | Rev 33: real 3D bird's-eye map picker diorama (cards/hero, reduced motion) (`1059a17`); character inspect enrich pending. |  Rev 35: enriched character/hero inspect pages with action tile chips, ranked counter sections and upgrade guidance (`63d9e9f`). |  Rev 37: resource tooltip passive breakdown lines + inspect building/farm-mill scaling table + relic conditions `133b6b1`. |  Rev 38: Garrison tab/tile Call-Dismiss Workers + live status line + selection-only aura rings (hidden unless own host selected) (`a9e2142`). |  Rev 39: Inspect building tier header/path/next-tier cost-time/unlocks/family research (`InspectBuildingTierInfo`) `39fbaf1`. |  Rev 42: distinct HUD glyphs added for 6 tier buildings + 4 gates (no generic fallback) `788347f`. |  Rev 43: guided tutorial panel (compact card/chip/completion card, responsive 1600×900+1280×720) added in SkirmishMatch without altering shared HUD/network `ce06a8e`. |
| 19 | Menu usability & conventionality | 3 | 84 | 2.52 | Main menu Skirmish + Multiplayer buttons, Nation Select/Game Setup/Map Select, 8-slot lobby, server browser, pause/settings/help, keyboard focus/Tab order/blocking, standard RTS controls, 1..5 groups/idle/all-army. Gap: visible hotkey labels on buttons/tooltips audit, Esc/Back consistency across every screen, one-click rematch already present locally but lobby rematch return path not live-peer, menu UX measurement report. |  |
| 20 | Onboarding & help | 2 | 94 | 1.88 | Data-driven Help Codex + search + live InputMap, first-match hint cards, full-screen inspect pages for every tile/card, selection explanations, contextual rejection feedback, unlimited-match/game-mode copy. Gap: guided interactive tutorial/first-match objectives, multiplayer-specific onboarding, progressive hints tied to player state, help coverage test sweep over every section. |  |  Rev 35: inspect now teaches available actions/tiles, how to obtain/train, counters and upgrade paths for every unit/hero (`63d9e9f`). |  Rev 37: Help Codex Passive income conditions card + inspect condition explanations `133b6b1`. |  Rev 39: Inspect explains next tier requirements/unlocks and family tech progression `39fbaf1`. |  Rev 43: interactive guided first-match tutorial (10 option-adaptive state-driven steps select Worker→gather 20 wood→House→Barracks→Feudal→Veteran tier→train military→hero skill→capture site→win; hide/skip/reopen/persistence, no rewards/balance impact) `ce06a8e`. |
| 21 | Audio & music quality | 2 | 92 | 1.84 | Procedural menu/calm/combat music with crossfade, victory/defeat/age/research stings, wind/birds/water/fire ambience, 32 SFX cues, master/music/SFX buses + live sliders/mute, pause duck lifecycle, menu music. Gap: no measured listening/clipping/loop-seam verification, positional audio for combat/buildings, missing cue audit vs all events, network match audio parity check. | Rev 32: measured PCM integrity PASS (peak 0.70, 0 clipped, loop seams fixed), 43-cue catalog/matrix/rate limits, positional 3D pool, network audio controller, 66 tests PASS (`300b86e`). |
| 22 | Feedback, cues & notifications | 2 | 80 | 1.60 | Feedback toast + cue glyphs, combat log with enemy visibility filter, world contextual health bars (cap/linger/fog-safe), minimap objective markers, build placement validity/hint, territory contest/capture, onboarding pills, shared network HUD feedback. Gap: under-attack alert cue/minimap ping, rate-limited alert aggregation, sound-VFX notification matrix test, production/research completion audibility in network mode. | Rev 32: event→cue matrix/rate limits/world bridge/auto UI clicks (`300b86e`); under-attack alert/network hit events pending. |
| 23 | Accessibility & settings | 3 | 68 | 2.04 | 21 persisted keys, key rebinding with conflict/swap/reset, UI scale, text size, colorblind mode, reduced motion, HUD toast duration, tooltip timing, controls list. Gap: accessibility palette/team-shape applied to world entities/selection/validity overlays, text-size coverage for major panels, controller/gamepad navigation, accessible tooltip delay proof, contrast/audit screenshots at 1280×720. |  |
| 24 | Controls, camera & input ergonomics | 4 | 78 | 3.12 | RTS camera pan/edge/drag/zoom 60m/rotate Q/E/far 400, click/box/Shift selection, double-click same type, focus, stop, groups/idle/all-army, context cursor, hero GTA controls/ballistic reticle, build ghost/wall drag, network RTS input. Gap: attack-move (`R`), Shift order queue + visible queue strip, patrol command, group formations (line/column/wedge/loose), under-attack minimap ping, command feedback audit. |  |  Rev 36: right-click own ship embark / selected ship shore-dock-ford landing + Cargo X/Y status implemented (`a4c90e5`); attack-move/queue/patrol/formations still pending. |  Rev 38: G hotkey garrison_alarm (rebindable 41 actions) + HUD tile + right-click/selection-only aura visuals verified (`a9e2142`); attack-move/queue/patrol/formations still pending. |
| 25 | Performance & scalability | 4 | 92 | 3.68 | Published benchmark baseline; 2-player within budget; map generation deterministic; compact net frames; visibility culling/LOD/MultiMesh. Gap: last baseline showed 4p/8p tick + snapshot budgets FAIL and was not re-measured after COMBAT/AI/mountains/net changes; map generation/prewarm hitches ~3s in lobby; A* pathfinding cost at 100+ units unprofiled; no CI perf regression gate. **Second-lowest category.** Rev 31: route planner/A* 8p grid 6016→0.2ms P95 149ms PASS, 2p tick spike 2136→78ms PASS, compact frame 1018B, map prewarm def cache 5985→3191ms, CI perf gate+bench tests `bbfae8f`; 4p/8p tick world-bound + post-MAP remeasure pending. | Rev 31: route/A* P95 149ms PASS, 2p tick max 78ms PASS, compact frame 1018B, map def cache 5985→3191ms, CI perf gate (`bbfae8f`). |  Rev 41: world PERF follow-up `697de01` — 2p tick 5.8ms / 4p 9.15ms / 8p 22.7ms (all budgets PASS; 8p 169→22.7ms), 8p net keyframe 41ms/delta 43ms PASS, compact 1018B; remaining: map prewarm 3.2s remeasure after MAP archetypes, extended 60-tick AI spike follow-up, live animal behavior ~7ms/8p. |
| 26 | Architecture, code quality & maintainability | 3 | 82 | 2.46 | Typed GDScript conventions, server authority, data-driven `.tres`, content validator, composition services, hygiene suite 4/4, docs per slice. Gap: `skirmish_world.gd` (~8.5k lines) and `skirmish_hud.gd` (~5.1k lines) are grandfathered monoliths, large presenter/test files near 1k limits, mixed legacy/unused code paths, architecture doc stale vs current systems. |  |
| 27 | Testing, CI & verification discipline | 3 | 82 | 2.46 | Many unit/integration/multiplayer suites, E2E scripts, validator, hygiene, screenshot harnesses; new rule rerun-only-failing test. Gap: several known stale/failing fixtures (`test_auto_attack_world`, `test_skirmish_world`, `test_fog_exploration_world`, `test_skirmish_hud_resource_panel`, `test_skirmish_match`); no automated CI workflow; no single-test method filter; heavy suites time out under 280s; balance report stale; full green suite never demonstrated. Rev 30: single-test filter + GitHub Actions CI/fast gate + stale fixtures fixed (22/23, 17/20 initial), fog/resource-panel verified `cc52d38`; 3 stale map/AI tests + hosted CI run + concurrent 1014-line hygiene blocker pending. | Rev 30: single-test filter + GitHub CI/fast gate + stale fixtures fixed (`cc52d38`); 3 map/AI stale tests + hosted CI run pending. |  Rev 42: FIXTURE-SWEEP fixed all non-map stale fixtures data-driven (roster/ages/ships/naval/drill/field/nation/hero/network codec+wall/garrison action etc.), testing_ci §8 fixed/deferred table `788347f`; deferred map-dependent/AI pacing under follow-up. |
| 28 | Release readiness, docs & packaging | 3 | 80 | 2.40 | Linux client + Windows export + dedicated server presets/scripts, real builds, Linux/server smoke PASS (`RELEASE SMOKE PASSED` after server fix), BuildInfo version stamp, README/credits/ADRs. Gap: Windows runtime smoke not run (no Wine), README/TECHNICAL_DESIGN/NETWORKING/TESTING/GAME_DESIGN contain stale claims (building counts, HUD/network status), no CI release artifact workflow, no installer/code-signing/versioning policy, clean-checkout quickstart not verified, known-limitations list incomplete. Rev 29: truth-reset core docs + RELEASE_CHECKLIST/KNOWN_LIMITATIONS/CHANGELOG, clean-checkout import+boot PASS, SMOKE_REBUILD=0 release smoke PASS `e56ec20`; Windows runtime + release artifacts pending. |  |
| | **Total** | **100** | | **86.8** | 28 weighted categories (verified weighted sum 86.80). |

## Criteria checklists & gap plans per category

Format: `[x]` verified in repo; `[~]` partially implemented/limited; `[ ]` missing. Each gap is an
actionable target for the 100-point goal.

### 1. Core economy & gathering (5, 84)
- [x] Four resources + iron/mana, server wallet; nodes, farm/field, sheep, deer/boar, fish, trade
- [x] 7 worker specializations, drop-off/carry, idle worker button/cycle, worker counts & rates
- [x] Nation wood/food Worker cost mixes only (15+35 / 50f / 35+15 / 50w), atomic dual deduction
- [x] Gather-after-collision fix + spawn ring + reachable destinations verified
- [ ] Repair buildings/units and cancel construction/queue with atomic refund-once
- [ ] Depleted-node auto-retarget + idle-worker notification; cancellation UX for worker tasks
- [ ] Gather-rate telemetry tests across all resource kinds and specializations

### 2. Trade, passive income & livestock (3, 86)
- [x] Trader only deposits at own completed Market/Bazaar; half wood/stone/food → gold, +15% bonus
- [x] Farm 0.35/s, mill 0.6/s, fields, fish shoals every water body + fishing boats
- [x] Owned sheep move + slaughter/carry split; deer/boar behavior + wild animal tests
- [ ] Trade route/price clarity in inspect/HUD; farm auto-reseed; fish yield/regrowth feedback
- [ ] Livestock group/pen behavior and carry-capacity UI polish

### 3. Construction, production & population (5, 86)
- [x] 1.1 m tile grid, whole-tile footprints, OBB collision + unit push-out, spawn-ring
- [x] Rotated walls + 4 gates with timed state machine, multi-option upgrades
- [x] Prerequisites/ages/costs, staged construction, queues/rally, House pop
- [ ] Cancel construction/production with non-exploitable refund; repair
- [ ] Builder assignment/progress UI polish; gate manual control

### 4. Military balance & unit roster (3, 78)
- [x] 68 units with AoE2-inspired data, armor/damage types/tags, counter matrix tests
- [x] Army-wide stat sanity + 0 composite outliers in last measured balance run
- [ ] Fresh balance loop after COMBAT + mountains + unlimited matches; fix 4/5 issues
- [ ] Unit niche/upgrade parity audit; AI/network use of all unique units

### 5. Combat mechanics & abilities (5, 84)
- [x] Server damage pipeline, counters/armor/tags, morale opt-in, siege-only walls + breach
- [x] Towers, naval, conversion, healing, amphibious landing/transport API, counter hints
- [x] Fixed determinism tests
- [ ] Formations/tactics modifiers; standalone active AbilityService
- [ ] Ship boarding UI; morale AI awareness; event coverage audit

### 6. Hero action & combat feel (4, 86)
- [x] GTA camera, sprint, hero mode; ballistic exact-crosshair arrows, range clamp, reticle/FX
- [x] 7 hero skills + paid recall + horse gait + skill bar/VFX + mount presentation
- [ ] Mounted model mesh swap; aimed ground-target skills in crosshair mode
- [ ] Network hero cooldown/mana + hero audio feedback polish

### 7. Hero RPG progression & relics (3, 55) — WEAKEST
- [ ] Hero XP/level curve with server-authoritative XP from kills/objectives and level-up stat/ability unlocks
- [ ] `HeroRpgService`/rules wired in `SkirmishWorld`, signals, snapshot fields, deterministic tests
- [ ] 8 relics: pickup/acquisition mechanic (shrine/ruin/site reward), carry/equip limits, live effects, drop on death, HUD display
- [ ] HUD selection/hero panel shows level, XP progress, next unlock, relic effects; inspect pages explain them
- [ ] Network replication of hero level/XP/relic (snapshot/events) + shared HUD display; AI hero progression policy

### 8. AI opponent quality (5, 70)
- [x] Intent-only AI, 5 profiles, ages, hero defensive opening, worker nation costs, build/train/research/attack
- [ ] Difficulty/profile selection in setup persisted + labelled parameters; AI reveal summary
- [ ] Counter-composition production using counter hints; defense/retreat/repair/cancel
- [ ] Field/farm build use; capture-site contest; sea-map naval transport/gating policy
- [ ] Post-change balance/AI stress evidence (targeted scenarios)

### 9. Objectives, territory & match flow (3, 84)
- [x] Unlimited matches; score-target + tie sudden death; 3 sites capture/contest/decay/trickle
- [x] Resign/surrender, gathered resources stats, result panel, rematch, single `_end_match`
- [ ] Complete result stats for all live modes (trained/lost/buildings/heroes/sites)
- [ ] Optional start countdown; post-match timeline/score graph

### 10. Multiplayer networking & authority (5, 86)
- [x] Fog/interest-filtered per-viewer snapshots; compact chunked wire ≤1064 B; delta/ack/resync
- [x] 28-action strict codec + executor + rate limits; context restore; multi-human forfeit broadcast
- [x] map_type_id + extended room settings; 3-client E2E + 2-client match E2E
- [ ] Expand command allowlist coverage (cancel/repair/manual deliver)
- [ ] Snapshot hero cooldown/mana, full queue/rally/field state; adaptive interest radius
- [ ] Protocol fuzz/soak tests

### 11. Networked match experience & shared HUD (5, 80)
- [x] Same `SkirmishHud` scene/script/layout as single-player; shared Pause/Settings/Inspect/Help/Result/chat
- [x] Mirror interpolation, RTS input/intents, selection, minimap, territory, result/rematch/forfeit
- [x] Parity test + 2-client E2E + 20 shots
- [ ] Hero skill cooldown/mana + mid-join research + full queue/rally/field snapshot display
- [ ] Local prediction/fog shader; lobby prewarm hitch removal; mounted mesh swap
- [ ] 3+ human E2E / 8-seat soak; live-peer lobby return

### 12. Lobby, room browser & session UX (3, 78)
- [x] 8-slot lobby UI, host settings incl age/fog/territory/score target, chat/ready/start/leave
- [x] Server browser, map prewarm cache, reconnect overlay; match clock removed
- [ ] Quick match/filter; host transfer/kick; map_type discoverability; empty/error state polish
- [ ] 1280×720 lobby layout proof

### 13. Dedicated server & multiplayer ops (3, 88)
- [x] Headless multi-room server, duel + skirmish, reconnect/AI takeover/chat/rate limit
- [x] Export preset + real server smoke PASS; `queue_free` leak fix
- [ ] Admin/metrics/observability; graceful drain; log privacy/rotation; hosting docs refresh

### 14. Security, validation & anti-cheat (3, 78)
- [x] Server authority, intent model, strict codec, forged/non-finite/oversize rejection, rate limits
- [x] Sanitizer allowlists, MTU/payload bounds
- [ ] Negative fuzz corpus + tests for wire/snapshot/settings/chat
- [ ] Rate-limit category matrix; expanded command coverage; threat-model doc

### 15. Content breadth & faction identity (4, 94)
- [x] 68 units, 40 buildings, 4 ages, 20 techs, 4 nations, 7 heroes, 16 abilities, 8 relic defs, 5 AI profiles, 9 weather, 5 events, 5 archetypes, 5 sizes, 3 sites
- [x] 125 models/gallery; validator 0 errors
- [ ] Relics live (#7); more map archetypes; unique roster usage audit

### 16. Map generation & environments (4, 86)
- [x] Deterministic archetypes/presets, full bounds, tile trees/wood, single gold/stone, fish, quadrant coverage
- [x] Mirrored mountains/hills + clearances + preview metadata; 200-map probe valid
- [ ] Sea/island AI crossing playability; extra archetypes; heavy-preview test speed; nav cost audit

### 17. Visual quality & art direction (5, 94)
- [x] Low-poly golden-hour identity, terrain/water/backdrop, AoE2-scale trees/buildings, mountains/hills
- [x] 40 structures/gates, unit variation, animations, fog veil, VFX, black edge
- [ ] Mounted mesh swap; weather/event VFX; final unified re-shoot; prop density polish

### 18. UI visual design & readability (3, 90)
- [x] Unified HUD both modes, theme, resource column, minimap, command menu thumbnails, selection/hero cards
- [x] Inspect/Help/result/territory/health bars/chat; copy hygiene; 2 resolutions
- [ ] Live result values (no “—”), contrast/text-size audit, disabled/empty state consistency

### 19. Menu usability & conventionality (3, 84)
- [x] Main menu Skirmish + Multiplayer, setup/map/nation select, lobby/browser, pause/settings/help
- [x] Focus/Tab/blocking, standard RTS controls, groups/idle/all-army
- [ ] Hotkey labels on buttons/tooltips; Esc/Back consistency audit; lobby live rematch return
- [ ] Measured click-count UX audit

### 20. Onboarding & help (2, 74)
- [x] Help Codex/search/InputMap, first-match hints, inspect pages, contextual rejection, updated copy
- [ ] Guided interactive tutorial/objectives; progressive tips; multiplayer onboarding; section coverage test

### 21. Audio & music quality (2, 70)
- [x] Procedural menu/calm/combat music + stings/ambience/32 cues/buses/sliders/pause duck/menu music
- [ ] Clipping/loop seam listening or waveform verification; positional audio; event-cue matrix; network audio parity

### 22. Feedback, cues & notifications (2, 76)
- [x] Toasts/cue glyphs/combat log filter/world health bars/objective/minimap markers/feedback
- [ ] Under-attack alert + minimap ping; rate-limited aggregation; notification matrix test; network completion audio

### 23. Accessibility & settings (3, 68)
- [x] 21 settings keys, rebinding/conflict/reset, UI scale, text size, colorblind, reduced motion, tooltip/toast timing
- [ ] Apply palette/shapes to world entities, selection, validity overlays
- [ ] Text-size coverage for major panels; controller/gamepad navigation; contrast/audit shots; accessible tooltip proof

### 24. Controls, camera & input ergonomics (4, 72)
- [x] Camera pan/zoom/rotate/edge/drag, selection/box/Shift/double-click/focus/stop, groups/idle/all-army
- [x] Context cursor, hero controls, build ghost/wall drag, network RTS input
- [ ] Attack-move (`R`); Shift queue + visible cancellable queue strip; patrol
- [ ] Formations (line/column/wedge/loose); under-attack ping; command feedback audit

### 25. Performance & scalability (4, 62)
- [x] Baseline benchmark exists; 2p within budget; culling/LOD/MultiMesh; compact net frames
- [ ] Re-profile after COMBAT/AI/mountains/net; fix 4p/8p tick + snapshot budgets; publish new baseline
- [ ] Map generation/prewarm hitch reduction; A* cost at 100–200 units; CI perf regression gate

### 26. Architecture, code quality & maintainability (3, 82)
- [x] Typed GDScript, server authority, data-driven resources, validator, hygiene 4/4, integration docs
- [ ] Split/relieve `skirmish_world.gd` (~8.5k) and `skirmish_hud.gd` (~5.1k) monoliths incrementally
- [ ] Architecture docs refreshed; remove legacy/dead code; near-limit files kept below 999

### 27. Testing, CI & verification discipline (3, 66)
- [x] Broad unit/integration/multiplayer suites, validator, hygiene, E2E scripts, AGENTS rerun-only-failing rule
- [ ] Fix known stale/failing fixtures; single-test method filter in runner
- [ ] Automated CI workflow (import, validator, hygiene, fast unit/integration, release smoke)
- [ ] Re-run balance loop & publish `BALANCE_REPORT`; address heavy suite timeouts

### 28. Release readiness, docs & packaging (3, 64)
- [x] Export presets/scripts, Linux + Windows + server builds, Linux/server smoke PASS, BuildInfo, credits/ADRs
- [ ] Windows runtime smoke or documented CI path; release workflow artifacts
- [ ] Truth-reset README, GAME_DESIGN, TECHNICAL_DESIGN, NETWORKING, TESTING; clean-checkout quickstart verification
- [ ] Known-limitations list, versioning/changelog, installer/signing decision docs

## Execution waves (lowest-first)

1. **Wave A (weakest):** #7 HERO-RPG (XP/levels/relics live/HUD/network), #25 PERFORMANCE baseline & budgets, #28 RELEASE/DOCS truth reset, #27 TEST/CI stale-fixture cleanup + CI workflow.
2. **Wave B:** #23 ACCESSIBILITY follow-ups, #8 AI depth/difficulty, #21 AUDIO polish, #24 COMMAND-LAYER (attack-move/queue/patrol/formations/alerts).
3. **Wave C:** #20 ONBOARDING tutorial, #22 FEEDBACK alerts, #4 balance loop rerun, #12 lobby/session UX, #14 security fuzz/threat model, #11 network snapshot parity.
4. **Wave D:** #26 monolith relief, remaining 84–95 categories to 100, final verification matrix.
