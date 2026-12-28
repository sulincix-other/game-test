class_name MapPreparedCache
extends RefCounted
## Process-local cache of fully built TestValleyMap presentation trees keyed by
## the complete MapDefinition layout/visual signature. Rebuilding the same lobby
## map, rematch map or seed-switch-back skips terrain/forest/mountain/backdrop/
## navigation construction and instantiates the packed generated nodes instead.

const LIMIT: int = 2

static var _scenes: Dictionary = {}
static var _order: Array[int] = []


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


## Returns the cached packed scene for [param key] or null on miss.
static func get_scene(key: int) -> PackedScene:
	if key == 0 or not _scenes.has(key):
		return null
	var scene: PackedScene = _scenes[key] as PackedScene
	return scene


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
	if _order.has(key):
		_order.erase(key)
	_order.append(key)
	while _order.size() > LIMIT:
		var oldest: int = _order.pop_front()
		_scenes.erase(oldest)


static func _assign_owner_recursive(node: Node, owner_node: Node) -> void:
	for child: Node in node.get_children():
		child.owner = owner_node
		_assign_owner_recursive(child, owner_node)


## Drops every cached prepared map scene (tests / memory pressure).
static func clear() -> void:
	_scenes.clear()
	_order.clear()


static func cached_count() -> int:
	return _scenes.size()
