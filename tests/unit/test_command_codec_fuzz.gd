extends "res://tests/framework/test_case.gd"
## Exhaustive table-driven negative/fuzz coverage for all 39 skirmish command
## actions in SkirmishCommandCodec: required fields, wrong types, non-finite or
## oversized vectors, invalid ids, oversized id arrays, optional field
## boundaries, unknown/forged keys, key-count limits and canonical idempotence.

const INT_ID_KEYS: Array[String] = [
	"target_entity_id", "node_entity_id", "building_entity_id", "worker_entity_id",
	"sheep_entity_id", "ship_entity_id", "unit_entity_id", "priest_entity_id",
	"hero_entity_id",
]
const TEXT_ID_KEYS: Array[String] = [
	"building_id", "unit_id", "tech_id", "specialization_id", "ability_id",
]
const ID_ARRAY_KEYS: Array[String] = [
	"entity_ids", "unit_ids", "worker_ids", "building_ids", "sheep_ids",
]
const VECTOR_KEYS: Array[String] = [
	"destination", "position", "target_position", "move_direction",
	"look_direction", "aim_direction",
]


func _request(action: StringName, fields: Dictionary) -> Dictionary:
	var request: Dictionary = {"request_id": 7, "action": action}
	for key: Variant in fields.keys():
		request[key] = fields[key]
	return request


func _valid_fields() -> Dictionary:
	return {
		&"move": {"entity_ids": [1, 2], "destination": Vector3(1.0, 0.0, 2.0)},
		&"stop": {"entity_ids": [1]},
		&"attack": {"unit_ids": [1], "target_entity_id": 5},
		&"attack_move": {"unit_ids": [1], "destination": Vector3(3.0, 0.0, 4.0)},
		&"patrol": {"unit_ids": [1], "destination": Vector3(3.0, 0.0, 4.0)},
		&"cancel_queued_order": {"unit_ids": [1]},
		&"clear_order_queue": {"unit_ids": [1]},
		&"gather": {"worker_ids": [1], "node_entity_id": 7},
		&"build": {"worker_ids": [1], "building_id": "building.campfire", "position": Vector3(2.0, 0.0, 3.0)},
		&"build_wall_line": {
			"worker_ids": [1], "building_id": "building.wooden_wall",
			"positions": [Vector3(1.0, 0.0, 1.0), Vector3(2.0, 0.0, 1.0)],
		},
		&"train": {"building_entity_id": 3, "unit_id": "unit.worker"},
		&"research": {"tech_id": "tech.agriculture"},
		&"advance_age": {},
		&"upgrade_building": {"building_entity_id": 3},
		&"cancel_construction": {"building_entity_id": 3},
		&"cancel_production": {"building_entity_id": 3},
		&"cancel_research": {"tech_id": "tech.agriculture"},
		&"cancel_upgrade": {"building_entity_id": 3},
		&"repair": {"worker_ids": [1], "building_entity_id": 3},
		&"plant_sapling": {"worker_ids": [1], "position": Vector3(4.0, 0.0, 5.0)},
		&"specialize_worker": {"worker_entity_id": 1, "specialization_id": "spec.miner"},
		&"drill_worker": {"worker_entity_id": 1, "building_entity_id": 3, "unit_id": "unit.swordsman"},
		&"set_rally": {"building_ids": [3], "position": Vector3(4.0, 0.0, 4.0)},
		&"clear_rally": {"building_ids": [3]},
		&"assign_build": {"worker_ids": [1], "building_entity_id": 3},
		&"work_field": {"worker_ids": [1], "building_entity_id": 3},
		&"move_livestock": {"sheep_ids": [9], "destination": Vector3(3.0, 0.0, 3.0)},
		&"stop_livestock": {"sheep_ids": [9]},
		&"carry_sheep": {"worker_ids": [1], "sheep_entity_id": 9},
		&"embark": {"ship_entity_id": 8, "unit_entity_id": 1},
		&"land": {"ship_entity_id": 8, "target_position": Vector3(5.0, 0.0, 5.0)},
		&"convert": {"priest_entity_id": 6, "target_entity_id": 2},
		&"hero_move": {"hero_entity_id": 4, "move_direction": Vector3(0.0, 0.0, 1.0), "delta": 0.05},
		&"hero_attack": {"hero_entity_id": 4, "target_entity_id": 2},
		&"hero_ranged_attack": {"hero_entity_id": 4, "aim_direction": Vector3(1.0, 0.0, 0.0)},
		&"hero_skill": {"ability_id": "ability.warhorse"},
		&"recall_hero": {},
		&"hero_toggle_mount": {},
		&"garrison_alarm": {},
	}


func _id_array_bad_values() -> Array:
	var too_many: Array = []
	for index: int in range(SkirmishCommandCodec.MAX_ENTITY_IDS + 1):
		too_many.append(index + 1)
	return [
		[], "bad", 5, null, {}, [0], [-1], [SkirmishCommandCodec.MAX_ID + 1],
		["1"], [1.5], [true], [NAN], [INF], [[1]], [1, null], too_many,
	]


func _int_id_bad_values() -> Array:
	return [
		0, -1, SkirmishCommandCodec.MAX_ID + 1, 2147483648, "1", 1.0, true,
		NAN, INF, -INF, null, [], {},
	]


func _text_id_bad_values() -> Array:
	return [
		"", "   ", "!!!", "bad id", "bad/id", "x\ny", "A".repeat(SkirmishCommandCodec.MAX_ID_TEXT + 1),
		42, 1.5, true, null, [], {}, &"!!!",
	]


func _vector_bad_values(limit: float) -> Array:
	return [
		Vector3(NAN, 0.0, 0.0), Vector3(0.0, INF, 0.0), Vector3(0.0, 0.0, -INF),
		Vector3(limit + 0.01, 0.0, 0.0), Vector3(0.0, -(limit + 0.01), 0.0),
		Vector3(0.0, 0.0, limit + 0.01), Vector2(1.0, 2.0), "vector", 5, null,
		[1, 2, 3],
	]


func _bad_values_for_field(key: String) -> Array:
	if key == "destination" or key == "position" or key == "target_position":
		return _vector_bad_values(SkirmishCommandCodec.MAX_COORD)
	if key == "move_direction" or key == "look_direction" or key == "aim_direction":
		return _vector_bad_values(SkirmishCommandCodec.MAX_DIRECTION)
	if INT_ID_KEYS.has(key):
		return _int_id_bad_values()
	if TEXT_ID_KEYS.has(key):
		return _text_id_bad_values()
	if ID_ARRAY_KEYS.has(key):
		return _id_array_bad_values()
	if key == "positions":
		var too_many: Array = []
		for index: int in range(SkirmishCommandCodec.MAX_POSITIONS + 1):
			too_many.append(Vector3(float(index), 0.0, 0.0))
		return [
			[], "bad", null, too_many, [Vector3(NAN, 0.0, 0.0)],
			[Vector3(0.0, INF, 0.0)], [Vector3(SkirmishCommandCodec.MAX_COORD + 1.0, 0.0, 0.0)],
			[Vector2.ONE], [null], ["x"],
		]
	if key == "delta":
		return [-0.1, 1.1, NAN, INF, -INF, "0.1", true, null, [], {}]
	return []


func _bad_optional_values(action: StringName, key: String) -> Array:
	if key == "queued" or key == "sprint":
		return [1, 0, "true", null, [], {}, NAN]
	if key == "formation":
		return ["", "   ", "bogus", "circle", 5, true, null, [], {}]
	if key == "index":
		return [-2, 32, 1.5, "0", true, NAN, INF, null, []]
	if key == "yaws":
		var too_many: Array = []
		for index: int in range(SkirmishCommandCodec.MAX_WALL_SEGMENTS + 1):
			too_many.append(0.0)
		return ["x", null, 5, too_many, [0.0, true], [NAN], [INF], [360.01], [-360.01]]
	if key == "target_id":
		return _text_id_bad_values()
	if key == "aim_distance":
		return [-1.1, 200.1, NAN, INF, -INF, "1", true, null, [], {}]
	if key == "target_position":
		return _vector_bad_values(SkirmishCommandCodec.MAX_COORD)
	if key == "look_direction" or key == "aim_direction":
		return _vector_bad_values(SkirmishCommandCodec.MAX_DIRECTION)
	if key == "hero_entity_id":
		return _int_id_bad_values()
	if key == "force":
		return [-2, 2, 0.5, "1", true, NAN, INF, null, []]
	if key == "building_ids":
		var bad: Array = _id_array_bad_values()
		bad.erase([])
		return bad
	return []


func _fuzz_values() -> Array:
	return [
		null, true, false, 0, 1, -1, 1.5, NAN, INF, -INF, "",
		"bad value!", "a".repeat(300), &"", Vector2.ONE, Vector2i.ZERO,
		Vector3.ZERO, Vector3(NAN, 0.0, 0.0), Vector3(1e30, 0.0, 0.0),
		[], [1], [0], [1, "x"], ["a"], [1.5], {}, {"x": 1},
	]


func test_allowlist_table_covers_all_39_actions_with_canonical_fixtures() -> void:
	var fields_table: Dictionary = _valid_fields()
	var actions: Array = SkirmishCommandCodec.action_names()
	assert_eq(actions.size(), 39, "exactly 39 allowlisted actions")
	assert_eq(SkirmishCommandCodec.ACTION_FIELDS.size(), 39)
	assert_eq(fields_table.size(), 39)
	var seen_actions: Dictionary = {}
	for raw_action: Variant in actions:
		var action: StringName = raw_action as StringName
		assert_false(seen_actions.has(action), "duplicate allowlist action %s" % String(action))
		seen_actions[action] = true
		assert_true(SkirmishCommandCodec.ACTION_FIELDS.has(action), "ACTION_FIELDS has %s" % String(action))
		assert_true(fields_table.has(action), "valid fixture exists for %s" % String(action))
		if not fields_table.has(action):
			continue
		var required: Array = SkirmishCommandCodec.ACTION_FIELDS[action] as Array
		var optional: Array = SkirmishCommandCodec.ACTION_OPTIONAL.get(action, []) as Array
		var allowed_keys: Dictionary = {"request_id": true, "action": true}
		for key: Variant in required:
			assert_false(allowed_keys.has(String(key)), "%s duplicate required key %s" % [String(action), String(key)])
			allowed_keys[String(key)] = true
		for key: Variant in optional:
			assert_false(allowed_keys.has(String(key)), "%s required/optional collision %s" % [String(action), String(key)])
			allowed_keys[String(key)] = true
		assert_true(allowed_keys.size() <= SkirmishCommandCodec.MAX_COMMAND_KEYS, "%s within key cap" % String(action))
		var fixture: Dictionary = fields_table[action] as Dictionary
		for key: Variant in required:
			assert_true(fixture.has(key), "%s fixture contains required %s" % [String(action), String(key)])
		for key: Variant in fixture.keys():
			assert_true(allowed_keys.has(String(key)), "%s fixture has no unknown key %s" % [String(action), String(key)])
		var request: Dictionary = _request(action, fixture)
		assert_true(SkirmishCommandCodec.sanitize(request).size() > 0, "valid %s sanitizes" % String(action))
		var safe: Dictionary = SkirmishBridgeSanitizer.sanitize_command(request)
		assert_false(safe.is_empty(), "bridge sanitizer accepts %s" % String(action))
		if safe.is_empty():
			continue
		assert_eq(SkirmishCommandCodec.sanitize(safe), safe, "%s canonical output is idempotent" % String(action))
		assert_eq(safe["action"], action)
		assert_eq(int(safe["request_id"]), 7)
		for key: Variant in required:
			assert_true(safe.has(String(key)), "%s output keeps required %s" % [String(action), String(key)])
		assert_eq(safe.size() <= SkirmishCommandCodec.MAX_COMMAND_KEYS, true)
	for raw_action: Variant in SkirmishCommandCodec.ACTION_OPTIONAL.keys():
		assert_true(SkirmishCommandCodec.ACTION_FIELDS.has(raw_action), "optional table only for known action")
	# Defaults for actions whose optional keys normalize even when omitted.
	var defaults: Array = [
		[&"move", "queued", false],
		[&"attack", "queued", false],
		[&"attack_move", "queued", false],
		[&"patrol", "queued", false], [&"cancel_queued_order", "index", -1],
		[&"cancel_production", "index", -1],
		[&"hero_move", "look_direction", Vector3.ZERO], [&"hero_move", "sprint", false],
		[&"hero_ranged_attack", "aim_distance", -1.0], [&"hero_skill", "target_position", Vector3.ZERO],
		[&"hero_skill", "aim_direction", Vector3.ZERO],
		[&"garrison_alarm", "building_ids", [] as Array[int]], [&"garrison_alarm", "force", -1],
		[&"build_wall_line", "yaws", [] as Array[float]],
	]
	for entry: Array in defaults:
		var action_name: StringName = entry[0] as StringName
		var request: Dictionary = _request(action_name, (fields_table[action_name] as Dictionary) as Dictionary)
		var safe: Dictionary = SkirmishCommandCodec.sanitize(request)
		assert_true(safe.has(String(entry[1])), "%s default %s present" % [String(action_name), String(entry[1])])
		assert_eq(safe.get(String(entry[1])), entry[2], "%s default %s value" % [String(action_name), String(entry[1])])
	# Default optional keys that are invalid if sent explicitly must be omitted
	# canonically so sanitize(sanitize(request)) stays valid (bridge + sim both
	# re-run the codec). This also keeps the wire contract strict.
	for omitted: Array in [
		[&"move", "formation"], [&"attack_move", "formation"], [&"patrol", "formation"],
		[&"upgrade_building", "target_id"], [&"hero_toggle_mount", "hero_entity_id"],
	]:
		var action_name: StringName = omitted[0] as StringName
		var safe: Dictionary = SkirmishCommandCodec.sanitize(_request(action_name, fields_table[action_name] as Dictionary))
		assert_false(safe.has(String(omitted[1])), "%s canonical omits default %s" % [String(action_name), String(omitted[1])])
		assert_eq(SkirmishCommandCodec.sanitize(safe), safe, "%s re-sanitizes its own canonical output" % String(action_name))


func test_all_39_actions_reject_missing_required_wrong_types_and_unknown_keys() -> void:
	var fields_table: Dictionary = _valid_fields()
	for raw_action: Variant in SkirmishCommandCodec.action_names():
		var action: StringName = raw_action as StringName
		var fixture: Dictionary = fields_table[action] as Dictionary
		var base: Dictionary = _request(action, fixture)
		var required: Array = SkirmishCommandCodec.ACTION_FIELDS[action] as Array
		for key: Variant in required:
			var key_name: String = String(key)
			var missing: Dictionary = base.duplicate(true)
			missing.erase(key_name)
			assert_true(SkirmishCommandCodec.sanitize(missing).is_empty(), "%s rejects missing %s" % [String(action), key_name])
			var bad_values: Array = _bad_values_for_field(key_name)
			assert_true(not bad_values.is_empty(), "bad-value matrix classified field %s" % key_name)
			for bad_value: Variant in bad_values:
				var mutated: Dictionary = base.duplicate(true)
				mutated[key_name] = bad_value
				assert_true(
					SkirmishCommandCodec.sanitize(mutated).is_empty(),
					"%s rejects %s=%s" % [String(action), key_name, str(bad_value)]
				)
		for optional: Variant in SkirmishCommandCodec.ACTION_OPTIONAL.get(action, []) as Array:
			var opt_key: String = String(optional)
			var bad_optional: Array = _bad_optional_values(action, opt_key)
			assert_true(not bad_optional.is_empty(), "%s optional %s classified" % [String(action), opt_key])
			for bad_value: Variant in bad_optional:
				var mutated: Dictionary = base.duplicate(true)
				mutated[opt_key] = bad_value
				assert_true(
					SkirmishCommandCodec.sanitize(mutated).is_empty(),
					"%s rejects optional %s=%s" % [String(action), opt_key, str(bad_value)]
				)
		for forged_key: String in ["player_id", "slot", "owner", "owner_player_id", "outcome", "bogus"]:
			var forged: Dictionary = base.duplicate(true)
			forged[forged_key] = 1
			assert_true(SkirmishCommandCodec.sanitize(forged).is_empty(), "%s rejects forged key %s" % [String(action), forged_key])
		var many: Dictionary = base.duplicate(true)
		for index: int in range(SkirmishCommandCodec.MAX_COMMAND_KEYS + 1):
			many["extra_%d" % index] = index
		assert_true(SkirmishCommandCodec.sanitize(many).is_empty(), "%s rejects >MAX_COMMAND_KEYS" % String(action))
		var int_key: Dictionary = base.duplicate(true)
		int_key[1] = "x"
		assert_true(SkirmishCommandCodec.sanitize(int_key).is_empty(), "%s rejects non-string key" % String(action))


func test_global_request_id_action_encoding_and_key_count_negative_matrix() -> void:
	var fields_table: Dictionary = _valid_fields()
	var stop_base: Dictionary = _request(&"stop", fields_table[&"stop"] as Dictionary)
	# Empty / missing / malformed request_id.
	for bad_id: Variant in [
		0, -1, SkirmishCommandCodec.MAX_ID + 1, 2147483648, 1.0, "1", true,
		NAN, INF, -INF, null, [], {},
	]:
		var mutated: Dictionary = stop_base.duplicate(true)
		mutated["request_id"] = bad_id
		assert_true(SkirmishCommandCodec.sanitize(mutated).is_empty(), "request_id %s rejected" % str(bad_id))
	var missing_id: Dictionary = stop_base.duplicate(true)
	missing_id.erase("request_id")
	assert_true(SkirmishCommandCodec.sanitize(missing_id).is_empty())
	for boundary_id: int in [1, SkirmishCommandCodec.MAX_ID]:
		var boundary: Dictionary = stop_base.duplicate(true)
		boundary["request_id"] = boundary_id
		var safe: Dictionary = SkirmishCommandCodec.sanitize(boundary)
		assert_false(safe.is_empty(), "request_id boundary %d accepted" % boundary_id)
		assert_eq(int(safe.get("request_id", 0)), boundary_id)
	# Action encoding/wrong types/unknown/overlong/control.
	for bad_action: Variant in [
		"", "   ", "unknown_action", "nuke", 5, true, null, [], {},
		"a".repeat(33), "mo\nve", "move\u0001",
	]:
		var mutated: Dictionary = stop_base.duplicate(true)
		mutated["action"] = bad_action
		assert_true(SkirmishCommandCodec.sanitize(mutated).is_empty(), "action %s rejected" % str(bad_action))
	var missing_action: Dictionary = stop_base.duplicate(true)
	missing_action.erase("action")
	assert_true(SkirmishCommandCodec.sanitize(missing_action).is_empty())
	assert_true(SkirmishCommandCodec.sanitize({}).is_empty())
	var legacy_action_name: Dictionary = stop_base.duplicate(true)
	legacy_action_name["action"] = "  STOP  "
	var canonical_stop: Dictionary = SkirmishCommandCodec.sanitize(legacy_action_name)
	assert_false(canonical_stop.is_empty(), "action text trimmed/lowercased")
	assert_eq(canonical_stop.get("action"), &"stop")
	var name_action: Dictionary = stop_base.duplicate(true)
	name_action["action"] = &"stop"
	assert_eq(SkirmishCommandCodec.sanitize(name_action), canonical_stop, "String/StringName action canonicalize equally")
	# All 39 actions accept request_id/action as StringName and reject empty raw.
	for raw_action: Variant in SkirmishCommandCodec.action_names():
		var action: StringName = raw_action as StringName
		var request: Dictionary = _request(action, fields_table[action] as Dictionary)
		request["action"] = String(action)
		assert_false(SkirmishCommandCodec.sanitize(request).is_empty(), "%s accepts string action" % String(action))
		var with_extra: Dictionary = request.duplicate(true)
		with_extra["unexpected"] = 1
		assert_true(SkirmishCommandCodec.sanitize(with_extra).is_empty(), "%s rejects unexpected" % String(action))


func test_valid_boundaries_normalization_and_duplicate_id_semantics() -> void:
	var fields_table: Dictionary = _valid_fields()
	# Id array boundaries: 1 and 64 accepted; duplicate ids preserved (world dedupes).
	var too_many: Array = []
	for index: int in range(SkirmishCommandCodec.MAX_ENTITY_IDS):
		too_many.append(SkirmishCommandCodec.MAX_ID - index)
	for raw_action: Variant in [&"move", &"stop", &"attack", &"attack_move", &"patrol", &"cancel_queued_order", &"clear_order_queue", &"gather", &"build", &"build_wall_line", &"repair", &"set_rally", &"clear_rally", &"assign_build", &"work_field", &"move_livestock", &"stop_livestock", &"carry_sheep"]:
		var action: StringName = raw_action as StringName
		var fixture: Dictionary = fields_table[action] as Dictionary
		var id_key: String = ""
		for candidate: String in ID_ARRAY_KEYS:
			if fixture.has(candidate):
				id_key = candidate
				break
		assert_false(id_key.is_empty(), "%s fixture has id array" % String(action))
		var at_max: Dictionary = (_request(action, fixture) as Dictionary).duplicate(true)
		at_max[id_key] = too_many
		assert_false(SkirmishCommandCodec.sanitize(at_max).is_empty(), "%s accepts 64 ids" % String(action))
		var over_max: Dictionary = at_max.duplicate(true)
		over_max[id_key] = too_many + [99]
		assert_true(SkirmishCommandCodec.sanitize(over_max).is_empty(), "%s rejects 65 ids" % String(action))
	var duplicate_stop: Dictionary = _request(&"stop", {"entity_ids": [5, 5, 6]})
	var duplicate_safe: Dictionary = SkirmishCommandCodec.sanitize(duplicate_stop)
	assert_false(duplicate_safe.is_empty(), "duplicate entity ids stay accepted (world dedupes)")
	assert_eq(duplicate_safe.get("entity_ids"), [5, 5, 6] as Array[int], "duplicate ids preserved canonically")
	assert_eq(SkirmishCommandCodec.sanitize(duplicate_safe), duplicate_safe)
	var duplicate_garrison: Dictionary = _request(&"garrison_alarm", {"building_ids": [5, 6, 5], "force": 1})
	var garrison_safe: Dictionary = SkirmishCommandCodec.sanitize(duplicate_garrison)
	assert_false(garrison_safe.is_empty(), "garrison duplicates preserved")
	assert_eq(garrison_safe.get("building_ids"), [5, 6, 5] as Array[int])
	var empty_garrison: Dictionary = SkirmishCommandCodec.sanitize(_request(&"garrison_alarm", {"building_ids": []}))
	assert_false(empty_garrison.is_empty(), "explicit empty garrison building_ids accepted")
	assert_eq(empty_garrison.get("building_ids"), [] as Array[int])
	# Scalar id boundaries and text id normalization/length boundaries.
	var int_actions: Array = [
		[&"attack", "target_entity_id"], [&"gather", "node_entity_id"],
		[&"train", "building_entity_id"], [&"cancel_production", "building_entity_id"],
		[&"specialize_worker", "worker_entity_id"], [&"embark", "ship_entity_id"],
	]
	for entry: Array in int_actions:
		var action_name: StringName = entry[0] as StringName
		var id_key: String = String(entry[1])
		var fixture: Dictionary = (fields_table[action_name] as Dictionary).duplicate(true)
		for boundary_id: int in [1, SkirmishCommandCodec.MAX_ID]:
			fixture[id_key] = boundary_id
			var safe: Dictionary = SkirmishCommandCodec.sanitize(_request(action_name, fixture))
			assert_false(safe.is_empty(), "%s %s boundary %d accepted" % [String(action_name), id_key, boundary_id])
			assert_eq(int(safe.get(id_key, 0)), boundary_id)
	for entry: Array in [
		[&"build", "building_id", "BUILDING.CAMPFIRE", &"building.campfire"],
		[&"train", "unit_id", " Unit.Worker ", &"unit.worker"],
		[&"research", "tech_id", &"TECH.AGRICULTURE", &"tech.agriculture"],
		[&"specialize_worker", "specialization_id", "Spec.Miner", &"spec.miner"],
		[&"hero_skill", "ability_id", "ABILITY.WARHORSE", &"ability.warhorse"],
	]:
		var action_name: StringName = entry[0] as StringName
		var text_key: String = String(entry[1])
		var fixture: Dictionary = (fields_table[action_name] as Dictionary).duplicate(true)
		fixture[text_key] = entry[2]
		var safe: Dictionary = SkirmishCommandCodec.sanitize(_request(action_name, fixture))
		assert_false(safe.is_empty(), "%s normalizes text id" % String(action_name))
		assert_eq(safe.get(text_key), entry[3], "%s canonical lowercase id" % String(action_name))
		fixture[text_key] = "a".repeat(SkirmishCommandCodec.MAX_ID_TEXT)
		assert_false(SkirmishCommandCodec.sanitize(_request(action_name, fixture)).is_empty(), "%s accepts 64-char id" % String(action_name))
	# Vector boundaries: MAX_COORD for positions, MAX_DIRECTION for hero inputs.
	for entry: Array in [
		[&"move", "destination", SkirmishCommandCodec.MAX_COORD],
		[&"build", "position", SkirmishCommandCodec.MAX_COORD],
		[&"land", "target_position", SkirmishCommandCodec.MAX_COORD],
	]:
		var action_name: StringName = entry[0] as StringName
		var vector_key: String = String(entry[1])
		var limit_value: float = float(entry[2])
		var fixture: Dictionary = (fields_table[action_name] as Dictionary).duplicate(true)
		fixture[vector_key] = Vector3(limit_value, -limit_value, limit_value)
		assert_false(SkirmishCommandCodec.sanitize(_request(action_name, fixture)).is_empty(), "%s accepts max coordinate" % String(action_name))
	for entry: Array in [
		[&"hero_move", "move_direction"], [&"hero_ranged_attack", "aim_direction"],
	]:
		var action_name: StringName = entry[0] as StringName
		var vector_key: String = String(entry[1])
		var fixture: Dictionary = (fields_table[action_name] as Dictionary).duplicate(true)
		fixture[vector_key] = Vector3(SkirmishCommandCodec.MAX_DIRECTION, 0.0, 0.0)
		assert_false(SkirmishCommandCodec.sanitize(_request(action_name, fixture)).is_empty(), "%s accepts max direction" % String(action_name))
		fixture[vector_key] = Vector3(SkirmishCommandCodec.MAX_DIRECTION + 0.01, 0.0, 0.0)
		assert_true(SkirmishCommandCodec.sanitize(_request(action_name, fixture)).is_empty(), "%s rejects over max direction" % String(action_name))
	# Optional boundaries/defaults.
	for index_value: int in range(-1, 32):
		for raw_action: Variant in [&"cancel_queued_order", &"cancel_production"]:
			var action_name: StringName = raw_action as StringName
			var fixture: Dictionary = (fields_table[action_name] as Dictionary).duplicate(true)
			fixture["index"] = index_value
			var safe: Dictionary = SkirmishCommandCodec.sanitize(_request(action_name, fixture))
			assert_false(safe.is_empty(), "%s index %d accepted" % [String(action_name), index_value])
			assert_eq(int(safe.get("index", 99)), index_value)
	for formation: StringName in FormationRules.VALID_FORMATIONS:
		for raw_action: Variant in [&"move", &"attack_move", &"patrol"]:
			var action_name: StringName = raw_action as StringName
			var fixture: Dictionary = (fields_table[action_name] as Dictionary).duplicate(true)
			fixture["formation"] = String(formation).to_upper()
			fixture["queued"] = true
			var safe: Dictionary = SkirmishCommandCodec.sanitize(_request(action_name, fixture))
			assert_false(safe.is_empty(), "%s formation %s accepted" % [String(action_name), String(formation)])
			assert_eq(safe.get("formation"), formation)
			assert_true(bool(safe.get("queued", false)))
	for raw_action: Variant in [&"move", &"attack", &"attack_move", &"patrol"]:
		var action_name: StringName = raw_action as StringName
		for queued_value: bool in [false, true]:
			var fixture: Dictionary = (fields_table[action_name] as Dictionary).duplicate(true)
			fixture["queued"] = queued_value
			assert_true(bool(SkirmishCommandCodec.sanitize(_request(action_name, fixture)).get("queued", not queued_value)) == queued_value)
	# Wall yaws/positions bounds, hero move/skill bounds, garrison force/ids, mount id.
	var wall_fields: Dictionary = (fields_table[&"build_wall_line"] as Dictionary).duplicate(true)
	var positions: Array = []
	for index: int in range(SkirmishCommandCodec.MAX_POSITIONS):
		positions.append(Vector3(float(index), 0.0, 0.0))
	wall_fields["positions"] = positions
	wall_fields["yaws"] = []
	for index: int in range(SkirmishCommandCodec.MAX_WALL_SEGMENTS):
		wall_fields["yaws"].append(-360.0 if index % 2 == 0 else 360.0)
	assert_false(SkirmishCommandCodec.sanitize(_request(&"build_wall_line", wall_fields)).is_empty(), "wall max positions/yaws accepted")
	wall_fields["yaws"].append(0.0)
	assert_true(SkirmishCommandCodec.sanitize(_request(&"build_wall_line", wall_fields)).is_empty(), "65 yaws rejected")
	var upgrade: Dictionary = (fields_table[&"upgrade_building"] as Dictionary).duplicate(true)
	upgrade["target_id"] = "Building.Guard_Tower"
	var upgrade_safe: Dictionary = SkirmishCommandCodec.sanitize(_request(&"upgrade_building", upgrade))
	assert_false(upgrade_safe.is_empty())
	assert_eq(upgrade_safe.get("target_id"), &"building.guard_tower")
	for delta_value: Variant in [0, 0.0, 1, 1.0, 0.5]:
		var fields: Dictionary = (fields_table[&"hero_move"] as Dictionary).duplicate(true)
		fields["delta"] = delta_value
		fields["look_direction"] = Vector3(-4.0, 0.0, 4.0)
		fields["sprint"] = true
		var safe: Dictionary = SkirmishCommandCodec.sanitize(_request(&"hero_move", fields))
		assert_false(safe.is_empty(), "hero_move delta %s accepted" % str(delta_value))
		assert_true(bool(safe.get("sprint", false)))
	for distance: float in [-1.0, 0.0, 200.0]:
		var fields: Dictionary = (fields_table[&"hero_ranged_attack"] as Dictionary).duplicate(true)
		fields["aim_distance"] = distance
		var safe: Dictionary = SkirmishCommandCodec.sanitize(_request(&"hero_ranged_attack", fields))
		assert_false(safe.is_empty(), "aim_distance %s accepted" % str(distance))
		assert_almost_eq(float(safe.get("aim_distance", -999.0)), distance)
	for force_value: int in [-1, 0, 1]:
		var fields: Dictionary = {"building_ids": [1, 2], "force": force_value}
		var safe: Dictionary = SkirmishCommandCodec.sanitize(_request(&"garrison_alarm", fields))
		assert_false(safe.is_empty(), "garrison force %d accepted" % force_value)
		assert_eq(int(safe.get("force", 99)), force_value)
	var mount: Dictionary = SkirmishCommandCodec.sanitize(_request(&"hero_toggle_mount", {"hero_entity_id": 4}))
	assert_eq(int(mount.get("hero_entity_id", 0)), 4)
	var mount_default: Dictionary = SkirmishCommandCodec.sanitize(_request(&"hero_toggle_mount", {}))
	assert_false(mount_default.has("hero_entity_id"), "default mount hero id omitted")
	assert_eq(SkirmishCommandCodec.sanitize(mount_default), mount_default)
	var skill_fields: Dictionary = (fields_table[&"hero_skill"] as Dictionary).duplicate(true)
	skill_fields["target_position"] = Vector3(1.0, 2.0, 3.0)
	skill_fields["aim_direction"] = Vector3(0.0, 0.0, 4.0)
	var skill_safe: Dictionary = SkirmishCommandCodec.sanitize(_request(&"hero_skill", skill_fields))
	assert_false(skill_safe.is_empty())
	assert_eq(skill_safe.get("target_position"), Vector3(1.0, 2.0, 3.0))
	assert_eq(skill_safe.get("aim_direction"), Vector3(0.0, 0.0, 4.0))


func test_random_mutation_fuzz_matrix_never_crashes_and_stays_canonical() -> void:
	var fields_table: Dictionary = _valid_fields()
	var actions: Array = SkirmishCommandCodec.action_names()
	var values: Array = _fuzz_values()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261228
	for iteration: int in range(2500):
		var action: StringName = actions[rng.randi_range(0, actions.size() - 1)] as StringName
		var required: Array = SkirmishCommandCodec.ACTION_FIELDS[action] as Array
		var optional: Array = SkirmishCommandCodec.ACTION_OPTIONAL.get(action, []) as Array
		var keys: Array = []
		keys.append_array(required)
		keys.append_array(optional)
		var request: Dictionary = _request(action, fields_table[action] as Dictionary)
		var mode: int = rng.randi_range(0, 4)
		if mode == 0 and not required.is_empty():
			request.erase(String(required[rng.randi_range(0, required.size() - 1)]))
		elif mode == 1 and not keys.is_empty():
			request[String(keys[rng.randi_range(0, keys.size() - 1)])] = values[rng.randi_range(0, values.size() - 1)]
		elif mode == 2:
			request["request_id"] = values[rng.randi_range(0, values.size() - 1)]
		elif mode == 3:
			request["action"] = values[rng.randi_range(0, values.size() - 1)]
		else:
			request[String(["player_id", "slot", "owner", "bogus"][rng.randi_range(0, 3)])] = values[rng.randi_range(0, values.size() - 1)]
		var safe: Dictionary = SkirmishCommandCodec.sanitize(request)
		assert_true(safe.has("request_id") or safe.is_empty(), "fuzz result structured")
		if safe.is_empty():
			continue
		var next: Dictionary = SkirmishCommandCodec.sanitize(safe)
		assert_eq(next, safe, "fuzz result canonical iteration %d" % iteration)
		assert_eq(safe.get("action"), action)
		assert_eq(SkirmishCommandCodec.sanitize(safe), safe)
		for key: Variant in required:
			assert_true(safe.has(String(key)), "canonical output has required %s" % String(key))
		for key: Variant in safe.keys():
			assert_true(String(key) == "request_id" or String(key) == "action" or required.has(key) or optional.has(key), "canonical output has no extra key")
		assert_greater(float(int(safe["request_id"])), 0.0)
		assert_less_equal(float(int(safe["request_id"])), float(SkirmishCommandCodec.MAX_ID))


