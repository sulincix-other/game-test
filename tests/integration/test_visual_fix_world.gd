extends "res://tests/framework/test_case.gd"
## World/presentation tests: relic pickup beacon layer + minimap relic blips
## (fog), Farm/Mill Field aura layer, wall/gate/tier visuals, cue contrast and
## wall chain ghost tile edges.

const PLAYER: int = 1
const ENEMY: int = 2
const NATIONS: Dictionary = {PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"}


class RelicFogStub extends Node3D:
	var pickups: Array = []
	var fog_enabled: bool = true
	var explored: bool = false
	var visible_now: bool = false

	func get_relic_pickups() -> Array:
		return pickups

	func is_fog_enabled() -> bool:
		return fog_enabled

	func is_position_explored_to(_player_id: int, _position: Vector3) -> bool:
		return explored

	func is_position_visible_to(_player_id: int, _position: Vector3) -> bool:
		return visible_now


func before_each() -> void:
	GameSettings.set_value(&"colorblind_mode", AccessibilityPalette.MODE_OFF)
	EventBus.reset()


func after_each() -> void:
	GameSettings.set_value(&"colorblind_mode", AccessibilityPalette.MODE_OFF)
	EventBus.reset()


func _create_world(options: Dictionary = {}) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var merged: Dictionary = {"auto_attack_enabled": false}
	for key: Variant in options.keys():
		merged[key] = options[key]
	var world := SkirmishWorld.new()
	world.name = "VisualFixWorld"
	add_root_node(world)
	world.configure(map, NATIONS, merged)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _spawn(
	world: SkirmishWorld, player_id: int, building_id: StringName,
	offset: Vector2, constructed: bool = true
) -> BuildingEntity:
	var center := Vector3.ZERO
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			center = building.global_position
			break
	return world.call(
		"_spawn_building", player_id, building_id,
		Vector3(center.x + offset.x, 0.0, center.z + offset.y), constructed
	) as BuildingEntity


func _rgb(color: Color) -> Color:
	return Color(color.r, color.g, color.b, 1.0)


func _relic_blips(blips: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for blip: Dictionary in blips:
		if StringName(str(blip.get("kind", &""))) == &"relic":
			out.append(blip)
	return out


func test_relic_pickup_beacons_and_minimap_blips() -> void:
	var world: SkirmishWorld = await _create_world({"heroes_enabled": true})
	var pickups: Array[Dictionary] = world.get_relic_pickups()
	assert_greater(float(pickups.size()), 0.0, "relic pickups spawn with heroes enabled")
	if pickups.is_empty():
		return
	var layer := RelicPickupVisualLayer.new()
	add_root_node(layer)
	layer.set_auto_process(false)
	layer.sync_from_world(world, PLAYER)
	assert_true(layer.visible, "relic beacon layer visible when pickups exist")
	assert_eq(layer.get_pickup_count(), pickups.size(), "one beacon per pickup")
	assert_eq(layer.get_physics_body_count(), 0, "beacons add no physics bodies")
	assert_greater(float(layer.get_mesh_count()), 0.0, "beacons draw meshes")
	var first: Dictionary = pickups[0]
	var pickup_id: int = int(first["entity_id"])
	var pickup_pos: Vector3 = first["position"] as Vector3
	assert_true(layer.has_pickup(pickup_id), "first pickup has a beacon")
	assert_true(layer.get_pickup_position(pickup_id).is_equal_approx(pickup_pos), "beacon at authoritative position")
	assert_almost_eq(layer.get_beam_height(pickup_id), RelicPickupVisualLayer.BEAM_HEIGHT, 0.01, "light beam height")
	assert_eq(layer.get_pickup_relic_id(pickup_id), StringName(str(first["relic_id"])))
	assert_eq(
		layer.get_pickup_color_for(pickup_id),
		RelicPickupVisualLayer.color_for_relic(StringName(str(first["relic_id"]))),
		"beacon uses relic colour"
	)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero, "own hero exists")
	if hero != null:
		hero.global_position = pickup_pos + Vector3(1.0, 0.0, 0.0)
		layer.advance(0.1)
		assert_true(layer.is_ready(pickup_id), "hero within 2.5 m makes beacon ready")
		assert_almost_eq(layer.get_proximity_fill(pickup_id), 1.0, 0.001, "proximity fill maxed in range")
		var ready_ring: MeshInstance3D = layer.get_pickup_node(pickup_id, "ready_ring") as MeshInstance3D
		assert_true(ready_ring != null and ready_ring.visible, "ready ring visible in range")
		hero.global_position = pickup_pos + Vector3(14.0, 0.0, 0.0)
		layer.advance(0.1)
		assert_false(layer.is_ready(pickup_id), "far hero is not ready")
		assert_true(layer.get_proximity_fill(pickup_id) < 0.5, "proximity fill low when far")
		hero.global_position = pickup_pos + Vector3(0.8, 0.0, 0.0)
	var collected: Dictionary = world.request_pickup_relic(PLAYER, pickup_id)
	assert_true(bool(collected.get("ok", false)), "pickup collected: %s" % str(collected))
	layer.sync_from_world(world, PLAYER)
	assert_false(layer.has_pickup(pickup_id), "collected relic beacon removed")
	assert_eq(layer.get_pickup_count(), world.get_relic_pickups().size(), "beacons follow remaining pickups")
	var minimap := SkirmishMinimap.new()
	add_root_node(minimap)
	minimap.set_auto_process(false)
	minimap.configure(world, null)
	minimap.refresh()
	var blips: Array[Dictionary] = minimap.get_last_blips()
	var relic_blips: Array[Dictionary] = _relic_blips(blips)
	assert_eq(relic_blips.size(), world.get_relic_pickups().size(), "one minimap blip per active pickup")
	assert_false(minimap.get_blip_counts().has("relics"), "legacy blip count keys unchanged")
	for blip: Dictionary in relic_blips:
		assert_eq(String(blip.get("cue_shape", "")), "star", "relic blip shape token")
		var blip_pos: Vector3 = blip.get("world_position", Vector3.INF) as Vector3
		assert_true(
			(blip.get("minimap_position", Vector2.ZERO) as Vector2).is_equal_approx(
				minimap.world_to_minimap(blip_pos)
			),
			"relic blip projected from world position"
		)
	# Fog: neutral pickups hide until explored/visible; fog off shows all.
	var stub := RelicFogStub.new()
	add_root_node(stub)
	stub.pickups = [{
		"entity_id": 700, "relic_id": &"relic.sunstone", "relic_name": "Sunstone",
		"position": Vector3(3.0, 0.0, 4.0), "dropped": true,
	}]
	layer.clear()
	layer.sync_from_world(stub, PLAYER)
	assert_eq(layer.get_pickup_count(), 0, "unexplored pickup beacon hidden")
	minimap.configure(stub, null)
	minimap.refresh()
	assert_eq(_relic_blips(minimap.get_last_blips()).size(), 0, "unexplored pickup blip hidden")
	stub.explored = true
	layer.sync_from_world(stub, PLAYER)
	assert_eq(layer.get_pickup_count(), 1, "explored pickup beacon shown")
	minimap.refresh()
	assert_eq(_relic_blips(minimap.get_last_blips()).size(), 1, "explored pickup blip shown")
	stub.fog_enabled = false
	stub.explored = false
	stub.visible_now = false
	layer.sync_from_world(stub, PLAYER)
	assert_eq(layer.get_pickup_count(), 1, "fog off shows pickup")
	minimap.refresh()
	assert_eq(_relic_blips(minimap.get_last_blips()).size(), 1, "fog off shows blip")


func test_income_aura_farm_mill_fields() -> void:
	var world: SkirmishWorld = await _create_world()
	var farm: BuildingEntity = _spawn(world, PLAYER, &"building.farm", Vector2(8.0, 0.0))
	var mill: BuildingEntity = _spawn(world, PLAYER, &"building.mill", Vector2(-8.0, 0.0))
	var field_farm: BuildingEntity = _spawn(world, PLAYER, &"building.field", Vector2(13.0, 0.0))
	var field_mill: BuildingEntity = _spawn(world, PLAYER, &"building.field", Vector2(-11.0, 0.0))
	var field_shared: BuildingEntity = _spawn(world, PLAYER, &"building.field", Vector2(0.0, 0.0))
	_spawn(world, ENEMY, &"building.field", Vector2(10.0, 0.0))
	_spawn(world, PLAYER, &"building.field", Vector2(8.0, 2.0), false)
	assert_not_null(farm)
	assert_not_null(mill)
	if farm == null or mill == null or field_farm == null or field_mill == null or field_shared == null:
		return
	var layer := IncomeAuraVisualLayer.new()
	add_root_node(layer)
	layer.sync_from_world(world, [farm], PLAYER)
	assert_true(layer.has_visible_auras(), "selected Farm shows aura")
	assert_eq(layer.get_ring_count(), 1, "one ring for Farm")
	assert_eq(layer.get_ring_radius(farm.entity_id), farm.definition.income_field_aura_radius, "ring radius from data")
	assert_almost_eq(layer.get_ring_radius(farm.entity_id), 8.0, 0.001, "Farm aura is 8 m")
	assert_eq(_rgb(layer.get_ring_color(farm.entity_id)), _rgb(IncomeAuraVisualLayer.FARM_COLOR), "Farm ring gold")
	assert_false(layer.is_mill_ring(farm.entity_id), "Farm ring is not Mill style")
	assert_false(layer.has_mill_inner_ring(farm.entity_id), "Farm ring single")
	assert_eq(
		layer.get_highlighted_field_ids_for(farm.entity_id).size(),
		world.get_farm_field_count(farm),
		"highlight count matches world counted fields"
	)
	assert_eq(
		layer.get_highlighted_field_ids_for(farm.entity_id),
		[field_farm.entity_id, field_shared.entity_id],
		"only own completed Fields inside 8 m highlighted"
	)
	assert_true(layer.has_field_highlight(field_shared.entity_id), "shared Field highlighted")
	assert_not_null(layer.get_field_check_node(field_farm.entity_id), "field check glyph exists")
	layer.sync_from_world(world, [mill], PLAYER)
	assert_eq(layer.get_ring_count(), 1, "Mill replaces Farm ring")
	assert_true(layer.is_mill_ring(mill.entity_id), "Mill ring style distinct")
	assert_true(layer.has_mill_inner_ring(mill.entity_id), "Mill ring is double")
	assert_eq(_rgb(layer.get_ring_color(mill.entity_id)), _rgb(IncomeAuraVisualLayer.MILL_COLOR), "Mill ring amber")
	assert_eq(
		layer.get_highlighted_field_ids_for(mill.entity_id).size(),
		world.get_farm_field_count(mill),
		"Mill field count matches world"
	)
	var expected_mill_fields: Array[int] = [field_shared.entity_id, field_mill.entity_id]
	expected_mill_fields.sort()
	assert_eq(
		layer.get_highlighted_field_ids_for(mill.entity_id),
		expected_mill_fields,
		"Mill highlights its own fields"
	)
	layer.sync_from_world(world, [farm, mill], PLAYER)
	assert_eq(layer.get_ring_count(), 2, "both rings drawn when overlapping auras selected")
	assert_eq(_rgb(layer.get_ring_color(farm.entity_id)), _rgb(IncomeAuraVisualLayer.FARM_COLOR))
	assert_eq(_rgb(layer.get_ring_color(mill.entity_id)), _rgb(IncomeAuraVisualLayer.MILL_COLOR))
	assert_eq(layer.get_field_highlight_count(), 3, "shared Field highlighted once")
	assert_eq(
		layer.get_field_highlight_anchor_ids(field_shared.entity_id),
		[farm.entity_id, mill.entity_id],
		"shared Field records both anchors"
	)
	layer.sync_from_world(world, [], PLAYER)
	assert_false(layer.has_visible_auras(), "empty selection hides aura")
	assert_eq(layer.get_ring_count(), 0, "no rings after deselect")
	assert_eq(layer.get_field_highlight_count(), 0, "no field highlights after deselect")
	# Incomplete/dead/enemy anchors show nothing.
	var unbuilt: BuildingEntity = _spawn(world, PLAYER, &"building.farm", Vector2(16.0, 8.0), false)
	layer.sync_from_world(world, [unbuilt], PLAYER)
	assert_false(layer.has_visible_auras(), "unfinished Farm shows no aura")
	var enemy_farm: BuildingEntity = _spawn(world, ENEMY, &"building.farm", Vector2(20.0, 8.0))
	layer.sync_from_world(world, [enemy_farm], PLAYER)
	assert_false(layer.has_visible_auras(), "enemy Farm shows no aura")


func test_wall_gate_tier_visuals_and_ghost_edges() -> void:
	GameSettings.set_value(&"colorblind_mode", AccessibilityPalette.MODE_DEUTERANOPIA)
	var wall_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.wooden_wall")
	var gate_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.wooden_gate")
	assert_not_null(wall_def)
	assert_not_null(gate_def)
	if wall_def == null or gate_def == null:
		return
	var wall := BuildingEntity.new()
	wall.setup(901, wall_def, PLAYER, true)
	add_root_node(wall)
	assert_true(wall.is_wall_building(), "wall tagged as wall")
	assert_null(TeamColorApplier.get_banner(wall.get_visual_root()), "wall tile carries no generic banner")
	assert_null(TeamColorApplier.get_gate_marker(wall.get_visual_root()), "wall has no gate marker")
	assert_not_null(TeamColorApplier.get_base_marker(wall.get_visual_root()), "wall keeps base marker + emblem")
	var gate := BuildingEntity.new()
	gate.setup(902, gate_def, ENEMY, true)
	add_root_node(gate)
	assert_null(TeamColorApplier.get_banner(gate.get_visual_root()), "gate carries no generic banner")
	var gate_marker: Node3D = TeamColorApplier.get_gate_marker(gate.get_visual_root())
	assert_not_null(gate_marker, "gate has distinct marker")
	if gate_marker != null:
		assert_not_null(gate_marker.get_node_or_null("ArchBeam"), "gate arch beam exists")
		assert_not_null(gate_marker.get_node_or_null("Pennant"), "gate pennant exists")
		assert_not_null(gate_marker.get_node_or_null("ThresholdDiamond"), "gate threshold marker exists")
	assert_true(gate.is_gate_building(), "gate detected")
	var enemy_outline: MeshInstance3D = TeamColorApplier.get_enemy_marker_outline(gate.get_visual_root())
	assert_true(enemy_outline != null and enemy_outline.visible, "cue mode enemy marker has dark outline")
	var own_outline: MeshInstance3D = TeamColorApplier.get_enemy_marker_outline(wall.get_visual_root())
	assert_true(own_outline == null or not own_outline.visible, "friendly marker has no enemy outline")
	# Upgrade wall -> gate swaps visuals cleanly.
	assert_true(wall.begin_upgrade(gate_def), "wall upgrade begins")
	assert_true(wall.advance_upgrade(1.0), "wall upgrade completes")
	assert_true(wall.complete_upgrade({}), "wall converts to gate definition")
	assert_null(TeamColorApplier.get_banner(wall.get_visual_root()), "upgraded gate keeps no generic banner")
	assert_not_null(TeamColorApplier.get_gate_marker(wall.get_visual_root()), "upgraded gate gains gate marker")
	# Tier rank bands on production buildings: I=0, II=1, III=2.
	for entry: Array in [
		[&"building.barracks", 0, 1], [&"building.barracks_veteran", 1, 2], [&"building.barracks_elite", 2, 3],
	]:
		var def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(entry[0] as StringName)
		assert_not_null(def, "%s definition" % String(entry[0]))
		if def == null:
			continue
		var entity := BuildingEntity.new()
		entity.setup(910, def, PLAYER, true)
		add_root_node(entity)
		assert_eq(entity.get_tier_level(), int(entry[2]), "tier level %s" % String(entry[0]))
		assert_eq(TeamColorApplier.get_banner_tier_level(entity.get_visual_root()), int(entry[2]), "banner tier meta")
		assert_eq(TeamColorApplier.get_banner_tier_mark_count(entity.get_visual_root()), int(entry[1]), "tier gold bands")
		var tier_banner: Node3D = TeamColorApplier.get_banner(entity.get_visual_root())
		assert_not_null(tier_banner, "tiered building banner exists")
		if tier_banner != null:
			assert_greater(tier_banner.position.z, 0.0, "tier banner stands on the visible +Z facade side %s" % String(entry[0]))
			assert_greater(tier_banner.position.x, 0.0, "tier banner clears the right facade corner %s" % String(entry[0]))
			if int(entry[1]) > 0:
				var band: MeshInstance3D = tier_banner.get_node_or_null("TierBand_0") as MeshInstance3D
				assert_not_null(band, "tier II+ has a visible rank band %s" % String(entry[0]))
				if band != null:
					var band_mesh: BoxMesh = band.mesh as BoxMesh
					assert_not_null(band_mesh, "rank band has a box mesh %s" % String(entry[0]))
					if band_mesh != null:
						assert_true(band_mesh.size.x >= 0.7 and band_mesh.size.y >= 0.15, "rank band is bold at RTS zoom %s" % String(entry[0]))
					assert_true(band.position.z >= 0.14, "rank band sits proud of the cloth wave %s" % String(entry[0]))
	# Enemy selection ring dark outline in cue mode only.
	var enemy_ring: MeshInstance3D = SkirmishSelectionIndicator.create(1.0, 0.09, false, ENEMY)
	assert_eq(SkirmishSelectionIndicator.get_ring_pattern(enemy_ring), "dashed", "enemy cue pattern")
	assert_true(SkirmishSelectionIndicator.has_enemy_contrast_outline(enemy_ring), "enemy cue ring has dark outline")
	SkirmishSelectionIndicator.apply_style(enemy_ring, 1.0, 0.09, false, ENEMY, AccessibilityPalette.MODE_OFF)
	assert_false(SkirmishSelectionIndicator.has_enemy_contrast_outline(enemy_ring), "off mode hides enemy outline")
	assert_greater(
		MinimapBlipRenderer.ENEMY_CUE_TRIANGLE_RADIUS, MinimapBlipRenderer.LEGACY_UNIT_RADIUS,
		"cue enemy minimap triangle slightly larger than legacy"
	)
	# Build placer chain tiles: per-tile edge frame, soft alpha, cues preserved.
	var placer := SkirmishBuildPlacer.new()
	add_root_node(placer)
	assert_true(placer.begin(&"building.wooden_wall"), "placer begins wall mode")
	var centers: Array[Vector3] = [Vector3(0.0, 0.0, 0.0), Vector3(1.1, 0.0, 0.0), Vector3(2.2, 0.0, 0.0)]
	var yaws: Array[float] = [0.0, 0.0, 0.0]
	placer._rebuild_chain_ghosts(centers, yaws)
	var flags: Array[bool] = [true, true, false]
	placer._chain_valid_flags.assign(flags)
	placer._apply_chain_tints()
	assert_eq(placer.get_chain_ghost_count(), 3, "one ghost per tile")
	for index: int in range(3):
		assert_eq(placer.get_chain_ghost_edge_count(index), 4, "tile %d has 4 edge bars" % index)
		var body_color: Color = placer.get_chain_ghost_body_color(index)
		assert_almost_eq(body_color.a, 0.34, 0.02, "tile %d body alpha soft" % index)
		var edge_color: Color = placer.get_chain_ghost_edge_color(index)
		assert_almost_eq(edge_color.a, 0.92, 0.02, "tile %d edge crisp" % index)
	var valid_body: Color = placer.get_chain_ghost_body_color(0)
	var invalid_body: Color = placer.get_chain_ghost_body_color(2)
	assert_true(valid_body.g > valid_body.r, "valid tile body green")
	assert_true(invalid_body.r > invalid_body.g, "invalid tile body red")
	var ghost0: Node3D = placer.get_chain_root().get_node_or_null("ChainGhost_0") as Node3D
	var ghost2: Node3D = placer.get_chain_root().get_node_or_null("ChainGhost_2") as Node3D
	assert_not_null(ghost0)
	assert_not_null(ghost2)
	if ghost0 != null and ghost2 != null:
		var cue0: MeshInstance3D = ghost0.get_node_or_null("ValidityCue") as MeshInstance3D
		var cue2: MeshInstance3D = ghost2.get_node_or_null("ValidityCue") as MeshInstance3D
		assert_true(cue0 != null and cue0.visible and cue0.mesh == AccessibilityCueKit.get_validity_glyph_mesh(true), "valid tile check glyph")
		assert_true(cue2 != null and cue2.visible and cue2.mesh == AccessibilityCueKit.get_validity_glyph_mesh(false), "invalid tile cross glyph")
		var plate2: MeshInstance3D = ghost2.get_node_or_null("FootprintPlate") as MeshInstance3D
		assert_not_null(plate2)
		if plate2 != null:
			var mat2: StandardMaterial3D = plate2.material_override as StandardMaterial3D
			assert_true(mat2 != null and mat2.albedo_texture == AccessibilityCueKit.get_hatch_texture(), "invalid body keeps hatch")
		var edge2: MeshInstance3D = ghost2.get_node_or_null("TileEdgeOutline/EdgeN") as MeshInstance3D
		assert_not_null(edge2)
		if edge2 != null:
			var edge_mat: StandardMaterial3D = edge2.material_override as StandardMaterial3D
			assert_true(edge_mat != null and edge_mat.albedo_texture == null, "edge outline stays solid in cues")
	var chain_mat := StandardMaterial3D.new()
	placer._style_chain_material(chain_mat, false, false, AccessibilityPalette.MODE_OFF)
	assert_eq(chain_mat.albedo_color, SkirmishBuildPlacer.CHAIN_INVALID_TINT, "off chain tint legacy constant")
	placer.cancel(false)
