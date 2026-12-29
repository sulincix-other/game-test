class_name MainMenu
extends Control
## Presentation-only main menu for Wars of Zurna.
##
## Lets the player open the local skirmish lobby, online Multiplayer lobby,
## Settings or Quit. Headless dedicated-server tooling stays reachable via the
## --dedicated-server flag/export feature. Presentation only: emits nav intent.
##
## Command-line shortcuts (arguments after `--`):
##   --skirmish [--nation=<id|random>] [--enemy-nation=<id|random>]
##   --gallery
##   --dedicated-server [--port=N] [--max-rooms=M] [--transport=websocket|enet]  (routes to the headless server scene)

signal navigation_requested(scene_path: String)

const SCENE_SKIRMISH: String = "res://scenes/match/skirmish_match.tscn"
const SCENE_LOCAL_LOBBY: String = "res://scenes/menus/local_skirmish_lobby.tscn"
const SCENE_NATION_SELECT: String = "res://scenes/menus/nation_select.tscn"
const SCENE_CONTENT_GALLERY: String = "res://scenes/bootstrap/content_gallery.tscn"
const SCENE_DEDICATED_SERVER: String = "res://scenes/server/dedicated_server.tscn"
const SCENE_SERVER_BROWSER: String = "res://scenes/multiplayer/server_browser.tscn"

const ACTION_NONE: String = "none"
const ACTION_SKIRMISH: String = "skirmish"
const ACTION_GALLERY: String = "gallery"
const ACTION_DEDICATED_SERVER: String = "dedicated_server"

const PORT_MIN: int = 1024
const PORT_MAX: int = 65535

const STATUS_ERROR_COLOR := Color(1.0, 0.655, 0.596, 1.0)

# Public test/automation switch: tests disable it so navigation only emits.
var navigation_enabled: bool = true

var _status_text: String = ""
var _status_is_error: bool = false
var _refs_ready: bool = false

var _skirmish_button: Button
var _multiplayer_button: Button
var _quit_button: Button
var _settings_button: Button
var _help_button: Button
var _settings_overlay: SettingsOverlay = null
var _help_overlay: HelpOverlay = null
var _status_label: Label
const DESIGN_SIZE := Vector2(1600.0, 900.0)


func _ready() -> void:
	theme = WarsOfZurnaTheme.get_theme()
	WarsOfZurnaTheme.bind_text_size_refresh(self)
	GameSettings.ensure_loaded()
	var menu_music := MenuMusicController.new()
	menu_music.name = MenuMusicController.NODE_NAME
	add_child(menu_music)
	_ensure_refs()
	_setup_settings_overlay()
	_setup_help_overlay()
	_apply_status_view()
	ControllerHintBar.attach(self, ControllerHintBar.standard_hints())
	if _refs_ready:
		_skirmish_button.grab_focus()
	_install_ornaments()
	_apply_responsive_canvas()
	_process_launch_arguments()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_responsive_canvas()
		queue_redraw()


## Paints the twilight valley panorama, heraldic halo and gold frame accents
## behind every child control. Drawn by the root so it always fills the window.
func _draw() -> void:
	var width: float = maxf(size.x, 1.0)
	var height: float = maxf(size.y, 1.0)
	_draw_sky(width, height)
	_draw_sun(width, height)
	_draw_mountains(width, height)
	_draw_treeline(width, height)
	_draw_side_scenery(width, height)
	_draw_frame_and_motes(width, height)


func _apply_responsive_canvas() -> void:
	var canvas: Control = get_node_or_null("PageMargin") as Control
	if canvas == null:
		return
	var fit: Dictionary = compute_canvas_fit(size)
	var factor: float = float(fit.scale)
	var origin: Vector2 = fit.origin as Vector2
	canvas.set_anchors_preset(Control.PRESET_TOP_LEFT)
	canvas.grow_horizontal = Control.GROW_DIRECTION_END
	canvas.grow_vertical = Control.GROW_DIRECTION_END
	canvas.offset_left = origin.x
	canvas.offset_top = origin.y
	canvas.offset_right = origin.x + DESIGN_SIZE.x
	canvas.offset_bottom = origin.y + DESIGN_SIZE.y
	canvas.scale = Vector2(factor, factor)


## Uniformly fits the 1600x900 design canvas into any viewport size, centring
## (letterboxing) when the aspect ratio differs from 16:9.
static func compute_canvas_fit(viewport_size: Vector2) -> Dictionary:
	var width: float = maxf(viewport_size.x, 1.0)
	var height: float = maxf(viewport_size.y, 1.0)
	var factor: float = minf(width / DESIGN_SIZE.x, height / DESIGN_SIZE.y)
	return {
		"scale": factor,
		"origin": Vector2((width - DESIGN_SIZE.x * factor) * 0.5, (height - DESIGN_SIZE.y * factor) * 0.5),
	}


# ---------------------------------------------------------------------------
# Public menu actions (return true when the request was accepted)
# ---------------------------------------------------------------------------

## Opens the local skirmish lobby (player count, teams, nations, map/rules and
## Watch AI vs AI spectator mode). Legacy nation select stays directly loadable.
func select_skirmish() -> bool:
	_ensure_refs()
	_clear_status()
	_navigate(SCENE_LOCAL_LOBBY)
	return true


## Opens the online Multiplayer server browser (dedicated skirmish rooms/lobby).
func select_multiplayer() -> bool:
	_ensure_refs()
	_clear_status()
	_navigate(SCENE_SERVER_BROWSER)
	return true


# ---------------------------------------------------------------------------
# Settings overlay
# ---------------------------------------------------------------------------

## Opens the shared Settings overlay above the menu (blocking menu clicks).
func open_settings(tab: StringName = &"game") -> void:
	_ensure_refs()
	if is_help_open():
		close_help()
	_setup_settings_overlay()
	if _settings_overlay != null:
		_settings_overlay.open(tab)
		_set_menu_buttons_blocked(true)


## Closes the Settings overlay (emits its closed signal when it was open).
func close_settings() -> void:
	if _settings_overlay != null:
		_settings_overlay.close()
	_set_menu_buttons_blocked(false)
	_restore_menu_focus(_settings_button)


func is_settings_open() -> bool:
	return _settings_overlay != null and _settings_overlay.is_open()


func get_settings_overlay() -> SettingsOverlay:
	_setup_settings_overlay()
	return _settings_overlay


func get_settings_button() -> Button:
	_ensure_refs()
	return _settings_button


func _setup_settings_overlay() -> void:
	if _settings_overlay != null and is_instance_valid(_settings_overlay):
		return
	_settings_overlay = get_node_or_null(^"SettingsOverlay") as SettingsOverlay
	if _settings_overlay == null:
		var packed: PackedScene = load("res://scenes/ui/settings_overlay.tscn") as PackedScene
		if packed != null:
			_settings_overlay = packed.instantiate() as SettingsOverlay
			if _settings_overlay != null:
				_settings_overlay.name = "SettingsOverlay"
				add_child(_settings_overlay)
	if _settings_overlay == null:
		return
	if not _settings_overlay.closed.is_connected(_on_settings_closed):
		_settings_overlay.closed.connect(_on_settings_closed)


func _on_settings_pressed() -> void:
	open_settings(&"game")


func _on_settings_closed() -> void:
	_restore_menu_focus(_settings_button)


## Unblocks the menu buttons and returns keyboard focus to [param button].
func _restore_menu_focus(button: Button) -> void:
	# Unblock before grabbing focus: a FOCUS_NONE (or off-tree) control cannot
	# take focus and Godot logs a warning if asked to.
	_set_menu_buttons_blocked(false)
	if button == null or not is_instance_valid(button) or not button.is_inside_tree():
		return
	if button.is_visible_in_tree() and button.focus_mode != Control.FOCUS_NONE:
		button.grab_focus()


## Removes keyboard/gamepad focus from the menu buttons while a modal overlay
## is open so Enter/Space cannot activate a hidden menu action underneath.
func _set_menu_buttons_blocked(blocked: bool) -> void:
	for button: Button in [_skirmish_button, _multiplayer_button, _quit_button, _settings_button, _help_button]:
		if button != null and is_instance_valid(button):
			button.focus_mode = Control.FOCUS_NONE if blocked else Control.FOCUS_ALL


# Help Codex overlay ----------------------------------------------------------

## Opens the Help Codex overlay above the menu (blocking menu clicks).
func open_help(section: StringName = &"") -> void:
	_ensure_refs()
	if is_settings_open():
		close_settings()
	_setup_help_overlay()
	if _help_overlay != null:
		_help_overlay.open(section)
		_set_menu_buttons_blocked(true)


## Closes the Help Codex overlay (it emits closed when it was open).
func close_help() -> void:
	if _help_overlay != null:
		_help_overlay.close()
	_restore_menu_focus(_help_button)


func is_help_open() -> bool:
	return _help_overlay != null and _help_overlay.is_open()


func get_help_overlay() -> HelpOverlay:
	_setup_help_overlay()
	return _help_overlay


func get_help_button() -> Button:
	_ensure_refs()
	return _help_button


func _setup_help_overlay() -> void:
	if _help_overlay != null and is_instance_valid(_help_overlay):
		return
	_help_overlay = get_node_or_null(^"HelpOverlay") as HelpOverlay
	if _help_overlay != null and not _help_overlay.closed.is_connected(_on_help_closed):
		_help_overlay.closed.connect(_on_help_closed)


func _on_help_pressed() -> void:
	if not is_settings_open():
		open_help(&"")


func _on_help_closed() -> void:
	_restore_menu_focus(_help_button)


# ---------------------------------------------------------------------------
# Public getters/setters for tests and automation
# ---------------------------------------------------------------------------

func get_status_text() -> String:
	return _status_text


func is_status_error() -> bool:
	return _status_is_error


## Parses a port value for `--dedicated-server --port`. Returns the port or -1
## when invalid. Never clamps.
static func parse_port_text(raw: String) -> int:
	var trimmed: String = raw.strip_edges()
	if trimmed.is_empty() or trimmed.length() > 5:
		return -1
	for index: int in range(trimmed.length()):
		var code: int = trimmed.unicode_at(index)
		if code < 48 or code > 57:
			return -1
	var port: int = trimmed.to_int()
	if port < PORT_MIN or port > PORT_MAX:
		return -1
	return port


## Pure launch-argument parser. Never mutates MatchSetupState or the tree.
## Returns {"action": "none"|"skirmish"|"gallery"|"dedicated_server",
## "address": String, "port": int, "error": String}. On error, action is "none"
## and error is set. The removed LAN flags `--host` and `--join` are
## rejected as unknown options.
static func parse_launch_args(args: PackedStringArray) -> Dictionary:
	var want_skirmish: bool = false
	var want_gallery: bool = false
	var want_dedicated: bool = false
	var max_rooms_flag_set: bool = false
	var ready_file_flag_set: bool = false
	var verbose_flag_set: bool = false
	var transport_flag_set: bool = false
	var transport_raw: String = ""
	var port_raw: String = ""
	var port_flag_set: bool = false
	var nation_raw: String = ""
	var enemy_nation_raw: String = ""
	var nation_flag_set: bool = false
	var enemy_nation_flag_set: bool = false
	var index: int = 0
	while index < args.size():
		var arg: String = args[index]
		if arg == "--gallery":
			want_gallery = true
		elif arg == "--skirmish":
			want_skirmish = true
		elif arg == "--dedicated-server":
			want_dedicated = true
		elif arg == "--max-rooms":
			if index + 1 >= args.size() or args[index + 1].begins_with("--"):
				return _launch_error("Missing value after --max-rooms.")
			index += 1
			max_rooms_flag_set = true
		elif arg.begins_with("--max-rooms="):
			max_rooms_flag_set = true
		elif arg == "--ready-file":
			if index + 1 >= args.size() or args[index + 1].begins_with("--"):
				return _launch_error("Missing path after --ready-file.")
			index += 1
			ready_file_flag_set = true
		elif arg.begins_with("--ready-file="):
			ready_file_flag_set = true
		elif arg == "--verbose":
			verbose_flag_set = true
		elif arg == "--transport" or arg.begins_with("--transport="):
			if arg == "--transport":
				if index + 1 >= args.size() or args[index + 1].begins_with("--"):
					return _launch_error("Missing transport value after --transport.")
				index += 1
			transport_raw = args[index] if arg == "--transport" else arg.substr("--transport=".length())
			transport_flag_set = true
		elif arg == "--port":
			if index + 1 >= args.size() or args[index + 1].begins_with("--"):
				return _launch_error("Missing port value after --port.")
			index += 1
			port_raw = args[index]
			port_flag_set = true
		elif arg.begins_with("--port="):
			port_raw = arg.substr("--port=".length())
			port_flag_set = true
		elif arg == "--nation":
			if index + 1 >= args.size() or args[index + 1].begins_with("--"):
				return _launch_error("Missing nation after --nation.")
			index += 1
			nation_raw = args[index]
			nation_flag_set = true
		elif arg.begins_with("--nation="):
			nation_raw = arg.substr("--nation=".length())
			nation_flag_set = true
		elif arg == "--enemy-nation":
			if index + 1 >= args.size() or args[index + 1].begins_with("--"):
				return _launch_error("Missing nation after --enemy-nation.")
			index += 1
			enemy_nation_raw = args[index]
			enemy_nation_flag_set = true
		elif arg.begins_with("--enemy-nation="):
			enemy_nation_raw = arg.substr("--enemy-nation=".length())
			enemy_nation_flag_set = true
		elif arg.begins_with("-"):
			return _launch_error("Unknown launch option: %s" % arg)
		else:
			return _launch_error("Unexpected launch argument: %s" % arg)
		index += 1

	var action_count: int = int(want_skirmish) + int(want_gallery) + int(want_dedicated)
	if action_count == 0:
		if port_flag_set:
			return _launch_error("--port requires --dedicated-server.")
		if nation_flag_set or enemy_nation_flag_set:
			return _launch_error("--nation and --enemy-nation require --skirmish.")
		if max_rooms_flag_set or ready_file_flag_set or verbose_flag_set or transport_flag_set:
			return _launch_error("--max-rooms, --ready-file, --verbose and --transport require --dedicated-server.")
		return _launch_result(ACTION_NONE)
	if action_count > 1:
		if want_dedicated:
			return _launch_error("--dedicated-server cannot be combined with other actions.")
		return _launch_error("Choose only one of --skirmish or --gallery.")
	if (nation_flag_set or enemy_nation_flag_set) and not want_skirmish:
		return _launch_error("--nation and --enemy-nation require --skirmish.")

	if want_dedicated:
		if port_flag_set:
			var dedicated_port_error: String = _get_port_error(port_raw)
			if not dedicated_port_error.is_empty():
				return _launch_error("Invalid --port: %s" % dedicated_port_error)
		if transport_flag_set and NetworkTransport.normalize_transport(transport_raw, "").is_empty():
			return _launch_error("Invalid --transport: expected websocket or enet.")
		# Port/max-rooms/transport values are parsed and clamped by DedicatedServerConfig.
		return _launch_result(ACTION_DEDICATED_SERVER)

	if port_flag_set:
		return _launch_error("--port requires --dedicated-server.")
	if max_rooms_flag_set or ready_file_flag_set or verbose_flag_set or transport_flag_set:
		return _launch_error("--max-rooms, --ready-file, --verbose and --transport require --dedicated-server.")

	if want_skirmish:
		var resolved_player_nation: String = ""
		var resolved_enemy_nation: String = ""
		if nation_flag_set:
			var nation_choice: StringName = _normalize_cli_nation(nation_raw)
			if String(nation_choice).is_empty():
				return _launch_error("Invalid --nation value: %s" % nation_raw.strip_edges())
			resolved_player_nation = String(nation_choice)
		if enemy_nation_flag_set:
			var enemy_choice: StringName = _normalize_cli_nation(enemy_nation_raw)
			if String(enemy_choice).is_empty():
				return _launch_error("Invalid --enemy-nation value: %s" % enemy_nation_raw.strip_edges())
			resolved_enemy_nation = String(enemy_choice)
		var skirmish_result: Dictionary = _launch_result(ACTION_SKIRMISH)
		skirmish_result["player_nation_choice"] = resolved_player_nation
		skirmish_result["enemy_nation_choice"] = resolved_enemy_nation
		return skirmish_result

	return _launch_result(ACTION_GALLERY)


# ---------------------------------------------------------------------------
# Signal handlers
# ---------------------------------------------------------------------------

func _is_menu_overlay_open() -> bool:
	return is_settings_open() or is_help_open()


func _on_skirmish_pressed() -> void:
	if not _is_menu_overlay_open():
		select_skirmish()


func _on_multiplayer_pressed() -> void:
	if not _is_menu_overlay_open():
		select_multiplayer()


func _on_quit_pressed() -> void:
	if not _is_menu_overlay_open():
		get_tree().quit()


# ---------------------------------------------------------------------------
# Internals
# ---------------------------------------------------------------------------

func _ensure_refs() -> void:
	if _refs_ready:
		return
	_skirmish_button = get_node_or_null(^"%SkirmishButton") as Button
	_multiplayer_button = get_node_or_null(^"%MultiplayerButton") as Button
	_quit_button = get_node_or_null(^"%QuitButton") as Button
	_settings_button = get_node_or_null(^"%SettingsButton") as Button
	if _settings_button == null:
		_settings_button = get_node_or_null(^"PageMargin/Page/TopBar/SettingsButton") as Button
	_help_button = get_node_or_null(^"%HelpButton") as Button
	_status_label = get_node_or_null(^"%StatusLabel") as Label
	var version_label: Label = get_node_or_null(^"PageMargin/Page/TopBar/VersionLabel") as Label
	if version_label != null: version_label.text = BuildInfo.menu_version_text()
	if _skirmish_button == null or _quit_button == null or _status_label == null:
		push_error("MainMenu: required button/status nodes are missing from main_menu.tscn.")
		return
	_skirmish_button.pressed.connect(_on_skirmish_pressed)
	if _multiplayer_button != null:
		_multiplayer_button.pressed.connect(_on_multiplayer_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)
	if _settings_button != null:
		_settings_button.pressed.connect(_on_settings_pressed)
	if _help_button != null:
		_help_button.pressed.connect(_on_help_pressed)
	_refs_ready = true


func _process_launch_arguments() -> void:
	apply_launch_args(OS.get_cmdline_user_args())


## Applies parsed launch flags (see parse_launch_args). On success defers
## navigation; on invalid flags shows an error on StatusLabel and leaves
## navigation untouched. Returns true when the arguments were accepted
## (including the "none" action).
func apply_launch_args(args: PackedStringArray) -> bool:
	_ensure_refs()
	# Dedicated-server exports carry the `dedicated_server` feature (export_presets.cfg) and skip the menu;
	# their user args (--port/--max-rooms/--ready-file) belong to DedicatedServerConfig, not the menu parser.
	if BuildInfo.is_dedicated_server_build():
		call_deferred("_navigate", SCENE_DEDICATED_SERVER)
		return true
	var parsed: Dictionary = parse_launch_args(args)
	var error: String = String(parsed.get("error", ""))
	if not error.is_empty():
		_set_error(error)
		return false
	var action: String = String(parsed.get("action", ACTION_NONE))
	match action:
		ACTION_SKIRMISH:
			_apply_skirmish_launch_nations(parsed)
			_clear_status()
			call_deferred("_navigate", SCENE_SKIRMISH)
		ACTION_GALLERY:
			_clear_status()
			call_deferred("_navigate", SCENE_CONTENT_GALLERY)
		ACTION_DEDICATED_SERVER:
			# The server scene reads --port/--max-rooms/--ready-file itself.
			_clear_status()
			call_deferred("_navigate", SCENE_DEDICATED_SERVER)
	return true


func _navigate(scene_path: String) -> void:
	navigation_requested.emit(scene_path)
	if not navigation_enabled or not is_inside_tree():
		return
	var error: Error = LoadingScreen.go_to_scene(scene_path)
	if error != OK:
		push_error("MainMenu: failed to open scene '%s' (error %d)." % [scene_path, error])
		_set_error("Could not open %s (error %d)." % [scene_path, error])


func _set_error(message: String) -> void:
	_set_status(message, true)


func _clear_status() -> void:
	_set_status("", false)


func _set_status(message: String, is_error: bool) -> void:
	_status_text = message.strip_edges()
	_status_is_error = is_error and not _status_text.is_empty()
	_apply_status_view()


func _apply_status_view() -> void:
	if not _refs_ready or _status_label == null:
		return
	var has_text: bool = not _status_text.is_empty()
	_status_label.text = _status_text
	_status_label.visible = has_text
	var color: Color = STATUS_ERROR_COLOR if _status_is_error else Color(0.82, 0.86, 0.64, 0.95)
	_status_label.add_theme_color_override("font_color", color)


static func _get_port_error(raw: String) -> String:
	var trimmed: String = raw.strip_edges()
	if trimmed.is_empty():
		return "Enter a port between %d and %d." % [PORT_MIN, PORT_MAX]
	if parse_port_text(trimmed) < 0:
		return "Port must be a whole number between %d and %d." % [PORT_MIN, PORT_MAX]
	return ""


static func _normalize_cli_nation(raw_value: String) -> StringName:
	var trimmed: String = raw_value.strip_edges()
	if trimmed.is_empty():
		return &""
	return NationRegistry.normalize_choice(trimmed)


func _apply_skirmish_launch_nations(parsed: Dictionary) -> void:
	# Direct CLI `--skirmish` launches bypass any stale local lobby plan.
	LocalSkirmishState.clear()
	var player_choice: String = String(parsed.get("player_nation_choice", ""))
	var enemy_choice: String = String(parsed.get("enemy_nation_choice", ""))
	if player_choice.is_empty() and enemy_choice.is_empty():
		MatchSetupState.reset()
		return
	MatchSetupState.configure(
		StringName(player_choice) if not player_choice.is_empty() else NationRegistry.get_default_player_nation_id(),
		StringName(enemy_choice) if not enemy_choice.is_empty() else NationRegistry.get_default_enemy_nation_id()
	)


static func _launch_result(action: String) -> Dictionary:
	return {"action": action, "address": "", "port": 0, "error": ""}


static func _launch_error(message: String) -> Dictionary:
	return {"action": ACTION_NONE, "address": "", "port": 0, "error": message}


# ---------------------------------------------------------------------------
# Menu backdrop painting (presentation only)
# ---------------------------------------------------------------------------

const SKY_STOPS: Array = [
	[0.0, Color(0.020, 0.035, 0.071, 1.0)],
	[0.14, Color(0.043, 0.082, 0.141, 1.0)],
	[0.27, Color(0.086, 0.153, 0.227, 1.0)],
	[0.37, Color(0.169, 0.212, 0.290, 1.0)],
	[0.43, Color(0.322, 0.243, 0.263, 1.0)],
	[0.50, Color(0.129, 0.129, 0.180, 1.0)],
	[0.64, Color(0.051, 0.078, 0.114, 1.0)],
	[1.0, Color(0.024, 0.039, 0.063, 1.0)],
]


func _sky_color_at(t: float) -> Color:
	for index: int in range(SKY_STOPS.size() - 1):
		var a: Array = SKY_STOPS[index]
		var b: Array = SKY_STOPS[index + 1]
		if t <= float(b[0]):
			var span: float = maxf(float(b[0]) - float(a[0]), 0.0001)
			return (a[1] as Color).lerp(b[1] as Color, clampf((t - float(a[0])) / span, 0.0, 1.0))
	return SKY_STOPS[SKY_STOPS.size() - 1][1] as Color


func _draw_sky(width: float, height: float) -> void:
	var bands: int = 72
	var band_height: float = height / float(bands)
	for band: int in range(bands):
		var t: float = (float(band) + 0.5) / float(bands)
		draw_rect(Rect2(0.0, float(band) * band_height, width, band_height + 1.0), _sky_color_at(t))


func _draw_sun(width: float, height: float) -> void:
	var center := Vector2(width * 0.775, height * 0.155)
	# Wide layered glow (low alpha concentric discs approximate a radial ramp).
	var glow_radius: float = height * 0.34
	for step: int in range(18):
		var t: float = float(step) / 18.0
		var radius: float = glow_radius * (1.0 - t * 0.86)
		var alpha: float = 0.016 + 0.012 * t
		draw_circle(center, radius, Color(0.98, 0.72, 0.42, alpha))
	# Rising sun disc with a bright core and soft rim.
	draw_circle(center, height * 0.060, Color(1.0, 0.86, 0.62, 0.20))
	draw_circle(center, height * 0.047, Color(1.0, 0.90, 0.71, 0.34))
	draw_circle(center, height * 0.034, Color(1.0, 0.95, 0.82, 0.42))
	# Faint light shafts raking across the sky.
	for ray: int in range(5):
		var angle: float = deg_to_rad(112.0 + float(ray) * 14.0)
		var dir := Vector2(cos(angle), sin(angle))
		var perp := Vector2(-dir.y, dir.x)
		var length: float = height * 0.75
		var spread: float = 14.0 + float(ray) * 7.0
		var ray_poly := PackedVector2Array([
			center + dir * height * 0.05,
			center + dir * length + perp * spread,
			center + dir * length - perp * spread,
		])
		draw_colored_polygon(ray_poly, Color(1.0, 0.84, 0.60, 0.022))
	# Sparse stars in the upper zenith.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4217
	for _i: int in range(46):
		var sx: float = rng.randf() * width
		var sy: float = rng.randf() * height * 0.24
		var fade: float = 1.0 - sy / (height * 0.30)
		var sr: float = rng.randf_range(0.8, 1.8)
		draw_circle(Vector2(sx, sy), sr, Color(0.86, 0.92, 1.0, rng.randf_range(0.12, 0.42) * maxf(fade, 0.0)))


func _ridge_points(width: float, base_y: float, peaks: Array, step: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var count: int = int(ceil(width / step)) + 1
	for i: int in range(count):
		var x: float = minf(float(i) * step, width)
		var h: float = 0.0
		for peak: Array in peaks:
			var center_x: float = float(peak[0]) * width
			var peak_w: float = float(peak[1]) * width
			var peak_h: float = float(peak[2])
			var d: float = absf(x - center_x) / maxf(peak_w, 1.0)
			if d < 1.0:
				h = maxf(h, peak_h * (1.0 - d))
		points.append(Vector2(x, base_y - h))
	return points


func _fill_ridge(points: PackedVector2Array, width: float, height: float, color: Color) -> void:
	var poly := PackedVector2Array(points)
	poly.append(Vector2(width, height))
	poly.append(Vector2(0.0, height))
	draw_colored_polygon(poly, color)


func _draw_mountains(width: float, height: float) -> void:
	var far_base: float = height * 0.305
	var far_peaks: Array = [
		[0.04, 0.16, 66.0], [0.15, 0.13, 46.0], [0.27, 0.17, 78.0], [0.40, 0.12, 38.0],
		[0.53, 0.15, 52.0], [0.64, 0.12, 40.0], [0.76, 0.16, 72.0], [0.90, 0.15, 58.0], [0.99, 0.10, 44.0],
	]
	var far_points: PackedVector2Array = _ridge_points(width, far_base, far_peaks, 14.0)
	_fill_ridge(far_points, width, height, Color(0.157, 0.247, 0.345, 0.92))
	# Mist band bleeding over the far range base.
	for band: int in range(8):
		var t: float = float(band) / 8.0
		var y: float = far_base - 26.0 + t * 44.0
		draw_rect(Rect2(0.0, y, width, 7.0), Color(0.71, 0.63, 0.60, 0.030 + 0.018 * (1.0 - t)))
	var near_base: float = height * 0.345
	var near_peaks: Array = [
		[0.00, 0.14, 34.0], [0.10, 0.10, 40.0], [0.22, 0.13, 30.0], [0.35, 0.12, 26.0],
		[0.48, 0.11, 24.0], [0.60, 0.13, 30.0], [0.72, 0.11, 28.0], [0.86, 0.12, 42.0], [0.97, 0.11, 36.0],
	]
	var near_points: PackedVector2Array = _ridge_points(width, near_base, near_peaks, 12.0)
	_fill_ridge(near_points, width, height, Color(0.094, 0.165, 0.243, 0.96))


func _draw_pine(x: float, base_y: float, tree_height: float, color: Color, rng: RandomNumberGenerator) -> void:
	var trunk_w: float = maxf(tree_height * 0.06, 2.0)
	draw_rect(Rect2(x - trunk_w * 0.5, base_y - tree_height * 0.18, trunk_w, tree_height * 0.2), color)
	var tiers: int = 3
	for tier: int in range(tiers):
		var t: float = float(tier) / float(tiers)
		var tier_base: float = base_y - tree_height * (0.12 + 0.58 * t)
		var tier_top: float = tier_base - tree_height * (0.42 - 0.06 * t)
		var half: float = tree_height * (0.30 - 0.14 * t) * rng.randf_range(0.9, 1.1)
		draw_colored_polygon(PackedVector2Array([
			Vector2(x - half, tier_base), Vector2(x + half, tier_base), Vector2(x, tier_top),
		]), color)


func _draw_treeline(width: float, height: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var base_y: float = height * 0.362
	var tree_color := Color(0.047, 0.094, 0.145, 0.96)
	for _i: int in range(74):
		var x: float = rng.randf() * width
		var edge_bias: float = clampf(absf(x - width * 0.5) / (width * 0.5), 0.0, 1.0)
		var tree_h: float = rng.randf_range(18.0, 38.0) * (0.8 + 0.5 * edge_bias)
		_draw_pine(x, base_y + rng.randf_range(-4.0, 6.0), tree_h, tree_color, rng)


func _draw_banner_pole(x: float, base_y: float, pole_height: float, pennant: Color, direction: float, rng: RandomNumberGenerator) -> void:
	var pole_color := Color(0.086, 0.114, 0.153, 1.0)
	draw_rect(Rect2(x - 2.5, base_y - pole_height, 5.0, pole_height), pole_color)
	draw_colored_polygon(PackedVector2Array([
		Vector2(x - 7.0, base_y - pole_height), Vector2(x + 7.0, base_y - pole_height), Vector2(x, base_y - pole_height - 13.0),
	]), Color(0.78, 0.635, 0.353, 0.95))
	var flag_w: float = 64.0
	var flag_h: float = 34.0
	var top: float = base_y - pole_height + 12.0
	var wave: float = rng.randf_range(3.0, 7.0)
	var pts := PackedVector2Array([
		Vector2(x + 2.0 * direction, top),
		Vector2(x + (flag_w * 0.62) * direction, top + wave),
		Vector2(x + flag_w * direction, top + flag_h * 0.16),
		Vector2(x + (flag_w * 0.66) * direction, top + flag_h * 0.5),
		Vector2(x + flag_w * direction, top + flag_h * 0.84),
		Vector2(x + (flag_w * 0.62) * direction, top + flag_h - wave),
		Vector2(x + 2.0 * direction, top + flag_h),
	])
	draw_colored_polygon(pts, pennant)
	draw_polyline(pts, Color(0.95, 0.86, 0.64, 0.35), 1.2, true)


func _draw_side_scenery(width: float, height: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5501
	var ground := Color(0.027, 0.047, 0.075, 1.0)
	var pine_dark := Color(0.039, 0.082, 0.125, 1.0)
	var pine_near := Color(0.055, 0.110, 0.157, 1.0)
	# Left bank: slope, pines and a blue pennant.
	draw_colored_polygon(PackedVector2Array([
		Vector2(0.0, height * 0.66), Vector2(width * 0.055, height * 0.585), Vector2(width * 0.115, height * 0.66),
		Vector2(width * 0.145, height * 0.80), Vector2(width * 0.12, height), Vector2(0.0, height),
	]), ground)
	for spec: Array in [[0.028, 0.79, 0.30], [0.060, 0.75, 0.24], [0.091, 0.80, 0.19], [0.113, 0.885, 0.265], [0.047, 0.90, 0.34]]:
		_draw_pine(width * float(spec[0]), height * float(spec[1]), height * float(spec[2]), pine_dark if int(float(spec[0]) * 100) % 2 == 0 else pine_near, rng)
	_draw_banner_pole(width * 0.070, height * 0.72, height * 0.19, Color(0.263, 0.514, 0.804, 0.95), 1.0, rng)
	# Right bank: slope, pines and a crimson pennant.
	draw_colored_polygon(PackedVector2Array([
		Vector2(width, height * 0.62), Vector2(width * 0.945, height * 0.575), Vector2(width * 0.885, height * 0.665),
		Vector2(width * 0.855, height * 0.81), Vector2(width * 0.878, height), Vector2(width, height),
	]), ground)
	for spec: Array in [
		[0.972, 0.775, 0.28], [0.938, 0.74, 0.22], [0.908, 0.795, 0.18], [0.888, 0.89, 0.30], [0.952, 0.91, 0.36],
	]:
		_draw_pine(width * float(spec[0]), height * float(spec[1]), height * float(spec[2]), pine_near if int(float(spec[0]) * 100) % 2 == 0 else pine_dark, rng)
	_draw_banner_pole(width * 0.952, height * 0.70, height * 0.215, Color(0.745, 0.302, 0.247, 0.95), -1.0, rng)


func _draw_frame_and_motes(width: float, height: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7711
	# Floating embers / dust motes, concentrated in the side margins.
	for _i: int in range(30):
		var side: float = rng.randf()
		var x: float = width * rng.randf_range(0.02, 0.135) if side < 0.5 else width * rng.randf_range(0.865, 0.98)
		var y: float = height * rng.randf_range(0.22, 0.86)
		var radius: float = rng.randf_range(1.0, 2.6)
		var alpha: float = rng.randf_range(0.10, 0.34)
		draw_circle(Vector2(x, y), radius, Color(1.0, 0.82, 0.52, alpha))
	# Edge vignette bands for focus and legibility.
	for band: int in range(10):
		var t: float = float(band) / 10.0
		var alpha: float = 0.045 * (1.0 - t)
		var inset: float = float(band) * 16.0
		draw_rect(Rect2(inset, inset, width - inset * 2.0, 16.0), Color(0.0, 0.0, 0.0, alpha))
		draw_rect(Rect2(inset, height - inset - 16.0, width - inset * 2.0, 16.0), Color(0.0, 0.0, 0.0, alpha))
		draw_rect(Rect2(inset, inset, 16.0, height - inset * 2.0), Color(0.0, 0.0, 0.0, alpha))
		draw_rect(Rect2(width - inset - 16.0, inset, 16.0, height - inset * 2.0), Color(0.0, 0.0, 0.0, alpha))
	# Thin double gold frame with regal corner ticks.
	var brass := Color(0.78, 0.635, 0.353, 1.0)
	var frame_inset: float = 18.0
	draw_rect(Rect2(frame_inset, frame_inset, width - frame_inset * 2.0, height - frame_inset * 2.0), Color(brass.r, brass.g, brass.b, 0.30), false, 1.5)
	draw_rect(Rect2(0.0, 0.0, width, 3.0), Color(brass.r, brass.g, brass.b, 0.62))
	draw_rect(Rect2(0.0, height - 3.0, width, 3.0), Color(brass.r, brass.g, brass.b, 0.34))
	draw_rect(Rect2(0.0, 0.0, 3.0, height), Color(brass.r, brass.g, brass.b, 0.26))
	draw_rect(Rect2(width - 3.0, 0.0, 3.0, height), Color(brass.r, brass.g, brass.b, 0.26))
	for corner: Vector2 in [Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, -1.0)]:
		var cx: float = width * 0.5 + (width * 0.5 - 34.0) * corner.x
		var cy: float = height * 0.5 + (height * 0.5 - 34.0) * corner.y
		var diamond := PackedVector2Array([
			Vector2(cx, cy - 6.0), Vector2(cx + 6.0, cy), Vector2(cx, cy + 6.0), Vector2(cx - 6.0, cy),
		])
		draw_colored_polygon(diamond, Color(brass.r, brass.g, brass.b, 0.55))
		draw_line(Vector2(cx - 26.0 * corner.x, cy), Vector2(cx - 9.0 * corner.x, cy), Color(brass.r, brass.g, brass.b, 0.35), 1.5)
		draw_line(Vector2(cx, cy - 26.0 * corner.y), Vector2(cx, cy - 9.0 * corner.y), Color(brass.r, brass.g, brass.b, 0.35), 1.5)


# ---------------------------------------------------------------------------
# Procedural ornaments (crest, mode glyphs, header flourishes)
# ---------------------------------------------------------------------------

func _install_ornaments() -> void:
	var header: Control = get_node_or_null("PageMargin/Page/Header") as Control
	if header != null and header.get_node_or_null("CrestRow") == null:
		header.add_theme_constant_override("separation", 1)
		var row := HBoxContainer.new()
		row.name = "CrestRow"
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 16)
		var left := OrnamentControl.new()
		left.name = "OrnamentLeft"
		left.custom_minimum_size = Vector2(190.0, 24.0)
		left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		left.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var crest := CrestControl.new()
		crest.name = "Crest"
		crest.custom_minimum_size = Vector2(62.0, 56.0)
		crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var right := OrnamentControl.new()
		right.name = "OrnamentRight"
		right.flip = true
		right.custom_minimum_size = Vector2(190.0, 24.0)
		right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		right.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(left)
		row.add_child(crest)
		row.add_child(right)
		header.add_child(row)
		header.move_child(row, 0)
	_attach_glyph("PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishTopRow/SkirmishGlyphHost", GlyphControl.KIND_SKIRMISH)
	MainMenuIcons.apply(self)


func _attach_glyph(host_path: String, kind: int) -> void:
	var host: Control = get_node_or_null(host_path) as Control
	if host == null or host.get_node_or_null("Glyph") != null:
		return
	var glyph := GlyphControl.new()
	glyph.name = "Glyph"
	glyph.kind = kind
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(glyph)
	glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


class OrnamentControl extends Control:
	var flip: bool = false
	const GOLD := Color(0.86, 0.73, 0.46, 1.0)

	func _draw() -> void:
		var w: float = size.x
		var cy: float = size.y * 0.5
		var segments: int = 24
		for i: int in range(segments):
			var t0: float = float(i) / float(segments)
			var t1: float = float(i + 1) / float(segments)
			var fade: float = t0 * t0
			var x0: float = w * t0 if flip else w * (1.0 - t0)
			var x1: float = w * t1 if flip else w * (1.0 - t1)
			draw_line(Vector2(x0, cy), Vector2(x1, cy), Color(GOLD.r, GOLD.g, GOLD.b, 0.10 + 0.55 * fade), 1.6)
		# Diamond accent near the crest end, small lozenge at the outer end.
		var inner_x: float = 8.0 if flip else w - 8.0
		var outer_x: float = w - 6.0 if flip else 6.0
		draw_colored_polygon(PackedVector2Array([
			Vector2(inner_x, cy - 5.0), Vector2(inner_x + 5.0, cy), Vector2(inner_x, cy + 5.0), Vector2(inner_x - 5.0, cy),
		]), Color(GOLD.r, GOLD.g, GOLD.b, 0.9))
		draw_colored_polygon(PackedVector2Array([
			Vector2(outer_x, cy - 3.0), Vector2(outer_x + 3.0, cy), Vector2(outer_x, cy + 3.0), Vector2(outer_x - 3.0, cy),
		]), Color(GOLD.r, GOLD.g, GOLD.b, 0.45))


class CrestControl extends Control:
	const GOLD := Color(0.86, 0.73, 0.46, 1.0)
	const GOLD_BRIGHT := Color(0.98, 0.91, 0.72, 1.0)

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var cx: float = w * 0.5
		var top: float = 10.0
		var half: float = w * 0.36
		var shoulder: float = top + h * 0.48
		var tip: float = h - 1.0
		var outer := PackedVector2Array([
			Vector2(cx - half, top), Vector2(cx + half, top),
			Vector2(cx + half, shoulder), Vector2(cx + half * 0.72, top + h * 0.72),
			Vector2(cx, tip), Vector2(cx - half * 0.72, top + h * 0.72),
			Vector2(cx - half, shoulder),
		])
		var shadow := PackedVector2Array()
		for p: Vector2 in outer:
			shadow.append(p + Vector2(0.0, 3.0))
		draw_colored_polygon(shadow, Color(0.0, 0.0, 0.0, 0.40))
		draw_colored_polygon(outer, Color(0.071, 0.145, 0.231, 0.98))
		# Right half highlight for a subtle bevel.
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx, top), Vector2(cx + half, top), Vector2(cx + half, shoulder),
			Vector2(cx + half * 0.72, top + h * 0.72), Vector2(cx, tip),
		]), Color(0.114, 0.212, 0.325, 0.85))
		draw_polyline(outer, GOLD, 2.4, true)
		var inner := PackedVector2Array()
		for p: Vector2 in outer:
			inner.append(Vector2(cx + (p.x - cx) * 0.84, (top + h * 0.5) + (p.y - (top + h * 0.5)) * 0.84))
		draw_polyline(inner, Color(GOLD.r, GOLD.g, GOLD.b, 0.42), 1.0, true)
		# Crown above the shield.
		var crown_y: float = top - 2.0
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx - 12.0, crown_y), Vector2(cx - 14.0, crown_y - 9.0), Vector2(cx - 6.0, crown_y - 4.0),
			Vector2(cx, crown_y - 11.0), Vector2(cx + 6.0, crown_y - 4.0), Vector2(cx + 14.0, crown_y - 9.0),
			Vector2(cx + 12.0, crown_y),
		]), GOLD_BRIGHT)
		# Banner emblem: pole, swallowtail pennant and a small crimson ribbon.
		draw_line(Vector2(cx - 7.0, top + 12.0), Vector2(cx - 7.0, tip - 12.0), GOLD_BRIGHT, 2.0)
		var flag := PackedVector2Array([
			Vector2(cx - 5.0, top + 14.0), Vector2(cx + 15.0, top + 15.0), Vector2(cx + 9.0, top + 22.0),
			Vector2(cx + 15.0, top + 29.0), Vector2(cx - 5.0, top + 28.0),
		])
		draw_colored_polygon(flag, Color(0.918, 0.769, 0.475, 1.0))
		var ribbon := PackedVector2Array([
			Vector2(cx - 5.0, top + 33.0), Vector2(cx + 9.0, top + 34.0), Vector2(cx + 4.0, top + 39.0),
			Vector2(cx + 9.0, top + 44.0), Vector2(cx - 5.0, top + 43.0),
		])
		draw_colored_polygon(ribbon, Color(0.745, 0.302, 0.247, 0.95))
		# Star above the pennant.
		var star_center := Vector2(cx + 8.0, top + 49.0)
		draw_colored_polygon(PackedVector2Array([
			star_center + Vector2(0.0, -5.0), star_center + Vector2(4.5, 0.0),
			star_center + Vector2(0.0, 5.0), star_center + Vector2(-4.5, 0.0),
		]), Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, 0.9))


class GlyphControl extends Control:
	const KIND_SKIRMISH: int = 0
	const GOLD := Color(0.86, 0.73, 0.46, 1.0)
	const STEEL := Color(0.878, 0.890, 0.878, 1.0)
	const STEEL_DIM := Color(0.616, 0.667, 0.722, 1.0)
	var kind: int = KIND_SKIRMISH

	func _draw() -> void:
		var s: float = minf(size.x, size.y) / 46.0
		draw_set_transform(Vector2((size.x - 46.0 * s) * 0.5, (size.y - 46.0 * s) * 0.5), 0.0, Vector2(s, s))
		var badge := StyleBoxFlat.new()
		badge.bg_color = Color(0.059, 0.102, 0.157, 0.96)
		badge.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.72)
		badge.set_border_width_all(1)
		badge.set_corner_radius_all(10)
		badge.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
		badge.shadow_size = 4
		badge.shadow_offset = Vector2(0.0, 2.0)
		draw_style_box(badge, Rect2(1.0, 1.0, 44.0, 44.0))
		if kind == KIND_SKIRMISH:
			_draw_keep()

	func _draw_keep() -> void:
		# Castle keep with crenellations, gate and pennant.
		draw_rect(Rect2(14.0, 20.0, 18.0, 16.0), STEEL)
		for i: int in range(3):
			draw_rect(Rect2(13.0 + float(i) * 7.0, 16.0, 4.5, 5.0), STEEL)
		draw_rect(Rect2(10.0, 14.0, 6.0, 22.0), STEEL_DIM)
		draw_rect(Rect2(30.0, 14.0, 6.0, 22.0), STEEL_DIM)
		draw_colored_polygon(PackedVector2Array([
			Vector2(20.5, 36.0), Vector2(20.5, 28.0), Vector2(23.0, 25.5), Vector2(25.5, 28.0), Vector2(25.5, 36.0),
		]), Color(0.102, 0.161, 0.231, 1.0))
		draw_rect(Rect2(22.4, 8.0, 1.6, 8.0), GOLD)
		draw_colored_polygon(PackedVector2Array([
			Vector2(24.0, 8.0), Vector2(31.0, 10.2), Vector2(24.0, 12.6),
		]), Color(0.82, 0.36, 0.29, 1.0))
