extends "res://tests/framework/test_case.gd"
## Unit tests for GarrisonAuraVisualLayer: selection-only aura rings (hidden by
## default, own living constructed TC/tower anchors only, linked defensive tower
## auras, transitive chains, enemy/other/dead/unbuilt exclusion, dedupe, clear).

const TC: StringName = &"building.town_center"
const WATCH: StringName = &"building.watchtower"
const GUARD: StringName = &"building.guard_tower"
const BALLISTA: StringName = &"building.ballista_tower"
const BARRACKS: StringName = &"building.barracks"


class BuildingStub:
	extends Node3D
	var entity_id: int = 1
	var owner_player_id: int = 1
	var building_id: StringName = &"building.town_center"
	var constructed: bool = true
	var alive: bool = true

	func get_definition() -> Dictionary:
		return {"building_id": building_id}

	func is_constructed() -> bool:
		return constructed

	func is_alive() -> bool:
		return alive


class FakeWorld:
	extends RefCounted
	var by_player: Dictionary = {}

	func get_buildings(player_id: int) -> Array:
		return by_player.get(player_id, []) as Array


func _building(
	id: int,
	building_id: StringName,
	x: float,
	z: float = 0.0,
	owner: int = 1,
	constructed: bool = true,
	alive: bool = true
) -> BuildingStub:
	var stub := BuildingStub.new()
	stub.entity_id = id
	stub.owner_player_id = owner
	stub.building_id = building_id
	stub.position = Vector3(x, 0.0, z)
	stub.constructed = constructed
	stub.alive = alive
	return stub


func _new_layer() -> GarrisonAuraVisualLayer:
	var layer := GarrisonAuraVisualLayer.new()
	add_root_node(layer)
	return layer


func _has_physics_nodes(node: Node) -> bool:
	if node is CollisionObject3D or node is CollisionShape3D or node is PhysicsBody3D or node is Area3D:
		return true
	for child: Node in node.get_children():
		if _has_physics_nodes(child):
			return true
	return false


func test_hidden_by_default_empty_and_non_host_selections() -> void:
	var layer: GarrisonAuraVisualLayer = _new_layer()
	assert_false(layer.visible, "layer starts hidden")
	assert_false(layer.has_visible_auras(), "no visible auras by default")
	assert_eq(layer.get_ring_count(), 0)
	assert_eq(layer.get_ring_mesh_count(), 0)
	assert_eq(layer.get_child_count(), 0, "no persistent visuals spawned at init")
	assert_eq(layer.get_visible_host_ids(), [] as Array[int])
	assert_false(_has_physics_nodes(layer), "layer has no physics nodes")
	# Empty selection keeps it hidden and records a cleared sync.
	layer.sync_selection([], 1, [])
	assert_false(layer.has_visible_auras())
	assert_eq(layer.get_ring_count(), 0)
	assert_eq(layer.get_sync_count(), 1)
	assert_eq(layer.get_selection_cleared_count(), 1)
	# Enemy TC / enemy tower / own barracks / own units / dead / unbuilt all hidden.
	var enemy_tc: BuildingStub = _building(10, TC, 0.0, 0.0, 2)
	var enemy_watch: BuildingStub = _building(11, WATCH, 0.0, 0.0, 2)
	var barracks: BuildingStub = _building(12, BARRACKS, 0.0, 0.0, 1)
	var dead_tc: BuildingStub = _building(13, TC, 0.0, 0.0, 1, true, false)
	var unbuilt_tc: BuildingStub = _building(14, TC, 0.0, 0.0, 1, false, true)
	var own_unit := BuildingStub.new()
	own_unit.entity_id = 15
	own_unit.owner_player_id = 1
	own_unit.building_id = &"unit.worker"
	var buildings: Array = [enemy_tc, enemy_watch, barracks, dead_tc, unbuilt_tc, own_unit]
	layer.sync_selection([enemy_tc, enemy_watch], 1, buildings)
	assert_false(layer.has_visible_auras(), "enemy buildings never show an aura")
	assert_eq(layer.get_ring_count(), 0)
	layer.sync_selection([barracks], 1, buildings)
	assert_false(layer.has_visible_auras(), "non-host own building shows nothing")
	layer.sync_selection([dead_tc], 1, buildings)
	assert_false(layer.has_visible_auras(), "dead host shows nothing")
	layer.sync_selection([unbuilt_tc], 1, buildings)
	assert_false(layer.has_visible_auras(), "unbuilt host shows nothing")
	layer.sync_selection([own_unit], 1, buildings)
	assert_false(layer.has_visible_auras(), "unit selection shows nothing")
	layer.sync_selection([own_unit, barracks, enemy_tc, dead_tc, unbuilt_tc], 1, buildings)
	assert_false(layer.has_visible_auras(), "mixed non-host selection shows nothing")
	assert_eq(layer.get_child_count(), 0, "no ring nodes created for rejected selections")


func test_selected_own_town_center_shows_single_gold_ring() -> void:
	var layer: GarrisonAuraVisualLayer = _new_layer()
	var tc: BuildingStub = _building(1, TC, 4.0, -3.0)
	layer.sync_selection([tc], 1, [tc])
	assert_true(layer.visible, "layer visible for selected own TC")
	assert_true(layer.has_visible_auras())
	assert_eq(layer.get_ring_count(), 1)
	assert_eq(layer.get_ring_entity_ids(), [1] as Array[int])
	assert_eq(layer.get_visible_host_ids(), [1] as Array[int])
	assert_true(layer.has_ring(1))
	assert_true(layer.is_ring_anchor(1), "selected host ring is the anchor ring")
	assert_almost_eq(layer.get_ring_radius(1), 12.0, 0.001, "Town Center aura radius 12 m")
	var node: MeshInstance3D = layer.get_ring_node(1)
	assert_not_null(node)
	var torus: TorusMesh = node.mesh as TorusMesh
	assert_not_null(torus, "ring uses a torus mesh")
	assert_almost_eq(torus.outer_radius, 12.0, 0.001)
	assert_almost_eq(torus.inner_radius, 12.0 - GarrisonAuraVisualLayer.RING_THICKNESS, 0.001)
	var color: Color = layer.get_ring_color(1)
	assert_almost_eq(color.r, GarrisonAuraVisualLayer.ANCHOR_COLOR.r, 0.001, "anchor ring uses gold")
	assert_almost_eq(color.a, GarrisonAuraVisualLayer.RING_ALPHA, 0.001, "anchor ring is translucent")
	assert_true(color.a < 1.0 and color.a > 0.0)
	var pos: Vector3 = layer.get_ring_position(1)
	assert_almost_eq(pos.x, 4.0, 0.001)
	assert_almost_eq(pos.z, -3.0, 0.001)
	assert_almost_eq(pos.y, GarrisonAuraVisualLayer.RING_Y, 0.001)
	assert_false(_has_physics_nodes(layer), "aura rings add no colliders")
	assert_eq(layer.get_ring_mesh_count(), 1)


func test_linked_tower_inside_aura_adds_blue_ring_and_outside_does_not() -> void:
	var layer: GarrisonAuraVisualLayer = _new_layer()
	var tc: BuildingStub = _building(1, TC, 0.0, 0.0)
	var linked: BuildingStub = _building(2, WATCH, 10.0, 2.0)
	var outside: BuildingStub = _building(3, GUARD, 30.0, 0.0)
	var buildings: Array = [tc, linked, outside]
	layer.sync_selection([tc], 1, buildings)
	assert_eq(layer.get_ring_entity_ids(), [1, 2] as Array[int], "TC ring + linked watchtower ring only")
	assert_eq(layer.get_visible_host_ids(), [1] as Array[int], "only selected hosts are anchor ids")
	assert_true(layer.is_ring_anchor(1), "TC ring gold anchor")
	assert_false(layer.is_ring_anchor(2), "linked tower ring is not the anchor")
	assert_almost_eq(layer.get_ring_radius(1), 12.0, 0.001)
	assert_almost_eq(layer.get_ring_radius(2), 7.0, 0.001, "watchtower aura radius 7 m")
	var linked_color: Color = layer.get_ring_color(2)
	assert_almost_eq(linked_color.r, GarrisonAuraVisualLayer.LINKED_COLOR.r, 0.001, "linked tower ring uses blue")
	assert_almost_eq(linked_color.b, GarrisonAuraVisualLayer.LINKED_COLOR.b, 0.001)
	assert_false(layer.has_ring(3), "tower outside aura not drawn")
	var linked_pos: Vector3 = layer.get_ring_position(2)
	assert_almost_eq(linked_pos.x, 10.0, 0.001)
	assert_almost_eq(linked_pos.z, 2.0, 0.001)
	assert_almost_eq(linked_pos.y, GarrisonAuraVisualLayer.RING_Y, 0.001)
	# Boundary inclusion: tower exactly 12 m from TC centre adds its ring.
	var edge_tc: BuildingStub = _building(20, TC, 0.0, 0.0)
	var edge_tower: BuildingStub = _building(21, WATCH, 12.0, 0.0)
	layer.sync_selection([edge_tc], 1, [edge_tc, edge_tower])
	assert_eq(layer.get_ring_entity_ids(), [20, 21] as Array[int], "tower centre on aura edge links")
	# Slightly outside: no link.
	var out_tc: BuildingStub = _building(30, TC, 0.0, 0.0)
	var out_tower: BuildingStub = _building(31, WATCH, 12.5, 0.0)
	layer.sync_selection([out_tc], 1, [out_tc, out_tower])
	assert_eq(layer.get_ring_entity_ids(), [30] as Array[int], "tower just outside aura not linked")


func test_transitive_chain_and_enemy_or_unbuilt_towers_excluded() -> void:
	var layer: GarrisonAuraVisualLayer = _new_layer()
	var tc: BuildingStub = _building(1, TC, 0.0, 0.0)
	var watch: BuildingStub = _building(2, WATCH, 10.0, 0.0)
	var guard: BuildingStub = _building(3, GUARD, 16.0, 0.0)
	var ballista: BuildingStub = _building(4, BALLISTA, 23.5, 0.0)
	var far_bastion: BuildingStub = _building(5, &"building.grand_bastion", 33.0, 0.0)
	var enemy_tower: BuildingStub = _building(6, GUARD, 3.0, 0.0, 2)
	var unbuilt_tower: BuildingStub = _building(7, WATCH, 4.0, 0.0, 1, false, true)
	var dead_tower: BuildingStub = _building(8, WATCH, 5.0, 0.0, 1, true, false)
	var buildings: Array = [tc, watch, guard, ballista, far_bastion, enemy_tower, unbuilt_tower, dead_tower]
	layer.sync_selection([tc], 1, buildings)
	assert_eq(layer.get_ring_entity_ids(), [1, 2, 3, 4] as Array[int], "transitive chain TC -> watch -> guard -> ballista")
	assert_eq(layer.get_ring_count(), 4)
	assert_true(layer.is_ring_anchor(1))
	for linked_id: int in [2, 3, 4]:
		assert_false(layer.is_ring_anchor(linked_id), "linked tower ring %d uses linked style" % linked_id)
	assert_almost_eq(layer.get_ring_radius(1), 12.0, 0.001)
	assert_almost_eq(layer.get_ring_radius(2), 7.0, 0.001)
	assert_almost_eq(layer.get_ring_radius(3), 8.0, 0.001)
	assert_almost_eq(layer.get_ring_radius(4), 8.0, 0.001)
	assert_false(layer.has_ring(5), "tower outside the chained auras is not drawn")
	assert_false(layer.has_ring(6), "enemy tower inside aura is not linked")
	assert_false(layer.has_ring(7), "unbuilt own tower is not linked")
	assert_false(layer.has_ring(8), "dead own tower is not linked")


func test_tower_only_anchor_and_town_center_never_linked() -> void:
	var layer: GarrisonAuraVisualLayer = _new_layer()
	var watch: BuildingStub = _building(1, WATCH, 0.0, 0.0)
	var guard: BuildingStub = _building(2, GUARD, 6.0, 0.0)
	var ballista: BuildingStub = _building(3, BALLISTA, 13.5, 0.0)
	var tc: BuildingStub = _building(4, TC, 2.0, 0.0)
	var buildings: Array = [watch, guard, ballista, tc]
	layer.sync_selection([watch], 1, buildings)
	assert_eq(layer.get_ring_entity_ids(), [1, 2, 3] as Array[int], "watchtower cluster links guard and ballista, never the Town Center")
	assert_eq(layer.get_visible_host_ids(), [1] as Array[int])
	assert_true(layer.is_ring_anchor(1))
	assert_false(layer.has_ring(4), "Town Center ring is not pulled into tower cluster")
	assert_almost_eq(layer.get_ring_radius(1), 7.0, 0.001)
	assert_almost_eq(layer.get_ring_radius(2), 8.0, 0.001)
	assert_almost_eq(layer.get_ring_radius(3), 8.0, 0.001)
	# Selecting the Town Center as anchor does link the towers back.
	layer.sync_selection([tc], 1, buildings)
	assert_eq(layer.get_ring_entity_ids(), [1, 2, 3, 4] as Array[int], "TC anchor pulls all chained towers")
	assert_true(layer.is_ring_anchor(4), "selected TC is the anchor ring")
	assert_false(layer.is_ring_anchor(1), "linked watchtower is linked style in TC view")


func test_deselect_clear_and_switching_to_other_selection_hides() -> void:
	var layer: GarrisonAuraVisualLayer = _new_layer()
	var tc: BuildingStub = _building(1, TC, 0.0, 0.0)
	var watch: BuildingStub = _building(2, WATCH, 5.0, 0.0)
	var barracks: BuildingStub = _building(3, BARRACKS, 8.0, 0.0)
	var buildings: Array = [tc, watch, barracks]
	layer.sync_selection([tc], 1, buildings)
	assert_true(layer.has_visible_auras())
	assert_eq(layer.get_ring_count(), 2)
	# Deselect everything: layer clears and frees rings.
	layer.sync_selection([], 1, buildings)
	assert_false(layer.visible, "layer hidden on empty selection")
	assert_false(layer.has_visible_auras())
	assert_eq(layer.get_ring_count(), 0)
	assert_eq(layer.get_ring_entity_ids(), [] as Array[int])
	assert_eq(layer.get_visible_host_ids(), [] as Array[int])
	assert_eq(layer.get_child_count(), 0, "ring nodes removed immediately from parent")
	# Select again then switch to a non-host building: hidden again.
	layer.sync_selection([tc], 1, buildings)
	assert_true(layer.has_visible_auras())
	layer.sync_selection([barracks], 1, buildings)
	assert_false(layer.has_visible_auras(), "switching to non-host hides auras")
	assert_eq(layer.get_child_count(), 0)
	# clear() is equivalent to an empty selection.
	layer.sync_selection([watch], 1, buildings)
	assert_true(layer.has_visible_auras())
	layer.clear()
	assert_false(layer.visible)
	assert_eq(layer.get_ring_count(), 0)
	assert_false(_has_physics_nodes(layer))


func test_show_for_building_explicit_rings_ownership_and_resolution() -> void:
	var layer: GarrisonAuraVisualLayer = _new_layer()
	var tc: BuildingStub = _building(1, TC, 0.0, 0.0)
	var watch: BuildingStub = _building(2, WATCH, 10.0, 0.0)
	var guard: BuildingStub = _building(3, GUARD, 16.0, 0.0)
	var enemy_tc: BuildingStub = _building(9, TC, 0.0, 0.0, 2)
	var buildings: Array = [tc, watch, guard]
	assert_true(layer.show_for_building(tc, [], buildings), "resolves cluster from building list")
	assert_eq(layer.get_ring_entity_ids(), [1, 2, 3] as Array[int], "explicit resolution uses chained towers")
	assert_eq(layer.get_ring_count(), 3)
	assert_eq(layer.get_visible_host_ids(), [1, 2, 3] as Array[int], "effective aura host ids include linked towers")
	assert_false(layer.show_for_building(enemy_tc, [], buildings, 1), "enemy building rejected with local player id")
	assert_false(layer.has_visible_auras(), "rejected show clears previous rings")
	var manual_rings: Array = [
		{"entity_id": 77, "building_id": GUARD, "position": Vector3(9.0, 0.0, 0.0), "radius": 8.0, "is_anchor": false},
		{"entity_id": 1, "building_id": TC, "position": Vector3(0.0, 0.0, 0.0), "radius": 12.0, "is_anchor": true},
		{"entity_id": 78, "position": Vector3(2.0, 0.0, 0.0), "radius": -1.0},
	]
	assert_true(layer.show_for_building(tc, manual_rings, []), "explicit linked ring list accepted")
	assert_eq(layer.get_ring_entity_ids(), [1, 77] as Array[int], "anchor id deduped, invalid negative radius skipped")
	assert_true(layer.is_ring_anchor(1))
	assert_false(layer.is_ring_anchor(77))
	var manual_color: Color = layer.get_ring_color(77)
	assert_almost_eq(manual_color.r, GarrisonAuraVisualLayer.LINKED_COLOR.r, 0.001, "manual linked ring uses blue color red")
	assert_almost_eq(manual_color.g, GarrisonAuraVisualLayer.LINKED_COLOR.g, 0.001, "manual linked ring uses blue color green")
	assert_almost_eq(manual_color.b, GarrisonAuraVisualLayer.LINKED_COLOR.b, 0.001, "manual linked ring uses blue color blue")
	assert_almost_eq(manual_color.a, GarrisonAuraVisualLayer.RING_ALPHA, 0.001, "manual linked ring is translucent")
	assert_eq(layer.get_visible_host_ids(), [1, 77] as Array[int])
	watch.alive = false
	assert_false(layer.show_for_building(watch, [], buildings), "dead building rejected")


func test_dedupe_idempotent_sync_and_sync_from_world() -> void:
	var layer: GarrisonAuraVisualLayer = _new_layer()
	var tc: BuildingStub = _building(1, TC, 0.0, 0.0)
	var watch: BuildingStub = _building(2, WATCH, 10.0, 0.0)
	var buildings: Array = [tc, watch]
	layer.sync_selection([tc, watch], 1, buildings)
	assert_eq(layer.get_ring_entity_ids(), [1, 2] as Array[int], "overlapping clusters dedupe ring circles")
	assert_eq(layer.get_ring_count(), 2)
	assert_eq(layer.get_visible_host_ids(), [1, 2] as Array[int], "both selected hosts are anchors")
	assert_true(layer.is_ring_anchor(1), "TC ring gold")
	assert_true(layer.is_ring_anchor(2), "selected watchtower ring overrides linked style to gold")
	var rebuilds_before: int = layer.get_rebuild_count()
	var sync_before: int = layer.get_sync_count()
	layer.sync_selection([tc, watch], 1, buildings)
	assert_eq(layer.get_sync_count(), sync_before + 1, "sync counted")
	assert_eq(layer.get_rebuild_count(), rebuilds_before, "identical selection does not rebuild meshes")
	assert_eq(layer.get_ring_count(), 2, "no duplicate ring nodes")
	# sync_from_world reads own buildings from the world stub.
	var world := FakeWorld.new()
	world.by_player[1] = [tc, watch]
	world.by_player[2] = [_building(50, TC, 20.0, 0.0, 2)]
	layer.sync_from_world(world, [tc], 1)
	assert_eq(layer.get_ring_entity_ids(), [1, 2] as Array[int], "world own buildings supply linked towers")
	layer.sync_from_world(world, [], 1)
	assert_false(layer.has_visible_auras(), "world sync with empty selection clears")
	layer.sync_from_world(null, [tc], 1)
	assert_true(layer.has_visible_auras(), "null world still draws the selected anchor ring")
	assert_eq(layer.get_ring_entity_ids(), [1] as Array[int], "without building list no linked tower rings are discovered")
