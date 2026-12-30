extends "res://tests/framework/test_case.gd"
## Retreat is only a battlefield decision: an army in contact or campaigning
## away from home may retreat; a recovering garrison at home never does.


func _state(extra: Dictionary) -> Dictionary:
	var state: Dictionary = {
		"time": 300.0,
		"resources": {"wood": 100, "stone": 100, "gold": 100, "food": 100},
		"own_army": [
			{"unit_id": &"unit.militia", "role": &"infantry", "value": 30.0, "health_ratio": 0.2, "morale": 5.0, "position": Vector3.ZERO},
			{"unit_id": &"unit.archer", "role": &"ranged", "value": 30.0, "health_ratio": 0.25, "morale": 6.0, "position": Vector3.ZERO},
		],
		"enemy_units": [
			{"unit_id": &"unit.swordsman", "role": &"infantry", "value": 30.0, "position": Vector3(300.0, 0.0, 300.0)},
		],
		"army_start_value": 600.0,
		"own_base_position": Vector3.ZERO,
	}
	state.merge(extra, true)
	return state


func test_home_garrison_never_retreats_without_battle() -> void:
	var planner := StrategicPlanner.new()
	planner.configure(AiProfileCatalog.get_profile(&"ai_profile.aggressive_rusher"), 7)
	var home_retreat: Dictionary = planner.evaluate_retreat(_state({}))
	assert_false(bool(home_retreat["retreat"]), "no retreat while nobody is fighting the garrison")
	var battle: Dictionary = planner.evaluate_retreat(_state({"in_battle": true}))
	assert_true(bool(battle["retreat"]), "a mauled army in contact retreats")
	assert_eq(battle["reason"], &"losses")


func test_only_a_campaigning_army_retreats_when_overwhelmed() -> void:
	var planner := StrategicPlanner.new()
	planner.configure(AiProfileCatalog.get_profile(&"ai_profile.aggressive_rusher"), 7)
	var state: Dictionary = {
		"time": 500.0,
		"resources": {},
		"own_army": [
			{"unit_id": &"unit.militia", "role": &"infantry", "value": 30.0, "health_ratio": 1.0, "morale": 100.0, "position": Vector3(120.0, 0.0, 0.0)},
		],
		"enemy_units": [
			{"unit_id": &"unit.swordsman", "role": &"infantry", "value": 30.0, "position": Vector3(121.0, 0.0, 0.0)},
		],
		"threat_level": 0.9,
		"enemy_near_value": 400.0,
		"own_base_position": Vector3.ZERO,
	}
	assert_false(bool(planner.evaluate_retreat(state)["retreat"]), "not in contact and not in the field")
	state["in_battle"] = true
	assert_false(bool(planner.evaluate_retreat(state)["retreat"]), "fighting at home uses the defend stance")
	state["field_army"] = true
	assert_eq(planner.evaluate_retreat(state)["reason"], &"overwhelmed", "a small field army falls back")
