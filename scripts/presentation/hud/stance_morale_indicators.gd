class_name StanceMoraleIndicators
extends RefCounted
## HUD display helpers for stance and morale state visibility.
##
## Provides readable labels, colors, and status text for showing unit stance
## and morale states in the UI without depending on scene trees.

const STANCE_ICONS: Dictionary = {
	CombatStance.AGGRESSIVE: "🗡️",
	CombatStance.DEFEND: "🛡️",
	CombatStance.PATROL: "👁️",
	CombatStance.HOLD: "⏸️",
}

const MORALE_ICONS: Dictionary = {
	MoraleRules.STATE_STEADY: "✓",
	MoraleRules.STATE_SHAKEN: "⚠️",
	MoraleRules.STATE_ROUTED: "💔",
}

const STANCE_COLORS: Dictionary = {
	CombatStance.AGGRESSIVE: Color.RED,
	CombatStance.DEFEND: Color.BLUE,
	CombatStance.PATROL: Color.YELLOW,
	CombatStance.HOLD: Color.GRAY,
}

const MORALE_COLORS: Dictionary = {
	MoraleRules.STATE_STEADY: Color.GREEN,
	MoraleRules.STATE_SHAKEN: Color.YELLOW,
	MoraleRules.STATE_ROUTED: Color.RED,
}

const MORALE_THRESHOLDS: Array[int] = [0, 20, 45, 100]  # Routed, Shaken, Steady, Max


## Get display icon for a stance.
static func get_stance_icon(stance: StringName) -> String:
	return STANCE_ICONS.get(CombatStance.normalize(stance), "?")


## Get display icon for morale state.
static func get_morale_icon(morale_state: StringName) -> String:
	return MORALE_ICONS.get(morale_state, "?")


## Get display color for a stance.
static func get_stance_color(stance: StringName) -> Color:
	return STANCE_COLORS.get(CombatStance.normalize(stance), Color.WHITE)


## Get display color for morale state.
static func get_morale_color(morale_state: StringName) -> Color:
	return MORALE_COLORS.get(morale_state, Color.WHITE)


## Get readable stance label (capitalized).
static func get_stance_label(stance: StringName) -> String:
	return CombatStance.get_display_name(CombatStance.normalize(stance))


## Get readable morale state label.
static func get_morale_label(morale_state: StringName) -> String:
	match morale_state:
		MoraleRules.STATE_ROUTED:
			return "Routed"
		MoraleRules.STATE_SHAKEN:
			return "Shaken"
		_:
			return "Steady"


## Get morale as a percentage (0–100) suitable for health bar display.
static func get_morale_percent(morale_value: float) -> int:
	var clamped: float = MoraleRules.clamp_morale(morale_value)
	return int(clamped)


## Descriptive short status combining stance and morale (e.g., "Defend/Steady").
static func get_status_string(stance: StringName, morale_state: StringName) -> String:
	var stance_label: String = get_stance_label(stance)
	var morale_label: String = get_morale_label(morale_state)
	return "%s/%s" % [stance_label, morale_label]


## Descriptive long status with morale value (e.g., "Defend/Steady (75)").
static func get_status_string_verbose(stance: StringName, morale_value: float, morale_state: StringName = &"") -> String:
	var resolved_state: StringName = morale_state
	if not MoraleRules.STATES.has(morale_state):
		resolved_state = MoraleRules.get_state(morale_value)
	
	var status: String = get_status_string(stance, resolved_state)
	var percent: int = get_morale_percent(morale_value)
	return "%s (%d)" % [status, percent]


## Tooltip text for detailed unit status display.
static func get_tooltip_text(
	unit_name: String,
	stance: StringName,
	morale_value: float,
	morale_state: StringName = &"",
	in_formation: bool = false,
	nearby_allies: int = 0
) -> String:
	var resolved_state: StringName = morale_state
	if not MoraleRules.STATES.has(morale_state):
		resolved_state = MoraleRules.get_state(morale_value)
	
	var tooltip: String = "%s\n" % unit_name
	tooltip += "Stance: %s\n" % get_stance_label(stance)
	tooltip += "Morale: %d/100 (%s)\n" % [get_morale_percent(morale_value), get_morale_label(resolved_state)]
	
	if in_formation:
		tooltip += "Formation: Yes (%d allies)\n" % nearby_allies
	
	# Add warnings for critical states
	if resolved_state == MoraleRules.STATE_ROUTED:
		tooltip += "[Cannot act; recovering morale]"
	elif resolved_state == MoraleRules.STATE_SHAKEN:
		tooltip += "[Reduced effectiveness]"
	
	return tooltip.strip_edges()


## Bar color interpolation for morale display (green → yellow → red).
static func get_morale_bar_color(morale_value: float) -> Color:
	var percent: float = MoraleRules.clamp_morale(morale_value) / 100.0
	
	if percent >= 0.5:
		# Green to yellow (50–100)
		var t: float = (percent - 0.5) * 2.0
		return Color.GREEN.lerp(Color.YELLOW, 1.0 - t)
	else:
		# Yellow to red (0–50)
		var t: float = percent * 2.0
		return Color.YELLOW.lerp(Color.RED, 1.0 - t)


## Get penalty indicators for display (e.g., "-20% move" for routed).
static func get_penalty_indicators(morale_state: StringName) -> String:
	var modifiers: Dictionary = MoraleRules.get_unit_modifiers(0.0, morale_state)
	var speed_mult: float = float(modifiers.get("move_speed_multiplier", 1.0))
	var damage_mult: float = float(modifiers.get("damage_multiplier", 1.0))
	var can_act_flag: bool = bool(modifiers.get("can_act", true))
	
	var indicators: PackedStringArray = []
	
	if not can_act_flag:
		indicators.append("Cannot Act")
	
	var speed_penalty: float = (1.0 - speed_mult) * 100.0
	if speed_penalty > 0.1:
		indicators.append("-%d%% Speed" % int(speed_penalty))
	
	var damage_penalty: float = (1.0 - damage_mult) * 100.0
	if damage_penalty > 0.1:
		indicators.append("-%d%% Damage" % int(damage_penalty))
	
	return ", ".join(indicators) if indicators.size() > 0 else "Normal"
