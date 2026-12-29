extends RefCounted
## Selection snapshot state and selection-card header rendering helpers.
## Presentation only; mutates host HUD selection state via _host.

const NO_SELECTION_STATUS: String = "Left-click a unit, building or resource node. Shift+drag box-selects."

const NO_SELECTION_TITLE: String = "No selection"

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func set_selection_summary(title: String, health_text: String, status_text: String) -> void:
	_host._selection_present = true
	_host._selection_title = title if not title.strip_edges().is_empty() else NO_SELECTION_TITLE
	_host._selection_health = health_text
	_host._selection_status = status_text
	_host._selection_ctx = {}
	var next_key: String = "legacy:%s:%s" % [_host._selection_title, health_text]
	if next_key != _host._menu_context_key:
		_host._menu_context_key = next_key
		_host._active_tab = &""
	_host._on_menu_dirty()

func clear_selection_summary() -> void:
	_host._selection_present = false
	_host._selection_ctx = {}
	_host._selection_title = NO_SELECTION_TITLE
	_host._selection_health = ""
	_host._selection_status = NO_SELECTION_STATUS
	_host._on_menu_dirty()

func set_selection_context(context: Dictionary) -> void:
	var next_context: Dictionary = context.duplicate(true)
	if next_context == _host._selection_ctx:
		return
	_host._selection_ctx = next_context
	_host._selection_present = not bool(_host._selection_ctx.get("empty", false))
	if not _host._selection_present:
		_host._selection_ctx = {}
		_host._selection_title = NO_SELECTION_TITLE
		_host._selection_health = ""
		_host._selection_status = NO_SELECTION_STATUS
		_host._selection_chips = []
		_host._selection_overflow = 0
	else:
		_host._selection_title = str(_host._selection_ctx.get("title", _host._selection_title))
		_host._selection_health = str(_host._selection_ctx.get("health_text", _host._selection_health))
		_host._selection_status = str(_host._selection_ctx.get("status", _host._selection_status))
		var raw_chips: Variant = _host._selection_ctx.get("chips", null)
		if raw_chips is Array:
			_host._selection_chips = (raw_chips as Array).duplicate()
			_host._selection_overflow = int(_host._selection_ctx.get("chips_overflow", 0))
	var next_key: String = str(_host._selection_ctx.get("context_key", "" if _host._selection_present else "empty"))
	if next_key != _host._menu_context_key:
		_host._menu_context_key = next_key
		_host._active_tab = &""
		if _host._combat_log_open:
			_host._combat_log_open = false
			_host.emit_signal(&"combat_log_toggled", false)
	_host._on_menu_dirty()

func set_selection_chips(chips: Array, overflow: int = 0) -> void:
	var next_chips: Array = chips.duplicate(true)
	var next_overflow: int = maxi(overflow, 0)
	if next_chips == _host._selection_chips and next_overflow == _host._selection_overflow:
		return
	_host._selection_chips = next_chips
	_host._selection_overflow = next_overflow
	_host._on_menu_dirty()

func _build_header() -> Dictionary:
	var ctx: Dictionary = _host._selection_ctx
	var icon_key: StringName = StringName(str(ctx.get("icon_key", &"")))
	var kicker: String = str(ctx.get("kicker", ""))
	var header_name: String = str(ctx.get("title", _host._selection_title))
	var hp_text: String = str(ctx.get("health_text", _host._selection_health))
	var hp_current: float = float(ctx.get("hp_current", 0.0))
	var hp_max: float = float(ctx.get("hp_max", 0.0))
	var status: String = str(ctx.get("status", _host._selection_status))
	if ctx.is_empty() and _host._selection_present and hp_max <= 0.0:
		var legacy_numbers: Array[float] = _host._parse_health_numbers(_host._selection_health)
		if legacy_numbers.size() >= 2:
			hp_current = legacy_numbers[0]
			hp_max = legacy_numbers[1]
	var show_hp: bool = hp_max > 0.0
	var header_status: String = SkirmishHudFormat.first_line(status, 64)
	if header_status == "Operational":
		var garrison_compact: String = _host._compact_garrison_header_status(status)
		if not garrison_compact.is_empty():
			header_status = "Operational · %s" % garrison_compact
	if int(ctx.get("hero_level", 0)) > 0:
		var compact: String = str(ctx.get("hero_rpg_compact", "")).strip_edges()
		if not compact.is_empty():
			header_status = compact
	return {
		"icon_key": icon_key,
		"kicker": kicker,
		"name": header_name,
		"hp_current": hp_current,
		"hp_max": hp_max,
		"hp_text": hp_text,
		"show_hp": show_hp,
		"status": header_status,
		"status_tooltip": status,
		"show_focus": _host._selection_present,
	}
