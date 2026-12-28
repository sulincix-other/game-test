extends "res://tests/framework/test_case.gd"
## Unit tests for [InspectContentBuilder]: data-driven full-screen inspect pages
## for units, heroes, buildings, technologies, ages, abilities, recalls, worker
## specializations and fallbacks. Every number is sourced from live authored
## definitions/registries; worker cost strips honour the wood/food-only nation
## mix; copy stays English with no ellipsis or Turkish characters.

const TURKISH_CHARACTERS: String = "çğıöşüÇĞİÖŞÜ"


func _find_section(page: Dictionary, section_id: String) -> Dictionary:
	for raw: Variant in page.get("sections", []) as Array:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == section_id:
			return raw as Dictionary
	return {}


func _find_row(page: Dictionary, label: String, section_id: String = "") -> Dictionary:
	var sections: Array = []
	if section_id.is_empty():
		sections = page.get("sections", []) as Array
	else:
		var section: Dictionary = _find_section(page, section_id)
		if section.is_empty():
			return {}
		sections = [section]
	for raw_section: Variant in sections:
		if not (raw_section is Dictionary):
			continue
		for raw_row: Variant in (raw_section as Dictionary).get("rows", []) as Array:
			if raw_row is Dictionary and str((raw_row as Dictionary).get("label", "")) == label:
				return raw_row as Dictionary
	return {}


func _row_value(page: Dictionary, label: String, section_id: String = "") -> String:
	return str(_find_row(page, label, section_id).get("value", ""))


func _section_text(page: Dictionary, section_id: String) -> String:
	var section: Dictionary = _find_section(page, section_id)
	return InspectContentBuilder.flatten_page_text({"sections": [section]})


func _contains_turkish(text: String) -> bool:
	for index: int in range(TURKISH_CHARACTERS.length()):
		if text.contains(TURKISH_CHARACTERS.substr(index, 1)):
			return true
	return false


func _assert_clean_copy(text: String, context: String) -> void:
	assert_false(text.contains("..."), "%s: no ASCII ellipsis" % context)
	assert_false(text.contains("…"), "%s: no ellipsis character" % context)
	assert_false(_contains_turkish(text), "%s: no Turkish characters" % context)


func _worker_mix_cost(page: Dictionary) -> Dictionary:
	return _find_row(page, "Cost", "training").get("cost", {}) as Dictionary


func test_worker_page_shows_nation_wood_food_mix_and_worker_stats() -> void:
	assert_eq(InspectContentFormat.format_cost({&"wood": 15, &"food": 35}), "15 wood, 35 food", "mixed wood/food format")
	assert_eq(InspectContentFormat.format_cost({&"food": 50}), "50 food", "pure food format")
	assert_eq(InspectContentFormat.format_cost({&"wood": 50}), "50 wood", "pure wood format")
	assert_eq(
		InspectContentFormat.format_cost({&"wood": 15, &"stone": 0, &"gold": 0, &"food": 35}),
		"15 wood, 35 food", "zero entries never render"
	)
	var mixes: Array[Dictionary] = [
		{&"wood": 15, &"food": 35}, {&"food": 50}, {&"wood": 35, &"food": 15}, {&"wood": 50},
	]
	for mix: Dictionary in mixes:
		var label: String = InspectContentFormat.format_cost(mix)
		var page: Dictionary = InspectContentBuilder.build({
			"kind": &"unit", "id": &"unit.worker", "cost_override": mix,
			"selection": {
				"hp_current": 45.0, "hp_max": 45.0, "health_text": "HP 45 / 45",
				"status": "Gathering wood", "kicker": "Your Worker",
			},
		})
		assert_true(bool(page.get("ok", false)), "%s: worker page ok" % label)
		assert_eq(page.get("kind"), &"unit", "%s: page kind" % label)
		assert_eq(page.get("title"), "Worker", "%s: display name" % label)
		assert_true(str(page.get("kicker", "")).contains("WORKER"), "%s: kicker names the role" % label)
		assert_eq(page.get("icon_key"), &"unit.worker", "%s: icon key" % label)
		assert_eq(_row_value(page, "Cost", "training"), label, "%s: training cost shows the exact mix" % label)
		assert_eq(_row_value(page, "Worker cost", "training"), label, "%s: explicit worker cost row" % label)
		var cost_row: Dictionary = _find_row(page, "Cost", "training")
		var cost_dict: Dictionary = cost_row.get("cost", {}) as Dictionary
		assert_true(cost_dict.has(&"wood") or cost_dict.has(&"food"), "%s: cost row carries wood/food entries" % label)
		assert_false(cost_dict.has(&"gold"), "%s: worker cost never carries gold" % label)
		assert_false(cost_dict.has(&"stone"), "%s: worker cost never carries stone" % label)
		var training_text: String = _section_text(page, "training").to_lower()
		assert_true(training_text.contains(label), "%s: training section renders the mix" % label)
		assert_false(training_text.contains("gold"), "%s: training section has no gold worker cost" % label)
		assert_false(training_text.contains("stone"), "%s: training section has no stone worker cost" % label)
		assert_eq(_row_value(page, "Train time", "training"), "8 s", "%s: train time from definition" % label)
		assert_eq(_row_value(page, "Population", "training"), "1", "%s: population cost" % label)
		assert_eq(_row_value(page, "Trained at", "training"), "Town Center", "%s: host building" % label)
		assert_eq(_row_value(page, "Health", "combat"), "45", "%s: worker HP" % label)
		assert_eq(_row_value(page, "Move speed", "combat"), "4.6 m/s", "%s: worker move speed" % label)
		assert_eq(_row_value(page, "Vision", "combat"), "8 m", "%s: worker vision" % label)
		assert_eq(_row_value(page, "Gather rate", "worker_stats"), "0.8 /s", "%s: gather rate" % label)
		assert_eq(_row_value(page, "Carry capacity", "worker_stats"), "10", "%s: carry capacity" % label)
		assert_eq(_row_value(page, "Build power", "worker_stats"), "1", "%s: build power" % label)
		assert_true(_row_value(page, "Specializations", "worker_stats").contains("Farmer"), "%s: lists specializations" % label)
		assert_eq(_row_value(page, "Health", "selection"), "HP 45 / 45", "%s: selected HP shown" % label)
		assert_eq(_row_value(page, "Status", "selection"), "Gathering wood", "%s: selected state shown" % label)
		_assert_clean_copy(InspectContentBuilder.flatten_page_text(page), "worker %s" % label)
	# Fallback without a world cost override uses the authored definition cost.
	var fallback: Dictionary = InspectContentBuilder.build({"kind": &"unit", "id": &"unit.worker"})
	assert_eq(_row_value(fallback, "Cost", "training"), "50 wood", "fallback uses definition wood cost")
	var fallback_dict: Dictionary = _worker_mix_cost(fallback)
	assert_eq(fallback_dict.keys().size(), 1, "fallback cost has one positive entry")
	assert_false(fallback_dict.has(&"gold") or fallback_dict.has(&"stone"), "fallback worker cost has no gold or stone")

func test_unit_page_combat_bonus_damage_and_training_details() -> void:
	var archer: Dictionary = InspectContentBuilder.build({"kind": &"unit", "id": &"unit.archer"})
	assert_true(bool(archer.get("ok", false)), "archer page ok")
	assert_eq(archer.get("title"), "Archer", "archer title")
	assert_true(str(archer.get("kicker", "")).contains("RANGED"), "archer kicker names role")
	assert_eq(_row_value(archer, "Cost", "training"), "20 wood, 25 gold", "archer cost in canonical order")
	assert_eq(_row_value(archer, "Train time", "training"), "12 s", "archer train time")
	assert_eq(
		_row_value(archer, "Trained at", "training"),
		"Archery Range, Veteran Archery Range, Elite Archery Range",
		"archer is listed by every tier of its training building family"
	)
	assert_eq(_row_value(archer, "Health", "combat"), "55", "archer HP")
	assert_eq(_row_value(archer, "Damage type", "combat"), "Pierce", "archer damage type")
	assert_eq(_row_value(archer, "Armor type", "combat"), "Light", "archer armor type")
	assert_eq(_row_value(archer, "Attack range", "combat"), "7 m", "archer range")
	assert_eq(_row_value(archer, "Attack interval", "combat"), "1.4 s", "archer interval")
	assert_eq(_row_value(archer, "DPS", "combat"), "7.1", "archer DPS")
	assert_eq(_row_value(archer, "Tags", "combat"), "Ranged", "archer tags")
	assert_true(_row_value(archer, "Bonus damage by tag", "bonuses").contains("Light Infantry ×1.35"), "archer bonus damage by tag")
	var swordsman: Dictionary = InspectContentBuilder.build({"kind": &"unit", "id": &"unit.swordsman"})
	assert_eq(_row_value(swordsman, "Cost", "training"), "20 gold, 45 food", "swordsman cost")
	assert_eq(_row_value(swordsman, "DPS", "combat"), "12.5", "swordsman DPS")
	assert_true(_find_section(swordsman, "bonuses").is_empty(), "swordsman has no bonus damage section")
	var boat: Dictionary = InspectContentBuilder.build({"kind": &"unit", "id": &"unit.fishing_boat"})
	assert_eq(_row_value(boat, "Movement domain", "worker_stats"), "Naval (water only)", "fishing boat is naval")
	assert_eq(_row_value(boat, "Build power", "worker_stats"), "Cannot construct", "fishing boat cannot build")
	assert_eq(_row_value(boat, "Carry capacity", "worker_stats"), "10", "fishing boat carry capacity")
	assert_true(str(boat.get("subtitle", "")).contains("Naval"), "boat subtitle names naval domain")
	assert_true(_find_section(boat, "choices").is_empty(), "no invented sections")
	var converter: Dictionary = InspectContentBuilder.build({"kind": &"unit", "id": &"unit.priest"})
	assert_false(_row_value(converter, "Conversion", "worker_stats").is_empty(), "priest conversion stats shown")


func test_hero_page_nation_class_abilities_mount_ranged_recall_and_selection() -> void:
	var page: Dictionary = InspectContentBuilder.build({
		"kind": &"hero", "id": &"hero.aurelith_dawnmarshal",
		"selection": {
			"hp_current": 480.0, "hp_max": 650.0, "health_text": "HP 480 / 650",
			"status": "Fighting", "kicker": "Your Unit",
		},
	})
	assert_true(bool(page.get("ok", false)), "hero page ok")
	assert_eq(page.get("kind"), &"hero", "hero kind")
	assert_eq(page.get("title"), "Aurelith Dawnmarshal", "hero title")
	assert_true(str(page.get("kicker", "")).contains("HERO"), "hero kicker")
	assert_true(str(page.get("subtitle", "")).contains("Aurelith Compact"), "hero subtitle names nation")
	assert_true(str(page.get("subtitle", "")).contains("Commander"), "hero subtitle names class")
	assert_eq(_row_value(page, "Nation", "identity"), "Aurelith Compact", "hero nation")
	assert_true(_row_value(page, "Class", "identity").contains("Commander"), "hero class")
	assert_eq(_row_value(page, "Health", "selection"), "HP 480 / 650", "selected hero HP")
	assert_eq(_row_value(page, "Status", "selection"), "Fighting", "selected hero state")
	assert_eq(_row_value(page, "Health", "combat"), "650", "hero max HP")
	assert_eq(_row_value(page, "DPS", "combat"), "22.0", "hero DPS")
	var mount_text: String = _row_value(page, "Mount", "combat")
	assert_true(mount_text.contains("+45% move speed"), "mount bonus +45%")
	assert_true(mount_text.contains("+25% damage taken while mounted"), "mount disadvantage shown")
	assert_true(mount_text.contains("2 s toggle cooldown"), "mount toggle cooldown")
	var ranged_text: String = _section_text(page, "combat")
	assert_true(ranged_text.contains("25 pierce damage"), "ranged damage profile")
	assert_true(ranged_text.contains("17 m range"), "ranged range")
	assert_true(ranged_text.contains("1.5 s interval"), "ranged interval")
	assert_true(ranged_text.contains("Javelin"), "ranged projectile kind")
	assert_true(ranged_text.contains("30 m/s"), "ranged projectile speed")
	assert_true(ranged_text.contains("12 degree aim cone"), "ranged aim cone")
	var ability_text: String = _section_text(page, "abilities")
	for expected: String in [
		"Command Aura", "Rally Cry", "Healing Aura", "Shield Wall",
		"Warhorse", "Mend Allies", "Call Retinue", "Dawn Benediction",
	]:
		assert_true(ability_text.contains(expected), "hero abilities list %s" % expected)
	assert_true(ability_text.contains("+45% speed while mounted"), "warhorse effect summary")
	assert_true(ability_text.contains("Heal 70"), "nation skill effect summary")
	assert_eq(_row_value(page, "Recall cost", "recall"), "150 gold, 100 food", "Town Center recall cost")
	assert_true(_row_value(page, "Instructions", "recall").contains("Town Center"), "recall instructions name Town Center")
	assert_true(_row_value(page, "Instructions", "recall").contains("Hero tab"), "recall instructions name Hero tab")
	# Other nation heroes bind their own nation skill and nation name.
	var dunescar: Dictionary = InspectContentBuilder.build({"kind": &"hero", "id": &"hero.dunescar_sandblade"})
	assert_true(str(dunescar.get("subtitle", "")).contains("Dunescar"), "Dunescar hero nation")
	assert_true(InspectContentBuilder.flatten_page_text(dunescar).contains("Sandstorm"), "Dunescar nation skill")
	var ironvale: Dictionary = InspectContentBuilder.build({"kind": &"hero", "id": &"hero.ironvale_warden"})
	assert_true(InspectContentBuilder.flatten_page_text(ironvale).contains("Iron Oath"), "Ironvale nation skill")
	var thornwood: Dictionary = InspectContentBuilder.build({"kind": &"hero", "id": &"hero.thornwood_huntmaster"})
	assert_true(InspectContentBuilder.flatten_page_text(thornwood).contains("Hawkeye Volley"), "Thornwood nation skill")
	var legacy: Dictionary = InspectContentBuilder.build({"kind": &"hero", "id": &"hero.knight"})
	assert_true(bool(legacy.get("ok", false)), "legacy hero page ok")
	assert_eq(_row_value(legacy, "Nation", "identity"), "Legacy hero", "legacy hero nation label")
	_assert_clean_copy(InspectContentBuilder.flatten_page_text(page), "hero page")

func test_building_page_construction_functions_income_and_defense() -> void:
	var farm: Dictionary = InspectContentBuilder.build({"kind": &"building", "id": &"building.farm"})
	assert_true(bool(farm.get("ok", false)), "farm page ok")
	assert_eq(farm.get("kind"), &"building", "farm kind")
	assert_eq(farm.get("title"), "Farm", "farm title")
	assert_eq(farm.get("icon_key"), &"building.farm", "farm icon key uses the building id")
	assert_eq(farm.get("thumbnail_key"), &"building.farm", "farm thumbnail key uses the building id")
	var farm_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.farm")
	assert_eq(str(farm.get("summary", "")), farm_def.role_summary, "building summary uses the authored role summary")
	assert_eq(_row_value(farm, "Cost", "construction"), "60 wood", "farm cost")
	assert_eq(_row_value(farm, "Build time", "construction"), "12 s", "farm build time")
	assert_eq(_row_value(farm, "Health", "construction"), "300", "farm health")
	assert_eq(_row_value(farm, "Footprint", "construction"), "2.2 × 2.2 m (2 × 2 tiles)", "farm footprint in metres and tiles")
	assert_eq(_row_value(farm, "Population bonus", "construction"), "+2", "farm population bonus")
	assert_eq(_row_value(farm, "Vision", "construction"), "7 m", "farm vision")
	assert_eq(_row_value(farm, "Prerequisites", "construction"), "Town Center", "farm prerequisite")
	assert_eq(_row_value(farm, "Upgrades to", "construction"), "Mill", "farm upgrade target")
	assert_true(_row_value(farm, "Age", "construction").contains("Feudal"), "farm unlocks in Feudal Age")
	assert_eq(_row_value(farm, "Passive income", "functions"), "+0.35 food /s", "farm current food income rate")
	var mill: Dictionary = InspectContentBuilder.build({"kind": &"building", "id": &"building.mill"})
	assert_eq(_row_value(mill, "Passive income", "functions"), "+0.6 food /s", "mill current food income rate")
	assert_eq(_row_value(mill, "Drop-off kinds", "functions"), "Food", "mill drop-off kind")
	assert_true(_row_value(mill, "Buildable", "construction").contains("upgrade-only"), "mill marked upgrade-only")
	var tower: Dictionary = InspectContentBuilder.build({"kind": &"building", "id": &"building.watchtower"})
	assert_eq(_row_value(tower, "Cost", "construction"), "25 wood, 100 stone", "watchtower cost")
	assert_eq(_row_value(tower, "Attack damage", "defense"), "14", "watchtower attack damage")
	assert_eq(_row_value(tower, "Attack range", "defense"), "8 m", "watchtower range")
	assert_eq(_row_value(tower, "Attack interval", "defense"), "1.2 s", "watchtower interval")
	assert_eq(_row_value(tower, "DPS", "defense"), "11.7", "watchtower DPS")
	assert_eq(_row_value(tower, "Armor type", "defense"), "Fortified", "watchtower armor type")
	var town_center: Dictionary = InspectContentBuilder.build({"kind": &"building", "id": &"building.town_center"})
	assert_eq(_row_value(town_center, "Drop-off kinds", "functions"), "Wood, Stone, Gold, Food", "Town Center drop-offs")
	assert_eq(_row_value(town_center, "Trains", "functions"), "Worker", "Town Center trains Worker")
	assert_eq(_row_value(town_center, "Cost", "construction"), "275 wood", "Town Center cost")
	assert_eq(_row_value(town_center, "Build time", "construction"), "60 s", "Town Center build time")
	assert_eq(_row_value(town_center, "Health", "construction"), "1500", "Town Center HP")
	var barracks: Dictionary = InspectContentBuilder.build({"kind": &"building", "id": &"building.barracks"})
	var barracks_trains: String = _row_value(barracks, "Trains", "functions")
	assert_true(barracks_trains.contains("Militia") and barracks_trains.contains("Spearman"), "Tier I Barracks trains basic infantry")
	assert_false(barracks_trains.contains("Swordsman"), "Tier I Barracks does not list Tier II infantry")
	var elite_barracks: Dictionary = InspectContentBuilder.build({"kind": &"building", "id": &"building.barracks_elite"})
	var elite_trains: String = _row_value(elite_barracks, "Trains", "functions")
	assert_true(elite_trains.contains("Swordsman") and elite_trains.contains("Man-at-Arms"), "Elite Barracks trains strong infantry")
	assert_true(_row_value(elite_barracks, "Buildable", "construction").contains("upgrade-only"), "Elite Barracks marked upgrade-only")
	assert_false(_row_value(barracks, "Researches", "functions").is_empty(), "Barracks lists hosted technologies")
	var upgrade: Dictionary = InspectContentBuilder.build({
		"kind": &"building", "id": &"building.guard_tower", "upgrade_from_id": &"building.watchtower",
		"cost_override": {&"wood": 50, &"stone": 60}, "time": 20.0, "state_text": "Click to upgrade",
	})
	assert_eq(_row_value(upgrade, "Upgrade from", "upgrade"), "Watchtower", "upgrade page names the source building")
	assert_eq(_row_value(upgrade, "Upgrade cost", "upgrade"), "50 wood, 60 stone", "upgrade cost")
	assert_eq(_row_value(upgrade, "Upgrade time", "upgrade"), "20 s", "upgrade time")
	assert_eq(_row_value(upgrade, "Status", "upgrade"), "Click to upgrade", "upgrade status")
	_assert_clean_copy(InspectContentBuilder.flatten_page_text(farm), "farm page")
	_assert_clean_copy(InspectContentBuilder.flatten_page_text(tower), "tower page")


func test_technology_page_cost_time_host_effects_and_status() -> void:
	var page: Dictionary = InspectContentBuilder.build({
		"kind": &"technology", "id": &"tech.agriculture", "state_text": "Click to research", "state": "normal",
	})
	assert_true(bool(page.get("ok", false)), "agriculture page ok")
	assert_eq(page.get("kind"), &"technology", "technology kind")
	assert_eq(page.get("title"), "Agriculture", "technology title")
	assert_eq(page.get("icon_key"), &"tech.agriculture", "technology icon key")
	var agriculture: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(&"tech.agriculture")
	assert_eq(str(page.get("summary", "")), agriculture.description, "technology summary is the authored description")
	assert_eq(_row_value(page, "Status", "status"), "Click to research", "research status")
	assert_eq(_row_value(page, "Cost", "research"), "20 wood, 50 food", "agriculture live cost")
	assert_eq(_row_value(page, "Research time", "research"), "16 s", "research time")
	assert_eq(_row_value(page, "Host building", "research"), "Resource Camp", "host building")
	assert_eq(_row_value(page, "Tier", "research"), "Tier 1", "technology tier")
	assert_eq(_row_value(page, "Prerequisites", "research"), "None", "no prerequisites")
	assert_true(_section_text(page, "effects").contains("Gather rate +15%"), "gather effect formatted")
	var toolmaking: Dictionary = InspectContentBuilder.build({"kind": &"technology", "id": &"tech.toolmaking"})
	var toolmaking_text: String = InspectContentBuilder.flatten_page_text(toolmaking)
	assert_true(toolmaking_text.contains("Agriculture"), "prerequisite technology named")
	assert_true(toolmaking_text.contains("Gather rate +10%"), "gather effect from live data")
	assert_true(toolmaking_text.contains("Build speed +20%"), "build effect from live data")
	assert_true(_row_value(toolmaking, "Cost", "research").contains("wood"), "toolmaking cost")
	_assert_clean_copy(InspectContentBuilder.flatten_page_text(page), "technology page")


func test_age_page_cost_requirements_perks_unlocks_and_final_age() -> void:
	var feudal_def: AgeDefinition = SkirmishContentRegistry.get_age_definition(&"age.feudal")
	var page: Dictionary = InspectContentBuilder.build({
		"kind": &"age", "id": &"age.feudal", "state_text": "Click to advance",
		"icon_key": &"age.feudal",
	})
	assert_true(bool(page.get("ok", false)), "feudal age page ok")
	assert_eq(page.get("kind"), &"age", "age kind")
	assert_eq(page.get("title"), "Feudal Age", "age title")
	assert_eq(page.get("icon_key"), &"age.feudal", "age icon key")
	assert_eq(str(page.get("summary", "")), feudal_def.description, "age summary is the authored description")
	assert_eq(_row_value(page, "Status", "status"), "Click to advance", "age status")
	assert_eq(_row_value(page, "Order", "advance"), "Age 2 of 4", "age order")
	assert_eq(_row_value(page, "Cost", "advance"), InspectContentFormat.format_cost(feudal_def.get_cost()), "age cost matches live data")
	assert_eq(_row_value(page, "Advance time", "advance"), "45 s", "age advance time")
	assert_eq(_row_value(page, "Host building", "advance"), "Town Center", "age host building")
	assert_eq(_row_value(page, "Population bonus", "benefits"), "+5", "feudal population bonus")
	var benefits_text: String = _section_text(page, "benefits")
	assert_true(benefits_text.contains("Gather rate +5%"), "feudal gather perk")
	assert_true(benefits_text.contains("Skirmisher"), "feudal unlocks units")
	assert_true(benefits_text.contains("Guard Tower"), "feudal unlocks buildings")
	var castle: Dictionary = InspectContentBuilder.build({"kind": &"age", "id": &"age.castle"})
	assert_eq(_row_value(castle, "Required buildings", "advance"), "Barracks, Blacksmith", "castle requirements")
	assert_true(_section_text(castle, "benefits").contains("Unit health +10%"), "castle unit health perk")
	assert_true(_section_text(castle, "benefits").contains("Tower damage +10%") == false, "neutral perks stay hidden")
	var imperial: Dictionary = InspectContentBuilder.build({
		"kind": &"age", "id": &"age.imperial", "final_age": true, "state_text": "Highest age reached",
	})
	assert_eq(_row_value(imperial, "Status", "status"), "Highest age reached", "final age status")
	assert_true(_row_value(imperial, "Advance", "advance").contains("Highest age reached"), "final age explains no further advance")
	assert_true(_find_row(imperial, "Cost", "advance").is_empty(), "final age has no advance cost row")
	assert_false(_row_value(imperial, "Population bonus", "benefits").is_empty(), "final age still lists benefits")
	_assert_clean_copy(InspectContentBuilder.flatten_page_text(page), "age page")

func test_ability_page_kind_target_cooldown_radius_effects_and_owners() -> void:
	var warhorse: Dictionary = InspectContentBuilder.build({
		"kind": &"ability", "id": &"ability.warhorse", "state_text": "Mounted — click to dismount",
	})
	assert_true(bool(warhorse.get("ok", false)), "warhorse page ok")
	assert_eq(warhorse.get("kind"), &"ability", "ability kind")
	assert_eq(warhorse.get("title"), "Warhorse", "ability title")
	assert_eq(warhorse.get("kicker"), "HERO SKILL", "hero skill kicker")
	assert_eq(_row_value(warhorse, "Current status", "status"), "Mounted — click to dismount", "ability status")
	assert_eq(_row_value(warhorse, "Kind", "use"), "Active", "ability kind row")
	assert_eq(_row_value(warhorse, "Target", "use"), "Self · Self", "ability target row")
	assert_eq(_row_value(warhorse, "Cooldown", "use"), "2 s", "ability cooldown")
	assert_eq(_row_value(warhorse, "Radius", "use"), "None", "no radius")
	assert_true(_row_value(warhorse, "Effects", "effects").contains("+45% speed while mounted"), "mount effect summary")
	assert_eq(_row_value(warhorse, "Move speed", "effects"), "+45%", "mount move speed modifier")
	var heroes_text: String = _row_value(warhorse, "Heroes", "owners")
	assert_true(heroes_text.contains("Aurelith Dawnmarshal"), "universal skill lists Aurelith hero")
	assert_true(heroes_text.contains("Ironvale Warden"), "universal skill lists Ironvale hero")
	assert_true(heroes_text.contains("Thornwood Huntmaster"), "universal skill lists Thornwood hero")
	assert_false(_row_value(warhorse, "Shortcut", "use").is_empty(), "hero skill shows a live shortcut")
	var benediction: Dictionary = InspectContentBuilder.build({"kind": &"ability", "id": &"ability.dawn_benediction"})
	assert_eq(benediction.get("title"), "Dawn Benediction", "nation skill title")
	assert_eq(_row_value(benediction, "Cooldown", "use"), "30 s", "nation skill cooldown")
	assert_eq(_row_value(benediction, "Radius", "use"), "8 m", "nation skill radius")
	assert_true(_row_value(benediction, "Effects", "effects").contains("Heal 70"), "nation skill heal effect")
	assert_eq(_row_value(benediction, "Healing", "effects"), "70 on cast", "heal breakdown")
	assert_true(_row_value(benediction, "Target", "use").contains("Area"), "nation skill target type")
	assert_true(_row_value(benediction, "Target", "use").contains("Allies"), "nation skill target filter")
	assert_eq(_row_value(benediction, "Heroes", "owners"), "Aurelith Dawnmarshal", "nation skill owner hero only")
	assert_eq(_row_value(benediction, "Units", "owners"), "None", "no units own the nation skill")
	var shared: Dictionary = InspectContentBuilder.build({"kind": &"ability", "id": &"ability.rally_cry"})
	assert_true(bool(shared.get("ok", false)), "shared ability page ok")
	assert_true(str(shared.get("kicker", "")).length() > 0, "ability kicker present")
	_assert_clean_copy(InspectContentBuilder.flatten_page_text(warhorse), "warhorse page")
	_assert_clean_copy(InspectContentBuilder.flatten_page_text(benediction), "benediction page")


func test_recall_specialization_and_fallback_pages() -> void:
	var recall: Dictionary = InspectContentBuilder.build({
		"kind": &"recall", "id": "hero.aurelith_dawnmarshal",
		"cost_override": {&"gold": 150, &"food": 100}, "state_text": "Hero is alive",
	})
	assert_true(bool(recall.get("ok", false)), "recall page ok")
	assert_eq(recall.get("kind"), &"recall", "recall kind")
	assert_eq(recall.get("title"), "Aurelith Dawnmarshal Recall", "recall title names the hero")
	assert_eq(recall.get("icon_key"), &"action.recall_hero", "recall icon")
	assert_eq(_row_value(recall, "Status", "status"), "Hero is alive", "recall status")
	assert_eq(_row_value(recall, "Recall cost", "recall"), "150 gold, 100 food", "recall cost")
	assert_true(_row_value(recall, "Instructions", "recall").contains("Town Center"), "recall instructions name the Town Center")
	assert_true(_row_value(recall, "Where", "recall").contains("Hero tab"), "recall names the Hero tab")
	var recall_default: Dictionary = InspectContentBuilder.build({"kind": &"recall", "id": "hero.dunescar_sandblade"})
	assert_false(_row_value(recall_default, "Recall cost", "recall").is_empty(), "recall cost falls back to the hero definition")
	var farmer: Dictionary = InspectContentBuilder.build({
		"kind": &"specialization", "id": &"worker.farmer", "state_text": "Click to specialize",
	})
	assert_true(bool(farmer.get("ok", false)), "farmer page ok")
	assert_eq(farmer.get("kind"), &"specialization", "specialization kind")
	assert_eq(farmer.get("title"), "Farmer", "specialization title")
	assert_eq(_row_value(farmer, "Status", "status"), "Click to specialize", "specialization status")
	assert_eq(_row_value(farmer, "Cost", "cost"), "5 wood, 5 stone, 15 gold", "specialization fee")
	var effects_text: String = _section_text(farmer, "effects")
	assert_true(effects_text.contains("Wood") and effects_text.contains("Farm"), "bonus resources named")
	assert_true(effects_text.contains("+60%"), "gather bonus percent")
	assert_true(effects_text.contains("-20%"), "off-role drawback percent")
	assert_true(effects_text.contains("-25%"), "build speed drawback")
	# Resource node, multi selection and missing definitions still render readable pages.
	var node_page: Dictionary = InspectContentBuilder.build({
		"kind": &"resource", "id": "resource.wood",
		"selection": {
			"title": "Tree  ·  Resource", "status": "Tree deposit  ·  142 / 142 remaining",
			"icon_key": &"resource.wood", "kicker": "Resource Node",
		},
	})
	assert_true(bool(node_page.get("ok", false)), "resource page ok")
	assert_true(InspectContentBuilder.flatten_page_text(node_page).contains("142 / 142 remaining"), "resource node status preserved")
	var group_page: Dictionary = InspectContentBuilder.build({
		"kind": &"selection", "id": "multi:1,2",
		"selection": {
			"title": "Workers ×2", "status": "Workers mix", "kicker": "Your Workers",
			"chips": [{"label": "Worker", "count": 2}],
		},
	})
	assert_true(InspectContentBuilder.flatten_page_text(group_page).contains("Worker ×2"), "selection fallback lists unit chips")
	var missing: Dictionary = InspectContentBuilder.build({"kind": &"unit", "id": &"unit.nope"})
	assert_false(bool(missing.get("ok", true)), "missing definition page reports ok=false")
	assert_true(bool(missing.get("missing_definition", false)), "missing definition flagged")
	assert_true(str(missing.get("title", "")).length() > 0, "missing definition still has a readable title")
	assert_false(InspectContentBuilder.flatten_page_text(missing).is_empty(), "missing definition page has fallback text")
	var empty: Dictionary = InspectContentBuilder.build({})
	assert_false(bool(empty.get("ok", true)), "empty target page reports ok=false")
	assert_eq(empty.get("title"), "Details", "empty target carries a generic title")
	var unknown: Dictionary = InspectContentBuilder.build({"kind": &"mystery", "id": &"mystery.thing"})
	assert_false(bool(unknown.get("ok", true)), "unknown kind reports ok=false")
	assert_false(InspectContentBuilder.flatten_page_text(unknown).is_empty(), "unknown kind still renders explanatory copy")
	_assert_clean_copy(InspectContentBuilder.flatten_page_text(recall), "recall page")
	_assert_clean_copy(InspectContentBuilder.flatten_page_text(farmer), "specialization page")
	_assert_clean_copy(InspectContentBuilder.flatten_page_text(missing), "missing page")


func test_pages_are_clean_english_copy_without_ellipsis_or_turkish_characters() -> void:
	var targets: Array[Dictionary] = [
		{"kind": &"unit", "id": &"unit.worker", "cost_override": {&"wood": 15, &"food": 35}},
		{"kind": &"unit", "id": &"unit.archer"}, {"kind": &"unit", "id": &"unit.fishing_boat"},
		{"kind": &"hero", "id": &"hero.aurelith_dawnmarshal"}, {"kind": &"hero", "id": &"hero.ironvale_warden"},
		{"kind": &"building", "id": &"building.farm"}, {"kind": &"building", "id": &"building.watchtower"},
		{"kind": &"building", "id": &"building.town_center"}, {"kind": &"building", "id": &"building.barracks"},
		{"kind": &"technology", "id": &"tech.agriculture"}, {"kind": &"technology", "id": &"tech.toolmaking"},
		{"kind": &"age", "id": &"age.feudal"}, {"kind": &"age", "id": &"age.castle"},
		{"kind": &"ability", "id": &"ability.warhorse"}, {"kind": &"ability", "id": &"ability.dawn_benediction"},
		{"kind": &"recall", "id": "hero.aurelith_dawnmarshal"}, {"kind": &"specialization", "id": &"worker.farmer"},
		{"kind": &"unit", "id": &"unit.nope"},
	]
	for target: Dictionary in targets:
		var page: Dictionary = InspectContentBuilder.build(target)
		var text: String = InspectContentBuilder.flatten_page_text(page)
		_assert_clean_copy(text, "%s:%s" % [str(target.get("kind")), str(target.get("id"))])
		assert_false(text.strip_edges().is_empty(), "%s:%s renders text" % [str(target.get("kind")), str(target.get("id"))])
		assert_false(str(page.get("footer", "")).strip_edges().is_empty(), "page carries a footer hint")
		var section_titles: Array = []
		for raw_section: Variant in page.get("sections", []) as Array:
			section_titles.append(str((raw_section as Dictionary).get("title", "")))
		assert_false(section_titles.is_empty(), "%s has at least one section" % str(target.get("id")))



func test_building_tier_pages_show_family_path_next_tier_and_unlocks() -> void:
	var barracks: Dictionary = InspectContentBuilder.build({"kind": &"building", "id": &"building.barracks"})
	assert_eq(_row_value(barracks, "Tier", "construction"), "Tier I of III · Barracks", "Barracks tier line")
	assert_eq(_row_value(barracks, "Tier path", "construction"), "Barracks → Veteran Barracks → Elite Barracks", "Barracks tier path")
	assert_true(_row_value(barracks, "Next tier", "construction").contains("Veteran Barracks"), "Barracks next tier target")
	assert_true(_row_value(barracks, "Next tier", "construction").contains("70 wood, 25 stone"), "Barracks next tier cost")
	assert_true(_row_value(barracks, "Next tier", "construction").contains("14 s"), "Barracks next tier time")
	assert_true(str(barracks.get("subtitle", "")).contains("Tier I of III"), "Barracks tier subtitle")
	assert_eq(
		_row_value(barracks, "Tier unlocks", "functions"),
		"Tier I: Militia, Spearman, Axeman · Tier II adds: Swordsman, Pikeman, Berserker · Tier III adds: Man-at-Arms, Halberdier",
		"Barracks per-tier unlock summary"
	)
	assert_eq(_row_value(barracks, "Next tier unlocks", "functions"), "Swordsman, Pikeman, Berserker", "Barracks next tier unlocks")
	assert_true(_row_value(barracks, "Researches", "functions").contains("Conscription"), "Tier I Barracks lists family research")
	var veteran: Dictionary = InspectContentBuilder.build({"kind": &"building", "id": &"building.barracks_veteran"})
	assert_eq(_row_value(veteran, "Tier", "construction"), "Tier II of III · Veteran Barracks", "Veteran Barracks tier line")
	assert_eq(_row_value(veteran, "Tier path", "construction"), "Barracks → Veteran Barracks → Elite Barracks", "Veteran Barracks path")
	assert_true(_row_value(veteran, "Next tier", "construction").contains("Elite Barracks"), "Veteran Barracks next tier target")
	assert_true(_row_value(veteran, "Next tier", "construction").contains("100 wood, 55 stone, 25 gold"), "Veteran Barracks next tier cost")
	assert_eq(_row_value(veteran, "Next tier unlocks", "functions"), "Man-at-Arms, Halberdier", "Veteran Barracks next tier unlocks")
	assert_true(_row_value(veteran, "Researches", "functions").contains("Conscription"), "Veteran Barracks lists family research")
	assert_true(_row_value(veteran, "Researches", "functions").contains("Veteran Arms"), "Veteran Barracks lists all base-hosted techs")
	assert_true(_row_value(veteran, "Buildable", "construction").contains("upgrade-only"), "Veteran Barracks upgrade-only")
	var elite: Dictionary = InspectContentBuilder.build({"kind": &"building", "id": &"building.barracks_elite"})
	assert_eq(_row_value(elite, "Tier", "construction"), "Tier III of III · Elite Barracks", "Elite Barracks tier line")
	assert_eq(_row_value(elite, "Next tier", "construction"), "None — final tier", "Elite Barracks terminal")
	assert_true(_find_row(elite, "Next tier unlocks", "functions").is_empty(), "terminal tier has no next unlock row")
	assert_true(_row_value(elite, "Tier unlocks", "functions").contains("Man-at-Arms, Halberdier"), "Elite Barracks unlock summary")
	assert_true(_row_value(elite, "Researches", "functions").contains("Conscription"), "Elite Barracks lists family research")
	var archery_veteran: Dictionary = InspectContentBuilder.build({"kind": &"building", "id": &"building.archery_range_veteran"})
	assert_eq(_row_value(archery_veteran, "Tier", "construction"), "Tier II of III · Veteran Archery Range", "Veteran Archery Range tier line")
	assert_eq(_row_value(archery_veteran, "Next tier unlocks", "functions"), "Longbowman, Marksman", "Veteran Archery Range next tier unlocks")
	assert_true(_row_value(archery_veteran, "Researches", "functions").contains("Fletching"), "Veteran Archery Range lists family research")
	var stable_veteran: Dictionary = InspectContentBuilder.build({"kind": &"building", "id": &"building.stable_veteran"})
	assert_eq(_row_value(stable_veteran, "Tier", "construction"), "Tier II of III · Veteran Stable", "Veteran Stable tier line")
	assert_true(_row_value(stable_veteran, "Next tier", "construction").contains("Elite Stable"), "Veteran Stable next tier target")
	assert_eq(_row_value(stable_veteran, "Next tier unlocks", "functions"), "Dragoon", "Veteran Stable next tier unlocks")
	assert_true(_row_value(stable_veteran, "Researches", "functions").contains("Husbandry"), "Veteran Stable lists family research")
	var farm: Dictionary = InspectContentBuilder.build({"kind": &"building", "id": &"building.farm"})
	assert_true(_find_row(farm, "Tier", "construction").is_empty(), "non-tiered building keeps no tier row")
	assert_true(_find_row(farm, "Tier unlocks", "functions").is_empty(), "non-tiered building keeps no tier unlock row")
	var town_center: Dictionary = InspectContentBuilder.build({"kind": &"building", "id": &"building.town_center"})
	if not GarrisonAlarmRules.format_inspect_summary(&"building.town_center").is_empty():
		assert_false(_row_value(town_center, "Garrison alarm", "functions").is_empty(), "GARRISON alarm inspect row preserved")
	_assert_clean_copy(InspectContentBuilder.flatten_page_text(barracks), "Barracks tier page")
	_assert_clean_copy(InspectContentBuilder.flatten_page_text(veteran), "Veteran Barracks tier page")
	_assert_clean_copy(InspectContentBuilder.flatten_page_text(elite), "Elite Barracks tier page")
	_assert_clean_copy(InspectContentBuilder.flatten_page_text(archery_veteran), "Veteran Archery Range tier page")
	_assert_clean_copy(InspectContentBuilder.flatten_page_text(stable_veteran), "Veteran Stable tier page")
