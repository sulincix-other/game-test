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
