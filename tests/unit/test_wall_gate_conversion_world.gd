extends "res://tests/framework/test_case.gd"
## Real-play wall->gate conversion coverage: wall lines are dragged through
## request_build_wall_line (free-angle evenly spaced segments, terrain Y),
## constructed by workers, then converted through get_upgrade_options /
## request_upgrade_building and ticked to completion. Covers straight and
## diagonal 2/3/4+ segment lines, overlapping drag spacing, stone tiers
## reached by in-place upgrades, wooden palisades (no gate) and age gating.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const STONE_WALL: StringName = &"building.stone_wall"
const REINFORCED_WALL: StringName = &"building.reinforced_wall"
const GREAT_WALL: StringName = &"building.great_wall"
const WOODEN_WALL: StringName = &"building.wooden_wall"
const TICK: float = 1.0 / 20.0


func _make_world(age_id: String) -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "WallGateWorld"
	add_root_node(world)
	world.configure(map, {}, {"auto_attack_enabled": false, "fog_of_war_enabled": false})
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.set_match_options({"starting_age_id": age_id})
	world.start_match()
	var inventory: ResourceInventory = world._economies[1] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory.add(kind, 5000)
	# Stone Wall requires a completed Wooden Wall.
	var prerequisite_spot: Vector3 = _find_open_spot(world, 4.0)
	world._spawn_building(1, WOODEN_WALL, prerequisite_spot, true, 0.0)
	return world


func _find_open_spot(world: SkirmishWorld, clearance: float) -> Vector3:
	for ring: int in range(4, 40):
		for step: int in range(0, 24):
			var angle: float = TAU * float(step) / 24.0
			var x: float = cos(angle) * float(ring)
			var z: float = sin(angle) * float(ring)
			var bounds: Rect2 = world.get_bounds().grow(-clearance)
			if not bounds.has_point(Vector2(x, z)):
				continue
			var clear: bool = true
			for probe: Vector2 in [Vector2.ZERO, Vector2(clearance, 0), Vector2(-clearance, 0), Vector2(0, clearance), Vector2(0, -clearance)]:
				if world.is_position_blocked_for_unit(x + probe.x, z + probe.y, 1.0, &"land"):
					clear = false
					break
			if clear:
				for building: BuildingEntity in world._building_entities:
					if Vector2(building.global_position.x, building.global_position.z).distance_to(Vector2(x, z)) < clearance + 3.0:
						clear = false
						break
			if clear:
				return Vector3(x, world.get_land_ground_y(x, z), z)
	return Vector3.INF


## Drags a wall line exactly like the client ghost preview and lets workers
## construct every placed segment. Returns the placed wall entities.
func _build_line(
	world: SkirmishWorld, building_id: StringName, origin: Vector3, direction: Vector2, length: float
) -> Array[BuildingEntity]:
	var placed: Array[BuildingEntity] = []
	var definition: BuildingDefinition = world.get_building_definition(building_id)
	var end_xz: Vector2 = Vector2(origin.x, origin.z) + direction.normalized() * length
	var end := Vector3(end_xz.x, world.get_land_ground_y(end_xz.x, end_xz.y), end_xz.y)
	var segments: Array[Dictionary] = WallLinePlanner.plan_free_segments(
		origin, end, WallLinePlanner.get_segment_spacing(definition)
	)
	var positions: Array[Vector3] = []
	var yaws: Array = []
	for segment: Dictionary in segments:
		var center: Vector3 = segment["center"] as Vector3
		positions.append(Vector3(center.x, world.get_land_ground_y(center.x, center.z), center.z))
		yaws.append(float(segment["yaw"]))
	var worker_ids: Array[int] = []
	var side := Vector2(-direction.y, direction.x).normalized() * 3.0
	for index: int in range(3):
		var at: Vector2 = Vector2(origin.x, origin.z) + side + direction.normalized() * float(index)
		var worker: SkirmishUnitEntity = world._spawn_unit(
			1, &"unit.worker", Vector3(at.x, world.get_land_ground_y(at.x, at.y), at.y)
		)
		if worker != null:
			worker_ids.append(worker.entity_id)
	var result: Dictionary = world.request_build_wall_line(1, worker_ids, building_id, positions, yaws)
	assert_true(bool(result.get("ok", false)), "wall line accepted: %s" % str(result.get("reason")))
	placed.assign(result.get("placed", []) as Array)
	assert_eq(placed.size(), positions.size(), "every dragged segment placed")
	for _tick: int in range(2400):
		world.advance(TICK)
		var done: bool = true
		for wall: BuildingEntity in placed:
			if is_instance_valid(wall) and not wall.is_constructed():
				done = false
				break
		if done:
			break
	for wall: BuildingEntity in placed:
		assert_true(wall.is_constructed(), "worker completed wall segment %d" % wall.entity_id)
	return placed


func _gate_option(world: SkirmishWorld, wall: BuildingEntity) -> Dictionary:
	for option: Dictionary in world.get_upgrade_options(wall.entity_id, 1):
		var target: BuildingDefinition = world.get_building_definition(option.get("target_id", &"") as StringName)
		if target != null and target.is_gate:
			return option
	return {}


## Requests the gate on [param wall], ticks to completion and verifies the
## absorbed neighbor is gone and the gate sits between the pair.
func _convert_to_gate(world: SkirmishWorld, wall: BuildingEntity, label: String) -> bool:
	var option: Dictionary = _gate_option(world, wall)
	assert_false(option.is_empty(), "%s: gate option offered" % label)
	if option.is_empty():
		return false
	assert_true(bool(option.get("available", false)), "%s: gate option available (%s)" % [label, str(option.get("reason_text"))])
	var preview: Dictionary = world.get_wall_gate_upgrade_preview(1, wall.entity_id)
	var neighbor_id: int = int(preview.get("neighbor_id", 0))
	var walls_before: int = _count_walls(world)
	var target_id: StringName = option["target_id"] as StringName
	var request: Dictionary = world.request_upgrade_building(1, wall.entity_id, target_id)
	assert_true(bool(request.get("ok", false)), "%s: gate upgrade accepted (%s)" % [label, str(request.get("reason"))])
	if not bool(request.get("ok", false)):
		return false
	for _tick: int in range(400):
		world.advance(TICK)
		if not wall.is_upgrading():
			break
	assert_eq(wall.definition.building_id, target_id, "%s: wall became %s" % [label, String(target_id)])
	assert_null(world.get_building_by_id(neighbor_id), "%s: paired neighbor absorbed" % label)
	assert_eq(_count_walls(world), walls_before - 1, "%s: two walls merged into one gate" % label)
	return true


func _count_walls(world: SkirmishWorld) -> int:
	var count: int = 0
	for building: BuildingEntity in world._building_entities:
		if is_instance_valid(building) and building.is_alive() and WallLinePlanner.is_wall(building.definition):
			count += 1
	return count


func _upgrade_all(world: SkirmishWorld, walls: Array[BuildingEntity], target_id: StringName) -> void:
	for wall: BuildingEntity in walls:
		var result: Dictionary = world.request_upgrade_building(1, wall.entity_id, target_id)
		assert_true(bool(result.get("ok", false)), "tier upgrade %s accepted (%s)" % [String(target_id), str(result.get("reason"))])
	for _tick: int in range(400):
		world.advance(TICK)
		var busy: bool = false
		for wall: BuildingEntity in walls:
			if wall.is_upgrading():
				busy = true
		if not busy:
			break
	for wall: BuildingEntity in walls:
		assert_eq(wall.definition.building_id, target_id, "wall upgraded in place to %s" % String(target_id))


func test_two_and_three_segment_lines_accept_gate() -> void:
	var world: SkirmishWorld = await _make_world("age.feudal")
	if world == null:
		return
	var origin: Vector3 = _find_open_spot(world, 9.0)
	assert_true(origin.is_finite(), "open spot found")
	var two: Array[BuildingEntity] = _build_line(world, STONE_WALL, origin, Vector2(1, 0), 2.2)
	assert_eq(two.size(), 2, "2.2 m drag places two stone walls")
	if two.size() == 2:
		_convert_to_gate(world, two[0], "two-wall line")
	var origin3: Vector3 = _find_open_spot(world, 9.0)
	var three: Array[BuildingEntity] = _build_line(world, STONE_WALL, origin3, Vector2(0, 1), 4.4)
	assert_eq(three.size(), 3, "4.4 m drag places three stone walls")
	if three.size() == 3:
		_convert_to_gate(world, three[1], "three-wall middle")


func test_long_overlapping_and_diagonal_lines_accept_gate() -> void:
	var world: SkirmishWorld = await _make_world("age.feudal")
	if world == null:
		return
	# 7.3 m drag => 5 segments evenly spaced at 1.825 m (overlapping walls).
	var origin: Vector3 = _find_open_spot(world, 10.0)
	var line: Array[BuildingEntity] = _build_line(world, STONE_WALL, origin, Vector2(1, 0), 7.3)
	assert_eq(line.size(), 5, "overlapping drag places five walls")
	if line.size() == 5:
		var preview: Dictionary = world.get_wall_gate_upgrade_preview(1, line[2].entity_id)
		assert_true(bool(preview.get("ok", false)), "overlapping line interior wall pairs: %s" % str(preview.get("reason")))
		_convert_to_gate(world, line[2], "overlapping line")
	var origin_d: Vector3 = _find_open_spot(world, 10.0)
	var diagonal: Array[BuildingEntity] = _build_line(
		world, STONE_WALL, origin_d, Vector2(cos(deg_to_rad(37.0)), sin(deg_to_rad(37.0))), 6.6
	)
	assert_eq(diagonal.size(), 4, "diagonal drag places four walls")
	if diagonal.size() == 4:
		_convert_to_gate(world, diagonal[1], "diagonal line")
		# Remaining line-end wall still pairs with its live neighbor? Its only
		# neighbor was absorbed or became the gate, so it reports a reason.
		var end_option: Dictionary = _gate_option(world, diagonal[3])
		assert_false(end_option.is_empty(), "end wall still lists gate option")


func test_upgraded_stone_tiers_convert_to_tier_gates() -> void:
	var world: SkirmishWorld = await _make_world("age.imperial")
	if world == null:
		return
	var origin: Vector3 = _find_open_spot(world, 9.0)
	var line: Array[BuildingEntity] = _build_line(world, STONE_WALL, origin, Vector2(1, 0), 6.6)
	assert_eq(line.size(), 4, "four stone walls placed")
	if line.size() != 4:
		return
	_upgrade_all(world, line, REINFORCED_WALL)
	var reinforced_option: Dictionary = _gate_option(world, line[1])
	assert_eq(reinforced_option.get("target_id"), &"building.reinforced_gate", "reinforced walls offer the reinforced gate")
	var origin_g: Vector3 = _find_open_spot(world, 9.0)
	var great_line: Array[BuildingEntity] = _build_line(world, STONE_WALL, origin_g, Vector2(0, 1), 4.4)
	_upgrade_all(world, great_line, REINFORCED_WALL)
	_upgrade_all(world, great_line, GREAT_WALL)
	_convert_to_gate(world, line[1], "reinforced line")
	if great_line.size() == 3:
		_convert_to_gate(world, great_line[0], "great wall line end pair")


## Minimal network snapshot mirror built from authoritative world entities.
class FakeMirror:
	extends RefCounted
	var entries: Dictionary = {}

	func get_entities() -> Array:
		return entries.values()

	func get_entity(entity_id: int) -> Variant:
		return entries.get(entity_id)


func test_network_mirror_gate_pair_matches_server() -> void:
	var world: SkirmishWorld = await _make_world("age.feudal")
	if world == null:
		return
	var origin: Vector3 = _find_open_spot(world, 10.0)
	var line: Array[BuildingEntity] = _build_line(world, STONE_WALL, origin, Vector2(0.6, 0.8), 6.9)
	var mirror := FakeMirror.new()
	for building: BuildingEntity in world._building_entities:
		var p: Vector3 = building.global_position
		mirror.entries[building.entity_id] = {
			"id": building.entity_id, "kind": &"building", "def_id": building.definition.building_id,
			"x": p.x, "y": p.y, "z": p.z, "yaw": building.get_yaw(), "owner": building.owner_player_id,
			"construction": 1.0 if building.is_constructed() else 0.0, "upgrading": false,
		}
	for wall: BuildingEntity in line:
		var server: Dictionary = world.get_wall_gate_upgrade_preview(1, wall.entity_id)
		var mirrored: Dictionary = WallChainGhostPreview.validate_mirror_wall_gate_pair(
			mirror, 1, wall.global_position, wall.get_yaw(), wall.definition.footprint, wall.definition.building_id
		)
		assert_eq(bool(mirrored.get("ok", false)), bool(server.get("ok", false)), "mirror ok parity for %d" % wall.entity_id)
		assert_eq(int(mirrored.get("neighbor_id", 0)), int(server.get("neighbor_id", 0)), "mirror neighbor parity for %d" % wall.entity_id)
		assert_true(bool(server.get("ok", false)), "every wall of a dragged line can host a gate")


func test_wooden_walls_have_no_gate_and_tiers_are_age_gated() -> void:
	var world: SkirmishWorld = await _make_world("age.feudal")
	if world == null:
		return
	var origin: Vector3 = _find_open_spot(world, 8.0)
	var palisade: Array[BuildingEntity] = _build_line(world, WOODEN_WALL, origin, Vector2(1, 0), 3.3)
	assert_greater(palisade.size(), 1, "wooden palisade placed")
	if not palisade.is_empty():
		assert_true(_gate_option(world, palisade[0]).is_empty(), "wooden palisade has no gate conversion")
	var origin_s: Vector3 = _find_open_spot(world, 8.0)
	var line: Array[BuildingEntity] = _build_line(world, STONE_WALL, origin_s, Vector2(1, 0), 2.2)
	if line.is_empty():
		return
	var reinforced: Dictionary = {}
	for option: Dictionary in world.get_upgrade_options(line[0].entity_id, 1):
		if option.get("target_id") == REINFORCED_WALL:
			reinforced = option
	assert_false(reinforced.is_empty(), "stone wall lists the Reinforced Wall upgrade")
	assert_false(bool(reinforced.get("available", true)), "Reinforced Wall locked in Feudal")
	assert_eq(reinforced.get("reason"), &"age_locked", "Reinforced Wall reason is age_locked")
	var direct: Dictionary = world.request_build(1, [] as Array[int], REINFORCED_WALL, origin_s + Vector3(0, 0, 5))
	assert_eq(direct.get("reason"), &"not_buildable", "Reinforced Wall cannot be built directly")
