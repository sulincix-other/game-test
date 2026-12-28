extends "res://tests/framework/test_case.gd"
## Unit tests for [InspectCharacterGuide]: data-driven command tiles/actions,
## training sources, counter rankings, counter tips and upgrade paths for units
## and heroes, plus overlay rendering of composed pages with guide sections.

const TURKISH_CHARACTERS: String = "çğıöşüÇĞİÖŞÜ"


func _section(sections: Array[Dictionary], section_id: String) -> Dictionary:
	for section: Dictionary in sections:
		if str(section.get("id", "")) == section_id:
			return section
	return {}


func _section_text(section: Dictionary) -> String:
	return InspectContentBuilder.flatten_page_text({"sections": [section]})


func _all_text(sections: Array[Dictionary]) -> String:
	return InspectContentBuilder.flatten_page_text({"sections": sections})


func _row_value(section: Dictionary, label: String) -> String:
	for raw: Variant in section.get("rows", []) as Array:
		if raw is Dictionary and str((raw as Dictionary).get("label", "")) == label:
			return str((raw as Dictionary).get("value", ""))
	return ""


func _row(section: Dictionary, label: String) -> Dictionary:
	for raw: Variant in section.get("rows", []) as Array:
		if raw is Dictionary and str((raw as Dictionary).get("label", "")) == label:
			return raw as Dictionary
	return {}


func _row_labels(section: Dictionary) -> Array[String]:
	var labels: Array[String] = []
	for raw: Variant in section.get("rows", []) as Array:
		if raw is Dictionary:
			labels.append(str((raw as Dictionary).get("label", "")))
	return labels


func _unit_sections(unit_id: StringName, target: Dictionary = {}) -> Array[Dictionary]:
	return InspectCharacterGuide.build_unit_guide_sections(
		unit_id, SkirmishContentRegistry.get_unit_definition(unit_id), target
	)


func _hero_sections(hero_id: StringName) -> Array[Dictionary]:
	return InspectCharacterGuide.build_hero_guide_sections(
		hero_id, NationHeroCatalog.get_hero_definition(hero_id), {}
	)


func _assert_clean(text: String, context: String) -> void:
	assert_false(text.contains("..."), "%s: no ASCII ellipsis" % context)
	assert_false(text.contains("…"), "%s: no ellipsis character" % context)
	for index: int in range(TURKISH_CHARACTERS.length()):
		assert_false(text.contains(TURKISH_CHARACTERS.substr(index, 1)), "%s: no Turkish characters" % context)


func _assert_valid_sections(sections: Array[Dictionary], context: String) -> void:
	assert_greater(float(sections.size()), 0.0, "%s: sections exist" % context)
	var seen: Dictionary = {}
	for section: Dictionary in sections:
		var section_id: String = str(section.get("id", ""))
		assert_false(section_id.is_empty(), "%s: section id" % context)
		assert_false(seen.has(section_id), "%s: unique section id %s" % [context, section_id])
		seen[section_id] = true
		assert_true(section_id.begins_with("guide_"), "%s: guide section prefix %s" % [context, section_id])
		assert_false(str(section.get("title", "")).strip_edges().is_empty(), "%s: section title" % context)
		assert_true(section.has("note"), "%s: section note key" % context)
		assert_true(section.has("rows"), "%s: section rows key" % context)
		var rows: Array = section.get("rows", []) as Array
		assert_greater(float(rows.size()), 0.0, "%s/%s: rows are not empty" % [context, section_id])
		for raw_row: Variant in rows:
			assert_true(raw_row is Dictionary, "%s/%s: row is a Dictionary" % [context, section_id])
			if not (raw_row is Dictionary):
				continue
			var row: Dictionary = raw_row as Dictionary
			assert_false(str(row.get("label", "")).strip_edges().is_empty(), "%s/%s: row label" % [context, section_id])
			assert_false(str(row.get("value", "")).strip_edges().is_empty(), "%s/%s: row value for %s" % [context, section_id, str(row.get("label", ""))])
			assert_true(row.has("detail") and row.has("cost") and row.get("value", null) is String, "%s/%s: row shape" % [context, section_id])
			assert_true(row.get("cost", {}) is Dictionary, "%s/%s: row cost dictionary" % [context, section_id])
		if section.has("chips"):
			var chips: Array = section.get("chips", []) as Array
			assert_greater(float(chips.size()), 0.0, "%s/%s: chips non-empty when present" % [context, section_id])
			for raw_chip: Variant in chips:
				assert_false(str(raw_chip).strip_edges().is_empty(), "%s/%s: chip text" % [context, section_id])


func test_worker_guide_lists_build_tiles_gather_specializations_counters_and_upgrades() -> void:
	var sections: Array[Dictionary] = _unit_sections(&"unit.worker", {"cost_override": {&"wood": 15, &"food": 35}})
	assert_eq(sections.size(), 5, "unit guide has five sections")
	var actions: Dictionary = _section(sections, InspectCharacterGuide.SECTION_ACTIONS)
	assert_eq(actions.get("title", ""), "COMMAND TILES & ACTIONS", "actions title")
	var action_text: String = _section_text(actions)
	for expected: String in [
		"Worker tabs", "Build · Worker", "Gather: wood", "Gather: stone & gold", "Gather: food",
		"Work Field", "Carry sheep", "Help build", "Specialize tiles", "Drill tiles",
	]:
		assert_true(action_text.contains(expected), "worker actions mention %s" % expected)
	for building_name: String in ["Town Center", "Barracks", "Archery Range", "Dock", "Walls", "Watchtower", "Blacksmith"]:
		if building_name == "Walls":
			continue
		assert_true(_row_labels(actions).has(building_name) or action_text.contains(building_name), "worker build tile lists %s" % building_name)
	assert_true(_row(actions, "Barracks").get("value", "").contains("Build tile"), "Barracks row is a build tile")
	assert_true(_row(actions, "Barracks").get("value", "").contains("80 wood"), "Barracks build tile shows live cost")
	assert_true(_row(actions, "Barracks").get("detail", "").contains("Requires Town Center"), "Barracks build tile resolves prerequisite name")
	assert_true(_row(actions, "Dock").get("cost", {}) is Dictionary and (_row(actions, "Dock").get("cost", {}) as Dictionary).has(&"wood"), "build tile carries cost dictionary")
	var chips: Array = actions.get("chips", []) as Array
	assert_true(chips.has("Barracks") and chips.has("Farm") and chips.has("Specialize"), "worker actions expose tile chips")
	for spec_name: String in ["Farmer", "Miner", "Builder", "Lumberjack", "Fisherman", "Trader", "Scholar"]:
		assert_true(action_text.contains(spec_name), "worker specialization listed in actions: %s" % spec_name)
	var training: Dictionary = _section(sections, InspectCharacterGuide.SECTION_TRAINING)
	assert_eq(_row_value(training, "Cost"), "15 wood, 35 food", "worker training uses effective nation mix")
	assert_eq(_row_value(training, "Trained at"), "Town Center", "worker train host")
	assert_true(_section_text(training).contains("Host: Town Center"), "worker host building row")
	var counters: Dictionary = _section(sections, InspectCharacterGuide.SECTION_COUNTERS)
	assert_true(_section_text(counters).contains("Armor profile"), "worker counter section has armor profile")
	assert_greater(float((counters.get("rows", []) as Array).size()), 3.0, "worker counter rows exist")
	var tips: Dictionary = _section(sections, InspectCharacterGuide.SECTION_COUNTER_TIPS)
	assert_true(_section_text(tips).contains("Raid with cavalry"), "worker counter tips suggest cavalry raids")
	assert_true(_section_text(tips).contains("Stone walls and gates block this unit"), "worker tips explain walls")
	var upgrades: Dictionary = _section(sections, InspectCharacterGuide.SECTION_UPGRADES)
	var upgrade_text: String = _section_text(upgrades)
	for expected in ["Agriculture", "Toolmaking", "Farmer", "Miner", "Builder", "Lumberjack", "Fisherman", "Trader", "Scholar", "+60% wood", "-20% other gathering", "25 gold", "5 wood, 5 stone, 15 gold"]:
		assert_true(upgrade_text.contains(expected), "worker upgrades mention %s" % expected)
	assert_true(_row(upgrades, "Toolmaking").get("detail", "").contains("Resource Camp"), "Toolmaking host resolved")
	assert_true(_row(upgrades, "Toolmaking").get("detail", "").contains("Agriculture"), "Toolmaking prerequisite resolved")
	_assert_clean(_all_text(sections), "worker guide")


func test_spearman_guide_lists_cavalry_bonus_ranged_counters_and_upgrade_techs() -> void:
	var sections: Array[Dictionary] = _unit_sections(&"unit.spearman")
	var actions: Dictionary = _section(sections, InspectCharacterGuide.SECTION_ACTIONS)
	assert_true(_section_text(actions).contains("Cavalry ×1.5"), "spearman bonus targets list cavalry ×1.5")
	assert_true(_section_text(actions).contains("Preferred formation"), "spearman lists preferred formation")
	var counters: Dictionary = _section(sections, InspectCharacterGuide.SECTION_COUNTERS)
	var counter_text: String = _section_text(counters)
	for expected: String in ["Light armor", "Light Infantry", "Marksman", "Longbowman", "Archer", "Skirmisher", "Crossbowman", "×1.35"]:
		assert_true(counter_text.contains(expected), "spearman counters mention %s" % expected)
	var strong_row: Dictionary = _row(counters, "Marksman")
	assert_eq(strong_row.get("tone", ""), "positive", "strong counter row carries positive tone")
	assert_true(str(strong_row.get("detail", "")).contains("tag bonus ×1.35"), "counter row shows tag bonus breakdown")
	assert_true(str(strong_row.get("detail", "")).contains("Train at Elite Archery Range"), "counter row names training building tier")
	var tips: Dictionary = _section(sections, InspectCharacterGuide.SECTION_COUNTER_TIPS)
	var tips_text: String = _section_text(tips)
	assert_true(tips_text.contains("Strong against"), "counter tips list strong-against row")
	assert_true(tips_text.contains("Cavalry ×1.5"), "spearman strong-against shows cavalry bonus")
	assert_true(tips_text.contains("Convertible by an enemy Priest"), "spearman conversion threat computed")
	assert_true(tips_text.contains("Stone walls and gates block this unit"), "non-siege unit blocked by stone walls")
	var upgrades: Dictionary = _section(sections, InspectCharacterGuide.SECTION_UPGRADES)
	var upgrade_text: String = _section_text(upgrades)
	for expected in [
		"Bronze Weapons", "Iron Weapons", "Scale Armor", "Veteran Arms", "Arms Mastery", "Imperial Guard",
		"Castle Age", "Imperial Age", "Melee damage", "Unit health", "Barracks", "Blacksmith",
	]:
		assert_true(upgrade_text.contains(expected), "spearman upgrades mention %s" % expected)
	assert_true(_row(upgrades, "Bronze Weapons").get("detail", "").contains("Blacksmith"), "Bronze Weapons host resolved")
	assert_true(_row(upgrades, "Bronze Weapons").get("detail", "").contains("25 gold, 60 food"), "Bronze Weapons cost resolved")
	assert_true(_row(upgrades, "Bronze Weapons").get("detail", "").contains("18 s"), "Bronze Weapons time resolved")
	assert_true(_row(upgrades, "Arms Mastery").get("detail", "").contains("Chain Mail"), "Arms Mastery prerequisite resolved")
	assert_true(_row(upgrades, "Arms Mastery").get("detail", "").contains("Toolmaking"), "Arms Mastery second prerequisite resolved")
	assert_true(_row(upgrades, "Arms Mastery").get("detail", "").contains("Barracks"), "Arms Mastery host resolved")
	var training: Dictionary = _section(sections, InspectCharacterGuide.SECTION_TRAINING)
	assert_eq(_row_value(training, "Trained at"), "Barracks, Veteran Barracks, Elite Barracks", "spearman train host lists base and upgraded tiers")
	assert_true(_row_value(training, "Age & nation").contains("Outpost Age"), "spearman unlock age")
	_assert_clean(_all_text(sections), "spearman guide")


func test_knight_catapult_crossbowman_and_transport_ship_guides() -> void:
	var knight_sections: Array[Dictionary] = _unit_sections(&"unit.knight")
	var knight_counters: Dictionary = _section(knight_sections, InspectCharacterGuide.SECTION_COUNTERS)
	var knight_counter_text: String = _section_text(knight_counters)
	for expected: String in ["Spearman", "Pikeman", "Halberdier", "×1.5", "×1.45", "×1.35"]:
		assert_true(knight_counter_text.contains(expected), "knight counters mention %s" % expected)
	var knight_training: Dictionary = _section(knight_sections, InspectCharacterGuide.SECTION_TRAINING)
	assert_eq(_row_value(knight_training, "Trained at"), "Command Post", "knight trained at Command Post")
	assert_true(_section_text(knight_training).contains("Requires Barracks, Blacksmith"), "knight host prerequisites resolved")
	assert_true(_section_text(knight_training).contains("Castle Age"), "knight host age resolved")
	var catapult_sections: Array[Dictionary] = _unit_sections(&"unit.catapult")
	var catapult_counters: Dictionary = _section(catapult_sections, InspectCharacterGuide.SECTION_COUNTERS)
	assert_true(_section_text(catapult_counters).contains("Cavalry"), "catapult counter list includes cavalry")
	assert_true(_section_text(catapult_counters).contains("tag bonus ×1.25"), "catapult counter shows siege tag bonus")
	var catapult_tips: Dictionary = _section(catapult_sections, InspectCharacterGuide.SECTION_COUNTER_TIPS)
	assert_true(_section_text(catapult_tips).contains("This unit can damage stone walls and gates"), "siege unit can break walls")
	var catapult_upgrades: Dictionary = _section(catapult_sections, InspectCharacterGuide.SECTION_UPGRADES)
	var catapult_upgrade_text: String = _section_text(catapult_upgrades)
	assert_true(catapult_upgrade_text.contains("Scale Armor"), "catapult upgrades list health technology")
	assert_false(catapult_upgrade_text.contains("Melee damage"), "siege units are not advertised melee damage tech")
	assert_true(catapult_upgrade_text.contains("Castle Age"), "catapult age perk listed")
	var crossbow_sections: Array[Dictionary] = _unit_sections(&"unit.crossbowman")
	assert_true(_section_text(_section(crossbow_sections, InspectCharacterGuide.SECTION_ACTIONS)).contains("Armored Infantry ×1.8"), "crossbowman bonus targets")
	var crossbow_counters: Dictionary = _section(crossbow_sections, InspectCharacterGuide.SECTION_COUNTERS)
	assert_true(_section_text(crossbow_counters).contains("Cavalry"), "crossbowman countered by cavalry")
	var transport_sections: Array[Dictionary] = _unit_sections(&"unit.transport_ship")
	var transport_actions: Dictionary = _section(transport_sections, InspectCharacterGuide.SECTION_ACTIONS)
	var transport_text: String = _section_text(transport_actions)
	assert_true(transport_text.contains("5 land units"), "transport ship authored base capacity")
	assert_true(transport_text.contains("heroes, siege weapons and ships cannot") or transport_text.contains("heroes, siege weapons and ships cannot board"), "transport cargo exclusion text")
	var transport_counters: Dictionary = _section(transport_sections, InspectCharacterGuide.SECTION_COUNTERS)
	assert_true(_section_text(transport_counters).contains("Ram Ship"), "transport countered by Ram Ship")
	assert_true(_section_text(transport_counters).contains("×1.5"), "ram ship naval bonus shown")
	var transport_upgrades: Dictionary = _section(transport_sections, InspectCharacterGuide.SECTION_UPGRADES)
	var transport_upgrade_text: String = _section_text(transport_upgrades)
	assert_true(transport_upgrade_text.contains("Reinforced Transports"), "transport upgrade tech 1 listed")
	assert_true(transport_upgrade_text.contains("Armored Transports"), "transport upgrade tech 2 listed")
	assert_true(transport_upgrade_text.contains("Transport capacity +3 slots"), "transport +3 bonus shown")
	assert_true(transport_upgrade_text.contains("Transport capacity +4 slots"), "transport +4 bonus shown")
	assert_true(transport_upgrade_text.contains("Dock"), "transport upgrade host resolved")
	assert_true(transport_upgrade_text.contains("Requires Reinforced Transports"), "transport upgrade chain resolved")
	_assert_clean(_all_text(transport_sections), "transport guide")


func test_priest_conversion_rows_and_hero_guide_sections() -> void:
	var priest_sections: Array[Dictionary] = _unit_sections(&"unit.priest")
	var priest_actions: Dictionary = _section(priest_sections, InspectCharacterGuide.SECTION_ACTIONS)
	assert_true(_section_text(priest_actions).contains("Convert"), "priest actions list convert")
	assert_true(_section_text(priest_actions).contains("7 m range"), "priest conversion range")
	assert_true(_section_text(priest_actions).contains("2.5 s channel"), "priest conversion channel")
	var priest_tips: Dictionary = _section(priest_sections, InspectCharacterGuide.SECTION_COUNTER_TIPS)
	assert_true(_section_text(priest_tips).contains("Priest threat"), "priest counter tips explain conversion threat")
	var worker_tips: Dictionary = _section(_unit_sections(&"unit.worker"), InspectCharacterGuide.SECTION_COUNTER_TIPS)
	assert_true(_section_text(worker_tips).contains("Immune to Priest conversion"), "workers immune to conversion")

	for hero_id: StringName in [&"hero.aurelith_dawnmarshal", &"hero.ironvale_warden", &"hero.thornwood_huntmaster", &"hero.knight"]:
		var sections: Array[Dictionary] = _hero_sections(hero_id)
		var context: String = String(hero_id)
		assert_eq(sections.size(), 4, "%s: hero guide has four sections" % context)
		_assert_valid_sections(sections, context)
		var actions: Dictionary = _section(sections, InspectCharacterGuide.SECTION_ACTIONS)
		var action_text: String = _section_text(actions)
		for expected: String in ["Warhorse", "Mend Allies", "Call Retinue", "Hero mode", "Recall tile", "RTS orders", "Command aura"]:
			assert_true(action_text.contains(expected), "%s: hero actions mention %s" % [context, expected])
		assert_true(_section_text(actions).contains("+45% move speed while mounted"), "%s: mount speed bonus" % context)
		var counters: Dictionary = _section(sections, InspectCharacterGuide.SECTION_COUNTERS)
		assert_true(_section_text(counters).contains("Armor profile"), "%s: hero counter section" % context)
		var tips: Dictionary = _section(sections, InspectCharacterGuide.SECTION_COUNTER_TIPS)
		var tips_text: String = _section_text(tips)
		for expected: String in ["Weak to", "Focus fire", "Walls & chokepoints", "Death cost", "150 gold, 100 food", "Defensive towers"]:
			assert_true(tips_text.contains(expected), "%s: hero counter tips mention %s" % [context, expected])
		var upgrades: Dictionary = _section(sections, InspectCharacterGuide.SECTION_UPGRADES)
		assert_eq(upgrades.get("title", ""), "HOW TO UPGRADE & IMPROVE", "%s: hero upgrade heading matches unit heading" % context)
		var upgrade_text: String = _section_text(upgrades)
		for expected: String in ["Level & skills", "Relic:", "Command aura", "Army technologies", "Recall", "Ancient Crown"]:
			assert_true(upgrade_text.contains(expected), "%s: hero upgrades mention %s" % [context, expected])
		_assert_clean(_all_text(sections), "%s hero guide" % context)
	var dawn: Array[Dictionary] = _hero_sections(&"hero.aurelith_dawnmarshal")
	assert_true(_section_text(_section(dawn, InspectCharacterGuide.SECTION_ACTIONS)).contains("Dawn Benediction"), "nation hero skill listed")
	assert_true(_section_text(_section(dawn, InspectCharacterGuide.SECTION_UPGRADES)).contains("Sunstone"), "starting relic row marked with bonus")
	var knight_hero: Array[Dictionary] = _hero_sections(&"hero.ironvale_warden")
	assert_true(_section_text(_section(knight_hero, InspectCharacterGuide.SECTION_ACTIONS)).contains("Iron Oath"), "Ironvale nation skill listed")
	var knight_tips: Dictionary = _section(knight_hero, InspectCharacterGuide.SECTION_COUNTER_TIPS)
	assert_true(_section_text(knight_tips).contains("Blunt"), "heavy hero armor tips mention blunt damage")


func test_all_units_and_heroes_build_valid_deterministic_guide_sections() -> void:
	var unit_count: int = 0
	for raw_id: Variant in SkirmishContentRegistry.get_unit_definitions().keys():
		var unit_id: StringName = raw_id as StringName
		var definition: UnitDefinition = SkirmishContentRegistry.get_unit_definition(unit_id)
		var first: Array[Dictionary] = InspectCharacterGuide.build_unit_guide_sections(unit_id, definition, {})
		var second: Array[Dictionary] = InspectCharacterGuide.build_unit_guide_sections(unit_id, definition, {})
		assert_eq(first, second, "%s: guide sections are deterministic" % String(unit_id))
		assert_eq(first.size(), 5, "%s: five guide sections" % String(unit_id))
		_assert_valid_sections(first, String(unit_id))
		_assert_clean(_all_text(first), String(unit_id))
		unit_count += 1
	assert_true(unit_count >= 68, "all registered units covered (%d)" % unit_count)
	var hero_count: int = 0
	for raw_hero_id: Variant in NationHeroCatalog.get_hero_ids():
		var hero_id: StringName = raw_hero_id as StringName
		var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(hero_id)
		var first: Array[Dictionary] = InspectCharacterGuide.build_hero_guide_sections(hero_id, hero, {})
		var second: Array[Dictionary] = InspectCharacterGuide.build_hero_guide_sections(hero_id, hero, {})
		assert_eq(first, second, "%s: hero guide deterministic" % String(hero_id))
		assert_eq(first.size(), 4, "%s: four hero guide sections" % String(hero_id))
		_assert_valid_sections(first, String(hero_id))
		_assert_clean(_all_text(first), String(hero_id))
		hero_count += 1
	assert_eq(hero_count, 7, "all seven heroes covered")
	# Defensive: null definitions return empty lists instead of crashing.
	assert_eq(InspectCharacterGuide.build_unit_guide_sections(&"unit.missing", null, {}).size(), 0, "missing unit definition yields empty guide")
	assert_eq(InspectCharacterGuide.build_hero_guide_sections(&"hero.missing", null, {}).size(), 0, "missing hero definition yields empty guide")


func test_builder_pages_include_guide_sections_without_duplicate_ids() -> void:
	var worker_page: Dictionary = InspectContentBuilder.build({"kind": &"unit", "id": &"unit.worker"})
	var worker_sections: Array = worker_page.get("sections", []) as Array
	var worker_ids: Array[String] = []
	for raw: Variant in worker_sections:
		if raw is Dictionary:
			worker_ids.append(str((raw as Dictionary).get("id", "")))
	for expected: String in ["guide_actions", "guide_training", "guide_counters", "guide_counter_tips", "guide_upgrades"]:
		assert_true(worker_ids.has(expected), "builder worker page includes %s" % expected)
	assert_eq(worker_ids.count("guide_actions"), 1, "worker guide action section appears once")
	var worker_text: String = InspectContentBuilder.flatten_page_text(worker_page)
	assert_true(worker_text.contains("COMMAND TILES & ACTIONS"), "worker page renders guide actions heading")
	assert_true(worker_text.contains("HOW TO COUNTER IT"), "worker page renders counter heading")
	var hero_page: Dictionary = InspectContentBuilder.build({"kind": &"hero", "id": &"hero.aurelith_dawnmarshal"})
	var hero_sections: Array = hero_page.get("sections", []) as Array
	var hero_ids: Array[String] = []
	for raw: Variant in hero_sections:
		if raw is Dictionary:
			hero_ids.append(str((raw as Dictionary).get("id", "")))
	for expected: String in ["progression", "relics", "guide_actions", "guide_counters", "guide_counter_tips", "guide_upgrades"]:
		assert_true(hero_ids.has(expected), "builder hero page includes %s" % expected)
	assert_eq(hero_ids.count("guide_upgrades"), 1, "hero guide upgrades appear once")
	var upgrade_titles: int = 0
	for raw: Variant in hero_sections:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == "guide_upgrades":
			assert_eq(str((raw as Dictionary).get("title", "")), "HOW TO UPGRADE & IMPROVE", "hero upgrade heading")
			upgrade_titles += 1
	assert_eq(upgrade_titles, 1, "single hero upgrade section")
	_assert_clean(InspectContentBuilder.flatten_page_text(hero_page), "hero inspect page")


func test_overlay_renders_guide_chips_tone_rows_and_scrolls_at_1280x720() -> void:
	var page: Dictionary = InspectContentBuilder.build({"kind": &"unit", "id": &"unit.worker"})
	var overlay := InspectOverlay.new()
	add_root_node(overlay)
	var window: Window = get_scene_tree().root
	var previous_size: Vector2i = window.size
	var previous_scale: Vector2i = window.content_scale_size
	window.size = Vector2i(1280, 720)
	window.content_scale_size = Vector2i(1280, 720)
	await get_scene_tree().process_frame
	overlay.open(page)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var titles: Array[String] = overlay.get_section_titles()
	for expected: String in ["COMMAND TILES & ACTIONS", "HOW TO COUNTER IT", "COUNTER PLAY & DEFENCE", "HOW TO UPGRADE & IMPROVE"]:
		assert_true(titles.has(expected), "overlay renders section title %s" % expected)
	var rendered: Array[String] = overlay.get_rendered_texts()
	assert_true(rendered.has("Barracks"), "overlay renders building chip label")
	assert_true(rendered.has("Specialize"), "overlay renders worker action chip")
	assert_true(rendered.has("Raid with cavalry"), "overlay renders tinted counter-tip row")
	var scroll: ScrollContainer = overlay.get_scroll()
	assert_greater(scroll.get_v_scroll_bar().max_value, scroll.size.y, "long worker guide page scrolls vertically")
	var viewport_size: Vector2 = overlay.get_viewport().get_visible_rect().size
	var panel_rect: Rect2 = overlay.get_panel_rect()
	assert_true(Rect2(Vector2.ZERO, viewport_size).grow(1.0).encloses(panel_rect), "panel fits 1280x720 viewport without overflow")
	for control: Control in overlay.get_section_cards():
		assert_less_equal(control.size.x, scroll.size.x + 1.0, "section card fits scroll width without horizontal overflow")
	var chips_found: bool = false
	for text: String in rendered:
		if text == "Barracks":
			chips_found = true
	assert_true(chips_found, "chip label rendered")
	overlay.close()
	assert_false(overlay.is_open(), "overlay closes")
	window.size = previous_size
	window.content_scale_size = previous_scale
	await get_scene_tree().process_frame
