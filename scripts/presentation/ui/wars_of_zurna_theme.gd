class_name WarsOfZurnaTheme
extends RefCounted
## Shared medieval-fantasy UI theme for Wars of Zurna menus, overlays and HUD.
##
## All typography is derived from [ThemeDB.fallback_font] through
## [FontVariation] (embolden + tracking), so the project ships no external
## font files and needs no extra licence entry. The [Theme] is built once in
## code and cached: every screen root assigns [method get_theme], which lets
## unstyled controls inherit the same brass-on-slate language while existing
## scene overrides keep working.
##
## Type variations ([code]HeroTitleLabel[/code], [code]ScreenTitleLabel[/code],
## [code]KickerLabel[/code], [code]PrimaryButton[/code], [code]GhostButton[/code],
## [code]ToggleButton[/code], [code]TabButton[/code], [code]CardPanel[/code])
## are registered in the theme and opt in via [code]theme_type_variation[/code].

# --- Palette -------------------------------------------------------------------

const BG_DEEP: Color = Color(0.027, 0.043, 0.067, 1.0)
const BG_NAVY: Color = Color(0.047, 0.071, 0.102, 1.0)
const PANEL: Color = Color(0.063, 0.082, 0.110, 0.96)
const PANEL_RAISED: Color = Color(0.086, 0.114, 0.149, 0.98)
const CARD: Color = Color(0.070, 0.094, 0.127, 0.96)
const INSET: Color = Color(0.039, 0.055, 0.078, 0.92)
const INPUT_BG: Color = Color(0.045, 0.062, 0.086, 1.0)

const BRASS: Color = Color(0.792, 0.635, 0.353, 1.0)
const BRASS_BRIGHT: Color = Color(0.961, 0.855, 0.612, 1.0)
const GOLD: Color = Color(0.858, 0.714, 0.42, 1.0)
const GOLD_HOVER: Color = Color(0.945, 0.812, 0.518, 1.0)
const GOLD_PRESSED: Color = Color(0.733, 0.596, 0.337, 1.0)
const GOLD_TITLE: Color = Color(0.957, 0.867, 0.635, 1.0)
const HERO_TITLE: Color = Color(0.965, 0.890, 0.678, 1.0)

const MOSS: Color = Color(0.255, 0.415, 0.275, 1.0)
const MOSS_HOVER: Color = Color(0.315, 0.495, 0.320, 1.0)
const MOSS_BORDER: Color = Color(0.660, 0.850, 0.580, 0.90)
const CRIMSON: Color = Color(0.780, 0.320, 0.270, 1.0)
const CRIMSON_DEEP: Color = Color(0.280, 0.110, 0.100, 1.0)

const PARCHMENT: Color = Color(0.945, 0.925, 0.875, 1.0)
const CREAM: Color = Color(0.900, 0.880, 0.820, 1.0)
const MUTED: Color = Color(0.690, 0.740, 0.800, 1.0)
const DIM: Color = Color(0.560, 0.620, 0.690, 1.0)
const INK: Color = Color(0.071, 0.055, 0.024, 1.0)
const ERROR: Color = Color(1.0, 0.655, 0.596, 1.0)
const OK: Color = Color(0.720, 0.860, 0.620, 1.0)

const TEAM_BLUE: Color = Color(0.294, 0.565, 0.902, 1.0)
const TEAM_RED: Color = Color(0.780, 0.240, 0.200, 1.0)
const ALLY_TEAL: Color = Color(0.451, 0.847, 0.722, 1.0)

const FOCUS: Color = Color(0.980, 0.880, 0.620, 0.950)
const SHADOW: Color = Color(0.0, 0.0, 0.0, 0.450)

# --- Fonts ---------------------------------------------------------------------

## Embolden strength, glyph tracking and word tracking per typographic role.
const FONT_ROLES: Dictionary = {
	&"body": {"embolden": 0.14, "glyph": 0, "space": 0},
	&"strong": {"embolden": 0.38, "glyph": 0, "space": 0},
	&"button": {"embolden": 0.36, "glyph": 1, "space": 0},
	&"heading": {"embolden": 0.50, "glyph": 0, "space": 0},
	&"display": {"embolden": 0.78, "glyph": 1, "space": 0},
	&"hero": {"embolden": 0.92, "glyph": 4, "space": 1},
	&"kicker": {"embolden": 0.58, "glyph": 2, "space": 0},
}

static var _cached_theme: Theme = null
static var _cached_fonts: Dictionary = {}
static var _cached_text_size: int = -1


## Current text-size multiplier from GameSettings (0.9 small, 1.0 normal,
## 1.15 large). Global UI scale is applied separately by content_scale_factor.
static func get_text_scale() -> float:
	return GameSettings.get_text_size_scale()


## Scales a base font size (design value at normal text size) by the active
## text-size multiplier, with a readable floor of 8 px.
static func scale_font_size(base: int) -> int:
	return maxi(8, roundi(float(base) * get_text_scale()))


## Scales a base pixel dimension (heights, paddings, chips) by the active
## text-size multiplier so large text never clips fixed-height rows.
static func scale_size(base: float) -> float:
	return roundf(base * get_text_scale())


## Shared, lazily built theme for every menu, overlay and HUD root. The theme
## object is updated in place and emits changed when text_size changes, so
## every Control already using it refreshes live without re-assignment.
static func get_theme() -> Theme:
	var current_text_size: int = int(GameSettings.get_value(&"text_size"))
	if _cached_theme == null:
		_cached_theme = Theme.new()
		_cached_text_size = current_text_size
		_populate_theme(_cached_theme)
	elif current_text_size != _cached_text_size:
		_cached_text_size = current_text_size
		_populate_theme(_cached_theme)
		_cached_theme.emit_changed()
	return _cached_theme


## Cached [FontVariation] for a typographic role (see [constant FONT_ROLES]).
static func font(role: StringName) -> Font:
	if _cached_fonts.has(role):
		return _cached_fonts[role] as Font
	var spec: Dictionary = FONT_ROLES.get(role, FONT_ROLES[&"body"]) as Dictionary
	var variation := FontVariation.new()
	variation.base_font = ThemeDB.fallback_font
	variation.variation_embolden = float(spec["embolden"])
	variation.spacing_glyph = int(spec["glyph"])
	variation.spacing_space = int(spec["space"])
	_cached_fonts[role] = variation
	return variation


# --- StyleBox factories --------------------------------------------------------

## Flat panel box with optional brass border, rounded corners and drop shadow.
static func panel_box(
	bg: Color, border: Color, radius: int = 12, border_width: int = 1,
	shadow_size: int = 0, shadow_y: float = 0.0
) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.anti_aliasing = true
	if shadow_size > 0:
		box.shadow_color = SHADOW
		box.shadow_size = shadow_size
		box.shadow_offset = Vector2(0.0, shadow_y)
	return box


## Button box with padded content and a thicker bottom border ("bevel").
static func button_box(
	bg: Color, border: Color, radius: int = 8, margin_h: float = 18.0,
	margin_v: float = 8.0, bottom_bevel: int = 2, shadow_size: int = 0
) -> StyleBoxFlat:
	var box := panel_box(bg, border, radius, 1, shadow_size, 2.0 if shadow_size > 0 else 0.0)
	box.border_width_bottom = maxi(bottom_bevel, 1)
	box.content_margin_left = margin_h
	box.content_margin_right = margin_h
	box.content_margin_top = margin_v
	box.content_margin_bottom = margin_v
	return box


## Transparent focus ring drawn outside the control bounds with a soft glow so
## focused controls stay visible next to filled primary buttons.
static func outline_box(
	color: Color, radius: int = 8, width: int = 2, expand: float = 2.0,
	fill: Color = Color.TRANSPARENT, glow: float = 5.0
) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = fill.a > 0.0
	box.bg_color = fill
	box.border_color = color
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	if expand > 0.0:
		box.set_expand_margin_all(expand)
	if glow > 0.0:
		box.shadow_color = Color(color.r, color.g, color.b, 0.45)
		box.shadow_size = int(round(glow))
	return box


## Strong 3 px focus ring + glow + translucent fill used for every button role.
static func focus_styles() -> StyleBoxFlat:
	return outline_box(FOCUS, 10, 3, 3.5, Color(FOCUS.r, FOCUS.g, FOCUS.b, 0.18), 6.0)


## Shared style table for gold primary actions (Done, Resume, Connect, Start).
static func primary_styles() -> Dictionary:
	return {
		"normal": button_box(GOLD, Color(0.99, 0.92, 0.74, 0.95), 8, 18.0, 9.0, 2, 6),
		"hover": button_box(GOLD_HOVER, Color(1.0, 0.96, 0.84, 1.0), 8, 18.0, 9.0, 2, 10),
		"pressed": button_box(GOLD_PRESSED, Color(0.98, 0.90, 0.70, 0.95), 8, 18.0, 9.0, 1, 2),
		"disabled": button_box(Color(0.20, 0.19, 0.16, 0.94), Color(0.64, 0.60, 0.50, 0.60), 8, 18.0, 9.0, 1, 0),
		"focus": outline_box(FOCUS, 10, 3, 3.5, Color(FOCUS.r, FOCUS.g, FOCUS.b, 0.22), 7.0),
	}


static func primary_colors() -> Dictionary:
	return {
		"font_color": INK,
		"font_hover_color": Color(0.06, 0.05, 0.02, 1.0),
		"font_pressed_color": Color(0.08, 0.065, 0.03, 1.0),
		"font_focus_color": Color(0.07, 0.055, 0.02, 1.0),
		"font_disabled_color": Color(0.86, 0.85, 0.80, 0.96),
	}


## Shared style table for slate secondary actions (Back, Settings, Refresh).
static func ghost_styles() -> Dictionary:
	return {
		"normal": button_box(PANEL_RAISED, Color(BRASS.r, BRASS.g, BRASS.b, 0.50), 8, 18.0, 8.0, 2, 4),
		"hover": button_box(Color(0.13, 0.17, 0.22, 1.0), Color(BRASS_BRIGHT.r, BRASS_BRIGHT.g, BRASS_BRIGHT.b, 0.90), 8, 18.0, 8.0, 2, 8),
		"pressed": button_box(Color(0.055, 0.075, 0.10, 1.0), Color(GOLD.r, GOLD.g, GOLD.b, 0.90), 8, 18.0, 8.0, 1, 0),
		"disabled": button_box(Color(0.11, 0.14, 0.18, 0.94), Color(0.56, 0.60, 0.66, 0.55), 8, 18.0, 8.0, 1, 0),
		"focus": focus_styles(),
	}


static func ghost_colors() -> Dictionary:
	return {
		"font_color": CREAM,
		"font_hover_color": BRASS_BRIGHT,
		"font_pressed_color": GOLD,
		"font_focus_color": BRASS_BRIGHT,
		"font_disabled_color": Color(0.76, 0.80, 0.84, 0.95),
	}


## Style table for binary rule toggles ("On" moss / "Off" slate).
static func toggle_styles() -> Dictionary:
	return {
		"normal": button_box(Color(0.086, 0.112, 0.15, 1.0), Color(BRASS.r, BRASS.g, BRASS.b, 0.40), 7, 14.0, 5.0, 1, 0),
		"hover": button_box(Color(0.13, 0.17, 0.22, 1.0), Color(0.94, 0.80, 0.52, 0.90), 7, 14.0, 5.0, 2, 4),
		"pressed": button_box(MOSS, MOSS_BORDER, 7, 14.0, 5.0, 2, 4),
		"hover_pressed": button_box(MOSS_HOVER, Color(0.80, 0.94, 0.70, 1.0), 7, 14.0, 5.0, 2, 6),
		"disabled": button_box(Color(0.11, 0.14, 0.18, 0.94), Color(0.56, 0.60, 0.66, 0.55), 7, 14.0, 5.0, 1, 0),
		"focus": focus_styles(),
	}


static func toggle_colors() -> Dictionary:
	return {
		"font_color": Color(0.82, 0.85, 0.88, 0.95),
		"font_hover_color": Color(0.97, 0.94, 0.86, 1.0),
		"font_pressed_color": Color(0.96, 0.98, 0.90, 1.0),
		"font_hover_pressed_color": Color(1.0, 1.0, 0.94, 1.0),
		"font_focus_color": Color(0.94, 0.94, 0.88, 1.0),
		"font_disabled_color": Color(0.76, 0.80, 0.84, 0.95),
	}


## Style table for tab / segmented selectors (active tab uses "pressed").
static func tab_styles() -> Dictionary:
	return {
		"normal": button_box(Color(0.086, 0.112, 0.15, 1.0), Color(BRASS.r, BRASS.g, BRASS.b, 0.36), 7, 18.0, 7.0, 1, 0),
		"hover": button_box(Color(0.125, 0.16, 0.21, 1.0), Color(0.94, 0.80, 0.52, 0.85), 7, 18.0, 7.0, 2, 4),
		"pressed": button_box(Color(0.23, 0.195, 0.12, 1.0), Color(0.98, 0.87, 0.58, 0.95), 7, 18.0, 7.0, 2, 4),
		"hover_pressed": button_box(Color(0.27, 0.23, 0.14, 1.0), BRASS_BRIGHT, 7, 18.0, 7.0, 2, 6),
		"disabled": button_box(Color(0.11, 0.14, 0.18, 0.94), Color(0.56, 0.60, 0.66, 0.55), 7, 18.0, 7.0, 1, 0),
		"focus": focus_styles(),
	}


static func tab_colors() -> Dictionary:
	return {
		"font_color": Color(0.78, 0.82, 0.86, 0.96),
		"font_hover_color": BRASS_BRIGHT,
		"font_pressed_color": BRASS_BRIGHT,
		"font_hover_pressed_color": Color(1.0, 0.95, 0.82, 1.0),
		"font_focus_color": BRASS_BRIGHT,
		"font_disabled_color": Color(0.76, 0.80, 0.84, 0.95),
	}


# --- Theme assembly ------------------------------------------------------------

static func _populate_theme(theme: Theme) -> void:
	theme.default_font = font(&"body")
	theme.default_font_size = scale_font_size(15)
	_build_label_base(theme)
	_build_button_base(theme)
	_build_panels(theme)
	_build_inputs(theme)
	_build_misc(theme)
	_build_label_variations(theme)
	_build_button_variations(theme)
	_build_panel_variations(theme)


static func _build_theme() -> Theme:
	var theme := Theme.new()
	_populate_theme(theme)
	return theme


static func _build_label_base(theme: Theme) -> void:
	theme.set_font(&"font", &"Label", font(&"body"))
	theme.set_font_size(&"font_size", &"Label", scale_font_size(15))
	theme.set_color(&"font_color", &"Label", PARCHMENT)
	theme.set_constant(&"line_spacing", &"Label", 0)


static func _build_button_base(theme: Theme) -> void:
	theme.set_font(&"font", &"Button", font(&"button"))
	theme.set_font_size(&"font_size", &"Button", scale_font_size(16))
	var colors: Dictionary = ghost_colors()
	for key: Variant in colors.keys():
		theme.set_color(StringName(str(key)), &"Button", colors[key] as Color)
	var styles: Dictionary = ghost_styles()
	for key: Variant in styles.keys():
		theme.set_stylebox(StringName(str(key)), &"Button", styles[key] as StyleBox)
	theme.set_color(&"font_hover_color", &"Button", BRASS_BRIGHT)
	theme.set_color(&"font_pressed_color", &"Button", GOLD)
	theme.set_color(&"font_focus_color", &"Button", PARCHMENT)


static func _build_panels(theme: Theme) -> void:
	var frame := panel_box(PANEL, Color(BRASS.r, BRASS.g, BRASS.b, 0.50), 12, 1, 18, 6.0)
	theme.set_stylebox(&"panel", &"PanelContainer", frame)
	theme.set_stylebox(&"panel", &"Panel", frame)
	theme.set_stylebox(&"panel", &"PopupPanel", panel_box(PANEL, BRASS, 10, 1, 16, 5.0))
	var tooltip_style: StyleBoxFlat = panel_box(Color(0.035, 0.050, 0.070, 0.98), Color(BRASS.r, BRASS.g, BRASS.b, 0.70), 6)
	tooltip_style.set_content_margin_all(8.0)
	theme.set_stylebox(&"panel", &"TooltipPanel", tooltip_style)
	theme.set_font(&"font", &"TooltipLabel", font(&"body"))
	theme.set_font_size(&"font_size", &"TooltipLabel", scale_font_size(13))
	theme.set_color(&"font_color", &"TooltipLabel", PARCHMENT)


static func _build_inputs(theme: Theme) -> void:
	theme.set_font(&"font", &"LineEdit", font(&"strong"))
	theme.set_font_size(&"font_size", &"LineEdit", scale_font_size(16))
	theme.set_color(&"font_color", &"LineEdit", PARCHMENT)
	theme.set_color(&"font_placeholder_color", &"LineEdit", Color(DIM.r, DIM.g, DIM.b, 0.85))
	theme.set_color(&"font_selected_color", &"LineEdit", INK)
	theme.set_color(&"font_uneditable_color", &"LineEdit", Color(DIM.r, DIM.g, DIM.b, 0.80))
	theme.set_color(&"caret_color", &"LineEdit", BRASS_BRIGHT)
	theme.set_color(&"selection_color", &"LineEdit", Color(BRASS.r, BRASS.g, BRASS.b, 0.40))
	var normal := panel_box(INPUT_BG, Color(BRASS.r, BRASS.g, BRASS.b, 0.42), 7)
	normal.content_margin_left = 12.0
	normal.content_margin_right = 12.0
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	var focus := panel_box(Color(0.055, 0.075, 0.10, 1.0), BRASS_BRIGHT, 7, 2)
	focus.content_margin_left = 12.0
	focus.content_margin_right = 12.0
	focus.content_margin_top = 8.0
	focus.content_margin_bottom = 8.0
	var read_only := panel_box(Color(0.035, 0.048, 0.066, 0.88), Color(BRASS.r, BRASS.g, BRASS.b, 0.20), 7)
	theme.set_stylebox(&"normal", &"LineEdit", normal)
	theme.set_stylebox(&"focus", &"LineEdit", focus)
	theme.set_stylebox(&"read_only", &"LineEdit", read_only)
	theme.set_constant(&"minimum_character_width", &"LineEdit", 4)


static func _build_misc(theme: Theme) -> void:
	# Progress bars
	var bar_bg := panel_box(Color(0.030, 0.042, 0.060, 0.95), Color(BRASS.r, BRASS.g, BRASS.b, 0.30), 4)
	var bar_fill := panel_box(GOLD, Color(0.0, 0.0, 0.0, 0.0), 4, 0)
	theme.set_stylebox(&"background", &"ProgressBar", bar_bg)
	theme.set_stylebox(&"fill", &"ProgressBar", bar_fill)
	theme.set_font_size(&"font_size", &"ProgressBar", scale_font_size(13))
	theme.set_color(&"font_color", &"ProgressBar", PARCHMENT)

	# Sliders
	var track := panel_box(Color(0.026, 0.038, 0.056, 0.96), Color(BRASS.r, BRASS.g, BRASS.b, 0.30), 4)
	track.content_margin_top = 3.0
	track.content_margin_bottom = 3.0
	var fill := panel_box(Color(0.62, 0.51, 0.29, 0.95), Color(0.82, 0.70, 0.44, 0.85), 4)
	fill.content_margin_top = 3.0
	fill.content_margin_bottom = 3.0
	var fill_hi := panel_box(GOLD, GOLD_HOVER, 4)
	fill_hi.content_margin_top = 3.0
	fill_hi.content_margin_bottom = 3.0
	theme.set_stylebox(&"slider", &"HSlider", track)
	theme.set_stylebox(&"grabber_area", &"HSlider", fill)
	theme.set_stylebox(&"grabber_area_highlight", &"HSlider", fill_hi)

	# Scrollbars: always-visible, wider (10 px) track and a high-contrast brass
	# grabber so overflow is discoverable in inspect, map select and lists.
	var scroll_track := panel_box(Color(0.025, 0.036, 0.052, 0.88), Color(BRASS.r, BRASS.g, BRASS.b, 0.30), 5, 1)
	scroll_track.content_margin_left = 5.0
	scroll_track.content_margin_right = 5.0
	var grabber := panel_box(Color(BRASS.r, BRASS.g, BRASS.b, 0.86), Color(BRASS_BRIGHT.r, BRASS_BRIGHT.g, BRASS_BRIGHT.b, 0.65), 5, 1)
	grabber.content_margin_left = 5.0
	grabber.content_margin_right = 5.0
	var grabber_hi := panel_box(BRASS_BRIGHT, Color(1.0, 0.96, 0.84, 0.95), 5, 1)
	grabber_hi.content_margin_left = 5.0
	grabber_hi.content_margin_right = 5.0
	for bar_type: StringName in [&"VScrollBar", &"HScrollBar"]:
		theme.set_stylebox(&"scroll", bar_type, scroll_track)
		theme.set_stylebox(&"grabber", bar_type, grabber)
		theme.set_stylebox(&"grabber_highlight", bar_type, grabber_hi)
		theme.set_stylebox(&"grabber_pressed", bar_type, grabber_hi)

	# Popup menus (OptionButton dropdowns) styled to match the slate theme so
	# dropdown choices keep readable contrast and a visible keyboard/gamepad
	# highlight instead of falling back to the engine default gray menu.
	var popup_panel: StyleBoxFlat = panel_box(PANEL_RAISED, BRASS, 6, 1, 12, 4.0)
	popup_panel.set_content_margin_all(6.0)
	var popup_hover: StyleBoxFlat = panel_box(GOLD, BRASS_BRIGHT, 4, 0)
	popup_hover.content_margin_left = 8.0
	popup_hover.content_margin_right = 8.0
	popup_hover.content_margin_top = 4.0
	popup_hover.content_margin_bottom = 4.0
	theme.set_stylebox(&"panel", &"PopupMenu", popup_panel)
	theme.set_stylebox(&"hover", &"PopupMenu", popup_hover)
	theme.set_font(&"font", &"PopupMenu", font(&"body"))
	theme.set_font_size(&"font_size", &"PopupMenu", scale_font_size(14))
	theme.set_color(&"font_color", &"PopupMenu", PARCHMENT)
	theme.set_color(&"font_hover_color", &"PopupMenu", INK)
	theme.set_color(&"font_disabled_color", &"PopupMenu", Color(0.70, 0.74, 0.79, 0.90))
	theme.set_color(&"font_separator_color", &"PopupMenu", BRASS)
	theme.set_color(&"font_accelerator_color", &"PopupMenu", DIM)

	# Separators
	var line := StyleBoxLine.new()
	line.color = Color(BRASS.r, BRASS.g, BRASS.b, 0.25)
	line.thickness = 1
	theme.set_stylebox(&"separator", &"HSeparator", line)
	theme.set_stylebox(&"separator", &"VSeparator", line)


static func _build_label_variations(theme: Theme) -> void:
	_add_label_variation(theme, &"HeroTitleLabel", &"hero", 76, HERO_TITLE, Color(0.0, 0.0, 0.0, 0.55), 4, 6)
	_add_label_variation(theme, &"ScreenTitleLabel", &"display", 36, Color(0.957, 0.890, 0.700, 1.0), Color(0.0, 0.0, 0.0, 0.55), 3, 4)
	_add_label_variation(theme, &"ResultTitleLabel", &"hero", 46, GOLD_TITLE, Color(0.0, 0.0, 0.0, 0.50), 3, 4)
	_add_label_variation(theme, &"HudTitleLabel", &"display", 18, GOLD_TITLE, Color(0.0, 0.0, 0.0, 0.50), 2, 3)
	_add_label_variation(theme, &"CardTitleLabel", &"heading", 19, Color(0.953, 0.890, 0.714, 1.0))
	_add_label_variation(theme, &"HeadingLabel", &"heading", 22, Color(0.949, 0.910, 0.824, 1.0))
	_add_label_variation(theme, &"StrongLabel", &"strong", 15, PARCHMENT)
	_add_label_variation(theme, &"SubtitleLabel", &"strong", 15, Color(0.765, 0.800, 0.839, 0.95))
	_add_label_variation(theme, &"KickerLabel", &"kicker", 12, Color(0.882, 0.753, 0.490, 0.95))
	_add_label_variation(theme, &"MutedLabel", &"body", 14, MUTED)


static func _add_label_variation(
	theme: Theme, variation: StringName, role: StringName, font_size: int, color: Color,
	shadow_color: Color = Color(0.0, 0.0, 0.0, 0.0), shadow_y: int = 0, shadow_outline: int = 0
) -> void:
	theme.set_type_variation(variation, &"Label")
	theme.set_font(&"font", variation, font(role))
	theme.set_font_size(&"font_size", variation, scale_font_size(font_size))
	theme.set_color(&"font_color", variation, color)
	if shadow_outline > 0:
		theme.set_color(&"font_shadow_color", variation, shadow_color)
		theme.set_constant(&"shadow_offset_x", variation, 0)
		theme.set_constant(&"shadow_offset_y", variation, shadow_y)
		theme.set_constant(&"shadow_outline_size", variation, shadow_outline)


static func _build_button_variations(theme: Theme) -> void:
	_add_button_variation(theme, &"PrimaryButton", primary_styles(), primary_colors(), 17)
	_add_button_variation(theme, &"GhostButton", ghost_styles(), ghost_colors(), 15)
	_add_button_variation(theme, &"ToggleButton", toggle_styles(), toggle_colors(), 13)
	_add_button_variation(theme, &"TabButton", tab_styles(), tab_colors(), 15)
	var danger_styles: Dictionary = {
		"normal": button_box(CRIMSON_DEEP, Color(0.86, 0.44, 0.38, 0.80), 8, 18.0, 8.0, 2, 4),
		"hover": button_box(Color(0.40, 0.15, 0.13, 1.0), Color(1.0, 0.72, 0.66, 0.95), 8, 18.0, 8.0, 2, 8),
		"pressed": button_box(Color(0.20, 0.075, 0.07, 1.0), Color(0.92, 0.58, 0.52, 0.90), 8, 18.0, 8.0, 1, 0),
		"disabled": button_box(Color(0.15, 0.12, 0.12, 0.94), Color(0.62, 0.52, 0.52, 0.55), 8, 18.0, 8.0, 1, 0),
		"focus": focus_styles(),
	}
	var danger_colors: Dictionary = {
		"font_color": Color(0.965, 0.851, 0.831, 1.0),
		"font_hover_color": Color(1.0, 0.945, 0.933, 1.0),
		"font_pressed_color": Color(1.0, 0.851, 0.812, 1.0),
		"font_focus_color": Color(1.0, 0.945, 0.933, 1.0),
		"font_disabled_color": Color(0.82, 0.78, 0.78, 0.95),
	}
	_add_button_variation(theme, &"DangerButton", danger_styles, danger_colors, 15)


static func _add_button_variation(
	theme: Theme, variation: StringName, styles: Dictionary, colors: Dictionary, font_size: int = 0
) -> void:
	theme.set_type_variation(variation, &"Button")
	theme.set_font(&"font", variation, font(&"button"))
	if font_size > 0:
		theme.set_font_size(&"font_size", variation, scale_font_size(font_size))
	for key: Variant in styles.keys():
		theme.set_stylebox(StringName(str(key)), variation, styles[key] as StyleBox)
	for key: Variant in colors.keys():
		theme.set_color(StringName(str(key)), variation, colors[key] as Color)


static func _build_panel_variations(theme: Theme) -> void:
	theme.set_type_variation(&"CardPanel", &"PanelContainer")
	var card := panel_box(CARD, Color(BRASS.r, BRASS.g, BRASS.b, 0.34), 10, 1, 10, 3.0)
	theme.set_stylebox(&"panel", &"CardPanel", card)
	theme.set_type_variation(&"InsetPanel", &"PanelContainer")
	var inset := panel_box(INSET, Color(BRASS.r, BRASS.g, BRASS.b, 0.22), 8)
	theme.set_stylebox(&"panel", &"InsetPanel", inset)
	theme.set_type_variation(&"HudPanel", &"PanelContainer")
	var hud := panel_box(Color(PANEL.r, PANEL.g, PANEL.b, 0.94), Color(BRASS.r, BRASS.g, BRASS.b, 0.55), 6, 1, 8, 3.0)
	theme.set_stylebox(&"panel", &"HudPanel", hud)
	theme.set_type_variation(&"PillPanel", &"PanelContainer")
	var pill := panel_box(Color(0.14, 0.17, 0.21, 0.95), Color(BRASS.r, BRASS.g, BRASS.b, 0.45), 10)
	pill.content_margin_left = 10.0
	pill.content_margin_right = 10.0
	pill.content_margin_top = 2.0
	pill.content_margin_bottom = 3.0
	theme.set_stylebox(&"panel", &"PillPanel", pill)


# --- Code-built control helpers ------------------------------------------------

## Opts a code-built button into a theme variation (PrimaryButton, GhostButton,
## ToggleButton, TabButton, DangerButton) with an optional font size.
static func apply_button_role(button: Button, variation: StringName, font_size: int = 0) -> void:
	button.theme_type_variation = variation
	if font_size > 0:
		apply_scaled_font(button, font_size)


## Records [param base] as the design font size of [param control] and applies
## the current text-size scale. [method refresh_scaled_fonts] can then update
## every registered control live when the text_size setting changes.
static func apply_scaled_font(control: Control, base: int) -> void:
	if control == null:
		return
	control.set_meta(&"base_font_size", base)
	control.add_theme_font_size_override("font_size", scale_font_size(base))


## Registers every Control under [param root] that has a scene-authored
## font_size theme override (but no base meta yet), treating the current
## override as its design size and applying the active text-size scale.
static func register_scene_fonts(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	if root is Control:
		var control: Control = root as Control
		if not control.has_meta(&"base_font_size") and control.has_theme_font_size_override("font_size"):
			var base: int = control.get_theme_font_size("font_size")
			control.set_meta(&"base_font_size", base)
			control.add_theme_font_size_override("font_size", scale_font_size(base))
	for child: Node in root.get_children():
		register_scene_fonts(child)


## Tiny child node that forwards the shared Theme "changed" signal to its
## parent screen (Object-method connection auto-disconnects when freed).
class TextSizeRefreshProxy extends Node:
	var target: Control = null

	func _ready() -> void:
		var theme: Theme = WarsOfZurnaTheme.get_theme()
		if not theme.changed.is_connected(_on_theme_changed):
			theme.changed.connect(_on_theme_changed)

	func _on_theme_changed() -> void:
		if target != null and is_instance_valid(target):
			WarsOfZurnaTheme.refresh_scaled_fonts(target)


## One-call screen setup: registers scene-authored font overrides and keeps
## every registered control refreshed live whenever text_size changes.
static func bind_text_size_refresh(root: Control) -> void:
	if root == null or not is_instance_valid(root):
		return
	register_scene_fonts(root)
	if root.get_node_or_null(^"TextSizeRefreshProxy") != null:
		return
	var proxy := TextSizeRefreshProxy.new()
	proxy.name = "TextSizeRefreshProxy"
	proxy.target = root
	root.add_child(proxy)


## Walks [param root] and re-applies the active text-size scale to every
## control registered through [method apply_scaled_font] (or apply_button_role).
static func refresh_scaled_fonts(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	if root is Control and root.has_meta(&"base_font_size"):
		var base: Variant = root.get_meta(&"base_font_size")
		(root as Control).add_theme_font_size_override("font_size", scale_font_size(int(base)))
	for child: Node in root.get_children():
		refresh_scaled_fonts(child)


## Applies the slate input chrome (brass border, bright focus ring) to a LineEdit.
static func apply_line_edit(edit: LineEdit, font_size: int = 16) -> void:
	apply_scaled_font(edit, font_size)
	edit.add_theme_color_override("font_color", PARCHMENT)
	edit.add_theme_color_override("font_placeholder_color", Color(DIM.r, DIM.g, DIM.b, 0.85))
	edit.add_theme_color_override("caret_color", BRASS_BRIGHT)
	var normal := panel_box(INPUT_BG, Color(BRASS.r, BRASS.g, BRASS.b, 0.45), 7)
	normal.content_margin_left = 12.0
	normal.content_margin_right = 12.0
	normal.content_margin_top = 10.0
	normal.content_margin_bottom = 10.0
	var focus := panel_box(Color(0.055, 0.075, 0.10, 1.0), BRASS, 7, 2)
	focus.content_margin_left = 12.0
	focus.content_margin_right = 12.0
	focus.content_margin_top = 10.0
	focus.content_margin_bottom = 10.0
	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
