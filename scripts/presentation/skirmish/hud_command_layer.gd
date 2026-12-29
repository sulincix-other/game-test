extends RefCounted
## Command-layer widget construction and wiring: order/production queue strips,
## under-attack toast, formation/stance context and territory panel layout.
## Presentation only; mutates host HUD nodes via _host.

const TOAST_ERROR_TEXT := Color(1.0, 0.655, 0.596, 1.0)

const UNDER_ATTACK_REDUCED_SECONDS: float = 1.6

const UNDER_ATTACK_TOAST_SECONDS: float = 3.0

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func _setup_command_layer_widgets() -> void:
	_host._order_queue_strip = OrderQueueStrip.new()
	_host._order_queue_strip.name = "OrderQueueStrip"
	_host._order_queue_strip.visible = false
	_host._order_queue_strip.anchor_left = 0.0
	_host._order_queue_strip.anchor_right = 0.0
	_host._order_queue_strip.anchor_top = 1.0
	_host._order_queue_strip.anchor_bottom = 1.0
	_host._root.add_child(_host._order_queue_strip)
	_host._order_queue_strip.cancel_index_requested.connect(func(index: int) -> void: _host.emit_signal(&"queue_cancel_index_requested", index))
	_host._order_queue_strip.cancel_last_requested.connect(func() -> void: _host.emit_signal(&"queue_cancel_last_requested"))
	_host._order_queue_strip.clear_requested.connect(func() -> void: _host.emit_signal(&"queue_clear_requested"))
	_host._production_queue_strip = ProductionQueueStrip.new()
	_host._production_queue_strip.name = "ProductionQueueStrip"
	_host._production_queue_strip.visible = false
	_host._production_queue_strip.anchor_left = 0.0
	_host._production_queue_strip.anchor_right = 0.0
	_host._production_queue_strip.anchor_top = 1.0
	_host._production_queue_strip.anchor_bottom = 1.0
	_host._root.add_child(_host._production_queue_strip)
	_host._production_queue_strip.cancel_index_requested.connect(_on_production_queue_chip_cancel)
	_host._production_queue_strip.clear_requested.connect(_on_production_queue_clear_requested)
	_host._under_attack_toast = PanelContainer.new()
	_host._under_attack_toast.name = "UnderAttackToast"
	_host._under_attack_toast.visible = false
	_host._under_attack_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._under_attack_toast.custom_minimum_size = Vector2(360.0, 34.0)
	_host._under_attack_toast.anchor_left = 0.5
	_host._under_attack_toast.anchor_right = 0.5
	_host._under_attack_toast.offset_left = -180.0
	_host._under_attack_toast.offset_right = 180.0
	_host._under_attack_toast.offset_top = 158.0
	_host._under_attack_toast.offset_bottom = 192.0
	_host._under_attack_toast.add_theme_stylebox_override("panel", _host._toast_error_style)
	_host._root.add_child(_host._under_attack_toast)
	_host._under_attack_label = Label.new()
	_host._under_attack_label.name = "UnderAttackLabel"
	_host._under_attack_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host._under_attack_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_host._under_attack_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	WarsOfZurnaTheme.apply_scaled_font(_host._under_attack_label, 14)
	_host._under_attack_label.add_theme_color_override("font_color", TOAST_ERROR_TEXT)
	var alert_row := HBoxContainer.new()
	alert_row.name = "UnderAttackRow"
	alert_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	alert_row.alignment = BoxContainer.ALIGNMENT_CENTER
	alert_row.add_theme_constant_override("separation", 6)
	_host._under_attack_toast.add_child(alert_row)
	alert_row.add_child(UiIconHelper.make_icon(&"ui.swords", 16))
	alert_row.add_child(_host._under_attack_label)

func set_order_queue_entries(entries: Array, unit_label: String = "") -> void:
	if _host._order_queue_strip == null:
		return
	var signature: String = "%s|%s" % [str(entries), unit_label]
	if signature == _host._order_queue_signature:
		return
	_host._order_queue_signature = signature
	_host._order_queue_strip.set_entries(entries, unit_label)
	_host._apply_bottom_band_layout()

func _on_production_queue_chip_cancel(index: int) -> void:
	if _host._production_queue_building_id <= 0:
		return
	_host.emit_signal(&"cancel_production_requested", _host._production_queue_building_id, index)

func _on_production_queue_clear_requested() -> void:
	if _host._production_queue_building_id <= 0 or _host._train_queue.is_empty():
		return
	var building_id: int = _host._production_queue_building_id
	for index: int in range(_host._train_queue.size() - 1, -1, -1):
		_host.emit_signal(&"cancel_production_requested", building_id, index)

func set_current_formation(formation: StringName) -> void:
	var normalized: StringName = FormationRules.normalize(formation) if FormationRules.is_valid(formation) else &""
	if normalized == _host._current_formation:
		return
	_host._current_formation = normalized
	_host._on_menu_dirty()

func _stance_context() -> Dictionary:
	var stance: StringName = &""
	var raw: Variant = _host._selection_ctx.get("unit_stance", &"")
	if raw is StringName or raw is String:
		stance = StringName(str(raw))
	if not CombatStance.is_valid(stance):
		stance = &""
	return {
		"supported": bool(_host._selection_ctx.get("stance_supported", false)),
		"stance": stance,
		"mixed": bool(_host._selection_ctx.get("stance_mixed", false)),
	}

func show_under_attack_alert(position: Vector3, severity: StringName = &"unit", entity_name: String = "") -> void:
	_host._under_attack_position = position
	_host._under_attack_severity = severity
	var target: String = entity_name.strip_edges()
	if target.is_empty():
		target = "your building" if severity == &"building" else "your units"
	_host._under_attack_text = "Attack: %s" % target
	_host._under_attack_remaining = (
		UNDER_ATTACK_REDUCED_SECONDS if GameSettings.is_reduced_motion() else UNDER_ATTACK_TOAST_SECONDS
	)
	_apply_under_attack_view()

func advance_under_attack_alert(delta: float) -> void:
	if _host._under_attack_remaining <= 0.0:
		return
	_host._under_attack_remaining = maxf(_host._under_attack_remaining - maxf(delta, 0.0), 0.0)
	if _host._under_attack_remaining <= 0.0:
		_host._under_attack_text = ""
		_apply_under_attack_view()

func _apply_under_attack_view() -> void:
	if _host._under_attack_toast == null:
		return
	var showing: bool = _host._under_attack_remaining > 0.0 and not _host._under_attack_text.is_empty()
	_host._under_attack_toast.visible = showing
	if showing:
		var cue: String = AccessibilityPalette.toast_glyph(true)
		_host._under_attack_label.text = _host._under_attack_text if cue.is_empty() else "%s  %s" % [cue, _host._under_attack_text]
		_host._under_attack_toast.modulate.a = clampf(_host._under_attack_remaining / 0.6, 0.0, 1.0)

func _on_territory_expanded_changed(_expanded: bool) -> void:
	_apply_territory_panel_layout()

func _apply_territory_panel_layout() -> void:
	if not _host.is_node_ready() or _host._territory_panel == null:
		return
	var expanded: bool = _host._territory_panel.is_expanded()
	var desired_width: float = 304.0 if expanded else 286.0
	var min_size: Vector2 = _host._territory_panel.get_combined_minimum_size()
	if expanded and min_size.x > desired_width:
		desired_width = min_size.x
	var desired_height: float = maxf(min_size.y, 34.0 if not expanded else 60.0)
	_host._territory_panel.offset_left = 20.0
	_host._territory_panel.offset_top = 16.0
	_host._territory_panel.offset_right = 20.0 + desired_width
	_host._territory_panel.offset_bottom = 16.0 + desired_height

func refresh_territory_hud() -> void:
	if _host.is_node_ready() and _host._territory_panel != null:
		_host._territory_panel.refresh()
		_apply_territory_panel_layout()

func set_territory_panel_expanded(expanded: bool) -> void:
	if _host.is_node_ready() and _host._territory_panel != null:
		_host._territory_panel.set_expanded(expanded)
		_apply_territory_panel_layout()
