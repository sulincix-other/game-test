extends "res://tests/framework/test_case.gd"
## Integration tests for nation-specific Worker wood/food cost presentation on
## the real SkirmishMatch composition. The Town Center Train tab must show and
## spend each nation's exact wood/food mix:
## Aurelith 15 wood + 35 food, Dunescar 50 food, Ironvale 35 wood + 15 food,
## Thornwood 50 wood. Stone and gold are never charged for Workers.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2
const WORKER_TILE: String = "unit.worker"
const COST_KINDS: Array[StringName] = [&"wood", &"stone", &"gold", &"food"]
const NATION_COSTS: Array[Array] = [
	[&"nation.aurelith", {&"wood": 15, &"food": 35}],
	[&"nation.dunescar", {&"food": 50}],
	[&"nation.ironvale", {&"wood": 35, &"food": 15}],
	[&"nation.thornwood", {&"wood": 50}],
]


func _spawn_match(player_nation: StringName) -> SkirmishMatch:
	MatchSetupState.reset()
	MatchSetupState.configure(player_nation, &"nation.ironvale", 4242, &"duel", {
		"auto_attack_enabled": false, "fog_of_war_enabled": false, "fog_start_explored": true,
	})
	MatchSetupState.resolve_and_store(4242)
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish_match.tscn loads")
	if packed == null:
		return null
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	var rig: RtsCameraController = match_scene.get_camera_rig()
	if rig != null:
		rig.edge_pan_enabled = false
	await wait_physics_frames(6)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	return match_scene


func _town_center(world: Variant) -> Variant:
	for building: Variant in world.call("get_buildings", PLAYER):
		if building == null or not is_instance_valid(building):
			continue
		var definition: Variant = building.get("definition")
		if definition != null and StringName(str(definition.get("building_id"))) == &"building.town_center":
			return building
	return null


func _normalized_cost(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for raw_kind: Variant in raw.keys():
		var kind: StringName = StringName(str(raw_kind))
		var raw_amount: Variant = raw[raw_kind]
		if not (raw_amount is int or raw_amount is float):
			continue
		var amount: int = int(raw_amount)
		if amount > 0:
			out[kind] = amount
	return out


func _res_amount(resources: Dictionary, kind: StringName) -> int:
	return int(resources.get(String(kind), resources.get(kind, 0)))


func _advance_queue_until_empty(world: Variant, building_entity_id: int, max_seconds: float) -> bool:
	var elapsed: float = 0.0
	while elapsed < max_seconds:
		var queue: Array = world.call("get_production_queue_entries", building_entity_id) as Array
		if queue.is_empty():
			return true
		world.call("advance", 0.25)
		elapsed += 0.25
	return (world.call("get_production_queue_entries", building_entity_id) as Array).is_empty()


func _strip_cost_icon_names(button: Button) -> Array[String]:
	var names: Array[String] = []
	var strip: HFlowContainer = button.get_node_or_null(^"CostStrip") as HFlowContainer
	if strip == null:
		return names
	for child: Node in strip.get_children():
		if child is TextureRect and String(child.name).begins_with("CostIcon_"):
			names.append(String(child.name))
	return names


func _format_cost_text(expected: Dictionary) -> String:
	var parts: Array[String] = []
	for kind: StringName in COST_KINDS:
		var amount: int = int(expected.get(kind, 0))
		if amount > 0:
			parts.append("%d %s" % [amount, String(kind)])
	return ", ".join(parts)


func _format_compact_text(expected: Dictionary) -> String:
	var suffix: Dictionary = {&"wood": "w", &"stone": "s", &"gold": "g", &"food": "f"}
	var parts: Array[String] = []
	for kind: StringName in COST_KINDS:
		var amount: int = int(expected.get(kind, 0))
		if amount > 0:
			parts.append("%d%s" % [amount, String(suffix[kind])])
	return " ".join(parts)


func _exercise_worker_training(match_scene: SkirmishMatch, nation_id: StringName, expected_cost: Dictionary) -> void:
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var selection: SkirmishSelection = match_scene.get_selection()
	var tag: String = String(nation_id)
	var cost_text: String = _format_cost_text(expected_cost)
	var compact_text: String = _format_compact_text(expected_cost)
	var town_center: Variant = _town_center(world)
	assert_not_null(town_center, "%s: own Town Center exists" % tag)
	if town_center == null:
		return
	assert_eq(StringName(str(world.call("get_player_nation_id", PLAYER))), nation_id, "%s: match uses the configured nation" % tag)
	selection.select_only(town_center)
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_eq(menu.get_context(), &"building", "%s: Town Center opens building context" % tag)
	assert_eq(menu.get_active_tab(), &"train", "%s: Train tab is default" % tag)
	assert_true(hud.get_train_button_ids().has(&"unit.worker"), "%s: Town Center trains Workers" % tag)
	assert_true(world.has_method("get_unit_cost"), "%s: world exposes get_unit_cost" % tag)
	var raw_cost: Variant = world.call("get_unit_cost", PLAYER, &"unit.worker")
	assert_true(raw_cost is Dictionary, "%s: get_unit_cost returns a Dictionary" % tag)
	var expected_norm: Dictionary = _normalized_cost(raw_cost as Dictionary if raw_cost is Dictionary else {})
	assert_eq(expected_norm, expected_cost, "%s: effective Worker cost is %s" % [tag, cost_text])
	for key: Variant in expected_cost.keys():
		assert_true(StringName(str(key)) == &"wood" or StringName(str(key)) == &"food", "%s: worker cost only uses wood/food" % tag)
	var tile: Button = hud.get_train_button(&"unit.worker")
	assert_not_null(tile, "%s: worker tile rendered" % tag)
	if tile == null:
		return
	var tip: String = hud.get_tile_tooltip(WORKER_TILE)
	assert_true(tip.contains("Cost: %s" % cost_text), "%s: tooltip carries nation mix (%s)" % [tag, tip])
	var expected_icons: Array[String] = []
	for kind: StringName in COST_KINDS:
		var amount: int = int(expected_cost.get(kind, 0))
		if amount <= 0:
			continue
		expected_icons.append("CostIcon_%s" % String(kind))
		var amount_label: Label = tile.find_child("CostAmount_%s" % String(kind), true, false) as Label
		assert_true(amount_label != null and amount_label.text == str(amount), "%s: cost strip amount %s=%d" % [tag, String(kind), amount])
	assert_eq(_strip_cost_icon_names(tile), expected_icons, "%s: cost strip shows the exact wood/food mix" % tag)
	if not expected_cost.has(&"stone"):
		assert_false(tip.contains("stone"), "%s: tooltip has no stone cost" % tag)
	if not expected_cost.has(&"gold"):
		assert_false(tip.contains("gold"), "%s: tooltip has no gold cost" % tag)
	var tile_cost_raw: Variant = hud.get_tile_data(WORKER_TILE).get("cost", {})
	assert_eq(
		_normalized_cost(tile_cost_raw as Dictionary if tile_cost_raw is Dictionary else {}),
		expected_cost, "%s: tile data cost uses the effective mix" % tag
	)
	assert_eq(
		hud.get_train_button_text(&"unit.worker"), "Train Worker (%s)" % cost_text,
		"%s: legacy label uses the effective mix" % tag
	)
	var tc_id: int = int(town_center.get("entity_id"))
	var clicks: int = 0
	while clicks < 12:
		var before: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
		var affordable: bool = true
		for kind: StringName in expected_cost.keys():
			if _res_amount(before, StringName(str(kind))) < int(expected_cost[kind]):
				affordable = false
		if not affordable:
			break
		assert_true(hud.press_train_button(&"unit.worker"), "%s: worker click %d accepted" % [tag, clicks + 1])
		var queued: Array = world.call("get_production_queue_entries", tc_id) as Array
		assert_eq(queued.size(), 1, "%s: click %d queues one entry" % [tag, clicks + 1])
		for raw_entry: Variant in queued:
			var entry: Dictionary = raw_entry as Dictionary if raw_entry is Dictionary else {}
			assert_eq(StringName(str(entry.get("unit_id", &""))), &"unit.worker", "%s: queued entry is a Worker" % tag)
		var after: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
		for other: StringName in COST_KINDS:
			var spent: int = int(expected_cost.get(other, 0))
			assert_eq(
				_res_amount(after, other), _res_amount(before, other) - spent,
				"%s: click %d spends exactly %d %s" % [tag, clicks + 1, spent, String(other)]
			)
		assert_true(
			_advance_queue_until_empty(world, tc_id, 30.0),
			"%s: trained Worker completes before the next click" % tag
		)
		match_scene.refresh_hud()
		await wait_physics_frames(2)
		clicks += 1
	assert_true(clicks >= 1, "%s: at least one Worker click trained" % tag)
	assert_true(clicks < 12, "%s: loop stopped on a drained wood/food pool" % tag)
	var drained_wallet: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	var missing_parts: Array[String] = []
	var grant: Dictionary = {}
	for kind: StringName in COST_KINDS:
		var need: int = int(expected_cost.get(kind, 0))
		if need <= 0:
			continue
		var have: int = _res_amount(drained_wallet, kind)
		if have < need:
			missing_parts.append("%d %s" % [need - have, String(kind)])
			grant[String(kind)] = need - have
	assert_false(missing_parts.is_empty(), "%s: at least one wood/food pool is below the Worker mix" % tag)
	assert_true(
		(world.call("get_production_queue_entries", tc_id) as Array).is_empty(),
		"%s: queue is empty before the dim check" % tag
	)
	var dim_tile: Button = hud.get_train_button(&"unit.worker")
	assert_not_null(dim_tile, "%s: worker tile still rendered after draining" % tag)
	if dim_tile == null:
		return
	assert_true(dim_tile.disabled, "%s: worker tile dims when either wood or food is short" % tag)
	assert_true(dim_tile.modulate.r < 0.75, "%s: dimmed worker tile darkened" % tag)
	var dim_tip: String = hud.get_tile_tooltip(WORKER_TILE)
	assert_true(dim_tip.contains("Need %s" % ", ".join(missing_parts)), "%s: tooltip names missing wood/food (%s)" % [tag, dim_tip])
	if not expected_cost.has(&"stone"):
		assert_false(dim_tip.contains("stone"), "%s: dim tooltip has no stone cost" % tag)
	if not expected_cost.has(&"gold"):
		assert_false(dim_tip.contains("gold"), "%s: dim tooltip has no gold cost" % tag)
	assert_false(hud.press_train_button(&"unit.worker"), "%s: dimmed worker click ignored" % tag)
	assert_true(
		(world.call("get_production_queue_entries", tc_id) as Array).is_empty(),
		"%s: ignored click queues nothing" % tag
	)
	world.call("grant_territory_income", PLAYER, grant)
	await wait_physics_frames(2)
	var bright_tile: Button = hud.get_train_button(&"unit.worker")
	assert_not_null(bright_tile, "%s: worker tile rendered after income" % tag)
	if bright_tile == null:
		return
	assert_false(bright_tile.disabled, "%s: world resource signal re-enables the worker tile" % tag)
	assert_true(hud.get_tile_tooltip(WORKER_TILE).contains("Click to train"), "%s: tooltip returns to ready state" % tag)
	assert_true(hud.press_train_button(&"unit.worker"), "%s: worker click accepted after income" % tag)
	await wait_physics_frames(1)
	assert_eq((world.call("get_production_queue_entries", tc_id) as Array).size(), 1, "%s: post-income click queues a Worker" % tag)


func test_aurelith_town_center_shows_and_spends_wood15_food35_worker_cost() -> void:
	var match_scene: SkirmishMatch = await _spawn_match(&"nation.aurelith")
	if match_scene == null:
		return
	await _exercise_worker_training(match_scene, &"nation.aurelith", {&"wood": 15, &"food": 35})


func test_dunescar_town_center_shows_and_spends_food50_worker_cost() -> void:
	var match_scene: SkirmishMatch = await _spawn_match(&"nation.dunescar")
	if match_scene == null:
		return
	await _exercise_worker_training(match_scene, &"nation.dunescar", {&"food": 50})


func test_ironvale_town_center_shows_and_spends_wood35_food15_worker_cost() -> void:
	var match_scene: SkirmishMatch = await _spawn_match(&"nation.ironvale")
	if match_scene == null:
		return
	await _exercise_worker_training(match_scene, &"nation.ironvale", {&"wood": 35, &"food": 15})


func test_thornwood_town_center_shows_and_spends_wood50_worker_cost() -> void:
	var match_scene: SkirmishMatch = await _spawn_match(&"nation.thornwood")
	if match_scene == null:
		return
	await _exercise_worker_training(match_scene, &"nation.thornwood", {&"wood": 50})
