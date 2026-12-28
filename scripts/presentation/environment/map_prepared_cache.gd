class_name MapPreparedCache
extends RefCounted
## Process-local cache of fully built TestValleyMap presentation trees keyed by
## the complete MapDefinition layout/visual signature. Rebuilding the same lobby
## map, rematch map or seed-switch-back skips terrain/forest/mountain/backdrop/
## navigation construction and instantiates the packed generated nodes instead.

const LIMIT: int = 2

static var _scenes: Dictionary = {}
static var _order: Array[int] = []
static var _max_entries: int = LIMIT


## Complete presentation key. Any field used by map generation, terrain shape,
## presentation builders or navigation bake must be included so a hit is always
## visually and physically identical.
static func key_for(definition: MapDefinition) -> int:
	if definition == null:
		return 0
	return hash([
		MapResourceLayout._definition_fingerprint(definition),
		definition.map_id, definition.terrain_subdivisions, definition.terrain_hill_height,
		definition.river_depth,
		definition.nav_agent_radius, definition.nav_agent_height,
		definition.nav_agent_max_climb, definition.nav_agent_max_slope,
		definition.nav_cell_size, definition.nav_cell_height,
	])


## Returns the cached packed scene for [param key] or null on miss. Hits refresh
## LRU recency so the most recently reused battlefield is evicted last.
static func get_scene(key: int) -> PackedScene:
	if key == 0 or not _scenes.has(key):
		return null
	_touch(key)
	var scene: PackedScene = _scenes[key] as PackedScene
	return scene


## True when a prepared scene is already cached for [param key].
static func has_scene(key: int) -> bool:
	return key != 0 and _scenes.has(key)


## True when a prepared scene is already cached for [param definition].
static func has_scene_for(definition: MapDefinition) -> bool:
	return has_scene(key_for(definition))


## Current effective cache capacity (defaults to [constant LIMIT]).
static func get_limit() -> int:
	return _max_entries


## Changes the cache capacity (>= 1) and trims oldest entries immediately.
static func set_limit(limit: int) -> void:
	_max_entries = maxi(limit, 1)
	_trim()


## Ensures [param map] is cached for [param key] without re-packing when an
## identical prepared scene is already present. Returns true when cached.
static func prewarm(key: int, map: TestValleyMap) -> bool:
	if key == 0:
		return false
	if _scenes.has(key):
		_touch(key)
		return true
	if map == null or not is_instance_valid(map):
		return false
	store(key, map)
	return _scenes.has(key)


## Drops a single cached scene (used when a restore attempt fails so a fresh
## build can replace it instead of keeping a broken entry).
static func remove(key: int) -> void:
	if key == 0:
		return
	_scenes.erase(key)
	_order.erase(key)


## Packs [param map] (all generated children owned by it) and stores it for
## [param key]. Silently ignores pack failures so callers can keep the built
## map; caching is an optimization only.
static func store(key: int, map: TestValleyMap) -> void:
	if key == 0 or map == null or not is_instance_valid(map):
		return
	_assign_owner_recursive(map, map)
	var packed := PackedScene.new()
	if packed.pack(map) != OK:
		return
	_scenes[key] = packed
	_touch(key)
	_trim()


static func _touch(key: int) -> void:
	if _order.has(key):
		_order.erase(key)
	_order.append(key)


static func _trim() -> void:
	while _order.size() > _max_entries:
		var oldest: int = _order.pop_front()
		_scenes.erase(oldest)


static func _assign_owner_recursive(node: Node, owner_node: Node) -> void:
	for child: Node in node.get_children():
		child.owner = owner_node
		_assign_owner_recursive(child, owner_node)


## Drops every cached prepared map scene and restores the default capacity
## (tests / memory pressure).
static func clear() -> void:
	_scenes.clear()
	_order.clear()
	_max_entries = LIMIT


static func cached_count() -> int:
	return _scenes.size()
