class_name SkirmishCursorController
extends Node
## Presentation-only context mouse cursor for the Skirmish match.
##
## Polls the pointer at a throttled rate, picks the entity under it with the
## read-only geometric picker of [SkirmishInputController], fills a
## [SkirmishCursorRules.CursorContext] from read-only selection/entity queries
## and applies the matching SVG cursor through [method Input.set_custom_mouse_cursor].
## It never issues gameplay commands and never mutates world state.
##
## Headless runs skip the DisplayServer call but keep the logical cursor state
## ([method get_active_cursor_id], [member last_display_cursor_id]) so tests can
## assert every transition deterministically through [method update_now].

const POLL_INTERVAL: float = 0.04
const CURSOR_DIR: String = "res://assets/ui/cursors/"
const TEXTURE_PATHS: Dictionary = {
	SkirmishCursorRules.CURSOR_GATHER_WOOD: CURSOR_DIR + "axe.svg",
	SkirmishCursorRules.CURSOR_GATHER_STONE: CURSOR_DIR + "pickaxe.svg",
	SkirmishCursorRules.CURSOR_GATHER_FOOD: CURSOR_DIR + "basket.svg",
	SkirmishCursorRules.CURSOR_CARRY: CURSOR_DIR + "hand.svg",
	SkirmishCursorRules.CURSOR_ATTACK: CURSOR_DIR + "sword.svg",
	SkirmishCursorRules.CURSOR_BUILD: CURSOR_DIR + "hammer.svg",
	SkirmishCursorRules.CURSOR_DELIVER: CURSOR_DIR + "sack.svg",
	SkirmishCursorRules.CURSOR_RALLY: CURSOR_DIR + "flag.svg",
	SkirmishCursorRules.CURSOR_EMBARK: CURSOR_DIR + "embark.svg",
	SkirmishCursorRules.CURSOR_LAND: CURSOR_DIR + "land.svg",
	SkirmishCursorRules.CURSOR_DEMOLISH: CURSOR_DIR + "hammer.svg",
	SkirmishCursorRules.CURSOR_INVALID: CURSOR_DIR + "not_allowed.svg",
}
## Action point of each cursor in 48x48 texture pixels (cutting edge, tip, ...).
const HOTSPOTS: Dictionary = {
	SkirmishCursorRules.CURSOR_GATHER_WOOD: Vector2i(10, 12),
	SkirmishCursorRules.CURSOR_GATHER_STONE: Vector2i(33, 12),
	SkirmishCursorRules.CURSOR_GATHER_FOOD: Vector2i(24, 9),
	SkirmishCursorRules.CURSOR_CARRY: Vector2i(27, 8),
	SkirmishCursorRules.CURSOR_ATTACK: Vector2i(40, 8),
	SkirmishCursorRules.CURSOR_BUILD: Vector2i(33, 14),
	SkirmishCursorRules.CURSOR_DELIVER: Vector2i(24, 18),
	SkirmishCursorRules.CURSOR_RALLY: Vector2i(14, 43),
	SkirmishCursorRules.CURSOR_EMBARK: Vector2i(24, 24),
	SkirmishCursorRules.CURSOR_LAND: Vector2i(24, 24),
	SkirmishCursorRules.CURSOR_DEMOLISH: Vector2i(33, 14),
	SkirmishCursorRules.CURSOR_INVALID: Vector2i(24, 24),
}
## Open-water margin for naval rally points (mirrors SkirmishWorld.SHIP_WATER_MARGIN).
const NAVAL_RALLY_MARGIN: float = 0.85

## Logical state of the cursor last pushed to the display server. Updated in
## headless runs too, so tests can verify apply/restore across scene teardown.
static var last_display_cursor_id: StringName = SkirmishCursorRules.CURSOR_DEFAULT
static var display_apply_count: int = 0
static var display_restore_count: int = 0

var _world: Node3D = null
var _selection: SkirmishSelection = null
var _input_controller: SkirmishInputController = null
var _world_picker: WorldPicker = null
var _camera: Camera3D = null
var _hero_controller: Node = null
var _local_player_id: int = 1
var _enabled: bool = true
var _active_cursor_id: StringName = SkirmishCursorRules.CURSOR_DEFAULT
var _active_hint: String = ""
var _selected_loaded_ship_ids: Array[int] = []
var _custom_cursor_active: bool = false
var _is_updating: bool = false
var _poll_accumulator: float = 0.0
var _textures: Dictionary = {}
var _mouse_override: Variant = null
var _ui_hover_override: Variant = null


## Binds read-only world/selection/input sources. Safe to call once in match setup.
func configure(
	world: Node3D,
	selection: SkirmishSelection,
	input_controller: SkirmishInputController,
	local_player_id: int = 1,
	world_picker: WorldPicker = null,
	camera: Camera3D = null
) -> void:
	_disconnect_sources()
	_world = world if world != null and is_instance_valid(world) else null
	_selection = selection
	_input_controller = input_controller
	_local_player_id = local_player_id
	_world_picker = world_picker
	_camera = camera
	if _selection != null and is_instance_valid(_selection):
		if not _selection.selection_changed.is_connected(refresh_on_selection_changed):
			_selection.selection_changed.connect(refresh_on_selection_changed)
	if _input_controller != null and is_instance_valid(_input_controller):
		var placer: SkirmishBuildPlacer = _input_controller.get_build_placer()
		if placer != null and not placer.placement_mode_changed.is_connected(_on_placement_mode_changed):
			placer.placement_mode_changed.connect(_on_placement_mode_changed)


## Optional read-only hero controller used for the hero-mode aim cursor.
## Duck-typed: is_hero_mode_active() and get_aim_target().
func set_hero_controller(hero_controller: Node) -> void:
	_hero_controller = hero_controller


func set_enabled(enabled: bool) -> void:
	if _enabled == enabled:
		return
	_enabled = enabled
	if not _enabled:
		_restore_system_cursor()
		return
	update_now()


func is_enabled() -> bool:
	return _enabled


## Semantic cursor id currently resolved (one of SkirmishCursorRules.ALL_CURSORS).
func get_active_cursor_id() -> StringName:
	return _active_cursor_id


## True while a custom cursor is logically applied (never for default).
func is_custom_cursor_active() -> bool:
	return _custom_cursor_active


## Player-facing HUD hint for the last resolved context (transport embark /
## landing / full ship); "" when the context has no dedicated hint.
func get_context_hint() -> String:
	return _active_hint


## Forced pointer position in viewport pixels; pass null to follow the real mouse.
func set_mouse_position_override(screen_position: Variant) -> void:
	_mouse_override = screen_position


## Forced UI-hover state; pass null to query the viewport's hovered Control.
func set_ui_hover_override(hovered: Variant) -> void:
	_ui_hover_override = hovered


func get_mouse_screen_position() -> Vector2:
	if _mouse_override is Vector2:
		return _mouse_override as Vector2
	if is_inside_tree() and get_viewport() != null:
		return get_viewport().get_mouse_position()
	return Vector2.ZERO


## Cached SVG texture for [param cursor_id]; null for default or unknown ids.
func get_cursor_texture(cursor_id: StringName) -> Texture2D:
	if cursor_id == SkirmishCursorRules.CURSOR_DEFAULT or not TEXTURE_PATHS.has(cursor_id):
		return null
	if _textures.has(cursor_id):
		var cached: Variant = _textures[cursor_id]
		return cached as Texture2D if cached is Texture2D else null
	var path: String = String(TEXTURE_PATHS[cursor_id])
	var texture: Texture2D = null
	if ResourceLoader.exists(path):
		texture = load(path) as Texture2D
	if texture == null:
		push_warning("SkirmishCursorController: missing cursor texture %s" % path)
	_textures[cursor_id] = texture
	return texture


## Hotspot in texture pixels for [param cursor_id] (Vector2i.ZERO when unknown).
func get_cursor_hotspot(cursor_id: StringName) -> Vector2i:
	if not HOTSPOTS.has(cursor_id):
		return Vector2i.ZERO
	var raw: Variant = HOTSPOTS[cursor_id]
	return raw as Vector2i if raw is Vector2i else Vector2i.ZERO


## Restores the system arrow and clears any custom DisplayServer cursor.
func restore_default_cursor() -> void:
	_restore_system_cursor()


func _process(delta: float) -> void:
	if not _enabled:
		return
	_poll_accumulator += delta
	if _poll_accumulator < POLL_INTERVAL:
		return
	_poll_accumulator = 0.0
	update_now()


## Re-evaluates the hover + selection immediately and applies the cursor.
func update_now() -> StringName:
	if _is_updating:
		return _active_cursor_id
	_is_updating = true
	if not _enabled:
		_restore_system_cursor()
		_is_updating = false
		return _active_cursor_id
	var context: SkirmishCursorRules.CursorContext = _build_context()
	var resolved: StringName = SkirmishCursorRules.resolve(context)
	_active_hint = SkirmishCursorRules.resolve_hint(context, resolved)
	_apply_cursor(resolved)
	_is_updating = false
	return _active_cursor_id


func refresh_on_selection_changed() -> void:
	if not _enabled:
		return
	update_now()


# --- Context building (read-only) --------------------------------------------

func _build_context() -> SkirmishCursorRules.CursorContext:
	var context := SkirmishCursorRules.CursorContext.new()
	if _input_controller == null or not is_instance_valid(_input_controller):
		return context
	# Hero mode deliberately disables RTS commands; the hero controller owns
	# input while active (pause and match over exit hero mode), so the aim
	# target alone decides between the sword and the default arrow.
	if _is_hero_mode_active():
		context.hero_mode = true
		context.commands_enabled = true
		context.hero_aim_enemy = _hero_aim_target_id() > 0
		return context
	context.commands_enabled = _input_controller.are_commands_enabled()
	context.ui_hovered = _is_ui_hovered()
	if not context.commands_enabled or context.ui_hovered:
		return context
	context.build_mode = _input_controller.is_build_mode()
	if context.build_mode:
		context.build_valid = _is_build_preview_valid()
		return context
	if _input_controller.has_method("get_command_mode"):
		context.command_mode = StringName(_input_controller.get_command_mode())
	_fill_selection_context(context)
	var mouse_position: Vector2 = get_mouse_screen_position()
	var hovered: Variant = _input_controller.pick_entity(mouse_position)
	if hovered == null and (context.own_worker_count > 0 or context.command_mode == &"demolish"):
		hovered = SkirmishPicking.pick_demolish_target(
			_camera, mouse_position, _world, Callable(self, "_is_entity_visible").bind(0)
		)
	if hovered != null:
		_fill_hover_context(context, hovered)
	elif context.own_unit_count == 0 and context.own_building_count > 0 and context.rally_ready:
		context.ground_valid = _is_rally_ground_valid(mouse_position, context.rally_naval)
	_fill_transport_hover(context, hovered, mouse_position)
	return context


## Read-only transport context: ship-only selections with cargo over valid
## ground or an own Dock (landing), and hovered own ships for selected land
## units (embark). World validation APIs stay authoritative at click time.
func _fill_transport_hover(
	context: SkirmishCursorRules.CursorContext, hovered: Variant, mouse_position: Vector2
) -> void:
	if context.own_unit_count <= 0 or not _world_has(&"request_ship_landing"):
		return
	if not SkirmishCursorRules.is_ship_only_selection(context):
		return
	if not context.selected_ship_has_cargo or _selected_loaded_ship_ids.is_empty():
		return
	if hovered != null:
		if context.hover_kind != SkirmishCursorRules.KIND_BUILDING or not context.hover_owned:
			return
		if not (hovered is Node3D):
			return
		var building_validation: Dictionary = _landing_result_for_selected_ships(
			(hovered as Node3D).global_position
		)
		context.hover_landing_valid = bool(building_validation.get("ok", false))
		context.hover_landing_blocked = _is_blocking_landing_reason(
			StringName(str(building_validation.get("reason", &"")))
		)
		return
	if not context.ground_valid:
		return
	var point: Variant = _pick_ground_point(mouse_position)
	if point is Vector3:
		context.ground_valid = true
		var target: Vector3 = point as Vector3
		var ground_validation: Dictionary = _landing_result_for_selected_ships(target)
		context.hover_landing_valid = bool(ground_validation.get("ok", false))
		var target_in_water: bool = false
		if _world != null and is_instance_valid(_world) and _world.has_method("is_water_position"):
			target_in_water = bool(_world.call("is_water_position", target.x, target.z))
		context.hover_landing_blocked = (
			not target_in_water
			and not context.hover_landing_valid
			and _is_blocking_landing_reason(
				StringName(str(ground_validation.get("reason", &"")))
			)
		)
	else:
		context.ground_valid = false
		context.hover_landing_valid = false
		context.hover_landing_blocked = false


func _pick_ground_point(mouse_position: Vector2) -> Variant:
	if (
		_world_picker == null or not is_instance_valid(_world_picker)
		or _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree()
	):
		return null
	var pick: WorldPicker.GroundPickResult = _world_picker.pick_ground(mouse_position)
	if pick == null or not pick.has_hit:
		return null
	return pick.world_position


## Validates a landing target against every selected loaded ship (first valid
## wins); otherwise returns the first failure dictionary for its reason.
func _landing_result_for_selected_ships(target_position: Vector3) -> Dictionary:
	if _world == null or not is_instance_valid(_world):
		return {}
	if not _world_has(&"validate_ship_landing"):
		return {}
	var first_failure: Dictionary = {}
	for ship_id: int in _selected_loaded_ship_ids:
		var raw: Variant = _world.call("validate_ship_landing", ship_id, target_position)
		if not (raw is Dictionary):
			continue
		var validation: Dictionary = raw as Dictionary
		if bool(validation.get("ok", false)):
			return validation
		if first_failure.is_empty():
			first_failure = validation
	return first_failure


static func _is_blocking_landing_reason(reason: StringName) -> bool:
	return (
		reason == AmphibiousRules.REASON_TOO_FAR
		or reason == AmphibiousRules.REASON_BLOCKED
		or reason == AmphibiousRules.REASON_DOCK_INVALID
	)


func _fill_selection_context(context: SkirmishCursorRules.CursorContext) -> void:
	if _selection == null or not is_instance_valid(_selection):
		return
	var own_units: Array = _selection.get_owned_units(_local_player_id)
	var own_workers: Array = _selection.get_owned_workers(_local_player_id)
	var own_buildings: Array = _selection.get_owned_buildings(_local_player_id)
	context.own_unit_count = own_units.size()
	context.own_worker_count = own_workers.size()
	context.own_building_count = own_buildings.size()
	for worker: Variant in own_workers:
		if not _is_valid_object(worker):
			continue
		if not worker.has_method("get_carried_amount") or not worker.has_method("get_carried_kind"):
			continue
		if int(worker.call("get_carried_amount")) <= 0:
			continue
		var kind: StringName = StringName(worker.call("get_carried_kind"))
		if kind != &"" and not context.carried_kinds.has(kind):
			context.carried_kinds.append(kind)
	_selected_loaded_ship_ids.clear()
	for unit: Variant in own_units:
		if not _is_valid_object(unit):
			continue
		if SkirmishTransportInput.is_naval_unit(unit):
			context.selected_ship_count += 1
			if _world_has(&"get_ship_passenger_count"):
				var ship_id: int = int(unit.get("entity_id"))
				if int(_world.call("get_ship_passenger_count", ship_id)) > 0:
					_selected_loaded_ship_ids.append(ship_id)
					context.selected_ship_has_cargo = true
		else:
			context.selected_land_unit_count += 1
	if context.own_unit_count > 0 or context.own_building_count <= 0:
		return
	var naval_flags: Array[bool] = []
	for building: Variant in own_buildings:
		if not _is_rally_building(building, naval_flags):
			return
	if naval_flags.is_empty():
		return
	var first_naval: bool = naval_flags[0]
	for flag: bool in naval_flags:
		if flag != first_naval:
			return
	context.rally_ready = true
	context.rally_naval = first_naval


func _fill_hover_context(context: SkirmishCursorRules.CursorContext, entity: Variant) -> void:
	if not _is_valid_object(entity):
		return
	var kind: StringName = &""
	if entity.has_method("get_entity_kind"):
		kind = StringName(entity.call("get_entity_kind"))
	context.hover_kind = kind
	var owner_id: int = 0
	var raw_owner: Variant = entity.get("owner_player_id")
	if raw_owner is int or raw_owner is float:
		owner_id = int(raw_owner)
	context.hover_owned = _local_player_id > 0 and owner_id == _local_player_id
	context.hover_enemy = owner_id != 0 and owner_id != _local_player_id
	context.hover_visible = _is_entity_visible(entity, owner_id)
	if not context.hover_visible:
		return
	match kind:
		SkirmishCursorRules.KIND_UNIT:
			if context.hover_owned and SkirmishTransportInput.is_naval_unit(entity):
				context.hover_own_ship = true
				var ship_id: int = int(entity.get("entity_id"))
				if _world_has(&"get_ship_free_transport_slots"):
					context.hover_ship_free_slots = maxi(
						int(_world.call("get_ship_free_transport_slots", ship_id)), 0
					)
		SkirmishCursorRules.KIND_RESOURCE_NODE:
			_fill_resource_hover(context, entity)
		SkirmishCursorRules.KIND_BUILDING:
			_fill_building_hover(context, entity)


func _fill_resource_hover(
	context: SkirmishCursorRules.CursorContext, entity: Variant
) -> void:
	var resource_kind: StringName = &""
	if entity.has_method("get_resource_kind"):
		resource_kind = StringName(entity.call("get_resource_kind"))
	context.hover_resource_kind = resource_kind
	var alive: bool = true
	if entity.has_method("is_alive"):
		alive = bool(entity.call("is_alive"))
	var remaining: int = 1
	if entity.has_method("get_remaining"):
		remaining = int(entity.call("get_remaining"))
	var carried: bool = false
	if entity.has_method("is_carried"):
		carried = bool(entity.call("is_carried"))
	context.hover_resource_gatherable = alive and remaining > 0 and not carried
	var live_sheep: bool = false
	if resource_kind == &"sheep" and not carried and entity.has_method("is_live_animal"):
		live_sheep = bool(entity.call("is_live_animal"))
	# Without request_carry_sheep the input router falls back to gather (basket).
	context.hover_resource_live_sheep = live_sheep and _world_has(&"request_carry_sheep")


func _fill_building_hover(
	context: SkirmishCursorRules.CursorContext, entity: Variant
) -> void:
	var constructed: bool = true
	if entity.has_method("is_constructed"):
		constructed = bool(entity.call("is_constructed"))
	if not context.hover_owned:
		if constructed and SkirmishPicking.is_demolishable_neutral_feature(entity):
			context.hover_demolishable = true
		return
	if not constructed:
		context.hover_building_incomplete = true
		return
	if entity.has_method("is_field") and bool(entity.call("is_field")):
		context.hover_building_field_ready = _is_field_ready(entity)
	if SkirmishOrderRouter.is_dropoff_building(entity):
		context.hover_building_dropoff = true
		context.hover_dropoff_kinds = _dropoff_kinds(entity)


func _is_field_ready(entity: Variant) -> bool:
	if not entity.has_method("get_field_state"):
		return false
	var field_state: Variant = entity.call("get_field_state")
	if field_state == null or typeof(field_state) != TYPE_OBJECT or not is_instance_valid(field_state):
		return false
	var ready: bool = true
	if field_state.has_method("is_ready"):
		ready = bool(field_state.call("is_ready"))
	var renewing: bool = false
	if field_state.has_method("is_renewing"):
		renewing = bool(field_state.call("is_renewing"))
	return ready and not renewing


func _dropoff_kinds(entity: Variant) -> Array[StringName]:
	var result: Array[StringName] = []
	if not _is_valid_object(entity) or not entity.has_method("get_definition"):
		return result
	var definition: Variant = entity.call("get_definition")
	if definition == null or typeof(definition) != TYPE_OBJECT:
		return result
	var raw: Variant = definition.get("dropoff_kinds")
	if raw is Array:
		for entry: Variant in raw as Array:
			result.append(StringName(entry))
	return result


func _is_rally_building(building: Variant, naval_flags: Array[bool]) -> bool:
	if not _is_valid_object(building):
		return false
	if building.has_method("is_alive") and not bool(building.call("is_alive")):
		return false
	if building.has_method("is_constructed") and not bool(building.call("is_constructed")):
		return false
	if not building.has_method("get_definition"):
		return false
	var definition: Variant = building.call("get_definition")
	if not SkirmishCursorRules.is_producer_definition(definition):
		return false
	naval_flags.append(SkirmishCursorRules.is_naval_producer(definition, _world))
	return true


func _is_rally_ground_valid(mouse_position: Vector2, naval: bool) -> bool:
	if (
		_world_picker == null or not is_instance_valid(_world_picker)
		or _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree()
	):
		return true
	var pick: WorldPicker.GroundPickResult = _world_picker.pick_ground(mouse_position)
	if pick == null or not pick.has_hit:
		return false
	var point: Vector3 = pick.world_position
	if _world == null or not is_instance_valid(_world):
		return true
	if naval:
		if _world.has_method("is_naval_water_position"):
			return bool(_world.call("is_naval_water_position", point.x, point.z, NAVAL_RALLY_MARGIN))
		if _world.has_method("is_water_position"):
			return bool(_world.call("is_water_position", point.x, point.z, NAVAL_RALLY_MARGIN))
		return false
	if _world.has_method("get_bounds"):
		var raw_bounds: Variant = _world.call("get_bounds")
		if raw_bounds is Rect2:
			return (raw_bounds as Rect2).has_point(Vector2(point.x, point.z))
	return true


# --- Apply / restore ---------------------------------------------------------

func _apply_cursor(cursor_id: StringName) -> void:
	var wants_custom: bool = cursor_id != SkirmishCursorRules.CURSOR_DEFAULT
	if cursor_id == _active_cursor_id and _custom_cursor_active == wants_custom:
		return
	if not wants_custom:
		_restore_system_cursor()
		return
	var texture: Texture2D = get_cursor_texture(cursor_id)
	if texture == null:
		_restore_system_cursor()
		return
	_active_cursor_id = cursor_id
	_custom_cursor_active = true
	last_display_cursor_id = cursor_id
	display_apply_count += 1
	if _display_calls_enabled():
		Input.set_custom_mouse_cursor(texture, Input.CURSOR_ARROW, get_cursor_hotspot(cursor_id))


func _restore_system_cursor() -> void:
	var had_custom: bool = _custom_cursor_active
	_active_cursor_id = SkirmishCursorRules.CURSOR_DEFAULT
	_custom_cursor_active = false
	if had_custom or last_display_cursor_id != SkirmishCursorRules.CURSOR_DEFAULT:
		last_display_cursor_id = SkirmishCursorRules.CURSOR_DEFAULT
		display_restore_count += 1
	if _display_calls_enabled():
		Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW, Vector2.ZERO)


static func _display_calls_enabled() -> bool:
	return DisplayServer.get_name() != "headless"


# --- Read-only source queries -------------------------------------------------

func _is_ui_hovered() -> bool:
	if _ui_hover_override is bool:
		return bool(_ui_hover_override)
	if not is_inside_tree():
		return false
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return false
	var hovered: Control = viewport.gui_get_hovered_control()
	return hovered != null and is_instance_valid(hovered) and hovered.is_visible_in_tree()


func _is_hero_mode_active() -> bool:
	if _hero_controller == null or not is_instance_valid(_hero_controller):
		return false
	if _hero_controller.has_method("is_hero_mode_active"):
		return bool(_hero_controller.call("is_hero_mode_active"))
	return false


func _hero_aim_target_id() -> int:
	if _hero_controller == null or not is_instance_valid(_hero_controller):
		return 0
	if _hero_controller.has_method("get_aim_target"):
		return int(_hero_controller.call("get_aim_target"))
	return 0


func _is_build_preview_valid() -> bool:
	if _input_controller == null or not is_instance_valid(_input_controller):
		return false
	var placer: SkirmishBuildPlacer = _input_controller.get_build_placer()
	if placer == null or not is_instance_valid(placer) or not placer.is_active():
		return false
	if placer.is_wall_drag_tracking() and placer.is_wall_drag_dragging():
		return placer.get_chain_valid_flags().has(true)
	if not placer.has_preview():
		return false
	return placer.is_preview_valid()


## Mirrors SkirmishInputController._is_entity_visible (fog guard, read-only):
## own + currently visible entities, plus explored neutral STATIC resources;
## explored live animals (sheep/deer/boar) are never hover targets until visible
## so no gather/carry cursor appears over hidden animals.
func _is_entity_visible(entity: Variant, _owner_id: int) -> bool:
	if not _is_valid_object(entity):
		return false
	return SkirmishLivestockInput.is_target_visible(_world, _local_player_id, entity)


func _world_has(method_name: StringName) -> bool:
	return _world != null and is_instance_valid(_world) and _world.has_method(method_name)


func _on_placement_mode_changed(_active: bool, _building_id: StringName) -> void:
	refresh_on_selection_changed()


func _disconnect_sources() -> void:
	if _selection != null and is_instance_valid(_selection):
		if _selection.selection_changed.is_connected(refresh_on_selection_changed):
			_selection.selection_changed.disconnect(refresh_on_selection_changed)
	if _input_controller != null and is_instance_valid(_input_controller):
		var placer: SkirmishBuildPlacer = _input_controller.get_build_placer()
		if (
			placer != null and is_instance_valid(placer)
			and placer.placement_mode_changed.is_connected(_on_placement_mode_changed)
		):
			placer.placement_mode_changed.disconnect(_on_placement_mode_changed)


func _exit_tree() -> void:
	_disconnect_sources()
	_restore_system_cursor()


static func _is_valid_object(value: Variant) -> bool:
	if value == null:
		return false
	if typeof(value) == TYPE_OBJECT:
		return is_instance_valid(value)
	return false
