class_name NetworkMatchPresenter
extends Node3D
## Builds and animates the client-side 3D presentation of a networked skirmish.
##
## Owns: deterministic local map generation from room settings (identical call
## to the server's [SkirmishRoomSimulation]), [NetworkEntityView] instances for
## mirrored units/buildings, lightweight resource nodes, capture-site Claim
## Spire landmarks/rings/progress via [TerritorySiteVisualLayer], screen-space
## picking, selection rings and interpolation application.
## It renders ONLY what the mirror contains: fog/interest filtering already
## happened on the server before serialization.

const UNIT_PICK_HEIGHT: float = 0.9
const BUILDING_PICK_HEIGHT: float = 1.2
const RESOURCE_PICK_HEIGHT: float = 0.8
const FACING_MOVE_EPSILON: float = 0.02

var _map: TestValleyMap = null
var _camera_rig: RtsCameraController = null
var _mirror: NetworkMatchMirror = null
var _local_slot: int = 0
var _map_definition: MapDefinition = null
var _prepared_cache_key: int = 0
var _built_signature: String = ""
var _edge_void: MapEdgeVoid = null
var _entity_root: Node3D = null
var _resource_root: Node3D = null
var _site_root: Node3D = null
var _views: Dictionary = {}
var _resource_views: Dictionary = {}
var _territory_visuals: TerritorySiteVisualLayer = null
var _selected_ids: Dictionary = {}
var _selected_livestock: Dictionary = {}
var _render_positions: Dictionary = {}
var _snapshot_yaws: Dictionary = {}
var _hover_id: int = 0


## Binds the presenter to the scene's map/camera/mirror and rebuilds the map
## from the room roster (seed, size id, active player count). Must run once
## after the scene nodes are in the tree.
func configure(map: TestValleyMap, camera_rig: RtsCameraController, mirror: NetworkMatchMirror, local_slot: int) -> void:
	_map = map
	_camera_rig = camera_rig
	_mirror = mirror
	_local_slot = local_slot
	if _entity_root == null:
		_entity_root = Node3D.new()
		_entity_root.name = "NetEntities"
		add_child(_entity_root)
		_resource_root = Node3D.new()
		_resource_root.name = "NetResources"
		add_child(_resource_root)
		_site_root = Node3D.new()
		_site_root.name = "NetSites"
		add_child(_site_root)
	_map_definition = null
	_prepared_cache_key = 0
	clear_views()


## Adopts a map node prebuilt by [NetworkMatchMapCache] for this room (its
## definition is already the generated room map). O(1): no generation/rebuild.
func adopt_prebuilt_map(prebuilt: TestValleyMap) -> void:
	if prebuilt == null or _mirror == null:
		return
	_map = prebuilt
	_map_definition = prebuilt.get_definition()
	_prepared_cache_key = prebuilt.get_prepared_cache_key()
	_built_signature = _room_map_signature()
	_bind_camera_and_void()


## True when the current 3D map already matches this room's map inputs (rematch
## with unchanged seed/size/active seats), so no rebuild is needed.
func matches_built_room() -> bool:
	if _map == null or _map.definition == null or _mirror == null:
		return false
	return _built_signature == _room_map_signature() and not _built_signature.is_empty()


## Re-binds camera bounds/focus and the edge void to the current map (no rebuild).
func rebind_map_binding() -> void:
	if _map == null:
		return
	if _map_definition == null:
		_map_definition = _map.definition
	if _prepared_cache_key == 0:
		_prepared_cache_key = _map.get_prepared_cache_key()
	_bind_camera_and_void()


func _room_map_signature() -> String:
	if _mirror == null:
		return ""
	var roster: MatchRoster = _mirror.get_roster()
	if roster == null:
		return ""
	return "%s|%d|%d|%s" % [
		String(roster.size_id), roster.seed, maxi(roster.get_player_count(), 2),
		_mirror.get_option_string("map_type_id", "mainland"),
	]


func _bind_camera_and_void() -> void:
	if _map == null:
		return
	if _map_definition == null:
		_map_definition = _map.definition
	if _camera_rig != null:
		_camera_rig.configure_bounds(_map.get_playable_bounds())
		_camera_rig.set_focus_immediate(get_local_spawn_position())
	if _edge_void != null and is_instance_valid(_edge_void):
		_edge_void.bind(_map, _map_definition)
	else:
		_edge_void = MapEdgeVoid.attach(get_parent() if get_parent() != null else self, _map, _map_definition)


## Generates the same map definition the authoritative server builds:
## [method MapGenerator.generate_for_match] with the room seed, size preset,
## active player count and validated map_type_id option. Only computes the
## definition (no scene rebuild) so callers on a live ENet connection can
## spread the work across frames and keep polling the transport.
func prepare_map_definition() -> MapDefinition:
	if _map == null or _mirror == null:
		return null
	var roster: MatchRoster = _mirror.get_roster()
	var seed_value: int = roster.seed if roster != null else 0
	var size_id: StringName = roster.size_id if roster != null else &"duel"
	var player_count: int = maxi(roster.get_player_count() if roster != null else 2, 2)
	var map_type_id: StringName = StringName(_mirror.get_option_string("map_type_id", "mainland"))
	_map_definition = MapGenerator.generate_for_match(
		seed_value, size_id, player_count, _map.definition, map_type_id
	)
	_prepared_cache_key = MapPreparedCache.key_for(_map_definition) if _map_definition != null else 0
	return _map_definition


## True when a prepared [MapPreparedCache] scene already exists for the current
## room definition (staged rebuild will restore instead of regenerating meshes).
func is_room_map_prepared() -> bool:
	if _map_definition == null:
		return false
	if _prepared_cache_key != 0:
		return MapPreparedCache.has_scene(_prepared_cache_key)
	return MapPreparedCache.has_scene_for(_map_definition)


## Rebuilds the 3D map from the prepared definition and binds camera/void.
func rebuild_map_for_room() -> void:
	if _map == null or _mirror == null:
		return
	if _map_definition == null:
		prepare_map_definition()
	if _map_definition == null:
		return
	_map.rebuild_for_definition_with_key(_map_definition, _prepared_cache_key)
	_prepared_cache_key = _map.get_prepared_cache_key()
	_built_signature = _room_map_signature()
	_bind_camera_and_void()


## Synchronous map setup (generation + rebuild) for local tests/offline boot.
func rebuild_map_now() -> void:
	prepare_map_definition()
	rebuild_map_for_room()


func get_map() -> TestValleyMap:
	return _map


func get_map_definition() -> MapDefinition:
	return _map_definition


func get_edge_void() -> MapEdgeVoid:
	return _edge_void


func get_local_spawn_position() -> Vector3:
	if _map == null:
		return Vector3.ZERO
	if _local_slot > 0 and _map.get_spawn_positions().size() >= _local_slot:
		return _map.get_spawn_position_for(_local_slot)
	return _map.get_spawn_position()


func get_playable_bounds() -> Rect2:
	return _map.get_playable_bounds() if _map != null else Rect2()


## Reconciles entity/resource/site views with the mirror after a snapshot.
func sync_from_mirror() -> void:
	if _mirror == null:
		return
	var live_ids: Dictionary = {}
	var team_colors: Dictionary = {}
	var entities: Array[Dictionary] = _mirror.get_entities()
	var ditch_entries: Array[Dictionary] = []
	for ditch_entry: Dictionary in entities:
		if StringName(String(ditch_entry.get("def_id", &""))) != &"building.ditch":
			continue
		if float(ditch_entry.get("construction", 1.0)) < 0.999:
			continue
		var ditch_pos := Vector2(float(ditch_entry.get("x", 0.0)), float(ditch_entry.get("z", 0.0)))
		ditch_entries.append({
			"id": int(ditch_entry.get("id", 0)),
			"obb": FootprintCollision.make_obb(
				ditch_pos, Vector2(2.2, 2.2), float(ditch_entry.get("yaw", 0.0))
			),
			"completed": true,
		})
	var map_def: MapDefinition = _map_definition
	if map_def == null and _map != null:
		map_def = _map.definition
	var ditch_filled: Dictionary = DitchRules.compute_filled_flags(ditch_entries, map_def)
	for entry: Dictionary in entities:
		var entity_id: int = int(entry["id"])
		live_ids[entity_id] = true
		var owner: int = int(entry.get("owner", 0))
		var team_color: Color = _team_color_for(owner, team_colors)
		var allied: bool = _mirror.is_allied_owner(owner)
		var own: bool = _mirror.is_own_owner(owner)
		var view: NetworkEntityView = _views.get(entity_id, null) as NetworkEntityView
		if view == null:
			view = NetworkEntityView.create_for_entity(entry, team_color, allied, own)
			_entity_root.add_child(view)
			_view_position(view, entry, true)
			_views[entity_id] = view
		elif view.needs_rebuild(entry):
			view.team_color = team_color
			view.rebuild_for_entity(entry, team_color, allied, own)
			_view_position(view, entry, true)
		view.apply_visual_state(
			entry, allied, own, bool(ditch_filled.get(entity_id, false))
		)
		view.set_selected(_selected_ids.has(entity_id))
		var snap_yaw: float = float(entry.get("yaw", 0.0))
		_snapshot_yaws[entity_id] = snap_yaw
		if view.view_kind == &"building":
			view.face_yaw(snap_yaw, 0.0, true)
	# Any view whose entity vanished (fog, death, removal) is freed.
	for raw_id: Variant in _views.keys():
		var stale_id: int = int(raw_id)
		if live_ids.has(stale_id):
			continue
		var stale_view: NetworkEntityView = _views[raw_id] as NetworkEntityView
		_views.erase(raw_id)
		_render_positions.erase(stale_id)
		_snapshot_yaws.erase(stale_id)
		if stale_view != null and is_instance_valid(stale_view):
			stale_view.queue_free()
	_sync_resources()
	_sync_sites()


func _sync_resources() -> void:
	var live: Dictionary = {}
	var owner_colors: Dictionary = {}
	for node: Dictionary in _mirror.get_resources():
		var node_id: int = int(node.get("id", 0))
		if node_id <= 0:
			continue
		live[node_id] = true
		var node_kind: StringName = StringName(String(node.get("kind", &"")))
		if _resource_views.has(node_id):
			var current: NetworkEntityView = _resource_views[node_id] as NetworkEntityView
			if current != null and is_instance_valid(current) and current.resource_kind == node_kind:
				continue
			_resource_views.erase(node_id)
			if current != null and is_instance_valid(current):
				current.queue_free()
		var owner: int = int(node.get("owner", 0))
		var view: NetworkEntityView = NetworkEntityView.create_for_resource(
			node, _team_color_for(owner, owner_colors), owner > 0 and _mirror.is_own_owner(owner)
		)
		_resource_root.add_child(view)
		view.position = Vector3(float(node.get("x", 0.0)), float(node.get("y", 0.0)), float(node.get("z", 0.0)))
		_resource_views[node_id] = view
	for raw_id: Variant in _resource_views.keys():
		var existing_id: int = int(raw_id)
		if live.has(existing_id):
			continue
		var old_view: NetworkEntityView = _resource_views[raw_id] as NetworkEntityView
		_resource_views.erase(raw_id)
		if old_view != null and is_instance_valid(old_view):
			old_view.queue_free()


func _sync_sites() -> void:
	if _territory_visuals == null or not is_instance_valid(_territory_visuals):
		if _site_root == null:
			return
		_territory_visuals = TerritorySiteVisualLayer.new()
		_territory_visuals.name = "TerritorySiteVisuals"
		_site_root.add_child(_territory_visuals)
	_territory_visuals.sync_from_mirror(_mirror, Callable(self, "_site_ground_y"))


## Advances view transforms by sampling the mirror's interpolation buffer.
func advance(delta: float) -> void:
	if _mirror == null:
		return
	if _territory_visuals != null and is_instance_valid(_territory_visuals):
		_territory_visuals.advance(delta)
	for raw_id: Variant in _views.keys():
		var entity_id: int = int(raw_id)
		var view: NetworkEntityView = _views[raw_id] as NetworkEntityView
		if view == null or not is_instance_valid(view) or not _mirror.has_entity(entity_id):
			continue
		var target: Vector3 = _mirror.sample_position(entity_id)
		var previous: Vector3 = _render_positions.get(entity_id, target) as Vector3
		var step := Vector3(target.x - previous.x, 0.0, target.z - previous.z)
		var moving: bool = step.length_squared() > FACING_MOVE_EPSILON * FACING_MOVE_EPSILON
		if moving:
			var desired_yaw: float = atan2(step.x, step.z)
			if not view.has_facing():
				view.face_yaw(desired_yaw, delta, true)
			else:
				view.face_yaw(desired_yaw, delta, false)
		elif view.view_kind != &"building":
			# Stationary entities keep the authoritative snapshot yaw.
			var snap_yaw: float = float(_snapshot_yaws.get(entity_id, 0.0))
			if not view.has_facing():
				view.face_yaw(snap_yaw, delta, true)
			else:
				view.face_yaw(snap_yaw, delta, false)
		view.position = target
		_render_positions[entity_id] = target
	if _hover_id > 0:
		var hovered: NetworkEntityView = _views.get(_hover_id, null) as NetworkEntityView
		if hovered == null or not is_instance_valid(hovered):
			_hover_id = 0


## True for a mirrored completed bridge entry: ownerless natural feature that
## renders, is attack targetable, but is excluded from selection/inspect.
static func is_natural_bridge_entry(entry: Dictionary) -> bool:
	if entry.is_empty():
		return false
	if StringName(String(entry.get("kind", &""))) != &"building":
		return false
	var def_id: StringName = StringName(String(entry.get("def_id", &"")))
	if def_id != &"building.wooden_bridge" and def_id != &"building.ditch":
		return false
	if int(entry.get("owner", 0)) != 0:
		return false
	return float(entry.get("construction", 1.0)) >= 0.999


func set_selection(selected_ids: Array, selected_livestock: Array = []) -> void:
	_selected_ids.clear()
	for raw_id: Variant in selected_ids:
		var entity_id: int = int(raw_id)
		var selected_entry: Dictionary = _mirror.get_entity(entity_id) if _mirror != null else {}
		if is_natural_bridge_entry(selected_entry):
			continue
		_selected_ids[entity_id] = true
	_selected_livestock.clear()
	for raw_livestock: Variant in selected_livestock:
		_selected_livestock[int(raw_livestock)] = true
	for raw_id: Variant in _views.keys():
		var view: NetworkEntityView = _views[raw_id] as NetworkEntityView
		if view != null and is_instance_valid(view):
			view.set_selected(_selected_ids.has(int(raw_id)))


func clear_views() -> void:
	for raw_id: Variant in _views.keys():
		var view: NetworkEntityView = _views[raw_id] as NetworkEntityView
		if view != null and is_instance_valid(view):
			view.queue_free()
	_views.clear()
	for raw_id: Variant in _resource_views.keys():
		var resource_view: NetworkEntityView = _resource_views[raw_id] as NetworkEntityView
		if resource_view != null and is_instance_valid(resource_view):
			resource_view.queue_free()
	_resource_views.clear()
	if _territory_visuals != null and is_instance_valid(_territory_visuals):
		_territory_visuals.clear()
	_render_positions.clear()
	_snapshot_yaws.clear()
	_selected_ids.clear()
	_selected_livestock.clear()
	_hover_id = 0


# --- Picking -------------------------------------------------------------------

## Picks a mirrored entity or resource node under [param screen_pos]. Entities
## win ties over resource nodes. Returns `{type: "entity"|"resource"|"none", id}`.
func pick_at_screen(screen_pos: Vector2, camera: Camera3D) -> Dictionary:
	return _pick_at_screen(screen_pos, camera, false)


## Right-click/command target picker: includes completed neutral bridges/ditches
## so Workers can be ordered to dismantle them.
func pick_attack_target_at_screen(screen_pos: Vector2, camera: Camera3D) -> Dictionary:
	return _pick_at_screen(screen_pos, camera, true)


func _pick_at_screen(
	screen_pos: Vector2, camera: Camera3D, include_natural_features: bool
) -> Dictionary:
	if camera == null or _mirror == null:
		return {"type": "none", "id": 0}
	var best := {"type": "none", "id": 0, "score": INF}
	for raw_id: Variant in _views.keys():
		var entity_id: int = int(raw_id)
		var view: NetworkEntityView = _views[raw_id] as NetworkEntityView
		if view == null or not is_instance_valid(view):
			continue
		if not include_natural_features and is_natural_bridge_entry(_mirror.get_entity(entity_id)):
			continue
		var height: float = BUILDING_PICK_HEIGHT if view.view_kind == &"building" else UNIT_PICK_HEIGHT
		var score: float = _screen_pick_score(view.position + Vector3(0.0, height, 0.0), screen_pos, camera, view.pick_radius_px)
		if view.view_kind == &"unit":
			score -= 0.18
		if score < float(best["score"]):
			best = {"type": "entity", "id": entity_id, "score": score}
	for raw_id: Variant in _resource_views.keys():
		var node_id: int = int(raw_id)
		var resource_view: NetworkEntityView = _resource_views[raw_id] as NetworkEntityView
		if resource_view == null or not is_instance_valid(resource_view):
			continue
		var score: float = _screen_pick_score(
			resource_view.position + Vector3(0.0, RESOURCE_PICK_HEIGHT, 0.0),
			screen_pos, camera, resource_view.pick_radius_px
		) + 0.25
		if score < float(best["score"]):
			best = {"type": "resource", "id": node_id, "score": score}
	best.erase("score")
	return best


## Entity ids whose projected anchor lies inside [param rect] (screen space).
func pick_box(rect: Rect2, camera: Camera3D) -> Array[int]:
	var ids: Array[int] = []
	if camera == null:
		return ids
	var normalized: Rect2 = rect.abs()
	for raw_id: Variant in _views.keys():
		var entity_id: int = int(raw_id)
		var view: NetworkEntityView = _views[raw_id] as NetworkEntityView
		if view == null or not is_instance_valid(view):
			continue
		if is_natural_bridge_entry(_mirror.get_entity(entity_id)):
			continue
		var world_point: Vector3 = view.position + Vector3(0.0, 0.8, 0.0)
		if camera.is_position_behind(world_point):
			continue
		var screen: Vector2 = camera.unproject_position(world_point)
		if normalized.has_point(screen):
			ids.append(entity_id)
	ids.sort()
	return ids


## Screen position of a view's pick anchor (tests / hover feedback).
func get_entity_screen_position(entity_id: int, camera: Camera3D) -> Vector2:
	if camera == null:
		return Vector2.ZERO
	var view: NetworkEntityView = _views.get(entity_id, null) as NetworkEntityView
	if view == null or not is_instance_valid(view):
		return Vector2.ZERO
	return camera.unproject_position(view.position + Vector3(0.0, UNIT_PICK_HEIGHT, 0.0))


func _screen_pick_score(world_point: Vector3, screen_pos: Vector2, camera: Camera3D, base_radius_px: float) -> float:
	if camera.is_position_behind(world_point):
		return INF
	var projected: Vector2 = camera.unproject_position(world_point)
	var distance_px: float = projected.distance_to(screen_pos)
	var camera_distance: float = camera.global_position.distance_to(world_point)
	var radius_px: float = base_radius_px * clampf(34.0 / maxf(camera_distance, 1.0), 0.45, 1.7)
	if distance_px > radius_px:
		return INF
	return distance_px / radius_px


# --- Accessors (tests / automation) --------------------------------------------

func get_view(entity_id: int) -> NetworkEntityView:
	return _views.get(entity_id, null) as NetworkEntityView


func get_view_count() -> int:
	return _views.size()


func get_resource_view_count() -> int:
	return _resource_views.size()


func get_site_view_count() -> int:
	if _territory_visuals == null or not is_instance_valid(_territory_visuals):
		return 0
	return _territory_visuals.get_site_visual_count()


## Capture-site landmark/ring/progress layer mirrored from the room snapshot.
func get_territory_visuals() -> TerritorySiteVisualLayer:
	return _territory_visuals


func get_resource_view(node_id: int) -> NetworkEntityView:
	return _resource_views.get(node_id, null) as NetworkEntityView


func get_entity_view_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_id: Variant in _views.keys():
		ids.append(int(raw_id))
	ids.sort()
	return ids


func get_resource_view_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_id: Variant in _resource_views.keys():
		ids.append(int(raw_id))
	ids.sort()
	return ids


func get_render_position(entity_id: int) -> Vector3:
	return _render_positions.get(entity_id, Vector3.ZERO) as Vector3


func view_position(entity_id: int) -> Vector3:
	var view: NetworkEntityView = _views.get(entity_id, null) as NetworkEntityView
	if view == null or not is_instance_valid(view):
		return Vector3.ZERO
	return view.position


func get_selected_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_id: Variant in _selected_ids.keys():
		ids.append(int(raw_id))
	ids.sort()
	return ids


func get_selected_livestock_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_id: Variant in _selected_livestock.keys():
		ids.append(int(raw_id))
	ids.sort()
	return ids


# --- Helpers -------------------------------------------------------------------

func _view_position(view: NetworkEntityView, entry: Dictionary, snap: bool) -> void:
	var entity_id: int = int(entry.get("id", 0))
	var sampled: Vector3 = _mirror.sample_position(entity_id)
	var latest := Vector3(
		float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0))
	)
	var target: Vector3 = sampled if _mirror.has_snapshot() else latest
	view.position = target
	if snap:
		_render_positions[entity_id] = target


func _team_color_for(owner: int, cache: Dictionary) -> Color:
	if owner <= 0:
		return Color(0.54, 0.58, 0.62, 1.0)
	if cache.has(owner):
		return cache[owner] as Color
	var color: Color = _team_color_for_team(_mirror.get_team_for_player(owner))
	cache[owner] = color
	return color


func _team_color_for_team(team_id: int) -> Color:
	return NetworkMatchViewModel.team_color(team_id)


func _site_ground_y(x: float, z: float) -> float:
	if _map != null:
		return _map.get_ground_height(Vector3(x, 0.0, z))
	return 0.0
