# Wars of Zurna — Codebase Map (variables, scripts, scenes, data)

> Auto-generated from the live filesystem by `tools/generate_codebase_map.py`; do not edit by hand. Regenerate after structural changes.
> Generated: 2026-12-29 | Revision: `a3f9a90-rev85` | Scope: live tree scan (643 `.gd`, 18 `.tscn`, 220 `.tres`).
> Structural inventory only; runtime wiring, rules and limitations live in `docs/TECHNICAL_DESIGN.md`, `docs/GAME_DESIGN.md`, `docs/integration/*.md` and `docs/KNOWN_LIMITATIONS.md`.
> Reproducible refresh: `python3 tools/generate_codebase_map.py --date YYYY-MM-DD --revision REV`; verify with `--check`.

## 1. Repository totals by top-level folder

> Files exclude `.git/`, `.godot/`, `build/`, `dist/`, `addons/` and generated `*.uid` / `*.import` sidecars. `Tests` counts `tests/**/test_*.gd` suite scripts.

| Folder | Files | `.gd` | `.tscn` | `.tres` | Tests | `.gd` lines |
|---|---:|---:|---:|---:|---:|---:|
| `(root files)` | 5 | 0 | 0 | 0 | 0 | 0 |
| `.github/` | 3 | 0 | 0 | 0 | 0 | 0 |
| `assets/` | 70 | 0 | 0 | 0 | 0 | 0 |
| `data/` | 220 | 0 | 0 | 220 | 0 | 0 |
| `docs/` | 305 | 0 | 0 | 0 | 0 | 0 |
| `scenes/` | 18 | 0 | 18 | 0 | 0 | 0 |
| `scripts/` | 610 | 603 | 0 | 0 | 0 | 227,298 |
| `tests/` | 24 | 24 | 0 | 0 | 20 | 6,199 |
| `tools/` | 29 | 16 | 0 | 0 | 0 | 6,042 |
| **Total** | 1,284 | 643 | 18 | 220 | 20 | 239,539 |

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

> 603 scripts in `scripts/`, 227,298 lines, 558 with `class_name` (`—` = none). Paths are relative to each layer directory and sorted by feature folder.

### `scripts/ai/` — 21 scripts, 9,078 lines
- `ai2_action_memory.gd` 172L `AiActionMemory` · `ai2_asset_maintenance.gd` 144L — · `ai2_controller_state.gd` 320L — · `ai2_cost_rules.gd` 72L —
  `ai2_decision_scheduler.gd` 142L — · `ai2_progression_rules.gd` 214L `AiProgressionRules` · `ai2_query_cache.gd` 188L — · `ai2_strategy_director.gd` 428L —
  `ai_combat_strategy.gd` 708L `AiCombatStrategy` · `ai_construction_planner.gd` 666L `AiConstructionPlanner` · `ai_economy_planner.gd` 901L `AiEconomyPlanner`
  `ai_hero_behavior.gd` 308L `AiHeroBehavior` · `ai_naval_crossing.gd` 542L `AiNavalCrossing` · `ai_placement_planner.gd` 338L `AiPlacementPlanner`
  `ai_production_planner.gd` 540L `AiProductionPlanner` · `ai_profile_catalog.gd` 114L `AiProfileCatalog` · `ai_tactics_rules.gd` 323L `AiTacticsRules`
  `counter_production.gd` 750L `CounterProduction` · `skirmish_ai_controller.gd` 992L `SkirmishAiController` · `strategic_planner.gd` 726L `StrategicPlanner`
  `threat_assessor.gd` 490L `ThreatAssessor`

### `scripts/application/` — 46 scripts, 27,978 lines
- `services/ability_service.gd` 900L `AbilityService` · `services/age_service.gd` 381L `AgeService` · `services/conversion_service.gd` 360L `ConversionService`
  `services/hero_ranged_attack_service.gd` 555L `HeroRangedAttackService` · `services/hero_rpg_service.gd` 785L `HeroRpgService`
  `services/hero_skill_service.gd` 999L `HeroSkillService` · `services/skirmish_combat_resolver.gd` 239L `SkirmishCombatResolver`
  `services/skirmish_content_registry.gd` 928L `SkirmishContentRegistry` · `services/skirmish_hero_rpg_service.gd` 703L `SkirmishHeroRpgService`
  `services/skirmish_production_service.gd` 230L `SkirmishProductionService` · `services/skirmish_tech_bonuses.gd` 225L `SkirmishTechBonuses`
  `services/skirmish_worker_service.gd` 941L `SkirmishWorkerService` · `services/skirmish_world.gd` 6290L `SkirmishWorld` · `services/stance_controller.gd` 273L `StanceController`
  `services/tactics_service.gd` 520L `TacticsService` · `services/technology_service.gd` 302L `TechnologyService` · `services/territory_service.gd` 426L `TerritoryService`
  `services/visibility_service.gd` 318L `VisibilityService` · `services/worker_gather_telemetry.gd` 52L `WorkerGatherTelemetry`
  `services/worker_retarget_rules.gd` 116L `WorkerRetargetRules` · `services/world/skirmish_auto_attack_runtime.gd` 328L `SkirmishAutoAttackRuntime`
  `services/world/skirmish_bridge_rules.gd` 54L `SkirmishBridgeRules` · `services/world/skirmish_ditch_navigation.gd` 158L `SkirmishDitchNavigation`
  `services/world/skirmish_error_message_service.gd` 312L `SkirmishErrorMessageService` · `services/world/skirmish_garrison_service.gd` 611L `SkirmishGarrisonService`
  `services/world/skirmish_placement_service.gd` 750L `SkirmishPlacementService` · `services/world/skirmish_transport_service.gd` 554L `SkirmishTransportService`
  `services/world/skirmish_unit_spacing.gd` 238L `SkirmishUnitSpacing` · `services/world/skirmish_visibility_runtime.gd` 467L `SkirmishVisibilityRuntime`
  `services/world/skirmish_wall_passage_rules.gd` 155L — · `services/world/skirmish_wildlife_service.gd` 797L `SkirmishWildlifeService`
  `services/world/skirmish_world_navigation.gd` 983L `SkirmishWorldNavigation` · `services/world/wall_gate_upgrade_service.gd` 258L `WallGateUpgradeService`
  `services/world/world3_build_production_service.gd` 818L `World3BuildProductionService` · `services/world/world3_combat_service.gd` 456L `World3CombatService`
  `services/world/world3_command_service.gd` 650L `World3CommandService` · `services/world/world3_economy_service.gd` 430L `World3EconomyService`
  `services/world/world3_entity_hooks_service.gd` 691L `World3EntityHooksService` · `services/world/world3_hero_service.gd` 715L `World3HeroService`
  `services/world/world3_lifecycle_service.gd` 696L `World3LifecycleService` · `services/world/world3_match_service.gd` 288L `World3MatchService`
  `services/world/world3_nation_tech_service.gd` 616L `World3NationTechService` · `services/world/world3_query_service.gd` 155L `World3QueryService`
  `services/world/world3_tick_service.gd` 400L `World3TickService` · `services/world/world3_worker_orders_service.gd` 521L `World3WorkerOrdersService`
  `services/world_sim_service.gd` 334L `WorldSimService`

### `scripts/core/` — 2 scripts, 148 lines
- `collision_layers.gd` 15L `CollisionLayers` · `event_bus.gd` 133L `EventBus`

### `scripts/domain/` — 113 scripts, 34,636 lines
- `chat/chat_history.gd` 159L `ChatHistory` · `chat/chat_policy.gd` 287L `ChatPolicy` · `chat/chat_rate_limiter.gd` 132L `ChatRateLimiter`
  `combat/amphibious_rules.gd` 277L `AmphibiousRules` · `combat/auto_attack_rules.gd` 119L `AutoAttackRules` · `combat/combat_rules.gd` 12L `CombatRules`
  `combat/combat_stance.gd` 49L `CombatStance` · `combat/combat_stance_rules.gd` 158L `CombatStanceRules` · `combat/conversion_rules.gd` 100L `ConversionRules`
  `combat/counter_rules.gd` 227L `CounterRules` · `combat/damage_matrix.gd` 191L `DamageMatrix` · `combat/formation_effects_rules.gd` 94L `FormationEffectsRules`
  `combat/formation_rules.gd` 240L `FormationRules` · `combat/morale_rules.gd` 173L `MoraleRules` · `combat/siege_rules.gd` 211L `SiegeRules`
  `combat/transport_rules.gd` 217L `TransportRules` · `commands/control_groups.gd` 199L `ControlGroups` · `commands/order_queue.gd` 287L `OrderQueue`
  `commands/order_rules.gd` 206L `OrderRules` · `construction/build_grid.gd` 149L `BuildGrid` · `construction/footprint_collision.gd` 209L `FootprintCollision`
  `construction/wall_line_planner.gd` 662L `WallLinePlanner` · `content/ability_definition.gd` 175L `AbilityDefinition` · `content/age_definition.gd` 174L `AgeDefinition`
  `content/ai_profile_definition.gd` 212L `AiProfileDefinition` · `content/base_resource.gd` 50L `BaseResource` · `content/building_definition.gd` 374L `BuildingDefinition`
  `content/building_upgrade_rules.gd` 220L `BuildingUpgradeRules` · `content/capture_site_definition.gd` 105L `CaptureSiteDefinition`
  `content/content_resource.gd` 19L `ContentResource` · `content/hero_definition.gd` 171L `HeroDefinition` · `content/map_definition.gd` 459L `MapDefinition`
  `content/map_event_definition.gd` 87L `MapEventDefinition` · `content/nation_definition.gd` 291L `NationDefinition` · `content/progression_resource.gd` 53L `ProgressionResource`
  `content/relic_definition.gd` 136L `RelicDefinition` · `content/technology_definition.gd` 299L `TechnologyDefinition` · `content/unit_definition.gd` 282L `UnitDefinition`
  `content/weather_definition.gd` 92L `WeatherDefinition` · `content/worker_specialization_definition.gd` 237L `WorkerSpecializationDefinition`
  `defense/garrison_alarm_rules.gd` 795L `GarrisonAlarmRules` · `defense/garrison_catalog.gd` 153L `GarrisonCatalog` · `economy/boar_behavior.gd` 670L `BoarBehavior`
  `economy/deer_behavior.gd` 511L `DeerBehavior` · `economy/field_state.gd` 149L `FieldState` · `economy/livestock_rules.gd` 242L `LivestockRules`
  `economy/passive_income_rules.gd` 996L `PassiveIncomeRules` · `economy/repair_rules.gd` 96L `RepairRules` · `economy/resource_inventory.gd` 237L `ResourceInventory`
  `economy/sheep_behavior.gd` 400L `SheepBehavior` · `economy/tree_planting_rules.gd` 156L `TreePlantingRules` · `economy/wild_animal_context.gd` 79L `WildAnimalContext`
  `entities/unit_state.gd` 128L `UnitState` · `heroes/hero_ability_tree.gd` 346L `HeroAbilityTree` · `heroes/hero_progression.gd` 267L `HeroProgression`
  `heroes/hero_retinue_controller.gd` 426L `HeroRetinueController` · `heroes/hero_rpg_rules.gd` 259L `HeroRpgRules` · `heroes/hero_skill_rules.gd` 444L `HeroSkillRules`
  `heroes/nation_hero_catalog.gd` 70L `NationHeroCatalog` · `heroes/relic_inventory.gd` 249L `RelicInventory`
  `heroes/skirmish_hero_ranged_rules.gd` 563L `SkirmishHeroRangedRules` · `heroes/skirmish_hero_rules.gd` 174L `SkirmishHeroRules`
  `maps/configurable_map_archetype.gd` 41L `ConfigurableMapArchetype` · `maps/map_archetype.gd` 69L `MapArchetype` · `maps/map_archetype_builder.gd` 865L `MapArchetypeBuilder`
  `maps/map_archetype_config.gd` 297L `MapArchetypeConfig` · `maps/map_archetype_registry.gd` 177L `MapArchetypeRegistry` · `maps/map_biome_profile.gd` 827L `MapBiomeProfile`
  `maps/map_coverage_metrics.gd` 237L `MapCoverageMetrics` · `maps/map_density_resources.gd` 526L `MapDensityResources` · `maps/map_edge_forests.gd` 330L `MapEdgeForests`
  `maps/map_fish_layout.gd` 491L `MapFishLayout` · `maps/map_forest_blob_core.gd` 237L `MapForestBlobCore` · `maps/map_forest_density.gd` 248L `MapForestDensity`
  `maps/map_forest_visuals.gd` 227L `MapForestVisuals` · `maps/map_gen_config.gd` 70L `MapGenConfig` · `maps/map_gen_corridors.gd` 130L `MapGenCorridors`
  `maps/map_gen_forests.gd` 609L `MapGenForests` · `maps/map_gen_layout.gd` 93L `MapGenLayout` · `maps/map_gen_terrain_features.gd` 282L `MapGenTerrainFeatures`
  `maps/map_gen_validation.gd` 69L `MapGenValidation` · `maps/map_generator.gd` 446L `MapGenerator` · `maps/map_mountain_layout.gd` 834L `MapMountainLayout`
  `maps/map_openness.gd` 667L `MapOpenness` · `maps/map_poisson_disc.gd` 153L `MapPoissonDisc` · `maps/map_resource_layout.gd` 870L `MapResourceLayout`
  `maps/map_size_preset.gd` 210L `MapSizePreset` · `maps/map_tree_barriers.gd` 251L `MapTreeBarriers` · `maps/map_tree_groves.gd` 214L `MapTreeGroves`
  `maps/map_tree_layout.gd` 576L `MapTreeLayout` · `maps/map_woodline_blobs.gd` 281L `MapWoodlineBlobs` · `maps/multiplayer_map_builder.gd` 760L `MultiplayerMapBuilder`
  `maps/multiplayer_map_validator.gd` 848L `MultiplayerMapValidator` · `maps/terrain_shape.gd` 706L `TerrainShape` · `match/match_roster.gd` 709L `MatchRoster`
  `nations/nation_registry.gd` 304L `NationRegistry` · `network/reconnect_policy.gd` 265L `ReconnectPolicy` · `onboarding/guided_tutorial_model.gd` 660L `GuidedTutorialModel`
  `technology/technology_tree.gd` 343L `TechnologyTree` · `territory/capture_site_registry.gd` 71L `CaptureSiteRegistry`
  `territory/territory_placement.gd` 232L `TerritoryPlacement` · `territory/territory_rules.gd` 164L `TerritoryRules`
  `territory/territory_victory_rules.gd` 136L `TerritoryVictoryRules` · `vision/fog_grid.gd` 227L `FogGrid` · `world/diplomacy_state.gd` 314L `DiplomacyState`
  `world/map_event_scheduler.gd` 325L `MapEventScheduler` · `world/natural_obstacle_rules.gd` 131L `NaturalObstacleRules` · `world/route_block_mask.gd` 934L —
  `world/route_planner.gd` 856L `RoutePlanner` · `world/terrain_effects.gd` 234L `TerrainEffects` · `world/trade_network.gd` 411L `TradeNetwork`
  `world/unit_spacing_rules.gd` 114L `UnitSpacingRules` · `world/weather_cycle.gd` 361L `WeatherCycle`

### `scripts/entities/` — 9 scripts, 4,744 lines
- `skirmish/animal_behavior_bridge.gd` 105L `AnimalBehaviorBridge` · `skirmish/building_entity.gd` 707L `BuildingEntity` · `skirmish/ditch_rules.gd` 161L `DitchRules`
  `skirmish/harvest_state.gd` 251L `HarvestState` · `skirmish/resource_node_entity.gd` 999L `ResourceNodeEntity`
  `skirmish/resource_node_visual_sync.gd` 150L `ResourceNodeVisualSync` · `skirmish/skirmish_selection_indicator.gd` 412L `SkirmishSelectionIndicator`
  `skirmish/skirmish_unit_entity.gd` 964L `SkirmishUnitEntity` · `test_valley_map.gd` 995L `TestValleyMap`

### `scripts/infrastructure/` — 8 scripts, 2,572 lines
- `accessibility_palette.gd` 339L `AccessibilityPalette` · `audio_settings_applier.gd` 82L `AudioSettingsApplier` · `build_info.gd` 112L `BuildInfo`
  `game_settings.gd` 708L `GameSettings` · `graphics_settings_applier.gd` 240L `GraphicsSettingsApplier` · `key_binding_service.gd` 546L `KeyBindingService`
  `map_type_catalog.gd` 163L `MapTypeCatalog` · `match_setup_state.gd` 382L `MatchSetupState`

### `scripts/networking/` — 34 scripts, 14,441 lines
- `command_rate_limiter.gd` 171L `CommandRateLimiter` · `dedicated/bridge_transport_guard.gd` 129L `BridgeTransportGuard` · `dedicated/dedicated_server.gd` 882L `DedicatedServer`
  `dedicated/dedicated_server_auth.gd` 158L `DedicatedServerAuth` · `dedicated/dedicated_server_bridge.gd` 939L `DedicatedServerBridge`
  `dedicated/dedicated_server_chat.gd` 101L `DedicatedServerChat` · `dedicated/dedicated_server_config.gd` 266L `DedicatedServerConfig`
  `dedicated/dedicated_server_log.gd` 252L `DedicatedServerLog` · `dedicated/dedicated_server_ops.gd` 337L `DedicatedServerOps`
  `dedicated/dedicated_server_readiness.gd` 30L `DedicatedServerReadiness` · `dedicated/dedicated_server_reconnect_flow.gd` 143L `DedicatedServerReconnectFlow`
  `dedicated/dedicated_server_room_flow.gd` 156L `DedicatedServerRoomFlow` · `dedicated/room_chat_relay.gd` 91L `RoomChatRelay`
  `dedicated/room_moderation_support.gd` 187L `RoomModerationSupport` · `dedicated/room_registry.gd` 965L `RoomRegistry`
  `dedicated/room_roster_support.gd` 648L `RoomRosterSupport` · `dedicated/skirmish_bridge_sanitizer.gd` 325L `SkirmishBridgeSanitizer`
  `dedicated_connection_state.gd` 77L `DedicatedConnectionState` · `dedicated_room_client.gd` 999L `DedicatedRoomClient`
  `dedicated_room_client_snapshots.gd` 91L `DedicatedRoomClientSnapshots` · `network_transport.gd` 217L `NetworkTransport` · `room_chat_client.gd` 238L `RoomChatClient`
  `skirmish/skirmish_client_context.gd` 123L `SkirmishClientContext` · `skirmish/skirmish_command_codec.gd` 508L `SkirmishCommandCodec`
  `skirmish/skirmish_command_executor.gd` 190L `SkirmishCommandExecutor` · `skirmish/skirmish_interest.gd` 705L `SkirmishInterest`
  `skirmish/skirmish_room_client.gd` 999L `SkirmishRoomClient` · `skirmish/skirmish_room_simulation.gd` 976L `SkirmishRoomSimulation`
  `skirmish/skirmish_snapshot.gd` 681L `SkirmishSnapshot` · `skirmish/skirmish_view_sync.gd` 328L `SkirmishViewSync` · `skirmish/skirmish_wire.gd` 947L `SkirmishWire`
  `skirmish/skirmish_wire_decode.gd` 838L `SkirmishWireDecode` · `skirmish/skirmish_wire_details.gd` 584L `SkirmishWireDetails`
  `skirmish/skirmish_wire_relics.gd` 160L `SkirmishWireRelics`

### `scripts/presentation/` — 370 scripts, 133,701 lines
- `animation/battlefield_vfx_controller.gd` 710L `BattlefieldVfxController` · `animation/combat_animation_feedback.gd` 67L `CombatAnimationFeedback`
  `animation/fish_shoal_animator.gd` 286L `FishShoalAnimator` · `animation/fish_shoal_tracker.gd` 272L `FishShoalTracker`
  `animation/procedural_animation_binder.gd` 511L `ProceduralAnimationBinder` · `animation/procedural_animator.gd` 989L `ProceduralAnimator`
  `animation/procedural_attack_poses.gd` 286L `ProceduralAttackPoses` · `animation/procedural_pose_blender.gd` 129L `ProceduralPoseBlender`
  `animation/procedural_pose_writer.gd` 63L `ProceduralPoseWriter` · `animation/procedural_ship_pose.gd` 196L `ProceduralShipPose`
  `animation/sheep_animator.gd` 655L `SheepAnimator` · `animation/skirmish_animation_controller.gd` 989L `SkirmishAnimationController`
  `animation/tree_felling_fx_controller.gd` 687L `TreeFellingFxController` · `animation/unit_gait_rules.gd` 220L `UnitGaitRules` · `animation/vfx_constants.gd` 44L `VfxConstants`
  `animation/vfx_entity_readers.gd` 254L `VfxEntityReaders` · `animation/vfx_math.gd` 18L `VfxMath` · `animation/vfx_mesh_material_cache.gd` 127L `VfxMeshMaterialCache`
  `animation/vfx_records.gd` 61L `VfxRecords` · `animation/vfx_spawner.gd` 221L `VfxSpawner` · `animation/weapon_stance_poses.gd` 143L `WeaponStancePoses`
  `animation/wild_animal_animator.gd` 726L `WildAnimalAnimator` · `animation/wild_animal_tracker.gd` 533L `WildAnimalTracker`
  `animation/worker_tool_poses.gd` 147L `WorkerToolPoses` · `animation/worker_tool_rig.gd` 128L `WorkerToolRig` · `animation/worker_tool_rules.gd` 133L `WorkerToolRules`
  `animation/worker_work_animator.gd` 562L `WorkerWorkAnimator` · `audio/ambience_director.gd` 503L `AmbienceDirector` · `audio/audio_cue_catalog.gd` 356L `AudioCueCatalog`
  `audio/audio_cue_service.gd` 985L `AudioCueService` · `audio/audio_world_bridge.gd` 428L `AudioWorldBridge` · `audio/menu_music_controller.gd` 66L `MenuMusicController`
  `audio/music_director.gd` 688L `MusicDirector` · `audio/music_track_renderer.gd` 428L `MusicTrackRenderer`
  `audio/network_match_audio_controller.gd` 404L `NetworkMatchAudioController` · `audio/positional_audio_pool.gd` 228L `PositionalAudioPool`
  `audio/procedural_audio_synth.gd` 444L `ProceduralAudioSynth` · `bounds/map_edge_void.gd` 500L `MapEdgeVoid`
  `buildings/building_ambient_animator.gd` 216L `BuildingAmbientAnimator` · `buildings/building_ambient_kit.gd` 377L `BuildingAmbientKit`
  `buildings/building_ambient_specs.gd` 354L `BuildingAmbientSpecs` · `buildings/building_aura_visual.gd` 501L `BuildingAuraVisual`
  `buildings/building_construction_visual.gd` 427L `BuildingConstructionVisual` · `camera/rts_camera_controller.gd` 406L `RtsCameraController`
  `content/building_core_fort_factory.gd` 496L `BuildingCoreFortFactory` · `content/building_core_hall_factory.gd` 772L `BuildingCoreHallFactory`
  `content/building_core_kit.gd` 218L `BuildingCoreKit` · `content/building_frontier_models_a.gd` 175L `BuildingFrontierModelsA`
  `content/building_frontier_models_b.gd` 212L `BuildingFrontierModelsB` · `content/building_frontier_models_c.gd` 318L `BuildingFrontierModelsC`
  `content/building_grounding.gd` 313L `BuildingGrounding` · `content/building_material_palette.gd` 333L `BuildingMaterialPalette`
  `content/building_review.gd` 326L `BuildingReview` · `content/building_visual_kit.gd` 118L `BuildingVisualKit` · `content/building_wave2_models_a.gd` 297L `BuildingWave2ModelsA`
  `content/building_wave2_models_b.gd` 277L `BuildingWave2ModelsB` · `content/building_wave2_models_c.gd` 364L `BuildingWave2ModelsC`
  `content/castle_model_factory.gd` 212L `CastleModelFactory` · `content/character_core_unit_models.gd` 282L `CharacterCoreUnitModels`
  `content/character_expansion_unit_models.gd` 280L `CharacterExpansionUnitModels` · `content/character_hero_models.gd` 190L `CharacterHeroModels`
  `content/character_model_base.gd` 101L `CharacterModelBase` · `content/character_model_equipment.gd` 99L `CharacterModelEquipment`
  `content/character_model_factory.gd` 141L `CharacterModelFactory` · `content/character_mounted_models.gd` 240L `CharacterMountedModels`
  `content/character_siege_models.gd` 115L `CharacterSiegeModels` · `content/content_gallery.gd` 797L `ContentGallery` · `content/ditch_model.gd` 133L `DitchModel`
  `content/equipment_profiles.gd` 169L `EquipmentProfiles` · `content/field_structure_factory.gd` 220L `FieldStructureFactory`
  `content/fish_mesh_builder.gd` 443L `FishMeshBuilder` · `content/fish_shoal_model.gd` 86L `FishShoalModel` · `content/forest_model_factory.gd` 320L `ForestModelFactory`
  `content/frontier_structure_factory.gd` 815L `FrontierStructureFactory` · `content/hand_attachment_rig.gd` 810L `HandAttachmentRig`
  `content/house_structure_factory.gd` 264L `HouseStructureFactory` · `content/model_scale_policy.gd` 157L `ModelScalePolicy`
  `content/nation_caravanserai_visuals.gd` 133L `NationCaravanseraiVisuals` · `content/nation_character_factory.gd` 640L `NationCharacterFactory`
  `content/nation_lodge_visuals.gd` 126L `NationLodgeVisuals` · `content/nation_sanctum_visuals.gd` 112L `NationSanctumVisuals`
  `content/nation_structure_factory.gd` 443L `NationStructureFactory` · `content/nation_structure_visuals_factory.gd` 127L `NationStructureVisualsFactory`
  `content/naval_expansion_factory.gd` 584L `NavalExpansionFactory` · `content/naval_model_factory.gd` 402L `NavalModelFactory`
  `content/placeholder_model_factory.gd` 686L `PlaceholderModelFactory` · `content/placeholder_palette.gd` 493L `PlaceholderPalette` · `content/prop_builder.gd` 412L `PropBuilder`
  `content/resource_node_fallback_model.gd` 83L `ResourceNodeFallbackModel` · `content/roster_character_cavalry_models.gd` 267L `RosterCharacterCavalryModels`
  `content/roster_character_factory.gd` 55L `RosterCharacterFactory` · `content/roster_character_infantry_models.gd` 561L `RosterCharacterInfantryModels`
  `content/roster_character_siege_models.gd` 149L `RosterCharacterSiegeModels` · `content/sapling_model_factory.gd` 98L `SaplingModelFactory`
  `content/shared_character_factory.gd` 111L `SharedCharacterFactory` · `content/sheep_model_builder.gd` 115L `SheepModelBuilder` · `content/sheep_review.gd` 312L `SheepReview`
  `content/structure_fortification_builders.gd` 284L `StructureFortificationBuilders` · `content/structure_military_builders.gd` 259L `StructureMilitaryBuilders`
  `content/structure_model_factory.gd` 187L `StructureModelFactory` · `content/structure_prop_kit.gd` 113L `StructurePropKit`
  `content/structure_resource_builders.gd` 166L `StructureResourceBuilders` · `content/structure_settlement_builders.gd` 370L `StructureSettlementBuilders`
  `content/territory_site_model_factory.gd` 325L `TerritorySiteModelFactory` · `content/unit_variation.gd` 346L `UnitVariation`
  `content/wave2_cavalry_factory.gd` 350L `Wave2CavalryFactory` · `content/wave2_character_factory.gd` 116L `Wave2CharacterFactory`
  `content/wave2_infantry_factory.gd` 539L `Wave2InfantryFactory` · `content/wave2_siege_factory.gd` 334L `Wave2SiegeFactory`
  `content/wave2_structure_factory.gd` 912L `Wave2StructureFactory` · `content/wooden_bridge_model.gd` 40L `WoodenBridgeModel`
  `effects/accessibility_cue_kit.gd` 200L `AccessibilityCueKit` · `effects/ambient_fx_factory.gd` 473L `AmbientFxFactory`
  `effects/atmosphere_director.gd` 180L `AtmosphereDirector` · `effects/building_damage_visual.gd` 460L `BuildingDamageVisual` · `effects/burning_effect.gd` 268L `BurningEffect`
  `effects/contact_shadow_field.gd` 371L `ContactShadowField` · `effects/match_ambient_fx_controller.gd` 583L `MatchAmbientFxController`
  `effects/rubble_visual.gd` 233L `RubbleVisual` · `effects/team_color_applier.gd` 651L `TeamColorApplier` · `effects/team_colors.gd` 55L `TeamColors`
  `environment/building_ground_patches.gd` 207L `BuildingGroundPatches` · `environment/foliage_variation.gd` 78L `FoliageVariation`
  `environment/forest_placement_grid.gd` 22L `ForestPlacementGrid` · `environment/ground_cover_kit.gd` 131L `GroundCoverKit`
  `environment/map_prepared_cache.gd` 127L `MapPreparedCache` · `environment/procedural_ground_cover.gd` 352L `ProceduralGroundCover`
  `environment/procedural_terrain_controller.gd` 177L `ProceduralTerrainController` · `environment/terrain_noise_lut.gd` 131L `TerrainNoiseLut`
  `environment/valley_backdrop.gd` 888L `ValleyBackdrop` · `environment/valley_biome_dressing.gd` 983L `ValleyBiomeDressing`
  `environment/valley_biome_props.gd` 378L `ValleyBiomeProps` · `environment/valley_dressing.gd` 611L `ValleyDressing` · `environment/valley_forests.gd` 986L `ValleyForests`
  `environment/valley_ground.gd` 630L `ValleyGround` · `environment/valley_mountains.gd` 619L `ValleyMountains` · `environment/valley_terrain_mesh.gd` 280L `ValleyTerrainMesh`
  `environment/valley_water.gd` 889L `ValleyWater` · `fog/fog_building_ghost.gd` 228L `FogBuildingGhost` · `fog/fog_of_war_controller.gd` 483L `FogOfWarController`
  `fog/fog_visibility_presenter.gd` 999L `FogVisibilityPresenter` · `heroes/hero_aim_marker.gd` 77L `HeroAimMarker` · `heroes/hero_card_divider.gd` 27L `HeroCardDivider`
  `heroes/hero_crest_control.gd` 128L `HeroCrestControl` · `heroes/hero_crosshair_control.gd` 95L `HeroCrosshairControl`
  `heroes/hero_health_bar_control.gd` 96L `HeroHealthBarControl` · `heroes/hero_mount_animator.gd` 491L `HeroMountAnimator`
  `heroes/hero_mount_presenter.gd` 399L `HeroMountPresenter` · `heroes/hero_ranged_aim_solver.gd` 412L `HeroRangedAimSolver`
  `heroes/hero_ranged_fx_factory.gd` 188L `HeroRangedFxFactory` · `heroes/hero_ranged_projectile_fx.gd` 413L `HeroRangedProjectileFx`
  `heroes/hero_recall_notice.gd` 107L `HeroRecallNotice` · `heroes/hero_skill_bar.gd` 477L `HeroSkillBar` · `heroes/hero_skill_input.gd` 184L `HeroSkillInput`
  `heroes/hero_skill_vfx.gd` 435L `HeroSkillVfx` · `hud/building_thumbnail_cache.gd` 863L `BuildingThumbnailCache` · `hud/chat_panel.gd` 925L `ChatPanel`
  `hud/chat_panel_builder.gd` 189L `ChatPanelBuilder` · `hud/chat_panel_style.gd` 78L `ChatPanelStyle` · `hud/chat_review.gd` 107L —
  `hud/hud_icon_prewarm.gd` 135L `HudIconPrewarm` · `hud/icon_prop_emblem_factory.gd` 539L `IconPropEmblemFactory` · `hud/icon_prop_factory.gd` 335L `IconPropFactory`
  `hud/icon_thumbnail_cache.gd` 247L `IconThumbnailCache` · `hud/resource_hud_rates.gd` 318L `ResourceHudRates` · `input/skirmish_touch_controls.gd` 492L `SkirmishTouchControls`
  `input/touch_command_controller.gd` 31L `TouchCommandController` · `input/touch_gesture_rules.gd` 319L `TouchGestureRules`
  `match/network_behind_marker_bridge.gd` 77L `NetworkBehindBuildingMarkerBridge` · `match/network_build_ghost.gd` 314L `NetworkBuildGhost`
  `match/network_command_mode.gd` 43L `NetworkCommandMode` · `match/network_entity_view.gd` 445L `NetworkEntityView` · `match/network_hud_entity.gd` 387L `NetworkHudEntity`
  `match/network_hud_passive_breakdown.gd` 163L `NetworkHudPassiveBreakdown` · `match/network_hud_presenter.gd` 978L `NetworkHudPresenter`
  `match/network_hud_world.gd` 766L `NetworkHudWorld` · `match/network_hud_world_rules.gd` 999L `NetworkHudWorldRules` · `match/network_match_chat.gd` 191L `NetworkMatchChat`
  `match/network_match_flow.gd` 313L `NetworkMatchFlow` · `match/network_match_hud_glue.gd` 328L `NetworkMatchHudGlue` · `match/network_match_input.gd` 989L `NetworkMatchInput`
  `match/network_match_intents.gd` 554L `NetworkMatchIntents` · `match/network_match_map_cache.gd` 186L `NetworkMatchMapCache`
  `match/network_match_menu.gd` 158L `NetworkMatchMenu` · `match/network_match_mirror.gd` 487L `NetworkMatchMirror`
  `match/network_match_presenter.gd` 563L `NetworkMatchPresenter` · `match/network_match_result_rules.gd` 413L `NetworkMatchResultRules`
  `match/network_match_selection_rules.gd` 63L — · `match/network_match_touch.gd` 40L `NetworkMatchTouch` · `match/network_match_view_model.gd` 210L `NetworkMatchViewModel`
  `match/network_skirmish_match.gd` 998L `NetworkSkirmishMatch` · `match/reconnect_overlay.gd` 226L `ReconnectOverlay` · `menus/game_setup.gd` 995L `GameSetup`
  `menus/game_setup_ai_profiles.gd` 113L `GameSetupAiProfiles` · `menus/lobby_moderation_model.gd` 112L `LobbyModerationModel`
  `menus/lobby_roster_model.gd` 996L `LobbyRosterModel` · `menus/lobby_ux_helpers.gd` 150L `LobbyUxHelpers` · `menus/lobby_widgets.gd` 800L `LobbyWidgets`
  `menus/main_menu.gd` 998L `MainMenu` · `menus/map_preview.gd` 878L `MapPreview` · `menus/map_preview_3d.gd` 793L `MapPreview3D`
  `menus/map_preview_3d_model.gd` 437L `MapPreview3DModel` · `menus/map_preview_model.gd` 781L `MapPreviewModel` · `menus/map_select.gd` 905L `MapSelect`
  `menus/match_setup_bar.gd` 359L `MatchSetupBar` · `menus/nation_emblem.gd` 113L `NationEmblem` · `menus/nation_select.gd` 820L `NationSelect`
  `menus/server_browser.gd` 768L `ServerBrowser` · `menus/server_browser_filter_bar.gd` 152L `ServerBrowserFilterBar`
  `menus/server_browser_lobby_actions.gd` 254L `ServerBrowserLobbyActions` · `menus/server_browser_room_row.gd` 55L `ServerBrowserRoomRow`
  `menus/skirmish_lobby.gd` 998L `SkirmishLobby` · `performance/hero_view_scene_profile.gd` 275L `HeroViewSceneProfile`
  `performance/scenery_detail_lod.gd` 185L `SceneryDetailLod` · `performance/shader_warmup_service.gd` 342L `ShaderWarmupService`
  `performance/static_model_batcher.gd` 504L `StaticModelBatcher` · `performance/unit_model_batcher.gd` 156L `UnitModelBatcher`
  `performance/unit_multimesh_batch.gd` 577L `UnitMultiMeshBatch` · `performance/visibility_culling_controller.gd` 995L `VisibilityCullingController`
  `performance/visibility_culling_ranges.gd` 33L `VisibilityCullingRanges` · `performance/webgl_debug_probe.gd` 61L `WebglDebugProbe`
  `selection/world_picker.gd` 115L `WorldPicker` · `skirmish/behind_building_marker_layer.gd` 797L `BehindBuildingMarkerLayer`
  `skirmish/behind_building_marker_math.gd` 99L `BehindBuildingMarkerMath` · `skirmish/garrison_alarm_input.gd` 69L `GarrisonAlarmInput`
  `skirmish/garrison_aura_visual_layer.gd` 383L `GarrisonAuraVisualLayer` · `skirmish/guided_tutorial_panel.gd` 530L `GuidedTutorialPanel`
  `skirmish/health_bar_rules.gd` 482L `HealthBarRules` · `skirmish/hero_camera_occlusion_math.gd` 43L `HeroCameraOcclusionMath`
  `skirmish/hero_mode_overlay.gd` 977L `HeroModeOverlay` · `skirmish/hero_third_person_controller.gd` 999L `HeroThirdPersonController` · `skirmish/hud3_commands.gd` 356L —
  `skirmish/hud3_input.gd` 146L — · `skirmish/hud3_layout.gd` 157L — · `skirmish/hud3_queries.gd` 71L — · `skirmish/hud3_setup.gd` 107L — · `skirmish/hud3_state_updates.gd` 253L —
  `skirmish/hud3_visibility.gd` 195L — · `skirmish/hud_chat_panel.gd` 293L — · `skirmish/hud_command_layer.gd` 160L — · `skirmish/hud_definition_glue.gd` 255L —
  `skirmish/hud_definition_rules.gd` 138L `HudDefinitionRules` · `skirmish/hud_hero_view.gd` 196L — · `skirmish/hud_icon_actions.gd` 210L `HudIconActions`
  `skirmish/hud_icon_buildings.gd` 531L `HudIconBuildings` · `skirmish/hud_icon_catalog.gd` 170L `HudIconCatalog` · `skirmish/hud_icon_draw.gd` 174L `HudIconDraw`
  `skirmish/hud_icon_loader.gd` 63L `HudIconLoader` · `skirmish/hud_icon_naval.gd` 194L `HudIconNaval` · `skirmish/hud_icon_progression.gd` 208L `HudIconProgression`
  `skirmish/hud_icon_resources.gd` 212L `HudIconResources` · `skirmish/hud_icon_units.gd` 316L `HudIconUnits` · `skirmish/hud_icon_units_expansion.gd` 285L `HudIconUnitsExpansion`
  `skirmish/hud_input_guard.gd` 102L `HudInputGuard` · `skirmish/hud_inspect_targets.gd` 250L `HudInspectTargets` · `skirmish/hud_menu_building_view.gd` 775L —
  `skirmish/hud_menu_handlers.gd` 184L — · `skirmish/hud_menu_state.gd` 743L — · `skirmish/hud_menu_views.gd` 738L — · `skirmish/hud_multi_building_rules.gd` 468L —
  `skirmish/hud_multi_building_view.gd` 483L — · `skirmish/hud_multi_selection_presenter.gd` 165L — · `skirmish/hud_onboarding_hint.gd` 243L `HudOnboardingHint`
  `skirmish/hud_overlays.gd` 195L — · `skirmish/hud_resource_insights.gd` 314L `HudResourceInsights` · `skirmish/hud_resource_view.gd` 185L —
  `skirmish/hud_result_overlay.gd` 181L — · `skirmish/hud_selection_view.gd` 110L — · `skirmish/hud_theme_badges.gd` 65L `HudThemeResourceBadge`
  `skirmish/hud_theme_frame_overlay.gd` 102L `HudThemeFrameOverlay` · `skirmish/hud_theme_motion.gd` 108L `HudThemeMotion` · `skirmish/hud_theme_runtime.gd` 261L `HudThemeRuntime`
  `skirmish/hud_theme_tokens.gd` 182L `HudThemeTokens` · `skirmish/hud_upgrade_state.gd` 309L — · `skirmish/income_aura_visual_layer.gd` 572L `IncomeAuraVisualLayer`
  `skirmish/match2_hud_sync.gd` 272L — · `skirmish/match2_menu_flow.gd` 337L — · `skirmish/match2_presentation_bindings.gd` 307L — · `skirmish/match2_scene_setup.gd` 283L —
  `skirmish/match2_tutorial.gd` 279L — · `skirmish/match2_ui_intents.gd` 441L — · `skirmish/match2_world_signals.gd` 384L — · `skirmish/match3_lifecycle.gd` 217L —
  `skirmish/match3_presentation_proxies.gd` 118L — · `skirmish/match_order_presenter.gd` 215L `MatchOrderPresenter`
  `skirmish/match_presentation_queries.gd` 47L `MatchPresentationQueries` · `skirmish/match_progression_presenter.gd` 326L `MatchProgressionPresenter`
  `skirmish/match_result_model.gd` 392L `MatchResultModel` · `skirmish/match_result_panel.gd` 260L `MatchResultPanel`
  `skirmish/match_selection_presenter.gd` 946L `MatchSelectionPresenter` · `skirmish/match_stats_tracker.gd` 123L `MatchStatsTracker`
  `skirmish/match_worker_panel_presenter.gd` 259L `MatchWorkerPanelPresenter` · `skirmish/minimap_blip_renderer.gd` 167L `MinimapBlipRenderer`
  `skirmish/minimap_chrome_layer.gd` 69L `MinimapChromeLayer` · `skirmish/minimap_objective_layer.gd` 179L `MinimapObjectiveLayer`
  `skirmish/minimap_ocean_layer.gd` 177L `MinimapOceanLayer` · `skirmish/minimap_ping_layer.gd` 76L `MinimapPingLayer` · `skirmish/minimap_relic_blips.gd` 74L `MinimapRelicBlips`
  `skirmish/minimap_terrain_layer.gd` 233L `MinimapTerrainLayer` · `skirmish/order_queue_strip.gd` 231L `OrderQueueStrip`
  `skirmish/placement_hold_rotate.gd` 89L `PlacementHoldRotate` · `skirmish/production_queue_strip.gd` 301L `ProductionQueueStrip`
  `skirmish/relic_pickup_visual_layer.gd` 507L `RelicPickupVisualLayer` · `skirmish/skirmish_build_placer.gd` 969L `SkirmishBuildPlacer`
  `skirmish/skirmish_build_rotate_input.gd` 54L — · `skirmish/skirmish_carry_indicator.gd` 223L `SkirmishCarryIndicators`
  `skirmish/skirmish_command_input.gd` 99L `SkirmishCommandInput` · `skirmish/skirmish_command_menu.gd` 828L `SkirmishCommandMenu`
  `skirmish/skirmish_command_menu_styles.gd` 119L `SkirmishCommandMenuStyles` · `skirmish/skirmish_command_menu_tiles.gd` 775L `SkirmishCommandMenuTiles`
  `skirmish/skirmish_command_section.gd` 528L `SkirmishCommandSectionPanel` · `skirmish/skirmish_cursor_controller.gd` 647L `SkirmishCursorController`
  `skirmish/skirmish_cursor_rules.gd` 295L `SkirmishCursorRules` · `skirmish/skirmish_hud.gd` 1162L `SkirmishHud` · `skirmish/skirmish_hud_decor.gd` 128L `SkirmishHudDecor`
  `skirmish/skirmish_hud_format.gd` 748L `SkirmishHudFormat` · `skirmish/skirmish_hud_icons.gd` 54L `SkirmishHudIcons`
  `skirmish/skirmish_input_controller.gd` 997L `SkirmishInputController` · `skirmish/skirmish_inspect_live_fields.gd` 215L `SkirmishInspectLiveFields`
  `skirmish/skirmish_livestock_input.gd` 86L `SkirmishLivestockInput` · `skirmish/skirmish_match.gd` 935L `SkirmishMatch`
  `skirmish/skirmish_match_result_adapter.gd` 124L `SkirmishMatchResultAdapter` · `skirmish/skirmish_minimap.gd` 983L `SkirmishMinimap`
  `skirmish/skirmish_order_requests.gd` 200L `SkirmishOrderRequests` · `skirmish/skirmish_order_router.gd` 87L `SkirmishOrderRouter`
  `skirmish/skirmish_picking.gd` 279L `SkirmishPicking` · `skirmish/skirmish_rally_marker.gd` 140L `SkirmishRallyMarker` · `skirmish/skirmish_selection.gd` 354L `SkirmishSelection`
  `skirmish/skirmish_selection_box_rules.gd` 96L — · `skirmish/skirmish_selection_hotkeys.gd` 357L `SkirmishSelectionHotkeys`
  `skirmish/skirmish_stance_ui.gd` 100L `SkirmishStanceUi` · `skirmish/skirmish_transport_input.gd` 339L `SkirmishTransportInput`
  `skirmish/skirmish_tutorial_adapter.gd` 261L `SkirmishTutorialAdapter` · `skirmish/territory_hud_model.gd` 392L `TerritoryHudModel`
  `skirmish/territory_hud_panel.gd` 578L `TerritoryHudPanel` · `skirmish/territory_site_visual.gd` 159L `TerritorySiteVisual`
  `skirmish/territory_site_visual_layer.gd` 218L `TerritorySiteVisualLayer` · `skirmish/unit_selection_radius_rules.gd` 69L `UnitSelectionRadiusRules`
  `skirmish/wall_chain_ghost_preview.gd` 938L `WallChainGhostPreview` · `skirmish/world_health_bar_layer.gd` 985L `WorldHealthBarLayer`
  `ui/controller_hint_bar.gd` 181L `ControllerHintBar` · `ui/guided_tutorial_state.gd` 108L `GuidedTutorialState` · `ui/help_content_builder.gd` 914L `HelpContentBuilder`
  `ui/help_content_sections.gd` 528L `HelpContentSections` · `ui/help_overlay.gd` 569L `HelpOverlay` · `ui/inspect_building_tier_info.gd` 190L `InspectBuildingTierInfo`
  `ui/inspect_character_guide.gd` 974L `InspectCharacterGuide` · `ui/inspect_content_builder.gd` 995L `InspectContentBuilder`
  `ui/inspect_content_format.gd` 519L `InspectContentFormat` · `ui/inspect_guide_format.gd` 550L `InspectGuideFormat` · `ui/inspect_hero_rpg_pages.gd` 349L `InspectHeroRpgPages`
  `ui/inspect_overlay.gd` 866L `InspectOverlay` · `ui/inspect_transport_info.gd` 73L `InspectTransportInfo` · `ui/key_binding_capture.gd` 278L `KeyBindingCapture`
  `ui/key_binding_controls.gd` 364L `KeyBindingControls` · `ui/loading_screen.gd` 496L — · `ui/onboarding_hints.gd` 159L `OnboardingHints` · `ui/pause_menu.gd` 492L `PauseMenu`
  `ui/settings_accessibility_controls.gd` 103L `SettingsAccessibilityControls` · `ui/settings_overlay.gd` 951L `SettingsOverlay` · `ui/text_focus_guard.gd` 32L `TextFocusGuard`
  `ui/wars_of_zurna_theme.gd` 703L `WarsOfZurnaTheme` · `ui_providers/combat_log_provider.gd` 521L `CombatLogProvider`
  `ui_providers/counter_hint_provider.gd` 501L `CounterHintProvider` · `ui_providers/minimap_threat_provider.gd` 421L `MinimapThreatProvider`
  `ui_providers/relic_gallery_provider.gd` 171L `RelicGalleryProvider` · `ui_providers/tech_tree_data_provider.gd` 490L `TechTreeDataProvider`
  `water/water_fords.gd` 120L `WaterFords` · `water/water_material.gd` 125L `WaterMaterial` · `water/water_ridge_dressing.gd` 122L `WaterRidgeDressing`

## 4. Data resources (`.tres`)

> 220 resources in 15 folders. Entry format: `file.tres` (`id`); headings show `script_class`.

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

### `data/heroes/` — 7 resources, HeroDefinition
- `aurelith_dawnmarshal.tres` (`hero.aurelith_dawnmarshal`) · `crimson_knight.tres` (`hero.crimson_knight`) · `dunescar_sandblade.tres` (`hero.dunescar_sandblade`)
  `ironvale_warden.tres` (`hero.ironvale_warden`) · `knight.tres` (`hero.knight`) · `thornwood_huntmaster.tres` (`hero.thornwood_huntmaster`) · `vanguard.tres` (`hero.vanguard`)

### `data/maps/` — 1 resources, MapDefinition
- `test_valley.tres` (`map.test_valley`)

### `data/maps/archetypes/` — 10 resources, MapArchetypeConfig
- `badlands.tres` (`badlands`) · `highlands.tres` (`highlands`) · `island.tres` (`island`) · `mainland.tres` (`mainland`) · `marshlands.tres` (`marshlands`)
  `oasis.tres` (`oasis`) · `ponds.tres` (`ponds`) · `riverlands.tres` (`riverlands`) · `sea.tres` (`sea`) · `twin_lakes.tres` (`twin_lakes`)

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

> 20 test suites (20 unit, 0 integration, 0 other), 5,794 lines, 127 `func test_*` cases; plus 4 framework/runner scripts.

### Test suites

- `tests/unit/test_ai_strength_rules.gd` — 188 L, 9 tests
- `tests/unit/test_castle_rules.gd` — 332 L, 5 tests
- `tests/unit/test_code_hygiene.gd` — 172 L, 4 tests
- `tests/unit/test_combat_rules.gd` — 88 L, 3 tests
- `tests/unit/test_command_layer_codec.gd` — 118 L, 4 tests
- `tests/unit/test_counter_rules.gd` — 117 L, 7 tests
- `tests/unit/test_free_build_snap.gd` — 277 L, 6 tests
- `tests/unit/test_free_wall_bridge_rules.gd` — 455 L, 11 tests
- `tests/unit/test_harvest_logic.gd` — 321 L, 8 tests
- `tests/unit/test_hud_visual_anchors.gd` — 346 L, 7 tests
- `tests/unit/test_multi_building_hud.gd` — 502 L, 7 tests
- `tests/unit/test_network_protocol.gd` — 58 L, 3 tests
- `tests/unit/test_order_queue.gd` — 185 L, 6 tests
- `tests/unit/test_order_rules.gd` — 229 L, 8 tests
- `tests/unit/test_procedural_animation_continuity.gd` — 465 L, 11 tests
- `tests/unit/test_route_planner.gd` — 118 L, 6 tests
- `tests/unit/test_security_fuzz.gd` — 974 L, 8 tests
- `tests/unit/test_starting_resources.gd` — 246 L, 6 tests
- `tests/unit/test_test_runner_filter.gd` — 74 L, 3 tests
- `tests/unit/test_wall_upgrade_economics.gd` — 529 L, 5 tests

### Framework and runners

- `tests/framework/test_case.gd` — 122 L
- `tests/framework/test_selection.gd` — 72 L
- `tests/run_suites.gd` — 88 L
- `tests/run_tests.gd` — 123 L


## 6. Tools inventory (`tools/**`)

> 29 files (16 `.gd`, 2 `.py`, 11 `.sh`).

- `tools/balance_match_simulator.gd` — 963 L, `BalanceMatchSimulator` · `tools/balance_simulator.gd` — 622 L, `BalanceSimulator` · `tools/bench_100v100_x11.gd` — 562 L
  `tools/bench_lib.gd` — 349 L · `tools/building_scene_benchmark.gd` — 188 L · `tools/capture_screenshots.gd` — 133 L · `tools/check_perf_regression.gd` — 45 L
  `tools/content_validator.gd` — 977 L, `ContentValidator` · `tools/export_all.sh` — 87 L · `tools/export_android.sh` — 162 L · `tools/export_common.sh` — 331 L
  `tools/export_dedicated_server.sh` — 21 L · `tools/export_linux.sh` — 19 L · `tools/export_web.sh` — 59 L · `tools/export_windows.sh` — 22 L
  `tools/generate_codebase_map.py` — 494 L · `tools/prerender_hud_icons.gd` — 103 L · `tools/release_manifest.sh` — 130 L · `tools/release_smoke.sh` — 272 L
  `tools/run_balance_loop.gd` — 184 L · `tools/run_content_validation.gd` — 18 L · `tools/run_fast_checks.sh` — 96 L · `tools/run_perf_benchmarks.gd` — 801 L
  `tools/start_dedicated_server.sh` — 37 L · `tools/validate_content.gd` — 13 L · `tools/validators/folder_rules.gd` — 683 L · `tools/validators/reachability.gd` — 278 L
  `tools/verify_audio_integrity.gd` — 123 L · `tools/webgl_bench.py` — 1265 L

## 7. Docs inventory (`docs/**`)

> 305 files in 5 folders.

| Folder | Files | Extensions |
|---|---:|---|
| `docs/` | 95 | `.json` 1, `.md` 94 |
| `docs/adr/` | 6 | `.md` 6 |
| `docs/images/readme/` | 9 | `(none)` 1, `.webp` 8 |
| `docs/integration/` | 160 | `.md` 159, `.patch` 1 |
| `docs/performance/` | 35 | `.json` 4, `.md` 31 |

### `docs/` (95 files)

```text
ADDITION_RESEARCH.md · AGES_CONTRACT.md · AI_HERO_BEHAVIOR.md · AOE2_VISUAL_REFERENCE.md · ASSET_CREDITS.md · ATMOSPHERE_REVIEW.md · BALANCE_AUDIT_CONTRACT.md · BALANCE_LOOP.md
BALANCE_REPORT.md · BATTLEFIELD_VISUALS_CONTRACT.md · BIOME_GROUND_CONTRACT.md · BUILDING_GROUNDING_AND_MAP_EDGE_CONTRACT.md · BUILDING_PROGRESSION.md
BUILDING_ROLES_AND_PREREQUISITES.md · BUILDING_ROLES_AND_PREREQUISITES_CONTRACT.md · BUILDING_VISUAL_PASS_CONTRACT.md · BUILDING_VISUAL_REVIEW.md · BUILDING_VISUAL_REVIEW_CORE.md
BUILDING_VISUAL_REVIEW_FRONTIER.md · BUILDING_VISUAL_REVIEW_NATION.md · CHANGELOG.md · CODEBASE_MAP.md · CONTRIBUTING.md · DEDICATED_SERVER.md · DEDICATED_SERVER_ROOMS_CONTRACT.md
EXPANSION_MASTER_CONTRACT.md · FIELD_PLOT.md · FIELD_PLOT_CONTRACT.md · FOREST_AND_SCALE_CONTRACT.md · FORTIFICATIONS_CONTRACT.md · GAME_DESIGN.md · HANDOFF.md
HARVEST_LOGIC_CONTRACT.md · HERO_CAMERA_SCORE.md · HUD.md · HUD_BUILDING_TILES_3D_NAMES_CONTRACT.md · HUD_CONTEXTUAL_LAYOUT_CONTRACT.md · HUD_MINIMAP_MULTISELECT_CONTRACT.md
HUD_SHOW_HIDE_RALLY_CONTRACT.md · INTEGRATED_MENU.md · INTEGRATED_MENU_AND_BUILDING_PROGRESSION_CONTRACT.md · KNOWN_LIMITATIONS.md · MAINTAINABILITY_CONTRACT.md
MAP_GENERATION_CONTRACT.md · MAP_SIZES_AND_ROSTERS.md · MAP_SIZES_PLAYERS_TEAMS_MULTIPLAYER_CONTRACT.md · MULTIPLAYER_RECONNECT.md · MULTIPLAYER_RECONNECT_POLICY_CONTRACT.md
NATIONS.md · NATIONS_CONTRACT.md · NAVAL_AND_WATER_CONTRACT.md · NETWORKING.md · NEW_CONTENT_MODELS_BRIEF.md · NEXT_TODO.md · PERFORMANCE_BASELINE.md · PRIEST_CONVERSION.md
PRIEST_CONVERSION_CONTRACT.md · PROJECT_SCORECARD.md · QA_BUG_LOG.md · RELEASE.md · RELEASE_ARTIFACTS.md · RELEASE_CHECKLIST.md · RELEASE_NOTES_1.0.0.md · RELEASE_NOTES_1.1.0.md
RELEASE_NOTES_1.2.0.md · RELEASE_NOTES_1.2.1.md · RELEASE_NOTES_1.2.2.md · RESOURCE_VARIETY_CONTRACT.md · ROSTER_DRILL_CONTRACT.md · ROSTER_EXPANSION_CONTRACT.md
ROSTER_WAVE_2_CONTRACT.md · RTS_GAP_AUDIT.md · RTS_GAP_CHECKLIST.md · SECURITY_THREAT_MODEL.md · SETTINGS_AND_MENU_CONTRACT.md · SHEEP_DOMESTICATION_AND_CARRY_CONTRACT.md
SHIP_EXPANSION.md · SHIP_EXPANSION_CONTRACT.md · SKIRMISH_CONTRACT.md · SPATIAL_AUDIT_CONTRACT.md · STANCE_AND_RALLY_CONTRACT.md · TEAM_AND_GLOBAL_CHAT.md
TEAM_AND_GLOBAL_CHAT_CONTRACT.md · TECHNICAL_DESIGN.md · TECH_INTEGRATION_CONTRACT.md · TESTING.md · TOOLS_AND_WEAPONS.md · TOOLS_AND_WEAPONS_RIG_CONTRACT.md
TREE_CHOPPING_CONTRACT.md · VISIBILITY_CULLING_CONTRACT.md · VISION_FOG_AUTO_ATTACK.md · VISION_FOG_AUTO_ATTACK_CONTRACT.md · WORKER_SPECIALIZATION_CONTRACT.md
balance_loop_latest.json · balance_loop_latest.md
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

### `docs/integration/` (160 files)

```text
LEAD_CHECKLIST.md · accessibility_settings.md · accessibility_world_gamepad.md · ai_recovery.md · ai_strategy.md · ai_tactics_difficulty.md · all_3d_icons.md
animation_natural_weapon.md · aoe2_environment.md · aoe2_visual_layout.md · atmosphere_polish.md · audio_music.md · audio_polish.md · backdrop_edge.md · balance_fix_ai.md
balance_loop.md · behind_building_markers.md · build_grid.md · building_animations.md · building_collision.md · building_construction_visual.md · building_grounding.md
building_hit_feedback.md · building_prerequisites.md · building_prerequisites_world.patch · building_tiers.md · building_tiers_world_patch.md
building_visuals_aura_construction.md · camera_zoom.md · chat.md · combat_only_victory.md · combat_tactics.md · combat_tactics_impl.md · command_layer.md · context_cursor.md
control_groups_army.md · data_progression.md · dedicated_ops_security.md · dedicated_server.md · duel_removal.md · economy_conditions.md · economy_conditions_world_patch.md
field.md · fishing.md · fog_presentation.md · free_wall_bridge_visual.md · game_setup.md · garrison_alarm.md · garrison_alarm_world_patch.md · github_release_pages.md
grass_removal.md · guided_tutorial.md · harvest_logic.md · hero_ballistics.md · hero_camera_hud_polish.md · hero_camera_performance.md · hero_mode.md · hero_mount_animation.md
hero_ranged_attack.md · hero_ranged_ui.md · hero_recall.md · hero_recall_ui.md · hero_rpg.md · hero_skills.md · hero_skills_hud.md · hero_skills_presentation.md
hud_building_tiles.md · hud_inspect.md · hud_pass3e.md · idle_worker_selection.md · inspect_character_guide.md · inspect_guide_hook.md · livestock_control.md · lobby_ux_polish.md
log_visibility.md · main_menu_multiplayer.md · map_archetypes.md · map_archetypes_config.md · map_bounds_void.md · map_count_expansion.md · map_density_visual.md
map_island_expansion.md · map_load_perf.md · map_mountains.md · map_preview_3d.md · map_resource_density.md · map_sizes_rosters.md · match_flow_hud.md · match_start_settings.md
minimap_terrain.md · mobile_touch_controls.md · movement_pathfinding.md · multiplayer_reconnect.md · multiplayer_soak_security.md · nations.md · natural_obstacles.md
naval_playability.md · network_match.md · network_parity.md · network_parity_followup.md · network_sync.md · onboarding_help.md · open_field_maps.md · ordered_walls.md · perf_4x.md
population_building.md · priest_conversion.md · progression_hosts.md · rally_and_delivery.md · release_docs_truth.md · release_export.md · release_readiness.md
repair_cancel_lifecycle.md · resource_icons_redesign.md · roster_wave2.md · route_perf_robustness.md · rts_command_layer.md · rts_gap_notes.md · security_hardening.md
server_auth_and_audit.md · sheep.md · sheep_slaughter_carry.md · ship_expansion.md · skirmish_lobby.md · skirmish_only_mode.md · skirmish_rooms.md · starting_age.md
static_model_batching.md · terrain_features.md · territory_victory.md · testing_ci.md · tile_walls.md · tile_walls_world_patch.md · tools_and_weapons.md
town_center_and_campfire.md · trader_delivery.md · transport_ship.md · transport_ship_world_patch.md · tree_planting.md · ui_feedback.md · ui_polish.md · unit_walk_animation.md
unlimited_matches.md · ux_economy_transport_stance.md · validator_perf.md · vision_fog.md · visual_fix_ui.md · visual_fix_world_hud.md · visual_regression_fix.md · walls.md
web_android_crossplay.md · wild_animals.md · wild_animals_animation.md · worker_nation_cost.md · worker_specializations.md · worker_work_animations.md · world_health_bars.md
world_polish_2026_12_28.md · world_rules_wave.md · world_sim.md
```

### `docs/performance/` (35 files)

```text
ai_strength_report.md · animation_continuity_polish.md · bench_100v100_baseline_fast.json · bench_100v100_rev80.md · bench_100v100_x11.md · bench_fast_rev77.json
bench_fast_rev80.json · bench_latest.json · building_materials_report.md · castle_report.md · ditch_core_report.md · ditch_ux_report.md · forest_perlin_poisson.md
free_build_wall_tower_snap_report.md · free_wall_bridge_ux.md · free_wall_bridge_world.md · herocam_hud_report.md · hud_tile_sprite_cache.md · lighting_vfx_report.md
map_density_wave.md · multi_building_hud_report.md · multi_building_selection_core_report.md · procedural_props_report.md · procedural_terrain_report.md
procedural_ui_theme_report.md · scale_hud_anchors_report.md · starting_resources_report.md · town_camp_colors_report.md · unit_building_scale_report.md · wall_system_report.md
wall_upgrade_economics_report.md · wall_ux_report.md · webgl_report.md · x11_render_wave2.md · x11_sim_wave2.md
```

<!-- summary: 603 scripts/227298 lines/558 class_names; 18 scenes; 220 resources; 20 suites/24 test .gd; 29 tool files; 305 docs -->
