class_name WorldHealthBarLayer
extends CanvasLayer
## Presentation-only contextual health bars drawn above buildings and soldiers.
##
## A screen-space CanvasLayer (index [constant LAYER_INDEX], above the 3D world
## and below the HUD at layer 10) holding one full-rect [Control] that paints
## bars in [method _draw]. No input capture (mouse filter ignore, no focus) and
## no gameplay mutation: entity state is polled read-only from the world each
## tick and [HealthBarRules] decides visibility, priority, fade and geometry.
##
## Per-entity tracking (damage drops, attack activity, construction completion
## times) lives in [Entry] records keyed by entity id. The layer clock is its
## own monotonic accumulator advanced by [method advance] (called from
## [method _process] when auto-process is on), so tests can step it
## deterministically alongside the simulation. Hidden-by-fog and dead entities
## are dropped immediately (no ghost bars in fog, no fade leak).
##
## Wiring: [SkirmishMatch] creates one layer, calls [method configure] with the
## world, an active-camera provider callable, the local player id and the
## selection model, toggles hero mode via [method set_hero_mode_active], and
## pauses/hides it with the pause menu and match end. See
## docs/integration/world_health_bars.md.

const LAYER_INDEX: int = 8
const NEVER_TIME: float = -1000000.0
const ALPHA_EPSILON: float = 0.004
const CANDIDATE_REFRESH_INTERVAL: float = 0.1
const MAX_DRAW_DISTANCE: float = 150.0

## Health fill colours by allegiance (own/allied blue, enemy red, neutral tan).
const COLOR_OWN: Color = Color(0.235, 0.573, 0.965, 1.0)
const COLOR_ENEMY: Color = Color(0.925, 0.278, 0.227, 1.0)
const COLOR_NEUTRAL: Color = Color(0.84, 0.76, 0.56, 1.0)
## Bar chrome: near-black warm border, dark brown track, gold selected border.
const COLOR_BORDER: Color = Color(0.035, 0.03, 0.025, 0.96)
const COLOR_BORDER_SELECTED: Color = Color(1.0, 0.855, 0.55, 0.98)
const COLOR_BACKGROUND: Color = Color(0.105, 0.082, 0.065, 0.92)
## Secondary progress strip: gold for construction, teal for in-place upgrades.
const COLOR_CONSTRUCTION: Color = Color(0.96, 0.72, 0.29, 1.0)
const COLOR_UPGRADE: Color = Color(0.42, 0.86, 0.80, 1.0)

const FALLBACK_FOOTPRINT: Vector2 = Vector2(2.2, 2.2)
const FALLBACK_SELECTION_RADIUS: float = 0.55
const FALLBACK_ANCHOR_MIN: float = 0.0

## Full-rect paint surface. Ignores mouse/keyboard input entirely.
class BarsCanvas:
	extends Control

	var _layer: WorldHealthBarLayer = null

	func _draw() -> void:
		if _layer != null:
			_layer._draw_bars(self)

## Per-entity runtime tracking (never gameplay state; purely presentational).
class Entry:
	extends RefCounted

	var entity_id: int = 0
	var kind: StringName = &""
	var entity: Node3D = null
	var last_ratio: float = 1.0
	var last_health: float = 0.0
	var last_max_health: float = 1.0
	var last_constructed: bool = true
	var last_damage_time: float = NEVER_TIME
	var last_combat_time: float = NEVER_TIME
	var last_completed_time: float = NEVER_TIME
	var alpha: float = 0.0
	var needed: bool = false
	var observation: HealthBarRules.Observation = null
	var static_cached: bool = false
	var is_worker: bool = false
	var is_naval: bool = false
	var is_hero: bool = false
	var selection_radius: float = 0.0
	var footprint: Vector2 = Vector2.ZERO
	var hostile_owner: int = -2
	var hostile_cached: bool = false
	var has_task_getter: bool = false
	var has_cooldown_getter: bool = false

## Sort key caching one HealthBarRules.priority score per observation so the
## ranking comparator never recomputes rules O(n log n) times.
class RankedObservation:
	extends RefCounted

	var observation: HealthBarRules.Observation = null
	var priority: float = 0.0
	var entity_id: int = 0

## One projected, ready-to-draw bar for the current tick.
class BarDraw:
	extends RefCounted

	var entity_id: int = 0
	var kind: StringName = &""
	var rect: Rect2 = Rect2()
	var anchor_screen: Vector2 = Vector2.ZERO
	var fill_ratio: float = 1.0
	var fill_color: Color = Color.WHITE
	var secondary_kind: StringName = &""
	var secondary_progress: float = 0.0
	var selected: bool = false
	var hostile: bool = false
	var emphasized: bool = false
	var needed: bool = false
	var alpha: float = 1.0
	var priority: float = 0.0

var _canvas: BarsCanvas = null
var _world: Node3D = null
var _camera_provider: Callable = Callable()
var _selection: Variant = null
var _player_id: int = 1
var _auto_process: bool = true
var _display_enabled: bool = true
var _hero_mode_active: bool = false
var _clock: float = 0.0
var _entries: Dictionary = {}
var _drawn_bars: Array[BarDraw] = []
var _bar_index: Dictionary = {}
var _had_drawn_bars: bool = false
var _building_anchor_cache: Dictionary = {}
var _watched_buildings: Dictionary = {}
var _last_camera: Camera3D = null
var _last_viewport_size: Vector2 = Vector2.ZERO
var _candidate_cache: Array[Node3D] = []
var _candidate_elapsed: float = CANDIDATE_REFRESH_INTERVAL
var _bar_pool: Array[BarDraw] = []
var _world_has_visibility_query: bool = false
var _world_has_hostile_query: bool = false

func _init() -> void:
	name = "WorldHealthBarLayer"
	layer = LAYER_INDEX
	_ensure_canvas()

func _ready() -> void:
	_ensure_canvas()
	set_process(_auto_process)
	_canvas.queue_redraw()

func _process(delta: float) -> void:
	if not _auto_process:
		return
	advance(delta)

func _exit_tree() -> void:
	if _canvas != null and is_instance_valid(_canvas):
		_canvas.queue_redraw()

# --- Public API ---------------------------------------------------------------

## Binds the layer to [param world] for local [param player_id]. The camera
## provider is a [Callable] returning the active [Camera3D] (RTS rig camera or
## the third-person hero camera while hero mode is active). Resets all bars.
func configure(
	world: Node3D,
	camera_provider: Callable,
	player_id: int = 1,
	selection: Variant = null
) -> void:
	_ensure_canvas()
	_disconnect_world_signals()
	_world = world if world != null and is_instance_valid(world) else null
	_world_has_visibility_query = _world != null and _world.has_method("is_entity_visible_to")
	_world_has_hostile_query = _world != null and _world.has_method("is_hostile")
	_connect_world_signals()
	_camera_provider = camera_provider
	_player_id = player_id
	_selection = selection
	_clock = 0.0
	_entries.clear()
	_drawn_bars.clear()
	_bar_index.clear()
	_building_anchor_cache.clear()
	_watched_buildings.clear()
	_had_drawn_bars = false
	_last_camera = null
	_last_viewport_size = Vector2.ZERO
	_candidate_cache.clear()
	_candidate_elapsed = CANDIDATE_REFRESH_INTERVAL
	_bar_pool.clear()
	set_process(_auto_process)
	_canvas.queue_redraw()

func _connect_world_signals() -> void:
	if _world == null or not is_instance_valid(_world): return
	var callback: Callable = Callable(self, "_on_world_entities_changed")
	if _world.has_signal(&"entity_spawned") and not _world.is_connected(&"entity_spawned", callback):
		_world.connect(&"entity_spawned", callback)
	if _world.has_signal(&"entity_removed") and not _world.is_connected(&"entity_removed", callback):
		_world.connect(&"entity_removed", callback)

func _disconnect_world_signals() -> void:
	if _world == null or not is_instance_valid(_world): return
	var callback: Callable = Callable(self, "_on_world_entities_changed")
	if _world.has_signal(&"entity_spawned") and _world.is_connected(&"entity_spawned", callback):
		_world.disconnect(&"entity_spawned", callback)
	if _world.has_signal(&"entity_removed") and _world.is_connected(&"entity_removed", callback):
		_world.disconnect(&"entity_removed", callback)

func _on_world_entities_changed(_unused: Variant) -> void:
	_candidate_elapsed = CANDIDATE_REFRESH_INTERVAL

## Swaps the active-camera provider (e.g. after hero-mode camera changes).
func set_camera_provider(camera_provider: Callable) -> void:
	_camera_provider = camera_provider

## Swaps the selection model used for the "selected shows a bar" rule.
func set_selection(selection: Variant) -> void:
	_selection = selection

func set_local_player_id(player_id: int) -> void:
	_player_id = player_id

## True while hero mode owns the camera: the local hero's own bar is hidden
## because [HeroModeOverlay] shows its health in the overlay card.
func set_hero_mode_active(active: bool) -> void:
	_hero_mode_active = active

## Enables/disables per-frame ticking. While disabled the layer freezes its
## current bars (tests step it manually through [method advance]).
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(enabled)

func is_auto_process_enabled() -> bool:
	return _auto_process

## Shows or hides the bar canvas without discarding tracking state (used by
## the pause menu so frozen bars never sit under the pause overlay).
func set_display_enabled(enabled: bool) -> void:
	_display_enabled = enabled
	if not enabled:
		_drawn_bars.clear()
		_bar_index.clear()
	_update_canvas_visibility()
	if _canvas != null:
		_canvas.queue_redraw()

func is_display_enabled() -> bool:
	return _display_enabled

## Drops every tracked entity and bar (match end, world rebuild, restart).
func clear_all() -> void:
	_entries.clear()
	_drawn_bars.clear()
	_bar_index.clear()
	_building_anchor_cache.clear()
	_watched_buildings.clear()
	_candidate_cache.clear()
	_candidate_elapsed = CANDIDATE_REFRESH_INTERVAL
	_bar_pool.clear()
	_had_drawn_bars = false
	_clock = 0.0
	if _canvas != null:
		_canvas.queue_redraw()

## The camera used for the most recent projection pass (null before first tick).
func get_active_camera() -> Camera3D:
	return _last_camera if _last_camera != null and is_instance_valid(_last_camera) else null
func get_paint_canvas() -> Control:
	_ensure_canvas()
	return _canvas
func get_layer_index() -> int:
	return layer
func get_clock() -> float:
	return _clock
func get_tracked_entity_count() -> int:
	return _entries.size()
## Bars currently drawn (projected on screen with alpha above the cutoff).
func get_drawn_bar_count() -> int:
	return _drawn_bars.size()
## Alias used by tests/automation: how many bars are on screen right now.
func get_visible_bar_count() -> int:
	return _drawn_bars.size()
## True while [param entity_id] has a bar drawn this tick.
func has_bar(entity_id: int) -> bool:
	return _bar_index.has(entity_id)
## Fade alpha of a tracked bar (0 when never shown / already hidden).
func get_bar_alpha(entity_id: int) -> float:
	var entry: Entry = _entries.get(entity_id) as Entry
	return entry.alpha if entry != null else 0.0
## True when [param entity_id] is tracked and its rules say it needs a bar.
func is_bar_needed(entity_id: int) -> bool:
	var entry: Entry = _entries.get(entity_id) as Entry
	return entry != null and entry.needed
func get_bar_ids() -> Array[int]:
	var ids: Array[int] = []
	for bar: BarDraw in _drawn_bars:
		ids.append(bar.entity_id)
	ids.sort()
	return ids
func get_bar_rect(entity_id: int) -> Rect2:
	var bar: BarDraw = _bar_index.get(entity_id) as BarDraw
	return bar.rect if bar != null else Rect2()
func get_bar_screen_anchor(entity_id: int) -> Vector2:
	var bar: BarDraw = _bar_index.get(entity_id) as BarDraw
	return bar.anchor_screen if bar != null else Vector2.ZERO
func get_bar_fill_ratio(entity_id: int) -> float:
	var bar: BarDraw = _bar_index.get(entity_id) as BarDraw
	return bar.fill_ratio if bar != null else 0.0
func get_bar_fill_color(entity_id: int) -> Color:
	var bar: BarDraw = _bar_index.get(entity_id) as BarDraw
	return bar.fill_color if bar != null else Color(0.0, 0.0, 0.0, 0.0)
func get_bar_secondary_kind(entity_id: int) -> StringName:
	var bar: BarDraw = _bar_index.get(entity_id) as BarDraw
	return bar.secondary_kind if bar != null else &""
func get_bar_secondary_progress(entity_id: int) -> float:
	var bar: BarDraw = _bar_index.get(entity_id) as BarDraw
	return bar.secondary_progress if bar != null else 0.0
func get_bar_priority(entity_id: int) -> float:
	var bar: BarDraw = _bar_index.get(entity_id) as BarDraw
	return bar.priority if bar != null else -1.0
## True when the paint surface is allowed to draw (pause menu hides it).
func is_canvas_visible() -> bool:
	return _canvas != null and _canvas.visible and _display_enabled

# --- Tracking + projection tick -------------------------------------------------

## Advances the layer clock by [param delta] and rebuilds the drawn bar list.
## Pure presentation step: reads world state, never calls gameplay mutators.
func advance(delta: float) -> void:
	_ensure_canvas()
	var step: float = maxf(delta, 0.0)
	_clock += step
	var previous_ids: Array = _entries.keys()
	var alive_ids: Dictionary = {}
	var observations: Array[HealthBarRules.Observation] = []
	var camera: Camera3D = _resolve_camera()
	_last_camera = camera
	_last_viewport_size = _viewport_size()
	if _world != null and is_instance_valid(_world) and _player_id > 0:
		_candidate_elapsed += step
		if _candidate_elapsed >= CANDIDATE_REFRESH_INTERVAL:
			_candidate_elapsed = 0.0
			_candidate_cache = _collect_candidates()
		_collect_observations(alive_ids, observations)
	for raw_id: Variant in previous_ids:
		var old_id: int = int(raw_id)
		if not alive_ids.has(old_id):
			_drop_entry(old_id)
	var kept: Array[HealthBarRules.Observation] = _rank_observations(observations)
	var kept_ids: Dictionary = {}
	for obs: HealthBarRules.Observation in kept:
		kept_ids[obs.entity_id] = true
	var fading_ids: Array[int] = []
	for raw_id: Variant in _entries.keys():
		var entry_id: int = int(raw_id)
		var entry: Entry = _entries[entry_id] as Entry
		entry.needed = kept_ids.has(entry_id)
		entry.alpha = HealthBarRules.fade_step(entry.alpha, entry.needed, step)
		if not entry.needed and entry.alpha <= 0.0:
			fading_ids.append(entry_id)
	for faded_id: int in fading_ids:
		_drop_entry(faded_id)
	var bars_changed: bool = _rebuild_drawn_bars(camera)
	_update_canvas_visibility()
	var has_bars: bool = not _drawn_bars.is_empty()
	if bars_changed or has_bars != _had_drawn_bars:
		_canvas.queue_redraw()
	_had_drawn_bars = has_bars

## Signal hook: a tracked construction site finished -> start completion linger.
func _on_building_construction_completed(entity_id: int) -> void:
	var entry: Entry = _entries.get(entity_id) as Entry
	if entry != null:
		entry.last_completed_time = _clock

# --- Internal helpers -----------------------------------------------------------

func _ensure_canvas() -> void:
	if _canvas != null and is_instance_valid(_canvas):
		return
	_canvas = BarsCanvas.new()
	_canvas.name = "BarsCanvas"
	_canvas._layer = self
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.focus_mode = Control.FOCUS_NONE
	_canvas.anchor_right = 1.0
	_canvas.anchor_bottom = 1.0
	_canvas.offset_left = 0.0
	_canvas.offset_top = 0.0
	_canvas.offset_right = 0.0
	_canvas.offset_bottom = 0.0
	_canvas.visible = _display_enabled
	add_child(_canvas)

func _update_canvas_visibility() -> void:
	if _canvas != null and is_instance_valid(_canvas):
		_canvas.visible = _display_enabled

func _viewport_size() -> Vector2:
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return Vector2.ZERO
	return viewport.get_visible_rect().size

func _resolve_camera() -> Camera3D:
	if _camera_provider.is_valid():
		var raw: Variant = _camera_provider.call()
		if raw is Camera3D:
			var provided: Camera3D = raw as Camera3D
			if is_instance_valid(provided) and provided.is_inside_tree():
				return provided
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return null
	var active: Camera3D = viewport.get_camera_3d()
	if active != null and is_instance_valid(active):
		return active
	return null

func _drop_entry(entity_id: int) -> void:
	_entries.erase(entity_id)
	_building_anchor_cache.erase(entity_id)

# --- Observation collection -----------------------------------------------------

func _collect_observations(
	alive_ids: Dictionary,
	observations: Array[HealthBarRules.Observation]
) -> void:
	for entity: Node3D in _candidate_cache:
		if not is_instance_valid(entity):
			continue
		var entity_id: int = _entity_id(entity)
		var entry: Entry = _entries.get(entity_id) as Entry
		var kind: StringName = entry.kind if entry != null else _entity_kind(entity)
		if kind != HealthBarRules.KIND_UNIT and kind != HealthBarRules.KIND_BUILDING:
			continue
		if not _entity_alive(entity) or _is_natural_feature(entity):
			if entry != null: _drop_entry(entity_id)
			continue
		alive_ids[entity_id] = true
		if not _entity_visible(entity):
			# Fog-hidden entities are untracked immediately: no stale timers and
			# no ghost bar leaking knowledge of unseen enemies.
			_drop_entry(entity_id)
			continue
		if not entity.has_method("get_health") or not entity.has_method("get_max_health"):
			continue
		var is_new: bool = entry == null
		if is_new:
			entry = Entry.new()
			entry.entity_id = entity_id
			entry.kind = kind
			entry.entity = entity
			entry.has_task_getter = entity.has_method("get_task")
			entry.has_cooldown_getter = entity.has_method("get_attack_cooldown")
			entry.observation = HealthBarRules.Observation.new()
		var obs: HealthBarRules.Observation = entry.observation
		if obs == null:
			obs = HealthBarRules.Observation.new()
			entry.observation = obs
		_observe_into(entity, entity_id, kind, entry, obs)
		if is_new:
			entry.last_ratio = obs.health_ratio
			entry.last_health = obs.health
			entry.last_max_health = obs.max_health
			entry.last_constructed = obs.constructed
			if HealthBarRules.is_damaged_ratio(obs.health_ratio):
				entry.last_damage_time = _clock
				if kind == HealthBarRules.KIND_UNIT:
					entry.last_combat_time = _clock
			if kind == HealthBarRules.KIND_UNIT and (
				obs.in_attack_task or obs.attack_cooldown_active
			):
				entry.last_combat_time = _clock
			_entries[entity_id] = entry
		else:
			if obs.health_ratio < entry.last_ratio - HealthBarRules.HEALTH_DROP_EPSILON:
				entry.last_damage_time = _clock
				if kind == HealthBarRules.KIND_UNIT:
					entry.last_combat_time = _clock
			if kind == HealthBarRules.KIND_BUILDING:
				if obs.constructed and not entry.last_constructed:
					entry.last_completed_time = _clock
			if kind == HealthBarRules.KIND_UNIT and (
				obs.in_attack_task or obs.attack_cooldown_active
			):
				entry.last_combat_time = _clock
			entry.entity = entity
			entry.last_ratio = obs.health_ratio
			entry.last_health = obs.health
			entry.last_max_health = obs.max_health
			entry.last_constructed = obs.constructed
		if kind == HealthBarRules.KIND_BUILDING:
			_watch_construction(entity, entity_id)
		obs.elapsed_since_damage = _elapsed_since(entry.last_damage_time)
		obs.elapsed_since_combat = _elapsed_since(entry.last_combat_time)
		obs.elapsed_since_completed = _elapsed_since(entry.last_completed_time)
		entry.needed = HealthBarRules.is_bar_needed(obs)
		if entry.needed:
			observations.append(obs)

## Equivalent to HealthBarRules.rank_observations(observations, MAX_VISIBLE_BARS)
## (all entries in [param observations] already passed is_bar_needed), but
## caches each observation's priority once instead of recomputing it inside
## every sort comparison. Deterministic order: priority desc, entity id asc.
func _rank_observations(
	observations: Array[HealthBarRules.Observation]
) -> Array[HealthBarRules.Observation]:
	var ranked: Array[RankedObservation] = []
	for obs: HealthBarRules.Observation in observations:
		if obs == null:
			continue
		var key := RankedObservation.new()
		key.observation = obs
		key.priority = HealthBarRules.priority(obs)
		key.entity_id = obs.entity_id
		ranked.append(key)
	ranked.sort_custom(func(a: RankedObservation, b: RankedObservation) -> bool:
		if not is_equal_approx(a.priority, b.priority):
			return a.priority > b.priority
		return a.entity_id < b.entity_id
	)
	var limit: int = maxi(HealthBarRules.MAX_VISIBLE_BARS, 0)
	if ranked.size() > limit:
		ranked.resize(limit)
	var kept: Array[HealthBarRules.Observation] = []
	for key: RankedObservation in ranked:
		kept.append(key.observation)
	return kept


func _elapsed_since(event_time: float) -> float:
	if event_time <= NEVER_TIME * 0.5:
		return HealthBarRules.UNIT_COMBAT_LINGER + 1000.0
	return maxf(_clock - event_time, 0.0)

func _observe_into(
	entity: Node3D,
	entity_id: int,
	kind: StringName,
	entry: Entry,
	obs: HealthBarRules.Observation
) -> void:
	var health: float = _call_float(entity, &"get_health", 0.0)
	var max_health: float = _call_float(entity, &"get_max_health", 0.0)
	var ratio: float = clampf(health / max_health, 0.0, 1.0) if max_health > 0.0 else 0.0
	obs.entity_id = entity_id
	obs.kind = kind
	obs.owner_player_id = _read_owner_id(entity)
	if entry.hostile_owner != obs.owner_player_id:
		entry.hostile_owner = obs.owner_player_id
		entry.hostile_cached = _is_hostile(obs.owner_player_id)
	obs.hostile = entry.hostile_cached
	obs.alive = true
	obs.visible_to_local = true
	obs.health = health
	obs.max_health = max_health
	obs.health_ratio = ratio
	obs.selected = _is_entity_selected(entity)
	obs.hero_mode_active = _hero_mode_active
	if kind == HealthBarRules.KIND_BUILDING:
		if not entry.static_cached:
			entry.footprint = _read_footprint(entity)
			entry.static_cached = true
		obs.constructed = _call_bool(entity, &"is_constructed", true)
		obs.construction_progress = clampf(
			_call_float(entity, &"get_construction_progress", 1.0), 0.0, 1.0
		)
		obs.upgrade_progress = clampf(
			_call_float(entity, &"get_upgrade_progress", 0.0), 0.0, 1.0
		)
		return
	if not entry.static_cached:
		entry.selection_radius = _call_float(
			entity, &"get_selection_radius", FALLBACK_SELECTION_RADIUS
		)
		entry.is_worker = _read_is_worker(entity)
		entry.is_naval = _read_is_naval(entity)
		entry.is_hero = _read_is_hero(entity)
		var defn: Variant = entity.get("definition")
		if defn is Resource:
			obs.model_key = StringName(str((defn as Resource).get("model_key")))
			obs.unit_role = StringName(str((defn as Resource).get("role")))
		entry.static_cached = true
	# Unit-specific fields.
	obs.selection_radius = entry.selection_radius
	obs.is_worker = entry.is_worker
	obs.is_naval = entry.is_naval
	obs.is_hero = entry.is_hero
	obs.is_local_hero = obs.is_hero and obs.owner_player_id == _player_id
	obs.hero_mounted = obs.is_hero and _world != null and is_instance_valid(_world) and _world.has_method("is_hero_mounted") and bool(_world.call("is_hero_mounted", obs.owner_player_id))
	obs.in_attack_task = false
	obs.attack_cooldown_active = false
	if entry.has_task_getter:
		var task: StringName = StringName(str(entity.call("get_task")))
		obs.in_attack_task = task == HealthBarRules.ATTACK_TASK_ID
	if entry.has_cooldown_getter:
		var cooldown: float = _call_float(entity, &"get_attack_cooldown", 0.0)
		obs.attack_cooldown_active = cooldown > HealthBarRules.ATTACK_COOLDOWN_EPSILON

func _collect_candidates() -> Array[Node3D]:
	var result: Array[Node3D] = []
	if _world == null or not is_instance_valid(_world):
		return result
	var raw: Variant = null
	if _world.has_method("get_selectables"):
		raw = _world.call("get_selectables")
	if raw is Array:
		for item: Variant in raw as Array:
			if item is Node3D and is_instance_valid(item as Node3D):
				result.append(item as Node3D)
	result.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return _entity_id(a) < _entity_id(b)
	)
	return result

func _watch_construction(entity: Node3D, entity_id: int) -> void:
	if _watched_buildings.has(entity_id):
		return
	if not entity.has_signal(&"construction_completed"):
		return
	var callback: Callable = _on_building_construction_completed.bind(entity_id)
	if entity.is_connected(&"construction_completed", callback):
		_watched_buildings[entity_id] = true
		return
	if entity.connect(&"construction_completed", callback) == OK:
		_watched_buildings[entity_id] = true

func _entity_id(entity: Node3D) -> int:
	var raw: Variant = entity.get("entity_id")
	if raw is int or raw is float:
		return int(raw)
	return entity.get_instance_id()

func _entity_kind(entity: Node3D) -> StringName:
	if not entity.has_method("get_entity_kind"):
		return &""
	return StringName(str(entity.call("get_entity_kind")))

func _entity_alive(entity: Node3D) -> bool:
	if entity.has_method("is_alive"):
		return bool(entity.call("is_alive"))
	return true


func _is_natural_feature(entity: Node3D) -> bool:
	return entity.has_method("is_natural_feature") and bool(entity.call("is_natural_feature"))

func _entity_visible(entity: Node3D) -> bool:
	if _world == null or not is_instance_valid(_world):
		return false
	if _world_has_visibility_query:
		return bool(_world.call("is_entity_visible_to", _player_id, entity))
	return true

func _read_owner_id(entity: Node3D) -> int:
	var raw: Variant = entity.get("owner_player_id")
	if raw is int or raw is float:
		return int(raw)
	return 0

func _is_hostile(owner_player_id: int) -> bool:
	if owner_player_id <= 0 or owner_player_id == _player_id:
		return false
	if _world != null and is_instance_valid(_world) and _world_has_hostile_query:
		return bool(_world.call("is_hostile", _player_id, owner_player_id))
	return true

func _is_entity_selected(entity: Node3D) -> bool:
	if entity.has_method("is_selected") and bool(entity.call("is_selected")):
		return true
	if _selection != null and is_instance_valid(_selection) and _selection is Object:
		if (_selection as Object).has_method("has_entity"):
			return bool((_selection as Object).call("has_entity", entity))
	return false

func _call_float(entity: Node3D, method_name: StringName, fallback: float) -> float:
	if not entity.has_method(method_name):
		return fallback
	var value: float = float(entity.call(method_name))
	return value if is_finite(value) else fallback

func _call_bool(entity: Node3D, method_name: StringName, fallback: bool) -> bool:
	if not entity.has_method(method_name):
		return fallback
	return bool(entity.call(method_name))

func _read_is_worker(entity: Node3D) -> bool:
	if entity.has_method("is_worker"):
		return bool(entity.call("is_worker"))
	var definition: Variant = entity.get("definition")
	if definition != null and definition is Resource:
		return StringName(str((definition as Resource).get("role"))) == &"worker"
	return false

func _read_is_naval(entity: Node3D) -> bool:
	if entity.has_method("is_naval"):
		return bool(entity.call("is_naval"))
	var definition: Variant = entity.get("definition")
	if definition != null and definition is Resource:
		return StringName(str((definition as Resource).get("movement_domain"))) == &"naval"
	return false

func _read_is_hero(entity: Node3D) -> bool:
	if entity.has_meta(&"is_hero"):
		return true
	if _world != null and is_instance_valid(_world) and _world.has_method("is_hero_unit"):
		return bool(_world.call("is_hero_unit", entity))
	return false

func _read_footprint(entity: Node3D) -> Vector2:
	var definition: Variant = entity.get("definition")
	if definition != null and definition is Resource:
		var raw: Variant = (definition as Resource).get("footprint")
		if raw is Vector2:
			return raw as Vector2
	return FALLBACK_FOOTPRINT

# --- Projection + anchors -------------------------------------------------------

func _rebuild_drawn_bars(camera: Camera3D) -> bool:
	var candidates: Array[BarDraw] = []
	if _display_enabled and camera != null and _world != null and _last_viewport_size.x > 0.0 and _last_viewport_size.y > 0.0:
		var viewport_size: Vector2 = _last_viewport_size
		var entry_keys: Array = _entries.keys()
		# Project needed bars first; fade-outs can only survive the 64-bar cap
		# when fewer than MAX_VISIBLE_BARS needed bars are actually on screen.
		for pass_index: int in range(2):
			if pass_index == 1 and candidates.size() >= HealthBarRules.MAX_VISIBLE_BARS:
				break
			var want_needed: bool = pass_index == 0
			for raw_id: Variant in entry_keys:
				var entity_id: int = int(raw_id)
				var entry: Entry = _entries.get(entity_id) as Entry
				if entry == null or entry.needed != want_needed:
					continue
				var obs: HealthBarRules.Observation = entry.observation
				if obs == null or entry.alpha <= ALPHA_EPSILON:
					continue
				var entity: Node3D = entry.entity
				if entity == null or not is_instance_valid(entity) or not entity.is_inside_tree():
					continue
				var draw: BarDraw = _build_bar_draw(entry, obs, entity, camera, viewport_size)
				if draw == null:
					continue
				draw.needed = entry.needed
				candidates.append(draw)
		# Hard cap over every painted bar (needed bars first, then fade-outs):
		# priority descending then entity id ascending for determinism.
		candidates.sort_custom(func(a: BarDraw, b: BarDraw) -> bool:
			if a.needed != b.needed:
				return a.needed
			if not is_equal_approx(a.priority, b.priority):
				return a.priority > b.priority
			return a.entity_id < b.entity_id
		)
		while candidates.size() > HealthBarRules.MAX_VISIBLE_BARS:
			_bar_pool.append(candidates.pop_back() as BarDraw)
		# Paint low priority first so urgent bars sit on top; deterministic tie-break.
		candidates.sort_custom(func(a: BarDraw, b: BarDraw) -> bool:
			if not is_equal_approx(a.priority, b.priority):
				return a.priority < b.priority
			return a.entity_id > b.entity_id
		)
	if not _bars_differ(candidates):
		_recycle_bars(candidates)
		return false
	_recycle_bars(_drawn_bars)
	_drawn_bars.clear()
	_bar_index.clear()
	for draw: BarDraw in candidates:
		_drawn_bars.append(draw)
		_bar_index[draw.entity_id] = draw
	if _bar_pool.size() > 256:
		_bar_pool.clear()
	return true

func _bars_differ(candidates: Array[BarDraw]) -> bool:
	if candidates.size() != _drawn_bars.size():
		return true
	for index: int in range(candidates.size()):
		var a: BarDraw = candidates[index]
		var b: BarDraw = _drawn_bars[index]
		if a.entity_id != b.entity_id or a.rect != b.rect or a.anchor_screen != b.anchor_screen:
			return true
		if a.fill_ratio != b.fill_ratio or a.fill_color != b.fill_color or a.alpha != b.alpha:
			return true
		if a.secondary_kind != b.secondary_kind or a.secondary_progress != b.secondary_progress:
			return true
		if a.selected != b.selected or a.hostile != b.hostile or a.emphasized != b.emphasized:
			return true
		if a.needed != b.needed or a.priority != b.priority or a.kind != b.kind:
			return true
	return false

func _recycle_bars(bars: Array[BarDraw]) -> void:
	for bar: BarDraw in bars:
		if bar != null:
			_bar_pool.append(bar)

func _build_bar_draw(
	entry: Entry,
	obs: HealthBarRules.Observation,
	entity: Node3D,
	camera: Camera3D,
	viewport_size: Vector2
) -> BarDraw:
	var anchor_height: float = 0.0
	var footprint: Vector2 = Vector2.ZERO
	if obs.kind == HealthBarRules.KIND_BUILDING:
		footprint = entry.footprint if entry.footprint.x > 0.0 and entry.footprint.y > 0.0 else _read_footprint(entity)
		anchor_height = _building_anchor_height(entry, obs, entity, footprint)
	else:
		anchor_height = HealthBarRules.unit_anchor_height(
			obs.selection_radius, obs.is_naval, obs.is_hero,
			obs.model_key, obs.unit_role, obs.hero_mounted
		)
	var world_anchor: Vector3 = entity.global_position + Vector3(0.0, anchor_height, 0.0)
	var camera_distance: float = camera.global_position.distance_to(world_anchor)
	if camera_distance > MAX_DRAW_DISTANCE or camera.is_position_behind(world_anchor):
		return null
	var screen_point: Vector2 = camera.unproject_position(world_anchor)
	if not HealthBarRules.is_point_visible(
		screen_point, viewport_size, HealthBarRules.SCREEN_MARGIN
	):
		return null
	var zoom: float = HealthBarRules.zoom_scale(camera_distance)
	var width: float = 0.0
	if obs.kind == HealthBarRules.KIND_BUILDING:
		width = HealthBarRules.building_bar_width(footprint, zoom)
	else:
		width = HealthBarRules.unit_bar_width(obs.selection_radius, obs.is_hero, zoom)
	var secondary_kind: StringName = HealthBarRules.secondary_kind(obs)
	var emphasized: bool = (
		obs.kind == HealthBarRules.KIND_UNIT and (obs.selected or obs.is_hero)
	)
	var height: float = HealthBarRules.bar_height(emphasized, secondary_kind != &"")
	var draw: BarDraw = BarDraw.new()
	if not _bar_pool.is_empty():
		draw = _bar_pool.pop_back() as BarDraw
	draw.entity_id = obs.entity_id
	draw.kind = obs.kind
	draw.rect = HealthBarRules.bar_rect(screen_point, width, height)
	draw.anchor_screen = screen_point
	draw.fill_ratio = HealthBarRules.health_fill_ratio(obs)
	draw.fill_color = _fill_color(obs)
	draw.secondary_kind = secondary_kind
	draw.secondary_progress = HealthBarRules.secondary_progress(obs)
	draw.selected = obs.selected
	draw.hostile = obs.hostile
	draw.emphasized = emphasized
	draw.needed = entry.needed
	draw.alpha = entry.alpha
	draw.priority = HealthBarRules.priority(obs)
	return draw

func _fill_color(obs: HealthBarRules.Observation) -> Color:
	if obs.hostile:
		return COLOR_ENEMY
	if obs.owner_player_id <= 0:
		return COLOR_NEUTRAL
	return COLOR_OWN

func _building_anchor_height(
	entry: Entry,
	obs: HealthBarRules.Observation,
	entity: Node3D,
	footprint: Vector2
) -> float:
	var visual_root: Node3D = null
	if entity.has_method("get_visual_root"):
		visual_root = entity.call("get_visual_root") as Node3D
	var root_id: int = 0
	if visual_root != null and is_instance_valid(visual_root):
		root_id = visual_root.get_instance_id()
	var definition_key: int = 0
	var definition: Variant = entity.get("definition")
	if definition != null and definition is Resource:
		definition_key = StringName(str((definition as Resource).get("model_key"))).hash()
	var cache_key: int = root_id * 31 + definition_key * 7 + (1 if obs.constructed else 0)
	var cached: Dictionary = _building_anchor_cache.get(entry.entity_id, {}) as Dictionary
	if not cached.is_empty() and int(cached.get("key", -1)) == cache_key:
		return float(cached.get("height", 0.0))
	var height: float = HealthBarRules.building_fallback_anchor_height(footprint)
	if visual_root != null and is_instance_valid(visual_root):
		var top: float = _local_visual_top(visual_root)
		if top > 0.0:
			height = HealthBarRules.clamp_building_anchor_height(
				top + HealthBarRules.BUILDING_VISUAL_MARGIN
			)
	_building_anchor_cache[entry.entity_id] = {"key": cache_key, "height": height}
	return height

## Highest local-space Y of visible meshes under [param root] (root transform
## excluded so the result is metres above the building origin). Cached per
## building by the caller; only recomputed when visuals rebuild.
func _local_visual_top(root: Node3D) -> float:
	var best: float = -INF
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back() as Array
		var node: Node = item[0] as Node
		var parent_xf: Transform3D = item[1] as Transform3D
		for child: Node in node.get_children():
			if not (child is Node3D):
				continue
			var child_3d: Node3D = child as Node3D
			if not child_3d.visible:
				continue
			var xf: Transform3D = parent_xf * child_3d.transform
			if child_3d is MeshInstance3D:
				var mesh_instance: MeshInstance3D = child_3d as MeshInstance3D
				if mesh_instance.mesh != null:
					var box: AABB = xf * mesh_instance.get_aabb()
					best = maxf(best, box.position.y + box.size.y)
			stack.append([child_3d, xf])
	if best <= -INF or not is_finite(best):
		return 0.0
	return maxf(best, FALLBACK_ANCHOR_MIN)

# --- Paint ----------------------------------------------------------------------

func _draw_bars(canvas: Control) -> void:
	if not _display_enabled:
		return
	for bar: BarDraw in _drawn_bars:
		_draw_single_bar(canvas, bar)

func _draw_single_bar(canvas: Control, bar: BarDraw) -> void:
	var alpha: float = clampf(bar.alpha, 0.0, 1.0)
	if alpha <= ALPHA_EPSILON:
		return
	var rect: Rect2 = bar.rect
	var border_color: Color = COLOR_BORDER_SELECTED if bar.selected else COLOR_BORDER
	border_color.a *= alpha
	canvas.draw_rect(rect, border_color, true)
	var inner: Rect2 = rect.grow(-HealthBarRules.BAR_BORDER_WIDTH)
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return
	var background: Color = COLOR_BACKGROUND
	background.a *= alpha
	canvas.draw_rect(inner, background, true)
	var has_secondary: bool = bar.secondary_kind != &""
	var secondary_block: float = 0.0
	if has_secondary:
		secondary_block = (
			HealthBarRules.BAR_SECONDARY_GAP + HealthBarRules.BAR_SECONDARY_HEIGHT
		)
	var primary_height: float = inner.size.y - secondary_block
	if primary_height <= 0.0:
		return
	var primary_rect: Rect2 = Rect2(inner.position, Vector2(inner.size.x, primary_height))
	var fill_width: float = primary_rect.size.x * clampf(bar.fill_ratio, 0.0, 1.0)
	if fill_width > 0.01:
		var fill: Color = bar.fill_color
		fill.a = alpha
		var fill_rect: Rect2 = Rect2(primary_rect.position, Vector2(fill_width, primary_height))
		canvas.draw_rect(fill_rect, fill, true)
		# Subtle top highlight + right-edge shade for depth without noise.
		var highlight: Color = bar.fill_color.lightened(0.38)
		highlight.a = 0.55 * alpha
		canvas.draw_rect(Rect2(fill_rect.position, Vector2(fill_width, 1.0)), highlight, true)
		var edge_width: float = minf(1.0, fill_width)
		var shade: Color = bar.fill_color.darkened(0.34)
		shade.a = 0.7 * alpha
		canvas.draw_rect(
			Rect2(fill_rect.position + Vector2(fill_width - edge_width, 0.0), Vector2(edge_width, primary_height)),
			shade,
			true
		)
	if has_secondary:
		var strip_y: float = primary_rect.position.y + primary_height + HealthBarRules.BAR_SECONDARY_GAP
		var strip_rect: Rect2 = Rect2(
			Vector2(inner.position.x, strip_y),
			Vector2(inner.size.x, HealthBarRules.BAR_SECONDARY_HEIGHT)
		)
		var strip_width: float = strip_rect.size.x * clampf(bar.secondary_progress, 0.0, 1.0)
		if strip_width > 0.01:
			var strip_color: Color = (
				COLOR_UPGRADE if bar.secondary_kind == &"upgrade" else COLOR_CONSTRUCTION
			)
			strip_color.a = alpha
			canvas.draw_rect(
				Rect2(strip_rect.position, Vector2(strip_width, strip_rect.size.y)),
				strip_color,
				true
			)
