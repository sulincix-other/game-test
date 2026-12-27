extends "res://tests/framework/test_case.gd"
## Unit tests for the pure resource-column model: rolling production rate,
## worker-per-resource classification and tooltip / idle-button copy.

const PLAYER: int = 1
const ENEMY: int = 2


class FakeNode extends RefCounted:
	var kind: StringName = &"tree"

	func _init(node_kind: StringName = &"tree") -> void:
		kind = node_kind

	func get_gathered_kind() -> StringName:
		return kind


class FakeBuilding extends RefCounted:
	var field: bool = false

	func _init(is_field_building: bool = false) -> void:
		field = is_field_building

	func is_field() -> bool:
		return field


class FakeWorld extends RefCounted:
	var units: Array = []
	var nodes: Dictionary = {}
	var buildings: Dictionary = {}

	func get_units(player_id: int) -> Array:
		var result: Array = []
		for unit: Variant in units:
			if int(unit.get("owner_player_id")) == player_id:
				result.append(unit)
		return result

	func get_resource_node_by_id(entity_id: int) -> Variant:
		return nodes.get(entity_id, null)

	func get_building_by_id(entity_id: int) -> Variant:
		return buildings.get(entity_id, null)


class FakeUnit extends RefCounted:
	var entity_id: int = 1
	var owner_player_id: int = 1
	var worker: bool = true
	var alive: bool = true
	var task: StringName = &"idle"
	var phase: StringName = &""
	var target_id: int = 0
	var carried_kind: StringName = &""
	var carried_amount: int = 0
	var carrying_sheep: bool = false

	func _init(unit_id: int = 1) -> void:
		entity_id = unit_id

	func is_worker() -> bool:
		return worker

	func is_alive() -> bool:
		return alive

	func is_selectable() -> bool:
		return alive

	func get_task() -> StringName:
		return task

	func get_worker_task() -> StringName:
		return task

	func get_gather_phase() -> StringName:
		return phase

	func get_task_target_id() -> int:
		return target_id

	func get_carried_kind() -> StringName:
		return carried_kind

	func get_carried_amount() -> int:
		return carried_amount

	func is_carrying_sheep() -> bool:
		return carrying_sheep

	func order_gather(node_id: int) -> void:
		task = &"gather"
		phase = &"to_node"
		target_id = node_id


func _worker(unit_id: int, task: StringName, phase: StringName = &"", target_id: int = 0) -> FakeUnit:
	var unit := FakeUnit.new(unit_id)
	unit.task = task
	unit.phase = phase
	unit.target_id = target_id
	return unit


func test_rate_starts_at_zero_and_first_sample_is_baseline() -> void:
	var rates := ResourceHudRates.new()
	assert_eq(rates.get_rate_per_minute(&"wood", 0.0), 0.0, "no samples yet")
	rates.sample_wallet(1.0, {"wood": 200, "stone": 100, "gold": 50, "food": 80})
	assert_eq(rates.get_rate_per_minute(&"wood", 1.0), 0.0, "first sample is a baseline, not production")
	assert_eq(rates.get_rate_per_minute(&"stone", 5.0), 0.0, "no positive delta yet")
	var rounded: Dictionary = rates.get_rounded_rates(5.0)
	for kind: StringName in ResourceHudRates.RESOURCE_ORDER:
		assert_eq(int(rounded[kind]), 0, "%s rate zero at baseline" % String(kind))


func test_rate_ignores_spending_and_smooths_with_min_span() -> void:
	var rates := ResourceHudRates.new()
	rates.sample_wallet(0.0, {"wood": 100})
	rates.sample_wallet(1.0, {"wood": 110})
	assert_almost_eq(rates.get_rate_per_minute(&"wood", 1.0), 120.0, 0.001, "+10 in a 5 s floor span = +120/min")
	rates.sample_wallet(3.0, {"wood": 90})
	assert_almost_eq(rates.get_rate_per_minute(&"wood", 3.0), 120.0, 0.001, "spending (-20) never lowers production")
	rates.sample_wallet(4.0, {"wood": 100})
	assert_almost_eq(rates.get_rate_per_minute(&"wood", 4.0), 240.0, 0.001, "+20 over 5 s = +240/min")
	rates.sample_wallet(10.0, {"wood": 150})
	assert_almost_eq(rates.get_rate_per_minute(&"wood", 10.0), 420.0, 0.001, "+70 over 10 s = +420/min")


func test_rate_window_expires_old_production() -> void:
	var rates := ResourceHudRates.new()
	rates.sample_wallet(0.0, {"gold": 10})
	rates.sample_wallet(1.0, {"gold": 20})
	rates.sample_wallet(4.0, {"gold": 40})
	rates.sample_wallet(10.0, {"gold": 90})
	assert_almost_eq(rates.get_rate_per_minute(&"gold", 10.0), 480.0, 0.001, "+80 over 10 s = +480/min")
	# At t=40 the rolling 30 s window keeps only events at t >= 10 (+50).
	assert_almost_eq(rates.get_rate_per_minute(&"gold", 40.0), 100.0, 0.001, "+50 over the full 30 s window = +100/min")
	# At t=41 the cutoff moves to 11 and drops the t=10 event.
	assert_almost_eq(rates.get_rate_per_minute(&"gold", 41.0), 0.0, 0.001, "production older than 30 s expires")
	# A fresh delta after idling still divides by the full window.
	rates.sample_wallet(42.0, {"gold": 100})
	assert_almost_eq(rates.get_rate_per_minute(&"gold", 42.0), 20.0, 0.001, "+10 over 30 s = +20/min")


func test_sample_resource_is_independent_per_kind() -> void:
	var rates := ResourceHudRates.new()
	rates.sample_resource(0.0, &"wood", 50)
	rates.sample_resource(0.0, &"food", 20)
	rates.sample_resource(2.0, &"wood", 60)
	rates.sample_resource(2.0, &"food", 30)
	assert_almost_eq(rates.get_rate_per_minute(&"wood", 2.0), 120.0, 0.001, "wood +10 over 5 s")
	assert_almost_eq(rates.get_rate_per_minute(&"food", 2.0), 120.0, 0.001, "food +10 over 5 s")
	assert_eq(rates.get_rate_per_minute(&"stone", 2.0), 0.0, "stone untouched")
	assert_eq(rates.get_rate_per_minute(&"iron", 2.0), 0.0, "unknown kinds return zero")
	rates.sample_resource(3.0, &"iron", 99)
	assert_eq(rates.get_rounded_rates(3.0).has(&"iron"), false, "rounded rates only carry the four column kinds")


func test_reset_clears_samples_and_rates() -> void:
	var rates := ResourceHudRates.new()
	rates.sample_wallet(0.0, {"wood": 0})
	rates.sample_wallet(1.0, {"wood": 10})
	assert_almost_eq(rates.get_rate_per_minute(&"wood", 1.0), 120.0, 0.001, "rate recorded before reset")
	rates.reset()
	assert_eq(rates.get_rate_per_minute(&"wood", 1.0), 0.0, "rate cleared after reset")
	rates.sample_wallet(1.0, {"wood": 10})
	rates.sample_wallet(2.0, {"wood": 25})
	assert_almost_eq(rates.get_rate_per_minute(&"wood", 2.0), 180.0, 0.001, "first post-reset sample is a fresh baseline")


func test_rounding_and_rate_copy() -> void:
	var rates := ResourceHudRates.new()
	rates.sample_wallet(0.0, {"wood": 0})
	rates.sample_wallet(2.0, {"wood": 10})
	rates.sample_wallet(4.0, {"wood": 20})
	# +20 over 5 s floor span = 240/min; add a fractional case via another kind.
	rates.sample_wallet(0.0, {"stone": 0})
	rates.sample_wallet(5.0, {"stone": 10})
	# +10 over 5 s = 120/min. At t=6 the span is 6 s -> 100/min.
	rates.sample_wallet(6.0, {"stone": 10})
	var rounded: Dictionary = rates.get_rounded_rates(6.0)
	assert_eq(int(rounded[&"stone"]), 100, "rounded stone rate")
	assert_eq(int(rounded[&"wood"]), 200, "rounded wood rate (+20 over 6 s)")
	assert_eq(ResourceHudRates.format_rate_per_minute(123.6), "+124 / min", "rounds to nearest integer")
	assert_eq(ResourceHudRates.format_rate_per_minute(0.0), "+0 / min", "zero shows +0")
	assert_eq(ResourceHudRates.format_rate_per_minute(-12.0), "+0 / min", "negative clamps to +0")
	assert_eq(ResourceHudRates.format_rate_per_minute(124.0), "+124 / min", "exact whole rate")
	var float_rate: float = rates.get_rate_per_minute(&"stone", 6.0)
	assert_almost_eq(float_rate, 100.0, 0.001, "unrounded rate available")


func test_tooltip_copy_matches_lead_contract() -> void:
	var counts: Dictionary = ResourceHudRates.empty_worker_counts()
	counts[&"wood"] = {
		ResourceHudRates.GATHERING: 3,
		ResourceHudRates.DELIVERING: 1,
		ResourceHudRates.TOTAL: 4,
	}
	assert_eq(
		ResourceHudRates.format_tooltip(&"wood", 124.0, counts),
		"Wood — +124 / min · 4 workers (3 gathering, 1 delivering)",
		"multi-worker tooltip"
	)
	assert_eq(
		ResourceHudRates.format_tooltip(&"wood", 0.0, ResourceHudRates.empty_worker_counts()),
		"Wood — +0 / min · no workers gathering",
		"idle resource tooltip"
	)
	assert_eq(
		ResourceHudRates.format_tooltip(&"stone", 48.4, {}),
		"Stone — +48 / min · no workers gathering",
		"missing counts fall back to no workers"
	)
	var single: Dictionary = ResourceHudRates.empty_worker_counts()
	single[&"gold"] = {ResourceHudRates.GATHERING: 1, ResourceHudRates.DELIVERING: 0, ResourceHudRates.TOTAL: 1}
	assert_eq(
		ResourceHudRates.format_tooltip(&"gold", 55.6, single),
		"Gold — +56 / min · 1 worker (1 gathering, 0 delivering)",
		"singular worker noun"
	)
	var delivering_only: Dictionary = ResourceHudRates.empty_worker_counts()
	delivering_only[&"food"] = {ResourceHudRates.GATHERING: 0, ResourceHudRates.DELIVERING: 2, ResourceHudRates.TOTAL: 0}
	assert_eq(
		ResourceHudRates.format_tooltip(&"food", 90.0, delivering_only),
		"Food — +90 / min · 2 workers (0 gathering, 2 delivering)",
		"total is derived when missing"
	)


func test_idle_button_copy_and_tooltip() -> void:
	assert_eq(ResourceHudRates.format_idle_button(0), "Idle workers: 0", "zero idle copy")
	assert_eq(ResourceHudRates.format_idle_button(3), "Idle workers: 3", "positive idle copy")
	assert_eq(ResourceHudRates.format_idle_button(-4), "Idle workers: 0", "negative clamps to zero")
	assert_eq(
		ResourceHudRates.IDLE_TOOLTIP_TEXT,
		"Select idle worker (.) — Shift+click selects all idle workers",
		"idle button tooltip contract"
	)


func test_normalize_resource_kind() -> void:
	assert_eq(ResourceHudRates.normalize_resource_kind(&"tree"), &"wood", "tree yields wood")
	assert_eq(ResourceHudRates.normalize_resource_kind(&"logs"), &"wood", "logs yield wood")
	assert_eq(ResourceHudRates.normalize_resource_kind(&"wood"), &"wood", "wood stack yields wood")
	assert_eq(ResourceHudRates.normalize_resource_kind(&"stone"), &"stone", "stone stays stone")
	assert_eq(ResourceHudRates.normalize_resource_kind(&"gold"), &"gold", "gold stays gold")
	for food_kind: StringName in [&"berry", &"sheep", &"deer", &"boar", &"fish", &"food", &"field"]:
		assert_eq(ResourceHudRates.normalize_resource_kind(food_kind), &"food", "%s yields food" % String(food_kind))
	assert_eq(ResourceHudRates.normalize_resource_kind(&"iron"), &"", "iron is not in the column")
	assert_eq(ResourceHudRates.normalize_resource_kind(&""), &"", "empty stays empty")


func test_classify_worker_by_task_target_and_phase() -> void:
	var world := FakeWorld.new()
	world.nodes[10] = FakeNode.new(&"tree")
	world.nodes[11] = FakeNode.new(&"berry")
	world.nodes[12] = FakeNode.new(&"iron")
	world.buildings[20] = FakeBuilding.new(true)
	world.buildings[21] = FakeBuilding.new(false)

	var archer := FakeUnit.new(1)
	archer.worker = false
	assert_eq(ResourceHudRates.classify_worker(archer, world).get("resource"), &"", "non-worker is ignored")

	var idle := FakeUnit.new(2)
	assert_eq(ResourceHudRates.classify_worker(idle, world).get("activity"), &"", "idle worker has no resource")

	var chopper := _worker(3, &"gather", &"to_node", 10)
	var chopper_info: Dictionary = ResourceHudRates.classify_worker(chopper, world)
	assert_eq(chopper_info.get("resource"), &"wood", "tree gatherer maps to wood")
	assert_eq(chopper_info.get("activity"), &"gathering", "walking to tree counts as gathering")
	chopper.phase = &"harvest"
	assert_eq(ResourceHudRates.classify_worker(chopper, world).get("activity"), &"gathering", "chopping counts as gathering")

	var picker := _worker(4, &"gather", &"harvest", 11)
	var picker_info: Dictionary = ResourceHudRates.classify_worker(picker, world)
	assert_eq(picker_info.get("resource"), &"food", "berry bush maps to food")
	assert_eq(picker_info.get("activity"), &"gathering", "berry picking counts as gathering")

	var farmer := _worker(5, &"gather", &"harvest", 20)
	assert_eq(ResourceHudRates.classify_worker(farmer, world).get("resource"), &"food", "field building maps to food")

	var miner := _worker(6, &"gather", &"harvest", 12)
	assert_eq(ResourceHudRates.classify_worker(miner, world).get("resource"), &"", "iron gatherer stays out of the column")

	var builder := _worker(7, &"build", &"", 21)
	assert_eq(ResourceHudRates.classify_worker(builder, world).get("activity"), &"", "builder is not counted as gathering")

	# Missing target falls back to the carried kind while still gathering.
	var orphan := _worker(8, &"gather", &"to_node", 999)
	orphan.carried_kind = &"wood"
	orphan.carried_amount = 4
	assert_eq(ResourceHudRates.classify_worker(orphan, world).get("resource"), &"wood", "fallback to carried kind")

	var to_dropoff := _worker(9, &"gather", &"to_dropoff", 10)
	var dropoff_info: Dictionary = ResourceHudRates.classify_worker(to_dropoff, world)
	assert_eq(dropoff_info.get("activity"), &"delivering", "drop-off phase counts as delivering")

	var hauler := _worker(10, &"deliver", &"to_dropoff", 10)
	hauler.carried_kind = &"stone"
	hauler.carried_amount = 10
	var hauler_info: Dictionary = ResourceHudRates.classify_worker(hauler, world)
	assert_eq(hauler_info.get("resource"), &"stone", "delivering uses the carried cargo kind")
	assert_eq(hauler_info.get("activity"), &"delivering", "deliver task counts as delivering")

	var wood_hauler := _worker(11, &"deliver", &"to_dropoff", 0)
	wood_hauler.carried_kind = &"wood"
	assert_eq(ResourceHudRates.classify_worker(wood_hauler, world).get("resource"), &"wood", "deliverer resumes with cargo")

	var shepherd := _worker(12, &"carry")
	assert_eq(ResourceHudRates.classify_worker(shepherd, world).get("resource"), &"food", "sheep carry maps to food")
	assert_eq(ResourceHudRates.classify_worker(shepherd, world).get("activity"), &"delivering", "sheep carry is delivering")


func test_collect_worker_counts_groups_by_resource_and_activity() -> void:
	var world := FakeWorld.new()
	world.nodes[10] = FakeNode.new(&"tree")
	world.nodes[11] = FakeNode.new(&"stone")
	world.nodes[12] = FakeNode.new(&"berry")

	var w1 := _worker(1, &"gather", &"harvest", 10)
	var w2 := _worker(2, &"gather", &"to_node", 10)
	var w3 := _worker(3, &"deliver", &"to_dropoff", 10)
	w3.carried_kind = &"wood"
	w3.carried_amount = 10
	var w4 := _worker(4, &"gather", &"harvest", 11)
	var w5 := _worker(5, &"gather", &"harvest", 12)
	var w6 := _worker(6, &"idle")
	var soldier := FakeUnit.new(7)
	soldier.worker = false
	var enemy_worker := _worker(8, &"gather", &"harvest", 10)
	enemy_worker.owner_player_id = ENEMY
	world.units = [w1, w2, w3, w4, w5, w6, soldier, enemy_worker]

	var counts: Dictionary = ResourceHudRates.collect_worker_counts(world, PLAYER)
	var wood: Dictionary = counts[&"wood"] as Dictionary
	assert_eq(int(wood[ResourceHudRates.GATHERING]), 2, "two wood gatherers")
	assert_eq(int(wood[ResourceHudRates.DELIVERING]), 1, "one wood deliverer")
	assert_eq(int(wood[ResourceHudRates.TOTAL]), 3, "three wood workers")
	var stone: Dictionary = counts[&"stone"] as Dictionary
	assert_eq(int(stone[ResourceHudRates.GATHERING]), 1, "one stone gatherer")
	assert_eq(int(stone[ResourceHudRates.TOTAL]), 1, "one stone worker total")
	var food: Dictionary = counts[&"food"] as Dictionary
	assert_eq(int(food[ResourceHudRates.GATHERING]), 1, "one food gatherer")
	var gold: Dictionary = counts[&"gold"] as Dictionary
	assert_eq(int(gold[ResourceHudRates.TOTAL]), 0, "no gold workers")
	assert_eq(int(wood[ResourceHudRates.DELIVERING]), 1, "enemy worker and idle worker never counted")


func test_tooltip_from_collected_counts_and_rate() -> void:
	var world := FakeWorld.new()
	world.nodes[10] = FakeNode.new(&"tree")
	world.units = [_worker(1, &"gather", &"harvest", 10), _worker(2, &"gather", &"harvest", 10)]
	var counts: Dictionary = ResourceHudRates.collect_worker_counts(world, PLAYER)
	assert_eq(
		ResourceHudRates.format_tooltip(&"wood", 96.0, counts),
		"Wood — +96 / min · 2 workers (2 gathering, 0 delivering)",
		"tooltip composed from collected counts"
	)
	assert_eq(
		ResourceHudRates.format_tooltip(&"gold", 0.0, counts),
		"Gold — +0 / min · no workers gathering",
		"empty resource row tooltip"
	)


func test_count_idle_workers_fallback_uses_hotkey_rule() -> void:
	var world := FakeWorld.new()
	var idle_one := _worker(1, &"idle")
	var idle_two := _worker(2, &"idle")
	var busy := _worker(3, &"gather", &"harvest", 10)
	var carrying_idle := _worker(4, &"idle")
	carrying_idle.carried_amount = 5
	carrying_idle.carried_kind = &"wood"
	var soldier := FakeUnit.new(5)
	soldier.worker = false
	var dead_idle := _worker(6, &"idle")
	dead_idle.alive = false
	world.units = [idle_one, idle_two, busy, carrying_idle, soldier, dead_idle]
	assert_eq(ResourceHudRates.count_idle_workers(world, PLAYER), 2, "only empty-handed living idle workers count")
	assert_eq(ResourceHudRates.count_idle_workers(null, PLAYER), 0, "missing world yields zero")
