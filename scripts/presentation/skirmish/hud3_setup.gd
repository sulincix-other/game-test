extends RefCounted
## HUD initialization helpers: one-shot ready wiring, world configuration,
## 3D thumbnail preloading and error-toast style derivation.
## Presentation only; mutates host HUD nodes and state via _host.

const OBJECTIVE_TEXT: String = "Destroy the enemy Town Center (red)"

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func ready() -> void:
	_host._root.theme = WarsOfZurnaTheme.get_theme()
	WarsOfZurnaTheme.bind_text_size_refresh(_host._root)
	_host._toast_normal_style = _host._feedback_toast.get_theme_stylebox("panel")
	_host._toast_error_style = make_toast_style()
	_host._feedback_toast.visible = false
	_host._result_overlay.visible = false
	_host._result_details.rematch_requested.connect(_host._on_result_rematch_pressed)
	_host._result_details.return_to_menu_requested.connect(_host._on_result_menu_pressed)
	_host._result_details.visible = false
	_host._hud_hidden_hint.visible = false
	_host._territory_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_host._territory_panel.expanded_changed.connect(_host._on_territory_expanded_changed)
	_host._territory_panel.layout_changed.connect(_host._apply_territory_panel_layout)
	_host._territory_panel.configure(_host._world as Node3D, _host._local_player_id)
	_host._setup_resource_column()
	_host._setup_top_bar()
	_host._setup_command_layer_widgets()
	HudThemeRuntime.apply_skirmish_hud(_host)
	_host._building_thumbnails = IconThumbnailCache.new()
	_host._building_thumbnails.name = "IconThumbnails"
	_host.add_child(_host._building_thumbnails)
	_host._command_menu.set_thumbnail_cache(_host._building_thumbnails)
	_host._command_menu.tile_pressed.connect(_host._on_menu_tile_pressed)
	_host._command_menu.tile_inspected.connect(_host._on_menu_tile_inspected)
	_host._command_menu.header_inspected.connect(_host._on_menu_header_inspected)
	_host._command_menu.tab_selected.connect(_host._on_menu_tab_selected)
	_host._command_menu.focus_pressed.connect(_host._on_focus_button_pressed)
	_host._minimap.resized.connect(_host._apply_bottom_band_layout)
	_host._root.resized.connect(_host._apply_bottom_band_layout)
	_host._objective_label.text = OBJECTIVE_TEXT
	_host._apply_resource_view()
	_host._apply_population_view()
	_host._apply_feedback_view()
	_host._apply_result_view()
	_host._visibility().capture_hero_mode_state_if_needed()
	_host._apply_hud_visibility_view()
	_host.call_deferred(&"_apply_bottom_band_layout")
	_host._on_menu_dirty()
	_host.refresh_resource_insights()
	if _host._world != null:
		preload_building_thumbnails()
		_host._maybe_start_onboarding_hints()


func configure(world: Node3D) -> void:
	_host._world = world
	_host._resource_insights.set_world(world)
	if _host.is_node_ready():
		_host._territory_panel.configure(_host._world, _host._local_player_id)
		_host._apply_bottom_band_layout()
		_host._on_menu_dirty()
		_host.refresh_resource_insights()
		preload_building_thumbnails()
		_host._maybe_start_onboarding_hints()


func preload_building_thumbnails() -> void:
	if _host._building_thumbnails == null or not _host._building_thumbnails.is_available():
		return
	# Dynamic icon sprites only: adopt shared sprites that startup prewarm has
	# already rendered and prioritize buildable buildings in any in-flight
	# prewarm queue. Captures owned by the prewarm cache are never duplicated;
	# if no prewarm is active this cache renders the keys itself in the
	# background. Tiles keep their 2D vector glyph fallback until sprites ready.
	var priority_ids: Array[StringName] = []
	for building_id: StringName in _host._resolve_buildable_ids():
		if not priority_ids.has(building_id):
			priority_ids.append(building_id)
	if not priority_ids.is_empty():
		IconThumbnailCache.prioritize_shared_keys(&"icon", priority_ids)
	for icon_key: StringName in IconThumbnailCache.collect_icon_keys():
		if _host._building_thumbnails.has_texture(icon_key):
			continue
		var definition: Variant = IconThumbnailCache.definition_for_key(icon_key)
		if not IconThumbnailCache.has_3d_source(icon_key, definition):
			continue
		_host._building_thumbnails.preload_building(icon_key, definition)
	for building_id: StringName in _host._resolve_buildable_ids():
		if _host._building_thumbnails.has_texture(building_id):
			continue
		var definition: Variant = _host._lookup_definition(&"get_building_definition", building_id)
		_host._building_thumbnails.preload_building(building_id, definition)
	if not priority_ids.is_empty() and _host._building_thumbnails.has_method(&"prioritize_keys"):
		_host._building_thumbnails.prioritize_keys(priority_ids)


func make_toast_style() -> StyleBox:
	var style: StyleBoxFlat = (_host._toast_normal_style as StyleBoxFlat).duplicate() as StyleBoxFlat
	if style != null:
		style.bg_color = Color(0.216, 0.094, 0.078, 0.96)
		style.border_color = Color(0.941, 0.447, 0.376, 0.94)
	return style if style != null else _host._toast_normal_style
