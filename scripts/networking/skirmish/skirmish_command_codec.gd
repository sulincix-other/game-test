class_name SkirmishCommandCodec
extends RefCounted
## Shared strict schema for skirmish command intents (client -> bridge ->
## simulation). One allowlist defines every network action and its normalized
## payload; unknown keys, forged identity fields (player_id/slot/owner),
## non-finite vectors, oversized id arrays and bad ids are rejected with `{}`.
## Gameplay validation (ownership, cost, range, cooldown) stays in SkirmishWorld.

const MAX_ENTITY_IDS: int = 64
const MAX_ID_TEXT: int = 64
const MAX_COORD: float = 1024.0
const MAX_ID: int = 2147483647
const MAX_WALL_SEGMENTS: int = 64
const MAX_POSITIONS: int = 64
const MAX_DIRECTION: float = 4.0
## Yaw values are validated as finite numbers within +/-360 (radians or degrees).
const MAX_YAW_ABS: float = 360.0
## Required keys per action (request_id + action are always required).
const ACTION_FIELDS: Dictionary = {
	&"move": ["entity_ids", "destination"],
	&"stop": ["entity_ids"],
	&"attack": ["unit_ids", "target_entity_id"],
	&"attack_move": ["unit_ids", "destination"],
	&"patrol": ["unit_ids", "destination"],
	&"cancel_queued_order": ["unit_ids"],
	&"clear_order_queue": ["unit_ids"],
	&"gather": ["worker_ids", "node_entity_id"],
	&"build": ["worker_ids", "building_id", "position"],
	&"build_wall_line": ["worker_ids", "building_id", "positions"],
	&"train": ["building_entity_id", "unit_id"],
	&"research": ["tech_id"],
	&"advance_age": [],
	&"upgrade_building": ["building_entity_id"],
	&"cancel_construction": ["building_entity_id"],
	&"cancel_production": ["building_entity_id"],
	&"cancel_research": ["tech_id"],
	&"cancel_upgrade": ["building_entity_id"],
	&"repair": ["worker_ids", "building_entity_id"],
	&"demolish": ["worker_ids", "building_entity_id"],
	&"plant_sapling": ["worker_ids", "position"],
	&"specialize_worker": ["worker_entity_id", "specialization_id"],
	&"drill_worker": ["worker_entity_id", "building_entity_id", "unit_id"],
	&"set_rally": ["building_ids", "position"],
	&"clear_rally": ["building_ids"],
	&"assign_build": ["worker_ids", "building_entity_id"],
	&"work_field": ["worker_ids", "building_entity_id"],
	&"move_livestock": ["sheep_ids", "destination"],
	&"stop_livestock": ["sheep_ids"],
	&"carry_sheep": ["worker_ids", "sheep_entity_id"],
	&"embark": ["ship_entity_id", "unit_entity_id"],
	&"land": ["ship_entity_id", "target_position"],
	&"convert": ["priest_entity_id", "target_entity_id"],
	&"hero_move": ["hero_entity_id", "move_direction", "delta"],
	&"hero_attack": ["hero_entity_id", "target_entity_id"],
	&"hero_ranged_attack": ["hero_entity_id", "aim_direction"],
	&"hero_skill": ["ability_id"],
	&"recall_hero": [],
	&"hero_toggle_mount": [],
	&"garrison_alarm": [],
}
## Optional keys accepted in addition to the required ones per action.
const ACTION_OPTIONAL: Dictionary = {
	&"move": ["formation", "queued"],
	&"attack": ["queued"],
	&"attack_move": ["formation", "queued"],
	&"patrol": ["formation", "queued"],
	&"cancel_queued_order": ["index"],
	&"build": ["yaw"],
	&"build_wall_line": ["yaws"],
	&"upgrade_building": ["target_id"],
	&"cancel_production": ["index"],
	&"hero_move": ["look_direction", "sprint"],
	&"hero_ranged_attack": ["aim_distance"],
	&"hero_skill": ["target_position", "aim_direction"],
	&"hero_toggle_mount": ["hero_entity_id"],
	&"garrison_alarm": ["building_ids", "force"],
}
const MAX_COMMAND_KEYS: int = 8


static func action_names() -> Array:
	return ACTION_FIELDS.keys()


## Builds a normalized copy of one command intent or `{}` when invalid.
static func sanitize(raw: Dictionary) -> Dictionary:
	if raw.is_empty() or raw.size() > MAX_COMMAND_KEYS:
		return {}
	var fields: Dictionary = {}
	for raw_key: Variant in raw.keys():
		if not (raw_key is String or raw_key is StringName):
			return {}
		var key: String = String(raw_key)
		if fields.has(key):
			return {}
		fields[key] = raw[raw_key]
	var request_id: int = _int_in_range(fields.get("request_id", null), 1, MAX_ID)
	if request_id <= 0:
		return {}
	var action_text: String = _read_text(fields.get("action", null), 32).to_lower()
	if action_text.is_empty() or not ACTION_FIELDS.has(action_text):
		return {}
	var action: StringName = StringName(action_text)
	var expected: Array = ACTION_FIELDS[action] as Array
	var optional: Array = ACTION_OPTIONAL.get(action, []) as Array
	var allowed: Array = ["request_id", "action"]
	allowed.append_array(expected)
	allowed.append_array(optional)
	for key: String in fields.keys():
		if not allowed.has(key):
			return {}
	for key: String in expected:
		if not fields.has(key):
			return {}
	var out: Dictionary = {"request_id": request_id, "action": action}
	if not _fill_fields(action, fields, out):
		return {}
	return out


static func _fill_fields(action: StringName, fields: Dictionary, out: Dictionary) -> bool:
	match action:
		&"move":
			return _fill_group_move(fields, out, "entity_ids")
		&"stop":
			return _put_ids(fields, out, "entity_ids")
		&"attack":
			return (
				_put_ids(fields, out, "unit_ids") and _put_id(fields, out, "target_entity_id")
				and _put_queued(fields, out)
			)
		&"attack_move", &"patrol":
			return _fill_group_move(fields, out, "unit_ids")
		&"cancel_queued_order":
			if not _put_ids(fields, out, "unit_ids"):
				return false
			var queue_index: int = -1
			if fields.has("index"):
				if typeof(fields["index"]) != TYPE_INT:
					return false
				queue_index = int(fields["index"])
				if queue_index < -1 or queue_index > 31:
					return false
			out["index"] = queue_index
			return true
		&"clear_order_queue":
			return _put_ids(fields, out, "unit_ids")
		&"gather":
			return _put_ids(fields, out, "worker_ids") and _put_id(fields, out, "node_entity_id")
		&"build":
			return (
				_put_ids(fields, out, "worker_ids") and _put_text_id(fields, out, "building_id")
				and _put_vector(fields, out, "position", MAX_COORD)
				and _put_optional_yaw(fields, out, "yaw")
			)
		&"build_wall_line":
			return _fill_wall_line(fields, out)
		&"train":
			return _put_id(fields, out, "building_entity_id") and _put_text_id(fields, out, "unit_id")
		&"research":
			return _put_text_id(fields, out, "tech_id")
		&"advance_age", &"recall_hero":
			return true
		&"upgrade_building":
			if not _put_id(fields, out, "building_entity_id"):
				return false
			if fields.has("target_id"):
				var target: StringName = _clean_id(fields["target_id"])
				if String(target).is_empty():
					return false
				out["target_id"] = target
			return true
		&"cancel_construction", &"cancel_upgrade":
			return _put_id(fields, out, "building_entity_id")
		&"cancel_production":
			if not _put_id(fields, out, "building_entity_id"):
				return false
			var queue_index: int = -1
			if fields.has("index"):
				if typeof(fields["index"]) != TYPE_INT:
					return false
				queue_index = int(fields["index"])
				if queue_index < -1 or queue_index > 31:
					return false
			out["index"] = queue_index
			return true
		&"cancel_research":
			return _put_text_id(fields, out, "tech_id")
		&"repair", &"demolish":
			return _put_ids(fields, out, "worker_ids") and _put_id(fields, out, "building_entity_id")
		&"plant_sapling":
			return _put_ids(fields, out, "worker_ids") and _put_vector(fields, out, "position", MAX_COORD)
		&"specialize_worker":
			return _put_id(fields, out, "worker_entity_id") and _put_text_id(fields, out, "specialization_id")
		&"drill_worker":
			return (
				_put_id(fields, out, "worker_entity_id") and _put_id(fields, out, "building_entity_id")
				and _put_text_id(fields, out, "unit_id")
			)
		&"set_rally":
			return _put_ids(fields, out, "building_ids") and _put_vector(fields, out, "position", MAX_COORD)
		&"clear_rally":
			return _put_ids(fields, out, "building_ids")
		&"assign_build", &"work_field":
			return _put_ids(fields, out, "worker_ids") and _put_id(fields, out, "building_entity_id")
		&"move_livestock":
			return _put_ids(fields, out, "sheep_ids") and _put_vector(fields, out, "destination", MAX_COORD)
		&"stop_livestock":
			return _put_ids(fields, out, "sheep_ids")
		&"carry_sheep":
			return _put_ids(fields, out, "worker_ids") and _put_id(fields, out, "sheep_entity_id")
		&"embark":
			return _put_id(fields, out, "ship_entity_id") and _put_id(fields, out, "unit_entity_id")
		&"land":
			return _put_id(fields, out, "ship_entity_id") and _put_vector(fields, out, "target_position", MAX_COORD)
		&"convert":
			return _put_id(fields, out, "priest_entity_id") and _put_id(fields, out, "target_entity_id")
		&"hero_move":
			return _fill_hero_move(fields, out)
		&"hero_attack":
			return _put_id(fields, out, "hero_entity_id") and _put_id(fields, out, "target_entity_id")
		&"hero_ranged_attack":
			return _fill_hero_ranged(fields, out)
		&"hero_skill":
			return _fill_hero_skill(fields, out)
		&"hero_toggle_mount":
			return _fill_hero_mount(fields, out)
		&"garrison_alarm":
			return _fill_garrison_alarm(fields, out)
	return false


## Shared sanitizer for move / attack_move / patrol: id list + finite bounded
## destination + optional known formation enum + optional Shift-queue flag.
static func _fill_group_move(fields: Dictionary, out: Dictionary, ids_key: String) -> bool:
	if not _put_ids(fields, out, ids_key) or not _put_vector(fields, out, "destination", MAX_COORD):
		return false
	var formation: StringName = &""
	if fields.has("formation"):
		if not (fields["formation"] is String or fields["formation"] is StringName):
			return false
		var formation_text: String = String(fields["formation"]).strip_edges().to_lower()
		# Explicit empty/whitespace formation is malformed; callers omit the
		# optional key to request the world/default preference.
		if formation_text.is_empty():
			return false
		var parsed: StringName = StringName(formation_text)
		if not FormationRules.is_valid(parsed):
			return false
		formation = parsed
	if not formation.is_empty():
		out["formation"] = formation
	return _put_queued(fields, out)


static func _put_queued(fields: Dictionary, out: Dictionary) -> bool:
	var queued: bool = false
	if fields.has("queued"):
		if typeof(fields["queued"]) != TYPE_BOOL:
			return false
		queued = bool(fields["queued"])
	out["queued"] = queued
	return true


static func _fill_garrison_alarm(fields: Dictionary, out: Dictionary) -> bool:
	var ids: Array[int] = []
	if fields.has("building_ids"):
		var raw: Variant = fields["building_ids"]
		if not (raw is Array):
			return false
		var source: Array = raw as Array
		if source.size() > MAX_ENTITY_IDS:
			return false
		for item: Variant in source:
			var entity_id: int = _int_in_range(item, 1, MAX_ID)
			if entity_id <= 0:
				return false
			ids.append(entity_id)
	out["building_ids"] = ids
	var force: int = -1
	if fields.has("force"):
		if typeof(fields["force"]) != TYPE_INT:
			return false
		force = int(fields["force"])
		if force < -1 or force > 1:
			return false
	out["force"] = force
	return true


static func _fill_wall_line(fields: Dictionary, out: Dictionary) -> bool:
	if not _put_ids(fields, out, "worker_ids") or not _put_text_id(fields, out, "building_id"):
		return false
	var raw_positions: Variant = fields.get("positions", null)
	if not (raw_positions is Array):
		return false
	var positions: Array = raw_positions as Array
	if positions.is_empty() or positions.size() > MAX_WALL_SEGMENTS:
		return false
	var safe_positions: Array[Vector3] = []
	for item: Variant in positions:
		var point: Variant = _vector(item, MAX_COORD)
		if point == null:
			return false
		safe_positions.append(point as Vector3)
	out["positions"] = safe_positions
	var yaws: Array[float] = []
	if fields.has("yaws"):
		if not (fields["yaws"] is Array):
			return false
		var raw_yaws: Array = fields["yaws"] as Array
		if raw_yaws.size() > MAX_WALL_SEGMENTS:
			return false
		for item: Variant in raw_yaws:
			var yaw: Variant = _valid_yaw(item)
			if yaw == null:
				return false
			yaws.append(yaw as float)
	out["yaws"] = yaws
	return true


## Optional build yaw: omitted defaults to 0.0; malformed/non-finite/out-of-range
## values reject the whole command.
static func _put_optional_yaw(fields: Dictionary, out: Dictionary, key: String) -> bool:
	var yaw: float = 0.0
	if fields.has(key):
		var parsed: Variant = _valid_yaw(fields[key])
		if parsed == null:
			return false
		yaw = parsed as float
	out[key] = yaw
	return true


static func _valid_yaw(raw: Variant) -> Variant:
	if typeof(raw) != TYPE_FLOAT and typeof(raw) != TYPE_INT:
		return null
	var yaw: float = float(raw)
	if not is_finite(yaw) or absf(yaw) > MAX_YAW_ABS:
		return null
	return yaw


static func _fill_hero_move(fields: Dictionary, out: Dictionary) -> bool:
	if not _put_id(fields, out, "hero_entity_id"):
		return false
	if not _put_vector(fields, out, "move_direction", MAX_DIRECTION):
		return false
	var raw_delta: Variant = fields.get("delta", null)
	if typeof(raw_delta) != TYPE_FLOAT and typeof(raw_delta) != TYPE_INT:
		return false
	var delta: float = float(raw_delta)
	if not is_finite(delta) or delta < 0.0 or delta > 1.0:
		return false
	out["delta"] = delta
	var look := Vector3.ZERO
	if fields.has("look_direction"):
		var look_value: Variant = _vector(fields["look_direction"], MAX_DIRECTION)
		if look_value == null:
			return false
		look = look_value as Vector3
	out["look_direction"] = look
	var sprint: bool = false
	if fields.has("sprint"):
		if typeof(fields["sprint"]) != TYPE_BOOL:
			return false
		sprint = bool(fields["sprint"])
	out["sprint"] = sprint
	return true


static func _fill_hero_ranged(fields: Dictionary, out: Dictionary) -> bool:
	if not _put_id(fields, out, "hero_entity_id"):
		return false
	if not _put_vector(fields, out, "aim_direction", MAX_DIRECTION):
		return false
	var distance: float = -1.0
	if fields.has("aim_distance"):
		var raw: Variant = fields["aim_distance"]
		if typeof(raw) != TYPE_FLOAT and typeof(raw) != TYPE_INT:
			return false
		distance = float(raw)
		if not is_finite(distance) or distance < -1.0 or distance > 200.0:
			return false
	out["aim_distance"] = distance
	return true


static func _fill_hero_skill(fields: Dictionary, out: Dictionary) -> bool:
	if not _put_text_id(fields, out, "ability_id"):
		return false
	var target := Vector3.ZERO
	if fields.has("target_position"):
		var value: Variant = _vector(fields["target_position"], MAX_COORD)
		if value == null:
			return false
		target = value as Vector3
	out["target_position"] = target
	var aim := Vector3.ZERO
	if fields.has("aim_direction"):
		var aim_value: Variant = _vector(fields["aim_direction"], MAX_DIRECTION)
		if aim_value == null:
			return false
		aim = aim_value as Vector3
	out["aim_direction"] = aim
	return true


static func _fill_hero_mount(fields: Dictionary, out: Dictionary) -> bool:
	if fields.has("hero_entity_id"):
		var hero_id: int = _int_in_range(fields["hero_entity_id"], 1, MAX_ID)
		if hero_id <= 0:
			return false
		out["hero_entity_id"] = hero_id
	return true


static func _put_ids(fields: Dictionary, out: Dictionary, key: String) -> bool:
	var ids: Variant = _ids_array(fields.get(key, null))
	if ids == null:
		return false
	out[key] = ids
	return true


static func _put_id(fields: Dictionary, out: Dictionary, key: String) -> bool:
	var value: int = _int_in_range(fields.get(key, null), 1, MAX_ID)
	if value <= 0:
		return false
	out[key] = value
	return true


static func _put_text_id(fields: Dictionary, out: Dictionary, key: String) -> bool:
	var value: StringName = _clean_id(fields.get(key, null))
	if String(value).is_empty():
		return false
	out[key] = value
	return true


static func _put_vector(fields: Dictionary, out: Dictionary, key: String, limit: float) -> bool:
	var value: Variant = _vector(fields.get(key, null), limit)
	if value == null:
		return false
	out[key] = value as Vector3
	return true


static func _ids_array(raw: Variant) -> Variant:
	if not (raw is Array):
		return null
	var source: Array = raw as Array
	if source.is_empty() or source.size() > MAX_ENTITY_IDS:
		return null
	var ids: Array[int] = []
	for item: Variant in source:
		var entity_id: int = _int_in_range(item, 1, MAX_ID)
		if entity_id <= 0:
			return null
		ids.append(entity_id)
	return ids


static func _vector(raw: Variant, limit: float) -> Variant:
	if not (raw is Vector3):
		return null
	var value: Vector3 = raw as Vector3
	if not value.is_finite():
		return null
	if absf(value.x) > limit or absf(value.y) > limit or absf(value.z) > limit:
		return null
	return value


static func _read_text(raw: Variant, max_length: int) -> String:
	if not (raw is String or raw is StringName):
		return ""
	var text: String = String(raw).strip_edges()
	if text.is_empty() or text.length() > max_length:
		return ""
	for index: int in range(text.length()):
		var code: int = text.unicode_at(index)
		if code < 32 or code == 127:
			return ""
	return text


static func _int_in_range(raw: Variant, minimum: int, maximum: int) -> int:
	if typeof(raw) != TYPE_INT:
		return -1
	var value: int = int(raw)
	return value if value >= minimum and value <= maximum else -1


static func _clean_id(raw: Variant) -> StringName:
	if not (raw is String or raw is StringName):
		return &""
	var text: String = String(raw).strip_edges().to_lower()
	if text.is_empty() or text.length() > MAX_ID_TEXT:
		return &""
	for index: int in range(text.length()):
		var code: int = text.unicode_at(index)
		var ok: bool = (code >= 97 and code <= 122) or (code >= 48 and code <= 57) or code == 46 or code == 95 or code == 45
		if not ok:
			return &""
	return StringName(text)
