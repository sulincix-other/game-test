class_name HudThemeTokens
extends RefCounted
## Shared palette and StyleBox factory table for the procedural wood/leather
## skirmish HUD theme: warm walnut/leather fills, 2 px dark-bronze outer
## frames, brass/gold inner rims, warm drop shadows and parchment text.
## Presentation only; consumed by the command menu, minimap, decor overlay and
## the runtime HUD theme helper so every surface shares one visual language.

const WOOD_PANEL: Color = Color(0.129, 0.089, 0.059, 0.97)
const WOOD_PANEL_DEEP: Color = Color(0.094, 0.064, 0.043, 0.97)
const WOOD_BAR: Color = Color(0.071, 0.048, 0.033, 0.96)
const LEATHER_TILE: Color = Color(0.184, 0.128, 0.086, 1.0)
const LEATHER_TILE_HOVER: Color = Color(0.251, 0.180, 0.118, 1.0)
const LEATHER_TILE_PRESSED: Color = Color(0.310, 0.226, 0.130, 1.0)
const LEATHER_TILE_DISABLED: Color = Color(0.118, 0.092, 0.073, 0.95)
const LEATHER_TILE_ACTIVE: Color = Color(0.178, 0.208, 0.126, 1.0)
const LEATHER_TILE_RESEARCHED: Color = Color(0.143, 0.176, 0.106, 1.0)
const LEATHER_TILE_SELECTED: Color = Color(0.271, 0.204, 0.114, 1.0)
const LEATHER_FRAME: Color = Color(0.110, 0.076, 0.051, 0.95)
const LEATHER_FRAME_ACTIVE: Color = Color(0.145, 0.102, 0.066, 0.97)
const LEATHER_HEADER: Color = Color(0.169, 0.118, 0.079, 0.96)
const LEATHER_HEADER_ACTIVE: Color = Color(0.278, 0.204, 0.110, 0.98)
const LEATHER_ROW: Color = Color(0.118, 0.083, 0.056, 0.94)
const LEATHER_ROW_HOVER: Color = Color(0.204, 0.147, 0.094, 0.97)
const LEATHER_CHIP: Color = Color(0.153, 0.106, 0.072, 1.0)
const LEATHER_CHIP_HOVER: Color = Color(0.278, 0.204, 0.110, 1.0)
const LEATHER_CHIP_DISABLED: Color = Color(0.100, 0.079, 0.063, 0.86)

const LEATHER: Color = Color(0.204, 0.145, 0.098, 0.98)
const MOSS_BORDER: Color = Color(0.660, 0.850, 0.580, 0.90)
const BRONZE_OUTER: Color = Color(0.235, 0.153, 0.075, 1.0)
const BRONZE_OUTER_DEEP: Color = Color(0.157, 0.098, 0.047, 1.0)
const BRONZE_MID: Color = Color(0.545, 0.373, 0.173, 1.0)
const GOLD_RIM: Color = Color(0.824, 0.667, 0.376, 0.92)
const BRASS_RIM: Color = Color(0.824, 0.667, 0.376, 1.0)
const BRASS_BRIGHT: Color = Color(0.969, 0.863, 0.608, 1.0)
const GOLD_SOFT: Color = Color(0.914, 0.784, 0.502, 1.0)
const GOLD_GLOW: Color = Color(0.961, 0.800, 0.455, 0.34)
const GREEN_ACTIVE: Color = Color(0.451, 0.820, 0.560, 0.95)
const GREEN_ACTIVE_HOVER: Color = Color(0.560, 0.900, 0.640, 1.0)
const GREEN_RESEARCHED: Color = Color(0.580, 0.800, 0.460, 0.85)
const DANGER_BORDER: Color = Color(0.878, 0.420, 0.353, 0.92)
const DANGER_BG: Color = Color(0.231, 0.110, 0.086, 0.96)

const TEXT_MAIN: Color = Color(0.957, 0.933, 0.878, 1.0)
const TEXT_SOFT: Color = Color(0.855, 0.800, 0.686, 0.97)
const TEXT_MUTED: Color = Color(0.741, 0.686, 0.584, 0.95)
const TEXT_GOLD: Color = Color(0.969, 0.878, 0.639, 1.0)
const TEXT_DISABLED: Color = Color(0.627, 0.569, 0.478, 0.94)
const TEXT_GREEN: Color = Color(0.635, 0.914, 0.612, 1.0)
const SHADOW_WARM: Color = Color(0.020, 0.012, 0.008, 0.50)


## 2 px dark-bronze framed panel with a warm drop shadow and zero content
## margins so docked bands never inflate past their authored rects.
static func framed_panel_box(
	bg: Color, radius: int = 8, shadow_size: int = 10, shadow_y: float = 3.0,
	border_width: int = 2, border_color: Color = BRONZE_OUTER
) -> StyleBoxFlat:
	var box: StyleBoxFlat = WarsOfZurnaTheme.bronze_frame_box(
		bg, radius, shadow_size, shadow_y, border_color, border_width
	)
	return box


## Single-border box with an opaque dark-bronze outer ring (shadow) around an
## inner brass/gold border: double-layer rim without extra nodes.
static func rim_box(
	bg: Color, border: Color, radius: int = 6, border_width: int = 1,
	ring: int = 2, ring_color: Color = BRONZE_OUTER
) -> StyleBoxFlat:
	var box: StyleBoxFlat = WarsOfZurnaTheme.double_rim_box(
		bg, border, radius, border_width, 0.0, 0.0, ring, ring_color
	)
	return box


## Menu/panel surface: walnut fill, 2 px dark-bronze frame, soft drop shadow.
## Zero content margins keep the docked 1350x216 band at 1600x900 exact.
static func menu_panel_box() -> StyleBoxFlat:
	var box: StyleBoxFlat = framed_panel_box(WOOD_PANEL, 8, 8, 3.0)
	box.content_margin_left = 0.0
	box.content_margin_right = 0.0
	box.content_margin_top = 0.0
	box.content_margin_bottom = 0.0
	return box


## Minimap frame: walnut body, 2 px dark-bronze outer frame, warm drop shadow.
static func minimap_panel_box() -> StyleBoxFlat:
	var box: StyleBoxFlat = framed_panel_box(WOOD_PANEL_DEEP, 8, 14, 4.0)
	return box


## Tile box for command-menu grid tiles and list rows. StyleBoxFlat margins are
## taken verbatim; state colours carry the accent border (gold/green/dim).
static func tile_box(
	bg: Color, border: Color, radius: int = 7, border_width: int = 2,
	glow_color: Color = Color.TRANSPARENT, glow: int = 0,
	shadow_offset: Vector2 = Vector2.ZERO
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	style.shadow_color = glow_color if glow > 0 else SHADOW_WARM
	style.shadow_size = glow if glow > 0 else 3
	style.shadow_offset = Vector2(0.0, 1.0) if glow > 0 else shadow_offset
	return style


## Colour of the inner brass hairline drawn by [HudThemeFrameOverlay] for a
## tile state (matches the style key used by the command menu).
static func tile_inner_accent(normal_key: String) -> Color:
	match normal_key:
		"tile_active":
			return Color(GREEN_ACTIVE.r, GREEN_ACTIVE.g, GREEN_ACTIVE.b, 0.72)
		"tile_researched":
			return Color(GREEN_RESEARCHED.r, GREEN_RESEARCHED.g, GREEN_RESEARCHED.b, 0.62)
		"tile_disabled":
			return Color(BRONZE_MID.r, BRONZE_MID.g, BRONZE_MID.b, 0.42)
		"tile_selected", "tile_hover":
			return Color(BRASS_BRIGHT.r, BRASS_BRIGHT.g, BRASS_BRIGHT.b, 0.85)
		_:
			return Color(GOLD_SOFT.r, GOLD_SOFT.g, GOLD_SOFT.b, 0.50)


## Compact pager / icon chip box with double rim and tiny content margins.
static func chip_box(
	bg: Color, border: Color, radius: int = 4, margin_h: float = 2.0,
	margin_v: float = 0.0, ring: int = 1
) -> StyleBoxFlat:
	var box: StyleBoxFlat = rim_box(bg, border, radius, 1, ring)
	box.content_margin_left = margin_h
	box.content_margin_right = margin_h
	box.content_margin_top = margin_v
	box.content_margin_bottom = margin_v
	return box


## Flat status/health/progress bar background with a dark-bronze rim.
static func bar_track_box() -> StyleBoxFlat:
	var box: StyleBoxFlat = rim_box(WOOD_BAR, Color(BRASS_RIM.r, BRASS_RIM.g, BRASS_RIM.b, 0.42), 4, 1, 1)
	return box


## Flat bar fill box (rounded, no border).
static func bar_fill_box(fill: Color, radius: int = 3) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_border_width_all(0)
	box.set_corner_radius_all(radius)
	box.anti_aliasing = true
	return box


## Outer circle/rounded-square badge plate for resource icons (dark bronze rim,
## warm drop shadow). Pair with [resource_badge_inner_box].
static func resource_badge_outer_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = BRONZE_OUTER_DEEP
	box.border_color = Color(BRONZE_OUTER_DEEP.r, BRONZE_OUTER_DEEP.g, BRONZE_OUTER_DEEP.b, 1.0)
	box.set_border_width_all(1)
	box.set_corner_radius_all(8)
	box.anti_aliasing = true
	box.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
	box.shadow_size = 2
	box.shadow_offset = Vector2(0.0, 1.0)
	return box


## Inner leather well + thin brass ring that frames the resource icon glyph.
static func resource_badge_inner_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.247, 0.176, 0.112, 0.98)
	box.border_color = BRASS_RIM
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	box.anti_aliasing = true
	return box
