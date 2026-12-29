extends CanvasLayer
## Persistent loading overlay (autoload) shown while heavy match scenes build
## their map, armies and presentation. The overlay lives above the scene tree
## so it survives change_scene_to_file(), animates between staged build steps
## and blocks input until the match finishes loading.
##
## Also owns the shared match-scene transition helper used by menus and
## restarts so every entry into a match gets the same loading experience.

const SKIRMISH_SCENE: String = "res://scenes/match/skirmish_match.tscn"
const NETWORK_MATCH_SCENE: String = "res://scenes/match/network_skirmish_match.tscn"
const TIP_ROTATE_SECONDS: float = 4.5
const TIPS: Array[String] = [
	"Spearmen counter cavalry — keep them between the horses and your archers.",
	"Select a Worker, open Plant and click ground — they walk over and plant a neutral sapling that grows into a tree in three minutes.",
	"Capture territory sites for resources and score — win by defeating the enemy.",
	"Right-click the selection header or a tile to open full details.",
	"Hold Shift while issuing an order to queue it behind the current command.",
	"Watchtowers and well-placed walls buy time for your army to regroup.",
]

var _overlay: Control = null
var _backdrop: LoadingBackdrop = null
var _spinner: LoadingSpinner = null
var _progress_bar: LoadingProgressBar = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _status_label: Label = null
var _tip_label: Label = null
var _loading: bool = false
var _phase: float = 0.0
var _tip_index: int = 0
var _tip_timer: float = 0.0
var _progress: float = -1.0
var _shader_warmup: ShaderWarmupService = null
var _icon_prewarm: HudIconPrewarm = null
var _first_frame_probed: bool = false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Build the loading overlay lazily on first use so main-menu boot does not
	# pay for loading-card UI/theme nodes. Non-headless startup applies the
	# persisted (or platform-recommended) graphics preset early so render scale,
	# MSAA, shadow atlas and shadow reach are sane before the first 3D frame.
	if not GraphicsSettingsApplier.is_headless():
		GameSettings.ensure_loaded()
		GraphicsSettingsApplier.apply_startup_defaults()
		_shader_warmup = ShaderWarmupService.new()
		_shader_warmup.name = "ShaderWarmupService"
		_shader_warmup.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_shader_warmup)
		var quality: int = GameSettings.get_graphics_quality()
		WebglDebugProbe.record({
			"platform": "web" if OS.has_feature("web") else "native",
			"quality": quality,
			"qualityName": String(GameSettings.get_graphics_quality_name(quality)),
			"renderScale": GraphicsSettingsApplier.get_render_scale(quality),
			"msaa3d": int(GraphicsSettingsApplier.get_msaa_3d(quality)),
			"shadowsEnabled": GraphicsSettingsApplier.are_shadows_enabled(quality),
			"loadingOverlayLazy": true,
		})
		# Render HUD icon tile sprites dynamically into process memory in the
		# background (after the first idle frames so main-menu boot stays fast).
		call_deferred(&"_start_icon_prewarm")
	set_process(true)


## Starts the persistent background icon prewarm on rendered clients only;
## headless/dedicated runs never create the node.
func _start_icon_prewarm() -> void:
	if _icon_prewarm != null and is_instance_valid(_icon_prewarm):
		return
	if GraphicsSettingsApplier.is_headless() or not IconThumbnailCache.is_renderer_available():
		return
	_icon_prewarm = HudIconPrewarm.new()
	_icon_prewarm.name = "HudIconPrewarm"
	_icon_prewarm.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_icon_prewarm)
	_icon_prewarm.start_prewarm()


## Background icon prewarm node (null on headless or before startup idle).
func get_icon_prewarm() -> HudIconPrewarm:
	return _icon_prewarm if _icon_prewarm != null and is_instance_valid(_icon_prewarm) else null


func _process(delta: float) -> void:
	if not _first_frame_probed:
		_first_frame_probed = true
		WebglDebugProbe.mark("firstProcessFrameAtMs")
	if not _loading or _overlay == null or not _overlay.visible:
		return
	_phase += maxf(delta, 0.0)
	if _spinner != null:
		_spinner.set_phase(_phase)
	if _progress_bar != null:
		_progress_bar.set_progress(_progress, _phase)
	_tip_timer += maxf(delta, 0.0)
	if _tip_timer >= TIP_ROTATE_SECONDS and _tip_label != null:
		_tip_timer = 0.0
		_tip_index = (_tip_index + 1) % TIPS.size()
		_tip_label.text = "Tip: %s" % TIPS[_tip_index]


func is_loading() -> bool:
	return _loading and _overlay != null and _overlay.visible


## Shows the loading overlay with the given title/subtitle and optional progress.
func show_loading(title: String = "Preparing the Battlefield", subtitle: String = "", progress: float = -1.0) -> void:
	_ensure_ui()
	if _shader_warmup != null:
		_shader_warmup.start()
		var live_quality: int = GameSettings.get_graphics_quality()
		WebglDebugProbe.record({
			"quality": live_quality,
			"qualityName": String(GameSettings.get_graphics_quality_name(live_quality)),
			"renderScale": GraphicsSettingsApplier.get_render_scale(live_quality),
			"msaa3d": int(GraphicsSettingsApplier.get_msaa_3d(live_quality)),
			"shadowsEnabled": GraphicsSettingsApplier.are_shadows_enabled(live_quality),
		})
	_loading = true
	WebglDebugProbe.mark("loadingStartAtMs", {"loadingTitle": title, "loadingSubtitle": subtitle})
	_phase = 0.0
	_tip_timer = 0.0
	_progress = progress
	if _title_label != null:
		_title_label.text = title
	if _subtitle_label != null:
		_subtitle_label.text = subtitle
		_subtitle_label.visible = not subtitle.strip_edges().is_empty()
	if _status_label != null:
		_status_label.text = "Preparing the battlefield…"
	if _tip_label != null:
		_tip_label.text = "Tip: %s" % TIPS[_tip_index % TIPS.size()]
	if _overlay != null:
		_overlay.visible = true
		_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	if _progress_bar != null:
		_progress_bar.set_progress(_progress, _phase)


## Updates the visible build stage text and progress (0..1; negative = pulse).
func set_stage(status_text: String, progress: float = -1.0) -> void:
	if not _loading:
		return
	_progress = progress
	if _status_label != null and not status_text.is_empty():
		_status_label.text = status_text
	if _progress_bar != null:
		_progress_bar.set_progress(_progress, _phase)
	if _shader_warmup != null and is_inside_tree():
		var scene: Node = get_tree().current_scene
		if scene != null and is_instance_valid(scene):
			_shader_warmup.scan_scene(scene)
	WebglDebugProbe.mark("lastStageAtMs", {"stageText": status_text, "stageProgress": progress})
	WebglDebugProbe.push("loadingStages", {"stage": status_text, "progress": progress})


## Hides the loading overlay immediately (called when the new scene is ready).
func finish_loading() -> void:
	if _shader_warmup != null and is_inside_tree():
		var scene: Node = get_tree().current_scene
		if scene != null and is_instance_valid(scene):
			_shader_warmup.scan_scene(scene)
		var warmup_stats: Dictionary = _shader_warmup.get_stats()
		_shader_warmup.finish()
		warmup_stats["active"] = false
		warmup_stats["dropped"] = warmup_stats.get("queued", 0)
		WebglDebugProbe.mark("loadingFinishAtMs", {"loadingWarmup": warmup_stats})
	_loading = false
	if _overlay != null:
		_overlay.visible = false
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE


func is_match_scene(scene_path: String) -> bool:
	return scene_path == SKIRMISH_SCENE or scene_path == NETWORK_MATCH_SCENE


func loading_title_for_scene(scene_path: String) -> String:
	if scene_path == NETWORK_MATCH_SCENE:
		return "Joining Network Match"
	return "Preparing the Battlefield"


## Human-readable map/nation summary shown under the loading title.
func loading_subtitle_for_scene(scene_path: String) -> String:
	if scene_path == NETWORK_MATCH_SCENE:
		var server_name: String = DedicatedConnectionState.server_name.strip_edges()
		if not server_name.is_empty():
			return "%s · Synchronising with the server" % server_name
		return "Synchronising with the server"
	var size_label: String = MapSizePreset.get_label(MatchSetupState.get_map_size_id())
	var map_label: String = MatchSetupState.get_map_type_label()
	var seed_value: int = int(MatchSetupState.random_seed)
	var parts: Array[String] = [map_label, size_label]
	if seed_value > 0:
		parts.append("Seed %d" % seed_value)
	var player_nation: StringName = MatchSetupState.get_player_nation_id()
	var enemy_nation: StringName = MatchSetupState.get_enemy_nation_id()
	var player_def: NationDefinition = NationRegistry.get_nation_definition(player_nation)
	var enemy_def: NationDefinition = NationRegistry.get_nation_definition(enemy_nation)
	if player_def != null and enemy_def != null:
		return "%s  ·  %s vs %s" % [" · ".join(parts), player_def.display_name, enemy_def.display_name]
	return " · ".join(parts)


## Shared menu/restart transition: match scenes show the loading overlay and
## change scene after the overlay has painted; lightweight menu scenes swap
## synchronously as before.
func go_to_scene(scene_path: String, title: String = "", subtitle: String = "") -> Error:
	if scene_path.is_empty():
		return ERR_INVALID_PARAMETER
	if is_match_scene(scene_path):
		var resolved_title: String = title if not title.is_empty() else loading_title_for_scene(scene_path)
		var resolved_subtitle: String = subtitle if not subtitle.is_empty() else loading_subtitle_for_scene(scene_path)
		_run_scene_transition(scene_path, resolved_title, resolved_subtitle)
		return OK
	return get_tree().change_scene_to_file(scene_path)


## Reloads the current scene behind the loading overlay (rematch/restart).
func reload_current_scene(title: String = "Preparing the Battlefield", subtitle: String = "") -> Error:
	_ensure_ui()
	show_loading(title, subtitle, -1.0)
	_run_reload_transition()
	return OK


func _run_scene_transition(scene_path: String, title: String, subtitle: String) -> void:
	_ensure_ui()
	show_loading(title, subtitle, -1.0)
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var error: Error = get_tree().change_scene_to_file(scene_path)
	if error != OK:
		finish_loading()
		push_error("LoadingScreen: failed to open '%s' (error %d)." % [scene_path, error])


func _run_reload_transition() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		finish_loading()
		return
	var error: Error = tree.reload_current_scene()
	if error != OK:
		finish_loading()
		push_warning("LoadingScreen: reload_current_scene failed with error %d." % int(error))


func _ensure_ui() -> void:
	if _overlay == null:
		_build_ui()


func _build_ui() -> void:
	if _overlay != null:
		return
	_overlay = Control.new()
	_overlay.name = "LoadingOverlay"
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.visible = false
	_overlay.theme = WarsOfZurnaTheme.get_theme()
	add_child(_overlay)
	_backdrop = LoadingBackdrop.new()
	_backdrop.name = "Backdrop"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_backdrop)
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "LoadingCard"
	panel.custom_minimum_size = Vector2(720.0, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style: StyleBoxFlat = WarsOfZurnaTheme.panel_box(
		Color(0.047, 0.066, 0.092, 0.94), Color(0.792, 0.635, 0.353, 0.75), 12, 1, 18, 4.0
	)
	panel_style.content_margin_left = 34.0
	panel_style.content_margin_right = 34.0
	panel_style.content_margin_top = 26.0
	panel_style.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)
	var stack := VBoxContainer.new()
	stack.name = "LoadingStack"
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 10)
	panel.add_child(stack)
	var kicker := _make_label("LoadingKicker", 13, WarsOfZurnaTheme.BRASS_BRIGHT, &"kicker")
	kicker.text = "W A R S   O F   Z U R N A"
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(kicker)
	_title_label = _make_label("LoadingTitle", 34, WarsOfZurnaTheme.HERO_TITLE, &"hero")
	_title_label.text = "Preparing the Battlefield"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(_title_label)
	_subtitle_label = _make_label("LoadingSubtitle", 13, WarsOfZurnaTheme.MUTED, &"body")
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.visible = false
	stack.add_child(_subtitle_label)
	var spinner_center := CenterContainer.new()
	spinner_center.name = "SpinnerCenter"
	spinner_center.custom_minimum_size = Vector2(0.0, 98.0)
	spinner_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(spinner_center)
	_spinner = LoadingSpinner.new()
	_spinner.name = "LoadingSpinner"
	_spinner.custom_minimum_size = Vector2(88.0, 88.0)
	_spinner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spinner_center.add_child(_spinner)
	_status_label = _make_label("LoadingStatus", 17, WarsOfZurnaTheme.PARCHMENT, &"strong")
	_status_label.text = "Preparing the battlefield…"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(_status_label)
	var progress_center := CenterContainer.new()
	progress_center.name = "ProgressCenter"
	progress_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(progress_center)
	_progress_bar = LoadingProgressBar.new()
	_progress_bar.name = "LoadingProgress"
	_progress_bar.custom_minimum_size = Vector2(540.0, 14.0)
	_progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_center.add_child(_progress_bar)
	_tip_label = _make_label("LoadingTip", 12, WarsOfZurnaTheme.MUTED, &"body")
	_tip_label.text = "Tip: %s" % TIPS[0]
	_tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.custom_minimum_size = Vector2(0.0, 34.0)
	stack.add_child(_tip_label)
	var footer := _make_label("LoadingFooter", 10, WarsOfZurnaTheme.DIM, &"body")
	footer.name = "LoadingFooter"
	footer.text = "Skirmish  ·  Hero Action  ·  Territory Control"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(footer)


func _make_label(node_name: String, font_size: int, color: Color, role: StringName) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	WarsOfZurnaTheme.apply_scaled_font(label, font_size)
	label.add_theme_font_override("font", WarsOfZurnaTheme.font(role))
	label.add_theme_color_override("font_color", color)
	return label


## Slate gradient, warm heraldic halo, faint compass grid and edge banners.
class LoadingBackdrop extends Control:
	func _draw() -> void:
		var width: float = maxf(size.x, 1.0)
		var height: float = maxf(size.y, 1.0)
		var top := Color(0.070, 0.098, 0.135, 1.0)
		var bottom := Color(0.022, 0.034, 0.050, 1.0)
		var bands: int = 28
		for index: int in range(bands):
			var t: float = float(index) / float(bands - 1)
			draw_rect(
				Rect2(0.0, height * float(index) / float(bands), width, height / float(bands) + 1.0),
				top.lerp(bottom, t)
			)
		var center := Vector2(width * 0.5, height * 0.46)
		for index: int in range(10):
			var t: float = float(index) / 10.0
			draw_circle(center, width * 0.34 * (1.0 - t * 0.82), Color(0.86, 0.67, 0.34, 0.020))
		# Faint compass ring behind the loading card.
		var ring_radius: float = minf(width, height) * 0.44
		for ring_index: int in range(3):
			var radius: float = ring_radius * (1.0 - float(ring_index) * 0.13)
			draw_arc(center, radius, 0.0, TAU, 96, Color(0.792, 0.635, 0.353, 0.075), 1.0, true)
		for tick: int in range(16):
			var angle: float = TAU * float(tick) / 16.0
			var inner: Vector2 = center + Vector2(cos(angle), sin(angle)) * ring_radius * 0.90
			var outer: Vector2 = center + Vector2(cos(angle), sin(angle)) * ring_radius * 0.96
			draw_line(inner, outer, Color(0.792, 0.635, 0.353, 0.11), 1.0, true)
		# Edge banners.
		for side: int in range(2):
			var origin_x: float = 0.0 if side == 0 else width
			var direction: float = 1.0 if side == 0 else -1.0
			for stripe: int in range(3):
				var offset: float = float(stripe) * 54.0
				var points := PackedVector2Array([
					Vector2(origin_x + direction * (offset - 70.0), 0.0),
					Vector2(origin_x + direction * (offset - 10.0), 0.0),
					Vector2(origin_x + direction * (offset + 250.0), height),
					Vector2(origin_x + direction * (offset + 190.0), height),
				])
				draw_colored_polygon(points, Color(0.792, 0.635, 0.353, 0.028))
		# Soft bottom vignette.
		draw_rect(Rect2(0.0, height - 120.0, width, 120.0), Color(0.0, 0.0, 0.0, 0.16))


## Rotating brass compass/sun emblem.
class LoadingSpinner extends Control:
	var _phase: float = 0.0

	func set_phase(phase: float) -> void:
		_phase = phase
		queue_redraw()

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		var radius: float = minf(size.x, size.y) * 0.42
		var gold := Color(0.961, 0.855, 0.612, 1.0)
		var brass := Color(0.792, 0.635, 0.353, 0.85)
		var dim := Color(0.792, 0.635, 0.353, 0.24)
		draw_arc(center, radius, 0.0, TAU, 64, dim, 2.0, true)
		draw_arc(center, radius * 0.72, 0.0, TAU, 48, Color(0.792, 0.635, 0.353, 0.16), 1.0, true)
		# Rotating bright arc.
		var sweep: float = fmod(_phase * 1.9, TAU)
		draw_arc(center, radius, sweep, sweep + 1.85, 36, gold, 3.0, true)
		draw_arc(center, radius, sweep + PI, sweep + PI + 0.55, 14, brass, 2.0, true)
		# Counter-rotating tick marks.
		for tick: int in range(12):
			var angle: float = -_phase * 0.75 + TAU * float(tick) / 12.0
			var direction := Vector2(cos(angle), sin(angle))
			var inner: Vector2 = center + direction * radius * 0.80
			var outer: Vector2 = center + direction * radius * 0.93
			var tick_color: Color = gold if tick % 3 == 0 else brass
			draw_line(inner, outer, tick_color, 2.0 if tick % 3 == 0 else 1.0, true)
		# Central diamond with pulsing core.
		var pulse: float = 0.5 + 0.5 * sin(_phase * 2.6)
		var diamond: float = radius * 0.34
		var points := PackedVector2Array([
			center + Vector2(0.0, -diamond), center + Vector2(diamond * 0.72, 0.0),
			center + Vector2(0.0, diamond), center + Vector2(-diamond * 0.72, 0.0),
		])
		draw_colored_polygon(points, Color(0.12, 0.10, 0.06, 0.92))
		draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), gold, 2.0, true)
		draw_circle(center, radius * (0.10 + 0.05 * pulse), Color(1.0, 0.90, 0.60, 0.85))


## Rounded progress track with determinate gold fill or indeterminate sweep.
class LoadingProgressBar extends Control:
	var _progress_value: float = -1.0
	var _phase_value: float = 0.0

	func set_progress(progress_value: float, phase_value: float) -> void:
		_progress_value = progress_value
		_phase_value = phase_value
		queue_redraw()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		var radius: float = size.y * 0.5
		var track := StyleBoxFlat.new()
		track.bg_color = Color(0.028, 0.040, 0.058, 0.96)
		track.border_color = Color(0.792, 0.635, 0.353, 0.55)
		track.set_border_width_all(1)
		track.set_corner_radius_all(int(radius))
		draw_style_box(track, rect)
		var inner := rect.grow(-2.0)
		var clamped: float = clampf(_progress_value, 0.0, 1.0)
		if _progress_value >= 0.0:
			var fill_width: float = maxf(inner.size.x * clamped, inner.size.y)
			var fill_rect := Rect2(inner.position, Vector2(fill_width, inner.size.y))
			var fill := StyleBoxFlat.new()
			fill.bg_color = Color(0.94, 0.79, 0.46, 1.0)
			fill.set_corner_radius_all(int(maxf(inner.size.y * 0.5, 1.0)))
			draw_style_box(fill, fill_rect)
			draw_circle(
				Vector2(fill_rect.end.x - inner.size.y * 0.5, inner.position.y + inner.size.y * 0.5),
				inner.size.y * 0.28,
				Color(1.0, 0.96, 0.80, 0.9)
			)
		else:
			var sweep_width: float = maxf(inner.size.x * 0.26, 48.0)
			var travel: float = inner.size.x + sweep_width
			var offset: float = fmod(_phase_value * 190.0, travel)
			var x0: float = inner.position.x + offset - sweep_width
			var x1: float = minf(x0 + sweep_width, inner.end.x)
			var sx: float = maxf(x0, inner.position.x)
			if x1 > sx:
				var sweep_rect := Rect2(sx, inner.position.y, x1 - sx, inner.size.y)
				var sweep := StyleBoxFlat.new()
				sweep.bg_color = Color(0.96, 0.82, 0.48, 0.92)
				sweep.set_corner_radius_all(int(maxf(inner.size.y * 0.5, 1.0)))
				draw_style_box(sweep, sweep_rect)
