extends "res://tests/framework/test_case.gd"
## Focused tests for visual-audit inspect/domain contracts: transport cargo
## spacing and unarmed rows, relic row scoping, effective HP explanation, live
## passive income rows, resource tooltip gathering label, and hero class-ability
## vs active skill-bar naming consistency.

const ALL_HERO_IDS: Array[StringName] = [
	&"hero.aurelith_dawnmarshal", &"hero.dunescar_sandblade", &"hero.ironvale_warden",
	&"hero.thornwood_huntmaster", &"hero.knight", &"hero.vanguard", &"hero.crimson_knight",
]


func _section(page: Dictionary, section_id: String) -> Dictionary:
	for raw: Variant in page.get("sections", []) as Array:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == section_id:
			return raw as Dictionary
	return {}


func _row(page: Dictionary, label: String, section_id: String = "") -> Dictionary:
	var sections: Array = [page] if section_id.is_empty() else [_section(page, section_id)]
	for raw_section: Variant in sections:
		if not (raw_section is Dictionary):
			continue
		for raw_row: Variant in (raw_section as Dictionary).get("rows", []) as Array:
			if raw_row is Dictionary and str((raw_row as Dictionary).get("label", "")) == label:
				return raw_row as Dictionary
	return {}


func _count_occurrences(text: String, needle: String) -> int:
	if needle.is_empty():
		return 0
	var count: int = 0
	var index: int = text.find(needle)
	while index >= 0:
		count += 1
		index = text.find(needle, index + needle.length())
	return count


func test_transport_inspect_shows_cargo_early_once_and_hides_unarmed_weapon_rows() -> void:
	var page: Dictionary = InspectContentBuilder.build({"kind": &"unit", "id": &"unit.transport_ship"})
	assert_true(bool(page.get("ok", false)), "transport page ok")
	var ids: Array[String] = []
	for raw: Variant in page.get("sections", []) as Array:
		ids.append(str((raw as Dictionary).get("id", "")))
	var transport_index: int = ids.find("transport")
	var training_index: int = ids.find("training")
	var combat_index: int = ids.find("combat")
	assert_eq(transport_index, 0, "cargo & embark section is first on the transport page")
	assert_true(training_index > transport_index and combat_index > transport_index, "cargo sits above training and combat")
	var cargo: Dictionary = _row(page, "Cargo & embark", "transport")
	assert_true(str(cargo.get("value", "")).contains("5 → 8 → 12 land units"), "cargo row keeps the capacity chain")
	assert_true(str(cargo.get("detail", "")).contains("Reinforced Transports"), "cargo detail names live upgrade techs")
	assert_false(str(cargo.get("detail", "")).contains("5 → 8 → 12"), "cargo detail does not repeat the chain")
	assert_false(str(cargo.get("detail", "")).contains("Current capacity chain 5 → 8 → 12"), "old repeated chain wording removed")
	assert_true(_row(page, "Landing", "transport").size() > 0, "landing row sits in the early cargo section")
	var text: String = InspectContentBuilder.flatten_page_text(page)
	assert_eq(_count_occurrences(text, "5 → 8 → 12"), 1, "cargo capacity chain appears exactly once on the page")
	assert_true(text.contains("Unarmed non-siege troop transport"), "summary describes the unarmed carrier accurately")
	assert_false(text.contains("Warship that fights"), "no stale warship summary")
	var combat_labels: Array[String] = []
	for raw_row: Variant in _section(page, "combat").get("rows", []) as Array:
		combat_labels.append(str((raw_row as Dictionary).get("label", "")))
	assert_false(combat_labels.has("Attack damage"), "no attack damage row for an unarmed transport")
	assert_false(combat_labels.has("Attack range"), "no attack range row for an unarmed transport")
	assert_false(combat_labels.has("Attack interval"), "no attack interval row for an unarmed transport")
	assert_false(combat_labels.has("DPS"), "no DPS row for an unarmed transport")
	assert_true(combat_labels.has("Attack"), "unarmed row present")
	# Pure combat_rows helper also hides weapon rows for zero-damage definitions.
	var unarmed_rows: Array[Dictionary] = InspectContentFormat.combat_rows(200.0, 0.0, &"pierce", &"light", 4.0, 1.5, 3.0, 8.0)
	var labels: Array[String] = []
	for row: Dictionary in unarmed_rows:
		labels.append(str(row.get("label", "")))
	assert_true(labels.has("Attack") or labels.has("Attack damage"), "unarmed row labelled")
	assert_false(labels.has("Attack range") or labels.has("Attack interval") or labels.has("DPS"), "combat_rows hides weapon stats at 0 damage")
	assert_false(labels.has("Attack damage"), "combat_rows never renders 'Attack damage 0'")


func test_relic_selection_row_only_appears_for_hero_pages() -> void:
	var building: Dictionary = InspectContentBuilder.build({
		"kind": &"building", "id": &"building.barracks",
		"selection": {"hp_current": 900.0, "hp_max": 900.0, "health_text": "HP 900 / 900", "status": "Operational"},
	})
	assert_true(_row(building, "Health", "selection").size() > 0, "building selection section present")
	assert_true(_row(building, "Relic", "selection").is_empty(), "building inspect never shows a Relic row")
	assert_false(InspectContentBuilder.flatten_page_text(building).contains("None equipped"), "building page has no relic fallback")
	var node_page: Dictionary = InspectContentBuilder.build({
		"kind": &"resource", "id": &"resource.wood",
		"selection": {"title": "Wood Grove", "status": "Ready"},
	})
	assert_false(InspectContentBuilder.flatten_page_text(node_page).contains("Relic"), "resource inspect has no Relic row")
	var hero: Dictionary = InspectContentBuilder.build({
		"kind": &"hero", "id": &"hero.aurelith_dawnmarshal",
		"selection": {"hp_current": 650.0, "hp_max": 650.0, "health_text": "HP 650 / 650"},
	})
	assert_eq(_row(hero, "Relic", "selection").get("value", ""), "None equipped", "hero page keeps Relic: None equipped")


func test_effective_health_explanation_uses_tolerant_hud_contract() -> void:
	assert_eq(
		InspectContentFormat.health_detail_text(420.0, 378.0),
		"Base 420; effective 378 in this match (-10%).",
		"derived explanation when base differs from effective"
	)
	assert_eq(
		InspectContentFormat.health_detail_text(420.0, 420.0, "Nation modifier -10%."),
		"Nation modifier -10%.",
		"HUD health_note passes through when max values match"
	)
	assert_eq(
		InspectContentFormat.health_detail_text(420.0, 378.0, "Aurelith nation modifier -10%."),
		"Base 420; effective 378 in this match (-10%). Aurelith nation modifier -10%.",
		"note appends to derived explanation"
	)
	assert_eq(InspectContentFormat.health_detail_text(300.0, 300.0), "", "equal values stay silent")
	var barracks_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.barracks")
	var base_hp: float = barracks_def.max_health
	var effective_hp: float = roundf(base_hp * 0.9)
	var building: Dictionary = InspectContentBuilder.build({
		"kind": &"building", "id": &"building.barracks",
		"selection": {
			"hp_current": effective_hp, "hp_max": effective_hp,
			"health_text": "HP %d / %d" % [int(effective_hp), int(effective_hp)],
			"health_base_max": base_hp, "health_note": "Nation modifier -10%.",
		},
	})
	var selection_health: Dictionary = _row(building, "Health", "selection")
	assert_eq(selection_health.get("value", ""), "HP %d / %d" % [int(effective_hp), int(effective_hp)], "selection HP keeps live text")
	assert_true(str(selection_health.get("detail", "")).contains("Base %s; effective %s" % [InspectContentFormat.fmt(base_hp), InspectContentFormat.fmt(effective_hp)]), "selection explains effective vs base HP")
	assert_true(str(selection_health.get("detail", "")).contains("Nation modifier -10%."), "selection includes HUD note")
	var construction_health: Dictionary = _row(building, "Health", "construction")
	assert_eq(construction_health.get("value", ""), InspectContentFormat.fmt(base_hp), "construction health keeps authored base")
	assert_true(str(construction_health.get("detail", "")).contains("effective %s" % InspectContentFormat.fmt(effective_hp)), "construction row explains effective match value")
	# Without a HUD base override, differing hp_max still derives the note from the definition.
	var derived: Dictionary = InspectContentBuilder.build({
		"kind": &"building", "id": &"building.barracks",
		"selection": {"hp_current": effective_hp, "hp_max": effective_hp},
	})
	assert_true(str(_row(derived, "Health", "construction").get("detail", "")).contains("Base %s; effective %s" % [InspectContentFormat.fmt(base_hp), InspectContentFormat.fmt(effective_hp)]), "definition base derives explanation")
	# HUD target-level contract from SkirmishInspectLiveFields (target keys, not selection keys).
	var hud_note: String = "Base %d · nation -10%% → %d" % [int(base_hp), int(effective_hp)]
	var hud_target: Dictionary = InspectContentBuilder.build({
		"kind": &"building", "id": &"building.barracks",
		"selection": {"hp_current": effective_hp, "hp_max": effective_hp, "health_text": "HP %d / %d" % [int(effective_hp), int(effective_hp)]},
		"health_base_max": base_hp, "health_effective_max": effective_hp, "health_note": hud_note,
	})
	assert_eq(str(_row(hud_target, "Health", "selection").get("detail", "")), hud_note, "HUD target health_note used on selection row")
	assert_eq(str(_row(hud_target, "Health", "construction").get("detail", "")), hud_note, "HUD target health_note used on construction row")
	var target_only: Dictionary = InspectContentBuilder.build({
		"kind": &"building", "id": &"building.barracks",
		"selection": {"hp_current": effective_hp, "hp_max": effective_hp},
		"health_base_max": base_hp, "health_effective_max": effective_hp,
	})
	assert_true(str(_row(target_only, "Health", "construction").get("detail", "")).contains("effective %s" % InspectContentFormat.fmt(effective_hp)), "target health_effective_max drives explanation without note")


func test_passive_income_rows_static_and_live_contracts() -> void:
	var farm_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.farm")
	var static_rows: Array[Dictionary] = InspectContentFormat.passive_income_function_rows(farm_def)
	assert_eq(str(static_rows[0].get("value", "")), "+0.35 food /s", "static value unchanged")
	assert_true(str(static_rows[0].get("detail", "")).contains("Only paid while the condition is met"), "static condition unchanged")
	var active_live: Dictionary = {
		"active": true, "effective_rate": 0.61,
		"summary": "Active — 3 Fields within 8 m. → ×2.00.",
		"field_count": 3,
	}
	var live_rows: Array[Dictionary] = InspectContentFormat.passive_income_function_rows(farm_def, active_live)
	assert_eq(str(live_rows[0].get("value", "")), "+0.61 food /s · Active", "active row shows effective rate and state")
	var detail: String = str(live_rows[0].get("detail", ""))
	assert_true(detail.contains("+0.61 food/s (Active — 3 Fields within 8 m. → ×2.00.)"), "HUD summary renders active live line")
	assert_true(detail.contains("Base +0.35 food /s"), "base rate stays documented")
	assert_true(str(live_rows[1].get("detail", "")).contains("Live: 3 own Fields counted inside the aura."), "live field count reaches aura row")
	var inactive_live: Dictionary = {"is_active": false, "message": "No own completed Field within aura"}
	var inactive_rows: Array[Dictionary] = InspectContentFormat.passive_income_function_rows(farm_def, inactive_live)
	assert_eq(str(inactive_rows[0].get("value", "")), "0 food /s · Inactive", "inactive row reads zero")
	assert_true(str(inactive_rows[0].get("detail", "")).contains("Live: inactive at 0 food/s (No own completed Field within aura)."), "inactive summary rendered")
	# HUD live-fields contract: active summary from PassiveIncomeRules.format_rate_line.
	var hud_active: Dictionary = {
		"active": true, "effective_rate": 0.61, "resource_kind": &"food", "field_count": 3,
		"summary": "+0.61 food/s (Active — 3 Fields within 8 m. → ×2.00.)",
	}
	var hud_rows: Array[Dictionary] = InspectContentFormat.passive_income_function_rows(farm_def, hud_active)
	assert_true(str(hud_rows[0].get("detail", "")).contains("Live: +0.61 food/s (Active — 3 Fields within 8 m. → ×2.00.)."), "format_rate_line summary renders cleanly")
	var hud_inactive: Dictionary = {
		"active": false, "effective_rate": 0.0, "resource_kind": &"food", "field_count": 0,
		"summary": "+0.35 food/s (Inactive — No own completed Field within aura (Needs at least 1 own completed Field within 8 m).)",
	}
	var hud_inactive_rows: Array[Dictionary] = InspectContentFormat.passive_income_function_rows(farm_def, hud_inactive)
	assert_true(str(hud_inactive_rows[0].get("detail", "")).contains("Live: +0.35 food/s (Inactive — No own completed Field within aura"), "inactive HUD summary rendered")
	assert_eq(str(hud_inactive_rows[0].get("value", "")), "0 food /s · Inactive", "inactive HUD row reads zero")
	var mill_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.mill")
	var mill_live: Dictionary = {"resource_kind": "food", "active": true, "effective_rate": 0.9, "summary": "Active", "aura_summary": "2 own Fields within 8 m."}
	var mill_rows: Array[Dictionary] = InspectContentFormat.passive_income_function_rows(mill_def, mill_live)
	assert_true(str(mill_rows[0].get("value", "")).contains("+0.9 food /s · Active"), "food live row applied")
	assert_true(str(mill_rows[1].get("detail", "")).contains("Live: 2 own Fields within 8 m."), "aura summary reaches Field aura row")
	var gold_live: Dictionary = {"resource_kind": "gold", "active": true, "effective_rate": 0.33, "summary": "Trader active"}
	var mill_food_untouched: Array[Dictionary] = InspectContentFormat.passive_income_function_rows(mill_def, gold_live)
	assert_eq(str(mill_food_untouched[0].get("value", "")), "+0.6 food /s", "resource_kind gold leaves food row static")
	# HUD target contract: passive_income or live_passive_income key on building target.
	var market_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.market")
	if market_def != null and market_def.income_gold_per_second > 0.0:
		var market_page: Dictionary = InspectContentBuilder.build({
			"kind": &"building", "id": &"building.market",
			"passive_income": {"active": true, "effective_rate": 0.33, "summary": "Trader active — 1 Trader alive."},
		})
		var market_row: Dictionary = _row(market_page, "Passive income", "functions")
		assert_true(str(market_row.get("value", "")).contains("Active"), "target passive_income drives live row")
		assert_true(str(market_row.get("detail", "")).contains("Trader active"), "target summary rendered")
		var market_live_key: Dictionary = InspectContentBuilder.build({
			"kind": &"building", "id": &"building.market",
			"live_passive_income": {"active": false, "summary": "Needs a living Trader"},
		})
		assert_true(str(_row(market_live_key, "Passive income", "functions").get("detail", "")).contains("Needs a living Trader"), "live_passive_income alias supported")


func test_tooltip_gathering_label_only_with_passive_lines() -> void:
	var counts: Dictionary = ResourceHudRates.empty_worker_counts()
	assert_eq(
		ResourceHudRates.format_tooltip(&"food", 0.0, counts),
		"Food — +0 / min · no workers gathering",
		"legacy no-passive tooltip unchanged"
	)
	var passive: Array[String] = ["Farm: +0.7 food/s (Active)", "Mill: +0.9 food/s (Active)"]
	var extended: String = ResourceHudRates.format_tooltip(&"food", 0.0, counts, passive)
	assert_true(extended.begins_with("Food — Gathering: +0 / min (no workers gathering)\n"), "passive tooltip labels gathering component: %s" % extended)
	assert_true(extended.contains("Farm: +0.7 food/s"), "passive lines preserved")
	var worker_counts: Dictionary = ResourceHudRates.empty_worker_counts()
	worker_counts[&"food"] = {ResourceHudRates.GATHERING: 1, ResourceHudRates.DELIVERING: 0, ResourceHudRates.TOTAL: 1}
	var extended_workers: String = ResourceHudRates.format_tooltip(&"food", 90.0, worker_counts, passive)
	assert_true(extended_workers.begins_with("Food — Gathering: +90 / min · 1 worker (1 gathering, 0 delivering)\n"), "worker + passive tooltip labelled: %s" % extended_workers)
	var blanks: Array[String] = ["   ", ""]
	assert_eq(
		ResourceHudRates.format_tooltip(&"food", 0.0, counts, blanks),
		"Food — +0 / min · no workers gathering",
		"blank passive lines keep legacy output"
	)


func test_hero_active_skill_bar_and_class_unlock_naming_stay_consistent() -> void:
	var skill_defs: Dictionary = HeroSkillRules.load_skill_definitions()
	for hero_id: StringName in ALL_HERO_IDS:
		var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(hero_id)
		assert_not_null(hero, "%s hero definition loads" % String(hero_id))
		if hero == null:
			continue
		var skill_ids: Array[StringName] = HeroSkillRules.get_skill_ids_for_hero(hero_id)
		var skill_names: Array[String] = HeroSkillRules.get_skill_display_names(hero_id)
		assert_eq(skill_names.size(), skill_ids.size(), "%s skill-bar names match ids" % String(hero_id))
		for index: int in range(skill_ids.size()):
			var definition: AbilityDefinition = skill_defs.get(skill_ids[index]) as AbilityDefinition
			assert_not_null(definition, "%s skill %s resolves" % [String(hero_id), String(skill_ids[index])])
			if definition != null:
				assert_eq(skill_names[index], definition.display_name, "%s skill name comes from AbilityDefinition" % String(hero_id))
		var tree := HeroAbilityTree.new()
		tree.configure(hero)
		var entries: Array[Dictionary] = tree.get_entries()
		assert_greater(float(entries.size()), 0.0, "%s class abilities exist" % String(hero_id))
		for entry: Dictionary in entries:
			assert_eq(str(entry.get("category", "")), "class_ability", "%s entry marked class_ability" % String(hero_id))
			assert_eq(bool(entry.get("is_active_skill", true)), false, "%s entry marked non-skill-bar" % String(hero_id))
			var class_def: AbilityDefinition = InspectContentFormat.load_ability(entry.get("ability_id", &"") as StringName)
			if class_def != null:
				assert_eq(str(entry.get("display_name", "")), class_def.display_name, "%s class name matches definition" % String(hero_id))
		# Inspect page lists both groups with matching names and levels.
		var page: Dictionary = InspectContentBuilder.build({"kind": &"hero", "id": String(hero_id)})
		var text: String = InspectContentBuilder.flatten_page_text(page)
		assert_true(text.contains("Active skill bar"), "%s inspect names active skill bar" % String(hero_id))
		assert_true(text.contains("Class ability unlocks"), "%s inspect labels class ability unlocks" % String(hero_id))
		for skill_name: String in skill_names:
			assert_true(text.contains(skill_name), "%s inspect lists active skill %s" % [String(hero_id), skill_name])
		for entry: Dictionary in entries:
			var label: String = str(entry.get("display_name", ""))
			assert_true(text.contains("Level %d: %s" % [int(entry.get("unlock_level", 0)), label]), "%s inspect lists class unlock %s at its level" % [String(hero_id), label])
		assert_true(text.contains("usable from level 1"), "%s inspect distinguishes active skills from level unlocks" % String(hero_id))


func test_hero_rpg_service_progression_exposes_class_vs_active_contract() -> void:
	var world := Node.new()
	var service := SkirmishHeroRpgService.new()
	service.configure(world)
	var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(&"hero.aurelith_dawnmarshal")
	assert_not_null(hero, "nation hero definition")
	if hero != null:
		service.register_hero(1, hero)
		var progression: Dictionary = service.get_hero_progression(1)
		var active_names: Array = progression.get("active_skill_names", []) as Array
		assert_true(active_names.has("Warhorse") and active_names.has("Mend Allies") and active_names.has("Call Retinue") and active_names.has("Dawn Benediction"), "progression exposes all four active skill-bar names")
		var active_ids: Array = progression.get("active_skill_ids", []) as Array
		assert_eq(active_ids.size(), 4, "four active skill ids")
		var next_unlock: Dictionary = progression.get("next_unlock", {}) as Dictionary
		assert_eq(str(next_unlock.get("category", "")), "class_ability", "next_unlock marked class ability")
		assert_eq(bool(next_unlock.get("is_active_skill", true)), false, "next_unlock never claims to be a skill-bar skill")
		assert_eq(int(next_unlock.get("unlock_level", 0)), 2, "level 2 class unlock kept")
		assert_true(str(next_unlock.get("headline", "")).begins_with("Next class unlock: "), "headline wording names class unlock")
		assert_true(str(next_unlock.get("headline", "")).contains(str(next_unlock.get("display_name", ""))), "headline names the class ability")
		assert_true((progression.get("class_unlock_entries", []) as Array).size() >= 3, "class unlock entries exported")
		assert_true((progression.get("unlocked_abilities", []) as Array).size() >= 1, "backward-compatible unlocked_abilities kept")
		# Selection-row wording distinguishes next unlock as a class ability.
		var selection: Dictionary = {
			"hero_level": 2, "hero_max_level": 10, "hero_xp": 60, "hero_xp_to_next": 135,
			"hero_next_unlock_text": "Healing Aura (level 3)",
		}
		var rows: Array[Dictionary] = []
		InspectHeroRpgPages.append_selection_rows(selection, rows, false)
		var next_row: Dictionary = {}
		for row: Dictionary in rows:
			if str(row.get("label", "")) == "Next unlock (class ability)":
				next_row = row
		assert_eq(next_row.get("value", ""), "Healing Aura (level 3)", "selection keeps the unlock value")
		assert_true(str(next_row.get("detail", "")).contains("active hero skills in the Hero tab are usable from level 1"), "selection clarifies class vs active skills")
	world.free()
