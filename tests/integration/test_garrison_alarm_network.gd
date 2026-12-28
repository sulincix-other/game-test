extends "res://tests/framework/test_case.gd"
## Network codec/executor tests for the 29th command action `garrison_alarm`:
## bounded building_ids (<= 64), force -1/0/1, strict allowlist (no forged
## owner/outcome keys), intent builder round-trip and authoritative executor
## routing against a live SkirmishWorld (ownership enforced by world).

const PLAYER: int = 1
const ENEMY: int = 2
const TC: StringName = &"building.town_center"


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "GarrisonAlarmNetworkWorld"
	add_root_node(world)
	world.configure(map, {}, {"auto_attack_enabled": false})
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _tc(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == TC:
			return building
	return null


func test_codec_allowlist_29th_action_and_validation() -> void:
	var actions: Array = SkirmishCommandCodec.action_names()
	assert_eq(actions.size(), 38, "wire allowlist has 38 actions including cancel/repair lifecycle")
	assert_true(actions.has(&"garrison_alarm"), "garrison_alarm is an allowed action")
	var minimal: Dictionary = SkirmishCommandCodec.sanitize({"request_id": 1, "action": "garrison_alarm"})
	assert_false(minimal.is_empty(), "minimal garrison_alarm request accepted")
	assert_eq(minimal.get("action"), &"garrison_alarm")
	assert_eq(minimal.get("building_ids"), [] as Array[int], "missing building_ids normalizes to empty (all own hosts)")
	assert_eq(int(minimal.get("force", 99)), -1, "missing force normalizes to toggle -1")
	var with_ids: Dictionary = SkirmishCommandCodec.sanitize({
		"request_id": 2, "action": &"garrison_alarm", "building_ids": [5, 6, 5], "force": 1,
	})
	assert_false(with_ids.is_empty(), "ids + force accepted")
	assert_eq(with_ids.get("building_ids"), [5, 6, 5] as Array[int], "id list preserved (world dedupes/sorts)")
	assert_eq(int(with_ids.get("force", 99)), 1)
	for force_value: int in [-1, 0, 1]:
		var ok_request: Dictionary = SkirmishCommandCodec.sanitize({
			"request_id": 10 + force_value, "action": &"garrison_alarm", "force": force_value,
		})
		assert_false(ok_request.is_empty(), "force %d accepted" % force_value)
		assert_eq(int(ok_request.get("force", 99)), force_value)
	# Rejections: oversized id list, bad ids, bad force types/ranges, non-array, forged keys.
	var too_many: Array = []
	for index: int in range(SkirmishCommandCodec.MAX_ENTITY_IDS + 1):
		too_many.append(index + 1)
	var base: Dictionary = {"request_id": 3, "action": &"garrison_alarm"}
	var over: Dictionary = base.duplicate(true)
	over["building_ids"] = too_many
	assert_true(SkirmishCommandCodec.sanitize(over).is_empty(), "65 ids rejected (bounded to 64)")
	var max_ok: Dictionary = base.duplicate(true)
	max_ok["building_ids"] = too_many.slice(0, SkirmishCommandCodec.MAX_ENTITY_IDS)
	assert_false(SkirmishCommandCodec.sanitize(max_ok).is_empty(), "64 ids accepted")
	for bad_ids: Variant in [0, -1, "5", 1.5, null, "nope"]:
		var bad_ids_request: Dictionary = base.duplicate(true)
		bad_ids_request["building_ids"] = [1, bad_ids]
		assert_true(SkirmishCommandCodec.sanitize(bad_ids_request).is_empty(), "bad id %s rejected" % str(bad_ids))
	var not_array: Dictionary = base.duplicate(true)
	not_array["building_ids"] = 5
	assert_true(SkirmishCommandCodec.sanitize(not_array).is_empty(), "non-array building_ids rejected")
	for bad_force: Variant in [2, -2, 0.5, "1", true, null]:
		var bad_force_request: Dictionary = base.duplicate(true)
		bad_force_request["force"] = bad_force
		assert_true(SkirmishCommandCodec.sanitize(bad_force_request).is_empty(), "bad force %s rejected" % str(bad_force))
	for forged_key: String in ["owner_player_id", "player_id", "active", "workers", "outcome"]:
		var forged: Dictionary = base.duplicate(true)
		forged[forged_key] = 1
		assert_true(SkirmishCommandCodec.sanitize(forged).is_empty(), "forged key %s rejected" % forged_key)
	# NetworkMatchIntents builder round-trips through the shared codec.
	var intent: Dictionary = NetworkMatchIntents.build_garrison_alarm([7, 8], -1)
	assert_eq(intent.get("action"), &"garrison_alarm")
	var request: Dictionary = NetworkMatchIntents.to_request(intent, 42)
	assert_false(request.is_empty(), "intent converts to a valid wire request")
	assert_eq(request.get("building_ids"), [7, 8] as Array[int])
	assert_eq(int(request.get("force", 99)), -1)
	var empty_intent: Dictionary = NetworkMatchIntents.build_garrison_alarm([], 0)
	var empty_request: Dictionary = NetworkMatchIntents.to_request(empty_intent, 43)
	assert_false(empty_request.is_empty(), "empty-id force-release intent is valid")
	assert_eq(empty_request.get("building_ids"), [] as Array[int])
	assert_eq(int(empty_request.get("force", 99)), 0)
	# Existing per-sender rate limiter budget still applies to this action.
	var limiter := CommandRateLimiter.new()
	for index: int in range(limiter.get_max_requests_per_second()):
		assert_true(limiter.allow(PLAYER, 10.0 + 0.001 * float(index)), "rate slot %d allowed" % index)
	assert_false(limiter.allow(PLAYER, 10.05), "action beyond the per-second budget is dropped")


func test_executor_routes_to_world_with_ownership_and_force() -> void:
	var world: SkirmishWorld = await _create_world()
	var tc: BuildingEntity = _tc(world, PLAYER)
	assert_not_null(tc, "own Town Center exists")
	if tc == null:
		return
	var tc_id: int = tc.entity_id
	# Enemy slot cannot use the player's host: executor returns false, alarm stays off.
	var enemy_attempt: bool = SkirmishCommandExecutor.execute(
		world, ENEMY, &"garrison_alarm", {"building_ids": [tc_id], "force": 1}
	)
	assert_false(enemy_attempt, "executor rejects enemy-owned target host")
	assert_false(bool((world.get_garrison_state(tc_id) as Dictionary).get("active", true)), "alarm stays off")
	# Missing optional params (empty ids, force -1) toggle all own hosts on.
	var activated: bool = SkirmishCommandExecutor.execute(
		world, PLAYER, &"garrison_alarm", {"building_ids": [] as Array[int], "force": -1}
	)
	assert_true(activated, "executor activates alarm for own hosts")
	var state: Dictionary = world.get_garrison_state(tc_id)
	assert_true(bool(state.get("active", false)), "alarm active after executor command")
	assert_eq(int(state.get("worker_count", 0)), 2, "two starting workers sheltered via executor path")
	var toggled_off: bool = SkirmishCommandExecutor.execute(
		world, PLAYER, &"garrison_alarm", {"building_ids": [tc_id], "force": -1}
	)
	assert_true(toggled_off, "executor toggle dismiss succeeds")
	assert_false(bool((world.get_garrison_state(tc_id) as Dictionary).get("active", true)), "toggle off released alarm")
	var forced_on: bool = SkirmishCommandExecutor.execute(
		world, PLAYER, &"garrison_alarm", {"building_ids": [tc_id], "force": 1}
	)
	assert_true(forced_on)
	assert_true(bool((world.get_garrison_state(tc_id) as Dictionary).get("active", false)))
	var forced_off: bool = SkirmishCommandExecutor.execute(
		world, PLAYER, &"garrison_alarm", {"building_ids": [tc_id], "force": 0}
	)
	assert_true(forced_off)
	assert_false(bool((world.get_garrison_state(tc_id) as Dictionary).get("active", true)))
	# Non-host/invalid id: world returns no_hosts -> executor reports false.
	var no_host: bool = SkirmishCommandExecutor.execute(
		world, PLAYER, &"garrison_alarm", {"building_ids": [999999], "force": 1}
	)
	assert_false(no_host, "invalid building id rejected by executor/world")
