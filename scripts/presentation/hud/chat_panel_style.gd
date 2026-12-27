class_name ChatPanelStyle
extends RefCounted
## Palette, sizes and stylebox factories for [ChatPanel].
##
## Split out of chat_panel.gd to keep the panel script under the project's
## per-file line budget. Brass/dark palette matches the HUD command menu.

const TOGGLE_SIZE: Vector2 = Vector2(62.0, 34.0)
const DEFAULT_PANEL_SIZE: Vector2 = Vector2(440.0, 252.0)
const SCREEN_MARGIN: float = 20.0
const LOG_FONT_SIZE: int = 13
const SMALL_FONT_SIZE: int = 10
const KEY_HINT_COLOR := Color(0.62, 0.68, 0.75, 0.72)

const PANEL_BG := Color(0.063, 0.082, 0.110, 0.96)
const PANEL_BORDER := Color(0.792, 0.635, 0.353, 0.62)
const LOG_BG := Color(0.035, 0.047, 0.067, 0.86)
const LOG_BORDER := Color(0.792, 0.635, 0.353, 0.22)
const CHIP_SELECTED_BG := Color(0.243, 0.208, 0.129, 1.0)
const CHIP_SELECTED_BORDER := Color(1.0, 0.878, 0.510, 1.0)
const CHIP_SELECTED_TEXT := Color(0.961, 0.855, 0.612, 1.0)
const CHIP_HOVER_BG := Color(0.157, 0.190, 0.239, 1.0)
const CHIP_NORMAL_BG := Color(0.086, 0.106, 0.137, 0.95)
const CHIP_NORMAL_BORDER := Color(0.792, 0.635, 0.353, 0.35)
const CHIP_NORMAL_TEXT := Color(0.729, 0.780, 0.839, 0.96)
const CHIP_DISABLED_BG := Color(0.063, 0.078, 0.102, 0.8)
const CHIP_DISABLED_BORDER := Color(0.45, 0.48, 0.52, 0.25)
const CHIP_DISABLED_TEXT := Color(0.45, 0.48, 0.52, 0.72)
const INPUT_BG := Color(0.071, 0.094, 0.125, 1.0)
const INPUT_BORDER := Color(0.792, 0.635, 0.353, 0.45)
const INPUT_FOCUS_BORDER := Color(0.961, 0.855, 0.612, 0.95)
const INPUT_TEXT := Color(0.945, 0.925, 0.875, 1.0)
const INPUT_PLACEHOLDER := Color(0.58, 0.63, 0.70, 0.85)
const INPUT_DISABLED_BG := Color(0.055, 0.068, 0.090, 0.85)
const OWN_NAME_COLOR := Color(0.961, 0.855, 0.612, 1.0)
const ALLY_NAME_COLOR := Color(0.451, 0.847, 0.722, 1.0)
const ENEMY_NAME_COLOR := Color(0.933, 0.522, 0.475, 1.0)
const SYSTEM_TEXT_COLOR := Color(0.835, 0.745, 0.518, 0.95)
const MESSAGE_TEXT_COLOR := Color(0.945, 0.925, 0.875, 1.0)
const OWN_MESSAGE_TEXT_COLOR := Color(0.980, 0.953, 0.875, 1.0)
const ALL_BADGE_BG := Color(0.137, 0.176, 0.227, 0.96)
const ALL_BADGE_TEXT := Color(0.749, 0.808, 0.875, 1.0)
const TEAM_BADGE_BG := Color(0.094, 0.239, 0.212, 0.96)
const TEAM_BADGE_TEXT := Color(0.522, 0.886, 0.780, 1.0)
const TOGGLE_BG := Color(0.086, 0.106, 0.137, 0.96)
const TOGGLE_BORDER := Color(0.792, 0.635, 0.353, 0.55)
const TOGGLE_HOVER_BG := Color(0.157, 0.190, 0.239, 1.0)
const TOGGLE_TEXT := Color(0.961, 0.855, 0.612, 1.0)
const BADGE_BG := Color(0.792, 0.353, 0.259, 1.0)
const BADGE_TEXT := Color(1.0, 0.953, 0.890, 1.0)
const NOTICE_COLOR := Color(0.933, 0.557, 0.447, 1.0)


## Flat stylebox with optional border, corner radius and content margins.
static func make_flat(bg: Color, border: Color, width: float = 0.0, radius: int = 4, margins: Vector4 = Vector4.ZERO) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(int(round(width)))
	style.set_corner_radius_all(radius)
	style.content_margin_left = margins.x
	style.content_margin_top = margins.y
	style.content_margin_right = margins.z
	style.content_margin_bottom = margins.w
	return style


## Outer floating window frame (dark fill, brass border, soft drop shadow).
static func panel_style() -> StyleBoxFlat:
	var style: StyleBoxFlat = make_flat(PANEL_BG, PANEL_BORDER, 1.0, 6)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	style.shadow_size = 10
	style.shadow_offset = Vector2(0.0, 3.0)
	return style


static func chip_margins() -> Vector4:
	return Vector4(12, 4, 12, 5)
