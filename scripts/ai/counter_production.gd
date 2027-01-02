class_name CounterProduction
extends RefCounted
## Dynamic counter-unit production brain.
##
## Given the enemy composition (unit ids / roles / tags / damage & armor types)
## and the units currently available to the AI (age-unlocked, trainable), ranks
## which units best counter the enemy. Uses duck-typed CounterRules when that
## script exists and exposes a compatible signature, otherwise falls back to
## transparent tag/role heuristics. All functions are static, pure and
## deterministic (ties broken by unit id string ascending).

const COUNTER_RULES_PATH: String = "res://scripts/domain/combat/counter_rules.gd"
const DEFAULT_UNITS_DIRECTORY: String = "res://data/units"
const AVAILABLE_ROLES: Array[StringName] = [
	&"infantry", &"ranged", &"cavalry", &"siege", &"support", &"naval", &"worker",
]
const MIN_SCORE: float = 0.05
const COUNTER_RULES_PICK_BOOST: float = 0.6
const PREFERRED_UNIT_MULTIPLIER: float = 1.12
const PRIORITY_UNIT_BONUS: float = 0.05

## Unit-id token inference: tokens found in the unit id add heuristic tags.
const TOKEN_TAG_HINTS: Dictionary = {
	"spearman": [&"anti_cavalry", &"spear"],
	"pikeman": [&"anti_cavalry", &"pike", &"spear"],
	"halberdier": [&"anti_cavalry", &"halberd"],
	"crossbowman": [&"crossbow", &"armor_piercing", &"bow"],
	"longbowman": [&"bow", &"long_range"],
	"marksman": [&"bow", &"long_range"],
	"archer": [&"bow"],
	"skirmisher": [&"light"],
	"slinger": [&"light"],
	"rogue": [&"fast", &"assassin", &"light"],
	"berserker": [&"fast"],
	"war_hound": [&"fast", &"beast"],
	"scout": [&"fast", &"light"],
	"lancer": [&"fast"],
	"cavalry": [&"fast"],
	"horse_archer": [&"fast", &"bow"],
	"champion": [&"heavy"],
	"knight": [&"fast", &"heavy"],
	"paladin": [&"heavy", &"ward"],
	"royal_guard": [&"heavy", &"ward"],
	"man_at_arms": [&"heavy"],
	"battle_mage": [&"caster", &"magic"],
	"alchemist": [&"caster", &"fire"],
	"healer": [&"healer"],
	"banner_bearer": [&"healer"],
	"ballista": [&"anti_building", &"armor_piercing"],
	"catapult": [&"anti_building", &"area"],
	"trebuchet": [&"anti_building", &"area", &"long_range"],
	"battering_ram": [&"anti_building", &"ram"],
	"fire_thrower": [&"anti_building", &"area", &"fire"],
	"ram_ship": [&"anti_naval", &"ram"],
	"fire_ship": [&"fire"],
	"flagship": [&"heavy"],
	"fishing_boat": [&"light"],
	"militia": [&"light"],
	"mercenary": [&"light"],
	"worker": [&"light"],
	"horseman": [&"fast"],
}
const ROLE_DEFAULT_TAGS: Dictionary = {
	&"infantry": [],
	&"ranged": [&"bow"],
	&"cavalry": [&"fast"],
	&"siege": [&"anti_building"],
	&"support": [&"healer"],
	&"naval": [],
	&"worker": [],
}
## Ordered unit-id token → role fallback when no definition is available.
const ROLE_TOKEN_HINTS: Array[Dictionary] = [
	{"token": "horse_archer", "role": &"cavalry"}, {"token": "cavalry", "role": &"cavalry"},
	{"token": "knight", "role": &"cavalry"}, {"token": "lancer", "role": &"cavalry"},
	{"token": "scout", "role": &"cavalry"}, {"token": "paladin", "role": &"cavalry"},
	{"token": "war_galley", "role": &"naval"}, {"token": "ram_ship", "role": &"naval"},
	{"token": "fire_ship", "role": &"naval"}, {"token": "flagship", "role": &"naval"},
	{"token": "fishing_boat", "role": &"worker"}, {"token": "worker", "role": &"worker"},
	{"token": "battle_mage", "role": &"ranged"}, {"token": "alchemist", "role": &"ranged"},
	{"token": "crossbowman", "role": &"ranged"}, {"token": "longbowman", "role": &"ranged"},
	{"token": "marksman", "role": &"ranged"}, {"token": "skirmisher", "role": &"ranged"},
	{"token": "slinger", "role": &"ranged"}, {"token": "archer", "role": &"ranged"},
	{"token": "ballista", "role": &"siege"}, {"token": "catapult", "role": &"siege"},
	{"token": "trebuchet", "role": &"siege"}, {"token": "battering_ram", "role": &"siege"},
	{"token": "fire_thrower", "role": &"siege"}, {"token": "healer", "role": &"support"},
	{"token": "banner_bearer", "role": &"support"}, {"token": "spearman", "role": &"infantry"},
	{"token": "pikeman", "role": &"infantry"}, {"token": "halberdier", "role": &"infantry"},
	{"token": "swordsman", "role": &"infantry"}, {"token": "man_at_arms", "role": &"infantry"},
	{"token": "royal_guard", "role": &"infantry"}, {"token": "berserker", "role": &"infantry"},
	{"token": "champion", "role": &"infantry"}, {"token": "mercenary", "role": &"infantry"},
	{"token": "militia", "role": &"infantry"}, {"token": "rogue", "role": &"infantry"},
	{"token": "war_hound", "role": &"infantry"},
]
const NAVAL_TOKEN_HINTS: Array[String] = [
	"war_galley", "ram_ship", "fire_ship", "flagship", "fishing_boat",
]

static var _counter_rules_script: GDScript = null
static var _counter_rules_checked: bool = false
static var _counter_rules_methods: Dictionary = {}
static var _default_definitions_loaded: bool = false
static var _default_definitions_cache: Dictionary = {}


## Normalizes a list of enemy entries into a composition summary. Entries may
## be unit id strings/StringNames, UnitDefinition-like objects, or Dictionaries
## `{unit_id, count?, role?, tags?, damage_type?, armor_type?, definition?}`.
static func analyze_enemy_composition(
	enemy_entries: Array = [], definitions: Dictionary = {}
) -> Dictionary:
	var unit_counts: Dictionary = {}
	var counts_by_role: Dictionary = {}
	var roles: Dictionary = {}
	var tags: Dictionary = {}
	var damage_types: Dictionary = {}
	var armor_types: Dictionary = {}
	var representatives: Dictionary = {}
	var total: float = 0.0
	# Unit definitions are immutable during a match: normalize each plain
	# definition-backed entry once per call instead of allocating a full
	# candidate dictionary for every one of the 1000+ enemy units.
	var definition_cache: Dictionary = {}
	for raw_entry: Variant in enemy_entries:
		var info: Dictionary
		var count: float = 1.0
		var cache_key: Object = null
		if raw_entry is Dictionary and not _has_composition_overrides(raw_entry as Dictionary):
			var entry: Dictionary = raw_entry as Dictionary
			var raw_def: Variant = entry.get("definition", null)
			if raw_def != null and raw_def is Object:
				cache_key = raw_def as Object
				var cached: Variant = definition_cache.get(cache_key)
				if cached is Dictionary:
					info = cached as Dictionary
					count = maxf(float(entry.get("count", 1.0)), 0.0)
				else:
					info = _normalize_candidate(raw_entry, definitions)
					definition_cache[cache_key] = info
					count = maxf(float(info.get("count", 1.0)), 0.0)
		if info.is_empty():
			info = _normalize_candidate(raw_entry, definitions)
			count = maxf(float(info.get("count", 1.0)), 0.0)
		if count <= 0.0:
			continue
		var unit_id: StringName = info["unit_id"] as StringName
		total += count
		if unit_id != &"":
			unit_counts[unit_id] = float(unit_counts.get(unit_id, 0.0)) + count
			if not representatives.has(unit_id):
				representatives[unit_id] = info.get("raw", unit_id)
		var role: StringName = info["role"] as StringName
		if role != &"":
			counts_by_role[role] = float(counts_by_role.get(role, 0.0)) + count
		for tag: StringName in info["tags"] as Array[StringName]:
			tags[tag] = float(tags.get(tag, 0.0)) + count
		var damage_type: StringName = info["damage_type"] as StringName
		if damage_type != &"":
			damage_types[damage_type] = float(damage_types.get(damage_type, 0.0)) + count
		var armor_type: StringName = info["armor_type"] as StringName
		if armor_type != &"":
			armor_types[armor_type] = float(armor_types.get(armor_type, 0.0)) + count
	if total <= 0.0:
		return {
			"total": 0.0, "unit_counts": {}, "roles": {}, "tags": {},
			"damage_types": {}, "armor_types": {}, "counts_by_role": {},
			"representatives": {}, "dominant_unit_id": &"",
		}
	var role_shares: Dictionary = _to_shares(counts_by_role, total)
	var tag_shares: Dictionary = _to_shares(tags, total)
	var unit_shares: Dictionary = _to_shares(unit_counts, total)
	return {
		"total": total,
		"unit_counts": unit_counts,
		"unit_shares": unit_shares,
		"roles": role_shares,
		"tags": tag_shares,
		"damage_types": _to_shares(damage_types, total),
		"armor_types": _to_shares(armor_types, total),
		"counts_by_role": counts_by_role,
		"representatives": representatives,
		"dominant_unit_id": _dominant_unit_id(unit_counts),
	}


## Scores how well [param candidate] answers [param enemy_composition] (an
## analyzed summary, or a raw Array of entries). Higher is better; always >= 0.
static func score_candidate(
	candidate: Variant,
	enemy_composition: Dictionary,
	counter_weights: Dictionary = {},
	context: Dictionary = {}
) -> float:
	var definitions: Dictionary = _definitions_from(context)
	var info: Dictionary = _normalize_candidate(candidate, definitions)
	var enemy: Dictionary = _ensure_composition(enemy_composition, definitions)
	return _score_prepared(info, enemy, counter_weights, context)


static func _score_prepared(
	info: Dictionary, enemy: Dictionary, counter_weights: Dictionary, context: Dictionary
) -> float:
	var score: float = 1.0
	if float(enemy.get("total", 0.0)) > 0.0:
		score += _heuristic_score(info, enemy, context)
		score += _counter_rules_bonus(info, enemy, context)
	score = maxf(score, MIN_SCORE)
	score *= _weight_multiplier(info, counter_weights)
	var threat_vector: Variant = context.get("threat_vector", null)
	if threat_vector is Dictionary and not (threat_vector as Dictionary).is_empty():
		score *= threat_vector_score_multiplier(info, threat_vector as Dictionary)
	return maxf(score, 0.0)


## Ranks [param available_units] (ids, definitions or dictionaries) against
## [param enemy_composition], applying optional AiProfileDefinition weights and
## context options: definitions, resources, affordable_only, has_water,
## include_workers, counter_weights. Returns entries sorted by score descending
## then unit id ascending.
static func rank_counters(
	enemy_composition: Variant,
	available_units: Array,
	profile: Variant = null,
	context: Dictionary = {}
) -> Array[Dictionary]:
	var definitions: Dictionary = _definitions_from(context)
	var enemy: Dictionary = _ensure_composition(enemy_composition, definitions)
	var weights: Dictionary = {}
	var preferred: Array[StringName] = []
	var priorities: Array[StringName] = []
	if profile != null and profile is Object:
		var profile_object: Object = profile as Object
		var raw_weights: Variant = profile_object.get("counter_weights")
		if raw_weights is Dictionary:
			weights = raw_weights as Dictionary
		preferred = _string_name_list(profile_object.get("preferred_units"))
		priorities = _string_name_list(profile_object.get("train_priorities"))
	var extra_weights: Variant = context.get("counter_weights", null)
	if extra_weights is Dictionary:
		for key: Variant in (extra_weights as Dictionary).keys():
			weights[key] = extra_weights[key]
	var normalized: Array[Dictionary] = []
	for raw_unit: Variant in available_units:
		normalized.append(_normalize_candidate(raw_unit, definitions))
	var enemy_total: float = float(enemy.get("total", 0.0))
	var enemy_target: Dictionary = _enemy_target_summary(enemy) if enemy_total > 0.0 else {}
	var rules_picks: Array[StringName] = _counter_rules_picks(enemy, normalized, enemy_target)
	var affordable_only: bool = bool(context.get("affordable_only", context.has("resources")))
	var resources: Dictionary = context.get("resources", {}) as Dictionary if context.get("resources", null) is Dictionary else {}
	var allow_naval: bool = bool(context.get("has_water", true))
	var include_workers: bool = bool(context.get("include_workers", false))
	var threat_vector: Variant = context.get("threat_vector", null)
	var ranked: Array[Dictionary] = []
	for info_index: int in range(normalized.size()):
		var info: Dictionary = normalized[info_index] as Dictionary
		var raw_unit: Variant = available_units[info_index]
		var unit_id: StringName = info["unit_id"] as StringName
		if not include_workers and StringName(info["role"]) == &"worker":
			continue
		if not allow_naval and bool(info["is_naval"]):
			continue
		var cost: Dictionary = info["cost"] as Dictionary
		if affordable_only and not resources.is_empty() and not _can_afford(cost, resources):
			continue
		var score: float = 1.0
		if enemy_total > 0.0:
			score += _heuristic_score(info, enemy, context)
			if not enemy_target.is_empty():
				score += _counter_rules_bonus_prepared(
					_candidate_summary(info), enemy_target
				)
		score = maxf(score, MIN_SCORE)
		score *= _weight_multiplier(info, weights)
		if threat_vector is Dictionary and not (threat_vector as Dictionary).is_empty():
			score *= threat_vector_score_multiplier(info, threat_vector as Dictionary)
		score = maxf(score, 0.0)
		var reasons: Array[StringName] = []
		if preferred.has(unit_id):
			score *= PREFERRED_UNIT_MULTIPLIER
			reasons.append(&"preferred")
		if priorities.has(unit_id):
			score *= 1.0 + PRIORITY_UNIT_BONUS
			reasons.append(&"priority")
		if rules_picks.has(unit_id):
			score += COUNTER_RULES_PICK_BOOST
			reasons.append(&"counter_rules_pick")
		if enemy_total <= 0.0:
			reasons.append(&"no_enemy_data")
		else:
			reasons.append(&"counter_score")
		ranked.append({
			"unit_id": unit_id, "score": snappedf(score, 0.0001), "role": info["role"],
			"cost": cost, "reasons": reasons, "raw": raw_unit,
			"is_naval": info["is_naval"],
		})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var score_a: float = float(a["score"])
		var score_b: float = float(b["score"])
		if absf(score_a - score_b) > 0.00005:
			return score_a > score_b
		return String(a["unit_id"]) < String(b["unit_id"]))
	for index: int in range(ranked.size()):
		ranked[index]["rank"] = index + 1
	return ranked


## Convenience: unit id of the highest-ranked counter pick, or &"".
static func choose_counter(
	enemy_composition: Variant,
	available_units: Array,
	profile: Variant = null,
	context: Dictionary = {}
) -> StringName:
	var ranked: Array[Dictionary] = rank_counters(enemy_composition, available_units, profile, context)
	if ranked.is_empty():
		return &""
	return ranked[0]["unit_id"] as StringName


## True when the duck-typed CounterRules script is present at runtime.
static func has_counter_rules() -> bool:
	return _get_counter_rules_script() != null


static func _heuristic_score(info: Dictionary, enemy: Dictionary, context: Dictionary) -> float:
	var score: float = 0.0
	var role: StringName = info["role"] as StringName
	var tags: Array[StringName] = info["tags"] as Array[StringName]
	var damage_type: StringName = info["damage_type"] as StringName
	var roles: Dictionary = enemy["roles"] as Dictionary
	var etags: Dictionary = enemy["tags"] as Dictionary
	var damage_types: Dictionary = enemy["damage_types"] as Dictionary
	var armor_types: Dictionary = enemy["armor_types"] as Dictionary
	var e_cavalry: float = _share(roles, &"cavalry")
	var e_ranged: float = _share(roles, &"ranged")
	var e_infantry: float = _share(roles, &"infantry")
	var e_siege: float = _share(roles, &"siege")
	var e_support: float = _share(roles, &"support")
	var e_naval: float = _share(roles, &"naval")
	var e_magic: float = clampf(
		_share(etags, &"caster") + _share(etags, &"magic") + _share(damage_types, &"magic")
		+ _share(damage_types, &"fire"), 0.0, 1.0
	)
	var e_heavy: float = maxf(_share(etags, &"heavy"), _share(armor_types, &"heavy"))
	var e_light: float = _share(etags, &"light")
	var e_fortified: float = maxf(
		_share(armor_types, &"fortified") + _share(armor_types, &"fortification"),
		clampf(float(context.get("enemy_fortifications", 0)) * 0.35, 0.0, 1.0)
	)
	var is_naval_candidate: bool = bool(info["is_naval"])
	var is_fast: bool = tags.has(&"fast") or role == &"cavalry"
	var is_cavalry: bool = role == &"cavalry"
	var is_ranged: bool = role == &"ranged" or tags.has(&"bow") or tags.has(&"crossbow")
	var is_area: bool = tags.has(&"area")
	# 1. Anti-cavalry answers enemy cavalry.
	if tags.has(&"anti_cavalry"):
		score += 2.2 * e_cavalry
	# 2. Cavalry and fast flankers hunt ranged units.
	if e_ranged > 0.0:
		if is_cavalry:
			score += 1.9 * e_ranged
		elif is_fast:
			score += 1.2 * e_ranged
		if tags.has(&"assassin"):
			score += 1.0 * e_ranged
	# 3. Cavalry / fast units also run down siege and support.
	if is_cavalry:
		score += 1.8 * e_siege
	elif is_fast:
		score += 1.2 * e_siege
	elif is_ranged:
		score += 0.5 * e_siege
	if is_cavalry or is_fast or tags.has(&"assassin"):
		score += 1.3 * e_support
	# 4. Ranged and area damage answer infantry blocks.
	if is_ranged:
		score += 1.5 * e_infantry
	if is_area:
		score += 0.9 * e_infantry
	elif role == &"siege":
		score += 0.5 * e_infantry
	# 5. Naval answers naval; land units get no naval bonus.
	if e_naval > 0.0 and is_naval_candidate:
		var naval_token: String = String(info["unit_id"])
		if naval_token.ends_with("ram_ship"):
			score += 2.0 * e_naval
		elif naval_token.ends_with("fire_ship"):
			score += 1.5 * e_naval
		elif naval_token.ends_with("war_galley") or naval_token.ends_with("flagship"):
			score += 1.1 * e_naval
		else:
			score += 0.6 * e_naval
	# 6. Magic/casters are answered by fast pressure or warded elites.
	if e_magic > 0.0:
		if is_cavalry or is_fast:
			score += 1.3 * e_magic
		if tags.has(&"ward"):
			score += 0.9 * e_magic
		if is_ranged:
			score += 0.6 * e_magic
	# 7. Heavy armor is answered by blunt/magic/pierce/fire and siege.
	if e_heavy > 0.0:
		if damage_type == &"blunt" or damage_type == &"magic" or damage_type == &"pierce" or damage_type == &"fire":
			score += 1.2 * e_heavy
		if tags.has(&"armor_piercing") or tags.has(&"crossbow") or tags.has(&"magic") or tags.has(&"blunt"):
			score += 1.0 * e_heavy
		if role == &"siege":
			score += 0.7 * e_heavy
		if damage_type == &"slash" and role == &"infantry" and not tags.has(&"armor_piercing"):
			score -= 0.3 * e_heavy
	# 8. Light armor folds to ranged and area damage.
	if e_light > 0.0:
		if is_ranged:
			score += 0.7 * e_light
		if is_area:
			score += 0.5 * e_light
	# 9. Fortifications and siege targets demand siege weapons / rams.
	if e_fortified > 0.0:
		if role == &"siege":
			score += 1.6 * e_fortified
		if tags.has(&"anti_building") or tags.has(&"ram"):
			score += 1.0 * e_fortified
	# 10. Swarms (8+ enemies, light/infantry heavy) reward area and ranged.
	if float(enemy.get("total", 0.0)) >= 8.0:
		if is_area:
			score += 0.5
		if is_ranged:
			score += 0.25
	# 11. Explicit bonus_damage_by_tag on the candidate definition.
	var bonus_map: Dictionary = info["bonus_damage_by_tag"] as Dictionary
	for raw_tag: Variant in bonus_map.keys():
		var multiplier: float = float(bonus_map[raw_tag])
		if multiplier <= 1.0:
			continue
		var match_share: float = _enemy_share_for_key(enemy, StringName(String(raw_tag)))
		if match_share > 0.0:
			score += (multiplier - 1.0) * match_share * 2.5
	return score


static func _enemy_share_for_key(enemy: Dictionary, key: StringName) -> float:
	var shares: float = 0.0
	for group: String in ["unit_shares", "roles", "tags", "damage_types", "armor_types"]:
		var bucket: Dictionary = enemy.get(group, {}) as Dictionary
		shares = maxf(shares, _share(bucket, key))
	return shares


## Counter match ratio (0..1) for one candidate against the weighted enemy
## threat vector `{enemy_cav, enemy_ranged, enemy_siege, enemy_heavy}`.
static func threat_vector_match_ratio(info: Dictionary, threat_vector: Dictionary) -> float:
	if threat_vector.is_empty():
		return 0.0
	var e_cav: float = clampf(float(threat_vector.get(&"enemy_cav", 0.0)), 0.0, 1.0)
	var e_ranged: float = clampf(float(threat_vector.get(&"enemy_ranged", 0.0)), 0.0, 1.0)
	var e_siege: float = clampf(float(threat_vector.get(&"enemy_siege", 0.0)), 0.0, 1.0)
	var e_heavy: float = clampf(float(threat_vector.get(&"enemy_heavy", 0.0)), 0.0, 1.0)
	var role: StringName = info["role"] as StringName
	var tags: Array[StringName] = info["tags"] as Array[StringName]
	var damage_type: StringName = info["damage_type"] as StringName
	var unit_id: String = String(info["unit_id"]).to_lower()
	var bonus_map: Dictionary = info.get("bonus_damage_by_tag", {}) as Dictionary
	var anti_cavalry: bool = (
		tags.has(&"anti_cavalry")
		or unit_id.contains("spearman") or unit_id.contains("pikeman")
		or unit_id.contains("halberdier")
		or float(bonus_map.get("cavalry", 1.0)) > 1.0
	)
	var anti_heavy: bool = (
		tags.has(&"armor_piercing") or tags.has(&"crossbow") or tags.has(&"magic")
		or tags.has(&"blunt")
		or damage_type == &"blunt" or damage_type == &"magic"
		or damage_type == &"pierce" or damage_type == &"fire"
	)
	var is_cavalry: bool = role == &"cavalry" or tags.has(&"fast")
	var is_ranged: bool = role == &"ranged" or tags.has(&"bow") or tags.has(&"crossbow")
	var match_ratio: float = 0.0
	if anti_cavalry:
		match_ratio = maxf(match_ratio, e_cav)
	if anti_heavy:
		match_ratio = maxf(match_ratio, e_heavy)
	if is_cavalry:
		match_ratio = maxf(match_ratio, maxf(e_ranged, e_siege * 0.8))
	if is_ranged:
		match_ratio = maxf(match_ratio, e_ranged * 0.35 + e_siege * 0.25)
	if role == &"siege":
		match_ratio = maxf(match_ratio, e_siege * 0.4)
	return clampf(match_ratio, 0.0, 1.0)


## Base_Weight * (1.0 + 1.5 * Counter_Match_Ratio) threat-vector multiplier.
static func threat_vector_score_multiplier(info: Dictionary, threat_vector: Dictionary) -> float:
	return 1.0 + 1.5 * threat_vector_match_ratio(info, threat_vector)


## True when one observed category is dominant enough (default >50%) to force
## counter-composition production instead of seeded rotation.
static func threat_vector_dominant(threat_vector: Dictionary, threshold: float = 0.5) -> bool:
	for key: StringName in [&"enemy_cav", &"enemy_ranged", &"enemy_siege", &"enemy_heavy"]:
		if float(threat_vector.get(key, 0.0)) > threshold:
			return true
	return false


static func _weight_multiplier(info: Dictionary, weights: Dictionary) -> float:
	if weights.is_empty():
		return 1.0
	var unit_id: StringName = info["unit_id"] as StringName
	var role: StringName = info["role"] as StringName
	if weights.has(unit_id):
		return maxf(float(weights[unit_id]), 0.0)
	if weights.has(String(unit_id)):
		return maxf(float(weights[String(unit_id)]), 0.0)
	if weights.has(role):
		return maxf(float(weights[role]), 0.0)
	if weights.has(String(role)):
		return maxf(float(weights[String(role)]), 0.0)
	for tag: StringName in info["tags"] as Array[StringName]:
		if weights.has(tag):
			return maxf(float(weights[tag]), 0.0)
		var tag_text: String = String(tag)
		if weights.has(tag_text):
			return maxf(float(weights[tag_text]), 0.0)
	return 1.0


static func _share(map: Dictionary, key: StringName) -> float:
	var value: Variant = map.get(key)
	if value == null:
		value = map.get(String(key), 0.0)
	return clampf(float(value), 0.0, 1.0)


## True when an enemy entry carries explicit normalization overrides that make
## its candidate info differ from the shared definition-derived info.
static func _has_composition_overrides(entry: Dictionary) -> bool:
	for key: String in [
		"role", "damage_type", "armor_type", "tags", "cost", "bonus_damage_by_tag", "raw",
	]:
		if entry.has(key):
			return true
	return false


static func _normalize_candidate(source: Variant, definitions: Dictionary) -> Dictionary:
	var raw: Variant = source
	var explicit: Dictionary = {}
	var definition: Variant = null
	var unit_id: StringName = &""
	var count: float = 1.0
	if source is Dictionary:
		explicit = source as Dictionary
		raw = explicit.get("raw", source)
		definition = explicit.get("definition", null)
		unit_id = StringName(String(explicit.get("unit_id", &"")))
		count = float(explicit.get("count", 1.0))
	elif source is Object:
		definition = source
		raw = source
	elif source is String or source is StringName:
		unit_id = StringName(String(source))
	if definition == null and unit_id != &"":
		definition = definitions.get(unit_id, definitions.get(String(unit_id), null))
	var role: StringName = &""
	var tags: Array[StringName] = []
	var damage_type: StringName = &""
	var armor_type: StringName = &""
	var movement_domain: StringName = &""
	var cost: Dictionary = {}
	var bonus_map: Dictionary = {}
	if definition != null and definition is Object:
		var def_obj: Object = definition as Object
		if unit_id == &"":
			unit_id = _first_string_name(def_obj, ["unit_id"])
		role = _first_string_name(def_obj, ["role"])
		damage_type = _first_string_name(def_obj, ["damage_type"])
		armor_type = _first_string_name(def_obj, ["armor_type"])
		movement_domain = _first_string_name(def_obj, ["movement_domain"])
		tags = _string_name_list(def_obj.get("tags"))
		var def_cost: Variant = def_obj.call("get_cost") if def_obj.has_method("get_cost") else null
		if def_cost is Dictionary:
			cost = (def_cost as Dictionary).duplicate()
		var raw_bonus: Variant = def_obj.get("bonus_damage_by_tag")
		if raw_bonus is Dictionary:
			bonus_map = (raw_bonus as Dictionary).duplicate()
	if not explicit.is_empty():
		var explicit_role: StringName = StringName(String(explicit.get("role", &"")))
		if explicit_role != &"":
			role = explicit_role
		var explicit_damage: StringName = StringName(String(explicit.get("damage_type", &"")))
		if explicit_damage != &"":
			damage_type = explicit_damage
		var explicit_armor: StringName = StringName(String(explicit.get("armor_type", &"")))
		if explicit_armor != &"":
			armor_type = explicit_armor
		for tag: StringName in _string_name_list(explicit.get("tags")):
			if not tags.has(tag):
				tags.append(tag)
		if explicit.get("cost", null) is Dictionary:
			cost = (explicit.get("cost", {}) as Dictionary).duplicate()
		if explicit.get("bonus_damage_by_tag", null) is Dictionary:
			var explicit_bonus: Dictionary = explicit.get("bonus_damage_by_tag", {}) as Dictionary
			for key: Variant in explicit_bonus.keys():
				bonus_map[key] = explicit_bonus[key]
	var token: String = String(unit_id).to_lower()
	var last_dot: int = token.rfind(".")
	if last_dot >= 0:
		token = token.substr(last_dot + 1)
	if role == &"" and token != "":
		for hint: Dictionary in ROLE_TOKEN_HINTS:
			if token.find(String(hint["token"])) >= 0:
				role = hint["role"] as StringName
				break
	for keyword: String in TOKEN_TAG_HINTS.keys():
		if token.find(keyword) >= 0:
			for hint: StringName in TOKEN_TAG_HINTS[keyword] as Array[StringName]:
				if not tags.has(hint):
					tags.append(hint)
	if role != &"" and ROLE_DEFAULT_TAGS.has(role):
		for role_tag: StringName in ROLE_DEFAULT_TAGS[role] as Array[StringName]:
			if not tags.has(role_tag):
				tags.append(role_tag)
	# Default slash/light carry no counter signal and are not promoted to tags.
	if damage_type != &"" and damage_type != &"slash" and not tags.has(damage_type):
		tags.append(damage_type)
	if armor_type != &"" and armor_type != &"light" and not tags.has(armor_type):
		tags.append(armor_type)
	var is_naval: bool = movement_domain == &"naval" or role == &"naval" or NAVAL_TOKEN_HINTS.has(token)
	return {
		"unit_id": unit_id, "role": role, "tags": tags, "damage_type": damage_type,
		"armor_type": armor_type, "cost": cost, "bonus_damage_by_tag": bonus_map,
		"is_naval": is_naval, "count": count, "raw": raw, "definition": definition,
	}


static func _ensure_composition(enemy_composition: Variant, definitions: Dictionary) -> Dictionary:
	if enemy_composition is Array:
		return analyze_enemy_composition(enemy_composition as Array, definitions)
	if enemy_composition is Dictionary:
		var summary: Dictionary = enemy_composition as Dictionary
		if summary.has("roles") and summary.has("total"):
			return summary
	return analyze_enemy_composition([], definitions)


static func _definitions_from(context: Dictionary) -> Dictionary:
	var raw: Variant = context.get("definitions", null)
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		return raw as Dictionary
	return _default_definitions()


## Cached unit definitions loaded from `res://data/units` so callers may pass
## plain unit ids and still get real costs, roles and damage/armor types.
static func _default_definitions() -> Dictionary:
	if _default_definitions_loaded:
		return _default_definitions_cache
	_default_definitions_loaded = true
	_default_definitions_cache = {}
	var dir: DirAccess = DirAccess.open(DEFAULT_UNITS_DIRECTORY)
	if dir == null:
		return _default_definitions_cache
	for file_name: String in dir.get_files():
		if not file_name.ends_with(".tres"):
			continue
		var resource: Resource = load("%s/%s" % [DEFAULT_UNITS_DIRECTORY, file_name]) as Resource
		if resource == null:
			continue
		var key: Variant = resource.get("unit_id")
		if key is StringName and String(key) != "":
			_default_definitions_cache[key as StringName] = resource
	return _default_definitions_cache


static func _first_string_name(target: Object, names: Array[String]) -> StringName:
	for property_name: String in names:
		var value: Variant = target.get(property_name)
		if value is StringName and String(value) != "":
			return value as StringName
		if value is String and not (value as String).is_empty():
			return StringName(value as String)
	return &""


static func _string_name_list(value: Variant) -> Array[StringName]:
	var result: Array[StringName] = []
	if not (value is Array):
		return result
	for item: Variant in value as Array:
		if item is StringName or item is String:
			var text: StringName = StringName(String(item))
			if text != &"" and not result.has(text):
				result.append(text)
	return result


static func _to_shares(counts: Dictionary, total: float) -> Dictionary:
	var shares: Dictionary = {}
	if total <= 0.0:
		return shares
	for raw_key: Variant in counts.keys():
		var key: StringName = StringName(String(raw_key))
		shares[key] = float(counts[raw_key]) / total
	return shares


static func _dominant_unit_id(unit_counts: Dictionary) -> StringName:
	var best_id: StringName = &""
	var best_count: float = -1.0
	for raw_key: Variant in unit_counts.keys():
		var unit_id: StringName = StringName(String(raw_key))
		var count: float = float(unit_counts[raw_key])
		if count > best_count or (absf(count - best_count) <= 0.0001 and String(unit_id) < String(best_id)):
			best_count = count
			best_id = unit_id
	return best_id


static func _can_afford(cost: Dictionary, resources: Dictionary) -> bool:
	for raw_kind: Variant in cost.keys():
		var kind: String = String(raw_kind)
		var needed: int = maxi(int(cost[raw_kind]), 0)
		if needed <= 0:
			continue
		var have: Variant = resources.get(kind, resources.get(StringName(kind), 0))
		if int(have) < needed:
			return false
	return true


static func _get_counter_rules_script() -> GDScript:
	if _counter_rules_checked:
		return _counter_rules_script
	_counter_rules_checked = true
	_counter_rules_script = null
	_counter_rules_methods.clear()
	if not ResourceLoader.exists(COUNTER_RULES_PATH):
		return null
	var resource: Resource = load(COUNTER_RULES_PATH) as Resource
	if not (resource is GDScript):
		return null
	_counter_rules_script = resource as GDScript
	for info: Dictionary in _counter_rules_script.get_script_method_list():
		_counter_rules_methods[String(info.get("name", ""))] = info
	return _counter_rules_script


## Clears the cached CounterRules script probe (tests / hot reload).
static func reset_counter_rules_cache() -> void:
	_counter_rules_checked = false
	_counter_rules_script = null
	_counter_rules_methods.clear()


## Calls a static CounterRules method only when its declared parameter count
## and VTypes accept [param args], so an incompatible future signature safely
## falls back to heuristics instead of raising a type error.
static func _safe_static_call(method_name: String, args: Array) -> Dictionary:
	var script: GDScript = _get_counter_rules_script()
	if script == null or not _counter_rules_methods.has(method_name):
		return {"ok": false, "value": null}
	var info: Dictionary = _counter_rules_methods[method_name] as Dictionary
	var declared_args: Array = info.get("args", []) as Array
	var flags: int = int(info.get("flags", 0))
	var is_vararg: bool = (flags & METHOD_FLAG_VARARG) != 0
	if args.size() < declared_args.size() or (not is_vararg and args.size() > declared_args.size()):
		return {"ok": false, "value": null}
	for index: int in range(declared_args.size()):
		var arg_info: Dictionary = declared_args[index] as Dictionary
		var declared_type: int = int(arg_info.get("type", 0))
		if declared_type != 0 and declared_type != typeof(args[index]):
			return {"ok": false, "value": null}
	return {"ok": true, "value": script.callv(method_name, args)}


static func _candidate_summary(info: Dictionary) -> Dictionary:
	return {
		"unit_id": info["unit_id"], "role": info["role"], "tags": info["tags"],
		"damage_type": info["damage_type"], "armor_type": info["armor_type"],
		"bonus_damage_by_tag": info["bonus_damage_by_tag"], "display_name": String(info["unit_id"]),
	}


## Synthetic target dictionary fed to duck-typed CounterRules: merges enemy
## role and tag shares so tag bonuses keyed by role/tag names can match.
static func _enemy_target_summary(enemy: Dictionary) -> Dictionary:
	var target_tags: Array[StringName] = []
	var roles: Dictionary = enemy.get("roles", {}) as Dictionary
	var role_keys: Array[StringName] = []
	for raw_key: Variant in roles.keys():
		role_keys.append(StringName(String(raw_key)))
	role_keys.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	var tag_keys: Array[StringName] = []
	var etags: Dictionary = enemy.get("tags", {}) as Dictionary
	for raw_key: Variant in etags.keys():
		tag_keys.append(StringName(String(raw_key)))
	tag_keys.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for key: StringName in role_keys + tag_keys:
		if not target_tags.has(key):
			target_tags.append(key)
	return {
		"display_name": "EnemyForce",
		"tags": target_tags,
		"armor_type": _dominant_key(enemy.get("armor_types", {}) as Dictionary),
		"damage_type": _dominant_key(enemy.get("damage_types", {}) as Dictionary),
	}


static func _dominant_key(shares: Dictionary) -> StringName:
	var best_key: StringName = &""
	var best_share: float = -1.0
	for raw_key: Variant in shares.keys():
		var key: StringName = StringName(String(raw_key))
		var share: float = float(shares[raw_key])
		if share > best_share or (absf(share - best_share) <= 0.0001 and String(key) < String(best_key)):
			best_share = share
			best_key = key
	return best_key


static func _counter_rules_bonus(info: Dictionary, enemy: Dictionary, _context: Dictionary) -> float:
	return _counter_rules_bonus_prepared(_candidate_summary(info), _enemy_target_summary(enemy))


static func _counter_rules_bonus_prepared(
	candidate_summary: Dictionary, enemy_summary: Dictionary
) -> float:
	var outcome: Dictionary = _safe_static_call(
		"get_counter_multiplier", [candidate_summary, enemy_summary, {}]
	)
	if not bool(outcome.get("ok", false)):
		return 0.0
	var value: Variant = outcome.get("value", null)
	if not (value is Dictionary):
		return 0.0
	var multiplier: Variant = (value as Dictionary).get("multiplier", null)
	if not (multiplier is float or multiplier is int):
		return 0.0
	var numeric: float = float(multiplier)
	if not is_finite(numeric):
		return 0.0
	if numeric > 1.0:
		return clampf((numeric - 1.0) * 2.0, 0.0, 3.0)
	if numeric < 0.85:
		return -clampf((1.0 - numeric) * 1.0, 0.0, 1.5)
	return 0.0


static func _counter_rules_picks(
	enemy: Dictionary, infos: Array[Dictionary], enemy_summary: Dictionary = {}
) -> Array[StringName]:
	var picks: Array[StringName] = []
	if infos.is_empty() or float(enemy.get("total", 0.0)) <= 0.0:
		return picks
	var attacker_summaries: Array = []
	for info: Dictionary in infos:
		attacker_summaries.append(_candidate_summary(info))
	if enemy_summary.is_empty():
		enemy_summary = _enemy_target_summary(enemy)
	var outcome: Dictionary = _safe_static_call(
		"get_counter_units", [enemy_summary, attacker_summaries, {}]
	)
	if not bool(outcome.get("ok", false)):
		return picks
	var value: Variant = outcome.get("value", null)
	if not (value is Array):
		return picks
	for item: Variant in value as Array:
		if not (item is Dictionary):
			continue
		var entry: Dictionary = item as Dictionary
		var raw_id: Variant = entry.get("id", &"")
		var id: StringName = StringName(String(raw_id))
		var multiplier: float = float(entry.get("multiplier", 1.0))
		if id != &"" and multiplier >= 1.15 and not picks.has(id):
			picks.append(id)
		if picks.size() >= 8:
			break
	return picks
