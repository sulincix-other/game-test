extends "res://tests/framework/test_case.gd"
## Pure presentation tests for stance tiles, morale formatting and the refreshed
## Help / Inspect transport, depletion, stance and morale copy.

class StubStanceWorld extends RefCounted:
	func request_set_stance(_player_id: int, _unit_ids: Array[int], _stance: StringName) -> bool:
		return true

	func get_unit_stance(_unit_id: int) -> StringName:
		return CombatStance.AGGRESSIVE


func test_morale_and_stance_formatting() -> void:
	assert_eq(SkirmishHudFormat.format_morale_line(70.0, MoraleRules.STATE_STEADY),
		"Morale 70 / 100 — Steady")
	assert_true(SkirmishHudFormat.format_morale_line(38.0, MoraleRules.STATE_SHAKEN).contains("Shaken"),
		"shaken label shown with penalties")
	assert_true(SkirmishHudFormat.format_morale_line(38.0, MoraleRules.STATE_SHAKEN).contains("−10% damage"))
	assert_eq(SkirmishHudFormat.format_morale_line(14.0, MoraleRules.STATE_ROUTED),
		"Routed — recovering (Morale 14 / 100)  ·  cannot attack")
	assert_true(SkirmishHudFormat.format_morale_line(14.0, &"").begins_with("Routed"),
		"empty state derives routed from the morale value")
	assert_eq(SkirmishHudFormat.format_morale_summary([]), "", "empty summary is blank")
	assert_eq(SkirmishHudFormat.format_morale_summary([MoraleRules.STATE_STEADY, MoraleRules.STATE_STEADY]), "",
		"all steady summary is blank")
	assert_eq(SkirmishHudFormat.format_morale_summary([MoraleRules.STATE_ROUTED, MoraleRules.STATE_STEADY]),
		"1 routed — recovering")
	assert_eq(SkirmishHudFormat.format_morale_summary([MoraleRules.STATE_ROUTED, MoraleRules.STATE_SHAKEN]),
		"1 routed — recovering  ·  1 shaken")
	assert_eq(SkirmishHudFormat.format_morale_summary([MoraleRules.STATE_SHAKEN]), "1 shaken")
	assert_eq(SkirmishHudFormat.format_stance_line(CombatStance.DEFEND, true), "Stance: Defend")
	assert_eq(SkirmishHudFormat.format_stance_line(CombatStance.AGGRESSIVE, false), "",
		"unsupported world hides stance line")
	assert_eq(SkirmishHudFormat.format_stance_line(&"bogus", true), "", "unknown stance ids never render")


func test_stance_tiles_use_real_enum_values_highlight_and_tooltips() -> void:
	var world := StubStanceWorld.new()
	assert_true(SkirmishStanceUi.world_supports_stances(world), "duck-typed stance world detected")
	assert_false(SkirmishStanceUi.world_supports_stances(null), "null world has no stances")
	assert_false(SkirmishStanceUi.world_supports_stances(RefCounted.new()), "missing APIs hide stances")
	var tiles: Array[Dictionary] = SkirmishStanceUi.build_stance_tiles(CombatStance.DEFEND, "V", true)
	assert_eq(tiles.size(), 3, "three real stances")
	var covered: Array[StringName] = []
	for tile: Dictionary in tiles:
		var stance: StringName = (tile.get("meta", {}) as Dictionary).get("stance", &"") as StringName
		covered.append(stance)
		assert_true(CombatStance.is_valid(stance), "tile uses a real CombatStance value: %s" % String(stance))
		assert_eq(str(tile.get("action", "")), "stance")
		assert_eq(str(tile.get("id", "")), "stance:%s" % String(stance))
		var tooltip: String = str(tile.get("tooltip", ""))
		assert_true(tooltip.contains("Press V to cycle stance"), "tooltip names the live cycle key")
		assert_true(tooltip.contains("Auto-retaliates"), "tooltip explains auto-retaliation")
		if stance == CombatStance.DEFEND:
			assert_eq(str(tile.get("state", "")), "selected", "active stance highlighted")
			assert_eq(str(tile.get("badge", "")), "●")
			assert_eq(str(tile.get("icon_key", "")), "stance.defend")
		else:
			assert_eq(str(tile.get("state", "")), "normal")
			assert_eq(str(tile.get("badge", "")), "V", "inactive tile shows cycle hotkey badge")
			assert_eq(str(tile.get("icon_key", "")), str(SkirmishStanceUi.ICON_KEYS[stance]))
	assert_eq(covered, CombatStance.ALL_STANCES, "tiles follow CombatStance.ALL_STANCES order")
	var aggressive_tip: String = SkirmishStanceUi.get_stance_tooltip(CombatStance.AGGRESSIVE, "V")
	assert_true(aggressive_tip.contains("within 8 m"), "aggressive tooltip uses live aggro radius")
	var defend_tip: String = SkirmishStanceUi.get_stance_tooltip(CombatStance.DEFEND, "V")
	assert_true(defend_tip.contains("within 8 m") and defend_tip.contains("up to 6 m"),
		"defend tooltip uses aggro + leash radii")
	var patrol_tip: String = SkirmishStanceUi.get_stance_tooltip(CombatStance.PATROL, "")
	assert_true(patrol_tip.contains("10 m") and not patrol_tip.contains("Press"), "patrol tooltip uses 10 m leash")
	var mixed: Array[Dictionary] = SkirmishStanceUi.build_stance_tiles(&"", "V", true)
	for tile: Dictionary in mixed:
		assert_eq(str(tile.get("state", "")), "normal", "mixed stance highlights nothing")
	assert_eq(SkirmishStanceUi.format_stance_caption(CombatStance.PATROL), "Stance: Patrol")
	assert_true(SkirmishStanceUi.format_stance_caption(&"").contains("Mixed"))


func test_help_and_inspect_copy_cover_transport_depletion_stance_and_morale() -> void:
	var controls: Dictionary = HelpContentBuilder.build_section(&"controls")
	var controls_text: String = _section_text(controls)
	assert_true(controls_text.contains("embark cursor/hint"), "controls note explains transport hover hint")
	assert_true(controls_text.contains("Patrol (loop route)"), "cycle stance description names real stances")
	assert_true(controls_text.contains("Orders tab"), "cycle stance mentions Orders tab tiles")
	var economy: Dictionary = HelpContentBuilder.build_section(&"economy")
	var economy_text: String = _section_text(economy)
	assert_true(economy_text.contains("Troop transports"), "economy help documents transports")
	assert_true(economy_text.contains("cursor and HUD hint show embark"), "transport help names hover hint")
	assert_true(economy_text.contains("Depleted nodes"), "economy help documents depletion retarget")
	assert_true(economy_text.contains("nearest reachable same-kind node"), "depletion retarget rule described")
	assert_true(economy_text.contains("idle-worker button"), "idle notification described")
	var victory: Dictionary = HelpContentBuilder.build_section(&"victory")
	var victory_text: String = _section_text(victory)
	assert_true(victory_text.contains("Stances & morale"), "HUD help documents stance/morale UI")
	assert_true(victory_text.contains("Routed"), "morale UI mentions routed state")
	var transport_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.transport_ship")
	assert_not_null(transport_def)
	if transport_def != null:
		var rows: Array[Dictionary] = InspectTransportInfo.transport_stat_rows(transport_def)
		var landing_detail: String = ""
		for row: Dictionary in rows:
			if str(row.get("label", "")) == "Landing":
				landing_detail = str(row.get("detail", ""))
		assert_true(landing_detail.contains("HUD hint confirm"), "inspect landing row documents cursor/hint")
		assert_true(landing_detail.contains("own Dock or ford"), "inspect landing row lists valid targets")


func _section_text(section: Dictionary) -> String:
	var parts: Array[String] = []
	for card: Variant in section.get("cards", []) as Array:
		if not (card is Dictionary):
			continue
		parts.append(str((card as Dictionary).get("title", "")))
		parts.append(str((card as Dictionary).get("note", "")))
		for row: Variant in (card as Dictionary).get("rows", []) as Array:
			if row is Dictionary:
				parts.append(str((row as Dictionary).get("label", "")))
				parts.append(str((row as Dictionary).get("value", "")))
				parts.append(str((row as Dictionary).get("detail", "")))
	return "\n".join(parts)
