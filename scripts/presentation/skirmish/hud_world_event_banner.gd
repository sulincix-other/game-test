class_name HudWorldEventBanner
extends RefCounted
## 3-second top HUD banner for weather changes and map-event starts.
## Subscribes to EventBus presentation topics; audio cues are played by
## AudioCueService from the same topics. Presentation only, never gameplay.

const DURATION_SECONDS: float = 3.0
const TOPICS: Array[StringName] = [&"weather_changed", &"map_event_started"]

var _host: CanvasLayer = null
var _panel: PanelContainer = null
var _label: Label = null
var _text: String = ""
var _remaining: float = 0.0
var _subscriptions: Array[Dictionary] = []


func bind(host: CanvasLayer, root: Control) -> void:
	_host = host
	_unsubscribe()
	for topic: StringName in TOPICS:
		var callback: Callable = Callable(self, "_on_topic_event").bind(topic)
		if EventBus.subscribe(topic, callback):
			_subscriptions.append({"topic": topic, "callback": callback})
	_ensure_panel(root)


func dispose() -> void:
	_unsubscribe()
	_remaining = 0.0
	_text = ""
	if _panel != null and is_instance_valid(_panel):
		_panel.visible = false
	_panel = null
	_label = null
	_host = null


func _unsubscribe() -> void:
	for entry: Dictionary in _subscriptions:
		EventBus.unsubscribe(entry["topic"] as StringName, entry["callback"] as Callable)
	_subscriptions.clear()


func _ensure_panel(root: Control) -> void:
	if _panel != null and is_instance_valid(_panel):
		return
	if root == null:
		return
	var panel := PanelContainer.new()
	panel.name = "WorldEventBanner"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -330.0
	panel.offset_right = 330.0
	panel.offset_top = 74.0
	panel.offset_bottom = 122.0
	panel.visible = false
	var style: StyleBoxFlat = WarsOfZurnaTheme.panel_box(
		Color(0.055, 0.078, 0.118, 0.94), Color(0.78, 0.72, 0.46, 0.9), 9, 2, 10, 2.0
	)
	panel.add_theme_stylebox_override("panel", style)
	root.add_child(panel)
	var label := Label.new()
	label.name = "WorldEventBannerLabel"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WarsOfZurnaTheme.apply_scaled_font(label, 15)
	label.add_theme_color_override("font_color", Color(0.96, 0.90, 0.68, 1.0))
	panel.add_child(label)
	_panel = panel
	_label = label


func _on_topic_event(payload: Dictionary, topic: StringName) -> void:
	var message: String = message_for_topic(topic, payload)
	if message.is_empty():
		return
	show_message(message)


func show_message(message: String, duration: float = DURATION_SECONDS) -> void:
	var clean: String = message.strip_edges()
	if clean.is_empty():
		return
	_text = clean
	_remaining = duration if is_finite(duration) and duration > 0.0 else DURATION_SECONDS
	if _label != null:
		_label.text = clean
	if _panel != null:
		_panel.visible = true


func advance(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or _remaining <= 0.0:
		return
	_remaining = maxf(_remaining - delta, 0.0)
	if _remaining <= 0.0:
		_text = ""
		if _panel != null:
			_panel.visible = false


func is_visible() -> bool:
	return _panel != null and is_instance_valid(_panel) and _panel.visible and _remaining > 0.0


func get_text() -> String:
	return _text


func get_remaining() -> float:
	return _remaining


func get_panel() -> PanelContainer:
	return _panel


static func message_for_topic(topic: StringName, payload: Dictionary) -> String:
	match topic:
		&"weather_changed":
			return format_weather_message(payload)
		&"map_event_started":
			return format_map_event_message(payload)
	return ""


static func format_weather_message(payload: Dictionary) -> String:
	var weather_id: StringName = StringName(str(payload.get("weather_id", &"")))
	if String(weather_id).is_empty() or weather_id == &"weather.clear":
		return ""
	var name_text: String = str(payload.get("weather_name", "")).strip_edges()
	if name_text.is_empty():
		name_text = _display_name_for(&"weather", weather_id)
	if name_text.is_empty():
		name_text = _humanize_id(weather_id, "weather.")
	var season_text: String = str(payload.get("season_name", "")).strip_edges()
	if season_text.is_empty():
		season_text = _display_name_for(&"season", StringName(str(payload.get("season", &""))))
	if not season_text.is_empty():
		return "Weather: %s · %s" % [name_text, season_text]
	return "Weather: %s" % name_text


static func format_map_event_message(payload: Dictionary) -> String:
	var event_id: StringName = StringName(str(payload.get("event_id", &"")))
	var kind_id: StringName = StringName(str(payload.get("kind", &"")))
	var name_text: String = str(payload.get("event_name", "")).strip_edges()
	if name_text.is_empty() and event_id != &"":
		name_text = _display_name_for(&"event", event_id)
	if name_text.is_empty() and kind_id != &"":
		name_text = _humanize_id(kind_id, "")
	if name_text.is_empty():
		name_text = _humanize_id(event_id, "event.")
	if name_text.is_empty():
		return ""
	return "Map event: %s" % name_text


static func _display_name_for(category: StringName, id: StringName) -> String:
	var raw_id: String = String(id)
	if raw_id.is_empty():
		return ""
	var file_stem: String = raw_id
	var prefix: String = "%s." % String(category)
	if file_stem.begins_with(prefix):
		file_stem = file_stem.trim_prefix(prefix)
	var directory: String = "weather" if category == &"weather" or category == &"season" else "events"
	var path: String = "res://data/%s/%s_%s.tres" % [directory, String(category), file_stem]
	if not ResourceLoader.exists(path):
		return ""
	var resource: Resource = load(path) as Resource
	if resource == null:
		return ""
	var display_value: Variant = resource.get("display_name")
	return str(display_value).strip_edges() if display_value != null else ""


static func _humanize_id(id: StringName, prefix: String) -> String:
	var text: String = String(id)
	if not prefix.is_empty() and text.begins_with(prefix):
		text = text.trim_prefix(prefix)
	text = text.replace("_", " ").replace(".", " ").strip_edges()
	if text.is_empty():
		return ""
	var parts: PackedStringArray = text.split(" ", false)
	var titled: PackedStringArray = PackedStringArray()
	for part: String in parts:
		if part.is_empty():
			continue
		titled.append(part.substr(0, 1).to_upper() + part.substr(1))
	return " ".join(titled)
