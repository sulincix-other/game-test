extends "res://tests/framework/test_case.gd"
## Verifies the deterministic, primitive-only BurningEffect presentation node.


func test_configure_builds_bounded_primitives_and_light() -> void:
	var effect := BurningEffect.new()
	effect.set_auto_process(false)
	add_root_node(effect)
	effect.configure(1.6, 1.4, 1.0)
	assert_true(effect.get_flame_count() >= 5 and effect.get_flame_count() <= 8, "flame count within 5..8")
	assert_true(effect.get_smoke_count() >= 3 and effect.get_smoke_count() <= 5, "smoke count within 3..5")
	assert_not_null(effect.get_node_or_null("Flames"), "Flames node exists")
	assert_not_null(effect.get_node_or_null("Smoke"), "Smoke node exists")
	var light: OmniLight3D = effect.get_light()
	assert_not_null(light, "light exists")
	if light != null:
		assert_false(light.shadow_enabled, "fire light casts no shadows")
		assert_greater(light.light_color.r, light.light_color.b, "warm orange light")
		assert_greater(light.omni_range, 0.0)
	var nodes: Array[Node] = []
	_collect(effect, nodes)
	var mesh_count: int = 0
	for node: Node in nodes:
		assert_false(node is CollisionObject3D, "no collision objects in burning effect")
		if node is MeshInstance3D:
			mesh_count += 1
			var mesh_instance: MeshInstance3D = node as MeshInstance3D
			assert_eq(mesh_instance.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no shadow casting")
			var mat: StandardMaterial3D = mesh_instance.material_override as StandardMaterial3D
			assert_not_null(mat, "flame/smoke uses StandardMaterial3D")
			if mat != null:
				assert_eq(mat.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED, "unshaded flame/smoke")
			if mat != null and mesh_instance.name.begins_with("SmokePuff"):
				assert_true(mesh_instance.mesh is SphereMesh, "smoke puffs are spheres")
				assert_eq(mat.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA, "smoke is translucent")
				assert_less_equal(mat.albedo_color.r, 0.4, "smoke is dark gray")
				assert_less_equal(mat.albedo_color.a, 0.75, "smoke alpha is translucent")
			elif mat != null and mesh_instance.name.begins_with("Flame_"):
				assert_true(mesh_instance.mesh is CylinderMesh or mesh_instance.mesh is BoxMesh, "flames are low-poly cones/boxes")
				assert_true(mat.emission_enabled, "flames are emissive")
		elif node is Node3D and node != effect and not (node is OmniLight3D):
			assert_true(node.name in ["Flames", "Smoke"], "only Flames/Smoke roots and light besides effect")
	assert_eq(mesh_count, effect.get_flame_count() + effect.get_smoke_count(), "all meshes are flames or smoke")


func test_advance_is_deterministic_and_ignores_bad_deltas() -> void:
	var first := BurningEffect.new()
	var second := BurningEffect.new()
	first.set_auto_process(false)
	second.set_auto_process(false)
	add_root_node(first)
	add_root_node(second)
	first.configure(1.4, 1.2, 1.0)
	second.configure(1.4, 1.2, 1.0)
	first.set_active(true)
	second.set_active(true)
	var initial_scale: float = first.get_flame_scale()
	for step: float in [0.1, 0.25, 0.4, 0.33]:
		first.advance(step)
		second.advance(step)
	assert_almost_eq(first.get_phase(), 1.08, 0.0001, "phase accumulates")
	assert_almost_eq(first.get_phase(), second.get_phase(), 0.0001, "phase deterministic")
	assert_almost_eq(first.get_flame_scale(), second.get_flame_scale(), 0.0001, "flame scale deterministic")
	assert_almost_eq(first.get_light_energy(), second.get_light_energy(), 0.0001, "light energy deterministic")
	assert_true(absf(first.get_flame_scale() - initial_scale) > 0.0001, "flame scale changes over time")
	var phase_before: float = first.get_phase()
	first.advance(0.0)
	first.advance(-0.5)
	first.advance(NAN)
	first.advance(INF)
	assert_almost_eq(first.get_phase(), phase_before, 0.0001, "non-positive/non-finite deltas ignored")
	var scale_a: float = first.get_flame_scale()
	var scale_b: float = first.get_flame_scale()
	assert_true(is_finite(scale_a) and is_finite(scale_b), "flame scale stays finite")
	var nodes: Array[Node] = []
	_collect(first, nodes)
	for node: Node in nodes:
		if node is MeshInstance3D:
			var mesh_pos: Vector3 = (node as MeshInstance3D).position
			var mesh_scale: Vector3 = (node as MeshInstance3D).scale
			assert_true(is_finite(mesh_pos.x) and is_finite(mesh_pos.y) and is_finite(mesh_pos.z), "finite positions")
			assert_true(is_finite(mesh_scale.x) and is_finite(mesh_scale.y) and is_finite(mesh_scale.z), "finite scales")


func test_active_intensity_clamps_and_light_flicker() -> void:
	var effect := BurningEffect.new()
	effect.set_auto_process(false)
	add_root_node(effect)
	effect.configure(1.4, 1.0, 1.0)
	assert_false(effect.is_active(), "inactive by default")
	assert_false(effect.visible, "inactive is hidden")
	var light: OmniLight3D = effect.get_light()
	assert_not_null(light)
	if light != null:
		assert_false(light.visible, "inactive light is off")
	assert_almost_eq(effect.get_light_energy(), 0.0, 0.0001, "inactive light energy is zero")
	effect.set_active(true)
	assert_true(effect.is_active())
	assert_true(effect.visible, "active is visible")
	assert_true(light.visible, "active light is visible")
	assert_greater(effect.get_light_energy(), 0.0, "active light energy positive")
	var energies: Array[float] = [effect.get_light_energy()]
	for _i: int in range(6):
		effect.advance(0.07)
		energies.append(effect.get_light_energy())
	var min_energy: float = energies[0]
	var max_energy: float = energies[0]
	for energy: float in energies:
		min_energy = minf(min_energy, energy)
		max_energy = maxf(max_energy, energy)
	assert_greater(max_energy - min_energy, 0.0001, "light energy flickers over time")
	effect.set_intensity(0.1)
	assert_almost_eq(effect.get_intensity(), 0.5, 0.0001, "intensity clamps to 0.5")
	effect.set_intensity(9.0)
	assert_almost_eq(effect.get_intensity(), 2.0, 0.0001, "intensity clamps to 2.0")
	effect.set_intensity(NAN)
	assert_almost_eq(effect.get_intensity(), 2.0, 0.0001, "non-finite intensity ignored")
	effect.set_intensity(0.5)
	var low_energy: float = effect.get_light_energy()
	effect.set_intensity(2.0)
	assert_greater(effect.get_light_energy(), low_energy, "higher intensity brightens the light")
	effect.set_active(false)
	assert_false(effect.visible, "deactivated hides effect")
	assert_false(light.visible, "deactivated turns off light")
	assert_almost_eq(effect.get_light_energy(), 0.0, 0.0001, "deactivated light energy is zero")


func test_auto_process_toggle_reconfigure_and_free_clean() -> void:
	var effect := BurningEffect.new()
	add_root_node(effect)
	effect.configure(1.2, 1.0, 1.0)
	effect.set_active(true)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_greater(effect.get_phase(), 0.0, "auto process advances phase")
	effect.set_auto_process(false)
	var frozen_phase: float = effect.get_phase()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_almost_eq(effect.get_phase(), frozen_phase, 0.0001, "auto process off keeps phase frozen")
	var child_count_before: int = effect.get_child_count()
	effect.configure(2.0, 1.6, 1.5)
	assert_eq(effect.get_child_count(), child_count_before, "reconfigure replaces children instead of stacking")
	assert_true(effect.get_flame_count() >= 5 and effect.get_smoke_count() >= 3, "reconfigured counts stay bounded")
	var holder := Node3D.new()
	add_root_node(holder)
	var temp := BurningEffect.new()
	temp.set_auto_process(false)
	temp.configure()
	holder.add_child(temp)
	temp.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(is_instance_valid(temp), "queue_free cleans up the effect")


func _collect(node: Node, out: Array[Node]) -> void:
	out.append(node)
	for child: Node in node.get_children():
		_collect(child, out)
