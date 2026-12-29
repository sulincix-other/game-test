extends RefCounted
## Unit/building cost lookups and age-reserve affordability checks extracted
## from [SkirmishAiController]. Read-only over world data and controller state.

var _ai: SkirmishAiController = null


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


## Effective training cost for [param unit_id] paid by this AI player. Uses
## the authoritative world's nation-aware get_unit_cost when available (for
## example the nation wood/food Worker mix) and falls back to the authored
## definition cost for unknown ids or legacy worlds.
func _unit_cost(unit_id: StringName) -> Dictionary:
	if _ai._world == null:
		return {}
	var definition: UnitDefinition = _ai._world.get_unit_definition(unit_id)
	if definition == null:
		return {}
	if _ai._world.has_method("get_unit_cost"):
		var raw: Variant = _ai._world.call("get_unit_cost", _ai._player_id, unit_id)
		if raw is Dictionary:
			# Callers only read costs; avoid an allocation per candidate check.
			return raw as Dictionary
	return definition.get_cost()


## Generic resource-cost check covering wood/stone/gold/food (missing keys = 0).
func _can_afford_cost(cost: Dictionary, resources: Dictionary) -> bool:
	for raw_kind: Variant in cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		var needed: int = maxi(int(cost[raw_kind]), 0)
		if int(resources.get(kind, 0)) < needed:
			return false
	return true


## True when [param cost] is affordable without dipping into the next age's
## required resources (while that age is being saved and not yet started).
## While an age advance is already running its cost is paid, so spending is
## only checked for plain affordability.
func _can_spend_preserving_age(cost: Dictionary) -> bool:
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	if not _can_afford_cost(cost, resources):
		return false
	if not _ai._is_saving_for_age() or _ai._world.is_advancing_age(_ai._player_id):
		return true
	var next_definition: AgeDefinition = _ai._world.get_next_age_definition(_ai._player_id)
	if next_definition == null:
		return true
	var age_cost: Dictionary = _ai._world.get_age_advance_cost(_ai._player_id)
	for raw_kind: Variant in age_cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		var required_amount: int = maxi(int(age_cost[raw_kind]), 0)
		if required_amount <= 0:
			continue
		var cushion: int = 0
		match kind:
			&"wood": cushion = _ai.AGE_RESERVE_WOOD
			&"gold": cushion = _ai.AGE_RESERVE_GOLD
			&"food": cushion = _ai.AGE_RESERVE_FOOD
		var spent: int = maxi(int(cost.get(kind, 0)), 0)
		# Only spending that actually consumes an age-cost resource can dip
		# into its reserve; wood-only buildings remain allowed while gold or
		# food is being banked for the next age.
		if spent <= 0:
			continue
		if int(resources.get(kind, 0)) - spent < required_amount + cushion:
			return false
	return true
