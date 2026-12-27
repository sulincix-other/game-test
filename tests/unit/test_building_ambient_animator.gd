extends "res://tests/framework/test_case.gd"
## Unit checks for BuildingAmbientKit metadata decoration and
## BuildingAmbientAnimator deterministic motion math.

const MOTION_META_KEYS: Array[StringName] = [
	&"ambient_motion", &"ambient_speed", &"ambient_amplitude", &"ambient_phase",
]


func _build(key: StringName) -> Node3D:
	return PlaceholderModelFactory.build_structure_model(key)


func _synthetic_model(animator: BuildingAmbientAnimator, entity_id: int) -> Node3D:
	var root := Node3D.new()
	root.name = "SyntheticModel"
	var spinner := Node3D.new()
	spinner.name = "Spinner"
	spinner.position = Vector3(0.0, 1.0, 0.0)
	spinner.rotation = Vector3(0.1, 0.2, 0.3)
	spinner.scale = Vector3(1.2, 1.2, 1.2)
	root.add_child(spinner)
	var swinger := Node3D.new()
	swinger.name = "Swinger"
	swinger.rotation = Vector3(0.0, 0.0, 0.05)
	root.add_child(swinger)
	var bobber := Node3D.new()
	bobber.name = "Bobber"
	bobber.position = Vector3(1.0, 2.0, 3.0)
	root.add_child(bobber)
	var pulser := Node3D.new()
	pulser.name = "Pulser"
	pulser.scale = Vector3(1.5, 1.5, 1.5)
	root.add_child(pulser)
	BuildingAmbientKit.tag_motion(spinner, &"spin_z", 1.0, 0.0, 0.25)
	BuildingAmbientKit.tag_motion(swinger, &"sway_z", 2.0, 0.2, 0.1)
	BuildingAmbientKit.tag_motion(bobber, &"bob_y", 1.5, 0.3, 0.0)
	BuildingAmbientKit.tag_motion(pulser, &"pulse", 3.0, 0.1, 0.0)
	root.set_meta(&"ambient_decorated", true)
	root.set_meta(&"ambient_motion_count", 4)
	return root


func test_spec_table_covers_every_registry_building_id() -> void:
	var defs: Dictionary = SkirmishContentRegistry.get_building_definitions()
	assert_eq(defs.size(), 36, "registry exposes 36 buildings")
	var registry_ids: Array[StringName] = []
	for key: Variant in defs.keys():
		registry_ids.append(key as StringName)
	registry_ids.sort()
	var spec_ids: Array[StringName] = BuildingAmbientSpecs.get_building_ids()
	assert_eq(spec_ids.size(), 36, "curated ambient spec table has 36 rows")
	assert_eq(spec_ids, registry_ids, "spec table ids match registry building ids exactly")


func test_every_registry_building_gets_at_least_one_ambient_motion() -> void:
	var defs: Dictionary = SkirmishContentRegistry.get_building_definitions()
	var keys: Array = defs.keys()
	keys.sort()
	var animator: BuildingAmbientAnimator = BuildingAmbientAnimator.new()
	var entity_id: int = 100
	for key: Variant in keys:
		entity_id += 1
		var def: BuildingDefinition = defs[key] as BuildingDefinition
		var model: Node3D = _build(def.model_key)
		assert_not_null(model, "%s builds a model" % String(key))
		if model == null:
			continue
		var root_name: String = String(model.name)
		var count: int = animator.register(model, entity_id, def.building_id, def.model_key)
		assert_true(count >= 1, "%s has at least one ambient motion node (got %d)" % [String(key), count])
		assert_eq(String(model.name), root_name, "%s model root name stays intact" % String(key))
		var motions: Array[Node3D] = BuildingAmbientKit.collect_motion_nodes(model)
		assert_eq(motions.size(), count, "%s registered count equals tagged node count" % String(key))
		for node: Node3D in motions:
			for meta_key: StringName in MOTION_META_KEYS:
				assert_true(node.has_meta(meta_key), "%s/%s carries %s" % [String(key), String(node.name), String(meta_key)])
			var motion: StringName = StringName(node.get_meta(&"ambient_motion"))
			assert_true(BuildingAmbientKit.MOTIONS.has(motion), "%s/%s motion %s is supported" % [String(key), String(node.name), String(motion)])
			assert_true(float(node.get_meta(&"ambient_speed")) > 0.0, "%s/%s speed is positive" % [String(key), String(node.name)])
			if motion == &"spin_x" or motion == &"spin_y" or motion == &"spin_z":
				continue
			assert_true(float(node.get_meta(&"ambient_amplitude")) > 0.0, "%s/%s amplitude is positive" % [String(key), String(node.name)])
		animator.unregister(entity_id)
		model.free()
	assert_eq(animator.get_registered_count(), 0, "all buildings unregistered cleanly")


func test_name_pattern_classifier_rules() -> void:
	var cases: Dictionary = {
		"Sail0": &"spin_z", "Cogwheel": &"spin_z", "WaterWheel": &"spin_x", "Winch": &"spin_x",
		"MountedBallista": &"spin_y", "BrassBallistaRight": &"spin_y", "TurretFlag": &"sway_z", "WeatherVane": &"spin_y",
		"HangingBanner": &"sway_z", "GateBanner": &"sway_z", "CapPennant": &"sway_z", "Flag": &"sway_z",
		"Awning": &"sway_x", "HangingRugA": &"sway_x", "MugSign": &"sway_x", "Bell": &"sway_x",
		"Scale": &"sway_x", "FieldCrops": &"sway_x", "Scarecrow": &"sway_z", "Pelt": &"sway_z", "Nets": &"sway_x",
		"Torch": &"pulse", "FireBowl": &"pulse", "ForgeMouth": &"pulse", "FurnaceGlow": &"pulse",
		"PavilionLampLeft": &"pulse", "PathLantern": &"pulse", "PedimentStar": &"pulse",
		"ShipFrame": &"bob_y", "Horse": &"bob_y", "SmokePuff0": &"bob_y",
	}
	for node_name: String in cases.keys():
		var rule: Dictionary = BuildingAmbientKit.rule_for(node_name)
		assert_eq(StringName(rule.get("motion", &"")), cases[node_name] as StringName, "%s classifies as %s" % [node_name, String(cases[node_name])])
	assert_almost_eq(float(BuildingAmbientKit.rule_for("Flag").get("amplitude", 0.0)), 0.055, 0.0001, "pole flags sway gently")
	assert_almost_eq(float(BuildingAmbientKit.rule_for("HangingBanner").get("amplitude", 0.0)), 0.12, 0.0001, "hanging banners sway wider")
	for skipped: String in ["BannerPole", "SanctumBanners", "CourtyardLanterns", "Boathouse", "Shield", "@Node3D@123", "Slopes"]:
		assert_true(BuildingAmbientKit.rule_for(skipped).is_empty(), "%s is not auto-classified" % skipped)


func test_deterministic_motion_math_and_entity_phase_offset() -> void:
	var animator: BuildingAmbientAnimator = BuildingAmbientAnimator.new()
	var model_a: Node3D = _synthetic_model(animator, 7)
	var model_b: Node3D = _synthetic_model(animator, 7)
	var model_c: Node3D = _synthetic_model(animator, 8)
	assert_eq(animator.register(model_a, 7), 4, "four synthetic motions registered")
	# model_b shares entity id 7 on its own animator so poses are directly comparable.
	var animator_b: BuildingAmbientAnimator = BuildingAmbientAnimator.new()
	assert_eq(animator_b.register(model_b, 7), 4, "model_b shares entity id 7 on a second animator")
	var animator_c: BuildingAmbientAnimator = BuildingAmbientAnimator.new()
	assert_eq(animator_c.register(model_c, 8), 4, "model_c uses entity id 8")
	animator.advance(0.5)
	animator_b.advance(0.5)
	animator_c.advance(0.5)
	var off7: float = BuildingAmbientAnimator.entity_phase_offset(7)
	var off8: float = BuildingAmbientAnimator.entity_phase_offset(8)
	assert_true(absf(off7 - off8) > 0.001, "entity phase offsets differ by entity id")
	var spinner_a: Node3D = model_a.get_node("Spinner") as Node3D
	var spinner_b: Node3D = model_b.get_node("Spinner") as Node3D
	var spinner_c: Node3D = model_c.get_node("Spinner") as Node3D
	assert_almost_eq(spinner_a.rotation.z, 0.3 + 0.25 + off7 + 0.5 * 1.0, 0.0001, "spin_z = rest + phase + offset + t*speed")
	assert_true(spinner_a.rotation.is_equal_approx(spinner_b.rotation), "same entity id yields identical spin pose")
	assert_true(model_a.get_node("Swinger").rotation.is_equal_approx(model_b.get_node("Swinger").rotation), "same entity id yields identical sway pose")
	assert_true(model_a.get_node("Bobber").position.is_equal_approx(model_b.get_node("Bobber").position), "same entity id yields identical bob pose")
	assert_true(model_a.get_node("Pulser").scale.is_equal_approx(model_b.get_node("Pulser").scale), "same entity id yields identical pulse pose")
	var swinger_c: Node3D = model_c.get_node("Swinger") as Node3D
	assert_true(absf(swinger_c.rotation.z - (model_a.get_node("Swinger") as Node3D).rotation.z) > 0.0005, "different entity ids desync sway phase")
	var swinger: Node3D = model_a.get_node("Swinger") as Node3D
	assert_almost_eq(swinger.rotation.z, 0.05 + sin(0.5 * 2.0 + 0.1 + off7) * 0.2, 0.0001, "sway_z = rest + sin(t*speed + phase + offset) * amplitude")
	var bobber: Node3D = model_a.get_node("Bobber") as Node3D
	assert_almost_eq(bobber.position.x, 1.0, 0.0001, "bob_y leaves x untouched")
	assert_almost_eq(bobber.position.z, 3.0, 0.0001, "bob_y leaves z untouched")
	assert_almost_eq(bobber.position.y, 2.0 + sin(0.5 * 1.5 + off7) * 0.3, 0.0001, "bob_y = rest.y + sin(t*speed + offset) * amplitude")
	var pulser: Node3D = model_a.get_node("Pulser") as Node3D
	var expected_scale: float = 1.5 * (1.0 + sin(0.5 * 3.0 + off7) * 0.1)
	assert_almost_eq(pulser.scale.x, expected_scale, 0.0001, "pulse scales around rest scale")
	assert_almost_eq(spinner_a.rotation.x, 0.1, 0.0001, "spin_z keeps rest x rotation")
	assert_almost_eq(spinner_a.rotation.y, 0.2, 0.0001, "spin_z keeps rest y rotation")
	animator.unregister_all()
	animator_b.unregister_all()
	animator_c.unregister_all()
	model_a.free()
	model_b.free()
	model_c.free()


func test_rest_transforms_restore_on_unregister_and_reset() -> void:
	var animator: BuildingAmbientAnimator = BuildingAmbientAnimator.new()
	var model: Node3D = _synthetic_model(animator, 3)
	var spinner: Node3D = model.get_node("Spinner") as Node3D
	var bobber: Node3D = model.get_node("Bobber") as Node3D
	var pulser: Node3D = model.get_node("Pulser") as Node3D
	var rest_spin_rot: Vector3 = spinner.rotation
	var rest_spin_pos: Vector3 = spinner.position
	var rest_spin_scale: Vector3 = spinner.scale
	var rest_bob: Vector3 = bobber.position
	var rest_pulse_scale: Vector3 = pulser.scale
	animator.register(model, 3)
	animator.advance(1.25)
	assert_true(not spinner.rotation.is_equal_approx(rest_spin_rot), "spinner moved before reset")
	assert_true(not bobber.position.is_equal_approx(rest_bob), "bobber moved before reset")
	animator.reset()
	assert_true(spinner.rotation.is_equal_approx(rest_spin_rot), "reset restores spin rotation")
	assert_true(spinner.position.is_equal_approx(rest_spin_pos), "reset keeps rest position")
	assert_true(spinner.scale.is_equal_approx(rest_spin_scale), "reset keeps rest scale")
	assert_true(bobber.position.is_equal_approx(rest_bob), "reset restores bob position")
	assert_true(pulser.scale.is_equal_approx(rest_pulse_scale), "reset restores pulse scale")
	assert_almost_eq(animator.get_time(), 0.0, 0.0001, "reset rewinds the shared clock")
	assert_true(animator.has_entity(3), "reset keeps registrations")
	animator.advance(0.75)
	assert_true(not spinner.rotation.is_equal_approx(rest_spin_rot), "motion resumes after reset")
	animator.unregister(3)
	assert_true(spinner.rotation.is_equal_approx(rest_spin_rot), "unregister restores spin rotation")
	assert_true(bobber.position.is_equal_approx(rest_bob), "unregister restores bob position")
	assert_true(pulser.scale.is_equal_approx(rest_pulse_scale), "unregister restores pulse scale")
	assert_eq(animator.has_entity(3), false, "unregister forgets the entity")
	assert_eq(animator.get_registered_count(), 0, "no entities remain registered")
	model.free()


func test_inactive_entities_hold_rest_pose_until_reactivated() -> void:
	var animator: BuildingAmbientAnimator = BuildingAmbientAnimator.new()
	var model: Node3D = _synthetic_model(animator, 4)
	var spinner: Node3D = model.get_node("Spinner") as Node3D
	var rest_rot: Vector3 = spinner.rotation
	animator.register(model, 4)
	animator.advance(0.4)
	assert_true(not spinner.rotation.is_equal_approx(rest_rot), "active entity animates")
	animator.set_entity_active(4, false)
	assert_eq(animator.is_entity_active(4), false, "entity marked inactive")
	assert_true(spinner.rotation.is_equal_approx(rest_rot), "deactivation restores rest pose immediately")
	var time_before: float = animator.get_time()
	animator.advance(0.4)
	assert_almost_eq(animator.get_time(), time_before + 0.4, 0.0001, "shared clock still advances")
	assert_true(spinner.rotation.is_equal_approx(rest_rot), "inactive entity stays at rest")
	animator.set_entity_active(4, true)
	animator.advance(0.1)
	assert_true(not spinner.rotation.is_equal_approx(rest_rot), "reactivated entity resumes animation")
	animator.set_entity_active(999, false)
	assert_eq(animator.has_entity(999), false, "unknown entity activation is ignored")
	animator.unregister_all()
	model.free()


func test_freed_nodes_and_roots_are_pruned_safely() -> void:
	var animator: BuildingAmbientAnimator = BuildingAmbientAnimator.new()
	var model: Node3D = _synthetic_model(animator, 5)
	assert_eq(animator.register(model, 5), 4, "four motions registered")
	var bobber: Node = model.get_node("Bobber")
	model.remove_child(bobber)
	bobber.free()
	animator.advance(0.2)
	assert_eq(animator.get_motion_count(5), 3, "freed child node is pruned")
	assert_true(animator.has_entity(5), "entity survives partial node loss")
	model.free()
	animator.advance(0.2)
	assert_eq(animator.has_entity(5), false, "entity with freed root is dropped")
	assert_eq(animator.get_registered_count(), 0, "registry is empty after root freed")
	animator.unregister(5)
	assert_eq(animator.get_registered_count(), 0, "unregister after prune is a safe no-op")


func test_mill_sails_rotate_and_cap_pennant_sways() -> void:
	var animator: BuildingAmbientAnimator = BuildingAmbientAnimator.new()
	var def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.mill")
	assert_not_null(def, "mill definition exists")
	var model: Node3D = _build(&"building.mill")
	assert_not_null(model, "mill model builds")
	var sails: Array[Node3D] = []
	for index: int in range(4):
		var sail: Node3D = model.get_node_or_null("Sail%d" % index) as Node3D
		assert_not_null(sail, "Sail%d exists and keeps its name" % index)
		if sail != null:
			sails.append(sail)
	var pennant: Node3D = model.get_node_or_null("CapPennant") as Node3D
	assert_not_null(pennant, "CapPennant exists")
	var factory_z: Array[float] = []
	for sail: Node3D in sails:
		factory_z.append(sail.rotation.z)
	var pennant_factory_z: float = pennant.rotation.z
	var count: int = animator.register(model, 21, def.building_id, def.model_key)
	assert_eq(count, 5, "mill animates four sails plus the cap pennant")
	var start_z: Array[float] = []
	for sail: Node3D in sails:
		start_z.append(sail.rotation.z)
	var pennant_rest_z: float = pennant.rotation.z
	animator.advance(1.0)
	for index: int in range(sails.size()):
		assert_almost_eq(sails[index].rotation.z - start_z[index], 0.55, 0.0001, "Sail%d nets +0.55 rad/s around Z" % index)
	assert_true(absf(pennant.rotation.z - pennant_rest_z) > 0.0001, "CapPennant sways away from rest")
	var hub: Vector3 = (model.get_node("Sail0") as Node3D).position
	for sail: Node3D in sails:
		assert_true(sail.position.is_equal_approx(hub), "sails keep their shared hub position")
	animator.unregister(21)
	for index: int in range(sails.size()):
		assert_almost_eq(sails[index].rotation.z, factory_z[index], 0.0001, "Sail%d restored to factory rest on unregister" % index)
	assert_almost_eq(pennant.rotation.z, pennant_factory_z, 0.0001, "CapPennant restored to factory rest on unregister")
	model.free()


func test_house_gets_chimney_smoke_and_swaying_lantern_decorator() -> void:
	var animator: BuildingAmbientAnimator = BuildingAmbientAnimator.new()
	var model: Node3D = _build(&"building.house")
	assert_not_null(model, "house model builds")
	assert_eq(String(model.name), "HouseBuildingModel", "house root keeps its factory name")
	var base_bounds: AABB = BuildingAmbientKit.local_model_bounds(model)
	var base_meshes: int = PlaceholderModelFactory.count_meshes(model)
	var count: int = animator.register(model, 31, &"building.house", &"building.house")
	assert_true(count >= 6, "house gets pennant + smoke puffs + lantern (got %d)" % count)
	assert_eq(PlaceholderModelFactory.count_meshes(model), base_meshes + 13, "decorator adds 4 smoke puffs + 9 lantern meshes")
	var smoke_group: Node3D = model.get_node_or_null("AmbientSmoke") as Node3D
	var lantern: Node3D = model.get_node_or_null("AmbientLantern") as Node3D
	var puffs: Array[Node3D] = BuildingAmbientKit.collect_motion_nodes(model)
	assert_not_null(smoke_group, "AmbientSmoke group exists on the house")
	assert_not_null(lantern, "AmbientLantern group exists on the house")
	var puff_count: int = 0
	var glow_found: bool = false
	for node: Node3D in puffs:
		if String(node.name).begins_with("SmokePuff"):
			puff_count += 1
			assert_eq(StringName(node.get_meta(&"ambient_motion")), &"bob_y", "smoke puffs waft vertically")
		if String(node.name) == "LanternGlow":
			glow_found = true
			assert_eq(StringName(node.get_meta(&"ambient_motion")), &"pulse", "lantern glow pulses")
	assert_eq(puff_count, 4, "four chimney smoke puffs")
	assert_true(glow_found, "lantern glow is tagged")
	var decor_bounds: AABB = BuildingAmbientKit.local_model_bounds(model)
	assert_true(decor_bounds.position.x >= base_bounds.position.x - 0.25 and decor_bounds.end.x <= base_bounds.end.x + 0.25, "house decor stays near model X bounds")
	assert_true(decor_bounds.position.z >= base_bounds.position.z - 0.25 and decor_bounds.end.z <= base_bounds.end.z + 0.25, "house decor stays near model Z bounds")
	assert_true(decor_bounds.end.y <= base_bounds.end.y + 0.5, "house smoke stays near the roofline")
	var puff_motion: Node3D = smoke_group.get_node("SmokePuff0") as Node3D
	var puff_y: float = puff_motion.position.y
	animator.advance(0.6)
	assert_true(not is_equal_approx(puff_motion.position.y, puff_y), "house chimney smoke moves")
	animator.unregister(31)
	model.free()


func test_stone_wall_and_campfire_guarantee_visible_motion() -> void:
	var animator: BuildingAmbientAnimator = BuildingAmbientAnimator.new()
	var wall: Node3D = _build(&"building.stone_wall")
	assert_not_null(wall, "stone wall builds")
	assert_eq(String(wall.name), "StoneWallBuildingModel", "wall root name intact")
	var wall_count: int = animator.register(wall, 41, &"building.stone_wall", &"building.stone_wall")
	assert_true(wall_count >= 2, "stone wall decorator adds pennant cloth + flame (got %d)" % wall_count)
	var cloth: Node3D = wall.get_node_or_null("AmbientPennant/AmbientPennantCloth") as Node3D
	assert_not_null(cloth, "stone wall pennant cloth pivot exists")
	var flame: Node3D = wall.get_node_or_null("AmbientFlame") as Node3D
	assert_not_null(flame, "stone wall brazier flame exists")
	if cloth != null:
		var cloth_rest: Vector3 = cloth.rotation
		animator.advance(0.5)
		assert_true(not cloth.rotation.is_equal_approx(cloth_rest), "stone wall pennant sways")
	animator.unregister(41)
	var wall_bounds: AABB = BuildingAmbientKit.local_model_bounds(wall)
	assert_true(wall_bounds.position.x >= -1.25 and wall_bounds.end.x <= 1.25, "wall decor stays within widened X footprint")
	assert_true(wall_bounds.position.z >= -1.20 and wall_bounds.end.z <= 1.20, "wall decor stays within widened Z footprint")
	wall.free()
	var campfire: Node3D = _build(&"building.campfire")
	assert_not_null(campfire, "campfire builds")
	assert_eq(String(campfire.name), "CampfireBuildingModel", "campfire root name intact")
	var fire_count: int = animator.register(campfire, 42, &"building.campfire", &"building.campfire")
	assert_true(fire_count >= 7, "campfire flickers built-in flame prisms and sparks (got %d)" % fire_count)
	var pulse_count: int = 0
	var bob_count: int = 0
	for node: Node3D in BuildingAmbientKit.collect_motion_nodes(campfire):
		if StringName(node.get_meta(&"ambient_motion")) == &"pulse":
			pulse_count += 1
		elif StringName(node.get_meta(&"ambient_motion")) == &"bob_y":
			bob_count += 1
	assert_true(pulse_count >= 4, "campfire has at least four pulsing flame prisms")
	assert_true(bob_count >= 3, "campfire has at least three bobbing embers")
	animator.unregister(42)
	campfire.free()


func test_decoration_is_idempotent() -> void:
	var model: Node3D = _build(&"building.blacksmith")
	assert_not_null(model, "blacksmith builds")
	var first: int = BuildingAmbientKit.decorate(model, &"building.blacksmith", &"building.blacksmith")
	var meshes_after_first: int = PlaceholderModelFactory.count_meshes(model)
	var second: int = BuildingAmbientKit.decorate(model, &"building.blacksmith", &"building.blacksmith")
	assert_eq(first, second, "second decorate returns the cached motion count")
	assert_eq(PlaceholderModelFactory.count_meshes(model), meshes_after_first, "second decorate adds no meshes")
	assert_eq(BuildingAmbientKit.get_motion_count(model), first, "collector count matches decorate result")
	model.free()
