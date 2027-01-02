class_name AiThreatVectorRules
extends RefCounted
## Pure weighted enemy threat vector: tracks observed hostile combat units for
## a short memory window (30 s default) and derives enemy_cav / enemy_ranged /
## enemy_siege / enemy_heavy shares for counter-production scoring.

const MEMORY_SECONDS: float = 30.0
const CATEGORY_CAVALRY: StringName = &"enemy_cav"
const CATEGORY_RANGED: StringName = &"enemy_ranged"
const CATEGORY_SIEGE: StringName = &"enemy_siege"
const CATEGORY_HEAVY: StringName = &"enemy_heavy"
const CATEGORY_ORDER: Array[StringName] = [
	CATEGORY_CAVALRY, CATEGORY_RANGED, CATEGORY_SIEGE, CATEGORY_HEAVY,
]


## Cache unit definition -> threat category array (definitions are immutable).
static var _definition_categories_cache: Dictionary = {}


static func _categories_from_definition(obj: Object) -> Array[StringName]:
	var cats: Array[StringName] = []
	var raw_role: Variant = obj.get("role")
	var role: StringName = StringName(String(raw_role)) if raw_role != null else &""
	var raw_armor: Variant = obj.get("armor_type")
	var armor_type: StringName = StringName(String(raw_armor)) if raw_armor != null else &""
	var heavy: bool = armor_type == &"heavy"
	var raw_tags: Variant = obj.get("tags")
	if raw_tags is Array:
		for raw_tag: Variant in raw_tags as Array:
			if raw_tag is StringName or raw_tag is String:
				var tag_value: StringName = StringName(String(raw_tag))
				if tag_value == &"heavy" or tag_value == &"armored_infantry":
					heavy = true
	if role == &"cavalry":
		cats.append(CATEGORY_CAVALRY)
	if role == &"ranged":
		cats.append(CATEGORY_RANGED)
	if role == &"siege":
		cats.append(CATEGORY_SIEGE)
	if heavy:
		cats.append(CATEGORY_HEAVY)
	return cats


## Categories matching an observed enemy entry `{role?, tags?, armor_type?,
## unit_id?, definition?}`. Entries may expose a UnitDefinition through
## `definition`; role/tags/armor_type are read from it when omitted.
static func categories_for_entry(entry: Dictionary) -> Array[StringName]:
	var definition: Variant = entry.get("definition", null)
	var has_explicit: bool = (
		String(entry.get("role", &"")) != ""
		or String(entry.get("armor_type", &"")) != ""
		or entry.has("tags")
	)
	if (
		not has_explicit and definition != null and definition is Object
	):
		var cache_key: int = (definition as Object).get_instance_id()
		var cached: Variant = _definition_categories_cache.get(cache_key)
		if cached is Array:
			return cached as Array[StringName]
		var resolved: Array[StringName] = _categories_from_definition(definition as Object)
		_definition_categories_cache[cache_key] = resolved
		return resolved
	var categories: Array[StringName] = []
	var role: StringName = StringName(String(entry.get("role", &"")))
	var armor_type: StringName = StringName(String(entry.get("armor_type", &"")))
	var tags: Array[StringName] = _tags_of(entry)
	if definition != null and definition is Object:
		var obj: Object = definition as Object
		if role == &"":
			var raw_role: Variant = obj.get("role")
			if raw_role != null:
				role = StringName(String(raw_role))
		if armor_type == &"":
			var raw_armor: Variant = obj.get("armor_type")
			if raw_armor != null:
				armor_type = StringName(String(raw_armor))
		if tags.is_empty():
			var raw_tags: Variant = obj.get("tags")
			if raw_tags is Array:
				for raw_tag: Variant in raw_tags as Array:
					if raw_tag is StringName or raw_tag is String:
						var tag_value: StringName = StringName(String(raw_tag))
						if tag_value != &"" and not tags.has(tag_value):
							tags.append(tag_value)
	if role == &"cavalry":
		categories.append(CATEGORY_CAVALRY)
	if role == &"ranged":
		categories.append(CATEGORY_RANGED)
	if role == &"siege":
		categories.append(CATEGORY_SIEGE)
	var is_heavy: bool = (
		armor_type == &"heavy"
		or tags.has(&"heavy")
		or tags.has(&"armored_infantry")
	)
	if is_heavy:
		categories.append(CATEGORY_HEAVY)
	return categories


static func _tags_of(entry: Dictionary) -> Array[StringName]:
	var tags: Array[StringName] = []
	var raw_tags: Variant = entry.get("tags", null)
	if raw_tags is Array:
		for raw_tag: Variant in raw_tags as Array:
			if raw_tag is StringName or raw_tag is String:
				var value: StringName = StringName(String(raw_tag))
				if value != &"" and not tags.has(value):
					tags.append(value)
	return tags


static func _entry_weight(entry: Dictionary) -> float:
	var weight: float = 1.0
	var raw_weight: Variant = entry.get("weight", null)
	if raw_weight is float or raw_weight is int:
		weight = maxf(float(raw_weight), 0.0)
	elif entry.get("value", null) is float or entry.get("value", null) is int:
		weight = maxf(float(entry.get("value")), 0.0)
	var raw_health: Variant = entry.get("health_ratio", null)
	if raw_health is float or raw_health is int:
		weight *= clampf(float(raw_health), 0.0, 1.0)
	return maxf(weight, 0.0001)


static func _entry_key(entry: Dictionary) -> Variant:
	var entity_id: int = int(entry.get("entity_id", 0))
	if entity_id > 0:
		# Integer keys avoid allocating/formatting a String for every observed
		# enemy on every planner refresh in 1000v1000 battles.
		return entity_id
	var unit_id: String = String(entry.get("unit_id", &""))
	var position := Vector3.ZERO
	var raw_pos: Variant = entry.get("position", null)
	if raw_pos is Vector3:
		position = raw_pos as Vector3
	return "u:%s:%.1f:%.1f" % [unit_id, position.x, position.z]


## Merges currently observed entries into [param memory] and prunes records
## older than [param memory_seconds]. Returns a new dictionary keyed by unit
## identity; deterministic and safe for cached state reuse.
static func update_memory(
	memory: Dictionary, entries: Array, now: float, memory_seconds: float = MEMORY_SECONDS
) -> Dictionary:
	var next: Dictionary = {}
	for raw_key: Variant in memory.keys():
		var stored: Variant = memory[raw_key]
		if not (stored is Dictionary):
			continue
		var record: Dictionary = stored as Dictionary
		if now - float(record.get("last_seen", -INF)) <= memory_seconds:
			next[raw_key] = record
	for raw_entry: Variant in entries:
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var categories: Array[StringName] = categories_for_entry(entry)
		if categories.is_empty():
			continue
		next[_entry_key(entry)] = {
			"categories": categories,
			"weight": _entry_weight(entry),
			"last_seen": now,
		}
	return next


## In-place variant of [method update_memory] for the live controller: prunes
## expired records and updates existing record dictionaries instead of
## allocating a new map + record per observed enemy on every planner refresh.
## Produces the same records in the same key insertion order.
static func sync_memory(
	memory: Dictionary, entries: Array, now: float, memory_seconds: float = MEMORY_SECONDS
) -> void:
	var stale: Array = []
	for raw_key: Variant in memory.keys():
		var stored: Variant = memory[raw_key]
		if not (stored is Dictionary):
			stale.append(raw_key)
			continue
		var record: Dictionary = stored as Dictionary
		if now - float(record.get("last_seen", -INF)) > memory_seconds:
			stale.append(raw_key)
	for raw_key: Variant in stale:
		memory.erase(raw_key)
	for raw_entry: Variant in entries:
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var categories: Array[StringName] = categories_for_entry(entry)
		if categories.is_empty():
			continue
		var key: Variant = _entry_key(entry)
		var stored: Variant = memory.get(key)
		if stored is Dictionary:
			var record: Dictionary = stored as Dictionary
			record["categories"] = categories
			record["weight"] = _entry_weight(entry)
			record["last_seen"] = now
		else:
			memory[key] = {
				"categories": categories,
				"weight": _entry_weight(entry),
				"last_seen": now,
			}


## Weighted category shares (0..1) over records observed within the memory window.
static func compute_ratios(
	memory: Dictionary, now: float, memory_seconds: float = MEMORY_SECONDS
) -> Dictionary:
	var sums: Dictionary = {}
	for category: StringName in CATEGORY_ORDER:
		sums[category] = 0.0
	var total_weight: float = 0.0
	var observed_count: int = 0
	for raw_key: Variant in memory.keys():
		var stored: Variant = memory[raw_key]
		if not (stored is Dictionary):
			continue
		var record: Dictionary = stored as Dictionary
		if now - float(record.get("last_seen", -INF)) > memory_seconds:
			continue
		observed_count += 1
		var weight: float = maxf(float(record.get("weight", 1.0)), 0.0)
		if weight <= 0.0:
			continue
		total_weight += weight
		for raw_category: Variant in record.get("categories", []) as Array:
			var category: StringName = &""
			if raw_category is StringName:
				category = raw_category
			elif raw_category is String:
				category = StringName(raw_category)
			if sums.has(category):
				sums[category] = float(sums[category]) + weight
	var result: Dictionary = {
		"enemy_total_weight": total_weight,
		"observed_count": observed_count,
	}
	for category: StringName in CATEGORY_ORDER:
		result[category] = (
			clampf(float(sums[category]) / total_weight, 0.0, 1.0) if total_weight > 0.0 else 0.0
		)
	return result


## Convenience: compute shares directly from a list of observed entries without
## retaining memory (used by pure tests and snapshot callers).
static func ratios_from_entries(entries: Array, now: float = 0.0) -> Dictionary:
	return compute_ratios(update_memory({}, entries, now), now)


## Highest category share and its category name (empty when no observations).
static func dominant_category(ratios: Dictionary, threshold: float = 0.5) -> StringName:
	var best: StringName = &""
	var best_ratio: float = threshold - 0.000001
	for category: StringName in CATEGORY_ORDER:
		var value: float = clampf(float(ratios.get(category, 0.0)), 0.0, 1.0)
		if value > best_ratio:
			best_ratio = value
			best = category
	return best
