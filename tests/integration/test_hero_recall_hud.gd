extends "res://tests/framework/test_case.gd"
## Integration tests for the Town Center Hero tab recall flow on the real
## SkirmishMatch + SkirmishWorld composition:
## - completed own Town Center exposes the Hero tab; hero alive disables the
##   recall tile with "Hero is alive",
## - hero death keeps the tile on the Hero tab and shows the cost strip; with
##   no resources the tile is disabled with a "Need ..." state text and the
##   recall request is rejected with feedback and no deduction,
## - granting the recall cost enables the tile; pressing it deducts gold/food,
##   spawns the hero beside the Town Center, logs the world feedback and
##   disables the tile again with "Hero is alive".

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale")
	MatchSetupState.resolve_and_store(4242)
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish_match.tscn must load")
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	match_scene.get_camera_rig().edge_pan_enabled = false
	await wait_physics_frames(6)
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	return match_scene


func _own_town_center(world: Variant) -> Variant:
	for building: Variant in world.call("get_buildings", PLAYER):
		if building == null or not is_instance_valid(building):
			continue
		var definition: Variant = building.call("get_definition")
		if definition != null and StringName(str(definition.get("building_id"))) == &"building.town_center":
			if bool(building.call("is_constructed")):
				return building
	return null


func _inventory(world: Variant, player_id: int) -> ResourceInventory:
	var economies: Variant = world.get("_economies")
	if economies is Dictionary:
		return (economies as Dictionary).get(player_id) as ResourceInventory
	return null


func _grant_resources(world: Variant, player_id: int, amounts: Dictionary) -> void:
	var inventory: ResourceInventory = _inventory(world, player_id)
	if inventory == null:
		return
	for key: Variant in amounts.keys():
		var amount: int = roundi(float(amounts[key]))
		if amount > 0:
			inventory.add(StringName(String(key)), amount)


func _settle() -> void:
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	await wait_physics_frames(2)


func _select_tc_and_hero_tab(match_scene: SkirmishMatch, town_center: Variant) -> SkirmishCommandMenu:
	match_scene.get_selection().select_only(town_center)
	match_scene.refresh_hud()
	await _settle()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	if menu.get_active_tab() != &"hero":
		menu.tab_selected.emit(&"hero")
		await _settle()
	return menu


func test_hero_recall_flow_from_town_center_hero_tab() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var town_center: Variant = _own_town_center(world)
	assert_not_null(town_center, "own completed Town Center exists")
	if town_center == null:
		return
	var hero: Variant = world.call("get_hero_unit", PLAYER)
	assert_not_null(hero, "own nation hero spawned at match start")
	if hero == null:
		return
	var hero_name: String = str(hero.call("get_display_name"))
	var menu: SkirmishCommandMenu = await _select_tc_and_hero_tab(match_scene, town_center)
	assert_true(menu.get_context() == &"building", "Town Center uses building context")
	assert_true(menu.get_tab_ids().has(&"hero"), "completed Town Center exposes the Hero tab")
	assert_eq(menu.get_active_tab(), &"hero", "Hero tab selected")
	assert_eq(hud.get_hero_recall_tile_id(), "recall_hero", "recall tile id exposed")
	assert_eq(menu.get_all_tile_ids(), ["recall_hero"], "Hero tab shows the recall tile")
	# Hero alive: tile is disabled and names the alive state.
	var alive_data: Dictionary = hud.get_tile_data("recall_hero")
	assert_true(bool(alive_data.get("disabled", false)), "recall tile disabled while hero is alive")
	assert_eq(String(alive_data.get("state_text", "")), "Hero is alive", "alive state text")

	# Kill the hero through the authoritative world; the world emits hero_died.
	world.call("_apply_damage_to_entity", hero, 100000.0)
	await _settle()
	assert_true(bool(world.call("has_fallen_hero", PLAYER)), "hero death marks the hero fallen")
	assert_null(world.call("get_hero_unit", PLAYER), "fallen hero has no live unit")
	if menu.get_active_tab() != &"hero":
		menu.tab_selected.emit(&"hero")
		await _settle()
	var cost_raw: Variant = world.call("get_hero_recall_cost", PLAYER)
	var cost: Dictionary = cost_raw as Dictionary if cost_raw is Dictionary else {}
	var gold_cost: int = int(cost.get("gold", 0))
	var food_cost: int = int(cost.get("food", 0))
	assert_true(gold_cost > 0 and food_cost > 0, "recall cost has positive gold and food")
	var fallen_data: Dictionary = hud.get_tile_data("recall_hero")
	assert_eq(fallen_data.get("cost"), cost, "tile cost strip mirrors the world recall cost")
	assert_eq(String(fallen_data.get("name", "")), "%s Recall" % hero_name, "tile names the fallen hero")

	# Drain gold and food so the recall is unaffordable.
	var inventory: ResourceInventory = _inventory(world, PLAYER)
	assert_not_null(inventory, "player resource inventory exists")
	if inventory == null:
		return
	var drain: Dictionary = {}
	for kind: String in ["gold", "food"]:
		var have: int = inventory.get_amount(StringName(kind))
		if have > 0:
			drain[kind] = have
	if not drain.is_empty():
		inventory.spend_cost(drain)
	match_scene.refresh_hud()
	await _settle()
	var poor_data: Dictionary = hud.get_tile_data("recall_hero")
	assert_true(bool(poor_data.get("disabled", false)), "unaffordable recall tile is disabled")
	var need_text: String = "Need %d gold, %d food" % [gold_cost, food_cost]
	assert_eq(String(poor_data.get("state_text", "")), need_text, "missing-resource state names both needs")
	assert_true(hud.get_tile_tooltip("recall_hero").contains(need_text), "tooltip repeats the missing-resource state")
	var gold_before_reject: int = inventory.get_amount(&"gold")
	var food_before_reject: int = inventory.get_amount(&"food")
	# Pressing the recall intent directly (disabled buttons ignore real clicks)
	# must be rejected by the server without deducting anything.
	hud.hero_recall_requested.emit()
	await _settle()
	assert_null(world.call("get_hero_unit", PLAYER), "rejected recall spawns no hero")
	assert_eq(inventory.get_amount(&"gold"), gold_before_reject, "rejected recall deducts no gold")
	assert_eq(inventory.get_amount(&"food"), food_before_reject, "rejected recall deducts no food")
	assert_true(hud.is_feedback_visible() and hud.is_feedback_error(), "rejected recall shows error feedback")
	assert_true(hud.get_feedback_text().contains("Not enough resources"), "rejected feedback explains the missing resources (%s)" % hud.get_feedback_text())
	assert_true(bool(world.call("has_fallen_hero", PLAYER)), "hero stays fallen after rejected recall")

	# Grant the exact cost: the live refresh enables the tile.
	_grant_resources(world, PLAYER, {"gold": gold_cost, "food": food_cost})
	match_scene.refresh_hud()
	await _settle()
	var ready_data: Dictionary = hud.get_tile_data("recall_hero")
	assert_false(bool(ready_data.get("disabled", true)), "affordable recall tile is enabled")
	assert_false(bool(ready_data.get("dim", true)), "affordable recall tile is not dimmed")
	assert_eq(String(ready_data.get("state_text", "")), "Recall to Town Center", "ready state text")
	var gold_before: int = inventory.get_amount(&"gold")
	var food_before: int = inventory.get_amount(&"food")
	var tile_button: Button = hud.get_tile_button("recall_hero")
	assert_not_null(tile_button, "recall tile button exists")
	if tile_button == null:
		return
	tile_button.pressed.emit()
	await _settle()
	var recalled: Variant = world.call("get_hero_unit", PLAYER)
	assert_not_null(recalled, "successful recall spawns the hero")
	assert_false(bool(world.call("has_fallen_hero", PLAYER)), "fallen state cleared after recall")
	assert_eq(inventory.get_amount(&"gold"), gold_before - gold_cost, "recall deducted gold once")
	assert_eq(inventory.get_amount(&"food"), food_before - food_cost, "recall deducted food once")
	if recalled != null:
		var distance: float = (recalled as Node3D).global_position.distance_to((town_center as Node3D).global_position)
		assert_true(distance < 12.0, "recalled hero spawns beside the Town Center (%.2f m)" % distance)
	assert_true(hud.is_feedback_visible() and not hud.is_feedback_error(), "recall shows success feedback")
	var expected_feedback: String = "%s recalled at the Town Center." % hero_name
	assert_eq(hud.get_feedback_text(), expected_feedback, "world feedback names the recalled hero")
	var log_text: String = "\n".join(hud.get_combat_log_entry_texts())
	assert_true(log_text.contains(expected_feedback), "own recall feedback is logged (%s)" % log_text)
	await _settle()
	var after_data: Dictionary = hud.get_tile_data("recall_hero")
	if menu.get_active_tab() == &"hero":
		assert_true(bool(after_data.get("disabled", false)), "recall tile disables again once the hero is alive")
		assert_eq(String(after_data.get("state_text", "")), "Hero is alive", "state returns to Hero is alive")
