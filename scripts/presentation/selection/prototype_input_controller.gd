class_name PrototypeInputController
extends Node
## Translates prototype mouse/keyboard world input into selection and command requests.
##
## Only `_unhandled_input` is observed, so UI Controls that consume mouse clicks or
## key presses (HUD, panels) automatically take priority over world input. Gameplay
## effects are requested through a [DuelCommandEndpoint]; this controller never
## mutates hero state directly.
##
## Left-click selects only heroes owned by [member local_owner_id]. Right-click
## on a hostile living hero requests an attack; right-click on the ground requests
## a move. During a networked match the endpoint forwards these intents to the
## authoritative server instead of applying them locally.

var _picker: WorldPicker = null
var _selection: HeroSelectionController = null
var _endpoint: DuelCommandEndpoint = null
var _local_owner_id: int = 1
var _commands_enabled: bool = true


## Wires the input controller to its collaborating presentation nodes and the
## command endpoint for the local player's slot.
func configure(
	picker: WorldPicker,
	selection: HeroSelectionController,
	endpoint: DuelCommandEndpoint,
	local_owner_id: int = 1
) -> void:
	_picker = picker
	_selection = selection
	_endpoint = endpoint
	_local_owner_id = local_owner_id


## Enables or disables world selection/commands (for example while waiting for
## an opponent or after the duel has ended).
func set_commands_enabled(enabled: bool) -> void:
	_commands_enabled = enabled


func are_commands_enabled() -> bool:
	return _commands_enabled


func get_local_owner_id() -> int:
	return _local_owner_id


func _unhandled_input(event: InputEvent) -> void:
	if not _commands_enabled:
		return
	if event.is_action_pressed("select"):
		handle_select(_screen_position_from_event(event))
		_consume_event()
		return
	if event.is_action_pressed("command"):
		handle_command(_screen_position_from_event(event))
		_consume_event()
		return
	if event.is_action_pressed("stop"):
		handle_stop()
		_consume_event()


## Left-click behavior: select an owned hero, ignore enemy clicks, or clear the
## selection when clicking empty ground.
func handle_select(screen_position: Vector2) -> void:
	if not _commands_enabled or not _has_valid_picker_and_selection():
		return
	var hero: HeroEntity = _picker.pick_hero(screen_position)
	if hero != null:
		if _is_owned_by_local_player(hero):
			_selection.select_hero(hero)
		return
	_selection.clear_selection()


## Right-click behavior:
## - hostile living hero: request an attack order for the selected owned hero;
## - own hero: ignored;
## - ground: request a move order.
func handle_command(screen_position: Vector2) -> void:
	if not _commands_enabled or not _has_valid_picker_and_selection() or not _is_valid_endpoint():
		return
	var hero: HeroEntity = _selection.get_selected_hero()
	if not _is_controllable_hero(hero):
		return
	var target: HeroEntity = _picker.pick_hero(screen_position)
	if target != null:
		if target == hero or not _is_hero_alive(target):
			return
		if CombatRules.is_hostile(hero.owner_peer_id, target.owner_peer_id):
			_endpoint.request_attack(hero, target)
		return
	var hit: WorldPicker.GroundPickResult = _picker.pick_ground(screen_position)
	if hit == null or not hit.has_hit:
		return
	_endpoint.request_move(hero, hit.world_position)


## Stop behavior: halts the selected living owned hero and cancels its attack.
func handle_stop() -> void:
	if not _commands_enabled or not _has_valid_selection() or not _is_valid_endpoint():
		return
	var hero: HeroEntity = _selection.get_selected_hero()
	if not _is_controllable_hero(hero):
		return
	_endpoint.request_stop(hero)


func _has_valid_picker_and_selection() -> bool:
	return _is_valid_picker() and _has_valid_selection()


func _is_valid_picker() -> bool:
	return _picker != null and is_instance_valid(_picker)


func _has_valid_selection() -> bool:
	return _selection != null and is_instance_valid(_selection)


func _is_valid_endpoint() -> bool:
	return _endpoint != null and is_instance_valid(_endpoint)


func _is_owned_by_local_player(hero: HeroEntity) -> bool:
	return hero != null and is_instance_valid(hero) and hero.owner_peer_id == _local_owner_id


func _is_controllable_hero(hero: HeroEntity) -> bool:
	return _is_owned_by_local_player(hero) and _is_hero_alive(hero)


func _is_hero_alive(hero: HeroEntity) -> bool:
	if hero == null or not is_instance_valid(hero):
		return false
	var state: HeroState = hero.get_hero_state()
	if state == null or not is_instance_valid(state):
		return false
	return state.is_alive()


func _screen_position_from_event(event: InputEvent) -> Vector2:
	if event is InputEventMouse:
		return (event as InputEventMouse).position
	if is_inside_tree():
		return get_viewport().get_mouse_position()
	return Vector2.ZERO


func _consume_event() -> void:
	if is_inside_tree():
		get_viewport().set_input_as_handled()
