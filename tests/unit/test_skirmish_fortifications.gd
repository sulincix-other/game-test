extends "res://tests/framework/test_case.gd"
## Unit tests for fortification primitives: upgrade health state, building
## definitions, BuildingEntity upgrade lifecycle and wall movement blocking.

func _building_def(
	id: StringName,
	upgrades_to: StringName = &"",
	buildable: bool = true
) -> BuildingDefinition:
	var definition := BuildingDefinition.new()
	definition.building_id = id
	definition.display_name = "Synth %s" % String(id)
	definition.model_key = &"building.campfire"
	definition.role_summary = "Synthetic role for %s." % String(id)
	definition.max_health = 300.0
	definition.footprint = Vector2(2.2, 2.2)
	definition.wood_cost = 10
	definition.build_time_seconds = 4.0
	definition.buildable = buildable
	definition.upgrades_to = upgrades_to
	return definition


func _unit_def() -> UnitDefinition:
	var definition := UnitDefinition.new()
	definition.unit_id = &"unit.test_runner"
	definition.display_name = "Test Runner"
	definition.role = &"infantry"
	definition.model_key = &"unit.militia"
	definition.max_health = 50.0
	definition.move_speed = 4.0
	definition.attack_range = 1.5
	return definition


func test_unit_state_upgrade_max_health_and_definition_fields() -> void:
	var state := UnitState.new(1, 100.0)
	var events: Array[Vector2] = []
	state.health_changed.connect(func(current: float, maximum: float) -> void:
		events.append(Vector2(current, maximum)))
	state.apply_damage(50.0)
	assert_almost_eq(state.get_current_health(), 50.0)
	state.upgrade_max_health(220.0)
	assert_almost_eq(state.get_max_health(), 220.0)
	assert_almost_eq(state.get_current_health(), 220.0, 0.001, "default upgrade heals to full")
	assert_true(state.is_alive())
	assert_eq(events.size(), 2)
	assert_eq(events[1], Vector2(220.0, 220.0))
	state.apply_damage(110.0)
	state.upgrade_max_health(760.0, false)
	assert_almost_eq(state.get_max_health(), 760.0)
	assert_almost_eq(state.get_current_health(), 380.0, 0.001, "non-healing keeps health ratio")
	assert_true(state.is_alive())
	state.upgrade_max_health(0.0)
	state.upgrade_max_health(NAN)
	assert_almost_eq(state.get_max_health(), 760.0, 0.001, "invalid ceilings ignored")
	state.apply_damage(1000.0)
	assert_false(state.is_alive())
	state.upgrade_max_health(1000.0)
	assert_false(state.is_alive(), "upgrade never revives a dead state")
	assert_almost_eq(state.get_current_health(), 0.0)
	# BuildingDefinition upgrade flags and validation.
	var base: BuildingDefinition = _building_def(&"building.synth_base", &"building.synth_tier2")
	assert_true(base.is_valid())
	assert_true(base.buildable)
	assert_false(base.blocks_movement)
	var tier2: BuildingDefinition = _building_def(&"building.synth_tier2", &"building.synth_tier3", false)
	tier2.blocks_movement = true
	assert_true(tier2.is_valid())
	var self_upgrade: BuildingDefinition = _building_def(&"building.synth_self", &"building.synth_self")
	assert_false(self_upgrade.is_valid(), "self upgrade invalid")
	assert_true(" ".join(self_upgrade.validate()).contains("itself"))
	self_upgrade.upgrades_to = &"building.unknown"
	assert_true(self_upgrade.is_valid(), "unknown target is registry-level validation")


func test_building_entity_upgrade_lifecycle_and_visual_swap() -> void:
	var base: BuildingDefinition = _building_def(&"building.synth_base", &"building.synth_tier2")
	var target: BuildingDefinition = _building_def(&"building.synth_tier2", &"building.synth_tier3", false)
	target.max_health = 620.0
	target.footprint = Vector2(2.8, 2.8)
	target.model_key = &"building.watchtower"
	var site_id: int = 77
	var site := BuildingEntity.new()
	site.setup(site_id, base, 1, false)
	add_root_node(site)
	assert_false(site.begin_upgrade(target), "unconstructed building cannot upgrade")
	var building := BuildingEntity.new()
	building.setup(78, base, 1, true)
	add_root_node(building)
	assert_false(building.begin_upgrade(null))
	building.set_selected(true)
	assert_null(building.get_upgrade_target_definition())
	assert_eq(building.get_upgrade_target_id(), &"")
	assert_false(building.is_upgrading())
	assert_true(building.begin_upgrade(target))
	assert_true(building.is_upgrading())
	assert_true(building.is_constructed(), "upgrade keeps constructed state")
	assert_almost_eq(building.get_upgrade_progress(), 0.0)
	assert_eq(building.get_upgrade_target_id(), &"building.synth_tier2")
	assert_eq(building.get_upgrade_target_definition(), target)
	assert_false(building.begin_upgrade(target), "cannot restart an active upgrade")
	assert_false(building.advance_upgrade(0.5), "halfway is not complete")
	assert_almost_eq(building.get_upgrade_progress(), 0.5)
	assert_true(building.advance_upgrade(0.75), "0.5 + 0.75 completes")
	assert_almost_eq(building.get_upgrade_progress(), 1.0, 0.0001, "progress clamps to 1.0")
	assert_true(building.is_upgrading(), "world completes the swap explicitly")
	assert_true(building.complete_upgrade())
	assert_eq(building.definition, target)
	assert_eq(building.get_definition().building_id, &"building.synth_tier2")
	assert_eq(building.get_display_name(), "Synth building.synth_tier2")
	assert_false(building.is_upgrading())
	assert_almost_eq(building.get_upgrade_progress(), 0.0)
	assert_eq(building.get_upgrade_target_id(), &"")
	assert_null(building.get_upgrade_target_definition())
	assert_almost_eq(building.get_health(), 620.0)
	assert_almost_eq(building.get_max_health(), 620.0)
	assert_almost_eq(building.get_footprint_radius(), 1.4)
	assert_true(building.is_selected(), "selection survives visual rebuild")
	assert_almost_eq(building.get_state().get_health_ratio(), 1.0)
	assert_greater(float(building.get_visual_root().get_child_count()), 0.0, "new tier visual exists")
	assert_false(building.complete_upgrade(), "no double completion")
	var dead := BuildingEntity.new()
	dead.setup(79, base, 1, true)
	add_root_node(dead)
	dead.get_state().apply_damage(10000.0)
	assert_false(dead.begin_upgrade(target), "dead building cannot upgrade")


func test_unit_movement_blocker_stops_and_slides() -> void:
	# Wall rectangle centred on the origin: x in [-0.5, 0.5], z in [-1.0, 1.0].
	var wall_check := func(x: float, z: float) -> bool:
		return x >= -0.5 and x <= 0.5 and z >= -1.0 and z <= 1.0
	var unit := SkirmishUnitEntity.new()
	unit.setup(90, _unit_def(), 1)
	add_root_node(unit)
	unit.set_movement_blocker(wall_check)
	# Head-on approach: cannot cross, reports blocked and stops moving.
	unit.global_position = Vector3(-2.0, 0.0, 0.0)
	var stopped := false
	for _i: int in range(60):
		unit.advance_towards(Vector3(2.0, 0.0, 0.0), 0.0, 0.1)
		assert_false(bool(wall_check.call(unit.global_position.x, unit.global_position.z)), "never enters wall")
		if unit.was_step_blocked():
			stopped = true
	assert_true(stopped, "head-on step reports blocked")
	assert_true(unit.is_movement_blocked())
	assert_almost_eq(unit.global_position.x, -0.8, 0.01, "stops before the illegal step")
	assert_false(unit.is_moving())
	# Diagonal approach hits the wall edge and slides along it on the free axis.
	unit.global_position = Vector3(-2.0, 0.0, -2.0)
	var slid_z: float = -2.0
	var saw_slide_block: bool = false
	var slide_facing: float = 99.0
	for _i: int in range(12):
		var before := unit.global_position
		unit.advance_towards(Vector3(2.0, 0.0, 2.0), 0.0, 0.1)
		assert_false(bool(wall_check.call(unit.global_position.x, unit.global_position.z)), "never enters wall while sliding")
		if unit.was_step_blocked():
			saw_slide_block = true
			if slide_facing > 90.0 and unit.global_position.z > before.z + 0.001:
				slide_facing = unit.rotation.y
		if unit.global_position.x > -0.7 and unit.global_position.x <= -0.5 + 0.0001:
			assert_true(unit.global_position.z > slid_z, "slides along the free axis")
		slid_z = maxf(slid_z, unit.global_position.z)
	assert_true(saw_slide_block)
	assert_true(unit.is_movement_blocked())
	assert_greater(unit.global_position.z, -2.0 + 0.2, "diagonal slide made progress")
	assert_almost_eq(slide_facing, 0.0, 0.001, "facing follows actual +Z slide")
	# Removing the blocker restores the exact unblocked straight-line behaviour.
	unit.set_movement_blocker(Callable())
	unit.global_position = Vector3(-2.0, 0.0, 0.0)
	var arrived: bool = false
	for _i: int in range(30):
		arrived = unit.advance_towards(Vector3(2.0, 0.0, 0.0), 0.0, 0.1)
		if arrived:
			break
	assert_true(arrived, "no blocker lets the unit cross freely")
	assert_almost_eq(unit.global_position.x, 2.0, 0.05)
	assert_false(unit.was_step_blocked())
	assert_false(unit.is_movement_blocked())
