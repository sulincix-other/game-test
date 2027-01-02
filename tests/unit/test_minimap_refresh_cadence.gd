extends "res://tests/framework/test_case.gd"
## Minimap refresh cadence: frequency inversely proportional to unit count,
## dynamic interval never below 300 ms.

const MIN_SECONDS: float = 0.300


class FakeMinimapSliceWorld extends Node3D:
	signal entity_spawned(entity)
	signal entity_removed(entity_id)
	signal visibility_updated(player_id)

	var selectable_queries: int = 0
	var selectables: Array = []

	func get_bounds() -> Rect2:
		return Rect2(-20.0, -20.0, 40.0, 40.0)

	func get_selectables() -> Array:
		selectable_queries += 1
		return selectables

	func is_fog_enabled() -> bool:
		return false


class FakeMinimapSliceUnit extends Node3D:
	var owner_player_id: int = 1
	var _selected: bool = false

	func is_alive() -> bool:
		return true

	func get_entity_kind() -> StringName:
		return &"unit"


func test_large_periodic_refresh_slices_across_frames() -> void:
	var world := FakeMinimapSliceWorld.new()
	for index: int in range(300):
		var unit := FakeMinimapSliceUnit.new()
		unit.position = Vector3(float(index % 30), 0.0, float(index / 30))
		world.add_child(unit)
		world.selectables.append(unit)
	add_root_node(world)
	var minimap := SkirmishMinimap.new()
	add_root_node(minimap)
	minimap.configure(world, null, null, null)
	assert_eq(minimap.get_last_blips().size(), 300, "initial sync refresh collects all blips")
	minimap.set_immediate_event_refresh(false)
	var queries_after_initial: int = world.selectable_queries
	minimap.advance(1.0)
	assert_true(minimap.has_active_refresh_job(), "periodic refresh starts a sliced job")
	assert_true(minimap.is_processing(), "sliced job keeps minimap processing across frames")
	assert_eq(
		world.selectable_queries, queries_after_initial + 1,
		"job snapshots selectables once at start"
	)
	var steps: int = 0
	while minimap.has_active_refresh_job() and steps < 10:
		minimap.advance(0.016)
		steps += 1
	assert_false(minimap.has_active_refresh_job(), "sliced refresh finishes")
	assert_true(steps >= 1 and steps <= 3, "300 entities finish within a few slices")
	assert_eq(
		world.selectable_queries, queries_after_initial + 1,
		"slices reuse the selectable snapshot"
	)
	assert_eq(minimap.get_last_blips().size(), 300, "sliced commit preserves all blips")
	assert_eq(minimap.get_world_unit_count(), 300, "unit count restored after commit")
	assert_false(minimap.is_processing(), "minimap returns to timed idle after commit")
	assert_true(minimap.is_idle_waiting(), "idle timer rearmed after sliced commit")
	minimap.queue_free()
	await get_scene_tree().process_frame


func test_request_refresh_slices_coalesces_and_commits() -> void:
	var world := FakeMinimapSliceWorld.new()
	for index: int in range(300):
		var unit := FakeMinimapSliceUnit.new()
		unit.position = Vector3(float(index % 30), 0.0, float(index / 30))
		world.add_child(unit)
		world.selectables.append(unit)
	add_root_node(world)
	var minimap := SkirmishMinimap.new()
	add_root_node(minimap)
	minimap.configure(world, null, null, null)
	assert_eq(minimap.get_last_blips().size(), 300, "initial blips")
	var queries_after_initial: int = world.selectable_queries
	minimap.request_refresh()
	assert_true(minimap.has_active_refresh_job(), "runtime request starts sliced job")
	assert_eq(world.selectable_queries, queries_after_initial + 1, "job snapshots selectables once")
	minimap.request_refresh()
	assert_eq(
		world.selectable_queries, queries_after_initial + 1,
		"request during active job coalesces without restarting"
	)
	var steps: int = 0
	while minimap.has_active_refresh_job() and steps < 20:
		minimap.advance(0.016)
		steps += 1
	assert_false(minimap.has_active_refresh_job(), "coalesced refresh finishes")
	assert_eq(
		world.selectable_queries, queries_after_initial + 2,
		"one follow-up job snapshots the latest state"
	)
	assert_eq(minimap.get_last_blips().size(), 300, "all blips committed")
	assert_false(minimap.is_processing(), "returns to idle after coalesced refresh")
	assert_true(minimap.is_idle_waiting(), "idle timer rearmed")
	minimap.queue_free()
	await get_scene_tree().process_frame


func test_refresh_interval_scales_with_unit_count() -> void:
	assert_almost_eq(
		SkirmishMinimap.refresh_interval_for_unit_count(0), MIN_SECONDS, 0.000001,
		"empty battle uses minimum interval"
	)
	assert_almost_eq(
		SkirmishMinimap.refresh_interval_for_unit_count(100), MIN_SECONDS, 0.000001,
		"small armies stay at minimum interval"
	)
	assert_almost_eq(
		SkirmishMinimap.refresh_interval_for_unit_count(600), MIN_SECONDS, 0.000001,
		"unit count at floor threshold is 300 ms"
	)
	assert_almost_eq(
		SkirmishMinimap.refresh_interval_for_unit_count(1000), 0.5, 0.000001,
		"1000 units refresh every 500 ms"
	)
	assert_almost_eq(
		SkirmishMinimap.refresh_interval_for_unit_count(2000), 1.0, 0.000001,
		"2000 units refresh every 1000 ms"
	)
	assert_almost_eq(
		SkirmishMinimap.refresh_interval_for_unit_count(-50), MIN_SECONDS, 0.000001,
		"negative counts clamp to minimum interval"
	)


func test_refresh_interval_is_monotonic_and_never_below_minimum() -> void:
	var previous: float = 0.0
	for count: int in [0, 1, 64, 256, 600, 601, 800, 1000, 1500, 2000, 4000]:
		var interval: float = SkirmishMinimap.refresh_interval_for_unit_count(count)
		assert_true(interval >= MIN_SECONDS, "interval >= 300 ms at %d units" % count)
		assert_true(interval >= previous, "interval grows/non-decreases at %d units" % count)
		previous = interval
