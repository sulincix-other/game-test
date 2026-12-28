class_name HeroAbilityTree
extends RefCounted
## Level-gated active ability tree for one hero definition.
##
## Ability ids (`ability.*`) come from [member HeroDefinition.ability_ids] and are
## unlocked at levels derived from (in priority order): explicit overrides passed
## to [method configure], the ability definition's own `unlock_level` when it
## exposes one, or [constant DEFAULT_UNLOCK_LEVELS] by list order.
##
## Definitions under `res://data/abilities/` are resolved by scanning the folder
## and duck-typing each loaded resource (`get_resource_id()`, `ability_id`,
## `is_valid()`, `get_display_name()`). Missing or broken files never crash; the
## entry stays listed and is reported through [method get_missing_ability_ids].

const ABILITY_DIRECTORY: String = "res://data/abilities"
const DEFAULT_UNLOCK_LEVELS: Array[int] = [1, 2, 3, 5, 7, 9]
const MIN_LEVEL: int = 1


var _definition: HeroDefinition = null
var _entries: Array[Dictionary] = []
var _library: Dictionary = {}


## Builds the tree for [param definition]. [param overrides] may map either
## `ability_id -> unlock_level` or `level -> Array[ability_id]`; [param ability_library]
## is an optional `ability_id -> Resource` dictionary (auto-scanned when null).
func configure(
	definition: HeroDefinition,
	overrides: Dictionary = {},
	ability_library: Variant = null
) -> void:
	_definition = definition
	_entries.clear()
	_library = _resolve_library(ability_library)
	var max_level: int = _get_max_level()
	var id_levels: Dictionary = {}
	var order: Array[StringName] = []
	_collect_ability_ids(definition, order, id_levels)
	_apply_overrides(overrides, order, id_levels)

	for index: int in range(order.size()):
		var ability_id: StringName = order[index]
		var unlock_level: int = _resolve_unlock_level(ability_id, index, id_levels, max_level)
		var entry: Dictionary = _build_entry(ability_id, unlock_level)
		entry["order"] = index
		_entries.append(entry)
	_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var level_a: int = int(a.get("unlock_level", 1))
		var level_b: int = int(b.get("unlock_level", 1))
		if level_a == level_b:
			return int(a.get("order", 0)) < int(b.get("order", 0))
		return level_a < level_b
	)


func get_definition() -> HeroDefinition:
	return _definition


func get_max_level() -> int:
	return _get_max_level()


func get_ability_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry: Dictionary in _entries:
		ids.append(entry["ability_id"] as StringName)
	return ids


## Snapshot of every entry: ability_id, unlock_level, unlocked_at_max_level,
## verified, display_name, description, kind.
func get_entries() -> Array[Dictionary]:
	return _entries.duplicate(true)


func has_ability(ability_id: StringName) -> bool:
	return not _find_entry(ability_id).is_empty()


## Level at which [param ability_id] unlocks, or 0 when not part of this tree.
func get_unlock_level(ability_id: StringName) -> int:
	var entry: Dictionary = _find_entry(ability_id)
	if entry.is_empty():
		return 0
	return int(entry.get("unlock_level", 0))


func is_unlocked(ability_id: StringName, level: int) -> bool:
	var unlock_level: int = get_unlock_level(ability_id)
	return unlock_level > 0 and level >= unlock_level


## True when the ability id resolved to a valid definition resource.
func is_verified(ability_id: StringName) -> bool:
	var entry: Dictionary = _find_entry(ability_id)
	if entry.is_empty():
		return false
	return bool(entry.get("verified", false))


func get_ability_definition(ability_id: StringName) -> Resource:
	var value: Variant = _library.get(ability_id)
	return value as Resource if value is Resource else null


func get_unlocked_abilities(level: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry: Dictionary in _entries:
		if level >= int(entry.get("unlock_level", 0)):
			ids.append(entry["ability_id"] as StringName)
	return ids


func get_locked_abilities(level: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry: Dictionary in _entries:
		if level < int(entry.get("unlock_level", 0)):
			ids.append(entry["ability_id"] as StringName)
	return ids


## Abilities whose unlock level is exactly [param level].
func get_abilities_unlocked_at(level: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry: Dictionary in _entries:
		if int(entry.get("unlock_level", 0)) == level:
			ids.append(entry["ability_id"] as StringName)
	return ids


## Abilities crossed when levelling from [param previous_level] to [param new_level].
func get_newly_unlocked(previous_level: int, new_level: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	if new_level <= previous_level:
		return ids
	for entry: Dictionary in _entries:
		var unlock_level: int = int(entry.get("unlock_level", 0))
		if unlock_level > previous_level and unlock_level <= new_level:
			ids.append(entry["ability_id"] as StringName)
	return ids


## Ability ids whose definition resource is missing or invalid.
func get_missing_ability_ids() -> Array[StringName]:
	var missing: Array[StringName] = []
	for entry: Dictionary in _entries:
		if not bool(entry.get("verified", false)):
			missing.append(entry["ability_id"] as StringName)
	return missing


## Validation report: structural problems plus unresolved ability definitions.
func validate_ability_ids() -> PackedStringArray:
	var errors := PackedStringArray()
	var seen: Dictionary = {}
	for entry: Dictionary in _entries:
		var ability_id: StringName = entry["ability_id"] as StringName
		var label: String = String(ability_id)
		if label.strip_edges().is_empty():
			errors.append("ability_ids must not contain empty ids.")
			continue
		if seen.has(ability_id):
			errors.append("duplicate ability id '%s'." % label)
		seen[ability_id] = true
		var unlock_level: int = int(entry.get("unlock_level", 0))
		if unlock_level < MIN_LEVEL or unlock_level > _get_max_level():
			errors.append("ability '%s' unlock level %d is outside 1..%d." % [label, unlock_level, _get_max_level()])
		if not bool(entry.get("verified", false)):
			errors.append("ability definition for '%s' was not found or is invalid." % label)
	return errors


## Scans [param directory] for `.tres` resources and indexes them by duck-typed id.
## Load failures are skipped so parallel content work can never crash a parse.
static func load_ability_library(directory: String = ABILITY_DIRECTORY) -> Dictionary:
	var library: Dictionary = {}
	var dir: DirAccess = DirAccess.open(directory)
	if dir == null:
		return library
	dir.list_dir_begin()
	var entry_name: String = dir.get_next()
	while entry_name != "":
		if not dir.current_is_dir() and entry_name.ends_with(".tres"):
			var path: String = "%s/%s" % [directory, entry_name]
			if ResourceLoader.exists(path):
				var resource: Resource = ResourceLoader.load(path) as Resource
				if resource != null:
					var ability_id: StringName = _duck_resource_id(resource)
					if ability_id != &"" and _is_valid_resource(resource):
						library[ability_id] = resource
		entry_name = dir.get_next()
	dir.list_dir_end()
	return library


func _resolve_library(ability_library: Variant) -> Dictionary:
	var library: Dictionary = {}
	if ability_library is Dictionary:
		var source: Dictionary = ability_library as Dictionary
		for raw_key: Variant in source.keys():
			var value: Variant = source[raw_key]
			if value is Resource and _is_valid_resource(value as Resource):
				var item_id: StringName = _duck_resource_id(value as Resource)
				if item_id != &"":
					library[item_id] = value
		return library
	if ability_library is Array:
		for item: Variant in ability_library as Array:
			if item is Resource and _is_valid_resource(item as Resource):
				var item_id: StringName = _duck_resource_id(item as Resource)
				if item_id != &"":
					library[item_id] = item
		return library
	return load_ability_library()


func _collect_ability_ids(definition: HeroDefinition, order: Array[StringName], id_levels: Dictionary) -> void:
	if definition == null:
		return
	var raw: Variant = definition.get("ability_ids")
	if not (raw is Array):
		return
	for item: Variant in raw as Array:
		if not (item is StringName or item is String):
			continue
		var ability_id: StringName = StringName(item)
		if ability_id == &"" or order.has(ability_id):
			continue
		order.append(ability_id)


func _apply_overrides(overrides: Dictionary, order: Array[StringName], id_levels: Dictionary) -> void:
	for raw_key: Variant in overrides.keys():
		var raw_value: Variant = overrides[raw_key]
		if (raw_key is int or raw_key is float) and raw_value is Array:
			var level: int = int(raw_key)
			for item: Variant in raw_value as Array:
				if not (item is StringName or item is String):
					continue
				var ability_id: StringName = StringName(item)
				if ability_id == &"":
					continue
				if not order.has(ability_id):
					order.append(ability_id)
				id_levels[ability_id] = level
		elif (raw_key is StringName or raw_key is String) and (raw_value is int or raw_value is float):
			var ability_id: StringName = StringName(raw_key)
			if ability_id == &"":
				continue
			if not order.has(ability_id):
				order.append(ability_id)
			id_levels[ability_id] = int(raw_value)


func _resolve_unlock_level(ability_id: StringName, index: int, id_levels: Dictionary, max_level: int) -> int:
	var explicit: Variant = id_levels.get(ability_id)
	if explicit is int:
		return clampi(int(explicit), MIN_LEVEL, max_level)
	var definition: Resource = get_ability_definition(ability_id)
	if definition != null:
		var declared: Variant = definition.get("unlock_level")
		if (declared is int or declared is float) and int(declared) > 0:
			return clampi(int(declared), MIN_LEVEL, max_level)
	if index < DEFAULT_UNLOCK_LEVELS.size():
		return clampi(DEFAULT_UNLOCK_LEVELS[index], MIN_LEVEL, max_level)
	return max_level


func _build_entry(ability_id: StringName, unlock_level: int) -> Dictionary:
	var definition: Resource = get_ability_definition(ability_id)
	var verified: bool = definition != null and _is_valid_resource(definition)
	var display_name: String = String(ability_id)
	var description: String = ""
	var kind: StringName = &"ability"
	if definition != null:
		if definition.has_method("get_display_name"):
			var name_value: Variant = definition.call("get_display_name")
			if name_value is String and not (name_value as String).strip_edges().is_empty():
				display_name = name_value as String
		else:
			var raw_name: Variant = definition.get("display_name")
			if raw_name is String and not (raw_name as String).strip_edges().is_empty():
				display_name = raw_name as String
		if definition.has_method("get_description"):
			var desc_value: Variant = definition.call("get_description")
			if desc_value is String:
				description = desc_value as String
		else:
			var raw_desc: Variant = definition.get("description")
			if raw_desc is String:
				description = raw_desc as String
		if definition.has_method("get_content_kind"):
			var kind_value: Variant = definition.call("get_content_kind")
			if kind_value is StringName and kind_value != &"":
				kind = kind_value as StringName
	return {
		"ability_id": ability_id,
		"unlock_level": unlock_level,
		"verified": verified,
		"display_name": display_name,
		"description": description,
		"kind": kind,
		# Authored hero class abilities unlocked by level; distinct from the
		# always-available active hero skill bar (HeroSkillRules).
		"category": "class_ability",
		"is_active_skill": false,
	}


func _find_entry(ability_id: StringName) -> Dictionary:
	for entry: Dictionary in _entries:
		if (entry["ability_id"] as StringName) == ability_id:
			return entry
	return {}


func _get_max_level() -> int:
	if _definition == null:
		return HeroProgression.DEFAULT_MAX_LEVEL
	return HeroProgression.get_max_level_for(_definition)


static func _duck_resource_id(resource: Resource) -> StringName:
	if resource.has_method("get_resource_id"):
		var value: Variant = resource.call("get_resource_id")
		if value is StringName and (value as StringName) != &"":
			return value as StringName
		if value is String and not (value as String).is_empty():
			return StringName(value)
	var property: Variant = resource.get("ability_id")
	if property is StringName and (property as StringName) != &"":
		return property as StringName
	if property is String and not (property as String).is_empty():
		return StringName(property)
	return &""


static func _is_valid_resource(resource: Resource) -> bool:
	if resource == null:
		return false
	if resource.has_method("is_valid"):
		var value: Variant = resource.call("is_valid")
		return bool(value) if value is bool else true
	return true
