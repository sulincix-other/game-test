class_name NetworkMatchMapCache
extends RefCounted
## Pre-builds the deterministic skirmish presentation map during the lobby
## phase so the lobby -> network match scene handoff stays fast.
##
## Rebuilding [TestValleyMap] for a generated 4-8 seat map takes seconds on the
## main thread; doing that right after `room_started` leaves the ENet peer
## unresponsive long enough for the server's reliable-packet timeout to drop the
## client. The lobby therefore builds the map once while the room is still
## waiting (no match traffic) and the match scene adopts the ready node without
## any heavy work in its handoff frame.

const PREBUILT_NODE_NAME: String = "NetworkMatchPrebuiltMap"
const DEBOUNCE_MS: int = 1500
## Map generation is deterministic; keep a few recent definitions so a rematch
## or lobby re-entry with the same settings skips the expensive generation
## pass (validation retries can take seconds on 4-8 seat maps). The presentation
## node itself is still rebuilt fresh because it owns scene nodes.
const DEFINITION_CACHE_LIMIT: int = 4

static var _node: TestValleyMap = null
static var _signature: String = ""
static var _last_seen_signature: String = ""
static var _stable_since_ms: int = 0
static var _base_definition: MapDefinition = null
static var _definition_cache: Dictionary = {}
static var _definition_cache_order: Array[String] = []


## Deterministic signature of the map inputs carried by [param room_state]
## (map size, seed, active player count, map archetype) — the same inputs the
## server feeds to [method MapGenerator.generate_for_match].
static func signature_for_room(room_state: Dictionary) -> String:
	if room_state.is_empty():
		return ""
	var roster_raw: Variant = room_state.get("roster", {})
	if not (roster_raw is Dictionary) or (roster_raw as Dictionary).is_empty():
		return ""
	var roster: MatchRoster = MatchRoster.from_dict(roster_raw as Dictionary)
	return "%s|%d|%d|%s" % [
		String(roster.size_id), roster.seed, maxi(roster.get_player_count(), 2), map_type_for_room(room_state),
	]


## Map archetype id carried by the room's validated match options.
static func map_type_for_room(room_state: Dictionary) -> String:
	var options_raw: Variant = room_state.get("match_options", {})
	if options_raw is Dictionary:
		return String((options_raw as Dictionary).get("map_type_id", "mainland"))
	return "mainland"


## True when a prebuilt map matching [param room_state] is cached and alive.
static func has_prepared_for(room_state: Dictionary) -> bool:
	if _node == null or not is_instance_valid(_node):
		return false
	var signature: String = signature_for_room(room_state)
	return not signature.is_empty() and signature == _signature


## Returns the cached map node for [param room_state] (detaching it from its
## holding parent) or null when nothing/mismatched is cached.
static func take_for_room(room_state: Dictionary) -> TestValleyMap:
	if not has_prepared_for(room_state):
		dispose()
		return null
	var node: TestValleyMap = _node
	_node = null
	_signature = ""
	_last_seen_signature = ""
	_stable_since_ms = 0
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	return node


## Frees any cached map node (leave room / menu / tests).
static func dispose() -> void:
	if _node != null and is_instance_valid(_node):
		if _node.get_parent() != null:
			_node.get_parent().remove_child(_node)
		_node.queue_free()
	_node = null
	_signature = ""
	_last_seen_signature = ""
	_stable_since_ms = 0


## Builds (or returns) the presentation map for [param room_state] under
## [param parent]. Uses the exact server generation call including the room's
## validated map_type_id option. Blocking; call from the lobby phase.
static func prepare_for_room(parent: Node, room_state: Dictionary) -> TestValleyMap:
	var signature: String = signature_for_room(room_state)
	if signature.is_empty() or parent == null or not is_instance_valid(parent):
		return null
	if _node != null and is_instance_valid(_node) and _signature == signature:
		return _node
	dispose()
	var roster: MatchRoster = MatchRoster.from_dict((room_state.get("roster", {}) as Dictionary).duplicate(true))
	var base_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var definition: MapDefinition = _cached_definition(signature)
	if definition == null:
		var base_definition: MapDefinition = _base_template(base_scene)
		definition = MapGenerator.generate_for_match(
			roster.seed, roster.size_id, maxi(roster.get_player_count(), 2), base_definition,
			StringName(map_type_for_room(room_state))
		)
		_remember_definition(signature, definition)
	var prebuilt: TestValleyMap = base_scene.instantiate() as TestValleyMap
	# Assign the generated definition before entering the tree so TestValleyMap's
	# _ready builds the room map once instead of building the authored map first.
	prebuilt.definition = definition
	prebuilt.name = PREBUILT_NODE_NAME
	prebuilt.visible = false
	parent.add_child(prebuilt)
	_node = prebuilt
	_signature = signature
	return prebuilt


## Cached authored base definition (immutable template for generation). The
## map scene node is still instantiated per room for its own presentation tree.
static func _base_template(base_scene: PackedScene) -> MapDefinition:
	if _base_definition != null:
		return _base_definition
	var map: TestValleyMap = base_scene.instantiate() as TestValleyMap
	if map != null:
		_base_definition = map.definition
		map.free()
	return _base_definition


static func _cached_definition(signature: String) -> MapDefinition:
	if signature.is_empty() or not _definition_cache.has(signature):
		return null
	return _definition_cache[signature] as MapDefinition


static func _remember_definition(signature: String, definition: MapDefinition) -> void:
	if signature.is_empty() or definition == null:
		return
	_definition_cache[signature] = definition
	if _definition_cache_order.has(signature):
		_definition_cache_order.erase(signature)
	_definition_cache_order.append(signature)
	while _definition_cache_order.size() > DEFINITION_CACHE_LIMIT:
		var oldest: String = _definition_cache_order.pop_front()
		_definition_cache.erase(oldest)


## Lobby per-frame hook: debounced background prebuild while the room waits
## with stable settings (only when lobby navigation is enabled).
static func lobby_tick(lobby: Node, room_state: Dictionary, in_room: bool) -> void:
	if lobby == null or not is_instance_valid(lobby) or not lobby.is_inside_tree() or not in_room:
		return
	if not bool(lobby.get("navigation_enabled")):
		return
	if room_state.is_empty() or StringName(String(room_state.get("state", &""))) != &"waiting":
		return
	if String(room_state.get("mode", "")) != "skirmish":
		return
	var signature: String = signature_for_room(room_state)
	if signature.is_empty() or signature == _signature:
		return
	var now_ms: int = Time.get_ticks_msec()
	if signature != _last_seen_signature:
		_last_seen_signature = signature
		_stable_since_ms = now_ms
		return
	if now_ms - _stable_since_ms < DEBOUNCE_MS:
		return
	prepare_for_room(lobby.get_tree().root if lobby.get_tree() != null else null, room_state)


## Lobby hook before sending Ready: guarantees the map is prebuilt so the
## upcoming match handoff does not have to build it on the wire.
static func lobby_ensure(lobby: Node, room_state: Dictionary) -> void:
	if lobby == null or not is_instance_valid(lobby) or not lobby.is_inside_tree():
		return
	if not bool(lobby.get("navigation_enabled")):
		return
	if room_state.is_empty() or String(room_state.get("mode", "")) != "skirmish":
		return
	if StringName(String(room_state.get("state", &""))) != &"waiting":
		return
	prepare_for_room(lobby.get_tree().root if lobby.get_tree() != null else null, room_state)
