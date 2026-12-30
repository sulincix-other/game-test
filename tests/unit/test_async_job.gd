extends "res://tests/framework/test_case.gd"
## Async background-job tests: worker-thread execution, deferred main-thread
## fallback (single-threaded Web behavior), lifecycle/cancel/restart and
## deterministic MapGenerator parity between the worker and main-thread paths.


func after_each() -> void:
	AsyncJob.set_force_main_thread_for_tests(false)


func test_worker_job_returns_pure_result() -> void:
	var job := AsyncJob.new()
	var completed_values: Array[Variant] = []
	job.completed.connect(func(value: Variant) -> void: completed_values.append(value))
	var started: bool = job.start(func() -> int:
		var total: int = 0
		for index: int in range(20000):
			total += index
		return total
	, "sum_job")
	assert_true(started, "job starts")
	assert_true(job.is_running(), "job is running")
	assert_eq(job.get_label(), "sum_job", "label recorded")
	var frames: int = 0
	while not job.poll() and frames < 600:
		frames += 1
		await get_scene_tree().process_frame
	assert_true(job.is_done(), "job completes")
	assert_eq(job.get_state(), AsyncJob.State.COMPLETED, "completed state")
	assert_eq(job.get_result(), 199990000, "pure result returned")
	assert_eq(completed_values.size(), 1, "completed signal emitted once")
	assert_greater(job.get_elapsed_ms(), 0.0, "elapsed time recorded")
	if AsyncJob.threads_supported():
		assert_true(job.used_thread(), "native job uses a worker thread")
	else:
		assert_false(job.used_thread(), "fallback job runs on main thread")


func test_main_thread_fallback_defers_until_first_poll() -> void:
	AsyncJob.set_force_main_thread_for_tests(true)
	var calls: Array[int] = [0]
	var job := AsyncJob.new()
	var started: bool = job.start(func() -> String:
		calls[0] += 1
		return "fallback-ok"
	, "fallback_job")
	assert_true(started, "fallback job starts")
	assert_false(job.used_thread(), "fallback does not create a thread")
	assert_true(job.is_running(), "fallback pending")
	assert_eq(calls[0], 0, "fallback defers execution until poll")
	assert_true(job.poll(), "first poll executes and finishes")
	assert_eq(job.get_result(), "fallback-ok", "fallback result returned")
	assert_eq(calls[0], 1, "callable ran once")
	assert_true(job.poll(), "later polls remain done")
	assert_eq(calls[0], 1, "callable does not rerun")


func test_invalid_restart_wait_and_cancel_lifecycle() -> void:
	var invalid_job := AsyncJob.new()
	assert_false(invalid_job.start(Callable(), "invalid"), "invalid callable rejected")
	var job := AsyncJob.new()
	assert_true(job.start(func() -> int: return 7, "first"), "first start")
	assert_eq(job.wait(), 7, "wait joins and returns result")
	assert_eq(job.get_state(), AsyncJob.State.COMPLETED, "wait completes job")
	assert_true(job.start(func() -> int: return 9, "restart"), "completed job can restart")
	assert_eq(job.wait(), 9, "restarted job returns new result")
	var slow := AsyncJob.new()
	if AsyncJob.threads_supported():
		assert_true(slow.start(func() -> int:
			OS.delay_msec(30)
			return 123
		, "cancel_job"))
		slow.cancel()
		assert_eq(slow.get_state(), AsyncJob.State.CANCELLED, "cancel marks cancelled")
		assert_true(slow.is_done(), "cancelled job is done")
		assert_null(slow.get_result(), "cancelled result discarded")
		assert_false(slow.start(Callable(), "invalid_after_cancel"), "invalid restart rejected")
	else:
		AsyncJob.set_force_main_thread_for_tests(true)
		assert_true(slow.start(func() -> int: return 123, "cancel_fallback"))
		slow.cancel()
		assert_eq(slow.get_state(), AsyncJob.State.CANCELLED, "fallback cancel marks cancelled")
		assert_null(slow.get_result(), "fallback cancelled result discarded")


func test_map_generation_job_matches_sync_definition() -> void:
	var seed_value: int = 20261230
	var size_id: StringName = &"duel"
	var map_type_id: StringName = &"mainland"
	var expected: MapDefinition = MapGenerator.generate_for_match(
		seed_value, size_id, 2, null, map_type_id
	)
	assert_not_null(expected, "sync definition generated")
	var expected_key: int = MapPreparedCache.key_for(expected)
	var job := AsyncJob.new()
	var started: bool = job.start(
		func() -> Variant:
			return MapGenerator.generate_for_match(seed_value, size_id, 2, null, map_type_id),
		"map_generation_test"
	)
	assert_true(started, "map generation job starts")
	var frames: int = 0
	while not job.poll() and frames < 600:
		frames += 1
		await get_scene_tree().process_frame
	assert_true(job.is_done(), "map generation job completes")
	assert_eq(job.get_state(), AsyncJob.State.COMPLETED, "map generation state completed")
	var generated: MapDefinition = job.get_result() as MapDefinition
	assert_not_null(generated, "worker returned a MapDefinition")
	if generated != null:
		assert_eq(MapPreparedCache.key_for(generated), expected_key, "worker map key matches sync")
		assert_eq(generated.map_type_id, expected.map_type_id, "map type matches")
		assert_eq(generated.terrain_seed, expected.terrain_seed, "terrain seed matches")
		assert_eq(generated.spawn_points, expected.spawn_points, "spawn points match")
		assert_eq(generated.water_radius, expected.water_radius, "water radius matches")
	if AsyncJob.threads_supported():
		assert_true(job.used_thread(), "map generation used a worker thread")
