extends "res://tests/framework/test_case.gd"
## Trader delivery rules (server-authoritative):
## - Traders deposit ONLY at own completed Markets/Bazaars, never Town Centers,
##   Resource Camps, Docks or non-dropoff buildings.
## - Wood/stone/food: gold_base = floor(N/2), resource_kept = N - gold_base,
##   gold_added = max(0, roundi(gold_base * trade_bonus_multiplier)). Gold cargo
##   is banked 1:1 with no conversion or trade bonus.
## - Auto gather->deliver picks a Market/Bazaar, waits with cargo + throttled
##   feedback when none exists, and auto-resumes when one completes.

const PLAYER: int = 1
const STEP: float = 0.1


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TraderDeliveryWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _town_center(world: SkirmishWorld) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _workers(world: SkirmishWorld) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.is_worker() and unit.is_alive():
			result.append(unit)
	return result


func _ids(units: Array) -> Array[int]:
	var ids: Array[int] = []
	for unit: Variant in units:
		ids.append(int((unit as SkirmishUnitEntity).entity_id))
	return ids


func _open_spot(world: SkirmishWorld, around: Vector3, clearance: float = 2.0) -> Vector3:
	for distance: float in [5.2, 6.2, 7.2, 8.2, 9.2]:
		for index: int in range(16):
			var angle: float = TAU * float(index) / 16.0
			var candidate: Vector3 = around + Vector3(cos(angle), 0.0, sin(angle)) * distance
			if world.get_bounds().has_point(Vector2(candidate.x, candidate.z)) and not world.is_position_blocked_for_unit(candidate.x, candidate.z, clearance, &"land"):
				candidate.y = 0.0
				return candidate
	return Vector3.INF


func _open_spot_near_node(world: SkirmishWorld, node: ResourceNodeEntity) -> Vector3:
	var origin: Vector3 = node.global_position
	for radius: float in [1.8, 2.2, 2.6, 3.0, 3.4]:
		for index: int in range(16):
			var angle: float = TAU * float(index) / 16.0
			var candidate := Vector3(origin.x + cos(angle) * radius, 0.0, origin.z + sin(angle) * radius)
			if not world.get_bounds().has_point(Vector2(candidate.x, candidate.z)):
				continue
			if world.is_water_position(candidate.x, candidate.z, 0.1):
				continue
			if world.is_position_blocked_for_unit(candidate.x, candidate.z, 0.35, &"land"):
				continue
			return candidate
	return origin + Vector3(2.2, 0.0, 0.0)


func _spawn_completed(world: SkirmishWorld, building_id: StringName, around: Vector3) -> BuildingEntity:
	var spot: Vector3 = _open_spot(world, around, 2.0)
	if not is_finite(spot.x):
		return null
	var building: BuildingEntity = world._spawn_building(PLAYER, building_id, spot, true)
	return building


func _make_trader(world: SkirmishWorld, worker: SkirmishUnitEntity) -> bool:
	if worker == null:
		return false
	return bool(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.trader").get("ok", false))


func _snapshot(world: SkirmishWorld) -> Dictionary:
	return world.get_player_resources(PLAYER).duplicate()


func _delta(world: SkirmishWorld, before: Dictionary) -> Dictionary:
	var now: Dictionary = _snapshot(world)
	var out: Dictionary = {}
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		out[kind] = int(now.get(kind, 0)) - int(before.get(kind, 0))
	return out


func _drain(world: SkirmishWorld) -> void:
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.spend(inventory.get_snapshot())


func _node_of_kinds(world: SkirmishWorld, kinds: Array[StringName], from: Vector3) -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if not node.is_alive() or node.get_remaining() <= 0 or node.is_naval_kind() or not kinds.has(node.resource_kind):
			continue
		var distance: float = Vector2(node.global_position.x - from.x, node.global_position.z - from.z).length()
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func test_manual_trader_delivery_rejects_non_market_and_accepts_market() -> void:
	var world: SkirmishWorld = await _create_world()
	var tc: BuildingEntity = _town_center(world)
	var trader: SkirmishUnitEntity = _workers(world)[0]
	assert_true(_make_trader(world, trader), "worker specialized as Trader")
	var camp: BuildingEntity = _spawn_completed(world, &"building.resource_camp", tc.global_position)
	var dock: BuildingEntity = _spawn_completed(world, &"building.dock", tc.global_position)
	var house: BuildingEntity = _spawn_completed(world, &"building.house", tc.global_position)
	var market: BuildingEntity = _spawn_completed(world, &"building.market", tc.global_position)
	assert_not_null(camp)
	assert_not_null(dock)
	assert_not_null(house)
	assert_not_null(market)
	if market == null:
		return
	trader.set_carried(&"wood", 10)
	var before: Dictionary = _snapshot(world)
	for target: BuildingEntity in [tc, camp, dock, house]:
		var result: Dictionary = world.request_deliver_resources(PLAYER, [trader.entity_id] as Array[int], target.entity_id)
		assert_false(bool(result.get("ok", true)), "trader rejected at %s" % target.get_display_name())
		assert_eq(StringName(result.get("reason", &"")), &"trader_requires_market")
		assert_eq(String(result.get("message", "")), "Traders can only deliver to a Market or Bazaar.")
		assert_eq(trader.get_carried_amount(), 10, "cargo unchanged after rejection")
		assert_eq(_snapshot(world), before, "wallet unchanged after rejection")
	assert_eq(world.get_trader_dropoff_ids(PLAYER), [market.entity_id] as Array[int], "market is the only trader dropoff")
	var accepted: Dictionary = world.request_deliver_resources(PLAYER, [trader.entity_id] as Array[int], market.entity_id)
	assert_true(bool(accepted.get("ok", false)), "trader manual deliver to Market accepted: %s" % str(accepted))
	var signals: Array[Dictionary] = []
	world.trader_cargo_deposited.connect(func(_p: int, _w: int, _b: int, k: StringName, r: int, g: int) -> void:
		signals.append({"kind": k, "res": r, "gold": g}))
	var guard: int = 0
	while trader.get_carried_amount() > 0 and guard < 400:
		world.advance(STEP)
		guard += 1
	assert_eq(trader.get_carried_amount(), 0, "trader unloaded at Market")
	assert_eq(signals.size(), 1, "trader deposit signal fired once")
	if not signals.is_empty():
		assert_eq(signals[0], {"kind": &"wood", "res": 5, "gold": 6}, "10 wood -> 5 wood + 6 gold")
	var delta: Dictionary = _delta(world, before)
	assert_eq(int(delta[&"wood"]), 5, "kept wood credited")
	assert_true(int(delta[&"gold"]) >= 6, "converted gold credited")


func test_trader_conversion_exact_matrix_signals_and_feedback() -> void:
	var world: SkirmishWorld = await _create_world()
	var tc: BuildingEntity = _town_center(world)
	var trader: SkirmishUnitEntity = _workers(world)[0]
	assert_true(_make_trader(world, trader), "trader specialized")
	var market: BuildingEntity = _spawn_completed(world, &"building.market", tc.global_position)
	assert_not_null(market)
	if market == null:
		return
	_drain(world)
	var events: Array[Dictionary] = []
	var feedbacks: Array[String] = []
	var gold_events: Array[int] = []
	var resource_events: Array[int] = [0]
	world.trader_cargo_deposited.connect(func(_p: int, _w: int, b: int, k: StringName, r: int, g: int) -> void:
		events.append({"building": b, "kind": k, "res": r, "gold": g}))
	world.feedback.connect(func(p: int, message: String, _err: bool) -> void:
		if p == PLAYER:
			feedbacks.append(message))
	world.gold_changed.connect(func(p: int, gold: int) -> void:
		if p == PLAYER:
			gold_events.append(gold))
	world.resources_changed.connect(func(p: int, _w: int, _s: int, _g: int) -> void:
		if p == PLAYER:
			resource_events[0] += 1)
	# kind, amount, expected kept kind, kept amount, expected gold delta, expected feedback
	var cases: Array[Array] = [
		[&"wood", 10, &"wood", 5, 6, "Trader delivered 5 wood and 6 gold at the Market."],
		[&"wood", 1, &"wood", 1, 0, "Trader delivered 1 wood at the Market."],
		[&"wood", 9, &"wood", 5, 5, "Trader delivered 5 wood and 5 gold at the Market."],
		[&"stone", 7, &"stone", 4, 3, "Trader delivered 4 stone and 3 gold at the Market."],
		[&"food", 3, &"food", 2, 1, "Trader delivered 2 food and 1 gold at the Market."],
		[&"food", 20, &"food", 10, 12, "Trader delivered 10 food and 12 gold at the Market."],
		[&"gold", 10, &"gold", 0, 10, "Trader delivered 10 gold at the Market."],
	]
	for entry: Array in cases:
		var kind: StringName = entry[0] as StringName
		var amount: int = int(entry[1])
		var kept_kind: StringName = entry[2] as StringName
		var kept: int = int(entry[3])
		var expected_gold: int = int(entry[4])
		var expected_feedback: String = String(entry[5])
		var before: Dictionary = _snapshot(world)
		var event_count: int = events.size()
		trader.set_carried(kind, amount)
		var result: Dictionary = world.deposit_trader_cargo(trader, market)
		assert_true(bool(result.get("ok", false)), "deposit %d %s accepted: %s" % [amount, String(kind), str(result)])
		assert_eq(trader.get_carried_amount(), 0, "cargo cleared for %d %s" % [amount, String(kind)])
		var delta: Dictionary = _delta(world, before)
		for other: StringName in [&"wood", &"stone", &"gold", &"food"]:
			var expected: int = 0
			if other == kept_kind:
				expected = kept
			if other == &"gold":
				expected += expected_gold
			assert_eq(int(delta[other]), expected, "%d %s: delta %s" % [amount, String(kind), String(other)])
		assert_eq(events.size(), event_count + 1, "trader_cargo_deposited emitted")
		if events.size() > event_count:
			assert_eq(events[event_count], {"building": market.entity_id, "kind": kept_kind, "res": kept, "gold": expected_gold}, "signal payload for %d %s" % [amount, String(kind)])
		assert_true(feedbacks.has(expected_feedback), "feedback '%s' in %s" % [expected_feedback, str(feedbacks)])
		var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
		if expected_gold > 0:
			assert_eq(gold_events.back(), inventory.get_amount(ResourceInventory.GOLD), "gold_changed reflects deposit")
		assert_greater(float(resource_events[0]), 0.0, "resources_changed emitted via inventory")
	# Defensive validation: wrong trader/building/cargo combinations never mutate.
	trader.set_carried(&"wood", 4)
	var before_bad: Dictionary = _snapshot(world)
	assert_false(bool(world.deposit_trader_cargo(trader, tc).get("ok", true)), "non-market deposit helper rejected")
	assert_eq(trader.get_carried_amount(), 4, "cargo kept after helper rejection")
	assert_eq(_snapshot(world), before_bad, "wallet unchanged after helper rejection")


func test_bazaar_accepts_traders_and_normal_workers_keep_full_deposits() -> void:
	var world: SkirmishWorld = await _create_world()
	var tc: BuildingEntity = _town_center(world)
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var trader: SkirmishUnitEntity = workers[0]
	var normal: SkirmishUnitEntity = workers[1]
	assert_true(_make_trader(world, trader), "trader specialized")
	var bazaar: BuildingEntity = _spawn_completed(world, &"building.bazaar", tc.global_position)
	assert_not_null(bazaar)
	if bazaar == null:
		return
	assert_eq(bazaar.definition.dropoff_kinds, [&"wood", &"stone", &"gold", &"food"] as Array[StringName], "Bazaar accepts every dropoff kind")
	assert_true(world.can_trader_deliver_to(bazaar), "Bazaar is a valid Trader dropoff")
	assert_eq(world.get_trader_dropoff_ids(PLAYER), [bazaar.entity_id] as Array[int], "Bazaar listed as trader dropoff")
	_drain(world)
	var events: Array[Dictionary] = []
	world.trader_cargo_deposited.connect(func(_p: int, _w: int, b: int, k: StringName, r: int, g: int) -> void:
		events.append({"building": b, "kind": k, "res": r, "gold": g}))
	# Trader deposits at Bazaar through the normal worker tick.
	trader.set_carried(&"stone", 10)
	var before_trader: Dictionary = _snapshot(world)
	var accepted: Dictionary = world.request_deliver_resources(PLAYER, [trader.entity_id] as Array[int], bazaar.entity_id)
	assert_true(bool(accepted.get("ok", false)), "trader manual deliver to Bazaar accepted: %s" % str(accepted))
	var guard: int = 0
	while trader.get_carried_amount() > 0 and guard < 300:
		world.advance(STEP)
		guard += 1
	assert_eq(trader.get_carried_amount(), 0, "trader unloaded at Bazaar")
	assert_eq(events.size(), 1, "one trader signal at Bazaar")
	if not events.is_empty():
		assert_eq(events[0], {"building": bazaar.entity_id, "kind": &"stone", "res": 5, "gold": 6}, "10 stone -> 5 stone + 6 gold at Bazaar")
	var delta_trader: Dictionary = _delta(world, before_trader)
	assert_eq(int(delta_trader[&"stone"]), 5)
	assert_eq(int(delta_trader[&"wood"]), 0, "normal/Trader deposit leaves unrelated resources")
	# Normal worker sends full cargo to Bazaar (no conversion, no trader signal).
	normal.global_position = bazaar.global_position + Vector3(2.8, 0.0, 0.0)
	world.snap_unit_to_ground(normal)
	normal.set_carried(&"wood", 10)
	var event_count: int = events.size()
	var before_normal: Dictionary = _snapshot(world)
	var normal_result: Dictionary = world.request_deliver_resources(PLAYER, [normal.entity_id] as Array[int], bazaar.entity_id)
	assert_true(bool(normal_result.get("ok", false)), "normal worker deliver to Bazaar accepted")
	guard = 0
	while normal.get_carried_amount() > 0 and guard < 600:
		world.advance(STEP)
		guard += 1
	assert_eq(normal.get_carried_amount(), 0, "normal worker unloaded at Bazaar")
	assert_eq(events.size(), event_count, "normal deposit does not fire trader conversion")
	var delta_normal: Dictionary = _delta(world, before_normal)
	assert_eq(int(delta_normal[&"wood"]), 10, "normal worker banks full 10 wood at Bazaar")
	assert_less_equal(float(delta_normal[&"gold"]), 2.0, "normal worker wood is not converted to trader gold (only tiny Bazaar passive income)")
	# Normal worker at Town Center still banks full food cargo.
	normal.set_carried(&"food", 10)
	normal.global_position = tc.global_position + Vector3(3.4, 0.0, 0.0)
	world.snap_unit_to_ground(normal)
	var before_tc: Dictionary = _snapshot(world)
	assert_true(bool(world.request_deliver_resources(PLAYER, [normal.entity_id] as Array[int], tc.entity_id).get("ok", false)))
	guard = 0
	while normal.get_carried_amount() > 0 and guard < 400:
		world.advance(STEP)
		guard += 1
	var delta_tc: Dictionary = _delta(world, before_tc)
	assert_eq(int(delta_tc[&"food"]), 10, "normal worker full food deposit at TC")
	assert_less_equal(float(delta_tc[&"gold"]), 2.0, "no gold conversion for normal worker (only Bazaar passive income)")


func test_trader_auto_gather_delivers_only_to_market_with_conversion() -> void:
	var world: SkirmishWorld = await _create_world()
	var tc: BuildingEntity = _town_center(world)
	var market: BuildingEntity = _spawn_completed(world, &"building.market", tc.global_position)
	assert_not_null(market)
	if market == null:
		return
	var base_workers: Array[SkirmishUnitEntity] = _workers(world)
	var traders: Array[SkirmishUnitEntity] = []
	for index: int in range(3):
		var worker: SkirmishUnitEntity = base_workers[index] if index < base_workers.size() else world._spawn_unit(PLAYER, &"unit.worker", tc.global_position + Vector3(3.5, 0.0, float(index) - 1.0))
		assert_not_null(worker)
		if worker == null:
			return
		assert_true(worker.apply_specialization(world.get_worker_specialization_definition(&"worker.trader")), "trader %d specialized" % index)
		traders.append(worker)
	var specs: Array[Dictionary] = [
		{"node_kinds": [&"wood", &"tree"] as Array[StringName], "res": &"wood"},
		{"node_kinds": [&"berry", &"sheep"] as Array[StringName], "res": &"food"},
		{"node_kinds": [&"stone"] as Array[StringName], "res": &"stone"},
	]
	var events: Array[Dictionary] = []
	world.trader_cargo_deposited.connect(func(_p: int, _w: int, b: int, k: StringName, r: int, g: int) -> void:
		events.append({"building": b, "kind": k, "res": r, "gold": g}))
	var before: Dictionary = _snapshot(world)
	for index: int in range(traders.size()):
		var kinds: Array[StringName] = specs[index]["node_kinds"] as Array[StringName]
		var node: ResourceNodeEntity = _node_of_kinds(world, kinds, tc.global_position)
		assert_not_null(node, "gather node exists for %s" % String(specs[index]["res"] as StringName))
		if node == null:
			continue
		assert_true(world.request_gather(PLAYER, [traders[index].entity_id] as Array[int], node.entity_id), "gather accepted for %s" % String(specs[index]["res"] as StringName))
	var seen_kinds: Dictionary = {}
	var guard: int = 0
	while guard < 2500 and seen_kinds.size() < 3:
		world.advance(STEP)
		guard += 1
		for event: Dictionary in events:
			if int(event["building"]) == market.entity_id:
				seen_kinds[event["kind"]] = true
	assert_true(seen_kinds.has(&"wood"), "trader auto-banked wood at Market")
	assert_true(seen_kinds.has(&"food"), "trader auto-banked food at Market")
	assert_true(seen_kinds.has(&"stone"), "trader auto-banked stone at Market")
	for event: Dictionary in events:
		assert_eq(int(event["building"]), market.entity_id, "auto-delivery never used the Town Center")
	var delta: Dictionary = _delta(world, before)
	assert_greater(float(delta[&"wood"]), 0.0, "wood kept from converted wood cargo")
	assert_greater(float(delta[&"food"]), 0.0, "food kept from converted food cargo")
	assert_greater(float(delta[&"stone"]), 0.0, "stone kept from converted stone cargo")
	assert_greater(float(delta[&"gold"]), 0.0, "gold credited from converted cargo")


func test_trader_without_market_waits_throttled_and_resumes_when_market_built() -> void:
	var world: SkirmishWorld = await _create_world()
	var tc: BuildingEntity = _town_center(world)
	var trader: SkirmishUnitEntity = _workers(world)[0]
	assert_true(_make_trader(world, trader), "trader specialized")
	var node: ResourceNodeEntity = _node_of_kinds(world, [&"wood", &"tree"] as Array[StringName], tc.global_position)
	assert_not_null(node)
	if node == null:
		return
	# Start adjacent to the wood node so the test focuses on delivery waiting;
	# pick an unblocked ring spot because expanded maps can place obstacles next
	# to the nearest node.
	trader.global_position = _open_spot_near_node(world, node)
	world.snap_unit_to_ground(trader)
	var messages: Array[Dictionary] = []
	var events: Array[Dictionary] = []
	world.feedback.connect(func(p: int, message: String, is_error: bool) -> void:
		if p == PLAYER and message == "Traders need a Market or Bazaar to deposit cargo.":
			messages.append({"time": world._world_sim_time, "error": is_error}))
	world.trader_cargo_deposited.connect(func(_p: int, _w: int, b: int, k: StringName, r: int, g: int) -> void:
		events.append({"building": b, "kind": k, "res": r, "gold": g}))
	var before: Dictionary = _snapshot(world)
	assert_true(world.request_gather(PLAYER, [trader.entity_id] as Array[int], node.entity_id))
	# Trader gathers at the 0.8 off-role rate (no gold-mining bonus); allow enough steps to fill 10 cargo.
	var guard: int = 0
	while guard < 2400 and not (
		trader.get_worker_task() == SkirmishUnitEntity.TASK_DELIVER
		and trader.get_gather_phase() == SkirmishUnitEntity.PHASE_TO_DROPOFF
		and trader.get_dropoff_id() == 0
		and trader.get_carried_amount() > 0
	):
		world.advance(STEP)
		guard += 1
	assert_eq(trader.get_carried_amount(), 10, "trader filled cargo without a Market")
	assert_eq(trader.get_dropoff_id(), 0, "trader waits with no dropoff target")
	assert_eq(_snapshot(world), before, "no resources banked while waiting")
	assert_greater(float(messages.size()), 0.0, "missing-market feedback emitted")
	if not messages.is_empty():
		assert_true(bool(messages[0]["error"]), "missing-market feedback is an error toast")
	# Advance 25 s: feedback must be throttled (about one per 5 s, never per tick).
	for _step: int in range(250):
		world.advance(STEP)
	assert_less_equal(float(messages.size()), 8.0, "missing-market feedback throttled: %d toasts" % messages.size())
	for index: int in range(1, messages.size()):
		var gap: float = float(messages[index]["time"]) - float(messages[index - 1]["time"])
		assert_true(gap >= 4.9, "feedback gap %.2f respects 5 s throttle" % gap)
	assert_eq(trader.get_carried_amount(), 10, "cargo kept while waiting")
	assert_eq(events.size(), 0, "no trader deposit signal without Market/Bazaar")
	# Build a Market: the waiting Trader auto-resumes and converts cargo.
	var market: BuildingEntity = _spawn_completed(world, &"building.market", tc.global_position)
	assert_not_null(market)
	if market == null:
		return
	guard = 0
	while trader.get_carried_amount() > 0 and guard < 900:
		world.advance(STEP)
		guard += 1
	assert_eq(trader.get_carried_amount(), 0, "trader delivered after Market completion")
	assert_greater(float(events.size()), 0.0, "trader deposit signal after Market built")
	if not events.is_empty():
		assert_eq(int(events[0]["building"]), market.entity_id, "resumed delivery used the Market")
		assert_eq(int(events[0]["res"]), 5, "10 wood kept half")
		assert_eq(int(events[0]["gold"]), 6, "converted gold uses 1.15 trade bonus")


func test_destroyed_and_upgraded_market_mid_delivery_and_specialization_switch() -> void:
	var world: SkirmishWorld = await _create_world()
	var tc: BuildingEntity = _town_center(world)
	var trader: SkirmishUnitEntity = _workers(world)[0]
	assert_true(_make_trader(world, trader), "trader specialized")
	var market: BuildingEntity = _spawn_completed(world, &"building.market", tc.global_position)
	assert_not_null(market)
	if market == null:
		return
	var events: Array[Dictionary] = []
	world.trader_cargo_deposited.connect(func(_p: int, _w: int, b: int, k: StringName, r: int, g: int) -> void:
		events.append({"building": b, "kind": k, "res": r, "gold": g}))
	# Destroy the Market after the deliver order but before arrival: keep cargo.
	trader.set_carried(&"wood", 10)
	var before_destroy: Dictionary = _snapshot(world)
	assert_true(bool(world.request_deliver_resources(PLAYER, [trader.entity_id] as Array[int], market.entity_id).get("ok", false)))
	market.get_state().apply_damage(market.get_max_health())
	for _step: int in range(100):
		world.advance(STEP)
	assert_eq(trader.get_carried_amount(), 10, "cargo kept when Market is destroyed mid-delivery")
	assert_eq(_snapshot(world), before_destroy, "no resources banked after destruction")
	assert_eq(events.size(), 0, "no deposit signal after destruction")
	assert_eq(trader.get_dropoff_id(), 0, "trader waits for a replacement Market")
	var rebuilt: BuildingEntity = _spawn_completed(world, &"building.bazaar", tc.global_position)
	assert_not_null(rebuilt)
	if rebuilt == null:
		return
	var guard: int = 0
	while trader.get_carried_amount() > 0 and guard < 800:
		world.advance(STEP)
		guard += 1
	assert_eq(trader.get_carried_amount(), 0, "trader delivered to rebuilt Bazaar")
	assert_greater(float(events.size()), 0.0, "deposit signal at rebuilt Bazaar")
	# Upgrade path: a Market upgraded to Bazaar mid-delivery stays valid.
	trader.set_carried(&"stone", 10)
	events.clear()
	assert_true(bool(world.request_deliver_resources(PLAYER, [trader.entity_id] as Array[int], rebuilt.entity_id).get("ok", false)))
	var bazaar_def: BuildingDefinition = world.get_building_definition(&"building.bazaar")
	assert_true(rebuilt.begin_upgrade(bazaar_def), "Bazaar re-upgrade fixture starts")
	assert_true(rebuilt.complete_upgrade(), "upgraded definition swaps to Bazaar")
	assert_eq(rebuilt.definition.building_id, &"building.bazaar")
	guard = 0
	while trader.get_carried_amount() > 0 and guard < 800:
		world.advance(STEP)
		guard += 1
	assert_eq(trader.get_carried_amount(), 0, "trader delivered after mid-delivery upgrade")
	if not events.is_empty():
		assert_eq(int(events[0]["building"]), rebuilt.entity_id, "delivery used upgraded building")
		assert_eq(int(events[0]["res"]), 5, "10 stone kept 5")
		assert_eq(int(events[0]["gold"]), 6, "10 stone converted 5 -> 6 gold")
	# Specializing a worker while it already carries/delivers applies immediately.
	var world2: SkirmishWorld = await _create_world()
	var tc2: BuildingEntity = _town_center(world2)
	var worker2: SkirmishUnitEntity = _workers(world2)[0]
	worker2.set_carried(&"food", 10)
	assert_true(bool(world2.request_deliver_resources(PLAYER, [worker2.entity_id] as Array[int], tc2.entity_id).get("ok", false)), "generic worker accepted at TC")
	assert_true(_make_trader(world2, worker2), "worker specialized while carrying")
	var before_switch: Dictionary = _snapshot(world2)
	for _step: int in range(100):
		world2.advance(STEP)
	assert_eq(worker2.get_carried_amount(), 10, "new Trader no longer deposits at TC")
	assert_eq(_snapshot(world2), before_switch, "TC wallet unchanged after specialization switch")
	assert_eq(worker2.get_dropoff_id(), 0, "switched Trader waits for Market/Bazaar")
	var market2: BuildingEntity = _spawn_completed(world2, &"building.market", tc2.global_position)
	assert_not_null(market2)
	guard = 0
	while worker2.get_carried_amount() > 0 and guard < 900:
		world2.advance(STEP)
		guard += 1
	assert_eq(worker2.get_carried_amount(), 0, "switched Trader converts cargo at new Market")
	var after_switch: Dictionary = _delta(world2, before_switch)
	assert_eq(int(after_switch[&"food"]), 5, "10 food -> 5 food kept")
	assert_eq(int(after_switch[&"gold"]), 6, "10 food -> 6 gold")


func test_other_specializations_unaffected_and_repeatable_determinism() -> void:
	var results: Array[Dictionary] = []
	for _run: int in range(2):
		var world: SkirmishWorld = await _create_world()
		var tc: BuildingEntity = _town_center(world)
		var worker: SkirmishUnitEntity = _workers(world)[0]
		assert_true(bool(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.farmer").get("ok", false)), "farmer fixture specialized")
		_drain(world)
		worker.set_carried(&"wood", 10)
		var before_farmer: Dictionary = _snapshot(world)
		assert_true(bool(world.request_deliver_resources(PLAYER, [worker.entity_id] as Array[int], tc.entity_id).get("ok", false)), "farmer deliver to TC accepted")
		var guard: int = 0
		while worker.get_carried_amount() > 0 and guard < 400:
			world.advance(STEP)
			guard += 1
		var delta_farmer: Dictionary = _delta(world, before_farmer)
		assert_eq(int(delta_farmer[&"wood"]), 10, "Farmer banks full wood at TC")
		assert_eq(int(delta_farmer[&"gold"]), 0, "Farmer gets no trader conversion")
		# Direct conversion sequence is deterministic across runs.
		var market: BuildingEntity = _spawn_completed(world, &"building.market", tc.global_position)
		assert_not_null(market)
		_drain(world)
		var trader: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.worker", tc.global_position + Vector3(3.2, 0.0, 0.0))
		assert_not_null(trader)
		assert_true(trader.apply_specialization(world.get_worker_specialization_definition(&"worker.trader")))
		var run_out: Dictionary = {}
		for amount: int in [1, 2, 5, 10, 17]:
			trader.set_carried(&"stone", amount)
			var outcome: Dictionary = world.deposit_trader_cargo(trader, market)
			run_out[amount] = [int(outcome.get("resource_amount", -1)), int(outcome.get("gold_amount", -1)), _snapshot(world)]
		results.append(run_out)
	assert_eq(results[0], results[1], "conversion outputs are deterministic across identical worlds")
