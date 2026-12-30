class_name FogOfWarController
extends Node3D
## Presentation-only fog-of-war overlay for the local skirmish viewer.
##
## Builds a terrain-following, unshaded transparent mesh over the map's playable
## bounds (+ small margin) and drives it with an ImageTexture generated from the
## viewer's authoritative [FogGrid] (read through
## world.get_visibility_service().get_grid(player_id)). Vertex heights follow
## the higher of ground and water surface so lakes, rivers and ocean archetypes
## are covered too. Mesh UVs map world XZ onto the grid bounds (not the mesh
## margin), and the shader renders outside-grid margin as unexplored black.
##
## The controller never mutates gameplay state, adds no collision and consumes
## no input. When fog is disabled by the world (or the world has no fog API) the
## overlay hides.
##
## Deterministic stepping: [method update_now] performs one refresh; with
## auto-process enabled `_process` refreshes every refresh interval seconds and
## the bound world's `visibility_updated` signal triggers an immediate refresh
## for the bound viewer. Pause handling: callers set [method set_auto_process]
## false while paused. A map `map_ready` rebuild re-aligns the overlay mesh to
## the rebuilt playable bounds and regenerates the texture on the next pass.

const SHADER_PATH: String = "res://scripts/presentation/fog/fog_of_war_overlay.gdshader"
const OVERLAY_HEIGHT_OFFSET: float = 0.22
const OVERLAY_MARGIN: float = 6.0
const OVERLAY_CELL_SIZE: float = 1.0
const MAX_OVERLAY_COLS: int = 256
const MAX_OVERLAY_ROWS: int = 256
const DEFAULT_REFRESH_INTERVAL: float = 0.1
const MIN_REFRESH_INTERVAL: float = 0.01
const MAX_REFRESH_INTERVAL: float = 10.0
## When the world exposes visibility_updated the overlay is event-driven and
## only keeps a slow safety-net poll for fog-mode toggles.
const SIGNAL_FALLBACK_INTERVAL: float = 1.0
const OVERLAY_NODE_NAME: StringName = &"FogOverlay"
## Unexplored: fully opaque pure black. Explored: dark translucent veil.
const UNEXPLORED_COLOR: Color = Color(0.0, 0.0, 0.0, 1.0)
const EXPLORED_COLOR: Color = Color(0.10, 0.13, 0.19, 0.42)

var _world: Node3D = null
var _map: Node3D = null
var _player_id: int = 1
var _overlay: MeshInstance3D = null
var _material: ShaderMaterial = null
var _texture: ImageTexture = null
var _image: Image = null
var _last_revision: int = -1
var _last_grid_id: int = 0
var _refresh_count: int = 0
var _texture_rebuild_count: int = 0
var _auto_process: bool = true
var _refresh_interval: float = DEFAULT_REFRESH_INTERVAL
var _custom_interval: bool = false
var _signal_driven: bool = false
var _elapsed: float = 0.0
var _overlay_bounds: Rect2 = Rect2()
var _playable_bounds: Rect2 = Rect2()
var _uv_bounds: Rect2 = Rect2()
var _overlay_cols: int = 0
var _overlay_rows: int = 0
var _overlay_visible: bool = false
var _world_connections: Array = []
var _map_signal_connected: bool = false
## Match binding defers signal-driven overlay rebuilds to the next presentation
## frame so world.advance() never pays fog texture work inside the sim tick.
var _defer_signal_refresh: bool = false
var _signal_refresh_pending: bool = false


func _ready() -> void:
	set_process(_auto_process)


func _process(delta: float) -> void:
	if not _auto_process:
		return
	if _signal_refresh_pending:
		_signal_refresh_pending = false
		_elapsed = 0.0
		if is_active():
			update_now()
		return
	_elapsed += maxf(delta, 0.0)
	if _elapsed < _effective_refresh_interval():
		return
	_elapsed = 0.0
	update_now()


## When true, visibility_updated only marks the overlay dirty and the rebuild
## runs on the next presentation frame (production match binding).
func set_deferred_signal_refresh(enabled: bool) -> void:
	_defer_signal_refresh = enabled


func flush_deferred_refresh() -> void:
	if not _signal_refresh_pending:
		return
	_signal_refresh_pending = false
	if _auto_process and is_active():
		update_now()


func _exit_tree() -> void:
	_disconnect_signals()


## Binds the controller to the skirmish [param world] (fog queries), [param map]
## (playable bounds + ground/water heights) and local [param player_id].
## Rebuilds the overlay mesh, subscribes to visibility/map revisions and
## performs an immediate refresh.
func configure(world: Node3D, map: Node3D, player_id: int = 1) -> void:
	_disconnect_signals()
	_world = world if world != null and is_instance_valid(world) else null
	_map = map if map != null and is_instance_valid(map) else null
	_player_id = player_id
	_last_revision = -1
	_last_grid_id = 0
	_texture = null
	_image = null
	_build_overlay()
	_connect_signals()
	_signal_driven = _world != null and is_instance_valid(_world) and _world.has_signal(&"visibility_updated")
	update_now()


func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	if not enabled:
		_signal_refresh_pending = false
	set_process(enabled and _auto_process)


func is_auto_processing() -> bool:
	return _auto_process


func set_refresh_interval(seconds: float) -> void:
	_custom_interval = true
	if not is_finite(seconds):
		_refresh_interval = DEFAULT_REFRESH_INTERVAL
		return
	_refresh_interval = clampf(seconds, MIN_REFRESH_INTERVAL, MAX_REFRESH_INTERVAL)


func _effective_refresh_interval() -> float:
	if _signal_driven and not _custom_interval:
		return SIGNAL_FALLBACK_INTERVAL
	return _refresh_interval


func is_signal_driven() -> bool:
	return _signal_driven


func get_refresh_interval() -> float:
	return _refresh_interval


func get_player_id() -> int:
	return _player_id


func get_overlay_mesh_instance() -> MeshInstance3D:
	return _overlay


func get_overlay_bounds() -> Rect2:
	return _overlay_bounds


func get_playable_bounds() -> Rect2:
	return _playable_bounds


## Bounds the overlay texture UVs are normalized against (FogGrid bounds).
func get_uv_bounds() -> Rect2:
	return _uv_bounds


func get_overlay_cols() -> int:
	return _overlay_cols


func get_overlay_rows() -> int:
	return _overlay_rows


func get_fog_texture() -> ImageTexture:
	return _texture


## Last generated fog-state image (R = visible, G = explored).
func get_fog_image() -> Image:
	return _image


func get_refresh_count() -> int:
	return _refresh_count


func get_texture_rebuild_count() -> int:
	return _texture_rebuild_count


## True while the fog overlay is currently shown.
func is_enabled() -> bool:
	return _overlay_visible and _overlay != null and _overlay.visible


## True when the world reports fog of war enabled.
func is_active() -> bool:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("is_fog_enabled"):
		return false
	var raw: Variant = _world.call("is_fog_enabled")
	return raw is bool and bool(raw)


## True when [param entity] should be hidden from the local viewer by fog.
## Uses the same explored-aware rule as [FogVisibilityPresenter]: hostile units
## and live animals need current vision; neutral static resources stay shown in
## explored cells; own/allied entities are never hidden.
func is_entity_hidden_by_fog(entity: Variant) -> bool:
	if not is_active():
		return false
	var grid: FogGrid = _resolve_grid()
	var usable_grid: FogGrid = grid if grid != null and grid.is_configured() else null
	return FogVisibilityPresenter.is_entity_hidden_by_fog_rule(
		_world, _player_id, entity, usable_grid
	)


## Refreshes overlay visibility and (only when the grid revision changed)
## rebuilds the fog state texture. Safe to call at any time.
func update_now() -> void:
	_refresh_count += 1
	if not is_active():
		_hide_overlay()
		return
	var grid: FogGrid = _resolve_grid()
	if grid == null or _overlay == null or _material == null:
		_hide_overlay()
		return
	_sync_uv_bounds(grid)
	var grid_id: int = grid.get_instance_id()
	if _texture == null or grid_id != _last_grid_id or grid.get_revision() != _last_revision:
		_rebuild_texture(grid)
		_last_grid_id = grid_id
		_last_revision = grid.get_revision()
	_overlay_visible = true
	if not _overlay.visible:
		_overlay.visible = true


func get_grid() -> FogGrid:
	return _resolve_grid()


func _hide_overlay() -> void:
	_overlay_visible = false
	if _overlay != null and is_instance_valid(_overlay) and _overlay.visible:
		_overlay.visible = false


func _resolve_grid() -> FogGrid:
	if _world == null or not is_instance_valid(_world):
		return null
	if not _world.has_method("get_visibility_service"):
		return null
	var service_raw: Variant = _world.call("get_visibility_service")
	if service_raw == null or not (service_raw is Object) or not is_instance_valid(service_raw as Object):
		return null
	var service: Object = service_raw as Object
	if not service.has_method("get_grid"):
		return null
	var grid_raw: Variant = service.call("get_grid", _player_id)
	if grid_raw is FogGrid:
		return grid_raw as FogGrid
	return null


## Rebuilds the overlay mesh when the grid bounds or the map's playable bounds
## differ from what the mesh was built for (e.g. a world configured with bounds
## other than the map's, or an in-place map rebuild with new bounds).
func _sync_uv_bounds(grid: FogGrid) -> void:
	var grid_bounds: Rect2 = grid.get_bounds()
	if grid_bounds.size.x <= 0.0 or grid_bounds.size.y <= 0.0:
		return
	var playable: Rect2 = _playable_bounds
	if _map != null and is_instance_valid(_map) and _map.has_method("get_playable_bounds"):
		var bounds_raw: Variant = _map.call("get_playable_bounds")
		if bounds_raw is Rect2:
			var candidate: Rect2 = bounds_raw as Rect2
			if candidate.size.x > 0.0 and candidate.size.y > 0.0:
				playable = candidate
	var playable_changed: bool = not playable.is_equal_approx(_playable_bounds)
	var grid_changed: bool = not grid_bounds.is_equal_approx(_uv_bounds)
	if not playable_changed and not grid_changed:
		return
	_playable_bounds = playable
	_uv_bounds = grid_bounds
	if not playable_changed:
		return
	_overlay_bounds = playable.grow(OVERLAY_MARGIN)
	_overlay_cols = clampi(int(ceil(_overlay_bounds.size.x / OVERLAY_CELL_SIZE)), 2, MAX_OVERLAY_COLS)
	_overlay_rows = clampi(int(ceil(_overlay_bounds.size.y / OVERLAY_CELL_SIZE)), 2, MAX_OVERLAY_ROWS)
	if _overlay != null and _overlay.mesh != null and _overlay_cols > 0 and _overlay_rows > 0:
		_overlay.mesh = _build_ground_mesh(_overlay_bounds, _overlay_cols, _overlay_rows)


func _build_overlay() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		if _overlay.get_parent() == self:
			remove_child(_overlay)
		_overlay.queue_free()
	_overlay = null
	_material = null
	_overlay_bounds = Rect2()
	_playable_bounds = Rect2()
	_uv_bounds = Rect2()
	_overlay_cols = 0
	_overlay_rows = 0
	if _map == null or not is_instance_valid(_map):
		return
	if not _map.has_method("get_playable_bounds"):
		return
	var raw_bounds: Variant = _map.call("get_playable_bounds")
	if not (raw_bounds is Rect2):
		return
	var playable: Rect2 = raw_bounds as Rect2
	if playable.size.x <= 0.0 or playable.size.y <= 0.0:
		return
	_playable_bounds = playable
	_uv_bounds = playable
	var grid: FogGrid = _resolve_grid()
	if grid != null:
		var grid_bounds: Rect2 = grid.get_bounds()
		if grid_bounds.size.x > 0.0 and grid_bounds.size.y > 0.0:
			_uv_bounds = grid_bounds
	_overlay_bounds = playable.grow(OVERLAY_MARGIN)
	_overlay_cols = clampi(int(ceil(_overlay_bounds.size.x / OVERLAY_CELL_SIZE)), 2, MAX_OVERLAY_COLS)
	_overlay_rows = clampi(int(ceil(_overlay_bounds.size.y / OVERLAY_CELL_SIZE)), 2, MAX_OVERLAY_ROWS)
	var mesh: ArrayMesh = _build_ground_mesh(_overlay_bounds, _overlay_cols, _overlay_rows)
	if mesh == null:
		return
	var instance := MeshInstance3D.new()
	instance.name = String(OVERLAY_NODE_NAME)
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_material = ShaderMaterial.new()
	var shader: Shader = load(SHADER_PATH) as Shader
	if shader != null:
		_material.shader = shader
	_material.set_shader_parameter("unexplored_color", UNEXPLORED_COLOR)
	_material.set_shader_parameter("explored_color", EXPLORED_COLOR)
	_material.set_shader_parameter("visible_alpha", 0.0)
	# Drawn after every transparent water/aura/VFX layer so the shroud always
	# owns non-visible terrain, lakes and ocean surfaces.
	_material.render_priority = 50
	instance.material_override = _material
	instance.visible = false
	add_child(instance)
	_overlay = instance


func _build_ground_mesh(bounds: Rect2, cols: int, rows: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	vertices.resize((cols + 1) * (rows + 1))
	normals.resize((cols + 1) * (rows + 1))
	uvs.resize((cols + 1) * (rows + 1))
	var uv_origin: Vector2 = _uv_bounds.position
	var uv_size: Vector2 = _uv_bounds.size
	for iz: int in range(rows + 1):
		var tz: float = float(iz) / float(rows)
		var z: float = bounds.position.y + tz * bounds.size.y
		for ix: int in range(cols + 1):
			var tx: float = float(ix) / float(cols)
			var x: float = bounds.position.x + tx * bounds.size.x
			var y: float = _sample_surface_height(x, z) + OVERLAY_HEIGHT_OFFSET
			var index: int = ix + iz * (cols + 1)
			vertices[index] = Vector3(x, y, z)
			normals[index] = Vector3.UP
			# UV spans the FogGrid bounds, not the grown overlay bounds, so the
			# texture lines up with authoritative cells; the shader treats
			# coordinates outside [0, 1] (the margin) as unexplored black.
			uvs[index] = Vector2(
				(x - uv_origin.x) / uv_size.x,
				(z - uv_origin.y) / uv_size.y
			)
	for iz: int in range(rows):
		for ix: int in range(cols):
			var top_left: int = ix + iz * (cols + 1)
			var top_right: int = top_left + 1
			var bottom_left: int = top_left + (cols + 1)
			var bottom_right: int = bottom_left + 1
			indices.append_array(PackedInt32Array([top_left, bottom_left, top_right, top_right, bottom_left, bottom_right]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Terrain height, raised to the water surface when the map has water so lakes,
## rivers and ocean archetypes are covered by the shroud.
func _sample_surface_height(x: float, z: float) -> float:
	var ground: float = _sample_ground_height(x, z)
	var water: float = _sample_water_surface_height()
	return maxf(ground, water) if is_finite(water) else ground


func _sample_ground_height(x: float, z: float) -> float:
	if _map == null or not is_instance_valid(_map) or not _map.has_method("get_ground_height"):
		return 0.0
	var raw: Variant = _map.call("get_ground_height", Vector3(x, 0.0, z))
	if (raw is float or raw is int) and is_finite(float(raw)):
		return float(raw)
	return 0.0


func _sample_water_surface_height() -> float:
	if _map == null or not is_instance_valid(_map):
		return -INF
	if _map.has_method("has_water"):
		var has_water_raw: Variant = _map.call("has_water")
		if has_water_raw is bool and not bool(has_water_raw):
			return -INF
	if not _map.has_method("get_water_surface_y"):
		return -INF
	var raw: Variant = _map.call("get_water_surface_y")
	if (raw is float or raw is int) and is_finite(float(raw)):
		return float(raw)
	return -INF


# --- Signals ------------------------------------------------------------------

func _connect_signals() -> void:
	if _world != null and is_instance_valid(_world) and _world.has_signal(&"visibility_updated"):
		var vis_sig: Signal = Signal(_world, &"visibility_updated")
		if not vis_sig.is_connected(_on_visibility_updated):
			vis_sig.connect(_on_visibility_updated)
			_world_connections.append([vis_sig, Callable(_on_visibility_updated)])
	if _map != null and is_instance_valid(_map) and _map.has_signal(&"map_ready"):
		var map_sig: Signal = Signal(_map, &"map_ready")
		if not map_sig.is_connected(_on_map_ready):
			map_sig.connect(_on_map_ready)
			_map_signal_connected = true


func _disconnect_signals() -> void:
	for entry: Variant in _world_connections:
		if not (entry is Array) or (entry as Array).size() < 2:
			continue
		var parts: Array = entry as Array
		var sig: Signal = parts[0] as Signal
		var callback: Callable = parts[1] as Callable
		if (
			_world != null and is_instance_valid(_world) and sig.get_object() == _world
			and callback.is_valid() and sig.is_connected(callback)
		):
			sig.disconnect(callback)
	_world_connections.clear()
	if (
		_map_signal_connected and _map != null and is_instance_valid(_map)
		and _map.has_signal(&"map_ready")
	):
		var map_sig: Signal = Signal(_map, &"map_ready")
		if map_sig.is_connected(_on_map_ready):
			map_sig.disconnect(_on_map_ready)
	_map_signal_connected = false


## Immediate overlay refresh when the bound viewer's fog grid revision changes.
func _on_visibility_updated(viewer_id: int) -> void:
	if viewer_id != _player_id:
		return
	if _defer_signal_refresh:
		if _auto_process:
			_signal_refresh_pending = true
		return
	if _auto_process and is_active():
		update_now()


## In-place map rebuild: drop cached texture + rebuild the terrain-following
## overlay mesh for the rebuilt playable bounds on the next refresh.
func _on_map_ready() -> void:
	_last_revision = -1
	_last_grid_id = 0
	_texture = null
	_image = null
	if _auto_process and is_active():
		update_now()


func _rebuild_texture(grid: FogGrid) -> void:
	var cols: int = grid.get_cols()
	var rows: int = grid.get_rows()
	var states: PackedByteArray = grid.get_states()
	if cols <= 0 or rows <= 0 or states.size() != cols * rows:
		_texture = null
		_image = null
		if _material != null:
			_material.set_shader_parameter("fog_state", null)
		return
	var pixels := PackedByteArray()
	pixels.resize(cols * rows * 4)
	for index: int in range(states.size()):
		var state: int = states[index]
		var offset: int = index * 4
		pixels[offset] = 255 if state == FogGrid.STATE_VISIBLE else 0
		pixels[offset + 1] = 255 if state != FogGrid.STATE_UNEXPLORED else 0
		pixels[offset + 2] = 0
		pixels[offset + 3] = 255
	var image: Image = Image.create_from_data(cols, rows, false, Image.FORMAT_RGBA8, pixels)
	_image = image
	_texture = ImageTexture.create_from_image(image)
	_texture_rebuild_count += 1
	if _material != null:
		_material.set_shader_parameter("fog_state", _texture)
