extends "res://tests/framework/test_case.gd"
## Headless unit tests for VisibilityService (two-viewer fog manager).

const BOUNDS_20: Rect2 = Rect2(0.0, 0.0, 20.0, 20.0)


class StubUnit extends Node3D:
	var entity_id: int = 0
	var alive: bool = true
	var vision: float = 6.0
	var constructed: bool = true

	func get_entity_id() -> int:
		return entity_id

	func is_alive() -> bool:
		return alive

	func is_constructed() -> bool:
		return constructed

	func get_vision_range() -> float:
		return vision


class StubWorld extends Node3D:
	var units: Dictionary = {}
	var buildings: Dictionary = {}

	func get_units(player_id: int) -> Array:
		return units.get(player_id, []) as Array

	func get_buildings(player_id: int) -> Array:
		return buildings.get(player_id, []) as Array


func test_disabled_service_reports_everything_visible() -> void:
	var service := VisibilityService.new()
	service.configure(BOUNDS_20, false, false, 2.0)
	assert_false(service.is_enabled())
	assert_true(service.is_position_visible(1, Vector3(100, 0, 100)), "disabled -> visible anywhere")
	assert_true(service.is_position_explored(1, Vector3(100, 0, 100)))
	assert_eq(service.get_state_at(1, Vector3(5, 0, 5)), FogGrid.STATE_VISIBLE)
	assert_true(service.is_entity_visible(1, 2, Vector3(100, 0, 100)), "disabled -> enemies visible")
	assert_true(service.is_entity_visible(1, 0, Vector3(NAN, 0, 0)), "disabled -> visible regardless")
	assert_not_null(service.get_grid(1), "grids exist even when disabled")
	assert_not_null(service.get_grid(2))
	service.begin_update()
	service.add_vision_source(1, Vector3(10, 0, 10), 5.0)
	assert_false(service.commit_update(), "disabled service never commits changes")
	assert_eq(service.get_grid(1).get_visible_cell_count(), 0, "disabled service does no grid work")


func test_enabled_service_per_viewer_visibility_and_revisions() -> void:
	var service := VisibilityService.new()
	service.configure(BOUNDS_20, true, false, 2.0)
	assert_true(service.is_enabled())
	assert_not_null(service.get_grid(1))
	assert_not_null(service.get_grid(2))
	assert_false(service.is_position_visible(1, Vector3(10, 0, 10)), "starts unexplored")
	assert_false(service.is_position_explored(1, Vector3(10, 0, 10)))
	assert_eq(service.get_state_at(1, Vector3(10, 0, 10)), FogGrid.STATE_UNEXPLORED)
	var rev1_before: int = service.get_revision(1)
	service.begin_update()
	service.add_vision_source(1, Vector3(10, 0, 10), 5.0)
	service.add_vision_source(1, Vector3(2, 0, 2), 0.0)
	service.add_vision_source(1, Vector3(2, 0, 2), -3.0)
	service.add_vision_source(1, Vector3(NAN, 0, 2), 4.0)
	service.add_vision_source(3, Vector3(10, 0, 10), 5.0)
	service.add_vision_source(2, Vector3(1, 0, 1), 1.0)
	assert_true(service.commit_update(), "first pass changes grids")
	assert_true(service.is_position_visible(1, Vector3(10, 0, 10)), "viewer 1 sees own source")
	assert_false(service.is_position_visible(2, Vector3(10, 0, 10)), "viewer 2 does not share vision")
	assert_true(service.is_position_visible(2, Vector3(1, 0, 1)), "viewer 2 sees its own source")
	assert_greater(float(service.get_revision(1)), float(rev1_before), "revision bumped")
	assert_eq(service.get_revision(3), 0, "unknown viewer revision 0")
	assert_null(service.get_grid(3), "unknown viewer has no grid")
	# Identical second pass does not change state or revision.
	service.begin_update()
	service.add_vision_source(1, Vector3(10, 0, 10), 5.0)
	service.add_vision_source(2, Vector3(1, 0, 1), 1.0)
	assert_false(service.commit_update(), "same visibility -> no revision change")
	# Leaving an area dims it to EXPLORED (remembered, not visible).
	service.begin_update()
	service.add_vision_source(1, Vector3(1, 0, 1), 2.0)
	assert_true(service.commit_update())
	assert_false(service.is_position_visible(1, Vector3(10, 0, 10)), "left area no longer visible")
	assert_true(service.is_position_explored(1, Vector3(10, 0, 10)), "left area stays explored")
	assert_eq(service.get_state_at(1, Vector3(10, 0, 10)), FogGrid.STATE_EXPLORED)
	# Viewer 2 still remembers its earlier lit cell even without new sources.
	service.begin_update()
	service.commit_update()
	assert_false(service.is_position_visible(2, Vector3(1, 0, 1)))
	assert_true(service.is_position_explored(2, Vector3(1, 0, 1)))


func test_entity_visibility_rules_and_non_finite_positions() -> void:
	var service := VisibilityService.new()
	service.configure(BOUNDS_20, true, false, 2.0)
	service.begin_update()
	service.add_vision_source(1, Vector3(10, 0, 10), 4.0)
	service.commit_update()
	assert_true(service.is_entity_visible(1, 1, Vector3(1, 0, 1)), "own entities always visible")
	assert_true(service.is_entity_visible(1, 1, Vector3(NAN, 0, 0)), "own entities visible even with bad pos")
	assert_true(service.is_entity_visible(1, 2, Vector3(10, 0, 10)), "enemy in visible cell")
	assert_false(service.is_entity_visible(1, 2, Vector3(1, 0, 1)), "enemy in unexplored cell hidden")
	assert_false(service.is_entity_visible(1, 0, Vector3(1, 0, 1)), "neutral in unexplored cell hidden")
	assert_true(service.is_entity_visible(1, 0, Vector3(10, 0, 10)), "neutral in visible cell")
	assert_false(service.is_position_visible(1, Vector3(NAN, 0, 0)), "non-finite position hidden")
	assert_false(service.is_position_explored(1, Vector3(INF, 0, 0)), "non-finite position not explored")
	assert_eq(service.get_state_at(1, Vector3(NAN, 0, 0)), FogGrid.STATE_UNEXPLORED)


func test_start_explored_keeps_everything_dimmed_until_lit() -> void:
	var service := VisibilityService.new()
	service.configure(BOUNDS_20, true, true, 2.0)
	assert_true(service.is_position_explored(2, Vector3(15, 0, 15)), "start explored remembered")
	assert_false(service.is_position_visible(2, Vector3(15, 0, 15)), "start explored not visible")
	assert_eq(service.get_state_at(2, Vector3(15, 0, 15)), FogGrid.STATE_EXPLORED)
	assert_false(service.is_entity_visible(2, 1, Vector3(15, 0, 15)), "enemies still need vision")
	service.begin_update()
	service.add_vision_source(2, Vector3(15, 0, 15), 3.0)
	assert_true(service.commit_update())
	assert_true(service.is_position_visible(2, Vector3(15, 0, 15)))
	assert_true(service.is_position_explored(2, Vector3(1, 0, 1)), "rest stays explored")


func test_update_from_world_collects_units_and_constructed_buildings() -> void:
	var world := StubWorld.new()
	add_root_node(world)
	var unit: StubUnit = _add_stub(world, 7, Vector3(4, 0, 4), 5.0, true, true)
	var dead_unit: StubUnit = _add_stub(world, 3, Vector3(16, 0, 16), 5.0, false, true)
	var construction_site: StubUnit = _add_stub(world, 4, Vector3(16, 0, 4), 6.0, true, false)
	var tower: StubUnit = _add_stub(world, 9, Vector3(4, 0, 16), 4.0, true, true)
	world.units = {1: [dead_unit, unit]}
	world.buildings = {1: [construction_site, tower]}
	var service := VisibilityService.new()
	service.configure(BOUNDS_20, true, false, 2.0)
	assert_true(service.update_from_world(world), "sources reveal cells")
	assert_true(service.is_position_visible(1, Vector3(4, 0, 4)), "alive unit reveals")
	assert_true(service.is_position_visible(1, Vector3(4, 0, 16)), "constructed building reveals")
	assert_false(service.is_position_visible(1, Vector3(16, 0, 16)), "dead unit provides no vision")
	assert_false(service.is_position_visible(1, Vector3(16, 0, 4)), "construction site provides no vision")
	assert_false(service.is_position_visible(2, Vector3(4, 0, 4)), "other viewer stays dark")
	assert_false(service.update_from_world(null), "null world is safe")
	assert_false(service.update_from_world(world), "unchanged pass reports false")


func _add_stub(
	world: StubWorld, id: int, pos: Vector3, vision: float, alive: bool, constructed: bool
) -> StubUnit:
	var unit := StubUnit.new()
	unit.entity_id = id
	unit.position = pos
	unit.vision = vision
	unit.alive = alive
	unit.constructed = constructed
	world.add_child(unit)
	return unit
