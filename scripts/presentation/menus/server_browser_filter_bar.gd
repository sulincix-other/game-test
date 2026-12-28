class_name ServerBrowserFilterBar
extends HBoxContainer
## Room-list search + mode filter row for [ServerBrowser].
##
## Presentation-only: collects a query string and filter mode id, and emits
## [signal filter_changed]. Pure filtering/count/empty-state rules live in
## [ServerBrowserLobbyActions].

signal filter_changed()

const MODE_IDS: Array[String] = ["all", "joinable", "skirmish", "duel"]

var _search_input: LineEdit = null
var _mode_option: OptionButton = null
var _clear_button: Button = null
var _summary_label: Label = null
var _suppress_signals: bool = false
var _controls_enabled: bool = true


func _init() -> void:
	name = "RoomFilterBar"
	add_theme_constant_override("separation", 8)
	_search_input = LineEdit.new()
	_search_input.name = "RoomSearchInput"
	_search_input.placeholder_text = "Search rooms or players"
	_search_input.max_length = 48
	_search_input.custom_minimum_size = Vector2(160, 36)
	_search_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_input.tooltip_text = "Filter rooms by name, room id or player name."
	BannerfallTheme.apply_line_edit(_search_input, 14)
	_search_input.text_changed.connect(_on_search_changed)
	add_child(_search_input)

	_mode_option = OptionButton.new()
	_mode_option.name = "RoomModeFilter"
	_mode_option.custom_minimum_size = Vector2(142, 36)
	_mode_option.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mode_option.fit_to_longest_item = false
	_mode_option.clip_text = true
	_mode_option.tooltip_text = "Filter rooms by joinability or mode."
	BannerfallTheme.apply_scaled_font(_mode_option, 13)
	for mode_id: String in MODE_IDS:
		_mode_option.add_item(ServerBrowserLobbyActions.filter_mode_label(mode_id))
		_mode_option.set_item_metadata(_mode_option.item_count - 1, mode_id)
	_mode_option.item_selected.connect(_on_mode_selected)
	add_child(_mode_option)

	_clear_button = Button.new()
	_clear_button.name = "ClearFilterButton"
	_clear_button.text = "Clear"
	_clear_button.custom_minimum_size = Vector2(78, 36)
	_clear_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clear_button.tooltip_text = "Clear the room search and mode filter."
	_clear_button.disabled = true
	BannerfallTheme.apply_button_role(_clear_button, &"GhostButton", 13)
	_clear_button.pressed.connect(clear_filter)
	add_child(_clear_button)

	_summary_label = Label.new()
	_summary_label.name = "RoomFilterSummary"
	_summary_label.text = "No rooms listed"
	_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_summary_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_summary_label.add_theme_color_override("font_color", BannerfallTheme.MUTED)
	BannerfallTheme.apply_scaled_font(_summary_label, 12)
	add_child(_summary_label)


func get_query() -> String:
	return _search_input.text if _search_input != null else ""


func get_mode() -> String:
	if _mode_option == null or _mode_option.selected < 0 or _mode_option.selected >= MODE_IDS.size():
		return "all"
	return MODE_IDS[_mode_option.selected]


func is_filtered() -> bool:
	return ServerBrowserLobbyActions.is_filtered(get_query(), get_mode())


func set_filter(query: String, mode: String) -> void:
	if _search_input == null or _mode_option == null:
		return
	_suppress_signals = true
	if _search_input.text != query:
		_search_input.text = query
	var index: int = MODE_IDS.find(mode)
	if index < 0:
		index = 0
	if _mode_option.selected != index:
		_mode_option.select(index)
	_suppress_signals = false
	_sync_clear_button()
	filter_changed.emit()


func clear_filter() -> void:
	set_filter("", "all")


func set_summary(total: int, shown: int, joinable_shown: int, filtered: bool) -> void:
	if _summary_label == null:
		return
	_summary_label.text = ServerBrowserLobbyActions.filter_summary_text(total, shown, joinable_shown, filtered)
	_sync_clear_button()


func get_summary_text() -> String:
	return _summary_label.text if _summary_label != null else ""


func set_controls_enabled(enabled: bool) -> void:
	_controls_enabled = enabled
	if _search_input != null:
		_search_input.editable = enabled
	if _mode_option != null:
		_mode_option.disabled = not enabled
	_sync_clear_button()


func get_search_input() -> LineEdit:
	return _search_input


func get_mode_option() -> OptionButton:
	return _mode_option


func get_clear_button() -> Button:
	return _clear_button


func _sync_clear_button() -> void:
	if _clear_button != null:
		_clear_button.disabled = not _controls_enabled or not is_filtered()


func _on_search_changed(_new_text: String) -> void:
	if _suppress_signals:
		return
	_sync_clear_button()
	filter_changed.emit()


func _on_mode_selected(_index: int) -> void:
	if _suppress_signals:
		return
	_sync_clear_button()
	filter_changed.emit()
