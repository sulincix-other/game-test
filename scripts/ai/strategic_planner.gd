class_name StrategicPlanner
extends RefCounted
## Deterministic, profile-driven strategic planner for one AI player.
##
## Turns a profile ([AiProfileDefinition]), a plain state Dictionary snapshot
## and optional threat data ([ThreatAssessor]) into
## a single decision packet: economy weights, worker allocation, age pacing,
## counter-unit production rankings, building priorities and attack / defend /
## retreat / siege decisions. No scene tree or UI dependencies; identical
## profile + seed + state sequence always produces identical decisions.

const DEFAULT_SEED: int = 20261227
const DEFAULT_PROFILE_ID: StringName = &"ai_profile.aggressive_rusher"
const RESOURCE_KINDS: Array[StringName] = [&"wood", &"food", &"gold", &"stone", &"iron", &"mana"]
const LOW_STOCK_THRESHOLDS: Dictionary = {
	&"wood": 100.0, &"food": 80.0, &"gold": 80.0, &"stone": 40.0, &"iron": 20.0, &"mana": 10.0,
}
const DEFENSIVE_BUILDING_TOKENS: Array[String] = ["tower", "wall", "bastion", "shrine"]
const MAGIC_BUILDING_TOKENS: Array[String] = ["university", "shrine", "blacksmith", "tavern", "command_post"]
const FORTIFICATION_TOKENS: Array[String] = ["tower", "wall", "bastion", "fort", "keep", "gate"]
const LOW_STOCK_BOOST: float = 1.35
const RUSH_ARMY_BOOST: float = 0.2
const BOOM_ECONOMY_BOOST: float = 0.2
const NAVAL_WOOD_BOOST: float = 0.3
const MAGIC_MANA_BOOST: float = 0.5
const THREAT_DEFENSE_BOOST: float = 0.35
const SIEGE_AGGRESSION_DISCOUNT: float = 0.15
const PRODUCTION_TIE_WINDOW: float = 0.05
const STANCE_ATTACK: StringName = &"attack"
const STANCE_DEFEND: StringName = &"defend"
const STANCE_RETREAT: StringName = &"retreat"
const STANCE_BUILD_UP: StringName = &"build_up"

var _profile: AiProfileDefinition = null
var _seed: int = DEFAULT_SEED
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _tick_count: int = 0
var _last_decision: Dictionary = {}
## Per-plan_tick typed entry caches: own/enemy army arrays are normalized once
## per tick instead of re-copying thousands of entries in every sub-decision.
var _scoped_own_entries: Array[Dictionary] = []
var _scoped_enemy_entries: Array[Dictionary] = []
var _scoped_cache_active: bool = false
var _scoped_own_value: float = 0.0
var _scoped_health_sum: float = 0.0
var _scoped_morale_sum: float = 0.0
var _scoped_siege_units: int = 0
var _scoped_own_count: int = 0
var _scoped_own_metrics_ready: bool = false
var _scoped_enemy_value: float = 0.0
var _scoped_fortifications: Array[Dictionary] = []


## Binds [param profile] and seeds the deterministic RNG. A null profile falls
## back to the default aggressive rusher `.tres` (or a bare default definition).
func configure(profile: AiProfileDefinition, seed_value: int = DEFAULT_SEED) -> void:
	_profile = profile
	if _profile == null:
		_profile = AiProfileDefinition.load_profile(DEFAULT_PROFILE_ID)
	if _profile == null:
		_profile = AiProfileDefinition.new()
	_seed = seed_value
	_rng = RandomNumberGenerator.new()
	_rng.seed = seed_value
	_tick_count = 0
	_last_decision = {}


func set_profile(profile: AiProfileDefinition) -> void:
	_profile = profile


func get_profile() -> AiProfileDefinition:
	return _profile


func get_profile_id() -> StringName:
	return _profile.profile_id if _profile != null else &""


func get_seed() -> int:
	return _seed


func get_tick_count() -> int:
	return _tick_count


func get_last_decision() -> Dictionary:
	return _last_decision.duplicate(true)


## Resets tick counters and re-seeds the RNG (same seed reproduces sequences).
func reset(seed_value: int = -1) -> void:
	if seed_value >= 0:
		_seed = seed_value
	_rng = RandomNumberGenerator.new()
	_rng.seed = _seed
	_tick_count = 0
	_last_decision = {}


## Deterministic seeded weighted pick over [param weights] (non-negative).
## Returns -1 when options are empty or all weights are <= 0.
func choose_weighted(weights: Array) -> int:
	if weights.is_empty():
		return -1
	var total: float = 0.0
	for raw: Variant in weights:
		total += maxf(float(raw), 0.0)
	if total <= 0.0:
		return -1
	var roll: float = _rng.randf() * total
	var running: float = 0.0
	for index: int in range(weights.size()):
		running += maxf(float(weights[index]), 0.0)
		if roll < running:
			return index
	return weights.size() - 1


## Resource priority weights for the six economy layers, normalized to sum 1.
## Adjusts the profile's authored weights for low stocks, rush vs boom pacing,
## naval wood demand, arcane mana demand, age advancement and home threat.
func get_resource_priorities(state: Dictionary = {}) -> Dictionary:
	if _profile == null:
		return _equal_weights()
	var weights: Dictionary = _profile.get_resource_weights()
	var resources: Dictionary = state.get("resources", {}) as Dictionary if state.get("resources", null) is Dictionary else {}
	for kind: StringName in RESOURCE_KINDS:
		var amount: float = float(resources.get(kind, resources.get(String(kind), 0.0)))
		var threshold: float = float(LOW_STOCK_THRESHOLDS.get(kind, 0.0))
		if threshold > 0.0 and amount < threshold:
			weights[kind] = float(weights[kind]) * LOW_STOCK_BOOST
	var aggression: float = _profile.aggression
	var economy: float = _profile.economy
	var naval: float = _profile.naval
	var magic: float = _profile.magic
	var defense: float = _profile.defense
	var time: float = float(state.get("time", 0.0))
	var early_window: bool = _profile.attack_timings.is_empty() or time < _profile.attack_timings[0]
	if early_window or aggression >= 0.6:
		var rush_scale: float = aggression if early_window else aggression * 0.5
		weights[&"wood"] = float(weights[&"wood"]) * (1.0 + RUSH_ARMY_BOOST * 0.75 * rush_scale)
		weights[&"gold"] = float(weights[&"gold"]) * (1.0 + RUSH_ARMY_BOOST * rush_scale)
		weights[&"food"] = float(weights[&"food"]) * (1.0 + RUSH_ARMY_BOOST * 0.75 * rush_scale)
		weights[&"stone"] = maxf(float(weights[&"stone"]) * (1.0 - 0.25 * rush_scale), 0.05)
	if economy >= 0.7:
		weights[&"gold"] = float(weights[&"gold"]) * (1.0 + BOOM_ECONOMY_BOOST * economy)
		weights[&"wood"] = float(weights[&"wood"]) * (1.0 + BOOM_ECONOMY_BOOST * 0.5 * economy)
		weights[&"food"] = float(weights[&"food"]) * (1.0 + BOOM_ECONOMY_BOOST * 0.5 * economy)
	weights[&"wood"] = float(weights[&"wood"]) * (1.0 + NAVAL_WOOD_BOOST * naval)
	weights[&"food"] = float(weights[&"food"]) * (1.0 + 0.1 * naval)
	weights[&"mana"] = float(weights[&"mana"]) * (1.0 + MAGIC_MANA_BOOST * magic)
	weights[&"gold"] = float(weights[&"gold"]) * (1.0 + 0.1 * magic)
	if bool(state.get("can_advance_age", false)) or bool(state.get("advancing_age", false)):
		var age_boost: float = 1.0 + 0.2 * _profile.age_advance_priority
		weights[&"gold"] = float(weights[&"gold"]) * age_boost
		weights[&"wood"] = float(weights[&"wood"]) * age_boost
		weights[&"stone"] = float(weights[&"stone"]) * age_boost
	var age_order: int = int(state.get("age_order", 1))
	if age_order == 2:
		var age_up_weight: float = AiProgressionRules.age_up_weight(age_order)
		weights[&"gold"] = float(weights[&"gold"]) * age_up_weight
		weights[&"food"] = float(weights[&"food"]) * age_up_weight
	var threat: float = _threat_level_from(state)
	if threat >= _profile.defend_threat_threshold:
		var threat_boost: float = 1.0 + THREAT_DEFENSE_BOOST * defense * threat
		weights[&"wood"] = float(weights[&"wood"]) * threat_boost
		weights[&"stone"] = float(weights[&"stone"]) * threat_boost
		weights[&"food"] = float(weights[&"food"]) * (1.0 + 0.15 * defense * threat)
	var total: float = 0.0
	for kind: StringName in RESOURCE_KINDS:
		weights[kind] = maxf(float(weights[kind]), 0.01)
		total += float(weights[kind])
	var normalized: Dictionary = {}
	for kind: StringName in RESOURCE_KINDS:
		normalized[kind] = snappedf(float(weights[kind]) / total, 0.0001)
	return normalized


## Resource priority weight for one kind (wood/food/gold/stone/iron/mana).
func get_resource_priority(kind: StringName, state: Dictionary = {}) -> float:
	var priorities: Dictionary = get_resource_priorities(state)
	return float(priorities.get(kind, 0.0))


## Splits [param worker_count] land workers across the six resources using
## largest-remainder apportionment over the profile resource priorities.
func get_worker_allocation(worker_count: int, state: Dictionary = {}) -> Dictionary:
	if worker_count <= 0:
		return _empty_allocation()
	return _allocate_workers(worker_count, get_resource_priorities(state))


func _empty_allocation() -> Dictionary:
	var allocation: Dictionary = {}
	for kind: StringName in RESOURCE_KINDS:
		allocation[kind] = 0
	return allocation


func _allocate_workers(worker_count: int, weights: Dictionary) -> Dictionary:
	var allocation: Dictionary = _empty_allocation()
	if worker_count <= 0:
		return allocation
	var eligible: Array[StringName] = []
	for kind: StringName in RESOURCE_KINDS:
		# Iron and mana are specialist layers: landed workers only gather them
		# when the profile explicitly weights them at 1.0 or higher (arcane).
		if (kind == &"iron" or kind == &"mana") and _profile != null:
			if _profile.get_resource_weight(kind) < 1.0:
				continue
		eligible.append(kind)
	var total: float = 0.0
	for kind: StringName in eligible:
		total += maxf(float(weights[kind]), 0.0)
	if total <= 0.0:
		allocation[&"wood"] = worker_count
		return allocation
	var remainders: Array[Dictionary] = []
	var assigned: int = 0
	for index: int in range(eligible.size()):
		var kind: StringName = eligible[index]
		var exact: float = float(worker_count) * float(weights[kind]) / total
		var base: int = int(floor(exact))
		allocation[kind] = base
		assigned += base
		remainders.append({"kind": kind, "remainder": exact - float(base), "index": index})
	remainders.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var diff: float = float(a["remainder"]) - float(b["remainder"])
		if absf(diff) > 0.000001:
			return diff > 0.0
		return int(a["index"]) < int(b["index"]))
	var cursor: int = 0
	while assigned < worker_count and not remainders.is_empty():
		var entry: Dictionary = remainders[cursor % remainders.size()]
		allocation[entry["kind"]] = int(allocation[entry["kind"]]) + 1
		assigned += 1
		cursor += 1
	return allocation


## Age pacing: boom/arcane profiles advance as soon as affordable; rushers hold
## the age back until their army is ready or the first attack timing passed.
func should_advance_age(state: Dictionary) -> bool:
	if _profile == null or not bool(state.get("can_advance_age", false)):
		return false
	if bool(state.get("must_advance_age", false)):
		return true
	var urgency: float = _profile.age_advance_priority + 0.2 * _profile.economy - 0.25 * _profile.aggression
	if urgency >= 0.55:
		return true
	if urgency < 0.15:
		return false
	var own_units: int = _state_own_count(state)
	var elapsed: float = float(state.get("time", 0.0))
	var first_timing: float = _profile.attack_timings[0] if not _profile.attack_timings.is_empty() else 0.0
	return own_units >= 4 and elapsed >= first_timing * 0.5


## Ordered building ids for the next construction steps. Combines authored
## build/preferred priorities with state bonuses (age requirements, home threat,
## naval docks, arcane buildings) and filters by `available_buildings` when set.
func rank_buildings(state: Dictionary) -> Array[StringName]:
	if _profile == null:
		return []
	var base: Array[StringName] = []
	for building_id: StringName in _profile.build_priorities:
		if not base.has(building_id):
			base.append(building_id)
	for building_id: StringName in _profile.preferred_buildings:
		if not base.has(building_id):
			base.append(building_id)
	var available: Array = state.get("available_buildings", []) as Array if state.get("available_buildings", null) is Array else []
	var scored: Array[Dictionary] = []
	var threat: float = _threat_level_from(state)
	var has_water: bool = bool(state.get("has_water", true))
	var naval_priority: float = maxf(float(state.get("naval_priority_multiplier", 1.0)), 1.0)
	var required: Array = state.get("age_required_buildings", []) as Array if state.get("age_required_buildings", null) is Array else []
	for index: int in range(base.size()):
		var building_id: StringName = base[index]
		if not available.is_empty() and not _array_has_id(available, building_id):
			continue
		var text: String = String(building_id)
		var score: float = float(base.size() - index) * 2.0
		if _array_has_id(required, building_id):
			score += 5.0
		if threat >= _profile.defend_threat_threshold and _contains_token(text, DEFENSIVE_BUILDING_TOKENS):
			score += 3.0 * _profile.defense * threat
		if has_water and text.contains("dock"):
			if _profile.naval >= 0.6:
				score += 3.0 * _profile.naval * naval_priority
			elif naval_priority > 1.0001:
				score += 1.5 * naval_priority
		if _profile.magic >= 0.6 and _contains_token(text, MAGIC_BUILDING_TOKENS):
			score += 2.0 * _profile.magic
		if _profile.economy >= 0.7 and (text.contains("market") or text.contains("resource_camp")):
			score += 1.5 * _profile.economy
		scored.append({"id": building_id, "score": score, "index": index})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var diff: float = float(a["score"]) - float(b["score"])
		if absf(diff) > 0.0001:
			return diff > 0.0
		return int(a["index"]) < int(b["index"]))
	var ranked: Array[StringName] = []
	for entry: Dictionary in scored:
		ranked.append(entry["id"] as StringName)
	return ranked


## Ranked counter-unit production picks for the current state. Uses
## [CounterProduction] with this profile's counter weights, preferred units and
## train priorities. State keys: enemy_units (or enemy_army), available_units,
## definitions, resources, affordable_only, has_water, enemy_buildings.
func rank_production(state: Dictionary) -> Array[Dictionary]:
	if _profile == null:
		return []
	var enemy_entries: Array = _first_array(state, ["enemy_units", "enemy_army"])
	var available: Array = _first_array(state, ["available_units"])
	var context: Dictionary = {
		"definitions": state.get("definitions", {}) if state.get("definitions", null) is Dictionary else {},
		"has_water": bool(state.get("has_water", true)),
		"affordable_only": bool(state.get("affordable_only", false)),
		"enemy_fortifications": (
			_scoped_fortifications.size() if _scoped_cache_active
			else _fortifications_from_state(state).size()
		),
	}
	if state.get("resources", null) is Dictionary:
		context["resources"] = state.get("resources", {}) as Dictionary
	if state.get("counter_weights", null) is Dictionary:
		context["counter_weights"] = state.get("counter_weights", {}) as Dictionary
	return CounterProduction.rank_counters(enemy_entries, available, _profile, context)


func plan_tick(state: Dictionary) -> Dictionary:
	return _plan_tick_impl(state, true)


## Live-tick planner path: skips the unused full production ranking (the AI
## production planner ranks trainable units from counter context itself) and
## returns the packet without a second deep copy. Public plan_tick preserves
## the complete legacy packet for external callers.
func plan_tick_live(state: Dictionary) -> Dictionary:
	return _plan_tick_impl(state, false)


func _plan_tick_impl(state: Dictionary, include_production: bool) -> Dictionary:
	_tick_count += 1
	# Normalize own/enemy army arrays and aggregate math once for every
	# sub-decision this tick (retreat/attack/siege/production).
	var own_metrics_raw: Variant = state.get("own_metrics", null)
	if own_metrics_raw is Dictionary and not include_production:
		var own_metrics: Dictionary = own_metrics_raw as Dictionary
		_scoped_own_entries = [] as Array[Dictionary]
		_scoped_own_count = maxi(int(state.get("own_army_count", 0)), 0)
		_scoped_own_value = float(own_metrics.get("value", 0.0))
		_scoped_health_sum = float(own_metrics.get("health_sum", 0.0))
		_scoped_morale_sum = float(own_metrics.get("morale_sum", 0.0))
		_scoped_siege_units = int(own_metrics.get("siege_units", 0))
		_scoped_own_metrics_ready = true
	else:
		_scoped_own_entries = _collect_army_entries(_first_array(state, ["own_army", "own_units"]))
		_scoped_own_count = _scoped_own_entries.size()
		_scoped_own_metrics_ready = false
	_scoped_enemy_entries = _collect_army_entries(_first_enemy_array(state))
	_compute_scoped_metrics(state)
	_scoped_cache_active = true
	var threat_level: float = _threat_level_from(state)
	var hotspots: Array = _hotspots_from(state)
	var resource_priorities: Dictionary = get_resource_priorities(state)
	var worker_count: int = int(state.get("worker_count", state.get("workers", 0)))
	var worker_allocation: Dictionary = _allocate_workers(worker_count, resource_priorities)
	var age_decision: bool = should_advance_age(state)
	var production: Array[Dictionary] = [] as Array[Dictionary]
	var train_next: StringName = &""
	if include_production:
		production = rank_production(state)
		if not production.is_empty():
			var pool: Array[int] = [0]
			for index: int in range(1, production.size()):
				var gap: float = float(production[0]["score"]) - float(production[index]["score"])
				if gap <= PRODUCTION_TIE_WINDOW:
					pool.append(index)
			var pick_index: int = 0
			if pool.size() > 1:
				var pick_roll: int = int(_rng.randf() * float(pool.size()))
				pick_index = pool[clampi(pick_roll, 0, pool.size() - 1)]
			train_next = production[pick_index]["unit_id"] as StringName
	var buildings: Array[StringName] = rank_buildings(state)
	var build_next: StringName = buildings[0] if not buildings.is_empty() else &""
	var retreat: Dictionary = evaluate_retreat(state)
	var attack: Dictionary = evaluate_attack(state)
	var siege: Dictionary = evaluate_siege(state)
	var stance: StringName = STANCE_BUILD_UP
	var reasons: Array[StringName] = []
	if bool(retreat.get("retreat", false)):
		stance = STANCE_RETREAT
		reasons.append(&"retreat")
		reasons.append(StringName(String(retreat.get("reason", &"losses"))))
	elif threat_level >= _profile.defend_threat_threshold and (
		_profile.defense >= _profile.aggression or not bool(attack.get("attack", false))
	):
		stance = STANCE_DEFEND
		reasons.append(&"defend_home")
	elif bool(attack.get("attack", false)):
		stance = STANCE_ATTACK
		reasons.append(&"attack_window")
	else:
		reasons.append(&"build_up")
		reasons.append(StringName(String(attack.get("reason", &"waiting"))))
	var siege_active: bool = bool(siege.get("siege", false)) and stance == STANCE_ATTACK
	if siege_active:
		reasons.append(&"commit_siege")
	if age_decision:
		reasons.append(&"advance_age")
	var packet: Dictionary = {
		"profile_id": get_profile_id(),
		"tick": _tick_count,
		"stance": stance,
		"threat_level": threat_level,
		"attack": stance == STANCE_ATTACK,
		"defend": stance == STANCE_DEFEND,
		"retreat": stance == STANCE_RETREAT,
		"siege": siege_active,
		"retreat_reason": retreat.get("reason", &"") as StringName,
		"attack_reason": attack.get("reason", &"") as StringName,
		"attack_advantage": float(attack.get("advantage", 0.0)),
		"attack_threshold": float(attack.get("threshold", 0.0)),
		"attack_target_kind": attack.get("target_kind", &"") as StringName,
		"attack_target_position": attack.get("target_position", Vector3.ZERO) as Vector3,
		"defend_position": _defend_position(hotspots, state),
		"retreat_position": _retreat_position(hotspots, state),
		"siege_target_position": siege.get("target_position", Vector3.ZERO) as Vector3,
		"siege_target_building_id": siege.get("target_building_id", &"") as StringName,
		"train_rankings": production.duplicate(true),
		"train_next": train_next,
		"build_rankings": buildings.duplicate(),
		"build_next": build_next,
		"worker_allocation": worker_allocation,
		"resource_priorities": resource_priorities,
		"advance_age": age_decision,
		"reasons": reasons,
	}
	_scoped_cache_active = false
	_scoped_own_entries = []
	_scoped_enemy_entries = []
	_scoped_fortifications = []
	_scoped_own_count = 0
	_scoped_own_metrics_ready = false
	_last_decision = packet
	return packet.duplicate(true) if include_production else packet


func _compute_scoped_metrics(state: Dictionary) -> void:
	if not _scoped_own_metrics_ready:
		var own_value: float = 0.0
		var health_sum: float = 0.0
		var morale_sum: float = 0.0
		var siege_units: int = 0
		for entry: Dictionary in _scoped_own_entries:
			own_value += float(entry.get("value", 30.0))
			health_sum += clampf(float(entry.get("health_ratio", 1.0)), 0.0, 1.0)
			morale_sum += clampf(float(entry.get("morale", 100.0)), 0.0, 100.0)
			if _entry_is_siege(entry):
				siege_units += 1
		_scoped_own_value = own_value
		_scoped_health_sum = health_sum
		_scoped_morale_sum = morale_sum
		_scoped_siege_units = siege_units
		_scoped_own_count = _scoped_own_entries.size()
	var enemy_value: float = 0.0
	var team_values: Dictionary = {}
	var has_team_ids: bool = false
	for entry: Dictionary in _scoped_enemy_entries:
		var entry_value: float = float(entry.get("value", 30.0)) * maxf(float(entry.get("count", 1.0)), 0.0)
		enemy_value += entry_value
		if entry.has("team_id"):
			has_team_ids = true
			var team_key: int = int(entry.get("team_id", 0))
			team_values[team_key] = float(team_values.get(team_key, 0.0)) + entry_value
	if _scoped_enemy_entries.is_empty():
		enemy_value = maxf(float(state.get("enemy_army_value", 0.0)), 0.0)
	elif has_team_ids and team_values.size() > 1:
		# FFA: compare against the weakest single opposing team so every AI has
		# an achievable target instead of sitting at need_advantage against the
		# combined coalition (or the strongest rival) forever. Team modes keep
		# the summed opposing-team value.
		var weakest_team_value: float = INF
		for raw_value: Variant in team_values.values():
			weakest_team_value = minf(weakest_team_value, float(raw_value))
		enemy_value = weakest_team_value if weakest_team_value < INF else enemy_value
	_scoped_enemy_value = enemy_value
	_scoped_fortifications = _fortifications_from_state(state)


func _entry_is_siege(entry: Dictionary) -> bool:
	var role_raw: Variant = entry.get("role", &"")
	if role_raw is StringName and (role_raw as StringName) == &"siege":
		return true
	if role_raw is String and StringName(role_raw as String) == &"siege":
		return true
	if bool(entry.get("is_siege", false)):
		return true
	var raw_definition: Variant = entry.get("definition", null)
	if raw_definition is Object:
		var definition_role: Variant = (raw_definition as Object).get("role")
		if definition_role != null and StringName(String(definition_role)) == &"siege":
			return true
	var unit_id: String = String(entry.get("unit_id", &"")).to_lower()
	return (
		unit_id.contains("catapult") or unit_id.contains("trebuchet")
		or unit_id.contains("ballista") or unit_id.contains("battering_ram")
	)


## Retreat decision tree: losses, average health, average morale or being
## overwhelmed by a much larger nearby force. Returns
## `{retreat, reason, loss_ratio, health_ratio, morale, own_value, enemy_value, advantage}`.
func evaluate_retreat(state: Dictionary) -> Dictionary:
	var active: bool = _scoped_cache_active
	var own_count: int = _scoped_own_count if active else _state_own_count(state)
	var own: Array[Dictionary] = [] as Array[Dictionary]
	var own_value: float = _scoped_own_value if active else 0.0
	var health_sum: float = _scoped_health_sum if active else 0.0
	var morale_sum: float = _scoped_morale_sum if active else 0.0
	var enemy_value: float = _scoped_enemy_value if active else _enemy_army_value(state)
	if not active:
		own = _own_army_entries(state)
		for entry: Dictionary in own:
			own_value += float(entry.get("value", 30.0))
			health_sum += clampf(float(entry.get("health_ratio", 1.0)), 0.0, 1.0)
			morale_sum += clampf(float(entry.get("morale", 100.0)), 0.0, 100.0)
	var health_ratio: float = health_sum / float(own_count) if own_count > 0 else 1.0
	var morale: float = morale_sum / float(own_count) if own_count > 0 else 100.0
	var start_value: float = float(state.get("army_start_value", maxf(own_value, float(state.get("peak_army_value", own_value)))))
	var loss_ratio: float = 0.0
	if start_value > own_value and start_value > 0.0:
		loss_ratio = clampf(1.0 - own_value / start_value, 0.0, 1.0)
	var threat: float = _threat_level_from(state)
	var reason: StringName = &""
	var retreat: bool = false
	# Retreat is a battlefield decision: an army that is not in contact and
	# sits at home lets the defend stance handle threats instead of pulling
	# back forever while the enemy is far away.
	var in_battle: bool = bool(state.get("in_battle", false))
	var field_army: bool = bool(state.get("field_army", false))
	var nearby_enemy: float = float(state.get("enemy_near_value", enemy_value))
	if _profile != null and own_count > 0:
		if loss_ratio >= _profile.retreat_loss_ratio and in_battle:
			retreat = true
			reason = &"losses"
		elif health_ratio <= _profile.retreat_health_ratio and in_battle:
			retreat = true
			reason = &"health"
		elif morale <= _profile.retreat_morale_threshold and in_battle:
			retreat = true
			reason = &"morale"
		elif field_army and threat >= 0.85 and own_value < nearby_enemy:
			retreat = true
			reason = &"overwhelmed"
	elif own_count == 0:
		reason = &"no_army"
	return {
		"retreat": retreat, "reason": reason, "loss_ratio": loss_ratio,
		"health_ratio": health_ratio, "morale": morale, "own_value": own_value,
		"enemy_value": enemy_value, "advantage": own_value / maxf(enemy_value, 1.0),
	}


## Attack decision tree: timing window, profile-adjusted advantage threshold,
## opportunistic rush for highly aggressive profiles and home-threat hold.
func evaluate_attack(state: Dictionary) -> Dictionary:
	var active: bool = _scoped_cache_active
	var own_count: int = _scoped_own_count if active else _state_own_count(state)
	var own: Array[Dictionary] = [] as Array[Dictionary]
	var own_value: float = _scoped_own_value if active else 0.0
	var enemy_value: float = _scoped_enemy_value if active else _enemy_army_value(state)
	if not active:
		own = _own_army_entries(state)
		for entry: Dictionary in own:
			own_value += float(entry.get("value", 30.0))
	var advantage: float = own_value / maxf(enemy_value, 1.0)
	var elapsed: float = float(state.get("time", 0.0))
	var attack: bool = false
	var reason: StringName = &""
	var threshold: float = 1.2
	var timing_reached: bool = true
	var timing_index: int = -1
	if _profile != null:
		threshold = _profile.attack_advantage_threshold * (
			1.0 - 0.25 * _profile.aggression + 0.15 * _profile.defense
		)
		timing_reached = _profile.is_attack_timing_reached(elapsed)
		timing_index = _profile.get_reached_timing_index(elapsed)
		var first_timing: float = _profile.attack_timings[0] if not _profile.attack_timings.is_empty() else 0.0
		var home_threat: float = _threat_level_from(state)
		var hold_threshold: float = clampf(_profile.defend_threat_threshold + 0.25, 0.0, 1.0)
		var overwhelming: bool = _profile.aggression >= 0.9 and advantage >= threshold * 1.5
		if own_count == 0:
			reason = &"no_army"
		elif home_threat >= hold_threshold and not overwhelming:
			reason = &"home_threat"
		elif not timing_reached:
			var opportunistic: bool = (
				_profile.aggression >= 0.8 and own_count >= 2
				and advantage >= threshold * 1.5 and enemy_value <= own_value * 0.5
				and elapsed >= first_timing * 0.5
			)
			attack = opportunistic
			reason = &"opportunistic" if opportunistic else &"waiting_timing"
		elif advantage < threshold:
			reason = &"need_advantage"
		else:
			attack = true
			reason = &"advantage"
	var target_kind: StringName = &""
	var target_position: Vector3 = Vector3.ZERO
	if attack:
		var forts: Array[Dictionary] = (
			_scoped_fortifications if active else _fortifications_from_state(state)
		)
		var has_siege: bool = (
			_scoped_siege_units > 0 if active else _count_siege_units(own) > 0
		)
		if not forts.is_empty() and has_siege:
			target_kind = &"fortification"
			var fort: Dictionary = _nearest_fortification(forts, _base_position(state))
			target_position = fort.get("position", Vector3.ZERO) as Vector3
		elif enemy_value > 0.0:
			target_kind = &"army"
			target_position = _army_centroid(_enemy_army_entries(state))
		elif not forts.is_empty():
			target_kind = &"fortification"
			target_position = (_nearest_fortification(forts, _base_position(state)).get("position", Vector3.ZERO)) as Vector3
		else:
			var buildings: Array = _first_array(state, ["enemy_buildings"])
			if not buildings.is_empty():
				target_kind = &"base"
				target_position = _nearest_building_position(buildings, _base_position(state))
	return {
		"attack": attack, "reason": reason, "advantage": advantage, "threshold": threshold,
		"timing_reached": timing_reached, "timing_index": timing_index,
		"own_value": own_value, "enemy_value": enemy_value,
		"target_kind": target_kind, "target_position": target_position,
	}


## Siege decision tree: commit siege units against fortifications only with a
## profile-scaled advantage and at least one siege unit (or a huge rush lead).
func evaluate_siege(state: Dictionary) -> Dictionary:
	var active: bool = _scoped_cache_active
	var forts: Array[Dictionary] = (
		_scoped_fortifications if active else _fortifications_from_state(state)
	)
	var own_count: int = _scoped_own_count if active else _state_own_count(state)
	var own: Array[Dictionary] = [] as Array[Dictionary]
	var own_value: float = _scoped_own_value if active else 0.0
	var enemy_value: float = _scoped_enemy_value if active else _enemy_army_value(state)
	if not active:
		own = _own_army_entries(state)
		for entry: Dictionary in own:
			own_value += float(entry.get("value", 30.0))
	var advantage: float = own_value / maxf(enemy_value, 1.0)
	var siege_units: int = _scoped_siege_units if active else _count_siege_units(own)
	var threshold: float = 1.5
	if _profile != null:
		threshold = _profile.siege_advantage_threshold * (1.0 - SIEGE_AGGRESSION_DISCOUNT * _profile.aggression)
	var siege_active: bool = false
	var reason: StringName = &""
	var target: Dictionary = {}
	if forts.is_empty():
		reason = &"no_fortifications"
	elif own_count == 0:
		reason = &"no_army"
	elif advantage < threshold:
		reason = &"need_advantage"
	else:
		var rush_siege: bool = _profile != null and _profile.aggression >= 0.8 and advantage >= threshold + 0.4
		if siege_units >= 1 or rush_siege:
			siege_active = true
			reason = &"siege_ready"
			target = _nearest_fortification(forts, _base_position(state))
		else:
			reason = &"no_siege_units"
	return {
		"siege": siege_active, "reason": reason,
		"target_position": target.get("position", Vector3.ZERO) as Vector3,
		"target_building_id": target.get("building_id", &"") as StringName,
		"fortification_count": forts.size(), "own_siege_units": siege_units,
		"advantage": advantage,
	}


func _equal_weights() -> Dictionary:
	var result: Dictionary = {}
	for kind: StringName in RESOURCE_KINDS:
		result[kind] = snappedf(1.0 / float(RESOURCE_KINDS.size()), 0.0001)
	return result


func _collect_army_entries(raw: Array) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for item: Variant in raw:
		if item is Dictionary:
			entries.append(item as Dictionary)
		elif item is String or item is StringName:
			entries.append({"unit_id": StringName(String(item)), "value": 30.0})
	return entries


func _first_enemy_array(state: Dictionary) -> Array:
	var raw: Array = _first_array(state, ["enemy_army"])
	if raw.is_empty():
		return _first_array(state, ["enemy_units"])
	return raw


func _own_army_entries(state: Dictionary) -> Array[Dictionary]:
	if _scoped_cache_active:
		return _scoped_own_entries
	return _collect_army_entries(_first_array(state, ["own_army", "own_units"]))


func _state_own_count(state: Dictionary) -> int:
	var raw: Variant = state.get("own_army_count", null)
	if raw is int or raw is float:
		return maxi(int(raw), 0)
	return _own_army_entries(state).size()


func _enemy_army_entries(state: Dictionary) -> Array[Dictionary]:
	if _scoped_cache_active:
		return _scoped_enemy_entries
	return _collect_army_entries(_first_enemy_array(state))


func _enemy_army_value(state: Dictionary) -> float:
	var entries: Array[Dictionary] = _enemy_army_entries(state)
	if entries.is_empty():
		return maxf(float(state.get("enemy_army_value", 0.0)), 0.0)
	var total: float = 0.0
	for entry: Dictionary in entries:
		total += float(entry.get("value", 30.0)) * maxf(float(entry.get("count", 1.0)), 0.0)
	return total


func _count_siege_units(entries: Array[Dictionary]) -> int:
	var count: int = 0
	for entry: Dictionary in entries:
		if _entry_is_siege(entry):
			count += 1
	return count


func _threat_level_from(state: Dictionary) -> float:
	var direct: Variant = state.get("threat_level", null)
	if direct is float or direct is int:
		return clampf(float(direct), 0.0, 1.0)
	var threat: Variant = state.get("threat", null)
	if threat is Dictionary:
		var nested: Variant = (threat as Dictionary).get("threat_level", 0.0)
		if nested is float or nested is int:
			return clampf(float(nested), 0.0, 1.0)
	return 0.0


func _hotspots_from(state: Dictionary) -> Array:
	var threat: Variant = state.get("threat", null)
	if threat is Dictionary and (threat as Dictionary).get("threats", null) is Array:
		return (threat as Dictionary).get("threats", []) as Array
	var hotspots: Variant = state.get("hotspots", null)
	return hotspots as Array if hotspots is Array else []


func _fortifications_from_state(state: Dictionary) -> Array[Dictionary]:
	var forts: Array[Dictionary] = []
	for item: Variant in _first_array(state, ["enemy_buildings"]):
		if not (item is Dictionary):
			continue
		var entry: Dictionary = item as Dictionary
		var building_id: StringName = StringName(String(entry.get("building_id", &"")))
		var flagged: bool = bool(entry.get("is_fortification", false)) or _contains_token(
			String(building_id), FORTIFICATION_TOKENS
		)
		if not flagged:
			continue
		var position: Variant = entry.get("position", Vector3.ZERO)
		forts.append({
			"building_id": building_id,
			"position": position as Vector3 if position is Vector3 else Vector3.ZERO,
			"value": float(entry.get("value", 100.0)),
		})
	return forts


func _nearest_fortification(forts: Array[Dictionary], origin: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_distance: float = INF
	for fort: Dictionary in forts:
		var distance: float = _flat_distance(fort.get("position", Vector3.ZERO) as Vector3, origin)
		if best.is_empty() or distance < best_distance - 0.0001 or (
			absf(distance - best_distance) <= 0.0001
			and String(fort.get("building_id", &"")) < String(best.get("building_id", &""))
		):
			best = fort
			best_distance = distance
	return best


func _nearest_building_position(buildings: Array, origin: Vector3) -> Vector3:
	var best_position: Vector3 = Vector3.ZERO
	var best_distance: float = INF
	for item: Variant in buildings:
		if not (item is Dictionary):
			continue
		var raw_position: Variant = (item as Dictionary).get("position", Vector3.ZERO)
		if not (raw_position is Vector3):
			continue
		var position: Vector3 = raw_position as Vector3
		var distance: float = _flat_distance(position, origin)
		if distance < best_distance:
			best_distance = distance
			best_position = position
	return best_position


func _army_centroid(entries: Array[Dictionary]) -> Vector3:
	if entries.is_empty():
		return Vector3.ZERO
	var total: Vector3 = Vector3.ZERO
	var counted: int = 0
	for entry: Dictionary in entries:
		var position: Variant = entry.get("position", null)
		if position is Vector3:
			total += position as Vector3
			counted += 1
	if counted == 0:
		return Vector3.ZERO
	return total / float(counted)


func _base_position(state: Dictionary) -> Vector3:
	var value: Variant = state.get("own_base_position", Vector3.ZERO)
	return value as Vector3 if value is Vector3 else Vector3.ZERO


func _defend_position(hotspots: Array, state: Dictionary) -> Vector3:
	for item: Variant in hotspots:
		if item is Dictionary and (item as Dictionary).get("position", null) is Vector3:
			return (item as Dictionary).get("position", Vector3.ZERO) as Vector3
	return _base_position(state)


func _retreat_position(hotspots: Array, state: Dictionary) -> Vector3:
	var base: Vector3 = _base_position(state)
	for item: Variant in hotspots:
		if not (item is Dictionary) or not ((item as Dictionary).get("position", null) is Vector3):
			continue
		var hotspot: Vector3 = (item as Dictionary).get("position", Vector3.ZERO) as Vector3
		var away := Vector2(base.x - hotspot.x, base.z - hotspot.z)
		if away.length() < 0.01:
			away = Vector2(0.0, 1.0)
		else:
			away = away.normalized()
		return Vector3(base.x + away.x * 6.0, base.y, base.z + away.y * 6.0)
	return base


func _contains_token(text: String, tokens: Array[String]) -> bool:
	for token: String in tokens:
		if text.contains(token):
			return true
	return false


func _array_has_id(items: Array, wanted: StringName) -> bool:
	for item: Variant in items:
		if (item is StringName or item is String) and StringName(String(item)) == wanted:
			return true
	return false


func _first_array(state: Dictionary, keys: Array[String]) -> Array:
	for key: String in keys:
		var value: Variant = state.get(key, null)
		if value is Array:
			return value as Array
	return []


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()