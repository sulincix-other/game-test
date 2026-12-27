extends "res://tests/framework/test_case.gd"
## Headless unit/integration tests for UnitVariation subtle per-instance visuals.
## Real SkirmishWorld + TestValleyMap for the integration section, AI disabled,
## deterministic ticks with no real sleeps.

const SEED: int = 1234
const PLAYER: int = 1
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const EMISSIVE_TOKENS: Array[String] = ["glow", "ember", "flame", "window", "rune", "spark"]


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_meshes(child, out)


func _is_skipped_material(material: Material) -> bool:
	if material == null or not (material is StandardMaterial3D):
		return true
	var std: StandardMaterial3D = material as StandardMaterial3D
	var res_name: String = std.resource_name
	var lower: String = res_name.to_lower()
	if res_name.begins_with("placeholder_team") or lower.contains("team_"):
		return true
	if std.emission_enabled:
		return true
	for token: String in EMISSIVE_TOKENS:
		if lower.contains(token):
			return true
	return false


func _visual_model_child(visual_root: Node3D) -> Node3D:
	for child: Node in visual_root.get_children():
		if child is Node3D and is_instance_valid(child):
			var lower: String = String(child.name).to_lower()
			if lower == "teambasedisc" or lower == "teambanner" or lower == "selectionindicator" or lower == "fallbackvisual":
				continue
			return child as Node3D
	return null


func test_compute_is_deterministic_bounded_and_varied() -> void:
	var a: Dictionary = UnitVariation.compute(SEED, &"unit.swordsman")
	var b: Dictionary = UnitVariation.compute(SEED, &"unit.swordsman")
	assert_eq(a, b, "same seed + model key is deterministic")
	var other_seed: Dictionary = UnitVariation.compute(SEED + 1, &"unit.swordsman")
	var seed_differs: bool = (
		a["height"] != other_seed["height"] or a["bulk"] != other_seed["bulk"]
		or a["yaw"] != other_seed["yaw"] or a["phase"] != other_seed["phase"]
	)
	assert_true(seed_differs, "different seed changes descriptor")
	var other_key: Dictionary = UnitVariation.compute(SEED, &"unit.archer")
	var key_differs: bool = (
		a["height"] != other_key["height"] or a["bulk"] != other_key["bulk"]
		or a["yaw"] != other_key["yaw"] or a["phase"] != other_key["phase"]
	)
	assert_true(key_differs, "different model key changes descriptor with same seed")
	for key: String in ["height", "bulk", "yaw", "phase", "tint_bucket", "tint_hue_shift", "tint_value_scale", "tint_saturation_scale"]:
		assert_true(a.has(key), "descriptor exposes %s" % key)

	var distinct_heights: Dictionary = {}
	var min_height: float = INF
	var max_height: float = 0.0
	for seed_index: int in range(1, 101):
		var d: Dictionary = UnitVariation.compute(seed_index, &"unit.swordsman")
		var height: float = float(d["height"])
		var bulk: float = float(d["bulk"])
		var yaw: float = float(d["yaw"])
		var phase: float = float(d["phase"])
		var bucket: int = int(d["tint_bucket"])
		assert_true(height >= 0.967 - 0.00001 and height <= 1.033 + 0.00001, "height within 1.0 +/- 0.033")
		assert_true(bulk >= 0.985 - 0.00001 and bulk <= 1.015 + 0.00001, "bulk within 1.0 +/- 0.015")
		assert_true(absf(yaw) <= 0.02618 + 0.00001, "yaw within +/- 1.5 deg")
		assert_true(phase >= 0.0 and phase < TAU, "phase within [0, TAU)")
		assert_true(bucket >= 0 and bucket <= 26, "tint bucket within 27 buckets")
		assert_true(float(d["tint_hue_shift"]) >= -0.006 and float(d["tint_hue_shift"]) <= 0.006)
		assert_true(float(d["tint_value_scale"]) >= 0.96 and float(d["tint_value_scale"]) <= 1.04)
		assert_true(float(d["tint_saturation_scale"]) >= 0.975 and float(d["tint_saturation_scale"]) <= 1.025)
		distinct_heights[snappedf(height, 0.000001)] = true
		min_height = minf(min_height, height)
		max_height = maxf(max_height, height)
	assert_true(distinct_heights.size() >= 30, "at least 30 distinct height factors across 100 seeds")
	assert_true(max_height / min_height < 1.075, "height spread stays subtle (max/min < 1.075)")


func test_apply_to_model_is_idempotent_and_tints_without_mutating_palette() -> void:
	UnitVariation.clear_cache()
	assert_eq(UnitVariation.get_material_tint_cache_size(), 0, "cache starts empty")
	var model: Node3D = PlaceholderModelFactory.build_model(&"unit.swordsman")
	assert_not_null(model, "swordsman placeholder model builds")
	if model == null:
		return
	add_root_node(model)
	var base_scale: Vector3 = model.scale
	var base_yaw: float = model.rotation.y
	var palette_team: StandardMaterial3D = PlaceholderPalette.material(&"team_blue")
	var palette_steel: StandardMaterial3D = PlaceholderPalette.material(&"steel")
	var team_albedo_before: Color = palette_team.albedo_color
	var steel_albedo_before: Color = palette_steel.albedo_color

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model, meshes)
	var tintable_base_ids: Dictionary = {}
	var team_meshes: int = 0
	for mesh_instance: MeshInstance3D in meshes:
		var base: Material = mesh_instance.material_override
		if base is StandardMaterial3D and (base as StandardMaterial3D).resource_name.begins_with("placeholder_team"):
			team_meshes += 1
			continue
		if not _is_skipped_material(base):
			tintable_base_ids[base.get_instance_id()] = base
		elif not (base is StandardMaterial3D) or not (base as StandardMaterial3D).resource_name.begins_with("placeholder_team"):
			if not _is_skipped_material(base):
				tintable_base_ids[base.get_instance_id()] = base
	assert_true(team_meshes > 0, "swordsman model has team palette meshes")
	assert_true(tintable_base_ids.size() > 0, "swordsman model has tintable palette meshes")

	var descriptor: Dictionary = UnitVariation.apply_to_model(model, 42, &"unit.swordsman")
	assert_false(descriptor.is_empty(), "apply returns descriptor")
	var height: float = float(descriptor["height"])
	var bulk: float = float(descriptor["bulk"])
	var yaw: float = float(descriptor["yaw"])
	assert_true(model.scale.is_equal_approx(base_scale * Vector3(bulk, height, bulk)), "model scale = base * (bulk, height, bulk)")
	assert_almost_eq(model.rotation.y, base_yaw + yaw, 0.00001, "model yaw = base + micro yaw")
	assert_eq(UnitVariation.get_applied_variation(model), descriptor, "descriptor stored on model")
	assert_eq(UnitVariation.get_applied_variation(model), UnitVariation.get_applied_variation(model), "getter deterministic")
	var cache_size: int = UnitVariation.get_material_tint_cache_size()
	assert_true(cache_size > 0, "tinted materials cached")
	assert_true(cache_size <= tintable_base_ids.size() * 27, "tint cache bounded by base materials * 27")

	for mesh_instance: MeshInstance3D in meshes:
		var base: Material = null
		if mesh_instance.has_meta(&"unit_variation_base_override"):
			base = mesh_instance.get_meta(&"unit_variation_base_override") as Material
		else:
			base = mesh_instance.material_override
		if base is StandardMaterial3D and (base as StandardMaterial3D).resource_name.begins_with("placeholder_team"):
			var spec_id: StringName = StringName(String((base as StandardMaterial3D).resource_name).trim_prefix("placeholder_"))
			assert_true(is_same(mesh_instance.material_override, PlaceholderPalette.material(spec_id)), "team material override untouched")
			assert_null(mesh_instance.get_surface_override_material(0), "team mesh has no tinted surface override")
			continue
		if _is_skipped_material(base):
			continue
		var base_std: StandardMaterial3D = base as StandardMaterial3D
		var tinted: Material = mesh_instance.get_surface_override_material(0)
		assert_not_null(tinted, "tintable mesh has surface override material")
		if tinted == null:
			continue
		assert_true(tinted is StandardMaterial3D and not is_same(tinted, base), "surface override is a duplicated material")
		var tinted_std: StandardMaterial3D = tinted as StandardMaterial3D
		assert_eq(tinted_std.resource_name, base_std.resource_name, "tinted copy keeps resource_name")
		assert_almost_eq(tinted_std.metallic, base_std.metallic, 0.00001, "metallic copied")
		assert_almost_eq(tinted_std.roughness, base_std.roughness, 0.00001, "roughness copied")
		assert_almost_eq(tinted_std.albedo_color.a, base_std.albedo_color.a, 0.00001, "albedo alpha preserved")
	assert_eq(palette_team.albedo_color, team_albedo_before, "shared team palette material not mutated")
	assert_eq(palette_steel.albedo_color, steel_albedo_before, "shared steel palette material not mutated")

	# Re-apply same seed/model is a strict no-op (no stacking, same cache size).
	var scale_after_first: Vector3 = model.scale
	var yaw_after_first: float = model.rotation.y
	var descriptor_again: Dictionary = UnitVariation.apply_to_model(model, 42, &"unit.swordsman")
	assert_eq(descriptor_again, descriptor)
	assert_true(model.scale.is_equal_approx(scale_after_first), "re-apply keeps scale")
	assert_almost_eq(model.rotation.y, yaw_after_first, 0.0000001, "re-apply keeps yaw")
	assert_eq(UnitVariation.get_material_tint_cache_size(), cache_size, "re-apply reuses tint cache")

	# Different seed re-applies from recorded base without accumulating variation.
	var descriptor_other: Dictionary = UnitVariation.apply_to_model(model, 43, &"unit.swordsman")
	assert_true(
		model.scale.is_equal_approx(base_scale * Vector3(float(descriptor_other["bulk"]), float(descriptor_other["height"]), float(descriptor_other["bulk"]))),
		"different seed re-applies from base scale, never stacks"
	)
	assert_almost_eq(model.rotation.y, base_yaw + float(descriptor_other["yaw"]), 0.00001, "different seed yaw from base")
	assert_eq(UnitVariation.get_applied_variation(model), descriptor_other)

	# Many seeds never exceed 27 cached variants per base material.
	UnitVariation.clear_cache()
	assert_eq(UnitVariation.get_material_tint_cache_size(), 0)
	var model2: Node3D = PlaceholderModelFactory.build_model(&"unit.militia")
	assert_not_null(model2)
	if model2 != null:
		add_root_node(model2)
		var meshes2: Array[MeshInstance3D] = []
		_collect_meshes(model2, meshes2)
		var bases2: Dictionary = {}
		for mesh_instance: MeshInstance3D in meshes2:
			var base_mat: Material = mesh_instance.material_override
			if not _is_skipped_material(base_mat):
				bases2[base_mat.get_instance_id()] = true
		for seed_index: int in range(1, 41):
			UnitVariation.apply_to_model(model2, seed_index, &"unit.militia")
		var bounded_cache: int = UnitVariation.get_material_tint_cache_size()
		assert_true(bounded_cache > 0, "many-seed tint applied")
		assert_less_equal(float(bounded_cache), float(bases2.size() * 27), "cache <= base materials * 27 after 40 seeds")
		assert_less_equal(float(bounded_cache), float(27 * maxi(1, meshes2.size())), "cache <= 27 per mesh bound")
	UnitVariation.clear_cache()
	assert_eq(UnitVariation.get_material_tint_cache_size(), 0)

	# Null / missing input is safe.
	assert_true(UnitVariation.apply_to_model(null, 1, &"unit.swordsman").is_empty(), "null model safe")
	assert_true(UnitVariation.apply_to_visual_root(null, 1, &"unit.swordsman").is_empty(), "null visual root safe")
	var empty_root := Node3D.new()
	assert_true(UnitVariation.apply_to_visual_root(empty_root, 1, &"unit.swordsman").is_empty(), "empty visual root safe")
	assert_true(UnitVariation.get_applied_variation(null).is_empty(), "null lookup safe")
	assert_true(UnitVariation.get_applied_variation(empty_root).is_empty(), "unvaried node lookup empty")
	empty_root.free()


func test_apply_to_visual_root_leaves_markers_banner_and_fallback_untouched() -> void:
	UnitVariation.clear_cache()
	var visual_root := Node3D.new()
	visual_root.name = "VisualRoot"
	add_root_node(visual_root)
	var model: Node3D = PlaceholderModelFactory.build_model(&"unit.swordsman")
	assert_not_null(model, "swordsman model builds")
	if model == null:
		return
	visual_root.add_child(model)
	TeamColorApplier.apply_to_model(visual_root, Color("#3b82f6"), 0.6, true)
	var disc: MeshInstance3D = TeamColorApplier.get_base_marker(visual_root)
	var banner: Node3D = TeamColorApplier.get_banner(visual_root)
	assert_not_null(disc, "team disc exists")
	assert_not_null(banner, "team banner exists")
	if disc == null or banner == null:
		return
	var disc_pos: Vector3 = disc.position
	var disc_rot: Vector3 = disc.rotation
	var disc_scale: Vector3 = disc.scale
	var disc_material: Material = disc.material_override
	var banner_pos: Vector3 = banner.position
	var banner_rot: Vector3 = banner.rotation
	var banner_scale: Vector3 = banner.scale
	var banner_children: int = banner.get_child_count()
	var banner_meshes: Array[MeshInstance3D] = []
	_collect_meshes(banner, banner_meshes)
	var banner_mats: Array = []
	for banner_mesh: MeshInstance3D in banner_meshes:
		banner_mats.append(banner_mesh.material_override)

	var fallback := MeshInstance3D.new()
	fallback.name = "FallbackVisual"
	fallback.mesh = CapsuleMesh.new()
	fallback.material_override = PlaceholderPalette.material(&"steel")
	fallback.position = Vector3(9.0, 1.0, 9.0)
	fallback.rotation = Vector3(0.1, 0.4, 0.2)
	fallback.scale = Vector3(0.5, 1.5, 0.5)
	visual_root.add_child(fallback)
	var fallback_material: Material = fallback.material_override
	var model_base_scale: Vector3 = model.scale

	var desc: Dictionary = UnitVariation.apply_to_visual_root(visual_root, 7, &"unit.swordsman")
	assert_false(desc.is_empty(), "variation applied to model inside VisualRoot")
	assert_eq(_visual_model_child(visual_root), model, "model root selected, not markers")
	var expected_scale: Vector3 = model_base_scale * Vector3(float(desc["bulk"]), float(desc["height"]), float(desc["bulk"]))
	assert_true(model.scale.is_equal_approx(expected_scale), "model gets height/bulk scale")
	assert_almost_eq(model.rotation.y, float(desc["yaw"]), 0.00001, "model gets micro yaw")
	assert_true(visual_root.scale.is_equal_approx(Vector3.ONE), "VisualRoot itself is never scaled")
	assert_eq(visual_root.rotation, Vector3.ZERO, "VisualRoot itself is never rotated")
	assert_eq(UnitVariation.get_applied_variation(visual_root), desc, "lookup through VisualRoot returns descriptor")

	assert_eq(disc.position, disc_pos, "TeamBaseDisc position untouched")
	assert_eq(disc.rotation, disc_rot, "TeamBaseDisc rotation untouched")
	assert_eq(disc.scale, disc_scale, "TeamBaseDisc scale untouched")
	assert_true(is_same(disc.material_override, disc_material), "TeamBaseDisc material untouched")
	assert_eq(banner.position, banner_pos, "TeamBanner position untouched")
	assert_eq(banner.rotation, banner_rot, "TeamBanner rotation untouched")
	assert_eq(banner.scale, banner_scale, "TeamBanner scale untouched")
	assert_eq(banner.get_child_count(), banner_children, "TeamBanner children untouched")
	for index: int in range(banner_meshes.size()):
		assert_true(is_same(banner_meshes[index].material_override, banner_mats[index]), "TeamBanner mesh material untouched")

	assert_eq(fallback.position, Vector3(9.0, 1.0, 9.0), "FallbackVisual position untouched")
	assert_eq(fallback.rotation, Vector3(0.1, 0.4, 0.2), "FallbackVisual rotation untouched")
	assert_eq(fallback.scale, Vector3(0.5, 1.5, 0.5), "FallbackVisual scale untouched")
	assert_true(is_same(fallback.material_override, fallback_material), "FallbackVisual material untouched")
	assert_true(UnitVariation.get_applied_variation(fallback).is_empty(), "FallbackVisual gets no variation meta")
	assert_null(fallback.get_surface_override_material(0), "FallbackVisual gets no tint override")

	var scale_after: Vector3 = model.scale
	var desc_again: Dictionary = UnitVariation.apply_to_visual_root(visual_root, 7, &"unit.swordsman")
	assert_eq(desc_again, desc, "visual root re-apply idempotent")
	assert_true(model.scale.is_equal_approx(scale_after), "visual root re-apply never stacks")

	var fallback_only := Node3D.new()
	add_root_node(fallback_only)
	var only_fallback := MeshInstance3D.new()
	only_fallback.name = "FallbackVisual"
	only_fallback.mesh = CapsuleMesh.new()
	only_fallback.material_override = PlaceholderPalette.material(&"steel")
	only_fallback.scale = Vector3(0.8, 1.2, 0.8)
	fallback_only.add_child(only_fallback)
	assert_true(UnitVariation.apply_to_visual_root(fallback_only, 5, &"unit.worker").is_empty(), "fallback-only VisualRoot yields {}")
	assert_true(fallback_only.scale.is_equal_approx(Vector3.ONE), "fallback-only root unscaled")
	assert_eq(only_fallback.scale, Vector3(0.8, 1.2, 0.8), "fallback-only child unscaled")


class _PhaseHost:
	extends Node3D
	var visual_root: Node3D = null

	func _init() -> void:
		visual_root = Node3D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)
		for limb_name: String in ["ArmL", "ArmR", "LegL", "LegR", "Head", "Sword", "Body"]:
			var mesh := MeshInstance3D.new()
			mesh.name = limb_name
			var box := BoxMesh.new()
			box.size = Vector3(0.1, 0.4, 0.1)
			mesh.mesh = box
			visual_root.add_child(mesh)

	func get_visual_root() -> Node3D:
		return visual_root


func _make_phase_animator(host: _PhaseHost) -> ProceduralAnimator:
	var animator := ProceduralAnimator.new()
	animator.name = "ProceduralAnimator"
	host.add_child(animator)
	animator.configure(host)
	animator.set_auto_process(false)
	return animator


func test_phase_offset_shifts_only_idle_oscillation() -> void:
	var host_zero: _PhaseHost = _PhaseHost.new()
	add_root_node(host_zero)
	var host_explicit_zero: _PhaseHost = _PhaseHost.new()
	add_root_node(host_explicit_zero)
	var host_shifted: _PhaseHost = _PhaseHost.new()
	add_root_node(host_shifted)
	var anim_zero: ProceduralAnimator = _make_phase_animator(host_zero)
	var anim_explicit: ProceduralAnimator = _make_phase_animator(host_explicit_zero)
	var anim_shifted: ProceduralAnimator = _make_phase_animator(host_shifted)
	assert_eq(anim_zero.get_phase_offset(), 0.0, "default phase offset is 0.0")
	anim_explicit.set_phase_offset(0.0)
	assert_eq(anim_explicit.get_phase_offset(), 0.0)
	var offset: float = 1.3
	anim_shifted.set_phase_offset(offset)
	assert_almost_eq(anim_shifted.get_phase_offset(), offset, 0.00001, "phase offset stored")
	for step: float in [0.1, 0.2, 0.15]:
		anim_zero.advance(step)
		anim_explicit.advance(step)
		anim_shifted.advance(step)
		assert_eq(anim_explicit.get_root_position_offset(), anim_zero.get_root_position_offset(), "offset 0 matches prior output")
		assert_eq(anim_explicit.get_root_rotation_offset(), anim_zero.get_root_rotation_offset(), "offset 0 rotation matches prior output")
	var total: float = 0.45
	var expected_breathe: float = sin(total * ProceduralAnimator.BREATH_RATE + offset)
	assert_almost_eq(anim_shifted.get_root_position_offset().y, expected_breathe * ProceduralAnimator.BREATH_AMPLITUDE, 0.0001, "shifted idle bob phase")
	assert_almost_eq(anim_shifted.get_root_position_offset().x, 0.0, 0.00001)
	assert_almost_eq(anim_shifted.get_root_rotation_offset().x, expected_breathe * 0.006, 0.0001, "shifted idle sway phase")
	assert_true(absf(anim_shifted.get_root_position_offset().y - anim_zero.get_root_position_offset().y) > 0.001, "shifted bob differs from default")

	# MOVE stride/timings are unaffected by the idle phase offset.
	anim_zero.set_mode(ProceduralAnimator.Mode.MOVE)
	anim_shifted.set_mode(ProceduralAnimator.Mode.MOVE)
	anim_zero.advance(0.35)
	anim_shifted.advance(0.35)
	assert_eq(anim_shifted.get_root_position_offset(), anim_zero.get_root_position_offset(), "MOVE root offset unchanged by phase")
	assert_eq(anim_shifted.get_root_rotation_offset(), anim_zero.get_root_rotation_offset(), "MOVE root rotation unchanged by phase")
	for slot: StringName in [&"arm_l", &"arm_r", &"leg_l", &"leg_r", &"tool"]:
		assert_eq(anim_shifted.get_limb_rotation_offset(slot), anim_zero.get_limb_rotation_offset(slot), "MOVE limb %s unchanged" % slot)

	# ATTACK timing unaffected too.
	anim_zero.set_mode(ProceduralAnimator.Mode.ATTACK)
	anim_shifted.set_mode(ProceduralAnimator.Mode.ATTACK)
	anim_zero.advance(0.2)
	anim_shifted.advance(0.2)
	assert_eq(anim_shifted.get_root_position_offset(), anim_zero.get_root_position_offset(), "ATTACK root offset unchanged")
	assert_eq(anim_shifted.get_root_rotation_offset(), anim_zero.get_root_rotation_offset(), "ATTACK root rotation unchanged")
	for slot: StringName in [&"arm_l", &"arm_r", &"leg_l", &"leg_r", &"tool", &"head"]:
		assert_eq(anim_shifted.get_limb_rotation_offset(slot), anim_zero.get_limb_rotation_offset(slot), "ATTACK limb %s unchanged" % slot)

	# Phase offset persists across reset() and restore_base_pose().
	anim_shifted.reset()
	assert_eq(anim_shifted.get_phase_offset(), offset, "phase offset persists across reset")
	assert_eq(anim_shifted.get_mode(), ProceduralAnimator.Mode.IDLE)
	anim_shifted.advance(total)
	assert_almost_eq(anim_shifted.get_root_position_offset().y, expected_breathe * ProceduralAnimator.BREATH_AMPLITUDE, 0.0001, "shifted bob after reset")
	anim_shifted.restore_base_pose()
	assert_eq(anim_shifted.get_root_position_offset(), Vector3.ZERO, "restore_base_pose clears offsets")
	assert_almost_eq(anim_shifted.get_phase_offset(), offset, 0.00001, "phase offset persists across restore_base_pose")
	anim_shifted.advance(total)
	var restore_breathe: float = sin(total * 2.0 * ProceduralAnimator.BREATH_RATE + offset)
	assert_almost_eq(anim_shifted.get_root_position_offset().y, restore_breathe * ProceduralAnimator.BREATH_AMPLITUDE, 0.0001, "shifted bob after restore")

	anim_shifted.set_phase_offset(-0.5)
	assert_almost_eq(anim_shifted.get_phase_offset(), -0.5, 0.00001, "negative phase offset preserved")
	anim_shifted.set_phase_offset(NAN)
	assert_eq(anim_shifted.get_phase_offset(), 0.0, "non-finite phase offset resets to 0")


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestSkirmishWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _make_controller(world: SkirmishWorld) -> SkirmishAnimationController:
	var controller := SkirmishAnimationController.new()
	controller.name = "SkirmishAnimations"
	controller.set_auto_process(false)
	add_root_node(controller)
	controller.configure(world)
	return controller


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _expected_model_scale(desc: Dictionary) -> Vector3:
	return Vector3(float(desc["bulk"]), float(desc["height"]), float(desc["bulk"]))


func test_controller_variation_two_same_type_units_differ_slightly_and_stay_presentation_only() -> void:
	UnitVariation.clear_cache()
	var world_a: SkirmishWorld = await _create_world()
	var controller_a: SkirmishAnimationController = _make_controller(world_a)
	var world_b: SkirmishWorld = await _create_world()
	var controller_b: SkirmishAnimationController = _make_controller(world_b)
	var workers_a: Array[SkirmishUnitEntity] = _workers(world_a)
	var workers_b: Array[SkirmishUnitEntity] = _workers(world_b)
	assert_true(workers_a.size() >= 2, "world starts with two workers")
	assert_eq(workers_a.size(), workers_b.size(), "identical runs spawn same unit count")
	if workers_a.size() < 2:
		return
	var unit_a: SkirmishUnitEntity = workers_a[0]
	var unit_b: SkirmishUnitEntity = workers_a[1]
	assert_eq(unit_a.definition.model_key, unit_b.definition.model_key, "same-type test units share model key")
	var root_a: Node3D = unit_a.get_visual_root()
	var root_b: Node3D = unit_b.get_visual_root()
	assert_not_null(root_a, "worker A VisualRoot")
	assert_not_null(root_b, "worker B VisualRoot")
	if root_a == null or root_b == null:
		return
	var model_a: Node3D = _visual_model_child(root_a)
	var model_b: Node3D = _visual_model_child(root_b)
	assert_not_null(model_a, "worker A model root")
	assert_not_null(model_b, "worker B model root")
	if model_a == null or model_b == null:
		return
	var desc_a: Dictionary = UnitVariation.get_applied_variation(root_a)
	var desc_b: Dictionary = UnitVariation.get_applied_variation(root_b)
	assert_false(desc_a.is_empty(), "worker A variation applied")
	assert_false(desc_b.is_empty(), "worker B variation applied")
	var descriptors_differ: bool = (
		desc_a["height"] != desc_b["height"] or desc_a["bulk"] != desc_b["bulk"]
		or desc_a["yaw"] != desc_b["yaw"] or desc_a["phase"] != desc_b["phase"]
	)
	assert_true(descriptors_differ, "two same-type units receive different variation")
	assert_true(model_a.scale.is_equal_approx(_expected_model_scale(desc_a)), "worker A model scale matches descriptor")
	assert_true(model_b.scale.is_equal_approx(_expected_model_scale(desc_b)), "worker B model scale matches descriptor")
	assert_almost_eq(model_a.rotation.y, float(desc_a["yaw"]), 0.00001, "worker A micro yaw")
	assert_almost_eq(model_b.rotation.y, float(desc_b["yaw"]), 0.00001, "worker B micro yaw")
	assert_true(absf(model_a.scale.y - model_b.scale.y) < 0.07, "visual scale difference stays subtle")
	assert_true(root_a.scale.is_equal_approx(Vector3.ONE), "VisualRoot A never carries variation scale")
	assert_true(root_b.scale.is_equal_approx(Vector3.ONE), "VisualRoot B never carries variation scale")

	# Gameplay-facing stats stay identical between the two visually varied units.
	assert_eq(unit_a.get_selection_radius(), unit_b.get_selection_radius(), "selection radii identical")
	assert_eq(unit_a.get_max_health(), unit_b.get_max_health(), "max health identical")
	assert_eq(unit_a.get_health(), unit_b.get_health(), "health identical")
	assert_eq(unit_a.get_move_speed(), unit_b.get_move_speed(), "move speed identical")
	var indicator_a: Node3D = unit_a.get_node_or_null("SelectionIndicator") as Node3D
	var indicator_b: Node3D = unit_b.get_node_or_null("SelectionIndicator") as Node3D
	if indicator_a != null and indicator_b != null:
		assert_eq(indicator_a.scale, indicator_b.scale, "selection indicator scale identical")

	var anim_a: ProceduralAnimator = controller_a.get_animator_for(unit_a.entity_id)
	var anim_b: ProceduralAnimator = controller_a.get_animator_for(unit_b.entity_id)
	assert_not_null(anim_a, "worker A animator tracked")
	assert_not_null(anim_b, "worker B animator tracked")
	if anim_a == null or anim_b == null:
		return
	assert_almost_eq(anim_a.get_phase_offset(), float(desc_a["phase"]), 0.00001, "animator A phase offset wired")
	assert_almost_eq(anim_b.get_phase_offset(), float(desc_b["phase"]), 0.00001, "animator B phase offset wired")
	assert_eq(controller_b.get_animator_for(workers_b[0].entity_id).get_phase_offset(), anim_a.get_phase_offset(), "phase offset deterministic across runs")
	assert_eq(controller_b.get_animator_for(workers_b[1].entity_id).get_phase_offset(), anim_b.get_phase_offset(), "phase offset deterministic across runs (B)")

	# Tick both identical runs together and compare deterministic idle bob.
	for tick: int in range(4):
		world_a.advance(0.1)
		controller_a.advance(0.1)
		world_b.advance(0.1)
		controller_b.advance(0.1)
	assert_eq(anim_a.get_mode(), ProceduralAnimator.Mode.IDLE, "idle workers stay IDLE")
	assert_true(model_a.scale.is_equal_approx(_expected_model_scale(desc_a)), "variation scale survives ticks")
	assert_almost_eq(anim_a.get_root_position_offset().y, controller_b.get_animator_for(workers_b[0].entity_id).get_root_position_offset().y, 0.00001, "idle bob deterministic across runs")
	assert_almost_eq(anim_b.get_root_position_offset().y, controller_b.get_animator_for(workers_b[1].entity_id).get_root_position_offset().y, 0.00001, "idle bob deterministic across runs (B)")

	# restore_base_pose keeps variation scales and phase offset.
	anim_a.restore_base_pose()
	anim_b.restore_base_pose()
	assert_true(model_a.scale.is_equal_approx(_expected_model_scale(desc_a)), "restore_base_pose keeps worker A variation scale")
	assert_true(model_b.scale.is_equal_approx(_expected_model_scale(desc_b)), "restore_base_pose keeps worker B variation scale")
	assert_almost_eq(anim_a.get_phase_offset(), float(desc_a["phase"]), 0.00001, "restore_base_pose keeps worker A phase")
	assert_almost_eq(anim_b.get_phase_offset(), float(desc_b["phase"]), 0.00001, "restore_base_pose keeps worker B phase")
	controller_a.advance(0.2)
	var expected_bob_a: float = sin(float(anim_a.get_mode_time()) * ProceduralAnimator.BREATH_RATE + float(desc_a["phase"])) * ProceduralAnimator.BREATH_AMPLITUDE
	assert_almost_eq(anim_a.get_root_position_offset().y, expected_bob_a, 0.0005, "controller-driven idle bob uses wired phase offset")

	# Identical run B produced identical descriptors and model transforms.
	for index: int in range(2):
		var desc_run_a: Dictionary = UnitVariation.get_applied_variation(workers_a[index].get_visual_root())
		var desc_run_b: Dictionary = UnitVariation.get_applied_variation(workers_b[index].get_visual_root())
		assert_eq(workers_a[index].entity_id, workers_b[index].entity_id, "deterministic entity id across identical runs")
		assert_eq(desc_run_a, desc_run_b, "deterministic variation across identical runs")
		var model_run_b: Node3D = _visual_model_child(workers_b[index].get_visual_root())
		assert_not_null(model_run_b)
		if model_run_b != null:
			assert_true(model_run_b.scale.is_equal_approx(_expected_model_scale(desc_run_b)), "identical run B model scale deterministic")

	# Buildings are untouched by unit variation.
	var camp: BuildingEntity = _town_center(world_a, PLAYER)
	assert_not_null(camp, "player town center exists")
	if camp != null:
		var camp_root: Node3D = camp.get_visual_root()
		assert_true(UnitVariation.get_applied_variation(camp_root).is_empty(), "buildings receive no variation")
		var camp_model: Node3D = _visual_model_child(camp_root)
		assert_not_null(camp_model, "town center model exists")
		if camp_model != null:
			assert_true(camp_model.scale.is_equal_approx(Vector3.ONE), "building model scale untouched")
			assert_eq(camp_model.rotation.y, 0.0, "building model yaw untouched")


class _HeroStub:
	extends Node3D
	var owner_peer_id: int = 1
	var definition: HeroDefinition = null
	var visual_root: Node3D = null

	func _init(peer_id: int, hero_id: StringName) -> void:
		owner_peer_id = peer_id
		definition = HeroDefinition.new()
		definition.hero_id = hero_id
		visual_root = Node3D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)

	func get_visual_root() -> Node3D:
		return visual_root

	func is_alive() -> bool:
		return true


func test_hero_binder_applies_idempotent_variation_seeded_per_hero() -> void:
	UnitVariation.clear_cache()
	var local: _HeroStub = _HeroStub.new(1, &"hero.knight")
	add_root_node(local)
	var enemy: _HeroStub = _HeroStub.new(2, &"hero.knight")
	add_root_node(enemy)
	for hero: _HeroStub in [local, enemy]:
		var model: Node3D = PlaceholderModelFactory.build_model(&"hero.knight")
		assert_not_null(model, "hero knight placeholder model builds")
		if model != null:
			hero.visual_root.add_child(model)
	var local_anim: ProceduralAnimator = ProceduralAnimationBinder.attach_to_hero(local, false)
	var enemy_anim: ProceduralAnimator = ProceduralAnimationBinder.attach_to_hero(enemy, false)
	assert_not_null(local_anim, "local hero animator attached")
	assert_not_null(enemy_anim, "enemy hero animator attached")
	if local_anim == null or enemy_anim == null:
		return
	var local_desc: Dictionary = UnitVariation.get_applied_variation(local.visual_root)
	var enemy_desc: Dictionary = UnitVariation.get_applied_variation(enemy.visual_root)
	assert_false(local_desc.is_empty(), "local hero variation applied")
	assert_false(enemy_desc.is_empty(), "enemy hero variation applied")
	assert_true(local_desc != enemy_desc, "local and enemy knights receive different variation")
	var local_model: Node3D = _visual_model_child(local.visual_root)
	var enemy_model: Node3D = _visual_model_child(enemy.visual_root)
	assert_not_null(local_model, "local hero model root")
	assert_not_null(enemy_model, "enemy hero model root")
	if local_model != null:
		assert_true(local_model.scale.is_equal_approx(_expected_model_scale(local_desc)), "local hero model scale matches descriptor")
		assert_almost_eq(local_model.rotation.y, float(local_desc["yaw"]), 0.00001, "local hero model micro yaw")
	if enemy_model != null:
		assert_true(enemy_model.scale.is_equal_approx(_expected_model_scale(enemy_desc)), "enemy hero model scale matches descriptor")
	assert_true(local.visual_root.scale.is_equal_approx(Vector3.ONE), "hero VisualRoot not scaled directly")

	var local_scale_before: Vector3 = local_model.scale if local_model != null else Vector3.ONE
	var local_yaw_before: float = local_model.rotation.y if local_model != null else 0.0
	var local_again: ProceduralAnimator = ProceduralAnimationBinder.attach_to_hero(local, false)
	assert_eq(local_again, local_anim, "repeated hero attach returns existing animator")
	assert_eq(UnitVariation.get_applied_variation(local.visual_root), local_desc, "hero variation descriptor unchanged")
	if local_model != null:
		assert_true(local_model.scale.is_equal_approx(local_scale_before), "repeated hero attach does not stack scale")
		assert_almost_eq(local_model.rotation.y, local_yaw_before, 0.0000001, "repeated hero attach does not stack yaw")
	var animator_children: int = 0
	for child: Node in local.get_children():
		if child is ProceduralAnimator:
			animator_children += 1
	assert_eq(animator_children, 1, "single hero animator child")


func test_direct_mesh_visual_root_varies_in_place_without_reparenting() -> void:
	UnitVariation.clear_cache()
	var visual_root := Node3D.new()
	visual_root.name = "VisualRoot"
	add_root_node(visual_root)
	var mesh_names: Array[String] = ["Torso", "ArmR", "LegL", "Head"]
	for index: int in range(mesh_names.size()):
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.name = mesh_names[index]
		mesh_instance.mesh = BoxMesh.new()
		mesh_instance.material_override = PlaceholderPalette.material(&"steel")
		mesh_instance.position = Vector3(0.1 * float(index), 0.5 + 0.2 * float(index), 0.0)
		mesh_instance.rotation = Vector3(0.0, 0.2, 0.0)
		visual_root.add_child(mesh_instance)
	var disc := MeshInstance3D.new()
	disc.name = "TeamBaseDisc"
	disc.mesh = CylinderMesh.new()
	disc.material_override = PlaceholderPalette.material(&"team_blue")
	disc.position = Vector3(0.0, 0.04, 0.0)
	visual_root.add_child(disc)
	var arm: MeshInstance3D = visual_root.get_node("ArmR") as MeshInstance3D
	assert_not_null(arm, "direct limb path available")
	if arm == null:
		return
	var palette_steel: StandardMaterial3D = PlaceholderPalette.material(&"steel")
	var steel_before: Color = palette_steel.albedo_color
	var base_arm_pos: Vector3 = arm.position
	var desc_a: Dictionary = UnitVariation.apply_to_visual_root(visual_root, 11, &"hero.knight")
	assert_false(desc_a.is_empty(), "direct-mesh VisualRoot gets variant A")
	assert_true(visual_root.scale.is_equal_approx(Vector3.ONE), "direct-mesh VisualRoot itself unscaled")
	assert_eq(visual_root.get_child_count(), 5, "direct-mesh variation adds no wrapper node")
	assert_eq(visual_root.get_node_or_null("ArmR"), arm, "limb stays a direct child")
	assert_true(is_same(disc.material_override, PlaceholderPalette.material(&"team_blue")), "marker material untouched")

	var desc_b: Dictionary = UnitVariation.apply_to_visual_root(visual_root, 12, &"hero.knight")
	assert_false(desc_b.is_empty())
	assert_true(desc_a != desc_b, "different seeds differ on direct-mesh VisualRoot")
	var bulk_b: float = float(desc_b["bulk"])
	var height_b: float = float(desc_b["height"])
	var yaw_b: float = float(desc_b["yaw"])
	var expected_arm_pos := Vector3(base_arm_pos.x * bulk_b, base_arm_pos.y * height_b, base_arm_pos.z * bulk_b).rotated(Vector3.UP, yaw_b)
	assert_true(arm.position.is_equal_approx(expected_arm_pos), "direct mesh position derived from base without stacking")
	assert_almost_eq(arm.rotation.x, 0.0, 0.00001, "base x rotation preserved")
	assert_almost_eq(arm.rotation.y, 0.2 + yaw_b, 0.00001, "base yaw plus micro yaw")
	assert_true(arm.scale.is_equal_approx(Vector3(bulk_b, height_b, bulk_b)), "direct mesh scale = base * variation")
	assert_true(arm.material_override is StandardMaterial3D and not is_same(arm.material_override, palette_steel), "direct mesh tinted with a duplicate")
	assert_eq((arm.material_override as StandardMaterial3D).resource_name, "placeholder_steel", "tinted duplicate keeps palette name")
	assert_eq(palette_steel.albedo_color, steel_before, "shared palette material not mutated")
	assert_eq(disc.position, Vector3(0.0, 0.04, 0.0), "marker position untouched")
	assert_eq(UnitVariation.get_applied_variation(visual_root), desc_b, "descriptor stored on direct-mesh VisualRoot")

	var arm_pos_before: Vector3 = arm.position
	var arm_scale_before: Vector3 = arm.scale
	var desc_b_again: Dictionary = UnitVariation.apply_to_visual_root(visual_root, 12, &"hero.knight")
	assert_eq(desc_b_again, desc_b, "direct-mesh re-apply idempotent")
	assert_true(arm.position.is_equal_approx(arm_pos_before), "direct-mesh re-apply keeps position")
	assert_true(arm.scale.is_equal_approx(arm_scale_before), "direct-mesh re-apply keeps scale")
