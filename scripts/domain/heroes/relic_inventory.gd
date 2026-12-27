class_name RelicInventory
extends RefCounted
## Relic collection and equipped slots for one hero.
##
## Slot count defaults to [constant DEFAULT_SLOT_COUNT] and is overridden by
## `relic_slots` on the hero definition. Collected relics are owned permanently
## for the match and auto-equip while a slot is free; equipped relics contribute
## their bonuses to [method get_global_bonuses]. Duplicate relics never stack.

const REASON_OK: StringName = &"ok"
const REASON_ALREADY_OWNED: StringName = &"already_owned"
const REASON_INVALID_RELIC: StringName = &"invalid_relic"
const REASON_DISABLED: StringName = &"disabled"
const REASON_NO_FREE_SLOT: StringName = &"no_free_slot"
const REASON_NOT_OWNED: StringName = &"not_owned"
const REASON_ALREADY_EQUIPPED: StringName = &"already_equipped"
const REASON_NOT_EQUIPPED: StringName = &"not_equipped"
const REASON_INVALID_SLOT: StringName = &"invalid_slot"

const DEFAULT_SLOT_COUNT: int = 3
const MIN_SLOT_COUNT: int = 0
const MAX_SLOT_COUNT: int = 8

var _slot_count: int = DEFAULT_SLOT_COUNT
var _owned: Array[RelicDefinition] = []
var _equipped: Array[RelicDefinition] = []


func _init(slot_count: int = DEFAULT_SLOT_COUNT) -> void:
	_slot_count = clampi(slot_count, MIN_SLOT_COUNT, MAX_SLOT_COUNT)


## Applies the hero definition's `relic_slots` (falling back to the default).
func configure(definition: HeroDefinition) -> void:
	if definition == null:
		return
	var raw: Variant = definition.get("relic_slots")
	if raw is int or raw is float:
		set_slot_count(int(raw))


func get_slot_count() -> int:
	return _slot_count


## Changes the slot count, clamping to 1..[constant MAX_SLOT_COUNT]. Relics that
## no longer fit stay owned but are unequipped.
func set_slot_count(count: int) -> void:
	_slot_count = clampi(count, MIN_SLOT_COUNT, MAX_SLOT_COUNT)
	while _equipped.size() > _slot_count:
		_equipped.remove_at(_equipped.size() - 1)


func get_free_slot_count() -> int:
	return maxi(_slot_count - _equipped.size(), 0)


func has_free_slot() -> bool:
	return _equipped.size() < _slot_count


## Adds [param relic] to the owned collection and auto-equips it when possible.
func collect(relic: RelicDefinition) -> Dictionary:
	var invalid_reason: StringName = _check_relic(relic)
	if invalid_reason != REASON_OK:
		return _result(false, invalid_reason, relic)
	if is_owned(relic.relic_id):
		return _result(false, REASON_ALREADY_OWNED, relic)
	_owned.append(relic)
	var equipped: bool = false
	var slot_index: int = -1
	if has_free_slot():
		_equipped.append(relic)
		equipped = true
		slot_index = _equipped.size() - 1
	var outcome: Dictionary = _result(true, REASON_OK, relic)
	outcome["collected"] = true
	outcome["equipped"] = equipped
	outcome["slot_index"] = slot_index
	return outcome


## Moves an owned relic into a free slot.
func equip(relic: RelicDefinition) -> Dictionary:
	var invalid_reason: StringName = _check_relic(relic)
	if invalid_reason != REASON_OK:
		return _result(false, invalid_reason, relic)
	if not is_owned(relic.relic_id):
		return _result(false, REASON_NOT_OWNED, relic)
	if is_equipped(relic.relic_id):
		return _result(false, REASON_ALREADY_EQUIPPED, relic)
	if not has_free_slot():
		return _result(false, REASON_NO_FREE_SLOT, relic)
	_equipped.append(relic)
	var outcome: Dictionary = _result(true, REASON_OK, relic)
	outcome["equipped"] = true
	outcome["slot_index"] = _equipped.size() - 1
	return outcome


## Swaps the relic in [param slot_index] with an owned, unequipped relic.
func replace_slot(slot_index: int, relic: RelicDefinition) -> Dictionary:
	if slot_index < 0 or slot_index >= _equipped.size():
		return _result(false, REASON_INVALID_SLOT, relic)
	var invalid_reason: StringName = _check_relic(relic)
	if invalid_reason != REASON_OK:
		return _result(false, invalid_reason, relic)
	if not is_owned(relic.relic_id):
		return _result(false, REASON_NOT_OWNED, relic)
	if is_equipped(relic.relic_id):
		return _result(false, REASON_ALREADY_EQUIPPED, relic)
	_equipped[slot_index] = relic
	var outcome: Dictionary = _result(true, REASON_OK, relic)
	outcome["equipped"] = true
	outcome["slot_index"] = slot_index
	return outcome


func unequip(relic_id: StringName) -> Dictionary:
	var index: int = get_slot_index(relic_id)
	if index < 0:
		var missing: Dictionary = _result(false, REASON_NOT_EQUIPPED, null)
		missing["relic_id"] = relic_id
		return missing
	var removed: RelicDefinition = _equipped[index]
	_equipped.remove_at(index)
	var outcome: Dictionary = _result(true, REASON_OK, removed)
	outcome["equipped"] = false
	outcome["slot_index"] = -1
	return outcome


## Removes a relic from the owned collection (and unequips it when needed).
func remove_relic(relic_id: StringName) -> bool:
	_equipped.erase(_find_owned(relic_id))
	var owned_index: int = _owned_index(relic_id)
	if owned_index < 0:
		return false
	_owned.remove_at(owned_index)
	return true


func is_owned(relic_id: StringName) -> bool:
	return _owned_index(relic_id) >= 0


func is_equipped(relic_id: StringName) -> bool:
	return get_slot_index(relic_id) >= 0


## Slot position of an equipped relic, or -1 when it is not equipped.
func get_slot_index(relic_id: StringName) -> int:
	for index: int in range(_equipped.size()):
		if _equipped[index] != null and _equipped[index].relic_id == relic_id:
			return index
	return -1


func get_owned_relics() -> Array[RelicDefinition]:
	return _owned.duplicate()


func get_owned_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for relic: RelicDefinition in _owned:
		ids.append(relic.relic_id)
	return ids


func get_equipped_relics() -> Array[RelicDefinition]:
	return _equipped.duplicate()


func get_equipped_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for relic: RelicDefinition in _equipped:
		ids.append(relic.relic_id)
	return ids


## Aggregated bonuses from equipped relics (see [RelicDefinition.apply_to_bonuses]).
func get_global_bonuses() -> Dictionary:
	return apply_to_bonuses({})


## Folds every equipped relic's bonuses into [param target] and returns the result.
func apply_to_bonuses(target: Dictionary = {}) -> Dictionary:
	var combined: Dictionary = target.duplicate(true)
	for relic: RelicDefinition in _equipped:
		if relic != null:
			combined = relic.apply_to_bonuses(combined)
	return combined


func get_bonus(key: String) -> float:
	var value: Variant = get_global_bonuses().get(key, 0.0)
	return float(value)


## For multiplier keys: the effective factor (`1.0 + summed percentage delta`).
func get_effective_multiplier(key: String) -> float:
	return 1.0 + get_bonus(key)


## For flat keys: [param base_value] plus the summed relic bonus.
func get_effective_bonus(key: String, base_value: float = 0.0) -> float:
	return base_value + get_bonus(key)


func clear() -> void:
	_owned.clear()
	_equipped.clear()


func _check_relic(relic: RelicDefinition) -> StringName:
	if relic == null:
		return REASON_INVALID_RELIC
	if relic.has_method("is_valid") and not relic.is_valid():
		return REASON_INVALID_RELIC
	var enabled_value: Variant = relic.get("enabled")
	if enabled_value is bool and not (enabled_value as bool):
		return REASON_DISABLED
	return REASON_OK


func _result(ok: bool, reason: StringName, relic: RelicDefinition) -> Dictionary:
	var relic_id: StringName = &""
	if relic != null:
		relic_id = relic.relic_id
	return {
		"ok": ok,
		"reason": reason,
		"relic_id": relic_id,
		"collected": false,
		"equipped": false,
		"slot_index": -1,
	}


func _owned_index(relic_id: StringName) -> int:
	for index: int in range(_owned.size()):
		if _owned[index] != null and _owned[index].relic_id == relic_id:
			return index
	return -1


func _find_owned(relic_id: StringName) -> RelicDefinition:
	var index: int = _owned_index(relic_id)
	return _owned[index] if index >= 0 else null
