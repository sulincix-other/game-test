class_name NetworkMatchCommands
extends PanelContainer
## Contextual command card for the networked skirmish HUD.
##
## Pure presentation: builds buttons from [NetworkMatchViewModel] option lists
## for the current selection and emits [signal action_requested]; the match
## controller maps them to [NetworkMatchInput] intents (server authoritative).

signal action_requested(kind: StringName, payload: Dictionary)

const MAX_GRID_COLUMNS: int = 3
const ICON_SIZE: int = 26
const BUTTON_HEIGHT: float = 38.0
const HINT_IDLE: String = "Left-click your units or buildings. Right-click to move, gather, attack or set a rally point."

var _header: Label = null
var _hint: Label = null
var _scroll: ScrollContainer = null
var _flow: HFlowContainer = null
var _buttons: Array[Dictionary] = []
var _signature: String = ""


func _init() -> void:
	name = "CommandCard"
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", BannerfallTheme.panel_box(
		Color(BannerfallTheme.PANEL.r, BannerfallTheme.PANEL.g, BannerfallTheme.PANEL.b, 0.94),
		Color(BannerfallTheme.BRASS.r, BannerfallTheme.BRASS.g, BannerfallTheme.BRASS.b, 0.55), 10
	))
	custom_minimum_size = Vector2(500.0, 96.0)
	_build()


func _build() -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	margin.add_child(column)
	_header = Label.new()
	_header.name = "Header"
	_header.add_theme_font_size_override("font_size", 14)
	_header.add_theme_color_override("font_color", BannerfallTheme.GOLD)
	column.add_child(_header)
	_hint = Label.new()
	_hint.name = "Hint"
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_size_override("font_size", 12)
	_hint.add_theme_color_override("font_color", BannerfallTheme.MUTED)
	column.add_child(_hint)
	_scroll = ScrollContainer.new()
	_scroll.name = "ButtonScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.follow_focus = false
	_scroll.custom_minimum_size = Vector2(472.0, 40.0)
	_scroll.visible = false
	column.add_child(_scroll)
	_flow = HFlowContainer.new()
	_flow.name = "Buttons"
	_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_flow.add_theme_constant_override("h_separation", 6)
	_flow.add_theme_constant_override("v_separation", 6)
	_scroll.add_child(_flow)


## Rebuilds the card for [param summary] (from build_selection_summary).
func refresh(mirror: NetworkMatchMirror, summary: Dictionary) -> void:
	if _flow == null or mirror == null:
		return
	var specs: Array[Dictionary] = _build_specs(mirror, summary)
	var header_text: String = String(summary.get("title", ""))
	if header_text.is_empty():
		header_text = "Commands"
	var signature: String = _make_signature(header_text, specs)
	if signature == _signature:
		return
	_signature = signature
	_header.text = header_text
	_clear_buttons()
	_hint.visible = specs.is_empty()
	if specs.is_empty():
		_hint.text = HINT_IDLE
		_scroll.visible = false
		return
	_hint.text = ""
	_scroll.visible = true
	var rows: float = ceilf(float(specs.size()) / float(MAX_GRID_COLUMNS))
	_scroll.custom_minimum_size = Vector2(472.0, clampf(rows * 44.0, 40.0, 132.0))
	for spec: Dictionary in specs:
		_add_button(spec)


func invoke(kind: StringName, id: StringName = &"") -> bool:
	var button: Button = find_button(kind, id)
	if button == null or button.disabled or not button.visible:
		return false
	button.pressed.emit()
	return true


func find_button(kind: StringName, id: StringName = &"") -> Button:
	for entry: Dictionary in _buttons:
		if (entry["kind"] as StringName) != kind:
			continue
		if id != &"" and (entry["id"] as StringName) != id:
			continue
		return entry["button"] as Button
	return null


func get_button_count() -> int:
	return _buttons.size()


func get_button_specs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in _buttons:
		out.append({"kind": entry["kind"], "id": entry["id"], "text": (entry["button"] as Button).text})
	return out


func _clear_buttons() -> void:
	_buttons.clear()
	for child: Node in _flow.get_children():
		_flow.remove_child(child)
		child.queue_free()


func _add_button(spec: Dictionary) -> void:
	var button := Button.new()
	button.name = "Cmd_%s_%s" % [String(spec["kind"]), String(spec["id"])]
	button.text = String(spec.get("text", ""))
	button.tooltip_text = String(spec.get("tooltip", ""))
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0.0, BUTTON_HEIGHT)
	button.add_theme_font_size_override("font_size", 12)
	var icon_key: StringName = spec.get("icon", &"") as StringName
	if icon_key != &"" and SkirmishHudIcons.is_known_key(icon_key):
		button.icon = SkirmishHudIcons.get_icon(icon_key)
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", ICON_SIZE)
	var kind: StringName = spec["kind"] as StringName
	var payload: Dictionary = spec.get("payload", {}) as Dictionary
	button.pressed.connect(func() -> void: action_requested.emit(kind, payload.duplicate(true)))
	_flow.add_child(button)
	_buttons.append({"kind": kind, "id": spec.get("id", &"") as StringName, "button": button})


func _build_specs(mirror: NetworkMatchMirror, summary: Dictionary) -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	if bool(summary.get("empty", true)):
		return specs
	var entries: Array = summary.get("entries", []) as Array
	var local_slot: int = mirror.get_local_slot()
	var own_entries: Array[Dictionary] = []
	for raw: Variant in entries:
		if raw is Dictionary and int((raw as Dictionary).get("owner", 0)) == local_slot:
			own_entries.append(raw as Dictionary)
	if own_entries.is_empty():
		return specs
	var worker_ids: Array[int] = []
	var building_ids: Array[int] = []
	var hero_ids: Array[int] = []
	for entry: Dictionary in own_entries:
		var kind: StringName = StringName(String(entry.get("kind", &"unit")))
		var def_id: StringName = StringName(String(entry.get("def_id", &"")))
		if kind == &"building":
			building_ids.append(int(entry.get("id", 0)))
		elif def_id == &"unit.worker":
			worker_ids.append(int(entry.get("id", 0)))
		elif def_id.begins_with("hero."):
			hero_ids.append(int(entry.get("id", 0)))
	var global_age: Dictionary = NetworkMatchViewModel.age_advance_option(mirror)
	if not global_age.is_empty():
		specs.append({
			"kind": &"age_advance", "id": global_age["id"] as StringName,
			"text": String(global_age["label"]), "icon": global_age["id"] as StringName,
			"tooltip": "%s  ·  %s" % [String(global_age["label"]), String(global_age["cost_text"])],
			"payload": {"age_id": global_age["id"] as StringName},
		})
	if not worker_ids.is_empty():
		specs.append({
			"kind": &"stop", "id": &"stop", "text": "Stop", "icon": &"action.stop",
			"tooltip": "Stop selected units (S).", "payload": {},
		})
		for option: Dictionary in NetworkMatchViewModel.build_options():
			specs.append({
				"kind": &"build_pick", "id": option["id"] as StringName,
				"text": String(option["button_text"]), "icon": &"action.build",
				"tooltip": "%s  ·  %s" % [String(option["label"]), String(option["cost_text"])],
				"payload": {"building_id": option["id"] as StringName},
			})
		if worker_ids.size() == 1:
			for option: Dictionary in NetworkMatchViewModel.specialization_options():
				specs.append({
					"kind": &"specialize", "id": option["id"] as StringName,
					"text": "Specialize: %s" % String(option["label"]),
					"icon": &"action.specialize",
					"tooltip": "%s  ·  %s" % [String(option["description"]), String(option["cost_text"])] if option.has("description") else String(option.get("tooltip", "")),
					"payload": {"worker_id": worker_ids[0], "spec_id": option["id"] as StringName},
				})
	if not building_ids.is_empty():
		if building_ids.size() == 1:
			var building_id: int = building_ids[0]
			for option: Dictionary in NetworkMatchViewModel.train_options(mirror, building_id):
				specs.append({
					"kind": &"train", "id": option["id"] as StringName,
					"text": "Train %s" % String(option["button_text"]), "icon": option["id"] as StringName,
					"tooltip": "%s  ·  %s" % [String(option["label"]), String(option["cost_text"])],
					"payload": {"building_id": building_id, "unit_id": option["id"] as StringName},
				})
			for option: Dictionary in NetworkMatchViewModel.research_options(mirror, building_ids):
				specs.append({
					"kind": &"research", "id": option["id"] as StringName,
					"text": "Research %s" % String(option["label"]), "icon": &"action.research",
					"tooltip": "%s  ·  %s" % [String(option["label"]), String(option["cost_text"])],
					"payload": {"tech_id": option["id"] as StringName},
				})
			for option: Dictionary in NetworkMatchViewModel.upgrade_options(mirror, building_id):
				specs.append({
					"kind": &"upgrade", "id": option["id"] as StringName,
					"text": String(option["label"]), "icon": &"action.upgrade",
					"tooltip": "%s  ·  %s" % [String(option["label"]), String(option["cost_text"])],
					"payload": {"building_id": building_id, "target_id": option["id"] as StringName},
				})
		specs.append({
			"kind": &"clear_rally", "id": &"clear_rally", "text": "Clear Rally", "icon": &"action.stop",
			"tooltip": "Clear rally points on selected buildings.", "payload": {},
		})
	if not hero_ids.is_empty():
		var hero_id: int = hero_ids[0]
		for option: Dictionary in NetworkMatchViewModel.hero_skill_options(mirror, hero_id):
			specs.append({
				"kind": &"hero_skill", "id": option["id"] as StringName,
				"text": String(option["label"]), "icon": option["id"] as StringName,
				"tooltip": String(option.get("tooltip", "")),
				"payload": {
					"ability_id": option["id"] as StringName, "hero_id": hero_id,
					"target_type": option["target_type"] as StringName,
				},
			})
		specs.append({
			"kind": &"hero_mount", "id": &"mount", "text": "Toggle Mount", "icon": &"action.hero",
			"tooltip": "Mount or dismount the hero (M).", "payload": {"hero_id": hero_id},
		})
		specs.append({
			"kind": &"recall_hero", "id": &"recall", "text": "Recall Hero", "icon": &"action.recall_hero",
			"tooltip": "Recall the fallen hero to the Town Center.", "payload": {},
		})
		specs.append({
			"kind": &"stop", "id": &"stop_hero", "text": "Stop", "icon": &"action.stop",
			"tooltip": "Stop the selected hero (S).", "payload": {},
		})
	return specs


func _make_signature(header_text: String, specs: Array[Dictionary]) -> String:
	var parts: PackedStringArray = PackedStringArray([header_text])
	for spec: Dictionary in specs:
		parts.append("%s:%s:%s" % [String(spec["kind"]), String(spec["id"]), String(spec.get("text", ""))])
	return "|".join(parts)
