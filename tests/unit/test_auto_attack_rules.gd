extends "res://tests/framework/test_case.gd"
## Headless unit tests for AutoAttackRules (pure idle-soldier targeting rules).


class StubEntity extends Node3D:
	var alive: bool = true
	var damage: float = 10.0

	func is_alive() -> bool:
		return alive

	func get_attack_damage() -> float:
		return damage


class PropEntity extends RefCounted:
	var alive: bool = true
	var attack_damage: float = 8.0

	func is_alive() -> bool:
		return alive


func _candidate(id: int, pos: Vector3, targetable: bool = true, visible: bool = true) -> Dictionary:
	return {
		"entity_id": id,
		"position": pos,
		"owner_player_id": 2,
		"targetable": targetable,
		"visible": visible,
	}


func test_can_auto_attack_definition_stats_and_entities() -> void:
	var soldier := UnitDefinition.new()
	soldier.unit_id = &"unit.militia"
	soldier.display_name = "Militia"
	soldier.model_key = &"unit.militia"
	soldier.role = &"infantry"
	soldier.attack_damage = 10.0
	soldier.vision_range = 9.0
	assert_true(AutoAttackRules.can_auto_attack(soldier, false, false), "combat infantry can auto-attack")
	assert_false(AutoAttackRules.can_auto_attack(soldier, true, false), "workers never auto-attack")
	assert_false(AutoAttackRules.can_auto_attack(soldier, false, true), "channeling units never auto-attack")
	var worker := UnitDefinition.new()
	worker.unit_id = &"unit.worker"
	worker.display_name = "Worker"
	worker.model_key = &"unit.worker"
	worker.role = &"worker"
	worker.attack_damage = 4.0
	worker.gather_rate = 1.0
	worker.carry_capacity = 10
	worker.build_power = 1.0
	assert_true(AutoAttackRules.can_auto_attack(worker, false, false), "rule trusts is_worker flag, not role")
	assert_false(AutoAttackRules.can_auto_attack(worker, true, false))
	var support := UnitDefinition.new()
	support.unit_id = &"unit.healer"
	support.display_name = "Healer"
	support.model_key = &"unit.healer"
	support.role = &"support"
	support.attack_damage = 0.0
	assert_false(AutoAttackRules.can_auto_attack(support, false, false), "zero damage never auto-attacks")
	# Dictionary stats.
	assert_true(AutoAttackRules.can_auto_attack({"attack_damage": 7.0}, false, false))
	assert_true(AutoAttackRules.can_auto_attack({"alive": true, "attack_damage": 7}, false, false))
	assert_false(AutoAttackRules.can_auto_attack({"alive": false, "attack_damage": 7.0}, false, false))
	assert_false(AutoAttackRules.can_auto_attack({"attack_damage": 0.0}, false, false))
	assert_false(AutoAttackRules.can_auto_attack({"attack_damage": -1.0}, false, false))
	assert_false(AutoAttackRules.can_auto_attack({"attack_damage": NAN}, false, false))
	assert_false(AutoAttackRules.can_auto_attack({}, false, false))
	# Entity objects (alive/damage via methods or properties).
	var entity := StubEntity.new()
	add_root_node(entity)
	assert_true(AutoAttackRules.can_auto_attack(entity, false, false))
	entity.alive = false
	assert_false(AutoAttackRules.can_auto_attack(entity, false, false), "dead entity rejected")
	entity.alive = true
	entity.damage = 0.0
	assert_false(AutoAttackRules.can_auto_attack(entity, false, false), "resolved 0 damage rejected")
	var prop := PropEntity.new()
	assert_true(AutoAttackRules.can_auto_attack(prop, false, false), "property-based entity works")
	prop.alive = false
	assert_false(AutoAttackRules.can_auto_attack(prop, false, false))
	assert_false(AutoAttackRules.can_auto_attack(null, false, false), "null definition rejected")


func test_select_target_nearest_hostile_tiebreak_and_filters() -> void:
	var from := Vector3(0.0, 0.0, 0.0)
	var candidates: Array[Dictionary] = [
		_candidate(5, Vector3(8.0, 0.0, 0.0)),
		_candidate(3, Vector3(0.0, 0.0, 6.0)),
		_candidate(9, Vector3(2.0, 0.0, 0.0)),
	]
	assert_eq(AutoAttackRules.select_target(candidates, from, 9.0), 9, "nearest target wins")
	# Tie-break on smaller entity_id regardless of array order.
	var tied: Array[Dictionary] = [
		_candidate(12, Vector3(4.0, 0.0, 0.0)),
		_candidate(7, Vector3(0.0, 0.0, -4.0)),
		_candidate(20, Vector3(4.0, 0.0, 0.0)),
	]
	assert_eq(AutoAttackRules.select_target(tied, from, 9.0), 7, "equal distance -> smaller id")
	var same_spot: Array[Dictionary] = [
		_candidate(8, Vector3(3.0, 0.0, 0.0)),
		_candidate(4, Vector3(3.0, 0.0, 0.0)),
	]
	assert_eq(AutoAttackRules.select_target(same_spot, from, 9.0), 4, "co-located -> smaller id")
	# Vision range boundary is inclusive (planar XZ distance; Y ignored).
	var boundary: Array[Dictionary] = [_candidate(2, Vector3(9.0, 50.0, 0.0))]
	assert_eq(AutoAttackRules.select_target(boundary, from, 9.0), 2, "boundary inclusive, height ignored")
	var outside: Array[Dictionary] = [_candidate(2, Vector3(9.05, 0.0, 0.0))]
	assert_eq(AutoAttackRules.select_target(outside, from, 9.0), 0, "beyond vision ignored")
	# Untargetable / invisible / invalid candidates are skipped.
	var filtered: Array[Dictionary] = [
		_candidate(1, Vector3(1.0, 0.0, 0.0), false, true),
		_candidate(2, Vector3(1.0, 0.0, 0.0), true, false),
		_candidate(0, Vector3(1.0, 0.0, 0.0), true, true),
		_candidate(3, Vector3(NAN, 0.0, 0.0), true, true),
		_candidate(4, Vector3(5.0, 0.0, 0.0), true, true),
	]
	assert_eq(AutoAttackRules.select_target(filtered, from, 9.0), 4, "only valid visible targetable remains")
	var empty: Array[Dictionary] = []
	assert_eq(AutoAttackRules.select_target(empty, from, 9.0), 0, "no candidates -> 0")
	assert_eq(AutoAttackRules.select_target(candidates, from, 0.0), 0, "zero vision -> 0")
	assert_eq(AutoAttackRules.select_target(candidates, from, -1.0), 0, "negative vision -> 0")
	assert_eq(AutoAttackRules.select_target(candidates, from, NAN), 0, "NaN vision -> 0")
	assert_eq(AutoAttackRules.select_target(candidates, Vector3(NAN, 0.0, 0.0), 9.0), 0, "NaN origin -> 0")


func test_leash_radius_and_within_leash() -> void:
	assert_almost_eq(AutoAttackRules.LEASH_MULTIPLIER, 1.5)
	assert_almost_eq(AutoAttackRules.get_leash_radius(10.0), 15.0)
	assert_almost_eq(AutoAttackRules.get_leash_radius(9.0), 13.5)
	assert_almost_eq(AutoAttackRules.get_leash_radius(0.0), 0.0)
	assert_almost_eq(AutoAttackRules.get_leash_radius(-4.0), 0.0)
	assert_almost_eq(AutoAttackRules.get_leash_radius(NAN), 0.0)
	var anchor := Vector3(1.0, 2.0, 1.0)
	assert_true(AutoAttackRules.is_within_leash(anchor, Vector3(1.0, 2.0, 14.4), 9.0), "inside leash")
	assert_true(AutoAttackRules.is_within_leash(anchor, Vector3(1.0, 99.0, 14.5), 9.0), "exact boundary, Y ignored")
	assert_false(AutoAttackRules.is_within_leash(anchor, Vector3(1.0, 2.0, 14.6), 9.0), "outside leash")
	assert_false(AutoAttackRules.is_within_leash(anchor, Vector3(1.0, 2.0, 5.0), 0.0), "zero vision never leashed")
	assert_false(AutoAttackRules.is_within_leash(anchor, Vector3(NAN, 2.0, 5.0), 9.0), "NaN target")


func test_should_return_to_anchor_thresholds() -> void:
	var anchor := Vector3(0.0, 0.0, 0.0)
	assert_false(AutoAttackRules.should_return_to_anchor(anchor, Vector3(1.0, 0.0, 0.0)), "1m within default epsilon")
	assert_false(AutoAttackRules.should_return_to_anchor(anchor, Vector3(1.5, 0.0, 0.0)), "exact epsilon stays")
	assert_true(AutoAttackRules.should_return_to_anchor(anchor, Vector3(1.6, 0.0, 0.0)), "beyond epsilon returns")
	assert_true(AutoAttackRules.should_return_to_anchor(anchor, Vector3(0.0, 40.0, 2.0)), "XZ only, Y ignored")
	assert_false(AutoAttackRules.should_return_to_anchor(anchor, Vector3(2.5, 0.0, 0.0), 3.0), "custom epsilon")
	assert_true(AutoAttackRules.should_return_to_anchor(anchor, Vector3(3.5, 0.0, 0.0), 3.0))
	assert_true(AutoAttackRules.should_return_to_anchor(anchor, Vector3(5.0, 0.0, 0.0), NAN), "NaN epsilon falls back to 1.5")
	assert_false(AutoAttackRules.should_return_to_anchor(anchor, Vector3(NAN, 0.0, 0.0)), "NaN unit pos safe")
