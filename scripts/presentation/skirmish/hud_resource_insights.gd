class_name HudResourceInsights
extends RefCounted
## Owns the resource-column hover/idle-worker/tooltip sub-system state and
## computation. Presentation only; reads live world/controller state.

const TOOLTIP_GAP: float = 8.0

var rates: ResourceHudRates = ResourceHudRates.new()

var _host: CanvasLayer = null
var _rows: Dictionary = {}
var _column: Control = null
var _idle_button: Button = null
var _tooltip: PanelContainer = null
var _tooltip_label: Label = null
var _world: Variant = null
var _input_controller: Object = null
var _local_player_id: int = 1
var _tooltips_allowed: Callable = Callable()
var _viewport_size: Callable = Callable()

var _hovered_resource_kind: StringName = &""
var _hovered_idle_button: bool = false
var _idle_click_additive: bool = false
var _idle_worker_count: int = 0
var _worker_counts_cache: Dictionary = {}
var _insights_accumulator: float = 0.0
var _idle_button_initialized: bool = false


func bind(
	host: CanvasLayer,
	rows: Dictionary,
	column: Control,
	idle_button: Button,
	tooltip: PanelContainer,
	tooltip_label: Label,
	world: Variant,
	input_controller: Object,
	local_player_id: int,
	tooltips_allowed: Callable,
	viewport_size: Callable
) -> void:
	_host = host
	_rows = rows
	_column = column
	_idle_button = idle_button
	_tooltip = tooltip
	_tooltip_label = tooltip_label
	_world = world
	_input_controller = input_controller
	_local_player_id = local_player_id
	_tooltips_allowed = tooltips_allowed
	_viewport_size = viewport_size


func set_world(world: Variant) -> void:
	_world = world


func set_input_controller(controller: Object) -> void:
	_input_controller = controller


func set_local_player_id(player_id: int) -> void:
	_local_player_id = player_id


func sample_wallet(wallet: Dictionary) -> void:
	rates.sample_wallet(_now_seconds(), wallet)


func sample_food(food: int) -> void:
	rates.sample_resource(_now_seconds(), &"food", food)


func reset_rates() -> void:
	rates.reset()
	_worker_counts_cache = {}


## Adds frame time and returns true when the insights refresh interval elapsed.
func advance(delta: float, interval: float) -> bool:
	_insights_accumulator += maxf(delta, 0.0)
	if _insights_accumulator < interval:
		return false
	_insights_accumulator = 0.0
	return true


## Event-driven wake: forces the next [method advance] call to refresh.
func request_refresh() -> void:
	_insights_accumulator = 1.0e9


func refresh(tooltips_allowed: bool) -> void:
	if not _is_ready():
		return
	refresh_idle_worker_button()
	if _hovered_resource_kind != &"":
		_worker_counts_cache = compute_worker_counts()
	if _hovered_resource_kind != &"" or _hovered_idle_button:
		if tooltips_allowed:
			_show_tooltip_for_hover(_now_seconds())
		else:
			_hide_tooltip()
	elif _tooltip != null and _tooltip.visible:
		_hide_tooltip()


func refresh_idle_worker_button() -> void:
	var next_count: int = compute_idle_worker_count()
	if _idle_button_initialized and next_count == _idle_worker_count:
		return
	_idle_worker_count = next_count
	_idle_button_initialized = true
	if _idle_button == null:
		return
	_idle_button.text = ResourceHudRates.format_idle_button(_idle_worker_count)
	_idle_button.disabled = _idle_worker_count <= 0
	_idle_button.mouse_default_cursor_shape = (
		Control.CURSOR_ARROW if _idle_worker_count <= 0 else Control.CURSOR_POINTING_HAND
	)


func get_idle_worker_count() -> int:
	return _idle_worker_count


func compute_idle_worker_count() -> int:
	if _input_controller != null and is_instance_valid(_input_controller):
		if _input_controller.has_method(&"get_idle_worker_count"):
			var raw: Variant = _input_controller.call(&"get_idle_worker_count")
			if raw is int or raw is float:
				return maxi(int(raw), 0)
			return 0
	if _world != null and is_instance_valid(_world):
		return ResourceHudRates.count_idle_workers(_world, _local_player_id)
	return 0


func compute_worker_counts() -> Dictionary:
	if _world != null and is_instance_valid(_world):
		return ResourceHudRates.collect_worker_counts(_world, _local_player_id)
	return ResourceHudRates.empty_worker_counts()


func select_idle_workers_via_controller(additive: bool) -> bool:
	if _input_controller == null or not is_instance_valid(_input_controller):
		return false
	var method_name: StringName = &"select_all_idle_workers" if additive else &"select_next_idle_worker"
	if not _input_controller.has_method(method_name):
		method_name = &"select_next_idle_worker" if _input_controller.has_method(&"select_next_idle_worker") else &""
	if method_name == &"":
		return false
	var result: Variant = _input_controller.call(method_name)
	if result is bool:
		return result as bool
	return true


func row_control(kind: StringName) -> Control:
	if not _rows.has(kind):
		return null
	var entry: Dictionary = _rows[kind] as Dictionary
	return entry.get("row") as Control


func clear_hover() -> void:
	if not _is_ready():
		return
	if _hovered_resource_kind != &"":
		_apply_row_hover_visual(_hovered_resource_kind, false)
	_hovered_resource_kind = &""
	_hovered_idle_button = false
	_hide_tooltip()


func on_row_mouse_entered(kind: StringName) -> bool:
	if not _is_ready() or not ResourceHudRates.RESOURCE_LABELS.has(kind):
		return false
	if _hovered_resource_kind != &"" and _hovered_resource_kind != kind:
		_apply_row_hover_visual(_hovered_resource_kind, false)
	_hovered_resource_kind = kind
	_hovered_idle_button = false
	_apply_row_hover_visual(kind, true)
	return true


func on_row_mouse_exited(kind: StringName) -> void:
	if _hovered_resource_kind != kind:
		return
	_hovered_resource_kind = &""
	_apply_row_hover_visual(kind, false)
	if not _hovered_idle_button:
		_hide_tooltip()


func on_idle_button_mouse_entered() -> bool:
	if not _is_ready():
		return false
	if _hovered_resource_kind != &"":
		_apply_row_hover_visual(_hovered_resource_kind, false)
		_hovered_resource_kind = &""
	_hovered_idle_button = true
	return true


func on_idle_button_mouse_exited() -> void:
	if not _hovered_idle_button:
		return
	_hovered_idle_button = false
	_hide_tooltip()


func on_idle_button_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			_idle_click_additive = mouse_event.shift_pressed or Input.is_key_pressed(KEY_SHIFT)


func consume_idle_click_additive() -> bool:
	var additive: bool = (
		_idle_click_additive
		or Input.is_key_pressed(KEY_SHIFT)
		or Input.is_action_pressed(&"add_to_selection")
	)
	_idle_click_additive = false
	return additive


func get_tooltip_text(kind: StringName) -> String:
	var rate: float = rates.get_rate_per_minute(kind, _now_seconds())
	return ResourceHudRates.format_tooltip(
		kind, rate, compute_worker_counts(), _passive_tooltip_lines(kind)
	)


func get_rate_per_minute(kind: StringName, now_seconds: float = -1.0) -> float:
	var now: float = _now_seconds() if now_seconds < 0.0 else now_seconds
	return rates.get_rate_per_minute(kind, now)


func _show_tooltip_for_hover(now_seconds: float) -> void:
	if _tooltip == null or _tooltip_label == null:
		return
	var text: String = ""
	var anchor_rect := Rect2()
	var anchor_right: float = 0.0
	if _hovered_resource_kind != &"":
		var rate: float = rates.get_rate_per_minute(_hovered_resource_kind, now_seconds)
		text = ResourceHudRates.format_tooltip(
			_hovered_resource_kind, rate, _worker_counts_cache, _passive_tooltip_lines(_hovered_resource_kind)
		)
		var row: Control = row_control(_hovered_resource_kind)
		if row != null:
			anchor_rect = row.get_global_rect()
		if _column != null:
			anchor_right = _column.get_global_rect().end.x
		else:
			anchor_right = anchor_rect.end.x
	elif _hovered_idle_button and _idle_button != null:
		text = ResourceHudRates.IDLE_TOOLTIP_TEXT
		anchor_rect = _idle_button.get_global_rect()
		anchor_right = anchor_rect.end.x
	if text.is_empty():
		_hide_tooltip()
		return
	_tooltip_label.text = text
	_tooltip.visible = true
	_tooltip.reset_size()
	var tip_size: Vector2 = _tooltip.get_combined_minimum_size()
	var viewport_size: Vector2 = _resolve_viewport_size()
	var x: float = anchor_right + TOOLTIP_GAP
	x = clampf(x, 8.0, maxf(viewport_size.x - tip_size.x - 8.0, 8.0))
	var y: float = anchor_rect.position.y + (anchor_rect.size.y - tip_size.y) * 0.5
	y = clampf(y, 8.0, maxf(viewport_size.y - tip_size.y - 8.0, 8.0))
	_tooltip.global_position = Vector2(roundf(x), roundf(y))
	_tooltip.size = tip_size


func _hide_tooltip() -> void:
	if _tooltip != null and _tooltip.visible:
		_tooltip.visible = false
	if _tooltip_label != null:
		_tooltip_label.text = ""


func _passive_tooltip_lines(kind: StringName) -> Array[String]:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_passive_income_breakdown"):
		return [] as Array[String]
	var breakdown: Variant = _world.call("get_passive_income_breakdown", _local_player_id)
	if not (breakdown is Dictionary):
		return [] as Array[String]
	return PassiveIncomeRules.format_hud_passive_lines(breakdown as Dictionary, kind)


func _apply_row_hover_visual(kind: StringName, hovered: bool) -> void:
	var row: Control = row_control(kind)
	if row == null:
		return
	row.modulate = Color(1.16, 1.12, 1.02, 1.0) if hovered else Color.WHITE


func _resolve_viewport_size() -> Vector2:
	if _viewport_size.is_valid():
		var raw: Variant = _viewport_size.call()
		if raw is Vector2:
			return raw as Vector2
	return Vector2(1600.0, 900.0)


func _is_ready() -> bool:
	return _host != null and _host.is_node_ready()


func _now_seconds() -> float:
	return float(Time.get_ticks_msec()) / 1000.0
