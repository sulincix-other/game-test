class_name AccessibilityPalette
extends RefCounted
## Colorblind-safe palette and non-color cue helpers (static API).
##
## Reads [GameSettings] `colorblind_mode` (0 off, 1 deuteranopia, 2 protanopia,
## 3 tritanopia, 4 high contrast). Every helper accepts an optional explicit
## [param mode] so pure logic stays testable without touching settings.
## Palettes are Okabe-Ito inspired (blue/orange, sky/amber, teal/magenta) and
## high-contrast white/amber; non-color cues (team shapes, validity glyphs and
## hatch pattern) are enabled whenever the mode is not OFF.

const MODE_OFF: int = GameSettings.COLORBLIND_OFF
const MODE_DEUTERANOPIA: int = GameSettings.COLORBLIND_DEUTERANOPIA
const MODE_PROTANOPIA: int = GameSettings.COLORBLIND_PROTANOPIA
const MODE_TRITANOPIA: int = GameSettings.COLORBLIND_TRITANOPIA
const MODE_HIGH_CONTRAST: int = GameSettings.COLORBLIND_HIGH_CONTRAST

## Team colors by mode, team id 1..4. Team 1 = blue/cyan side, team 2 = red/
## orange side in every palette, re-tuned per color-vision deficiency.
const TEAM_PALETTES: Dictionary = {
	MODE_OFF: {
		1: Color(0.294, 0.565, 0.902, 1.0),
		2: Color(0.780, 0.240, 0.200, 1.0),
		3: Color(0.451, 0.847, 0.722, 1.0),
		4: Color(0.655, 0.545, 0.925, 1.0),
	},
	MODE_DEUTERANOPIA: {
		1: Color(0.000, 0.447, 0.698, 1.0),
		2: Color(0.902, 0.624, 0.000, 1.0),
		3: Color(0.337, 0.706, 0.914, 1.0),
		4: Color(0.800, 0.475, 0.655, 1.0),
	},
	MODE_PROTANOPIA: {
		1: Color(0.337, 0.706, 0.914, 1.0),
		2: Color(0.941, 0.894, 0.259, 1.0),
		3: Color(0.000, 0.620, 0.451, 1.0),
		4: Color(0.902, 0.624, 0.000, 1.0),
	},
	MODE_TRITANOPIA: {
		1: Color(0.000, 0.620, 0.451, 1.0),
		2: Color(0.800, 0.475, 0.655, 1.0),
		3: Color(0.337, 0.706, 0.914, 1.0),
		4: Color(0.902, 0.624, 0.000, 1.0),
	},
	MODE_HIGH_CONTRAST: {
		1: Color(1.000, 1.000, 1.000, 1.0),
		2: Color(1.000, 0.760, 0.000, 1.0),
		3: Color(0.400, 0.900, 1.000, 1.0),
		4: Color(1.000, 0.450, 0.700, 1.0),
	},
}

const TEAM_SHAPES: Dictionary = {
	1: "circle", 2: "triangle", 3: "square", 4: "diamond",
}
const SHAPE_GLYPHS: Dictionary = {
	"circle": "●", "triangle": "▲", "square": "■", "diamond": "◆",
}

## Selection ring cue: friendly selection stays warm gold ("beam"), enemy
## selection uses the enemy palette color. Colorblind modes add a double ring
## for friendly and a dashed ring for enemy so the two never rely on hue alone.
const SELECTION_FRIENDLY_COLOR: Color = Color(1.000, 0.950, 0.760, 1.0)
const SELECTION_OFF_COLOR: Color = Color("#f2cf63")
const SELECTION_PATTERN_OFF: String = "solid"
const SELECTION_PATTERN_FRIENDLY: String = "double"
const SELECTION_PATTERN_ENEMY: String = "dashed"

## Minimum WCAG contrast ratio targeted by UI contrast helpers/tests.
const MIN_TEXT_CONTRAST: float = 4.5

## Validity cue colors: valid = friendly/green-ish, invalid = warm/red-ish.
const VALIDITY_PALETTES: Dictionary = {
	MODE_OFF: {
		true: Color(0.450, 0.820, 0.420, 1.0),
		false: Color(0.900, 0.350, 0.300, 1.0),
	},
	MODE_DEUTERANOPIA: {
		true: Color(0.150, 0.560, 0.950, 1.0),
		false: Color(0.960, 0.620, 0.050, 1.0),
	},
	MODE_PROTANOPIA: {
		true: Color(0.150, 0.640, 0.940, 1.0),
		false: Color(0.980, 0.760, 0.100, 1.0),
	},
	MODE_TRITANOPIA: {
		true: Color(0.050, 0.700, 0.560, 1.0),
		false: Color(0.900, 0.360, 0.620, 1.0),
	},
	MODE_HIGH_CONTRAST: {
		true: Color(0.300, 0.880, 1.000, 1.0),
		false: Color(1.000, 0.700, 0.000, 1.0),
	},
}

## Result cue colors (win/loss/draw) per mode.
const RESULT_PALETTES: Dictionary = {
	MODE_OFF: {
		&"win": Color(0.843, 0.871, 0.506, 1.0),
		&"loss": Color(0.902, 0.361, 0.318, 1.0),
		&"draw": Color(0.949, 0.855, 0.600, 1.0),
	},
	MODE_DEUTERANOPIA: {
		&"win": Color(0.337, 0.706, 0.914, 1.0),
		&"loss": Color(0.902, 0.624, 0.000, 1.0),
		&"draw": Color(0.900, 0.900, 0.900, 1.0),
	},
	MODE_PROTANOPIA: {
		&"win": Color(0.337, 0.706, 0.914, 1.0),
		&"loss": Color(0.941, 0.894, 0.259, 1.0),
		&"draw": Color(0.900, 0.900, 0.900, 1.0),
	},
	MODE_TRITANOPIA: {
		&"win": Color(0.000, 0.620, 0.451, 1.0),
		&"loss": Color(0.800, 0.475, 0.655, 1.0),
		&"draw": Color(0.900, 0.900, 0.900, 1.0),
	},
	MODE_HIGH_CONTRAST: {
		&"win": Color(0.200, 0.900, 1.000, 1.0),
		&"loss": Color(1.000, 0.740, 0.000, 1.0),
		&"draw": Color(1.000, 1.000, 1.000, 1.0),
	},
}


## Active palette mode from GameSettings (sanitized 0..4).
static func get_active_mode() -> int:
	return normalize_mode(GameSettings.get_value(&"colorblind_mode"))


## Clamps arbitrary input to a valid mode id.
static func normalize_mode(mode: Variant) -> int:
	if typeof(mode) == TYPE_INT or typeof(mode) == TYPE_FLOAT:
		return clampi(int(mode), MODE_OFF, MODE_HIGH_CONTRAST)
	return MODE_OFF


## [param mode] or the active GameSettings mode when negative.
static func _resolve_mode(mode: int) -> int:
	return normalize_mode(mode) if mode >= 0 else get_active_mode()


## True when non-color cues (shapes, glyphs, hatch patterns) are active.
static func cues_enabled(mode: int = -1) -> bool:
	return _resolve_mode(mode) != MODE_OFF


## Team color for [param team_id] (1..4, wrapped) under [param mode].
static func team_color(team_id: int, mode: int = -1) -> Color:
	var resolved: int = _resolve_mode(mode)
	var palette: Dictionary = TEAM_PALETTES.get(resolved, TEAM_PALETTES[MODE_OFF]) as Dictionary
	var slot: int = posmod(team_id - 1, 4) + 1
	return palette.get(slot, palette[2]) as Color


## Shape token for [param team_id]: "circle", "triangle", "square", "diamond".
static func team_shape(team_id: int) -> String:
	var slot: int = posmod(team_id - 1, 4) + 1
	return String(TEAM_SHAPES.get(slot, "circle"))


## Non-color glyph for [param team_id] ("" when cues are off).
static func team_glyph(team_id: int, mode: int = -1) -> String:
	if not cues_enabled(mode):
		return ""
	return String(SHAPE_GLYPHS.get(team_shape(team_id), "●"))


## Validity color for placement/order feedback (valid vs invalid).
static func validity_color(valid: bool, mode: int = -1) -> Color:
	var resolved: int = _resolve_mode(mode)
	var palette: Dictionary = VALIDITY_PALETTES.get(resolved, VALIDITY_PALETTES[MODE_OFF]) as Dictionary
	return palette.get(valid, palette[true]) as Color


## Pattern token for validity cues: invalid uses a hatched pattern when cues
## are enabled so the cue does not rely on hue alone.
static func validity_pattern(valid: bool, mode: int = -1) -> String:
	if valid or not cues_enabled(mode):
		return "solid"
	return "hatched"


## Glyph for validity cues ("✓" / "✕" when cues are enabled, else "").
static func validity_glyph(valid: bool, mode: int = -1) -> String:
	if not cues_enabled(mode):
		return ""
	return "✓" if valid else "✕"


## Normalizes a result name to "win", "loss" or "draw".
static func normalize_outcome(outcome: StringName) -> StringName:
	var key: String = String(outcome).to_lower()
	if key == "win" or key == "victory":
		return &"win"
	if key == "loss" or key == "defeat":
		return &"loss"
	return &"draw"


## Result color for "win" / "loss" / "draw" under [param mode].
static func result_color(outcome: StringName, mode: int = -1) -> Color:
	var resolved: int = _resolve_mode(mode)
	var palette: Dictionary = RESULT_PALETTES.get(resolved, RESULT_PALETTES[MODE_OFF]) as Dictionary
	return palette.get(normalize_outcome(outcome), palette[&"draw"]) as Color


## Glyph cue matching [method result_color] ("✓"/"✕"/"=" when cues are on).
static func result_glyph(outcome: StringName, mode: int = -1) -> String:
	if not cues_enabled(mode):
		return ""
	match normalize_outcome(outcome):
		&"win":
			return "✓"
		&"loss":
			return "✕"
	return "="


## Selection ring color. Off mode keeps the original gold single ring for every
## entity; cue modes keep friendly gold and color enemy selections with the
## enemy team palette color.
static func selection_color(is_friendly: bool, mode: int = -1) -> Color:
	var resolved: int = _resolve_mode(mode)
	if resolved == MODE_OFF:
		return SELECTION_OFF_COLOR
	if is_friendly:
		return SELECTION_FRIENDLY_COLOR
	return team_color(2, resolved)


## Selection ring pattern token: "solid" (off), "double" (friendly, cues on)
## or "dashed" (enemy, cues on).
static func selection_pattern(is_friendly: bool, mode: int = -1) -> String:
	if not cues_enabled(mode):
		return SELECTION_PATTERN_OFF
	return SELECTION_PATTERN_FRIENDLY if is_friendly else SELECTION_PATTERN_ENEMY


## Number of concentric rings drawn for a selection cue (2 for friendly when
## cues are enabled, otherwise 1).
static func selection_ring_count(is_friendly: bool, mode: int = -1) -> int:
	if cues_enabled(mode) and is_friendly:
		return 2
	return 1


## Ground marker shape token for a team ("circle"/"triangle"/"square"/
## "diamond") or "" when cues are off (normal mode keeps plain discs).
static func marker_shape(team_id: int, mode: int = -1) -> String:
	if not cues_enabled(mode):
		return ""
	return team_shape(team_id)


## Minimap blip shape token. Off mode keeps the legacy shapes (unit circle,
## building square, resource diamond). Cue modes give own/enemy units and
## buildings distinct silhouettes: circle, square, triangle, cross; resources
## stay small diamonds and objectives stay lettered rings.
static func minimap_blip_shape(kind: StringName, friendly: bool, mode: int = -1) -> String:
	match kind:
		&"resource":
			return "diamond"
		&"objective":
			return "ring"
		&"building":
			if not cues_enabled(mode):
				return "square"
			return "square" if friendly else "cross"
		_:
			if not cues_enabled(mode):
				return "circle"
			return "circle" if friendly else "triangle"


## Minimap blip color. Off mode keeps the original minimap constants; cue modes
## reuse the team palette (buildings slightly lightened for hierarchy).
static func minimap_blip_color(kind: StringName, friendly: bool, mode: int = -1) -> Color:
	var resolved: int = _resolve_mode(mode)
	if resolved == MODE_OFF:
		if kind == &"building":
			return Color("#5a9be0") if friendly else Color("#e0645a")
		return Color("#3f7fbf") if friendly else Color("#c0453a")
	var base: Color = team_color(1 if friendly else 2, resolved)
	if kind == &"building":
		var lighter: Color = base.lightened(0.18)
		return lighter if not lighter.is_equal_approx(base) else base.darkened(0.16)
	return base


## Extra owner shape token for objective markers ("" when cues are off).
static func objective_shape(owner_team: int, mode: int = -1) -> String:
	if not cues_enabled(mode):
		return ""
	if owner_team <= 0:
		return "circle"
	return team_shape(owner_team)


## Relative luminance (WCAG 2.1) of an sRGB color.
static func relative_luminance(color: Color) -> float:
	var channels: Array[float] = [color.r, color.g, color.b]
	var linear: Array[float] = []
	for value: float in channels:
		linear.append(value / 12.92 if value <= 0.03928 else pow((value + 0.055) / 1.055, 2.4))
	return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]


## WCAG contrast ratio between two opaque colors (1.0..21.0).
static func contrast_ratio(first: Color, second: Color) -> float:
	var first_lum: float = relative_luminance(first)
	var second_lum: float = relative_luminance(second)
	var lighter: float = maxf(first_lum, second_lum)
	var darker: float = minf(first_lum, second_lum)
	return (lighter + 0.05) / (darker + 0.05)


const READABLE_DARK: Color = Color(0.05, 0.06, 0.08, 1.0)
const READABLE_LIGHT: Color = Color(1.0, 1.0, 1.0, 1.0)


## Picks a readable dark or light foreground for [param background].
static func readable_on(background: Color, dark: Color = READABLE_DARK, light: Color = READABLE_LIGHT) -> Color:
	return dark if contrast_ratio(dark, background) >= contrast_ratio(light, background) else light


## Toast text color for normal/error feedback under [param mode].
static func toast_color(is_error: bool, mode: int = -1) -> Color:
	return validity_color(not is_error, mode)


## Toast cue glyph: "✕" for errors always; "●" for normal messages only when a
## colorblind cue palette is active ("" otherwise).
static func toast_glyph(is_error: bool, mode: int = -1) -> String:
	if is_error:
		return "✕"
	if not cues_enabled(mode):
		return ""
	return String(SHAPE_GLYPHS["circle"])
