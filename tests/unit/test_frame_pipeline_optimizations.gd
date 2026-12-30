extends "res://tests/framework/test_case.gd"
## Frame-pipeline optimization tests (Rev 97-99): FogGrid fast coverage commit
## parity with the manual reveal pass (including multiword grids and
## out-of-grid edge sources), fast clear, visibility-scan staggering helpers,
## hover-pick visibility revalidation and picking broadphase parity for
## presentation layers.

const FogGridScript = preload("res://scripts/domain/vision/fog_grid.gd")
const RuntimeScript = preload("res://scripts/application/services/world/skirmish_visibility_runtime.gd")
const HealthBarCandidates = preload("res://scripts/presentation/skirmish/health_bar_candidates.gd")


class PickTarget:
	extends Node3D
	var owner_player_id: int = 1
	var alive: bool = true
	func is_selectable() -> bool: return alive
	func is_alive() -> bool: return alive
	func get_selection_radius() -> float: return 0.6
	func get_entity_kind() -> StringName: return &"unit"


func test_hover_pick_cache_visibility_change_revalidates_without_rescan() -> void:
	var camera := Camera3D.new()
	add_root_node(camera)
	camera.position = Vector3(0.0, 6.0, 8.0)
	var target := PickTarget.new()
	add_root_node(target)
	target.position = Vector3.ZERO
	camera.look_at(Vector3.ZERO, Vector3.UP)
	await get_scene_tree().process_frame
	var screen: Vector2 = SkirmishPicking.entity_screen_point(camera, target)
	var cache := SkirmishHoverPickCache.new()
	var scans: Array[int] = [0]
	var visibility_checks: Array[int] = [0]
	var provider := func() -> Array:
		scans[0] += 1
		return [target] as Array
	var visible := func(entity: Variant) -> bool:
		visibility_checks[0] += 1
		return is_instance_valid(entity) and bool((entity as PickTarget).alive)
	assert_eq(cache.pick(camera, screen, provider, visible), target, "initial pick")
	assert_eq(scans[0], 1, "first pick scans selectables once")
	cache.notify_visibility_changed()
	assert_eq(cache.pick(camera, screen, provider, visible), target, "still visible target reused")
	assert_eq(scans[0], 1, "visibility change does not rescan while target visible")
	assert_eq(visibility_checks[0], 2, "one cheap visibility check on cached target")
	target.alive = false
	cache.notify_visibility_changed()
	assert_null(cache.pick(camera, screen, provider, visible), "hidden target invalidated")
	assert_eq(scans[0], 2, "hidden target repicks once")
	assert_eq(visibility_checks[0], 3, "hidden target check then fresh pick visibility")


func test_hover_pick_cache_empty_ground_stays_cached_on_visibility_change() -> void:
	var camera := Camera3D.new()
	add_root_node(camera)
	camera.position = Vector3(0.0, 6.0, 8.0)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	await get_scene_tree().process_frame
	var screen: Vector2 = Vector2(640.0, 360.0)
	var cache := SkirmishHoverPickCache.new()
	var scans: Array[int] = [0]
	var provider := func() -> Array:
		scans[0] += 1
		return [] as Array
	var visible := func(_entity: Variant) -> bool: return true
	assert_null(cache.pick(camera, screen, provider, visible), "empty ground pick")
	assert_null(cache.pick(camera, screen, provider, visible), "empty pick cached")
	assert_eq(scans[0], 1, "first pick scans once")
	cache.notify_visibility_changed()
	assert_null(cache.pick(camera, screen, provider, visible), "empty pick survives fog revision")
	assert_eq(scans[0], 1, "fog change never rescans an empty hover")


func _make_sources() -> RuntimeScript.ViewerSourceCache:
	var cache: RuntimeScript.ViewerSourceCache = RuntimeScript.ViewerSourceCache.new()
	cache.ids = PackedInt32Array([11, 22])
	cache.positions = PackedVector3Array([Vector3(-4.0, 0.0, -3.0), Vector3(4.0, 0.0, 4.0)])
	cache.radii = PackedFloat64Array([3.5, 4.2])
	return cache


func _manual_pass(grid: FogGrid, cache: RuntimeScript.ViewerSourceCache) -> bool:
	grid.begin_visibility_pass()
	for index: int in range(cache.ids.size()):
		grid.reveal_circle(cache.positions[index], cache.radii[index])
	return grid.commit_visibility_pass()


func test_fog_grid_fast_coverage_matches_manual_pass() -> void:
	var bounds := Rect2(-10.0, -10.0, 20.0, 20.0)
	var fast_grid: FogGrid = FogGridScript.new()
	fast_grid.configure(bounds, 2.0, false)
	var manual_grid: FogGrid = FogGridScript.new()
	manual_grid.configure(bounds, 2.0, false)
	var runtime: RuntimeScript = RuntimeScript.new()
	var cache: RuntimeScript.ViewerSourceCache = _make_sources()
	assert_eq(runtime._apply_sources_union(fast_grid, cache), 1, "first fast pass changes cells")
	assert_true(_manual_pass(manual_grid, cache), "manual pass changes cells")
	assert_eq(fast_grid.get_states(), manual_grid.get_states(), "first pass states match")
	assert_eq(fast_grid.get_revision(), manual_grid.get_revision(), "first pass revisions match")
	assert_eq(fast_grid.get_visible_cell_count(), manual_grid.get_visible_cell_count())
	# Identical second pass must be a no-op with no revision bump.
	assert_eq(runtime._apply_sources_union(fast_grid, cache), 0, "same coverage is no-op")
	var manual_second: bool = _manual_pass(manual_grid, cache)
	assert_false(manual_second, "manual same coverage no-op")
	assert_eq(fast_grid.get_revision(), manual_grid.get_revision(), "no-op revisions match")
	# Move one source: only changed cells demoted/promoted, states still match.
	cache.positions[0] = Vector3(-1.0, 0.0, 6.0)
	assert_eq(runtime._apply_sources_union(fast_grid, cache), 1, "moved source changes cells")
	assert_true(_manual_pass(manual_grid, cache), "manual moved source changes cells")
	assert_eq(fast_grid.get_states(), manual_grid.get_states(), "moved pass states match")
	assert_eq(fast_grid.get_revision(), manual_grid.get_revision(), "moved pass revisions match")
	# Fast clear matches an empty manual visibility pass.
	assert_true(fast_grid.clear_visibility_fast(), "fast clear demotes visible cells")
	manual_grid.begin_visibility_pass()
	assert_true(manual_grid.commit_visibility_pass(), "manual empty pass demotes cells")
	assert_eq(fast_grid.get_states(), manual_grid.get_states(), "cleared states match")
	assert_eq(fast_grid.get_visible_cell_count(), 0, "no visible cells after clear")
	assert_false(fast_grid.clear_visibility_fast(), "second clear is a no-op")


func test_fog_grid_manual_and_fast_paths_interoperate() -> void:
	var grid: FogGrid = FogGridScript.new()
	grid.configure(Rect2(-10.0, -10.0, 20.0, 20.0), 2.0, false)
	var runtime: RuntimeScript = RuntimeScript.new()
	var cache: RuntimeScript.ViewerSourceCache = _make_sources()
	assert_eq(runtime._apply_sources_union(grid, cache), 1, "fast pass applied")
	# Manual pass after fast path sees the currently visible cells as baseline.
	var manual_cache: RuntimeScript.ViewerSourceCache = RuntimeScript.ViewerSourceCache.new()
	manual_cache.ids = PackedInt32Array([33])
	manual_cache.positions = PackedVector3Array([Vector3(6.0, 0.0, -6.0)])
	manual_cache.radii = PackedFloat64Array([2.5])
	assert_true(_manual_pass(grid, manual_cache), "manual pass after fast path changes cells")
	var expected_visible: int = 0
	var states: PackedByteArray = grid.get_states()
	for value: int in states:
		if value == FogGrid.STATE_VISIBLE:
			expected_visible += 1
	assert_greater(float(expected_visible), 0.0)
	var revision_before: int = grid.get_revision()
	# Fast path after manual pass rebuilds its bitset from authoritative states.
	assert_eq(runtime._apply_sources_union(grid, cache), 1, "fast pass after manual path works")
	assert_greater(float(grid.get_revision()), float(revision_before), "revision bumped after fast pass")
	assert_greater(float(grid.get_visible_cell_count()), 0.0, "fast pass leaves visible cells")


func test_staggered_visibility_next_spreads_and_recurs() -> void:
	var first_a: float = HealthBarCandidates.staggered_visibility_next(11, 1.0, 0.2, false)
	var first_b: float = HealthBarCandidates.staggered_visibility_next(12, 1.0, 0.2, false)
	assert_true(first_a >= 1.2 and first_a < 1.4, "first check delayed within one interval")
	assert_true(first_b >= 1.2 and first_b < 1.4)
	assert_false(is_equal_approx(first_a, first_b), "different ids get distinct phases")
	assert_almost_eq(
		HealthBarCandidates.staggered_visibility_next(11, 1.0, 0.2, false),
		first_a, 0.0001, "phase is deterministic per id"
	)
	var recurring_a: float = HealthBarCandidates.staggered_visibility_next(11, 5.0, 0.2, true)
	var recurring_b: float = HealthBarCandidates.staggered_visibility_next(12, 5.0, 0.2, true)
	assert_almost_eq(recurring_a, 5.2, 0.0001, "subsequent checks recur at exact interval")
	assert_almost_eq(recurring_b, 5.2, 0.0001)


func test_fog_grid_many_sources_multiword_edges_parity() -> void:
	var bounds := Rect2(-60.0, -40.0, 240.0, 120.0)
	var fast_grid: FogGrid = FogGridScript.new()
	fast_grid.configure(bounds, 2.0, false)
	var manual_grid: FogGrid = FogGridScript.new()
	manual_grid.configure(bounds, 2.0, false)
	var runtime: RuntimeScript = RuntimeScript.new()
	var cache: RuntimeScript.ViewerSourceCache = RuntimeScript.ViewerSourceCache.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261230
	for index: int in range(240):
		cache.ids.append(index + 1)
		cache.positions.append(Vector3(
			rng.randf_range(-80.0, 200.0), 0.0, rng.randf_range(-60.0, 100.0)
		))
		cache.radii.append(rng.randf_range(6.0, 34.0))
	# Out-of-bounds and oversized circles exercise clamped box bounds and the
	# outside-grid early skip without faking boundary edge cells.
	cache.ids.append(1001)
	cache.positions.append(Vector3(-120.0, 0.0, -90.0))
	cache.radii.append(18.0)
	cache.ids.append(1002)
	cache.positions.append(Vector3(110.0, 0.0, 20.0))
	cache.radii.append(140.0)
	cache.ids.append(1003)
	cache.positions.append(Vector3(0.0, 0.0, 0.0))
	cache.radii.append(0.0)
	assert_eq(runtime._apply_sources_union(fast_grid, cache), 1, "multiword fast pass changes cells")
	assert_true(_manual_pass(manual_grid, cache), "multiword manual pass changes cells")
	assert_eq(fast_grid.get_states(), manual_grid.get_states(), "multiword states match")
	assert_eq(
		fast_grid.get_visible_cell_count(), manual_grid.get_visible_cell_count(),
		"multiword visible cell counts match"
	)
	# Shrink every source after the initial pass; stale coverage must demote
	# exactly like the manual pass.
	for radius_index: int in range(cache.radii.size()):
		cache.radii[radius_index] = 1.25
	assert_eq(runtime._apply_sources_union(fast_grid, cache), 1, "shrunk sources change cells")
	assert_true(_manual_pass(manual_grid, cache), "manual shrunk sources change cells")
	assert_eq(fast_grid.get_states(), manual_grid.get_states(), "shrunk multiword states match")
