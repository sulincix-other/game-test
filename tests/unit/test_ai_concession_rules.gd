extends "res://tests/framework/test_case.gd"
## Pure hopeless-state concession gate: AI may resign only when every strict
## condition holds continuously for 45 s (no Town Center, no Workers, <=1
## fighter, army power <15% of opponent, resources <150, opponent Imperial,
## match >=8:00).


func _hopeless_snapshot() -> Dictionary:
	return {
		"match_elapsed": 500.0,
		"has_town_center": false,
		"worker_count": 0,
		"fighter_count": 1,
		"own_army_power": 10.0,
		"enemy_army_power": 400.0,
		"enemy_max_age_order": 4,
		"resources_total": 40,
	}


func test_hopeless_requires_every_strict_condition() -> void:
	assert_true(AiConcessionRules.should_begin_hopeless(_hopeless_snapshot()))
	var bad_cases: Array[Dictionary] = [
		{"match_elapsed": 479.9},
		{"has_town_center": true},
		{"worker_count": 1},
		{"fighter_count": 2},
		{"own_army_power": 60.0},
		{"enemy_army_power": 0.0},
		{"enemy_max_age_order": 3},
		{"resources_total": 150},
	]
	for patch: Dictionary in bad_cases:
		var snapshot: Dictionary = _hopeless_snapshot()
		for key: Variant in patch.keys():
			snapshot[key] = patch[key]
		assert_false(
			AiConcessionRules.should_begin_hopeless(snapshot),
			"condition must block concession: %s" % str(patch)
		)


func test_sustain_window_is_45_seconds() -> void:
	assert_false(AiConcessionRules.has_sustained(-1.0, 600.0), "unstarted window never concedes")
	assert_false(AiConcessionRules.has_sustained(500.0, 544.9), "44.9 s not enough")
	assert_true(AiConcessionRules.has_sustained(500.0, 545.0), "45.0 s sustained concedes")
	assert_true(AiConcessionRules.has_sustained(500.0, 545.1), "later tick concedes")


func test_resources_total_sums_every_kind_safely() -> void:
	var total: int = AiConcessionRules.resources_total({
		"wood": 12, "stone": 8, "gold": 30, "food": 20, "iron": 1, "mana": 2,
		"ignored": -50, "label": "x",
	})
	assert_eq(total, 73, "all numeric banked resources counted, negative ignored")
	assert_eq(AiConcessionRules.resources_total({}), 0, "empty wallet is zero")
