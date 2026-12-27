class_name TeamColors
extends RefCounted
## Presentation-only team palette shared by units, buildings and heroes.
##
## Player 1 is blue, player 2 is red, everything else (neutral / nature / 0) is
## gray. This file never touches gameplay state; it only maps owner ids and
## base colors to display colors.

const PLAYER_ID: int = 1
const ENEMY_ID: int = 2

const PLAYER_COLOR: Color = Color("#3f7fbf")
const ENEMY_COLOR: Color = Color("#c0453a")
const NEUTRAL_COLOR: Color = Color("#8a8a8a")

const DARK_AMOUNT: float = 0.32
const LIGHT_AMOUNT: float = 0.28


## Returns the team color for [param player_id]. Unknown ids map to neutral.
static func get_team_color(player_id: int) -> Color:
	if player_id == PLAYER_ID:
		return PLAYER_COLOR
	if player_id == ENEMY_ID:
		return ENEMY_COLOR
	return NEUTRAL_COLOR


## Darker shade of [param color], used for accent trim while preserving alpha.
static func get_team_dark(color: Color) -> Color:
	return color.darkened(DARK_AMOUNT)


## Lighter shade of [param color], used for highlights while preserving alpha.
static func get_team_light(color: Color) -> Color:
	return color.lightened(LIGHT_AMOUNT)


## Human-readable team label for UI and debug overlays.
static func get_team_label(player_id: int) -> String:
	if player_id == PLAYER_ID:
		return "Blue"
	if player_id == ENEMY_ID:
		return "Red"
	return "Neutral"
