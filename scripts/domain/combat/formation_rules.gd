class_name FormationRules
extends RefCounted
## Pure, renderer-free formation rules: per-formation speed/armor/range/damage
## modifiers plus deterministic slot offsets for line, wedge, shield_wall and
## loose formations.
##
## `armor_multiplier` is the general incoming-damage multiplier (< 1.0 = tougher,
## e.g. line 0.9 takes 10% less damage). Loose formation additionally exposes
## `melee_armor_multiplier` (1.15) and `siege_armor_multiplier` (0.65) so its
## resistance is applied per incoming damage source. `damage_multiplier` scales
## outgoing damage. Unknown formations normalize to `line`.

const LINE: StringName = &"line"
const COLUMN: StringName = &"column"
const WEDGE: StringName = &"wedge"
const SHIELD_WALL: StringName = &"shield_wall"
const LOOSE: StringName = &"loose"
const FORMATIONS: Array[StringName] = [LINE, COLUMN, WEDGE, SHIELD_WALL, LOOSE]
## Command-layer formation ids selectable in the HUD/hotkeys (shield_wall is
## kept in FORMATIONS for authored unit preferences/tactics modifiers).
const VALID_FORMATIONS: Array[StringName] = [LINE, COLUMN, WEDGE, LOOSE]
const DEFAULT_FORMATION: StringName = LINE
const DISPLAY_NAMES: Dictionary = {
	&"line": "Line",
	&"column": "Column",
	&"wedge": "Wedge",
	&"shield_wall": "Shield Wall",
	&"loose": "Loose",
}
## Per-formation modifiers. `spacing` is the slot step in metres.
const MODIFIERS: Dictionary = {
	&"line": {
		"formation": &"line",
		"move_speed_multiplier": 0.95,
		"armor_multiplier": 0.9,
		"range_multiplier": 1.0,
		"damage_multiplier": 1.0,
		"melee_armor_multiplier": 1.0,
		"siege_armor_multiplier": 1.0,
		"spacing": 1.6,
	},
	&"column": {
		"formation": &"column",
		"move_speed_multiplier": 1.12,
		"armor_multiplier": 1.0,
		"range_multiplier": 1.0,
		"damage_multiplier": 0.85,
		"melee_armor_multiplier": 1.0,
		"siege_armor_multiplier": 1.0,
		"spacing": 1.6,
	},
	&"wedge": {
		"formation": &"wedge",
		"move_speed_multiplier": 1.05,
		"armor_multiplier": 1.1,
		"range_multiplier": 1.0,
		"damage_multiplier": 1.15,
		"melee_armor_multiplier": 1.0,
		"siege_armor_multiplier": 1.0,
		"spacing": 1.8,
	},
	&"shield_wall": {
		"formation": &"shield_wall",
		"move_speed_multiplier": 0.7,
		"armor_multiplier": 0.75,
		"range_multiplier": 1.0,
		"damage_multiplier": 0.9,
		"melee_armor_multiplier": 1.0,
		"siege_armor_multiplier": 1.0,
		"spacing": 1.3,
	},
	&"loose": {
		"formation": &"loose",
		"move_speed_multiplier": 0.95,
		"armor_multiplier": 1.0,
		"range_multiplier": 1.1,
		"damage_multiplier": 0.95,
		"melee_armor_multiplier": 1.15,
		"siege_armor_multiplier": 0.65,
		"spacing": 2.4,
	},
}


static func is_valid(formation: StringName) -> bool:
	return FORMATIONS.has(formation)


## Returns a known formation id; unknown/empty values fall back to `line`.
static func normalize(formation: StringName) -> StringName:
	if FORMATIONS.has(formation):
		return formation
	return DEFAULT_FORMATION


static func get_display_name(formation: StringName) -> String:
	return String(DISPLAY_NAMES.get(normalize(formation), "Line"))


## Defensive copy of a formation's modifier dictionary.
static func get_modifiers(formation: StringName) -> Dictionary:
	var entry: Dictionary = MODIFIERS.get(normalize(formation), MODIFIERS[LINE]) as Dictionary
	return entry.duplicate(true)


static func get_move_speed_multiplier(formation: StringName) -> float:
	return float(_modifier(formation, "move_speed_multiplier"))


static func get_armor_multiplier(formation: StringName) -> float:
	return float(_modifier(formation, "armor_multiplier"))


static func get_range_multiplier(formation: StringName) -> float:
	return float(_modifier(formation, "range_multiplier"))


static func get_damage_multiplier(formation: StringName) -> float:
	return float(_modifier(formation, "damage_multiplier"))


static func get_spacing(formation: StringName) -> float:
	return float(_modifier(formation, "spacing"))


static func get_melee_armor_multiplier(formation: StringName) -> float:
	return float(_modifier(formation, "melee_armor_multiplier"))


static func get_siege_armor_multiplier(formation: StringName) -> float:
	return float(_modifier(formation, "siege_armor_multiplier"))


## Scales unit stats (`move_speed`, `attack_damage`, `attack_range`) by the
## formation modifiers and adds `armor_multiplier` to the returned copy.
static func apply_to_stats(base_stats: Dictionary, formation: StringName) -> Dictionary:
	var normalized: StringName = normalize(formation)
	var result: Dictionary = base_stats.duplicate(true)
	if result.has("move_speed") and (result["move_speed"] is float or result["move_speed"] is int):
		result["move_speed"] = float(result["move_speed"]) * get_move_speed_multiplier(normalized)
	if result.has("attack_damage") and (result["attack_damage"] is float or result["attack_damage"] is int):
		result["attack_damage"] = float(result["attack_damage"]) * get_damage_multiplier(normalized)
	if result.has("attack_range") and (result["attack_range"] is float or result["attack_range"] is int):
		result["attack_range"] = float(result["attack_range"]) * get_range_multiplier(normalized)
	result["formation"] = normalized
	result["armor_multiplier"] = get_armor_multiplier(normalized)
	return result


## Preferred formation declared on a unit/hero definition, normalized.
static func get_preferred_formation(definition: Variant) -> StringName:
	if definition == null:
		return DEFAULT_FORMATION
	var raw: Variant = null
	if definition is Dictionary:
		raw = (definition as Dictionary).get("preferred_formation", null)
	elif definition is Object:
		raw = (definition as Object).get("preferred_formation")
	if raw is StringName:
		return normalize(raw as StringName)
	if raw is String:
		return normalize(StringName((raw as String).strip_edges().to_lower()))
	return DEFAULT_FORMATION


## Deterministic world-space slot offsets for [param unit_count] units in
## [param formation], facing [param facing] (XZ; default Godot forward -Z).
## Local x = lateral right, local z = metres behind the front rank, so the
## world offset is `right * x - forward * z`.
static func compute_slots(
	formation: StringName,
	unit_count: int,
	facing: Vector3 = Vector3.FORWARD,
	spacing: float = -1.0
) -> Array[Vector3]:
	var slots: Array[Vector3] = []
	if unit_count <= 0:
		return slots
	var normalized: StringName = normalize(formation)
	var step: float = spacing
	if not is_finite(step) or step <= 0.0:
		step = get_spacing(normalized)
	var forward: Vector3 = Vector3(facing.x, 0.0, facing.z)
	if not forward.is_finite() or forward.length_squared() < 0.000001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var right: Vector3 = Vector3(-forward.z, 0.0, forward.x)
	for index: int in range(unit_count):
		var local: Vector2 = _local_slot(normalized, index, unit_count, step)
		slots.append(right * local.x + forward * (-local.y))
	return slots


## Computes per-index local offsets (x lateral, y behind front rank).
static func _local_slot(formation: StringName, index: int, unit_count: int, step: float) -> Vector2:
	if unit_count <= 1:
		return Vector2.ZERO
	match formation:
		COLUMN:
			var row: int = index >> 1
			var column_side: float = -0.5 if (index % 2) == 0 else 0.5
			return Vector2(column_side * step, float(row) * step)
		WEDGE:
			if index == 0:
				return Vector2.ZERO
			var rank: int = (index + 1) >> 1
			var side: float = -1.0 if (index % 2) == 1 else 1.0
			return Vector2(side * float(rank) * step, float(rank) * step * 0.85)
		SHIELD_WALL:
			var tight_x: float = (float(index) - float(unit_count - 1) * 0.5) * step
			return Vector2(tight_x, absf(tight_x) * 0.25)
		LOOSE:
			var columns: int = int(ceil(float(unit_count) * 0.5))
			var rank_index: int = index % 2
			var column: int = index >> 1
			var stagger: float = float(rank_index) * step * 0.5
			var x: float = (float(column) - float(columns - 1) * 0.5) * step + stagger
			return Vector2(x, float(rank_index) * step * 0.9)
		_:
			var line_x: float = (float(index) - float(unit_count - 1) * 0.5) * step
			return Vector2(line_x, 0.0)


## Deterministic unit-id -> world slot assignment around [param origin] facing
## [param facing]. Ids are sorted ascending before slot assignment so selection
## order never changes who leads (lowest id takes slot 0). Non-positive or
## duplicate ids are ignored; invalid formation/positions fall back to line.
## Y is preserved from [param origin].
static func plan_slots(
	unit_ids: Array[int],
	origin: Vector3,
	facing: Vector3 = Vector3.FORWARD,
	formation: StringName = DEFAULT_FORMATION,
	spacing: float = -1.0
) -> Dictionary:
	var slots: Dictionary = {}
	if not origin.is_finite():
		return slots
	var ids: Array[int] = []
	var seen: Dictionary = {}
	for unit_id: int in unit_ids:
		if unit_id > 0 and not seen.has(unit_id):
			seen[unit_id] = true
			ids.append(unit_id)
	ids.sort()
	if ids.is_empty():
		return slots
	var normalized: StringName = normalize(formation)
	var offsets: Array[Vector3] = compute_slots(normalized, ids.size(), facing, spacing)
	for index: int in range(ids.size()):
		slots[ids[index]] = origin + offsets[index]
	return slots


## Human-friendly formation list for HUD order tiles/tooltips.
static func get_command_formation_ids() -> Array[StringName]:
	return VALID_FORMATIONS.duplicate()


static func _modifier(formation: StringName, key: String) -> float:
	var entry: Dictionary = MODIFIERS.get(normalize(formation), MODIFIERS[LINE]) as Dictionary
	return float(entry.get(key, 1.0))
