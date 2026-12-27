# Fortifications — Defense Towers, Walls & Upgrades (working contract)

User request: add defense towers and walls, and they must have upgrades. Scope: skirmish mode (existing duel/network untouched). Direct build stays for towers/walls; **in-place upgrades** transform a completed building into the next tier (cost/time = target definition's cost/`build_time_seconds`, auto-progress, no worker needed). Walls block unit movement; towers shoot (existing tower tick); units attacking a target behind an enemy wall auto-attack the blocking wall after ~0.8 s.

## BuildingDefinition additions (`scripts/domain/content/building_definition.gd`)

- `@export var buildable: bool = true` — false = upgrade-only (never offered in build menu; `request_build`/`can_place_building` reject with `&"not_buildable"`).
- `@export var blocks_movement: bool = false` — walls true.
- `@export var upgrades_to: StringName = &""` — next tier building id, empty = none.
- `validate()`: existing checks + `upgrades_to` must be empty or non-empty id different from `building_id` (no self-upgrade); registry-level validation ensures targets exist, no cycles, and every upgrade-only building is reachable via `upgrades_to` from at least one `buildable` building. `get_upgrade_cost(buildings?)` not needed: upgrade uses target definition `get_cost()` and `build_time_seconds`.

## New authored buildings (`data/buildings/*.tres`, model_key = building_id)

| id | display | HP | footprint | W/S/G | time | pop | dmg / range / interval | buildable | blocks | upgrades_to |
|---|---|---|---|---|---|---|---|---|---|---|
| `building.wooden_wall` | Wooden Wall | 220 | 2.0×2.0 | 12/0/0 | 5 | 0 | – | yes | yes | `building.stone_wall` |
| `building.stone_wall` | Stone Wall | 480 | 2.0×2.0 | 20/20/0 | 8 | 0 | – | yes | yes | `building.reinforced_wall` |
| `building.reinforced_wall` | Reinforced Wall | 760 | 2.0×2.0 | 30/30/10 | 12 | 0 | – | no | yes | (none) |
| `building.guard_tower` | Guard Tower | 620 | 2.2×2.2 | 70/70/0 | 14 | 2 | 22 / 9.0 / 1.1 | no | no | `building.ballista_tower` |
| `building.ballista_tower` | Ballista Tower | 820 | 2.4×2.4 | 90/90/40 | 20 | 2 | 36 / 10.5 / 0.9 | no | no | (none) |

`building.watchtower` keeps its stats/cost/time, becomes `upgrades_to = &"building.guard_tower"` (buildable stays true). All other existing buildings keep `buildable=true`, `blocks_movement=false`, `upgrades_to=&""`. Existing dropoff/trains/heal fields empty/0 for the 5 new ones.

Registry: add the 5 `.tres` paths; add `get_buildable_building_ids() -> Array[StringName]` (registry and world) returning buildable ids in deterministic order (existing buildables + wooden_wall + stone_wall = 11); add `get_building_upgrade_errors(definitions)` / `validate_building_tree()` used by world/tests for target existence, cycles, reachability. Total buildings 14 (9 original + 5). Existing `test_skirmish_definitions.gd` / building count expectations updated (keep original 9 assertions intact, add new ones).

## BuildingEntity & UnitState changes

- `UnitState`: add `upgrade_max_health(new_max: float, heal_to_full: bool = true) -> void` — updates max/current health safely (current = new_max when heal_to_full, else clamped ratio), emits `health_changed`; no death.
- `BuildingEntity`: state fields `_upgrading: bool`, `_upgrade_progress: float`, `_upgrade_target: BuildingDefinition`; API `begin_upgrade(target_def: BuildingDefinition) -> bool` (requires constructed, alive, not upgrading, target non-null), `advance_upgrade(amount: float) -> bool` (0..1 progress, returns true on completion clamp 1.0), `complete_upgrade() -> bool` (sets `definition = _upgrade_target`, `state.upgrade_max_health(target.max_health, true)`, `_upgrading=false`, progress reset, rebuild visuals for new model_key incl. selection indicator radius, returns true), `is_upgrading() -> bool`, `get_upgrade_progress() -> float`, `get_upgrade_target_id() -> StringName`, `get_upgrade_target_definition()`. Rebuild visuals: clear `VisualRoot` children and add new primitive model (null-safe fallback), keep `_selected` indicator state. `begin_upgrade` does not change construction fields (`is_constructed()` stays true).
- Entity movement blocker for walls: `SkirmishUnitEntity` gets `set_movement_blocker(check: Callable)` (called with candidate `x, z` -> bool blocked) and `is_movement_blocked() -> bool` / `was_step_blocked() -> bool` (last call's full desired step was blocked). `advance_towards` with a blocker: if full step blocked, try X-only then Z-only slide (accept whichever is free, facing follows actual movement, `_is_moving = true` if it moved); if neither free, don't move, `_is_moving = false`, blocked flag true. No blocker = existing behavior exactly. `SkirmishWorld._spawn_unit` sets the blocker to `world.is_position_blocked_by_wall(x, z).bind?` (a method that checks alive constructed `blocks_movement` buildings using rectangle half-extent + `UNIT_BODY_RADIUS = 0.38`; own and enemy walls both block movement; unfinished wall sites do not block). World exposes `is_position_blocked_by_wall(x: float, z: float, radius: float = UNIT_BODY_RADIUS) -> bool`. Spawn-point checks (`_find_spawn_position` / `_is_spawn_candidate_free`) must also reject positions blocked by walls so trained units never appear inside a wall.

## SkirmishWorld API

- Signal `building_upgraded(building: BuildingEntity, previous_id: StringName, new_id: StringName)`.
- Getter `get_buildable_building_ids() -> Array[StringName]`; `can_place_building`/`request_build` reject `buildable == false` definitions with reason `&"not_buildable"` (feedback message explains it is upgrade-only; add `_placement_error_message` entry).
- `can_upgrade_building(player_id: int, building_entity_id: int) -> Dictionary` and `request_upgrade_building(player_id: int, building_entity_id: int) -> Dictionary` -> `{"ok": bool, "reason": StringName}`. Validation order: match live else `&"match_over"`; building exists/alive/owned else `&"not_owner"`; `is_constructed()` else `&"not_constructed"`; not upgrading else `&"already_upgrading"`; `definition.upgrades_to` non-empty and target definition exists else `&"no_upgrade"`; affordable target cost else `&"not_enough_resources"`. Success (atomic): spend target `get_cost()`, `building.begin_upgrade(target_def)`, feedback `"Upgrading <Old> to <New>."`, return ok. No worker needed; upgrade auto-ticks.
- `advance(delta)` calls `_tick_upgrades(delta)` (e.g. after production): for each upgrading building `advance_upgrade(delta / target.build_time_seconds)`; on completion `complete_upgrade()`, emit `building_upgraded(building, previous_id, new_id)`, push population changed (tower pop bonus may differ), feedback `"<New> completed."`. Destroyed buildings simply lose the upgrade (no refund); `_on_building_died` clears cooldown as today.
- During upgrade: tower does not attack (`_tick_towers` skips `building.is_upgrading()`); production skipped for upgrading buildings (safe); block/prod rules unchanged otherwise. `get_production_queue_entries` etc. unaffected.
- Getter helpers for UI: `get_upgrade_target_definition(building_entity_id) -> BuildingDefinition` (null if none), `get_upgrade_cost(building_entity_id) -> Dictionary`, `get_upgrade_time(building_entity_id) -> float` (0 if none).
- Blocked-attack rule: in `_tick_attack_task`, after `unit.advance_towards(...)` if `unit.was_step_blocked()` accumulate `_blocked_attack_time[unit_id] += delta` else reset to 0. When accumulated > 0.8 s, find the nearest living completed enemy wall within 2.2 m of the unit (enemy of `unit.owner_player_id`); if found and it is not already the target, `unit.order_attack(wall.entity_id)` (the wall becomes its target; feedback not required) and reset timer. Clear timer entries when units die/are consumed. Worker gather/build movement uses the same blocker automatically via `advance_towards` (no extra logic); workers can slide along walls.
- AI (`SkirmishAiController`, intent-only): after existing economy/military priorities, build a Watchtower when it has a constructed Barracks/Archery Range, ≥120 wood and ≥80 stone and fewer than 2 towers, and upgrade an own constructed Watchtower/Guard Tower via `request_upgrade_building` when affordable (keeps AI tests deterministic and green). Do not make AI build walls (avoids self-blocking); AI attack orders will break player walls via the blocked-attack rule.

## Presentation / models (follow-up passes)

- Models agent: 5 new structure models `building.wooden_wall` (low palisade block, stakes/logs ~1.9×1.5×1.9 visual footprint), `building.stone_wall` (stone block with crenellations ~1.9×1.7), `building.reinforced_wall` (stone + iron bands/braziers, taller ~2.0), `building.guard_tower` (stone tower ~5 m with battlements + small banner, clearly taller than watchtower), `building.ballista_tower` (tallest ~5.5 m tower with roof platform + mounted ballista silhouette). PlaceholderModelFactory `STRUCTURE_KEYS` + DISPLAY_NAMES + StructureModelFactory builders + content_gallery GALLERY_ORDER + test_content_models updated (23 character + 17 structure = 40 keys).
- HUD agent: build bar lists `world.get_buildable_building_ids()` (11 entries, compact/scrollable without overlapping 1600×900); selecting an own constructed building with an upgrade target shows an **Upgrade** button (`Upgrade to <Name> (<cost>) · <time>s`), disabled/hidden with reason when not available, shows upgrading progress `Upgrading → <Name> 45%`; clicking calls `request_upgrade_building(1, building.entity_id)`, toasts result, refreshes on `building_upgraded`; getter `get_upgrade_button() -> Button` (and/or `get_upgrade_button_text()`), tests for Watchtower→Guard Tower, wooden wall upgrade, upgrade-only not in build bar.

## Tests (core, Agent A)

- Definitions/registry: 14 buildings load/validate; `get_buildable_building_ids()` = 11 without upgrade-only ids; upgrade tree valid (targets exist, no cycles, upgrade-only reachable); `validate()` rejects self-upgrade/bad fields.
- Upgrades: rejection matrix (match over, wrong owner, unconstructed, already upgrading, no_upgrade e.g. barracks, not enough resources); success deducts target cost once, `is_upgrading` true, tower stops firing during upgrade, completes after target `build_time_seconds` via `advance`, definition/id swapped, HP = new max, `building_upgraded` emitted once, feedback, `can_upgrade_building` offers next tier (Guard→Ballista; Stone→Reinforced), final tier returns `no_upgrade`; pop unchanged for towers (+2); destroyed mid-upgrade no completion/no signal/cost not refunded; Watchtower→Guard→Ballista stats (HP/damage/range/interval) actually used in tower tick (e.g. higher damage observed); direct train still unaffected.
- Walls/blocking: `request_build` rejects upgrade-only with `not_buildable`; Wooden Wall can be built (12 wood), blocks movement: unit ordered across a constructed wall cannot reach the far side within several seconds (position stays on its side / slides, never crosses the wall rectangle) while an unfinished wall site does not block; unit can pass once wall is destroyed; blocked attacker auto-switches to the enemy wall within ~1 s of being blocked and damages it; own wall also blocks own units (but attack task only targets enemy walls); wall upgrades Wooden→Stone→Reinforced (HP increases 220→480→760, blocks still true); spawn placement avoids walls; existing 22+ tests still pass (update count expectations where needed).
- AI: existing AI economy/military test still passes; with enough resources AI builds a Watchtower and upgrades it at least once (deterministic advance run) or unit-test the decision branch through public intents.

## Validation

```
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import
timeout 200 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_tests.gd
```
