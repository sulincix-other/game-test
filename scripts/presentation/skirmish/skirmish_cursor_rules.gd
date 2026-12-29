class_name SkirmishCursorRules
extends RefCounted
## Pure, presentation-only rules that pick the context cursor for the entity
## under the mouse and the current selection. No scene-tree access, no world
## mutation: the controller fills a [CursorContext] from read-only queries and
## asks [method resolve] for the semantic cursor id.
##
## Priority (first match wins):
##   1. hero mode          -> sword over a valid aim target, else default
##   2. commands disabled  -> default (pause, match over, hero mode lock)
##   3. UI hovered         -> default (HUD, command menu, minimap, tooltips)
##   4. build placement    -> hammer when the ghost/chain is valid, else not-allowed
##   5. own units selected -> worker jobs / attack on hovered target / transport
##                            embark (land units over an own ship) or landing
##                            (ships with cargo over a valid shore / own Dock)
##   6. own buildings only -> rally flag over valid ground when every selected
##                            building can store a rally point
##   7. otherwise          -> default

const CURSOR_DEFAULT: StringName = &"default"
const CURSOR_GATHER_WOOD: StringName = &"gather_wood"
const CURSOR_GATHER_STONE: StringName = &"gather_stone"
const CURSOR_GATHER_FOOD: StringName = &"gather_food"
const CURSOR_CARRY: StringName = &"carry"
const CURSOR_ATTACK: StringName = &"attack"
const CURSOR_BUILD: StringName = &"build"
const CURSOR_DELIVER: StringName = &"deliver"
const CURSOR_RALLY: StringName = &"rally"
const CURSOR_EMBARK: StringName = &"embark"
const CURSOR_LAND: StringName = &"land"
const CURSOR_DEMOLISH: StringName = &"demolish"
const CURSOR_INVALID: StringName = &"invalid"

## Player-facing status hint shown by the HUD for contextual transport cursors.
const HINT_EMBARK: String = "Right-click ship to embark"
const HINT_LAND: String = "Right-click shore, Dock or ford to land"
const HINT_SHIP_FULL: String = "Ship is full — no free transport slots"
const HINT_NO_LANDING: String = "No land spot — right-click shore, own Dock or ford within 2.6 m"

## Every semantic cursor id in display order (default first).
const ALL_CURSORS: Array[StringName] = [
	CURSOR_DEFAULT, CURSOR_GATHER_WOOD, CURSOR_GATHER_STONE, CURSOR_GATHER_FOOD,
	CURSOR_CARRY, CURSOR_ATTACK, CURSOR_BUILD, CURSOR_DELIVER, CURSOR_RALLY,
	CURSOR_EMBARK, CURSOR_LAND, CURSOR_DEMOLISH, CURSOR_INVALID,
]

## Entity kinds as reported by the Skirmish world contract.
const KIND_UNIT: StringName = &"unit"
const KIND_BUILDING: StringName = &"building"
const KIND_RESOURCE_NODE: StringName = &"resource_node"

## Resource node kinds grouped by the worker tool they need (HarvestState.ALL_KINDS).
const WOOD_NODE_KINDS: Array[StringName] = [&"tree", &"wood", &"logs"]
const STONE_NODE_KINDS: Array[StringName] = [&"stone", &"gold", &"iron"]
const FOOD_NODE_KINDS: Array[StringName] = [&"berry", &"fish", &"deer", &"boar", &"sheep"]


## Typed snapshot of everything [method resolve] needs to pick a cursor.
class CursorContext extends RefCounted:
	## False while paused, after match end, in menus or hero mode.
	var commands_enabled: bool = true
	## True while a HUD Control (panel, button, minimap, tooltip) is under the mouse.
	var ui_hovered: bool = false
	## True while the third-person hero camera owns the view.
	var hero_mode: bool = false
	## True when hero mode currently has a hostile in the attack aim cone.
	var hero_aim_enemy: bool = false
	## True while a building ghost is being placed.
	var build_mode: bool = false
	## Ghost/chain validity reported by the build placer for the current mouse.
	var build_valid: bool = false
	## Active one-shot command mode (SkirmishCommandInput.MODE_*), empty when none.
	var command_mode: StringName = &""
	## True while hovering a completed neutral bridge/ditch Workers can dismantle.
	var hover_demolishable: bool = false
	## Selection roles (own entities only).
	var own_unit_count: int = 0
	var own_worker_count: int = 0
	var own_building_count: int = 0
	## Distinct non-empty cargo kinds carried by the selected own workers.
	var carried_kinds: Array[StringName] = []
	## Transport selection split: own naval units vs own land units selected.
	var selected_land_unit_count: int = 0
	var selected_ship_count: int = 0
	## True when at least one selected own ship is carrying passengers.
	var selected_ship_has_cargo: bool = false
	## Hovered own ship facts (embark target for selected land units).
	var hover_own_ship: bool = false
	var hover_ship_free_slots: int = 0
	## True when the hovered ground / own Dock is a valid landing for a selected
	## ship with cargo (filled from read-only validate_ship_landing).
	var hover_landing_valid: bool = false
	## True when a loaded ship-only selection hovers dry land / an own Dock that
	## is not a valid landing spot (too far, blocked or invalid Dock).
	var hover_landing_blocked: bool = false
	## Every selected own building can receive a rally point (constructed producer,
	## homogeneous land/naval group); the controller also requires no own units.
	var rally_ready: bool = false
	## True when the selected producers are naval-only (rally needs open water).
	var rally_naval: bool = false
	## True when the mouse ray hits valid ground for a rally point.
	var ground_valid: bool = true
	## Hovered entity facts (all neutral defaults mean "nothing hovered").
	var hover_kind: StringName = &""
	var hover_visible: bool = true
	var hover_owned: bool = false
	var hover_enemy: bool = false
	var hover_resource_kind: StringName = &""
	var hover_resource_gatherable: bool = false
	var hover_resource_live_sheep: bool = false
	var hover_building_incomplete: bool = false
	var hover_building_field_ready: bool = false
	var hover_building_dropoff: bool = false
	var hover_dropoff_kinds: Array[StringName] = []


## True when [param cursor_id] is one of [constant ALL_CURSORS].
static func is_known_cursor(cursor_id: StringName) -> bool:
	return ALL_CURSORS.has(cursor_id)


## Resolves the semantic cursor id for [param context] (see class docs for order).
static func resolve(context: CursorContext) -> StringName:
	if context == null:
		return CURSOR_DEFAULT
	if context.hero_mode:
		if context.hero_aim_enemy and context.commands_enabled:
			return CURSOR_ATTACK
		return CURSOR_DEFAULT
	if not context.commands_enabled:
		return CURSOR_DEFAULT
	if context.ui_hovered:
		return CURSOR_DEFAULT
	if context.build_mode:
		return CURSOR_BUILD if context.build_valid else CURSOR_INVALID
	if context.command_mode == &"demolish":
		return CURSOR_DEMOLISH if context.hover_demolishable else CURSOR_INVALID
	if context.command_mode == &"carry_sheep":
		return CURSOR_CARRY if _is_carry_target(context) else CURSOR_INVALID
	if context.own_unit_count > 0:
		return _resolve_unit_command(context)
	if context.own_building_count > 0 and context.rally_ready:
		if context.hover_kind == &"" and context.ground_valid:
			return CURSOR_RALLY
		return CURSOR_DEFAULT
	return CURSOR_DEFAULT


## Cursor for hovering [param kind] with workers selected (gather family).
static func resource_cursor_for_kind(kind: StringName) -> StringName:
	if WOOD_NODE_KINDS.has(kind):
		return CURSOR_GATHER_WOOD
	if STONE_NODE_KINDS.has(kind):
		return CURSOR_GATHER_STONE
	if FOOD_NODE_KINDS.has(kind):
		return CURSOR_GATHER_FOOD
	return CURSOR_DEFAULT


## True when a worker carrying [param carried_kind] can unload at a drop-off
## whose definition lists [param dropoff_kinds] (mirrors request_deliver_resources).
static func dropoff_accepts(dropoff_kinds: Array[StringName], carried_kind: StringName) -> bool:
	if carried_kind == &"":
		return false
	return dropoff_kinds.has(carried_kind)


## True when at least one selected worker carries cargo and EVERY carried kind
## is accepted by the hovered drop-off (the world rejects the whole batch
## atomically on an incompatible kind).
static func can_deliver_cargo(
	dropoff_kinds: Array[StringName], carried_kinds: Array[StringName]
) -> bool:
	if dropoff_kinds.is_empty() or carried_kinds.is_empty():
		return false
	for kind: StringName in carried_kinds:
		if not dropoff_accepts(dropoff_kinds, kind):
			return false
	return true


## True when [param definition] trains at least one unit and every trained unit
## is naval (same rule as SkirmishWorld._is_naval_producer, read-only).
static func is_naval_producer(definition: Variant, world: Variant) -> bool:
	var trains: Array = _definition_trains(definition)
	if trains.is_empty():
		return false
	if world == null or typeof(world) != TYPE_OBJECT or not is_instance_valid(world):
		return false
	if not world.has_method("get_unit_definition"):
		return false
	for raw_id: Variant in trains:
		var unit_definition: Variant = world.call("get_unit_definition", StringName(raw_id))
		if unit_definition == null or typeof(unit_definition) != TYPE_OBJECT:
			return false
		if not unit_definition.has_method("is_naval") or not bool(unit_definition.call("is_naval")):
			return false
	return true


## True when [param definition] trains at least one unit.
static func is_producer_definition(definition: Variant) -> bool:
	return not _definition_trains(definition).is_empty()


## True when every selected own unit is a ship (and at least one is selected).
static func is_ship_only_selection(context: CursorContext) -> bool:
	return (
		context.selected_ship_count > 0
		and context.selected_ship_count == context.own_unit_count
	)


## Player-facing HUD hint for the resolved transport cursor ("" otherwise).
## The full-ship case resolves to the invalid cursor but still explains why.
static func resolve_hint(context: CursorContext, cursor_id: StringName) -> String:
	if context != null and context.command_mode == &"demolish":
		if cursor_id == CURSOR_DEMOLISH:
			return "Dismantle: left-click to send Workers — right-click / Esc cancels"
		return "Dismantle: click a completed neutral bridge or ditch — right-click / Esc cancels"
	if context != null and context.command_mode == &"carry_sheep":
		if cursor_id == CURSOR_CARRY:
			return "Carry sheep: left-click to send a Worker — right-click / Esc cancels"
		return "Carry sheep: click a live sheep — right-click / Esc cancels"
	if cursor_id == CURSOR_DEMOLISH:
		return "Right-click to dismantle with Workers"
	if cursor_id == CURSOR_EMBARK:
		return HINT_EMBARK
	if cursor_id == CURSOR_LAND:
		return HINT_LAND
	if (
		cursor_id == CURSOR_INVALID and context != null and context.hover_visible
		and context.hover_owned and context.hover_own_ship
		and context.selected_land_unit_count > 0 and context.hover_ship_free_slots <= 0
	):
		return HINT_SHIP_FULL
	if (
		cursor_id == CURSOR_DEFAULT and context != null
		and context.hover_landing_blocked and context.selected_ship_has_cargo
		and is_ship_only_selection(context)
	):
		return HINT_NO_LANDING
	return ""


static func _resolve_unit_command(context: CursorContext) -> StringName:
	var ships_only: bool = is_ship_only_selection(context)
	match context.hover_kind:
		KIND_RESOURCE_NODE:
			if ships_only:
				return CURSOR_DEFAULT
			return _resolve_resource_hover(context)
		KIND_BUILDING:
			if ships_only:
				if context.hover_visible and context.hover_owned and context.hover_landing_valid:
					return CURSOR_LAND
				return CURSOR_DEFAULT
			return _resolve_building_hover(context)
		KIND_UNIT:
			if context.hover_visible and context.hover_enemy:
				return CURSOR_ATTACK
			if (
				context.hover_visible and context.hover_owned and context.hover_own_ship
				and context.selected_land_unit_count > 0
			):
				if context.hover_ship_free_slots > 0:
					return CURSOR_EMBARK
				return CURSOR_INVALID
			return CURSOR_DEFAULT
	if (
		ships_only and context.hover_kind == &"" and context.selected_ship_has_cargo
		and context.hover_landing_valid and context.ground_valid
	):
		return CURSOR_LAND
	return CURSOR_DEFAULT


static func _resolve_resource_hover(context: CursorContext) -> StringName:
	if context.own_worker_count <= 0 or not context.hover_visible:
		return CURSOR_DEFAULT
	# Live sheep: right-click slaughters (food cursor); carrying is the
	# explicit Carry Sheep target mode.
	if not context.hover_resource_gatherable:
		return CURSOR_DEFAULT
	return resource_cursor_for_kind(context.hover_resource_kind)


static func _is_carry_target(context: CursorContext) -> bool:
	return (
		context.own_worker_count > 0 and context.hover_kind == KIND_RESOURCE_NODE
		and context.hover_visible and context.hover_resource_live_sheep
	)


static func _resolve_building_hover(context: CursorContext) -> StringName:
	if not context.hover_visible:
		return CURSOR_DEFAULT
	if context.hover_demolishable and context.own_worker_count > 0:
		return CURSOR_DEMOLISH
	if context.hover_owned:
		if context.own_worker_count <= 0:
			return CURSOR_DEFAULT
		if context.hover_building_incomplete:
			return CURSOR_BUILD
		if context.hover_building_field_ready:
			return CURSOR_GATHER_FOOD
		if context.hover_building_dropoff and can_deliver_cargo(
			context.hover_dropoff_kinds, context.carried_kinds
		):
			return CURSOR_DELIVER
		return CURSOR_DEFAULT
	if context.hover_enemy:
		return CURSOR_ATTACK
	return CURSOR_DEFAULT


static func _definition_trains(definition: Variant) -> Array:
	if definition == null or typeof(definition) != TYPE_OBJECT or not is_instance_valid(definition):
		return []
	var raw: Variant = definition.get("trains")
	if raw is Array:
		return raw as Array
	return []
