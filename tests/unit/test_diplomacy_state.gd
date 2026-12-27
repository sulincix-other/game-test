extends "res://tests/framework/test_case.gd"
## Tests for DiplomacyState: ally/neutral/enemy, vision sharing and duck-typed
## tribute transfers through ResourceInventory.

var _bus_payloads: Array[Dictionary] = []
var _signal_events: Array[Dictionary] = []


func before_each() -> void:
	EventBus.reset()
	_bus_payloads.clear()
	_signal_events.clear()
	EventBus.subscribe(&"diplomacy_changed", func(payload: Dictionary) -> void: _bus_payloads.append(payload))


func after_each() -> void:
	EventBus.reset()


func test_defaults_to_neutral_and_is_symmetric() -> void:
	var diplomacy := DiplomacyState.new()
	assert_eq(diplomacy.get_state(1, 2), DiplomacyState.STATE_NEUTRAL, "unknown pairs are neutral")
	assert_false(diplomacy.are_allied(1, 2))
	assert_false(diplomacy.are_enemies(1, 2))
	assert_true(diplomacy.are_allied(1, 1), "a player is allied with itself")
	assert_false(diplomacy.are_enemies(1, 1))
	assert_true(diplomacy.set_state(1, 2, DiplomacyState.STATE_ALLY))
	assert_eq(diplomacy.get_state(1, 2), DiplomacyState.STATE_ALLY)
	assert_eq(diplomacy.get_state(2, 1), DiplomacyState.STATE_ALLY, "symmetric lookup")
	assert_true(diplomacy.are_allied(1, 2))
	assert_true(diplomacy.are_allied(2, 1))
	assert_false(diplomacy.are_enemies(1, 2))
	assert_eq(_bus_payloads.size(), 1)
	assert_eq(_bus_payloads[0]["player_id"], 1)
	assert_eq(_bus_payloads[0]["other_player_id"], 2)
	assert_eq(_bus_payloads[0]["state"], &"ally")
	assert_eq(_bus_payloads[0]["previous_state"], &"neutral")
	assert_true(diplomacy.set_state(2, 3, DiplomacyState.STATE_ENEMY))
	assert_eq(diplomacy.get_state(3, 2), DiplomacyState.STATE_ENEMY)
	assert_true(diplomacy.are_enemies(2, 3))
	assert_eq(diplomacy.get_allies(1), [2])
	assert_eq(diplomacy.get_enemies(2), [3])
	assert_eq(diplomacy.get_players(), [1, 2, 3])
	assert_eq(diplomacy.get_relations_for(1), {2: &"ally", 3: &"neutral"})


func test_set_state_rejects_invalid_input_and_ignores_repeats() -> void:
	var diplomacy := DiplomacyState.new()
	assert_false(diplomacy.set_state(1, 1, DiplomacyState.STATE_ALLY), "same player rejected")
	assert_false(diplomacy.set_state(0, 2, DiplomacyState.STATE_ALLY), "non-positive id rejected")
	assert_false(diplomacy.set_state(1, 0, DiplomacyState.STATE_ENEMY))
	assert_false(diplomacy.set_state(1, 2, &"vassal"), "unknown state rejected")
	assert_eq(_bus_payloads.size(), 0, "invalid changes publish nothing")
	assert_true(diplomacy.set_state(1, 2, DiplomacyState.STATE_NEUTRAL), "explicit neutral accepted")
	assert_eq(_bus_payloads.size(), 0, "neutral -> neutral is a no-op")
	assert_true(diplomacy.set_state(1, 2, DiplomacyState.STATE_ALLY))
	assert_true(diplomacy.set_state(2, 1, DiplomacyState.STATE_ALLY), "reversed repeat ignored")
	assert_eq(_bus_payloads.size(), 1, "repeat state change publishes only once")
	assert_true(diplomacy.set_state(1, 2, DiplomacyState.STATE_ENEMY))
	assert_eq(_bus_payloads.size(), 2)
	assert_eq(_bus_payloads[1]["previous_state"], &"ally")
	assert_eq(diplomacy.get_state(1, 2), DiplomacyState.STATE_ENEMY)
	assert_false(diplomacy.are_allied(1, 2))
	assert_eq(diplomacy.get_players(), [1, 2])


func test_vision_sharing_follows_alliances() -> void:
	var diplomacy := DiplomacyState.new()
	diplomacy.register_player(1)
	diplomacy.register_player(2)
	diplomacy.register_player(3)
	diplomacy.set_state(2, 3, DiplomacyState.STATE_ENEMY)
	assert_eq(diplomacy.get_vision_sources(1), [1], "alone by default")
	assert_eq(diplomacy.get_vision_sharers(1), [1])
	assert_false(diplomacy.can_share_vision(1, 2))
	assert_true(diplomacy.set_state(1, 2, DiplomacyState.STATE_ALLY))
	var viewer_package: Dictionary = diplomacy.get_vision_share(1)
	assert_eq(viewer_package["viewer_id"], 1)
	assert_eq(viewer_package["sources"], [1, 2], "allies share vision")
	assert_true(bool(viewer_package["shares_allied_vision"]))
	assert_eq(diplomacy.get_vision_sources(2), [2, 1])
	assert_eq(diplomacy.get_vision_sharers(1), [1, 2])
	assert_true(diplomacy.can_share_vision(1, 2))
	assert_false(diplomacy.can_share_vision(1, 3))
	assert_false(diplomacy.can_share_vision(2, 3), "enemies never share vision")
	assert_eq(diplomacy.get_vision_sources(3), [3])
	assert_eq(diplomacy.get_vision_sources(0), [], "invalid viewer has no sources")
	assert_false(diplomacy.get_vision_share(3)["shares_allied_vision"])
	diplomacy.set_state(1, 2, DiplomacyState.STATE_ENEMY)
	assert_eq(diplomacy.get_vision_sources(1), [1], "vision cut when alliance breaks")


func test_tribute_transfers_resources_atomically() -> void:
	var diplomacy := DiplomacyState.new()
	var inventories: Dictionary = {
		1: ResourceInventory.new(10, 5, 100, 20),
		2: ResourceInventory.new(0, 0, 10, 0),
	}
	var result: Dictionary = diplomacy.send_tribute(1, 2, inventories, {"gold": 40, "food": 10})
	assert_true(bool(result["ok"]), "tribute succeeds: %s" % str(result))
	assert_eq(result["reason"], DiplomacyState.REASON_OK)
	assert_eq(result["cost"], {"gold": 40, "food": 10})
	assert_eq(result["transferred"], {"gold": 40, "food": 10})
	assert_eq((inventories[1] as ResourceInventory).get_amount(&"gold"), 60)
	assert_eq((inventories[1] as ResourceInventory).get_amount(&"food"), 10)
	assert_eq((inventories[1] as ResourceInventory).get_amount(&"wood"), 10, "untouched resources stay")
	assert_eq((inventories[2] as ResourceInventory).get_amount(&"gold"), 50)
	assert_eq((inventories[2] as ResourceInventory).get_amount(&"food"), 10)
	assert_true(diplomacy.get_players().has(1) and diplomacy.get_players().has(2))
	assert_eq(diplomacy.get_tribute_log().size(), 1)
	assert_eq(diplomacy.get_tribute_log()[0]["from"], 1)
	assert_eq(_bus_payloads.size(), 1, "tribute publishes diplomacy_changed")
	assert_eq(_bus_payloads[0]["event"], &"tribute_sent")
	assert_eq(_bus_payloads[0]["state"], &"neutral")
	assert_eq(_bus_payloads[0]["resources"], {"gold": 40, "food": 10})
	diplomacy.set_state(1, 2, DiplomacyState.STATE_ALLY)
	var allied: Dictionary = diplomacy.send_tribute(2, 1, inventories, {"gold": 15})
	assert_true(bool(allied["ok"]), "allies can send tribute")
	assert_eq((inventories[2] as ResourceInventory).get_amount(&"gold"), 35)
	assert_eq((inventories[1] as ResourceInventory).get_amount(&"gold"), 75)
	assert_eq(diplomacy.get_tribute_log().size(), 2)


func test_tribute_validation_failures_do_not_mutate_inventories() -> void:
	var diplomacy := DiplomacyState.new()
	var first: ResourceInventory = ResourceInventory.new(10, 5, 100, 20)
	var second: ResourceInventory = ResourceInventory.new(0, 0, 10, 0)
	var inventories: Dictionary = {1: first, 2: second, 3: ResourceInventory.new(1, 1, 1, 1), 4: ResourceInventory.new(500, 0, 500, 0)}
	assert_eq(diplomacy.send_tribute(1, 1, inventories, {"gold": 5})["reason"], DiplomacyState.REASON_SAME_PLAYER)
	assert_eq(diplomacy.send_tribute(0, 2, inventories, {"gold": 5})["reason"], DiplomacyState.REASON_INVALID_PLAYER)
	assert_eq(diplomacy.send_tribute(1, 2, inventories, {})["reason"], DiplomacyState.REASON_INVALID_RESOURCES)
	assert_eq(diplomacy.send_tribute(1, 2, inventories, {"gold": -5})["reason"], DiplomacyState.REASON_INVALID_RESOURCES)
	assert_eq(diplomacy.send_tribute(1, 2, inventories, {"gold": 1.5})["reason"], DiplomacyState.REASON_INVALID_RESOURCES)
	assert_eq(diplomacy.send_tribute(1, 2, inventories, {"gold": "lots"})["reason"], DiplomacyState.REASON_INVALID_RESOURCES)
	assert_eq(diplomacy.send_tribute(1, 2, inventories, {"": 5})["reason"], DiplomacyState.REASON_INVALID_RESOURCES)
	assert_eq(diplomacy.send_tribute(1, 9, inventories, {"gold": 5})["reason"], DiplomacyState.REASON_MISSING_INVENTORY)
	assert_eq(diplomacy.send_tribute(1, 2, {1: first}, {"gold": 5})["reason"], DiplomacyState.REASON_MISSING_INVENTORY)
	assert_eq(diplomacy.send_tribute(1, 2, {1: first, 2: "not-an-inventory"}, {"gold": 5})["reason"], DiplomacyState.REASON_MISSING_INVENTORY)
	var short: Dictionary = diplomacy.send_tribute(1, 2, inventories, {"gold": 500, "food": 5})
	assert_eq(short["reason"], DiplomacyState.REASON_INSUFFICIENT_RESOURCES)
	assert_eq(first.get_amount(&"gold"), 100, "failed transfer leaves sender untouched")
	assert_eq(first.get_amount(&"food"), 20, "no partial deduction on insufficient funds")
	assert_eq(second.get_amount(&"gold"), 10, "failed transfer leaves receiver untouched")
	diplomacy.set_state(1, 3, DiplomacyState.STATE_ENEMY)
	var at_war: Dictionary = diplomacy.send_tribute(1, 3, inventories, {"gold": 10})
	assert_eq(at_war["reason"], DiplomacyState.REASON_AT_WAR, "tribute to an enemy is rejected")
	assert_eq(first.get_amount(&"gold"), 100)
	assert_eq((inventories[3] as ResourceInventory).get_amount(&"gold"), 1)
	var war_reverse: Dictionary = diplomacy.send_tribute(3, 1, inventories, {"gold": 1})
	assert_eq(war_reverse["reason"], DiplomacyState.REASON_AT_WAR, "enemy relation is symmetric")
	assert_eq((inventories[3] as ResourceInventory).get_amount(&"gold"), 1)
	assert_eq(diplomacy.get_tribute_log().size(), 0, "no log entries for rejected tributes")


func test_tribute_accepts_minimal_duck_typed_wallets() -> void:
	var diplomacy := DiplomacyState.new()
	var sender: DuckWallet = DuckWallet.new()
	sender.amounts = {&"gold": 30, &"food": 4}
	var receiver: DuckWallet = DuckWallet.new()
	var result: Dictionary = diplomacy.send_tribute(5, 6, {5: sender, 6: receiver}, {"gold": 12, "food": 2, "stone": 0})
	assert_true(bool(result["ok"]), "duck-typed wallet accepted: %s" % str(result))
	assert_eq(result["cost"], {"gold": 12, "food": 2}, "zero amounts dropped")
	assert_eq(sender.amounts[&"gold"], 18)
	assert_eq(sender.amounts[&"food"], 2)
	assert_eq(receiver.amounts[&"gold"], 12)
	assert_eq(receiver.amounts[&"food"], 2)
	var failed: Dictionary = diplomacy.send_tribute(5, 6, {5: sender, 6: receiver}, {"gold": 999})
	assert_eq(failed["reason"], DiplomacyState.REASON_INSUFFICIENT_RESOURCES)
	assert_eq(sender.amounts[&"gold"], 18)


func test_snapshot_and_reset() -> void:
	var diplomacy := DiplomacyState.new()
	diplomacy.set_state(1, 2, DiplomacyState.STATE_ALLY)
	diplomacy.set_state(3, 2, DiplomacyState.STATE_ENEMY)
	var snapshot: Dictionary = diplomacy.get_snapshot()
	assert_eq(snapshot["players"], [1, 2, 3])
	var relations: Array = snapshot["relations"] as Array
	assert_eq(relations.size(), 2)
	assert_eq((relations[0] as Dictionary)["player_id"], 1)
	assert_eq((relations[0] as Dictionary)["other_player_id"], 2)
	assert_eq((relations[0] as Dictionary)["state"], &"ally")
	assert_eq((relations[1] as Dictionary)["player_id"], 2)
	assert_eq((relations[1] as Dictionary)["other_player_id"], 3)
	assert_eq((relations[1] as Dictionary)["state"], &"enemy")
	diplomacy.reset()
	assert_eq(diplomacy.get_players().size(), 0)
	assert_eq(diplomacy.get_state(1, 2), DiplomacyState.STATE_NEUTRAL)
	assert_eq(diplomacy.get_tribute_log().size(), 0)


class DuckWallet:
	extends RefCounted
	var amounts: Dictionary = {}

	func get_amount(kind: StringName) -> int:
		return int(amounts.get(kind, 0))

	func add(kind: StringName, amount: int) -> int:
		amounts[kind] = int(amounts.get(kind, 0)) + amount
		return int(amounts[kind])

	func can_afford(cost: Dictionary) -> bool:
		for key: Variant in cost.keys():
			if get_amount(StringName(String(key))) < int(cost[key]):
				return false
		return true

	func spend(cost: Dictionary) -> bool:
		if not can_afford(cost):
			return false
		for key: Variant in cost.keys():
			amounts[StringName(String(key))] = get_amount(StringName(String(key))) - int(cost[key])
		return true
