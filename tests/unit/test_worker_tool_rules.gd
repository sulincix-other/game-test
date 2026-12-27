extends "res://tests/framework/test_case.gd"
## Unit tests for WorkerToolRules: full job/target/carried/specialization tool
## mapping matrix, fallbacks and invalid inputs. Pure static rules, no scene.


func _resolve(
	job_kind: StringName,
	target_kind: StringName = &"",
	carried_kind: StringName = &"",
	specialization_id: StringName = &""
) -> StringName:
	return WorkerToolRules.resolve_tool_kind(job_kind, target_kind, carried_kind, specialization_id)


func test_gather_target_tool_matrix() -> void:
	var expected: Dictionary = {
		&"tree": &"axe", &"logs": &"axe", &"wood": &"axe",
		&"stone": &"pickaxe", &"gold": &"pickaxe", &"iron": &"pickaxe",
		&"berry": &"sickle",
		&"sheep": &"knife", &"deer": &"knife", &"boar": &"knife",
		&"field": &"hoe", &"fish": &"rod",
	}
	for target: Variant in expected.keys():
		var key: StringName = target as StringName
		var want: StringName = expected[key] as StringName
		assert_eq(_resolve(&"gather", key), want, "gather %s → %s" % [String(key), String(want)])
		assert_eq(_resolve(&"harvest", key), want, "harvest %s → %s" % [String(key), String(want)])
		assert_eq(
			WorkerToolRules.tool_for_gather_target(key), want,
			"tool_for_gather_target(%s) → %s" % [String(key), String(want)]
		)
		assert_true(WorkerToolRules.is_tool_kind(want), "%s is a valid rig tool kind" % String(want))
	# Target kind wins over carried kind and specialization.
	assert_eq(_resolve(&"gather", &"stone", &"wood", &"worker.scholar"), &"pickaxe", "gather target beats carried/spec")
	assert_eq(_resolve(&"gather", &"berry", &"", &"worker.miner"), &"sickle", "gather target beats specialization")


func test_gather_unknown_and_empty_targets_fall_back_to_axe() -> void:
	for target: StringName in [&"", &"mystery", &"mana"]:
		assert_eq(_resolve(&"gather", target), &"axe", "gather %s → axe" % String(target))
		assert_eq(_resolve(&"harvest", target, &"food", &"worker.miner"), &"axe", "harvest %s ignores carried/spec" % String(target))


func test_build_and_repair_use_hammer() -> void:
	for job: StringName in [&"build", &"repair"]:
		assert_eq(_resolve(job), &"hammer", "%s → hammer" % String(job))
		assert_eq(_resolve(job, &"tree", &"food", &"worker.scholar"), &"hammer", "%s ignores target/carried/spec" % String(job))


func test_deliver_mapping_and_default_cargo() -> void:
	var expected: Dictionary = {
		&"wood": &"axe", &"logs": &"axe",
		&"stone": &"pickaxe", &"gold": &"pickaxe", &"iron": &"pickaxe",
		&"food": &"sickle",
	}
	for carried: Variant in expected.keys():
		var key: StringName = carried as StringName
		var want: StringName = expected[key] as StringName
		assert_eq(_resolve(&"deliver", &"", key), want, "deliver %s → %s" % [String(key), String(want)])
		assert_eq(_resolve(&"deliver", &"tree", key, &"worker.scholar"), want, "deliver %s ignores target/spec" % String(key))
		assert_eq(WorkerToolRules.tool_for_carried_kind(key), want, "tool_for_carried_kind(%s)" % String(key))
	# No dedicated cargo tool: keep the specialization's default tool.
	for carried: StringName in [&"", &"mana", &"mystery"]:
		assert_eq(_resolve(&"deliver", &"", carried), &"axe", "generic worker keeps axe for cargo '%s'" % String(carried))
		assert_eq(_resolve(&"deliver", &"", carried, &"worker.miner"), &"pickaxe", "miner keeps pickaxe for cargo '%s'" % String(carried))
		assert_eq(_resolve(&"deliver", &"", carried, &"worker.farmer"), &"hoe", "farmer keeps hoe for cargo '%s'" % String(carried))
		assert_eq(WorkerToolRules.tool_for_carried_kind(carried), &"", "no tool for carried '%s'" % String(carried))


func test_idle_specialization_defaults() -> void:
	var expected: Dictionary = {
		&"worker.lumberjack": &"axe",
		&"worker.miner": &"pickaxe",
		&"worker.builder": &"hammer",
		&"worker.farmer": &"hoe",
		&"worker.fisherman": &"rod",
		&"worker.scholar": &"scroll",
		&"worker.trader": &"ledger",
	}
	for spec: Variant in expected.keys():
		var key: StringName = spec as StringName
		var want: StringName = expected[key] as StringName
		assert_eq(_resolve(&"idle", &"", &"", key), want, "idle %s → %s" % [String(key), String(want)])
		assert_eq(_resolve(&"", &"", &"", key), want, "empty job %s behaves like idle" % String(key))
		assert_eq(WorkerToolRules.default_tool_for_specialization(key), want, "default_tool_for_specialization(%s)" % String(key))
		assert_true(WorkerToolRules.has_specialization_tool(key), "%s has a signature tool" % String(key))
	assert_eq(_resolve(&"idle"), &"axe", "no specialization → axe")
	assert_eq(_resolve(&"idle", &"", &"", &"worker.unknown"), &"axe", "unknown specialization → axe")
	assert_true(WorkerToolRules.has_specialization_tool(&"worker.scholar"), "scholar specialization known")
	assert_false(WorkerToolRules.has_specialization_tool(&"worker.chef"), "unknown specialization has no tool")
	assert_eq(WorkerToolRules.get_specialization_ids().size(), 7, "seven signature specializations")


func test_invalid_and_empty_inputs_are_safe() -> void:
	for job: StringName in [&"", &"idle", &"move", &"attack", &"dance"]:
		assert_eq(_resolve(job), &"axe", "generic worker job '%s' falls back to axe" % String(job))
		assert_eq(_resolve(job, &"", &"", &"worker.trader"), &"ledger", "trader job '%s' keeps ledger" % String(job))
	assert_eq(WorkerToolRules.resolve_tool_kind(&"BUILD", &"", &"", &""), &"hammer", "job kind is case-insensitive")
	assert_eq(WorkerToolRules.resolve_tool_kind(&"gather", &" Stone ", &"", &""), &"pickaxe", "target kind is trimmed/lowercased")
	assert_eq(WorkerToolRules.resolve_tool_kind(&"idle", &"", &"", &" worker.miner "), &"pickaxe", "specialization is trimmed")
	assert_true(WorkerToolRules.is_tool_kind(&"pickaxe"), "pickaxe is a tool kind")
	assert_false(WorkerToolRules.is_tool_kind(&"spaceship"), "unknown string is not a tool kind")
	assert_false(WorkerToolRules.is_tool_kind(&""), "empty string is not a tool kind")


func test_every_resolved_tool_is_a_known_rig_tool_kind() -> void:
	var specs: Array[StringName] = WorkerToolRules.get_specialization_ids()
	specs.append(&"")
	specs.append(&"worker.unknown")
	var jobs: Array[StringName] = [&"gather", &"harvest", &"deliver", &"build", &"repair", &"idle", &"move", &"attack", &""]
	var targets: Array[StringName] = [&"tree", &"stone", &"berry", &"sheep", &"field", &"fish", &"mystery", &""]
	var cargos: Array[StringName] = [&"wood", &"stone", &"food", &"iron", &"mystery", &""]
	for job: StringName in jobs:
		for spec: StringName in specs:
			for target: StringName in targets:
				for cargo: StringName in cargos:
					var tool: StringName = WorkerToolRules.resolve_tool_kind(job, target, cargo, spec)
					if not EquipmentProfiles.is_tool_kind(tool):
						assert_true(false, "%s/%s/%s/%s produced invalid tool %s" % [
							String(job), String(target), String(cargo), String(spec), String(tool)
						])
						return
	assert_true(true, "full job × spec × target × cargo matrix only returns known rig tool kinds")
