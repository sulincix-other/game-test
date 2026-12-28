class_name TerritorySiteVisualLayer
extends Node3D
## Presentation layer that mirrors capture sites as [TerritorySiteVisual]
## landmarks (Claim Spire + capture ring + progress arc). It accepts either
## world snapshot rows from [SkirmishWorld.get_capture_sites] (reached through
## [method sync_from_world]) or flat network mirror rows `{site_id, x, y, z,
## owner_team, capturing_team, progress, contested}` (through
## [method sync_from_mirror] / [method sync_sites]).
##
## Stale sites are freed on every sync, so the layer always matches the
## authoritative site set. It never mutates site state and never creates
## physics bodies/colliders (capture access is unobstructed).

const DEFAULT_CAPTURE_RADIUS: float = 4.5

var _visuals: Dictionary = {}
var _elapsed: float = 0.0
var _pulse_enabled: bool = true
var _ground_provider: Callable = Callable()
var _sync_count: int = 0
var _build_count: int = 0
var _removed_count: int = 0


## Reconciles visuals with [param rows] (site snapshot dictionaries). Optional
## [param ground_provider] `(x, z) -> float` projects ground height for rows
## that do not carry a world position.
func sync_sites(rows: Array[Dictionary], ground_provider: Callable = Callable()) -> void:
	_ground_provider = ground_provider
	_sync_count += 1
	var live: Dictionary = {}
	for raw_row: Dictionary in rows:
		var row: Dictionary = raw_row
		var site_key: String = String(row.get("site_id", "")).strip_edges()
		if site_key.is_empty():
			continue
		live[site_key] = true
		var radius: float = _radius_for(row)
		var visual: TerritorySiteVisual = _visuals.get(site_key, null) as TerritorySiteVisual
		if (
			visual != null and is_instance_valid(visual)
			and absf(visual.get_capture_radius() - radius) > 0.01
		):
			_visuals.erase(site_key)
			_remove_visual(visual)
			visual = null
		var world_position: Vector3 = _resolve_position(row)
		if visual == null:
			visual = TerritorySiteVisual.new()
			add_child(visual)
			visual.configure(
				StringName(site_key), radius,
				world_position.x, world_position.y, world_position.z
			)
			_visuals[site_key] = visual
			_build_count += 1
		else:
			visual.set_world_position(world_position)
		visual.apply_state(
			int(row.get("owner_team", 0)),
			int(row.get("capturing_team", 0)),
			float(row.get("progress", 0.0)),
			bool(row.get("contested", false))
		)
	for raw_key: Variant in _visuals.keys():
		var key: String = String(raw_key)
		if live.has(key):
			continue
		var stale: TerritorySiteVisual = _visuals[raw_key] as TerritorySiteVisual
		_visuals.erase(raw_key)
		_remove_visual(stale)


## Mirrors [param world]'s capture sites (empty when territory is disabled or
## the world lacks the API).
func sync_from_world(world: Node) -> void:
	var rows: Array[Dictionary] = []
	if world != null and is_instance_valid(world) and world.has_method("get_capture_sites"):
		var raw_sites: Variant = world.call("get_capture_sites")
		if raw_sites is Array:
			for raw_site: Variant in raw_sites as Array:
				if raw_site is Dictionary:
					rows.append(raw_site as Dictionary)
	sync_sites(rows)


## Mirrors flat site rows from [param mirror] (NetworkMatchMirror.get_sites()),
## projecting ground height through [param ground_provider] when supplied.
func sync_from_mirror(mirror: Object, ground_provider: Callable = Callable()) -> void:
	var rows: Array[Dictionary] = []
	if mirror != null and is_instance_valid(mirror) and mirror.has_method("get_sites"):
		var raw_sites: Variant = mirror.call("get_sites")
		if raw_sites is Array:
			for raw_site: Variant in raw_sites as Array:
				if raw_site is Dictionary:
					rows.append(raw_site as Dictionary)
	sync_sites(rows, ground_provider)


func clear() -> void:
	for raw_key: Variant in _visuals.keys():
		var visual: TerritorySiteVisual = _visuals[raw_key] as TerritorySiteVisual
		_remove_visual(visual)
	_visuals.clear()
	_elapsed = 0.0


## Advances flame flicker and contested/progress pulse.
func advance(delta: float) -> void:
	if not _pulse_enabled or delta <= 0.0 or not is_finite(delta):
		return
	_elapsed += delta
	for raw_key: Variant in _visuals.keys():
		var visual: TerritorySiteVisual = _visuals[raw_key] as TerritorySiteVisual
		if visual != null and is_instance_valid(visual):
			visual.advance(delta, _elapsed)


func _remove_visual(visual: TerritorySiteVisual) -> void:
	if visual == null or not is_instance_valid(visual):
		return
	_removed_count += 1
	if visual.get_parent() == self:
		remove_child(visual)
	visual.queue_free()


func _radius_for(row: Dictionary) -> float:
	var definition: Variant = row.get("definition", null)
	if definition is CaptureSiteDefinition:
		return clampf((definition as CaptureSiteDefinition).capture_radius, 0.8, 12.0)
	var raw_radius: Variant = row.get("capture_radius", row.get("radius", null))
	if raw_radius is float or raw_radius is int:
		return clampf(float(raw_radius), 0.8, 12.0)
	var site_key: String = String(row.get("site_id", "")).strip_edges()
	if not site_key.is_empty():
		var registered: CaptureSiteDefinition = CaptureSiteRegistry.get_definition(StringName(site_key))
		if registered != null:
			return clampf(registered.capture_radius, 0.8, 12.0)
	return DEFAULT_CAPTURE_RADIUS


func _resolve_position(row: Dictionary) -> Vector3:
	var raw_position: Variant = row.get("position", null)
	var x: float = 0.0
	var y: float = 0.0
	var z: float = 0.0
	if raw_position is Vector3:
		var pos: Vector3 = raw_position as Vector3
		x = pos.x
		y = pos.y
		z = pos.z
	else:
		x = float(row.get("x", 0.0))
		y = float(row.get("y", 0.0))
		z = float(row.get("z", 0.0))
	if _ground_provider.is_valid():
		var ground_raw: Variant = _ground_provider.call(x, z)
		if ground_raw is float or ground_raw is int:
			y = float(ground_raw)
	return Vector3(x, y, z)


func get_site_visual(site_id: StringName) -> TerritorySiteVisual:
	return _visuals.get(String(site_id), null) as TerritorySiteVisual


func get_site_visual_by_key(site_key: String) -> TerritorySiteVisual:
	return _visuals.get(site_key, null) as TerritorySiteVisual


func get_site_visual_count() -> int:
	return _visuals.size()


func get_site_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for raw_key: Variant in _visuals.keys():
		ids.append(StringName(String(raw_key)))
	ids.sort()
	return ids


func has_site(site_id: StringName) -> bool:
	return _visuals.has(String(site_id))


func get_positions() -> Dictionary:
	var positions: Dictionary = {}
	for raw_key: Variant in _visuals.keys():
		var visual: TerritorySiteVisual = _visuals[raw_key] as TerritorySiteVisual
		if visual != null and is_instance_valid(visual):
			positions[StringName(String(raw_key))] = visual.position
	return positions


func get_elapsed_seconds() -> float:
	return _elapsed


func get_sync_count() -> int:
	return _sync_count


func get_build_count() -> int:
	return _build_count


func get_removed_count() -> int:
	return _removed_count


func set_pulse_enabled(enabled: bool) -> void:
	_pulse_enabled = enabled


func is_pulse_enabled() -> bool:
	return _pulse_enabled
