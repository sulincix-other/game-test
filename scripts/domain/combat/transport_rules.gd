class_name TransportRules
extends RefCounted
## Pure, renderer-free rules for naval troop transports.
##
## Cargo rules:
## - Only land units may board. Naval units and heroes are rejected (the world
##   also rejects hero units through their `is_hero` meta flag).
## - Siege weapons are rejected by role `siege`, siege tags or explicit siege
##   unit ids (catapult, trebuchet, battering ram, ballista, scorpion, bombard,
##   fire thrower). Every other land unit (workers, infantry, ranged, cavalry
##   and support) may board.
## - Capacity comes from the ship's authored [member UnitDefinition.transport_capacity]
##   (Troop Transport starts at 5). Legacy ships without an authored capacity
##   keep 4 slots for backward compatibility. Researched technologies add
##   [member TechnologyDefinition.transport_capacity_bonus] additively and the
##   final capacity is clamped to [constant MAX_TRANSPORT_CAPACITY] (20).

const BASE_TRANSPORT_CAPACITY: int = 5
const LEGACY_SHIP_TRANSPORT_CAPACITY: int = 4
const MAX_TRANSPORT_CAPACITY: int = 20
const NAVAL_DOMAIN: StringName = &"naval"
const SIEGE_ROLE: StringName = &"siege"
const HERO_ROLE: StringName = &"hero"
const SIEGE_TAG: StringName = &"siege"
const TRANSPORT_TAG: StringName = &"transport"
const HERO_TAG: StringName = &"hero"
## Non-siege-role tags that still mark a siege engine (mirrors SiegeRules).
const SIEGE_WEAPON_TAGS: Array[StringName] = [&"siege", &"ram", &"bombard", &"artillery", &"sunder"]
## Explicit fallback list of authored siege unit ids (defensive if tags/role drift).
const SIEGE_UNIT_IDS: Array[StringName] = [
	&"unit.catapult",
	&"unit.trebuchet",
	&"unit.battering_ram",
	&"unit.ballista",
	&"unit.scorpion",
	&"unit.bombard",
	&"unit.fire_thrower",
]


## True when [param definition] is a ship (movement_domain `naval` or role `naval`).
static func is_naval(definition: Variant) -> bool:
	if definition == null:
		return false
	var domain: StringName = _read_string_name(_read_field(definition, "movement_domain", &""))
	if domain != &"":
		return domain == NAVAL_DOMAIN
	return _read_string_name(_read_field(definition, "role", &"")) == NAVAL_DOMAIN


## True when [param definition] is a dedicated troop transport ship.
static func is_transport_ship(definition: Variant) -> bool:
	if definition == null or not is_naval(definition):
		return false
	if get_authored_capacity(definition) > 0:
		return true
	return get_tags(definition).has(TRANSPORT_TAG)


## True when [param definition] is a siege weapon and cannot board transports.
static func is_siege_weapon(definition: Variant) -> bool:
	if definition == null:
		return false
	if _read_string_name(_read_field(definition, "role", &"")) == SIEGE_ROLE:
		return true
	for tag: StringName in get_tags(definition):
		if SIEGE_WEAPON_TAGS.has(tag):
			return true
	var unit_id: StringName = _read_string_name(_read_field(definition, "unit_id", &""))
	return SIEGE_UNIT_IDS.has(unit_id)


## True when [param definition] may board a transport ship: a land unit that is
## neither naval, a hero nor a siege weapon.
static func can_embark_unit(definition: Variant) -> bool:
	if definition == null:
		return false
	if is_naval(definition):
		return false
	if is_siege_weapon(definition):
		return false
	var role: StringName = _read_string_name(_read_field(definition, "role", &""))
	var domain: StringName = _read_string_name(_read_field(definition, "movement_domain", &""))
	if role == &"" and domain == &"":
		return false
	if role == HERO_ROLE:
		return false
	for tag: StringName in get_tags(definition):
		if tag == HERO_TAG:
			return false
	var hero_id: Variant = _read_field(definition, "hero_id", null)
	if hero_id != null and not String(hero_id).strip_edges().is_empty():
		return false
	return true


## Authored [member UnitDefinition.transport_capacity] as a safe non-negative int.
static func get_authored_capacity(definition: Variant) -> int:
	var raw: Variant = _read_field(definition, "transport_capacity", 0)
	if raw is int or raw is float:
		var value: int = int(raw)
		return clampi(value, 0, MAX_TRANSPORT_CAPACITY)
	return 0


## Base slots for [param definition] before researched bonuses: 0 for non-ships,
## the authored capacity (at least [constant BASE_TRANSPORT_CAPACITY] for a
## transport-tagged hull) or [constant LEGACY_SHIP_TRANSPORT_CAPACITY] for old ships.
static func get_base_capacity(definition: Variant) -> int:
	if definition == null or not is_naval(definition):
		return 0
	var authored: int = get_authored_capacity(definition)
	if get_tags(definition).has(TRANSPORT_TAG) and authored <= 0:
		return BASE_TRANSPORT_CAPACITY
	if authored > 0:
		return authored
	return LEGACY_SHIP_TRANSPORT_CAPACITY


## Final capacity for a base of [param base_capacity] plus [param researched_bonus].
## Non-ships (base <= 0) stay at 0; bonuses are additive and clamped to the cap.
static func get_capacity(base_capacity: int, researched_bonus: int = 0) -> int:
	if base_capacity <= 0:
		return 0
	var bonus: int = maxi(researched_bonus, 0)
	return clampi(base_capacity + bonus, 0, MAX_TRANSPORT_CAPACITY)


## Convenience wrapper: final capacity for [param definition] with a bonus.
static func get_ship_capacity(definition: Variant, researched_bonus: int = 0) -> int:
	return get_capacity(get_base_capacity(definition), researched_bonus)


## Remaining free slots for [param current_passengers] aboard [param capacity].
static func get_free_slots(capacity: int, current_passengers: int) -> int:
	return maxi(capacity - maxi(current_passengers, 0), 0)


## True when another passenger fits in [param capacity] at [param current_passengers].
static func can_board(current_passengers: int, capacity: int) -> bool:
	return get_free_slots(capacity, current_passengers) > 0


## Sums [member TechnologyDefinition.transport_capacity_bonus] over researched
## tech ids (or direct TechnologyDefinition entries), counting duplicates once
## and ignoring unknown/invalid entries. When [param definitions] is empty the
## authored registry resolves the ids; pass an explicit map for pure tests.
static func capacity_bonus_from_technologies(tech_ids: Array, definitions: Dictionary = {}) -> int:
	var total: int = 0
	var applied: Dictionary = {}
	for raw_entry: Variant in tech_ids:
		if raw_entry == null:
			continue
		if raw_entry is TechnologyDefinition:
			var direct: TechnologyDefinition = raw_entry as TechnologyDefinition
			var direct_id: StringName = direct.tech_id
			if String(direct_id).strip_edges() != "":
				if applied.has(direct_id):
					continue
				applied[direct_id] = true
			total += _sanitize_bonus(direct.transport_capacity_bonus)
			continue
		var tech_id: StringName = _read_string_name(raw_entry)
		if String(tech_id).strip_edges().is_empty() or applied.has(tech_id):
			continue
		applied[tech_id] = true
		var definition: TechnologyDefinition = null
		if definitions.has(tech_id):
			definition = definitions.get(tech_id) as TechnologyDefinition
		elif definitions.has(String(tech_id)):
			definition = definitions.get(String(tech_id)) as TechnologyDefinition
		elif definitions.is_empty():
			definition = SkirmishContentRegistry.get_technology_definition(tech_id)
		if definition != null:
			total += _sanitize_bonus(definition.transport_capacity_bonus)
	return clampi(total, 0, MAX_TRANSPORT_CAPACITY)


## Duplicate-free copy of the definition's tags as lower-case StringNames.
static func get_tags(definition: Variant) -> Array[StringName]:
	var result: Array[StringName] = []
	var raw: Variant = _read_field(definition, "tags", [])
	if raw is Array:
		for item: Variant in (raw as Array):
			var tag: StringName = _read_string_name(item)
			if tag != &"" and not result.has(tag):
				result.append(tag)
	return result


static func _sanitize_bonus(value: int) -> int:
	return clampi(value, 0, MAX_TRANSPORT_CAPACITY)


static func _read_field(definition: Variant, key: String, fallback: Variant) -> Variant:
	if definition == null:
		return fallback
	if definition is Dictionary:
		var dict: Dictionary = definition as Dictionary
		if dict.has(key):
			return dict[key]
		if dict.has(StringName(key)):
			return dict[StringName(key)]
		return fallback
	if definition is Object:
		var value: Variant = (definition as Object).get(key)
		if value != null:
			return value
	return fallback


static func _read_string_name(value: Variant) -> StringName:
	if value is StringName:
		return value as StringName
	if value is String:
		return StringName((value as String).strip_edges().to_lower())
	return &""
