class_name SkirmishSelectionHotkeys
extends RefCounted
## Pure presentation-side selection hotkey state for one local player (P1-07).
##
## Owns the idle-worker cycle, control-group memory (delegating storage rules to
## [ControlGroups]) and all-army id filtering. Inputs are plain entity ids and
## duck-typed unit values; nothing here mutates scene nodes, selection nodes or
## world state, so every rule is unit-testable without a running match.

const IDLE_ACTION: StringName = &"select_idle_worker"
const ARMY_ACTION: StringName = &"select_all_army"
const GARRISON_ACTION: StringName = &"garrison_alarm"
const GROUP_ACTIONS: Dictionary = {
	&"group_1": 1, &"group_2": 2, &"group_3": 3, &"group_4": 4, &"group_5": 5,
}
const MSG_NO_IDLE: String = "No idle workers."
const MSG_NO_SOLDIERS: String = "No soldiers to select."
const MSG_NOTHING_TO_ASSIGN: String = "Nothing selected to assign."

var _idle_cycle_index: int = -1
var _idle_cycle_anchor_id: int = -1
var _groups: Dictionary = {}
var _last_recall_group: int = 0
var _last_recall_time: float = -1.0


# --- Entity filters ----------------------------------------------------------

## Own unit entities (kind "unit", owner matches) in original order.
static func filter_own_units(entities: Array, player_id: int) -> Array:
	var result: Array = []
	for entity: Variant in entities:
		if (
			_is_valid_object(entity)
			and entity.has_method("get_entity_kind")
			and StringName(entity.call("get_entity_kind")) == &"unit"
			and int(entity.get("owner_player_id")) == player_id
		):
			result.append(entity)
	return result


## Entities whose entity_id is in [param ids], in the entities' original order.
static func entities_with_ids(entities: Array, ids: Array[int]) -> Array:
	var result: Array = []
	for entity: Variant in entities:
		if _is_valid_object(entity) and ids.has(int(entity.get("entity_id"))):
			result.append(entity)
	return result


static func find_entity(entities: Array, entity_id: int) -> Variant:
	for entity: Variant in entities:
		if _is_valid_object(entity) and int(entity.get("entity_id")) == entity_id:
			return entity
	return null


## Living own units and buildings (what a control group may recall), id -> entity,
## read through the world's public get_units/get_buildings API only.
static func own_entities_by_id(world: Variant, player_id: int) -> Dictionary:
	var by_id: Dictionary = {}
	if world == null or not is_instance_valid(world):
		return by_id
	for method_name: StringName in [&"get_units", &"get_buildings"]:
		if not world.has_method(method_name):
			continue
		var raw: Variant = world.call(method_name, player_id)
		if not (raw is Array):
			continue
		for entity: Variant in raw as Array:
			if (
				_is_valid_object(entity)
				and int(entity.get("owner_player_id")) == player_id
				and entity.has_method("is_selectable")
				and bool(entity.call("is_selectable"))
				and (not entity.has_method("is_alive") or bool(entity.call("is_alive")))
			):
				by_id[int(entity.get("entity_id"))] = entity
	return by_id


# --- Idle workers ------------------------------------------------------------

## Idle rule: own living, selectable worker whose task is idle and that carries
## neither resources nor a sheep.
static func is_idle_worker(unit: Variant, player_id: int) -> bool:
	if not _is_valid_object(unit):
		return false
	if not unit.has_method("is_worker") or not unit.has_method("get_task"):
		return false
	if int(unit.get("owner_player_id")) != player_id:
		return false
	if not bool(unit.call("is_worker")):
		return false
	if unit.has_method("is_alive") and not bool(unit.call("is_alive")):
		return false
	if unit.has_method("is_selectable") and not bool(unit.call("is_selectable")):
		return false
	if StringName(unit.call("get_task")) != SkirmishUnitEntity.TASK_IDLE:
		return false
	if unit.has_method("get_carried_amount") and int(unit.call("get_carried_amount")) > 0:
		return false
	if unit.has_method("is_carrying_sheep") and bool(unit.call("is_carrying_sheep")):
		return false
	return true


## Sorted, de-duplicated entity ids of idle workers in [param units].
static func collect_idle_worker_ids(units: Array, player_id: int) -> Array[int]:
	var ids: Array[int] = []
	for unit: Variant in units:
		if not is_idle_worker(unit, player_id):
			continue
		var entity_id: int = int(unit.get("entity_id"))
		if entity_id > 0 and not ids.has(entity_id):
			ids.append(entity_id)
	ids.sort()
	return ids


func get_idle_cycle_index() -> int:
	return _idle_cycle_index


func reset_idle_cycle() -> void:
	_idle_cycle_index = -1
	_idle_cycle_anchor_id = -1


## Resets the cycle when the live selection is no longer exactly the cycle's
## worker (selection changed away, was cleared, or the worker died).
func sync_selection(selected_ids: Array[int]) -> void:
	if _idle_cycle_index < 0:
		return
	if selected_ids.size() != 1 or selected_ids[0] != _idle_cycle_anchor_id:
		reset_idle_cycle()


## Returns the cycle index if it still maps to the anchor inside [param idle_ids],
## otherwise resets the cycle and returns -1.
func get_live_idle_cycle_index(idle_ids: Array[int]) -> int:
	if _idle_cycle_index < 0:
		return -1
	if _idle_cycle_index >= idle_ids.size() or idle_ids[_idle_cycle_index] != _idle_cycle_anchor_id:
		reset_idle_cycle()
	return _idle_cycle_index


## Picks the next idle worker id (sorted [param idle_ids]) and records the cycle
## position. First press selects index 0; every further press advances while
## [param selected_ids] is still exactly the cycle worker, wrapping at the end.
## A stale cycle (worker became busy/died, index out of range, selection moved)
## restarts at index 0. Returns -1 when there is no idle worker.
func advance_idle_cycle(idle_ids: Array[int], selected_ids: Array[int]) -> int:
	if idle_ids.is_empty():
		reset_idle_cycle()
		return -1
	var active: bool = (
		_idle_cycle_index >= 0
		and _idle_cycle_index < idle_ids.size()
		and idle_ids[_idle_cycle_index] == _idle_cycle_anchor_id
		and selected_ids.size() == 1
		and selected_ids[0] == _idle_cycle_anchor_id
	)
	var next_index: int = (_idle_cycle_index + 1) % idle_ids.size() if active else 0
	_idle_cycle_index = next_index
	_idle_cycle_anchor_id = idle_ids[next_index]
	return _idle_cycle_anchor_id


static func idle_single_message(idle_count: int) -> String:
	return "Idle worker selected (%d idle)." % idle_count


static func idle_all_message(count: int) -> String:
	if count == 1:
		return "All 1 idle worker selected."
	return "All %d idle workers selected." % count


# --- All army ----------------------------------------------------------------

## Soldier rule: own living, selectable, non-worker unit (heroes included).
static func is_soldier(unit: Variant, player_id: int) -> bool:
	if not _is_valid_object(unit):
		return false
	if not unit.has_method("is_worker"):
		return false
	if int(unit.get("owner_player_id")) != player_id:
		return false
	if bool(unit.call("is_worker")):
		return false
	if unit.has_method("is_alive") and not bool(unit.call("is_alive")):
		return false
	if unit.has_method("is_selectable") and not bool(unit.call("is_selectable")):
		return false
	return true


## Sorted, de-duplicated entity ids of own soldiers in [param units].
static func collect_army_ids(units: Array, player_id: int) -> Array[int]:
	var ids: Array[int] = []
	for unit: Variant in units:
		if not is_soldier(unit, player_id):
			continue
		var entity_id: int = int(unit.get("entity_id"))
		if entity_id > 0 and not ids.has(entity_id):
			ids.append(entity_id)
	ids.sort()
	return ids


static func soldiers_message(count: int) -> String:
	return "Selected %d soldiers." % count


# --- Control groups ----------------------------------------------------------

## Group number 1..5 for the digit action pressed by [param event], or -1.
## The action map ignores modifiers, so callers inspect Ctrl/Shift separately to
## choose assign, add or recall.
static func group_for_event(event: InputEvent) -> int:
	if event == null or not event.is_pressed() or event.is_echo():
		return -1
	for action: StringName in GROUP_ACTIONS.keys():
		if event.is_action_pressed(action):
			return int(GROUP_ACTIONS[action])
	return -1


static func event_has_ctrl(event: InputEvent) -> bool:
	if event is InputEventWithModifiers:
		var modified: InputEventWithModifiers = event as InputEventWithModifiers
		return modified.ctrl_pressed or modified.meta_pressed
	return false


static func event_has_shift(event: InputEvent) -> bool:
	if event is InputEventWithModifiers and (event as InputEventWithModifiers).shift_pressed:
		return true
	return InputMap.has_action(&"add_to_selection") and Input.is_action_pressed(&"add_to_selection")


static func event_has_alt(event: InputEvent) -> bool:
	return event is InputEventWithModifiers and (event as InputEventWithModifiers).alt_pressed


## Classifies an input event into a selection hotkey action:
## {kind, group, additive, ctrl}. kind is "" when the event is not a hotkey:
## idle_next | idle_all | army | army_echo | group_assign | group_add |
## group_recall. Echo presses are ignored except Ctrl+A echoes, which only need
## the camera-conflict release handled by the controller.
static func plan_hotkey(event: InputEvent) -> Dictionary:
	if event == null:
		return {"kind": &"", "group": 0, "additive": false, "ctrl": false}
	var additive: bool = event_has_shift(event)
	var ctrl: bool = event_has_ctrl(event)
	var none: Dictionary = {"kind": &"", "group": 0, "additive": additive, "ctrl": ctrl}
	if event.is_echo() and ctrl and event.is_action(ARMY_ACTION):
		return {"kind": &"army_echo", "group": 0, "additive": additive, "ctrl": true}
	if event.is_action_pressed(IDLE_ACTION):
		return {
			"kind": &"idle_all" if additive else &"idle_next",
			"group": 0, "additive": additive, "ctrl": ctrl,
		}
	if event.is_action_pressed(ARMY_ACTION):
		return {"kind": &"army", "group": 0, "additive": additive, "ctrl": ctrl}
	if event.is_action_pressed(GARRISON_ACTION):
		return {"kind": &"garrison_alarm", "group": 0, "additive": additive, "ctrl": ctrl}
	var group: int = group_for_event(event)
	if group <= 0 or event_has_alt(event):
		return none
	if ctrl:
		return {
			"kind": &"group_add" if additive else &"group_assign",
			"group": group, "additive": additive, "ctrl": true,
		}
	return {"kind": &"group_recall", "group": group, "additive": additive, "ctrl": false}


func get_groups() -> Dictionary:
	return ControlGroups.to_dict(_groups)


func get_group_ids(group: int) -> Array[int]:
	return ControlGroups.recall(_groups, group)


func get_group_count(group: int) -> int:
	return ControlGroups.recall(_groups, group).size()


func assign_group(group: int, ids: Array[int]) -> bool:
	return ControlGroups.assign(_groups, group, ids)


func add_units_to_group(group: int, ids: Array[int]) -> bool:
	return ControlGroups.add_units(_groups, group, ids)


func remove_units_from_group(group: int, ids: Array[int]) -> bool:
	return ControlGroups.remove_units(_groups, group, ids)


## Prunes [param group] against [param living_own_ids] (own living units and
## buildings) and returns the survivors; an emptied group is erased.
func prune_group(group: int, living_own_ids: Array[int]) -> Array[int]:
	return ControlGroups.get_alive_members(_groups, group, living_own_ids)


## Recalls [param group]: prunes dead/freed/non-owned members, records the tap
## time for double-tap centering and returns {ok, ids, count, double_tap}.
## Failed recalls clear tap tracking so the next valid tap is not a double.
func recall_group(
	group: int, living_own_ids: Array[int], now: float, track_double_tap: bool = true
) -> Dictionary:
	var members: Array[int] = ControlGroups.get_alive_members(_groups, group, living_own_ids)
	if members.is_empty():
		_last_recall_group = 0
		_last_recall_time = -1.0
		return {"ok": false, "ids": [] as Array[int], "count": 0, "double_tap": false}
	var double_tap: bool = (
		track_double_tap
		and _last_recall_group == group
		and ControlGroups.is_double_tap(_last_recall_time, now)
	)
	if track_double_tap:
		_last_recall_group = group
		_last_recall_time = now
	return {"ok": true, "ids": members, "count": members.size(), "double_tap": double_tap}


static func group_store_message(group: int, count: int, added: bool) -> String:
	var noun: String = "unit" if count == 1 else "units"
	if added:
		return "Group %d updated (%d %s)." % [group, count, noun]
	return "Group %d assigned (%d %s)." % [group, count, noun]


static func group_recall_message(group: int, count: int, additive: bool) -> String:
	var noun: String = "unit" if count == 1 else "units"
	if additive:
		return "Group %d added (%d %s)." % [group, count, noun]
	return "Group %d selected (%d %s)." % [group, count, noun]


static func group_empty_message(group: int) -> String:
	return "Group %d is empty." % group


static func _is_valid_object(value: Variant) -> bool:
	if value == null:
		return false
	if typeof(value) == TYPE_OBJECT:
		return is_instance_valid(value)
	return false
