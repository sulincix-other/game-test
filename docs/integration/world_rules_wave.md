# World Rules Wave (Rev 71, 2026-12-28)

Server-authoritative world/UX rules added in one verified batch, with focused
regression coverage in `tests/integration/test_world_rules_wave.gd` (14/14 PASS).

| Rule | Implementation | Validation |
|---|---|---|
| Worker conversion targets only worker types | `SkirmishWorld.request_drill_worker` requires `target.is_worker() and not target.is_naval()`; HUD/AI drill option collectors filter distinct land worker types (soldier drill options gone) | `test_worker_drill_targets_only_worker_types` |
| One worker per tree | `request_gather` assigns closest/existing chopper; other group members rejected/skipped; `SkirmishWorkerService._tick_gathering` guard; `WorkerRetargetRules` skips occupied trees; `World.is_tree_work_occupied` | `test_one_worker_per_tree_and_retarget_skips_occupied_trees` |
| Soldiers and ships never stack | Data-driven radii in `UnitSpacingRules` + spatial-hash separation pass in `_tick_units` (blocker-aware pushes) | `test_soldiers_and_ships_separate_and_never_stack` |
| Ship click on dry land goes to nearest water | `request_move`/mixed group resolves each ship to `find_nearest_naval_water_point` | `test_ship_click_on_land_resolves_to_nearest_water` |
| Embark approach + board + unload | Far units schedule `_pending_embarks`, unit/ship walk toward shared shore points, `_tick_embarks` auto-boards at `AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS`; `request_ship_unload` unloads cargo | `test_embark_approaches_then_boards_and_unloads` |
| Cargo/garrison manifest UI (AoE2 reference) | HUD ship cargo manifest + `Unload All`; garrison occupant list/summary + `Release Occupants` via `request_release_garrison_occupants` | `test_hud_shows_cargo_garrison_occupants_and_passive_rate`, `test_garrison_occupants_and_release` |
| Ghost neutral resource bases | `_spawn_ghost_player_economy` places neutral gold/stone/berry/wood/sheep/tree gathering bases in unused spawn ring slots when `player_capacity > active players`; exposed via `get_ghost_resource_anchors` | `test_ghost_resources_spawn_in_empty_player_slots` |
| No non-resource scenery on battlefield | `TestValleyMap` removes decorative pines/rocks/ridge rocks, empties `Forests`/`Dressing`, calls `ValleyBackdrop.build(..., include_trees=false)` | `test_map_removes_non_resource_props` + updated environment/AOE2/map-navigation tests |
| Wooden bridge | `building.wooden_bridge` definition + `WoodenBridgeModel` + `BuildingDefinition.is_bridge`; water-only placement within 8 m of shore, neutral owner on spawn/completion, blocks naval movement, attackable while owner 0, destructible, build tile/icon/model integrated | `test_wooden_bridge_water_only_neutral_blocks_ships_destructible` |
| Wall lines skip invalid tiles | `request_build_wall_line` skips blocked/occupied/out-of-bounds/disconnected segments and places every buildable tile; resource exhaustion stops; client sends all valid planned cells | `test_wall_line_skips_blocked_segments_and_builds_valid_ones` + updated wall-line tests |
| Open gates are used by pathfinding | `_set_gate_state` replans moving land orders/routes on OPEN and clears worker route caches; route mask treats open gates as passable | `test_open_gate_pathfinding_replans_through_gateway` |
| Shore/banks | Sandy beach vertex colors in `ValleyTerrainMesh`/`ValleyGround` for all still water + wider river banks | `test_shoreline_beach_vertex_colors_and_passive_rate_text` |
| Passive rate on HUD | `SkirmishMatch._building_passive_rate_text` appends `Production: <PassiveIncomeRules.format_rate_line>` | `test_hud_shows_cargo_garrison_occupants_and_passive_rate` |
| Realistic ship animation (no rocking) | `ProceduralAnimator.set_ship_mode` + extracted `ProceduralShipPose`: zero hull fore/aft offsets; sails trim/billow, flags flutter, oars row, crew sway/brace; combat strike/sail snap | `test_ship_attack_animation_has_no_fore_aft_rocking` |
| Hero camera sky + bounded fog | `HeroViewSceneProfile`: golden-hour procedural sky (blue zenith, warm horizon, clouds, sun), fog matched to horizon, begin 24 m/end 46 m, hides/restores `MapEdgeVoid` | `test_hero_camera_limits_view_distance_with_depth_fog_and_restores` |
