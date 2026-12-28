# Tile Walls — `skirmish_world.gd` patch (waiting for HERO-RPG to release the file)

Status: **APPLIED** (follow-up pass after HERO-RPG committed `01f3f34`; all
four blocks below are now in `scripts/application/services/skirmish_world.gd`
plus doc-comment updates; final results are in `tile_walls.md`).

Everything outside `skirmish_world.gd` is already landed in this pass:
`BuildGrid` (walls/gates are 1×1 tile cells, `is_exempt` returns false),
`WallLinePlanner` (tile path, 64 cap, `normalize_tile_yaw`), wall/gate `.tres`
data (1.1×1.1 footprint, scaled stats), wall/gate/great-wall models (tile-cell
fit), `SkirmishBuildPlacer` (tile-path preview + contiguous prefix confirm),
`NetworkMatchInput` wall-line parts, and `SkirmishCommandCodec`
(`MAX_WALL_SEGMENTS = MAX_POSITIONS = 64` — safe to update, file was clean).

Because `BuildGrid.is_exempt()` now returns `false`, the existing
`can_place_building` snap branch already snaps every wall/gate to its tile
center; the patches below make wall-line placement **contiguous-prefix atomic**
and align yaws/caps/feedback with the tile contract.

The line numbers below refer to `skirmish_world.gd` at the start of this pass
(commit `cf9391a` + concurrent HERO-RPG edits); match on the quoted old text
rather than raw line numbers if the file shifted.

---

## Patch 1 — batch cap 64 (const near line 113)

Old:

```gdscript
## Maximum wall segments accepted in one request_build_wall_line batch.
const MAX_WALL_LINE_SEGMENTS: int = 24
```

New:

```gdscript
## Maximum tile wall segments accepted in one request_build_wall_line batch
## (matches WallLinePlanner.MAX_SEGMENTS and SkirmishCommandCodec.MAX_WALL_SEGMENTS).
const MAX_WALL_LINE_SEGMENTS: int = 64
```

---

## Patch 2 — `can_place_building` doc + explicit tile snap (lines ~3374-3396)

Behavior already snaps via `BuildGrid.snap_for_definition` now that
`BuildGrid.is_exempt` is always false; replace the comment/guard to make the
tile-cell contract explicit and robust:

Old:

```gdscript
## Side-effect-free placement validation on the AoE2 tile grid.
## Non-wall/gate buildings snap to whole [constant BuildGrid.TILE_SIZE] tiles
## before validation; walls/gates keep their exact position and may rotate via
## [param yaw]. Returns {ok, reason, missing_prerequisites, position, yaw};
## [code]position[/code]/[code]yaw[/code] are the authoritative snapped values.
```

New:

```gdscript
## Side-effect-free placement validation on the AoE2 tile grid.
## Every building snaps to whole [constant BuildGrid.TILE_SIZE] tiles before
## validation; walls/gates are 1x1 tile cells snapped to tile centers (1.1 m)
## and may still rotate via [param yaw] (line placement emits axis-aligned
## yaws only). Returns {ok, reason, missing_prerequisites, position, yaw};
## [code]position[/code]/[code]yaw[/code] are the authoritative snapped values.
```

Old:

```gdscript
	var snapped: Vector3 = position
	if not BuildGrid.is_exempt(definition):
		snapped = BuildGrid.snap_for_definition(definition, position)
```

New:

```gdscript
	var snapped: Vector3 = BuildGrid.snap_for_definition(definition, position)
```

---

## Patch 3 — `_resolve_wall_line_yaws` tile-axis yaws (lines ~3492-3527)

Explicit client yaws are rounded to a right angle for tile cells; fallback
yaws follow the snapped tile step (0 or 90°, folded to 0 for the square cell).

Old:

```gdscript
## Per-segment wall yaws for a line batch: explicit [param yaws] entries win;
## otherwise each segment aligns with its neighbouring position (previous ->
## current when available, else current -> next), defaulting to 0.
func _resolve_wall_line_yaws(
	definition: BuildingDefinition, positions: Array[Vector3], yaws: Array
) -> Array[float]:
	if definition != null and not definition.blocks_movement:
		return []
	var resolved: Array[float] = []
	for index: int in range(positions.size()):
		var yaw_value: float = 0.0
		if index < yaws.size():
			var raw_yaw: Variant = yaws[index]
			if raw_yaw is float or raw_yaw is int:
				yaw_value = float(raw_yaw)
				resolved.append(WallLinePlanner.normalize_wall_yaw(yaw_value))
				continue
		var position: Vector3 = positions[index]
		var has_direction: bool = false
		if index > 0:
			var prev: Vector3 = positions[index - 1]
			if Vector2(position.x - prev.x, position.z - prev.z).length_squared() > 0.0001:
				yaw_value = WallLinePlanner.get_line_yaw(prev, position)
				has_direction = true
		if not has_direction and index + 1 < positions.size():
			var next: Vector3 = positions[index + 1]
			if Vector2(next.x - position.x, next.z - position.z).length_squared() > 0.0001:
				yaw_value = WallLinePlanner.get_line_yaw(position, next)
		resolved.append(WallLinePlanner.normalize_wall_yaw(yaw_value))
	return resolved
```

New:

```gdscript
## Per-segment wall yaws for a tile line batch: explicit [param yaws] entries
## win but are rounded to a right angle (tile cells never rotate diagonally);
## otherwise each segment follows its snapped tile step (previous -> current
## when available, else current -> next). Square 1x1 cells fold 90° to 0°.
func _resolve_wall_line_yaws(
	definition: BuildingDefinition, positions: Array[Vector3], yaws: Array
) -> Array[float]:
	if definition != null and not definition.blocks_movement:
		return []
	var resolved: Array[float] = []
	for index: int in range(positions.size()):
		if index < yaws.size():
			var raw_yaw: Variant = yaws[index]
			if raw_yaw is float or raw_yaw is int:
				var axis_yaw: float = WallLinePlanner.normalize_tile_yaw(float(raw_yaw))
				resolved.append(WallLinePlanner.normalize_wall_yaw(axis_yaw))
				continue
		var position: Vector3 = positions[index]
		var tile_yaw: float = 0.0
		var has_direction: bool = false
		if index > 0:
			var prev: Vector3 = positions[index - 1]
			if Vector2(position.x - prev.x, position.z - prev.z).length_squared() > 0.0001:
				tile_yaw = WallLinePlanner.get_tile_step_yaw(
					BuildGrid.get_tile_at(prev), BuildGrid.get_tile_at(position)
				)
				has_direction = true
		if not has_direction and index + 1 < positions.size():
			var next: Vector3 = positions[index + 1]
			if Vector2(next.x - position.x, next.z - position.z).length_squared() > 0.0001:
				tile_yaw = WallLinePlanner.get_tile_step_yaw(
					BuildGrid.get_tile_at(position), BuildGrid.get_tile_at(next)
				)
		resolved.append(WallLinePlanner.normalize_wall_yaw(tile_yaw))
	return resolved
```

---

## Patch 4 — `request_build_wall_line`: contiguous-prefix atomic tile placement (lines ~3529-3665)

Contract change: **never skip an interior cell**. Cells are snapped to tile
centers first; placement walks the requested order and stops at the first
invalid cell (blocked / duplicate / out-of-bounds / non-adjacent / missing
resource), spawning only the contiguous prefix that started at index 0. If the
first cell is invalid the whole line is rejected (0 placed, `ok = false`).
Duplicate/occupied cell stops the chain instead of skipping. Spawn uses the
validated snapped position/yaw. Feedback reports the exact placed tile count.

Old:

```gdscript
## Places a chained line of wall construction sites (Age-of-Empires-style
## drag). Each center is validated and paid for individually: blocked or
## out-of-bounds segments are skipped and the batch stops when resources run
## out. Selected workers are assigned round-robin and keep building their share
## of the line as each segment completes. Optional [param yaws] align each
## segment (folded 0-90 degrees); otherwise yaw follows the drag direction.
## Returns {"ok", "reason", "placed", "placed_count", "skipped", "spent"}.
```

New:

```gdscript
## Places a chained line of tile wall construction sites (1x1 tile cells).
## Every requested center snaps to its 1.1 m tile cell first; cells are then
## validated/paid in order and placement stops at the FIRST invalid cell
## (blocked, duplicate/occupied, out-of-bounds, non-adjacent or insufficient
## resources). Only a contiguous prefix starting at index 0 is placed, so a
## wall line never has interior holes; an invalid first cell rejects the whole
## batch. Selected workers start on the first sites and keep building their
## share of the line via _wall_chain_queues as each segment completes.
## Returns {"ok", "reason", "placed", "placed_count", "skipped", "spent"}.
```

Replace the body from `var inventory: ResourceInventory = ...` through the
final `return result` (keep the preceding validation/early-return code and the
worker queue block intact; the full replacement of the placement core is):

Old:

```gdscript
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	var cost: Dictionary = definition.get_cost()
	var placed_sites: Array[BuildingEntity] = []
	var spent: Dictionary = {}
	var skipped: int = 0
	var last_reason: StringName = &"blocked"
	var stopped_for_resources: bool = false
	var limit: int = mini(positions.size(), MAX_WALL_LINE_SEGMENTS)
	# Default orientation follows each segment's local drag direction (prev ->
	# current, or current -> next for the first anchor) so chained walls stay
	# flush (2 m edge along the line) for every drag angle 0-90 degrees without
	# letting a stray out-of-bounds tail rotate the whole line.
	var resolved_yaws: Array[float] = _resolve_wall_line_yaws(definition, positions, yaws)
	for index: int in range(limit):
		var position: Vector3 = positions[index]
		var segment_yaw: float = resolved_yaws[index] if index < resolved_yaws.size() else 0.0
		var validation: Dictionary = can_place_building(player_id, building_id, position, true, segment_yaw)
		if not bool(validation["ok"]):
			last_reason = StringName(validation.get("reason", &"blocked"))
			if last_reason == &"not_enough_resources":
				stopped_for_resources = true
				break
			skipped += 1
			continue
		if inventory == null or not inventory.spend_cost(cost):
			last_reason = &"not_enough_resources"
			stopped_for_resources = true
			break
		var building: BuildingEntity = _spawn_building(
			player_id, building_id, position, false, float(validation.get("yaw", segment_yaw))
		)
		if building == null:
			inventory.refund_cost(cost)
			last_reason = &"unknown_building"
			skipped += 1
			continue
		for worker: SkirmishUnitEntity in workers:
			_clear_auto_attack(worker.entity_id)
			_drop_carried_sheep(worker)
		if placed_sites.size() < workers.size():
			var builder: SkirmishUnitEntity = workers[placed_sites.size() % workers.size()]
			_worker_service.assign_build(builder, building)
		placed_sites.append(building)
		_accumulate_spent_cost(spent, cost)
	result["placed"] = placed_sites
	result["placed_count"] = placed_sites.size()
	result["skipped"] = skipped + maxi(positions.size() - limit, 0)
	result["spent"] = spent
	if placed_sites.is_empty():
		result.reason = last_reason
		var failure: String = _placement_error_message(last_reason, building_id, [] as Array[StringName])
		if last_reason == &"blocked":
			failure = SkirmishHudFormat.describe_reason(&"blocked")
		_emit_feedback(player_id, failure, true)
		return result
	for worker_index: int in range(workers.size()):
		var worker: SkirmishUnitEntity = workers[worker_index]
		var queue: Array[int] = []
		var cursor: int = worker_index
		while cursor < placed_sites.size():
			queue.append(placed_sites[cursor].entity_id)
			cursor += workers.size()
		if queue.size() > 1:
			_wall_chain_queues[worker.entity_id] = queue
		else:
			_wall_chain_queues.erase(worker.entity_id)
	var summary: String = "Wall line placed: %d segment%s" % [
		placed_sites.size(), "" if placed_sites.size() == 1 else "s",
	]
	if skipped > 0:
		summary += " (%d skipped)" % skipped
	if stopped_for_resources:
		summary += " — out of resources"
	_emit_feedback(player_id, summary + ".", false)
	result["ok"] = true
	result["reason"] = &"ok"
	return result
```

New:

```gdscript
	var inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
	var cost: Dictionary = definition.get_cost()
	var placed_sites: Array[BuildingEntity] = []
	var spent: Dictionary = {}
	var last_reason: StringName = &"blocked"
	var stopped_for_resources: bool = false
	var limit: int = mini(positions.size(), MAX_WALL_LINE_SEGMENTS)
	# Snap every requested center to its 1x1 tile cell first (the same lattice
	# the client planner and can_place_building use).
	var snapped_positions: Array[Vector3] = []
	for raw_position: Vector3 in positions:
		snapped_positions.append(BuildGrid.snap_for_definition(definition, raw_position))
	var resolved_yaws: Array[float] = _resolve_wall_line_yaws(definition, snapped_positions, yaws)
	for index: int in range(limit):
		var position: Vector3 = snapped_positions[index]
		if index > 0:
			var prev_cell: Vector2i = BuildGrid.get_tile_at(snapped_positions[index - 1])
			var cell: Vector2i = BuildGrid.get_tile_at(position)
			if not WallLinePlanner.are_cells_edge_adjacent(prev_cell, cell):
				last_reason = &"not_contiguous"
				break
		var segment_yaw: float = resolved_yaws[index] if index < resolved_yaws.size() else 0.0
		var validation: Dictionary = can_place_building(player_id, building_id, position, true, segment_yaw)
		if not bool(validation["ok"]):
			last_reason = StringName(validation.get("reason", &"blocked"))
			if last_reason == &"not_enough_resources":
				stopped_for_resources = true
			break
		if inventory == null or not inventory.spend_cost(cost):
			last_reason = &"not_enough_resources"
			stopped_for_resources = true
			break
		var placed_position: Vector3 = validation.get("position", position) as Vector3
		var building: BuildingEntity = _spawn_building(
			player_id, building_id, placed_position, false, float(validation.get("yaw", segment_yaw))
		)
		if building == null:
			inventory.refund_cost(cost)
			last_reason = &"unknown_building"
			break
		for worker: SkirmishUnitEntity in workers:
			_clear_auto_attack(worker.entity_id)
			_drop_carried_sheep(worker)
		if placed_sites.size() < workers.size():
			var builder: SkirmishUnitEntity = workers[placed_sites.size() % workers.size()]
			_worker_service.assign_build(builder, building)
		placed_sites.append(building)
		_accumulate_spent_cost(spent, cost)
	result["placed"] = placed_sites
	result["placed_count"] = placed_sites.size()
	result["skipped"] = positions.size() - placed_sites.size()
	result["spent"] = spent
	if placed_sites.is_empty():
		result.reason = last_reason
		var failure: String = _placement_error_message(last_reason, building_id, [] as Array[StringName])
		if last_reason == &"blocked":
			failure = SkirmishHudFormat.describe_reason(&"blocked")
		_emit_feedback(player_id, failure, true)
		return result
	for worker_index: int in range(workers.size()):
		var worker: SkirmishUnitEntity = workers[worker_index]
		var queue: Array[int] = []
		var cursor: int = worker_index
		while cursor < placed_sites.size():
			queue.append(placed_sites[cursor].entity_id)
			cursor += workers.size()
		if queue.size() > 1:
			_wall_chain_queues[worker.entity_id] = queue
		else:
			_wall_chain_queues.erase(worker.entity_id)
	var summary: String = "Wall line placed: %d segment%s" % [
		placed_sites.size(), "" if placed_sites.size() == 1 else "s",
	]
	var not_placed: int = positions.size() - placed_sites.size()
	if not_placed > 0:
		summary += " (%d not placed)" % not_placed
	if stopped_for_resources:
		summary += " — out of resources"
	_emit_feedback(player_id, summary + ".", false)
	result["ok"] = true
	result["reason"] = &"ok"
	return result
```

Note: if the first cell is blocked/occupied, `placed_sites` is empty,
`reason` is `blocked`/`out_of_bounds`/etc. and feedback shows the normal
failure text; if a mid-line cell is blocked the prefix before it stays placed
and `ok = true` with `skipped = positions.size() - placed_count`.

---

## Behavior check after applying

- **Snapping**: every `can_place_building`/`request_build` wall/gate result now
  returns the tile-center `position` (1.1 m lattice, quarter offset 0.55) and
  an allowed yaw; existing `request_build` already spawns `validation.position`.
- **Seamless adjacency**: wall-vs-wall placement keeps `gap = -WALL_JOIN_TOLERANCE`
  (`-0.05`); two adjacent tile centers are `1.1 m` apart, each half-extent is
  `0.55 m`, so the SAT overlap is 0 and they join exactly (overlap check only
  flags separation `< 1.05`). Diagonal corner cells are allowed (they only
  touch at a corner), but a 4-connected line never relies on corner contact.
- **Duplicate/occupied cell**: same-cell center → SAT overlap → `blocked` →
  line stops before it (no skip). Single wall duplicate also rejected.
- **Gate / upgrade**:
  - wall→gate upgrade keeps entity id/position/yaw (tile center) and resets
    gate state closed; gate tile is 1.1×1.1 with `footprint = Vector2(1.1, 1.1)`.
  - open gate removes the 1.1 m tile from the wall blocker cache; the free
    corridor is 1.1 m wide vs unit body diameter `2 * 0.38 = 0.76 m`, so
    standard units pass. Closed/opening/closing tile blocks like a wall.
  - gate trigger radii scaled to 1.8 / 2.0 / 2.2 / 2.4 m (wood/stone/
    reinforced/great); entry/exit tests use `definition.gate_trigger_radius`.
  - multi-option upgrades (`watchtower`/`guard_tower`/`grand_bastion`) are
    unchanged; conversion keeps tile-center position.
- **Collision / push-out**: wall/gate OBB now uses 1.1 m half-extents (0.55);
  push-out on completion still picks the nearest free edge and avoids adjacent
  tile walls. Existing hardcoded 2 m collision/push tests were updated to 1.1 m
  in this pass.
- **No codec patch needed**: `SkirmishCommandCodec.MAX_WALL_SEGMENTS` and
  `MAX_POSITIONS` were raised from 24 to 64 in this pass (file was clean);
  `NetworkMatchIntents.build_wall_line` needs no schema change. The executor
  already forwards `positions`/`yaws` to `request_build_wall_line`.

## Tests to run after applying this patch

```bash
SUITES="res://tests/integration/test_tile_wall_seamless_world.gd,res://tests/integration/test_wall_line_building.gd,res://tests/integration/test_wall_gate.gd,res://tests/integration/test_wall_rotation.gd,res://tests/integration/test_wall_siege_only.gd,res://tests/integration/test_buildings_block_units_world.gd,res://tests/integration/test_building_collision_world.gd,res://tests/integration/test_wall_line_match.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```
