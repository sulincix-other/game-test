extends "res://tests/framework/test_case.gd"
## Unit tests for FormationRules modifiers, stats scaling and slot offsets.


func test_formations_validate_and_normalize() -> void:
	assert_eq(FormationRules.FORMATIONS, [&"line", &"column", &"wedge", &"shield_wall", &"loose"] as Array[StringName])
	for formation: StringName in FormationRules.FORMATIONS:
		assert_true(FormationRules.is_valid(formation))
		assert_eq(FormationRules.normalize(formation), formation)
	assert_eq(FormationRules.VALID_FORMATIONS, [&"line", &"column", &"wedge", &"loose"] as Array[StringName])
	assert_true(FormationRules.is_valid(&"column"))
	assert_eq(FormationRules.normalize(&"column"), &"column")
	assert_eq(FormationRules.get_display_name(&"column"), "Column")
	var column_mods: Dictionary = FormationRules.get_modifiers(&"column")
	assert_almost_eq(float(column_mods["move_speed_multiplier"]), 1.0)
	assert_almost_eq(float(column_mods["armor_multiplier"]), 1.0)
	assert_almost_eq(float(column_mods["damage_multiplier"]), 1.0)
	assert_false(FormationRules.is_valid(&"bogus"))
	assert_eq(FormationRules.normalize(&"bogus"), &"line")
	assert_eq(FormationRules.normalize(&""), &"line")
	assert_eq(FormationRules.get_display_name(&"shield_wall"), "Shield Wall")
	assert_eq(FormationRules.get_display_name(&"unknown"), "Line")
	assert_eq(FormationRules.DEFAULT_FORMATION, &"line")


func test_formation_modifiers() -> void:
	var line: Dictionary = FormationRules.get_modifiers(&"line")
	assert_almost_eq(float(line["move_speed_multiplier"]), 1.0)
	assert_almost_eq(float(line["armor_multiplier"]), 1.0)
	assert_almost_eq(float(line["range_multiplier"]), 1.0)
	assert_almost_eq(float(line["damage_multiplier"]), 1.0)
	var wedge: Dictionary = FormationRules.get_modifiers(&"wedge")
	assert_almost_eq(float(wedge["move_speed_multiplier"]), 1.05)
	assert_almost_eq(float(wedge["armor_multiplier"]), 1.1)
	assert_almost_eq(float(wedge["damage_multiplier"]), 1.15)
	assert_almost_eq(float(wedge["range_multiplier"]), 1.0)
	var shield_wall: Dictionary = FormationRules.get_modifiers(&"shield_wall")
	assert_almost_eq(float(shield_wall["move_speed_multiplier"]), 0.7)
	assert_almost_eq(float(shield_wall["armor_multiplier"]), 0.75)
	assert_almost_eq(float(shield_wall["damage_multiplier"]), 0.9)
	assert_true(float(shield_wall["armor_multiplier"]) < 1.0, "shield wall reduces incoming damage")
	var loose: Dictionary = FormationRules.get_modifiers(&"loose")
	assert_almost_eq(float(loose["move_speed_multiplier"]), 0.95)
	assert_almost_eq(float(loose["armor_multiplier"]), 0.85)
	assert_almost_eq(float(loose["range_multiplier"]), 1.1)
	assert_almost_eq(float(loose["damage_multiplier"]), 0.95)
	assert_almost_eq(FormationRules.get_move_speed_multiplier(&"shield_wall"), 0.7)
	assert_almost_eq(FormationRules.get_armor_multiplier(&"loose"), 0.85)
	assert_almost_eq(FormationRules.get_range_multiplier(&"loose"), 1.1)
	assert_almost_eq(FormationRules.get_damage_multiplier(&"wedge"), 1.15)
	assert_almost_eq(FormationRules.get_spacing(&"shield_wall"), 1.3)
	assert_almost_eq(FormationRules.get_move_speed_multiplier(&"bogus"), 1.0, 0.0001, "unknown normalizes to line")
	# Copies must not mutate the table.
	shield_wall["armor_multiplier"] = 5.0
	assert_almost_eq(FormationRules.get_armor_multiplier(&"shield_wall"), 0.75)


func test_apply_to_stats_scales_speed_damage_range_and_armor() -> void:
	var base: Dictionary = {"move_speed": 4.0, "attack_damage": 20.0, "attack_range": 2.0, "max_health": 100.0}
	var scaled: Dictionary = FormationRules.apply_to_stats(base, &"loose")
	assert_almost_eq(float(scaled["move_speed"]), 3.8)
	assert_almost_eq(float(scaled["attack_damage"]), 19.0)
	assert_almost_eq(float(scaled["attack_range"]), 2.2)
	assert_almost_eq(float(scaled["armor_multiplier"]), 0.85)
	assert_eq(scaled["formation"], &"loose")
	assert_almost_eq(float(scaled["max_health"]), 100.0, 0.0001, "unrelated stats pass through")
	assert_almost_eq(float(base["move_speed"]), 4.0, 0.0001, "input dictionary is not mutated")
	var unit: Dictionary = {"move_speed": 3.0, "attack_damage": 10.0, "attack_range": 1.5}
	unit["preferred_formation"] = "shield_wall"
	assert_eq(FormationRules.get_preferred_formation(unit), &"shield_wall")
	unit["preferred_formation"] = "bogus"
	assert_eq(FormationRules.get_preferred_formation(unit), &"line")
	assert_eq(FormationRules.get_preferred_formation(null), &"line")
	var def: UnitDefinition = UnitDefinition.new()
	assert_eq(FormationRules.get_preferred_formation(def), &"line")


func test_compute_slots_line_is_symmetric_lateral_row() -> void:
	assert_eq(FormationRules.compute_slots(&"line", 0).size(), 0)
	var single: Array[Vector3] = FormationRules.compute_slots(&"line", 1)
	assert_eq(single.size(), 1)
	assert_almost_eq(single[0].length(), 0.0)
	var slots: Array[Vector3] = FormationRules.compute_slots(&"line", 4, Vector3.FORWARD)
	assert_eq(slots.size(), 4)
	var spacing: float = FormationRules.get_spacing(&"line")
	for index: int in range(slots.size() - 1):
		assert_almost_eq(slots[index].distance_to(slots[index + 1]), spacing)
		assert_almost_eq(slots[index].z, 0.0, 0.0001)
		assert_almost_eq(slots[index + 1].z, 0.0, 0.0001)
	var centroid := Vector3.ZERO
	for slot: Vector3 in slots:
		centroid += slot
	centroid /= float(slots.size())
	assert_almost_eq(centroid.length(), 0.0, 0.0001, "line slots are centred on the leader")
	assert_almost_eq(slots[0].x, -1.5 * spacing)
	assert_almost_eq(slots[3].x, 1.5 * spacing)


func test_compute_slots_wedge_shield_wall_and_loose() -> void:
	var forward := Vector3(0.0, 0.0, -1.0)
	var wedge: Array[Vector3] = FormationRules.compute_slots(&"wedge", 5, forward)
	assert_eq(wedge.size(), 5)
	assert_almost_eq(wedge[0].length(), 0.0, 0.0001, "wedge leader is at the front point")
	for index: int in range(1, wedge.size()):
		assert_true(wedge[index].z > 0.0, "wedge followers trail behind the leader (+Z when facing -Z)")
	assert_true(wedge[1].x < 0.0 and wedge[2].x > 0.0, "wedge alternates left/right")
	assert_almost_eq(absf(wedge[1].x), absf(wedge[2].x))
	assert_true(wedge[3].z > wedge[1].z, "further wedge ranks are deeper")

	var shield_wall: Array[Vector3] = FormationRules.compute_slots(&"shield_wall", 4, forward)
	assert_eq(shield_wall.size(), 4)
	var wall_spacing: float = FormationRules.get_spacing(&"shield_wall")
	assert_almost_eq(absf(shield_wall[0].x - shield_wall[1].x), wall_spacing, 0.0001, "shield wall lateral step is the spacing")
	assert_true(shield_wall[0].z > 0.0 and shield_wall[3].z > 0.0, "shield wall wings curve back")
	assert_almost_eq(shield_wall[1].z, shield_wall[2].z, 0.0001)
	assert_true(shield_wall[0].z > shield_wall[1].z, "outer wings sit deeper than the centre")
	assert_almost_eq(shield_wall[0].x, -shield_wall[3].x, 0.0001, "shield wall arc is symmetric")

	var loose: Array[Vector3] = FormationRules.compute_slots(&"loose", 6, forward)
	assert_eq(loose.size(), 6)
	var unique: Dictionary = {}
	for slot: Vector3 in loose:
		unique[Vector3i(roundi(slot.x * 100.0), 0, roundi(slot.z * 100.0))] = true
	assert_eq(unique.size(), 6, "loose slots must be unique")
	var front_z: float = loose[0].z
	var back_z: float = loose[1].z
	assert_almost_eq(front_z, 0.0, 0.0001)
	assert_true(back_z > front_z, "loose formation staggers two ranks")


func test_compute_slots_rotate_with_facing_and_spacing() -> void:
	var east := Vector3(1.0, 0.0, 0.0)
	var line_east: Array[Vector3] = FormationRules.compute_slots(&"line", 3, east, 2.0)
	assert_almost_eq(line_east[0].distance_to(line_east[1]), 2.0)
	assert_almost_eq(line_east[1].x, 0.0, 0.0001, "lateral offsets are perpendicular to facing")
	assert_almost_eq(absf(line_east[2].z), 2.0, 0.0001)
	var wedge_east: Array[Vector3] = FormationRules.compute_slots(&"wedge", 3, east, 2.0)
	assert_almost_eq(wedge_east[0].length(), 0.0, 0.0001)
	assert_true(wedge_east[1].x < 0.0, "followers trail opposite facing (-X when facing +X)")
	var fallback: Array[Vector3] = FormationRules.compute_slots(&"line", 3, Vector3.ZERO, -1.0)
	var defaults: Array[Vector3] = FormationRules.compute_slots(&"line", 3, Vector3.FORWARD)
	assert_almost_eq(fallback[0].distance_to(fallback[1]), FormationRules.get_spacing(&"line"), 0.0001)
	assert_almost_eq(fallback[1].distance_to(defaults[1]), 0.0001)
	assert_eq(wedge_east.size(), 3)
	var wedge_east_repeat: Array[Vector3] = FormationRules.compute_slots(&"wedge", 3, east, 2.0)
	for index: int in range(3):
		assert_almost_eq(wedge_east[index].distance_to(wedge_east_repeat[index]), 0.0, 0.0001, "slots are deterministic")


func test_column_slots_are_two_files_behind_leader_and_unique() -> void:
	var forward := Vector3(0.0, 0.0, -1.0)
	var column: Array[Vector3] = FormationRules.compute_slots(&"column", 5, forward, 1.2)
	assert_eq(column.size(), 5)
	var unique: Dictionary = {}
	for slot: Vector3 in column:
		unique[Vector3i(roundi(slot.x * 100.0), 0, roundi(slot.z * 100.0))] = true
	assert_eq(unique.size(), 5, "column slots are unique")
	assert_almost_eq(absf(column[0].x), 0.6, 0.0001, "two files at half spacing")
	assert_almost_eq(absf(column[1].x), 0.6, 0.0001)
	assert_almost_eq(column[0].z, column[1].z, 0.0001, "front pair in one rank")
	assert_almost_eq(column[2].z, 1.2, 0.0001, "second rank one spacing behind")
	assert_almost_eq(column[4].z, 2.4, 0.0001, "third rank two spacings behind")
	assert_almost_eq(FormationRules.compute_slots(&"column", 1, forward).size(), 1)
	assert_eq(FormationRules.compute_slots(&"column", 1, forward)[0], Vector3.ZERO)


func test_plan_slots_deterministic_by_id_and_fallback() -> void:
	var origin := Vector3(10.0, 2.5, -4.0)
	var facing := Vector3(1.0, 0.0, 0.0)
	var planned: Dictionary = FormationRules.plan_slots([7, 3, 5] as Array[int], origin, facing, &"wedge")
	assert_eq(planned.size(), 3)
	var reversed: Dictionary = FormationRules.plan_slots([5, 7, 3] as Array[int], origin, facing, &"wedge")
	assert_eq(planned, reversed, "slot assignment does not depend on input order")
	assert_true(planned.has(3) and planned.has(5) and planned.has(7))
	assert_almost_eq((planned[3] as Vector3).y, 2.5, 0.0001, "origin Y preserved")
	var offsets: Array[Vector3] = FormationRules.compute_slots(&"wedge", 3, facing)
	assert_almost_eq((planned[3] as Vector3).distance_to(origin + offsets[0]), 0.0, 0.0001, "lowest id leads")
	assert_almost_eq((planned[5] as Vector3).distance_to(origin + offsets[1]), 0.0, 0.0001)
	assert_almost_eq((planned[7] as Vector3).distance_to(origin + offsets[2]), 0.0, 0.0001)
	var no_overlap: Dictionary = FormationRules.plan_slots([1, 2, 3, 4, 5, 6] as Array[int], origin, Vector3.FORWARD, &"line")
	var seen: Dictionary = {}
	for id: int in [1, 2, 3, 4, 5, 6]:
		var key: Vector3i = Vector3i(roundi((no_overlap[id] as Vector3).x * 100.0), roundi((no_overlap[id] as Vector3).y * 100.0), roundi((no_overlap[id] as Vector3).z * 100.0))
		assert_false(seen.has(key), "plan_slots never assigns duplicate slots")
		seen[key] = true
	var fallback: Dictionary = FormationRules.plan_slots([2] as Array[int], origin, facing, &"bogus")
	var line: Dictionary = FormationRules.plan_slots([2] as Array[int], origin, facing, &"line")
	assert_eq(fallback, line, "unknown formation falls back to line")
	assert_eq((FormationRules.plan_slots([] as Array[int], origin, facing, &"line") as Dictionary).size(), 0)
	assert_eq((FormationRules.plan_slots([0, -2] as Array[int], origin, facing, &"line") as Dictionary).size(), 0)
	assert_eq((FormationRules.plan_slots([1, 1, 2] as Array[int], origin, facing, &"line") as Dictionary).size(), 2, "duplicate ids collapse")
	assert_eq((FormationRules.plan_slots([1] as Array[int], Vector3(NAN, 0.0, 0.0), facing, &"line") as Dictionary).size(), 0)
	assert_eq(FormationRules.get_command_formation_ids(), [&"line", &"column", &"wedge", &"loose"] as Array[StringName])
