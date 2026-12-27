class_name DiplomacyState
extends RefCounted
## Symmetric diplomacy between players: ally / neutral / enemy, tribute
## transfers validated against duck-typed inventories and allied vision sharing.
##
## Relationships are symmetric and default to neutral; a player is always
## allied with itself. State changes emit [signal diplomacy_changed] and
## publish `diplomacy_changed` on [EventBus] with
## `{player_id, other_player_id, state, previous_state, event}`.

signal diplomacy_changed(player_id: int, other_player_id: int, state: StringName)
signal tribute_sent(from_player_id: int, to_player_id: int, resources: Dictionary)

const STATE_ALLY: StringName = &"ally"
const STATE_NEUTRAL: StringName = &"neutral"
const STATE_ENEMY: StringName = &"enemy"
const STATES: Array[StringName] = [&"ally", &"neutral", &"enemy"]

const REASON_OK: StringName = &""
const REASON_INVALID_PLAYER: StringName = &"invalid_player"
const REASON_SAME_PLAYER: StringName = &"same_player"
const REASON_INVALID_STATE: StringName = &"invalid_state"
const REASON_AT_WAR: StringName = &"at_war"
const REASON_MISSING_INVENTORY: StringName = &"missing_inventory"
const REASON_INVALID_RESOURCES: StringName = &"invalid_resources"
const REASON_INSUFFICIENT_RESOURCES: StringName = &"insufficient_resources"
const REASON_TRANSFER_FAILED: StringName = &"transfer_failed"

var _relations: Dictionary = {}
var _players: Dictionary = {}
var _tribute_log: Array[Dictionary] = []
var _publish_to_bus: bool = true


func configure(options: Dictionary = {}) -> void:
	_publish_to_bus = bool(options.get("publish_to_event_bus", true))


func reset() -> void:
	_relations.clear()
	_players.clear()
	_tribute_log.clear()


func register_player(player_id: int) -> bool:
	if player_id <= 0:
		return false
	_players[player_id] = true
	return true


func get_players() -> Array[int]:
	var ids: Array[int] = []
	for key: Variant in _players.keys():
		ids.append(int(key))
	ids.sort()
	return ids


## Sets the symmetric relation between two distinct players. Returns false for
## invalid input (same player, non-positive id, unknown state).
func set_state(player_id: int, other_player_id: int, state: StringName) -> bool:
	if player_id <= 0 or other_player_id <= 0:
		return false
	if player_id == other_player_id:
		return false
	if not STATES.has(state):
		return false
	_players[player_id] = true
	_players[other_player_id] = true
	var key: String = _pair_key(player_id, other_player_id)
	var previous: StringName = StringName(_relations.get(key, STATE_NEUTRAL))
	if previous == state:
		return true
	_relations[key] = state
	diplomacy_changed.emit(player_id, other_player_id, state)
	if _publish_to_bus:
		EventBus.publish(&"diplomacy_changed", {
			"player_id": player_id,
			"other_player_id": other_player_id,
			"state": state,
			"previous_state": previous,
			"event": &"state_changed",
		})
	return true


func get_state(player_id: int, other_player_id: int) -> StringName:
	if player_id == other_player_id and player_id > 0:
		return STATE_ALLY
	return StringName(_relations.get(_pair_key(player_id, other_player_id), STATE_NEUTRAL))


func are_allied(player_id: int, other_player_id: int) -> bool:
	if player_id <= 0 or other_player_id <= 0:
		return false
	return get_state(player_id, other_player_id) == STATE_ALLY


func are_enemies(player_id: int, other_player_id: int) -> bool:
	if player_id <= 0 or other_player_id <= 0 or player_id == other_player_id:
		return false
	return get_state(player_id, other_player_id) == STATE_ENEMY


func get_allies(player_id: int) -> Array[int]:
	var allies: Array[int] = []
	for other_id: int in get_players():
		if other_id != player_id and are_allied(player_id, other_id):
			allies.append(other_id)
	return allies


func get_enemies(player_id: int) -> Array[int]:
	var enemies: Array[int] = []
	for other_id: int in get_players():
		if are_enemies(player_id, other_id):
			enemies.append(other_id)
	return enemies


func get_relations_for(player_id: int) -> Dictionary:
	var relations: Dictionary = {}
	for other_id: int in get_players():
		if other_id != player_id:
			relations[other_id] = get_state(player_id, other_id)
	return relations


## Players whose vision is visible to [param viewer_id]: itself plus allies.
func get_vision_sources(viewer_id: int) -> Array[int]:
	var sources: Array[int] = []
	if viewer_id <= 0:
		return sources
	sources.append(viewer_id)
	for ally_id: int in get_allies(viewer_id):
		if not sources.has(ally_id):
			sources.append(ally_id)
	return sources


## Viewers that receive [param player_id]'s vision (itself plus allies).
func get_vision_sharers(player_id: int) -> Array[int]:
	return get_vision_sources(player_id)


func can_share_vision(player_id: int, other_player_id: int) -> bool:
	return player_id > 0 and other_player_id > 0 and are_allied(player_id, other_player_id)


## Vision package for a viewer: `{viewer_id, sources, shares_allied_vision}`.
func get_vision_share(viewer_id: int) -> Dictionary:
	var sources: Array[int] = get_vision_sources(viewer_id)
	return {
		"viewer_id": viewer_id,
		"sources": sources,
		"shares_allied_vision": sources.size() > 1,
	}


## Validates and atomically transfers [param resources] from one player's
## inventory to another. Inventories are duck-typed objects exposing
## `get_amount(kind)`, `add(kind, amount)` and `spend(cost)` or `spend_cost(cost)`
## (see [ResourceInventory]). Tribute between enemies is rejected.
## Returns `{ok, reason, from, to, state, transferred, cost}`.
func send_tribute(
	from_player_id: int,
	to_player_id: int,
	inventories: Dictionary,
	resources: Dictionary
) -> Dictionary:
	var result: Dictionary = {
		"ok": false, "reason": REASON_OK, "from": from_player_id, "to": to_player_id,
		"state": get_state(from_player_id, to_player_id), "transferred": {}, "cost": {},
	}
	if from_player_id <= 0 or to_player_id <= 0:
		result["reason"] = REASON_INVALID_PLAYER
		return result
	if from_player_id == to_player_id:
		result["reason"] = REASON_SAME_PLAYER
		return result
	if are_enemies(from_player_id, to_player_id):
		result["reason"] = REASON_AT_WAR
		return result
	var cost: Variant = _sanitize_resources(resources)
	if cost == null:
		result["reason"] = REASON_INVALID_RESOURCES
		return result
	var normalized: Dictionary = cost as Dictionary
	if normalized.is_empty():
		result["reason"] = REASON_INVALID_RESOURCES
		return result
	result["cost"] = normalized.duplicate()
	var from_inventory: Variant = inventories.get(from_player_id, null)
	var to_inventory: Variant = inventories.get(to_player_id, null)
	if not _is_inventory(from_inventory) or not _is_inventory(to_inventory):
		result["reason"] = REASON_MISSING_INVENTORY
		return result
	if not _inventory_can_afford(from_inventory, normalized):
		result["reason"] = REASON_INSUFFICIENT_RESOURCES
		return result
	if not _inventory_spend(from_inventory, normalized):
		result["reason"] = REASON_TRANSFER_FAILED
		return result
	if not _inventory_add_all(to_inventory, normalized):
		_inventory_add_all(from_inventory, normalized)
		result["reason"] = REASON_TRANSFER_FAILED
		return result
	_players[from_player_id] = true
	_players[to_player_id] = true
	result["ok"] = true
	result["transferred"] = normalized.duplicate()
	_tribute_log.append({
		"from": from_player_id, "to": to_player_id, "resources": normalized.duplicate(),
	})
	tribute_sent.emit(from_player_id, to_player_id, normalized)
	if _publish_to_bus:
		EventBus.publish(&"diplomacy_changed", {
			"player_id": from_player_id,
			"other_player_id": to_player_id,
			"state": get_state(from_player_id, to_player_id),
			"previous_state": get_state(from_player_id, to_player_id),
			"event": &"tribute_sent",
			"resources": normalized.duplicate(),
		})
	return result


func get_tribute_log() -> Array[Dictionary]:
	return _tribute_log.duplicate(true)


func get_snapshot() -> Dictionary:
	var pairs: Array[Dictionary] = []
	for key: Variant in _relations.keys():
		var parts: PackedStringArray = String(key).split(":")
		if parts.size() != 2:
			continue
		pairs.append({
			"player_id": int(parts[0]), "other_player_id": int(parts[1]),
			"state": StringName(_relations[key]),
		})
	pairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["player_id"]) < int(b["player_id"]) or (
			int(a["player_id"]) == int(b["player_id"]) and int(a["other_player_id"]) < int(b["other_player_id"])
		)
	)
	return {"players": get_players(), "relations": pairs, "tributes": _tribute_log.size()}


func _pair_key(player_id: int, other_player_id: int) -> String:
	var low: int = mini(player_id, other_player_id)
	var high: int = maxi(player_id, other_player_id)
	return "%d:%d" % [low, high]


func _is_inventory(candidate: Variant) -> bool:
	if candidate == null or not (candidate is Object):
		return false
	var object: Object = candidate as Object
	return object.has_method("get_amount") and object.has_method("add") and (
		object.has_method("spend_cost") or object.has_method("spend")
	)


func _sanitize_resources(resources: Dictionary) -> Variant:
	var normalized: Dictionary = {}
	for raw_kind: Variant in resources.keys():
		var kind: String = String(raw_kind).strip_edges()
		if kind.is_empty():
			return null
		var amount: Variant = resources[raw_kind]
		if not (amount is int or amount is float):
			return null
		if amount is float and (not is_finite(float(amount)) or float(int(amount)) != float(amount)):
			return null
		var units: int = int(amount)
		if units < 0:
			return null
		if units > 0:
			normalized[kind] = int(normalized.get(kind, 0)) + units
	return normalized


func _inventory_can_afford(inventory: Variant, cost: Dictionary) -> bool:
	var object: Object = inventory as Object
	for raw_kind: Variant in cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		if int(object.call("get_amount", kind)) < int(cost[raw_kind]):
			return false
	if object.has_method("spend_cost"):
		return true
	return object.has_method("can_afford") and bool(object.call("can_afford", cost))


func _inventory_spend(inventory: Variant, cost: Dictionary) -> bool:
	var object: Object = inventory as Object
	if object.has_method("spend_cost"):
		return bool(object.call("spend_cost", cost))
	return bool(object.call("spend", cost))


func _inventory_add_all(inventory: Variant, cost: Dictionary) -> bool:
	var object: Object = inventory as Object
	for raw_kind: Variant in cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		var amount: int = int(cost[raw_kind])
		if amount <= 0:
			continue
		var before: int = int(object.call("get_amount", kind))
		object.call("add", kind, amount)
		if int(object.call("get_amount", kind)) != before + amount:
			return false
	return true
