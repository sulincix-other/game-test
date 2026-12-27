class_name MatchStatsTracker
extends RefCounted
## Presentation-side match stat counters derived from authoritative world
## signals (entity_spawned / entity_removed / unit_trained / building_completed
## / hero_spawned / unit_converted). Used by the result overlay where the world
## does not yet expose cumulative stats getters. No gameplay state is owned or
## modified here.

var _live_entities: Dictionary = {}
var _units_trained: Dictionary = {}
var _units_lost: Dictionary = {}
var _buildings_built: Dictionary = {}
var _buildings_lost: Dictionary = {}
var _hero_spawns: Dictionary = {}


func reset() -> void:
	_live_entities.clear()
	_units_trained.clear()
	_units_lost.clear()
	_buildings_built.clear()
	_buildings_lost.clear()
	_hero_spawns.clear()


## Registers a newly spawned unit/building so a later entity_removed can be
## attributed to the right owner and category. Other entities are ignored.
func record_entity_spawned(entity: Variant) -> void:
	if entity == null or not (entity is Object) or not is_instance_valid(entity as Object):
		return
	var kind: StringName = &""
	if entity is SkirmishUnitEntity:
		kind = &"unit"
	elif entity is BuildingEntity:
		kind = &"building"
	else:
		return
	var entity_id: int = int((entity as Object).get("entity_id"))
	var owner_id: int = int((entity as Object).get("owner_player_id"))
	if entity_id <= 0 or owner_id <= 0:
		return
	_live_entities[entity_id] = {"kind": kind, "owner": owner_id}


func record_entity_removed(entity_id: int) -> void:
	if entity_id <= 0 or not _live_entities.has(entity_id):
		return
	var entry: Dictionary = _live_entities[entity_id] as Dictionary
	_live_entities.erase(entity_id)
	var owner_id: int = int(entry.get("owner", 0))
	if owner_id <= 0:
		return
	if entry.get("kind", &"") == &"unit":
		_units_lost[owner_id] = int(_units_lost.get(owner_id, 0)) + 1
	else:
		_buildings_lost[owner_id] = int(_buildings_lost.get(owner_id, 0)) + 1


func record_unit_trained(unit: Variant) -> void:
	var owner_id: int = _owner_of(unit)
	if owner_id <= 0:
		return
	_units_trained[owner_id] = int(_units_trained.get(owner_id, 0)) + 1


func record_building_completed(building: Variant) -> void:
	var owner_id: int = _owner_of(building)
	if owner_id <= 0:
		return
	_buildings_built[owner_id] = int(_buildings_built.get(owner_id, 0)) + 1


## Conversion changes ownership without destroying the unit; update the live
## registry so a future death is attributed to the current owner.
func record_unit_owner_changed(unit: Variant, new_owner_id: int) -> void:
	var owner_id: int = _owner_of(unit)
	if owner_id > 0 and unit is Object:
		var entity_id: int = int((unit as Object).get("entity_id"))
		if entity_id > 0:
			var entry: Dictionary = _live_entities.get(entity_id, {}) as Dictionary
			if not entry.is_empty():
				entry["owner"] = new_owner_id
				_live_entities[entity_id] = entry


## The first hero_spawned per player is the initial spawn; later spawns are
## paid Town Center recalls.
func record_hero_spawned(player_id: int) -> void:
	if player_id <= 0:
		return
	_hero_spawns[player_id] = int(_hero_spawns.get(player_id, 0)) + 1


func _owner_of(entity: Variant) -> int:
	if entity == null or not (entity is Object) or not is_instance_valid(entity as Object):
		return 0
	var raw: Variant = (entity as Object).get("owner_player_id")
	if raw is int or raw is float:
		return int(raw)
	return 0


func get_live_entity_count() -> int:
	return _live_entities.size()


func get_hero_spawn_count(player_id: int) -> int:
	return int(_hero_spawns.get(player_id, 0))


## Tracked counters for [param player_id]. heroes_recalled stays available only
## when heroes are enabled for the match (otherwise null -> "—" in the table).
func get_stats_for(player_id: int, heroes_enabled: bool = true) -> Dictionary:
	var recalls: Variant = null
	if heroes_enabled:
		recalls = maxi(get_hero_spawn_count(player_id) - 1, 0)
	return {
		"units_trained": int(_units_trained.get(player_id, 0)),
		"units_lost": int(_units_lost.get(player_id, 0)),
		"buildings_built": int(_buildings_built.get(player_id, 0)),
		"buildings_lost": int(_buildings_lost.get(player_id, 0)),
		"heroes_recalled": recalls,
	}