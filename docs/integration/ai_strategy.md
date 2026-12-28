# AI & Strategy integration (Agent 5)

**Status: wired (profile setup UX + tactical brain + island crossing).** The
original snippets below are kept as historical design notes; the implemented
integration is documented in `docs/integration/ai_tactics_difficulty.md`
(`AiProfileCatalog`, Game Setup selector + `MatchSetupState.ai_profile_id`,
world/controller profile plumbing, `StrategicPlanner`/`ThreatAssessor`/
`CounterProduction` wiring, capture-site contest, retreat/defend/repair/cancel,
morale awareness and naval transport crossing).

## New modules (all present and tested)

| File | Public API |
|---|---|
| `scripts/domain/content/ai_profile_definition.gd` (`AiProfileDefinition extends ContentResource`) | `profile_id/display_name/description`, weights `aggression, defense, economy, naval, magic, age_advance_priority`, `build_priorities, train_priorities, preferred_units, preferred_buildings, attack_timings, attack_advantage_threshold, siege_advantage_threshold, retreat_loss_ratio, retreat_health_ratio, retreat_morale_threshold, defend_threat_threshold, resource_priorities, counter_weights, target_workers, max_ships`; `get_resource_weights()`, `get_resource_weight(kind, fallback)`, `get_counter_weight(key)`, `get_retreat_thresholds()`, `is_attack_timing_reached(t)`, `get_reached_timing_index(t)`, static `load_profiles(dir)`, `load_profile(id, dir)`; `get_content_kind() == &"ai_profile"` |
| `scripts/ai/threat_assessor.gd` (`ThreatAssessor extends RefCounted`) | `configure(player_id, options)`, `evaluate(snapshot) -> {threat_level, raw_threat_level, hotspots, enemy_value_near, enemy_value_total, hotspot_count}`, `evaluate_world(world, enemy_player_ids)`, `advance(delta) -> float`, `get_threat_level()`, `get_hotspots()`, `get_highest_threat_hotspot()`, `get_threat_at(pos, radius)`, `is_under_threat(threshold)`, `set_publish_enabled(bool)`, `reset()`, static `estimate_unit_value(entry)` |
| `scripts/ai/counter_production.gd` (`CounterProduction extends RefCounted`, static) | `analyze_enemy_composition(entries, definitions)`, `score_candidate(candidate, enemy_composition, counter_weights, context)`, `rank_counters(enemy_composition, available_units, profile, context) -> Array[Dictionary]`, `choose_counter(...) -> StringName`, `has_counter_rules()`, `reset_counter_rules_cache()`. Uses duck-typed `CounterRules.get_counter_multiplier` / `get_counter_units` when signatures are compatible (`scripts/domain/combat/counter_rules.gd`), with tag/role heuristics fallback. Loads `res://data/units/*.tres` when `context.definitions` is omitted. |
| `scripts/ai/strategic_planner.gd` (`StrategicPlanner extends RefCounted`) | `configure(profile, seed)`, `get_resource_priorities(state)`, `get_resource_priority(kind, state)`, `get_worker_allocation(worker_count, state)`, `should_advance_age(state)`, `rank_buildings(state) -> Array[StringName]`, `rank_production(state) -> Array[Dictionary]`, `evaluate_attack(state)`, `evaluate_retreat(state)`, `evaluate_siege(state)`, `plan_tick(state) -> Dictionary`, `choose_weighted(weights) -> int`, `reset(seed)`, `get_last_decision()`, `get_tick_count()` |

Profiles (`data/ai_profiles/`): `ai_profile.aggressive_rusher`, `ai_profile.turtle_defender`,
`ai_profile.economic_boomer`, `ai_profile.naval_dominator`, `ai_profile.magic_arcane`.

EventBus topics published: `threat_updated` (`{player_id, threat_level, threats, raw_threat_level, hotspot_count}`
from `ThreatAssessor.evaluate`) and `ai_profile_selected` (`{player_id, profile_id}` — publish from the controller, snippet 2).

## `StrategicPlanner.plan_tick(state)` packet

`{profile_id, tick, stance (&"attack"|&"defend"|&"retreat"|&"build_up"), threat_level, attack, defend, retreat, siege, retreat_reason, attack_reason, attack_advantage, attack_threshold, attack_target_kind (&"army"|&"fortification"|&"base"|&""), attack_target_position, defend_position, retreat_position, siege_target_position, siege_target_building_id, train_rankings: [{unit_id, score, role, cost, reasons, rank}], train_next, build_rankings: [StringName], build_next, worker_allocation: {wood, food, gold, stone, iron, mana}, resource_priorities, advance_age, reasons}`

Input `state` keys (all optional, safe defaults): `time`, `age_order`, `can_advance_age`,
`must_advance_age`, `advancing_age`, `resources` (wood/stone/gold/food/iron/mana),
`own_army`/`own_units` (`[{unit_id, value?, health_ratio?, morale?, role?, is_siege?, position?}]`),
`enemy_army` (`[{value?, count?, position?}]`), `enemy_units` (counter composition entries),
`available_units` (ids or defs), `available_buildings`, `age_required_buildings`,
`threat` (`{threat_level, threats}` from `ThreatAssessor`) or `threat_level`/`hotspots`,
`own_base_position`, `enemy_buildings` (`[{building_id, position, is_fortification?}]`),
`has_water`, `definitions`, `affordable_only`, `army_start_value`, `worker_count`.
The planner is deterministic for a given profile + seed + state sequence;
`choose_weighted` and equal-score production ties consume the seeded RNG.

## Controller hook snippets (`scripts/ai/skirmish_ai_controller.gd`)

Line numbers match the 18:11:27 revision (1156 lines). Each edit is < 6k chars.

### 1. Members — after line 90 (`var _ship_rotation: int = 0`)

```gdscript
const AI_PROFILE_ID: StringName = &"ai_profile.aggressive_rusher"
var _planner: StrategicPlanner = null
var _threat_assessor: ThreatAssessor = null
var _last_plan: Dictionary = {}
var _army_start_value: float = 0.0
```

### 2. `configure(world)` — replace lines 93-95

```gdscript
func configure(world: SkirmishWorld) -> void:
	_world = world
	_planner = StrategicPlanner.new()
	var profile: AiProfileDefinition = AiProfileDefinition.load_profile(AI_PROFILE_ID)
	_planner.configure(profile, AI_PLAYER_ID * 7919 + 20261227)
	_threat_assessor = ThreatAssessor.new()
	_threat_assessor.configure(AI_PLAYER_ID, {"smoothing": 0.65, "decay_rate": 0.35})
	_last_plan = {}
	_army_start_value = 0.0
	reset_timers()
	EventBus.publish(&"ai_profile_selected", {"player_id": AI_PLAYER_ID, "profile_id": _planner.get_profile_id()})
```

### 3. `advance(delta)` — insert after line 125 (`_elapsed += delta`)

```gdscript
	if _threat_assessor != null:
		_threat_assessor.advance(delta)
		if _threat_assessor.get_evaluation_count() % 2 == 0 or _decision_timer <= 0.0:
			_threat_assessor.evaluate_world(_world, [HUMAN_PLAYER_ID])
```

### 4. New helpers — append at end of file (after line 1156)

```gdscript
## Builds the StrategicPlanner state snapshot from the public SkirmishWorld API.
func _build_planner_state() -> Dictionary:
	var resources: Dictionary = _world.get_player_resources(AI_PLAYER_ID).duplicate()
	if _world.has_method("get_player_extended_resources"):
		var extended: Dictionary = _world.get_player_extended_resources(AI_PLAYER_ID)
		for kind: String in extended.keys():
			resources[kind] = extended[kind]
	var own_army: Array = []
	for unit: SkirmishUnitEntity in _world.get_units(AI_PLAYER_ID):
		if not unit.is_alive() or unit.is_worker():
			continue
		own_army.append({
			"unit_id": unit.definition.unit_id, "role": unit.definition.role,
			"value": ThreatAssessor.estimate_unit_value({"definition": unit.definition}),
			"health_ratio": unit.get_health() / maxf(unit.get_max_health(), 1.0),
			"morale": 100.0, "position": unit.global_position,
		})
	var enemy_units: Array = []
	var enemy_army: Array = []
	var enemy_buildings: Array = []
	for unit: SkirmishUnitEntity in _world.get_units(HUMAN_PLAYER_ID):
		if not unit.is_alive() or unit.is_worker():
			continue
		var entry: Dictionary = {"unit_id": unit.definition.unit_id, "definition": unit.definition, "position": unit.global_position}
		enemy_units.append(entry)
		enemy_army.append({"unit_id": unit.definition.unit_id, "value": ThreatAssessor.estimate_unit_value(entry), "position": unit.global_position})
	for building: BuildingEntity in _world.get_buildings(HUMAN_PLAYER_ID):
		if building.definition == null:
			continue
		enemy_buildings.append({"building_id": building.definition.building_id, "position": building.global_position})
	var available_units: Array = []
	for building: BuildingEntity in _world.get_buildings(AI_PLAYER_ID):
		if not building.is_constructed() or building.definition == null:
			continue
		for unit_id: StringName in building.definition.trains:
			if _world.is_unit_unlocked(AI_PLAYER_ID, unit_id) and not available_units.has(unit_id):
				available_units.append(unit_id)
	var age_definition: AgeDefinition = _world.get_next_age_definition(AI_PLAYER_ID)
	return {
		"time": _elapsed, "resources": resources,
		"can_advance_age": bool(_world.can_advance_age(AI_PLAYER_ID).get("ok", false)),
		"advancing_age": _world.is_advancing_age(AI_PLAYER_ID),
		"own_army": own_army, "enemy_army": enemy_army, "enemy_units": enemy_units,
		"available_units": available_units,
		"available_buildings": _world.get_buildable_building_ids(),
		"age_required_buildings": age_definition.required_buildings if age_definition != null else [],
		"enemy_buildings": enemy_buildings, "has_water": _world.has_water(),
		"threat": {"threat_level": _threat_assessor.get_threat_level() if _threat_assessor != null else 0.0, "threats": _threat_assessor.get_hotspots() if _threat_assessor != null else []},
		"own_base_position": _get_own_campfire_position(), "worker_count": _own_workers().size(),
		"army_start_value": _army_start_value,
	}
```

Call `_last_plan = _planner.plan_tick(_build_planner_state())` once per `_run_economy_step()` (line 166, before
`_try_age_progression()`), and update `_army_start_value = maxf(_army_start_value, sum of own army values)` after each tick.

### 5. Attack / retreat / defend / siege — replace `_run_attack_step()` body (line 276)

```gdscript
func _run_attack_step() -> void:
	if _last_plan.is_empty():
		return
	var stance: StringName = _last_plan.get("stance", &"build_up") as StringName
	if stance == &"retreat":
		var retreat_ids: Array[int] = []
		for unit: SkirmishUnitEntity in _world.get_units(AI_PLAYER_ID):
			if unit.is_alive() and not unit.is_worker() and not unit.is_naval():
				retreat_ids.append(unit.entity_id)
		if not retreat_ids.is_empty():
			_world.request_move(AI_PLAYER_ID, retreat_ids, _last_plan.get("retreat_position", _get_own_campfire_position()) as Vector3)
		return
	if stance == &"defend":
		var guard_ids: Array[int] = []
		for unit: SkirmishUnitEntity in _world.get_units(AI_PLAYER_ID):
			if unit.is_alive() and not unit.is_worker() and not unit.is_naval():
				guard_ids.append(unit.entity_id)
		if not guard_ids.is_empty():
			_world.request_move(AI_PLAYER_ID, guard_ids, _last_plan.get("defend_position", _get_own_campfire_position()) as Vector3)
		return
	if stance != &"attack":
		return
	var fighters: Array[int] = []
	var ships: Array[int] = []
	for unit: SkirmishUnitEntity in _world.get_units(AI_PLAYER_ID):
		if not unit.is_alive() or unit.is_worker():
			continue
		if unit.is_naval():
			ships.append(unit.entity_id)
		else:
			fighters.append(unit.entity_id)
	if fighters.size() >= MIN_ATTACK_ARMY:
		var target: Node3D = null
		if bool(_last_plan.get("siege", false)):
			var siege_id: StringName = _last_plan.get("siege_target_building_id", &"") as StringName
			if siege_id != &"":
				target = _world.get_building_by_id(_find_enemy_building_entity(siege_id))
		if target == null:
			target = _pick_attack_target()
		if target != null:
			_world.request_attack(AI_PLAYER_ID, fighters, int(target.get("entity_id")))
	if not ships.is_empty():
		var naval_target: Node3D = _pick_naval_attack_target()
		if naval_target != null:
			_world.request_attack(AI_PLAYER_ID, ships, int(naval_target.get("entity_id")))
```

(Add a tiny `_find_enemy_building_entity(building_id: StringName) -> int` helper that returns the
`entity_id` of the first enemy building with that definition id, or 0. The existing fallback
`_pick_attack_target()` / `_pick_naval_attack_target()` still handle naval and default targets.)

### 6. Counter-unit production — replace lines 907-921 inside `_try_train_units()`

```gdscript
		var candidates: Array[StringName] = []
		for unit_id: StringName in building.definition.trains:
			if _world.is_unit_unlocked(AI_PLAYER_ID, unit_id):
				candidates.append(unit_id)
		if candidates.is_empty():
			continue
		var ranked: Array[StringName] = []
		for entry: Dictionary in _last_plan.get("train_rankings", []) as Array:
			var ranked_id: StringName = entry.get("unit_id", &"") as StringName
			if candidates.has(ranked_id) and not ranked.has(ranked_id):
				ranked.append(ranked_id)
		for unit_id: StringName in candidates:
			if not ranked.has(unit_id):
				ranked.append(unit_id)
		for candidate_id: StringName in ranked:
			var result: Dictionary = _world.request_train(AI_PLAYER_ID, building.entity_id, candidate_id)
			if bool(result.get("ok", false)):
				_train_rotation += 1
				break
```

### 7. Planner building priority — `_next_planned_building_id()` (line 1048)

```gdscript
func _next_planned_building_id() -> StringName:
	for raw_id: Variant in (_last_plan.get("build_rankings", []) as Array):
		var building_id: StringName = raw_id as StringName
		for entry: Dictionary in BUILD_PLAN:
			if entry["id"] == building_id and _count_own_buildings(building_id) < int(entry["count"]) and _world.is_building_unlocked(AI_PLAYER_ID, building_id):
				return building_id
	return &""
```

### 8. Economy weights / workers — `_desired_worker_distribution(worker_count)` (line 500)

```gdscript
func _desired_worker_distribution(worker_count: int) -> Dictionary:
	if _planner == null:
		return {&"wood": worker_count, &"stone": 0, &"gold": 0, &"food": 0}
	var resources: Dictionary = _last_plan.get("resources_for_workers", _world.get_player_resources(AI_PLAYER_ID)) as Dictionary
	var allocation: Dictionary = _planner.get_worker_allocation(worker_count, {"resources": resources})
	return {&"wood": int(allocation.get(&"wood", 0)), &"stone": int(allocation.get(&"stone", 0)), &"gold": int(allocation.get(&"gold", 0)), &"food": int(allocation.get(&"food", 0))}
```

(Use `_world.get_player_resources(AI_PLAYER_ID)` as the state resources; iron/mana allocation
returned by the planner is ignored by the legacy 4-kind worker loop.)

### 9. Age pacing — `_try_age_progression()` (line 204)

Gate the advance on `bool(_last_plan.get("advance_age", true))` when `_last_plan` is populated
(boom/arcane profiles advance early; rusher holds until army-ready or first timing). Profile
selection can be swapped by changing `AI_PROFILE_ID` or calling `_planner.set_profile(AiProfileDefinition.load_profile(id))`.

## Phased adoption

If a lighter integration is preferred, steps 1-4 plus a profile swap in `configure()` already
publish `ai_profile_selected`, drive `threat_updated`, and make the planner available for later
steps without changing existing controller behaviour. Steps 5-9 can then be enabled one at a
time; each keeps the legacy fallback path when `_last_plan` is empty.
