# Integration — Building Roles & Prerequisites (Phase 2)

Phase 1 (done): `BuildingDefinition` (`role_summary`, `prerequisite_buildings`, validation, helpers),
all 34 `data/buildings/*.tres` (preserved Agent V's `vision_range`; `resource_camp.dropoff_kinds =
[wood, stone, gold]`; `monastery.heal_per_second = 0.0`), `SkirmishContentRegistry.
get_building_prerequisite_errors` + `ROOT_BUILDING_ID` + `validate_building_tree` wiring,
`tools/content_validator.gd` wiring (`building_prerequisite` errors), `tests/unit/
test_building_prerequisites.gd`, docs (`BUILDING_ROLES_AND_PREREQUISITES.md`, `GAME_DESIGN.md`), and
data-assertion updates in `test_skirmish_definitions`, `test_roster_wave2`, `test_food_resource`,
`test_field_state`, `test_skirmish_fortifications`, `test_base_resource_hierarchy`.

Phase 2 touches only `skirmish_world.gd`, `skirmish_build_placer.gd`, `skirmish_ai_controller.gd`,
tests/helpers and the new integration test. **Re-read each file before editing** — the Progression
(`skirmish_world.gd`, `data/technologies`, `data/ages`) and HUD agents were active in parallel.

## A. `scripts/application/services/skirmish_world.gd`

Verified unified diff saved at `docs/integration/building_prerequisites_world.patch` (against the
world file as of 2026-12-27 19:38:21, before any 2B edit). Apply from the project root with
`patch -p1 < docs/integration/building_prerequisites_world.patch` (or `git apply`); if the world
file changed in the meantime, apply the same hunks by anchor as documented below.

`_completed_building_ids(player_id) -> Array[StringName]` already exists (alive + constructed, from
`get_buildings(player_id)` which filters `is_alive()`). Add next to `get_building_definition` /
`can_place_building`:

```gdscript
## Prerequisite building ids for [param building_id] in authored order.
func get_building_prerequisites(building_id: StringName) -> Array[StringName]:
	var definition: BuildingDefinition = get_building_definition(building_id)
	if definition == null:
		return []
	return definition.get_prerequisites()


## Prerequisites of [param building_id] not yet completed by [param player_id]
## (own, alive, constructed buildings only; order preserved from the definition).
func get_missing_prerequisites(player_id: int, building_id: StringName) -> Array[StringName]:
	var missing: Array[StringName] = []
	var definition: BuildingDefinition = get_building_definition(building_id)
	if definition == null:
		return missing
	var completed: Dictionary = {}
	for completed_id: StringName in _completed_building_ids(player_id):
		completed[completed_id] = true
	for prerequisite_id: StringName in definition.prerequisite_buildings:
		if not completed.has(prerequisite_id):
			missing.append(prerequisite_id)
	return missing


func has_building_prerequisites(player_id: int, building_id: StringName) -> bool:
	return get_missing_prerequisites(player_id, building_id).is_empty()


## Short unique role sentence for tooltips/selection (empty when unknown).
func get_building_role_summary(building_id: StringName) -> String:
	var definition: BuildingDefinition = get_building_definition(building_id)
	return definition.role_summary if definition != null else ""


## Side-effect-free construction gate. Reason precedence: match_over,
## unknown_building, not_buildable, nation_locked/age_locked, missing_prerequisite,
## not_enough_resources (only when include_cost). No position/terrain/worker checks.
func can_build_building(player_id: int, building_id: StringName, include_cost: bool = true) -> Dictionary:
	var missing: Array[StringName] = []
	if not _is_match_live():
		return {"ok": false, "reason": &"match_over", "missing_prerequisites": missing}
	var definition: BuildingDefinition = get_building_definition(building_id)
	if definition == null:
		return {"ok": false, "reason": &"unknown_building", "missing_prerequisites": missing}
	if not definition.buildable:
		return {"ok": false, "reason": &"not_buildable", "missing_prerequisites": missing}
	if not is_building_unlocked(player_id, building_id):
		var lock_reason: StringName = _nation_lock_reason(player_id, building_id)
		return {
			"ok": false,
			"reason": lock_reason if lock_reason != &"" else &"age_locked",
			"missing_prerequisites": missing,
		}
	missing = get_missing_prerequisites(player_id, building_id)
	if not missing.is_empty():
		return {"ok": false, "reason": &"missing_prerequisite", "missing_prerequisites": missing}
	if include_cost:
		var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
		if inventory == null or not inventory.can_afford_cost(definition.get_cost()):
			return {"ok": false, "reason": &"not_enough_resources", "missing_prerequisites": missing}
	return {"ok": true, "reason": &"ok", "missing_prerequisites": missing}
```

`can_place_building`: replace the inline match/unknown/buildable/unlock block with the gate, keep
bounds/terrain/overlap in between, then cost through the gate again. Every non-gate return must
carry `"missing_prerequisites": [] as Array[StringName]` so the result shape is uniform:

```gdscript
	var early: Dictionary = can_build_building(player_id, building_id, false)
	if not bool(early["ok"]):
		return early
	var definition: BuildingDefinition = get_building_definition(building_id)
	if not is_finite(position.x) or not is_finite(position.y) or not is_finite(position.z):
		return {"ok": false, "reason": &"out_of_bounds", "missing_prerequisites": [] as Array[StringName]}
	# ... existing bounds, _validate_building_terrain, overlap checks, each returning
	# {"ok": false, "reason": <reason>, "missing_prerequisites": [] as Array[StringName]} ...
	if include_cost:
		var cost_check: Dictionary = can_build_building(player_id, building_id, true)
		if not bool(cost_check["ok"]):
			return cost_check
	return {"ok": true, "reason": &"ok", "missing_prerequisites": [] as Array[StringName]}
```

`request_build` (rejects before any spend/worker lookup; legacy 3-key failure shape is kept for
non-prerequisite reasons, and `missing_prerequisites` is added only when non-empty so existing
exact-dict rejection assertions stay valid):

```gdscript
	var validation: Dictionary = can_place_building(player_id, building_id, position, true)
	if not bool(validation["ok"]):
		var reason: StringName = validation["reason"] as StringName
		var missing: Array[StringName] = []
		if validation.has("missing_prerequisites"):
			missing.assign(validation["missing_prerequisites"])
		_emit_feedback(player_id, _placement_error_message(reason, building_id, missing), true)
		var rejected: Dictionary = {"ok": false, "reason": reason, "building": null}
		if not missing.is_empty():
			rejected["missing_prerequisites"] = missing
		return rejected
```

`_placement_error_message` — extend signature, add the branch, and expose the public wrapper used
by `skirmish_build_placer.gd` (via `_world.call("get_placement_error_message", ...)`):

```gdscript
## Public placement failure text for UI/placer feedback.
func get_placement_error_message(
	reason: StringName,
	building_id: StringName = &"",
	missing_prerequisites: Array[StringName] = []
) -> String:
	return _placement_error_message(reason, building_id, missing_prerequisites)


func _placement_error_message(
	reason: StringName,
	building_id: StringName = &"",
	missing_prerequisites: Array[StringName] = []
) -> String:
	match reason:
		# ... existing branches unchanged ...
		&"missing_prerequisite":
			var missing: Array[StringName] = missing_prerequisites
			if missing.is_empty():
				missing = get_building_prerequisites(building_id)
			var names: PackedStringArray = PackedStringArray()
			for prerequisite_id: StringName in missing:
				var prerequisite_def: BuildingDefinition = get_building_definition(prerequisite_id)
				names.append(prerequisite_def.display_name if prerequisite_def != null else String(prerequisite_id))
			if not names.is_empty():
				return "Requires %s." % ", ".join(names)
			return "Requires a prerequisite building."
	return "Cannot build there."
```

Do not change `get_buildable_building_ids_for_player` (stays the full unlocked offers list), upgrade
rules or the direct-build `not_buildable` precedence.

## B. `scripts/presentation/skirmish/skirmish_build_placer.gd` (not HUD-owned)

`_validate(position)` already forwards the world's `can_place_building` dict (so
`missing_prerequisites` flows through and `ok=false` tints the ghost invalid). Replace the two
`feedback.emit(SkirmishHudFormat.describe_reason(...), true)` calls in `confirm` with the world message
when available:

```gdscript
func _reason_text(reason: StringName, result: Dictionary) -> String:
	if _world != null and is_instance_valid(_world) and _world.has_method("get_placement_error_message"):
		var missing: Array[StringName] = []
		if result.has("missing_prerequisites"):
			missing.assign(result["missing_prerequisites"])
		var text: String = String(_world.call("get_placement_error_message", reason, _building_id, missing))
		if not text.strip_edges().is_empty():
			return text
	return SkirmishHudFormat.describe_reason(reason)
```

(`preview` failure passes `preview`, `request_build` failure passes `result`.)

## C. `scripts/ai/skirmish_ai_controller.gd`

Add a prerequisite resolver and apply it in `_try_start_building`, `_next_planned_building_id` and
`_pending_building_id` (re-read the file first; do not change research/age pacing or `BUILD_PLAN`
order unless a deterministic test regresses):

```gdscript
## First missing prerequisite of [param building_id] (recursively, definition
## order) or [param building_id] itself when all prerequisites are completed.
## Returns &"" while the next prerequisite is not yet age/nation unlocked.
func _resolve_prerequisite_building(building_id: StringName) -> StringName:
	var current_id: StringName = building_id
	for _step: int in range(8):
		if not _world.has_method("get_missing_prerequisites"):
			return current_id
		var missing: Array[StringName] = _world.get_missing_prerequisites(AI_PLAYER_ID, current_id)
		if missing.is_empty():
			return current_id
		var next_id: StringName = missing[0]
		if not _world.is_building_unlocked(AI_PLAYER_ID, next_id):
			return &""
		current_id = next_id
	return &""
```

- `_try_start_building(builder, building_id)`: resolve first, return `false` when `&""`, then
  `_find_placement(resolved_id)` + `request_build(... resolved_id ...)`. This covers regular plan
  entries, the nation-unique anchor, `_required_building_for_next_age()` and the field.
- `_next_planned_building_id()`: return `_resolve_prerequisite_building(...)` for plan entries, the
  nation-unique anchor and the final fallback; `_pending_building_id()` returns the resolved
  age-required id. `_should_hold_for_building()` then banks for the prerequisite automatically.
- Optional placement guard: skip resolved prerequisites whose `can_build_building(AI_PLAYER_ID, id,
  false)` is not `ok` instead of spamming rejected `request_build`.
- Implemented additions in phase 2A: `_try_start_construction` banks for the first incomplete plan
  entry (or its resolved prerequisite) instead of skipping ahead to cheaper later entries;
  `_try_start_building` validates definition + cost before placement; `_try_start_dock_if_feudal`
  returns `bool` and keeps `_dock_rush_active` while resolving/banking its prerequisite chain so the
  naval milestone is not starved by worker/research spending (only activates when the resolved chain
  is affordable, so non-naval pacing is unchanged); `_run_economy_step` returns early while the
  dock rush is active.

## D. Tests & helpers to update in phase 2

Shared helper is `tests/fixtures/building_prerequisite_fixture.gd` (preloaded as
`const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")`):

- `ensure_prerequisites(world, player_id, building_id, anchor)` / `ensure_building(...)` spawn the
  missing authored chain (recursively, base first) as completed buildings via
  `world._spawn_building(player_id, id, pos, true)`, finding free spots by probing
  `can_place_building(player_id, &"building.campfire", candidate, false)` (the root is
  prerequisite-free; campfire build cap does not exist). Call it **before** any suite's own
  `_find_open_position` probing so spawned buildings do not overlap the probe result.
- `prerequisites_of(world, building_id)` reads the definition graph without needing world methods
  (works before world enforcement lands); `has_completed(...)` mirrors own/alive/constructed.

Calls are added at the start of `_complete_building` / `_build_and_wait` / `_build_with_workers` /
dock-site finders, and before raw `request_build` / `can_place_building` calls in suites not testing
the gate. Buildings whose only prerequisite is the starter Campfire (`resource_camp`, `barracks`,
`field`, `watchtower`, `healing_shrine`, `wooden_wall`, `farm`, `hunting_lodge`) are already
satisfied on a fresh world; the helper is a no-op for them.

Call-site inventory (`request_build` / `can_place_building`), from grep at phase 1 end:

| File | request_build | can_place | Owner / note |
|---|---|---|---|
| `tests/integration/test_skirmish_world.gd` | 15 | 14 | Active agent file (phase 1 locked); update in phase 2. |
| `tests/unit/test_skirmish_ages.gd` | 3 | 3 | Active agent file; update in phase 2. |
| `tests/unit/test_skirmish_technology.gd` | 1 | 1 | Active agent file; update in phase 2. |
| `tests/integration/test_building_progression.gd` | 1 | 1 | Active agent file; update in phase 2. |
| HUD tests (`test_skirmish_hud_*`, `test_skirmish_match*.gd`) | — | via placer | HUD agent 3e dimming; verify after merge. |
| `tests/unit/test_roster_expansion.gd` | 5 | 6 | Mine — helper + chain spawn. |
| `tests/unit/test_roster_wave2.gd` | 2 | 4 | Mine (data row already updated: monastery heal 0.0). |
| `tests/integration/test_skirmish_field.gd` | 3 | 1 | Mine. |
| `tests/integration/test_worker_tool_rig.gd` | 2 | 1 | Mine. |
| `tests/integration/test_nation_world.gd` | 2 | 7 | Mine (nation-unique chains: forgehold←barracks, dawnspire_sanctum←healing_shrine, wardengrove_lodge←hunting_lodge, caravanserai←market). |
| `tests/integration/test_skirmish_naval.gd` | 1 | 5 | Mine (dock←resource_camp). |
| `tests/unit/test_ship_expansion.gd` | 0 | 1 | Mine. |
| `tests/integration/test_resource_variety.gd` | 0 | 1 | Mine. |
| `tests/integration/test_priest_conversion_world.gd` | 0 | 1 | Mine (monastery←healing_shrine). |
| `tests/integration/test_skirmish_animations.gd` | 1 | 1 | Mine. |
| `tests/integration/test_skirmish_match_animations.gd` | 0 | 1 | Mine. |
| `tests/integration/test_battlefield_visuals.gd` | 1 | 1 | Mine. |
| `tests/integration/test_battlefield_vfx.gd` | 1 | 1 | Mine. |
| `tests/integration/test_harvest_world.gd` | 0 | 0 | Verify dropoff assumptions (Resource Camp no longer accepts food). |

Data assertions already updated in phase 1 (no remaining known data-assertion conflicts):
`test_skirmish_definitions.gd` (synthetic `role_summary`, Resource Camp raw dropoff, Monastery heal 0),
`test_roster_wave2.gd` (monastery row heal 0.0), `test_food_resource.gd` (Resource Camp rejects food),
`test_field_state.gd`, `test_skirmish_fortifications.gd`, `test_base_resource_hierarchy.gd` (synthetic
`role_summary`). Other suites constructing `BuildingDefinition.new()` without calling `validate()`
(`test_rubble_visual`, `test_building_damage_visual`, `test_worker_tool_rig` stub defs) need no change.

New `tests/integration/test_building_prerequisites_world.gd` coverage:

- `request_build` on a non-root building without prerequisites → `missing_prerequisite`, feedback
  `"Requires <Name>."`, resources unchanged, no building spawned;
- allowed after own **completed** prerequisite; a construction site does not count; enemy and ally
  prerequisites do not count; destroyed prerequisite re-blocks new builds;
- `get_building_prerequisites` / `get_missing_prerequisites` / `has_building_prerequisites` ordering;
- `can_build_building` reason precedence (`not_buildable` before prerequisites, `age_locked` /
  `nation_locked` before `missing_prerequisite`, `missing_prerequisite` before `not_enough_resources`,
  `include_cost=false` skips cost);
- `can_place_building` carries `missing_prerequisites`, blocks before bounds/terrain, allows after
  prerequisite;
- upgrade path still works (`request_upgrade_building` unchanged, e.g. wooden_wall → stone_wall →
  reinforced_wall; stone_wall direct build now needs completed wooden_wall);
- `get_building_role_summary` returns non-empty unique text and `&""` for unknown ids;
- fresh world: campfire placeable with starting resources; every unlocked non-root offer whose
  authored prerequisites are not just the starter Campfire returns `missing_prerequisite` with its
  missing contract prerequisite list (campfire-only offers like Barracks/Field are already
  satisfied by the constructed starter Campfire); locked offers return `age_locked`/`nation_locked`
  with an empty missing list.

## E. Phase 2 verification

1. `timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_content_validation.gd` → 0 errors.
2. Targeted suites via `/tmp/opencode/run_suite.gd`: new integration test, `test_skirmish_world`,
   `test_nation_world`, `test_skirmish_ages`, `test_skirmish_technology`, `test_roster_expansion`,
   `test_roster_wave2`, `test_skirmish_field`, `test_harvest_world`, `test_skirmish_naval`,
   `test_ship_expansion`, `test_resource_variety`, `test_priest_conversion_world`,
   `test_building_progression`, `test_worker_tool_rig`, `test_battlefield_visuals`,
   `test_battlefield_vfx`, `test_skirmish_animations`, `test_skirmish_match_animations`,
   `test_building_prerequisites`, HUD suites.
3. `test_code_hygiene` last, then full `tests/run_tests.gd` (note transient parse errors from the
   Frontier/Wave2 model agent's `building_*models*` files — retry if they occur).

## F. Phase 2A status (before `skirmish_world.gd` enforcement lands)

Landed in 2A (all independent of `skirmish_world.gd`; `skirmish_world.gd` itself NOT yet edited —
phase 2B applies section A once Agent V is done):

- `scripts/ai/skirmish_ai_controller.gd`: prerequisite resolver applied to `_try_start_building`,
  `_next_planned_building_id`, `_pending_building_id`; plan banking for first incomplete entry;
  nation-unique anchor + age-required building + field resolution; `_dock_rush_active` naval
  milestone prerequisite rush. Lead's `BUILD_PLAN` swap (resource_camp first) kept.
- `scripts/presentation/skirmish/skirmish_build_placer.gd`: `_describe_failure` emits
  `"Requires X."` via `get_placement_error_message` / `get_missing_prerequisites` when available,
  with definition/HUD-name fallback.
- `tests/fixtures/building_prerequisite_fixture.gd`: shared `ensure_prerequisites` /
  `ensure_building` / `placement_matches` helper.
- Existing test setups updated (fixture + `placement_matches`, green before AND after enforcement):
  `test_skirmish_world`, `test_nation_world`, `test_skirmish_ages`, `test_skirmish_technology`,
  `test_roster_expansion`, `test_roster_wave2`, `test_skirmish_field`, `test_harvest_world`
  (no build calls; verified), `test_skirmish_naval`, `test_ship_expansion`,
  `test_resource_variety`, `test_priest_conversion_world`, `test_building_progression`,
  `test_worker_tool_rig`, `test_battlefield_visuals`, `test_battlefield_vfx`,
  `test_skirmish_animations`, `test_skirmish_match_animations` (no build calls).
- `test_skirmish_world` stale expectations updated for lead's BUILD_PLAN swap (opening resources
  20 wood/100 stone after Resource Camp + 2 Workers; Barracks/drill checkpoint at 205 s).
- `test_skirmish_ages` castle test population caps now include the Resource Camp prerequisite's +5
  pop (27 → 32); Feudal stone-wall placement test spawns a completed Wooden Wall first.
- `test_nation_world` spawns the Dawnspire Sanctum prerequisite before probing free spots.
- New `tests/integration/test_building_prerequisites_world.gd` (8 tests) covers section D; it
  requires the section A world APIs and will only load once 2B applies the world patch.
- Verified in a throwaway copy with the section A patch applied (`/tmp/opencode/verify_proj`):
  new integration test 8/8; 20-suite targeted run (new test + every suite listed above +
  `test_building_prerequisites` + `test_integrated_command_menu`) = 168 tests, 0 failed. Remaining
  full-run failures in the snapshot were unrelated concurrent-agent/HUD-in-progress tests.
- Live repo pre-enforcement (world file untouched): affected suites 180 tests, 0 failed; content
  validator PASSED (0 errors, 7 warnings); `test_code_hygiene` 4/4 PASS (run last).
  `test_building_prerequisites_world.gd` is expected to fail until phase 2B applies section A.
- HUD-owned tests left for the HUD follow-up: `test_skirmish_hud_*`, `test_qa_hud_real_clicks`,
  `test_skirmish_match` (needs prerequisite setup for direct non-root placements such as Tavern).

## G. Phase 2B status — world enforcement landed (Agent B)

Section A is now live in `scripts/application/services/skirmish_world.gd`:

- Applied `docs/integration/building_prerequisites_world.patch`: 5 of 6 hunks applied cleanly;
  the `can_place_building` body hunk was adapted by hand to preserve Agent S's sheep guard
  (`node.is_alive() and not node.is_carried()`), and every non-gate rejection still carries
  `"missing_prerequisites": [] as Array[StringName]`. `request_build`, `_placement_error_message`,
  `get_placement_error_message`, `can_build_building`, `get_building_prerequisites`,
  `get_missing_prerequisites`, `has_building_prerequisites`, `get_building_role_summary` are live.
  `get_buildable_building_ids_for_player`, upgrade rules and `not_buildable` precedence unchanged.
  Sheep world code (`_tick_livestock`, carry/drop, gather/attack enforcement, visibility, etc.) untouched.
- `_spawn_building` now anchors at `BuildingGrounding.sample_anchor_y(map_definition, position,
  definition.footprint)` via `_building_anchor_y(definition, position)` (fallback
  `_ground_height_at(position.x, position.z)` when no map definition). Flat-ground behaviour is unchanged.
- `skirmish_build_placer.gd`: `_create_ghost` adds `BuildingGrounding.build_foundation(...)` as the
  first ghost child (skips fields/water/campfire via `is_supported`), retinted with the placer's
  translucent ghost material and shadows off. `update_preview` raises the ghost to the same
  `sample_anchor_y` anchor so preview and final placement agree on slopes.
- `skirmish_ai_controller.gd`: food-node selection skips live sheep owned by a player hostile to
  the AI (`_is_hostile_owned_live_sheep`, guarded `world.is_hostile` with `owner != AI_PLAYER_ID`
  fallback); neutral/own/allied live sheep and all carcasses stay valid. No aggressive carry AI added.
  The AI's existing task-discard check also treats a worker whose current target became a
  hostile-owned live sheep as assignable again.

Verification (Godot 4.8 headless, `--script /tmp/opencode/run_suite.gd`, after `--import`):

- `test_building_prerequisites_world.gd`: 8 tests, 0 failed.
- Batch 1 (`test_sheep_domestication_world`, `test_harvest_world`, `test_skirmish_world`,
  `test_auto_attack_world`, `test_fog_of_war_world`): 72 tests, 0 failed.
- Batch 2 (`test_skirmish_ages`, `test_nation_world`, `test_roster_expansion`, `test_roster_wave2`,
  `test_skirmish_field`, `test_skirmish_naval`, `test_ship_expansion`, `test_resource_variety`):
  64 tests, 0 failed.
- Batch 3 (`test_priest_conversion_world`, `test_building_progression`, `test_worker_tool_rig`,
  `test_battlefield_visuals`, `test_battlefield_vfx`, `test_skirmish_animations`,
  `test_integrated_command_menu`, `test_ai_profiles`, `test_duel_ai_controller`): 48 tests, 0 failed.
- Batch 4 (`test_skirmish_technology`, `test_skirmish_match_animations`, `test_building_grounding`,
  `test_building_entity_foundation`, `test_building_prerequisites_world`): 31 tests, 0 failed.
- `test_building_prerequisites` (unit): 9 tests, 0 failed (in earlier grounding batch).
- `test_skirmish_match.gd`: 23 tests, 0 failed (build ghost placement path green with foundation preview).
- Live throwaway checks: AI sheep filter (neutral/own/enemy/carcass) 14/14; ghost foundation +
  slope anchor agreement 13/13.
- `test_code_hygiene.gd` (run last): 4 tests, 0 failed.
- Content validator (`tools/run_content_validation.gd`): PASSED (0 errors, 7 warnings).

