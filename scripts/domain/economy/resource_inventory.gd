class_name ResourceInventory
extends RefCounted
## Pure authoritative resource wallet for one player: wood, stone, gold, food, iron and mana.
##
## Spending is atomic: either every cost entry is affordable and deducted, or
## nothing changes. Malformed or negative requests are rejected without mutation.
## The legacy wood/stone/gold methods keep their strict behaviour; the generic
## `*_cost` helpers accept any of the six kinds, treat missing keys as zero and
## sanitize negative entries to zero. The legacy changed signal and get_snapshot
## keep their 4-key shape; iron/mana changes are observable via extended helpers.

signal changed(wood: int, stone: int, gold: int)

const WOOD: StringName = &"wood"
const STONE: StringName = &"stone"
const GOLD: StringName = &"gold"
const FOOD: StringName = &"food"
const IRON: StringName = &"iron"
const MANA: StringName = &"mana"
const KINDS: Array[StringName] = [&"wood", &"stone", &"gold", &"food", &"iron", &"mana"]

var _amounts: Dictionary = {
	&"wood": 0, &"stone": 0, &"gold": 0, &"food": 0, &"iron": 0, &"mana": 0,
}

## Convenience accessor for the food total (read or replace, clamped >= 0).
var food: int:
	get:
		return get_amount(FOOD)
	set(value):
		var sanitized: int = maxi(value, 0)
		if sanitized == get_amount(FOOD):
			return
		_amounts[FOOD] = sanitized
		_emit_changed()


func _init(
	initial_wood: int = 0,
	initial_stone: int = 0,
	initial_gold: int = 0,
	initial_food: int = 0,
	initial_iron: int = 0,
	initial_mana: int = 0
) -> void:
	_amounts[WOOD] = maxi(initial_wood, 0)
	_amounts[STONE] = maxi(initial_stone, 0)
	_amounts[GOLD] = maxi(initial_gold, 0)
	_amounts[FOOD] = maxi(initial_food, 0)
	_amounts[IRON] = maxi(initial_iron, 0)
	_amounts[MANA] = maxi(initial_mana, 0)


func get_amount(kind: StringName) -> int:
	if not KINDS.has(kind):
		return 0
	return int(_amounts.get(kind, 0))


## Convenience accessors for the extended kinds (read or replace, clamped >= 0).
var iron: int:
	get:
		return get_amount(IRON)
	set(value):
		var sanitized: int = maxi(value, 0)
		if sanitized == get_amount(IRON):
			return
		_amounts[IRON] = sanitized
		_emit_changed()
var mana: int:
	get:
		return get_amount(MANA)
	set(value):
		var sanitized: int = maxi(value, 0)
		if sanitized == get_amount(MANA):
			return
		_amounts[MANA] = sanitized
		_emit_changed()


## Adds a non-negative amount of [param kind]. Returns the resulting total for
## that kind (unchanged when the request is invalid).
func add(kind: StringName, amount: int) -> int:
	if not KINDS.has(kind) or amount <= 0:
		return get_amount(kind)
	_amounts[kind] = int(_amounts.get(kind, 0)) + amount
	_emit_changed()
	return get_amount(kind)


## Strict legacy affordability check: unknown kinds, negative or fractional
## entries reject the whole cost.
func can_afford(cost: Dictionary) -> bool:
	for raw_kind: Variant in cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		if not KINDS.has(kind):
			return false
		var amount: Variant = cost[raw_kind]
		if not (amount is int or amount is float):
			return false
		if amount is float and not is_finite(float(amount)):
			return false
		var needed: int = int(amount)
		if needed < 0 or float(needed) != float(amount):
			return false
		if get_amount(kind) < needed:
			return false
	return true


## Generic affordability check over wood/stone/gold/food: missing keys count as
## zero and negative entries are sanitized to zero. Unknown kinds are rejected.
func can_afford_cost(cost: Dictionary) -> bool:
	var needs: Variant = _sanitize_cost(cost)
	if needs == null:
		return false
	var needed: Dictionary = needs as Dictionary
	for kind: StringName in KINDS:
		if get_amount(kind) < int(needed[kind]):
			return false
	return true


## Atomically deducts the whole strictly validated cost. Returns false otherwise.
func spend(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	var mutated: bool = false
	for raw_kind: Variant in cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		var needed: int = int(cost[raw_kind])
		if needed > 0:
			_amounts[kind] = get_amount(kind) - needed
			mutated = true
	if mutated:
		_emit_changed()
	return true


## Atomically deducts a sanitized generic cost (see [method can_afford_cost]).
func spend_cost(cost: Dictionary) -> bool:
	if not can_afford_cost(cost):
		return false
	var needs: Dictionary = _sanitize_cost(cost) as Dictionary
	var mutated: bool = false
	for kind: StringName in KINDS:
		var needed: int = int(needs[kind])
		if needed > 0:
			_amounts[kind] = get_amount(kind) - needed
			mutated = true
	if mutated:
		_emit_changed()
	return true


## Strict legacy refund: negative, fractional or unknown entries reject the
## whole refund so totals can never go negative.
func refund(cost: Dictionary) -> bool:
	for raw_kind: Variant in cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		if not KINDS.has(kind):
			return false
		var amount: Variant = cost[raw_kind]
		if not (amount is int or amount is float):
			return false
		if not is_finite(float(amount)):
			return false
		if float(amount) < 0.0 or float(int(amount)) != float(amount):
			return false
	var mutated: bool = false
	for raw_kind: Variant in cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		var amount: int = int(cost[raw_kind])
		if amount > 0:
			_amounts[kind] = get_amount(kind) + amount
			mutated = true
	if mutated:
		_emit_changed()
	return true


## Refunds a sanitized generic cost (negative entries are treated as zero).
func refund_cost(cost: Dictionary) -> bool:
	var needs: Variant = _sanitize_cost(cost)
	if needs == null:
		return false
	var needed: Dictionary = needs as Dictionary
	var mutated: bool = false
	for kind: StringName in KINDS:
		var amount: int = int(needed[kind])
		if amount > 0:
			_amounts[kind] = get_amount(kind) + amount
			mutated = true
	if mutated:
		_emit_changed()
	return true


## Legacy 4-key snapshot; iron/mana live in [method get_extended_snapshot].
func get_snapshot() -> Dictionary:
	return {
		"wood": get_amount(WOOD),
		"stone": get_amount(STONE),
		"gold": get_amount(GOLD),
		"food": get_amount(FOOD),
	}


## Extended 6-key snapshot: wood, stone, gold, food, iron and mana.
func get_extended_snapshot() -> Dictionary:
	var snapshot: Dictionary = get_snapshot()
	snapshot["iron"] = get_amount(IRON)
	snapshot["mana"] = get_amount(MANA)
	return snapshot


## Returns `{kind: sanitized_int}` for all six kinds, or null when the cost is
## malformed (non-numeric entry, non-finite float or unknown kind).
func _sanitize_cost(cost: Dictionary) -> Variant:
	var needs: Dictionary = {
		&"wood": 0, &"stone": 0, &"gold": 0, &"food": 0, &"iron": 0, &"mana": 0,
	}
	for raw_kind: Variant in cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		if not KINDS.has(kind):
			return null
		var amount: Variant = cost[raw_kind]
		if not (amount is int or amount is float):
			return null
		if amount is float and not is_finite(float(amount)):
			return null
		needs[kind] = maxi(int(amount), 0)
	return needs


func _emit_changed() -> void:
	changed.emit(get_amount(WOOD), get_amount(STONE), get_amount(GOLD))
