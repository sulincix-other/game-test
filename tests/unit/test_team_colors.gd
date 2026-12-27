extends "res://tests/framework/test_case.gd"
## Verifies team palette mapping and presentation-only team color application.

const STABLE_MODEL_KEYS: Array[StringName] = [
	&"unit.swordsman", &"unit.worker", &"building.barracks", &"building.campfire", &"building.watchtower",
]
const NEW_UNIT_KEYS: Array[StringName] = [&"unit.man_at_arms", &"unit.halberdier"]
const BUILDING_KEYS: Array[StringName] = [&"building.barracks", &"building.campfire", &"building.watchtower"]


func before_each() -> void:
	TeamColorApplier.clear_cached_tint_materials()


func after_each() -> void:
	TeamColorApplier.clear_cached_tint_materials()


func test_team_colors_palette_mapping_labels_and_shades() -> void:
	assert_eq(TeamColors.PLAYER_ID, 1)
	assert_eq(TeamColors.ENEMY_ID, 2)
	assert_eq(TeamColors.PLAYER_COLOR, Color("#3f7fbf"))
	assert_eq(TeamColors.ENEMY_COLOR, Color("#c0453a"))
	assert_eq(TeamColors.NEUTRAL_COLOR, Color("#8a8a8a"))
	assert_eq(TeamColors.get_team_color(1), TeamColors.PLAYER_COLOR)
	assert_eq(TeamColors.get_team_color(2), TeamColors.ENEMY_COLOR)
	assert_eq(TeamColors.get_team_color(0), TeamColors.NEUTRAL_COLOR)
	assert_eq(TeamColors.get_team_color(7), TeamColors.NEUTRAL_COLOR)
	assert_eq(TeamColors.get_team_label(1), "Blue")
	assert_eq(TeamColors.get_team_label(2), "Red")
	assert_eq(TeamColors.get_team_label(0), "Neutral")
	assert_eq(TeamColors.get_team_label(42), "Neutral")
	var base: Color = TeamColors.PLAYER_COLOR
	var dark: Color = TeamColors.get_team_dark(base)
	var light: Color = TeamColors.get_team_light(base)
	assert_almost_eq(dark.r, base.darkened(0.32).r, 0.001)
	assert_almost_eq(light.r, base.lightened(0.28).r, 0.001)
	assert_less_equal(dark.get_luminance(), base.get_luminance(), "dark shade must be darker")
	assert_greater(light.get_luminance(), base.get_luminance(), "light shade must be lighter")
	assert_almost_eq(dark.a, base.a, 0.0001, "dark preserves alpha")
	assert_almost_eq(light.a, base.a, 0.0001, "light preserves alpha")


func test_models_are_recolored_per_team_without_mutating_palette_cache() -> void:
	var palette_blue_before: Color = PlaceholderPalette.material(&"team_blue").albedo_color
	var palette_dark_before: Color = PlaceholderPalette.material(&"team_blue_dark").albedo_color
	var palette_light_before: Color = PlaceholderPalette.material(&"team_blue_light").albedo_color
	var keys: Array[StringName] = STABLE_MODEL_KEYS.duplicate()
	for new_key: StringName in NEW_UNIT_KEYS:
		if PlaceholderModelFactory.is_known_key(new_key):
			keys.append(new_key)
	var blue_material: StandardMaterial3D = null
	for key: StringName in keys:
		var blue_root: Node3D = _spawn_model(key)
		var red_root: Node3D = _spawn_model(key)
		assert_not_null(blue_root, "model %s builds" % String(key))
		assert_not_null(red_root, "second model %s builds" % String(key))
		if blue_root == null or red_root == null:
			continue
		var palette_accents: int = _count_palette_team_meshes(blue_root)
		var blue_recolored: int = TeamColorApplier.apply_to_model(blue_root, TeamColors.PLAYER_COLOR, 0.65)
		var red_recolored: int = TeamColorApplier.apply_to_model(red_root, TeamColors.ENEMY_COLOR, 0.65)
		assert_eq(blue_recolored, palette_accents, "%s blue recolored count" % String(key))
		assert_eq(red_recolored, palette_accents, "%s red recolored count" % String(key))
		assert_eq(TeamColorApplier.get_recolored_mesh_count(blue_root), palette_accents, "%s blue tinted meshes" % String(key))
		if palette_accents > 0:
			assert_greater(float(blue_recolored), 0.0, "%s has recolorable team accents" % String(key))
			var blue_color: Color = _first_tinted_color(blue_root)
			var red_color: Color = _first_tinted_color(red_root)
			assert_true(_is_team_shade(blue_color, TeamColors.PLAYER_COLOR), "%s blue tint" % String(key))
			assert_true(_is_team_shade(red_color, TeamColors.ENEMY_COLOR), "%s red tint" % String(key))
			assert_true(blue_color != red_color, "%s blue and red tints differ" % String(key))
			if blue_material == null:
				blue_material = _first_tinted_material(blue_root)
			else:
				assert_true(_first_tinted_material(blue_root) == blue_material, "%s reuses cached tint material" % String(key))
		_assert_marker(blue_root, TeamColors.PLAYER_COLOR, 0.65)
		_assert_marker(red_root, TeamColors.ENEMY_COLOR, 0.65)
		assert_null(TeamColorApplier.get_banner(blue_root), "%s has no banner by default" % String(key))
	assert_eq(PlaceholderPalette.material(&"team_blue").albedo_color, palette_blue_before)
	assert_eq(PlaceholderPalette.material(&"team_blue_dark").albedo_color, palette_dark_before)
	assert_eq(PlaceholderPalette.material(&"team_blue_light").albedo_color, palette_light_before)


func test_buildings_get_banner_and_reapply_is_idempotent() -> void:
	for key: StringName in BUILDING_KEYS:
		var visual_root: Node3D = _spawn_model(key)
		assert_not_null(visual_root, "building model %s builds" % String(key))
		if visual_root == null:
			continue
		var holder: Node = visual_root.get_parent()
		var first: int = TeamColorApplier.apply_to_model(
			visual_root, TeamColors.ENEMY_COLOR, 1.4, true, 2.8
		)
		var child_count_after_first: int = holder.get_child_count() + visual_root.get_child_count()
		var banner: Node3D = TeamColorApplier.get_banner(visual_root)
		assert_not_null(banner, "%s banner exists" % String(key))
		if banner != null:
			assert_greater(absf(banner.position.x) + absf(banner.position.z), 0.0, "banner is offset")
			var cloth: MeshInstance3D = banner.get_node_or_null("Cloth") as MeshInstance3D
			assert_not_null(cloth, "banner cloth exists")
			if cloth != null:
				var cloth_color: Color = TeamColorApplier.get_mesh_color(cloth)
				assert_almost_eq(cloth_color.r, TeamColors.ENEMY_COLOR.r, 0.01)
				assert_almost_eq(cloth_color.g, TeamColors.ENEMY_COLOR.g, 0.01)
				assert_almost_eq(cloth_color.b, TeamColors.ENEMY_COLOR.b, 0.01)
				assert_eq(cloth.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		var second: int = TeamColorApplier.apply_to_model(
			visual_root, TeamColors.ENEMY_COLOR, 1.4, true, 2.8
		)
		assert_eq(second, first, "%s second apply recolors same meshes" % String(key))
		assert_eq(
			holder.get_child_count() + visual_root.get_child_count(),
			child_count_after_first,
			"%s apply twice keeps child count" % String(key)
		)
		assert_eq(_count_markers(visual_root), 1, "%s has exactly one marker" % String(key))
		assert_eq(_count_banners(visual_root), 1, "%s has exactly one banner" % String(key))
		_assert_marker(visual_root, TeamColors.ENEMY_COLOR, 1.4)


func test_apply_to_hero_adds_team_ring_on_non_palette_meshes() -> void:
	var holder := Node3D.new()
	holder.name = "HeroHolder"
	var visual_root := Node3D.new()
	visual_root.name = "VisualRoot"
	holder.add_child(visual_root)
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = CapsuleMesh.new()
	var custom := StandardMaterial3D.new()
	custom.resource_name = "hero_custom"
	custom.albedo_color = Color("#888888")
	body.material_override = custom
	visual_root.add_child(body)
	add_root_node(holder)
	var recolored_blue: int = TeamColorApplier.apply_to_hero(visual_root, TeamColors.PLAYER_COLOR)
	var recolored_red: int = TeamColorApplier.apply_to_hero(visual_root, TeamColors.ENEMY_COLOR)
	assert_eq(recolored_blue, 0, "hero non-palette mesh is untouched")
	assert_eq(recolored_red, 0)
	assert_eq(TeamColorApplier.get_recolored_mesh_count(visual_root), 0)
	assert_true(TeamColorApplier.get_mesh_color(body).is_equal_approx(Color("#888888")), "hero body color untouched")
	var marker: MeshInstance3D = TeamColorApplier.get_base_marker(visual_root)
	assert_not_null(marker, "hero ring exists")
	if marker != null:
		assert_eq(marker.name, "TeamBaseDisc")
		assert_true(marker.mesh is CylinderMesh, "hero ring uses CylinderMesh")
		var disc: CylinderMesh = marker.mesh as CylinderMesh
		assert_almost_eq(disc.top_radius, 0.85, 0.02, "hero ring radius")
		assert_almost_eq(marker.position.y, 0.04, 0.01, "hero ring height")
		assert_eq(marker.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		var marker_color: Color = TeamColorApplier.get_mesh_color(marker)
		assert_almost_eq(marker_color.r, TeamColors.ENEMY_COLOR.r, 0.01, "hero ring red channel uses latest team color")
		assert_almost_eq(marker_color.g, TeamColors.ENEMY_COLOR.g, 0.01, "hero ring green channel uses latest team color")
		assert_almost_eq(marker_color.b, TeamColors.ENEMY_COLOR.b, 0.01, "hero ring blue channel uses latest team color")
	assert_eq(_count_markers(visual_root), 1, "hero ring is not duplicated")


func _spawn_model(model_key: StringName) -> Node3D:
	var model: Node3D = PlaceholderModelFactory.build_model(model_key)
	if model == null:
		return null
	var holder := Node3D.new()
	holder.name = "Holder"
	var visual_root := Node3D.new()
	visual_root.name = "VisualRoot"
	holder.add_child(visual_root)
	visual_root.add_child(model)
	add_root_node(holder)
	return visual_root


func _assert_marker(visual_root: Node3D, team_color: Color, radius: float) -> void:
	var marker: MeshInstance3D = TeamColorApplier.get_base_marker(visual_root)
	assert_not_null(marker, "TeamBaseDisc exists")
	if marker == null:
		return
	assert_eq(marker.name, "TeamBaseDisc")
	assert_true(marker.get_parent() == visual_root, "marker is a direct child of VisualRoot")
	assert_true(marker.mesh is CylinderMesh, "marker is a CylinderMesh disc")
	if marker.mesh is CylinderMesh:
		var disc: CylinderMesh = marker.mesh as CylinderMesh
		assert_almost_eq(disc.top_radius, radius, 0.001, "marker radius")
		assert_almost_eq(disc.height, 0.05, 0.001, "marker height")
	assert_almost_eq(marker.position.y, 0.035, 0.01, "marker lies close to the ground")
	assert_eq(marker.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var mat: StandardMaterial3D = marker.material_override as StandardMaterial3D
	assert_not_null(mat, "marker has unshaded material")
	if mat != null:
		assert_eq(mat.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED)
		assert_almost_eq(mat.albedo_color.r, team_color.r, 0.01, "marker red channel")
		assert_almost_eq(mat.albedo_color.g, team_color.g, 0.01, "marker green channel")
		assert_almost_eq(mat.albedo_color.b, team_color.b, 0.01, "marker blue channel")
		assert_almost_eq(mat.albedo_color.a, 0.8, 0.05, "marker alpha")


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_meshes(child, out)


func _count_palette_team_meshes(root: Node) -> int:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)
	var total: int = 0
	for mesh_instance: MeshInstance3D in meshes:
		var mat: StandardMaterial3D = mesh_instance.material_override as StandardMaterial3D
		if mat != null and mat.resource_name.begins_with("placeholder_team_blue"):
			total += 1
	return total


func _first_tinted_material(root: Node) -> StandardMaterial3D:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)
	for mesh_instance: MeshInstance3D in meshes:
		var mat: StandardMaterial3D = mesh_instance.material_override as StandardMaterial3D
		if mat != null and mat.resource_name.begins_with("team_tint_"):
			return mat
	return null


func _first_tinted_color(root: Node) -> Color:
	var mat: StandardMaterial3D = _first_tinted_material(root)
	return mat.albedo_color if mat != null else Color(0.0, 0.0, 0.0, 0.0)


func _is_team_shade(color: Color, team_color: Color) -> bool:
	return (
		color.is_equal_approx(team_color)
		or color.is_equal_approx(TeamColors.get_team_dark(team_color))
		or color.is_equal_approx(TeamColors.get_team_light(team_color))
	)


func _count_markers(root: Node) -> int:
	var count: int = 0
	for child: Node in root.get_children():
		if child.name == "TeamBaseDisc":
			count += 1
		count += _count_markers(child)
	return count


func _count_banners(root: Node) -> int:
	var count: int = 0
	for child: Node in root.get_children():
		if child.name == "TeamBanner":
			count += 1
		count += _count_banners(child)
	return count
