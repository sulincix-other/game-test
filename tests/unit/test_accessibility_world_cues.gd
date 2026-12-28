extends "res://tests/framework/test_case.gd"
## World-space non-color accessibility cues: selection ring patterns, team
## shape emblems on units/buildings/banners, minimap blip silhouettes, build
## placement hatch/check/cross cues and live palette switching.

const MISSING_PATH: String = "user://__missing_accessibility_world_cues.cfg"


class StubEntity extends Node3D:
	var entity_id: int = 0
	var owner_player_id: int = 0
	var entity_kind: StringName = &"unit"
	var selected: bool = false
	var resource_kind: StringName = &""

	func get_entity_kind() -> StringName:
		return entity_kind

	func is_alive() -> bool:
		return true

	func is_selected() -> bool:
		return selected


class StubWorld extends Node3D:
	var bounds: Rect2 = Rect2(-20.0, -17.0, 40.0, 34.0)
	var selectables: Array = []

	func get_bounds() -> Rect2:
		return bounds

	func get_selectables() -> Array:
		return selectables


class StubTerritoryWorld extends Node3D:
	var sites: Array = []

	func is_territory_enabled() -> bool:
		return true

	func get_player_team(player_id: int) -> int:
		return player_id

	func get_capture_sites() -> Array:
		return sites


func before_each() -> void:
	GameSettings.load_settings(MISSING_PATH)
	AccessibilityCueKit.clear_caches()
	TeamColorApplier.clear_cached_tint_materials()


func after_each() -> void:
	GameSettings.load_settings(MISSING_PATH)
	AccessibilityCueKit.clear_caches()
	TeamColorApplier.clear_cached_tint_materials()


func _stub(parent: Node, id: int, owner_id: int, kind: StringName, pos: Vector3, rkind: StringName = &"") -> StubEntity:
	var entity := StubEntity.new()
	entity.entity_id = id
	entity.owner_player_id = owner_id
	entity.entity_kind = kind
	entity.resource_kind = rkind
	entity.position = pos
	parent.add_child(entity)
	if parent is StubWorld:
		(parent as StubWorld).selectables.append(entity)
	return entity


func test_palette_selection_minimap_shapes_and_contrast_helpers() -> void:
	var off: int = AccessibilityPalette.MODE_OFF
	var deutan: int = AccessibilityPalette.MODE_DEUTERANOPIA
	assert_eq(AccessibilityPalette.selection_color(true, off), SkirmishSelectionIndicator.RING_COLOR, "off friendly keeps gold")
	assert_eq(AccessibilityPalette.selection_color(false, off), SkirmishSelectionIndicator.RING_COLOR, "off enemy keeps gold")
	assert_eq(AccessibilityPalette.selection_pattern(true, off), "solid")
	assert_eq(AccessibilityPalette.selection_ring_count(true, off), 1)
	assert_eq(AccessibilityPalette.marker_shape(1, off), "", "no marker emblem when off")
	assert_eq(AccessibilityPalette.selection_pattern(true, deutan), "double")
	assert_eq(AccessibilityPalette.selection_pattern(false, deutan), "dashed")
	assert_eq(AccessibilityPalette.selection_ring_count(true, deutan), 2)
	assert_eq(AccessibilityPalette.selection_ring_count(false, deutan), 1)
	assert_eq(AccessibilityPalette.selection_color(false, deutan), AccessibilityPalette.team_color(2, deutan))
	assert_eq(AccessibilityPalette.marker_shape(2, AccessibilityPalette.MODE_PROTANOPIA), "triangle")
	for mode: int in [1, 2, 3, 4]:
		var friendly_shape: String = AccessibilityPalette.minimap_blip_shape(&"unit", true, mode)
		var own_building: String = AccessibilityPalette.minimap_blip_shape(&"building", true, mode)
		var enemy_shape: String = AccessibilityPalette.minimap_blip_shape(&"unit", false, mode)
		var enemy_building: String = AccessibilityPalette.minimap_blip_shape(&"building", false, mode)
		assert_eq(friendly_shape, "circle")
		assert_eq(own_building, "square")
		assert_eq(enemy_shape, "triangle")
		assert_eq(enemy_building, "cross")
		assert_eq(AccessibilityPalette.minimap_blip_shape(&"resource", true, mode), "diamond")
		assert_eq(AccessibilityPalette.minimap_blip_shape(&"objective", false, mode), "ring")
		assert_eq(AccessibilityPalette.objective_shape(2, mode), "triangle")
		assert_eq(AccessibilityPalette.minimap_blip_color(&"unit", true, mode), AccessibilityPalette.team_color(1, mode))
		assert_eq(AccessibilityPalette.minimap_blip_color(&"unit", false, mode), AccessibilityPalette.team_color(2, mode))
		assert_true(
			AccessibilityPalette.minimap_blip_color(&"building", true, mode)
			!= AccessibilityPalette.minimap_blip_color(&"unit", true, mode),
			"building blips stay lighter than unit blips"
		)
	assert_eq(AccessibilityPalette.minimap_blip_shape(&"unit", false, off), "circle", "legacy enemy unit circle")
	assert_eq(AccessibilityPalette.minimap_blip_shape(&"building", false, off), "square", "legacy enemy building square")
	assert_eq(AccessibilityPalette.minimap_blip_color(&"unit", true, off), Color("#3f7fbf"))
	assert_eq(AccessibilityPalette.minimap_blip_color(&"building", false, off), Color("#e0645a"))
	assert_eq(AccessibilityPalette.objective_shape(1, off), "")
	assert_almost_eq(AccessibilityPalette.contrast_ratio(Color.BLACK, Color.WHITE), 21.0, 0.1)
	assert_greater(AccessibilityPalette.contrast_ratio(Color.WHITE, Color(0.05, 0.05, 0.08)), 12.0)
	assert_true(AccessibilityPalette.readable_on(Color(0.95, 0.8, 0.2)).get_luminance() < 0.2, "dark text on bright amber")
	assert_true(AccessibilityPalette.readable_on(Color(0.05, 0.08, 0.12)).get_luminance() > 0.8, "light text on dark slate")


func test_team_colors_follow_colorblind_mode() -> void:
	assert_eq(TeamColors.get_team_color(1), TeamColors.PLAYER_COLOR, "off keeps legacy blue")
	assert_eq(TeamColors.get_team_color(2), TeamColors.ENEMY_COLOR, "off keeps legacy red")
	assert_eq(TeamColors.get_team_color(3), TeamColors.NEUTRAL_COLOR, "off team 3 neutral")
	var deutan: int = AccessibilityPalette.MODE_DEUTERANOPIA
	assert_eq(TeamColors.get_team_color_for_mode(1, deutan), AccessibilityPalette.team_color(1, deutan))
	assert_eq(TeamColors.get_team_color_for_mode(2, deutan), AccessibilityPalette.team_color(2, deutan))
	assert_eq(TeamColors.get_team_color_for_mode(3, deutan), AccessibilityPalette.team_color(3, deutan))
	assert_eq(TeamColors.get_team_color_for_mode(0, deutan), TeamColors.NEUTRAL_COLOR)
	GameSettings.set_value(&"colorblind_mode", AccessibilityPalette.MODE_TRITANOPIA)
	assert_eq(TeamColors.get_team_color(2), AccessibilityPalette.team_color(2, AccessibilityPalette.MODE_TRITANOPIA))
	assert_true(TeamColors.get_team_color(2) != TeamColors.ENEMY_COLOR, "active mode swaps team color")
	GameSettings.set_value(&"colorblind_mode", AccessibilityPalette.MODE_OFF)
	assert_eq(TeamColors.get_team_color(2), TeamColors.ENEMY_COLOR)


func test_team_shape_emblem_and_banner_emblem_follow_mode() -> void:
	var deutan: int = AccessibilityPalette.MODE_DEUTERANOPIA
	GameSettings.set_value(&"colorblind_mode", deutan)
	var holder := Node3D.new()
	var root_a := Node3D.new()
	var root_b := Node3D.new()
	holder.add_child(root_a)
	holder.add_child(root_b)
	root_a.add_child(PlaceholderModelFactory.build_model(&"unit.swordsman"))
	root_b.add_child(PlaceholderModelFactory.build_model(&"unit.swordsman"))
	add_root_node(holder)
	var color_a: Color = TeamColors.get_team_color(1)
	var color_b: Color = TeamColors.get_team_color(2)
	TeamColorApplier.apply_to_model(root_a, color_a, 0.65, false, 1.9, 1)
	TeamColorApplier.apply_to_model(root_b, color_b, 0.65, false, 1.9, 2)
	var emblem_a: MeshInstance3D = TeamColorApplier.get_shape_emblem(root_a)
	var emblem_b: MeshInstance3D = TeamColorApplier.get_shape_emblem(root_b)
	assert_not_null(emblem_a, "team 1 emblem exists")
	assert_not_null(emblem_b, "team 2 emblem exists")
	if emblem_a != null and emblem_b != null:
		assert_eq(emblem_a.mesh, AccessibilityCueKit.get_team_shape_mesh("circle"), "team 1 circle emblem")
		assert_eq(emblem_b.mesh, AccessibilityCueKit.get_team_shape_mesh("triangle"), "team 2 triangle emblem")
		assert_true(emblem_a.mesh != emblem_b.mesh, "shape meshes differ")
		var emblem_mat: StandardMaterial3D = emblem_a.material_override as StandardMaterial3D
		assert_true(emblem_mat != null and emblem_mat == AccessibilityCueKit.get_cue_material(emblem_mat.albedo_color, 0.25), "emblem reuses cached material")
		assert_false(emblem_a.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "emblem casts no shadow")
		# Re-applying is idempotent.
		TeamColorApplier.apply_to_model(root_a, color_a, 0.65, false, 1.9, 1)
		assert_eq(TeamColorApplier.get_shape_emblem(root_a), emblem_a, "same emblem instance reused")
	# Buildings swap banner emblem geometry by team shape.
	var building_root := Node3D.new()
	holder.add_child(building_root)
	building_root.add_child(PlaceholderModelFactory.build_model(&"building.barracks"))
	TeamColorApplier.apply_to_model(building_root, color_b, 1.4, true, 2.8, 2)
	var banner: Node3D = TeamColorApplier.get_banner(building_root)
	assert_not_null(banner)
	if banner != null:
		var banner_emblem: MeshInstance3D = banner.get_node_or_null("Emblem") as MeshInstance3D
		assert_not_null(banner_emblem)
		if banner_emblem != null:
			assert_eq(banner_emblem.mesh, AccessibilityCueKit.get_team_shape_mesh("triangle"), "banner emblem uses team shape")
	# Switching back to Off removes emblems and restores the legacy box emblem.
	GameSettings.set_value(&"colorblind_mode", AccessibilityPalette.MODE_OFF)
	TeamColorApplier.apply_to_model(root_a, TeamColors.PLAYER_COLOR, 0.65, false, 1.9, 1)
	TeamColorApplier.apply_to_model(building_root, TeamColors.ENEMY_COLOR, 1.4, true, 2.8, 2)
	assert_null(TeamColorApplier.get_shape_emblem(root_a), "off mode removes emblem")
	if banner != null:
		var off_emblem: MeshInstance3D = banner.get_node_or_null("Emblem") as MeshInstance3D
		assert_true(off_emblem != null and off_emblem.mesh is BoxMesh, "off mode restores banner box emblem")


func test_selection_indicator_off_double_and_dashed_patterns() -> void:
	var deutan: int = AccessibilityPalette.MODE_DEUTERANOPIA
	var ring: MeshInstance3D = SkirmishSelectionIndicator.create(0.6, 0.09, true, 1)
	add_root_node(ring)
	assert_eq(SkirmishSelectionIndicator.get_ring_color(ring), SkirmishSelectionIndicator.RING_COLOR, "off ring gold")
	assert_eq(SkirmishSelectionIndicator.get_ring_pattern(ring), "solid")
	assert_false(SkirmishSelectionIndicator.has_visible_cue_ring(ring), "off mode has no extra ring")
	assert_null(ring.get_node_or_null(SkirmishSelectionIndicator.OUTER_RING_NAME))
	# Friendly cue: gold double ring.
	SkirmishSelectionIndicator.apply_style(ring, 0.6, 0.09, true, 1, deutan)
	assert_eq(SkirmishSelectionIndicator.get_ring_pattern(ring), "double")
	assert_eq(SkirmishSelectionIndicator.get_ring_color(ring), AccessibilityPalette.selection_color(true, deutan))
	assert_true(SkirmishSelectionIndicator.has_visible_cue_ring(ring), "friendly outer ring visible")
	var outer: MeshInstance3D = ring.get_node_or_null(SkirmishSelectionIndicator.OUTER_RING_NAME) as MeshInstance3D
	assert_true(outer != null and outer.visible, "outer ring exists and is visible")
	assert_null(ring.get_node_or_null(SkirmishSelectionIndicator.DASH_RING_NAME), "friendly has no dash ring")
	# Enemy cue: enemy color + dashed ring.
	SkirmishSelectionIndicator.apply_style(ring, 0.6, 0.09, false, 2, deutan)
	assert_eq(SkirmishSelectionIndicator.get_ring_pattern(ring), "dashed")
	assert_eq(SkirmishSelectionIndicator.get_ring_color(ring), AccessibilityPalette.team_color(2, deutan))
	var dash: MeshInstance3D = ring.get_node_or_null(SkirmishSelectionIndicator.DASH_RING_NAME) as MeshInstance3D
	assert_true(dash != null and dash.visible, "enemy dash ring visible")
	assert_false(outer != null and outer.visible, "friendly outer hidden for enemy")
	assert_eq(dash.mesh if dash != null else null, AccessibilityCueKit.get_dash_ring_mesh(), "shared dash ring mesh")
	# Back to Off: single legacy ring, cue children hidden.
	SkirmishSelectionIndicator.apply_style(ring, 0.6, 0.09, false, 2, AccessibilityPalette.MODE_OFF)
	assert_eq(SkirmishSelectionIndicator.get_ring_pattern(ring), "solid")
	assert_eq(SkirmishSelectionIndicator.get_ring_color(ring), SkirmishSelectionIndicator.RING_COLOR)
	assert_false(SkirmishSelectionIndicator.has_visible_cue_ring(ring))


func test_unit_and_building_refresh_world_cues_live() -> void:
	var unit_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.militia")
	var building_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.barracks")
	assert_not_null(unit_def)
	assert_not_null(building_def)
	if unit_def == null or building_def == null:
		return
	var ally := SkirmishUnitEntity.new()
	ally.setup(1, unit_def, 1)
	add_root_node(ally)
	var enemy := SkirmishUnitEntity.new()
	enemy.setup(2, unit_def, 2)
	add_root_node(enemy)
	var keep := BuildingEntity.new()
	keep.setup(3, building_def, 2, true)
	add_root_node(keep)
	await wait_physics_frames(2)
	var ally_view: Node3D = ally.get_visual_root()
	var enemy_view: Node3D = enemy.get_visual_root()
	var keep_view: Node3D = keep.get_visual_root()
	assert_null(TeamColorApplier.get_shape_emblem(ally_view), "off mode has no shape emblem")
	var ally_marker: MeshInstance3D = TeamColorApplier.get_base_marker(ally_view)
	assert_true(ally_marker != null and _rgb(TeamColorApplier.get_mesh_color(ally_marker)) == _rgb(TeamColors.PLAYER_COLOR), "off marker legacy blue")
	# Switch live to deuteranopia: _process refreshes palette, shapes and rings.
	var deutan: int = AccessibilityPalette.MODE_DEUTERANOPIA
	GameSettings.set_value(&"colorblind_mode", deutan)
	ally.set_selected(true)
	enemy.set_selected(true)
	keep.set_selected(true)
	await wait_physics_frames(3)
	var ally_emblem: MeshInstance3D = TeamColorApplier.get_shape_emblem(ally_view)
	var enemy_emblem: MeshInstance3D = TeamColorApplier.get_shape_emblem(enemy_view)
	var keep_emblem: MeshInstance3D = TeamColorApplier.get_shape_emblem(keep_view)
	assert_true(ally_emblem != null and ally_emblem.mesh == AccessibilityCueKit.get_team_shape_mesh("circle"), "ally circle emblem live")
	assert_true(enemy_emblem != null and enemy_emblem.mesh == AccessibilityCueKit.get_team_shape_mesh("triangle"), "enemy triangle emblem live")
	assert_true(keep_emblem != null and keep_emblem.mesh == AccessibilityCueKit.get_team_shape_mesh("triangle"), "enemy building triangle emblem live")
	assert_true(_rgb(TeamColorApplier.get_mesh_color(ally_marker)) == _rgb(AccessibilityPalette.team_color(1, deutan)), "ally marker palette color live")
	var ally_ring: MeshInstance3D = ally.get_node_or_null("SelectionIndicator") as MeshInstance3D
	var enemy_ring: MeshInstance3D = enemy.get_node_or_null("SelectionIndicator") as MeshInstance3D
	var keep_ring: MeshInstance3D = keep.get_node_or_null("SelectionIndicator") as MeshInstance3D
	assert_true(ally_ring != null and SkirmishSelectionIndicator.get_ring_pattern(ally_ring) == "double", "ally double ring")
	assert_true(ally_ring != null and ally_ring.visible, "selected ally ring visible after refresh")
	assert_true(enemy_ring != null and SkirmishSelectionIndicator.get_ring_pattern(enemy_ring) == "dashed", "enemy dashed ring")
	assert_true(enemy_ring != null and SkirmishSelectionIndicator.get_ring_color(enemy_ring) == AccessibilityPalette.team_color(2, deutan))
	assert_true(keep_ring != null and SkirmishSelectionIndicator.get_ring_pattern(keep_ring) == "dashed", "enemy building dashed ring")
	# Back to off live: emblems removed, legacy colors restored.
	GameSettings.set_value(&"colorblind_mode", AccessibilityPalette.MODE_OFF)
	await wait_physics_frames(3)
	assert_null(TeamColorApplier.get_shape_emblem(ally_view), "off live removes emblem")
	assert_true(_rgb(TeamColorApplier.get_mesh_color(ally_marker)) == _rgb(TeamColors.PLAYER_COLOR), "legacy marker color restored")
	assert_true(ally_ring != null and SkirmishSelectionIndicator.get_ring_pattern(ally_ring) == "solid", "ring returns to solid")


func _rgb(color: Color) -> Color:
	return Color(color.r, color.g, color.b, 1.0)


func test_minimap_blips_and_objectives_use_cue_shapes() -> void:
	var deutan: int = AccessibilityPalette.MODE_DEUTERANOPIA
	GameSettings.set_value(&"colorblind_mode", deutan)
	var world := StubWorld.new()
	add_root_node(world)
	var own_unit: StubEntity = _stub(world, 1, 1, &"unit", Vector3(-8, 0, -4))
	_stub(world, 2, 1, &"building", Vector3(-10, 0, -8))
	var enemy_unit: StubEntity = _stub(world, 3, 2, &"unit", Vector3(8, 0, 4))
	_stub(world, 4, 2, &"building", Vector3(10, 0, 8))
	_stub(world, 5, 0, &"resource_node", Vector3(2, 0, 2), &"wood")
	var minimap := SkirmishMinimap.new()
	add_root_node(minimap)
	minimap.set_auto_process(false)
	minimap.configure(world, null)
	minimap.refresh()
	var blips: Array[Dictionary] = minimap.get_last_blips()
	assert_eq(blips.size(), 5, "all stub blips collected")
	var own_unit_blip: Dictionary = _find_blip(blips, &"unit", 1, 1)
	var own_building_blip: Dictionary = _find_blip(blips, &"building", 1, 1)
	var enemy_unit_blip: Dictionary = _find_blip(blips, &"unit", 2, 0)
	var enemy_building_blip: Dictionary = _find_blip(blips, &"building", 2, 0)
	var resource_blip: Dictionary = _find_blip(blips, &"resource", 0, 0)
	assert_eq(String(own_unit_blip.get("cue_shape", "")), "circle")
	assert_true(bool(own_building_blip.get("friendly", false)), "own building friendly")
	assert_eq(String(own_building_blip.get("cue_shape", "")), "square")
	assert_eq(String(enemy_unit_blip.get("cue_shape", "")), "triangle")
	assert_eq(String(enemy_building_blip.get("cue_shape", "")), "cross")
	assert_eq(String(resource_blip.get("cue_shape", "")), "diamond")
	assert_true(bool(own_unit_blip.get("friendly", false)), "own unit friendly")
	assert_false(bool(enemy_unit_blip.get("friendly", true)), "enemy unit not friendly")
	assert_eq(own_unit_blip.get("cue_color", Color.BLACK) as Color, AccessibilityPalette.team_color(1, deutan))
	assert_eq(enemy_unit_blip.get("cue_color", Color.BLACK) as Color, AccessibilityPalette.team_color(2, deutan))
	assert_true((enemy_building_blip.get("cue_color", Color.BLACK) as Color) != AccessibilityPalette.team_color(2, deutan), "enemy building lightened")
	# Off mode restores legacy shapes/colors on the next refresh.
	GameSettings.set_value(&"colorblind_mode", AccessibilityPalette.MODE_OFF)
	minimap.refresh()
	blips = minimap.get_last_blips()
	assert_eq(String(_find_blip(blips, &"unit", 2, 0).get("cue_shape", "")), "circle")
	assert_eq(String(_find_blip(blips, &"building", 2, 0).get("cue_shape", "")), "square")
	assert_eq(_find_blip(blips, &"unit", 1, 1).get("cue_color", Color.BLACK) as Color, Color("#3f7fbf"))
	# Objective markers carry owner shape badge tokens.
	var territory := StubTerritoryWorld.new()
	add_root_node(territory)
	territory.sites = [
		{"site_id": &"a", "position": Vector3.ZERO, "owner_team": 1},
		{"site_id": &"b", "position": Vector3(4, 0, 0), "owner_team": 2},
		{"site_id": &"c", "position": Vector3(-4, 0, 0), "owner_team": 0},
	]
	GameSettings.set_value(&"colorblind_mode", AccessibilityPalette.MODE_PROTANOPIA)
	var markers: Array[Dictionary] = MinimapObjectiveLayer.collect_markers(
		territory, Callable(minimap, "world_to_minimap"), 1
	)
	assert_eq(markers.size(), 3)
	assert_eq(String(markers[0].get("owner_shape", "")), "circle")
	assert_eq(String(markers[1].get("owner_shape", "")), "triangle")
	assert_eq(String(markers[2].get("owner_shape", "")), "circle")
	assert_eq(markers[1].get("owner_color", Color.BLACK) as Color, AccessibilityPalette.team_color(2, AccessibilityPalette.MODE_PROTANOPIA))
	GameSettings.set_value(&"colorblind_mode", AccessibilityPalette.MODE_OFF)
	var off_markers: Array[Dictionary] = MinimapObjectiveLayer.collect_markers(
		territory, Callable(minimap, "world_to_minimap"), 1
	)
	assert_eq(String(off_markers[1].get("owner_shape", "")), "", "off mode has no objective badge")


func _find_blip(blips: Array[Dictionary], kind: StringName, owner_id: int, friendly_flag: int) -> Dictionary:
	for blip: Dictionary in blips:
		if StringName(str(blip.get("kind", &""))) != kind:
			continue
		if int(blip.get("owner", -1)) != owner_id:
			continue
		if friendly_flag == 1 and not bool(blip.get("friendly", false)):
			continue
		if friendly_flag == 0 and bool(blip.get("friendly", false)):
			continue
		return blip
	return {}


func test_build_placer_validity_tint_hatch_and_glyph() -> void:
	var deutan: int = AccessibilityPalette.MODE_DEUTERANOPIA
	GameSettings.set_value(&"colorblind_mode", deutan)
	var placer := SkirmishBuildPlacer.new()
	add_root_node(placer)
	assert_true(placer.begin(&"building.barracks"), "placer begins with registry definition")
	var cue: MeshInstance3D = placer.get_validity_cue()
	assert_not_null(cue, "validity cue node exists")
	if cue != null:
		assert_false(cue.visible, "cue hidden before first preview tint")
		# Invalid cue: palette color, hatch texture, cross glyph.
		placer._apply_tint(false)
		assert_eq(placer.get_validity_cue_kind(), "cross")
		assert_eq(placer.get_validity_cue_glyph(), "✕")
		assert_eq(cue.mesh, AccessibilityCueKit.get_validity_glyph_mesh(false))
		var ghost: Node3D = placer.get_ghost_node()
		var plate: MeshInstance3D = ghost.get_node_or_null(SkirmishBuildPlacer.FOOTPRINT_NODE_NAME) as MeshInstance3D
		assert_not_null(plate, "footprint plate exists")
		var mat: StandardMaterial3D = plate.material_override as StandardMaterial3D if plate != null else null
		assert_not_null(mat)
		if mat != null:
			var invalid_color: Color = AccessibilityPalette.validity_color(false, deutan)
			assert_almost_eq(mat.albedo_color.r, invalid_color.r, 0.001)
			assert_almost_eq(mat.albedo_color.b, invalid_color.b, 0.001)
			assert_almost_eq(mat.albedo_color.a, SkirmishBuildPlacer.VALIDITY_CUE_ALPHA, 0.001)
			assert_eq(mat.albedo_texture, AccessibilityCueKit.get_hatch_texture(), "invalid ghost uses hatch texture")
			assert_true(mat.uv1_triplanar, "invalid ghost projects hatch triplanar")
		var tinted: Color = placer.get_preview_tint_color()
		assert_eq(Color(tinted.r, tinted.g, tinted.b, 1.0), Color(AccessibilityPalette.validity_color(false, deutan).r, AccessibilityPalette.validity_color(false, deutan).g, AccessibilityPalette.validity_color(false, deutan).b, 1.0))
		# Valid cue: green/palette color, no hatch, check glyph.
		placer._apply_tint(true)
		assert_eq(placer.get_validity_cue_kind(), "check")
		assert_eq(placer.get_validity_cue_glyph(), "✓")
		assert_eq(cue.mesh, AccessibilityCueKit.get_validity_glyph_mesh(true))
		if mat != null:
			var valid_color: Color = AccessibilityPalette.validity_color(true, deutan)
			assert_almost_eq(mat.albedo_color.r, valid_color.r, 0.001)
			assert_null(mat.albedo_texture, "valid ghost has no hatch texture")
			assert_false(mat.uv1_triplanar)
		# Off mode keeps the exact legacy tints and hides the glyph.
		GameSettings.set_value(&"colorblind_mode", AccessibilityPalette.MODE_OFF)
		placer._apply_tint(false)
		assert_eq(placer.get_preview_tint_color(), SkirmishBuildPlacer.INVALID_TINT, "off invalid tint unchanged")
		assert_eq(placer.get_validity_cue_kind(), "")
		assert_eq(placer.get_validity_cue_glyph(), "")
		assert_false(cue.visible, "cue hidden in off mode")
		if mat != null:
			assert_null(mat.albedo_texture, "off mode clears hatch texture")
		placer._apply_tint(true)
		assert_eq(placer.get_preview_tint_color(), SkirmishBuildPlacer.VALID_TINT, "off valid tint unchanged")
	# Chain ghost material style helper follows validity without color.
	var chain_mat := StandardMaterial3D.new()
	chain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	placer._style_chain_material(chain_mat, false, true, deutan)
	assert_eq(chain_mat.albedo_texture, AccessibilityCueKit.get_hatch_texture(), "invalid chain material hatched")
	placer._style_chain_material(chain_mat, true, true, deutan)
	assert_null(chain_mat.albedo_texture, "valid chain material solid")
	placer._style_chain_material(chain_mat, false, false, AccessibilityPalette.MODE_OFF)
	assert_eq(chain_mat.albedo_color, SkirmishBuildPlacer.CHAIN_INVALID_TINT, "off chain tint legacy")
	placer.cancel(false)
	assert_null(placer.get_validity_cue(), "cue cleared after cancel")


func test_resource_node_and_owned_sheep_refresh_world_cues_live() -> void:
	var bush := ResourceNodeEntity.new()
	bush.setup(801, &"berry", 40)
	add_root_node(bush)
	var sheep := ResourceNodeEntity.new()
	sheep.setup(802, &"sheep", 6)
	add_root_node(sheep)
	await wait_physics_frames(2)
	sheep.set_owner_player_id(1)
	bush.set_selected(true)
	sheep.set_selected(true)
	await wait_physics_frames(2)
	var sheep_view: Node3D = sheep.get_visual_root()
	var marker: MeshInstance3D = TeamColorApplier.get_base_marker(sheep_view)
	assert_true(marker != null, "owned sheep has owner base marker")
	if marker == null:
		return
	assert_true(bush.get_node_or_null("SelectionIndicator") != null, "resource node has selection ring")
	var bush_ring: MeshInstance3D = bush.get_node_or_null("SelectionIndicator") as MeshInstance3D
	var sheep_ring: MeshInstance3D = sheep.get_node_or_null("SelectionIndicator") as MeshInstance3D
	assert_true(bush_ring != null and SkirmishSelectionIndicator.get_ring_pattern(bush_ring) == "solid", "off mode single ring")
	assert_true(_rgb(TeamColorApplier.get_mesh_color(marker)) == _rgb(TeamColors.PLAYER_COLOR), "off owner tint legacy blue")
	# Live switch to deuteranopia refreshes owned-sheep tint, emblem and ring.
	var deutan: int = AccessibilityPalette.MODE_DEUTERANOPIA
	GameSettings.set_value(&"colorblind_mode", deutan)
	await wait_physics_frames(3)
	sheep_view = sheep.get_visual_root()
	marker = TeamColorApplier.get_base_marker(sheep_view)
	assert_true(marker != null, "rebuilt owned sheep marker exists")
	if marker != null:
		assert_true(_rgb(TeamColorApplier.get_mesh_color(marker)) == _rgb(AccessibilityPalette.team_color(1, deutan)),
			"owned sheep marker follows live colorblind palette")
	var emblem: MeshInstance3D = TeamColorApplier.get_shape_emblem(sheep_view)
	assert_true(emblem != null and emblem.mesh == AccessibilityCueKit.get_team_shape_mesh("circle"),
		"owned sheep live shape emblem")
	assert_true(bush_ring != null and SkirmishSelectionIndicator.get_ring_pattern(bush_ring) == "double",
		"resource selection ring refreshes live to double pattern")
	assert_true(sheep_ring != null and SkirmishSelectionIndicator.get_ring_pattern(sheep_ring) == "double",
		"owned sheep selection ring refreshes live")
	assert_true(bush_ring != null and bush_ring.visible, "selected bush ring stays visible after refresh")
	# Back to off live restores legacy color and solid ring.
	GameSettings.set_value(&"colorblind_mode", AccessibilityPalette.MODE_OFF)
	await wait_physics_frames(3)
	marker = TeamColorApplier.get_base_marker(sheep.get_visual_root())
	assert_true(marker != null and _rgb(TeamColorApplier.get_mesh_color(marker)) == _rgb(TeamColors.PLAYER_COLOR),
		"owned sheep marker restores legacy color")
	assert_true(bush_ring != null and SkirmishSelectionIndicator.get_ring_pattern(bush_ring) == "solid",
		"resource selection ring returns to solid")
