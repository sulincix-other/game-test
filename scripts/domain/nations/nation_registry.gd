class_name NationRegistry
extends RefCounted
## Loads, caches and validates the authored [NationDefinition] resources and
## resolves nation choices (explicit id or random) deterministically.
##
## [constant NATION_FILES] is the single source of truth for nation files and
## their file order; the content validator discovers it automatically. Shared
## content (everything not listed in a nation's unique units/buildings) stays
## available to every nation; nation-unique content is owned by exactly one
## nation and unlocks at the age declared in its definition.

const NATION_FILES: Dictionary = {
	&"nation.aurelith": "res://data/nations/aurelith.tres",
	&"nation.ironvale": "res://data/nations/ironvale.tres",
	&"nation.thornwood": "res://data/nations/thornwood.tres",
	&"nation.dunescar": "res://data/nations/dunescar.tres",
}
const DEFAULT_PLAYER_NATION_ID: StringName = &"nation.aurelith"
const DEFAULT_ENEMY_NATION_ID: StringName = &"nation.ironvale"
## Choice token meaning "roll a random nation" (also accepted as "nation.random").
const RANDOM_CHOICE: StringName = &"random"

static var _nation_cache: Dictionary = {}


## All valid nation definitions keyed by nation id in authored file order.
static func get_nation_definitions() -> Dictionary:
	if _nation_cache.is_empty():
		_nation_cache = _load_all(NATION_FILES)
	return _nation_cache


## Definition for [param id], or null when unknown.
static func get_nation_definition(id: StringName) -> NationDefinition:
	return get_nation_definitions().get(id) as NationDefinition


## Nation ids in deterministic authored order.
static func get_nation_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for nation_id: StringName in NATION_FILES.keys():
		if _nation_cache.is_empty() or _nation_cache.has(nation_id):
			ids.append(nation_id)
	return ids


static func get_default_player_nation_id() -> StringName:
	return DEFAULT_PLAYER_NATION_ID


static func get_default_enemy_nation_id() -> StringName:
	return DEFAULT_ENEMY_NATION_ID


## Picks a nation id uniformly at random. A null [param rng] uses a fresh
## randomized generator; passing a seeded one makes the roll reproducible.
static func get_random_nation_id(rng: RandomNumberGenerator = null) -> StringName:
	var ids: Array[StringName] = get_nation_ids()
	if ids.is_empty():
		return &""
	var generator: RandomNumberGenerator = rng
	if generator == null:
		generator = RandomNumberGenerator.new()
		generator.randomize()
	return ids[generator.randi_range(0, ids.size() - 1)]


## Resolves a nation choice: empty/&"random" rolls a random nation, a valid id
## (or short name such as "aurelith") is kept, anything else falls back to the
## default player nation.
static func resolve_nation_id(choice: StringName, rng: RandomNumberGenerator = null) -> StringName:
	var raw: String = String(choice).strip_edges().to_lower()
	if raw.is_empty() or raw == "random" or raw == "nation.random":
		return get_random_nation_id(rng)
	var normalized: StringName = normalize_choice(choice)
	if get_nation_definition(normalized) != null:
		return normalized
	return get_default_player_nation_id()


## Normalizes a raw choice into a valid nation id, [constant RANDOM_CHOICE] for
## empty/"random"/"nation.random", or &"" when the choice is invalid.
static func normalize_choice(raw: Variant) -> StringName:
	if raw == null:
		return &""
	var raw_type: int = typeof(raw)
	if raw_type != TYPE_STRING and raw_type != TYPE_STRING_NAME:
		return &""
	var text: String = String(raw).strip_edges().to_lower()
	if text.is_empty() or text == "random" or text == "nation.random":
		return RANDOM_CHOICE
	var candidate: StringName = StringName(text) if text.begins_with("nation.") else StringName("nation.%s" % text)
	if get_nation_definition(candidate) != null:
		return candidate
	return &""


## True when [param choice] asks for a random nation roll.
static func is_random_choice(choice: Variant) -> bool:
	return normalize_choice(choice) == RANDOM_CHOICE


## Nation owning [param item_id], or null when the item is shared content.
static func get_item_owner_nation(item_id: StringName) -> NationDefinition:
	if String(item_id).strip_edges().is_empty():
		return null
	for raw_definition: Variant in get_nation_definitions().values():
		var definition: NationDefinition = raw_definition as NationDefinition
		if definition != null and definition.owns_unique_item(item_id):
			return definition
	return null


static func is_nation_unique_item(item_id: StringName) -> bool:
	return get_item_owner_nation(item_id) != null


## Every nation-unique unit id in nation order, then declared unit order.
static func get_all_unique_unit_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for raw_definition: Variant in get_nation_definitions().values():
		var definition: NationDefinition = raw_definition as NationDefinition
		if definition != null:
			ids.append_array(definition.unique_units)
	return ids


## Every nation-unique building id in nation order, then declared order.
static func get_all_unique_building_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for raw_definition: Variant in get_nation_definitions().values():
		var definition: NationDefinition = raw_definition as NationDefinition
		if definition != null:
			ids.append_array(definition.unique_buildings)
	return ids


## Cross-content validation. Empty arguments fall back to the loaded registries.
## Checks: every definition valid and keyed by its id, unique units/buildings
## exist in the content registry, no item is claimed by two nations, every
## unique item declares a valid unlock age, no nation-unique item appears in an
## age unlock list, no shared building trains a nation-unique unit, unique
## buildings only train their own nation's unique units and every unique unit
## has a trainer among its nation's unique buildings.
static func validate_registry(
	definitions: Dictionary = {},
	unit_definitions: Dictionary = {},
	building_definitions: Dictionary = {},
	age_definitions: Dictionary = {}
) -> PackedStringArray:
	var errors := PackedStringArray()
	var nations: Dictionary = definitions if not definitions.is_empty() else get_nation_definitions()
	var units: Dictionary = unit_definitions if not unit_definitions.is_empty() else SkirmishContentRegistry.get_unit_definitions()
	var buildings: Dictionary = building_definitions if not building_definitions.is_empty() else SkirmishContentRegistry.get_building_definitions()
	var ages: Dictionary = age_definitions if not age_definitions.is_empty() else SkirmishContentRegistry.get_age_definitions()
	if nations.is_empty():
		errors.append("no nation definitions are configured.")
		return errors
	# 1. Every file in NATION_FILES must have loaded.
	if definitions.is_empty():
		for raw_id: StringName in NATION_FILES.keys():
			if not nations.has(raw_id):
				errors.append("nation '%s' is missing or failed validation." % String(raw_id))
	# 2. Per-definition validity, key/id agreement and item ownership.
	var owner_by_item: Dictionary = {}
	var unit_owners: Dictionary = {}
	var building_owners: Dictionary = {}
	for raw_key: Variant in nations.keys():
		var key_text: String = String(raw_key)
		var raw_definition: Variant = nations[raw_key]
		if not (raw_definition is NationDefinition):
			errors.append("nation '%s' is not a NationDefinition." % key_text)
			continue
		var definition: NationDefinition = raw_definition as NationDefinition
		var id_text: String = String(definition.nation_id)
		if key_text != id_text:
			errors.append("nation key '%s' does not match nation_id '%s'." % [key_text, id_text])
		for message: String in definition.validate():
			errors.append("nation '%s': %s" % [id_text, message])
		for unit_id: StringName in definition.unique_units:
			_check_unique_claim("unit", unit_id, id_text, owner_by_item, unit_owners, units, errors)
		for building_id: StringName in definition.unique_buildings:
			_check_unique_claim("building", building_id, id_text, owner_by_item, building_owners, buildings, errors)
	# 3. Unlock ages: each unique item must declare one valid age present in data.
	var unlock_table: Dictionary = _build_age_unlock_table(ages)
	for raw_key: Variant in nations.keys():
		var definition: NationDefinition = nations[raw_key] as NationDefinition
		if definition == null:
			continue
		for item_id: StringName in definition.get_all_unique_ids():
			if not _has_unlock_age_key(definition, item_id):
				errors.append("nation '%s': unique item '%s' has no unique_unlock_ages entry." % [String(definition.nation_id), String(item_id)])
				continue
			var age_id: StringName = definition.get_unlock_age_id(item_id)
			if not ages.is_empty() and not ages.has(age_id):
				errors.append("nation '%s': unique item '%s' unlocks in unknown age '%s'." % [String(definition.nation_id), String(item_id), String(age_id)])
			if unlock_table.has(item_id):
				errors.append("nation-unique item '%s' must not be listed in age '%s' unlock lists." % [String(item_id), String(unlock_table[item_id])])
	# 4. Trainer relationships: unique units are trained only by own unique building(s).
	for raw_key: Variant in nations.keys():
		var definition: NationDefinition = nations[raw_key] as NationDefinition
		if definition == null:
			continue
		for building_id: StringName in definition.unique_buildings:
			var building_def: BuildingDefinition = buildings.get(building_id) as BuildingDefinition
			if building_def == null:
				continue
			for trained_id: StringName in building_def.trains:
				if definition.unique_units.has(trained_id):
					continue
				errors.append("unique building '%s' trains '%s' which is not a unique unit of nation '%s'." % [
					String(building_id), String(trained_id), String(definition.nation_id),
				])
		for unit_id: StringName in definition.unique_units:
			if not units.has(unit_id):
				continue
			var has_trainer: bool = false
			for building_id: StringName in definition.unique_buildings:
				var building_def: BuildingDefinition = buildings.get(building_id) as BuildingDefinition
				if building_def != null and building_def.trains.has(unit_id):
					has_trainer = true
					break
			if not has_trainer:
				errors.append("unique unit '%s' of nation '%s' is not trained by any of its unique buildings." % [
					String(unit_id), String(definition.nation_id),
				])
	for building_id: StringName in buildings.keys():
		if building_owners.has(building_id):
			continue
		var building_def: BuildingDefinition = buildings[building_id] as BuildingDefinition
		if building_def == null:
			continue
		for trained_id: StringName in building_def.trains:
			if unit_owners.has(trained_id):
				errors.append("shared building '%s' trains nation-unique unit '%s'." % [
					String(building_id), String(trained_id),
				])
	return errors


static func _check_unique_claim(
	label: String,
	item_id: StringName,
	nation_text: String,
	owner_by_item: Dictionary,
	kind_owners: Dictionary,
	definitions: Dictionary,
	errors: PackedStringArray
) -> void:
	if String(item_id).strip_edges().is_empty():
		return
	if owner_by_item.has(item_id):
		errors.append("%s '%s' is claimed by both '%s' and '%s'." % [
			label, String(item_id), String(owner_by_item[item_id]), nation_text,
		])
	else:
		owner_by_item[item_id] = nation_text
	kind_owners[item_id] = nation_text
	if not definitions.has(item_id):
		errors.append("nation '%s' declares unknown %s '%s'." % [nation_text, label, String(item_id)])


static func _has_unlock_age_key(definition: NationDefinition, item_id: StringName) -> bool:
	for raw_key: Variant in definition.unique_unlock_ages.keys():
		if StringName(String(raw_key)) == item_id:
			return true
	return false


static func _build_age_unlock_table(ages: Dictionary) -> Dictionary:
	var table: Dictionary = {}
	for raw_age: Variant in ages.values():
		var age: AgeDefinition = raw_age as AgeDefinition
		if age == null:
			continue
		for item_id: StringName in age.unlocked_units:
			table[item_id] = age.age_id
		for item_id: StringName in age.unlocked_buildings:
			table[item_id] = age.age_id
		for item_id: StringName in age.unlocked_technologies:
			table[item_id] = age.age_id
	return table


static func _load_all(paths: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for id: StringName in paths.keys():
		var path: String = String(paths[id])
		var resource: Resource = null
		if ResourceLoader.exists(path):
			resource = load(path) as Resource
		if resource == null or not (resource is NationDefinition):
			push_error("NationRegistry: missing NationDefinition at %s." % path)
			continue
		var definition: NationDefinition = resource as NationDefinition
		var errors: PackedStringArray = definition.validate()
		if not errors.is_empty():
			push_error("NationRegistry: invalid NationDefinition at %s: %s" % [path, "; ".join(errors)])
			continue
		if definition.nation_id != id:
			push_error("NationRegistry: id mismatch in %s (%s != %s)." % [path, String(definition.nation_id), String(id)])
			continue
		result[id] = definition
	return result
