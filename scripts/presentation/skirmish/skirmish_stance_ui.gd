class_name SkirmishStanceUi
extends RefCounted
## Pure presentation helpers for the combat-stance tiles in the shared HUD.
##
## Stance ids, labels and cycle order come from [CombatStance]; tooltips use
## the real [CombatStanceRules] radii. Gameplay stays in the authoritative
## world (`request_set_stance`/`get_unit_stance`); the HUD only emits intents
## and hides stance tiles when the world does not expose those APIs.

const STANCE_ORDER: Array[StringName] = CombatStance.ALL_STANCES
const ICON_KEYS: Dictionary = {
	CombatStance.AGGRESSIVE: &"stance.aggressive",
	CombatStance.DEFEND: &"stance.defend",
	CombatStance.PATROL: &"stance.patrol",
}
const MIXED_LABEL: String = "Mixed"
const STANCE_HINTS: Dictionary = {
	CombatStance.AGGRESSIVE: "Click to set stance",
	CombatStance.DEFEND: "Click to set stance",
	CombatStance.PATROL: "Click to set stance",
}


## True when [param world] exposes the authoritative stance request/read API.
static func world_supports_stances(world: Variant) -> bool:
	if world == null or typeof(world) != TYPE_OBJECT or not is_instance_valid(world):
		return false
	return world.has_method("request_set_stance") and world.has_method("get_unit_stance")


## Behavior description for [param stance] using the live rule constants.
static func describe_stance(stance: StringName) -> String:
	var normalized: StringName = CombatStance.normalize(stance)
	var aggro: int = int(roundf(CombatStanceRules.DEFAULT_AGGRO_RADIUS))
	match normalized:
		CombatStance.DEFEND:
			var leash: int = int(roundf(CombatStanceRules.DEFAULT_DEFEND_LEASH_RADIUS))
			return (
				"Defend: holds its guard post, engages enemies within %d m of the post and chases up to %d m, then returns. Auto-retaliates when attacked."
				% [aggro, leash]
			)
		CombatStance.PATROL:
			var leash: int = int(roundf(CombatStanceRules.DEFAULT_PATROL_LEASH_RADIUS))
			return (
				"Patrol: loops between patrol points, engages enemies on the way with a %d m leash and resumes patrolling. Auto-retaliates when attacked."
				% [leash]
			)
	return (
		"Aggressive: auto-attacks and chases enemies within %d m with no leash. Auto-retaliates when attacked."
		% aggro
	)


## Tile tooltip for one stance tile, including the live cycle hotkey.
static func get_stance_tooltip(stance: StringName, cycle_key: String = "V") -> String:
	var description: String = describe_stance(stance)
	if cycle_key.is_empty():
		return description
	return "%s Press %s to cycle stance." % [description, cycle_key]


## Stance tiles for the Orders tab. [param current_stance] is the active stance
## (or &"" for mixed / unknown selections); active tile is marked "selected".
static func build_stance_tiles(
	current_stance: StringName, cycle_key: String = "V", cycle_supported: bool = true
) -> Array[Dictionary]:
	var tiles: Array[Dictionary] = []
	var active: StringName = (
		current_stance if CombatStance.is_valid(current_stance) else &""
	)
	for stance: StringName in STANCE_ORDER:
		var is_active: bool = stance == active
		var display_name: String = CombatStance.get_display_name(stance)
		var badge: String = "●" if is_active else (cycle_key if cycle_supported else "")
		var state_text: String = "Active stance" if is_active else "Click to set stance"
		if cycle_supported and not cycle_key.is_empty():
			state_text = "%s  ·  %s cycles" % [state_text, cycle_key]
		tiles.append({
			"id": "stance:%s" % String(stance),
			"action": &"stance",
			"icon_key": ICON_KEYS.get(stance, &"stance.aggressive") as StringName,
			"name": display_name,
			"meta": {"stance": stance},
			"cost": {},
			"state": "selected" if is_active else "normal",
			"dim": false,
			"disabled": false,
			"badge": badge,
			"tooltip": get_stance_tooltip(stance, cycle_key if cycle_supported else ""),
			"state_text": state_text,
			"hint": "%s cycles" % cycle_key if cycle_supported else "",
		})
	return tiles


## Detail caption for the stance block ("Stance: Defend" / "Mixed stances").
static func format_stance_caption(stance: StringName) -> String:
	if not CombatStance.is_valid(stance):
		return "Stances: %s — click a tile or press the cycle key" % MIXED_LABEL
	return "Stance: %s" % CombatStance.get_display_name(stance)
