extends SceneTree
## Headless AI play-quality probe: runs an all-AI skirmish and reports how well
## each AI plays (age times, army and economy output, idle stock, time spent
## retreating, landings, colonies) instead of how fast it decides.
##
## Usage:
##   AI_BENCH_PLAYERS=3 AI_BENCH_SIZE=four AI_BENCH_MAP_TYPE=sea \
##     AI_BENCH_SECONDS=900 godot --headless --path . \
##     --script res://tools/bench_ai_quality.gd
## Env: see bench_ai_decisions.gd, plus AI_BENCH_PROFILE (profile id) and
##      AI_BENCH_TIMELINE=1 (one line per AI and simulated minute).

const BenchLib: GDScript = preload("res://tools/bench_lib.gd")
const TICK_DELTA: float = 1.0 / 30.0
const BOOT_SETTLE_FRAMES: int = 6

var _players: int = 2
var _seconds: float = 300.0
var _seed: int = 4242
var _human: bool = false
var _size_id: StringName = &""
var _label: String = "run"


func _initialize() -> void:
	_run.call_deferred()


func _env_int(key: String, fallback: int) -> int:
	var text: String = OS.get_environment(key).strip_edges()
	return int(text) if text.is_valid_int() else fallback


func _read_env() -> void:
	_players = clampi(_env_int("AI_BENCH_PLAYERS", 2), 2, 8)
	_seconds = float(maxi(_env_int("AI_BENCH_SECONDS", 300), 5))
	_seed = _env_int("AI_BENCH_SEED", 4242)
	_human = OS.get_environment("AI_BENCH_HUMAN").strip_edges() == "1"
	var size_text: String = OS.get_environment("AI_BENCH_SIZE").strip_edges()
	if not size_text.is_empty():
		_size_id = StringName(size_text)
	elif _players <= 2:
		_size_id = MapSizePreset.ID_DUEL
	elif _players <= 4:
		_size_id = MapSizePreset.ID_FOUR
	elif _players <= 6:
		_size_id = MapSizePreset.ID_SIX
	else:
		_size_id = MapSizePreset.ID_EIGHT
	var label_text: String = OS.get_environment("AI_BENCH_LABEL").strip_edges()
	if not label_text.is_empty():
		_label = label_text


func _prepare_plan() -> bool:
	LocalSkirmishState.clear()
	MatchSetupState.reset()
	var model := LocalLobbyModel.new()
	if not model.set_map_size(_size_id) or not model.set_player_count(_players):
		return false
	var map_type: String = OS.get_environment("AI_BENCH_MAP_TYPE").strip_edges()
	if not map_type.is_empty() and not model.set_map_type(StringName(map_type)):
		return false
	model.set_team_mode(MatchRoster.TEAM_MODE_FFA)
	var nations: Array[StringName] = NationRegistry.get_nation_ids()
	for slot: int in range(1, _players + 1):
		model.set_slot_nation(slot, nations[(slot - 1) % nations.size()])
	model.set_seed(_seed)
	if not _human:
		model.set_all_ai_mode(true)
	var profile_id: String = OS.get_environment("AI_BENCH_PROFILE").strip_edges()
	if not profile_id.is_empty():
		model.set_ai_profile(StringName(profile_id))
	LocalSkirmishState.prepare(model.build_match_plan())
	return true


func _run() -> void:
	_read_env()
	EventBus.reset()
	if not _prepare_plan():
		print("AI_BENCH_FAIL reason=plan")
		quit(1)
		return
	var packed: PackedScene = load(BenchLib.MATCH_SCENE_PATH) as PackedScene
	var match_scene: Node = packed.instantiate() if packed != null else null
	if match_scene == null:
		print("AI_BENCH_FAIL reason=scene")
		quit(1)
		return
	# Boot frames must not advance the simulation: their physics tick count
	# depends on wall-clock load time and would make the fingerprint drift.
	Engine.time_scale = 0.0
	root.add_child(match_scene)
	for _index: int in range(BOOT_SETTLE_FRAMES):
		await process_frame
	var world: SkirmishWorld = match_scene.call("get_world") as SkirmishWorld
	if world == null:
		print("AI_BENCH_FAIL reason=world")
		quit(1)
		return
	world.set_physics_process(false)
	Engine.time_scale = 1.0
	# Stop presentation work: the probe only measures the authoritative tick.
	match_scene.process_mode = Node.PROCESS_MODE_DISABLED
	world.process_mode = Node.PROCESS_MODE_ALWAYS
	if not world.is_match_started():
		world.start_match()
	var controllers: Dictionary = world.get_ai_controllers()
	var stats: Dictionary = {}
	for raw_id: Variant in controllers.keys():
		stats[int(raw_id)] = {
			"ages": [], "trained": 0, "built": 0, "landed": 0, "settlers": 0, "retreat_s": 0.0,
			"stock": 0.0, "peak_army": 0, "samples": 0, "colony_peak": 0,
		}
	world.unit_trained.connect(func(unit: Variant) -> void:
		_add(stats, (unit as SkirmishUnitEntity).owner_player_id, "trained"))
	world.building_completed.connect(func(building: Variant) -> void:
		_add(stats, (building as BuildingEntity).owner_player_id, "built"))
	world.amphibious_landing.connect(func(payload: Dictionary) -> void:
		if int(payload.get("entity_id", 0)) > 0:
			var settler: bool = world.get_unit_by_id(int(payload["entity_id"])).is_worker()
			_add(stats, int(payload["owner_player_id"]), "settlers" if settler else "landed"))
	world.age_advanced.connect(func(player_id: int, _from: StringName, _to: StringName) -> void:
		(stats[player_id]["ages"] as Array).append(int(world._world_sim_time)))
	var rejections: Dictionary = {}
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if is_error and OS.get_environment("AI_BENCH_ERRORS").strip_edges() == "1":
			var key: String = "p%d %s" % [player_id, message]
			rejections[key] = int(rejections.get(key, 0)) + 1)
	var timeline: bool = OS.get_environment("AI_BENCH_TIMELINE").strip_edges() == "1"
	var last_tick: int = int(_seconds / TICK_DELTA)
	for tick: int in range(last_tick):
		world.advance(TICK_DELTA)
		if tick % 30 == 0:
			_sample(world, controllers, stats)
		if timeline and tick % 1800 == 0:
			for raw_id: Variant in controllers.keys():
				print("AI_QUALITY_T t=%d %s" % [tick / 30, _describe(world, controllers[raw_id])])
		if world.is_match_over():
			last_tick = tick
			break
	var map_def: MapDefinition = world.get_map_definition()
	print("AI_QUALITY label=%s seconds=%d over=%s map=%s islands=%d" % [
		_label, last_tick / 30, world.is_match_over(),
		String(map_def.map_type_id) if map_def != null else "?", map_def.land_centers.size() if map_def != null else 0,
	])
	for raw_id: Variant in controllers.keys():
		var entry: Dictionary = stats[int(raw_id)]
		var samples: float = maxf(float(entry["samples"]), 1.0)
		print("AI_QUALITY_P p=%d ages=%s trained=%d built=%d peak_army=%d avg_stock=%.0f retreat_s=%.0f landed=%d settlers=%d colonies=%d" % [
			int(raw_id), entry["ages"], entry["trained"], entry["built"], entry["peak_army"],
			float(entry["stock"]) / samples, entry["retreat_s"], entry["landed"], entry["settlers"],
			entry["colony_peak"],
		])
		if OS.get_environment("AI_BENCH_FAILURES").strip_edges() == "1":
			print("AI_QUALITY_FAIL p=%d %s" % [int(raw_id), str(controllers[raw_id]._action_memory.failure_summary())])
	if OS.get_environment("AI_BENCH_ERRORS").strip_edges() == "1":
		var keys: Array = rejections.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(rejections[a]) > int(rejections[b]))
		for index: int in range(mini(keys.size(), 12)):
			print("AI_QUALITY_REJECT %dx %s" % [int(rejections[keys[index]]), keys[index]])
	quit(0)


func _add(stats: Dictionary, player_id: int, key: String) -> void:
	if stats.has(player_id):
		stats[player_id][key] = int(stats[player_id][key]) + 1


func _sample(world: SkirmishWorld, controllers: Dictionary, stats: Dictionary) -> void:
	for raw_id: Variant in controllers.keys():
		var entry: Dictionary = stats[int(raw_id)]
		var ai: SkirmishAiController = controllers[raw_id]
		var resources: Dictionary = world.get_player_resources(int(raw_id))
		for kind: String in ["wood", "stone", "gold", "food"]:
			entry["stock"] = float(entry["stock"]) + float(resources.get(kind, 0))
		entry["samples"] = int(entry["samples"]) + 1
		entry["peak_army"] = maxi(int(entry["peak_army"]), ai._count_fighters())
		if ai._retreating:
			entry["retreat_s"] = float(entry["retreat_s"]) + 1.0
		var colonies: int = 0
		if ai._colony_planner.is_island_map():
			for island: int in range(world.get_map_definition().land_centers.size()):
				if island != ai._naval_crossing.home_island() and ai._colony_planner.own_dropoff_on(island) != null:
					colonies += 1
		entry["colony_peak"] = maxi(int(entry["colony_peak"]), colonies)


func _describe(world: SkirmishWorld, ai: SkirmishAiController) -> String:
	var tasks: Dictionary = {}
	for worker: SkirmishUnitEntity in ai._own_workers():
		var node: ResourceNodeEntity = world.get_resource_node_by_id(worker.get_task_target_id())
		var label: String = String(ai._gather_category(node)) if node != null else String(worker.get_worker_task())
		tasks[label] = int(tasks.get(label, 0)) + 1
	var line: String = "p=%d age=%d stance=%s ret=%s(%s) atk=%s fighters=%d res=%s workers=%s colonists=%d bld=%d style=%s pending=%s" % [
		ai.get_player_id(), ai._own_age_order(), ai.get_planned_stance(), ai._retreating,
		ai._last_plan.get("retreat_reason", ""), ai._last_plan.get("attack_reason", ""), ai._count_fighters(),
		world.get_player_resources(ai.get_player_id()), tasks, ai._query_cache._own_colonists().size(),
		ai._own_buildings().size(), ai._variety.wave_style, ai._pending_building_id(),
	]
	return line
