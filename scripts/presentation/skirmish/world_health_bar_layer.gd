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
const HEALTH_BAR_PAINTER: GDScript = preload("res://scripts/presentation/skirmish/health_bar_painter.gd")
const HEALTH_BAR_CANDIDATES: GDScript = preload("res://scripts/presentation/skirmish/health_bar_candidates.gd")
const HEALTH_BAR_SCHEDULING: GDScript = preload("res://scripts/presentation/skirmish/health_bar_scheduling.gd")
const LAYER_INDEX: int = 8
const NEVER_TIME: float = -1000000.0
const ALPHA_EPSILON: float = 0.004
const CANDIDATE_REFRESH_INTERVAL: float = 0.1
const MASS_CANDIDATE_REFRESH_INTERVAL: float = 1.0
const OBSERVE_INTERVAL: float = 0.15
const VISIBILITY_REFRESH_INTERVAL: float = 0.2
## Mass battles spread one 150 ms observation cycle across 4 quarter passes.
const MASS_OBSERVE_PHASES: int = 4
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
	# Cached duck-typed methods and throttled visibility state.
	var health_callable: Callable = Callable()
	var max_health_callable: Callable = Callable()
	var alive_callable: Callable = Callable()
	var selected_callable: Callable = Callable()
	var task_callable: Callable = Callable()
	var cooldown_callable: Callable = Callable()
	var visibility_cached: bool = true
	var visibility_checked: bool = false
	var next_visibility_check: float = 0.0
	var natural_feature: bool = false
	var seen_token: int = 0
	var anchor_height: float = 2.1
	var hero_mounted_cached: bool = false
	## Typed skirmish unit handle for direct field reads during mass battles.
	var unit_entity: SkirmishUnitEntity = null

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
var _entry_list: Array[Entry] = []
var _needed_entries: Array[Entry] = []
var _fading_entries: Array[Entry] = []
var _observation_scratch: Array[HealthBarRules.Observation] = []
var _pending_observations: Array[HealthBarRules.Observation] = []
var _observe_token: int = 0
var _observe_phase: int = 0
var _observing_phase: int = 0
var _observing_phased: bool = false
var _selection_empty: bool = false
var _world_visible_entity_callable: Callable = Callable()
var _drawn_bars: Array[BarDraw] = []
var _bar_index: Dictionary = {}
var _had_drawn_bars: bool = false
var _building_anchor_cache: Dictionary = {}
var _watched_buildings: Dictionary = {}
var _last_camera: Camera3D = null
var _last_viewport_size: Vector2 = Vector2.ZERO
var _candidate_cache: Array[Node3D] = []
var _candidate_ids: PackedInt64Array = PackedInt64Array()
var _candidate_meta: Dictionary = {}
var _candidate_elapsed: float = CANDIDATE_REFRESH_INTERVAL
var _observe_elapsed: float = OBSERVE_INTERVAL
var _bar_pool: Array[BarDraw] = []
var _world_has_visibility_query: bool = false
var _world_has_hostile_query: bool = false
var _scheduler: HEALTH_BAR_SCHEDULING = HEALTH_BAR_SCHEDULING.new()
func _init() -> void:
	name = "WorldHealthBarLayer"
	layer = LAYER_INDEX
	_ensure_canvas()
func _ready() -> void:
	_ensure_canvas()
	_scheduler.update(self)
	_canvas.queue_redraw()
func _process(delta: float) -> void:
	if not _auto_process:
		return
	advance(delta)
func _exit_tree() -> void:
	_scheduler.dispose()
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
	_world = world if world != null and is_instance_valid(world) else null
	_world_has_visibility_query = _world != null and _world.has_method("is_entity_visible_to")
	_world_has_hostile_query = _world != null and _world.has_method("is_hostile")
	_world_visible_entity_callable = Callable(_world, &"is_entity_visible_to") if _world_has_visibility_query else Callable()
	_scheduler.bind(self, _world, selection)
	_camera_provider = camera_provider
	_player_id = player_id
	_selection = selection
	_clock = 0.0
	_entries.clear()
	_entry_list.clear()
	_needed_entries.clear()
	_fading_entries.clear()
	_observation_scratch.clear()
	_pending_observations.clear()
	_observe_token = 0
	_observe_phase = 0
	_observing_phase = 0
	_observing_phased = false
	_drawn_bars.clear()
	_bar_index.clear()
	_building_anchor_cache.clear()
	_watched_buildings.clear()
	_had_drawn_bars = false
	_last_camera = null
	_last_viewport_size = Vector2.ZERO
	_candidate_cache.clear()
	_candidate_ids.clear()
	_candidate_meta.clear()
	_candidate_elapsed = CANDIDATE_REFRESH_INTERVAL
	_observe_elapsed = OBSERVE_INTERVAL
	_bar_pool.clear()
	_scheduler.update(self)
	_canvas.queue_redraw()

## Signal hook: any world/selection change dirties observations and wakes the
## layer so the next frame reflects it without waiting for the poll cadence.
func _on_world_event() -> void:
	_candidate_elapsed = 999.0
	_observe_elapsed = OBSERVE_INTERVAL
	_scheduler.wake()

## Swaps the active-camera provider (e.g. after hero-mode camera changes).
func set_camera_provider(camera_provider: Callable) -> void:
	_camera_provider = camera_provider
	_scheduler.wake()

## Swaps the selection model used for the "selected shows a bar" rule.
func set_selection(selection: Variant) -> void:
	_selection = selection
	_scheduler.bind_selection(selection)
	_on_world_event()
func set_local_player_id(player_id: int) -> void:
	_player_id = player_id
	_on_world_event()

## True while hero mode owns the camera: the local hero's own bar is hidden
## because [HeroModeOverlay] shows its health in the overlay card.
func set_hero_mode_active(active: bool) -> void:
	_hero_mode_active = active
	_on_world_event()

## Enables/disables per-frame ticking. While disabled the layer freezes its
## current bars (tests step it manually through [method advance]).
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	_scheduler.update(self)
func is_auto_process_enabled() -> bool: return _auto_process

## True while the layer is idle-waiting on its low-rate observation timer.
func is_idle_waiting() -> bool:
	return _scheduler.is_idle_waiting()

## Number of world/selection event connections currently owned.
func get_event_connection_count() -> int:
	return _scheduler.connection_count()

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
	_scheduler.update(self)
func is_display_enabled() -> bool: return _display_enabled

## Drops every tracked entity and bar (match end, world rebuild, restart).
func clear_all() -> void:
	_entries.clear()
	_entry_list.clear()
	_needed_entries.clear()
	_fading_entries.clear()
	_observation_scratch.clear()
	_pending_observations.clear()
	_observe_token = 0
	_observe_phase = 0
	_observing_phase = 0
	_observing_phased = false
	_drawn_bars.clear()
	_bar_index.clear()
	_building_anchor_cache.clear()
	_watched_buildings.clear()
	_candidate_cache.clear()
	_candidate_ids.clear()
	_candidate_meta.clear()
	_candidate_elapsed = CANDIDATE_REFRESH_INTERVAL
	_observe_elapsed = OBSERVE_INTERVAL
	_bar_pool.clear()
	_had_drawn_bars = false
	_clock = 0.0
	_scheduler.update(self)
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
## Pure presentation tick: advances the clock and rebuilds the drawn bar list.
func advance(delta: float) -> void:
	_ensure_canvas()
	var step: float = maxf(delta, 0.0)
	_clock += step
	var camera: Camera3D = _resolve_camera()
	_last_camera = camera
	_last_viewport_size = _viewport_size()
	var candidate_count: int = _candidate_cache.size()
	if _world != null and is_instance_valid(_world) and _player_id > 0:
		_candidate_elapsed += step
		var cand_interval: float = CANDIDATE_REFRESH_INTERVAL if candidate_count <= 64 else (0.5 if candidate_count <= 256 else MASS_CANDIDATE_REFRESH_INTERVAL)
		if _candidate_elapsed >= cand_interval:
			_candidate_elapsed = 0.0
			_collect_candidates()
			candidate_count = _candidate_cache.size()
	_observe_elapsed += step
	var mass_observe: bool = candidate_count > 64
	var phase_interval: float = OBSERVE_INTERVAL / float(MASS_OBSERVE_PHASES) if mass_observe else OBSERVE_INTERVAL
	if _observe_elapsed >= phase_interval and candidate_count > 0:
		if mass_observe:
			# Run at most one quarter pass per frame: catching up on slow frames
			# would observe the whole army (and re-rank 2000 bars) every frame.
			_observe_elapsed = minf(maxf(_observe_elapsed - phase_interval, 0.0), phase_interval)
			_observe_step()
		else:
			_observe_elapsed = fmod(_observe_elapsed, OBSERVE_INTERVAL)
			_observe_step()
	elif candidate_count == 0:
		_observe_elapsed = 0.0
	# Fade alpha: only needed entries and active fade-outs change this tick.
	for entry: Entry in _needed_entries:
		if entry != null and entry.alpha < 1.0:
			entry.alpha = HealthBarRules.fade_step(entry.alpha, true, step)
	var fading_index: int = _fading_entries.size() - 1
	while fading_index >= 0:
		var fading_entry: Entry = _fading_entries[fading_index]
		if fading_entry == null:
			_fading_entries.remove_at(fading_index)
		else:
			fading_entry.alpha = HealthBarRules.fade_step(fading_entry.alpha, false, step)
			if fading_entry.alpha <= 0.0:
				_fading_entries.remove_at(fading_index)
				if _entries.size() <= 64 and not fading_entry.needed:
					_drop_entry(fading_entry.entity_id)
		fading_index -= 1
	var bars_changed: bool = _rebuild_drawn_bars(camera)
	_update_canvas_visibility()
	var has_bars: bool = not _drawn_bars.is_empty()
	if bars_changed or has_bars != _had_drawn_bars:
		_canvas.queue_redraw()
	_had_drawn_bars = has_bars
	_scheduler.update(self)
func _observe_step() -> void:
	var phased: bool = _candidate_cache.size() > 64
	var token: int = _observe_token
	var observations: Array[HealthBarRules.Observation]
	if phased:
		if _observe_phase == 0:
			_observe_token += 1
			token = _observe_token
			_pending_observations.clear()
		_observing_phased = true
		_observing_phase = _observe_phase
		_collect_observations(_pending_observations)
		_observe_phase += 1
		if _observe_phase < MASS_OBSERVE_PHASES:
			return
		_observe_phase = 0
		_observing_phased = false
		_observing_phase = 0
		observations = _pending_observations
	else:
		_observe_token += 1
		token = _observe_token
		_observing_phased = false
		_observing_phase = 0
		observations = _observation_scratch
		observations.clear()
		if _world != null and is_instance_valid(_world) and _player_id > 0:
			_collect_observations(observations)
	var index: int = _entry_list.size() - 1
	while index >= 0:
		var old_entry: Entry = _entry_list[index]
		if old_entry == null:
			_entry_list.remove_at(index)
		elif old_entry.seen_token != token:
			_drop_entry(old_entry.entity_id)
		index -= 1
	var kept: Array[HealthBarRules.Observation] = _rank_observations(observations)
	var new_needed: Array[Entry] = []
	for obs: HealthBarRules.Observation in kept:
		var kept_entry: Entry = _entries.get(obs.entity_id) as Entry
		if kept_entry != null:
			new_needed.append(kept_entry)
	var previous_needed: Array[Entry] = _needed_entries
	for entry: Entry in _entry_list:
		entry.needed = false
	for entry: Entry in new_needed:
		entry.needed = true
	for entry: Entry in previous_needed:
		if entry != null and not entry.needed and entry.alpha > ALPHA_EPSILON and not _fading_entries.has(entry):
			_fading_entries.append(entry)
	for entry: Entry in new_needed:
		if _fading_entries.has(entry):
			_fading_entries.erase(entry)
	_needed_entries = new_needed
	if not phased and _entries.size() <= 64:
		var drop_index: int = _entry_list.size() - 1
		while drop_index >= 0:
			var stale: Entry = _entry_list[drop_index]
			if stale != null and not stale.needed and stale.alpha <= 0.0:
				_drop_entry(stale.entity_id)
			drop_index -= 1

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
	return viewport.get_visible_rect().size if viewport != null else Vector2.ZERO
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
	var entry: Entry = _entries.get(entity_id) as Entry
	if entry != null:
		_entry_list.erase(entry)
		_needed_entries.erase(entry)
		_fading_entries.erase(entry)
	_entries.erase(entity_id)
	_building_anchor_cache.erase(entity_id)

# --- Observation collection -----------------------------------------------------
func _collect_observations(
	observations: Array[HealthBarRules.Observation]
) -> void:
	var mass: bool = _candidate_cache.size() > 64
	var token: int = _observe_token
	var phased: bool = _observing_phased
	var phase: int = _observing_phase
	_selection_empty = false
	if _selection != null and is_instance_valid(_selection) and _selection is Object and (_selection as Object).has_method(&"is_empty"):
		_selection_empty = bool((_selection as Object).call(&"is_empty"))
	var index_step: int = MASS_OBSERVE_PHASES if phased else 1
	for index: int in range(phase if phased else 0, _candidate_cache.size(), index_step):
		var entity: Node3D = _candidate_cache[index]
		if not is_instance_valid(entity):
			continue
		var entity_id: int = _candidate_ids[index]
		var entry: Entry = _entries.get(entity_id) as Entry
		if entry == null:
			var kind_new: StringName = _entity_kind(entity)
			if kind_new != HealthBarRules.KIND_UNIT and kind_new != HealthBarRules.KIND_BUILDING:
				continue
			if not _entry_alive(null, entity) or _is_natural_feature(entity):
				continue
			if not entity.has_method("get_health") or not entity.has_method("get_max_health"):
				continue
			entry = Entry.new()
			entry.entity_id = entity_id
			entry.kind = kind_new
			entry.entity = entity
			if kind_new == HealthBarRules.KIND_UNIT and entity is SkirmishUnitEntity:
				entry.unit_entity = entity as SkirmishUnitEntity
			entry.has_task_getter = entity.has_method("get_task")
			entry.has_cooldown_getter = entity.has_method("get_attack_cooldown")
			entry.health_callable = Callable(entity, &"get_health")
			entry.max_health_callable = Callable(entity, &"get_max_health")
			if entity.has_method("is_alive"):
				entry.alive_callable = Callable(entity, &"is_alive")
			if entity.has_method("is_selected"):
				entry.selected_callable = Callable(entity, &"is_selected")
			if entry.has_task_getter:
				entry.task_callable = Callable(entity, &"get_task")
			if entry.has_cooldown_getter:
				entry.cooldown_callable = Callable(entity, &"get_attack_cooldown")
			entry.observation = HealthBarRules.Observation.new()
			if not _entry_visible(entry, entity, mass):
				continue
			_entries[entity_id] = entry
			_entry_list.append(entry)
			_observe_into(entity, entity_id, kind_new, entry, entry.observation)
			_finalize_new_entry(entry, entry.observation, kind_new)
			entry.seen_token = token
			if entry.needed:
				observations.append(entry.observation)
			continue
		if not _entry_alive(entry, entity):
			_drop_entry(entity_id)
			continue
		if not _entry_visible(entry, entity, mass):
			_drop_entry(entity_id)
			continue
		if mass and entry.kind == HealthBarRules.KIND_UNIT \
				and HEALTH_BAR_CANDIDATES.is_offscreen_calm_unit(entry, entity, self):
			entry.seen_token = token
			continue
		if mass and entry.kind == HealthBarRules.KIND_UNIT \
				and entry.static_cached and not entry.is_worker and not entry.is_hero \
				and not entry.needed and entry.alpha <= 0.0 and entry.hostile_owner != -2:
			if HEALTH_BAR_CANDIDATES.try_skip_calm_unit(entry, entity, _clock):
				entry.seen_token = token
				continue
		entry.seen_token = token
		var obs: HealthBarRules.Observation = entry.observation
		_observe_into(entity, entity_id, entry.kind, entry, obs)
		_update_entry_timers(entry, obs, entry.kind)
		obs.elapsed_since_damage = _elapsed_since(entry.last_damage_time)
		obs.elapsed_since_combat = _elapsed_since(entry.last_combat_time)
		obs.elapsed_since_completed = _elapsed_since(entry.last_completed_time)
		entry.needed = HealthBarRules.is_bar_needed(obs)
		if entry.needed:
			observations.append(obs)
func _finalize_new_entry(entry: Entry, obs: HealthBarRules.Observation, kind: StringName) -> void:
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
	obs.elapsed_since_damage = _elapsed_since(entry.last_damage_time)
	obs.elapsed_since_combat = _elapsed_since(entry.last_combat_time)
	obs.elapsed_since_completed = _elapsed_since(entry.last_completed_time)
	entry.needed = HealthBarRules.is_bar_needed(obs)
	_refresh_entry_anchor(entry, obs, entry.entity)
func _refresh_entry_anchor(entry: Entry, obs: HealthBarRules.Observation, entity: Node3D) -> void:
	if obs.kind == HealthBarRules.KIND_BUILDING:
		var footprint: Vector2 = entry.footprint if entry.footprint.x > 0.0 and entry.footprint.y > 0.0 else FALLBACK_FOOTPRINT
		entry.anchor_height = HealthBarRules.building_fallback_anchor_height(footprint)
	else:
		entry.anchor_height = HealthBarRules.unit_anchor_height(
			obs.selection_radius, obs.is_naval, obs.is_hero,
			obs.model_key, obs.unit_role, obs.hero_mounted
		)

func _update_entry_timers(entry: Entry, obs: HealthBarRules.Observation, kind: StringName) -> void:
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
	entry.last_ratio = obs.health_ratio
	entry.last_health = obs.health
	entry.last_max_health = obs.max_health
	entry.last_constructed = obs.constructed
	if kind == HealthBarRules.KIND_BUILDING:
		_watch_construction(entry.entity, entry.entity_id)

## Equivalent to HealthBarRules.rank_observations(observations, MAX_VISIBLE_BARS)
## (all entries in [param observations] already passed is_bar_needed), but
## caches each observation's priority once instead of recomputing it inside
## every sort comparison. Deterministic order: priority desc, entity id asc.
func _rank_observations(
	observations: Array[HealthBarRules.Observation]
) -> Array[HealthBarRules.Observation]:
	for obs: HealthBarRules.Observation in observations:
		obs.priority = HealthBarRules.priority(obs) if obs != null else -1.0
	observations.sort_custom(func(a: HealthBarRules.Observation, b: HealthBarRules.Observation) -> bool:
		if not is_equal_approx(a.priority, b.priority):
			return a.priority > b.priority
		return a.entity_id < b.entity_id
	)
	var limit: int = maxi(HealthBarRules.MAX_VISIBLE_BARS, 0)
	if observations.size() > limit:
		observations.resize(limit)
	var kept: Array[HealthBarRules.Observation] = []
	kept.assign(observations)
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
	var health: float = 0.0
	var max_health: float = 0.0
	var unit: SkirmishUnitEntity = entry.unit_entity
	if unit != null:
		var ustate: UnitState = unit._state
		if ustate != null:
			health = ustate._current_health
			max_health = ustate.max_health
	else:
		if entry.health_callable.is_valid():
			var raw_health: Variant = entry.health_callable.call()
			if raw_health is float or raw_health is int:
				health = float(raw_health)
		else:
			health = _call_float(entity, &"get_health", 0.0)
		if entry.max_health_callable.is_valid():
			var raw_max: Variant = entry.max_health_callable.call()
			if raw_max is float or raw_max is int:
				max_health = float(raw_max)
		else:
			max_health = _call_float(entity, &"get_max_health", 0.0)
	var ratio: float = clampf(health / max_health, 0.0, 1.0) if max_health > 0.0 else 0.0
	obs.entity_id = entity_id
	obs.kind = kind
	obs.owner_player_id = unit.owner_player_id if unit != null else _read_owner_id(entity)
	if entry.hostile_owner != obs.owner_player_id:
		entry.hostile_owner = obs.owner_player_id
		entry.hostile_cached = _is_hostile(obs.owner_player_id)
	obs.hostile = entry.hostile_cached
	obs.alive = true
	obs.visible_to_local = true
	obs.health = health
	obs.max_health = max_health
	obs.health_ratio = ratio
	obs.selected = false if _selection_empty else (
		unit._selected if unit != null else _entry_selected(entry, entity)
	)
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
	obs.hero_mounted = false
	if obs.is_hero and _world != null and is_instance_valid(_world) and _world.has_method("is_hero_mounted"):
		obs.hero_mounted = bool(_world.call("is_hero_mounted", obs.owner_player_id))
		if obs.hero_mounted != entry.hero_mounted_cached:
			entry.hero_mounted_cached = obs.hero_mounted
			entry.anchor_height = HealthBarRules.unit_anchor_height(
				obs.selection_radius, obs.is_naval, obs.is_hero,
				obs.model_key, obs.unit_role, obs.hero_mounted
			)
	obs.in_attack_task = false
	obs.attack_cooldown_active = false
	if unit != null:
		obs.in_attack_task = unit._task == HealthBarRules.ATTACK_TASK_ID
		obs.attack_cooldown_active = unit._attack_cooldown > HealthBarRules.ATTACK_COOLDOWN_EPSILON
	else:
		if entry.has_task_getter and entry.task_callable.is_valid():
			var raw_task: Variant = entry.task_callable.call()
			if raw_task is StringName:
				obs.in_attack_task = (raw_task as StringName) == HealthBarRules.ATTACK_TASK_ID
			elif raw_task is String:
				obs.in_attack_task = StringName(raw_task) == HealthBarRules.ATTACK_TASK_ID
		if entry.has_cooldown_getter:
			var cooldown: float = 0.0
			if entry.cooldown_callable.is_valid():
				var raw_cd: Variant = entry.cooldown_callable.call()
				if raw_cd is float or raw_cd is int:
					cooldown = float(raw_cd)
			obs.attack_cooldown_active = cooldown > HealthBarRules.ATTACK_COOLDOWN_EPSILON

func _entry_alive(entry: Entry, entity: Node3D) -> bool:
	if entry != null and entry.unit_entity != null:
		var ustate: UnitState = entry.unit_entity._state
		return ustate != null and ustate._is_alive
	if entry != null and entry.alive_callable.is_valid():
		return bool(entry.alive_callable.call())
	if entity.has_method("is_alive"):
		return bool(entity.call("is_alive"))
	return true

func _entry_visible(entry: Entry, entity: Node3D, mass_battle: bool = false) -> bool:
	if _world == null or not is_instance_valid(_world):
		return false
	if not _world_has_visibility_query:
		return true
	if not mass_battle and _candidate_cache.size() <= 64:
		return bool(_world_visible_entity_callable.call(_player_id, entity))
	if entry == null:
		return bool(_world_visible_entity_callable.call(_player_id, entity))
	# Own and allied entities are never fog-hidden; only hostiles need the
	# (throttled) world visibility query.
	if entry.hostile_owner != -2 and (entry.hostile_owner == _player_id or not entry.hostile_cached):
		return true
	if not entry.visibility_checked or _clock >= entry.next_visibility_check:
		entry.visibility_checked = true
		entry.next_visibility_check = HEALTH_BAR_CANDIDATES.staggered_visibility_next(entry.entity_id, _clock, VISIBILITY_REFRESH_INTERVAL, entry.visibility_checked)
		entry.visibility_cached = bool(_world_visible_entity_callable.call(_player_id, entity))
	return entry.visibility_cached

func _entry_selected(entry: Entry, entity: Node3D) -> bool:
	if entry != null and entry.selected_callable.is_valid():
		return bool(entry.selected_callable.call())
	if entity.has_method("is_selected") and bool(entity.call("is_selected")):
		return true
	if _selection != null and is_instance_valid(_selection) and _selection is Object:
		if (_selection as Object).has_method("has_entity"):
			return bool((_selection as Object).call("has_entity", entity))
	return false

func _collect_candidates() -> Array[Node3D]:
	HEALTH_BAR_CANDIDATES.refresh_candidates(self)
	return _candidate_cache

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

func _is_natural_feature(entity: Node3D) -> bool:
	return entity.has_method("is_natural_feature") and bool(entity.call("is_natural_feature"))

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
		for entry: Entry in _needed_entries:
			if entry == null or not entry.needed or entry.alpha <= ALPHA_EPSILON:
				continue
			var draw: BarDraw = _project_entry_bar(entry, camera, viewport_size)
			if draw != null:
				draw.needed = true
				candidates.append(draw)
				if candidates.size() >= HealthBarRules.MAX_VISIBLE_BARS:
					break
		if candidates.size() < HealthBarRules.MAX_VISIBLE_BARS:
			for entry: Entry in _fading_entries:
				if entry == null or entry.needed or entry.alpha <= ALPHA_EPSILON:
					continue
				var draw: BarDraw = _project_entry_bar(entry, camera, viewport_size)
				if draw != null:
					draw.needed = false
					candidates.append(draw)
					if candidates.size() >= HealthBarRules.MAX_VISIBLE_BARS:
						break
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

func _project_entry_bar(entry: Entry, camera: Camera3D, viewport_size: Vector2) -> BarDraw:
	var obs: HealthBarRules.Observation = entry.observation
	if obs == null:
		return null
	var entity: Node3D = entry.entity
	if entity == null or not is_instance_valid(entity) or not entity.is_inside_tree():
		return null
	return HEALTH_BAR_PAINTER.build_bar_draw(self, entry, obs, entity, camera, viewport_size)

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

# --- Paint ----------------------------------------------------------------------

func _draw_bars(canvas: Control) -> void:
	HEALTH_BAR_PAINTER.draw_bars(canvas, _drawn_bars, _display_enabled)
