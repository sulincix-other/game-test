extends "res://tests/framework/test_case.gd"
## Pure headless tests for the multiplayer wire helpers: rate limiter, launch
## config sanitizing, snapshot validation and the offline client endpoint.

func before_each() -> void:
	NetworkLaunchConfig.reset()


func after_each() -> void:
	NetworkLaunchConfig.reset()


# --- CommandRateLimiter --------------------------------------------------------

func test_rate_limiter_admits_budget_then_refills_with_sliding_window() -> void:
	var limiter := CommandRateLimiter.new()
	assert_eq(limiter.get_max_requests_per_second(), 20, "default budget is 20/s")
	assert_eq(limiter.get_window_seconds(), 1.0, "default window is 1s")
	for index: int in range(20):
		assert_true(limiter.allow(7, 0.0), "request %d inside budget must pass" % index)
	assert_false(limiter.allow(7, 0.0), "21st request in the same instant must be rejected")
	assert_eq(limiter.get_recent_count(7, 0.0), 20, "rejected request is not recorded")
	assert_false(limiter.allow(7, 0.999), "budget stays exhausted until the window rolls")
	assert_true(limiter.allow(7, 1.0), "the t=0.0 burst leaves the window at t=1.0")
	for index: int in range(19):
		assert_true(limiter.allow(7, 1.0 + 0.001 * float(index)), "remaining slot %d refills" % index)
	assert_false(limiter.allow(7, 1.0), "budget exhausted again")
	assert_false(limiter.allow(7, 1.05), "still exhausted shortly after")
	assert_true(limiter.allow(7, 2.0), "earliest refill expires one window after it was recorded")

	# Staggered requests free one slot each as the window slides.
	# Timestamps use exact binary fractions so the 1.0s window boundary is exact.
	var staggered := CommandRateLimiter.new(2, 1.0)
	assert_true(staggered.allow(3, 0.0))
	assert_true(staggered.allow(3, 0.5))
	assert_false(staggered.allow(3, 0.75), "both requests still inside the window")
	assert_true(staggered.allow(3, 1.0), "only the request at t=0.0 expired")
	assert_false(staggered.allow(3, 1.25), "the request at t=0.5 is still inside the window")
	assert_true(staggered.allow(3, 1.5), "the request at t=0.5 expired at t=1.5")


func test_rate_limiter_keys_are_independent_and_resettable() -> void:
	var limiter := CommandRateLimiter.new(2, 0.5)
	assert_true(limiter.allow(1, 10.0))
	assert_true(limiter.allow(1, 10.1))
	assert_false(limiter.allow(1, 10.2), "key 1 is exhausted")
	assert_true(limiter.allow(2, 10.2), "key 2 has its own budget")
	assert_true(limiter.allow(2, 10.2))
	assert_false(limiter.allow(2, 10.2))
	assert_true(limiter.allow(1, 10.6), "key 1 refills after its 0.5s window")
	limiter.reset(1)
	assert_true(limiter.allow(1, 10.6), "reset clears the key's history")
	limiter.clear()
	assert_eq(limiter.get_recent_count(2, 10.6), 0, "clear drops every key")


func test_rate_limiter_rejects_invalid_input_and_sanitizes_constructor() -> void:
	var limiter := CommandRateLimiter.new(0, -3.0)
	assert_eq(limiter.get_max_requests_per_second(), 1, "budget is clamped to at least 1")
	assert_eq(limiter.get_window_seconds(), CommandRateLimiter.DEFAULT_WINDOW_SECONDS, "invalid window falls back")
	assert_false(limiter.allow(1, NAN), "NaN clock is rejected")
	assert_false(limiter.allow(1, INF), "infinite clock is rejected")
	assert_false(limiter.allow(1, -INF), "negative infinite clock is rejected")
	assert_true(limiter.allow(1, 5.0), "finite clock still works after rejections")
	assert_false(limiter.allow(1, 5.5), "budget of 1 is enforced")
	assert_eq(limiter.get_recent_count(1, NAN), 0, "invalid clock reports zero recent requests")


# --- DuelSnapshot --------------------------------------------------------------

func _valid_snapshot() -> Dictionary:
	return DuelSnapshot.build(4, [
		DuelSnapshot.make_hero_entry(1, Vector3(-8.0, 0.25, -6.0), 0.5, 100.0),
		DuelSnapshot.make_hero_entry(2, Vector3(8.0, 0.25, 6.0), -1.25, 64.0),
	])


func test_snapshot_build_and_parse_roundtrip() -> void:
	var snapshot: Dictionary = _valid_snapshot()
	assert_eq(snapshot["seq"], 4)
	var limits: Dictionary = {1: 100.0, 2: 100.0}
	var parsed: Dictionary = DuelSnapshot.parse(snapshot, limits)
	assert_false(parsed.is_empty(), "valid snapshot must parse")
	assert_eq(int(parsed.get("seq", -1)), 4)
	var heroes: Dictionary = parsed.get("heroes", {}) as Dictionary
	assert_eq(heroes.size(), 2)
	var slot1: Dictionary = heroes.get(1, {}) as Dictionary
	var slot2: Dictionary = heroes.get(2, {}) as Dictionary
	assert_eq(slot1.get("position"), Vector3(-8.0, 0.25, -6.0))
	assert_almost_eq(float(slot1.get("yaw", 99.0)), 0.5, 0.0001)
	assert_almost_eq(float(slot1.get("health", -1.0)), 100.0, 0.0001)
	assert_eq(slot2.get("position"), Vector3(8.0, 0.25, 6.0))
	assert_almost_eq(float(slot2.get("yaw", 99.0)), -1.25, 0.0001)
	assert_almost_eq(float(slot2.get("health", -1.0)), 64.0, 0.0001)
	assert_false(DuelSnapshot.parse(snapshot).is_empty(), "parse without health limits accepts finite non-negative health")
	var dead_snapshot: Dictionary = DuelSnapshot.build(5, [
		DuelSnapshot.make_hero_entry(1, Vector3.ZERO, 0.0, 0.0),
		DuelSnapshot.make_hero_entry(2, Vector3(1.0, 0.0, 1.0), 0.0, 100.0),
	])
	assert_false(DuelSnapshot.parse(dead_snapshot, limits).is_empty(), "zero health is a valid fallen state")


func test_snapshot_parse_rejects_malformed_payloads() -> void:
	var limits: Dictionary = {1: 100.0, 2: 100.0}
	assert_true(DuelSnapshot.parse(null, limits).is_empty(), "null rejected")
	assert_true(DuelSnapshot.parse("snapshot", limits).is_empty(), "string rejected")
	assert_true(DuelSnapshot.parse([], limits).is_empty(), "array rejected")
	assert_true(DuelSnapshot.parse({}, limits).is_empty(), "empty dictionary rejected")

	var extra_keys: Dictionary = _valid_snapshot()
	extra_keys["health"] = 1000.0
	assert_true(DuelSnapshot.parse(extra_keys, limits).is_empty(), "unexpected top-level keys rejected")

	var bad_seq: Dictionary = _valid_snapshot()
	bad_seq["seq"] = 4.0
	assert_true(DuelSnapshot.parse(bad_seq, limits).is_empty(), "float seq rejected")
	bad_seq["seq"] = -1
	assert_true(DuelSnapshot.parse(bad_seq, limits).is_empty(), "negative seq rejected")
	bad_seq["seq"] = 2147483648
	assert_true(DuelSnapshot.parse(bad_seq, limits).is_empty(), "overflowing seq rejected")

	var short_heroes: Dictionary = _valid_snapshot()
	(short_heroes["heroes"] as Array).pop_back()
	assert_true(DuelSnapshot.parse(short_heroes, limits).is_empty(), "missing slot rejected")
	var oversized: Dictionary = _valid_snapshot()
	(oversized["heroes"] as Array).append(DuelSnapshot.make_hero_entry(1, Vector3.ZERO, 0.0, 1.0))
	assert_true(DuelSnapshot.parse(oversized, limits).is_empty(), "oversized hero list rejected")
	var duplicate: Dictionary = _valid_snapshot()
	(duplicate["heroes"] as Array)[1] = DuelSnapshot.make_hero_entry(1, Vector3(1.0, 0.0, 1.0), 0.0, 100.0)
	assert_true(DuelSnapshot.parse(duplicate, limits).is_empty(), "duplicate slot rejected")
	var unknown_slot: Dictionary = _valid_snapshot()
	(unknown_slot["heroes"] as Array)[0] = DuelSnapshot.make_hero_entry(3, Vector3.ZERO, 0.0, 100.0)
	assert_true(DuelSnapshot.parse(unknown_slot, limits).is_empty(), "slot outside 1..2 rejected")


func test_snapshot_parse_rejects_invalid_field_values() -> void:
	var limits: Dictionary = {1: 100.0, 2: 100.0}
	var cases: Array[Dictionary] = []

	var nan_position: Dictionary = _valid_snapshot()
	(nan_position["heroes"] as Array)[0] = DuelSnapshot.make_hero_entry(1, Vector3(NAN, 0.0, 0.0), 0.0, 100.0)
	cases.append(nan_position)

	var inf_position: Dictionary = _valid_snapshot()
	(inf_position["heroes"] as Array)[0] = DuelSnapshot.make_hero_entry(1, Vector3(0.0, INF, 0.0), 0.0, 100.0)
	cases.append(inf_position)

	var huge_position: Dictionary = _valid_snapshot()
	(huge_position["heroes"] as Array)[0] = DuelSnapshot.make_hero_entry(1, Vector3(5000.0, 0.0, 0.0), 0.0, 100.0)
	cases.append(huge_position)

	var nan_yaw: Dictionary = _valid_snapshot()
	(nan_yaw["heroes"] as Array)[0] = DuelSnapshot.make_hero_entry(1, Vector3.ZERO, NAN, 100.0)
	cases.append(nan_yaw)

	var nan_health: Dictionary = _valid_snapshot()
	(nan_health["heroes"] as Array)[0] = DuelSnapshot.make_hero_entry(1, Vector3.ZERO, 0.0, NAN)
	cases.append(nan_health)

	var negative_health: Dictionary = _valid_snapshot()
	(negative_health["heroes"] as Array)[0] = DuelSnapshot.make_hero_entry(1, Vector3.ZERO, 0.0, -1.0)
	cases.append(negative_health)

	var overheal: Dictionary = _valid_snapshot()
	(overheal["heroes"] as Array)[0] = DuelSnapshot.make_hero_entry(1, Vector3.ZERO, 0.0, 100.5)
	cases.append(overheal)

	var string_health: Dictionary = _valid_snapshot()
	(string_health["heroes"] as Array)[0] = {"slot": 1, "position": Vector3.ZERO, "yaw": 0.0, "health": "100"}
	cases.append(string_health)

	var bool_slot: Dictionary = _valid_snapshot()
	(bool_slot["heroes"] as Array)[0] = {"slot": true, "position": Vector3.ZERO, "yaw": 0.0, "health": 100.0}
	cases.append(bool_slot)

	var string_position: Dictionary = _valid_snapshot()
	(string_position["heroes"] as Array)[0] = {"slot": 1, "position": "0,0,0", "yaw": 0.0, "health": 100.0}
	cases.append(string_position)

	var extra_field: Dictionary = _valid_snapshot()
	(extra_field["heroes"] as Array)[0] = {"slot": 1, "position": Vector3.ZERO, "yaw": 0.0, "health": 100.0, "cooldown": 0.0}
	cases.append(extra_field)

	for index: int in range(cases.size()):
		assert_true(DuelSnapshot.parse(cases[index], limits).is_empty(), "malformed snapshot case %d must be rejected" % index)

	assert_true(DuelSnapshot.parse(_valid_snapshot(), {1: 100.0, 2: 50.0}).is_empty(), "health above the slot's max is rejected")
	assert_true(DuelSnapshot.parse(_valid_snapshot(), {1: 0.0, 2: 100.0}).is_empty(), "non-positive max health config is rejected")
	assert_true(DuelSnapshot.is_valid_position(Vector3(1.0, 2.0, 3.0)))
	assert_false(DuelSnapshot.is_valid_position(Vector3(NAN, 0.0, 0.0)))
	assert_false(DuelSnapshot.is_valid_position(Vector3(0.0, -INF, 0.0)))


# --- NetworkLaunchConfig sanitizing --------------------------------------------

func test_launch_config_sanitizes_and_resets() -> void:
	assert_eq(NetworkLaunchConfig.sanitize_port(0), NetworkLaunchConfig.MIN_PORT)
	assert_eq(NetworkLaunchConfig.sanitize_port(-5), NetworkLaunchConfig.MIN_PORT)
	assert_eq(NetworkLaunchConfig.sanitize_port(80), NetworkLaunchConfig.MIN_PORT)
	assert_eq(NetworkLaunchConfig.sanitize_port(47821), 47821)
	assert_eq(NetworkLaunchConfig.sanitize_port(70000), NetworkLaunchConfig.MAX_PORT)

	NetworkLaunchConfig.configure_join("  10.0.0.5  ", 99999)
	assert_eq(NetworkLaunchConfig.mode, NetworkLaunchConfig.MODE_JOIN)
	assert_eq(NetworkLaunchConfig.address, "10.0.0.5", "address is trimmed")
	assert_eq(NetworkLaunchConfig.port, NetworkLaunchConfig.MAX_PORT, "port is clamped")

	NetworkLaunchConfig.configure_join("   ", 12)
	assert_eq(NetworkLaunchConfig.address, NetworkLaunchConfig.DEFAULT_ADDRESS, "blank address falls back")
	assert_eq(NetworkLaunchConfig.port, NetworkLaunchConfig.MIN_PORT, "low port is clamped")

	NetworkLaunchConfig.configure_host(47821)
	assert_eq(NetworkLaunchConfig.mode, NetworkLaunchConfig.MODE_HOST)
	assert_eq(NetworkLaunchConfig.address, NetworkLaunchConfig.DEFAULT_ADDRESS)
	assert_eq(NetworkLaunchConfig.port, 47821)

	NetworkLaunchConfig.reset()
	assert_eq(NetworkLaunchConfig.mode, NetworkLaunchConfig.MODE_LOCAL_AI)
	assert_eq(NetworkLaunchConfig.address, NetworkLaunchConfig.DEFAULT_ADDRESS)
	assert_eq(NetworkLaunchConfig.port, NetworkLaunchConfig.DEFAULT_PORT)


# --- NetworkClientCommandEndpoint (offline) ------------------------------------

func test_client_endpoint_refuses_without_session_or_transport() -> void:
	var knight: HeroEntity = await _spawn_hero("res://scenes/entities/heroes/knight.tscn")
	var crimson: HeroEntity = await _spawn_hero("res://scenes/entities/heroes/crimson_knight.tscn")
	if knight == null or crimson == null:
		return
	var bridge := DuelNetworkBridge.new()
	add_root_node(bridge)
	await get_scene_tree().process_frame

	var endpoint := NetworkClientCommandEndpoint.new()
	assert_false(endpoint.request_move(crimson, Vector3(1.0, 0.0, 1.0)), "unconfigured endpoint refuses move")
	assert_false(endpoint.request_stop(crimson), "unconfigured endpoint refuses stop")
	assert_false(endpoint.request_attack(crimson, knight), "unconfigured endpoint refuses attack")
	assert_false(endpoint.can_submit())
	endpoint.cancel_attack(crimson)

	endpoint.configure(bridge, 2)
	assert_eq(endpoint.get_local_slot(), 2)
	assert_false(endpoint.is_session_active())
	endpoint.set_session_active(true)
	assert_true(endpoint.is_session_active())
	assert_false(endpoint.can_submit(), "no connected ENet client => cannot submit")
	assert_false(endpoint.request_move(crimson, Vector3(1.0, 0.0, 1.0)), "offline session refuses move")
	assert_false(endpoint.request_stop(crimson), "offline session refuses stop")
	assert_false(endpoint.request_attack(crimson, knight), "offline session refuses attack")
	assert_false(endpoint.request_attack(crimson, crimson), "self attack refused before transport")
	assert_false(endpoint.request_attack(knight, crimson), "endpoint refuses heroes owned by another slot")
	assert_false(endpoint.request_move(knight, Vector3(1.0, 0.0, 1.0)), "endpoint refuses foreign hero moves")

	var limiter: CommandRateLimiter = bridge.get_rate_limiter()
	assert_not_null(limiter)
	assert_eq(limiter.get_max_requests_per_second(), 20)
	assert_eq(bridge.get_allowed_remote_peer(), 0)
	bridge.set_allowed_remote_peer(42)
	assert_eq(bridge.get_allowed_remote_peer(), 42)
	bridge.reset_transport_state()
	assert_eq(bridge.get_allowed_remote_peer(), 0)
	assert_eq(bridge.request_move(Vector3.ONE), ERR_UNCONFIGURED, "bridge refuses sends without a connected client")
	assert_eq(bridge.request_attack(1), ERR_UNCONFIGURED)


func _spawn_hero(scene_path: String) -> HeroEntity:
	var packed: PackedScene = load(scene_path) as PackedScene
	assert_not_null(packed, "hero scene should load: %s" % scene_path)
	if packed == null:
		return null
	var hero: HeroEntity = packed.instantiate() as HeroEntity
	add_root_node(hero)
	await get_scene_tree().process_frame
	return hero
