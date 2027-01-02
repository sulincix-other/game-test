# Wars of Zurna — Codebase Map (variables, scripts, scenes, data)

> Auto-generated from the live filesystem by `tools/generate_codebase_map.py`; do not edit by hand. Regenerate after structural changes.
> Generated: 2027-01-02 | Revision: `96e54be-rev139` | Scope: live tree scan (867 `.gd`, 19 `.tscn`, 227 `.tres`).
> Structural inventory only; runtime wiring, rules and limitations live in `docs/TECHNICAL_DESIGN.md`, `docs/GAME_DESIGN.md`, `docs/integration/*.md` and `docs/KNOWN_LIMITATIONS.md`.
> Reproducible refresh: `python3 tools/generate_codebase_map.py --date YYYY-MM-DD --revision REV`; verify with `--check`.

## 1. Repository totals by top-level folder

> Files exclude `.git/`, `.godot/`, `build/`, `dist/`, `addons/` and generated `*.uid` / `*.import` sidecars. `Tests` counts `tests/**/test_*.gd` suite scripts.

| Folder | Files | `.gd` | `.tscn` | `.tres` | Tests | `.gd` lines |
|---|---:|---:|---:|---:|---:|---:|
| `(root files)` | 6 | 0 | 0 | 0 | 0 | 0 |
| `.github/` | 3 | 0 | 0 | 0 | 0 | 0 |
| `assets/` | 87 | 0 | 0 | 0 | 0 | 0 |
| `data/` | 229 | 0 | 0 | 227 | 0 | 0 |
| `docs/` | 77 | 0 | 0 | 0 | 0 | 0 |
| `scenes/` | 19 | 0 | 19 | 0 | 0 | 0 |
| `scripts/` | 739 | 732 | 0 | 0 | 0 | 266,405 |
| `tests/` | 114 | 114 | 0 | 0 | 110 | 25,379 |
| `tools/` | 34 | 21 | 0 | 0 | 0 | 9,443 |
| **Total** | 1,308 | 867 | 19 | 227 | 110 | 301,227 |

## 2. Scenes (`.tscn`) inventory

| Scene | Nodes | Root | Attached scripts | Instanced scenes |
|---|---:|---|---|---|
| `scenes/bootstrap/building_review.tscn` | 1 | `BuildingReview` [Node3D] | `presentation/content/building_review.gd` | — |
| `scenes/bootstrap/chat_review.tscn` | 1 | `ChatReview` [Control] | `presentation/hud/chat_review.gd` | — |
| `scenes/bootstrap/content_gallery.tscn` | 9 | `ContentGallery` [Node3D] | `presentation/content/content_gallery.gd` | — |
| `scenes/bootstrap/sheep_review.tscn` | 1 | `SheepReview` [Node3D] | `presentation/content/sheep_review.gd` | — |
| `scenes/maps/test_valley.tscn` | 2 | `TestValley` [Node3D] | `entities/test_valley_map.gd` | — |
| `scenes/match/network_skirmish_match.tscn` | 8 | `DedicatedServer` [Node3D] | `networking/dedicated/dedicated_server_bridge.gd`, `presentation/camera/rts_camera_controller.gd`, `presentation/effects/atmosphere_director.gd`, `presentation/match/network_skirmish_match.gd`, `presentation/selection/world_picker.gd` | `scenes/ui/skirmish_hud.tscn` |
| `scenes/match/skirmish_match.tscn` | 9 | `SkirmishMatch` [Node3D] | `application/services/skirmish_world.gd`, `presentation/camera/rts_camera_controller.gd`, `presentation/effects/atmosphere_director.gd`, `presentation/selection/world_picker.gd`, `presentation/skirmish/skirmish_match.gd` | `scenes/maps/test_valley.tscn`, `scenes/ui/skirmish_hud.tscn` |
| `scenes/menus/game_setup.tscn` | 62 | `GameSetup` [Control] | `presentation/menus/game_setup.gd`, `presentation/menus/map_preview.gd` | — |
| `scenes/menus/local_skirmish_lobby.tscn` | 1 | `LocalSkirmishLobby` [Control] | `presentation/menus/local_skirmish_lobby.gd` | — |
| `scenes/menus/main_menu.tscn` | 67 | `MainMenu` [Control] | `presentation/menus/main_menu.gd` | `scenes/ui/help_overlay.tscn`, `scenes/ui/settings_overlay.tscn` |
| `scenes/menus/map_select.tscn` | 40 | `MapSelect` [Control] | `presentation/menus/map_preview.gd`, `presentation/menus/map_select.gd` | — |
| `scenes/menus/nation_select.tscn` | 66 | `NationSelect` [Control] | `presentation/menus/nation_emblem.gd`, `presentation/menus/nation_select.gd` | — |
| `scenes/menus/skirmish_lobby.tscn` | 2 | `DedicatedServer` [Control] | `networking/dedicated/dedicated_server_bridge.gd`, `presentation/menus/skirmish_lobby.gd` | — |
| `scenes/multiplayer/server_browser.tscn` | 2 | `DedicatedServer` [Control] | `networking/dedicated/dedicated_server_bridge.gd`, `presentation/menus/server_browser.gd` | — |
| `scenes/server/dedicated_server.tscn` | 2 | `DedicatedServer` [Node3D] | `networking/dedicated/dedicated_server.gd`, `networking/dedicated/dedicated_server_bridge.gd` | — |
| `scenes/ui/help_overlay.tscn` | 36 | `HelpOverlay` [CanvasLayer] | `presentation/ui/help_overlay.gd` | — |
| `scenes/ui/pause_menu.tscn` | 22 | `PauseMenu` [CanvasLayer] | `presentation/ui/pause_menu.gd` | — |
| `scenes/ui/settings_overlay.tscn` | 33 | `SettingsOverlay` [CanvasLayer] | `presentation/ui/settings_overlay.gd` | — |
| `scenes/ui/skirmish_hud.tscn` | 66 | `SkirmishHud` [CanvasLayer] | `presentation/skirmish/match_result_panel.gd`, `presentation/skirmish/skirmish_command_menu.gd`, `presentation/skirmish/skirmish_hud.gd`, `presentation/skirmish/skirmish_minimap.gd`, `presentation/skirmish/territory_hud_panel.gd` | — |

## 3. Scripts by layer (line counts, `class_name`)

> 732 scripts in `scripts/`, 266,405 lines, 658 with `class_name` (`—` = none). Paths are relative to each layer directory and sorted by feature folder.

### `scripts/ai/` — 49 scripts, 20,664 lines
- `ai2_action_memory.gd` 172L `AiActionMemory` · `ai2_asset_maintenance.gd` 194L — · `ai2_controller_state.gd` 558L — · `ai2_cost_rules.gd` 72L —
  `ai2_decision_scheduler.gd` 429L — · `ai2_planner_state.gd` 396L — · `ai2_progression_rules.gd` 300L `AiProgressionRules` · `ai2_query_cache.gd` 283L —
  `ai2_strategy_director.gd` 729L — · `ai_anti_stall_rules.gd` 97L `AiAntiStallRules` · `ai_army_composition.gd` 357L — · `ai_army_rally.gd` 396L `AiArmyRally`
  `ai_bridge_planner.gd` 432L `AiBridgePlanner` · `ai_colony_planner.gd` 539L `AiColonyPlanner` · `ai_combat_strategy.gd` 974L `AiCombatStrategy`
  `ai_combat_tactics_actions.gd` 355L `AiCombatTacticsActions` · `ai_combat_targeting_base.gd` 143L — · `ai_concession_rules.gd` 58L `AiConcessionRules`
  `ai_construction_planner.gd` 998L `AiConstructionPlanner` · `ai_crossing_combat.gd` 199L `AiCrossingCombat` · `ai_decision_profiler.gd` 57L —
  `ai_difficulty_rules.gd` 53L `AiDifficultyRules` · `ai_doctrine_rules.gd` 284L `AiDoctrineRules` · `ai_economy_planner.gd` 998L `AiEconomyPlanner`
  `ai_forward_base_planner.gd` 816L — · `ai_hero_behavior.gd` 461L `AiHeroBehavior` · `ai_manager.gd` 122L `SkirmishAiManager` · `ai_naval_boarding.gd` 149L `AiNavalBoarding`
  `ai_naval_crossing.gd` 998L `AiNavalCrossing` · `ai_naval_priority_rules.gd` 99L `AiNavalPriorityRules` · `ai_naval_shore_base.gd` 298L — · `ai_nearest_point_index.gd` 200L —
  `ai_order_gate.gd` 445L — · `ai_placement_planner.gd` 638L `AiPlacementPlanner` · `ai_production_planner.gd` 827L `AiProductionPlanner`
  `ai_profile_catalog.gd` 114L `AiProfileCatalog` · `ai_resource_selection.gd` 306L `AiResourceSelection` · `ai_scan_gate.gd` 69L —
  `ai_site_crisis_rules.gd` 163L `AiSiteCrisisRules` · `ai_spatial_grid.gd` 147L `AiSpatialGrid` · `ai_tactics_rules.gd` 859L `AiTacticsRules` · `ai_threat_scan.gd` 387L —
  `ai_threat_vector_rules.gd` 267L `AiThreatVectorRules` · `ai_variety.gd` 98L `AiVariety` · `ai_wall_planner.gd` 434L — · `counter_production.gd` 879L `CounterProduction`
  `skirmish_ai_controller.gd` 999L `SkirmishAiController` · `strategic_planner.gd` 894L `StrategicPlanner` · `threat_assessor.gd` 922L `ThreatAssessor`

### `scripts/application/` — 60 scripts, 35,072 lines
- `services/ability_service.gd` 900L `AbilityService` · `services/age_service.gd` 381L `AgeService` · `services/conversion_service.gd` 360L `ConversionService`
  `services/hero_ranged_attack_service.gd` 555L `HeroRangedAttackService` · `services/hero_rpg_service.gd` 785L `HeroRpgService`
  `services/hero_skill_service.gd` 999L `HeroSkillService` · `services/skirmish_combat_resolver.gd` 239L `SkirmishCombatResolver`
  `services/skirmish_content_registry.gd` 943L `SkirmishContentRegistry` · `services/skirmish_hero_rpg_service.gd` 732L `SkirmishHeroRpgService`
  `services/skirmish_production_service.gd` 230L `SkirmishProductionService` · `services/skirmish_tech_bonuses.gd` 225L `SkirmishTechBonuses`
  `services/skirmish_worker_service.gd` 963L `SkirmishWorkerService` · `services/skirmish_world.gd` 7163L `SkirmishWorld` · `services/stance_controller.gd` 273L `StanceController`
  `services/tactics_service.gd` 524L `TacticsService` · `services/technology_service.gd` 302L `TechnologyService` · `services/territory_service.gd` 568L `TerritoryService`
  `services/visibility_service.gd` 336L `VisibilityService` · `services/worker_gather_telemetry.gd` 52L `WorkerGatherTelemetry`
  `services/worker_retarget_rules.gd` 188L `WorkerRetargetRules` · `services/world/skirmish_auto_attack_runtime.gd` 895L `SkirmishAutoAttackRuntime`
  `services/world/skirmish_bridge_rules.gd` 54L `SkirmishBridgeRules` · `services/world/skirmish_ditch_navigation.gd` 186L `SkirmishDitchNavigation`
  `services/world/skirmish_error_message_service.gd` 320L `SkirmishErrorMessageService` · `services/world/skirmish_garrison_service.gd` 611L `SkirmishGarrisonService`
  `services/world/skirmish_land_clear_cache.gd` 502L `SkirmishLandClearCache` · `services/world/skirmish_land_route_relaxation.gd` 183L `SkirmishLandRouteRelaxation`
  `services/world/skirmish_move_route_cache.gd` 337L `SkirmishMoveRouteCache` · `services/world/skirmish_natural_obstacle_flat.gd` 95L `SkirmishNaturalObstacleFlat`
  `services/world/skirmish_navigation_cache_index.gd` 193L — · `services/world/skirmish_obb_spatial_index.gd` 98L `SkirmishObbSpatialIndex`
  `services/world/skirmish_placement_service.gd` 845L `SkirmishPlacementService` · `services/world/skirmish_route_fast_clear.gd` 76L `SkirmishRouteFastClear`
  `services/world/skirmish_spacing_bounds.gd` 97L `SkirmishSpacingBounds` · `services/world/skirmish_spacing_rect_query.gd` 104L `SkirmishSpacingRectQuery`
  `services/world/skirmish_transport_service.gd` 570L `SkirmishTransportService` · `services/world/skirmish_unit_spacing.gd` 921L `SkirmishUnitSpacing`
  `services/world/skirmish_visibility_runtime.gd` 755L `SkirmishVisibilityRuntime` · `services/world/skirmish_wall_passage_rules.gd` 155L —
  `services/world/skirmish_wildlife_service.gd` 892L `SkirmishWildlifeService` · `services/world/skirmish_worker_routing.gd` 170L `SkirmishWorkerRouteHelpers`
  `services/world/skirmish_world_navigation.gd` 985L `SkirmishWorldNavigation` · `services/world/visibility_raster_chunk.gd` 125L `VisibilityRasterChunk`
  `services/world/wall_gate_upgrade_service.gd` 233L `WallGateUpgradeService` · `services/world/world3_build_production_service.gd` 791L `World3BuildProductionService`
  `services/world/world3_building_pushout_service.gd` 613L `World3BuildingPushoutService` · `services/world/world3_combat_service.gd` 552L `World3CombatService`
  `services/world/world3_command_service.gd` 660L `World3CommandService` · `services/world/world3_demolition_service.gd` 480L `World3DemolitionService`
  `services/world/world3_economy_service.gd` 430L `World3EconomyService` · `services/world/world3_entity_hooks_service.gd` 842L `World3EntityHooksService`
  `services/world/world3_hero_service.gd` 939L `World3HeroService` · `services/world/world3_lifecycle_service.gd` 696L `World3LifecycleService`
  `services/world/world3_match_service.gd` 377L `World3MatchService` · `services/world/world3_nation_tech_service.gd` 633L `World3NationTechService`
  `services/world/world3_query_service.gd` 155L `World3QueryService` · `services/world/world3_resource_index.gd` 331L `World3ResourceIndex`
  `services/world/world3_tick_service.gd` 534L `World3TickService` · `services/world/world3_worker_orders_service.gd` 585L `World3WorkerOrdersService`
  `services/world_sim_service.gd` 334L `WorldSimService`

### `scripts/core/` — 2 scripts, 148 lines
- `collision_layers.gd` 15L `CollisionLayers` · `event_bus.gd` 133L `EventBus`

### `scripts/domain/` — 147 scripts, 40,415 lines
- `chat/chat_history.gd` 159L `ChatHistory` · `chat/chat_policy.gd` 287L `ChatPolicy` · `chat/chat_rate_limiter.gd` 132L `ChatRateLimiter`
  `combat/ability_status_effect_rules.gd` 162L `AbilityStatusEffectRules` · `combat/amphibious_rules.gd` 277L `AmphibiousRules`
  `combat/auto_attack_rules.gd` 119L `AutoAttackRules` · `combat/castle_auto_fire_rules.gd` 196L `CastleAutoFireRules` · `combat/collapse_rules.gd` 34L `CollapseRules`
  `combat/combat_rules.gd` 12L `CombatRules` · `combat/combat_stance.gd` 62L `CombatStance` · `combat/combat_stance_rules.gd` 158L `CombatStanceRules`
  `combat/conversion_rules.gd` 100L `ConversionRules` · `combat/counter_rules.gd` 227L `CounterRules` · `combat/damage_matrix.gd` 191L `DamageMatrix`
  `combat/formation_debug_overlay.gd` 60L `FormationDebugOverlay` · `combat/formation_effects_rules.gd` 130L `FormationEffectsRules`
  `combat/formation_rules.gd` 262L `FormationRules` · `combat/hero_damage_modifier_rules.gd` 83L `HeroDamageModifierRules`
  `combat/large_match_closure_rules.gd` 38L `LargeMatchClosureRules` · `combat/morale_ai_awareness_rules.gd` 102L `MoraleAiAwarenessRules`
  `combat/morale_rules.gd` 173L `MoraleRules` · `combat/pure_combat_reveal_rules.gd` 20L `PureCombatRevealRules` · `combat/siege_rules.gd` 219L `SiegeRules`
  `combat/tactical_analysis_rules.gd` 123L `TacticalAnalysisRules` · `combat/transport_rules.gd` 217L `TransportRules`
  `combat/unit_stance_modifiers.gd` 157L `UnitStanceModifiers` · `combat/weather_combat_modifier_rules.gd` 156L `WeatherCombatModifierRules`
  `commands/control_groups.gd` 199L `ControlGroups` · `commands/order_queue.gd` 287L `OrderQueue` · `commands/order_rules.gd` 206L `OrderRules`
  `construction/build_grid.gd` 149L `BuildGrid` · `construction/footprint_collision.gd` 251L `FootprintCollision` · `construction/wall_line_planner.gd` 710L `WallLinePlanner`
  `content/ability_definition.gd` 175L `AbilityDefinition` · `content/age_definition.gd` 174L `AgeDefinition` · `content/ai_profile_definition.gd` 227L `AiProfileDefinition`
  `content/ai_runtime_config.gd` 143L `AiRuntimeConfig` · `content/base_resource.gd` 50L `BaseResource` · `content/building_definition.gd` 374L `BuildingDefinition`
  `content/building_upgrade_rules.gd` 220L `BuildingUpgradeRules` · `content/capture_site_definition.gd` 105L `CaptureSiteDefinition`
  `content/content_resource.gd` 19L `ContentResource` · `content/hero_definition.gd` 167L `HeroDefinition` · `content/map_definition.gd` 508L `MapDefinition`
  `content/map_event_definition.gd` 87L `MapEventDefinition` · `content/nation_definition.gd` 291L `NationDefinition` · `content/progression_resource.gd` 53L `ProgressionResource`
  `content/relic_definition.gd` 136L `RelicDefinition` · `content/technology_definition.gd` 299L `TechnologyDefinition` · `content/unit_definition.gd` 282L `UnitDefinition`
  `content/weather_definition.gd` 92L `WeatherDefinition` · `content/worker_specialization_definition.gd` 237L `WorkerSpecializationDefinition`
  `defense/garrison_alarm_rules.gd` 795L `GarrisonAlarmRules` · `defense/garrison_catalog.gd` 153L `GarrisonCatalog` · `economy/boar_behavior.gd` 698L `BoarBehavior`
  `economy/deer_behavior.gd` 506L `DeerBehavior` · `economy/dropoff_distance_rules.gd` 83L `DropoffDistanceRules` · `economy/exhausted_node_rules.gd` 110L `ExhaustedNodeRules`
  `economy/field_state.gd` 149L `FieldState` · `economy/livestock_rules.gd` 242L `LivestockRules` · `economy/passive_income_rules.gd` 997L `PassiveIncomeRules`
  `economy/repair_rules.gd` 96L `RepairRules` · `economy/resource_age_rules.gd` 66L `ResourceAgeRules` · `economy/resource_inventory.gd` 237L `ResourceInventory`
  `economy/resource_scarcity_config.gd` 104L `ResourceScarcityConfig` · `economy/sheep_behavior.gd` 394L `SheepBehavior` · `economy/tree_planting_rules.gd` 156L `TreePlantingRules`
  `economy/wild_animal_behavior_context.gd` 31L `WildAnimalBehaviorContext` · `economy/wild_animal_context.gd` 127L `WildAnimalContext`
  `economy/worker_efficiency_rules.gd` 102L `WorkerEfficiencyRules` · `entities/unit_state.gd` 128L `UnitState` · `heroes/hero_ability_tree.gd` 346L `HeroAbilityTree`
  `heroes/hero_progression.gd` 267L `HeroProgression` · `heroes/hero_recall_rules.gd` 47L `HeroRecallRules` · `heroes/hero_retinue_controller.gd` 426L `HeroRetinueController`
  `heroes/hero_rpg_rules.gd` 261L `HeroRpgRules` · `heroes/hero_skill_rules.gd` 444L `HeroSkillRules` · `heroes/nation_hero_catalog.gd` 95L `NationHeroCatalog`
  `heroes/relic_inventory.gd` 249L `RelicInventory` · `heroes/skirmish_hero_ranged_rules.gd` 563L `SkirmishHeroRangedRules`
  `heroes/skirmish_hero_rules.gd` 174L `SkirmishHeroRules` · `maps/configurable_map_archetype.gd` 41L `ConfigurableMapArchetype` · `maps/map_archetype.gd` 70L `MapArchetype`
  `maps/map_archetype_builder.gd` 904L `MapArchetypeBuilder` · `maps/map_archetype_config.gd` 329L `MapArchetypeConfig` · `maps/map_archetype_layouts.gd` 283L `MapArchetypeLayouts`
  `maps/map_archetype_registry.gd` 202L `MapArchetypeRegistry` · `maps/map_biome_profile.gd` 872L `MapBiomeProfile` · `maps/map_coverage_metrics.gd` 237L `MapCoverageMetrics`
  `maps/map_definition_from_json.gd` 643L `MapDefinitionFromJson` · `maps/map_definition_loader.gd` 83L `MapDefinitionLoader`
  `maps/map_definition_to_json.gd` 239L `MapDefinitionToJson` · `maps/map_density_resources.gd` 526L `MapDensityResources` · `maps/map_edge_forests.gd` 330L `MapEdgeForests`
  `maps/map_fish_layout.gd` 491L `MapFishLayout` · `maps/map_forest_blob_core.gd` 237L `MapForestBlobCore` · `maps/map_forest_density.gd` 248L `MapForestDensity`
  `maps/map_forest_visuals.gd` 227L `MapForestVisuals` · `maps/map_gen_config.gd` 70L `MapGenConfig` · `maps/map_gen_corridors.gd` 130L `MapGenCorridors`
  `maps/map_gen_forest_system.gd` 213L `MapGenForestSystem` · `maps/map_gen_forests.gd` 627L `MapGenForests` · `maps/map_gen_layout.gd` 93L `MapGenLayout`
  `maps/map_gen_strategic_layout.gd` 301L `MapGenStrategicLayout` · `maps/map_gen_strategic_resources.gd` 162L `MapGenStrategicResources`
  `maps/map_gen_terrain_features.gd` 282L `MapGenTerrainFeatures` · `maps/map_gen_validation.gd` 69L `MapGenValidation` · `maps/map_generator.gd` 541L `MapGenerator`
  `maps/map_mountain_layout.gd` 834L `MapMountainLayout` · `maps/map_openness.gd` 667L `MapOpenness` · `maps/map_poisson_disc.gd` 153L `MapPoissonDisc`
  `maps/map_resource_layout.gd` 870L `MapResourceLayout` · `maps/map_size_preset.gd` 210L `MapSizePreset` · `maps/map_tree_barriers.gd` 251L `MapTreeBarriers`
  `maps/map_tree_groves.gd` 214L `MapTreeGroves` · `maps/map_tree_layout.gd` 576L `MapTreeLayout` · `maps/map_woodline_blobs.gd` 281L `MapWoodlineBlobs`
  `maps/multiplayer_map_builder.gd` 761L `MultiplayerMapBuilder` · `maps/multiplayer_map_validator.gd` 848L `MultiplayerMapValidator` · `maps/terrain_shape.gd` 706L `TerrainShape`
  `match/match_countdown_state.gd` 98L `MatchCountdownState` · `match/match_roster.gd` 755L `MatchRoster` · `nations/nation_registry.gd` 304L `NationRegistry`
  `network/reconnect_policy.gd` 265L `ReconnectPolicy` · `onboarding/guided_tutorial_model.gd` 660L `GuidedTutorialModel`
  `performance/unit_batching_service.gd` 76L `UnitBatchingService` · `technology/technology_tree.gd` 343L `TechnologyTree`
  `territory/capture_site_registry.gd` 71L `CaptureSiteRegistry` · `territory/territory_placement.gd` 232L `TerritoryPlacement`
  `territory/territory_rules.gd` 227L `TerritoryRules` · `territory/territory_victory_rules.gd` 136L `TerritoryVictoryRules` · `vision/fog_grid.gd` 378L `FogGrid`
  `world/diplomacy_state.gd` 314L `DiplomacyState` · `world/map_event_scheduler.gd` 325L `MapEventScheduler` · `world/natural_obstacle_rules.gd` 131L `NaturalObstacleRules`
  `world/route_block_mask.gd` 983L `RouteBlockMask` · `world/route_block_overlay.gd` 145L `RouteBlockOverlay` · `world/route_planner.gd` 966L `RoutePlanner`
  `world/route_planner_coarse.gd` 103L — · `world/route_planner_components.gd` 79L `RoutePlannerComponents` · `world/route_planner_line.gd` 101L `RoutePlannerLine`
  `world/route_planner_pockets.gd` 240L `RoutePlannerPockets` · `world/terrain_effects.gd` 234L `TerrainEffects` · `world/terrain_height_cache.gd` 187L —
  `world/trade_network.gd` 411L `TradeNetwork` · `world/unit_spacing_rules.gd` 126L `UnitSpacingRules` · `world/weather_cycle.gd` 361L `WeatherCycle`

### `scripts/entities/` — 10 scripts, 5,077 lines
- `skirmish/animal_behavior_bridge.gd` 144L `AnimalBehaviorBridge` · `skirmish/building_entity.gd` 859L `BuildingEntity` · `skirmish/ditch_rules.gd` 185L `DitchRules`
  `skirmish/harvest_state.gd` 251L `HarvestState` · `skirmish/resource_node_entity.gd` 999L `ResourceNodeEntity`
  `skirmish/resource_node_visual_sync.gd` 179L `ResourceNodeVisualSync` · `skirmish/skirmish_selection_indicator.gd` 413L `SkirmishSelectionIndicator`
  `skirmish/skirmish_unit_entity.gd` 949L `SkirmishUnitEntity` · `skirmish/skirmish_unit_gear_builder.gd` 99L `SkirmishUnitGearBuilder` · `test_valley_map.gd` 999L `TestValleyMap`

### `scripts/infrastructure/` — 11 scripts, 3,187 lines
- `accessibility_palette.gd` 339L `AccessibilityPalette` · `async_job.gd` 173L `AsyncJob` · `audio_settings_applier.gd` 82L `AudioSettingsApplier`
  `build_info.gd` 112L `BuildInfo` · `game_settings.gd` 713L `GameSettings` · `graphics_settings_applier.gd` 354L `GraphicsSettingsApplier`
  `hardware_capability_detector.gd` 146L `HardwareCapabilityDetector` · `key_binding_service.gd` 562L `KeyBindingService` · `local_skirmish_state.gd` 44L `LocalSkirmishState`
  `map_type_catalog.gd` 187L `MapTypeCatalog` · `match_setup_state.gd` 475L `MatchSetupState`

### `scripts/networking/` — 35 scripts, 14,592 lines
- `command_rate_limiter.gd` 171L `CommandRateLimiter` · `dedicated/bridge_transport_guard.gd` 129L `BridgeTransportGuard` · `dedicated/dedicated_server.gd` 882L `DedicatedServer`
  `dedicated/dedicated_server_auth.gd` 158L `DedicatedServerAuth` · `dedicated/dedicated_server_bridge.gd` 939L `DedicatedServerBridge`
  `dedicated/dedicated_server_chat.gd` 101L `DedicatedServerChat` · `dedicated/dedicated_server_config.gd` 266L `DedicatedServerConfig`
  `dedicated/dedicated_server_log.gd` 252L `DedicatedServerLog` · `dedicated/dedicated_server_ops.gd` 337L `DedicatedServerOps`
  `dedicated/dedicated_server_readiness.gd` 30L `DedicatedServerReadiness` · `dedicated/dedicated_server_reconnect_flow.gd` 143L `DedicatedServerReconnectFlow`
  `dedicated/dedicated_server_room_flow.gd` 156L `DedicatedServerRoomFlow` · `dedicated/room_chat_relay.gd` 91L `RoomChatRelay`
  `dedicated/room_moderation_support.gd` 187L `RoomModerationSupport` · `dedicated/room_registry.gd` 965L `RoomRegistry`
  `dedicated/room_roster_support.gd` 648L `RoomRosterSupport` · `dedicated/skirmish_bridge_sanitizer.gd` 325L `SkirmishBridgeSanitizer`
  `dedicated_connection_state.gd` 77L `DedicatedConnectionState` · `dedicated_room_client.gd` 999L `DedicatedRoomClient`
  `dedicated_room_client_snapshots.gd` 91L `DedicatedRoomClientSnapshots` · `delta_compression.gd` 114L `DeltaCompression` · `network_transport.gd` 217L `NetworkTransport`
  `room_chat_client.gd` 238L `RoomChatClient` · `skirmish/skirmish_client_context.gd` 123L `SkirmishClientContext`
  `skirmish/skirmish_command_codec.gd` 503L `SkirmishCommandCodec` · `skirmish/skirmish_command_executor.gd` 191L `SkirmishCommandExecutor`
  `skirmish/skirmish_interest.gd` 718L `SkirmishInterest` · `skirmish/skirmish_room_client.gd` 991L `SkirmishRoomClient`
  `skirmish/skirmish_room_simulation.gd` 994L `SkirmishRoomSimulation` · `skirmish/skirmish_snapshot.gd` 699L `SkirmishSnapshot`
  `skirmish/skirmish_view_sync.gd` 328L `SkirmishViewSync` · `skirmish/skirmish_wire.gd` 947L `SkirmishWire` · `skirmish/skirmish_wire_decode.gd` 838L `SkirmishWireDecode`
  `skirmish/skirmish_wire_details.gd` 584L `SkirmishWireDetails` · `skirmish/skirmish_wire_relics.gd` 160L `SkirmishWireRelics`

### `scripts/presentation/` — 418 scripts, 147,250 lines
- `animation/animation_animal_sync.gd` 47L — · `animation/animation_reconcile_job.gd` 57L — · `animation/battlefield_vfx_controller.gd` 978L `BattlefieldVfxController`
  `animation/combat_animation_feedback.gd` 67L `CombatAnimationFeedback` · `animation/fish_shoal_animator.gd` 286L `FishShoalAnimator`
  `animation/fish_shoal_tracker.gd` 272L `FishShoalTracker` · `animation/procedural_animation_binder.gd` 515L `ProceduralAnimationBinder`
  `animation/procedural_animator.gd` 980L `ProceduralAnimator` · `animation/procedural_animator_poses.gd` 308L `ProceduralAnimatorPoses`
  `animation/procedural_attack_poses.gd` 300L `ProceduralAttackPoses` · `animation/procedural_pose_blender.gd` 120L `ProceduralPoseBlender`
  `animation/procedural_pose_writer.gd` 350L `ProceduralPoseWriter` · `animation/procedural_ship_pose.gd` 196L `ProceduralShipPose`
  `animation/sheep_animator.gd` 655L `SheepAnimator` · `animation/sheep_tracker.gd` 224L — · `animation/skirmish_anim_record.gd` 57L `SkirmishAnimRecord`
  `animation/skirmish_anim_unit_updater.gd` 141L `SkirmishAnimUnitUpdater` · `animation/skirmish_animation_controller.gd` 993L `SkirmishAnimationController`
  `animation/skirmish_animation_lod.gd` 98L `SkirmishAnimationLod` · `animation/skirmish_animation_readers.gd` 143L `SkirmishAnimationReaders`
  `animation/skirmish_worker_animation_sync.gd` 57L — · `animation/tree_felling_fx_controller.gd` 694L `TreeFellingFxController`
  `animation/unit_gait_rules.gd` 319L `UnitGaitRules` · `animation/vfx_constants.gd` 127L `VfxConstants` · `animation/vfx_entity_readers.gd` 296L `VfxEntityReaders`
  `animation/vfx_math.gd` 18L `VfxMath` · `animation/vfx_mesh_material_cache.gd` 144L `VfxMeshMaterialCache` · `animation/vfx_records.gd` 77L `VfxRecords`
  `animation/vfx_spawner.gd` 294L `VfxSpawner` · `animation/weapon_stance_poses.gd` 194L `WeaponStancePoses` · `animation/wild_animal_animator.gd` 726L `WildAnimalAnimator`
  `animation/wild_animal_tracker.gd` 533L `WildAnimalTracker` · `animation/worker_tool_poses.gd` 147L `WorkerToolPoses` · `animation/worker_tool_rig.gd` 128L `WorkerToolRig`
  `animation/worker_tool_rules.gd` 134L `WorkerToolRules` · `animation/worker_work_animator.gd` 562L `WorkerWorkAnimator`
  `audio/ambience_context_rules.gd` 108L `AmbienceContextRules` · `audio/ambience_director.gd` 529L `AmbienceDirector` · `audio/audio_cue_catalog.gd` 356L `AudioCueCatalog`
  `audio/audio_cue_service.gd` 985L `AudioCueService` · `audio/audio_world_bridge.gd` 428L `AudioWorldBridge` · `audio/menu_music_controller.gd` 66L `MenuMusicController`
  `audio/music_director.gd` 688L `MusicDirector` · `audio/music_track_renderer.gd` 428L `MusicTrackRenderer` · `audio/network_audio_parity.gd` 166L `NetworkAudioParity`
  `audio/network_match_audio_controller.gd` 412L `NetworkMatchAudioController` · `audio/positional_audio_pool.gd` 228L `PositionalAudioPool`
  `audio/procedural_audio_synth.gd` 444L `ProceduralAudioSynth` · `bounds/map_edge_void.gd` 500L `MapEdgeVoid`
  `buildings/building_ambient_animator.gd` 216L `BuildingAmbientAnimator` · `buildings/building_ambient_kit.gd` 377L `BuildingAmbientKit`
  `buildings/building_ambient_specs.gd` 354L `BuildingAmbientSpecs` · `buildings/building_aura_visual.gd` 501L `BuildingAuraVisual`
  `buildings/building_construction_visual.gd` 520L `BuildingConstructionVisual` · `buildings/building_visual_hydration.gd` 64L —
  `camera/rts_camera_controller.gd` 437L `RtsCameraController` · `content/building_core_fort_factory.gd` 496L `BuildingCoreFortFactory`
  `content/building_core_hall_factory.gd` 772L `BuildingCoreHallFactory` · `content/building_core_kit.gd` 218L `BuildingCoreKit`
  `content/building_frontier_models_a.gd` 175L `BuildingFrontierModelsA` · `content/building_frontier_models_b.gd` 212L `BuildingFrontierModelsB`
  `content/building_frontier_models_c.gd` 318L `BuildingFrontierModelsC` · `content/building_grounding.gd` 313L `BuildingGrounding`
  `content/building_material_palette.gd` 333L `BuildingMaterialPalette` · `content/building_review.gd` 326L `BuildingReview`
  `content/building_visual_kit.gd` 118L `BuildingVisualKit` · `content/building_wave2_models_a.gd` 297L `BuildingWave2ModelsA`
  `content/building_wave2_models_b.gd` 277L `BuildingWave2ModelsB` · `content/building_wave2_models_c.gd` 364L `BuildingWave2ModelsC`
  `content/castle_model_factory.gd` 211L `CastleModelFactory` · `content/character_core_unit_models.gd` 282L `CharacterCoreUnitModels`
  `content/character_expansion_unit_models.gd` 280L `CharacterExpansionUnitModels` · `content/character_hero_models.gd` 190L `CharacterHeroModels`
  `content/character_model_base.gd` 101L `CharacterModelBase` · `content/character_model_equipment.gd` 99L `CharacterModelEquipment`
  `content/character_model_factory.gd` 142L `CharacterModelFactory` · `content/character_mounted_models.gd` 240L `CharacterMountedModels`
  `content/character_siege_models.gd` 115L `CharacterSiegeModels` · `content/content_gallery.gd` 797L `ContentGallery` · `content/ditch_model.gd` 133L `DitchModel`
  `content/equipment_profiles.gd` 169L `EquipmentProfiles` · `content/field_structure_factory.gd` 220L `FieldStructureFactory`
  `content/fish_mesh_builder.gd` 443L `FishMeshBuilder` · `content/fish_shoal_model.gd` 86L `FishShoalModel` · `content/forest_model_factory.gd` 320L `ForestModelFactory`
  `content/frontier_structure_factory.gd` 815L `FrontierStructureFactory` · `content/hand_attachment_rig.gd` 904L `HandAttachmentRig`
  `content/house_structure_factory.gd` 264L `HouseStructureFactory` · `content/model_scale_policy.gd` 159L `ModelScalePolicy`
  `content/nation_caravanserai_visuals.gd` 133L `NationCaravanseraiVisuals` · `content/nation_character_factory.gd` 640L `NationCharacterFactory`
  `content/nation_lodge_visuals.gd` 126L `NationLodgeVisuals` · `content/nation_sanctum_visuals.gd` 112L `NationSanctumVisuals`
  `content/nation_structure_factory.gd` 443L `NationStructureFactory` · `content/nation_structure_visuals_factory.gd` 127L `NationStructureVisualsFactory`
  `content/naval_expansion_factory.gd` 584L `NavalExpansionFactory` · `content/naval_model_factory.gd` 402L `NavalModelFactory`
  `content/placeholder_model_factory.gd` 747L `PlaceholderModelFactory` · `content/placeholder_palette.gd` 493L `PlaceholderPalette` · `content/prop_builder.gd` 412L `PropBuilder`
  `content/resource_node_fallback_model.gd` 83L `ResourceNodeFallbackModel` · `content/roster_character_cavalry_models.gd` 267L `RosterCharacterCavalryModels`
  `content/roster_character_factory.gd` 55L `RosterCharacterFactory` · `content/roster_character_infantry_models.gd` 561L `RosterCharacterInfantryModels`
  `content/roster_character_siege_models.gd` 149L `RosterCharacterSiegeModels` · `content/sapling_model_factory.gd` 98L `SaplingModelFactory`
  `content/shared_character_factory.gd` 111L `SharedCharacterFactory` · `content/sheep_model_builder.gd` 239L `SheepModelBuilder` · `content/sheep_review.gd` 312L `SheepReview`
  `content/structure_fortification_builders.gd` 284L `StructureFortificationBuilders` · `content/structure_military_builders.gd` 259L `StructureMilitaryBuilders`
  `content/structure_model_factory.gd` 187L `StructureModelFactory` · `content/structure_prop_kit.gd` 113L `StructurePropKit`
  `content/structure_resource_builders.gd` 166L `StructureResourceBuilders` · `content/structure_settlement_builders.gd` 370L `StructureSettlementBuilders`
  `content/territory_site_model_factory.gd` 325L `TerritorySiteModelFactory` · `content/unit_variation.gd` 346L `UnitVariation`
  `content/wave2_cavalry_factory.gd` 350L `Wave2CavalryFactory` · `content/wave2_character_factory.gd` 116L `Wave2CharacterFactory`
  `content/wave2_infantry_factory.gd` 539L `Wave2InfantryFactory` · `content/wave2_siege_factory.gd` 334L `Wave2SiegeFactory`
  `content/wave2_structure_factory.gd` 912L `Wave2StructureFactory` · `content/wooden_bridge_model.gd` 40L `WoodenBridgeModel`
  `effects/accessibility_cue_kit.gd` 200L `AccessibilityCueKit` · `effects/ambient_fx_factory.gd` 473L `AmbientFxFactory`
  `effects/atmosphere_director.gd` 213L `AtmosphereDirector` · `effects/building_damage_visual.gd` 460L `BuildingDamageVisual` · `effects/burning_effect.gd` 319L `BurningEffect`
  `effects/contact_shadow_field.gd` 752L `ContactShadowField` · `effects/match_ambient_fx_controller.gd` 671L `MatchAmbientFxController`
  `effects/rubble_visual.gd` 233L `RubbleVisual` · `effects/team_color_applier.gd` 679L `TeamColorApplier` · `effects/team_colors.gd` 55L `TeamColors`
  `environment/building_ground_patches.gd` 207L `BuildingGroundPatches` · `environment/environment_resource_batcher.gd` 621L `EnvironmentResourceBatcher`
  `environment/foliage_variation.gd` 78L `FoliageVariation` · `environment/forest_placement_grid.gd` 22L `ForestPlacementGrid`
  `environment/ground_cover_kit.gd` 131L `GroundCoverKit` · `environment/map_prepared_cache.gd` 127L `MapPreparedCache`
  `environment/procedural_ground_cover.gd` 332L `ProceduralGroundCover` · `environment/procedural_terrain_controller.gd` 190L `ProceduralTerrainController`
  `environment/terrain_noise_lut.gd` 131L `TerrainNoiseLut` · `environment/valley_backdrop.gd` 893L `ValleyBackdrop`
  `environment/valley_biome_dressing.gd` 887L `ValleyBiomeDressing` · `environment/valley_biome_props.gd` 378L `ValleyBiomeProps`
  `environment/valley_dressing.gd` 611L `ValleyDressing` · `environment/valley_forests.gd` 986L `ValleyForests` · `environment/valley_ground.gd` 630L `ValleyGround`
  `environment/valley_mountains.gd` 620L `ValleyMountains` · `environment/valley_terrain_mesh.gd` 356L `ValleyTerrainMesh` · `environment/valley_water.gd` 889L `ValleyWater`
  `fog/fog_building_ghost.gd` 228L `FogBuildingGhost` · `fog/fog_of_war_controller.gd` 530L `FogOfWarController` · `fog/fog_visibility_presenter.gd` 999L `FogVisibilityPresenter`
  `heroes/hero_aim_marker.gd` 77L `HeroAimMarker` · `heroes/hero_card_divider.gd` 27L `HeroCardDivider` · `heroes/hero_crest_control.gd` 128L `HeroCrestControl`
  `heroes/hero_crosshair_control.gd` 95L `HeroCrosshairControl` · `heroes/hero_health_bar_control.gd` 96L `HeroHealthBarControl`
  `heroes/hero_mount_animator.gd` 491L `HeroMountAnimator` · `heroes/hero_mount_presenter.gd` 399L `HeroMountPresenter`
  `heroes/hero_ranged_aim_solver.gd` 412L `HeroRangedAimSolver` · `heroes/hero_ranged_fx_factory.gd` 188L `HeroRangedFxFactory`
  `heroes/hero_ranged_projectile_fx.gd` 413L `HeroRangedProjectileFx` · `heroes/hero_recall_notice.gd` 107L `HeroRecallNotice` · `heroes/hero_skill_bar.gd` 477L `HeroSkillBar`
  `heroes/hero_skill_input.gd` 184L `HeroSkillInput` · `heroes/hero_skill_vfx.gd` 435L `HeroSkillVfx` · `hud/building_thumbnail_cache.gd` 884L `BuildingThumbnailCache`
  `hud/chat_panel.gd` 925L `ChatPanel` · `hud/chat_panel_builder.gd` 189L `ChatPanelBuilder` · `hud/chat_panel_style.gd` 78L `ChatPanelStyle` · `hud/chat_review.gd` 107L —
  `hud/hud_icon_prewarm.gd` 144L `HudIconPrewarm` · `hud/icon_prop_emblem_factory.gd` 539L `IconPropEmblemFactory` · `hud/icon_prop_factory.gd` 335L `IconPropFactory`
  `hud/icon_thumbnail_cache.gd` 247L `IconThumbnailCache` · `hud/resource_hud_rates.gd` 318L `ResourceHudRates` · `hud/stance_morale_indicators.gd` 160L `StanceMoraleIndicators`
  `input/skirmish_touch_controls.gd` 492L `SkirmishTouchControls` · `input/touch_command_controller.gd` 31L `TouchCommandController`
  `input/touch_gesture_rules.gd` 319L `TouchGestureRules` · `match/network_build_ghost.gd` 314L `NetworkBuildGhost` · `match/network_command_mode.gd` 43L `NetworkCommandMode`
  `match/network_entity_view.gd` 460L `NetworkEntityView` · `match/network_hud_entity.gd` 387L `NetworkHudEntity`
  `match/network_hud_passive_breakdown.gd` 163L `NetworkHudPassiveBreakdown` · `match/network_hud_presenter.gd` 978L `NetworkHudPresenter`
  `match/network_hud_world.gd` 830L `NetworkHudWorld` · `match/network_hud_world_rules.gd` 998L `NetworkHudWorldRules` · `match/network_match_chat.gd` 191L `NetworkMatchChat`
  `match/network_match_flow.gd` 358L `NetworkMatchFlow` · `match/network_match_hud_glue.gd` 328L `NetworkMatchHudGlue` · `match/network_match_input.gd` 993L `NetworkMatchInput`
  `match/network_match_intents.gd` 586L `NetworkMatchIntents` · `match/network_match_map_cache.gd` 186L `NetworkMatchMapCache`
  `match/network_match_menu.gd` 158L `NetworkMatchMenu` · `match/network_match_mirror.gd` 487L `NetworkMatchMirror`
  `match/network_match_presenter.gd` 585L `NetworkMatchPresenter` · `match/network_match_rematch.gd` 97L `NetworkMatchRematch`
  `match/network_match_result_rules.gd` 413L `NetworkMatchResultRules` · `match/network_match_selection_rules.gd` 63L —
  `match/network_match_target_modes.gd` 48L `NetworkMatchTargetModes` · `match/network_match_touch.gd` 40L `NetworkMatchTouch`
  `match/network_match_view_model.gd` 214L `NetworkMatchViewModel` · `match/network_skirmish_match.gd` 999L `NetworkSkirmishMatch`
  `match/reconnect_overlay.gd` 226L `ReconnectOverlay` · `menus/game_setup.gd` 995L `GameSetup` · `menus/game_setup_ai_profiles.gd` 113L `GameSetupAiProfiles`
  `menus/lobby_moderation_model.gd` 112L `LobbyModerationModel` · `menus/lobby_roster_model.gd` 996L `LobbyRosterModel` · `menus/lobby_ux_helpers.gd` 150L `LobbyUxHelpers`
  `menus/lobby_widgets.gd` 800L `LobbyWidgets` · `menus/local_lobby_model.gd` 505L `LocalLobbyModel` · `menus/local_lobby_widgets.gd` 815L `LocalLobbyWidgets`
  `menus/local_skirmish_lobby.gd` 437L `LocalSkirmishLobby` · `menus/main_menu.gd` 999L `MainMenu` · `menus/main_menu_icons.gd` 112L `MainMenuIcons`
  `menus/map_preview.gd` 920L `MapPreview` · `menus/map_preview_3d.gd` 842L `MapPreview3D` · `menus/map_preview_3d_model.gd` 451L `MapPreview3DModel`
  `menus/map_preview_model.gd` 799L `MapPreviewModel` · `menus/map_select.gd` 906L `MapSelect` · `menus/match_setup_bar.gd` 359L `MatchSetupBar`
  `menus/nation_emblem.gd` 113L `NationEmblem` · `menus/nation_select.gd` 982L `NationSelect` · `menus/nation_select_icons.gd` 112L `NationSelectIcons`
  `menus/server_browser.gd` 768L `ServerBrowser` · `menus/server_browser_filter_bar.gd` 152L `ServerBrowserFilterBar`
  `menus/server_browser_lobby_actions.gd` 254L `ServerBrowserLobbyActions` · `menus/server_browser_room_row.gd` 55L `ServerBrowserRoomRow`
  `menus/skirmish_lobby.gd` 998L `SkirmishLobby` · `performance/accessibility_mode_watcher.gd` 79L `AccessibilityModeWatcher`
  `performance/animated_resource_batcher.gd` 141L `AnimatedResourceBatcher` · `performance/content_template_prewarmer.gd` 102L —
  `performance/hero_view_scene_profile.gd` 275L `HeroViewSceneProfile` · `performance/scenery_detail_lod.gd` 185L `SceneryDetailLod`
  `performance/shader_warmup_service.gd` 342L `ShaderWarmupService` · `performance/static_model_batcher.gd` 745L `StaticModelBatcher`
  `performance/unit_model_batcher.gd` 326L `UnitModelBatcher` · `performance/unit_multimesh_batch.gd` 815L `UnitMultiMeshBatch`
  `performance/visibility_culling_controller.gd` 955L `VisibilityCullingController` · `performance/visibility_culling_mass_pass.gd` 138L `VisibilityCullingMassPass`
  `performance/visibility_culling_queries.gd` 121L — · `performance/visibility_culling_ranges.gd` 33L `VisibilityCullingRanges`
  `performance/webgl_debug_probe.gd` 61L `WebglDebugProbe` · `rendering/occlusion_culling.gd` 119L `OcclusionCulling` · `selection/world_picker.gd` 115L `WorldPicker`
  `skirmish/garrison_alarm_input.gd` 69L `GarrisonAlarmInput` · `skirmish/garrison_aura_visual_layer.gd` 383L `GarrisonAuraVisualLayer`
  `skirmish/guided_tutorial_panel.gd` 540L `GuidedTutorialPanel` · `skirmish/health_bar_candidates.gd` 368L — · `skirmish/health_bar_painter.gd` 200L —
  `skirmish/health_bar_rules.gd` 487L `HealthBarRules` · `skirmish/health_bar_scheduling.gd` 213L — · `skirmish/hero_camera_occlusion_math.gd` 43L `HeroCameraOcclusionMath`
  `skirmish/hero_mode_overlay.gd` 977L `HeroModeOverlay` · `skirmish/hero_third_person_controller.gd` 999L `HeroThirdPersonController` · `skirmish/hud3_commands.gd` 360L —
  `skirmish/hud3_input.gd` 146L — · `skirmish/hud3_layout.gd` 157L — · `skirmish/hud3_queries.gd` 71L — · `skirmish/hud3_setup.gd` 147L — · `skirmish/hud3_state_updates.gd` 253L —
  `skirmish/hud3_visibility.gd` 201L — · `skirmish/hud_chat_panel.gd` 296L — · `skirmish/hud_command_layer.gd` 167L — · `skirmish/hud_definition_glue.gd` 255L —
  `skirmish/hud_definition_rules.gd` 138L `HudDefinitionRules` · `skirmish/hud_hero_view.gd` 196L — · `skirmish/hud_icon_actions.gd` 198L `HudIconActions`
  `skirmish/hud_icon_buildings.gd` 531L `HudIconBuildings` · `skirmish/hud_icon_catalog.gd` 186L `HudIconCatalog` · `skirmish/hud_icon_draw.gd` 174L `HudIconDraw`
  `skirmish/hud_icon_loader.gd` 63L `HudIconLoader` · `skirmish/hud_icon_naval.gd` 194L `HudIconNaval` · `skirmish/hud_icon_progression.gd` 187L `HudIconProgression`
  `skirmish/hud_icon_resources.gd` 212L `HudIconResources` · `skirmish/hud_icon_units.gd` 316L `HudIconUnits` · `skirmish/hud_icon_units_expansion.gd` 285L `HudIconUnitsExpansion`
  `skirmish/hud_icon_worker_actions.gd` 204L `HudIconWorkerActions` · `skirmish/hud_input_guard.gd` 102L `HudInputGuard`
  `skirmish/hud_inspect_targets.gd` 250L `HudInspectTargets` · `skirmish/hud_menu_building_view.gd` 789L — · `skirmish/hud_menu_handlers.gd` 184L —
  `skirmish/hud_menu_state.gd` 773L — · `skirmish/hud_menu_views.gd` 588L — · `skirmish/hud_multi_building_rules.gd` 468L — · `skirmish/hud_multi_building_view.gd` 483L —
  `skirmish/hud_multi_selection_presenter.gd` 165L — · `skirmish/hud_onboarding_hint.gd` 250L `HudOnboardingHint` · `skirmish/hud_overlays.gd` 195L —
  `skirmish/hud_parity_rules.gd` 146L `HudParityRules` · `skirmish/hud_resource_event_bridge.gd` 38L `HudResourceEventBridge`
  `skirmish/hud_resource_insights.gd` 319L `HudResourceInsights` · `skirmish/hud_resource_view.gd` 186L — · `skirmish/hud_result_overlay.gd` 183L —
  `skirmish/hud_selection_view.gd` 110L — · `skirmish/hud_theme_badges.gd` 65L `HudThemeResourceBadge` · `skirmish/hud_theme_frame_overlay.gd` 144L `HudThemeFrameOverlay`
  `skirmish/hud_theme_motion.gd` 108L `HudThemeMotion` · `skirmish/hud_theme_runtime.gd` 261L `HudThemeRuntime` · `skirmish/hud_theme_tokens.gd` 182L `HudThemeTokens`
  `skirmish/hud_upgrade_state.gd` 317L — · `skirmish/hud_worker_actions_view.gd` 235L — · `skirmish/hud_world_event_banner.gd` 194L `HudWorldEventBanner`
  `skirmish/income_aura_visual_layer.gd` 572L `IncomeAuraVisualLayer` · `skirmish/match2_hud_sync.gd` 399L — · `skirmish/match2_menu_flow.gd` 346L —
  `skirmish/match2_presentation_bindings.gd` 481L — · `skirmish/match2_scene_setup.gd` 449L — · `skirmish/match2_tutorial.gd` 279L — · `skirmish/match2_ui_intents.gd` 486L —
  `skirmish/match2_world_signals.gd` 538L — · `skirmish/match3_lifecycle.gd` 341L — · `skirmish/match3_presentation_proxies.gd` 118L —
  `skirmish/match_order_presenter.gd` 215L `MatchOrderPresenter` · `skirmish/match_presentation_queries.gd` 47L `MatchPresentationQueries`
  `skirmish/match_progression_presenter.gd` 334L `MatchProgressionPresenter` · `skirmish/match_result_model.gd` 411L `MatchResultModel`
  `skirmish/match_result_panel.gd` 260L `MatchResultPanel` · `skirmish/match_selection_presenter.gd` 946L `MatchSelectionPresenter`
  `skirmish/match_stats_tracker.gd` 123L `MatchStatsTracker` · `skirmish/match_worker_panel_presenter.gd` 259L `MatchWorkerPanelPresenter`
  `skirmish/minimap_blip_batch.gd` 262L `MinimapBlipBatch` · `skirmish/minimap_blip_collector.gd` 24L `MinimapBlipCollector` · `skirmish/minimap_blip_job.gd` 249L —
  `skirmish/minimap_blip_renderer.gd` 167L `MinimapBlipRenderer` · `skirmish/minimap_chrome_layer.gd` 68L `MinimapChromeLayer` · `skirmish/minimap_event_bridge.gd` 200L —
  `skirmish/minimap_objective_layer.gd` 179L `MinimapObjectiveLayer` · `skirmish/minimap_ocean_layer.gd` 177L `MinimapOceanLayer`
  `skirmish/minimap_ping_layer.gd` 78L `MinimapPingLayer` · `skirmish/minimap_relic_blips.gd` 74L `MinimapRelicBlips` · `skirmish/minimap_static_bake.gd` 175L —
  `skirmish/minimap_terrain_layer.gd` 237L `MinimapTerrainLayer` · `skirmish/minimap_view_polygon.gd` 47L — · `skirmish/order_queue_strip.gd` 231L `OrderQueueStrip`
  `skirmish/placement_hold_rotate.gd` 89L `PlacementHoldRotate` · `skirmish/presentation_signal_hub.gd` 58L `PresentationSignalHub`
  `skirmish/production_queue_strip.gd` 301L `ProductionQueueStrip` · `skirmish/relic_pickup_visual_layer.gd` 508L `RelicPickupVisualLayer`
  `skirmish/skirmish_build_placer.gd` 969L `SkirmishBuildPlacer` · `skirmish/skirmish_build_rotate_input.gd` 68L —
  `skirmish/skirmish_carry_indicator.gd` 223L `SkirmishCarryIndicators` · `skirmish/skirmish_command_input.gd` 114L `SkirmishCommandInput`
  `skirmish/skirmish_command_menu.gd` 828L `SkirmishCommandMenu` · `skirmish/skirmish_command_menu_cost_overlay.gd` 64L `SkirmishCommandMenuCostOverlay`
  `skirmish/skirmish_command_menu_cost_strip.gd` 192L `SkirmishCommandMenuCostStrip` · `skirmish/skirmish_command_menu_styles.gd` 119L `SkirmishCommandMenuStyles`
  `skirmish/skirmish_command_menu_tiles.gd` 785L `SkirmishCommandMenuTiles` · `skirmish/skirmish_command_section.gd` 562L `SkirmishCommandSectionPanel`
  `skirmish/skirmish_cursor_controller.gd` 657L `SkirmishCursorController` · `skirmish/skirmish_cursor_rules.gd` 323L `SkirmishCursorRules`
  `skirmish/skirmish_hover_pick_cache.gd` 449L `SkirmishHoverPickCache` · `skirmish/skirmish_hud.gd` 1234L `SkirmishHud` · `skirmish/skirmish_hud_decor.gd` 279L `SkirmishHudDecor`
  `skirmish/skirmish_hud_format.gd` 754L `SkirmishHudFormat` · `skirmish/skirmish_hud_icons.gd` 54L `SkirmishHudIcons`
  `skirmish/skirmish_input_controller.gd` 996L `SkirmishInputController` · `skirmish/skirmish_inspect_live_fields.gd` 215L `SkirmishInspectLiveFields`
  `skirmish/skirmish_livestock_input.gd` 87L `SkirmishLivestockInput` · `skirmish/skirmish_match.gd` 995L `SkirmishMatch`
  `skirmish/skirmish_match_result_adapter.gd` 124L `SkirmishMatchResultAdapter` · `skirmish/skirmish_minimap.gd` 921L `SkirmishMinimap`
  `skirmish/skirmish_order_requests.gd` 264L `SkirmishOrderRequests` · `skirmish/skirmish_order_router.gd` 87L `SkirmishOrderRouter` · `skirmish/skirmish_pick_broadphase.gd` 148L —
  `skirmish/skirmish_pick_event_bridge.gd` 58L `SkirmishPickEventBridge` · `skirmish/skirmish_picking.gd` 596L `SkirmishPicking`
  `skirmish/skirmish_rally_marker.gd` 140L `SkirmishRallyMarker` · `skirmish/skirmish_selection.gd` 354L `SkirmishSelection` · `skirmish/skirmish_selection_box_rules.gd` 87L —
  `skirmish/skirmish_selection_hotkeys.gd` 357L `SkirmishSelectionHotkeys` · `skirmish/skirmish_stance_ui.gd` 100L `SkirmishStanceUi`
  `skirmish/skirmish_transport_input.gd` 339L `SkirmishTransportInput` · `skirmish/skirmish_tutorial_adapter.gd` 261L `SkirmishTutorialAdapter`
  `skirmish/territory_hud_model.gd` 392L `TerritoryHudModel` · `skirmish/territory_hud_panel.gd` 667L `TerritoryHudPanel`
  `skirmish/territory_site_visual.gd` 159L `TerritorySiteVisual` · `skirmish/territory_site_visual_layer.gd` 218L `TerritorySiteVisualLayer`
  `skirmish/unit_selection_radius_rules.gd` 70L `UnitSelectionRadiusRules` · `skirmish/wall_chain_ghost_preview.gd` 920L `WallChainGhostPreview`
  `skirmish/world_health_bar_layer.gd` 971L `WorldHealthBarLayer` · `ui/controller_hint_bar.gd` 246L `ControllerHintBar` · `ui/guided_tutorial_state.gd` 108L `GuidedTutorialState`
  `ui/help_content_builder.gd` 921L `HelpContentBuilder` · `ui/help_content_sections.gd` 528L `HelpContentSections` · `ui/help_overlay.gd` 662L `HelpOverlay`
  `ui/inspect_building_tier_info.gd` 198L `InspectBuildingTierInfo` · `ui/inspect_character_guide.gd` 974L `InspectCharacterGuide`
  `ui/inspect_content_builder.gd` 996L `InspectContentBuilder` · `ui/inspect_content_format.gd` 519L `InspectContentFormat` · `ui/inspect_guide_format.gd` 550L `InspectGuideFormat`
  `ui/inspect_hero_rpg_pages.gd` 349L `InspectHeroRpgPages` · `ui/inspect_overlay.gd` 866L `InspectOverlay` · `ui/inspect_transport_info.gd` 73L `InspectTransportInfo`
  `ui/key_binding_capture.gd` 278L `KeyBindingCapture` · `ui/key_binding_controls.gd` 364L `KeyBindingControls` · `ui/loading_screen.gd` 496L —
  `ui/onboarding_hints.gd` 175L `OnboardingHints` · `ui/pause_menu.gd` 506L `PauseMenu` · `ui/settings_accessibility_controls.gd` 103L `SettingsAccessibilityControls`
  `ui/settings_overlay.gd` 952L `SettingsOverlay` · `ui/settings_overlay_icons.gd` 143L `SettingsOverlayIcons` · `ui/text_focus_guard.gd` 32L `TextFocusGuard`
  `ui/ui_glyph_catalog.gd` 196L `UiGlyphCatalog` · `ui/ui_glyph_icons.gd` 470L `UiGlyphIcons` · `ui/ui_icon_helper.gd` 184L `UiIconHelper`
  `ui/wars_of_zurna_theme.gd` 703L `WarsOfZurnaTheme` · `ui_providers/combat_log_provider.gd` 521L `CombatLogProvider`
  `ui_providers/counter_hint_provider.gd` 501L `CounterHintProvider` · `ui_providers/minimap_threat_provider.gd` 421L `MinimapThreatProvider`
  `ui_providers/relic_gallery_provider.gd` 171L `RelicGalleryProvider` · `ui_providers/tech_tree_data_provider.gd` 490L `TechTreeDataProvider`
  `water/water_fords.gd` 120L `WaterFords` · `water/water_material.gd` 125L `WaterMaterial` · `water/water_ridge_dressing.gd` 122L `WaterRidgeDressing`

## 4. Data resources (`.tres`)

> 227 resources in 16 folders. Entry format: `file.tres` (`id`); headings show `script_class`.

### `data/abilities/` — 16 resources, AbilityDefinition
- `call_retinue.tres` (`ability.call_retinue`) · `campfire_warmth.tres` (`ability.campfire_warmth`) · `command_aura.tres` (`ability.command_aura`)
  `dawn_benediction.tres` (`ability.dawn_benediction`) · `frost_field.tres` (`ability.frost_field`) · `hawkeye_volley.tres` (`ability.hawkeye_volley`)
  `healing_aura.tres` (`ability.healing_aura`) · `incendiary_volley.tres` (`ability.incendiary_volley`) · `iron_oath.tres` (`ability.iron_oath`)
  `mend_allies.tres` (`ability.mend_allies`) · `poison_cloud.tres` (`ability.poison_cloud`) · `rally_cry.tres` (`ability.rally_cry`) · `sandstorm.tres` (`ability.sandstorm`)
  `shield_wall.tres` (`ability.shield_wall`) · `siege_sunder.tres` (`ability.siege_sunder`) · `warhorse.tres` (`ability.warhorse`)

### `data/ages/` — 4 resources, AgeDefinition
- `castle.tres` (`age.castle`) · `feudal.tres` (`age.feudal`) · `imperial.tres` (`age.imperial`) · `outpost.tres` (`age.outpost`)

### `data/ai_profiles/` — 5 resources, AiProfileDefinition
- `aggressive_rusher.tres` (`ai_profile.aggressive_rusher`) · `economic_boomer.tres` (`ai_profile.economic_boomer`) · `magic_arcane.tres` (`ai_profile.magic_arcane`)
  `naval_dominator.tres` (`ai_profile.naval_dominator`) · `turtle_defender.tres` (`ai_profile.turtle_defender`)

### `data/ai_runtime/` — 1 resources, AiRuntimeConfig
- `default.tres` (`ai_runtime.default`)

### `data/buildings/` — 49 resources, BuildingDefinition
- `archery_range.tres` (`building.archery_range`) · `archery_range_elite.tres` (`building.archery_range_elite`) · `archery_range_veteran.tres` (`building.archery_range_veteran`)
  `ballista_tower.tres` (`building.ballista_tower`) · `barracks.tres` (`building.barracks`) · `barracks_elite.tres` (`building.barracks_elite`)
  `barracks_veteran.tres` (`building.barracks_veteran`) · `bazaar.tres` (`building.bazaar`) · `blacksmith.tres` (`building.blacksmith`) · `campfire.tres` (`building.campfire`)
  `caravanserai.tres` (`building.caravanserai`) · `castle.tres` (`building.castle`) · `command_post.tres` (`building.command_post`)
  `dawnspire_sanctum.tres` (`building.dawnspire_sanctum`) · `ditch.tres` (`building.ditch`) · `dock.tres` (`building.dock`) · `farm.tres` (`building.farm`)
  `field.tres` (`building.field`) · `forgehold.tres` (`building.forgehold`) · `grand_armory.tres` (`building.grand_armory`) · `grand_bastion.tres` (`building.grand_bastion`)
  `grand_castle.tres` (`building.grand_castle`) · `great_gate.tres` (`building.great_gate`) · `great_wall.tres` (`building.great_wall`)
  `guard_tower.tres` (`building.guard_tower`) · `healing_shrine.tres` (`building.healing_shrine`) · `house.tres` (`building.house`)
  `hunting_lodge.tres` (`building.hunting_lodge`) · `market.tres` (`building.market`) · `mill.tres` (`building.mill`) · `monastery.tres` (`building.monastery`)
  `reinforced_gate.tres` (`building.reinforced_gate`) · `reinforced_wall.tres` (`building.reinforced_wall`) · `resource_camp.tres` (`building.resource_camp`)
  `shipyard.tres` (`building.shipyard`) · `siege_foundry.tres` (`building.siege_foundry`) · `stable.tres` (`building.stable`) · `stable_elite.tres` (`building.stable_elite`)
  `stable_veteran.tres` (`building.stable_veteran`) · `stone_gate.tres` (`building.stone_gate`) · `stone_wall.tres` (`building.stone_wall`) · `tavern.tres` (`building.tavern`)
  `town_center.tres` (`building.town_center`) · `university.tres` (`building.university`) · `wardengrove_lodge.tres` (`building.wardengrove_lodge`)
  `watchtower.tres` (`building.watchtower`) · `wooden_bridge.tres` (`building.wooden_bridge`) · `wooden_wall.tres` (`building.wooden_wall`) · `workshop.tres` (`building.workshop`)

### `data/events/` — 5 resources, MapEventDefinition
- `event_bandit_raid.tres` (`event.bandit_raid`) · `event_drought.tres` (`event.drought`) · `event_flood.tres` (`event.flood`) · `event_storm.tres` (`event.storm`)
  `event_trade_caravan.tres` (`event.trade_caravan`)

### `data/heroes/` — 8 resources, HeroDefinition
- `aurelith_dawnmarshal.tres` (`hero.aurelith_dawnmarshal`) · `crimson_knight.tres` (`hero.crimson_knight`) · `dunescar_sandblade.tres` (`hero.dunescar_sandblade`)
  `ironvale_warden.tres` (`hero.ironvale_warden`) · `knight.tres` (`hero.knight`) · `stormcaller.tres` (`hero.stormcaller`)
  `thornwood_huntmaster.tres` (`hero.thornwood_huntmaster`) · `vanguard.tres` (`hero.vanguard`)

### `data/maps/` — 1 resources, MapDefinition
- `test_valley.tres` (`map.test_valley`)

### `data/maps/archetypes/` — 15 resources, MapArchetypeConfig
- `badlands.tres` (`badlands`) · `black_forest.tres` (`black_forest`) · `highlands.tres` (`highlands`) · `island.tres` (`island`) · `mainland.tres` (`mainland`)
  `marshlands.tres` (`marshlands`) · `oasis.tres` (`oasis`) · `pinewood.tres` (`pinewood`) · `ponds.tres` (`ponds`) · `random.tres` (`random`) · `riverlands.tres` (`riverlands`)
  `sea.tres` (`sea`) · `twin_lakes.tres` (`twin_lakes`) · `unknown.tres` (`unknown`) · `woodland.tres` (`woodland`)

### `data/nations/` — 4 resources, NationDefinition
- `aurelith.tres` (`nation.aurelith`) · `dunescar.tres` (`nation.dunescar`) · `ironvale.tres` (`nation.ironvale`) · `thornwood.tres` (`nation.thornwood`)

### `data/relics/` — 8 resources, RelicDefinition
- `aegis_shard.tres` (`relic.aegis_shard`) · `ancient_crown.tres` (`relic.ancient_crown`) · `blood_chalice.tres` (`relic.blood_chalice`) · `iron_seal.tres` (`relic.iron_seal`)
  `mana_crystal.tres` (`relic.mana_crystal`) · `storm_feather.tres` (`relic.storm_feather`) · `sunstone.tres` (`relic.sunstone`) · `wolf_totem.tres` (`relic.wolf_totem`)

### `data/technologies/` — 22 resources, TechnologyDefinition
- `agriculture.tres` (`tech.agriculture`) · `armored_transports.tres` (`tech.armored_transports`) · `arms_mastery.tres` (`tech.arms_mastery`)
  `bodkin_arrow.tres` (`tech.bodkin_arrow`) · `bronze_weapons.tres` (`tech.bronze_weapons`) · `castle_engineering.tres` (`tech.castle_engineering`)
  `chain_mail.tres` (`tech.chain_mail`) · `conscription.tres` (`tech.conscription`) · `engineering_corps.tres` (`tech.engineering_corps`) · `fletching.tres` (`tech.fletching`)
  `hunting_tactics.tres` (`tech.hunting_tactics`) · `husbandry.tres` (`tech.husbandry`) · `imperial_administration.tres` (`tech.imperial_administration`)
  `imperial_guard.tres` (`tech.imperial_guard`) · `imperial_logistics.tres` (`tech.imperial_logistics`) · `iron_weapons.tres` (`tech.iron_weapons`)
  `masonry.tres` (`tech.masonry`) · `reinforced_transports.tres` (`tech.reinforced_transports`) · `scale_armor.tres` (`tech.scale_armor`) · `toolmaking.tres` (`tech.toolmaking`)
  `veteran_arms.tres` (`tech.veteran_arms`) · `volley_tactics.tres` (`tech.volley_tactics`)

### `data/territory/` — 4 resources, CaptureSiteDefinition
- `crossroads.tres` (`site.crossroads`) · `gold_pass.tres` (`site.gold_pass`) · `old_watch.tres` (`site.old_watch`) · `river_ford.tres` (`site.river_ford`)

### `data/units/` — 69 resources, UnitDefinition
- `alchemist.tres` (`unit.alchemist`) · `archer.tres` (`unit.archer`) · `archmage.tres` (`unit.archmage`) · `assassin.tres` (`unit.assassin`) · `axeman.tres` (`unit.axeman`)
  `ballista.tres` (`unit.ballista`) · `ballista_galley.tres` (`unit.ballista_galley`) · `banner_bearer.tres` (`unit.banner_bearer`) · `battering_ram.tres` (`unit.battering_ram`)
  `battle_mage.tres` (`unit.battle_mage`) · `berserker.tres` (`unit.berserker`) · `bombard.tres` (`unit.bombard`) · `bombard_galleon.tres` (`unit.bombard_galleon`)
  `cataphract.tres` (`unit.cataphract`) · `catapult.tres` (`unit.catapult`) · `cavalry.tres` (`unit.cavalry`) · `champion.tres` (`unit.champion`)
  `crossbowman.tres` (`unit.crossbowman`) · `dawnblade.tres` (`unit.dawnblade`) · `dragoon.tres` (`unit.dragoon`) · `dune_lancer.tres` (`unit.dune_lancer`)
  `fire_ship.tres` (`unit.fire_ship`) · `fire_thrower.tres` (`unit.fire_thrower`) · `fishing_boat.tres` (`unit.fishing_boat`) · `flagship.tres` (`unit.flagship`)
  `foot_knight.tres` (`unit.foot_knight`) · `halberdier.tres` (`unit.halberdier`) · `healer.tres` (`unit.healer`) · `horse_archer.tres` (`unit.horse_archer`)
  `hunter.tres` (`unit.hunter`) · `ironbreaker.tres` (`unit.ironbreaker`) · `knight.tres` (`unit.knight`) · `lancer.tres` (`unit.lancer`) · `legionnaire.tres` (`unit.legionnaire`)
  `longbowman.tres` (`unit.longbowman`) · `luminarch.tres` (`unit.luminarch`) · `man_at_arms.tres` (`unit.man_at_arms`) · `marksman.tres` (`unit.marksman`)
  `mercenary.tres` (`unit.mercenary`) · `merchant_cog.tres` (`unit.merchant_cog`) · `militia.tres` (`unit.militia`) · `monk.tres` (`unit.monk`) · `outrider.tres` (`unit.outrider`)
  `paladin.tres` (`unit.paladin`) · `pikeman.tres` (`unit.pikeman`) · `priest.tres` (`unit.priest`) · `ram_ship.tres` (`unit.ram_ship`) · `rogue.tres` (`unit.rogue`)
  `royal_guard.tres` (`unit.royal_guard`) · `runebreaker.tres` (`unit.runebreaker`) · `sandcaller.tres` (`unit.sandcaller`) · `scorpion.tres` (`unit.scorpion`)
  `scout.tres` (`unit.scout`) · `scout_skiff.tres` (`unit.scout_skiff`) · `skirmisher.tres` (`unit.skirmisher`) · `slinger.tres` (`unit.slinger`)
  `spearman.tres` (`unit.spearman`) · `stagrider.tres` (`unit.stagrider`) · `swordsman.tres` (`unit.swordsman`) · `templar.tres` (`unit.templar`)
  `thornstalker.tres` (`unit.thornstalker`) · `transport_ship.tres` (`unit.transport_ship`) · `trebuchet.tres` (`unit.trebuchet`) · `turtle_ship.tres` (`unit.turtle_ship`)
  `war_galley.tres` (`unit.war_galley`) · `war_hound.tres` (`unit.war_hound`) · `war_priest.tres` (`unit.war_priest`) · `warlord.tres` (`unit.warlord`)
  `worker.tres` (`unit.worker`)

### `data/weather/` — 9 resources, WeatherDefinition
- `season_autumn.tres` (`season.autumn`) · `season_spring.tres` (`season.spring`) · `season_summer.tres` (`season.summer`) · `season_winter.tres` (`season.winter`)
  `weather_clear.tres` (`weather.clear`) · `weather_fog.tres` (`weather.fog`) · `weather_rain.tres` (`weather.rain`) · `weather_snowfall.tres` (`weather.snowfall`)
  `weather_storm.tres` (`weather.storm`)

### `data/worker_specializations/` — 7 resources, WorkerSpecializationDefinition
- `builder.tres` (`worker.builder`) · `farmer.tres` (`worker.farmer`) · `fisherman.tres` (`worker.fisherman`) · `lumberjack.tres` (`worker.lumberjack`)
  `miner.tres` (`worker.miner`) · `scholar.tres` (`worker.scholar`) · `trader.tres` (`worker.trader`)

## 5. Tests inventory (`tests/**`)

> 110 test suites (107 unit, 3 integration, 0 other), 24,974 lines, 824 `func test_*` cases; plus 4 framework/runner scripts.

### Test suites

- `tests/integration/test_ai_naval_crossing.gd` — 347 L, 8 tests
- `tests/integration/test_map_generator_integration.gd` — 121 L, 8 tests
- `tests/integration/test_map_json_loader.gd` — 351 L, 23 tests
- `tests/unit/test_ability_status_effects.gd` — 177 L, 39 tests
- `tests/unit/test_ai_anti_stall_rules.gd` — 180 L, 4 tests
- `tests/unit/test_ai_archetype_counter_composition.gd` — 342 L, 17 tests
- `tests/unit/test_ai_army_rally.gd` — 103 L, 2 tests
- `tests/unit/test_ai_attack_retarget.gd` — 215 L, 3 tests
- `tests/unit/test_ai_concession_rules.gd` — 56 L, 3 tests
- `tests/unit/test_ai_conversion_upgrades.gd` — 189 L, 4 tests
- `tests/unit/test_ai_decision_budget.gd` — 446 L, 11 tests
- `tests/unit/test_ai_doctrine_and_expansion.gd` — 351 L, 3 tests
- `tests/unit/test_ai_events_do_not_stall_hud.gd` — 72 L, 3 tests
- `tests/unit/test_ai_fog_viewers.gd` — 93 L, 3 tests
- `tests/unit/test_ai_planner_retreat.gd` — 54 L, 2 tests
- `tests/unit/test_ai_production_planning_diversity.gd` — 320 L, 7 tests
- `tests/unit/test_ai_runtime_config.gd` — 87 L, 4 tests
- `tests/unit/test_ai_scan_cooldown.gd` — 197 L, 6 tests
- `tests/unit/test_ai_site_hold.gd` — 293 L, 4 tests
- `tests/unit/test_ai_strength_rules.gd` — 188 L, 9 tests
- `tests/unit/test_ai_tur2_tactics.gd` — 357 L, 11 tests
- `tests/unit/test_ai_unneeded_work.gd` — 86 L, 2 tests
- `tests/unit/test_ai_variety.gd` — 56 L, 4 tests
- `tests/unit/test_ai_water_and_bridge_rules.gd` — 204 L, 7 tests
- `tests/unit/test_animation_animal_sync.gd` — 70 L, 2 tests
- `tests/unit/test_animation_reconcile_slicing.gd` — 98 L, 1 tests
- `tests/unit/test_async_job.gd` — 117 L, 4 tests
- `tests/unit/test_async_loading_paths.gd` — 74 L, 1 tests
- `tests/unit/test_audio_parity.gd` — 153 L, 13 tests
- `tests/unit/test_building_edge_navigation.gd` — 574 L, 9 tests
- `tests/unit/test_building_unit_pushout.gd` — 346 L, 8 tests
- `tests/unit/test_building_upgrade_paths.gd` — 251 L, 7 tests
- `tests/unit/test_cannon_models.gd` — 131 L, 3 tests
- `tests/unit/test_cannon_models_vfx.gd` — 327 L, 7 tests
- `tests/unit/test_castle_auto_fire_rules.gd` — 192 L, 33 tests
- `tests/unit/test_castle_rules.gd` — 332 L, 5 tests
- `tests/unit/test_code_hygiene.gd` — 172 L, 4 tests
- `tests/unit/test_combat_rules.gd` — 88 L, 3 tests
- `tests/unit/test_command_layer_codec.gd` — 143 L, 4 tests
- `tests/unit/test_contact_shadow_incremental.gd` — 105 L, 1 tests
- `tests/unit/test_counter_rules.gd` — 117 L, 7 tests
- `tests/unit/test_ditch_edge_navigation.gd` — 436 L, 6 tests
- `tests/unit/test_environment_render_optimization.gd` — 191 L, 6 tests
- `tests/unit/test_formation_debug_overlay.gd` — 186 L, 11 tests
- `tests/unit/test_formation_rules.gd` — 81 L, 3 tests
- `tests/unit/test_frame_pipeline_optimizations.gd` — 205 L, 6 tests
- `tests/unit/test_free_build_snap.gd` — 279 L, 6 tests
- `tests/unit/test_free_wall_bridge_rules.gd` — 469 L, 11 tests
- `tests/unit/test_graphics_settings_low_end.gd` — 255 L, 8 tests
- `tests/unit/test_harvest_logic.gd` — 321 L, 8 tests
- `tests/unit/test_hero_damage_modifiers.gd` — 136 L, 26 tests
- `tests/unit/test_hero_selection.gd` — 275 L, 4 tests
- `tests/unit/test_hud_perf_optimizations.gd` — 228 L, 6 tests
- `tests/unit/test_hud_visual_anchors.gd` — 504 L, 10 tests
- `tests/unit/test_input_picking_performance.gd` — 480 L, 12 tests
- `tests/unit/test_input_rebinding_persistence.gd` — 120 L, 7 tests
- `tests/unit/test_kinematic_and_networking.gd` — 73 L, 6 tests
- `tests/unit/test_live_unit_cache.gd` — 74 L, 1 tests
- `tests/unit/test_local_skirmish_lobby.gd` — 286 L, 7 tests
- `tests/unit/test_local_skirmish_match_wiring.gd` — 197 L, 3 tests
- `tests/unit/test_map_forests.gd` — 159 L, 4 tests
- `tests/unit/test_map_generation_modes.gd` — 203 L, 8 tests
- `tests/unit/test_map_menu_consistency.gd` — 306 L, 5 tests
- `tests/unit/test_map_strategic_distinctness.gd` — 379 L, 4 tests
- `tests/unit/test_map_variety_determinism.gd` — 400 L, 15 tests
- `tests/unit/test_match_countdown_and_rematch.gd` — 178 L, 12 tests
- `tests/unit/test_minimap_refresh_cadence.gd` — 110 L, 3 tests
- `tests/unit/test_morale_ai_awareness.gd` — 168 L, 29 tests
- `tests/unit/test_multi_building_hud.gd` — 502 L, 7 tests
- `tests/unit/test_network_protocol.gd` — 58 L, 3 tests
- `tests/unit/test_occlusion_culling.gd` — 67 L, 5 tests
- `tests/unit/test_order_persistence.gd` — 233 L, 8 tests
- `tests/unit/test_order_queue.gd` — 185 L, 6 tests
- `tests/unit/test_order_rules.gd` — 229 L, 8 tests
- `tests/unit/test_placement_validation_completeness.gd` — 145 L, 8 tests
- `tests/unit/test_presentation_event_driven.gd` — 570 L, 11 tests
- `tests/unit/test_procedural_animation_continuity.gd` — 490 L, 12 tests
- `tests/unit/test_repair_rules.gd` — 57 L, 4 tests
- `tests/unit/test_resign_elimination_policy.gd` — 157 L, 4 tests
- `tests/unit/test_resource_age_rules.gd` — 113 L, 3 tests
- `tests/unit/test_resource_index.gd` — 141 L, 4 tests
- `tests/unit/test_resource_scarcity_rules.gd` — 95 L, 6 tests
- `tests/unit/test_route_block_mask_incremental.gd` — 175 L, 5 tests
- `tests/unit/test_route_cache_preserve.gd` — 204 L, 5 tests
- `tests/unit/test_route_planner.gd` — 118 L, 6 tests
- `tests/unit/test_security_fuzz.gd` — 974 L, 8 tests
- `tests/unit/test_selection_contrast_audit.gd` — 109 L, 7 tests
- `tests/unit/test_selection_validity_feedback.gd` — 117 L, 8 tests
- `tests/unit/test_sheep_carry_command.gd` — 207 L, 5 tests
- `tests/unit/test_sheep_owner_ribbon.gd` — 241 L, 5 tests
- `tests/unit/test_stance_morale_audit.gd` — 385 L, 24 tests
- `tests/unit/test_starting_resources.gd` — 244 L, 6 tests
- `tests/unit/test_tactical_analysis.gd` — 199 L, 12 tests
- `tests/unit/test_test_runner_filter.gd` — 74 L, 3 tests
- `tests/unit/test_tur3_site_crisis_and_comeback.gd` — 202 L, 5 tests
- `tests/unit/test_tur4_ai_naval_pacing.gd` — 151 L, 5 tests
- `tests/unit/test_tur4_hero_recall_relic_parity.gd` — 281 L, 3 tests
- `tests/unit/test_tur4_weather_banner.gd` — 78 L, 2 tests
- `tests/unit/test_tur5_natural_finish.gd` — 116 L, 7 tests
- `tests/unit/test_ui_icon_ux.gd` — 503 L, 10 tests
- `tests/unit/test_unit_performance_optimizations.gd` — 36 L, 2 tests
- `tests/unit/test_unit_roster_verification.gd` — 258 L, 12 tests
- `tests/unit/test_visual_batch_regressions.gd` — 297 L, 7 tests
- `tests/unit/test_wall_gate_conversion_world.gd` — 289 L, 5 tests
- `tests/unit/test_wall_upgrade_economics.gd` — 529 L, 5 tests
- `tests/unit/test_weather_combat_modifiers.gd` — 157 L, 29 tests
- `tests/unit/test_worker_demolition_ui.gd` — 304 L, 4 tests
- `tests/unit/test_worker_demolition_world.gd` — 406 L, 6 tests
- `tests/unit/test_worker_efficiency.gd` — 108 L, 8 tests
- `tests/unit/test_worker_menu_merge.gd` — 296 L, 5 tests

### Framework and runners

- `tests/framework/test_case.gd` — 122 L
- `tests/framework/test_selection.gd` — 72 L
- `tests/run_suites.gd` — 88 L
- `tests/run_tests.gd` — 123 L


## 6. Tools inventory (`tools/**`)

> 34 files (21 `.gd`, 2 `.py`, 11 `.sh`).

- `tools/balance_match_simulator.gd` — 966 L, `BalanceMatchSimulator` · `tools/balance_simulator.gd` — 622 L, `BalanceSimulator` · `tools/bench_1000v1000_x11.gd` — 1458 L
  `tools/bench_100v100_x11.gd` — 562 L · `tools/bench_500v500_x11.gd` — 623 L · `tools/bench_8p_ai_x11.gd` — 607 L · `tools/bench_ai_decisions.gd` — 507 L
  `tools/bench_ai_quality.gd` — 202 L · `tools/bench_lib.gd` — 350 L · `tools/building_scene_benchmark.gd` — 188 L · `tools/capture_screenshots.gd` — 133 L
  `tools/check_perf_regression.gd` — 45 L · `tools/content_validator.gd` — 977 L, `ContentValidator` · `tools/export_all.sh` — 87 L · `tools/export_android.sh` — 162 L
  `tools/export_common.sh` — 331 L · `tools/export_dedicated_server.sh` — 21 L · `tools/export_linux.sh` — 19 L · `tools/export_web.sh` — 59 L · `tools/export_windows.sh` — 22 L
  `tools/generate_codebase_map.py` — 496 L · `tools/prerender_hud_icons.gd` — 103 L · `tools/release_manifest.sh` — 130 L · `tools/release_smoke.sh` — 272 L
  `tools/run_balance_loop.gd` — 184 L · `tools/run_content_validation.gd` — 18 L · `tools/run_fast_checks.sh` — 96 L · `tools/run_perf_benchmarks.gd` — 801 L
  `tools/start_dedicated_server.sh` — 37 L · `tools/validate_content.gd` — 13 L · `tools/validators/folder_rules.gd` — 683 L · `tools/validators/reachability.gd` — 278 L
  `tools/verify_audio_integrity.gd` — 123 L · `tools/webgl_bench.py` — 1265 L

## 7. Docs inventory (`docs/**`)

> 77 files in 5 folders.

| Folder | Files | Extensions |
|---|---:|---|
| `docs/` | 39 | `.json` 1, `.md` 38 |
| `docs/adr/` | 6 | `.md` 6 |
| `docs/images/readme/` | 9 | `(none)` 1, `.webp` 8 |
| `docs/integration/` | 8 | `.md` 8 |
| `docs/performance/` | 15 | `.json` 4, `.md` 11 |

### `docs/` (39 files)

```text
ASSET_CREDITS.md · ASYNC_AND_THREADING.md · CATEGORY_8_COMBAT_MODIFIERS_FINAL.md · CHANGELOG.md · CODEBASE_MAP.md · CONTRIBUTING.md · DEDICATED_SERVER.md · GAME_DESIGN.md
HANDOFF.md · KNOWN_LIMITATIONS.md · NETWORKING.md · NEXT_TODO.md · PROJECT_SCORECARD.md · RELEASE.md · RELEASE_ARTIFACTS.md · RELEASE_CHECKLIST.md · RELEASE_NOTES_1.0.0.md
RELEASE_NOTES_1.1.0.md · RELEASE_NOTES_1.2.0.md · RELEASE_NOTES_1.2.1.md · RELEASE_NOTES_1.2.2.md · RELEASE_NOTES_1.3.0.md · RELEASE_NOTES_1.4.0.md · RELEASE_NOTES_1.5.0.md
RELEASE_NOTES_1.5.1.md · RELEASE_NOTES_1.5.2.md · RELEASE_NOTES_1.5.3.md · RELEASE_NOTES_1.5.4.md · RELEASE_NOTES_1.5.5.md · RELEASE_NOTES_1.5.6.md · RELEASE_NOTES_1.5.7.md
RELEASE_NOTES_1.5.8.md · SCREENSHOT_EVALUATION_2026.md · SKILLS_GOOGLE_RAW.md · STANCE_MORALE_SYSTEM.md · TECHNICAL_DESIGN.md · TESTING.md · balance_loop_latest.json
economy_improvements_rev86.md
```

### `docs/adr/` (6 files)

```text
0001-local-host-authority-and-procedural-test-map.md · 0002-duel-combat-ai-and-listen-server-multiplayer.md · 0003-single-command-menu-and-building-hosted-progression.md
0004-vision-fog-and-auto-attack.md · 0005-building-roles-and-prerequisites.md · 0006-map-sizes-rosters-and-lobby.md
```

### `docs/images/readme/` (9 files)

```text
.gdignore · battle_economy.webp · command_army.webp · hero_camera_hud.webp · hero_relics.webp · inspect_hero.webp · main_menu.webp · map_select.webp · multiplayer_lobby.webp
```

### `docs/integration/` (8 files)

```text
LEAD_CHECKLIST.md · ai_tactics_difficulty.md · github_release_pages.md · hero_camera_hud_polish.md · main_menu_multiplayer.md · mobile_touch_controls.md · release_export.md
web_android_crossplay.md
```

### `docs/performance/` (15 files)

```text
ai_strength_report.md · animation_continuity_polish.md · audio_enhancements_rev86.md · audio_listening_pass.md · audio_network_parity.md · bench_100v100_baseline_fast.json
bench_fast_rev77.json · bench_fast_rev80.json · bench_latest.json · environment_render_optimization.md · forest_perlin_poisson.md · hud_tile_sprite_cache.md
post_1_3_0_optimization.md · wall_upgrade_economics_report.md · webgl_report.md
```

<!-- summary: 732 scripts/266405 lines/658 class_names; 19 scenes; 227 resources; 110 suites/114 test .gd; 34 tool files; 77 docs -->
