# Sheep Domestication & Carrying — Phase 1 Landing + Phase 2 Notes

> **Model update (2026-12-28):** the shipped `resource.sheep` model is now a
> **single ewe with no lamb** (`Lamb`/`LambBody` removed from
> `SheepModelBuilder`; ewe centered at the origin). `SheepAnimator` requires
> only the eight ewe pivots; lamb channels remain zero/optional for legacy
> fixtures. Historical lamb notes below describe the earlier model.

Contract: `docs/SHEEP_DOMESTICATION_AND_CARRY_CONTRACT.md`.
Phase 1 (this branch state) lands the sheep model, animation, pure rules, entity
hooks and controller tracking. Phase 2 (world ownership/carry, input, AI, HUD)
is queued behind `skirmish_world.gd` and must apply the notes below.

## 1. Phase 1 landed surface

New files:

- `scripts/domain/economy/livestock_rules.gd` (`class_name LivestockRules`) —
  pure stateless rules: `choose_owner`, `can_carry`, `can_slaughter_gather`,
  `get_drop_position`, `get_carry_visual_offset`, `get_carry_speed_multiplier`
  and the contract constants (`CLAIM_RADIUS`, `CLAIM_HYSTERESIS`,
  `OWNERSHIP_TICK_INTERVAL`, `CARRY_SPEED_MULTIPLIER`,
  `CARRY_PICKUP_DISTANCE`, `CARRY_DROP_DISTANCE`,
  `CARRY_DROP_ARRIVAL_DISTANCE`).
- `scripts/presentation/content/sheep_model_builder.gd`
  (`class_name SheepModelBuilder`) — `build_sheep()` (single ewe, named ewe pivots; no lamb)
  and `build_carcass()` (static rest-pose carcass). `frontier_structure_factory.gd::_build_sheep()`
  now just delegates to `SheepModelBuilder.build_sheep()`.
- `scripts/presentation/animation/sheep_animator.gd`
  (`class_name SheepAnimator`) — deterministic procedural animator: `bind`,
  `advance(delta, mode, moving, speed_ratio)`, `get_mode`,
  `get_pivot_snapshot`, `is_bound`, `reset_pose`, `unbind`,
  `REQUIRED_PIVOTS`. Modes: `graze`, `walk`, `alert`, `carried`, `carcass`
  (unknown → rest pose).
- `scenes/bootstrap/sheep_review.tscn` + `scripts/presentation/content/sheep_review.gd`
  — 5-pose review showroom (`--pose=graze|look|walk|carried|carcass`,
  `--view=three_quarter|front|side|top`, `--az=`, `--pitch=`, `--no_labels`).
- Tests: `tests/unit/test_livestock_rules.gd`,
  `tests/unit/test_sheep_animator.gd`,
  `tests/integration/test_sheep_presentation.gd`.

Additive hooks on existing files (no gameplay rules changed in phase 1):

- `ResourceNodeEntity`
  - Signals: `owner_changed(node, previous_owner, new_owner)`,
    `visual_rebuilt(node)` (also emitted when a neutral tint clear rebuilds
    the model).
  - API: `get_owner_player_id()`, `set_owner_player_id(player_id)`,
    `set_owner_color(color)`, `clear_owner_color()`, `set_carried_by(carrier)`,
    `clear_carried_by()`, `is_carried()`, `get_carrier()`,
    `get_carrier_entity_id()`, `was_moving_this_tick()`,
    `set_moving_this_tick(moving)`, `get_behavior_mode()`.
  - `set_owner_player_id(player_id > 0)` tints `team_blue`/`team_blue_light`
    accents and adds the owner ground disc through `TeamColorApplier`;
    `player_id == 0` rebuilds the model to restore shared palette materials and
    drop the disc. `set_owner_color` accepts an explicit color (e.g. team
    color from a player registry).
  - Carried live sheep: `is_selectable()` false, selection ring hidden,
    `_visual_root.position = LivestockRules.get_carry_visual_offset()`, owner
    ground marker hidden, no wander, `_enter_carcass()` releases the carrier.
    Stale (freed) carriers are pruned at the next `advance_behavior` and
    visuals reset.
  - `_rebuild_model()` now also builds `SheepModelBuilder.build_carcass()`
    when a sheep reaches `STAGE_CARCASS` (the existing model key stays
    `resource.sheep_carcass` and is still unknown to `PlaceholderModelFactory`).
  - Existing `set_home_position(pos)` already resets `_home_ready`, wander
    target and `_has_wander_target`; phase 2 calls it on drop.
- `SkirmishUnitEntity`
  - `TASK_CARRY = &"carry"`, `order_carry_sheep(sheep_id)`,
    `set_carried_sheep_id(id)`, `clear_carried_sheep()`,
    `get_carried_sheep_id()`, `is_carrying_sheep()`.
  - `order_stop()` clears only the task (carried id stays for the world to
    drop); `order_move()` keeps the carried id; `set_owner_player_id()` clears
    carried cargo + sheep id and stops.
  - `get_move_speed()` multiplies by `LivestockRules.get_carry_speed_multiplier()`
    while `is_carrying_sheep()`.
- `SkirmishAnimationController`
  - Keeps unit/building tracking untouched (`_tracked`,
    `get_tracked_count()`, `get_tracked_ids()`, `get_animator_for()`).
  - Separate `_animals` dictionary populated by scanning
    `world.get_selectables()` (plus `world.get_resource_nodes()` when present)
    for `get_entity_kind() == &"resource_node"` and
    `get_resource_kind() == &"sheep"`. Records persist while the node is valid
    even if it leaves those lists (carried sheep); they retire on
    `entity_removed` or when the node is freed / no longer a sheep.
  - `get_sheep_animator_for(entity_id) -> SheepAnimator`,
    `get_tracked_animal_count() -> int`. On `visual_rebuilt` the animator is
    re-bound; when the carcass model replaces the ewe model `bind()` fails and
    the animator reports `is_bound() == false` (static pose, skipped by
    `advance`).
  - `advance(delta)` feeds `node.get_behavior_mode()` into
    `SheepAnimator.advance`; a visibility provider that hides the sheep skips
    advancing but keeps the record.

## 2. Phase 2 — `skirmish_world.gd` patch notes

Owner: Agent S phase 2 (after Agent B 2b reports, before Agent M phase 2).
Never trust a client payload for ownership/carry outcomes; all of the below is
server-side.

### 2.1 World signals and public helpers

```gdscript
signal livestock_owner_changed(sheep_id: int, previous_owner: int, new_owner: int)

var _livestock_tick_accum: float = 0.0

func get_livestock_owner(sheep_entity_id: int) -> int:
	var node: ResourceNodeEntity = get_resource_node_by_id(sheep_entity_id)
	return node.get_owner_player_id() if node != null else 0

func is_sheep_carried(sheep_entity_id: int) -> bool:
	var node: ResourceNodeEntity = get_resource_node_by_id(sheep_entity_id)
	return node != null and node.is_carried()

func get_carrying_worker_id(sheep_entity_id: int) -> int:
	var node: ResourceNodeEntity = get_resource_node_by_id(sheep_entity_id)
	return node.get_carrier_entity_id() if node != null else 0

func get_owned_sheep_ids(player_id: int) -> Array[int]:
	var result: Array[int] = []
	for node: ResourceNodeEntity in _resource_nodes.values(): # adapt to container name
		if node.resource_kind == &"sheep" and node.get_owner_player_id() == player_id:
			result.append(node.entity_id)
	return result
```

Keep `get_selectables()` unchanged: carried sheep already return
`is_selectable() == false`. `get_resource_nodes()` must skip carried sheep
(phase 2):

```gdscript
if entity is ResourceNodeEntity:
	var node: ResourceNodeEntity = entity as ResourceNodeEntity
	if node.is_alive() and not node.is_carried():
		result.append(node)
```

Discovery note: the animation controller scans `get_selectables()` and
`get_resource_nodes()` for sheep and keeps existing records while carried, but
a sheep that is already carried before the controller is configured can only
be discovered if some list still exposes it. Phase 2 may add an optional
`get_all_resource_nodes()` (or have the controller constructed before carry
starts, which is the normal match flow).

### 2.2 Ownership tick (server authoritative, every 0.5 s)

Call at the end of `_tick_resource_nodes` (or from `_tick_units`) with the
accumulator:

```gdscript
func _tick_livestock(delta: float, nodes: Array, units: Array) -> void:
	_livestock_tick_accum += delta
	if _livestock_tick_accum < LivestockRules.OWNERSHIP_TICK_INTERVAL:
		return
	_livestock_tick_accum = 0.0
	var player_ids: Array[int] = _active_player_ids()
	for raw_node: Variant in nodes:
		if not (raw_node is ResourceNodeEntity):
			continue
		var sheep: ResourceNodeEntity = raw_node as ResourceNodeEntity
		if sheep.resource_kind != &"sheep" or sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE:
			continue
		if sheep.is_carried():
			# Carried sheep stay with the carrier's player (ally owners allowed).
			var carrier_unit: SkirmishUnitEntity = get_unit_by_id(sheep.get_carrier_entity_id())
			if carrier_unit != null:
				_apply_livestock_owner(sheep, carrier_unit.owner_player_id)
			continue
		var distances: Dictionary = {}
		for player_id: int in player_ids:
			var nearest: float = _nearest_owned_entity_distance(player_id, sheep.global_position, sheep.entity_id)
			if nearest >= 0.0:
				distances[player_id] = nearest
		var chosen: int = LivestockRules.choose_owner(sheep.get_owner_player_id(), distances)
		if chosen != sheep.get_owner_player_id():
			_apply_livestock_owner(sheep, chosen)

func _apply_livestock_owner(sheep: ResourceNodeEntity, new_owner: int) -> void:
	var previous: int = sheep.get_owner_player_id()
	if previous == new_owner:
		return
	sheep.set_owner_player_id(new_owner)
	livestock_owner_changed.emit(sheep.entity_id, previous, new_owner)
	# Optional feedback to the newly claiming human player, e.g.
	# "Your nation claims a sheep." / "A sheep was claimed by Player %d."
```

`_nearest_owned_entity_distance(player_id, position, sheep_id)` iterates that
player's alive buildings (incl. campfire) and alive units (naval optional),
skipping carried sheep and the sheep itself, and returns the minimum planar
distance (`Vector2(a.x - b.x, a.z - b.z).length()`); return `-1.0` when the
player owns nothing alive. Reuse the hostility/active-player helpers from
Agent M (`is_hostile(owner_a, owner_b)`, `_active_player_ids()`); if they have
not landed yet, guard with `has_method` and fall back to
`sort()`ed `_economies.keys()` and `owner_a != owner_b`.

Newly spawned sheep start at `owner_player_id == 0`; the first ownership tick
claims them. Legacy two-player tests that gather a sheep near their own camp
stay valid because the nearest camp is their own player.

### 2.3 Carry requests and tasks

```gdscript
func request_carry_sheep(player_id: int, worker_ids: Array[int], sheep_entity_id: int) -> bool:
	if _match_phase != ...: # reuse request_gather's match-phase guard
		return false
	var sheep: ResourceNodeEntity = get_resource_node_by_id(sheep_entity_id)
	if sheep == null or sheep.resource_kind != &"sheep" or sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE:
		return false
	if sheep.is_carried():
		return false
	var owner_id: int = sheep.get_owner_player_id()
	var friendly: bool = owner_id == 0 or not is_hostile(player_id, owner_id)
	var eligible: Array[SkirmishUnitEntity] = []
	for worker: SkirmishUnitEntity in _collect_owned_units(player_id, worker_ids):
		if not worker.is_worker():
			continue
		var verdict: Dictionary = LivestockRules.can_carry(
			player_id, owner_id, worker.is_worker(), worker.is_naval(),
			worker.is_carrying_sheep(), worker.is_alive(), friendly
		)
		if bool(verdict["ok"]):
			eligible.append(worker)
	if eligible.is_empty():
		if not friendly:
			_show_feedback(player_id, "That sheep belongs to another nation.") # reuse request_* feedback helper
		return false
	if _is_sheep_already_targeted_for_carry(sheep_entity_id):
		return false
	var chosen: SkirmishUnitEntity = _nearest_worker_to(eligible, sheep.global_position)
	if chosen.is_carrying_sheep():
		_drop_carried_sheep(chosen)
	_cancel_auto_attack(chosen) # same hook request_move/request_gather use
	chosen.order_carry_sheep(sheep.entity_id)
	return true
```

In `_tick_units`, handle `SkirmishUnitEntity.TASK_CARRY` **before**
`_tick_worker_service.tick_worker(unit, delta)`:

```gdscript
if unit.get_worker_task() == SkirmishUnitEntity.TASK_CARRY:
	_tick_carry_task(unit, delta)
	# Note: _tick_carry_task calls unit.order_stop() on pickup, so the worker
	# becomes idle while carrying; carried sync happens in _tick_livestock.
else:
	_worker_service.tick_worker(unit, delta)
```

```gdscript
func _tick_carry_task(unit: SkirmishUnitEntity, delta: float) -> void:
	if not unit.is_alive() or unit.is_carrying_sheep():
		unit.order_stop()
		return
	var target_id: int = unit.get_task_target_id()
	var sheep: ResourceNodeEntity = get_resource_node_by_id(target_id)
	if sheep == null or sheep.resource_kind != &"sheep" \
			or sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE or sheep.is_carried():
		unit.order_stop()
		return
	var arrived: bool = unit.advance_towards(sheep.global_position, LivestockRules.CARRY_PICKUP_DISTANCE, delta)
	if _is_blocked_by_water_or_bounds(unit.global_position): # reuse move validation
		unit.order_stop()
		return
	if not arrived and unit.global_position.distance_to(sheep.global_position) > LivestockRules.CARRY_PICKUP_DISTANCE:
		return
	# Pickup: link both sides, claim neutral/friendly sheep, stop the task.
	var owner_id: int = sheep.get_owner_player_id()
	sheep.set_carried_by(unit)
	unit.set_carried_sheep_id(sheep.entity_id)
	unit.order_stop()
	if owner_id == 0 or not is_hostile(unit.owner_player_id, owner_id):
		_apply_livestock_owner(sheep, unit.owner_player_id)
	_sync_carried_sheep(sheep, unit)
```

`_sync_carried_sheep(sheep, carrier)` (called from `_tick_livestock` for every
carried sheep, not only on pickup):

```gdscript
sheep.global_position = carrier.global_position
sheep.rotation.y = carrier.rotation.y
sheep.set_moving_this_tick(carrier.is_moving())
```

If the carrier is invalid, dead or no longer reports `is_carrying_sheep()` with
this sheep id, call `_drop_carried_sheep(carrier, sheep)` at the carrier's last
position (or simply `sheep.clear_carried_by()` + `set_home_position`).

```gdscript
func _drop_carried_sheep(unit: SkirmishUnitEntity) -> ResourceNodeEntity:
	if unit == null or not is_instance_valid(unit):
		return null
	var sheep: ResourceNodeEntity = get_resource_node_by_id(unit.get_carried_sheep_id())
	unit.clear_carried_sheep()
	if sheep == null:
		return null
	var drop_pos: Vector3 = LivestockRules.get_drop_position(
		unit.global_position, unit.global_rotation.y, LivestockRules.CARRY_DROP_DISTANCE
	)
	drop_pos.y = _ground_height_at(drop_pos.x, drop_pos.z)
	if not _is_within_playable_bounds(drop_pos) or not _is_resource_position_dry(drop_pos.x, drop_pos.z):
		drop_pos = unit.global_position
	sheep.global_position = drop_pos
	sheep.clear_carried_by()
	sheep.set_home_position(drop_pos)
	var owner_id: int = sheep.get_owner_player_id()
	if owner_id == 0 or is_hostile(unit.owner_player_id, owner_id):
		_apply_livestock_owner(sheep, unit.owner_player_id)
	return sheep
```

Call `_drop_carried_sheep(unit)` on:
- `_tick_move_task` arrival when `unit.is_carrying_sheep()` (worker walking a
  `request_move` order while carrying);
- `request_stop`, `request_gather`, `request_assign_build`,
  `request_carry_sheep` (new carry target) and any other re-tasking path for a
  carrying worker;
- `_on_unit_died`, conversion start / `handle_game_killed`, and guarded match
  end cleanup. `set_owner_player_id()` on the unit already clears its carried
  id, so always drop the sheep first.

### 2.4 Ownership enforcement on gather / attack

- `request_gather` on a live sheep: if `node.get_owner_player_id() != 0` and
  `is_hostile(player_id, node.get_owner_player_id())`, send feedback
  `"That sheep belongs to another nation."` and return `false` (use
  `LivestockRules.can_slaughter_gather(player_id, owner, friendly)`). Carcass
  (`STAGE_CARCASS`) and neutral/own/allied live sheep keep working as today.
- `request_attack` and auto-attack target acquisition: live owned sheep are
  only valid targets for hostile players (`owner != 0` and
  `is_hostile(attacker_player_id, owner)`); own/allied live sheep are not
  attack targets. Carcasses remain freely attackable/gatherable as today.
- Worker boar/self-defence paths (`ResourceNodeEntity._pick_boar_target`,
  `_is_harvesting_this`) need no change: `TASK_CARRY` is not treated as
  harvesting.
- `SkirmishWorkerService.tick_worker` ignores `TASK_CARRY` (no case matches),
  so no edit is needed there.

### 2.5 Existing tests affected in phase 2

- `tests/integration/test_battlefield_visuals.gd` (around lines 263–274)
  asserts every resource node has no team marker / banner / tinted meshes in a
  default world. Phase 1 keeps that green (all sheep stay neutral), but phase 2
  ownership will tint sheep near each camp and add an owner ground disc. Update
  the test to either exclude sheep nodes or assert the expected sheep owner
  tint for the nearest player.
- `test_harvest_world`, `test_skirmish_world`, `test_resource_variety`,
  `test_skirmish_match`, `test_skirmish_ai*`: sheep near a player's camp become
  owned by that player on the first ownership tick. Same-player gather/slaughter
  still succeeds; hostile-gather tests must expect rejection; carried sheep are
  absent from `get_resource_nodes()` and `get_selectables()`. AI food picking
  must skip live hostile-owned sheep.
- `test_skirmish_animations` / `test_skirmish_match_animations`: animal records
  are separate from `_tracked`, so `get_tracked_count()`/`get_tracked_ids()`
  stay identical. `test_sheep_presentation.gd` covers the sheep side.

## 3. Phase 2 — input controller + project.godot

`skirmish_input_controller.gd` (free file in phase 2):

- Right-click on a live sheep with selected own workers:
  - if `Input.is_action_pressed("force_gather")` → `world.request_gather(workers, sheep)` (butcher);
  - otherwise, when the world exposes `request_carry_sheep` → `world.request_carry_sheep(workers, sheep)`.
- Carcass / non-sheep resource nodes → `request_gather` as today.
- Right-click ground with a carrying worker already goes through `request_move`;
  the world drops the sheep on arrival.

`project.godot` (phase 2 only): add input action `force_gather` (default Ctrl,
keyboard physical `KEY_CTRL`) next to the other selection modifiers. Do not add
it in phase 1.

## 4. Phase 2 — AI notes (`skirmish_ai_controller.gd`)

- When picking food sheep, skip live sheep where
  `node.get_owner_player_id() != 0` and the owner is hostile to the AI player
  (gather only neutral / own / allied live sheep; carcasses always allowed).
- Never choose live owned sheep as attack targets (auto-attack rules in the
  world also enforce this).
- Optional (behind the existing food-need check, no extra spam): if an idle
  worker is free and a neutral sheep is within 14 m of the camp, call
  `request_carry_sheep` to haul it toward the camp (it becomes owned and can be
  slaughtered safely there).

## 5. Phase 2 — HUD notes (Agent U / HUD owner)

- Selection card for sheep (`skirmish_match.gd` / `skirmish_hud*.gd`):
  - title/status: `"Sheep · Owner: <nation or player name or Wild>"`
    (`owner_player_id == 0` → `Wild`; use `world.get_livestock_owner(id)` or
    `node.get_owner_player_id()`).
  - hint line: `"Right-click with a worker to carry · Ctrl+right-click to butcher"`.
  - no new CommandMenu page is required.
- `skirmish_hud_format.gd::format_worker_status` currently falls through to
  `String(task).capitalize()` for unknown tasks, so `TASK_CARRY` renders as
  `"Carry"`. Phase 2 HUD update:
  - add `&"carry": return "Carrying sheep"` (or `"Fetching sheep"` while
    approaching) in the `match task:` block;
  - while a worker is actually carrying a sheep, `unit.get_task()` is
    `TASK_IDLE` by contract (`order_stop()` on pickup), so the caller in
    `skirmish_match.gd` (around line 1709) should pass `&"carry"` when
    `unit.is_carrying_sheep()` is true so the selection card shows
    `"Carrying sheep"` instead of `"Idle"`.
- Optional presentation: `WorkerToolRig` resolves `task == &"carry"` to the
  idle/specialization tool; if desired, add `JOB_CARRY → &"knife"` in
  `WorkerToolRules` (not required for gameplay).

## 6. Phase 1 review artifacts and verification

Review harness:

```text
DISPLAY=:2 /home/a/test/Godot_v4.8-stable_linux.x86_64 --path /home/a/test/game \
  --script /tmp/opencode/capture_scene.gd -- \
  res://scenes/bootstrap/sheep_review.tscn /tmp/opencode/sheep_review/<name>.png 8 [--pose=...]
```

Screenshots inspected (all 1600×900, `/tmp/opencode/sheep_review/`):

- `review_1600x900.png` — 5 poses side-by-side (graze, look-around, walk,
  carried on worker, carcass) with labels on muted grass.
- `graze.png` — (historical pre-single-sheep capture) head fully lowered to the grass, wool body.
- `look.png` — (historical) head raised and turned, ears/horns/collar/ear tags readable.
- `walk.png` — diagonal leg stride (single sheep since the lamb removal update).
- `carried.png` — ewe draped over the worker's shoulder/back, legs dangling,
  owner-red collar visible, ground marker hidden.
- `carcass.png` — sheep lying on its side: wool body, brown head, splayed
  legs, flattened red wound patches (no floating geometry).

Phase 1 test commands:

```text
SUITES="res://tests/unit/test_livestock_rules.gd,res://tests/unit/test_sheep_animator.gd,res://tests/integration/test_sheep_presentation.gd,res://tests/unit/test_code_hygiene.gd,res://tests/unit/test_harvest_logic.gd,res://tests/integration/test_resource_variety.gd,res://tests/unit/test_content_models.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd
```

See the final phase 1 hand-off report for exact pass counts, plus the animation
suites (`test_skirmish_animations`, `test_skirmish_match_animations`) and
`test_harvest_world` results.

## 7. Phase 2 landed — world + input (hand-off to Agent B 2b / Agent M)

Landed in `scripts/application/services/skirmish_world.gd`,
`scripts/presentation/skirmish/skirmish_input_controller.gd`,
`project.godot` (`force_gather`, default Ctrl) and
`tests/integration/test_sheep_domestication_world.gd`.

- **World API**: `signal livestock_owner_changed(sheep_id, previous_owner,
  new_owner)`, `get_livestock_owner(id)`, `get_owned_sheep_ids(player_id)`,
  `is_sheep_carried(id)`, `get_carrying_worker_id(id)`.
  `get_resource_nodes()` skips carried sheep; placement/spawn blocking skips
  carried sheep too.
- **Ownership tick**: `_tick_resource_nodes` ends with
  `_tick_livestock(delta, nodes, units)`. It mirrors every carried sheep onto
  its carrier every tick (`global_position`, yaw, `set_moving_this_tick`) and
  runs `LivestockRules.choose_owner` every `OWNERSHIP_TICK_INTERVAL` (0.5 s).
  Carried sheep follow the carrier's owner. `_apply_livestock_owner` updates
  entity owner/tint, emits `livestock_owner_changed`, and sends claim/loss
  feedback to human players only.
- **Multi-player safety (Agent M phase 2 contract)**: active players come from
  `get_active_player_ids()` when present, else sorted `_economies.keys()`;
  hostility uses `is_hostile(a, b)` when present, else `a != b` for ids > 0.
  Owner tint uses `get_player_team_color(id)` / `get_player_color(id)` when
  present, else `TeamColors.get_team_color(id)`. Feedback names use
  `get_player_display_name(id)` / `get_player_name(id)`, else `"Player %d"`.
  Human-only feedback checks `is_ai_player(id)` when present, else treats
  `ENEMY_ID` as AI only while AI is enabled. Keep these methods compatible
  when adding teams/registries.
- **Carrying**: `request_carry_sheep(player_id, worker_ids, sheep_entity_id)`
  picks the nearest eligible land worker (`LivestockRules.can_carry`), drops
  any sheep it already carries, cancels conversion/auto-attack, plans a dry
  detour via `plan_land_route` and orders `TASK_CARRY`. `_tick_units` runs
  `_tick_carry_task` before the worker gather/deliver/build branch; pickup
  grants `CARRY_PICKUP_DISTANCE`, claims neutral/friendly sheep and idles the
  carrier. `_drop_carried_sheep(unit)` places the sheep at
  `LivestockRules.get_drop_position(unit.global_position, unit.global_rotation.y,
  CARRY_DROP_DISTANCE)` clamped/dry-snapped (fallback carrier feet), re-homes
  it and re-claims wild/hostile sheep for the carrier. Drop triggers:
  `_tick_move_task` arrival, `request_stop`, `request_gather`,
  `request_assign_build`, `request_work_field`, `request_build`,
  `request_attack`, new `request_carry_sheep` target, `_on_unit_died`,
  `_consume_worker_for_drill`, `stop_unit_orders_for_conversion`,
  `_transfer_converted_owner`, `_end_match` cleanup, plus stale-link sweep in
  `_tick_livestock`/`_sync_carried_livestock_nodes`.
- **Enforcement**: `request_gather` rejects hostile-owned live sheep with
  `"That sheep belongs to another nation."` (carcasses/neutral/own/allied live
  sheep allowed via `LivestockRules.can_slaughter_gather`).
  `request_attack`/attack ticks/auto-attack use `_is_enemy_attack_target`:
  carried sheep and own/allied live sheep are never attack targets; neutral and
  hostile-owned live sheep are. `request_carry_sheep` rejects hostile-owned
  sheep with the same feedback and ignores non-workers, ships and dead units.
- **Input**: right-click on a live sheep with selected own workers requests
  carry by default; with `force_gather` (Ctrl) pressed it requests gather
  (butcher). Carcass/non-sheep resource nodes always gather. Worlds without
  `request_carry_sheep` fall back to gather. Carry success feedback:
  `"Workers sent to carry the sheep."`; rejections rely on world feedback.
- **Legacy test adjustments (legitimate assumption changes)**:
  - `test_harvest_world.gd::test_combat_kill_turns_sheep_into_persistent_carcass...`
    now gives the target sheep to ENEMY with an equally close ENEMY militia so
    ownership hysteresis keeps it hostile while the PLAYER militia attacks
    (own live sheep are no longer attack targets).
  - `test_battlefield_visuals.gd` allows sheep claimed on the first ownership
    tick to show their owner's team tint + ground disc; all other resource
    nodes stay neutral.
  - `test_skirmish_match.gd::test_contextual_right_click_gather_attack...`
    holds `force_gather` when the nearest resource node is a live sheep so the
    gather/butcher route is exercised.

Landed in Agent B phase 2B (`scripts/ai/skirmish_ai_controller.gd`):

- **AI sheep food filter (§4)**: `_is_hostile_owned_live_sheep(node)` filters
  live sheep (`resource_kind == &"sheep"`, `STAGE_ALIVE`) owned by a non-zero
  player hostile to the AI (`world.is_hostile(AI_PLAYER_ID, owner)` when
  present, else `owner != AI_PLAYER_ID`). Applied in `_node_matches_kind`,
  `_nearest_node_matching` (food pick priority list) and the existing-target
  check in `_assign_idle_workers`, so neutral/own/allied live sheep and all
  carcasses stay valid gather targets while hostile-owned live sheep are
  skipped (and no food node is counted if only hostile sheep exist). AI attack
  targets are buildings/units only, so no live-sheep attack code was needed;
  no aggressive carry AI was added.

Remaining for the owning agents (notes above in sections 4 and 5 stay valid):

- **AI optional carry (not implemented)**: carrying a neutral sheep within
  14 m of camp toward camp behind the existing food-need check was optional
  and is intentionally left out for now.
- **HUD / match (`skirmish_hud*.gd`, `skirmish_match.gd`, Agent U)**: sheep
  selection card `"Sheep · Owner: <nation/player name or Wild>"` + hint
  `"Right-click with a worker to carry · Ctrl+right-click to butcher"`; map
  `TASK_CARRY` to `"Carrying sheep"` and pass `&"carry"` for a carrying worker
  whose task is `TASK_IDLE` (`unit.is_carrying_sheep()`), so the card shows
  `"Carrying sheep"` instead of `"Idle"`. All APIs needed
  (`get_livestock_owner`, `get_owned_sheep_ids`, `is_sheep_carried`,
  `get_carrying_worker_id`, `get_player_display_name`) are now available.

Phase 2 verification (Godot 4.8 headless, `--script /tmp/opencode/run_suite.gd`):

- `test_sheep_domestication_world.gd`: 15 tests, 0 failed.
- Required suites (`test_sheep_domestication_world`, `test_harvest_world`,
  `test_skirmish_world`, `test_auto_attack_world`, `test_fog_of_war_world`,
  `test_skirmish_field`, `test_skirmish_ages`, `test_resource_variety`,
  `test_battlefield_visuals`, `test_skirmish_match`, `test_code_hygiene`):
  120 tests, 0 failed (hygiene 4/4), after the `test_skirmish_match` Ctrl
  adjustment above.
- Sheep/animation extras (`test_livestock_rules`, `test_sheep_animator`,
  `test_sheep_presentation`, `test_skirmish_animations`): 34 tests, 0 failed.

## 8. Phase 3 landed — sheep movement, panic behavior and livestock audit

Report: playtesters saw sheep standing still and only sliding sideways. Root
causes were all in the old entity wander loop:

1. Radius was 1.5 m at 0.35 m/s with ~97 % walk ticks and no rest state, so
   at RTS zoom the motion was sub-pixel most of the time.
2. `rotation.y` was never updated, so any motion played as a sideways slide
   with the idle pose.
3. `advance_behavior` skipped wandering whenever `_health < _max_health`
   (the old `alert` branch returned before moving), so a damaged sheep froze
   for the rest of the match.
4. Panic only existed as a frozen `alert`; there was no flee direction and
   the animator had no flee channel.
5. Dropping a sheep did not re-home its behavior RNG/target, and a freed
   carrier could leave a sheep wandering toward its old pickup leash.

### 8.1 New domain helper

- `scripts/domain/economy/sheep_behavior.gd` (`class_name SheepBehavior`):
  pure, deterministic, scene-free `RefCounted` state machine.
  `advance(delta, position, yaw, is_walkable, ground_height = Callable())`
  returns `{position, yaw, moved, mode, speed_ratio}`. It seeds one RNG per
  sheep (`hash("bannerfall.resource_node.%d" % entity_id)`), splits delta into
  substeps of at most `MAX_SUBSTEP_SECONDS` (capped at `MAX_SUBSTEPS`) so
  trickled or huge deltas can never teleport or tunnel through blocked cells,
  turns smoothly with `Vector3.rotate_toward` and scales forward speed by
  facing alignment (no sideways sliding), retries targets and slides on one
  axis when blocked (falling back to a short rest), keeps walks inside the
  home leash (moving back toward home if spawned outside it), and never
  writes scene nodes.
- Tuning lives only in `SheepBehavior`:

| Constant | Value | Meaning |
|---|---|---|
| `WANDER_RADIUS` | 4.0 m | Home leash for free grazing/walking (0.3 m overshoot margin in `WALK_LEASH_MARGIN`) |
| `WALK_SPEED` | 1.05 m/s | Normal walking speed (0.9–1.2 m/s readability target) |
| `MIN_TARGET_DISTANCE` / `MIN_TARGET_RADIUS_FRACTION` | 1.8 m / 0.45 | Minimum walk leg length so every leg is visibly readable |
| `ARRIVAL_DISTANCE` | 0.12 m | Walk leg ends here |
| `TURN_RATE` / `TURN_MIN_SPEED_FACTOR` | 5.5 rad/s / 0.25 | Smooth yaw toward travel direction; speed drops while turning sharply |
| `GRAZE_REST_MIN/MAX` | 4.0–8.0 s | Grazing rest bout after arriving |
| `INITIAL_REST_MIN/MAX` | 0.8–2.4 s | First rest after spawn/drop so fresh sheep start moving soon |
| `BLOCKED_REST_MIN/MAX` | 1.2–2.6 s | Short rest after a fully blocked walk |
| `ALERT_SECONDS` | 0.9 s | Hurt sheep stands alert; each new hit refreshes it |
| `PANIC_SPEED` / `PANIC_SECONDS` / `PANIC_RADIUS` | 2.4 m/s / 1.3 s / 6.0 m | Bolt directly away from a known threat |
| `PANIC_TURN_MULTIPLIER` | 1.6 | Faster turn while bolting |
| `CALM_REST_MIN/MAX` | 1.6–3.2 s | Rest after alert without a threat or after fleeing |
| `TARGET_ATTEMPTS` | 16 | Candidate samples before giving up and resting |
| `MAX_SUBSTEP_SECONDS` / `MAX_SUBSTEPS` | 0.05 s / 40 | Delta slicing and per-call cap |
| `THREAT_DETECT_RADIUS` | 6.0 m | Entity fallback: nearest living unit inside this radius becomes the threat |

- Distress predicate: `LivestockRules.is_distressed_mode(mode)` is true for
  `alert`/`flee`; `ResourceNodeEntity.is_sheep_distressed()` wraps it for live
  sheep only. `ResourceNodeEntity.get_behavior_speed_ratio()` exposes the gait
  ratio (0 rest, ~0.25–1 walk, >1 flee) and `note_threat(source_position)` is
  the authoritative threat hook.

### 8.2 Entity and animator changes (landed)

`scripts/entities/skirmish/resource_node_entity.gd`:

- `_sheep_behavior` is created in `setup`, reset by `set_home_position()`
  (spawn and drop both re-home correctly); compatibility constants
  `SHEEP_WANDER_RADIUS = SheepBehavior.WANDER_RADIUS` and
  `SHEEP_WANDER_SPEED = SheepBehavior.WALK_SPEED` remain for old callers/tests.
- `_advance_sheep` delegates to `SheepBehavior.advance`, forwards walkability
  (`bounds` + `is_dry`) and `map_context["ground_height"]` when supplied,
  writes `global_position` and `rotation.y`, and maintains
  `_moving_this_tick`. When alert/flee has no explicit threat yet, the nearest
  living unit within `THREAT_DETECT_RADIUS` (6 m) is used as the threat so
  struck sheep bolt away from their attacker even if the world has not wired
  `note_threat()`; explicit `set_threat` stays authoritative.
- Hurt hooks: `apply_harvest_work` and `apply_damage` call `_startle_sheep()`
  (refresh alert); repeated butchery hits keep the sheep alert and still, the
  lethal hit goes straight to carcass (`stop()` freezes behavior permanently).
- `set_carried_by()` cancels the current walk; `_prune_stale_carrier()`
  re-homes a sheep at its last carried position when a carrier is freed without
  `clear_carried_by()` (instead of walking back to the old pickup leash).
- `get_behavior_mode()` now returns `graze`, `walk`, `alert`, `flee`,
  `carried`, `carcass` or `idle`.

`scripts/presentation/animation/sheep_animator.gd`:

- New `MODE_FLEE = &"flee"`: fast diagonal leg swings (`FLEE_HZ = 3.1`,
  `FLEE_LEG_SWING = 0.95` rad; legacy lamb channels optional/zero), forward body pitch,
  head high, tail up. Smoothed with the existing `POSE_RATE`; walk stride uses
  the supplied `speed_ratio` (`0.25–1.0`), so walks visibly peg the legs
  (around ±0.2–0.35 rad at 13 Hz smoothing) instead of gliding.

### 8.3 Audit findings and ownership boundary

Verified working (kept, covered by tests): drop position/facing offset and
home reset, carrier owner inheritance on pickup/drop, reclaim after drop for
wild/hostile sheep, stale-carrier sweep, carcass inertness and owner tint
reapply after rebuild (existing world test expects the owner marker/tint to
stay on the carcass, so death intentionally does not clear the owner),
selection ring hidden while carried, `get_owned_sheep_ids` ordering, and
multi-player active-id/hostility/name/color fallbacks.

Fixed on owned files: post-drop re-home + wander around the new home, stale
carrier re-home, repeated butchery staying in alert (no flee mid-butcher),
flee-away-from-threat with `flee` animation reaching the controller, carcass
freeze, and speed ratio exposure.

Remaining world/controller wiring lives in files owned by Agent M / lead. The
exact patches below are **not applied** here and should be applied by their
owners:

#### Snippet 1 — `skirmish_world.gd::_tick_resource_nodes` (~line 3278): pass terrain height

```gdscript
	var map_context: Dictionary = {
		"bounds": get_bounds(),
		"is_dry": Callable(self, "_is_resource_position_dry"),
		"ground_height": Callable(self, "_ground_height_at"),
	}
```

(`_ground_height_at(x, z)` already exists at ~line 922. Without this key the
entity keeps its current Y, so slope-following is approximate.)

#### Snippet 2 — `skirmish_world.gd::_apply_damage_to_entity` (~line 3250): report attacker position

Inside `if target is ResourceNodeEntity:` before `if animal.apply_damage(final_amount):`:

```gdscript
		if source is Node3D and animal.resource_kind == &"sheep":
			animal.note_threat((source as Node3D).global_position)
```

(The entity's 6 m nearest-unit fallback already makes struck sheep bolt away
from a nearby attacker, so this is an accuracy improvement for ranged/longer
threats.)

#### Snippet 3 — `skirmish_world.gd::_tick_livestock` (~line 3323): pin distressed sheep's owner

After the `if sheep.is_carried(): ... continue` block and before
`if player_ids.is_empty():`:

```gdscript
		if sheep.has_method("is_sheep_distressed") and sheep.is_sheep_distressed():
			continue
```

(Prevents an alert/fleeing sheep from flipping owner mid-fight when a unit of
another nation happens to be nearest; once calm, normal claim/hysteresis
resumes.)

#### Snippet 4 — `skirmish_animation_controller.gd::_advance_animals` (~line 685): use real gait ratio

Replace:

```gdscript
		var ratio: float = SHEEP_WALK_SPEED_RATIO if moving else 0.0
```

with:

```gdscript
		var ratio: float = 0.0
		if moving:
			ratio = SHEEP_WALK_SPEED_RATIO
			if record.entity.has_method("get_behavior_speed_ratio"):
				ratio = float(record.entity.call("get_behavior_speed_ratio"))
```

(Walk stride scale currently uses the fixed 0.55 ratio; using the real ratio
lets turning starts and full speed differ. `flee` mode already reaches the
animator through `get_behavior_mode()` and ignores `moving`/`ratio`.)

#### Optional — `skirmish_world.gd::get_owned_sheep_ids` (~line 1258): live-only filter

Current contract returns carcasses too (a test relies on carcass ownership for
tint/marker). If HUD/list code ever wants live-only sheep:

```gdscript
		if node.get_owner_player_id() == player_id \
				and node.get_stage() == ResourceNodeEntity.STAGE_ALIVE:
```

### 8.4 Phase 3 validation

Godot 4.8 headless via `/tmp/opencode/run_suite.gd`:

- Sheep suites: `test_sheep_behavior.gd` 10/10, `test_livestock_rules.gd`
  12/12, `test_sheep_animator.gd` 13/13, `test_sheep_presentation.gd` 11/11,
  `test_sheep_domestication_world.gd` 18/18 (total 64, 0 failed). New world
  tests: `test_dropped_sheep_wanders_around_new_home_and_keeps_owner`,
  `test_slaughtered_sheep_alerts_until_carcass_without_fleeing`,
  `test_struck_sheep_flees_from_worker_and_animator_swings_legs`.
- Required regression suites passing at hand-off: `test_food_resource.gd` 6/6,
  `test_harvest_logic.gd` 8/8, `test_harvest_world.gd` 8/8,
  `test_resource_variety.gd` 4/4, `test_skirmish_animations.gd` 4/4,
  `test_skirmish_match_animations.gd` 1/1, `test_auto_attack_world.gd` 8/8,
  `test_code_hygiene.gd` 4/4.
- Concurrent-edit interference observed (not caused by sheep changes, files
  owned by other agents): while this phase ran, `data/ages/*.tres` and
  `data/worker_specializations/*.tres` were modified by another agent
  (~20:53), causing age/specialization assertions to fail in
  `test_battlefield_visuals.gd` (2 tests: `age.feudal` vs `age.outpost`),
  `test_skirmish_match.gd` (4 tests: Feudal unlocks / specialization rates)
  and `test_skirmish_world.gd` (5 tests: AI drill, specialization validation,
  wall placement). None touch sheep or livestock code; re-run after those
  edits settle.
- Headless 60 s probe (`/tmp/opencode/sheep_move/long_probe.gd`, 900 ticks @
  1/15 s): free sheep `{graze: 3153, walk: 2247}` ticks, max per-tick step
  0.07 m, max home distance 3.25–3.93 m; struck sheep `{alert: 17, flee: 26,
  graze: 17}`, moved 3.0 m away from the threat, ends calm.

#### Screenshots (`/tmp/opencode/sheep_move/`)

Live `skirmish_match.tscn` via `capture_before.gd` / `capture_flee.gd`
(1600×900, AI disabled, focused camera):

- `before_00_t00.0.png` … `before_08_t08.0.png`: old build, focus sheep stays
  at `d=0.00` over 8 s.
- `after_00_t00.0.png` … `after_14_t14.0.png` and
  `final_00_t00.0.png` … `final_14_t14.0.png`: after build at 9 m camera,
  sheep #41 walks from `d=0.00` to `d=2.63 m` while yawing
  `0.18 → 2.82 rad`, legs swinging ±0.20–0.34 rad during walk ticks, then
  lowers its head to graze (neck ~1.07 rad).
- `compare_before.png`, `compare_after_walk.png`, `compare_after_graze.png`,
  `sheet_before_vs_final.png`, `sheet_final_walk_graze.png`: inspected sheets
  proving displacement, facing rotation and leg/neck pose differences.
- `rtsoom_00_t00.0.png` … `rtsoom_05_t10.0.png` + `sheet_rtszoom.png`:
  default RTS zoom (19 m), all 6 map sheep wander (`d=0.33–2.90 m` in 4 s)
  and alternate walk/graze.
- `flee_00_t0.01.png` … `flee_12_t4.20.png` + `sheet_flee.png`: struck sheep
  stands alert (`t=1.05–1.75`, neck `-0.42`), bolts away from the nearby
  worker (`t=2.10–3.15`, `flee` pose, body pitch ~0.15 rad, leg up to
  0.61 rad, travel 2.89 m), then resumes grazing.

