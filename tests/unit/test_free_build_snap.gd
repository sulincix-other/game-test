extends "res://tests/framework/test_case.gd"
## Pure tests for free placement (no tile grid), bidirectional wall/gate <->
## defensive tower snapping, descriptor collection (local world + network
## mirror + chain endpoints), placement hints and hold-right-drag rotation
## gesture math. No scenes or world instances required.

class FakeSnapWorld:
	extends RefCounted
	var descriptors: Array = []

	func get_wall_snap_descriptors() -> Array:
		return descriptors


class FakeMirror:
	extends RefCounted
	var entries: Array[Dictionary] = []

	func get_entities() -> Array[Dictionary]:
		return entries


func _load_building(path: String) -> BuildingDefinition:
	return load(path) as BuildingDefinition


func _entry(def_id: StringName, position: Vector3, yaw: float = 0.0) -> Dictionary:
	return {
		"kind": "building", "def_id": def_id, "id": 7,
		"x": position.x, "y": position.y, "z": position.z, "yaw": yaw,
	}


func _almost_vec(a: Vector3, b: Vector3, eps: float = 0.01) -> bool:
	return a.distance_to(b) <= eps


func test_build_grid_free_placement_exact_for_all_definitions() -> void:
	var house: BuildingDefinition = _load_building("res://data/buildings/house.tres")
	var barracks: BuildingDefinition = _load_building("res://data/buildings/barracks.tres")
	var town_center: BuildingDefinition = _load_building("res://data/buildings/town_center.tres")
	var wall: BuildingDefinition = _load_building("res://data/buildings/stone_wall.tres")
	var bridge: BuildingDefinition = _load_building("res://data/buildings/wooden_bridge.tres")
	var tower: BuildingDefinition = _load_building("res://data/buildings/watchtower.tres")
	assert_not_null(house)
	assert_not_null(barracks)
	assert_not_null(town_center)
	assert_not_null(wall)
	assert_not_null(bridge)
	assert_not_null(tower)
	if house == null or barracks == null or town_center == null or wall == null or bridge == null or tower == null:
		return
	var raw := Vector3(3.37, 1.25, 4.91)
	for definition: BuildingDefinition in [house, barracks, town_center, wall, bridge, tower]:
		assert_eq(BuildGrid.snap_for_definition(definition, raw), raw, "exact position kept (no tile snap)")
		assert_eq(
			BuildGrid.snap_for_definition({"footprint": Vector2(2.2, 2.2)}, raw), raw,
			"dictionary definition also exact"
		)
	assert_eq(BuildGrid.snap_for_definition(null, raw), raw, "null definition exact")
	# Legacy helpers remain for validator/AI compatibility.
	assert_almost_eq(BuildGrid.TILE_SIZE, 1.1, 0.0001, "legacy tile size constant kept")
	assert_true(BuildGrid.is_tile_multiple(2.2), "2.2 is a legacy tile multiple")
	assert_true(BuildGrid.is_normalized_footprint(Vector2(2.2, 4.4)), "legacy normalized footprint")
	assert_eq(BuildGrid.get_footprint_tiles(Vector2(2.2, 2.2)), Vector2i(2, 2), "legacy tile count")
	assert_true(BuildGrid.is_exempt(wall), "legacy wall exemption kept for validator")
	assert_false(BuildGrid.is_free_placement(house), "legacy free-placement flag unchanged")
	var legacy_snap: Vector3 = BuildGrid.snap_position(Vector3(3.37, 1.25, 4.91), Vector2(2.2, 2.2))
	assert_true(legacy_snap.is_equal_approx(Vector3(3.3, 1.25, 4.4)), "legacy snap_position still works")


func test_tower_identification_and_descriptors() -> void:
	var watchtower: BuildingDefinition = _load_building("res://data/buildings/watchtower.tres")
	var guard_tower: BuildingDefinition = _load_building("res://data/buildings/guard_tower.tres")
	var ballista: BuildingDefinition = _load_building("res://data/buildings/ballista_tower.tres")
	var bastion: BuildingDefinition = _load_building("res://data/buildings/grand_bastion.tres")
	var wall: BuildingDefinition = _load_building("res://data/buildings/stone_wall.tres")
	var gate: BuildingDefinition = _load_building("res://data/buildings/stone_gate.tres")
	var house: BuildingDefinition = _load_building("res://data/buildings/house.tres")
	var bridge: BuildingDefinition = _load_building("res://data/buildings/wooden_bridge.tres")
	for tower: BuildingDefinition in [watchtower, guard_tower, ballista, bastion]:
		assert_not_null(tower)
		assert_true(WallLinePlanner.is_defensive_tower(tower), "defensive tower detected: %s" % String(tower.building_id))
		assert_true(WallLinePlanner.is_snap_anchor(tower), "tower is snap anchor")
		assert_false(WallLinePlanner.is_wall(tower), "tower is not a wall/gate for gate-pair rules")
	for other: BuildingDefinition in [wall, gate, house, bridge]:
		assert_not_null(other)
		assert_false(WallLinePlanner.is_defensive_tower(other), "non-tower rejected: %s" % String(other.building_id))
	assert_true(WallLinePlanner.is_snap_anchor(wall), "wall snap anchor")
	assert_true(WallLinePlanner.is_snap_anchor(gate), "gate snap anchor")
	assert_false(WallLinePlanner.is_snap_anchor(house), "ordinary building does not snap")
	assert_false(WallLinePlanner.is_snap_anchor(bridge), "bridge does not snap")
	assert_false(WallLinePlanner.is_snap_anchor(null), "null does not snap")
	assert_true(WallLinePlanner.is_defensive_tower({"tags": [&"tower"]}), "tag tower recognized")
	assert_true(WallLinePlanner.is_defensive_tower({"building_id": &"building.guard_tower"}), "id recognized in dict")
	var desc: Dictionary = WallLinePlanner.make_wall_snap_descriptor(Vector3(1, 0, 2), 7.0, Vector2(2.2, 2.2))
	assert_true(desc.has("position") and desc.has("yaw") and desc.has("footprint"), "descriptor schema")
	assert_true(desc["position"] is Vector3 and desc["footprint"] is Vector2, "descriptor types")
	assert_true(absf(float(desc["yaw"])) <= PI + 0.0001, "descriptor yaw wrapped")


func test_wall_to_tower_and_tower_to_wall_snap() -> void:
	var wall: BuildingDefinition = _load_building("res://data/buildings/stone_wall.tres")
	var watchtower: BuildingDefinition = _load_building("res://data/buildings/watchtower.tres")
	var gate: BuildingDefinition = _load_building("res://data/buildings/stone_gate.tres")
	var bridge: BuildingDefinition = _load_building("res://data/buildings/wooden_bridge.tres")
	if wall == null or watchtower == null or gate == null or bridge == null:
		return
	var wall_desc: Array = [WallLinePlanner.make_wall_snap_descriptor(Vector3.ZERO, 0.0, Vector2(2.2, 2.2))]
	# Tower snaps flush to wall end (parallel continuation) and side (T face).
	var tower_end: Dictionary = WallLinePlanner.find_wall_snap(watchtower, Vector3(2.5, 0.0, 0.2), 0.1, wall_desc)
	assert_true(bool(tower_end["snapped"]), "tower snaps to wall end")
	assert_true(_almost_vec(tower_end["position"] as Vector3, Vector3(2.2, 0.0, 0.0)), "tower flush at wall end")
	assert_almost_eq(float(tower_end["yaw"]), 0.0, 0.0001, "tower yaw aligned to wall line")
	var tower_side: Dictionary = WallLinePlanner.find_wall_snap(watchtower, Vector3(0.15, 0.0, 2.4), 0.0, wall_desc)
	assert_true(bool(tower_side["snapped"]), "tower snaps to wall side")
	assert_true(_almost_vec(tower_side["position"] as Vector3, Vector3(0.0, 0.0, 2.2)), "tower flush on wall face")
	assert_almost_eq(absf(float(tower_side["yaw"])), PI * 0.5, 0.0001, "tower yaw perpendicular to wall face")
	var tower_desc: Array = [WallLinePlanner.make_wall_snap_descriptor(Vector3(5.0, 0.0, 0.0), 0.0, Vector2(2.2, 2.2))]
	var wall_end: Dictionary = WallLinePlanner.find_wall_snap(wall, Vector3(7.6, 0.0, 0.15), 0.2, tower_desc)
	assert_true(bool(wall_end["snapped"]), "wall snaps to tower end")
	assert_true(_almost_vec(wall_end["position"] as Vector3, Vector3(7.2, 0.0, 0.0)), "wall flush at tower end")
	assert_almost_eq(float(wall_end["yaw"]), 0.0, 0.0001, "wall yaw aligned to tower axis")
	var wall_side: Dictionary = WallLinePlanner.find_wall_snap(wall, Vector3(5.1, 0.0, 2.35), 0.1, tower_desc)
	assert_true(bool(wall_side["snapped"]), "wall snaps to tower face")
	assert_true(_almost_vec(wall_side["position"] as Vector3, Vector3(5.0, 0.0, 2.2)), "wall flush to tower side")
	assert_almost_eq(absf(float(wall_side["yaw"])), PI * 0.5, 0.0001, "wall yaw perpendicular to tower face")
	# Gate end <-> tower flush (4.4 x 2.2 gate footprint).
	var gate_desc: Array = [WallLinePlanner.make_wall_snap_descriptor(Vector3.ZERO, 0.0, Vector2(4.4, 2.2))]
	var tower_gate: Dictionary = WallLinePlanner.find_wall_snap(watchtower, Vector3(3.6, 0.0, 0.1), 0.0, gate_desc)
	assert_true(bool(tower_gate["snapped"]), "tower snaps to gate end")
	assert_true(_almost_vec(tower_gate["position"] as Vector3, Vector3(3.3, 0.0, 0.0)), "tower flush at gate end (2.2+1.1)")
	var gate_tower: Dictionary = WallLinePlanner.find_wall_snap(gate, Vector3(5.2, 0.0, 2.5), 0.0, tower_desc)
	assert_true(bool(gate_tower["snapped"]), "gate snaps flush to tower face")
	assert_true(_almost_vec(gate_tower["position"] as Vector3, Vector3(5.0, 0.0, 3.3)), "gate center flush to tower side")
	# Roundtrip flush footprint overlap is within join tolerance, not clearance gap.
	var obb_wall: Dictionary = FootprintCollision.make_building_obb(Vector3.ZERO, wall.footprint, 0.0)
	var obb_tower: Dictionary = FootprintCollision.make_building_obb(Vector3(2.2, 0.0, 0.0), watchtower.footprint, 0.0)
	assert_false(FootprintCollision.obb_overlap(obb_wall, obb_tower, 0.0), "flush wall/tower touch exactly")
	assert_false(
		FootprintCollision.obb_overlap(obb_wall, obb_tower, -SkirmishWorld.WALL_JOIN_TOLERANCE),
		"flush wall/tower within join tolerance allowed"
	)
	var stacked: Dictionary = FootprintCollision.make_building_obb(Vector3(0.6, 0.0, 0.0), watchtower.footprint, 0.0)
	assert_true(
		FootprintCollision.obb_overlap(obb_wall, stacked, -SkirmishWorld.WALL_JOIN_TOLERANCE),
		"stacked tower still blocked"
	)
	# Far placement and bridges keep free position/yaw; rotated wall snap works.
	var far: Dictionary = WallLinePlanner.find_wall_snap(watchtower, Vector3(20.0, 0.0, 20.0), 0.4, wall_desc)
	assert_false(bool(far["snapped"]), "far tower stays free")
	assert_true((far["position"] as Vector3).is_equal_approx(Vector3(20.0, 0.0, 20.0)), "far position preserved")
	assert_almost_eq(float(far["yaw"]), 0.4, 0.0001, "far yaw preserved")
	assert_false(bool(WallLinePlanner.find_wall_snap(bridge, Vector3(2.6, 0.0, 0.2), 0.0, wall_desc)["snapped"]), "bridge never snaps")
	var rotated_yaw: float = 0.6
	var axis := Vector2(cos(rotated_yaw), -sin(rotated_yaw))
	var rotated_desc: Array = [WallLinePlanner.make_wall_snap_descriptor(Vector3.ZERO, rotated_yaw, Vector2(2.2, 2.2))]
	var near_end := Vector3(axis.x * 2.5 + 0.1, 0.0, axis.y * 2.5 + 0.1)
	var rotated_snap: Dictionary = WallLinePlanner.find_wall_snap(wall, near_end, rotated_yaw + 0.05, rotated_desc)
	assert_true(bool(rotated_snap["snapped"]), "rotated wall/tower snap works")
	var expected_pos := Vector3(axis.x * 2.2, 0.0, axis.y * 2.2)
	assert_true(_almost_vec(rotated_snap["position"] as Vector3, expected_pos), "rotated flush end position")
	assert_almost_eq(
		absf(wrapf(float(rotated_snap["yaw"]) - rotated_yaw, -PI, PI)), 0.0, 0.0001,
		"rotated snap aligns nearest equivalent yaw"
	)


func test_descriptor_collection_mirror_world_and_chain_snap() -> void:
	var watchtower: BuildingDefinition = _load_building("res://data/buildings/watchtower.tres")
	var stone_wall: BuildingDefinition = _load_building("res://data/buildings/stone_wall.tres")
	if watchtower == null or stone_wall == null:
		return
	var mirror := FakeMirror.new()
	mirror.entries = [
		_entry(&"building.watchtower", Vector3.ZERO, 0.0),
		_entry(&"building.stone_wall", Vector3(2.2, 0.0, 0.0), 0.0),
		_entry(&"building.stone_gate", Vector3(-3.3, 0.0, 0.0), 0.0),
		_entry(&"building.house", Vector3(10.0, 0.0, 0.0), 0.0),
		_entry(&"building.wooden_bridge", Vector3(12.0, 0.0, 0.0), 0.0),
		{"kind": "unit", "def_id": "unit.worker", "id": 9, "x": 0.0, "y": 0.0, "z": 0.0},
	]
	var mirror_descriptors: Array = WallChainGhostPreview.collect_wall_descriptors_from_mirror(mirror)
	assert_eq(mirror_descriptors.size(), 3, "mirror descriptors include tower, wall and gate only")
	var fake_world := FakeSnapWorld.new()
	fake_world.descriptors = mirror_descriptors.duplicate(true)
	var world_descriptors: Array = WallChainGhostPreview.collect_wall_descriptors_from_world(fake_world)
	assert_eq(world_descriptors.size(), 3, "world descriptors count aligns with mirror")
	var mirror_snap: Dictionary = WallChainGhostPreview.snap_wall_placement(
		watchtower, Vector3(5.0, 0.0, 0.15), 0.0, mirror_descriptors
	)
	var world_snap: Dictionary = WallChainGhostPreview.snap_wall_at(
		watchtower, Vector3(5.0, 0.0, 0.15), 0.0, fake_world
	)
	assert_true(bool(mirror_snap["snapped"]), "tower snaps to mirrored wall end")
	assert_true(_almost_vec(mirror_snap["position"] as Vector3, Vector3(4.4, 0.0, 0.0)), "mirror tower flush at wall end")
	assert_eq(mirror_snap["position"], world_snap["position"], "mirror and world snap positions match")
	assert_almost_eq(float(mirror_snap["yaw"]), float(world_snap["yaw"]), 0.0001, "mirror/world yaw match")
	# Chain endpoints snap to towers on both ends.
	var chain_world := FakeSnapWorld.new()
	chain_world.descriptors = [
		WallLinePlanner.make_wall_snap_descriptor(Vector3.ZERO, 0.0, watchtower.footprint),
		WallLinePlanner.make_wall_snap_descriptor(Vector3(10.0, 0.0, 0.0), 0.0, watchtower.footprint),
	]
	var plan: Dictionary = WallChainGhostPreview.plan_chain_with_snap(
		stone_wall, Vector3(2.35, 0.0, 0.15), Vector3(7.65, 0.0, 0.15), chain_world
	)
	assert_true(bool(plan["start_snapped"]), "chain start snaps to tower end")
	assert_true(bool(plan["end_snapped"]), "chain end snaps to tower end")
	assert_true(_almost_vec(plan["start"] as Vector3, Vector3(2.2, 0.0, 0.0)), "chain start at tower face")
	assert_true(_almost_vec(plan["end"] as Vector3, Vector3(7.8, 0.0, 0.0)), "chain end at tower face")
	var segments: Array = plan["segments"] as Array
	assert_greater(float(segments.size()), 1.0, "chain spans multiple wall segments")
	assert_true(_almost_vec(segments[0]["center"] as Vector3, Vector3(2.2, 0.0, 0.0)), "first chain segment at snapped start")
	assert_true(
		_almost_vec(segments[segments.size() - 1]["center"] as Vector3, Vector3(7.8, 0.0, 0.0)),
		"last chain segment at snapped end"
	)


func test_placement_hints_mention_free_rotation_and_auto_snap() -> void:
	var house: BuildingDefinition = _load_building("res://data/buildings/house.tres")
	var wall: BuildingDefinition = _load_building("res://data/buildings/stone_wall.tres")
	var tower: BuildingDefinition = _load_building("res://data/buildings/watchtower.tres")
	if house == null or wall == null or tower == null:
		return
	for definition: BuildingDefinition in [house, wall, tower]:
		var hint: String = WallChainGhostPreview.placement_hint(definition)
		assert_true(hint.contains("free placement"), "hint announces free placement: %s" % hint)
		assert_true(hint.contains("hold right mouse + drag"), "hint announces hold-drag rotation")
		assert_true(hint.contains("Shift+Q/E"), "hint announces keyboard rotation")
		assert_true(hint.contains("wheel to rotate"), "hint announces wheel rotation")
		assert_true(hint.contains("tap right-click cancels"), "hint announces tap right-click cancel")
	assert_true(WallChainGhostPreview.placement_hint(wall).contains("auto-snap"), "wall hint mentions auto-snap")
	assert_true(WallChainGhostPreview.placement_hint(tower).contains("auto-snap"), "tower hint mentions auto-snap")
	assert_true(WallChainGhostPreview.placement_hint(tower).contains("towers"), "tower hint mentions wall/tower snap")


func test_hold_rotate_gesture_delta_and_tap_release() -> void:
	var gesture := PlacementHoldRotate.new()
	assert_almost_eq(PlacementHoldRotate.yaw_delta_for_dx(100.0), -1.0, 0.0001, "100px right drag = -1 rad")
	assert_almost_eq(PlacementHoldRotate.yaw_delta_for_dx(-50.0), 0.5, 0.0001, "left drag reverses delta")
	assert_almost_eq(PlacementHoldRotate.yaw_delta_for_dx(NAN), 0.0, 0.0001, "NAN dx -> 0")
	assert_almost_eq(PlacementHoldRotate.yaw_delta_for_dx(0.0), 0.0, 0.0001, "zero dx -> 0")
	gesture.begin(Vector2(100.0, 100.0))
	assert_true(gesture.is_pressed(), "press tracked")
	assert_false(gesture.is_dragging(), "not dragging before threshold")
	assert_almost_eq(gesture.update(Vector2(102.0, 100.0)), 0.0, 0.0001, "sub-threshold motion emits 0")
	assert_true(gesture.is_pressed() and not gesture.is_dragging(), "still pending tap")
	assert_almost_eq(
		gesture.update(Vector2(110.0, 100.0)),
		PlacementHoldRotate.yaw_delta_for_dx(10.0), 0.0001, "threshold crossing emits accumulated drag"
	)
	assert_true(gesture.is_dragging(), "drag active after threshold")
	assert_almost_eq(
		gesture.update(Vector2(125.0, 100.0)),
		PlacementHoldRotate.yaw_delta_for_dx(15.0), 0.0001, "continuous horizontal delta maps to yaw"
	)
	assert_true(gesture.end(), "drag release reports dragged (keep preview)")
	assert_false(gesture.end(), "inactive end returns false")
	# Press+release without drag is a tap (caller cancels).
	gesture.begin(Vector2(50.0, 50.0))
	assert_almost_eq(gesture.update(Vector2(52.0, 50.0)), 0.0, 0.0001, "tiny motion no rotation")
	assert_false(gesture.end(), "tap release reports not dragged")
	assert_false(gesture.is_pressed(), "gesture reset after release")
	# Purely vertical drag still counts as a drag (no yaw until horizontal).
	gesture.begin(Vector2(10.0, 10.0))
	assert_almost_eq(gesture.update(Vector2(10.0, 30.0)), 0.0, 0.0001, "vertical drag emits no yaw")
	assert_true(gesture.is_dragging(), "vertical drag marks gesture as drag")
	assert_almost_eq(
		gesture.update(Vector2(20.0, 30.0)),
		PlacementHoldRotate.yaw_delta_for_dx(10.0), 0.0001, "horizontal delta after vertical drag rotates"
	)
	assert_true(gesture.end(), "vertical drag release keeps preview")
	gesture.begin(Vector2(0.0, 0.0))
	gesture.update(Vector2(20.0, 0.0))
	gesture.cancel()
	assert_false(gesture.is_pressed(), "cancel clears press")
	assert_false(gesture.is_dragging(), "cancel clears drag state")
