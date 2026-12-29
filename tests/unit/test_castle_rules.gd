extends "res://tests/framework/test_case.gd"
## Castle / Grand Castle content, upgrade, training-roster, age/nation gating,
## model envelope and procedural icon rules.

const CASTLE_ID: StringName = &"building.castle"
const GRAND_CASTLE_ID: StringName = &"building.grand_castle"


func _castle() -> BuildingDefinition:
	return SkirmishContentRegistry.get_building_definition(CASTLE_ID)


func _grand_castle() -> BuildingDefinition:
	return SkirmishContentRegistry.get_building_definition(GRAND_CASTLE_ID)


func _expected_land_military_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	var definitions: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	for raw_id: Variant in definitions.keys():
		var unit_id: StringName = StringName(raw_id)
		var definition: UnitDefinition = definitions[raw_id] as UnitDefinition
		if definition == null:
			continue
		if definition.role == &"worker" or definition.is_naval():
			continue
		ids.append(unit_id)
	return ids


## Mirrors server request_train gating: listed in trains, owned/shared for the
## nation, and unlocked at or before [param age_order].
func _is_trainable(
	nation_id: StringName, age_order: int, unit_id: StringName, trains: Array[StringName]
) -> bool:
	if not trains.has(unit_id):
		return false
	var owner_nation: NationDefinition = NationRegistry.get_item_owner_nation(unit_id)
	if owner_nation != null and owner_nation.nation_id != nation_id:
		return false
	var unlock_age: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(unit_id)
	return unlock_age != null and unlock_age.order <= age_order


func _collect_bounds(node: Node3D, parent_xform: Transform3D, boxes: Array[AABB]) -> void:
	var xform: Transform3D = parent_xform * node.transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		boxes.append(xform * (node as MeshInstance3D).mesh.get_aabb())
	for child: Node in node.get_children():
		if child is Node3D:
			_collect_bounds(child as Node3D, xform, boxes)


func _model_aabb(model: Node3D) -> AABB:
	var boxes: Array[AABB] = []
	_collect_bounds(model, Transform3D.IDENTITY, boxes)
	var merged := AABB()
	for index: int in range(boxes.size()):
		merged = boxes[index] if index == 0 else merged.merge(boxes[index])
	return merged


func _collect_materials(node: Node, names: Dictionary) -> void:
	if node is MeshInstance3D:
		var material: Material = (node as MeshInstance3D).material_override
		if material is StandardMaterial3D:
			names[(material as StandardMaterial3D).resource_name] = true
	for child: Node in node.get_children():
		_collect_materials(child, names)


func _icon_opaque_pixels(key: StringName) -> int:
	var image: Image = HudIconLoader.draw_icon(String(key))
	var count: int = 0
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			if image.get_pixel(x, y).a > 0.5:
				count += 1
	return count


func test_castle_definitions_and_stats() -> void:
	var castle: BuildingDefinition = _castle()
	var grand: BuildingDefinition = _grand_castle()
	assert_not_null(castle, "building.castle loads from registry")
	assert_not_null(grand, "building.grand_castle loads from registry")
	if castle == null or grand == null:
		return
	assert_eq(castle.validate(), PackedStringArray(), "castle definition validates")
	assert_eq(grand.validate(), PackedStringArray(), "grand castle definition validates")
	assert_eq(castle.display_name, "Castle")
	assert_eq(grand.display_name, "Grand Castle")
	assert_eq(castle.model_key, &"building.castle")
	assert_eq(grand.model_key, &"building.castle", "upgrade tier shares the castle model key")
	assert_eq(castle.footprint, Vector2(4.4, 4.4))
	assert_eq(grand.footprint, Vector2(4.4, 4.4), "tier keeps the 4.4 m footprint")
	assert_true(castle.buildable, "castle is directly buildable")
	assert_false(grand.buildable, "grand castle is upgrade-only")
	assert_eq(castle.tier_level, 1, "castle keeps base tier metadata")
	assert_eq(grand.tier_level, 1, "grand castle keeps default tier metadata")
	assert_false(castle.blocks_movement, "castle does not block movement")
	assert_eq(castle.prerequisite_buildings, [&"building.town_center", &"building.blacksmith"] as Array[StringName])
	assert_eq(grand.prerequisite_buildings, [] as Array[StringName], "upgrade-only tier declares no prerequisites")
	assert_eq(castle.upgrades_to, GRAND_CASTLE_ID)
	assert_eq(grand.upgrades_to, &"", "grand castle is the final tier")
	assert_eq(castle.get_upgrade_target_ids(), [GRAND_CASTLE_ID] as Array[StringName])
	assert_eq(grand.get_upgrade_target_ids(), [] as Array[StringName])
	assert_eq(castle.tags, [&"building", &"castle", &"fortification"] as Array[StringName])
	assert_eq(grand.tags, castle.tags)
	assert_eq(castle.armor_type, &"fortified")
	assert_eq(grand.armor_type, &"fortified")
	# Expensive base, high health, defensive fire and population support.
	assert_eq(castle.wood_cost, 320)
	assert_eq(castle.stone_cost, 320)
	assert_eq(castle.gold_cost, 120)
	assert_almost_eq(castle.build_time_seconds, 90.0, 0.001)
	assert_true(castle.max_health >= 2800.0 and castle.max_health <= 3000.0, "castle HP in 2800-3000")
	assert_eq(castle.population_bonus, 10)
	assert_almost_eq(castle.vision_range, 18.0, 0.001)
	assert_almost_eq(castle.attack_damage, 32.0, 0.001)
	assert_almost_eq(castle.attack_range, 11.5, 0.001)
	assert_almost_eq(castle.attack_interval, 1.0, 0.001)
	assert_almost_eq(castle.heal_per_second, 0.0, 0.001)
	# Grand Castle upgrade pricing and stronger stats.
	var upgrade_cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(castle, grand, GRAND_CASTLE_ID)
	assert_eq(upgrade_cost, {"wood": 200, "stone": 250, "gold": 150})
	assert_almost_eq(
		BuildingUpgradeRules.get_upgrade_time(castle, grand, GRAND_CASTLE_ID), 75.0, 0.001
	)
	assert_eq(grand.get_cost(), {"wood": 200, "stone": 250, "gold": 150})
	assert_almost_eq(grand.build_time_seconds, 75.0, 0.001)
	assert_true(grand.max_health >= 3600.0 and grand.max_health <= 4000.0, "grand castle HP near 3800")
	assert_greater(grand.max_health, castle.max_health, "upgrade raises max health")
	assert_eq(grand.population_bonus, 12)
	assert_greater(float(grand.population_bonus), float(castle.population_bonus), "upgrade raises population bonus")
	assert_almost_eq(grand.vision_range, 20.0, 0.001)
	assert_almost_eq(grand.attack_damage, 46.0, 0.001)
	assert_greater(grand.attack_damage, castle.attack_damage, "upgrade raises attack damage")
	assert_almost_eq(grand.attack_range, 13.0, 0.001)
	assert_greater(grand.attack_range, castle.attack_range, "upgrade raises attack range")
	assert_almost_eq(grand.attack_interval, 0.85, 0.001)
	assert_true(grand.attack_interval < castle.attack_interval, "upgrade shortens attack interval")
	assert_true(castle.role_summary != grand.role_summary, "role summaries are distinct")
	var summaries: Dictionary = {}
	for building_id: StringName in SkirmishContentRegistry.get_building_ids():
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		if definition != null:
			var normalized: String = definition.role_summary.to_lower()
			assert_false(summaries.has(normalized), "unique role summary for %s" % String(building_id))
			summaries[normalized] = true


func test_castle_trains_every_land_military_unit() -> void:
	var castle: BuildingDefinition = _castle()
	var grand: BuildingDefinition = _grand_castle()
	if castle == null or grand == null:
		return
	var expected: Array[StringName] = _expected_land_military_ids()
	assert_eq(expected.size(), 57, "57 land military unit definitions in registry order")
	assert_eq(castle.trains, expected, "castle trains all land military units in registry order")
	assert_eq(grand.trains, castle.trains, "grand castle keeps the full castle roster")
	var seen: Dictionary = {}
	for unit_id: StringName in castle.trains:
		assert_false(seen.has(unit_id), "no duplicate trained unit %s" % String(unit_id))
		seen[unit_id] = true
	# Excluded categories: workers (including the fishing boat) and every ship.
	var worker: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.worker")
	var fishing_boat: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.fishing_boat")
	assert_not_null(worker)
	assert_not_null(fishing_boat)
	assert_false(castle.trains.has(&"unit.worker"), "worker excluded")
	assert_false(castle.trains.has(&"unit.fishing_boat"), "worker-role fishing boat excluded")
	var naval_count: int = 0
	for raw_id: Variant in SkirmishContentRegistry.get_unit_definitions().keys():
		var unit_id: StringName = StringName(raw_id)
		var definition: UnitDefinition = SkirmishContentRegistry.get_unit_definition(unit_id)
		if definition != null and definition.is_naval():
			naval_count += 1
			assert_false(castle.trains.has(unit_id), "naval unit %s excluded" % String(unit_id))
	assert_eq(naval_count, 11, "all eleven naval vessels are excluded")
	# Shared roster plus every nation's unique land units are listed.
	var unique_ids: Array[StringName] = NationRegistry.get_all_unique_unit_ids()
	assert_eq(unique_ids.size(), 8, "four nations x two unique units")
	for unit_id: StringName in unique_ids:
		assert_true(castle.trains.has(unit_id), "nation-unique land unit %s is listed" % String(unit_id))
	var shared_land_count: int = 0
	for unit_id: StringName in expected:
		if NationRegistry.get_item_owner_nation(unit_id) == null:
			shared_land_count += 1
	assert_eq(shared_land_count, 49, "49 shared land military units + 8 nation uniques")


func test_castle_age_nation_gating_helper() -> void:
	var castle: BuildingDefinition = _castle()
	if castle == null:
		return
	var trains: Array[StringName] = castle.trains
	var age_outpost: AgeDefinition = SkirmishContentRegistry.get_age_definition(&"age.outpost")
	var age_castle: AgeDefinition = SkirmishContentRegistry.get_age_definition(&"age.castle")
	var age_imperial: AgeDefinition = SkirmishContentRegistry.get_age_definition(&"age.imperial")
	assert_not_null(age_outpost)
	assert_not_null(age_castle)
	assert_not_null(age_imperial)
	if age_outpost == null or age_castle == null or age_imperial == null:
		return
	var unique_ids: Array[StringName] = NationRegistry.get_all_unique_unit_ids()
	for nation_id: StringName in NationRegistry.get_nation_ids():
		var nation: NationDefinition = NationRegistry.get_nation_definition(nation_id)
		assert_not_null(nation)
		if nation == null:
			continue
		var own_unique: Array[StringName] = nation.unique_units
		assert_eq(own_unique.size(), 2)
		var rival_unique: Array[StringName] = []
		for other_id: StringName in unique_ids:
			if not own_unique.has(other_id):
				rival_unique.append(other_id)
		var imperial_trainable: int = 0
		var castle_trainable: int = 0
		var imperial_only_shared: Array[StringName] = [
			&"unit.paladin", &"unit.champion", &"unit.archmage",
			&"unit.dragoon", &"unit.legionnaire", &"unit.warlord",
		]
		for unit_id: StringName in trains:
			var owner_nation: NationDefinition = NationRegistry.get_item_owner_nation(unit_id)
			var expected_imperial: bool = owner_nation == null or own_unique.has(unit_id)
			var expected_castle: bool = expected_imperial and not imperial_only_shared.has(unit_id)
			var imperial_ok: bool = _is_trainable(nation_id, age_imperial.order, unit_id, trains)
			var castle_ok: bool = _is_trainable(nation_id, age_castle.order, unit_id, trains)
			assert_eq(imperial_ok, expected_imperial,
				"%s imperial-age availability of %s" % [String(nation_id), String(unit_id)])
			assert_eq(castle_ok, expected_castle,
				"%s castle-age availability of %s" % [String(nation_id), String(unit_id)])
			if imperial_ok:
				imperial_trainable += 1
			if castle_ok:
				castle_trainable += 1
		for unit_id: StringName in rival_unique:
			for age_order: int in [age_outpost.order, age_castle.order, age_imperial.order]:
				assert_false(
					_is_trainable(nation_id, age_order, unit_id, trains),
					"%s must never train rival unique %s at age order %d" % [
						String(nation_id), String(unit_id), age_order
					]
				)
		for own_id: StringName in own_unique:
			assert_false(
				_is_trainable(nation_id, age_outpost.order, own_id, trains),
				"%s own unique %s is age-locked at outpost" % [String(nation_id), String(own_id)]
			)
			assert_true(
				_is_trainable(nation_id, age_castle.order, own_id, trains),
				"%s own unique %s unlocks by castle age" % [String(nation_id), String(own_id)]
			)
		assert_false(_is_trainable(nation_id, age_imperial.order, &"unit.worker", trains))
		assert_false(_is_trainable(nation_id, age_imperial.order, &"unit.war_galley", trains))
		assert_eq(castle_trainable, 45, "%s has 43 shared + 2 own units at castle age" % String(nation_id))
		assert_eq(imperial_trainable, 51, "%s has 49 shared + 2 own units at imperial" % String(nation_id))
	# Shared age gates: skirmisher feudal, paladin imperial.
	assert_false(_is_trainable(&"nation.aurelith", age_outpost.order, &"unit.skirmisher", trains))
	assert_true(_is_trainable(&"nation.aurelith", age_castle.order, &"unit.skirmisher", trains))
	assert_false(_is_trainable(&"nation.aurelith", age_castle.order, &"unit.paladin", trains))
	assert_true(_is_trainable(&"nation.aurelith", age_imperial.order, &"unit.paladin", trains))


func test_castle_registry_age_and_ui_wiring() -> void:
	assert_eq(SkirmishContentRegistry.validate_building_tree(), PackedStringArray(), "building tree valid")
	assert_eq(SkirmishContentRegistry.validate_ages(), PackedStringArray(), "age unlocks valid")
	var castle_age: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(CASTLE_ID)
	var grand_age: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(GRAND_CASTLE_ID)
	assert_not_null(castle_age)
	assert_not_null(grand_age)
	if castle_age != null and grand_age != null:
		assert_eq(castle_age.age_id, &"age.castle")
		assert_eq(castle_age.order, 3)
		assert_eq(grand_age.age_id, &"age.imperial")
		assert_eq(grand_age.order, 4)
	var unlock_counts: Dictionary = {}
	for age_id: StringName in SkirmishContentRegistry.get_age_ids():
		var age: AgeDefinition = SkirmishContentRegistry.get_age_definition(age_id)
		if age == null:
			continue
		for building_id: StringName in age.unlocked_buildings:
			unlock_counts[building_id] = int(unlock_counts.get(building_id, 0)) + 1
	assert_eq(int(unlock_counts.get(CASTLE_ID, 0)), 1, "castle unlocked by exactly one age")
	assert_eq(int(unlock_counts.get(GRAND_CASTLE_ID, 0)), 1, "grand castle unlocked by exactly one age")
	var buildable: Array[StringName] = SkirmishContentRegistry.get_buildable_building_ids()
	assert_true(buildable.has(CASTLE_ID), "castle appears in buildable list")
	assert_false(buildable.has(GRAND_CASTLE_ID), "grand castle is never offered for direct construction")
	# Display names and procedural icon coverage for both keys.
	for building_id: StringName in [CASTLE_ID, GRAND_CASTLE_ID]:
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		assert_eq(String(SkirmishHudFormat.BUILDING_DISPLAY_NAMES.get(building_id, "")), definition.display_name)
		assert_eq(PlaceholderModelFactory.get_display_name(building_id), definition.display_name)
		assert_true(HudIconCatalog.is_known_key(building_id), "%s has a known icon key" % String(building_id))
		assert_true(_icon_opaque_pixels(building_id) > 150, "%s icon draws visible art" % String(building_id))
	assert_true(SkirmishHudFormat.BUILDING_ORDER.has(CASTLE_ID), "castle in fallback build order")
	assert_false(SkirmishHudFormat.BUILDING_ORDER.has(GRAND_CASTLE_ID), "grand castle absent from build bar order")
	assert_true(ContentGallery.BUILDING_ORDER.has(CASTLE_ID), "castle in content gallery")
	assert_false(ContentGallery.BUILDING_ORDER.has(GRAND_CASTLE_ID), "gallery shows the shared castle model once")


func test_castle_model_grounded_footprint_and_materials() -> void:
	assert_true(PlaceholderModelFactory.is_known_key(&"building.castle"))
	assert_true(PlaceholderModelFactory.is_known_key(&"building.grand_castle"))
	assert_almost_eq(ModelScalePolicy.get_structure_scale(&"building.castle"), 1.0, 0.0001)
	assert_almost_eq(ModelScalePolicy.get_structure_scale(&"building.grand_castle"), 1.0, 0.0001)
	for key: StringName in [&"building.castle", &"building.grand_castle"]:
		var model: Node3D = PlaceholderModelFactory.build_structure_model(key)
		assert_not_null(model, "%s model builds" % String(key))
		if model == null:
			continue
		var bounds: AABB = _model_aabb(model)
		assert_less_equal(bounds.size.x, 4.4 + 0.01, "%s fits 4.4 m width (%.3f)" % [String(key), bounds.size.x])
		assert_less_equal(bounds.size.z, 4.4 + 0.01, "%s fits 4.4 m depth (%.3f)" % [String(key), bounds.size.z])
		assert_true(bounds.position.y >= -0.02, "%s rests on y=0 (min y %.3f)" % [String(key), bounds.position.y])
		assert_greater(bounds.end.y, 6.5, "%s keep reads tall (%.2f m)" % [String(key), bounds.end.y])
		var mesh_count: int = PlaceholderModelFactory.count_meshes(model)
		assert_true(mesh_count >= 90, "%s has rich primitive detail (%d meshes)" % [String(key), mesh_count])
		var names: Dictionary = {}
		_collect_materials(model, names)
		var has_team: bool = false
		for material_name: Variant in names.keys():
			var name_text: String = String(material_name)
			assert_true(
				name_text.begins_with("building_") or name_text.begins_with("placeholder_team_blue"),
				"%s uses remapped building or team materials (%s)" % [String(key), name_text]
			)
			if name_text.begins_with("placeholder_team_blue"):
				has_team = true
		assert_true(has_team, "%s carries team_blue banners" % String(key))
		model.free()
