class_name WarsOfZurnaTheme
extends RefCounted
## Shared medieval-fantasy UI theme for Wars of Zurna menus, overlays and HUD.
##
## All typography is derived from [ThemeDB.fallback_font] through
## [FontVariation] (embolden + tracking), so the project ships no external
## font files and needs no extra licence entry. The [Theme] is built once in
## code and cached: every screen root assigns [method get_theme], which lets
## unstyled controls inherit the same warm wood/leather + dark-bronze/brass
## double-rim language while existing scene overrides keep working. Every
## text-bearing control type carries a shared 2 px dark glyph outline.
##
## Type variations ([code]HeroTitleLabel[/code], [code]ScreenTitleLabel[/code],
## [code]KickerLabel[/code], [code]PrimaryButton[/code], [code]GhostButton[/code],
## [code]ToggleButton[/code], [code]TabButton[/code], [code]CardPanel[/code])
## are registered in the theme and opt in via [code]theme_type_variation[/code].

# --- Palette -------------------------------------------------------------------
# Warm dark-wood / oiled-leather surfaces framed by dark bronze and brass/gold
# rims. Parchment and cream text keeps high contrast on every warm surface.

const WOOD_DEEP: Color = Color(0.055, 0.037, 0.026, 1.0)
const WOOD: Color = Color(0.145, 0.100, 0.067, 0.97)
const LEATHER: Color = Color(0.204, 0.145, 0.098, 0.98)
const LEATHER_RAISED: Color = Color(0.251, 0.184, 0.125, 1.0)
const LEATHER_INSET: Color = Color(0.098, 0.066, 0.045, 0.94)
const BRONZE_DARK: Color = Color(0.235, 0.153, 0.075, 1.0)
const BRONZE: Color = Color(0.545, 0.373, 0.173, 1.0)
const GOLD_RIM: Color = Color(0.824, 0.667, 0.376, 0.92)
const OUTLINE: Color = Color(0.043, 0.027, 0.016, 1.0)

const BG_DEEP: Color = Color(0.059, 0.040, 0.028, 1.0)
const BG_NAVY: Color = Color(0.086, 0.059, 0.040, 1.0)
const PANEL: Color = Color(0.145, 0.100, 0.067, 0.97)
const PANEL_RAISED: Color = Color(0.204, 0.145, 0.098, 0.98)
const CARD: Color = Color(0.169, 0.118, 0.080, 0.97)
const INSET: Color = Color(0.098, 0.066, 0.045, 0.94)
const INPUT_BG: Color = Color(0.110, 0.075, 0.051, 1.0)

const BRASS: Color = Color(0.824, 0.667, 0.376, 1.0)
const BRASS_BRIGHT: Color = Color(0.969, 0.863, 0.608, 1.0)
const GOLD: Color = Color(0.882, 0.733, 0.424, 1.0)
const GOLD_HOVER: Color = Color(0.957, 0.831, 0.545, 1.0)
const GOLD_PRESSED: Color = Color(0.753, 0.608, 0.337, 1.0)
const GOLD_TITLE: Color = Color(0.969, 0.878, 0.639, 1.0)
const HERO_TITLE: Color = Color(0.973, 0.898, 0.690, 1.0)

const MOSS: Color = Color(0.255, 0.415, 0.275, 1.0)
const MOSS_HOVER: Color = Color(0.315, 0.495, 0.320, 1.0)
const MOSS_BORDER: Color = Color(0.660, 0.850, 0.580, 0.90)
const CRIMSON: Color = Color(0.780, 0.320, 0.270, 1.0)
const CRIMSON_DEEP: Color = Color(0.280, 0.110, 0.100, 1.0)

const PARCHMENT: Color = Color(0.961, 0.937, 0.882, 1.0)
const CREAM: Color = Color(0.914, 0.886, 0.816, 1.0)
const MUTED: Color = Color(0.780, 0.722, 0.616, 1.0)
const DIM: Color = Color(0.627, 0.576, 0.494, 1.0)
const INK: Color = Color(0.071, 0.055, 0.024, 1.0)
const ERROR: Color = Color(1.0, 0.655, 0.596, 1.0)
const OK: Color = Color(0.720, 0.860, 0.620, 1.0)

const TEAM_BLUE: Color = Color(0.294, 0.565, 0.902, 1.0)
const TEAM_RED: Color = Color(0.780, 0.240, 0.200, 1.0)
const ALLY_TEAL: Color = Color(0.451, 0.847, 0.722, 1.0)

const FOCUS: Color = Color(0.980, 0.880, 0.620, 0.950)
const SHADOW: Color = Color(0.020, 0.012, 0.008, 0.520)
const OUTLINE_SIZE: int = 2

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


## Framed wood/leather panel: 2 px dark-bronze outer border, optional warm drop
## shadow and zero content margins so docked HUD bands keep their exact size.
## Pair with a drawn inner brass hairline (HudThemeFrameOverlay / decor) for
## the double-layer gold-on-bronze frame.
static func bronze_frame_box(
	bg: Color, radius: int = 8, shadow_size: int = 10, shadow_y: float = 3.0,
	border: Color = BRONZE_DARK, border_width: int = 2
) -> StyleBoxFlat:
	var box := panel_box(bg, border, radius, border_width, shadow_size, shadow_y)
	box.anti_aliasing = true
	return box


## Compact control box with a double rim without extra child nodes: an inner
## brass/gold border plus an opaque dark-bronze outer ring made from the
## StyleBoxFlat shadow. Content margins are preserved exactly as passed.
static func double_rim_box(
	bg: Color, border: Color, radius: int = 8, border_width: int = 1,
	margin_h: float = 14.0, margin_v: float = 6.0, ring: int = 2,
	ring_color: Color = BRONZE_DARK
) -> StyleBoxFlat:
	var box := button_box(bg, border, radius, margin_h, margin_v, 1, 0)
	box.set_border_width_all(border_width)
	if ring > 0:
		box.shadow_color = Color(ring_color.r, ring_color.g, ring_color.b, 0.96)
		box.shadow_size = ring
		box.shadow_offset = Vector2.ZERO
	return box


## Applies the shared dark espresso glyph outline (2 px) to a theme type so
## parchment labels stay crisp on wood, leather, bright terrain and hover fills.
static func apply_text_outline(theme: Theme, type_name: StringName, size: int = OUTLINE_SIZE) -> void:
	theme.set_color(&"font_outline_color", type_name, OUTLINE)
	theme.set_constant(&"outline_size", type_name, size)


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
		"normal": double_rim_box(GOLD, Color(0.99, 0.92, 0.74, 0.95), 8, 1, 18.0, 9.0, 2),
		"hover": double_rim_box(GOLD_HOVER, Color(1.0, 0.96, 0.84, 1.0), 8, 1, 18.0, 9.0, 2),
		"pressed": double_rim_box(GOLD_PRESSED, Color(0.98, 0.90, 0.70, 0.95), 8, 1, 18.0, 9.0, 1),
		"disabled": double_rim_box(Color(0.20, 0.17, 0.13, 0.94), Color(0.52, 0.46, 0.36, 0.62), 8, 1, 18.0, 9.0, 1),
		"focus": outline_box(FOCUS, 10, 3, 3.5, Color(FOCUS.r, FOCUS.g, FOCUS.b, 0.22), 7.0),
	}


static func primary_colors() -> Dictionary:
	return {
		"font_color": INK,
		"font_hover_color": Color(0.06, 0.045, 0.02, 1.0),
		"font_pressed_color": Color(0.08, 0.055, 0.025, 1.0),
		"font_focus_color": Color(0.07, 0.05, 0.02, 1.0),
		"font_disabled_color": Color(0.86, 0.82, 0.74, 0.96),
	}


## Shared style table for leather secondary actions (Back, Settings, Refresh).
static func ghost_styles() -> Dictionary:
	return {
		"normal": double_rim_box(LEATHER, GOLD_RIM, 8, 1, 18.0, 7.0, 2),
		"hover": double_rim_box(LEATHER_RAISED, BRASS_BRIGHT, 8, 1, 18.0, 7.0, 2),
		"pressed": double_rim_box(LEATHER_INSET, GOLD, 8, 1, 18.0, 7.0, 1),
		"disabled": double_rim_box(Color(0.125, 0.104, 0.086, 0.94), Color(0.46, 0.42, 0.36, 0.62), 8, 1, 18.0, 7.0, 1),
		"focus": focus_styles(),
	}


static func ghost_colors() -> Dictionary:
	return {
		"font_color": CREAM,
		"font_hover_color": BRASS_BRIGHT,
		"font_pressed_color": GOLD,
		"font_focus_color": BRASS_BRIGHT,
		"font_disabled_color": Color(0.78, 0.74, 0.67, 0.95),
	}


## Style table for binary rule toggles ("On" moss / "Off" leather).
static func toggle_styles() -> Dictionary:
	return {
		"normal": double_rim_box(LEATHER, GOLD_RIM, 7, 1, 14.0, 5.0, 2),
		"hover": double_rim_box(LEATHER_RAISED, BRASS_BRIGHT, 7, 1, 14.0, 5.0, 2),
		"pressed": double_rim_box(MOSS, MOSS_BORDER, 7, 1, 14.0, 5.0, 2),
		"hover_pressed": double_rim_box(MOSS_HOVER, Color(0.80, 0.94, 0.70, 1.0), 7, 1, 14.0, 5.0, 2),
		"disabled": double_rim_box(Color(0.125, 0.104, 0.086, 0.94), Color(0.46, 0.42, 0.36, 0.62), 7, 1, 14.0, 5.0, 1),
		"focus": focus_styles(),
	}


static func toggle_colors() -> Dictionary:
	return {
		"font_color": Color(0.89, 0.85, 0.77, 0.96),
		"font_hover_color": Color(0.98, 0.94, 0.85, 1.0),
		"font_pressed_color": Color(0.96, 0.98, 0.90, 1.0),
		"font_hover_pressed_color": Color(1.0, 1.0, 0.94, 1.0),
		"font_focus_color": Color(0.96, 0.92, 0.84, 1.0),
		"font_disabled_color": Color(0.78, 0.74, 0.67, 0.95),
	}


## Style table for tab / segmented selectors (active tab uses "pressed").
static func tab_styles() -> Dictionary:
	return {
		"normal": double_rim_box(LEATHER, Color(GOLD_RIM.r, GOLD_RIM.g, GOLD_RIM.b, 0.78), 7, 1, 18.0, 6.0, 2),
		"hover": double_rim_box(LEATHER_RAISED, BRASS_BRIGHT, 7, 1, 18.0, 6.0, 2),
		"pressed": double_rim_box(Color(0.278, 0.204, 0.110, 1.0), Color(0.98, 0.87, 0.58, 0.95), 7, 1, 18.0, 6.0, 2),
		"hover_pressed": double_rim_box(Color(0.322, 0.239, 0.129, 1.0), BRASS_BRIGHT, 7, 1, 18.0, 6.0, 2),
		"disabled": double_rim_box(Color(0.125, 0.104, 0.086, 0.94), Color(0.46, 0.42, 0.36, 0.62), 7, 1, 18.0, 6.0, 1),
		"focus": focus_styles(),
	}


static func tab_colors() -> Dictionary:
	return {
		"font_color": Color(0.89, 0.85, 0.77, 0.96),
		"font_hover_color": BRASS_BRIGHT,
		"font_pressed_color": BRASS_BRIGHT,
		"font_hover_pressed_color": Color(1.0, 0.95, 0.82, 1.0),
		"font_focus_color": BRASS_BRIGHT,
		"font_disabled_color": Color(0.78, 0.74, 0.67, 0.95),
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
	_build_text_controls(theme)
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
	apply_text_outline(theme, &"Label")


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
	apply_text_outline(theme, &"Button")


static func _build_panels(theme: Theme) -> void:
	var frame := bronze_frame_box(PANEL, 10, 14, 4.0)
	theme.set_stylebox(&"panel", &"PanelContainer", frame)
	theme.set_stylebox(&"panel", &"Panel", frame)
	theme.set_stylebox(&"panel", &"PopupPanel", bronze_frame_box(Color(PANEL.r, PANEL.g, PANEL.b, 0.99), 10, 14, 4.0))
	var tooltip_style: StyleBoxFlat = panel_box(Color(0.090, 0.061, 0.042, 0.98), BRASS, 6, 1)
	tooltip_style.shadow_color = Color(BRONZE_DARK.r, BRONZE_DARK.g, BRONZE_DARK.b, 0.98)
	tooltip_style.shadow_size = 2
	tooltip_style.shadow_offset = Vector2.ZERO
	tooltip_style.set_content_margin_all(9.0)
	theme.set_stylebox(&"panel", &"TooltipPanel", tooltip_style)
	theme.set_font(&"font", &"TooltipLabel", font(&"body"))
	theme.set_font_size(&"font_size", &"TooltipLabel", scale_font_size(13))
	theme.set_color(&"font_color", &"TooltipLabel", PARCHMENT)
	apply_text_outline(theme, &"TooltipLabel")


static func _build_inputs(theme: Theme) -> void:
	theme.set_font(&"font", &"LineEdit", font(&"strong"))
	theme.set_font_size(&"font_size", &"LineEdit", scale_font_size(16))
	theme.set_color(&"font_color", &"LineEdit", PARCHMENT)
	theme.set_color(&"font_placeholder_color", &"LineEdit", Color(DIM.r, DIM.g, DIM.b, 0.85))
	theme.set_color(&"font_selected_color", &"LineEdit", INK)
	theme.set_color(&"font_uneditable_color", &"LineEdit", Color(DIM.r, DIM.g, DIM.b, 0.80))
	theme.set_color(&"caret_color", &"LineEdit", BRASS_BRIGHT)
	theme.set_color(&"selection_color", &"LineEdit", Color(BRASS.r, BRASS.g, BRASS.b, 0.40))
	var normal := double_rim_box(INPUT_BG, GOLD_RIM, 7, 1, 12.0, 8.0, 2)
	var focus := double_rim_box(Color(0.140, 0.096, 0.064, 1.0), BRASS_BRIGHT, 7, 2, 12.0, 8.0, 2)
	var read_only := double_rim_box(Color(0.086, 0.059, 0.041, 0.90), Color(BRASS.r, BRASS.g, BRASS.b, 0.36), 7, 1, 12.0, 8.0, 1)
	theme.set_stylebox(&"normal", &"LineEdit", normal)
	theme.set_stylebox(&"focus", &"LineEdit", focus)
	theme.set_stylebox(&"read_only", &"LineEdit", read_only)
	theme.set_constant(&"minimum_character_width", &"LineEdit", 4)
	apply_text_outline(theme, &"LineEdit")


static func _build_misc(theme: Theme) -> void:
	# Progress bars
	var bar_bg := double_rim_box(Color(0.075, 0.051, 0.035, 0.96), Color(GOLD_RIM.r, GOLD_RIM.g, GOLD_RIM.b, 0.60), 4, 1, 0.0, 0.0, 1)
	var bar_fill := panel_box(GOLD, Color(0.0, 0.0, 0.0, 0.0), 4, 0)
	theme.set_stylebox(&"background", &"ProgressBar", bar_bg)
	theme.set_stylebox(&"fill", &"ProgressBar", bar_fill)
	theme.set_font_size(&"font_size", &"ProgressBar", scale_font_size(13))
	theme.set_color(&"font_color", &"ProgressBar", PARCHMENT)

	# Sliders
	var track := double_rim_box(Color(0.075, 0.051, 0.035, 0.96), Color(GOLD_RIM.r, GOLD_RIM.g, GOLD_RIM.b, 0.55), 4, 1, 0.0, 0.0, 1)
	track.content_margin_top = 3.0
	track.content_margin_bottom = 3.0
	var fill := panel_box(Color(0.62, 0.48, 0.25, 0.96), Color(0.86, 0.73, 0.45, 0.90), 4)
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
	var scroll_track := panel_box(Color(0.072, 0.049, 0.034, 0.90), Color(BRONZE.r, BRONZE.g, BRONZE.b, 0.70), 5, 1)
	scroll_track.content_margin_left = 5.0
	scroll_track.content_margin_right = 5.0
	var grabber := panel_box(Color(BRASS.r, BRASS.g, BRASS.b, 0.90), Color(BRONZE_DARK.r, BRONZE_DARK.g, BRONZE_DARK.b, 0.95), 5, 1)
	grabber.content_margin_left = 5.0
	grabber.content_margin_right = 5.0
	var grabber_hi := panel_box(BRASS_BRIGHT, BRONZE_DARK, 5, 1)
	grabber_hi.content_margin_left = 5.0
	grabber_hi.content_margin_right = 5.0
	for bar_type: StringName in [&"VScrollBar", &"HScrollBar"]:
		theme.set_stylebox(&"scroll", bar_type, scroll_track)
		theme.set_stylebox(&"grabber", bar_type, grabber)
		theme.set_stylebox(&"grabber_highlight", bar_type, grabber_hi)
		theme.set_stylebox(&"grabber_pressed", bar_type, grabber_hi)

	# Popup menus (OptionButton dropdowns) styled to match the wood/leather
	# theme so dropdown choices keep readable contrast and a visible
	# keyboard/gamepad highlight instead of falling back to engine gray.
	var popup_panel: StyleBoxFlat = bronze_frame_box(PANEL_RAISED, 8, 12, 4.0)
	popup_panel.set_content_margin_all(6.0)
	var popup_hover: StyleBoxFlat = panel_box(Color(0.318, 0.235, 0.125, 1.0), BRASS_BRIGHT, 4, 1)
	popup_hover.content_margin_left = 8.0
	popup_hover.content_margin_right = 8.0
	popup_hover.content_margin_top = 4.0
	popup_hover.content_margin_bottom = 4.0
	var popup_sep := StyleBoxLine.new()
	popup_sep.color = Color(BRASS.r, BRASS.g, BRASS.b, 0.35)
	popup_sep.thickness = 1
	theme.set_stylebox(&"panel", &"PopupMenu", popup_panel)
	theme.set_stylebox(&"hover", &"PopupMenu", popup_hover)
	theme.set_stylebox(&"separator", &"PopupMenu", popup_sep)
	theme.set_font(&"font", &"PopupMenu", font(&"body"))
	theme.set_font_size(&"font_size", &"PopupMenu", scale_font_size(14))
	theme.set_color(&"font_color", &"PopupMenu", PARCHMENT)
	theme.set_color(&"font_hover_color", &"PopupMenu", GOLD_TITLE)
	theme.set_color(&"font_disabled_color", &"PopupMenu", Color(0.72, 0.66, 0.56, 0.90))
	theme.set_color(&"font_separator_color", &"PopupMenu", BRASS)
	theme.set_color(&"font_accelerator_color", &"PopupMenu", DIM)

	# Separators
	var line := StyleBoxLine.new()
	line.color = Color(BRASS.r, BRASS.g, BRASS.b, 0.30)
	line.thickness = 1
	theme.set_stylebox(&"separator", &"HSeparator", line)
	theme.set_stylebox(&"separator", &"VSeparator", line)


## Dark 2 px glyph outline for every text-bearing control type in the theme
## (toggles, option buttons, tabs, rich text, popups, lists, etc.).
static func _build_text_controls(theme: Theme) -> void:
	for type_name: StringName in [
		&"CheckButton", &"CheckBox", &"OptionButton", &"MenuButton", &"LinkButton",
		&"TabBar", &"TabContainer", &"TextEdit", &"RichTextLabel", &"PopupMenu",
		&"ProgressBar", &"ItemList", &"Tree", &"SpinBox",
	]:
		apply_text_outline(theme, type_name)
	# Warm leather toggles/choices inherit the wood language on settings/help.
	for type_name: StringName in [&"CheckButton", &"CheckBox", &"OptionButton", &"MenuButton"]:
		theme.set_color(&"font_color", type_name, CREAM)
		theme.set_color(&"font_hover_color", type_name, BRASS_BRIGHT)
		theme.set_color(&"font_pressed_color", type_name, GOLD)
		theme.set_color(&"font_focus_color", type_name, BRASS_BRIGHT)
		theme.set_color(&"font_disabled_color", type_name, Color(0.74, 0.68, 0.58, 0.92))
	for type_name: StringName in [&"CheckButton", &"CheckBox"]:
		theme.set_stylebox(&"normal", type_name, double_rim_box(LEATHER, GOLD_RIM, 6, 1, 8.0, 5.0, 1))
		theme.set_stylebox(&"hover", type_name, double_rim_box(LEATHER_RAISED, BRASS_BRIGHT, 6, 1, 8.0, 5.0, 1))
		theme.set_stylebox(&"pressed", type_name, double_rim_box(Color(0.278, 0.204, 0.110, 1.0), GOLD, 6, 1, 8.0, 5.0, 1))
		theme.set_stylebox(&"hover_pressed", type_name, double_rim_box(Color(0.322, 0.239, 0.129, 1.0), BRASS_BRIGHT, 6, 1, 8.0, 5.0, 1))
		theme.set_stylebox(&"disabled", type_name, double_rim_box(Color(0.125, 0.104, 0.086, 0.94), Color(0.46, 0.42, 0.36, 0.60), 6, 1, 8.0, 5.0, 1))
		theme.set_stylebox(&"focus", type_name, focus_styles())
	theme.set_stylebox(&"normal", &"OptionButton", double_rim_box(LEATHER, GOLD_RIM, 7, 1, 12.0, 6.0, 2))
	theme.set_stylebox(&"hover", &"OptionButton", double_rim_box(LEATHER_RAISED, BRASS_BRIGHT, 7, 1, 12.0, 6.0, 2))
	theme.set_stylebox(&"pressed", &"OptionButton", double_rim_box(LEATHER_INSET, GOLD, 7, 1, 12.0, 6.0, 1))
	theme.set_stylebox(&"disabled", &"OptionButton", double_rim_box(Color(0.125, 0.104, 0.086, 0.94), Color(0.46, 0.42, 0.36, 0.60), 7, 1, 12.0, 6.0, 1))
	theme.set_stylebox(&"focus", &"OptionButton", focus_styles())
	theme.set_font(&"font", &"TabBar", font(&"button"))
	theme.set_font_size(&"font_size", &"TabBar", scale_font_size(14))
	theme.set_color(&"font_selected_color", &"TabBar", BRASS_BRIGHT)
	theme.set_color(&"font_unselected_color", &"TabBar", CREAM)
	theme.set_color(&"font_hovered_color", &"TabBar", BRASS_BRIGHT)
	theme.set_stylebox(&"tab_selected", &"TabBar", double_rim_box(Color(0.278, 0.204, 0.110, 1.0), GOLD, 6, 1, 14.0, 6.0, 2))
	theme.set_stylebox(&"tab_unselected", &"TabBar", double_rim_box(LEATHER_INSET, Color(GOLD_RIM.r, GOLD_RIM.g, GOLD_RIM.b, 0.60), 6, 1, 14.0, 6.0, 1))
	theme.set_stylebox(&"tab_hovered", &"TabBar", double_rim_box(LEATHER_RAISED, BRASS_BRIGHT, 6, 1, 14.0, 6.0, 2))
	theme.set_stylebox(&"tab_disabled", &"TabBar", double_rim_box(Color(0.125, 0.104, 0.086, 0.94), Color(0.46, 0.42, 0.36, 0.60), 6, 1, 14.0, 6.0, 1))
	theme.set_font(&"normal_font", &"RichTextLabel", font(&"body"))
	theme.set_font_size(&"normal_font_size", &"RichTextLabel", scale_font_size(15))
	theme.set_color(&"default_color", &"RichTextLabel", PARCHMENT)
	theme.set_color(&"font_color", &"RichTextLabel", PARCHMENT)


static func _build_label_variations(theme: Theme) -> void:
	_add_label_variation(theme, &"HeroTitleLabel", &"hero", 76, HERO_TITLE, Color(0.0, 0.0, 0.0, 0.55), 4, 1)
	_add_label_variation(theme, &"ScreenTitleLabel", &"display", 36, Color(0.965, 0.902, 0.706, 1.0), Color(0.0, 0.0, 0.0, 0.50), 3, 1)
	_add_label_variation(theme, &"ResultTitleLabel", &"hero", 46, GOLD_TITLE, Color(0.0, 0.0, 0.0, 0.50), 3, 1)
	_add_label_variation(theme, &"HudTitleLabel", &"display", 18, GOLD_TITLE, Color(0.0, 0.0, 0.0, 0.45), 2, 1)
	_add_label_variation(theme, &"CardTitleLabel", &"heading", 19, Color(0.961, 0.898, 0.714, 1.0), Color(0.0, 0.0, 0.0, 0.42), 1, 1)
	_add_label_variation(theme, &"HeadingLabel", &"heading", 22, Color(0.961, 0.918, 0.824, 1.0), Color(0.0, 0.0, 0.0, 0.42), 1, 1)
	_add_label_variation(theme, &"StrongLabel", &"strong", 15, PARCHMENT)
	_add_label_variation(theme, &"SubtitleLabel", &"strong", 15, Color(0.863, 0.808, 0.690, 0.97))
	_add_label_variation(theme, &"KickerLabel", &"kicker", 12, Color(0.914, 0.784, 0.502, 0.97))
	_add_label_variation(theme, &"MutedLabel", &"body", 14, MUTED)


static func _add_label_variation(
	theme: Theme, variation: StringName, role: StringName, font_size: int, color: Color,
	shadow_color: Color = Color(0.0, 0.0, 0.0, 0.0), shadow_y: int = 0, shadow_outline: int = 0
) -> void:
	theme.set_type_variation(variation, &"Label")
	theme.set_font(&"font", variation, font(role))
	theme.set_font_size(&"font_size", variation, scale_font_size(font_size))
	theme.set_color(&"font_color", variation, color)
	apply_text_outline(theme, variation)
	if shadow_color.a > 0.0:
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
		"normal": double_rim_box(CRIMSON_DEEP, Color(0.86, 0.44, 0.38, 0.85), 8, 1, 18.0, 7.0, 2),
		"hover": double_rim_box(Color(0.40, 0.15, 0.13, 1.0), Color(1.0, 0.72, 0.66, 0.95), 8, 1, 18.0, 7.0, 2),
		"pressed": double_rim_box(Color(0.20, 0.075, 0.07, 1.0), Color(0.92, 0.58, 0.52, 0.90), 8, 1, 18.0, 7.0, 1),
		"disabled": double_rim_box(Color(0.15, 0.12, 0.11, 0.94), Color(0.56, 0.46, 0.44, 0.58), 8, 1, 18.0, 7.0, 1),
		"focus": focus_styles(),
	}
	var danger_colors: Dictionary = {
		"font_color": Color(0.965, 0.851, 0.831, 1.0),
		"font_hover_color": Color(1.0, 0.945, 0.933, 1.0),
		"font_pressed_color": Color(1.0, 0.851, 0.812, 1.0),
		"font_focus_color": Color(1.0, 0.945, 0.933, 1.0),
		"font_disabled_color": Color(0.82, 0.76, 0.74, 0.95),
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
	apply_text_outline(theme, variation)


static func _build_panel_variations(theme: Theme) -> void:
	theme.set_type_variation(&"CardPanel", &"PanelContainer")
	var card := bronze_frame_box(CARD, 10, 10, 3.0)
	theme.set_stylebox(&"panel", &"CardPanel", card)
	theme.set_type_variation(&"InsetPanel", &"PanelContainer")
	var inset := double_rim_box(INSET, Color(GOLD_RIM.r, GOLD_RIM.g, GOLD_RIM.b, 0.62), 8, 1, 0.0, 0.0, 1)
	theme.set_stylebox(&"panel", &"InsetPanel", inset)
	theme.set_type_variation(&"HudPanel", &"PanelContainer")
	# Zero content margins keep docked HUD panels at their exact authored size;
	# the inner gold hairline is drawn by SkirmishHudDecor on top of this 2 px
	# dark-bronze frame.
	var hud := bronze_frame_box(Color(PANEL.r, PANEL.g, PANEL.b, 0.96), 8, 10, 3.0)
	hud.content_margin_left = 0.0
	hud.content_margin_right = 0.0
	hud.content_margin_top = 0.0
	hud.content_margin_bottom = 0.0
	theme.set_stylebox(&"panel", &"HudPanel", hud)
	theme.set_type_variation(&"PillPanel", &"PanelContainer")
	var pill := double_rim_box(LEATHER_RAISED, Color(GOLD_RIM.r, GOLD_RIM.g, GOLD_RIM.b, 0.78), 10, 1, 10.0, 2.0, 1)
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
	var normal := double_rim_box(INPUT_BG, GOLD_RIM, 7, 1, 12.0, 10.0, 2)
	var focus := double_rim_box(Color(0.140, 0.096, 0.064, 1.0), BRASS_BRIGHT, 7, 2, 12.0, 10.0, 2)
	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
	apply_line_edit_outline(edit)


## Explicit overlay outline for LineEdits created by code (base theme already
## carries the same 2 px outline; overrides win over inherited theme colors).
static func apply_line_edit_outline(edit: LineEdit) -> void:
	if edit == null:
		return
	edit.add_theme_color_override("font_outline_color", OUTLINE)
	edit.add_theme_constant_override("outline_size", OUTLINE_SIZE)
