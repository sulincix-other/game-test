extends "res://tests/framework/test_case.gd"
## Focused coverage for the 8-hero catalog and pre-match hero selection:
## catalog/validator integrity, MatchSetupState defaults/override/reset/consume,
## authoritative world spawning (player 1 chosen hero, enemy nation hero),
## HUD inspect reflection and the NationSelect hero picker UI.

const NATION_SELECT_SCENE: String = "res://scenes/menus/nation_select.tscn"
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const EIGHTH_HERO_ID: StringName = &"hero.stormcaller"
const HERO_MODELS: Array[StringName] = [
	&"hero.knight", &"hero.ranger", &"hero.rogue", &"hero.commander",
]


func before_each() -> void:
	MatchSetupState.reset()


func after_each() -> void:
	MatchSetupState.reset()


func test_catalog_has_eight_valid_distinct_heroes_and_nation_assignments() -> void:
	assert_eq(NationHeroCatalog.HERO_FILES.size(), 8, "catalog registers eight hero data files")
	var hero_ids: Array[StringName] = NationHeroCatalog.get_hero_ids()
	assert_eq(hero_ids.size(), 8, "catalog loads all eight valid heroes")
	assert_true(hero_ids.has(EIGHTH_HERO_ID), "new Stormcaller hero is registered")
	var names: Dictionary = {}
	var records: Array = []
	for hero_id: StringName in hero_ids:
		var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(hero_id)
		assert_not_null(hero, "hero definition loads for %s" % hero_id)
		if hero == null:
			continue
		assert_eq(hero.hero_id, hero_id, "hero_id matches catalog key %s" % hero_id)
		assert_eq(hero.validate().size(), 0, "%s validates: %s" % [hero_id, str(hero.validate())])
		assert_eq(String(NationHeroCatalog.HERO_FILES[hero_id]), "res://data/heroes/%s.tres" % String(hero_id).trim_prefix("hero."))
		assert_false(names.has(hero.display_name), "hero display names are unique: %s" % hero.display_name)
		names[hero.display_name] = true
		records.append({"path": String(NationHeroCatalog.HERO_FILES[hero_id]), "resource": hero})
		assert_eq(NationHeroCatalog.sanitize_hero_id(hero_id), hero_id, "catalog accepts %s" % hero_id)
		assert_eq(NationHeroCatalog.sanitize_hero_id(String(hero_id)), hero_id, "catalog accepts String %s" % hero_id)
	var validator: ContentValidator = ContentValidator.new()
	var report: Dictionary = validator.validate_loaded(records)
	assert_eq((report["errors"] as Array).size(), 0, "content validator accepts all eight hero resources: %s" % str(report["errors"]))
	# Existing four nation hero assignments stay intact.
	for pair: Array in [
		[&"nation.aurelith", &"hero.aurelith_dawnmarshal"],
		[&"nation.ironvale", &"hero.ironvale_warden"],
		[&"nation.dunescar", &"hero.dunescar_sandblade"],
		[&"nation.thornwood", &"hero.thornwood_huntmaster"],
	]:
		var nation_hero: HeroDefinition = NationHeroCatalog.get_nation_hero_definition_by_id(pair[0] as StringName)
		assert_not_null(nation_hero, "nation hero resolves for %s" % pair[0])
		if nation_hero != null:
			assert_eq(nation_hero.hero_id, pair[1], "nation %s keeps its hero" % pair[0])
	# The new eighth hero has a distinct, usable definition using existing content/model.
	var stormcaller: HeroDefinition = NationHeroCatalog.get_hero_definition(EIGHTH_HERO_ID)
	assert_not_null(stormcaller, "stormcaller definition loads")
	if stormcaller != null:
		assert_eq(stormcaller.display_name, "Stormcaller")
		assert_eq(stormcaller.hero_class, &"ranger")
		assert_true(HeroDefinition.VALID_HERO_CLASSES.has(stormcaller.hero_class), "stormcaller class is valid")
		assert_true(HERO_MODELS.has(stormcaller.model_key), "stormcaller uses an existing hero model key")
		assert_eq(stormcaller.ability_ids.size(), 4, "stormcaller carries four class abilities")
		for ability_id: StringName in stormcaller.ability_ids:
			var ability_path: String = "res://data/abilities/%s.tres" % String(ability_id).trim_prefix("ability.")
			assert_true(ResourceLoader.exists(ability_path), "ability exists: %s" % ability_id)
		assert_false(stormcaller.starting_relic_ids.is_empty(), "stormcaller starts with a relic")
		for relic_id: StringName in stormcaller.starting_relic_ids:
			var relic_path: String = "res://data/relics/%s.tres" % String(relic_id).trim_prefix("relic.")
			assert_true(ResourceLoader.exists(relic_path), "relic exists: %s" % relic_id)
		assert_true(stormcaller.has_ranged_attack(), "stormcaller has an aimed ranged attack")
	assert_eq(NationHeroCatalog.sanitize_hero_id(&"hero.missing"), &"", "unknown hero id rejected")
	assert_eq(NationHeroCatalog.sanitize_hero_id(""), &"", "empty hero id rejected")
	assert_eq(NationHeroCatalog.sanitize_hero_id(42), &"", "non-string hero id rejected")
	assert_false(NationHeroCatalog.is_valid_hero_id(&"hero.hacked"), "is_valid_hero_id rejects unknown ids")


func test_match_setup_state_hero_defaults_change_persistence_and_validation() -> void:
	assert_eq(MatchSetupState.get_player_hero_id(), &"hero.aurelith_dawnmarshal", "standalone default follows default nation hero")
	assert_false(MatchSetupState.has_explicit_player_hero(), "no explicit pick by default")
	assert_eq(MatchSetupState.resolve_player_hero_id(&"nation.ironvale"), &"hero.ironvale_warden", "auto hero follows nation")
	assert_true(MatchSetupState.set_player_hero_id(EIGHTH_HERO_ID), "valid explicit hero accepted")
	assert_true(MatchSetupState.has_explicit_player_hero(), "explicit flag set")
	assert_eq(MatchSetupState.get_explicit_player_hero_id(), EIGHTH_HERO_ID)
	assert_eq(MatchSetupState.resolve_player_hero_id(&"nation.dunescar"), EIGHTH_HERO_ID, "explicit pick overrides nation default")
	assert_false(MatchSetupState.set_player_hero_id(&"hero.not_a_hero"), "unknown explicit hero rejected")
	assert_eq(MatchSetupState.get_explicit_player_hero_id(), EIGHTH_HERO_ID, "rejected pick keeps previous choice")
	assert_true(MatchSetupState.set_player_hero_id(&""), "empty hero id clears back to auto")
	assert_false(MatchSetupState.has_explicit_player_hero(), "auto after clear")
	assert_eq(MatchSetupState.resolve_player_hero_id(&"nation.thornwood"), &"hero.thornwood_huntmaster", "auto follows new nation")
	# Options sanitizer accepts only catalog heroes and drops unknown values.
	var clean: Dictionary = MatchSetupState.sanitize_options({"player_hero_id": "hero.stormcaller", "extra": 1})
	assert_eq(String(clean["player_hero_id"]), "hero.stormcaller")
	assert_false(clean.has("extra"))
	for bad: Variant in ["hero.hacked", "", 42, true, null, [], {}]:
		var rejected: Dictionary = MatchSetupState.sanitize_options({"player_hero_id": bad})
		assert_eq(String(rejected["player_hero_id"]), "", "invalid option hero %s falls back to auto" % str(bad))
	assert_eq(MatchSetupState.sanitize_options({}).size(), MatchSetupState.OPTION_KEYS.size(), "defaults cover every option key")
	# Explicit pick persists through configure -> resolve -> consume -> restart consume.
	MatchSetupState.reset()
	assert_true(MatchSetupState.set_player_hero_id(EIGHTH_HERO_ID))
	MatchSetupState.configure(&"nation.ironvale", &"nation.dunescar", 42, &"duel")
	var resolved: Dictionary = MatchSetupState.resolve_and_store(42)
	assert_eq(resolved["player_nation_id"], &"nation.ironvale")
	assert_eq(resolved["player_hero_id"], EIGHTH_HERO_ID, "explicit hero resolved for start")
	assert_true(bool(resolved["player_hero_explicit"]))
	assert_eq(String((resolved["options"] as Dictionary)["player_hero_id"]), String(EIGHTH_HERO_ID), "options snapshot carries explicit hero")
	assert_eq(MatchSetupState.get_match_options_snapshot()["player_hero_id"], String(EIGHTH_HERO_ID))
	var consumed: Dictionary = MatchSetupState.consume()
	assert_eq(consumed["player_hero_id"], EIGHTH_HERO_ID, "consume returns explicit hero")
	assert_eq(String((consumed["options"] as Dictionary)["player_hero_id"]), String(EIGHTH_HERO_ID))
	var restart: Dictionary = MatchSetupState.consume()
	assert_eq(restart["player_hero_id"], EIGHTH_HERO_ID, "restart keeps chosen hero")
	# Auto selection rolls with the resolved nation hero (including random nation).
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.ironvale", &"nation.aurelith", 43, &"duel")
	var auto_resolved: Dictionary = MatchSetupState.resolve_and_store(43)
	assert_eq(auto_resolved["player_hero_id"], &"hero.ironvale_warden", "auto hero follows resolved nation")
	assert_false(bool(auto_resolved["player_hero_explicit"]))
	assert_eq(String((auto_resolved["options"] as Dictionary)["player_hero_id"]), "", "auto snapshot stores empty hero id")
	var auto_restart: Dictionary = MatchSetupState.consume()
	assert_eq(auto_restart["player_hero_id"], &"hero.ironvale_warden", "auto restart keeps nation hero")
	MatchSetupState.reset()
	assert_true(MatchSetupState.set_player_hero_id(EIGHTH_HERO_ID))
	MatchSetupState.configure(&"random", &"random", 11, &"duel")
	var random_resolved: Dictionary = MatchSetupState.resolve_and_store(11)
	assert_eq(random_resolved["player_hero_id"], EIGHTH_HERO_ID, "explicit hero persists across random nation roll")
	# Invalid option value is sanitized at configure and reset clears the pick.
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 1, &"duel", {"player_hero_id": "hero.cheat"})
	assert_eq(String((MatchSetupState.resolve_and_store(1)["options"] as Dictionary)["player_hero_id"]), "", "configure rejects forged hero option")
	MatchSetupState.set_player_hero_id(EIGHTH_HERO_ID)
	MatchSetupState.reset()
	assert_false(MatchSetupState.has_explicit_player_hero(), "reset clears explicit hero")
	assert_eq(MatchSetupState.get_player_hero_id(), &"hero.aurelith_dawnmarshal", "reset restores default nation hero")
	# Network-facing option validators stay compatible (no per-seat hero key added).
	assert_true(SkirmishClientContext.is_valid_match_options({"heroes_enabled": true}), "network client options unchanged")


func test_world_spawns_chosen_hero_for_player_one_and_enemy_keeps_nation_hero() -> void:
	var world: SkirmishWorld = await _make_world(
		{"auto_attack_enabled": false, "fog_of_war_enabled": false, "heroes_enabled": true,
		"player_hero_id": "hero.stormcaller"},
		{1: &"nation.aurelith", 2: &"nation.ironvale"}
	)
	assert_not_null(world, "world configured")
	if world == null:
		return
	assert_eq(world.get_player_hero_definition(1).hero_id, EIGHTH_HERO_ID, "configured player hero applies")
	assert_eq(world.get_player_hero_choice_id(1), EIGHTH_HERO_ID)
	# Server-side validation: forged option falls back to nation hero; enemy slot cannot override.
	world.set_match_options({"player_hero_id": "hero.hacked"})
	assert_eq(world.get_player_hero_choice_id(1), &"", "forged hero option sanitized to auto")
	assert_eq(world.get_player_hero_definition(1).hero_id, &"hero.aurelith_dawnmarshal", "invalid option falls back to nation hero")
	assert_true(world.set_player_hero_choice(1, EIGHTH_HERO_ID), "valid explicit hero choice accepted")
	assert_false(world.set_player_hero_choice(1, &"hero.hacked"), "invalid hero choice rejected")
	assert_eq(world.get_player_hero_definition(1).hero_id, EIGHTH_HERO_ID, "rejected choice keeps previous hero")
	assert_false(world.set_player_hero_choice(2, EIGHTH_HERO_ID), "enemy/AI slot cannot override nation hero")
	world.set_ai_enabled(false)
	world.start_match()
	var player_unit: SkirmishUnitEntity = world.get_hero_unit(1)
	var enemy_unit: SkirmishUnitEntity = world.get_hero_unit(2)
	assert_not_null(player_unit, "player 1 hero spawned")
	assert_not_null(enemy_unit, "enemy nation hero spawned")
	if player_unit != null:
		assert_eq(player_unit.definition.unit_id, EIGHTH_HERO_ID, "spawned unit uses chosen hero definition")
		assert_eq(player_unit.definition.display_name, "Stormcaller")
		assert_eq(player_unit.definition.model_key, &"hero.ranger", "chosen hero uses its model key")
		assert_eq(StringName(player_unit.get_meta(&"hero_id", &"")), EIGHTH_HERO_ID, "hero metadata carries chosen id")
		var progression: Dictionary = world.get_hero_progression(1)
		assert_eq(progression.get("hero_id", &""), EIGHTH_HERO_ID, "hero progression belongs to chosen hero")
		var relic_view: Dictionary = world.get_hero_relic(1)
		assert_eq(relic_view.get("hero_id", &""), EIGHTH_HERO_ID, "relic loadout belongs to chosen hero")
		assert_eq(relic_view.get("relic_id", &""), &"relic.mana_crystal", "chosen hero starting relic is equipped")
		var skills: Array[Dictionary] = world.get_hero_skills(1)
		assert_eq(skills.size(), HeroSkillRules.UNIVERSAL_SKILL_IDS.size(), "chosen non-nation hero gets universal skills")
		var recall_target: Dictionary = HudInspectTargets.resolve_for_tile(
			"recall_hero", {"action": &"recall_hero", "icon_key": &"action.hero"},
			{"world": world, "local_player_id": 1}
		)
		assert_eq(StringName(str(recall_target.get("kind", &""))), &"recall", "HUD recall tile resolves chosen hero")
		assert_eq(StringName(str(recall_target.get("id", &""))), EIGHTH_HERO_ID, "HUD reflects chosen hero definition")
	if enemy_unit != null:
		assert_eq(enemy_unit.definition.unit_id, &"hero.ironvale_warden", "enemy keeps its nation hero")
		assert_eq(world.get_player_hero_definition(2).hero_id, &"hero.ironvale_warden")
		assert_eq(StringName(enemy_unit.get_meta(&"hero_id", &"")), &"hero.ironvale_warden")
	# Auto mode (no option) spawns the player's nation hero.
	world.set_match_options({"player_hero_id": ""})
	assert_eq(world.get_player_hero_definition(1).hero_id, &"hero.aurelith_dawnmarshal", "auto uses player nation hero")


func test_nation_select_hero_picker_lists_defaults_updates_and_persists_explicit_pick() -> void:
	var scene: PackedScene = load(NATION_SELECT_SCENE) as PackedScene
	assert_not_null(scene, "nation select scene loads")
	if scene == null:
		return
	var nation_select: Control = scene.instantiate() as Control
	nation_select.set("navigation_enabled", false)
	add_root_node(nation_select)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var picker: PanelContainer = nation_select.call("get_hero_picker") as PanelContainer
	assert_not_null(picker, "hero picker panel exists")
	if picker != null:
		assert_true(picker.is_visible_in_tree(), "hero picker is visible")
	var hero_ids: Array[StringName] = NationHeroCatalog.get_hero_ids()
	assert_eq(hero_ids.size(), 8, "picker lists all eight catalog heroes")
	var buttons: Dictionary = nation_select.call("get_hero_buttons") as Dictionary
	assert_eq(buttons.size(), 8, "picker builds one button per hero")
	for hero_id: StringName in hero_ids:
		var button: Button = nation_select.call("get_hero_button", hero_id) as Button
		assert_not_null(button, "hero button exists for %s" % hero_id)
		if button != null:
			var hero: HeroDefinition = NationHeroCatalog.get_hero_definition(hero_id)
			assert_true(String(button.text).contains(hero.display_name), "button names %s" % hero_id)
			assert_true(String(button.text).contains(String(hero.hero_class).capitalize()), "button classes %s" % hero_id)
	assert_null(nation_select.call("get_hero_button", &"hero.missing"), "unknown hero button rejected")
	# Default follows nation card selection until the player explicitly picks.
	assert_true(bool(nation_select.call("select_player_choice", &"nation.ironvale")))
	assert_eq(StringName(nation_select.call("get_selected_player_hero_id")), &"hero.ironvale_warden", "default hero follows nation change")
	assert_true(String(nation_select.call("get_hero_value_text")).contains("Ironvale Warden"), "picker summary shows nation default")
	assert_true(bool(nation_select.call("select_player_choice", &"nation.thornwood")))
	assert_eq(StringName(nation_select.call("get_selected_player_hero_id")), &"hero.thornwood_huntmaster", "default updates again")
	assert_true(String(nation_select.call("get_status_text")).contains("Thornwood Huntmaster"), "status line includes default hero")
	# Clicking a hero button selects explicitly and stops auto-updating on nation change.
	var storm_button: Button = nation_select.call("get_hero_button", EIGHTH_HERO_ID) as Button
	assert_not_null(storm_button, "Stormcaller button exists")
	if storm_button != null:
		storm_button.emit_signal(&"pressed")
	assert_true(MatchSetupState.has_explicit_player_hero(), "button click explicitly selects hero")
	assert_eq(StringName(nation_select.call("get_selected_player_hero_id")), EIGHTH_HERO_ID)
	assert_eq(MatchSetupState.get_explicit_player_hero_id(), EIGHTH_HERO_ID, "selection stored in MatchSetupState")
	assert_false(bool(nation_select.call("select_player_hero_id", &"hero.missing")), "picker rejects unknown hero")
	assert_eq(MatchSetupState.get_explicit_player_hero_id(), EIGHTH_HERO_ID, "rejected pick keeps current hero")
	assert_true(bool(nation_select.call("select_player_choice", &"nation.dunescar")))
	assert_eq(StringName(nation_select.call("get_selected_player_hero_id")), EIGHTH_HERO_ID, "explicit hero survives nation change")
	assert_true(String(nation_select.call("get_hero_value_text")).contains("Stormcaller"))
	# Auto button clears explicit pick and restores nation default.
	var auto_button: Button = picker.find_child("HeroAutoButton", true, false) as Button if picker != null else null
	assert_not_null(auto_button, "auto/nation-default button exists")
	if auto_button != null:
		auto_button.emit_signal(&"pressed")
	assert_false(MatchSetupState.has_explicit_player_hero(), "auto button clears explicit hero")
	assert_eq(StringName(nation_select.call("get_selected_player_hero_id")), &"hero.dunescar_sandblade", "auto restores current nation hero")
	assert_true(bool(nation_select.call("select_player_choice", &"nation.aurelith")))
	assert_eq(StringName(nation_select.call("get_selected_player_hero_id")), &"hero.aurelith_dawnmarshal", "auto follows nation to Aurelith")
	# Start with an explicit pick stores and resolves it for the match scene.
	assert_true(bool(nation_select.call("select_player_hero_id", EIGHTH_HERO_ID)))
	assert_true(bool(nation_select.call("press_start")), "start resolves setup")
	assert_true(String(nation_select.call("get_status_text")).contains("Stormcaller"), "start status includes chosen hero")
	assert_eq(MatchSetupState.get_player_hero_id(), EIGHTH_HERO_ID, "started setup resolves chosen hero")
	var consumed: Dictionary = MatchSetupState.consume()
	assert_eq(consumed["player_hero_id"], EIGHTH_HERO_ID, "match scene consume receives chosen hero")
	assert_eq(String((consumed["options"] as Dictionary)["player_hero_id"]), String(EIGHTH_HERO_ID), "match options carry chosen hero")


func _make_world(options: Dictionary, nations: Dictionary) -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	assert_not_null(map, "test valley instantiates")
	if map == null:
		return null
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "HeroSelectionTestWorld"
	add_root_node(world)
	world.configure(map, nations, options)
	world.set_physics_process(false)
	return world
