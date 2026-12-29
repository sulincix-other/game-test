extends "res://tests/framework/test_case.gd"
## Audits selection-ring color and non-color cues across colorblind modes.
## The palette contract is Okabe-Ito-like cues (distinct colors, shapes,
## patterns and glyphs) rather than one luminance threshold for every surface.


func test_selection_ring_color_cues_per_mode() -> void:
	for mode: int in _all_modes():
		var friendly: Color = AccessibilityPalette.selection_color(true, mode)
		var enemy: Color = AccessibilityPalette.selection_color(false, mode)
		assert_true(friendly != Color(0, 0, 0, 0), "friendly selection color exists at mode %d" % mode)
		assert_true(enemy != Color(0, 0, 0, 0), "enemy selection color exists at mode %d" % mode)
		if mode == AccessibilityPalette.MODE_OFF:
			assert_eq(friendly, AccessibilityPalette.SELECTION_OFF_COLOR, "off mode keeps legacy gold")
			assert_eq(enemy, AccessibilityPalette.SELECTION_OFF_COLOR, "off mode keeps legacy gold for enemy")
		elif mode == AccessibilityPalette.MODE_HIGH_CONTRAST:
			assert_true(friendly != enemy, "high contrast distinguishes friendly/enemy rings")
		else:
			assert_true(friendly != enemy, "cue mode %d distinguishes friendly/enemy" % mode)
			assert_eq(enemy, AccessibilityPalette.team_color(2, mode), "enemy ring uses enemy team color")


func test_selection_ring_non_color_cues_enabled() -> void:
	for mode: int in _all_modes():
		var cues: bool = AccessibilityPalette.cues_enabled(mode)
		assert_eq(cues, mode != AccessibilityPalette.MODE_OFF, "cues enabled iff mode is not OFF")
		if not cues:
			assert_eq(AccessibilityPalette.selection_pattern(true, mode), "solid", "off friendly pattern")
			assert_eq(AccessibilityPalette.selection_pattern(false, mode), "solid", "off enemy pattern")
			assert_eq(AccessibilityPalette.selection_ring_count(true, mode), 1, "off single ring")
			continue
		assert_eq(AccessibilityPalette.selection_pattern(true, mode), "double", "friendly double ring")
		assert_eq(AccessibilityPalette.selection_pattern(false, mode), "dashed", "enemy dashed ring")
		assert_true(
			AccessibilityPalette.selection_pattern(true, mode) != AccessibilityPalette.selection_pattern(false, mode),
			"non-color patterns differ in mode %d" % mode
		)
		assert_eq(AccessibilityPalette.selection_ring_count(true, mode), 2, "friendly draws two rings")
		assert_eq(AccessibilityPalette.selection_ring_count(false, mode), 1, "enemy draws one ring")


func test_selection_ring_off_mode_simplicity() -> void:
	assert_false(
		AccessibilityPalette.cues_enabled(AccessibilityPalette.MODE_OFF),
		"Cues should be OFF in MODE_OFF"
	)


func test_building_selection_style() -> void:
	for mode: int in _all_modes():
		var style: Dictionary = SkirmishSelectionIndicator.get_building_style(2.0, true, mode)
		assert_true(float(style["glow_energy"]) > 1.5, "building glow is stronger than unit selection")
		assert_eq(int(style["marker_count"]), SkirmishSelectionIndicator.BUILDING_BEACON_COUNT, "beacon count")
		assert_true(float(style["outline_radius"]) > float(style["ring_radius"]), "outline sits outside ring")


func test_colorblind_palette_shapes_are_distinct() -> void:
	var seen_shapes: Dictionary = {}
	for team_id: int in range(1, 5):
		var shape: String = AccessibilityPalette.team_shape(team_id)
		assert_false(shape.is_empty(), "team %d has a shape" % team_id)
		seen_shapes[shape] = true
		assert_eq(AccessibilityPalette.team_glyph(team_id, AccessibilityPalette.MODE_OFF), "", "glyph hidden OFF")
		assert_false(
			AccessibilityPalette.team_glyph(team_id, AccessibilityPalette.MODE_DEUTERANOPIA).is_empty(),
			"glyph shown in cue modes"
		)
	assert_eq(seen_shapes.size(), 4, "all four team shapes are unique")


func test_validity_cues_have_color_and_pattern() -> void:
	for mode: int in _all_modes():
		var valid_color: Color = AccessibilityPalette.validity_color(true, mode)
		var invalid_color: Color = AccessibilityPalette.validity_color(false, mode)
		assert_true(valid_color != invalid_color, "valid/invalid colors differ in mode %d" % mode)
		assert_eq(AccessibilityPalette.validity_pattern(true, mode), "solid", "valid pattern is solid")
		if mode == AccessibilityPalette.MODE_OFF:
			assert_eq(AccessibilityPalette.validity_pattern(false, mode), "solid", "off invalid is solid")
			assert_eq(AccessibilityPalette.validity_glyph(true, mode), "", "off has no glyph")
		else:
			assert_eq(AccessibilityPalette.validity_pattern(false, mode), "hatched", "cue invalid is hatched")
			assert_eq(AccessibilityPalette.validity_glyph(true, mode), "✓", "valid glyph")
			assert_eq(AccessibilityPalette.validity_glyph(false, mode), "✕", "invalid glyph")


func test_colorblind_mode_palettes_are_isolated() -> void:
	var deuteranopia: Color = AccessibilityPalette.team_color(1, AccessibilityPalette.MODE_DEUTERANOPIA)
	var protanopia: Color = AccessibilityPalette.team_color(1, AccessibilityPalette.MODE_PROTANOPIA)
	var tritanopia: Color = AccessibilityPalette.team_color(1, AccessibilityPalette.MODE_TRITANOPIA)
	var high_contrast: Color = AccessibilityPalette.team_color(1, AccessibilityPalette.MODE_HIGH_CONTRAST)
	assert_true(deuteranopia != protanopia, "deuteranopia and protanopia palettes differ")
	assert_true(deuteranopia != tritanopia, "deuteranopia and tritanopia palettes differ")
	assert_true(high_contrast != deuteranopia, "high contrast palette differs")
	for mode: int in _all_modes():
		assert_eq(
			AccessibilityPalette.team_color(1, mode),
			AccessibilityPalette.team_color(1, mode),
			"team color lookup is deterministic for mode %d" % mode
		)


func _all_modes() -> Array[int]:
	return [
		AccessibilityPalette.MODE_OFF,
		AccessibilityPalette.MODE_DEUTERANOPIA,
		AccessibilityPalette.MODE_PROTANOPIA,
		AccessibilityPalette.MODE_TRITANOPIA,
		AccessibilityPalette.MODE_HIGH_CONTRAST,
	]
