# World Sim Integration — Agent 4 (`world_sim`)

Status: **not wired into live world/map** (integration note only).

Why: `scripts/application/services/skirmish_world.gd`, `scripts/entities/test_valley_map.gd` and
`scripts/domain/maps/map_generator.gd` are owned by frontier/HUD agents (active list in
`docs/EXPANSION_MASTER_CONTRACT.md` §4) and were modified within the last 8 minutes when this
charter finished. Per contract §4 they were left untouched. All data is auto-loaded by
`WorldSimService.configure()` (`res://data/weather/*.tres`, `res://data/events/*.tres`), so no
registry edit is required. Line numbers are anchors as of 18:22 and may drift.

## 1. `scripts/application/services/skirmish_world.gd`

### 1a. Member (after line 131 `var _map: TestValleyMap = null`)
```gdscript
var _world_sim: WorldSimService = null
```

### 1b. End of `start_match()` (after `_spawn_starting_force(ENEMY_ID, ...)`, ~line 217)
```gdscript
	if _world_sim == null:
		_world_sim = WorldSimService.new()
	var map_definition: MapDefinition = _map.get_definition()
	_world_sim.configure({
		"map_definition": map_definition,
		"seed": map_definition.terrain_seed,
		"start_season": &"season.spring",
		"start_weather": &"weather.clear",
		"bounds": map_definition.playable_bounds,
	})
	_world_sim.start()  # publishes initial season_changed + weather_changed
```

### 1c. `advance(delta)` (line 1581; insert before `# Research and age timers tick first` / `_tick_research(delta)`)
```gdscript
	if _world_sim != null:
		_world_sim.advance(delta)  # weather/seasons, map events, trade prices (+ their EventBus topics)
```

### 1d. Getter (next to `get_economy()`, ~line 510)
```gdscript
func get_world_sim() -> WorldSimService:
	return _world_sim
```

### 1e. Per-entity stat hook (anywhere after stats are resolved; e.g. in `_tick_units` / attack range / `_apply_damage_to_entity`)
```gdscript
	var stats: Dictionary = _world_sim.apply_entity_modifiers(
		unit.get_instance_id() % 2147483647,
		unit.global_position,
		{
			"move_speed": unit.get_move_speed(),
			"attack_range": unit.get_attack_range(),
			"attack_damage": unit.get_attack_damage(),
			"vision_range": 0.0,
			"damage_type": unit.definition.damage_type if unit.definition != null else &"",
		},
		{"swamp_zones": _get_swamp_zones()}  # optional: [{center: Vector2, radius: float}]
	)
	# stats.move_speed / stats.attack_range / stats.attack_damage are terrain x weather x active map-event.
	# stats.stealth_factor (0.5 in forest) scales enemy detection radius; stats.effects publish nothing here.
```
Call once per entity per tick (not per frame per effect) because `apply_entity_modifiers` publishes
`terrain_effect_applied` for every non-empty terrain effect list.

### 1f. Food consumption hook (in `_tick_income`, ~line 1687 or the food-upkeep tick)
```gdscript
	var upkeep_multiplier: float = _world_sim.get_food_consumption_multiplier() if _world_sim != null else 1.0
	# multiply base food consumption by upkeep_multiplier (winter 1.25 x snowfall 1.15 x drought 1.2)
```

### 1g. Diplomacy / trade hook
- Wallets are already duck-typed compatible: `var result: Dictionary = _world_sim.get_diplomacy().send_tribute(from_id, to_id, _economies, {"gold": 50})`.
- `_economies` (`get_economy()`, `{player_id: ResourceInventory}`) can be passed directly.
- Trade prices: register routes after docks exist via
  `_world_sim.get_trade_network().register_route(&"route.<market>_<dock>", {"node_id": &"market_1", "kind": &"market", "position": market.global_position}, {"node_id": &"dock_1", "kind": &"dock", "position": dock.global_position}, [&"gold", &"food"])`;
  `advance(delta)` updates prices and publishes `trade_route_updated`.
- Map events: bandit raid (`event.bandit_raid` payload `effects.spawn_units/unit_count/reward_gold`),
  trade caravan (`event.trade_caravan` `effects.price_bonus_multiplier` → `TradeNetwork.set_price_bonus`),
  disasters already flow into `get_active_modifiers()` while active.

## 2. `scripts/entities/test_valley_map.gd` (optional)

No change required: `WorldSimService` uses `MapDefinition` + `TerrainShape` directly. If swamp
zones are later derived from biome (`ValleyGround.BIOME_SWAMP`), pass them through the `context`
argument `{"swamp_zones": [{"center": Vector2, "radius": float}]}` to `evaluate_terrain`,
`apply_terrain_effect` or `apply_entity_modifiers`.

## 3. EventBus topics to listen to (HUD / audio / combat log)

`weather_changed {weather_id, season, season_index, modifiers, weather_modifiers, season_modifiers}`,
`season_changed {season, index, season_name, modifiers}`,
`terrain_effect_applied {entity_id, effect, multiplier, zone, tags, position}`,
`trade_route_updated {route_id, price_multiplier, goods, multipliers, prices, open, event, origin, destination}`,
`diplomacy_changed {player_id, other_player_id, state, previous_state, event, [resources]}`,
`map_event_started {event_id, kind, position, payload, elapsed}`,
`map_event_ended {event_id, kind, position, payload, elapsed, reason}`.
