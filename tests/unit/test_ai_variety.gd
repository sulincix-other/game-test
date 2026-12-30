extends "res://tests/framework/test_case.gd"
## Seeded AI unpredictability: identical seeds replay, different seeds and
## waves differ, and biases stay stable while a wave is running.


func _sequence(seed_value: int) -> Array:
	var variety := AiVariety.new()
	variety.reset(seed_value)
	var result: Array = []
	for wave: int in range(12):
		result.append([
			variety.wave_style, variety.wave_force_offset, variety.jitter(4.0, 0.7, 1.35),
			variety.target_bias(100 + wave, 1),
			variety.flank_point(Vector3.ZERO, Vector3(60.0, 0.0, 10.0)),
		])
		variety.roll_wave()
	return result


func test_same_seed_replays_and_other_seeds_differ() -> void:
	assert_eq(_sequence(5), _sequence(5), "same seed => same behaviour")
	assert_true(_sequence(5) != _sequence(6), "other seed => other behaviour")


func test_every_style_and_timing_varies_within_bounds() -> void:
	var styles: Dictionary = {}
	for seed_value: int in range(1, 21):
		var variety := AiVariety.new()
		variety.reset(seed_value)
		for _wave: int in range(6):
			styles[variety.wave_style] = true
			var interval: float = variety.jitter(4.0, 0.7, 1.35)
			assert_true(interval >= 2.8 and interval <= 5.4, "interval stays bounded")
			variety.roll_wave()
	assert_eq(styles.size(), AiVariety.STYLE_WEIGHTS.size(), "all attack styles occur")


func test_target_bias_is_stable_during_a_wave() -> void:
	var variety := AiVariety.new()
	variety.reset(9)
	var before: float = variety.target_bias(42, 3)
	variety.jitter(1.0, 0.5, 1.5)
	assert_eq(variety.target_bias(42, 3), before, "timing rolls never change the target bias")
	assert_true(before >= 1.0 and before <= 1.3 * 1.35 + 0.001, "bias bounded")


func test_flank_point_leaves_the_direct_line() -> void:
	var variety := AiVariety.new()
	variety.reset(3)
	variety.wave_style = AiVariety.STYLE_FLANK
	var target := Vector3(80.0, 0.0, 0.0)
	for _index: int in range(10):
		var point: Vector3 = variety.flank_point(Vector3.ZERO, target)
		assert_true(absf(point.z) >= AiVariety.FLANK_OFFSET_MIN - 0.01, "point is off-axis")
		assert_true(point.x > 0.0 and point.x < target.x, "point lies between both bases")
	assert_false(variety.flank_point(Vector3.ZERO, Vector3(10.0, 0.0, 0.0)).is_finite(), "short attacks go direct")
