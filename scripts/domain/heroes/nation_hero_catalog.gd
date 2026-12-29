class_name NationHeroCatalog
extends RefCounted
## Loads the authored [HeroDefinition] resources and resolves each nation's
## starting hero. [constant HERO_FILES] is the single source of truth for hero
## data files (the four nation heroes plus alternate hero definitions); nations
## point at their hero through [member NationDefinition.hero_id].

const HERO_FILES: Dictionary = {
	&"hero.aurelith_dawnmarshal": "res://data/heroes/aurelith_dawnmarshal.tres",
	&"hero.crimson_knight": "res://data/heroes/crimson_knight.tres",
	&"hero.dunescar_sandblade": "res://data/heroes/dunescar_sandblade.tres",
	&"hero.ironvale_warden": "res://data/heroes/ironvale_warden.tres",
	&"hero.knight": "res://data/heroes/knight.tres",
	&"hero.stormcaller": "res://data/heroes/stormcaller.tres",
	&"hero.thornwood_huntmaster": "res://data/heroes/thornwood_huntmaster.tres",
	&"hero.vanguard": "res://data/heroes/vanguard.tres",
}

static var _hero_cache: Dictionary = {}


## All valid hero definitions keyed by hero id in authored file order.
static func get_hero_definitions() -> Dictionary:
	if _hero_cache.is_empty():
		_hero_cache = _load_all(HERO_FILES)
	return _hero_cache


## Definition for [param hero_id], or null when unknown/invalid.
static func get_hero_definition(hero_id: StringName) -> HeroDefinition:
	return get_hero_definitions().get(hero_id) as HeroDefinition


## Hero ids in deterministic authored order.
static func get_hero_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for hero_id: StringName in HERO_FILES.keys():
		if get_hero_definitions().has(hero_id):
			ids.append(hero_id)
	return ids


## Valid hero id for [param p_hero_id] (String/StringName), or &"" when
## unknown/malformed. Used by match setup and the authoritative world so
## arbitrary client strings never reach hero spawning.
static func sanitize_hero_id(p_hero_id: Variant) -> StringName:
	var candidate: StringName = &""
	if p_hero_id is StringName:
		candidate = p_hero_id as StringName
	elif p_hero_id is String:
		candidate = StringName((p_hero_id as String).strip_edges())
	else:
		return &""
	if String(candidate).is_empty():
		return &""
	var hero: HeroDefinition = get_hero_definition(candidate)
	if hero == null or not hero.is_valid():
		return &""
	return candidate


## True when [param p_hero_id] resolves to a valid authored hero definition.
static func is_valid_hero_id(p_hero_id: Variant) -> bool:
	return sanitize_hero_id(p_hero_id) != &""


## Hero definition declared by [param nation] (null when the nation has none).
static func get_nation_hero_definition(nation: NationDefinition) -> HeroDefinition:
	if nation == null:
		return null
	return get_hero_definition(nation.get_hero_id())


## Hero definition for [param nation_id] (null when nation or hero is unknown).
static func get_nation_hero_definition_by_id(nation_id: StringName) -> HeroDefinition:
	return get_nation_hero_definition(NationRegistry.get_nation_definition(nation_id))


## Clears the static cache (tests only).
static func clear_cache() -> void:
	_hero_cache.clear()


static func _load_all(paths: Dictionary) -> Dictionary:
	var loaded: Dictionary = {}
	for hero_id: StringName in paths.keys():
		var path: String = String(paths[hero_id])
		if not ResourceLoader.exists(path):
			continue
		var resource: Resource = ResourceLoader.load(path) as Resource
		if resource is HeroDefinition:
			var hero: HeroDefinition = resource as HeroDefinition
			if hero.is_valid() and hero.hero_id == hero_id:
				loaded[hero_id] = hero
	return loaded
