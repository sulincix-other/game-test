extends "res://tests/framework/test_case.gd"
## Minimap refresh cadence: frequency inversely proportional to unit count,
## dynamic interval never below 300 ms.

const MIN_SECONDS: float = 0.300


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
