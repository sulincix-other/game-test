extends "res://tests/framework/test_case.gd"
## Pure unit tests for HUD visual anchors after the unit/building/ship scale
## pass: world health-bar anchor heights and unit selection/picking radii.

const HealthBarCandidates = preload("res://scripts/presentation/skirmish/health_bar_candidates.gd")

func _obs(radius: float, naval: bool, hero: bool) -> HealthBarRules.Observation:
	var observation := HealthBarRules.Observation.new()
	observation.selection_radius = radius
	observation.is_naval = naval
	observation.is_hero = hero
	return observation


func test_unit_anchor_heights_match_scaled_visual_kinds() -> void:
	var humanoid: float = HealthBarRules.unit_anchor_height(
		0.55, false, false, &"unit.swordsman", &"infantry"
	)
	var worker: float = HealthBarRules.unit_anchor_height(
		0.55, false, false, &"unit.worker", &"worker"
	)
	var mounted: float = HealthBarRules.unit_anchor_height(
		0.9, false, false, &"unit.knight", &"cavalry"
	)
	var siege: float = HealthBarRules.unit_anchor_height(
		1.0, false, false, &"unit.trebuchet", &"siege"
	)
	var beast: float = HealthBarRules.unit_anchor_height(
		0.65, false, false, &"unit.war_hound", &"infantry"
	)
	var hero: float = HealthBarRules.unit_anchor_height(
		0.55, false, true, &"hero.knight", &"infantry"
	)
	var hero_mounted: float = HealthBarRules.unit_anchor_height(
		0.55, false, true, &"hero.knight", &"infantry", true
	)
	var hero_cavalry_role: float = HealthBarRules.unit_anchor_height(
		0.55, false, true, &"hero.knight", &"cavalry"
	)
	assert_almost_eq(humanoid, 2.1, 0.0001, "humanoid anchor")
	assert_almost_eq(worker, 2.1, 0.0001, "worker anchor")
	assert_true(humanoid >= 1.9 and humanoid <= 2.15, "humanoid anchor range")
	assert_true(mounted >= 2.6 and mounted <= 3.0, "mounted anchor range")
	assert_true(siege >= 2.6 and siege <= 3.0, "siege anchor range")
	assert_almost_eq(beast, 1.6, 0.0001, "beast anchor")
	assert_almost_eq(hero, humanoid, 0.0001, "hero anchor matches humanoid")
	assert_true(hero >= 1.9 and hero <= 2.15, "hero anchor range")
	assert_true(hero_mounted > hero, "mounted hero rises")
	assert_true(hero_mounted <= 2.7 + 0.0001, "mounted hero max")
	assert_almost_eq(hero_cavalry_role, hero_mounted, 0.0001, "cavalry-role hero")
	assert_true(beast < humanoid, "beast below humanoid")
	assert_true(hero <= humanoid + 0.0001, "hero not above humanoid")
	assert_true(hero < hero_mounted, "mounted hero above foot hero")
	assert_true(hero_mounted < mounted, "mounted units above mounted hero")
	# Fallback classification without a model key (radius-only legacy path).
	assert_almost_eq(
		HealthBarRules.unit_anchor_height(0.55, false, false), 2.1, 0.0001,
		"small radius fallback"
	)
	assert_almost_eq(
		HealthBarRules.unit_anchor_height(0.8, false, false), 2.95, 0.0001,
		"large radius fallback"
	)
	assert_true(
		HealthBarRules.unit_anchor_height(0.55, true, false) > 0.0,
		"naval fallback positive"
	)


func test_naval_anchor_heights_scale_with_ship_keys() -> void:
	assert_eq(
		HealthBarRules.NAVAL_ANCHOR_HEIGHTS.size(),
		ModelScalePolicy.NAVAL_SCALES.size(),
		"every scaled ship has an anchor"
	)
	for raw_key: Variant in ModelScalePolicy.NAVAL_SCALES.keys():
		var key: StringName = raw_key as StringName
		assert_true(HealthBarRules.NAVAL_ANCHOR_HEIGHTS.has(key), "anchor key %s" % key)
		var anchor: float = HealthBarRules.unit_anchor_height(1.0, true, false, key, &"naval")
		assert_almost_eq(anchor, float(HealthBarRules.NAVAL_ANCHOR_HEIGHTS[key]), 0.0001)
		assert_true(anchor >= 2.2 and anchor <= 4.65, "naval anchor range %s" % key)
		var radius: float = UnitSelectionRadiusRules.selection_radius_for(
			key, &"naval", true, false
		)
		assert_almost_eq(
			HealthBarRules.unit_anchor_height(radius, true, false, key, &"naval"),
			anchor, 0.0001, "naval branch ignores large-radius fallback"
		)
	var fishing: float = float(HealthBarRules.NAVAL_ANCHOR_HEIGHTS[&"unit.fishing_boat"])
	var fire_ship: float = float(HealthBarRules.NAVAL_ANCHOR_HEIGHTS[&"unit.fire_ship"])
	var ram_ship: float = float(HealthBarRules.NAVAL_ANCHOR_HEIGHTS[&"unit.ram_ship"])
	var war_galley: float = float(HealthBarRules.NAVAL_ANCHOR_HEIGHTS[&"unit.war_galley"])
	var cog: float = float(HealthBarRules.NAVAL_ANCHOR_HEIGHTS[&"unit.merchant_cog"])
	var galleon: float = float(HealthBarRules.NAVAL_ANCHOR_HEIGHTS[&"unit.bombard_galleon"])
	var flagship: float = float(HealthBarRules.NAVAL_ANCHOR_HEIGHTS[&"unit.flagship"])
	assert_true(fishing >= 2.2 and fishing < fire_ship, "fishing boat lowest")
	assert_true(fire_ship <= ram_ship and ram_ship < war_galley, "escort progression")
	assert_true(war_galley < cog and cog < galleon, "mast progression")
	assert_true(galleon < flagship, "flagship tallest")
	assert_almost_eq(flagship, 4.63, 0.0001, "flagship anchor")
	assert_almost_eq(
		HealthBarRules.unit_anchor_height(1.0, true, false, &"unit.unknown_ship", &"naval"),
		HealthBarRules.NAVAL_ANCHOR_HEIGHT, 0.0001, "unknown ship fallback"
	)


func test_building_anchor_clamp_margin_and_fallbacks() -> void:
	assert_true(
		HealthBarRules.BUILDING_VISUAL_MARGIN >= 0.8
		and HealthBarRules.BUILDING_VISUAL_MARGIN <= 1.0,
		"building margin 0.8-1.0"
	)
	assert_true(
		HealthBarRules.BUILDING_MIN_ANCHOR_HEIGHT >= 1.8
		and HealthBarRules.BUILDING_MIN_ANCHOR_HEIGHT <= 2.1,
		"building min 1.8-2.1"
	)
	assert_true(HealthBarRules.BUILDING_MAX_ANCHOR_HEIGHT <= 10.0, "building max <= 10")
	assert_almost_eq(
		HealthBarRules.clamp_building_anchor_height(0.0),
		HealthBarRules.BUILDING_MIN_ANCHOR_HEIGHT, 0.0001, "zero clamps to min"
	)
	assert_almost_eq(
		HealthBarRules.clamp_building_anchor_height(-5.0),
		HealthBarRules.BUILDING_MIN_ANCHOR_HEIGHT, 0.0001, "negative clamps to min"
	)
	assert_almost_eq(
		HealthBarRules.clamp_building_anchor_height(100.0),
		HealthBarRules.BUILDING_MAX_ANCHOR_HEIGHT, 0.0001, "large clamps to max"
	)
	assert_almost_eq(
		HealthBarRules.clamp_building_anchor_height(NAN),
		HealthBarRules.BUILDING_MIN_ANCHOR_HEIGHT, 0.0001, "NaN clamps to min"
	)
	var campfire_top: float = 1.17
	var campfire: float = HealthBarRules.clamp_building_anchor_height(
		campfire_top + HealthBarRules.BUILDING_VISUAL_MARGIN
	)
	assert_true(campfire >= 1.9 and campfire <= 2.15, "campfire bar just above roof")
	assert_true(campfire > campfire_top + 0.7, "campfire visual clearance")
	var house: float = HealthBarRules.clamp_building_anchor_height(
		3.55 + HealthBarRules.BUILDING_VISUAL_MARGIN
	)
	assert_almost_eq(house, 4.45, 0.0001, "house measured anchor")
	var town_center: float = HealthBarRules.clamp_building_anchor_height(
		7.50 + HealthBarRules.BUILDING_VISUAL_MARGIN
	)
	assert_true(town_center >= 8.2 and town_center <= 8.8, "town center 8.2-8.8")
	assert_almost_eq(town_center, 8.4, 0.0001, "town center measured anchor")
	var fallback_0: float = HealthBarRules.building_fallback_anchor_height(Vector2.ZERO)
	var fallback_22: float = HealthBarRules.building_fallback_anchor_height(Vector2(2.2, 2.2))
	var fallback_33: float = HealthBarRules.building_fallback_anchor_height(Vector2(3.3, 3.3))
	var fallback_44: float = HealthBarRules.building_fallback_anchor_height(Vector2(4.4, 4.4))
	var fallback_neg: float = HealthBarRules.building_fallback_anchor_height(Vector2(-2.0, -1.0))
	assert_almost_eq(fallback_0, HealthBarRules.BUILDING_FALLBACK_BASE_HEIGHT, 0.0001)
	assert_almost_eq(fallback_neg, fallback_0, 0.0001, "negative footprint treated as zero")
	assert_true(fallback_0 < fallback_22 and fallback_22 < fallback_33, "fallback grows")
	assert_true(fallback_33 < fallback_44, "fallback grows for 4.4 footprint")
	assert_true(fallback_44 <= HealthBarRules.BUILDING_MAX_ANCHOR_HEIGHT, "fallback max")
	assert_true(
		fallback_0 >= HealthBarRules.BUILDING_MIN_ANCHOR_HEIGHT, "fallback min clamp"
	)


func test_unit_bar_widths_handle_naval_radii() -> void:
	var human_radius: float = UnitSelectionRadiusRules.HUMANOID_RADIUS
	var mounted_radius: float = UnitSelectionRadiusRules.MOUNTED_RADIUS
	var siege_radius: float = UnitSelectionRadiusRules.SIEGE_RADIUS
	var fishing_radius: float = UnitSelectionRadiusRules.selection_radius_for(
		&"unit.fishing_boat", &"worker", true, false
	)
	var flagship_radius: float = UnitSelectionRadiusRules.selection_radius_for(
		&"unit.flagship", &"naval", true, false
	)
	var human_width: float = HealthBarRules.unit_bar_width(human_radius, false, 1.0)
	var mounted_width: float = HealthBarRules.unit_bar_width(mounted_radius, false, 1.0)
	var siege_width: float = HealthBarRules.unit_bar_width(siege_radius, false, 1.0)
	var fishing_width: float = HealthBarRules.unit_bar_width(fishing_radius, false, 1.0)
	var flagship_width: float = HealthBarRules.unit_bar_width(flagship_radius, false, 1.0)
	assert_almost_eq(human_width, HealthBarRules.UNIT_BAR_WIDTH, 0.0001, "humanoid width")
	assert_almost_eq(mounted_width, HealthBarRules.UNIT_LARGE_BAR_WIDTH, 0.0001)
	assert_almost_eq(siege_width, HealthBarRules.UNIT_LARGE_BAR_WIDTH, 0.0001)
	assert_true(fishing_width >= HealthBarRules.UNIT_LARGE_BAR_WIDTH, "boat large-bar tier")
	assert_true(flagship_width > fishing_width, "flagship bar wider than boat")
	assert_true(fishing_width > human_width, "boat bar wider than humanoid")
	assert_almost_eq(
		HealthBarRules.unit_bar_width(0.55, true, 1.0), HealthBarRules.HERO_BAR_WIDTH,
		0.0001, "hero width"
	)
	for zoom: float in [0.85, 1.0, 1.15]:
		for radius: float in [human_radius, mounted_radius, flagship_radius]:
			var width: float = HealthBarRules.unit_bar_width(radius, false, zoom)
			assert_true(
				width >= HealthBarRules.UNIT_BAR_MIN_WIDTH
				and width <= HealthBarRules.UNIT_BAR_MAX_WIDTH,
				"bar width clamped"
			)


func test_selection_radii_match_scaled_footprints() -> void:
	assert_almost_eq(
		UnitSelectionRadiusRules.selection_radius_for(&"unit.swordsman", &"infantry"),
		0.55, 0.0001, "humanoid stays 0.55"
	)
	assert_almost_eq(
		UnitSelectionRadiusRules.selection_radius_for(&"unit.worker", &"worker"),
		0.55, 0.0001, "worker stays 0.55"
	)
	assert_almost_eq(
		UnitSelectionRadiusRules.selection_radius_for(&"unit.archer", &"ranged"),
		0.55, 0.0001, "archer stays 0.55"
	)
	for raw_key: Variant in ModelScalePolicy.MOUNTED_KEYS:
		var radius: float = UnitSelectionRadiusRules.selection_radius_for(
			raw_key as StringName, &"cavalry"
		)
		assert_true(radius >= 0.8 and radius <= 1.1, "mounted radius %s" % raw_key)
		assert_almost_eq(radius, UnitSelectionRadiusRules.MOUNTED_RADIUS, 0.0001)
	for raw_key: Variant in ModelScalePolicy.SIEGE_KEYS:
		var radius: float = UnitSelectionRadiusRules.selection_radius_for(
			raw_key as StringName, &"siege"
		)
		assert_true(radius >= 0.8 and radius <= 1.1, "siege radius %s" % raw_key)
		assert_almost_eq(radius, UnitSelectionRadiusRules.SIEGE_RADIUS, 0.0001)
	assert_almost_eq(
		UnitSelectionRadiusRules.HERO_RADIUS,
		UnitSelectionRadiusRules.HUMANOID_RADIUS, 0.0001, "hero radius matches humanoid"
	)
	assert_almost_eq(
		UnitSelectionRadiusRules.selection_radius_for(&"hero.knight", &"infantry", false, true),
		0.55, 0.0001, "hero radius"
	)
	assert_almost_eq(
		UnitSelectionRadiusRules.selection_radius_for(&"hero.ranger", &"ranged"),
		0.55, 0.0001, "hero key classified without flag"
	)
	var beast_radius: float = UnitSelectionRadiusRules.selection_radius_for(
		&"unit.war_hound", &"infantry"
	)
	assert_true(beast_radius >= 0.55 and beast_radius <= 0.7, "beast compact radius")
	var hull_order: Array[StringName] = [
		&"unit.fishing_boat", &"unit.scout_skiff", &"unit.fire_ship", &"unit.ram_ship",
		&"unit.merchant_cog", &"unit.transport_ship", &"unit.war_galley",
		&"unit.turtle_ship", &"unit.ballista_galley", &"unit.bombard_galleon",
		&"unit.flagship",
	]
	var previous_radius: float = 0.0
	for key: StringName in hull_order:
		var radius: float = UnitSelectionRadiusRules.selection_radius_for(key, &"naval", true)
		assert_true(radius >= 0.9 and radius <= 2.4, "naval radius bounds %s" % key)
		assert_true(radius >= previous_radius, "naval radius non-decreasing %s" % key)
		previous_radius = radius
	var fishing_radius: float = UnitSelectionRadiusRules.selection_radius_for(
		&"unit.fishing_boat", &"worker", true
	)
	var flagship_radius: float = UnitSelectionRadiusRules.selection_radius_for(
		&"unit.flagship", &"naval", true
	)
	var galleon_radius: float = UnitSelectionRadiusRules.selection_radius_for(
		&"unit.bombard_galleon", &"naval", true
	)
	assert_almost_eq(fishing_radius, 0.9, 0.0001, "fishing boat radius")
	assert_true(flagship_radius >= 1.8 and flagship_radius <= 2.2, "flagship radius")
	assert_true(flagship_radius <= 2.4, "flagship radius cap")
	assert_true(galleon_radius >= 1.8 and galleon_radius <= 2.2, "galleon radius")
	assert_almost_eq(
		UnitSelectionRadiusRules.selection_radius_for(&"", &"naval", true),
		UnitSelectionRadiusRules.NAVAL_FALLBACK_RADIUS, 0.0001, "naval fallback"
	)
	assert_almost_eq(
		UnitSelectionRadiusRules.selection_radius_for(&"", &"cavalry"),
		UnitSelectionRadiusRules.MOUNTED_RADIUS, 0.0001, "cavalry role fallback"
	)
	assert_almost_eq(
		UnitSelectionRadiusRules.selection_radius_for(&"", &"siege"),
		UnitSelectionRadiusRules.SIEGE_RADIUS, 0.0001, "siege role fallback"
	)
	assert_almost_eq(
		UnitSelectionRadiusRules.selection_radius_for(&"unit.unknown", &"infantry"),
		UnitSelectionRadiusRules.HUMANOID_RADIUS, 0.0001, "unknown fallback"
	)
	# Mirrored network view picking widens with radius.
	var human_pick: float = UnitSelectionRadiusRules.mirror_pick_radius_px(0.55, 28.0)
	var boat_pick: float = UnitSelectionRadiusRules.mirror_pick_radius_px(fishing_radius, 28.0)
	var flagship_pick: float = UnitSelectionRadiusRules.mirror_pick_radius_px(
		flagship_radius, 28.0
	)
	assert_almost_eq(human_pick, 28.0, 0.0001, "humanoid pick unchanged")
	assert_true(boat_pick > human_pick, "boat pick wider")
	assert_true(flagship_pick > boat_pick, "flagship pick widest")


func test_network_hud_entity_radius_uses_shared_ruler() -> void:
	var cases: Array = [
		[&"unit.swordsman", &"infantry", &"unit.swordsman", &"land", 0.55],
		[&"unit.cavalry", &"cavalry", &"unit.cavalry", &"land", 0.9],
		[&"unit.catapult", &"siege", &"unit.catapult", &"land", 1.0],
		[&"unit.fishing_boat", &"worker", &"unit.fishing_boat", &"naval", 0.9],
		[&"unit.flagship", &"naval", &"unit.flagship", &"naval", 2.1],
		[&"unit.bombard_galleon", &"naval", &"unit.bombard_galleon", &"naval", 1.85],
	]
	for row: Array in cases:
		var def_id: StringName = row[0] as StringName
		var definition := UnitDefinition.new()
		definition.unit_id = def_id
		definition.role = row[1] as StringName
		definition.model_key = row[2] as StringName
		definition.movement_domain = row[3] as StringName
		var entry: Dictionary = {
			"id": 1, "kind": "unit", "def_id": String(def_id), "owner": 1,
		}
		var hud_entity := NetworkHudEntity.new()
		hud_entity.setup_entity(entry, definition)
		assert_almost_eq(
			hud_entity.get_selection_radius(), float(row[4]), 0.0001,
			"network HUD radius %s" % def_id
		)
		hud_entity.free()
	# Hero without a UnitDefinition resolves via def_id -> shared hero radius.
	var hero_entry: Dictionary = {
		"id": 2, "kind": "unit", "def_id": "hero.ranger", "owner": 1,
	}
	var hero_hud := NetworkHudEntity.new()
	hero_hud.setup_entity(hero_entry, null)
	assert_almost_eq(hero_hud.get_selection_radius(), 0.55, 0.0001, "hero HUD radius")
	hero_hud.free()
	# Resource + building behavior preserved.
	var resource_hud := NetworkHudEntity.new()
	resource_hud.setup_resource({"id": 3, "owner": 0, "kind": "tree", "remaining": 20})
	assert_almost_eq(resource_hud.get_selection_radius(), 0.55, 0.0001, "resource radius")
	resource_hud.free()
	var building_def := BuildingDefinition.new()
	building_def.footprint = Vector2(4.4, 4.4)
	var building_hud := NetworkHudEntity.new()
	building_hud.setup_entity(
		{"id": 4, "kind": "building", "def_id": "building.town_center", "owner": 1},
		building_def
	)
	assert_almost_eq(building_hud.get_selection_radius(), 2.2, 0.0001, "building radius")
	building_hud.free()


func test_hero_scale_and_body_height_match_human_units() -> void:
	assert_almost_eq(
		ModelScalePolicy.HERO_SCALE, 0.80, 0.0001, "hero scale is 0.80"
	)
	assert_almost_eq(
		ModelScalePolicy.HERO_SCALE, ModelScalePolicy.HUMAN_UNIT_SCALE, 0.0001,
		"hero scale equals human unit scale"
	)
	var swordsman_scale: float = ModelScalePolicy.get_character_scale(&"unit.swordsman")
	for raw_key: Variant in ModelScalePolicy.HERO_KEYS:
		var key: StringName = raw_key as StringName
		assert_almost_eq(
			ModelScalePolicy.get_character_scale(key), swordsman_scale, 0.0001,
			"hero key scale matches swordsman %s" % String(key)
		)
	var human_model: Node3D = PlaceholderModelFactory.build_character_model(&"unit.swordsman")
	assert_not_null(human_model, "swordsman builds")
	if human_model == null:
		return
	assert_almost_eq(human_model.scale.x, 0.80, 0.0001, "swordsman root scale")
	var human_top: float = _model_top_y(human_model, Transform3D.IDENTITY) * human_model.scale.y
	assert_true(human_top >= 1.7 and human_top <= 1.95, "swordsman rendered height %.3f" % human_top)
	human_model.free()
	var hero_keys: Array[StringName] = [
		&"hero.knight", &"hero.ranger", &"hero.rogue", &"hero.commander",
	]
	for key: StringName in hero_keys:
		var model: Node3D = PlaceholderModelFactory.build_character_model(key)
		assert_not_null(model, "%s builds" % String(key))
		if model == null:
			continue
		assert_almost_eq(model.scale.x, 0.80, 0.0001, "%s root scale" % String(key))
		# Commander banner is regalia (like spears/banners), ignore for body height.
		var skip_name: String = "Banner" if key == &"hero.commander" else ""
		var hero_top: float = _model_top_y(model, Transform3D.IDENTITY, skip_name) * model.scale.y
		assert_true(
			hero_top >= human_top * 0.95 and hero_top <= human_top * 1.15,
			"%s rendered body %.3f near human %.3f" % [String(key), hero_top, human_top]
		)
		model.free()


func _model_top_y(node: Node3D, xf: Transform3D, skip_node_name: String = "") -> float:
	var top: float = -1e9
	for child: Node in node.get_children():
		if skip_node_name != "" and String(child.name) == skip_node_name:
			continue
		if child is MeshInstance3D:
			var mesh_instance: MeshInstance3D = child as MeshInstance3D
			if mesh_instance.mesh == null:
				continue
			var mesh_transform: Transform3D = xf * mesh_instance.transform
			var aabb: AABB = mesh_instance.mesh.get_aabb()
			var corners: Array[Vector3] = [
				aabb.position,
				aabb.position + Vector3(aabb.size.x, 0.0, 0.0),
				aabb.position + Vector3(0.0, aabb.size.y, 0.0),
				aabb.position + Vector3(0.0, 0.0, aabb.size.z),
				aabb.position + Vector3(aabb.size.x, aabb.size.y, 0.0),
				aabb.position + Vector3(aabb.size.x, 0.0, aabb.size.z),
				aabb.position + Vector3(0.0, aabb.size.y, aabb.size.z),
				aabb.end,
			]
			for corner: Vector3 in corners:
				top = maxf(top, (mesh_transform * corner).y)
		elif child is Node3D:
			var child_3d: Node3D = child as Node3D
			top = maxf(top, _model_top_y(child_3d, xf * child_3d.transform, skip_node_name))
	return top


func test_observation_duplicate_copies_anchor_fields() -> void:
	var obs: HealthBarRules.Observation = _obs(2.1, true, false)
	obs.model_key = &"unit.flagship"
	obs.unit_role = &"naval"
	obs.hero_mounted = true
	var copy: HealthBarRules.Observation = obs.duplicate_observation()
	assert_eq(copy.model_key, &"unit.flagship")
	assert_eq(copy.unit_role, &"naval")
	assert_true(copy.hero_mounted)
	assert_eq(copy.selection_radius, 2.1)
	assert_true(copy.is_naval)


func _candidate_obs(
	entity_id: int, ratio: float, selected: bool, attack: bool,
	elapsed_combat: float, elapsed_damage: float
) -> HealthBarRules.Observation:
	var obs := HealthBarRules.Observation.new()
	obs.entity_id = entity_id
	obs.kind = HealthBarRules.KIND_UNIT
	obs.health = 100.0 * ratio
	obs.max_health = 100.0
	obs.health_ratio = ratio
	obs.selected = selected
	obs.in_attack_task = attack
	obs.elapsed_since_combat = elapsed_combat
	obs.elapsed_since_damage = elapsed_damage
	return obs


func test_rank_observations_precomputed_priority_matches_rules() -> void:
	var specs: Array = [
		[101, 1.0, true, false, 999.0, 999.0],
		[102, 0.5, false, true, 0.0, 0.0],
		[103, 0.9, false, false, 1.0, 0.5],
		[104, 1.0, false, false, 3.9, 999.0],
		[105, 0.2, false, false, 999.0, 999.0],
	]
	var for_rules: Array[HealthBarRules.Observation] = []
	var for_candidates: Array[HealthBarRules.Observation] = []
	for spec: Array in specs:
		for_rules.append(_candidate_obs(
			int(spec[0]), float(spec[1]), bool(spec[2]), bool(spec[3]),
			float(spec[4]), float(spec[5])
		))
		for_candidates.append(_candidate_obs(
			int(spec[0]), float(spec[1]), bool(spec[2]), bool(spec[3]),
			float(spec[4]), float(spec[5])
		))
	var expected: Array[HealthBarRules.Observation] = HealthBarRules.rank_observations(for_rules)
	for obs: HealthBarRules.Observation in for_candidates:
		obs.priority = HealthBarRules.priority(obs)
		obs.priority_ready = true
	var ranked: Array[HealthBarRules.Observation] = HealthBarCandidates.rank_observations(for_candidates)
	assert_eq(ranked.size(), expected.size(), "ranked count matches rules")
	for index: int in range(mini(ranked.size(), expected.size())):
		assert_eq(ranked[index].entity_id, expected[index].entity_id, "rank %d id parity" % index)
		assert_almost_eq(
			ranked[index].priority, HealthBarRules.priority(expected[index]), 0.0001,
			"priority parity"
		)
	for obs: HealthBarRules.Observation in for_candidates:
		assert_false(obs.priority_ready, "rank consumes the precomputed priority flag")


func test_rank_observations_precomputed_flag_is_recomputed_next_call() -> void:
	var observations: Array[HealthBarRules.Observation] = []
	for index: int in range(70):
		observations.append(_candidate_obs(
			200 + index, 0.6 if index % 2 == 0 else 0.9, index == 5, false, 999.0,
			-1000000.0 if index % 2 == 0 else 999.0
		))
	for obs: HealthBarRules.Observation in observations:
		assert_true(HealthBarRules.is_bar_needed(obs), "fixture observation needs a bar")
		obs.priority = 123.0 if obs.entity_id == 200 else 1.0
		obs.priority_ready = true
	var ranked: Array[HealthBarRules.Observation] = HealthBarCandidates.rank_observations(observations)
	assert_eq(ranked.size(), HealthBarRules.MAX_VISIBLE_BARS, "top-K capped")
	assert_eq(ranked[0].entity_id, 200, "honors precomputed priority")
	for index: int in range(1, ranked.size()):
		var previous: HealthBarRules.Observation = ranked[index - 1]
		var current: HealthBarRules.Observation = ranked[index]
		assert_true(
			previous.priority > current.priority
			or (is_equal_approx(previous.priority, current.priority) and previous.entity_id < current.entity_id),
			"deterministic priority/id order"
		)
	# Flags were consumed; a second call recomputes real priorities from state.
	var second_ranked: Array[HealthBarRules.Observation] = HealthBarCandidates.rank_observations(observations)
	for obs: HealthBarRules.Observation in second_ranked:
		assert_true(is_equal_approx(obs.priority, HealthBarRules.priority(obs)), "recomputed priority")
