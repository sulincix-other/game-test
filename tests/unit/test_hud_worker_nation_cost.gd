extends "res://tests/framework/test_case.gd"
## Unit tests for nation-specific Worker training cost presentation in the HUD:
## the Train tab reads the effective per-player wood/food cost mix from
## world.get_unit_cost, renders every positive wood/food icon/amount/tooltip/need
## text, checks affordability against the whole mix, refreshes on wallet changes
## and falls back to the static definition cost when the world has no getter.

const HUD_SCENE_PATH: String = "res://scenes/ui/skirmish_hud.tscn"
const COST_KINDS: Array[StringName] = [&"wood", &"stone", &"gold", &"food"]
const WORKER_TILE_ID: String = "unit.worker"
const MILITIA_TILE_ID: String = "unit.militia"


class StubBuilding extends Node:
	var definition: Variant = null
	var constructed: bool = true
	var entity_id: int = 5

	func is_alive() -> bool:
		return true

	func is_constructed() -> bool:
		return constructed

	func get_definition() -> Variant:
		return definition


class BaseStubWorld extends Node3D:
	var nation_ids: Dictionary = {1: &"nation.aurelith", 2: &"nation.dunescar"}

	func get_building_definition(building_id: StringName) -> Variant:
		return SkirmishContentRegistry.get_building_definition(building_id)

	func get_unit_definition(unit_id: StringName) -> Variant:
		return SkirmishContentRegistry.get_unit_definition(unit_id)

	func get_technology_definition(tech_id: StringName) -> Variant:
		return SkirmishContentRegistry.get_technology_definition(tech_id)

	func get_technologies_for_building(_building_id: StringName) -> Array[StringName]:
		return []

	func get_player_nation_id(player_id: int) -> StringName:
		return nation_ids.get(player_id, &"nation.aurelith") as StringName

	func is_unit_unlocked(_player_id: int, _unit_id: StringName) -> bool:
		return true

	func is_building_unlocked(_player_id: int, _building_id: StringName) -> bool:
		return true

	func get_unlocking_age_definition(_item_id: StringName) -> Variant:
		return {"display_name": "Feudal Age"}

	func get_building_role_summary(_building_id: StringName) -> String:
		return ""

	func can_build_building(_player_id: int, _building_id: StringName, _include_cost: bool = true) -> Dictionary:
		return {"ok": true, "reason": &"ok", "missing_prerequisites": []}

	func get_age_host_building_id(_player_id: int) -> StringName:
		return &"building.town_center"


class NationCostWorld extends BaseStubWorld:
	var worker_costs: Dictionary = {}
	var cost_calls: Array[Dictionary] = []
	var use_raw_override: bool = false
	var raw_override: Variant = null

	func get_unit_cost(player_id: int, unit_id: StringName) -> Variant:
		cost_calls.append({"player_id": player_id, "unit_id": unit_id})
		if use_raw_override:
			return raw_override
		if unit_id == &"unit.worker":
			var per_player: Variant = worker_costs.get(player_id, null)
			if per_player is Dictionary:
				return (per_player as Dictionary).duplicate(true)
			return {}
		var definition: Variant = get_unit_definition(unit_id)
		if definition != null and definition.has_method("get_cost"):
			var raw: Variant = definition.call("get_cost")
			if raw is Dictionary:
				return (raw as Dictionary).duplicate(true)
		return {}


func _spawn_hud(world: Node3D) -> SkirmishHud:
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	world.name = "StubWorld"
	add_root_node(world)
	await wait_physics_frames(2)
	hud.configure(world)
	return hud


func _building_context(building_id: StringName, entity_id: int = 5) -> Dictionary:
	return {
		"empty": false, "kind": "building", "owner": "own",
		"context_key": "building:%d:1" % entity_id,
		"icon_key": building_id, "kicker": "Your Building", "title": "Town Center",
		"hp_current": 400.0, "hp_max": 400.0, "health_text": "HP 400 / 400",
		"status": "Operational", "has_own_worker": false,
		"building_id": building_id, "building_entity_id": entity_id,
		"constructed": true, "build_progress": 1.0, "show_focus": true,
	}


func _show_train(hud: SkirmishHud, unit_ids: Array[StringName] = [&"unit.worker"]) -> StubBuilding:
	var stub := StubBuilding.new()
	stub.entity_id = 5
	stub.definition = {
		"building_id": &"building.town_center", "display_name": "Town Center",
		"trains": unit_ids,
	}
	add_root_node(stub)
	hud.set_selection_context(_building_context(&"building.town_center", 5))
	hud.show_train_options(stub)
	return stub


func _wallet(amounts: Dictionary) -> Array[int]:
	return [
		int(amounts.get(&"wood", 0)), int(amounts.get(&"stone", 0)),
		int(amounts.get(&"gold", 0)), int(amounts.get(&"food", 0)),
	]


func _apply_wallet(hud: SkirmishHud, amounts: Dictionary) -> void:
	var values: Array[int] = _wallet(amounts)
	hud.update_resources(values[0], values[1], values[2], values[3])


func _strip_cost_icon_names(button: Button) -> Array[String]:
	var names: Array[String] = []
	var strip: HFlowContainer = button.get_node_or_null(^"CostStrip") as HFlowContainer
	if strip == null:
		return names
	for child: Node in strip.get_children():
		if child is TextureRect and String(child.name).begins_with("CostIcon_"):
			names.append(String(child.name))
	return names


func _format_cost(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for kind: StringName in COST_KINDS:
		var amount: int = int(cost.get(kind, cost.get(String(kind), 0)))
		if amount > 0:
			parts.append("%d %s" % [amount, String(kind)])
	return ", ".join(parts)


func _tooltip_state(tip: String) -> String:
	var lines: PackedStringArray = tip.split("\n")
	return lines[lines.size() - 1] if lines.size() > 0 else ""


func test_format_helpers_render_wood_food_mixes_without_zero_entries() -> void:
	assert_eq(SkirmishHudFormat.format_cost({&"wood": 15, &"food": 35}), "15 wood, 35 food", "mixed cost")
	assert_eq(SkirmishHudFormat.format_cost({&"food": 50}), "50 food", "food-only cost")
	assert_eq(SkirmishHudFormat.format_cost({&"wood": 50}), "50 wood", "wood-only cost")
	assert_eq(SkirmishHudFormat.format_cost({&"wood": 15, &"stone": 0, &"gold": 0, &"food": 35}), "15 wood, 35 food", "zero entries never render")
	assert_eq(SkirmishHudFormat.format_compact_cost({&"wood": 15, &"food": 35}), "15w 35f", "mixed compact suffix")
	assert_eq(SkirmishHudFormat.format_compact_cost({&"food": 50}), "50f", "food compact suffix")
	assert_eq(SkirmishHudFormat.format_compact_cost({&"wood": 50}), "50w", "wood compact suffix")
	var tip: String = SkirmishHudFormat.format_tile_tooltip("Worker", {&"wood": 15, &"food": 35}, "Gathers resources.", "Need 5 wood, 10 food")
	assert_true(tip.contains("Cost: 15 wood, 35 food"), "tooltip renders the wood/food mix")
	assert_true(tip.contains("Need 5 wood, 10 food"), "tooltip renders multi-resource need text")
	assert_false(tip.contains("stone"), "tooltip has no leftover stone cost")
	assert_false(tip.contains("gold"), "tooltip has no leftover gold cost")
	var entries: Array[Dictionary] = SkirmishHudFormat.get_cost_entries({&"wood": 15, &"stone": 0, &"gold": 0, &"food": 35})
	assert_eq(entries.size(), 2, "only positive entries become cost badges")
	assert_eq(entries[0].get("kind"), &"wood", "first badge is wood")
	assert_eq(int(entries[0].get("amount", 0)), 15, "wood badge amount")
	assert_eq(entries[1].get("kind"), &"food", "second badge is food")
	assert_eq(int(entries[1].get("amount", 0)), 35, "food badge amount")


func test_worker_tile_uses_exact_wood_food_mix_costs() -> void:
	var world := NationCostWorld.new()
	var hud: SkirmishHud = await _spawn_hud(world)
	hud.update_population(0, 10)
	_show_train(hud)
	var clicked: Array[StringName] = []
	hud.train_button_pressed.connect(func(unit_id: StringName) -> void: clicked.append(unit_id))
	var cases: Array[Dictionary] = [
		{&"wood": 50},
		{&"food": 50},
		{&"wood": 15, &"food": 35},
		{&"wood": 35, &"food": 15},
	]
	for cost: Dictionary in cases:
		clicked.clear()
		world.worker_costs = {1: cost}
		_apply_wallet(hud, cost)
		await wait_physics_frames(1)
		var label: String = _format_cost(cost)
		var button: Button = hud.get_train_button(&"unit.worker")
		assert_not_null(button, "%s: worker tile rendered" % label)
		assert_false(button.disabled, "%s: worker affordable with the exact mix" % label)
		assert_almost_eq(button.modulate.r, 1.0, 0.01, "%s: affordable tile at full brightness" % label)
		var tip: String = hud.get_tile_tooltip(WORKER_TILE_ID)
		assert_true(tip.contains("Cost: %s" % label), "%s: tooltip carries the mix (%s)" % [label, tip])
		assert_true(tip.contains("Click to train"), "%s: tooltip reports ready state" % label)
		assert_false(tip.contains("stone"), "%s: tooltip has no stone cost" % label)
		assert_false(tip.contains("gold"), "%s: tooltip has no gold cost" % label)
		var expected_icons: Array[String] = []
		for kind: StringName in COST_KINDS:
			var amount: int = int(cost.get(kind, 0))
			if amount <= 0:
				continue
			expected_icons.append("CostIcon_%s" % String(kind))
			var amount_label: Label = button.find_child("CostAmount_%s" % String(kind), true, false) as Label
			assert_true(amount_label != null and amount_label.text == str(amount), "%s: cost strip amount %s=%d" % [label, String(kind), amount])
		assert_eq(_strip_cost_icon_names(button), expected_icons, "%s: cost strip shows the exact mix" % label)
		var tile_cost: Dictionary = hud.get_tile_data(WORKER_TILE_ID).get("cost", {}) as Dictionary
		assert_eq(tile_cost.size(), cost.size(), "%s: tile data cost has %d entries" % [label, cost.size()])
		for kind: StringName in COST_KINDS:
			if int(cost.get(kind, 0)) > 0:
				assert_eq(int(tile_cost.get(kind, tile_cost.get(String(kind), 0))), int(cost[kind]), "%s: tile data %s" % [label, String(kind)])
		assert_eq(hud.get_train_button_text(&"unit.worker"), "Train Worker (%s)" % label, "%s: legacy label uses the mix" % label)
		var last_call: Dictionary = world.cost_calls[world.cost_calls.size() - 1]
		assert_eq(int(last_call.get("player_id", 0)), 1, "%s: world cost queried for local player" % label)
		assert_eq(last_call.get("unit_id", &""), &"unit.worker", "%s: world cost queried for worker" % label)
		assert_true(hud.press_train_button(&"unit.worker"), "%s: affordable worker click accepted" % label)
		assert_eq(clicked, [&"unit.worker"], "%s: train intent emitted" % label)


func test_worker_tile_mixed_cost_requires_both_wood_and_food() -> void:
	var world := NationCostWorld.new()
	var hud: SkirmishHud = await _spawn_hud(world)
	hud.update_population(0, 10)
	_show_train(hud)
	var clicked: Array[StringName] = []
	hud.train_button_pressed.connect(func(unit_id: StringName) -> void: clicked.append(unit_id))
	world.worker_costs = {1: {&"wood": 15, &"food": 35}}
	# Plenty of food, short wood by 5: dim, need names only wood.
	_apply_wallet(hud, {&"wood": 10, &"stone": 500, &"gold": 500, &"food": 500})
	await wait_physics_frames(1)
	var button: Button = hud.get_train_button(&"unit.worker")
	assert_true(button.disabled, "mixed cost dims when wood is short despite food")
	assert_true(button.modulate.r < 0.75, "dimmed mixed tile darkened")
	var tip: String = hud.get_tile_tooltip(WORKER_TILE_ID)
	assert_eq(_tooltip_state(tip), "Need 5 wood", "state line names wood shortfall only (%s)" % tip)
	assert_false(hud.press_train_button(&"unit.worker"), "dim mixed click ignored")
	assert_eq(clicked.size(), 0, "no intent from dim mixed click")
	# Plenty of wood, short food by 10: dim, need names only food.
	_apply_wallet(hud, {&"wood": 500, &"stone": 500, &"gold": 500, &"food": 25})
	await wait_physics_frames(1)
	button = hud.get_train_button(&"unit.worker")
	assert_true(button.disabled, "mixed cost dims when food is short despite wood")
	tip = hud.get_tile_tooltip(WORKER_TILE_ID)
	assert_eq(_tooltip_state(tip), "Need 10 food", "state line names food shortfall only (%s)" % tip)
	# Short both: need lists both in wood/food order.
	_apply_wallet(hud, {&"wood": 10, &"stone": 500, &"gold": 500, &"food": 30})
	await wait_physics_frames(1)
	button = hud.get_train_button(&"unit.worker")
	assert_true(button.disabled, "mixed cost dims when both are short")
	tip = hud.get_tile_tooltip(WORKER_TILE_ID)
	assert_eq(_tooltip_state(tip), "Need 5 wood, 5 food", "state line names both shortfalls in order (%s)" % tip)
	# Live food update while wood covers its share brightens the tile.
	_apply_wallet(hud, {&"wood": 15, &"stone": 0, &"gold": 0, &"food": 20})
	await wait_physics_frames(1)
	assert_true(hud.get_train_button(&"unit.worker").disabled, "mixed cost stays dim below food share")
	hud.update_food(35)
	await wait_physics_frames(1)
	button = hud.get_train_button(&"unit.worker")
	assert_false(button.disabled, "mixed cost brightens once both wood and food cover the mix")
	tip = hud.get_tile_tooltip(WORKER_TILE_ID)
	assert_true(tip.contains("Cost: 15 wood, 35 food"), "tooltip shows the full mix (%s)" % tip)
	assert_true(hud.press_train_button(&"unit.worker"), "affordable mixed click accepted")
	assert_eq(clicked, [&"unit.worker"], "mixed train intent emitted")
	# Pure food still uses the dedicated food refresh channel.
	clicked.clear()
	world.worker_costs = {1: {&"food": 50}}
	_apply_wallet(hud, {&"wood": 500, &"stone": 500, &"gold": 500, &"food": 20})
	await wait_physics_frames(1)
	assert_true(hud.get_train_button(&"unit.worker").disabled, "food-only cost dims below 50 food")
	assert_true(hud.get_tile_tooltip(WORKER_TILE_ID).contains("Need 30 food"), "food-only need text tracks live food")
	hud.update_food(50)
	await wait_physics_frames(1)
	assert_false(hud.get_train_button(&"unit.worker").disabled, "food-only cost brightens at 50 food")
	assert_true(hud.press_train_button(&"unit.worker"), "food-only affordable click accepted")
	assert_eq(clicked, [&"unit.worker"], "food-only train intent emitted")


func test_non_worker_train_cost_ignores_nation_worker_mix() -> void:
	var world := NationCostWorld.new()
	var hud: SkirmishHud = await _spawn_hud(world)
	hud.update_population(0, 10)
	_show_train(hud, [&"unit.worker", &"unit.militia"])
	var clicked: Array[StringName] = []
	hud.train_button_pressed.connect(func(unit_id: StringName) -> void: clicked.append(unit_id))
	var militia_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.militia")
	assert_not_null(militia_def, "militia definition registered")
	var base_cost: Dictionary = militia_def.get_cost()
	# Wallet holds exactly the dynamic base cost of the militia.
	var wallet: Dictionary = {}
	for raw_kind: Variant in base_cost.keys():
		var kind: StringName = StringName(str(raw_kind))
		var amount: int = int(base_cost[raw_kind])
		if amount > 0 and COST_KINDS.has(kind):
			wallet[kind] = amount
	# Worker nation cost asks for 50 more wood and 50 more food than the wallet
	# holds, so the non-worker tile must stay affordable and unchanged.
	var owned_wood: int = int(wallet.get(&"wood", 0))
	var owned_food: int = int(wallet.get(&"food", 0))
	world.worker_costs = {1: {&"wood": owned_wood + 50, &"food": owned_food + 50}}
	_apply_wallet(hud, wallet)
	await wait_physics_frames(1)
	var worker_button: Button = hud.get_train_button(&"unit.worker")
	assert_true(worker_button.disabled, "Worker stays dim while wood/food are below its nation mix")
	assert_true(
		hud.get_tile_tooltip(WORKER_TILE_ID).contains("Need 50 wood, 50 food"),
		"Worker tooltip names the wood/food shortfall"
	)
	var militia_button: Button = hud.get_train_button(&"unit.militia")
	assert_false(militia_button.disabled, "Militia tile keeps its base cost and is affordable")
	var militia_tip: String = hud.get_tile_tooltip(MILITIA_TILE_ID)
	assert_true(
		militia_tip.contains("Cost: %s" % SkirmishHudFormat.format_cost(base_cost)),
		"Militia tooltip keeps the definition cost (%s)" % militia_tip
	)
	assert_true(hud.get_train_button_text(&"unit.militia").contains(SkirmishHudFormat.format_cost(base_cost)), "legacy militia label keeps base cost")
	assert_true(hud.press_train_button(&"unit.militia"), "affordable militia click accepted")
	assert_eq(clicked, [&"unit.militia"], "militia train intent emitted")


func test_local_player_id_lookup_and_unusable_world_payload_fallback() -> void:
	var world := NationCostWorld.new()
	var hud: SkirmishHud = await _spawn_hud(world)
	hud.update_population(0, 10)
	hud.set_local_player_id(2)
	world.worker_costs = {1: {&"food": 50}, 2: {&"wood": 15, &"food": 35}}
	_show_train(hud)
	_apply_wallet(hud, {&"wood": 15, &"food": 35})
	await wait_physics_frames(1)
	assert_true(hud.get_tile_tooltip(WORKER_TILE_ID).contains("Cost: 15 wood, 35 food"), "local player 2 reads its own nation mix")
	var last_call: Dictionary = world.cost_calls[world.cost_calls.size() - 1]
	assert_eq(int(last_call.get("player_id", 0)), 2, "world get_unit_cost receives the configured local player id")
	assert_false(hud.get_train_button(&"unit.worker").disabled, "player 2 mix is affordable")
	world.use_raw_override = true
	var worker_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.worker")
	var fallback_text: String = "Cost: %d wood" % int(worker_def.wood_cost if worker_def != null else 0)
	for raw_value: Variant in [{}, null, "bad", 7]:
		world.raw_override = raw_value
		_apply_wallet(hud, {&"stone": 50, &"gold": 50, &"food": 50})
		await wait_physics_frames(1)
		assert_true(
			hud.get_tile_tooltip(WORKER_TILE_ID).contains(fallback_text),
			"unusable world payload falls back to the definition cost (%s)" % var_to_str(raw_value)
		)
		assert_true(hud.get_train_button(&"unit.worker").disabled, "fallback wood cost gates when wood is zero")
	# String keys and zero-valued entries are normalized to positive entries.
	world.raw_override = {"wood": 15, "stone": 0, "gold": 0, "food": 35}
	_apply_wallet(hud, {&"wood": 15, &"food": 35})
	await wait_physics_frames(1)
	var tip: String = hud.get_tile_tooltip(WORKER_TILE_ID)
	assert_true(tip.contains("Cost: 15 wood, 35 food"), "string-key mixed payload renders wood+food")
	assert_false(tip.contains("stone"), "zero stone entry stripped from the cost")
	assert_false(tip.contains("gold"), "zero gold entry stripped from the cost")
	var button: Button = hud.get_train_button(&"unit.worker")
	assert_eq(_strip_cost_icon_names(button), ["CostIcon_wood", "CostIcon_food"], "normalized cost strip shows wood+food")
	assert_false(button.disabled, "normalized mixed cost affordable with exact wood+food")
	world.raw_override = {&"wood": 0, &"food": 50}
	_apply_wallet(hud, {&"food": 50})
	await wait_physics_frames(1)
	assert_true(hud.get_tile_tooltip(WORKER_TILE_ID).contains("Cost: 50 food"), "zero wood entry is ignored")
	assert_false(hud.get_train_button(&"unit.worker").disabled, "single positive food entry is affordable")


func test_fallback_without_world_get_unit_cost_uses_definition_wood_cost() -> void:
	var world := BaseStubWorld.new()
	var hud: SkirmishHud = await _spawn_hud(world)
	hud.update_population(0, 10)
	_show_train(hud)
	assert_false(world.has_method("get_unit_cost"), "fallback world has no get_unit_cost getter")
	var clicked: Array[StringName] = []
	hud.train_button_pressed.connect(func(unit_id: StringName) -> void: clicked.append(unit_id))
	var worker_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.worker")
	var wood_cost: int = int(worker_def.wood_cost if worker_def != null else 0)
	assert_eq(wood_cost, 50, "worker definition base wood cost is 50")
	# Plenty of every other resource, zero wood: fallback still gates on wood.
	_apply_wallet(hud, {&"stone": 500, &"gold": 500, &"food": 500})
	await wait_physics_frames(1)
	var button: Button = hud.get_train_button(&"unit.worker")
	assert_true(button.disabled, "fallback worker tile dims at zero wood despite other pools")
	var tip: String = hud.get_tile_tooltip(WORKER_TILE_ID)
	assert_true(tip.contains("Cost: 50 wood"), "fallback tooltip shows definition wood cost (%s)" % tip)
	assert_true(tip.contains("Need 50 wood"), "fallback tooltip names missing wood")
	assert_eq(_strip_cost_icon_names(button), ["CostIcon_wood"], "fallback cost strip shows only wood")
	assert_eq(hud.get_train_button_text(&"unit.worker"), "Train Worker (50 wood)", "fallback legacy label keeps wood cost")
	assert_false(hud.press_train_button(&"unit.worker"), "dimmed fallback click ignored")
	assert_eq(clicked.size(), 0, "no intent from dimmed fallback click")
	_apply_wallet(hud, {&"wood": 50})
	await wait_physics_frames(1)
	button = hud.get_train_button(&"unit.worker")
	assert_false(button.disabled, "fallback worker tile brightens at 50 wood")
	assert_true(hud.press_train_button(&"unit.worker"), "fallback affordable click accepted")
	assert_eq(clicked, [&"unit.worker"], "fallback train intent emitted")
