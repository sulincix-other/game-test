# Combat & Tactics integration (Agent 2)

**Status: integration note only (not wired into `skirmish_world.gd`).**
`scripts/application/services/skirmish_world.gd` is owned by the active
frontier/wave-2 pass and was last modified at 18:12:33 (within the 8-minute
window), so it was left untouched. `scripts/entities/skirmish/*` are equally
active. Every new module below is implemented and unit/integration tested in
isolation; apply the snippets when the world owner's pass finishes. Line
numbers match the 2389-line `skirmish_world.gd` revision at 18:12:33.

## New modules (all present and tested)

| File | Public API |
|---|---|
| `scripts/domain/content/ability_definition.gd` (`AbilityDefinition extends ContentResource`) | `ability_id, display_name, description, kind (active/passive/aura), target_type (self/ally/enemy/ground/area), target_filter (allies/enemies/self/all), effect_id, radius, cast_range, cooldown, duration, tick_interval, damage_type, damage_per_tick, siege_damage, heal_per_tick, morale_delta, morale_per_tick, damage_multiplier, damage_taken_multiplier, move_speed_multiplier, range_bonus`; `is_active/is_passive/is_aura/is_ticking/is_healing/is_damaging/has_duration/has_stat_modifiers`; `get_content_kind() == &"ability"` |
| `scripts/domain/combat/damage_matrix.gd` (`DamageMatrix`) | 6 damage × 5 armor table: `get_multiplier(damage_type, armor_type)`, `get_row`, `get_matrix`, `compute_damage(base, dmg, armor, bonus := 1.0)`, `resolve(attacker_def, target_def, base_damage, context := {}) -> Dictionary` (`damage, raw_damage, base_damage, damage_type, armor_type, matrix_multiplier, tag_multiplier, bonus_multiplier, total_multiplier, attacker_id, target_id, ability_id`), `to_hit_payload(resolution)`, `read_damage_type/read_armor_type`, `is_valid_damage_type/is_valid_armor_type` |
| `scripts/domain/combat/counter_rules.gd` (`CounterRules`) | `compute_tag_bonus(attacker_def, target_def, context := {})`, `get_matched_tags`, `get_counter_multiplier(attacker, target, context := {}) -> {multiplier, matrix_multiplier, tag_multiplier, damage_type, armor_type}`, `get_counter_hint(attacker, target, context := {}) -> {attacker_id, target_id, multiplier, text, advantage, matched_tags, ...}`, `get_counter_units(target_def, attacker_defs, context := {}) -> Array[Dictionary]` ranked by multiplier then id; `get_definition_id` |
| `scripts/domain/combat/formation_rules.gd` (`FormationRules`) | `FORMATIONS = [line, wedge, shield_wall, loose]`, `is_valid`, `normalize`, `get_modifiers(formation) -> {formation, move_speed_multiplier, armor_multiplier (incoming), range_multiplier, damage_multiplier, spacing}`, individual getters, `apply_to_stats(base_stats, formation)`, `get_preferred_formation(definition)`, `compute_slots(formation, unit_count, facing := Vector3.FORWARD, spacing := -1.0) -> Array[Vector3]` |
| `scripts/domain/combat/morale_rules.gd` (`MoraleRules`) | 0..100, `DEFAULT_MORALE 70`, `SHAKEN_THRESHOLD 45`, `ROUT_THRESHOLD 20`, `RECOVERY_THRESHOLD 50` (hysteresis), `clamp_morale`, `get_state`, `resolve_state_transition(state, morale)`, `apply_change`, `apply_delta`, `tick_morale(morale, state, delta, in_combat := false)` (2/s regen, 3/s routed), `get_move_speed_multiplier/get_damage_multiplier/can_act/get_unit_modifiers`, `EVENT_DELTAS`, `get_event_delta(event_id, override := 0.0)` |
| `scripts/domain/combat/siege_rules.gd` (`SiegeRules`) | `BREACH_THRESHOLD_RATIO 0.35`, `NON_SIEGE_VS_WALL_MULTIPLIER 0.5`, `SIEGE_ROLE_VS_WALL 1.25`, `SIEGE_ROLE_VS_FORTIFIED 1.2`, `WALL_TAG_BONUSES {ram 1.6, bombard 1.4, artillery 1.35, sunder 1.25}`, `is_wall_definition/is_fortified_definition/is_fortification/is_siege_attacker/get_siege_keyword`, `get_wall_damage_multiplier(attacker, target, context := {})`, `compute_wall_damage(attacker, target, base_damage, context := {})`, `get_breach_threshold`, `get_health_ratio`, `is_breached(health, max_health)`, `blocks_movement(definition, health, max_health)`, `get_breach_state` |
| `scripts/domain/combat/amphibious_rules.gd` (`AmphibiousRules`) | `DEFAULT_MAX_LANDING_DISTANCE 2.6`, `DEFAULT_DOCK_INTERACTION_RADIUS 3.2`, `FORD_CROSSING_SPEED_MULTIPLIER 0.65`; `validate_landing(ship_pos, target_pos, context := {})`, `can_land`, `validate_dock_landing`, `get_landing_target(ship_pos, candidates, context := {})`, `is_ford_position(map_def, x, z)`, `is_in_ford(pos, center, radius)`, `validate_ford_crossing(from, to, ford_center, ford_radius)`, `get_ford_speed_multiplier(in_ford)` |
| `scripts/application/services/ability_service.gd` (`AbilityService extends RefCounted`, 900 L) | `configure(definitions)`, `get_definition/get_ability_ids/get_definition_count`, `set_target_provider/clear_target_provider`, `set_effect_handler/clear_effect_handler`, `can_cast(caster_id, ability_id)`, `cast_ability(caster_id, player_id, ability_id, target_position := Vector3.ZERO, target_id := 0)`, `activate_aura/deactivate_aura`, `set_caster_position`, `get_cooldown_remaining/is_on_cooldown/reset_cooldown`, `get_total_casts/get_total_effects_applied`, `advance(delta)`, `get_active_casts/get_active_auras`, `get_unit_modifiers(unit_id)`, `get_unit_effects`, `remove_caster(caster_id)`, `reset()` |
| `scripts/application/services/tactics_service.gd` (`TacticsService extends RefCounted`, 520 L) | `register_unit/remove_unit/has_unit/get_unit_count/get_registered_unit_ids`, `set_unit_position`, `set_retreat_point/get_retreat_point`, `get_morale/get_morale_state/is_routed/can_unit_attack/get_unit_state/get_routed_units`, `mark_in_combat/is_in_combat`, `apply_morale_delta/apply_morale_event/set_morale`, `set_formation/get_formation/get_formation_modifiers`, `get_attack_modifiers/get_rout_move`, `compute_group_slots`, `resolve_attack(...)`, `emit_combat_hit(...)`, `notify_unit_died(entity_id, owner_player_id := -1, kind := &"unit")`, `publish_counter_hint(attacker_def, target_def, context := {})`, `get_wall_breach_state`, `validate_landing`, `validate_ford_crossing`, `advance(delta)`, `reset()` |

Damage matrix (rows = damage, columns = `light, medium, heavy, fortified, ethereal`; unknown → `1.0`):

| dmg \ armor | light | medium | heavy | fortified | ethereal |
|---|---|---|---|---|---|
| pierce | 1.0 | 0.9 | 0.7 | 0.5 | 0.8 |
| slash | 1.0 | 1.0 | 0.8 | 0.5 | 0.75 |
| blunt | 0.9 | 1.1 | 1.25 | 0.8 | 0.7 |
| siege | 0.8 | 0.9 | 1.0 | 1.5 | 0.6 |
| magic | 1.1 | 1.05 | 1.0 | 0.8 | 1.4 |
| fire | 1.2 | 1.05 | 0.9 | 0.8 | 0.65 |

Formation modifiers: line 1.0/1.0/1.0/1.0 (speed/armor/range/damage, spacing 1.6);
wedge 1.05/1.1/1.0/1.15 (1.8); shield_wall 0.7/0.75/1.0/0.9 (1.3); loose
0.95/0.85/1.1/0.95 (2.4). Morale: steady 1.0/1.0, shaken 0.95 speed / 0.9 dmg,
routed 0.8 speed / 0.5 dmg and cannot attack; routed units stay routed until
morale ≥ 50.

Abilities (`data/abilities/`, all `validate()` empty, 8 total):
`ability.healing_aura` (aura, allies, 4 HP/s radius 5, tick 1),
`ability.command_aura` (aura, allies, radius 6, tick 0.5, morale +2/tick, dmg ×1.05),
`ability.rally_cry` (active, allies, radius 6, cd 18, dur 6, morale +25, dmg ×1.1),
`ability.poison_cloud` (ground enemies, radius 3.5, range 7, cd 14, dur 5, tick 1, 5 magic/tick, morale −1/tick, speed ×0.9),
`ability.incendiary_volley` (ground, radius 3, range 9, cd 16, dur 4, tick 1, 6 fire/tick),
`ability.frost_field` (ground enemies, radius 3.5, range 7.5, cd 15, dur 5, tick 1, 2 magic/tick, speed ×0.6),
`ability.shield_wall` (active allies, radius 4, cd 20, dur 6, damage taken ×0.6, dmg ×0.9, speed ×0.5),
`ability.siege_sunder` (ground enemies, radius 3, range 6, cd 22, dur 6, tick 1, 8 siege/tick, 30 siege on cast vs fortifications, damage taken ×1.2; tags `siege, sunder`).

EventBus topics published: `combat_hit` (`attacker_id, target_id, damage,
raw_damage, damage_type, armor_type, matrix_multiplier, tag_multiplier,
ability_id`), `unit_died` (`entity_id, owner_player_id, kind`), `ability_cast`
(`caster_id, ability_id, target_id, position, kind`), `ability_effect`
(`ability_id, target_id, effect, amount` + extras), `morale_changed` (`unit_id,
morale, state, owner_player_id` + extras), `unit_routed` (`unit_id, morale,
state, owner_player_id, recovered`), `formation_changed` (`player_id,
formation, unit_ids`), `counter_hint` (`attacker_id, target_id, multiplier,
text, advantage, matched_tags`).

## 1. `scripts/application/services/skirmish_world.gd` — service members + ticking

Add members near line 131 (`var _age_service: AgeService = null`):

```gdscript
var _tactics_service: TacticsService = null
var _ability_service: AbilityService = null
var _ability_records_cache: Dictionary = {} # entity_id -> live target Dictionary
```

In `start_match()` (line 181, after `_match_started = true` / before spawning):

```gdscript
	_tactics_service = TacticsService.new()
	_ability_service = AbilityService.new()
	var ability_defs: Dictionary = {}
	for ability_id: StringName in [
		&"ability.healing_aura", &"ability.rally_cry", &"ability.poison_cloud",
		&"ability.incendiary_volley", &"ability.frost_field", &"ability.shield_wall",
		&"ability.command_aura", &"ability.siege_sunder",
	]:
		var path: String = "res://data/abilities/%s.tres" % String(ability_id).trim_prefix("ability.")
		var ability_def: AbilityDefinition = load(path) as AbilityDefinition
		if ability_def != null:
			ability_defs[ability_id] = ability_def
	_ability_service.configure(ability_defs)
	_ability_service.set_target_provider(Callable(self, "_ability_target_snapshot"))
	_ability_service.set_effect_handler(Callable(self, "_on_ability_effect"))
	_tactics_service.set_retreat_point(PLAYER_ID, Vector3(0.0, 0.0, 0.0)) # replace with each campfire spawn
```

In `advance(delta)` (line 1570) after `_tick_healing(delta)` (line 1594):

```gdscript
	_tick_combat_tactics(delta)
```

New private helpers (add near `_tick_healing`, line 1878):

```gdscript
func _ability_target_snapshot() -> Array:
	# Live Dictionaries mutated in place by AbilityService for HP/morale.
	_ability_records_cache.clear()
	var order: Array[int] = []
	for entity_id: int in _entities.keys():
		var entity: Node3D = _entities[entity_id] as Node3D
		if entity == null or not is_instance_valid(entity):
			continue
		var record: Dictionary = _ability_record_for(entity)
		if not record.is_empty():
			order.append(entity_id) # cache keyed by entity_id; see getter below
	# Return the cached records in deterministic entity-id order.
	var result: Array = []
	order.sort()
	for entity_id: int in order:
		result.append(_ability_records_cache[entity_id])
	return result

func _tick_combat_tactics(delta: float) -> void:
	if _tactics_service != null:
		_tactics_service.advance(delta)
	if _ability_service != null:
		_ability_service.advance(delta)
	# Rout behaviour: routed units fall back to their owner's retreat point and
	# cannot keep attacking; world movement reads get_rout_move().
	for entity: Node3D in _entities.values():
		if not (entity is SkirmishUnitEntity):
			continue
		var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
		if unit.get_task() == SkirmishUnitEntity.TASK_ATTACK and _tactics_service.is_routed(unit.entity_id):
			unit.order_move(_tactics_service.get_rout_move(unit.entity_id)["destination"] as Vector3)
```

`_ability_target_snapshot` should keep one persistent Dictionary per entity
(`_ability_records_cache: Dictionary = {}`) whose `health`, `alive`, `morale`,
`morale_state`, `position`, `armor_type`, `is_building`, `tags`, `player_id`,
`unit_id`, `max_health` are refreshed from `UnitState` / `definition` before
each `advance`. `_on_ability_effect(payload)`: for `kind == &"damage"` / `&"heal"`
call `UnitState.heal` or rely on the in-place record and sync
`state.apply_damage(0.0)`-safe path; for `kind == &"status"` apply
`_ability_service.get_unit_modifiers(target_id)` in movement/attack call sites;
for `kind == &"morale"` mirror the record's `morale` into `_tactics_service`
(`apply_morale_delta` delta or `set_morale`).

## 2. Damage pipeline — `_apply_damage_to_entity` (line 1800) + `_tick_attack_task` (line 1747)

Replace the body of `_apply_damage_to_entity(target, amount, source)` with:

```gdscript
func _apply_damage_to_entity(target: Node3D, amount: float, source: Node3D = null) -> void:
	if target == null or not is_instance_valid(target) or amount <= 0.0:
		return
	var context: Dictionary = {}
	var attacker_def: Variant = null
	var target_def: Variant = null
	var attacker_id: int = source.entity_id if source != null and "entity_id" in source else 0
	if source is SkirmishUnitEntity:
		attacker_def = (source as SkirmishUnitEntity).definition
	elif source is BuildingEntity:
		attacker_def = (source as BuildingEntity).definition
	var target_id: int = target.entity_id if "entity_id" in target else 0
	if target is SkirmishUnitEntity:
		target_def = (target as SkirmishUnitEntity).definition
	elif target is BuildingEntity:
		target_def = (target as BuildingEntity).definition
		context["is_building"] = true
	if attacker_def != null and target_def != null:
		var base: float = amount
		var resolution: Dictionary
		if _tactics_service != null:
			resolution = _tactics_service.resolve_attack(attacker_id, target_id, attacker_def, target_def, base, context)
		elif SiegeRules.is_fortification(target_def):
			resolution = SiegeRules.compute_wall_damage(attacker_def, target_def, base, context)
		else:
			resolution = DamageMatrix.resolve(attacker_def, target_def, base, context)
		amount = float(resolution.get("damage", amount))
		EventBus.publish(&"combat_hit", DamageMatrix.to_hit_payload(resolution))
	# Legacy naval bonus is folded into base damage before the matrix.
	if target is SkirmishUnitEntity and source is SkirmishUnitEntity:
		var target_unit: SkirmishUnitEntity = target as SkirmishUnitEntity
		var source_unit: SkirmishUnitEntity = source as SkirmishUnitEntity
		if target_unit.definition != null and target_unit.definition.is_naval() \
				and source_unit.definition != null \
				and source_unit.definition.damage_multiplier_vs_naval > 1.0:
			amount *= source_unit.definition.damage_multiplier_vs_naval
	if _tactics_service != null and attacker_id > 0:
		_tactics_service.mark_in_combat(attacker_id)
		_tactics_service.mark_in_combat(target_id)
	var state: UnitState = target.call("get_state") as UnitState
	if state != null:
		state.apply_damage(amount)
```

Note: the naval multiplier is applied *after* the matrix in this snippet to
preserve legacy parity (`damage_multiplier_vs_naval` is a separate legacy
bonus); move it before `resolve_attack` if you prefer matrix-first ordering.

In `_tick_attack_task` (line 1747), before the cooldown block, add:

```gdscript
	if _tactics_service != null and not _tactics_service.can_unit_attack(unit.entity_id):
		unit.order_stop()
		return
	if _tactics_service != null:
		var mods: Dictionary = _tactics_service.get_attack_modifiers(unit.entity_id)
		if not bool(mods.get("can_attack", true)):
			unit.order_stop()
			return
```

and at line 1776 pass the tactical damage multiplier:

```gdscript
		var attack_damage: float = unit.get_attack_damage()
		if _tactics_service != null:
			attack_damage *= float(_tactics_service.get_attack_modifiers(unit.entity_id)["damage_multiplier"])
		_apply_damage_to_entity(target, attack_damage, unit)
```

Apply the same multiplier to `_tick_towers` line 1873 (buildings have no
formation) and `_tick_units` movement speed: multiply the step by
`float(_tactics_service.get_attack_modifiers(unit.entity_id)["move_speed_multiplier"])
* float(_ability_service.get_unit_modifiers(unit.entity_id)["move_speed_multiplier"])`.
For incoming `_ability_service.get_unit_modifiers(target_id)["damage_taken_multiplier"]`
pass it as `context["bonus_multiplier"]` into `resolve_attack` (multiplies with
morale/formation multipliers).

## 3. Registration, deaths and morale shock

In `_spawn_unit` (line 293) after the unit is registered in `_entities`:

```gdscript
	if _tactics_service != null:
		_tactics_service.register_unit(unit.entity_id, player_id, definition.preferred_formation)
		_tactics_service.set_unit_position(unit.entity_id, unit.global_position)
```

In `_spawn_building` (line 273) after construction completes, if
`definition.aura_ability_id != &""` and `_ability_service != null`:
`_ability_service.activate_aura(building.entity_id, player_id, definition.aura_ability_id, building.global_position)`.
Call `_ability_service.deactivate_aura(building.entity_id)` in `_on_building_died`.

In `_on_unit_died` (line 1995) at the top after the guard:

```gdscript
	if _tactics_service != null:
		var kind: StringName = &"hero" if unit.definition != null and unit.definition.role == &"hero" else &"unit"
		_tactics_service.notify_unit_died(unit.entity_id, unit.owner_player_id, kind)
	if _ability_service != null:
		_ability_service.remove_caster(unit.entity_id)
```

In `_on_building_died` (line 2007) at the top after the guard:

```gdscript
	if _ability_service != null:
		_ability_service.deactivate_aura(building.entity_id)
	if _tactics_service != null:
		_tactics_service.notify_unit_died(building.entity_id, building.owner_player_id, &"building")
```

`notify_unit_died` publishes `unit_died` (`entity_id, owner_player_id, kind`)
and applies `ally_died` (−10, or hero loss −20) morale shock to same-owner
units within `8 m`. Call `_tactics_service.set_unit_position(unit.entity_id,
unit.global_position)` in `_tick_units` each tick so shock radius and aura
ranges track movement. For enemy deaths, call
`_tactics_service.apply_morale_event(entity_id, &"enemy_died")` via a nearby
owned unit if you want the +6 rally swing from `MoraleRules.EVENT_DELTAS`.

## 4. Wall breach physics — `is_position_blocked_by_wall` (line 1917) and `_find_blocking_enemy_wall` (line 1780)

In `is_position_blocked_by_wall`, replace the `blocks_movement` guard inside
the building loop:

```gdscript
		if building.definition == null or not building.definition.blocks_movement:
			continue
		if not SiegeRules.blocks_movement(building.definition, building.get_health(), building.get_max_health()):
			continue
```

In `_find_blocking_enemy_wall`, replace the `blocks_movement` guard (line 1791):

```gdscript
		if building.definition == null or not building.definition.blocks_movement:
			continue
		if not SiegeRules.blocks_movement(building.definition, building.get_health(), building.get_max_health()):
			continue
```

Breached walls (health ≤ 35% of max) stop blocking land movement and are no
longer auto-targeted by blocked attackers. Siege damage already reaches walls
through hook 2 via `SiegeRules.compute_wall_damage` (`ram` ×1.6, `bombard`
×1.4, `artillery` ×1.35, `sunder` ×1.25, non-siege ×0.5).

## 5. Formations

Add a public request on the world and call it from player orders (e.g.
`request_move`, line 981):

```gdscript
func request_formation(player_id: int, formation: StringName, unit_ids: Array[int] = []) -> Dictionary:
	if _tactics_service == null:
		return {"ok": false, "reason": &"no_tactics_service", "unit_ids": []}
	return _tactics_service.set_formation(player_id, formation, unit_ids)
```

`set_formation` validates against `FormationRules`, ignores unknown/foreign
units, publishes `formation_changed` (`player_id, formation, unit_ids`), and
the per-unit speed/armor/range/damage modifiers flow through
`get_attack_modifiers` (hook 2). For group move destination spread, use
`_tactics_service.compute_group_slots(moving_ids, destination, facing)` instead
of assigning every unit the same point. Default new units to
`definition.preferred_formation` (hook 3).

## 6. Ability casting

```gdscript
func request_cast_ability(caster_id: int, ability_id: StringName, target_position: Vector3 = Vector3.ZERO, target_id: int = 0) -> Dictionary:
	var caster: Node3D = get_entity_by_id(caster_id)
	if caster == null or _ability_service == null:
		return {"ok": false, "reason": &"unknown_ability"}
	var player_id: int = int(caster.get("owner_player_id"))
	return _ability_service.cast_ability(caster_id, player_id, ability_id, target_position, target_id)
```

`cast_ability` returns `{ok, reason, ability_id, caster_id, kind, position,
targets}` with reasons `ok, unknown_ability, disabled, not_active,
on_cooldown, caster_dead, out_of_range, invalid_position`. Ticking casts fire
at `t = tick_interval, 2×interval, …` during `advance(delta)`; buffs/debuffs
linger `tick_interval × 1.25 s` after the last tick. Aura origins follow the
caster's provider record (`set_caster_position` pins an ally/building aura when
no record exists). `_ability_service.get_unit_modifiers(unit_id)` returns
`{damage_multiplier, damage_taken_multiplier, move_speed_multiplier,
range_bonus, effects}` for world movement/attack/damage hooks.

## 7. Amphibious landings and fords

Ships have `definition.movement_domain == &"naval"`. For a ship-to-land move,
use `AmphibiousRules.validate_landing(ship.global_position, target, context)`
with context keys `near_dock, has_dock, dock_alive, dock_constructed,
dock_owned, is_ford, target_is_water, landing_blocked, max_distance,
dock_radius`; `get_landing_target(ship_pos, shore_candidates, context)` picks
the nearest valid shore/dock/ford point. Valid landing kinds are `shore`
(≤ 2.6 m), `dock` (≤ 3.2 m, requires owned live constructed dock) and `ford`
(uses the map's `ford_points`/`ford_radius` via `is_ford_position`). Ford
crossings use `validate_ford_crossing(from, to, ford_center, ford_radius)` and
`get_ford_speed_multiplier(in_ford)` (×0.65 while wading) in `_tick_units`
movement, replacing the pure `_ford_via_points` speed path when convenient.

## 8. Counter hints for UI/AI

`CounterRules.get_counter_hint(attacker_def, target_def, {"attacker_id": a,
"target_id": b})` returns `{attacker_id, target_id, multiplier, text,
advantage (`strong` ≥1.15 / `weak` ≤0.9 / `even`), matched_tags,
matrix_multiplier, tag_multiplier}`. Publish the EventBus topic with
`_tactics_service.publish_counter_hint(attacker_def, target_def, context)`.
`CounterRules.get_counter_units(target_def, candidate_defs)` returns the ranked
counter list for AI production. `bonus_damage_by_tag` on unit definitions is
multiplied per matching defender tag; an empty table is always neutral 1.0.


## Verification

- `ABILITY_SERVICE` and `TACTICS_SERVICE` are standalone `RefCounted` classes;
  no scene tree nodes are required in headless tests.
- Legacy parity checks: default `UnitDefinition` (slash × light, empty
  `bonus_damage_by_tag`) resolves to unchanged damage; `spearman.tres` vs
  itself stays 14.0. The data-driven `knight.tres` armor is now `heavy`
  (slash × heavy = 0.8), so legacy combat tests that assumed knight armor 1.0
  should either use `DamageMatrix.resolve` expectations or keep the old
  constant only for `data/units/*` that still default to light.
- Existing `CombatRules`/`CombatService` files were not modified; the new
  matrix only applies through the hooks above once wired.
- Agent 2 suites: 7 files / 55 tests, 0 failed. Related existing suites
  (`test_combat_rules`, `test_combat_service`, `test_combat_stance`,
  `test_skirmish_definitions`, `test_counter_production`,
  `test_counter_hint_provider`, `test_hero_ability_tree`,
  `test_balance_simulator`, `test_event_bus`): 89 tests, 0 failed.
  `test_code_hygiene`: 4 tests, 0 failed.

## Implementation status (P1-01 wiring — landed)

The hooks in this note are now wired in `SkirmishWorld`; the full as-built record (files, damage pipeline, opt-in morale, wall breach, amphibious API, counter hints, signals, 68-unit tag/type and 36-building tables, tests and balance runs) lives in [`docs/integration/combat_tactics_impl.md`](combat_tactics_impl.md). Summary:

- **Damage pipeline**: every hit (`request_attack`, auto-attack, towers, abilities) resolves through `SkirmishCombatResolver` → `DamageMatrix.resolve × CounterRules.multiplier(tag bonuses)` with `SiegeRules` role/tag multipliers; neutral legacy `UnitDefinition.new()` pairs keep exact legacy damage. `UnitDefinition` gained `bonus_damage_by_tag`; all 68 unit `.tres` and 36 building `.tres` carry `damage_type`/`armor_type`/`tags`, and `BuildingDefinition.damage_type` defaults to `slash`.
- **Morale (opt-in)**: `combat_morale_enabled` match option (default `false`, keeps legacy/balance parity). When enabled, `SkirmishCombatResolver` tracks per-unit morale, applies hit shocks + 8 m ally-death shocks, routs at ≤20, recovers at ≥50 after 3 s out of combat, and routes units through the existing retreat state.
- **Wall breach**: walls at ≤35% HP stop blocking movement (`is_position_blocked_by_wall`), stay alive/targetable, carry `wall_breached`/`wall_breach_visual` metadata, expose `get_wall_breach_state`, and publish `wall_breached` on the EventBus and world signal.
- **Amphibious**: ship transport API (`request_embark_unit`, `SHIP_TRANSPORT_CAPACITY = 4`, `get_ship_cargo`, `request_ship_landing`, `find_landing_target`) with `shore`/`dock`/`ford` landing kinds, water/blocked/range validation and the `amphibious_landing` signal/topic.
- **Counter hints**: read-only `get_counter_hint`, `get_counter_hint_for_entities`, `get_counter_hints_for_target`, `get_counter_advice_for_target`.
- **Options**: `GameSettings.get_combat_tactics_match_options()` / `COMBAT_TACTICS_MATCH_OPTIONS`; `get_match_options()` keeps its legacy 3-key shape; `SkirmishWorld.get_combat_options()` returns `{"combat_morale_enabled": bool}`.
- **Verification**: `tests/integration/test_skirmish_combat_tactics.gd` (7/7), 9 unit suites (76/76), 9 integration suites (88/88 on the pre-rework map; 84/88 live, 4 map-rework fixtures), content validator 186 `.tres` 0 errors / 0 warnings, `test_code_hygiene.gd` 4/4, balance loop temp outputs 0 outliers (4/5 targets on HEAD map: match-end median 12:58 vs 8:00–12:00, carried into the AoE2 balance pass).
