class_name WorkerSpecializationDefinition
extends ContentResource
## Authored, immutable-during-match field specialization for skirmish Workers.
##
## A Worker is specialized once, instantly and in place. The specialization
## boosts gathering of [member bonus_resources], construction speed and/or
## economy-wide hooks ([member gold_income_multiplier],
## [member research_speed_multiplier], [member trade_bonus_multiplier]) and
## pays for that edge with validated drawbacks: [member off_role_multiplier]
## slows every gathering kind outside [member bonus_resources] (and
## construction when [member build_speed_multiplier] is left neutral), while a
## sub-1.0 build/income/research/trade multiplier is an explicit penalty.
## Selecting a specialization costs the authored fee ([method get_cost]);
## zero-cost definitions stay valid for legacy/synthetic data.

const MULTIPLIER_MIN: float = 0.5
const MULTIPLIER_MAX: float = 5.0
## Drawbacks are authored in [0.5, 1.0]; 1.0 means "no drawback".
const DRAWBACK_MIN: float = 0.5
const DRAWBACK_MAX: float = 1.0
const VALID_RESOURCE_KINDS: Array[StringName] = [
	&"wood", &"stone", &"gold", &"tree", &"berry", &"sheep", &"deer", &"boar",
	&"fish", &"iron", &"mana", &"farm",
]

@export var specialization_id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
## Resource kinds whose gather rate receives [member gather_rate_multiplier].
@export var bonus_resources: Array[StringName] = []
@export_range(0.5, 5.0, 0.05) var gather_rate_multiplier: float = 1.0
@export_range(0.5, 5.0, 0.05) var build_speed_multiplier: float = 1.0
## Off-role drawback: multiplies gathering of every kind not listed in
## [member bonus_resources], and construction while [member build_speed_multiplier]
## is neutral (1.0). 1.0 = no drawback; 0.75 = 25% slower off-role work.
@export_range(0.5, 1.0, 0.05) var off_role_multiplier: float = 1.0
## Multiplier on the owner's passive gold income (Trader 1.1).
@export_range(0.5, 5.0, 0.05) var gold_income_multiplier: float = 1.0
## Multiplier on the owner's research speed (Scholar 1.25).
@export_range(0.5, 5.0, 0.05) var research_speed_multiplier: float = 1.0
## Multiplier on trade-route buy/sell value hooks (Trader 1.15).
@export_range(0.5, 5.0, 0.05) var trade_bonus_multiplier: float = 1.0
@export_range(0, 10000, 1) var wood_cost: int = 0
@export_range(0, 10000, 1) var stone_cost: int = 0
@export_range(0, 10000, 1) var gold_cost: int = 0


func get_resource_id() -> StringName:
	return specialization_id


func get_content_kind() -> StringName:
	return &"specialization"


## Returns human-readable validation errors. Empty means the definition is safe to use.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if String(specialization_id).strip_edges().is_empty():
		errors.append("specialization_id must not be empty.")
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty.")
	if wood_cost < 0 or stone_cost < 0 or gold_cost < 0:
		errors.append("resource costs must not be negative.")
	_validate_multiplier("gather_rate_multiplier", gather_rate_multiplier, errors)
	_validate_multiplier("build_speed_multiplier", build_speed_multiplier, errors)
	_validate_drawback("off_role_multiplier", off_role_multiplier, errors)
	_validate_multiplier("gold_income_multiplier", gold_income_multiplier, errors)
	_validate_multiplier("research_speed_multiplier", research_speed_multiplier, errors)
	_validate_multiplier("trade_bonus_multiplier", trade_bonus_multiplier, errors)
	var seen: Dictionary = {}
	for kind: StringName in bonus_resources:
		if not VALID_RESOURCE_KINDS.has(kind):
			errors.append("bonus_resources contains unknown resource kind '%s'." % String(kind))
		elif seen.has(kind):
			errors.append("bonus_resources contains duplicate kind '%s'." % String(kind))
		seen[kind] = true
	return errors


func is_valid() -> bool:
	return validate().is_empty()


func get_cost() -> Dictionary:
	return {"wood": wood_cost, "stone": stone_cost, "gold": gold_cost}


## True when the authored cost is not all zero.
func has_cost() -> bool:
	return wood_cost + stone_cost + gold_cost > 0


## True when [param kind] receives [member gather_rate_multiplier].
func applies_to_resource(kind: StringName) -> bool:
	return bonus_resources.has(kind)


## Gather multiplier for [param kind]: the bonus multiplier when listed, else
## the off-role drawback (1.0 for definitions without a drawback).
func get_gather_multiplier_for(kind: StringName) -> float:
	if not bonus_resources.has(kind):
		return get_off_role_multiplier()
	return _sanitized_multiplier(gather_rate_multiplier)


## Off-role drawback multiplier (sanitised to 1.0 when invalid).
func get_off_role_multiplier() -> float:
	if (
		not is_finite(off_role_multiplier)
		or off_role_multiplier < DRAWBACK_MIN
		or off_role_multiplier > DRAWBACK_MAX
	):
		return 1.0
	return off_role_multiplier


## Effective construction multiplier: the authored build bonus/penalty when it
## differs from 1.0, else the off-role drawback (a specialist whose trade is
## not construction builds slower). 1.0 when neither is authored.
func get_build_multiplier() -> float:
	var build: float = _sanitized_multiplier(build_speed_multiplier)
	if is_equal_approx(build, 1.0):
		return get_off_role_multiplier()
	return build


## Owner passive gold income multiplier hook (sanitised to 1.0 when invalid).
func get_gold_income_multiplier() -> float:
	return _sanitized_multiplier(gold_income_multiplier)


## Owner research speed multiplier hook (sanitised to 1.0 when invalid).
func get_research_speed_multiplier() -> float:
	return _sanitized_multiplier(research_speed_multiplier)


## Owner trade value multiplier hook (sanitised to 1.0 when invalid).
func get_trade_bonus_multiplier() -> float:
	return _sanitized_multiplier(trade_bonus_multiplier)


## True when any drawback field is below 1.0.
func has_drawback() -> bool:
	return get_drawback_summary() != "No drawback"


## Short advantage text without the specialization name, e.g. "+60% wood",
## "+60% stone & gold" or "+80% build speed". Lists positive multipliers only;
## penalties are reported by [method get_drawback_summary].
func get_bonus_summary() -> String:
	var parts: PackedStringArray = PackedStringArray()
	var gather: float = _sanitized_multiplier(gather_rate_multiplier)
	if not bonus_resources.is_empty() and gather > 1.0:
		parts.append("%s %s" % [_format_percent(gather), " & ".join(_bonus_kind_labels())])
	var build: float = _sanitized_multiplier(build_speed_multiplier)
	if build > 1.0:
		parts.append("%s build speed" % _format_percent(build))
	if get_gold_income_multiplier() > 1.0:
		parts.append("%s gold income" % _format_percent(get_gold_income_multiplier()))
	if get_research_speed_multiplier() > 1.0:
		parts.append("%s research speed" % _format_percent(get_research_speed_multiplier()))
	if get_trade_bonus_multiplier() > 1.0:
		parts.append("%s trade" % _format_percent(get_trade_bonus_multiplier()))
	if parts.is_empty():
		return "No bonus"
	return " · ".join(parts)


## Short drawback text without the specialization name, e.g. "-25% build speed
## · -20% other gathering" or "-30% gathering & build". Returns "No drawback"
## when every drawback field is neutral (1.0).
func get_drawback_summary() -> String:
	var parts: PackedStringArray = PackedStringArray()
	var gather: float = _sanitized_multiplier(gather_rate_multiplier)
	if not bonus_resources.is_empty() and gather < 1.0:
		parts.append("%s %s" % [_format_percent(gather), " & ".join(_bonus_kind_labels())])
	var off_role: float = get_off_role_multiplier()
	var build: float = _sanitized_multiplier(build_speed_multiplier)
	if off_role < 1.0:
		var covers_build: bool = is_equal_approx(build, 1.0)
		var scope: String = "gathering" if bonus_resources.is_empty() else "other gathering"
		if covers_build:
			scope += " & build"
		parts.append("%s %s" % [_format_percent(off_role), scope])
	if build < 1.0:
		parts.append("%s build speed" % _format_percent(build))
	if get_gold_income_multiplier() < 1.0:
		parts.append("%s gold income" % _format_percent(get_gold_income_multiplier()))
	if get_research_speed_multiplier() < 1.0:
		parts.append("%s research speed" % _format_percent(get_research_speed_multiplier()))
	if get_trade_bonus_multiplier() < 1.0:
		parts.append("%s trade" % _format_percent(get_trade_bonus_multiplier()))
	if parts.is_empty():
		return "No drawback"
	return " · ".join(parts)


func _bonus_kind_labels() -> PackedStringArray:
	var labels: PackedStringArray = PackedStringArray()
	var compact_food_bonus: bool = (
		bonus_resources.has(&"wood")
		and (
			bonus_resources.has(&"berry") or bonus_resources.has(&"sheep")
			or bonus_resources.has(&"deer") or bonus_resources.has(&"boar")
		)
	)
	for kind: StringName in bonus_resources:
		# Farmer covers wood plus all food animals; keep the legacy compact
		# "+60% wood" HUD label while bonus_resources drives the real math.
		if compact_food_bonus and kind != &"wood":
			continue
		labels.append(String(kind))
	return labels


func _validate_multiplier(label: String, value: float, errors: PackedStringArray) -> void:
	if not is_finite(value) or value < MULTIPLIER_MIN or value > MULTIPLIER_MAX:
		errors.append("%s must be within [%.2f, %.2f]." % [label, MULTIPLIER_MIN, MULTIPLIER_MAX])


func _validate_drawback(label: String, value: float, errors: PackedStringArray) -> void:
	if not is_finite(value) or value < DRAWBACK_MIN or value > DRAWBACK_MAX:
		errors.append("%s must be within [%.2f, %.2f]." % [label, DRAWBACK_MIN, DRAWBACK_MAX])


func _sanitized_multiplier(value: float) -> float:
	if not is_finite(value) or value < MULTIPLIER_MIN or value > MULTIPLIER_MAX:
		return 1.0
	return value


func _format_percent(multiplier: float) -> String:
	var percent: int = roundi((multiplier - 1.0) * 100.0)
	if percent >= 0:
		return "+%d%%" % percent
	return "%d%%" % percent
