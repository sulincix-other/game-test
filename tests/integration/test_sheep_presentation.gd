extends "res://tests/framework/test_case.gd"
## Integration tests for Phase 1 sheep presentation: pivoted model, entity
## owner/carry/behavior hooks, unit carry task state and the animation
## controller's separate animal tracking.

const PLAYER: int = 1
const ENEMY: int = 2
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _context() -> Dictionary:
	return {
		"bounds": Rect2(-100.0, -100.0, 200.0, 200.0),
		"is_dry": func(_x: float, _z: float) -> bool: return true,
	}


func _sheep(entity_id: int = 9001, pos: Vector3 = Vector3.ZERO) -> ResourceNodeEntity:
	var node := ResourceNodeEntity.new()
	node.position = pos
	node.setup_with_home(entity_id, &"sheep", 110, pos)
	add_root_node(node)
	return node


func _pivot(node: Node, pivot_name: String) -> Node3D:
	return node.find_child(pivot_name, true, false) as Node3D


func _tinted_color_names(node: Node) -> Dictionary:
	var names: Dictionary = {}
	_collect_material_names(node, names)
	return names


func _collect_material_names(node: Node, out: Dictionary) -> void:
	if node is MeshInstance3D:
		var mat: StandardMaterial3D = (node as MeshInstance3D).material_override as StandardMaterial3D
		if mat != null:
			out[mat.resource_name] = true
	for child: Node in node.get_children():
		_collect_material_names(child, out)


func _tinted_mesh_colors(node: Node, prefix: String) -> Array[Color]:
	var colors: Array[Color] = []
	_collect_tinted_colors(node, prefix, colors)
	return colors


func _collect_tinted_colors(node: Node, prefix: String, out: Array[Color]) -> void:
	if node is MeshInstance3D:
		var mat: StandardMaterial3D = (node as MeshInstance3D).material_override as StandardMaterial3D
		if mat != null and mat.resource_name.begins_with(prefix):
			out.append(mat.albedo_color)
	for child: Node in node.get_children():
		_collect_tinted_colors(child, prefix, out)


func _worker_unit(entity_id: int = 9501, definition: UnitDefinition = null) -> SkirmishUnitEntity:
	var def: UnitDefinition = definition
	if def == null:
		def = UnitDefinition.new()
		def.unit_id = &"unit.sheep_worker"
		def.display_name = "Sheep Worker"
		def.role = &"worker"
		def.model_key = &"unit.worker"
		def.max_health = 45.0
		def.move_speed = 4.4
		def.gather_rate = 0.8
		def.carry_capacity = 10
		def.build_power = 1.0
		assert_true(def.validate().is_empty())
	var unit := SkirmishUnitEntity.new()
	unit.setup(entity_id, def, PLAYER)
	add_root_node(unit)
	return unit


func test_factory_sheep_model_exposes_animation_pivots() -> void:
	var model: Node3D = PlaceholderModelFactory.build_model(&"resource.sheep")
	assert_not_null(model, "resource.sheep builds")
	add_root_node(model)
	assert_eq(model.name, "SheepResourceModel")
	for pivot_name: String in SheepAnimator.REQUIRED_PIVOTS:
		assert_not_null(_pivot(model, pivot_name), "factory sheep has %s" % pivot_name)
	var mesh_count: int = PlaceholderModelFactory.count_meshes(model)
	assert_true(mesh_count >= 35 and mesh_count <= 145, "factory sheep mesh count %d in 35..145" % mesh_count)
	var animator := SheepAnimator.new()
	assert_true(animator.bind(model, 1), "factory sheep model binds to SheepAnimator")


func test_sheep_owner_signals_tint_and_rebuild_reapply() -> void:
	var sheep: ResourceNodeEntity = _sheep(9001, Vector3(1.0, 0.0, 2.0))
	var visual: Node3D = sheep.get_visual_root()
	assert_not_null(visual, "sheep has a visual root after setup")
	assert_not_null(_pivot(visual, "NeckPivot"), "live sheep visual is the pivoted model")
	assert_eq(sheep.get_owner_player_id(), 0)
	assert_eq(sheep.get_behavior_mode(), &"graze")
	assert_eq(TeamColorApplier.get_base_marker(visual), null, "neutral sheep has no owner marker")
	assert_eq(TeamColorApplier.get_recolored_mesh_count(visual), 0, "neutral sheep keeps palette materials")
	# Signal + owner tint (enemy red).
	var owner_events: Array = []
	sheep.owner_changed.connect(func(node: ResourceNodeEntity, prev: int, now: int) -> void:
		owner_events.append([node, prev, now])
	)
	var rebuilt_events: Array = []
	sheep.visual_rebuilt.connect(func(node: ResourceNodeEntity) -> void:
		rebuilt_events.append(node)
	)
	sheep.set_owner_player_id(ENEMY)
	assert_eq(owner_events.size(), 1, "owner_changed emitted once")
	assert_eq(owner_events[0][0], sheep)
	assert_eq(owner_events[0][1], 0)
	assert_eq(owner_events[0][2], ENEMY)
	assert_eq(sheep.get_owner_player_id(), ENEMY)
	var recolored: int = TeamColorApplier.get_recolored_mesh_count(visual)
	assert_true(recolored >= 4, "collar ribbons, tags and lamb ribbon recolored (%d)" % recolored)
	var marker: MeshInstance3D = TeamColorApplier.get_base_marker(visual)
	assert_not_null(marker, "owned sheep shows a ground marker")
	if marker != null:
		var marker_color: Color = TeamColorApplier.get_mesh_color(marker)
		var team_color: Color = TeamColors.get_team_color(ENEMY)
		assert_true(marker_color.r == team_color.r and marker_color.g == team_color.g and marker_color.b == team_color.b, "marker uses owner team color")
	var red_names: Dictionary = _tinted_color_names(visual)
	var found_red: bool = false
	for mat_name: String in red_names.keys():
		if mat_name.begins_with(TeamColorApplier.TINT_PREFIX):
			found_red = true
	assert_true(found_red, "team meshes use cached tint materials")
	var plain_names: Dictionary = {}
	_collect_material_names(visual, plain_names)
	assert_false(plain_names.has("placeholder_team_blue"), "palette material no longer assigned directly")
	# Same owner again is a no-op.
	sheep.set_owner_player_id(ENEMY)
	assert_eq(owner_events.size(), 1, "same owner emits nothing")
	# Neutral restores shared palette materials and removes the marker.
	sheep.set_owner_player_id(0)
	assert_eq(owner_events.size(), 2)
	assert_eq(owner_events[1][2], 0)
	assert_eq(TeamColorApplier.get_recolored_mesh_count(visual), 0, "neutral clears tint")
	assert_eq(TeamColorApplier.get_base_marker(visual), null, "neutral removes marker")
	var restored_names: Dictionary = {}
	_collect_material_names(visual, restored_names)
	assert_true(restored_names.has("placeholder_team_blue"), "neutral restores palette team_blue")
	assert_true(restored_names.has("placeholder_team_blue_light"), "neutral restores palette team_blue_light")
	assert_true(PlaceholderPalette.has_material(&"team_blue"), "palette cache intact")
	# Explicit color override and clear.
	sheep.set_owner_color(Color("#33cc66"))
	var green_colors: Array[Color] = _tinted_mesh_colors(visual, TeamColorApplier.TINT_PREFIX)
	assert_true(not green_colors.is_empty(), "set_owner_color tints meshes")
	var has_green: bool = false
	for color: Color in green_colors:
		if color.is_equal_approx(Color("#33cc66")):
			has_green = true
	assert_true(has_green, "explicit owner color applied")
	sheep.clear_owner_color()
	assert_eq(TeamColorApplier.get_recolored_mesh_count(visual), 0, "clear_owner_color restores neutral")
	# Rebuild (alive -> carcass) re-applies owner tint and emits visual_rebuilt.
	sheep.set_owner_player_id(PLAYER)
	var before_marker: MeshInstance3D = TeamColorApplier.get_base_marker(visual)
	assert_not_null(before_marker)
	var rebuilds_before_kill: int = rebuilt_events.size()
	assert_true(sheep.apply_damage(1000.0), "sheep dies into carcass")
	assert_eq(sheep.get_stage(), ResourceNodeEntity.STAGE_CARCASS)
	assert_eq(sheep.get_behavior_mode(), &"carcass")
	assert_eq(rebuilt_events.size(), rebuilds_before_kill + 1, "visual_rebuilt emitted once per rebuild")
	assert_eq(rebuilt_events[rebuilt_events.size() - 1], sheep, "visual_rebuilt carries the node")
	var rebuilt_visual: Node3D = sheep.get_visual_root()
	assert_not_null(rebuilt_visual.find_child("CarcassBody", true, false), "carcass model replaces the ewe model")
	assert_null(rebuilt_visual.find_child("NeckPivot", true, false), "carcass is static (no animation pivots)")
	assert_not_null(TeamColorApplier.get_base_marker(rebuilt_visual), "owner tint re-applied after rebuild")
	assert_true(TeamColorApplier.get_recolored_mesh_count(rebuilt_visual) >= 2, "carcass collar recolored after rebuild")


func test_carried_sheep_hides_selection_marker_and_offsets_visual() -> void:
	var sheep: ResourceNodeEntity = _sheep(9002, Vector3(4.0, 0.0, 4.0))
	var worker: SkirmishUnitEntity = _worker_unit(9502)
	var visual: Node3D = sheep.get_visual_root()
	sheep.set_owner_player_id(PLAYER)
	sheep.set_selected(true)
	var indicator: MeshInstance3D = sheep.get_node_or_null("SelectionIndicator") as MeshInstance3D
	assert_not_null(indicator, "sheep has a selection indicator")
	assert_true(sheep.is_selected(), "selectable while alive and free")
	assert_true(indicator.visible)
	var marker: MeshInstance3D = TeamColorApplier.get_base_marker(visual)
	assert_not_null(marker)
	assert_true(marker.visible)
	sheep.set_carried_by(worker)
	assert_true(sheep.is_carried(), "carried by worker")
	assert_eq(sheep.get_carrier(), worker)
	assert_eq(sheep.get_carrier_entity_id(), worker.entity_id)
	assert_false(sheep.is_selectable(), "carried sheep cannot be selected")
	assert_false(sheep.is_selected(), "selection clears on pickup")
	assert_false(indicator.visible, "selection ring hidden while carried")
	assert_false(marker.visible, "owner ground marker hidden while carried")
	assert_eq(sheep.get_behavior_mode(), &"carried")
	assert_eq(visual.position, LivestockRules.get_carry_visual_offset(), "visual sits on the carrier's shoulders")
	sheep.set_selected(true)
	assert_false(sheep.is_selected(), "carried sheep refuses selection")
	sheep.set_moving_this_tick(true)
	assert_true(sheep.was_moving_this_tick())
	assert_eq(sheep.get_behavior_mode(), &"carried", "carried mode wins over walk")
	var fixed_position: Vector3 = sheep.global_position
	for _step: int in range(20):
		sheep.advance_behavior(0.1, [worker], _context())
	assert_eq(sheep.global_position, fixed_position, "carried sheep does not wander")
	assert_false(sheep.was_moving_this_tick(), "behavior tick clears moving flag while carried")
	sheep.clear_carried_by()
	assert_false(sheep.is_carried())
	assert_null(sheep.get_carrier())
	assert_eq(sheep.get_carrier_entity_id(), 0)
	assert_eq(visual.position, Vector3.ZERO, "visual offset resets when dropped")
	assert_true(marker.visible, "owner marker returns after drop")
	assert_true(sheep.is_selectable(), "dropped sheep can be selected again")
	assert_eq(sheep.get_behavior_mode(), &"graze")
	# Carcass conversion while carried releases the carrier and swaps model.
	sheep.set_carried_by(worker)
	assert_eq(sheep.get_behavior_mode(), &"carried")
	assert_true(sheep.apply_damage(1000.0))
	assert_false(sheep.is_carried(), "carcass releases the carrier")
	assert_eq(sheep.get_behavior_mode(), &"carcass")
	assert_eq(sheep.get_visual_root().position, Vector3.ZERO)


func test_sheep_alternates_graze_and_walk_faces_travel_and_respects_leash() -> void:
	var sheep: ResourceNodeEntity = _sheep(9003, Vector3(-3.0, 0.0, 1.0))
	var home: Vector3 = sheep.get_home_position()
	var dt: float = 0.1
	var walk_ticks: int = 0
	var graze_ticks: int = 0
	var moved: bool = false
	var saw_walk: bool = false
	var previous_pos: Vector3 = sheep.global_position
	var max_from_home: float = 0.0
	var min_alignment: float = 1.0
	var yaw_values: Dictionary = {}
	sheep.advance_behavior(dt, [], _context())
	assert_eq(sheep.get_behavior_mode(), &"graze", "spawn starts with a short graze rest")
	previous_pos = sheep.global_position
	for _step: int in range(600):
		sheep.advance_behavior(dt, [], _context())
		var pos: Vector3 = sheep.global_position
		var mode: StringName = sheep.get_behavior_mode()
		var moved_now: bool = sheep.was_moving_this_tick()
		var step_vec := Vector2(pos.x - previous_pos.x, pos.z - previous_pos.z)
		var step_len: float = step_vec.length()
		if step_len > 0.001:
			moved = true
		max_from_home = maxf(max_from_home, Vector2(pos.x - home.x, pos.z - home.z).length())
		yaw_values[snappedf(sheep.rotation.y, 0.01)] = true
		assert_less_equal(step_len, ResourceNodeEntity.SHEEP_WANDER_SPEED * dt + 0.001, "no teleport per tick")
		if mode == &"walk":
			walk_ticks += 1
			if moved_now:
				saw_walk = true
				var facing := Vector2(sin(sheep.rotation.y), cos(sheep.rotation.y))
				var alignment: float = step_vec.normalized().dot(facing)
				min_alignment = minf(min_alignment, alignment)
				assert_true(sheep.get_behavior_speed_ratio() >= 0.2, "walking reports a speed ratio")
		elif mode == &"graze":
			graze_ticks += 1
			if not moved_now:
				assert_almost_eq(step_len, 0.0, 0.0001, "resting graze holds position")
				assert_almost_eq(sheep.get_behavior_speed_ratio(), 0.0, 0.0001, "resting reports zero ratio")
		else:
			assert_true(false, "healthy sheep only grazes or walks (got %s)" % mode)
		previous_pos = pos
	assert_greater(float(walk_ticks), 50.0, "visible walking bouts (%d ticks)" % walk_ticks)
	assert_greater(float(graze_ticks), 200.0, "long grazing rest bouts (%d ticks)" % graze_ticks)
	assert_true(moved, "sheep visibly displaces from spawn")
	assert_true(saw_walk, "walk ticks move the sheep")
	assert_greater(max_from_home, 1.2, "wander leaves the home spot (%.2f m)" % max_from_home)
	var leash: float = SheepBehavior.WANDER_RADIUS + SheepBehavior.WALK_LEASH_MARGIN
	assert_less_equal(max_from_home, leash + 0.001, "stays inside the wander leash")
	assert_greater(min_alignment, 0.8, "never slides sideways/backwards (min %.2f)" % min_alignment)
	assert_greater(float(yaw_values.size()), 3.0, "facing follows travel direction")


func test_struck_sheep_alerts_then_bolts_from_nearby_threat_and_recovers() -> void:
	var sheep: ResourceNodeEntity = _sheep(9006, Vector3(0.0, 0.0, 0.0))
	var worker: SkirmishUnitEntity = _worker_unit(9601)
	worker.global_position = Vector3(1.0, 0.0, 0.0)
	sheep.apply_damage(5.0)
	assert_eq(sheep.get_behavior_mode(), &"alert")
	assert_true(sheep.is_sheep_distressed(), "struck sheep is distressed")
	assert_almost_eq(sheep.get_behavior_speed_ratio(), 0.0, 0.0001)
	var alert_pos: Vector3 = sheep.global_position
	for _step: int in range(6):
		sheep.advance_behavior(0.1, [worker], _context())
		assert_eq(sheep.get_behavior_mode(), &"alert", "stands alert before fleeing")
		assert_false(sheep.was_moving_this_tick(), "alert sheep holds still")
	assert_almost_eq(sheep.global_position.distance_to(alert_pos), 0.0, 0.0001)
	var saw_flee: bool = false
	var flee_ticks: int = 0
	var moving_flee_ticks: int = 0
	var max_flee_ratio: float = 0.0
	var calmed: bool = false
	var previous_pos: Vector3 = sheep.global_position
	for _step: int in range(40):
		sheep.advance_behavior(0.1, [worker], _context())
		var pos: Vector3 = sheep.global_position
		var mode: StringName = sheep.get_behavior_mode()
		assert_less_equal(pos.distance_to(previous_pos), SheepBehavior.PANIC_SPEED * 0.1 + 0.001, "flee is stepwise, not a teleport")
		previous_pos = pos
		if mode == &"flee":
			saw_flee = true
			assert_true(sheep.is_sheep_distressed(), "fleeing sheep is distressed")
			if sheep.was_moving_this_tick():
				moving_flee_ticks += 1
			else:
				assert_eq(flee_ticks, 0, "only the alert-to-flee transition tick may be stationary")
			flee_ticks += 1
			max_flee_ratio = maxf(max_flee_ratio, sheep.get_behavior_speed_ratio())
		elif saw_flee and mode == &"graze":
			calmed = true
			break
	assert_true(saw_flee, "bolts after alert when a nearby unit threatened it")
	assert_greater(float(moving_flee_ticks), 8.0, "bolts across multiple ticks (%d)" % moving_flee_ticks)
	assert_true(calmed, "settles back to grazing after the bolt")
	assert_greater(max_flee_ratio, 1.0, "flee speed ratio exceeds walking")
	assert_false(sheep.is_sheep_distressed(), "calm again")
	assert_greater(alert_pos.x - sheep.global_position.x, 0.8, "fled away from the worker standing east")
	var calm_pos: Vector3 = sheep.global_position
	for _step: int in range(4):
		sheep.advance_behavior(0.1, [worker], _context())
	assert_almost_eq(sheep.global_position.distance_to(calm_pos), 0.0, 0.0001, "calm rest holds still")


func test_note_threat_directs_flee_without_nearby_units_and_no_threat_calms() -> void:
	var threatened: ResourceNodeEntity = _sheep(9007, Vector3(0.0, 0.0, 0.0))
	threatened.apply_damage(5.0)
	threatened.note_threat(threatened.global_position + Vector3(0.0, 0.0, 2.0))
	var start: Vector3 = threatened.global_position
	var saw_flee: bool = false
	var calmed: bool = false
	for _step: int in range(40):
		threatened.advance_behavior(0.1, [], _context())
		var mode: StringName = threatened.get_behavior_mode()
		if mode == &"flee":
			saw_flee = true
		elif saw_flee and mode == &"graze":
			calmed = true
			break
	assert_true(saw_flee, "explicit note_threat drives panic without units in the array")
	assert_true(calmed, "calms down after fleeing")
	assert_greater(start.z - threatened.global_position.z, 0.8, "fled south, away from the northern threat")
	var calm: ResourceNodeEntity = _sheep(9008, Vector3(5.0, 0.0, 5.0))
	calm.apply_damage(5.0)
	var calm_start: Vector3 = calm.global_position
	var calm_modes: Dictionary = {}
	for _step: int in range(20):
		calm.advance_behavior(0.1, [], _context())
		calm_modes[calm.get_behavior_mode()] = true
	assert_false(calm_modes.has(&"flee"), "no threat means no panic")
	assert_eq(calm.get_behavior_mode(), &"graze", "unthreatened sheep calms after alert")
	assert_almost_eq(calm.global_position.distance_to(calm_start), 0.0, 0.0001, "alert/calm rest holds position")


func test_sheep_huge_delta_is_capped_and_ground_height_is_applied() -> void:
	var sheep: ResourceNodeEntity = _sheep(9009, Vector3(0.0, 0.0, 0.0))
	var home: Vector3 = sheep.get_home_position()
	var running: bool = false
	for _step: int in range(100):
		sheep.advance_behavior(0.1, [], _context())
		if sheep.get_behavior_mode() == &"walk" and sheep.was_moving_this_tick():
			running = true
			break
	assert_true(running, "sheep enters a walking bout")
	var before_huge: Vector3 = sheep.global_position
	sheep.advance_behavior(900.0, [], _context())
	var capped: float = (
		SheepBehavior.WALK_SPEED * SheepBehavior.MAX_SUBSTEP_SECONDS * float(SheepBehavior.MAX_SUBSTEPS)
	)
	assert_less_equal(sheep.global_position.distance_to(before_huge), capped + 0.01, "huge delta cannot teleport")
	assert_less_equal(
		Vector2(sheep.global_position.x - home.x, sheep.global_position.z - home.z).length(),
		SheepBehavior.WANDER_RADIUS + SheepBehavior.WALK_LEASH_MARGIN + 0.001,
		"huge delta cannot escape the leash"
	)
	var held: Vector3 = sheep.global_position
	sheep.advance_behavior(NAN, [], _context())
	sheep.advance_behavior(-3.0, [], _context())
	assert_eq(sheep.global_position, held, "invalid deltas are ignored")
	# Optional ground_height sampler snaps the walked sheep to terrain height.
	var grounded: ResourceNodeEntity = _sheep(9010, Vector3(-4.0, 0.0, -4.0))
	var context: Dictionary = _context()
	context["ground_height"] = func(_x: float, _z: float) -> float: return 1.25
	var grounded_moved: bool = false
	for _step: int in range(150):
		grounded.advance_behavior(0.1, [], context)
		if grounded.was_moving_this_tick():
			grounded_moved = true
			break
	assert_true(grounded_moved, "grounded sheep walked")
	assert_almost_eq(grounded.global_position.y, 1.25, 0.0001, "sampler height applied while walking")


func test_freed_carrier_is_pruned_and_visual_resets() -> void:
	var sheep: ResourceNodeEntity = _sheep(9004, Vector3(2.0, 0.0, -2.0))
	var temp_carrier := Node3D.new()
	temp_carrier.name = "TempCarrier"
	add_root_node(temp_carrier)
	sheep.set_carried_by(temp_carrier)
	assert_true(sheep.is_carried())
	assert_eq(sheep.get_visual_root().position, LivestockRules.get_carry_visual_offset())
	temp_carrier.free()
	assert_false(sheep.is_carried(), "freed carrier no longer counts as carried")
	assert_null(sheep.get_carrier())
	assert_eq(sheep.get_carrier_entity_id(), 0)
	# In the world the sheep node follows the carrier; after a freed carrier it
	# must re-home where it was left instead of walking back to its pickup spot.
	sheep.global_position = Vector3(7.0, 0.0, 4.0)
	sheep.advance_behavior(0.0, [], _context())
	assert_eq(sheep.get_visual_root().position, Vector3.ZERO, "stale carrier pruned on tick")
	assert_eq(sheep.get_behavior_mode(), &"graze")
	assert_true(
		sheep.get_home_position().distance_to(Vector3(7.0, 0.0, 4.0)) < 0.001,
		"stale carrier re-homes the sheep at its carried position"
	)
	# Non-sheep resource nodes never animate as sheep.
	var tree := ResourceNodeEntity.new()
	tree.setup_with_home(9005, &"tree", 40, Vector3.ZERO, &"pine")
	add_root_node(tree)
	assert_eq(tree.get_behavior_mode(), &"idle", "non-sheep nodes report idle")
	assert_eq(tree.get_owner_player_id(), 0)
	tree.set_carried_by(_worker_unit(9503))
	assert_false(tree.is_carried(), "only live sheep can be carried")


func test_unit_carry_task_state_and_speed_penalty() -> void:
	var worker: SkirmishUnitEntity = _worker_unit(9504)
	var base_speed: float = worker.get_move_speed()
	assert_almost_eq(base_speed, 4.4, 0.0001)
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE)
	assert_false(worker.is_carrying_sheep())
	# Approaching a sheep: carry task owns the target id and clears gather state.
	worker.order_gather(9001)
	worker.set_gather_phase(SkirmishUnitEntity.PHASE_HARVEST)
	worker.set_dropoff_id(123)
	worker.order_carry_sheep(77)
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_CARRY)
	assert_eq(worker.get_task(), SkirmishUnitEntity.TASK_CARRY)
	assert_eq(worker.get_task_target_id(), 77)
	assert_eq(worker.get_gather_phase(), &"")
	assert_eq(worker.get_dropoff_id(), 0)
	assert_true(worker.is_moving(), "walks toward the sheep")
	assert_false(worker.is_carrying_sheep(), "approaching is not carrying yet")
	assert_almost_eq(worker.get_move_speed(), base_speed, 0.0001, "no slowdown before pickup")
	# Picking up: carrying slows the worker and slows real movement steps.
	worker.set_carried_sheep_id(77)
	assert_true(worker.is_carrying_sheep())
	assert_eq(worker.get_carried_sheep_id(), 77)
	assert_almost_eq(worker.get_move_speed(), base_speed * 0.8, 0.0001, "carry speed multiplier")
	worker.global_position = Vector3.ZERO
	worker.rotation = Vector3.ZERO
	worker.order_move(Vector3(30.0, 0.0, 0.0))
	assert_true(worker.is_carrying_sheep(), "move order keeps the carried sheep link")
	assert_eq(worker.get_task(), SkirmishUnitEntity.TASK_MOVE)
	worker.advance_towards(Vector3(30.0, 0.0, 0.0), 0.5, 1.0)
	assert_almost_eq(worker.global_position.x, base_speed * 0.8, 0.001, "step uses slowed speed")
	# Stop clears only the task; the world drops the sheep via clear_carried_sheep.
	worker.order_stop()
	assert_eq(worker.get_task(), SkirmishUnitEntity.TASK_IDLE)
	assert_false(worker.is_moving())
	assert_true(worker.is_carrying_sheep(), "order_stop leaves the sheep linked for the world to drop")
	assert_eq(worker.get_carried_sheep_id(), 77)
	worker.clear_carried_sheep()
	assert_false(worker.is_carrying_sheep())
	assert_eq(worker.get_carried_sheep_id(), 0)
	assert_almost_eq(worker.get_move_speed(), base_speed, 0.0001, "speed restored after drop")
	worker.set_carried_sheep_id(-3)
	assert_eq(worker.get_carried_sheep_id(), 0, "negative ids normalise to none")
	worker.order_carry_sheep(0)
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_CARRY)
	assert_false(worker.is_moving(), "no target means no approach movement")
	# Ownership transfer clears any carried sheep and resets to idle.
	worker.set_carried_sheep_id(88)
	worker.order_move(Vector3(5.0, 0.0, 0.0))
	worker.set_owner_player_id(ENEMY)
	assert_eq(worker.owner_player_id, ENEMY)
	assert_false(worker.is_carrying_sheep(), "conversion clears carried sheep id")
	assert_eq(worker.get_task(), SkirmishUnitEntity.TASK_IDLE)


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "SheepPresentationWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _make_controller(world: SkirmishWorld) -> SkirmishAnimationController:
	var controller := SkirmishAnimationController.new()
	controller.name = "SheepAnimations"
	controller.set_auto_process(false)
	add_root_node(controller)
	controller.configure(world)
	return controller


func _expected_tracked(world: SkirmishWorld) -> int:
	return (
		world.get_units(PLAYER).size() + world.get_units(ENEMY).size()
		+ world.get_buildings(PLAYER).size() + world.get_buildings(ENEMY).size()
	)


func _world_sheep(world: SkirmishWorld) -> ResourceNodeEntity:
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"sheep" and node.is_live_animal():
			return node
	return null


func _selectable_sheep_count(world: SkirmishWorld) -> int:
	var count: int = 0
	for node: Node3D in world.get_selectables():
		if node.has_method("get_entity_kind") and StringName(node.call("get_entity_kind")) == &"resource_node" \
				and node.has_method("get_resource_kind") and StringName(node.call("get_resource_kind")) == &"sheep":
			count += 1
	return count


func _worker_for(world: SkirmishWorld, player_id: int) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			return unit
	return null


func test_controller_tracks_sheep_animators_without_changing_tracked_counts() -> void:
	var world: SkirmishWorld = await _create_world()
	var controller: SkirmishAnimationController = _make_controller(world)
	var expected_tracked: int = _expected_tracked(world)
	var sheep: ResourceNodeEntity = _world_sheep(world)
	assert_not_null(sheep, "test map spawns at least one sheep")
	if sheep == null:
		return
	var expected_animals: int = _selectable_sheep_count(world)
	assert_greater(float(expected_animals), 0.0)
	assert_eq(controller.get_tracked_count(), expected_tracked, "unit/building tracking unchanged")
	assert_eq(controller.get_tracked_animal_count(), expected_animals, "every selectable sheep tracked as animal")
	assert_false(controller.get_tracked_ids().has(sheep.entity_id), "sheep id kept out of unit/building ids")
	assert_null(controller.get_animator_for(sheep.entity_id), "no ProceduralAnimator for a sheep")
	var sheep_animator: SheepAnimator = controller.get_sheep_animator_for(sheep.entity_id)
	assert_not_null(sheep_animator, "sheep animator exposed")
	if sheep_animator == null:
		return
	assert_true(sheep_animator.is_bound(), "sheep animator bound to the entity visual root")
	assert_eq(sheep_animator.get_mode(), &"graze")
	var neck: Node3D = _pivot(sheep.get_visual_root(), "NeckPivot")
	var leg: Node3D = _pivot(sheep.get_visual_root(), "LegFL")
	assert_not_null(neck)
	assert_not_null(leg)
	var neck_before: Vector3 = neck.rotation
	for _i: int in range(6):
		controller.advance(0.1)
	assert_true(neck.rotation.x > 0.25, "controller.advance drives graze pose (%.2f rad)" % neck.rotation.x)
	assert_false(neck.rotation.is_equal_approx(neck_before), "pivot transform changes over time")
	# Carried sheep leaves get_selectables, but tracking persists and mode flips.
	var worker: SkirmishUnitEntity = _worker_for(world, PLAYER)
	assert_not_null(worker, "player has a worker")
	if worker != null:
		sheep.set_carried_by(worker)
		assert_false(world.get_selectables().has(sheep), "carried sheep excluded from selectables")
		controller.advance(0.1)
		assert_eq(controller.get_tracked_animal_count(), expected_animals, "carried sheep stays tracked")
		assert_eq(controller.get_sheep_animator_for(sheep.entity_id), sheep_animator)
		assert_eq(sheep_animator.get_mode(), &"carried")
		for _i: int in range(25):
			controller.advance(0.1)
		assert_true(float(sheep_animator.get_pivot_snapshot()["ewe_roll"]) < -0.5, "carried pose applied")
		assert_eq(controller.get_tracked_count(), expected_tracked, "counts stay independent")
		sheep.clear_carried_by()
		controller.advance(0.1)
		assert_eq(sheep_animator.get_mode(), &"graze")
	# Visibility provider pauses animation without dropping the record.
	controller.set_visibility_provider(func(_center: Vector3, _radius: float) -> bool: return false)
	var frozen_x: float = neck.rotation.x
	for _i: int in range(5):
		controller.advance(0.1)
	assert_almost_eq(neck.rotation.x, frozen_x, 0.0001, "hidden sheep skips animator.advance")
	assert_eq(controller.get_tracked_animal_count(), expected_animals, "hidden sheep stays tracked")
	controller.clear_visibility_provider()
	controller.advance(0.1)
	assert_true(not is_equal_approx(neck.rotation.x, frozen_x), "resumes when visible again")
	# A struck sheep's alert/flee modes flow through the controller to the animator.
	sheep.set_home_position(sheep.global_position)
	sheep.apply_damage(5.0)
	controller.advance(0.1)
	assert_eq(sheep_animator.get_mode(), &"alert", "controller plays alert pose for struck sheep")
	sheep.note_threat(sheep.global_position + Vector3(0.0, 0.0, 1.0))
	for _step: int in range(20):
		world.advance(0.1)
		controller.advance(0.1)
		if sheep.get_behavior_mode() == &"flee":
			break
	assert_eq(sheep.get_behavior_mode(), &"flee", "struck sheep enters flee mode")
	assert_eq(sheep_animator.get_mode(), &"flee", "controller forwards flee mode to the animator")
	# visual_rebuilt (alive -> carcass) re-binds and falls back to static pose.
	assert_true(sheep.apply_damage(1000.0))
	assert_false(sheep_animator.is_bound(), "carcass swap leaves no bindable pivots")
	assert_eq(controller.get_sheep_animator_for(sheep.entity_id), sheep_animator, "record survives rebuild")
	assert_eq(controller.get_tracked_animal_count(), expected_animals)
	controller.advance(0.1)
	assert_eq(controller.get_tracked_count(), expected_tracked)
	# entity_removed retires only the animal record.
	world.entity_removed.emit(sheep.entity_id)
	assert_null(controller.get_sheep_animator_for(sheep.entity_id), "removed sheep retired")
	assert_eq(controller.get_tracked_animal_count(), expected_animals - 1)
	assert_eq(controller.get_tracked_count(), expected_tracked, "unit/building records untouched")
	controller.detach_all()
	assert_eq(controller.get_tracked_animal_count(), 0, "detach clears animal records")
	assert_eq(controller.get_tracked_count(), 0)
	assert_null(controller.get_world())


func test_review_scene_builds_all_pose_stages() -> void:
	var packed: PackedScene = load("res://scenes/bootstrap/sheep_review.tscn") as PackedScene
	assert_not_null(packed, "sheep review scene loads")
	if packed == null:
		return
	var review: SheepReview = packed.instantiate() as SheepReview
	add_root_node(review)
	await get_scene_tree().process_frame
	assert_not_null(review, "review root uses SheepReview script")
	assert_eq(review.get_focus_pose(), &"")
	var poses: Array[StringName] = review.get_stage_poses()
	assert_eq(poses.size(), 5, "five pose stages built")
	for pose: StringName in [&"graze", &"look", &"walk", &"carried", &"carcass"]:
		var stage: Node3D = review.get_stage(pose)
		assert_not_null(stage, "stage %s exists" % String(pose))
		if stage == null:
			continue
		assert_true(stage.get_child_count() >= 2, "stage %s has model and label" % String(pose))
		assert_not_null(stage.find_child("PoseLabel", true, false), "stage %s labelled" % String(pose))
	# Rendered poses actually differ: graze lowers the head, look raises it.
	var graze_stage: Node3D = review.get_stage(&"graze")
	var look_stage: Node3D = review.get_stage(&"look")
	var graze_neck: Node3D = _pivot(graze_stage, "NeckPivot")
	var look_neck: Node3D = _pivot(look_stage, "NeckPivot")
	assert_not_null(graze_neck)
	assert_not_null(look_neck)
	if graze_neck != null and look_neck != null:
		assert_greater(graze_neck.rotation.x, 0.6, "graze stage head lowered")
		assert_true(look_neck.rotation.x < graze_neck.rotation.x - 0.5, "look stage head lifted")
	var carried_stage: Node3D = review.get_stage(&"carried")
	assert_not_null(carried_stage.find_child("CarriedRig", true, false), "carried stage has worker rig")
	assert_not_null(_pivot(carried_stage, "NeckPivot"), "carried sheep uses the pivoted model")
	var carcass_stage: Node3D = review.get_stage(&"carcass")
	assert_not_null(carcass_stage.find_child("CarcassBody", true, false), "carcass stage uses the carcass model")
	assert_null(carcass_stage.find_child("NeckPivot", true, false), "carcass stage is static")
