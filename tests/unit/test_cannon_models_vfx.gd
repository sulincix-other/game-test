extends "res://tests/framework/test_case.gd"
## Deterministic tests for artillery/siege/naval projectile VFX:
## - every ranged/artillery unit fires a visible 3D projectile even when its
##   role is siege/naval/cavalry/support (not only role "ranged");
## - bombard/bombard galleon fire visible cannonballs, catapult/trebuchet fire
##   stone shots, ballista/scorpion/ballista galleys fire bolts;
## - pooled part nodes are reused after flight expiry.


class StubWorld:
	extends Node3D
	signal entity_spawned(entity: Variant)
	signal entity_removed(entity_id: int)
	const TARGET_ID: int = 9001
	var units: Array[Node3D] = []
	var target: Node3D = null
	func get_selectables() -> Array[Node3D]:
		return units
	func get_entity_by_id(entity_id: int) -> Node3D:
		if entity_id == TARGET_ID:
			return target
		return null


class StubUnit:
	extends Node3D
	var definition: Resource = null
	var entity_id: int = 1
	var cooldown: float = 0.0
	var task: StringName = &"idle"
	var target_id: int = 0
	func get_entity_kind() -> StringName:
		return &"unit"
	func get_entity_id() -> int:
		return entity_id
	func get_definition() -> Resource:
		return definition
	func is_alive() -> bool:
		return true
	func get_health() -> float:
		return 100.0
	func get_attack_cooldown() -> float:
		return cooldown
	func get_task() -> StringName:
		return task
	func get_task_target_id() -> int:
		return target_id


class StubTarget:
	extends Node3D
	func is_alive() -> bool:
		return true


func _unit_definition(key: StringName) -> Resource:
	var path: String = "res://data/units/%s.tres" % String(key).trim_prefix("unit.")
	return load(path) as Resource


func _make_fixture(unit_key: StringName, distance: float = 8.0) -> Dictionary:
	var holder := Node3D.new()
	holder.name = "VfxFixture"
	add_root_node(holder)
	var world := StubWorld.new()
	world.name = "StubWorld"
	holder.add_child(world)
	var attacker := StubUnit.new()
	attacker.name = "Attacker"
	attacker.definition = _unit_definition(unit_key)
	attacker.entity_id = 1
	attacker.position = Vector3.ZERO
	world.add_child(attacker)
	var target := StubTarget.new()
	target.name = "Target"
	target.position = Vector3(distance, 0.0, 0.0)
	world.add_child(target)
	attacker.target_id = StubWorld.TARGET_ID
	world.target = target
	world.units = [attacker]
	var controller := BattlefieldVfxController.new()
	controller.name = "VfxController"
	holder.add_child(controller)
	controller.set_auto_process(false)
	controller.configure(world)
	return {
		"holder": holder, "world": world, "attacker": attacker,
		"target": target, "controller": controller,
	}


func _fire_attack(fixture: Dictionary) -> void:
	var attacker: StubUnit = fixture["attacker"] as StubUnit
	var controller: BattlefieldVfxController = fixture["controller"] as BattlefieldVfxController
	attacker.task = &"attack"
	attacker.cooldown = 0.0
	controller.advance(0.05)
	attacker.cooldown = 3.4
	controller.advance(0.05)


func _part_nodes(controller: BattlefieldVfxController, visible_only: bool = true) -> Array[MeshInstance3D]:
	var parts: Array[MeshInstance3D] = []
	var container: Node = controller.get_node_or_null("VfxEffects")
	if container == null:
		return parts
	for child: Node in container.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
			var mi: MeshInstance3D = child as MeshInstance3D
			if visible_only and not mi.is_visible_in_tree():
				continue
			parts.append(mi)
	return parts


func test_projectile_profiles_cover_artillery_and_melee_get_none() -> void:
	var expected: Dictionary = {
		&"unit.bombard": &"cannonball", &"unit.bombard_galleon": &"cannonball",
		&"unit.catapult": &"stone", &"unit.trebuchet": &"stone",
		&"unit.ballista": &"bolt", &"unit.scorpion": &"bolt",
		&"unit.ballista_galley": &"bolt", &"unit.dragoon": &"bolt",
		&"unit.flagship": &"bolt", &"unit.fire_thrower": &"fireball",
		&"unit.fire_ship": &"fireball", &"unit.sandcaller": &"fireball",
		&"unit.archer": &"arrow", &"unit.crossbowman": &"arrow",
		&"unit.horse_archer": &"arrow", &"unit.war_galley": &"arrow",
		&"unit.battle_mage": &"magic", &"unit.priest": &"magic",
	}
	for raw_key: Variant in expected.keys():
		var key: StringName = raw_key as StringName
		var unit := StubUnit.new()
		unit.definition = _unit_definition(key)
		var profile: StringName = VfxEntityReaders.projectile_profile_for_entity(unit)
		assert_eq(profile, expected[key] as StringName, "%s projectile profile" % String(key))
		assert_true(VfxEntityReaders.is_ranged_unit(unit), "%s counted as ranged shooter" % String(key))
		unit.free()
	for melee: StringName in [
		&"unit.swordsman", &"unit.spearman", &"unit.worker",
		&"unit.battering_ram", &"unit.ram_ship", &"unit.turtle_ship",
		&"unit.transport_ship", &"unit.healer",
	]:
		var unit := StubUnit.new()
		unit.definition = _unit_definition(melee)
		assert_eq(
			VfxEntityReaders.projectile_profile_for_entity(unit), &"",
			"%s must not fire a projectile" % String(melee)
		)
		assert_false(VfxEntityReaders.is_ranged_unit(unit), "%s not ranged" % String(melee))
		unit.free()


func test_bombard_fires_visible_cannonball_from_muzzle() -> void:
	var fixture: Dictionary = _make_fixture(&"unit.bombard")
	var controller: BattlefieldVfxController = fixture["controller"] as BattlefieldVfxController
	_fire_attack(fixture)
	assert_eq(controller.get_total_spawned(VfxConstants.KIND_PROJECTILE), 1, "one shot spawned")
	assert_greater(float(controller.get_effect_count()), 0.0, "active projectile effect")
	var effects: Array = controller._effects
	var effect: VfxRecords.EffectRecord = effects[0] as VfxRecords.EffectRecord
	assert_eq(effect.kind, VfxConstants.KIND_PROJECTILE, "projectile kind")
	var muzzle: float = VfxConstants.projectile_muzzle_height(&"cannonball")
	assert_almost_eq(effect.from.y, muzzle, 0.001, "spawns at cannon muzzle height")
	assert_almost_eq(effect.from.x, 0.0, 0.001, "spawns at attacker X")
	assert_almost_eq(effect.to.x, 8.0, 0.001, "flies to target X")
	assert_almost_eq(effect.to.y, 0.8, 0.001, "aims at target chest height")
	assert_greater(effect.duration, VfxConstants.ARROW_MAX_DURATION, "cannonball flight is readable")
	assert_greater(effect.arc_height, 0.2, "cannonball lobs on a shallow arc")
	var parts: Array[MeshInstance3D] = _part_nodes(controller)
	assert_eq(parts.size(), 1, "single visible projectile part")
	if parts.is_empty():
		return
	var node: MeshInstance3D = parts[0]
	assert_true(node.is_visible_in_tree(), "cannonball visible in tree")
	assert_greater(node.scale.x, 0.5, "cannonball scale non-zero")
	assert_true(node.mesh is SphereMesh, "cannonball uses a 3D sphere mesh")
	assert_true(node.material_override != null, "cannonball has a visible material")
	var sphere: SphereMesh = node.mesh as SphereMesh
	assert_greater(sphere.radius, 0.15, "cannonball radius readable at RTS zoom")
	assert_greater(node.mesh.get_aabb().size.x, 0.3, "cannonball AABB non-zero")


func test_all_artillery_and_ranged_units_spawn_visible_projectile() -> void:
	var sphere_units: Array[StringName] = [
		&"unit.bombard", &"unit.bombard_galleon", &"unit.catapult",
		&"unit.trebuchet", &"unit.fire_thrower", &"unit.fire_ship",
		&"unit.priest",
	]
	var box_units: Array[StringName] = [
		&"unit.ballista", &"unit.scorpion", &"unit.ballista_galley",
		&"unit.archer", &"unit.crossbowman", &"unit.horse_archer",
		&"unit.war_galley", &"unit.flagship",
	]
	for key: StringName in sphere_units + box_units:
		var fixture: Dictionary = _make_fixture(key)
		var controller: BattlefieldVfxController = fixture["controller"] as BattlefieldVfxController
		_fire_attack(fixture)
		assert_eq(
			controller.get_total_spawned(VfxConstants.KIND_PROJECTILE), 1,
			"%s spawns one visible projectile" % String(key)
		)
		var parts: Array[MeshInstance3D] = _part_nodes(controller)
		assert_eq(parts.size(), 1, "%s one visible projectile part" % String(key))
		if parts.is_empty():
			continue
		var node: MeshInstance3D = parts[0]
		assert_true(node.is_visible_in_tree(), "%s projectile visible in tree" % String(key))
		assert_true(node.material_override != null, "%s projectile material" % String(key))
		assert_greater(node.scale.x, 0.5, "%s projectile scale" % String(key))
		assert_greater(node.mesh.get_aabb().size.y, 0.05, "%s projectile AABB non-zero" % String(key))
		if sphere_units.has(key):
			assert_true(node.mesh is SphereMesh, "%s fires a 3D ball/shot" % String(key))
		else:
			assert_true(node.mesh is BoxMesh, "%s fires a 3D bolt/arrow" % String(key))
		var effect: VfxRecords.EffectRecord = controller._effects[0] as VfxRecords.EffectRecord
		var expected_profile: StringName = VfxEntityReaders.projectile_profile_for_entity(
			fixture["attacker"] as Node
		)
		assert_almost_eq(
			effect.from.y, VfxConstants.projectile_muzzle_height(expected_profile), 0.001,
			"%s spawn height matches profile muzzle" % String(key)
		)


func test_catapult_and_trebuchet_fire_lobbed_stone_shots() -> void:
	for key: StringName in [&"unit.catapult", &"unit.trebuchet"]:
		var fixture: Dictionary = _make_fixture(key)
		var controller: BattlefieldVfxController = fixture["controller"] as BattlefieldVfxController
		_fire_attack(fixture)
		var effect: VfxRecords.EffectRecord = controller._effects[0] as VfxRecords.EffectRecord
		assert_greater(effect.arc_height, 0.5, "%s stone shot lobs high" % String(key))
		assert_greater(effect.duration, VfxConstants.ARROW_MAX_DURATION, "%s stone shot readable flight" % String(key))
		var parts: Array[MeshInstance3D] = _part_nodes(controller)
		assert_eq(parts.size(), 1, "%s stone projectile visible" % String(key))
		if not parts.is_empty():
			var sphere: SphereMesh = parts[0].mesh as SphereMesh
			assert_not_null(sphere, "%s stone is a sphere" % String(key))
			if sphere != null:
				assert_true(sphere.radius >= 0.24, "%s stone radius large" % String(key))


func test_melee_units_spawn_no_projectile_vfx() -> void:
	for key: StringName in [
		&"unit.swordsman", &"unit.spearman", &"unit.worker",
		&"unit.battering_ram", &"unit.ram_ship", &"unit.transport_ship",
	]:
		var fixture: Dictionary = _make_fixture(key)
		var controller: BattlefieldVfxController = fixture["controller"] as BattlefieldVfxController
		_fire_attack(fixture)
		assert_eq(
			controller.get_total_spawned(VfxConstants.KIND_PROJECTILE), 0,
			"%s melee must not spawn projectile" % String(key)
		)
		assert_eq(_part_nodes(controller).size(), 0, "%s no stray projectile mesh" % String(key))


func test_phase_sliced_vfx_scan_matches_entity_parity_order() -> void:
	var holder := Node3D.new()
	add_root_node(holder)
	var world := StubWorld.new()
	holder.add_child(world)
	var target := StubTarget.new()
	target.position = Vector3(8.0, 0.0, 0.0)
	world.add_child(target)
	world.target = target
	var units: Array[Node3D] = []
	for index: int in range(130):
		var unit := StubUnit.new()
		unit.definition = _unit_definition(&"unit.bombard")
		unit.entity_id = index + 1
		unit.position = Vector3(0.0, 0.0, float(index) * 0.1)
		unit.target_id = StubWorld.TARGET_ID
		world.add_child(unit)
		units.append(unit)
	world.units = units
	var controller := BattlefieldVfxController.new()
	holder.add_child(controller)
	controller.set_auto_process(false)
	controller.configure(world)
	for unit_node: Node3D in units:
		(unit_node as StubUnit).task = &"attack"
		(unit_node as StubUnit).cooldown = 0.0
	controller.advance(0.05)
	for unit_node: Node3D in units:
		(unit_node as StubUnit).cooldown = 3.4
	var next_frame: int = int(controller._scan_frame) + 1
	var expected_first: int = 0
	for unit_node: Node3D in units:
		if ((unit_node as StubUnit).entity_id + next_frame) & 1 == 0:
			expected_first += 1
	controller.advance(0.05)
	assert_eq(
		controller.get_total_spawned(VfxConstants.KIND_PROJECTILE), expected_first,
		"only the matching entity-id parity phase fires on the first scan"
	)
	controller.advance(0.05)
	assert_eq(
		controller.get_total_spawned(VfxConstants.KIND_PROJECTILE), units.size(),
		"the next frame processes the remaining parity without duplicate shots"
	)


func test_projectile_part_pooled_and_reused_after_flight() -> void:
	var fixture: Dictionary = _make_fixture(&"unit.bombard")
	var controller: BattlefieldVfxController = fixture["controller"] as BattlefieldVfxController
	var attacker: StubUnit = fixture["attacker"] as StubUnit
	_fire_attack(fixture)
	var first_parts: Array[MeshInstance3D] = _part_nodes(controller)
	assert_eq(first_parts.size(), 1, "first cannonball visible")
	if first_parts.is_empty():
		return
	var first: MeshInstance3D = first_parts[0]
	var first_id: int = first.get_instance_id()
	# Advance past flight + impact sparks so all parts return to the hidden pool.
	for _i: int in range(24):
		controller.advance(0.1)
	assert_eq(controller.get_effect_count(), 0, "effects expired after flight")
	assert_false(first.is_visible_in_tree(), "expired projectile part hidden in pool")
	attacker.task = &"attack"
	attacker.cooldown = 0.0
	controller.advance(0.05)
	attacker.cooldown = 3.4
	controller.advance(0.05)
	assert_eq(controller.get_total_spawned(VfxConstants.KIND_PROJECTILE), 2, "second shot spawned")
	var second_parts: Array[MeshInstance3D] = _part_nodes(controller)
	assert_eq(second_parts.size(), 1, "second cannonball visible")
	if not second_parts.is_empty():
		assert_eq(second_parts[0].get_instance_id(), first_id, "pooled part node reused")
		assert_true(second_parts[0].is_visible_in_tree(), "reused part visible again")
