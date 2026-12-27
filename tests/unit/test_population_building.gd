extends "res://tests/framework/test_case.gd"
## Unit contract for the population building "House" (building.house):
## data-driven stats, registry/build-menu order, Outpost age unlock, unique
## HUD role summary and the primitive-only timber-frame cottage model.

const HOUSE_ID: StringName = &"building.house"
const FOOTPRINT_OVERHANG: float = 0.25
const EXPECTED_FEATURES: Array[String] = [
	"FrontRoofSlope", "BackRoofSlope", "GabledDormer", "PorchRoof",
	"HouseWindow", "Woodpile", "ChoppingStump", "HousePennant",
]


func _iter_nodes(root: Node) -> Array[Node]:
	var nodes: Array[Node] = [root]
	for child: Node in root.get_children():
		nodes.append_array(_iter_nodes(child))
	return nodes


func _model_aabb(root: Node3D) -> AABB:
	var result := AABB()
	var first: bool = true
	for node: Node in _iter_nodes(root):
		if node is MeshInstance3D:
			var mesh: MeshInstance3D = node as MeshInstance3D
			var relative: Transform3D = Transform3D.IDENTITY
			var cursor: Node = mesh
			while cursor != null and cursor != root:
				if cursor is Node3D:
					relative = (cursor as Node3D).transform * relative
				cursor = cursor.get_parent()
			if root != null:
				relative = root.transform * relative
			var box: AABB = relative * mesh.get_aabb()
			if first:
				result = box
				first = false
			else:
				result = result.merge(box)
	return result


func _all_building_definitions() -> Dictionary:
	return SkirmishContentRegistry.get_building_definitions()


func test_house_definition_contract_and_stats() -> void:
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(HOUSE_ID)
	assert_not_null(definition, "building.house definition loads")
	if definition == null:
		return
	assert_eq(definition.validate(), PackedStringArray(), "House definition validates cleanly")
	assert_true(definition.is_valid(), "House definition is valid")
	assert_eq(definition.building_id, HOUSE_ID)
	assert_eq(definition.display_name, "House")
	assert_eq(definition.model_key, HOUSE_ID)
	assert_almost_eq(definition.max_health, 220.0)
	assert_eq(definition.footprint, Vector2(2.2, 2.2), "2.2 m footprint")
	assert_almost_eq(definition.get_footprint_radius(), 1.1, 0.001, "2.2 m footprint radius is 1.1 m")
	assert_eq(definition.get_cost(), {"wood": 40, "stone": 0, "gold": 0}, "40 wood, no other cost")
	assert_eq(definition.food_cost, 0)
	assert_almost_eq(definition.build_time_seconds, 10.0)
	assert_eq(definition.population_bonus, 10, "+10 population cap per House")
	assert_true(definition.dropoff_kinds.is_empty(), "House is not a drop-off")
	assert_true(definition.trains.is_empty(), "House trains nothing")
	assert_almost_eq(definition.attack_damage, 0.0)
	assert_almost_eq(definition.attack_range, 0.0)
	assert_almost_eq(definition.attack_interval, 1.0)
	assert_almost_eq(definition.heal_per_second, 0.0)
	assert_almost_eq(definition.income_gold_per_second, 0.0)
	assert_almost_eq(definition.income_food_per_second, 0.0)
	assert_true(definition.buildable, "House is player-buildable")
	assert_false(definition.blocks_movement, "House does not block unit movement")
	assert_eq(definition.upgrades_to, &"", "House is not part of an upgrade chain")
	assert_false(definition.requires_water, "House is a land building")
	assert_almost_eq(definition.vision_range, 7.0)
	assert_eq(definition.prerequisite_buildings, [&"building.town_center"] as Array[StringName], "House requires a Town Center")
	assert_eq(definition.get_prerequisites(), [&"building.town_center"] as Array[StringName])


func test_house_registry_order_age_unlock_and_buildable_roster() -> void:
	assert_true(SkirmishContentRegistry.BUILDING_FILES.has(HOUSE_ID), "House is in BUILDING_FILES")
	var file_keys: Array = SkirmishContentRegistry.BUILDING_FILES.keys()
	assert_eq(file_keys.find(HOUSE_ID), 2, "House registers right after Town Center and Campfire so it lands on build-menu page 1")
	var definitions: Dictionary = _all_building_definitions()
	assert_eq(definitions.size(), 36)
	assert_eq(definitions.keys().find(HOUSE_ID), 2, "definition order mirrors BUILDING_FILES for the build menu")
	var buildable: Array[StringName] = SkirmishContentRegistry.get_buildable_building_ids()
	assert_eq(buildable.size(), 28)
	assert_eq(buildable.find(HOUSE_ID), 2, "House is the third buildable tile (Town Center, Campfire, House)")
	assert_eq(buildable[0], &"building.town_center")
	assert_eq(buildable[1], &"building.campfire")
	assert_eq(buildable[3], &"building.resource_camp")
	assert_true(buildable.has(HOUSE_ID), "House is buildable")
	# Age unlock: Outpost only, never repeated in later ages or nation lists.
	assert_true(SkirmishContentRegistry.AGE_FILES.has(&"age.outpost"))
	var outpost: AgeDefinition = SkirmishContentRegistry.get_age_definition(&"age.outpost")
	assert_not_null(outpost)
	if outpost != null:
		assert_eq(outpost.validate(), PackedStringArray(), "Outpost age validates")
		assert_true(outpost.unlocked_buildings.has(HOUSE_ID), "House unlocks in Outpost")
		assert_eq(outpost.unlocked_buildings.find(HOUSE_ID), 2, "Outpost unlock order follows the build bar")
		assert_eq(outpost.unlocked_buildings.size(), 12)
	for age_id: StringName in [&"age.feudal", &"age.castle", &"age.imperial"]:
		var age: AgeDefinition = SkirmishContentRegistry.get_age_definition(age_id)
		assert_not_null(age, "age %s loads" % String(age_id))
		if age != null:
			assert_false(age.unlocked_buildings.has(HOUSE_ID), "%s must not re-list House" % String(age_id))
	var unlocking_age: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(HOUSE_ID)
	assert_not_null(unlocking_age, "House has an unlocking age")
	if unlocking_age != null:
		assert_eq(unlocking_age.age_id, &"age.outpost")
	assert_true((SkirmishContentRegistry.get_unlocked_ids_up_to(1)["buildings"] as Array).has(HOUSE_ID), "House is unlocked from the first age")
	assert_eq(SkirmishContentRegistry.validate_ages(), PackedStringArray(), "age graph stays valid")
	assert_eq(SkirmishContentRegistry.validate_building_tree(), PackedStringArray(), "building tree stays valid")
	assert_false(NationRegistry.is_nation_unique_item(HOUSE_ID), "House is a shared building, not nation-unique")


func test_house_role_summary_is_unique_and_emphasizes_population_cap() -> void:
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(HOUSE_ID)
	assert_not_null(definition)
	if definition == null:
		return
	var summary: String = definition.role_summary.strip_edges()
	assert_false(summary.is_empty(), "role_summary is non-empty")
	assert_true(summary.contains("population cap"), "role_summary names the population cap early for the tile hint")
	assert_true(summary.contains("10"), "role_summary states the +10 cap value")
	assert_true(summary.find("population cap") < 20, "population cap wording starts early so the 34-char build-tile hint names it")
	assert_true(summary.find("by 10") < 34, "the +10 value fits the 34-char tile hint")
	assert_true(summary.contains("Houses"), "role_summary explains multiple Houses stack")
	assert_false(summary.contains("...") or summary.contains("…"), "role_summary has no ellipsis")
	assert_true(summary.ends_with("."), "role_summary is a complete sentence")
	assert_less_equal(float(summary.length()), 140.0, "role_summary stays tooltip-sized")
	var shared_count: int = 0
	for raw_id: Variant in _all_building_definitions().keys():
		var other: BuildingDefinition = _all_building_definitions()[raw_id] as BuildingDefinition
		if other == null:
			continue
		var other_summary: String = other.role_summary.strip_edges()
		assert_false(other_summary.is_empty(), "%s role_summary non-empty" % String(other.building_id))
		if String(other.building_id) == String(HOUSE_ID):
			shared_count += 1
			continue
		assert_false(other_summary.to_lower() == summary.to_lower(), "House role_summary must be unique (collides with %s)" % String(other.building_id))
	assert_eq(shared_count, 1, "House appears once in the building registry")


func test_house_model_factory_registration_and_primitive_only() -> void:
	assert_true(PlaceholderModelFactory.is_known_key(HOUSE_ID), "House model key is known")
	assert_true(PlaceholderModelFactory.STRUCTURE_KEYS.has(HOUSE_ID), "House is in STRUCTURE_KEYS")
	assert_eq(PlaceholderModelFactory.get_display_name(HOUSE_ID), "House")
	assert_eq(PlaceholderModelFactory.DISPLAY_NAMES.get(HOUSE_ID, ""), "House")
	var direct: Node3D = StructureModelFactory.build(HOUSE_ID)
	assert_not_null(direct, "StructureModelFactory dispatches building.house")
	if direct != null:
		assert_true(direct is Node3D, "House model root is Node3D")
		assert_eq(direct.name, &"HouseBuildingModel")
		direct.free()
	var model: Node3D = PlaceholderModelFactory.build_structure_model(HOUSE_ID)
	assert_not_null(model, "PlaceholderModelFactory builds the House")
	if model == null:
		return
	var facade: Node3D = PlaceholderModelFactory.build_model(HOUSE_ID)
	assert_not_null(facade, "facade builder builds the House")
	if facade != null:
		facade.free()
	var features: Dictionary = {}
	for node: Node in _iter_nodes(model):
		if node is Node3D or node is MeshInstance3D:
			pass
		else:
			fail("House model contains non-Node3D node %s" % node.name)
		assert_null(node.get_script(), "House model node %s must not carry a script" % node.name)
		assert_false(node is CollisionObject3D, "House model must not contain physics bodies")
		assert_false(node is CollisionShape3D, "House model must not contain collision shapes")
		features[String(node.name)] = true
	var mesh_count: int = PlaceholderModelFactory.count_meshes(model)
	assert_true(mesh_count >= 100, "House model is detailed (got %d meshes)" % mesh_count)
	assert_less_equal(float(mesh_count), 145.0, "House model stays within the content gallery mesh budget (got %d)" % mesh_count)
	for feature: String in EXPECTED_FEATURES:
		assert_true(features.has(feature), "House model includes readable feature node %s" % feature)
	model.free()


func test_house_model_bounds_and_team_color_accents() -> void:
	var model: Node3D = PlaceholderModelFactory.build_structure_model(HOUSE_ID)
	assert_not_null(model)
	if model == null:
		return
	var bounds: AABB = _model_aabb(model)
	var half_x: float = maxf(absf(bounds.position.x), absf(bounds.end.x))
	var half_z: float = maxf(absf(bounds.position.z), absf(bounds.end.z))
	assert_true(bounds.position.y >= -0.01 and bounds.position.y <= 0.02, "House rests on y=0 (min y %.3f)" % bounds.position.y)
	assert_true(bounds.size.y >= 3.5 and bounds.size.y <= 4.0, "House height %.2f should read as a 3.5-4.0 m two-storey cottage" % bounds.size.y)
	var center_x: float = (bounds.position.x + bounds.end.x) * 0.5
	var center_z: float = (bounds.position.z + bounds.end.z) * 0.5
	assert_true(absf(center_x) <= 0.05 and absf(center_z) <= 0.05, "House is centred on x/z (%.3f, %.3f)" % [center_x, center_z])
	assert_true(half_x <= 1.1 + FOOTPRINT_OVERHANG, "House half-x %.3f fits the 2.2 m footprint (+0.25)" % half_x)
	assert_true(half_z <= 1.1 + FOOTPRINT_OVERHANG, "House half-z %.3f fits the 2.2 m footprint (+0.25)" % half_z)
	# Team-blue shutters and pennant recolor cleanly for both teams.
	var accents: int = 0
	for node: Node in _iter_nodes(model):
		if node is MeshInstance3D:
			var mesh: MeshInstance3D = node as MeshInstance3D
			var material: StandardMaterial3D = mesh.material_override as StandardMaterial3D
			assert_not_null(material, "House mesh %s uses a palette material override" % mesh.name)
			if material == null:
				continue
			assert_true(PlaceholderPalette.has_material(StringName(String(material.resource_name).trim_prefix("placeholder_"))), "House mesh %s uses a declared palette material (%s)" % [mesh.name, material.resource_name])
			if String(material.resource_name) in ["placeholder_team_blue", "placeholder_team_blue_dark", "placeholder_team_blue_light"]:
				accents += 1
	assert_greater(float(accents), 0.0, "House carries team-blue accents")
	var recolored: int = TeamColorApplier.apply_to_model(model, TeamColors.ENEMY_COLOR, 0.65)
	assert_eq(recolored, accents, "every team-blue House accent recolors")
	assert_eq(TeamColorApplier.get_recolored_mesh_count(model), accents, "recolored House mesh count")
	model.free()
