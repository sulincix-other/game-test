extends "res://tests/framework/test_case.gd"
## Route topology invalidation: removal-only changes refresh the planner grid
## but keep identical cached detours; additions/blocking changes still clear.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func test_removal_only_invalidation_preserves_cached_routes() -> void:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if scene == null:
		return
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	if map == null:
		return
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "RoutePreserveWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
	})
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	var nav: SkirmishWorldNavigation = world._navigation
	var bounds: Rect2 = world.get_bounds()
	var from := Vector2(bounds.position.x + 20.0, bounds.position.y + 20.0)
	var to := Vector2(bounds.end.x - 20.0, bounds.end.y - 20.0)
	var route: Dictionary = nav.find_move_route_cached(from, to)
	assert_true(not route.is_empty(), "route cache populated")
	var reachable_before: Vector3 = nav.resolve_reachable_destination(from, to)
	var entries_before: int = nav._move_route_cache._entries
	assert_true(entries_before > 0, "cache entry created")
	var version_before: int = nav.blocker_version()
	world._invalidate_routes_preserve_cache()
	assert_eq(nav.blocker_version(), version_before + 1, "planner version advances")
	assert_eq(nav._move_route_cache._entries, entries_before, "cached detours stay warm")
	assert_eq(nav._reachable_destination_cache.size(), 1, "removal keeps resolve cache")
	assert_eq(nav.resolve_reachable_destination(from, to), reachable_before, "resolve stays valid")
	var route_again: Dictionary = nav.find_move_route_cached(from, to)
	assert_false(route_again.is_empty(), "cached route still usable")
	world._invalidate_routes()
	assert_eq(nav.blocker_version(), version_before + 2, "full invalidation advances")
	assert_eq(nav._move_route_cache._entries, 0, "blocking change clears cache")


func test_selective_rect_invalidation_evicts_only_dirty_chunks() -> void:
	var cache := SkirmishMoveRouteCache.new()
	var route_a := {
		"ok": true, "no_path": false, "adjusted": false,
		"target": Vector3(10.0, 0.0, 0.0), "waypoints": [] as Array[Vector3],
	}
	var route_b := {
		"ok": true, "no_path": false, "adjusted": false,
		"target": Vector3(210.0, 0.0, 0.0), "waypoints": [] as Array[Vector3],
	}
	var route_c := {
		"ok": true, "no_path": false, "adjusted": false,
		"target": Vector3(40.0, 0.0, 0.0), "waypoints": [] as Array[Vector3],
	}
	cache._insert_entry(Vector2i(0, 0), Vector2(0.0, 0.0), Vector2(10.0, 0.0), route_a)
	cache._insert_entry(Vector2i(50, 0), Vector2(200.0, 0.0), Vector2(210.0, 0.0), route_b)
	cache._insert_entry(Vector2i(0, 0), Vector2(0.0, 20.0), Vector2(40.0, 20.0), route_c)
	assert_eq(cache._entries, 3, "three cached entries")
	# Dirty chunk 12 (x 192..208) only overlaps route B.
	var removed_b: int = cache.invalidate_rect(Rect2(Vector2(195.0, -5.0), Vector2(20.0, 10.0)))
	assert_eq(removed_b, 1, "dirty rect evicts only route B")
	assert_eq(cache._entries, 2, "far routes stay cached")
	assert_true(cache._chunk_index.has(Vector2i(0, 0)), "route A chunks remain indexed")
	# Chunk 1 (x 16..32) overlaps long route C (0..40).
	var removed_c: int = cache.invalidate_rect(Rect2(Vector2(20.0, 15.0), Vector2(5.0, 10.0)))
	assert_eq(removed_c, 1, "long route crossing dirty chunk is evicted")
	assert_eq(cache._entries, 1, "only disjoint route A remains")
	var removed_a: int = cache.invalidate_rect(Rect2(Vector2(-4.0, -4.0), Vector2(8.0, 8.0)))
	assert_eq(removed_a, 1, "dirty rect at route A start evicts it")
	assert_eq(cache._entries, 0, "cache empty")
	assert_true(cache._chunk_index.is_empty(), "chunk index cleaned")


func test_localized_world_invalidation_keeps_far_move_cache_warm() -> void:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if scene == null:
		return
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	if map == null:
		return
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "RoutePartialWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
	})
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	var nav: SkirmishWorldNavigation = world._navigation
	var bounds: Rect2 = world.get_bounds()
	var far_from := Vector2(bounds.position.x + 12.0, bounds.position.y + 15.0)
	var far_to := Vector2(bounds.position.x + 12.0, bounds.end.y - 15.0)
	var route_far: Dictionary = nav.find_move_route_cached(far_from, far_to)
	if not bool(route_far.get("no_path", true)):
		var entries_before: int = nav._move_route_cache._entries
		assert_true(entries_before > 0, "far route cached")
		var version_before: int = nav.blocker_version()
		var dirty := Rect2(bounds.end.x - 20.0, bounds.position.y + 10.0, 16.0, 16.0)
		world._invalidate_routes_in_rect(dirty)
		assert_eq(
			nav._move_route_cache._entries, entries_before,
			"unrelated dirty rect does not evict far cached route"
		)
		assert_eq(nav.blocker_version(), version_before + 1, "planner version still advances")


func test_reachable_destination_cache_clears_on_blocker_change() -> void:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if scene == null:
		return
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	if map == null:
		return
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "ReachableCacheWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
	})
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	var nav: SkirmishWorldNavigation = world._navigation
	var tc: BuildingEntity = null
	var active_ids: Array[int] = world.get_active_player_ids()
	if not active_ids.is_empty():
		for building: BuildingEntity in world.get_buildings(active_ids[0]):
			if building != null and building.definition != null \
					and building.definition.building_id == &"building.town_center":
				tc = building
				break
	var desired: Vector2 = (
		Vector2(tc.position.x, tc.position.z) if tc != null
		else world.get_bounds().get_center()
	)
	assert_eq(nav._reachable_destination_cache.size(), 0, "cache starts empty")
	var first: Vector3 = nav.resolve_reachable_destination(desired, desired)
	assert_eq(nav._reachable_destination_cache.size(), 1, "first resolve cached")
	var second: Vector3 = nav.resolve_reachable_destination(desired, desired)
	assert_eq(second, first, "cached resolve returns same point")
	assert_eq(nav._reachable_destination_cache.size(), 1, "repeat resolve hits cache")
	world._invalidate_routes_in_rect(Rect2(desired.x + 80.0, desired.y + 80.0, 8.0, 8.0))
	assert_eq(nav._reachable_destination_cache.size(), 1, "far blocker change keeps resolve cache")
	world._invalidate_routes_in_rect(Rect2(desired.x - 4.0, desired.y - 4.0, 8.0, 8.0))
	assert_eq(nav._reachable_destination_cache.size(), 0, "near blocker change clears resolve cache")
	var third: Vector3 = nav.resolve_reachable_destination(desired, desired)
	assert_eq(third, first, "resolve after invalidation is unchanged")


func test_generic_route_cache_rect_invalidation_keeps_far_paths() -> void:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if scene == null:
		return
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	if map == null:
		return
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "GenericPathCacheWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
	})
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	var nav: SkirmishWorldNavigation = world._navigation
	var bounds: Rect2 = world.get_bounds()
	var far_from := Vector2(bounds.position.x + 12.0, bounds.position.y + 15.0)
	var far_to := Vector2(bounds.position.x + 12.0, bounds.end.y - 15.0)
	nav.plan_land_route(far_from, far_to)
	assert_true(nav._land_route_cache.size() > 0, "generic route cache populated")
	var entries_before: int = nav._land_route_cache.size()
	var unrelated := Rect2(bounds.end.x - 20.0, bounds.position.y + 10.0, 16.0, 16.0)
	world._invalidate_routes_in_rect(unrelated)
	assert_eq(
		nav._land_route_cache.size(), entries_before,
		"far generic cached path stays warm"
	)
	var crossing := Rect2(
		bounds.position.x + 4.0, bounds.position.y + 20.0, 20.0, 20.0
	)
	world._invalidate_routes_in_rect(crossing)
	assert_eq(
		nav._land_route_cache.size(), 0,
		"generic cached path crossing dirty rect evicted"
	)
