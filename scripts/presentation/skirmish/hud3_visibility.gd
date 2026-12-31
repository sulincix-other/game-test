extends RefCounted
## HUD visibility, control locking and accessibility cue helpers.
## Presentation only; mutates host HUD state and nodes via _host.

var _host: Variant = null
## Snapshotted bottom-band visibility captured on hero-mode entry, keyed by
## node name: {"node": Control, "visible": bool}. Restored verbatim on exit so
## manual HUD toggles, start_hud_visible=false and dynamic panels round-trip.
var _hero_bottom_restore: Dictionary = {}
var _guarded_dynamic_nodes: Array[Control] = []


func _init(host: Variant) -> void:
	_host = host


func set_hud_visible(visible_now: bool) -> void:
	if _host._hud_visible == visible_now:
		return
	_host._hud_visible = visible_now
	if _host.is_node_ready():
		apply_hud_visibility_view()
	_host.emit_signal(&"hud_visibility_changed", _host._hud_visible)


func toggle_hud() -> bool:
	set_hud_visible(not _host._hud_visible)
	return _host._hud_visible


func set_input_blocked(blocked: bool) -> void:
	_host._input_blocked = blocked
	if blocked:
		_host._clear_resource_hover()
		_host._close_chat_log(true)
	_host._refresh_chat_input_state()
	_host._sync_onboarding_hint_view()
	if not blocked and _host.is_node_ready():
		_host.refresh_resource_insights()


func set_controls_visible(visible_now: bool) -> void:
	if _host._controls_visible == visible_now:
		return
	_host._controls_visible = visible_now
	if visible_now:
		_host._combat_log_open = false
		_host._on_menu_dirty()


## Toggles hero-camera mode bottom-HUD suppression. Entering snapshots the
## current visibility of every bottom-band node and hides them without touching
## _hud_visible or the top bar (objective strip, chat, menu, territory, toasts).
## Leaving restores the snapshot exactly and re-syncs derived views.
func set_hero_mode_hud_active(active: bool) -> void:
	if _host._hero_mode_hud_active == active:
		return
	if active:
		_capture_hero_bottom_restore()
		_host._hero_mode_hud_active = true
		_connect_dynamic_guards()
		apply_hero_mode_bottom_hud_view()
		if _host.is_node_ready():
			_host._clear_resource_hover()
			_host._sync_onboarding_hint_view()
		return
	_host._hero_mode_hud_active = false
	_disconnect_dynamic_guards()
	_restore_hero_bottom_restore()
	if _host.is_node_ready():
		apply_hud_visibility_view()
		_host._sync_onboarding_hint_view()


## Captures the pre-hero snapshot once the HUD nodes are ready if hero mode was
## requested before _ready (scene wiring order safety).
func capture_hero_mode_state_if_needed() -> void:
	if not bool(_host._hero_mode_hud_active) or not _hero_bottom_restore.is_empty():
		return
	if not _host.is_node_ready():
		return
	_capture_hero_bottom_restore()
	_connect_dynamic_guards()


func is_hero_mode_bottom_hud_hidden() -> bool:
	return bool(_host._hero_mode_hud_active) and _bottom_band_nodes().size() > 0


## Copy of the pre-hero-mode bottom-band visibility snapshot (name -> bool).
func get_hero_mode_bottom_hud_restore_state() -> Dictionary:
	var state: Dictionary = {}
	for key: Variant in _hero_bottom_restore.keys():
		var entry: Variant = _hero_bottom_restore[key]
		if entry is Dictionary:
			state[String(key)] = bool((entry as Dictionary).get("visible", false))
	return state


func apply_hero_mode_bottom_hud_view() -> void:
	if not bool(_host._hero_mode_hud_active):
		return
	for node: Control in _bottom_band_nodes():
		if node.visible:
			node.visible = false


func apply_hud_visibility_view() -> void:
	if bool(_host._ai_only_view):
		_host._root.visible = false
		_host._hud_hidden_hint.visible = false
		return
	_host._root.visible = _host._hud_visible
	_host._hud_hidden_hint.visible = not _host._hud_visible
	apply_hero_mode_bottom_hud_view()
	if not _host._hud_visible:
		if _host.is_help_open():
			_host.close_help()
		_host._clear_resource_hover()
		_host._close_chat_log(true)
		_host._refresh_chat_input_state()
		_host._sync_onboarding_hint_view()
		return
	_host._apply_result_view()
	_host._refresh_chat_input_state()
	_host.refresh_resource_insights()
	_host._sync_onboarding_hint_view()


func get_feedback_cue_glyph() -> String:
	return AccessibilityPalette.toast_glyph(_host._feedback_is_error)


func get_effective_toast_duration_seconds() -> float:
	return GameSettings.get_effective_toast_seconds()


func get_team_cue(team_id: int = 1) -> Dictionary:
	return {
		"glyph": AccessibilityPalette.team_glyph(team_id),
		"shape": AccessibilityPalette.team_shape(team_id),
		"color": AccessibilityPalette.team_color(team_id),
	}


## Bottom band nodes hidden in hero mode: minimap, command menu, resource stack,
## idle-worker button and both queue strips (all anchored to the bottom edge).
func _bottom_band_nodes() -> Array[Control]:
	var nodes: Array[Control] = []
	var candidates: Array = [
		_host._minimap, _host._command_menu, _host._resource_column,
		_host._idle_workers_button, _host._order_queue_strip, _host._production_queue_strip,
	]
	for raw: Variant in candidates:
		if raw is Control and is_instance_valid(raw as Control):
			nodes.append(raw as Control)
	return nodes


func _capture_hero_bottom_restore() -> void:
	_hero_bottom_restore.clear()
	for node: Control in _bottom_band_nodes():
		_hero_bottom_restore[String(node.name)] = {"node": node, "visible": node.visible}


func _restore_hero_bottom_restore() -> void:
	for key: Variant in _hero_bottom_restore.keys():
		var entry: Variant = _hero_bottom_restore[key]
		if not (entry is Dictionary):
			continue
		var node: Variant = (entry as Dictionary).get("node", null)
		if node is Control and is_instance_valid(node as Control):
			(node as Control).visible = bool((entry as Dictionary).get("visible", true))
	_hero_bottom_restore.clear()


## Queue strips update their own `visible` from gameplay state; re-hide them if
## they flip visible during hero mode while the snapshot keeps the real state.
func _connect_dynamic_guards() -> void:
	_disconnect_dynamic_guards()
	for raw: Variant in [_host._order_queue_strip, _host._production_queue_strip]:
		if raw is Control and is_instance_valid(raw as Control):
			var node: Control = raw as Control
			if not node.visibility_changed.is_connected(_on_guarded_node_visibility_changed):
				node.visibility_changed.connect(_on_guarded_node_visibility_changed)
				_guarded_dynamic_nodes.append(node)


func _disconnect_dynamic_guards() -> void:
	for node: Control in _guarded_dynamic_nodes:
		if is_instance_valid(node) and node.visibility_changed.is_connected(_on_guarded_node_visibility_changed):
			node.visibility_changed.disconnect(_on_guarded_node_visibility_changed)
	_guarded_dynamic_nodes.clear()


func _on_guarded_node_visibility_changed() -> void:
	if not bool(_host._hero_mode_hud_active):
		return
	for node: Control in _bottom_band_nodes():
		if node.visible:
			node.visible = false
