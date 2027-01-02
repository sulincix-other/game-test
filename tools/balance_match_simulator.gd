class_name BalanceMatchSimulator
extends RefCounted
## Deterministic full-match balance simulator for Wars of Zurna skirmish.
##
## Boots the real [SkirmishWorld] on the expanded 4x battlefield presets
## (authored Test Valley 144x132, generated duel 144x132 / four 180x164, default
## `mainland` archetype; other map archetypes selectable via `map_type_id`)
## with every active slot controlled by [SkirmishAiController], ticks
## [method SkirmishWorld.advance] with a fixed delta until
## [signal SkirmishWorld.match_ended] (or the simulation time cap) and records
## pacing metrics per player: age timestamps, resources gained/spent, units /
## buildings / tech counts, army value at checkpoints and the final winner.
##
## Read-only with respect to gameplay: it never mutates world state, it only
## ticks the simulation and listens to public signals. A scenario is
## deterministic for a fixed seed, map, roster and tick delta.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const DEFAULT_DT: float = 0.1
const DEFAULT_MAX_SECONDS: float = 1080.0
## Per-scenario wall-clock guard. 0 disables the guard so the full measurement
## batch always simulates to match end or the 18:00 simulation cap (4x maps
## run ~0.08-0.16 s wall per simulated second after PERF-4X). `--quick` opts
## into a bounded CI guard via QUICK_WALL_CAP_SECONDS; override explicitly with
## --wall-cap=<sec> (0 disables).
const DEFAULT_WALL_CAP_SECONDS: float = 0.0
const QUICK_WALL_CAP_SECONDS: float = 120.0
const DEFAULT_CHECKPOINT_TIMES: Array[float] = [180.0, 300.0, 480.0, 600.0, 720.0]
const PEAK_SAMPLE_INTERVAL: float = 1.0
const RESOURCE_KINDS: Array[String] = ["wood", "stone", "gold", "food"]
const RESOURCE_WEIGHTS: Dictionary = {
	"wood": 1.0, "stone": 1.25, "food": 1.25, "gold": 2.0, "iron": 2.5, "mana": 3.0,
}
const DEFAULT_NATION: String = "nation.aurelith"
const ALL_NATIONS: Array[String] = ["nation.aurelith", "nation.ironvale", "nation.dunescar", "nation.thornwood"]
## Pacing targets from docs/BALANCE_LOOP.md / docs/AGES_CONTRACT.md:
## Feudal median 2:00-5:00, Castle at or before 8:00 in most player runs,
## Imperial reachable, finished matches median 8:00-12:00 with no 18:00 stalls.
const TARGET_FEUDAL_MIN_SECONDS: float = 120.0
const TARGET_FEUDAL_MAX_SECONDS: float = 300.0
const TARGET_CASTLE_MAX_SECONDS: float = 480.0
const TARGET_MATCH_MIN_SECONDS: float = 480.0
const TARGET_MATCH_MAX_SECONDS: float = 720.0
const SNOWBALL_FIRST_FEUDAL_MIN_SECONDS: float = 120.0

var _dt: float = DEFAULT_DT
var _max_seconds: float = DEFAULT_MAX_SECONDS
var _elapsed: float = 0.0
var _players: Dictionary = {}
var _entities: Dictionary = {}
var _checkpoint_times: Array[float] = []
var _next_checkpoint: int = 0
var _peak_accum: float = 0.0
var _match_ended_winner: int = 0
var _match_ended_seen: bool = false


## Standard measurement batch run by tools/run_balance_loop.gd. Seeds are fixed
## so repeated runs produce identical numbers for identical data.
static func default_scenarios() -> Array[Dictionary]:
	return [
		{
			"name": "duel_authored_mirror", "size_id": &"duel", "players": 2,
			"team_mode": &"ffa", "seed": 0, "authored_map": true,
			"map_type_id": &"mainland",
			"nations": ["nation.aurelith", "nation.aurelith"],
		},
		{
			"name": "duel_seed101_mirror", "size_id": &"duel", "players": 2,
			"team_mode": &"ffa", "seed": 101,
			"map_type_id": &"mainland",
			"nations": ["nation.aurelith", "nation.aurelith"],
		},
		{
			"name": "duel_seed202_nations", "size_id": &"duel", "players": 2,
			"team_mode": &"ffa", "seed": 202,
			"map_type_id": &"mainland",
			"nations": ["nation.aurelith", "nation.ironvale"],
		},
		{
			"name": "four_seed7_ffa", "size_id": &"four", "players": 4,
			"team_mode": &"ffa", "seed": 7,
			"map_type_id": &"mainland",
			"nations": ["nation.aurelith", "nation.ironvale", "nation.dunescar", "nation.thornwood"],
		},
		{
			"name": "four_seed11_2v2", "size_id": &"four", "players": 4,
			"team_mode": &"two_teams", "seed": 11,
			"map_type_id": &"mainland",
			"nations": ["nation.aurelith", "nation.ironvale", "nation.aurelith", "nation.ironvale"],
		},
	]


## Fast batch for iteration (two AI duels, authored + one seeded map).
static func quick_scenarios() -> Array[Dictionary]:
	var all: Array[Dictionary] = default_scenarios()
	var quick: Array[Dictionary] = []
	for index: int in range(2):
		var scenario: Dictionary = (all[index] as Dictionary).duplicate(true)
		scenario["wall_cap_seconds"] = QUICK_WALL_CAP_SECONDS
		quick.append(scenario)
	return quick


## Runs every scenario sequentially on [param tree] and returns a report.
func run_batch(tree: SceneTree, scenarios: Array) -> Dictionary:
	var results: Array[Dictionary] = []
	var started_ms: int = Time.get_ticks_msec()
	for raw_scenario: Variant in scenarios:
		var scenario: Dictionary = raw_scenario as Dictionary
		if scenario.is_empty():
			continue
		var result: Dictionary = await run_scenario(tree, scenario)
		results.append(result)
		var ended_text: String = "yes" if bool(result.get("match_over", false)) else "no"
		if bool(result.get("aborted_wall_cap", false)):
			ended_text = "wall cap"
		print("  [balance] %s: duration %s, ended=%s, wall=%.1f s" % [
			String(result.get("scenario", "unnamed")),
			format_time(float(result.get("duration", 0.0))),
			ended_text, float(result.get("wall_time_seconds", 0.0)),
		])
	var wall_ms: int = Time.get_ticks_msec() - started_ms
	return {
		"scenarios": results,
		"count": results.size(),
		"wall_time_seconds": float(wall_ms) / 1000.0,
		"aggregate": aggregate_results(results),
	}


## Boots one scenario, ticks it to match end or cap, frees nodes and returns metrics.
func run_scenario(tree: SceneTree, scenario: Dictionary) -> Dictionary:
	var started_ms: int = Time.get_ticks_msec()
	_dt = float(scenario.get("dt", DEFAULT_DT))
	_max_seconds = float(scenario.get("max_seconds", DEFAULT_MAX_SECONDS))
	var wall_cap_seconds: float = float(scenario.get("wall_cap_seconds", DEFAULT_WALL_CAP_SECONDS))
	_checkpoint_times = _resolve_checkpoint_times(scenario)
	_elapsed = 0.0
	_next_checkpoint = 0
	_peak_accum = 0.0
	_match_ended_seen = false
	_match_ended_winner = 0
	_players.clear()
	_entities.clear()
	var root: Window = tree.root
	var map: TestValleyMap = await _build_map(tree, scenario)
	if map == null:
		return {"scenario": String(scenario.get("name", "unnamed")), "error": "map failed to load"}
	var world := SkirmishWorld.new()
	world.name = "BalanceSimWorld_%s" % String(scenario.get("name", "run"))
	root.add_child(world)
	var roster: MatchRoster = _build_ai_roster(scenario)
	# Mirror the normal local-skirmish defaults: territory sites enabled (score
	# is still combat-only victory; sites drive income, crisis response and
	# comeback pacing).
	world.configure(map, {}, {"territory_enabled": true}, roster)
	world.set_ai_enabled(true)
	world.set_physics_process(false)
	world.match_ended.connect(_on_match_ended)
	world.start_match()
	_init_tracking(world)
	world.resources_changed.connect(_on_resources_changed)
	world.food_changed.connect(_on_food_changed)
	world.unit_trained.connect(_on_unit_trained)
	world.building_completed.connect(_on_building_completed)
	world.building_upgraded.connect(_on_building_upgraded)
	world.age_advanced.connect(_on_age_advanced)
	world.research_completed.connect(_on_research_completed)
	world.entity_spawned.connect(_on_entity_spawned)
	world.entity_removed.connect(_on_entity_removed)
	var aborted_wall_cap: bool = false
	var ticks: int = 0
	while not world.is_match_over() and _elapsed < _max_seconds:
		world.advance(_dt)
		ticks += 1
		_elapsed = float(ticks) * _dt
		_peak_accum += _dt
		if _peak_accum >= PEAK_SAMPLE_INTERVAL:
			_peak_accum = 0.0
			_sample_peaks(world)
		_sample_checkpoints(world)
		if wall_cap_seconds > 0.0 and (ticks % 50) == 0:
			var wall_s: float = float(Time.get_ticks_msec() - started_ms) / 1000.0
			if wall_s > wall_cap_seconds:
				aborted_wall_cap = true
				break
	_sample_peaks(world)
	_sample_checkpoints(world, true)
	var duration: float = _elapsed
	var match_over: bool = world.is_match_over()
	var winner_player_id: int = world.get_winner_player_id() if match_over else 0
	var winner_team: int = world.get_winner_team_id() if match_over else 0
	var final_state: Dictionary = _collect_final_state(world)
	var result: Dictionary = _build_result(scenario, map, duration, match_over, winner_player_id, winner_team, ticks)
	result["aborted_wall_cap"] = aborted_wall_cap
	result["final"] = final_state
	if winner_player_id > 0 and final_state.has(str(winner_player_id)):
		result["winner_age"] = String((final_state[str(winner_player_id)] as Dictionary).get("age", ""))
	result["wall_time_seconds"] = float(Time.get_ticks_msec() - started_ms) / 1000.0
	world.queue_free()
	await tree.process_frame
	map.queue_free()
	await tree.process_frame
	return result


func _resolve_checkpoint_times(scenario: Dictionary) -> Array[float]:
	var times: Array[float] = []
	var raw_times: Variant = scenario.get("checkpoints", DEFAULT_CHECKPOINT_TIMES)
	if raw_times is Array:
		for raw_time: Variant in raw_times as Array:
			var value: float = float(raw_time)
			if value > 0.0:
				times.append(value)
	times.sort()
	return times


func _build_map(tree: SceneTree, scenario: Dictionary) -> TestValleyMap:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	if map == null:
		return null
	tree.root.add_child(map)
	await tree.process_frame
	var authored: bool = bool(scenario.get("authored_map", false))
	var seed_value: int = int(scenario.get("seed", 0))
	if not authored:
		var size_id: StringName = StringName(String(scenario.get("size_id", "duel")))
		var player_count: int = int(scenario.get("players", 2))
		var map_type_id: StringName = StringName(String(scenario.get("map_type_id", "mainland")))
		var definition: MapDefinition = MapGenerator.generate_for_match(seed_value, size_id, player_count, null, map_type_id)
		if definition != null:
			map.rebuild_for_definition(definition)
			await tree.process_frame
			await tree.process_frame
	return map


## Builds a deterministic roster where every active slot is AI-controlled.
## Player id = slot index + 1; team ids follow the requested team mode.
func _build_ai_roster(scenario: Dictionary) -> MatchRoster:
	var player_count: int = int(scenario.get("players", 2))
	var size_id: StringName = StringName(String(scenario.get("size_id", "duel")))
	var team_mode: StringName = StringName(String(scenario.get("team_mode", "ffa")))
	var seed_value: int = int(scenario.get("seed", 0))
	var roster_seed: int = seed_value if seed_value > 0 else 1
	var roster: MatchRoster = MatchRoster.create_default(player_count, size_id, roster_seed, team_mode)
	var nations: Array = scenario.get("nations", []) as Array
	for index: int in range(player_count):
		var player_id: int = index + 1
		var nation_id: StringName = StringName(DEFAULT_NATION)
		if index < nations.size() and not String(nations[index]).is_empty():
			nation_id = StringName(String(nations[index]))
		var team_id: int = player_id
		if team_mode == MatchRoster.TEAM_MODE_TWO:
			team_id = (index % 2) + 1
		roster.slots[index] = {
			"kind": MatchRoster.KIND_AI, "peer_id": 0, "name": "",
			"nation_id": nation_id, "team_id": team_id, "ready": false,
		}
	return roster


func _init_tracking(world: SkirmishWorld) -> void:
	for player_id: int in world.get_active_player_ids():
		var resources: Dictionary = world.get_player_resources(player_id)
		var gained: Dictionary = {}
		var spent: Dictionary = {}
		for kind: String in RESOURCE_KINDS:
			gained[kind] = 0
			spent[kind] = 0
		_players[player_id] = {
			"player_id": player_id,
			"team": world.get_player_team(player_id),
			"nation": String(world.get_player_nation_id(player_id)),
			"last_resources": resources.duplicate(),
			"start_resources": resources.duplicate(),
			"gained": gained,
			"spent": spent,
			"ages": {},
			"age_starts": {},
			"techs": [] as Array[String],
			"units_trained": 0,
			"units_trained_by_id": {},
			"units_lost": 0,
			"buildings_completed": 0,
			"buildings_upgraded": 0,
			"buildings_lost": 0,
			"peak_pop_used": 0,
			"peak_pop_cap": 0,
			"peak_army_value": 0,
			"checkpoints": {},
		}
	for player_id: int in world.get_active_player_ids():
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			if unit.definition != null:
				_entities[unit.entity_id] = {
					"kind": "unit", "player": player_id,
					"definition": unit.definition, "role": String(unit.definition.role),
				}
		for building: BuildingEntity in world.get_buildings(player_id):
			if building.definition != null:
				_entities[building.entity_id] = {
					"kind": "building", "player": player_id,
					"definition": building.definition, "role": "building",
				}


func _on_match_ended(winner_player_id: int) -> void:
	_match_ended_seen = true
	_match_ended_winner = winner_player_id


func _accumulate_flow(stats: Dictionary, kind: String, delta: int) -> void:
	if delta > 0:
		stats["gained"][kind] = int(stats["gained"][kind]) + delta
	elif delta < 0:
		stats["spent"][kind] = int(stats["spent"][kind]) + (-delta)


func _on_resources_changed(player_id: int, wood: int, stone: int, gold: int) -> void:
	var stats: Dictionary = _players.get(player_id, {}) as Dictionary
	if stats.is_empty():
		return
	var last: Dictionary = stats["last_resources"] as Dictionary
	var current: Dictionary = {"wood": wood, "stone": stone, "gold": gold}
	for kind: String in ["wood", "stone", "gold"]:
		_accumulate_flow(stats, kind, int(current[kind]) - int(last.get(kind, 0)))
		last[kind] = int(current[kind])


func _on_food_changed(player_id: int, food: int) -> void:
	var stats: Dictionary = _players.get(player_id, {}) as Dictionary
	if stats.is_empty():
		return
	var last: Dictionary = stats["last_resources"] as Dictionary
	_accumulate_flow(stats, "food", food - int(last.get("food", 0)))
	last["food"] = food


func _on_unit_trained(unit: SkirmishUnitEntity) -> void:
	if unit == null or unit.definition == null:
		return
	var stats: Dictionary = _players.get(unit.owner_player_id, {}) as Dictionary
	if stats.is_empty():
		return
	stats["units_trained"] = int(stats["units_trained"]) + 1
	var by_id: Dictionary = stats["units_trained_by_id"] as Dictionary
	var unit_id: String = String(unit.definition.unit_id)
	by_id[unit_id] = int(by_id.get(unit_id, 0)) + 1


func _on_building_completed(building: BuildingEntity) -> void:
	if building == null:
		return
	var stats: Dictionary = _players.get(building.owner_player_id, {}) as Dictionary
	if stats.is_empty():
		return
	stats["buildings_completed"] = int(stats["buildings_completed"]) + 1


func _on_building_upgraded(building: BuildingEntity, _previous_id: StringName, new_id: StringName) -> void:
	if building == null:
		return
	var stats: Dictionary = _players.get(building.owner_player_id, {}) as Dictionary
	if stats.is_empty():
		return
	stats["buildings_upgraded"] = int(stats["buildings_upgraded"]) + 1
	if _entities.has(building.entity_id) and building.definition != null:
		(_entities[building.entity_id] as Dictionary)["definition"] = building.definition
		(_entities[building.entity_id] as Dictionary)["upgraded"] = String(new_id)


func _on_age_advanced(player_id: int, _previous_age_id: StringName, new_age_id: StringName) -> void:
	var stats: Dictionary = _players.get(player_id, {}) as Dictionary
	if stats.is_empty():
		return
	(stats["ages"] as Dictionary)[String(new_age_id)] = _elapsed


func _on_research_completed(player_id: int, tech_id: StringName) -> void:
	var stats: Dictionary = _players.get(player_id, {}) as Dictionary
	if stats.is_empty():
		return
	(stats["techs"] as Array[String]).append(String(tech_id))


func _on_entity_spawned(entity: Node3D) -> void:
	if entity is SkirmishUnitEntity:
		var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
		if unit.definition != null:
			_entities[unit.entity_id] = {
				"kind": "unit", "player": unit.owner_player_id,
				"definition": unit.definition, "role": String(unit.definition.role),
			}
	elif entity is BuildingEntity:
		var building: BuildingEntity = entity as BuildingEntity
		if building.definition != null:
			_entities[building.entity_id] = {
				"kind": "building", "player": building.owner_player_id,
				"definition": building.definition, "role": "building",
			}


func _on_entity_removed(entity_id: int) -> void:
	var entry: Dictionary = _entities.get(entity_id, {}) as Dictionary
	if entry.is_empty():
		return
	_entities.erase(entity_id)
	var stats: Dictionary = _players.get(int(entry.get("player", 0)), {}) as Dictionary
	if stats.is_empty():
		return
	if String(entry.get("kind", "")) == "unit":
		stats["units_lost"] = int(stats["units_lost"]) + 1
	else:
		stats["buildings_lost"] = int(stats["buildings_lost"]) + 1


static func weighted_cost(cost: Dictionary) -> float:
	var total: float = 0.0
	for raw_key: Variant in cost.keys():
		var key: String = String(raw_key)
		total += float(cost[raw_key]) * float(RESOURCE_WEIGHTS.get(key, 1.0))
	return total


func _army_snapshot(world: SkirmishWorld, player_id: int) -> Dictionary:
	var workers: int = 0
	var army_units: int = 0
	var army_value: float = 0.0
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit == null or not unit.is_alive() or unit.definition == null:
			continue
		if unit.is_worker():
			workers += 1
			continue
		army_units += 1
		army_value += weighted_cost(unit.definition.get_cost())
	var buildings: int = 0
	for building: BuildingEntity in world.get_buildings(player_id):
		if building != null and building.is_alive() and building.is_constructed():
			buildings += 1
	return {
		"workers": workers, "army_units": army_units, "army_value": int(round(army_value)),
		"buildings": buildings,
	}


func _sample_peaks(world: SkirmishWorld) -> void:
	for player_id: int in _players.keys():
		var stats: Dictionary = _players[player_id] as Dictionary
		var pop: Dictionary = world.get_population(int(player_id))
		stats["peak_pop_used"] = maxi(int(stats["peak_pop_used"]), int(pop.get("used", 0)))
		stats["peak_pop_cap"] = maxi(int(stats["peak_pop_cap"]), int(pop.get("cap", 0)))
		var snapshot: Dictionary = _army_snapshot(world, int(player_id))
		stats["peak_army_value"] = maxi(int(stats["peak_army_value"]), int(snapshot["army_value"]))


func _sample_checkpoints(world: SkirmishWorld, force_remaining: bool = false) -> void:
	while _next_checkpoint < _checkpoint_times.size():
		var checkpoint_time: float = _checkpoint_times[_next_checkpoint]
		if not force_remaining and _elapsed + 0.0001 < checkpoint_time:
			return
		_next_checkpoint += 1
		if force_remaining and _elapsed + 0.0001 < checkpoint_time:
			continue
		for player_id: int in _players.keys():
			var stats: Dictionary = _players[player_id] as Dictionary
			var pop: Dictionary = world.get_population(int(player_id))
			var snapshot: Dictionary = _army_snapshot(world, int(player_id))
			var resources: Dictionary = world.get_player_resources(int(player_id))
			(stats["checkpoints"] as Dictionary)["%d" % int(round(checkpoint_time))] = {
				"t": checkpoint_time, "at": _elapsed,
				"age": String(world.get_current_age(int(player_id))),
				"pop_used": int(pop.get("used", 0)), "pop_cap": int(pop.get("cap", 0)),
				"workers": int(snapshot["workers"]), "army_units": int(snapshot["army_units"]),
				"army_value": int(snapshot["army_value"]), "buildings": int(snapshot["buildings"]),
				"techs": world.get_researched_technologies(int(player_id)).size(),
				"resources": resources.duplicate(),
			}


func _collect_final_state(world: SkirmishWorld) -> Dictionary:
	var result: Dictionary = {}
	for player_id: int in _players.keys():
		var snapshot: Dictionary = _army_snapshot(world, int(player_id))
		result[str(player_id)] = {
			"age": String(world.get_current_age(int(player_id))),
			"eliminated": world.is_player_eliminated(int(player_id)),
			"units_alive": snapshot["workers"] + snapshot["army_units"],
			"workers_alive": snapshot["workers"],
			"army_units_alive": snapshot["army_units"],
			"army_value_alive": snapshot["army_value"],
			"buildings_alive": snapshot["buildings"],
			"resources": world.get_player_resources(int(player_id)).duplicate(),
			"tech_count": world.get_researched_technologies(int(player_id)).size(),
			"population": world.get_population(int(player_id)).duplicate(),
		}
	return result


func _build_result(
	scenario: Dictionary, map: TestValleyMap, duration: float, match_over: bool,
	winner_player_id: int, winner_team: int, ticks: int
) -> Dictionary:
	var definition: MapDefinition = map.get_definition()
	var players_out: Array[Dictionary] = []
	var player_ids: Array = _players.keys()
	player_ids.sort()
	for raw_id: Variant in player_ids:
		var player_id: int = int(raw_id)
		var stats: Dictionary = _players[player_id] as Dictionary
		var ages: Dictionary = stats["ages"] as Dictionary
		players_out.append({
			"player_id": player_id,
			"team": int(stats["team"]),
			"nation": String(stats["nation"]),
			"ages": ages.duplicate(),
			"feudal": float(ages.get("age.feudal", -1.0)),
			"castle": float(ages.get("age.castle", -1.0)),
			"imperial": float(ages.get("age.imperial", -1.0)),
			"start_resources": (stats["start_resources"] as Dictionary).duplicate(),
			"gained": (stats["gained"] as Dictionary).duplicate(),
			"spent": (stats["spent"] as Dictionary).duplicate(),
			"units_trained": int(stats["units_trained"]),
			"units_trained_by_id": (stats["units_trained_by_id"] as Dictionary).duplicate(),
			"units_lost": int(stats["units_lost"]),
			"buildings_completed": int(stats["buildings_completed"]),
			"buildings_upgraded": int(stats["buildings_upgraded"]),
			"buildings_lost": int(stats["buildings_lost"]),
			"techs": (stats["techs"] as Array[String]).duplicate(),
			"tech_count": (stats["techs"] as Array[String]).size(),
			"peak_pop_used": int(stats["peak_pop_used"]),
			"peak_pop_cap": int(stats["peak_pop_cap"]),
			"peak_army_value": int(stats["peak_army_value"]),
			"checkpoints": (stats["checkpoints"] as Dictionary).duplicate(true),
		})
	var winner_nation: String = ""
	for info: Dictionary in players_out:
		if int(info["player_id"]) == winner_player_id:
			winner_nation = String(info["nation"])
	var winner_age: String = ""
	if winner_player_id > 0 and _players.has(winner_player_id):
		var winner_stats: Dictionary = _players[winner_player_id] as Dictionary
		var reached: Array = (winner_stats["ages"] as Dictionary).keys()
		if not reached.is_empty():
			winner_age = String(reached[reached.size() - 1])
	return {
		"scenario": String(scenario.get("name", "unnamed")),
		"map": {
			"authored": bool(scenario.get("authored_map", false)),
			"size_id": String(scenario.get("size_id", "duel")),
			"seed": int(scenario.get("seed", 0)),
			"map_id": String(definition.map_id) if definition != null else "",
			"map_type_id": String(definition.map_type_id) if definition != null else "mainland",
			"terrain_seed": int(definition.terrain_seed) if definition != null else 0,
			"ground_size": [definition.ground_size.x, definition.ground_size.y] if definition != null else [0.0, 0.0],
			"playable_size": [definition.playable_bounds.size.x, definition.playable_bounds.size.y] if definition != null else [0.0, 0.0],
			"spawn_count": definition.get_spawn_count() if definition != null else 0,
		},
		"team_mode": String(scenario.get("team_mode", "ffa")),
		"dt": _dt,
		"duration": duration,
		"match_over": match_over,
		"ticks": ticks,
		"winner_player_id": winner_player_id,
		"winner_team": winner_team,
		"winner_nation": winner_nation,
		"winner_age": winner_age,
		"players": players_out,
	}


static func _median(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var sorted_values: Array[float] = values.duplicate()
	sorted_values.sort()
	var middle: int = sorted_values.size() / 2
	if sorted_values.size() % 2 == 1:
		return sorted_values[middle]
	return (sorted_values[middle - 1] + sorted_values[middle]) * 0.5


static func _mean(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total: float = 0.0
	for value: float in values:
		total += value
	return total / float(values.size())


## Aggregates age timings and economy flows over every player-run in [param results].
static func aggregate_results(results: Array[Dictionary]) -> Dictionary:
	var feudal: Array[float] = []
	var castle: Array[float] = []
	var imperial: Array[float] = []
	var finished_durations: Array[float] = []
	var all_durations: Array[float] = []
	var gained_totals: Dictionary = {"wood": 0.0, "stone": 0.0, "gold": 0.0, "food": 0.0}
	var spent_totals: Dictionary = {"wood": 0.0, "stone": 0.0, "gold": 0.0, "food": 0.0}
	var trained_totals: Dictionary = {}
	var player_runs: int = 0
	var finished: int = 0
	var first_feudal: float = -1.0
	var first_imperial: float = -1.0
	for result: Dictionary in results:
		var duration: float = float(result.get("duration", 0.0))
		all_durations.append(duration)
		var players: Array = result.get("players", []) as Array
		var match_over: bool = bool(result.get("match_over", false))
		if match_over:
			finished += 1
			finished_durations.append(duration)
		for raw_player: Variant in players:
			var info: Dictionary = raw_player as Dictionary
			player_runs += 1
			var f: float = float(info.get("feudal", -1.0))
			var c: float = float(info.get("castle", -1.0))
			var i: float = float(info.get("imperial", -1.0))
			if f >= 0.0:
				feudal.append(f)
				if first_feudal < 0.0 or f < first_feudal:
					first_feudal = f
			if c >= 0.0:
				castle.append(c)
			if i >= 0.0:
				imperial.append(i)
				if first_imperial < 0.0 or i < first_imperial:
					first_imperial = i
			var gained: Dictionary = info.get("gained", {}) as Dictionary
			var spent: Dictionary = info.get("spent", {}) as Dictionary
			for kind: String in RESOURCE_KINDS:
				gained_totals[kind] = float(gained_totals[kind]) + float(gained.get(kind, 0))
				spent_totals[kind] = float(spent_totals[kind]) + float(spent.get(kind, 0))
			var by_id: Dictionary = info.get("units_trained_by_id", {}) as Dictionary
			for raw_unit_id: Variant in by_id.keys():
				var unit_key: String = String(raw_unit_id)
				trained_totals[unit_key] = int(trained_totals.get(unit_key, 0)) + int(by_id[raw_unit_id])
	var avg_gained: Dictionary = {}
	var avg_spent: Dictionary = {}
	for kind: String in RESOURCE_KINDS:
		avg_gained[kind] = float(gained_totals[kind]) / float(maxi(player_runs, 1))
		avg_spent[kind] = float(spent_totals[kind]) / float(maxi(player_runs, 1))
	var castle_aggregate: Dictionary = _age_aggregate(castle, player_runs)
	castle_aggregate["within_target"] = _count_at_most(castle, TARGET_CASTLE_MAX_SECONDS)
	return {
		"scenarios": results.size(),
		"finished": finished,
		"player_runs": player_runs,
		"median_duration": _median(finished_durations),
		"mean_duration": _mean(finished_durations),
		"mean_all_duration": _mean(all_durations),
		"feudal": _age_aggregate(feudal, player_runs),
		"castle": castle_aggregate,
		"imperial": _age_aggregate(imperial, player_runs),
		"first_feudal": first_feudal,
		"first_imperial": first_imperial,
		"avg_gained": avg_gained,
		"avg_spent": avg_spent,
		"units_trained_by_id": trained_totals,
	}


static func _count_at_most(times: Array[float], limit_seconds: float) -> int:
	var count: int = 0
	for value: float in times:
		if value >= 0.0 and value <= limit_seconds:
			count += 1
	return count


static func _age_aggregate(times: Array[float], player_runs: int) -> Dictionary:
	return {
		"reached": times.size(),
		"total": player_runs,
		"median_seconds": _median(times),
		"mean_seconds": _mean(times),
		"min_seconds": times.min() if not times.is_empty() else -1.0,
		"max_seconds": times.max() if not times.is_empty() else -1.0,
	}


## Evaluates batch pacing against the loop targets. Returns per-target checks,
## the snowball guard (age costs escalate, no Feudal before 2:00) and `all_ok`.
static func evaluate_targets(report: Dictionary) -> Dictionary:
	var aggregate: Dictionary = report.get("aggregate", {}) as Dictionary
	var checks: Dictionary = {
		"feudal": _evaluate_age_target(aggregate.get("feudal", {}) as Dictionary, TARGET_FEUDAL_MIN_SECONDS, TARGET_FEUDAL_MAX_SECONDS),
	}
	var castle_info: Dictionary = aggregate.get("castle", {}) as Dictionary
	var castle_reached: int = int(castle_info.get("reached", 0))
	var castle_total: int = int(castle_info.get("total", 0))
	var castle_median: float = float(castle_info.get("median_seconds", 0.0)) if castle_reached > 0 else -1.0
	var castle_within: int = int(castle_info.get("within_target", 0))
	var castle_ok: bool = (
		castle_reached > 0 and castle_total > 0
		and castle_within * 2 > castle_total
		and castle_median <= TARGET_CASTLE_MAX_SECONDS
	)
	checks["castle"] = {
		"reached": castle_reached, "total": castle_total, "median_seconds": castle_median,
		"within_target": castle_within, "max_seconds": TARGET_CASTLE_MAX_SECONDS, "ok": castle_ok,
	}
	var imperial_info: Dictionary = aggregate.get("imperial", {}) as Dictionary
	var imperial_reached: int = int(imperial_info.get("reached", 0))
	checks["imperial"] = {
		"reached": imperial_reached, "total": int(imperial_info.get("total", 0)),
		"median_seconds": float(imperial_info.get("median_seconds", 0.0)) if imperial_reached > 0 else -1.0,
		"ok": imperial_reached > 0,
	}
	var finished: int = int(aggregate.get("finished", 0))
	var scenario_count: int = int(aggregate.get("scenarios", 0))
	var median_duration: float = float(aggregate.get("median_duration", 0.0))
	var no_stalls: bool = scenario_count > 0 and finished == scenario_count
	var match_ok: bool = no_stalls and median_duration >= TARGET_MATCH_MIN_SECONDS and median_duration <= TARGET_MATCH_MAX_SECONDS
	checks["match_end"] = {
		"median_seconds": median_duration, "finished": finished, "scenarios": scenario_count,
		"min_seconds": TARGET_MATCH_MIN_SECONDS, "max_seconds": TARGET_MATCH_MAX_SECONDS,
		"no_stalls": no_stalls, "ok": match_ok,
	}
	var first_feudal: float = float(aggregate.get("first_feudal", -1.0))
	var costs_escalating: bool = _age_costs_escalate()
	var snowball_ok: bool = costs_escalating and first_feudal >= SNOWBALL_FIRST_FEUDAL_MIN_SECONDS
	var all_ok: bool = match_ok and snowball_ok
	for key: String in ["feudal", "castle", "imperial"]:
		all_ok = all_ok and bool((checks[key] as Dictionary).get("ok", false))
	return {
		"checks": checks,
		"snowball": {
			"first_feudal_seconds": first_feudal,
			"min_seconds": SNOWBALL_FIRST_FEUDAL_MIN_SECONDS,
			"costs_escalating": costs_escalating,
			"ok": snowball_ok,
		},
		"all_ok": all_ok,
	}


static func _evaluate_age_target(age_info: Dictionary, min_seconds: float, max_seconds: float) -> Dictionary:
	var reached: int = int(age_info.get("reached", 0))
	var median: float = float(age_info.get("median_seconds", 0.0)) if reached > 0 else -1.0
	var ok: bool = reached > 0 and median >= min_seconds and median <= max_seconds
	return {
		"reached": reached, "total": int(age_info.get("total", 0)), "median_seconds": median,
		"min_seconds": min_seconds, "max_seconds": max_seconds, "ok": ok,
	}


static func _age_costs_escalate() -> bool:
	var definitions: Dictionary = SkirmishContentRegistry.get_age_definitions()
	var ages: Array[AgeDefinition] = []
	for raw_definition: Variant in definitions.values():
		if raw_definition is AgeDefinition:
			ages.append(raw_definition as AgeDefinition)
	if ages.is_empty():
		return false
	ages.sort_custom(func(a: AgeDefinition, b: AgeDefinition) -> bool: return a.order < b.order)
	var previous_cost: float = -1.0
	for index: int in range(ages.size()):
		var age: AgeDefinition = ages[index]
		var cost: float = weighted_cost(age.get_advance_cost())
		if index == 0:
			if cost != 0.0:
				return false
		elif cost <= previous_cost:
			return false
		previous_cost = cost
	return true


## Formats simulation seconds as "m:ss" (or "—" for unreached markers).
static func format_time(seconds: float) -> String:
	if seconds < 0.0:
		return "—"
	var total: int = int(round(seconds))
	return "%d:%02d" % [total / 60, total % 60]


static func format_age_time(seconds: float) -> String:
	if seconds < 0.0:
		return "—"
	return "%s (%.0fs)" % [format_time(seconds), seconds]


## Renders a batch report as Markdown (used for console summaries and loop logs).
static func build_markdown(report: Dictionary) -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("# Wars of Zurna — AI Match Balance Simulation")
	lines.append("")
	lines.append("> Generated by `tools/balance_match_simulator.gd` via `tools/run_balance_loop.gd`.")
	lines.append("")
	lines.append("## Batch summary")
	lines.append("")
	lines.append("- Scenarios: %d | finished: %d | wall time: %.1f s" % [
		int(report.get("count", 0)), int(report.get("aggregate", {}).get("finished", 0)),
		float(report.get("wall_time_seconds", 0.0)),
	])
	var aggregate: Dictionary = report.get("aggregate", {}) as Dictionary
	for age_key: String in ["feudal", "castle", "imperial"]:
		var age_info: Dictionary = aggregate.get(age_key, {}) as Dictionary
		lines.append("- %s: reached %d/%d | median %s | mean %.0fs | range %s–%s" % [
			age_key.capitalize(), int(age_info.get("reached", 0)), int(age_info.get("total", 0)),
			format_time(float(age_info.get("median_seconds", -1.0)) if int(age_info.get("reached", 0)) > 0 else -1.0),
			float(age_info.get("mean_seconds", 0.0)),
			format_time(float(age_info.get("min_seconds", -1.0))), format_time(float(age_info.get("max_seconds", -1.0))),
		])
	lines.append("- Match duration (finished): median %s | mean %s" % [
		format_time(float(aggregate.get("median_duration", 0.0))),
		format_time(float(aggregate.get("mean_duration", 0.0))),
	])
	lines.append("")
	lines.append("## Target check")
	lines.append("")
	lines.append("| Target | Window | Measured | Result |")
	lines.append("|---|---|---|:--:|")
	var targets: Dictionary = evaluate_targets(report)
	var checks: Dictionary = targets.get("checks", {}) as Dictionary
	var feudal_check: Dictionary = checks.get("feudal", {}) as Dictionary
	var feudal_median: float = float(feudal_check.get("median_seconds", -1.0))
	var feudal_measured: String = "—"
	if feudal_median >= 0.0:
		feudal_measured = "%s (%d/%d reached)" % [format_time(feudal_median), int(feudal_check.get("reached", 0)), int(feudal_check.get("total", 0))]
	lines.append("| Feudal | %s–%s | %s | %s |" % [
		format_time(float(feudal_check.get("min_seconds", 0.0))), format_time(float(feudal_check.get("max_seconds", 0.0))),
		feudal_measured, "PASS" if bool(feudal_check.get("ok", false)) else "FAIL",
	])
	var castle_check: Dictionary = checks.get("castle", {}) as Dictionary
	var castle_median: float = float(castle_check.get("median_seconds", -1.0))
	var castle_measured: String = "—"
	if castle_median >= 0.0:
		castle_measured = "%s (%d/%d reached, %d/%d by %s)" % [
			format_time(castle_median), int(castle_check.get("reached", 0)), int(castle_check.get("total", 0)),
			int(castle_check.get("within_target", 0)), int(castle_check.get("total", 0)),
			format_time(float(castle_check.get("max_seconds", 0.0))),
		]
	lines.append("| Castle | ≤ %s (most runs) | %s | %s |" % [
		format_time(float(castle_check.get("max_seconds", 0.0))), castle_measured,
		"PASS" if bool(castle_check.get("ok", false)) else "FAIL",
	])
	var imperial_check: Dictionary = checks.get("imperial", {}) as Dictionary
	var imperial_median: float = float(imperial_check.get("median_seconds", -1.0))
	var imperial_measured: String = "—"
	if imperial_median >= 0.0:
		imperial_measured = "%s (%d/%d reached)" % [format_time(imperial_median), int(imperial_check.get("reached", 0)), int(imperial_check.get("total", 0))]
	lines.append("| Imperial | reachable | %s | %s |" % [
		imperial_measured, "PASS" if bool(imperial_check.get("ok", false)) else "FAIL",
	])
	var match_check: Dictionary = checks.get("match_end", {}) as Dictionary
	lines.append("| Match end | %s–%s | %s (%d/%d finished) | %s |" % [
		format_time(float(match_check.get("min_seconds", 0.0))), format_time(float(match_check.get("max_seconds", 0.0))),
		format_time(float(match_check.get("median_seconds", 0.0))), int(match_check.get("finished", 0)),
		int(match_check.get("scenarios", 0)), "PASS" if bool(match_check.get("ok", false)) else "FAIL",
	])
	var snowball: Dictionary = targets.get("snowball", {}) as Dictionary
	lines.append("| Snowball guard | first Feudal ≥ %s | first Feudal %s; costs %s | %s |" % [
		format_time(float(snowball.get("min_seconds", 0.0))), format_time(float(snowball.get("first_feudal_seconds", -1.0))),
		"escalating" if bool(snowball.get("costs_escalating", false)) else "flat/inverted",
		"PASS" if bool(snowball.get("ok", false)) else "FAIL",
	])
	lines.append("")
	lines.append("- Overall target check: %s" % ("PASS" if bool(targets.get("all_ok", false)) else "FAIL"))
	lines.append("")
	lines.append("## Scenario overview")
	lines.append("")
	lines.append("| Scenario | Map | Mode | Duration | Wall | Ended | Winner | Feudal | Castle | Imperial |")
	lines.append("|---|---|---|---:|---:|:--:|---|---|---|---|")
	for raw_result: Variant in report.get("scenarios", []) as Array:
		var result: Dictionary = raw_result as Dictionary
		var map_info: Dictionary = result.get("map", {}) as Dictionary
		var players: Array = result.get("players", []) as Array
		var feudal_times: Array[float] = []
		var castle_times: Array[float] = []
		var imperial_times: Array[float] = []
		for raw_player: Variant in players:
			var info: Dictionary = raw_player as Dictionary
			if float(info.get("feudal", -1.0)) >= 0.0:
				feudal_times.append(float(info["feudal"]))
			if float(info.get("castle", -1.0)) >= 0.0:
				castle_times.append(float(info["castle"]))
			if float(info.get("imperial", -1.0)) >= 0.0:
				imperial_times.append(float(info["imperial"]))
		var winner_text: String = "—"
		if int(result.get("winner_player_id", 0)) > 0:
			winner_text = "P%d %s (T%d, %s)" % [
				int(result["winner_player_id"]), String(result.get("winner_nation", "")),
				int(result.get("winner_team", 0)), String(result.get("winner_age", "")).replace("age.", ""),
			]
		var map_label: String = "authored" if bool(map_info.get("authored", false)) else "%s#%d" % [
			String(map_info.get("size_id", "")), int(map_info.get("seed", 0)),
		]
		map_label += "/%s" % String(map_info.get("map_type_id", "mainland"))
		var ground: Array = map_info.get("ground_size", []) as Array
		if ground.size() >= 2:
			map_label += " %.0f×%.0f" % [float(ground[0]), float(ground[1])]
		var ended_text: String = "yes" if bool(result.get("match_over", false)) else "no"
		if bool(result.get("aborted_wall_cap", false)):
			ended_text = "wall cap"
		lines.append("| %s | %s | %s | %s | %.1fs | %s | %s | %s | %s | %s |" % [
			String(result.get("scenario", "")), map_label, String(result.get("team_mode", "")),
			format_time(float(result.get("duration", 0.0))), float(result.get("wall_time_seconds", 0.0)),
			ended_text, winner_text, _time_range(feudal_times), _time_range(castle_times), _time_range(imperial_times),
		])
	lines.append("")
	lines.append("## Per-player detail")
	lines.append("")
	lines.append("| Scenario | P | Nation | Age F / C / I | Techs | Trained | Lost | Bldgs (+up) | Gained w/s/g/f | Spent w/s/g/f | Peak pop | Peak army |")
	lines.append("|---|---:|---|---|---:|---:|---:|---|---|---|---:|---:|")
	for raw_result: Variant in report.get("scenarios", []) as Array:
		var result: Dictionary = raw_result as Dictionary
		for raw_player: Variant in result.get("players", []) as Array:
			var info: Dictionary = raw_player as Dictionary
			var gained: Dictionary = info.get("gained", {}) as Dictionary
			var spent: Dictionary = info.get("spent", {}) as Dictionary
			lines.append("| %s | %d | %s | %s / %s / %s | %d | %d | %d | %d (+%d) | %d/%d/%d/%d | %d/%d/%d/%d | %d/%d | %d |" % [
				String(result.get("scenario", "")), int(info.get("player_id", 0)), String(info.get("nation", "")),
				format_time(float(info.get("feudal", -1.0))), format_time(float(info.get("castle", -1.0))),
				format_time(float(info.get("imperial", -1.0))),
				int(info.get("tech_count", 0)), int(info.get("units_trained", 0)), int(info.get("units_lost", 0)),
				int(info.get("buildings_completed", 0)), int(info.get("buildings_upgraded", 0)),
				int(gained.get("wood", 0)), int(gained.get("stone", 0)), int(gained.get("gold", 0)), int(gained.get("food", 0)),
				int(spent.get("wood", 0)), int(spent.get("stone", 0)), int(spent.get("gold", 0)), int(spent.get("food", 0)),
				int(info.get("peak_pop_used", 0)), int(info.get("peak_pop_cap", 0)), int(info.get("peak_army_value", 0)),
			])
	lines.append("")
	lines.append("## Checkpoints (age, pop used/cap, army units/value, buildings)")
	lines.append("")
	for raw_result: Variant in report.get("scenarios", []) as Array:
		var result: Dictionary = raw_result as Dictionary
		lines.append("### %s" % String(result.get("scenario", "")))
		lines.append("")
		for raw_player: Variant in result.get("players", []) as Array:
			var info: Dictionary = raw_player as Dictionary
			var checkpoints: Dictionary = info.get("checkpoints", {}) as Dictionary
			var keys: Array = checkpoints.keys()
			keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(a) < int(b))
			var parts: PackedStringArray = PackedStringArray()
			for raw_key: Variant in keys:
				var point: Dictionary = checkpoints[raw_key] as Dictionary
				parts.append("%ds: %s pop %d/%d army %d (%d)" % [
					int(point.get("t", 0)), String(point.get("age", "")).replace("age.", ""),
					int(point.get("pop_used", 0)), int(point.get("pop_cap", 0)),
					int(point.get("army_units", 0)), int(point.get("army_value", 0)),
				])
			lines.append("- P%d (%s): %s" % [
				int(info.get("player_id", 0)), String(info.get("nation", "")), " | ".join(parts),
			])
		lines.append("")
	return "\n".join(lines) + "\n"


static func _time_range(times: Array[float]) -> String:
	if times.is_empty():
		return "—"
	var low: float = times.min()
	var high: float = times.max()
	if is_equal_approx(low, high):
		return format_time(low)
	return "%s–%s" % [format_time(low), format_time(high)]

