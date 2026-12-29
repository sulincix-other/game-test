class_name HudThemeRuntime
extends RefCounted
## Runtime skinning for skirmish HUD nodes whose styles are authored in scene
## resources or helper widgets outside the shared theme: resource badges, idle
## worker button, queue strips, result panel, toast/hint panels, territory
## toggle and the decorative inner-gold overlay. Presentation only; never
## touches gameplay state or layout metrics.

const T = preload("res://scripts/presentation/skirmish/hud_theme_tokens.gd")
const TOAST_OK_BG: Color = Color(0.118, 0.145, 0.102, 0.96)
const TOAST_ERROR_BG: Color = Color(0.216, 0.094, 0.078, 0.96)
const TOAST_ERROR_BORDER: Color = Color(0.941, 0.447, 0.376, 0.94)
const TOAST_ERROR_TEXT: Color = Color(1.0, 0.843, 0.792, 1.0)


## One-call setup invoked from HUD _ready after the widget layer exists.
static func apply_skirmish_hud(host: Variant) -> void:
	if host == null:
		return
	_decorate_hud_panels(host)
	_restyle_idle_button(host)
	_restyle_top_controls(host)
	_restyle_feedback(host)
	_restyle_queue_strips(host)
	_restyle_result_overlay(host)
	_restyle_territory_panel(host)
	_hook_lazy_overlays(host)


## The onboarding hint pill is created lazily by its helper after HUD _ready;
## restyle it on insertion so it joins the wood/leather frame language.
static func _hook_lazy_overlays(host: Variant) -> void:
	var root: Control = host._root as Control
	if root == null or root.has_meta(&"hud_theme_lazy_hooked"):
		return
	root.set_meta(&"hud_theme_lazy_hooked", true)
	root.child_entered_tree.connect(_on_root_child_entered)
	var existing: Node = root.get_node_or_null(^"OnboardingHintPill")
	if existing is PanelContainer:
		_restyle_onboarding_pill(existing as PanelContainer)


static func _on_root_child_entered(node: Node) -> void:
	if node is PanelContainer and node.name == &"OnboardingHintPill":
		_restyle_onboarding_pill(node as PanelContainer)


static func _restyle_onboarding_pill(pill: PanelContainer) -> void:
	if pill == null or pill.has_meta(&"hud_theme_pill"):
		return
	pill.set_meta(&"hud_theme_pill", true)
	pill.add_theme_stylebox_override("panel", T.framed_panel_box(T.WOOD_PANEL, 10, 10, 3.0))
	HudThemeFrameOverlay.attach(pill, Color(T.GOLD_SOFT.r, T.GOLD_SOFT.g, T.GOLD_SOFT.b, 0.58), 7, true)
	for label_spec: Array in [
		["HintKicker", T.TEXT_GOLD], ["HintText", T.TEXT_MAIN],
		["HintInteraction", T.TEXT_MUTED], ["HintCounter", T.TEXT_GOLD],
	]:
		var label: Label = pill.find_child(str(label_spec[0]), true, false) as Label
		if label != null:
			label.add_theme_color_override("font_color", label_spec[1] as Color)
	for raw: Node in pill.find_children("*", "BaseButton", true, false):
		if raw is BaseButton:
			HudThemeMotion.attach(raw as BaseButton)


## Adds the inner gold hairline + corner ticks over bronze-framed HUD cards.
static func _decorate_hud_panels(host: Variant) -> void:
	var root: Control = host._root as Control
	if root == null or root.get_node_or_null(^"HudDecor") != null:
		return
	var cards: Array[Control] = []
	for candidate: Variant in [
		host._match_strip, host._chat_box, host._resource_column, host._resource_tooltip,
		host._territory_panel, host._order_queue_strip, host._production_queue_strip,
	]:
		if candidate is Control and candidate != null:
			cards.append(candidate as Control)
	var decor := SkirmishHudDecor.new()
	decor.name = "HudDecor"
	root.add_child(decor)
	decor.configure(cards, host as CanvasLayer)


static func _restyle_idle_button(host: Variant) -> void:
	var button: Button = host._idle_workers_button as Button
	if button == null:
		return
	var normal: StyleBoxFlat = T.rim_box(T.LEATHER, T.GOLD_RIM, 8, 1, 2)
	_set_button_margins(normal, 14.0, 4.0)
	var hover: StyleBoxFlat = T.rim_box(T.LEATHER_TILE_HOVER, T.BRASS_BRIGHT, 8, 1, 2)
	_set_button_margins(hover, 14.0, 4.0)
	var pressed: StyleBoxFlat = T.rim_box(T.LEATHER_TILE_PRESSED, T.BRASS_BRIGHT, 8, 1, 1)
	_set_button_margins(pressed, 14.0, 4.0)
	var disabled: StyleBoxFlat = T.rim_box(Color(0.118, 0.094, 0.075, 0.94), Color(T.BRONZE_MID.r, T.BRONZE_MID.g, T.BRONZE_MID.b, 0.55), 8, 1, 1)
	_set_button_margins(disabled, 14.0, 4.0)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_color_override("font_color", T.TEXT_MAIN)
	button.add_theme_color_override("font_hover_color", T.BRASS_BRIGHT)
	button.add_theme_color_override("font_pressed_color", T.TEXT_GOLD)
	button.add_theme_color_override("font_disabled_color", T.TEXT_DISABLED)
	HudThemeFrameOverlay.attach(button, Color(T.GOLD_SOFT.r, T.GOLD_SOFT.g, T.GOLD_SOFT.b, 0.58), 6, false)
	HudThemeMotion.attach(button, HudThemeMotion.HOVER_SCALE, HudThemeMotion.PRESSED_SCALE)


static func _restyle_top_controls(host: Variant) -> void:
	for raw: Variant in [host._menu_button, host._chat_send_button, host._chat_log_button]:
		if raw is BaseButton:
			HudThemeMotion.attach(raw as BaseButton)


static func _restyle_feedback(host: Variant) -> void:
	var toast: PanelContainer = host._feedback_toast as PanelContainer
	if toast != null:
		var ok_style: StyleBoxFlat = _toast_box(TOAST_OK_BG, Color(T.MOSS_BORDER.r, T.MOSS_BORDER.g, T.MOSS_BORDER.b, 0.88))
		toast.add_theme_stylebox_override("panel", ok_style)
		host._toast_normal_style = ok_style
		HudThemeFrameOverlay.attach(toast, Color(T.GOLD_SOFT.r, T.GOLD_SOFT.g, T.GOLD_SOFT.b, 0.50), 5, false)
	var error_style: StyleBoxFlat = _toast_box(TOAST_ERROR_BG, TOAST_ERROR_BORDER)
	host._toast_error_style = error_style
	var under_attack: PanelContainer = host._under_attack_toast as PanelContainer
	if under_attack != null:
		under_attack.add_theme_stylebox_override("panel", error_style)
		HudThemeFrameOverlay.attach(under_attack, Color(TOAST_ERROR_BORDER.r, TOAST_ERROR_BORDER.g, TOAST_ERROR_BORDER.b, 0.55), 5, false)
	var hint: PanelContainer = host._hud_hidden_hint as PanelContainer
	if hint != null:
		var hint_style: StyleBoxFlat = T.framed_panel_box(T.WOOD_PANEL_DEEP, 15, 8, 2.0)
		hint.add_theme_stylebox_override("panel", hint_style)
		HudThemeFrameOverlay.attach(hint, Color(T.GOLD_SOFT.r, T.GOLD_SOFT.g, T.GOLD_SOFT.b, 0.60), 12, false)


static func _toast_box(bg: Color, border: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = T.framed_panel_box(bg, 6, 8, 2.5, 2, T.BRONZE_OUTER)
	style.border_color = border
	return style


static func _restyle_queue_strips(host: Variant) -> void:
	var order_strip: PanelContainer = host._order_queue_strip as PanelContainer
	if order_strip != null:
		_restyle_strip(order_strip, 5.0, 5.0, 5, false)
	var production_strip: PanelContainer = host._production_queue_strip as PanelContainer
	if production_strip != null:
		_restyle_strip(production_strip, 4.0, 4.0, 6, true)


static func _restyle_strip(strip: PanelContainer, margin_top: float, margin_bottom: float, radius: int, production: bool) -> void:
	var panel: StyleBoxFlat = T.framed_panel_box(T.WOOD_PANEL_DEEP, radius, 8, 2.0)
	panel.content_margin_left = 10.0
	panel.content_margin_right = 10.0
	panel.content_margin_top = margin_top
	panel.content_margin_bottom = margin_bottom
	strip.add_theme_stylebox_override("panel", panel)
	_refresh_strip_buttons(strip, production)
	if not strip.has_meta(&"hud_strip_theme_hooked"):
		strip.set_meta(&"hud_strip_theme_hooked", true)
		strip.child_entered_tree.connect(_on_strip_child_entered.bind(strip, production))
		strip.visibility_changed.connect(_on_strip_visibility_changed.bind(strip, production))


static func _on_strip_child_entered(_node: Node, strip: PanelContainer, production: bool) -> void:
	if strip.is_inside_tree():
		strip.get_tree().process_frame.connect(_refresh_strip_buttons.bind(strip, production), CONNECT_ONE_SHOT)


static func _on_strip_visibility_changed(strip: PanelContainer, production: bool) -> void:
	if strip.visible:
		_refresh_strip_buttons(strip, production)


static func _refresh_strip_buttons(strip: PanelContainer, production: bool) -> void:
	if strip == null or not is_instance_valid(strip):
		return
	var buttons: Array[BaseButton] = []
	_collect_buttons(strip, buttons)
	for raw: BaseButton in buttons:
		if production:
			_style_production_button(raw)
		else:
			HudThemeMotion.attach(raw)


static func _collect_buttons(node: Node, out: Array[BaseButton]) -> void:
	for child: Node in node.get_children():
		if child is BaseButton:
			out.append(child as BaseButton)
		_collect_buttons(child, out)


static func _style_production_button(button: BaseButton) -> void:
	var btn: Button = button as Button
	if btn != null:
		var active: bool = bool(btn.get_meta(&"chip_active", false))
		var is_clear: bool = btn.name == &"QueueClearButton"
		var normal_bg: Color = T.LEATHER_TILE_SELECTED if active else T.LEATHER_CHIP
		var normal_border: Color = T.BRASS_BRIGHT if active else Color(T.BRASS_RIM.r, T.BRASS_RIM.g, T.BRASS_RIM.b, 0.72)
		var hover_bg: Color = T.DANGER_BG if is_clear else T.LEATHER_TILE_HOVER
		var hover_border: Color = T.DANGER_BORDER if is_clear else T.BRASS_BRIGHT
		var normal: StyleBoxFlat = T.chip_box(normal_bg, normal_border, 5, 7.0, 2.0, 1)
		var hover: StyleBoxFlat = T.chip_box(hover_bg, hover_border, 5, 7.0, 2.0, 1)
		var disabled: StyleBoxFlat = T.chip_box(T.LEATHER_CHIP_DISABLED, Color(T.BRONZE_MID.r, T.BRONZE_MID.g, T.BRONZE_MID.b, 0.45), 5, 7.0, 2.0, 1)
		btn.add_theme_stylebox_override("normal", normal)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_stylebox_override("pressed", hover)
		btn.add_theme_stylebox_override("disabled", disabled)
		btn.add_theme_color_override("font_color", T.TEXT_GOLD if active else T.TEXT_MAIN)
		btn.add_theme_color_override("font_hover_color", T.BRASS_BRIGHT)
		btn.add_theme_color_override("font_pressed_color", T.BRASS_BRIGHT)
		btn.add_theme_color_override("font_disabled_color", T.TEXT_DISABLED)
	HudThemeMotion.attach(button)


static func _restyle_result_overlay(host: Variant) -> void:
	var root: Control = host._root as Control
	if root == null:
		return
	var panel: PanelContainer = root.get_node_or_null(^"ResultOverlay/ResultCenter/ResultPanel") as PanelContainer
	if panel != null:
		panel.add_theme_stylebox_override("panel", T.framed_panel_box(T.WOOD_PANEL, 8, 14, 4.0))
		HudThemeFrameOverlay.attach(panel, Color(T.GOLD_SOFT.r, T.GOLD_SOFT.g, T.GOLD_SOFT.b, 0.58), 6, true)
	var backdrop: ColorRect = root.get_node_or_null(^"ResultOverlay/ResultBackdrop") as ColorRect
	if backdrop != null:
		backdrop.color = Color(0.035, 0.022, 0.014, 0.78)
	var details: Node = host._result_details as Node
	if details != null:
		var stats: PanelContainer = details.get_node_or_null(^"StatsPanel") as PanelContainer
		if stats != null:
			var stats_style: StyleBoxFlat = T.rim_box(T.WOOD_PANEL_DEEP, Color(T.BRASS_RIM.r, T.BRASS_RIM.g, T.BRASS_RIM.b, 0.55), 6, 1, 1)
			stats_style.content_margin_left = 12.0
			stats_style.content_margin_right = 12.0
			stats_style.content_margin_top = 8.0
			stats_style.content_margin_bottom = 8.0
			stats.add_theme_stylebox_override("panel", stats_style)
		for raw: Node in details.find_children("*", "Button", true, false):
			if raw is BaseButton:
				HudThemeMotion.attach(raw as BaseButton)


static func _restyle_territory_panel(host: Variant) -> void:
	var territory: Node = host._territory_panel as Node
	if territory == null:
		return
	var toggle: Button = territory.find_child("TerritoryToggle", true, false) as Button
	if toggle != null:
		var normal: StyleBoxFlat = T.chip_box(T.LEATHER_CHIP, T.GOLD_RIM, 4, 2.0, 0.0, 1)
		var hover: StyleBoxFlat = T.chip_box(T.LEATHER_CHIP_HOVER, T.BRASS_BRIGHT, 4, 2.0, 0.0, 1)
		toggle.add_theme_stylebox_override("normal", normal)
		toggle.add_theme_stylebox_override("hover", hover)
		toggle.add_theme_stylebox_override("pressed", hover)
		toggle.add_theme_color_override("font_color", T.TEXT_GOLD)
		toggle.add_theme_color_override("font_hover_color", T.BRASS_BRIGHT)
		HudThemeMotion.attach(toggle)


static func _set_button_margins(style: StyleBoxFlat, margin_h: float, margin_v: float) -> void:
	style.content_margin_left = margin_h
	style.content_margin_right = margin_h
	style.content_margin_top = margin_v
	style.content_margin_bottom = margin_v
