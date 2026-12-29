extends RefCounted
## Pure deterministic combined-arms army composition rules for the skirmish AI.
## Turns a seeded match/wave seed plus the currently unlocked/trainable land
## units into a mixed-role cycle (cavalry+archer, spearman+siege, infantry+archer,
## cavalry+spearman or mixed balanced) with graceful fallback to available types.
## No scene tree, world mutation or wall-clock time: same inputs -> same output.

const ROLE_ORDER: Array[StringName] = [&"infantry", &"ranged", &"cavalry", &"siege", &"support"]
const COMBAT_ROLES: Array[StringName] = [&"infantry", &"ranged", &"cavalry", &"siege", &"support"]
const MAX_CYCLE_TYPES: int = 6
const MIN_DISTINCT_TYPES: int = 2
const SPEAR_HINTS: Array[StringName] = [
	&"unit.spearman", &"unit.pikeman", &"unit.halberdier",
]
const PATTERNS: Array[Dictionary] = [
	{
		"id": &"cavalry_archer",
		"roles": [&"cavalry", &"ranged"],
		"hints": [[], []],
	},
	{
		"id": &"spearman_siege",
		"roles": [&"infantry", &"siege"],
		"hints": [SPEAR_HINTS, []],
	},
	{
		"id": &"infantry_archer",
		"roles": [&"infantry", &"ranged"],
		"hints": [[], []],
	},
	{
		"id": &"cavalry_spearman",
		"roles": [&"cavalry", &"infantry"],
		"hints": [[], SPEAR_HINTS],
	},
	{
		"id": &"mixed_balanced",
		"roles": [&"infantry", &"ranged", &"cavalry", &"siege"],
		"hints": [[], [], [], []],
	},
	{
		"id": &"balanced_support",
		"roles": [&"infantry", &"ranged", &"support"],
		"hints": [SPEAR_HINTS, [], []],
	},
]
const FALLBACK_PATTERN_ID: StringName = &"mixed_available"


static func pattern_by_id(pattern_id: StringName) -> Dictionary:
	for pattern: Dictionary in PATTERNS:
		if pattern["id"] as StringName == pattern_id:
			return pattern
	return {}


## Normalizes unit entries (`{unit_id, role}` dicts or UnitDefinition-like
## objects) to unique combat-role entries sorted by unit id.
static func normalize_entries(entries: Array) -> Array[Dictionary]:
	var by_id: Dictionary = {}
	for raw: Variant in entries:
		var unit_id: StringName = &""
		var role: StringName = &""
		if raw is Dictionary:
			var entry: Dictionary = raw as Dictionary
			unit_id = StringName(String(entry.get("unit_id", &"")))
			role = StringName(String(entry.get("role", &"")))
		elif raw is Object:
			var obj: Object = raw as Object
			var raw_id: Variant = obj.get("unit_id")
			var raw_role: Variant = obj.get("role")
			if raw_id != null:
				unit_id = StringName(String(raw_id))
			if raw_role != null:
				role = StringName(String(raw_role))
		if String(unit_id).is_empty() or not COMBAT_ROLES.has(role):
			continue
		by_id[unit_id] = {"unit_id": unit_id, "role": role}
	var ids: Array = by_id.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool:
		return String(a) < String(b)
	)
	var result: Array[Dictionary] = []
	for raw_id: Variant in ids:
		result.append(by_id[raw_id] as Dictionary)
	return result


static func _role_buckets(entries: Array[Dictionary]) -> Dictionary:
	var buckets: Dictionary = {}
	for entry: Dictionary in entries:
		var role: StringName = entry["role"] as StringName
		var bucket: Array[StringName]
		if buckets.has(role):
			bucket = buckets[role] as Array[StringName]
		else:
			bucket = [] as Array[StringName]
			buckets[role] = bucket
		bucket.append(entry["unit_id"] as StringName)
	return buckets


static func _available_roles(entries: Array[Dictionary]) -> Array[StringName]:
	var present: Dictionary = {}
	for entry: Dictionary in entries:
		present[entry["role"] as StringName] = true
	var roles: Array[StringName] = []
	for role: StringName in ROLE_ORDER:
		if present.has(role):
			roles.append(role)
	return roles


static func _seed_for(seed_value: int, salt: String) -> int:
	return hash("wars.zurna.ai.army.%d.%s" % [seed_value, salt])


static func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## Patterns whose roles are all available, else patterns with at least one
## available role (graceful fallback when only one production building exists).
static func supported_patterns(available_entries: Array) -> Array[Dictionary]:
	var entries: Array[Dictionary] = normalize_entries(available_entries)
	var roles: Array[StringName] = _available_roles(entries)
	if roles.is_empty():
		return []
	var full: Array[Dictionary] = []
	var partial: Array[Dictionary] = []
	for pattern: Dictionary in PATTERNS:
		var pattern_roles: Array = pattern["roles"] as Array
		var matched: int = 0
		for raw_role: Variant in pattern_roles:
			if roles.has(raw_role as StringName):
				matched += 1
		if matched == pattern_roles.size():
			full.append(pattern)
		elif matched > 0:
			partial.append(pattern)
	return full if not full.is_empty() else partial


## Minimal canonical pool covering every combat role; used to roll a stable
## per-match pattern before the first production building exists.
static func canonical_entries() -> Array[Dictionary]:
	return [
		{"unit_id": &"unit.militia", "role": &"infantry"},
		{"unit_id": &"unit.archer", "role": &"ranged"},
		{"unit_id": &"unit.cavalry", "role": &"cavalry"},
		{"unit_id": &"unit.catapult", "role": &"siege"},
		{"unit_id": &"unit.healer", "role": &"support"},
	]


static func _enemy_share(enemy_roles: Dictionary, role: StringName) -> float:
	var value: Variant = enemy_roles.get(role, enemy_roles.get(String(role), 0.0))
	return clampf(float(value), 0.0, 1.0)


## Context weight for one combined-arms pattern against observed enemy roles.
## Countering enemy cavalry favors spearman/infantry patterns, enemy ranged
## favors cavalry, enemy infantry favors ranged/siege and enemy siege favors
## cavalry; with no enemy data all patterns weigh 1.0 (uniform seeded roll).
static func pattern_weight(pattern: Dictionary, enemy_roles: Dictionary = {}) -> float:
	var roles: Array = pattern.get("roles", []) as Array
	var weight: float = 1.0
	var e_cavalry: float = _enemy_share(enemy_roles, &"cavalry")
	var e_ranged: float = _enemy_share(enemy_roles, &"ranged")
	var e_infantry: float = _enemy_share(enemy_roles, &"infantry")
	var e_siege: float = _enemy_share(enemy_roles, &"siege")
	if roles.has(&"infantry") and e_cavalry > 0.0:
		weight += 1.6 * e_cavalry
	if roles.has(&"cavalry") and (e_ranged > 0.0 or e_siege > 0.0):
		weight += 1.4 * e_ranged + 0.8 * e_siege
	if roles.has(&"ranged") and e_infantry > 0.0:
		weight += 1.2 * e_infantry
	if roles.has(&"siege") and e_infantry > 0.0:
		weight += 0.9 * e_infantry
	if roles.has(&"support") and (e_infantry + e_cavalry) > 0.0:
		weight += 0.5 * (e_infantry + e_cavalry)
	return weight


## Deterministic seeded pattern choice for the current trainable pool, weighted
## by observed enemy roles when provided. Returns &"" when no pool exists.
static func choose_pattern(
	seed_value: int, available_entries: Array, enemy_roles: Dictionary = {}
) -> StringName:
	var candidates: Array[Dictionary] = supported_patterns(available_entries)
	if candidates.is_empty():
		return &""
	var rng: RandomNumberGenerator = _rng(_seed_for(seed_value, "pattern"))
	var weights: Array[float] = []
	var total: float = 0.0
	for pattern: Dictionary in candidates:
		var weight: float = maxf(pattern_weight(pattern, enemy_roles), 0.0001)
		weights.append(weight)
		total += weight
	var roll: float = rng.randf() * total
	var running: float = 0.0
	for index: int in range(candidates.size()):
		running += weights[index]
		if roll < running:
			return candidates[index]["id"] as StringName
	return candidates[candidates.size() - 1]["id"] as StringName


static func _shuffle(units: Array[StringName], seed_value: int) -> void:
	var rng: RandomNumberGenerator = _rng(seed_value)
	for index: int in range(units.size() - 1, 0, -1):
		var swap_index: int = rng.randi_range(0, index)
		var tmp: StringName = units[index]
		units[index] = units[swap_index]
		units[swap_index] = tmp


static func _pick_for_role(
	role: StringName,
	role_units: Array[StringName],
	hints: Array,
	used: Dictionary,
	rng: RandomNumberGenerator
) -> StringName:
	if role_units.is_empty():
		return &""
	for raw_hint: Variant in hints:
		var hint_id: StringName = StringName(String(raw_hint))
		if role_units.has(hint_id) and not used.has(hint_id):
			return hint_id
	var unused: Array[StringName] = []
	for unit_id: StringName in role_units:
		if not used.has(unit_id):
			unused.append(unit_id)
	var pool: Array[StringName] = unused if not unused.is_empty() else role_units
	return pool[rng.randi_range(0, pool.size() - 1)]


static func _fallback_role(
	available_roles: Array[StringName], resolved_roles: Array[StringName], rng: RandomNumberGenerator
) -> StringName:
	if available_roles.is_empty():
		return &""
	var best: Array[StringName] = []
	var min_count: int = 999999
	for role: StringName in available_roles:
		var count: int = resolved_roles.count(role)
		if count < min_count:
			min_count = count
			best.clear()
			best.append(role)
		elif count == min_count:
			best.append(role)
	return best[rng.randi_range(0, best.size() - 1)]


## Resolves a seeded combined-arms cycle for [param seed_value] and the current
## trainable entries. [param pattern_id] keeps the per-match pattern stable when
## available buildings/ages expand; an empty id rolls a new pattern. A positive
## [param wave_index] derives a fresh per-wave seed. Always returns a usable
## mixed cycle when at least one combat-role unit is available.
static func resolve_cycle(
	seed_value: int,
	available_entries: Array,
	pattern_id: StringName = &"",
	wave_index: int = 0,
	enemy_roles: Dictionary = {}
) -> Dictionary:
	var entries: Array[Dictionary] = normalize_entries(available_entries)
	if entries.is_empty():
		return {
			"pattern_id": &"", "roles": [] as Array[StringName],
			"cycle": [] as Array[StringName], "available": [] as Array[StringName],
		}
	var effective_seed: int = (
		_seed_for(seed_value, "wave:%d" % wave_index) if wave_index > 0 else seed_value
	)
	var chosen_id: StringName = pattern_id
	if chosen_id == &"" or pattern_by_id(chosen_id).is_empty():
		chosen_id = choose_pattern(effective_seed, entries, enemy_roles)
	if chosen_id == &"":
		chosen_id = FALLBACK_PATTERN_ID
	var buckets: Dictionary = _role_buckets(entries)
	var available_roles: Array[StringName] = _available_roles(entries)
	var pattern: Dictionary = pattern_by_id(chosen_id)
	var pattern_roles: Array[StringName] = []
	var pattern_hints: Array = []
	if not pattern.is_empty():
		for raw_role: Variant in pattern["roles"] as Array:
			pattern_roles.append(raw_role as StringName)
		pattern_hints = pattern["hints"] as Array
	else:
		for role: StringName in available_roles:
			pattern_roles.append(role)
	var rng: RandomNumberGenerator = _rng(_seed_for(effective_seed, "slots"))
	var used: Dictionary = {}
	var cycle: Array[StringName] = []
	var resolved_roles: Array[StringName] = []
	for index: int in range(pattern_roles.size()):
		var role: StringName = pattern_roles[index]
		if not buckets.has(role):
			role = _fallback_role(available_roles, resolved_roles, rng)
		if role == &"" or not buckets.has(role):
			continue
		var hints: Array = []
		if index < pattern_hints.size() and pattern_hints[index] is Array:
			hints = pattern_hints[index] as Array
		var picked: StringName = _pick_for_role(
			role, buckets[role] as Array[StringName], hints, used, rng
		)
		if picked == &"":
			continue
		cycle.append(picked)
		resolved_roles.append(role)
		used[picked] = true
	var distinct_needed: int = mini(MIN_DISTINCT_TYPES, entries.size())
	var distinct_count: int = used.size()
	if distinct_count < distinct_needed:
		var remaining: Array[StringName] = []
		for entry: Dictionary in entries:
			var uid: StringName = entry["unit_id"] as StringName
			if not used.has(uid):
				remaining.append(uid)
		_shuffle(remaining, _seed_for(effective_seed, "fill"))
		for uid: StringName in remaining:
			if distinct_count >= distinct_needed or cycle.size() >= MAX_CYCLE_TYPES:
				break
			cycle.append(uid)
			resolved_roles.append(entries_role(entries, uid))
			used[uid] = true
			distinct_count += 1
	var unique_cycle: Array[StringName] = []
	var unique_roles: Array[StringName] = []
	var seen: Dictionary = {}
	for index: int in range(cycle.size()):
		var uid: StringName = cycle[index]
		if seen.has(uid):
			continue
		seen[uid] = true
		unique_cycle.append(uid)
		unique_roles.append(resolved_roles[index])
	var available_ids: Array[StringName] = []
	for entry: Dictionary in entries:
		available_ids.append(entry["unit_id"] as StringName)
	return {
		"pattern_id": chosen_id, "roles": unique_roles,
		"cycle": unique_cycle, "available": available_ids,
	}


static func entries_role(entries: Array[Dictionary], unit_id: StringName) -> StringName:
	for entry: Dictionary in entries:
		if entry["unit_id"] as StringName == unit_id:
			return entry["role"] as StringName
	return &""
