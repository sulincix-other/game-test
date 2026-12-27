extends "res://tests/framework/test_case.gd"
## AtmosphereDirector + ContactShadowField contract: map-scaled shadow cascade,
## PSSM split/penumbra tuning, clamp bounds, contact blob counts, unit radius
## classes and freed-node safety.

const MAP_SIZE: Vector2 = Vector2(72.0, 66.0)


class FakeMap:
	extends Node3D
	var definition: MapDefinition = null


class FakeBuilding:
	extends Node3D
	var building_id: StringName = &"building.barracks"
	var footprint: Vector2 = Vector2(4.0, 3.0)

	func get_definition() -> Dictionary:
		return {"building_id": building_id, "footprint": footprint}


class FakeUnit:
	extends Node3D
	var unit_id: StringName = &"unit.swordsman"

	func get_definition() -> Dictionary:
		return {"unit_id": unit_id}


class FakeWorld:
	extends Node3D
	var units: Array = []
	var buildings: Array = []
	var trees: Array = []

	func get_active_player_ids() -> Array[int]:
		var ids: Array[int] = [1]
		return ids

	func get_units(_player_id: int) -> Array:
		return units

	func get_buildings(_player_id: int) -> Array:
		return buildings

	func get_tree_nodes() -> Array:
		return trees


func _make_definition(size: Vector2) -> MapDefinition:
	var definition := MapDefinition.new()
	definition.ground_size = size
	return definition


func _make_tree(node_name: String) -> Node3D:
	var tree := Node3D.new()
	tree.name = node_name
	var canopy := Node3D.new()
	canopy.name = "Canopy"
	tree.add_child(canopy)
	return tree


func _make_holder(size: Vector2, with_world: bool = false) -> Dictionary:
	var holder := Node3D.new()
	holder.name = "AtmosphereTestHolder"
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = false
	holder.add_child(sun)
	var map := FakeMap.new()
	map.name = "TestValley"
	map.definition = _make_definition(size)
	var forests := Node3D.new()
	forests.name = "Forests"
	var map_tree: Node3D = _make_tree("DecoTree_00")
	forests.add_child(map_tree)
	map.add_child(forests)
	holder.add_child(map)
	var world: FakeWorld = null
	if with_world:
		world = FakeWorld.new()
		world.name = "SkirmishWorld"
		holder.add_child(world)
	var env := AtmosphereDirector.new()
	env.name = "WorldEnvironment"
	holder.add_child(env)
	add_root_node(holder)
	return {
		"holder": holder, "sun": sun, "map": map, "world": world, "env": env,
		"map_tree": map_tree,
	}


func test_shadow_setup_tracks_map_size_and_clamps() -> void:
	var ctx: Dictionary = _make_holder(MAP_SIZE)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var sun: DirectionalLight3D = ctx["sun"] as DirectionalLight3D
	var env: AtmosphereDirector = ctx["env"] as AtmosphereDirector
	var map: FakeMap = ctx["map"] as FakeMap
	var expected: float = clampf(MAP_SIZE.length() * AtmosphereDirector.SHADOW_DISTANCE_RATIO, AtmosphereDirector.SHADOW_DISTANCE_MIN, AtmosphereDirector.SHADOW_DISTANCE_MAX)
	assert_true(sun.shadow_enabled, "director enables sun shadows")
	assert_eq(sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "four PSSM splits")
	assert_almost_eq(sun.directional_shadow_split_1, AtmosphereDirector.SPLIT_1, 0.0001, "split 1")
	assert_almost_eq(sun.directional_shadow_split_2, AtmosphereDirector.SPLIT_2, 0.0001, "split 2")
	assert_almost_eq(sun.directional_shadow_split_3, AtmosphereDirector.SPLIT_3, 0.0001, "split 3")
	assert_true(sun.directional_shadow_blend_splits, "split blending enabled")
	assert_almost_eq(sun.directional_shadow_fade_start, AtmosphereDirector.FADE_START, 0.0001, "cascade fade start")
	assert_almost_eq(sun.shadow_blur, AtmosphereDirector.SHADOW_BLUR, 0.0001, "shadow blur")
	assert_almost_eq(sun.light_angular_distance, AtmosphereDirector.LIGHT_ANGULAR_DISTANCE, 0.0001, "penumbra angular distance")
	assert_almost_eq(sun.shadow_bias, AtmosphereDirector.SHADOW_BIAS, 0.0001, "shadow bias")
	assert_almost_eq(sun.shadow_normal_bias, AtmosphereDirector.SHADOW_NORMAL_BIAS, 0.0001, "normal bias")
	assert_almost_eq(sun.shadow_opacity, 1.0, 0.0001, "full shadow opacity")
	assert_almost_eq(sun.directional_shadow_max_distance, expected, 0.01, "shadow distance from map diagonal")
	assert_almost_eq(env.get_effective_shadow_distance(), expected, 0.01, "director reports effective distance")
	# Small maps clamp to the minimum distance.
	map.definition = _make_definition(Vector2(8.0, 8.0))
	env._process(AtmosphereDirector.RECHECK_INTERVAL + 0.1)
	assert_almost_eq(sun.directional_shadow_max_distance, AtmosphereDirector.SHADOW_DISTANCE_MIN, 0.01, "small map clamps to min")
	# Huge maps clamp to the maximum distance.
	map.definition = _make_definition(Vector2(320.0, 320.0))
	env._process(AtmosphereDirector.RECHECK_INTERVAL + 0.1)
	assert_almost_eq(sun.directional_shadow_max_distance, AtmosphereDirector.SHADOW_DISTANCE_MAX, 0.01, "huge map clamps to max")
	# Unchanged extents do not re-apply the setup.
	sun.directional_shadow_max_distance = 101.0
	env._process(AtmosphereDirector.RECHECK_INTERVAL + 0.1)
	assert_almost_eq(sun.directional_shadow_max_distance, 101.0, 0.01, "unchanged extent keeps manual value")
	# Mid-size maps scale linearly with the diagonal again.
	map.definition = _make_definition(Vector2(100.0, 100.0))
	env._process(AtmosphereDirector.RECHECK_INTERVAL + 0.1)
	assert_almost_eq(sun.directional_shadow_max_distance, Vector2(100.0, 100.0).length() * AtmosphereDirector.SHADOW_DISTANCE_RATIO, 0.05, "mid map scales with diagonal")


func test_contact_field_counts_units_buildings_and_trees() -> void:
	var ctx: Dictionary = _make_holder(MAP_SIZE, true)
	var holder: Node3D = ctx["holder"] as Node3D
	var world: FakeWorld = ctx["world"] as FakeWorld
	var env: AtmosphereDirector = ctx["env"] as AtmosphereDirector
	for index: int in range(3):
		var tree: Node3D = _make_tree("Tree_%d" % index)
		holder.add_child(tree)
		world.trees.append(tree)
	var building := FakeBuilding.new()
	building.name = "Barracks"
	building.building_id = &"building.barracks"
	holder.add_child(building)
	world.buildings.append(building)
	var campfire := FakeBuilding.new()
	campfire.name = "Campfire"
	campfire.building_id = &"building.campfire"
	campfire.footprint = Vector2(1.0, 1.0)
	holder.add_child(campfire)
	world.buildings.append(campfire)
	var hero := FakeUnit.new()
	hero.name = "Hero"
	hero.unit_id = &"hero.knight"
	holder.add_child(hero)
	var worker := FakeUnit.new()
	worker.name = "Worker"
	worker.unit_id = &"unit.worker"
	holder.add_child(worker)
	world.units.append(hero)
	world.units.append(worker)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var field: ContactShadowField = env.get_contact_field()
	assert_not_null(field, "director spawns the contact shadow field")
	if field == null:
		return
	assert_eq(field.name, AtmosphereDirector.FIELD_NODE_NAME, "field node keeps its name")
	assert_eq(field.get_static_shadow_count(), 6, "map tree + 3 world trees + 2 buildings")
	assert_eq(field.get_tracked_unit_count(), 2, "two tracked units")
	assert_eq(field.get_shadow_instance_count(), 8, "static + unit instances")
	assert_eq(field.get_visible_shadow_count(), 8, "all instances written")
	assert_almost_eq(field.call("_unit_radius", hero), ContactShadowField.HERO_RADIUS, 0.001, "hero radius")
	assert_almost_eq(field.call("_unit_radius", worker), ContactShadowField.WORKER_RADIUS, 0.001, "worker radius")
	var cavalry := FakeUnit.new()
	cavalry.unit_id = &"unit.cavalry"
	assert_almost_eq(field.call("_unit_radius", cavalry), ContactShadowField.MOUNTED_RADIUS, 0.001, "mounted radius")
	cavalry.free()
	var militia := FakeUnit.new()
	militia.unit_id = &"unit.militia"
	assert_almost_eq(field.call("_unit_radius", militia), ContactShadowField.UNIT_RADIUS, 0.001, "infantry radius")
	militia.free()
	# Removing a unit drops its instance after the next refresh tick.
	world.units.erase(worker)
	field._process(ContactShadowField.REFRESH_INTERVAL + 0.05)
	assert_eq(field.get_tracked_unit_count(), 1, "removed unit untracked")
	assert_eq(field.get_visible_shadow_count(), 7, "visible instances shrink with units")


func test_contact_field_handles_freed_units_and_null_setup() -> void:
	var ctx: Dictionary = _make_holder(MAP_SIZE, true)
	var holder: Node3D = ctx["holder"] as Node3D
	var world: FakeWorld = ctx["world"] as FakeWorld
	var env: AtmosphereDirector = ctx["env"] as AtmosphereDirector
	var unit := FakeUnit.new()
	unit.name = "DoomedUnit"
	holder.add_child(unit)
	world.units.append(unit)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var field: ContactShadowField = env.get_contact_field()
	assert_not_null(field, "field created")
	if field == null:
		return
	var static_before: int = field.get_static_shadow_count()
	assert_eq(field.get_visible_shadow_count(), static_before + 1, "unit instance visible before free")
	# Free the node while the world still lists it: refreshes and writes must not
	# error on the freed reference and must drop its shadow slot.
	unit.free()
	field.call("_write_units")
	assert_eq(field.get_visible_shadow_count(), static_before, "freed unit skipped on write")
	field._process(ContactShadowField.REFRESH_INTERVAL + 0.05)
	assert_eq(field.get_tracked_unit_count(), 0, "freed unit pruned on refresh")
	assert_eq(field.get_visible_shadow_count(), static_before, "static blobs preserved after free")
	# Null setup stays safe and empty.
	var lone := ContactShadowField.new()
	lone.name = "LoneContactField"
	add_root_node(lone)
	lone.configure(null, null)
	assert_eq(lone.get_shadow_instance_count(), 0, "null setup tracks nothing")
	assert_eq(lone.get_visible_shadow_count(), 0, "null setup writes nothing")
	lone._process(ContactShadowField.REFRESH_INTERVAL + 0.05)
	assert_eq(lone.get_visible_shadow_count(), 0, "null setup process is a no-op")


func test_director_without_sun_or_map_is_safe() -> void:
	var env := AtmosphereDirector.new()
	env.name = "LoneDirector"
	add_root_node(env)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_null(env.get_contact_field(), "no field without world/map siblings")
	assert_almost_eq(env.get_effective_shadow_distance(), 0.0, 0.001, "no shadow distance without sun")
	env._process(AtmosphereDirector.RECHECK_INTERVAL + 0.1)
	assert_null(env.get_contact_field(), "recheck without siblings stays safe")
