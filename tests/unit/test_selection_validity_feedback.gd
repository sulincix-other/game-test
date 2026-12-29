extends "res://tests/framework/test_case.gd"
## Tests selection indicator metadata and validity feedback tokens.


func test_selection_indicator_friendly_vs_enemy() -> void:
	var friendly_ring := SkirmishSelectionIndicator.create(1.5, 0.08, true, 1, false)
	var enemy_ring := SkirmishSelectionIndicator.create(1.5, 0.08, false, 2, false)
	assert_false(friendly_ring.visible, "Selection ring starts hidden until selected")
	assert_false(enemy_ring.visible, "Enemy selection ring starts hidden until selected")
	assert_true(friendly_ring.get_meta(SkirmishSelectionIndicator.META_FRIENDLY), "Friendly ring marks friendly")
	assert_false(enemy_ring.get_meta(SkirmishSelectionIndicator.META_FRIENDLY), "Enemy ring marks enemy")
	friendly_ring.free()
	enemy_ring.free()


func test_selection_building_emphasis() -> void:
	var building_style := SkirmishSelectionIndicator.get_building_style(
		2.0, true, AccessibilityPalette.MODE_OFF
	)
	assert_true(building_style.has("glow_energy"), "Should have glow energy")
	assert_true(building_style.has("outline_radius"), "Should have outline radius")
	assert_true(building_style.has("marker_count"), "Should have marker count for beacons")
	assert_true(building_style.has("marker_height"), "Should have beacon height")
	assert_true(float(building_style["glow_energy"]) > 1.5, "Building should have strong glow")


func test_selection_validity_cue_tokens() -> void:
	var valid_color: Color = AccessibilityPalette.validity_color(
		true, AccessibilityPalette.MODE_DEUTERANOPIA
	)
	var invalid_color: Color = AccessibilityPalette.validity_color(
		false, AccessibilityPalette.MODE_DEUTERANOPIA
	)
	assert_true(valid_color != invalid_color, "valid and invalid cue colors differ")
	assert_eq(AccessibilityPalette.validity_pattern(true, AccessibilityPalette.MODE_OFF), "solid")
	assert_eq(AccessibilityPalette.validity_pattern(false, AccessibilityPalette.MODE_DEUTERANOPIA), "hatched")
	assert_eq(AccessibilityPalette.validity_glyph(true, AccessibilityPalette.MODE_DEUTERANOPIA), "✓")
	assert_eq(AccessibilityPalette.validity_glyph(false, AccessibilityPalette.MODE_DEUTERANOPIA), "✕")


func test_colorblind_selection_ring_patterns_distinct() -> void:
	for mode: int in [
		AccessibilityPalette.MODE_DEUTERANOPIA,
		AccessibilityPalette.MODE_PROTANOPIA,
		AccessibilityPalette.MODE_TRITANOPIA,
	]:
		assert_true(AccessibilityPalette.cues_enabled(mode), "cues enabled")
		assert_false(
			AccessibilityPalette.selection_pattern(true, mode)
				== AccessibilityPalette.selection_pattern(false, mode),
			"selection patterns differ in colorblind mode %d" % mode
		)


func test_building_selection_ring_radius() -> void:
	var footprint_radius: float = 2.5
	var expected_ring_radius: float = SkirmishSelectionIndicator.building_ring_radius(footprint_radius)
	assert_true(expected_ring_radius - footprint_radius >= 0.1, "building ring adds visible margin")


func test_selection_indicator_metadata_updates_on_style() -> void:
	var indicator: MeshInstance3D = SkirmishSelectionIndicator.create(1.5, 0.08, true, 1, false)
	SkirmishSelectionIndicator.apply_style(
		indicator, 1.6, 0.09, false, 2,
		AccessibilityPalette.MODE_DEUTERANOPIA, false
	)
	assert_almost_eq(
		float(indicator.get_meta(SkirmishSelectionIndicator.META_RADIUS)), 1.6,
		0.0001, "style application updates radius metadata"
	)
	assert_almost_eq(
		float(indicator.get_meta(SkirmishSelectionIndicator.META_THICKNESS)), 0.09,
		0.0001, "style application updates thickness metadata"
	)
	assert_false(
		bool(indicator.get_meta(SkirmishSelectionIndicator.META_FRIENDLY)),
		"style application updates ownership metadata"
	)
	assert_eq(int(indicator.get_meta(SkirmishSelectionIndicator.META_TEAM_ID)), 2, "team metadata")


func test_selection_visibility_on_dark_and_light_surfaces() -> void:
	var friendly_off: Color = AccessibilityPalette.selection_color(
		true, AccessibilityPalette.MODE_OFF
	)
	var dark_ground := Color(0.15, 0.14, 0.12, 1.0)
	var light_ground := Color(0.9, 0.9, 0.85, 1.0)
	assert_true(_color_distance(friendly_off, dark_ground) > 0.35, "gold ring reads on dark ground")
	assert_true(_color_distance(friendly_off, light_ground) > 0.35, "gold ring reads on light ground")
	# Cue modes add non-color geometry instead of relying on the ring alone.
	for mode: int in [AccessibilityPalette.MODE_DEUTERANOPIA, AccessibilityPalette.MODE_HIGH_CONTRAST]:
		assert_eq(AccessibilityPalette.selection_pattern(true, mode), "double", "friendly cue ring")
		assert_eq(AccessibilityPalette.selection_pattern(false, mode), "dashed", "enemy cue ring")


func _color_distance(first: Color, second: Color) -> float:
	var dr: float = first.r - second.r
	var dg: float = first.g - second.g
	var db: float = first.b - second.b
	return sqrt(dr * dr + dg * dg + db * db)


func test_team_base_marker_optional_for_units_and_heroes() -> void:
	var root := Node3D.new()
	var model := Node3D.new()
	root.add_child(model)
	TeamColorApplier.apply_to_model(
		model, Color("#3f7fbf"), 0.6, false, 1.9, 1, 1, false
	)
	assert_null(TeamColorApplier.get_base_marker(model), "units get no team ground ring")
	TeamColorApplier.apply_to_model(
		model, Color("#3f7fbf"), 0.6, false, 1.9, 1, 1, true
	)
	assert_not_null(TeamColorApplier.get_base_marker(model), "default callers keep team marker")
	TeamColorApplier.apply_to_hero(model, Color("#3f7fbf"), 1)
	assert_null(TeamColorApplier.get_base_marker(model), "heroes drop the team ground ring")
	root.free()
