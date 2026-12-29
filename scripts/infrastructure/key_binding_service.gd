class_name KeyBindingService
extends RefCounted
## Persistent key-rebinding service for Wars of Zurna (static API).
##
## Defaults come from the project InputMap definition in ProjectSettings, so
## they are always the shipped bindings. User overrides live in a separate
## ConfigFile (user://keybinds.cfg, section "keybinds") and are applied
## straight to InputMap. [GameSettings.ensure_loaded] bootstraps this service.
##
## Conflict policy: a physical key (or mouse button) may be bound to only one
## action at a time. [method rebind] rejects a colliding key with
## reason "conflict" plus the owning conflict_action, or — with
## allow_swap = true — swaps the key with the conflicting action. Actions can
## never be left unbound: rebinding replaces the primary event (extra default
## events stay), Esc and pure modifier keys are rejected, reset restores the
## shipped defaults.

const DEFAULT_PATH: String = "user://keybinds.cfg"
const SECTION: String = "keybinds"

## Godot 4.8 project InputMap stores keyboard events on device 16 and mouse
## events on device 32; freshly built InputEvents default to device 0 and do
## not match, so normalized events carry the device masks explicitly.
const KEY_DEVICE: int = 16
const MOUSE_DEVICE: int = 32

const GROUP_CAMERA: String = "CAMERA"
const GROUP_SELECTION: String = "SELECTION & ORDERS"
const GROUP_HERO: String = "HERO & ACTIONS"
const GROUP_MATCH: String = "MATCH & HUD"
const GROUP_ORDER: Array[String] = [GROUP_CAMERA, GROUP_SELECTION, GROUP_HERO, GROUP_MATCH]

## Every managed action exists in project.godot's InputMap. `toggle_help`
## (default F1) is included so the Help Codex key can be rebound, persisted and
## reset like every other binding; SettingsOverlay's Controls tab and the
## in-match HUD/overlay read the live InputMap, so they update automatically.
const ACTION_SPECS: Array[Dictionary] = [
	{"action": &"camera_pan_up", "label": "Pan up", "group": GROUP_CAMERA},
	{"action": &"camera_pan_down", "label": "Pan down", "group": GROUP_CAMERA},
	{"action": &"camera_pan_left", "label": "Pan left", "group": GROUP_CAMERA},
	{"action": &"camera_pan_right", "label": "Pan right", "group": GROUP_CAMERA},
	{"action": &"camera_drag", "label": "Drag pan", "group": GROUP_CAMERA},
	{"action": &"camera_zoom_in", "label": "Zoom in", "group": GROUP_CAMERA},
	{"action": &"camera_zoom_out", "label": "Zoom out", "group": GROUP_CAMERA},
	{"action": &"focus_selection", "label": "Focus selection", "group": GROUP_CAMERA},
	{"action": &"select", "label": "Select", "group": GROUP_SELECTION},
	{"action": &"add_to_selection", "label": "Add / remove unit", "group": GROUP_SELECTION},
	{"action": &"command", "label": "Command", "group": GROUP_SELECTION},
	{"action": &"force_gather", "label": "Force gather", "group": GROUP_SELECTION},
	{"action": &"queue_order", "label": "Queue order", "group": GROUP_SELECTION},
	{"action": &"attack_move", "label": "Attack-move", "group": GROUP_SELECTION},
	{"action": &"patrol", "label": "Patrol", "group": GROUP_SELECTION},
	{"action": &"stop", "label": "Stop", "group": GROUP_SELECTION},
	{"action": &"cycle_stance", "label": "Cycle stance", "group": GROUP_SELECTION},
	{"action": &"toggle_build_menu", "label": "Build menu", "group": GROUP_SELECTION},
	{"action": &"group_1", "label": "Group 1", "group": GROUP_SELECTION},
	{"action": &"group_2", "label": "Group 2", "group": GROUP_SELECTION},
	{"action": &"group_3", "label": "Group 3", "group": GROUP_SELECTION},
	{"action": &"group_4", "label": "Group 4", "group": GROUP_SELECTION},
	{"action": &"group_5", "label": "Group 5", "group": GROUP_SELECTION},
	{"action": &"select_idle_worker", "label": "Select idle worker", "group": GROUP_SELECTION},
	{"action": &"select_all_army", "label": "Select all army", "group": GROUP_SELECTION},
	{"action": &"garrison_alarm", "label": "Garrison alarm", "group": GROUP_SELECTION},
	{"action": &"carry_sheep", "label": "Carry sheep (Worker)", "group": GROUP_SELECTION},
	{"action": &"toggle_hero_mode", "label": "Toggle hero mode", "group": GROUP_HERO},
	{"action": &"hero_sprint", "label": "Hero sprint", "group": GROUP_HERO},
	{"action": &"hero_attack", "label": "Hero attack", "group": GROUP_HERO},
	{"action": &"hero_ranged_aim", "label": "Hero ranged aim", "group": GROUP_HERO},
	{"action": &"hero_skill_mount", "label": "Hero skill: Mount", "group": GROUP_HERO},
	{"action": &"hero_skill_mend", "label": "Hero skill: Mend", "group": GROUP_HERO},
	{"action": &"hero_skill_retinue", "label": "Hero skill: Retinue", "group": GROUP_HERO},
	{"action": &"hero_skill_nation", "label": "Hero skill: Nation", "group": GROUP_HERO},
	{"action": &"toggle_combat_log", "label": "Combat log", "group": GROUP_HERO},
	{"action": &"toggle_help", "label": "Help Codex", "group": GROUP_MATCH},
	{"action": &"cancel_action", "label": "Cancel action / Menu", "group": GROUP_MATCH},
	{"action": &"toggle_hud", "label": "Hide / show HUD", "group": GROUP_MATCH},
	{"action": &"restart_match", "label": "Restart / new skirmish", "group": GROUP_MATCH},
]

static var _events: Dictionary = {}
static var _initialized: bool = false
static var _bootstrapped: bool = false
static var _save_path_override: String = ""


## Path used by automatic saves/loads (DEFAULT_PATH unless a test override is set).
static func get_save_path() -> String:
	return _save_path_override if not _save_path_override.is_empty() else DEFAULT_PATH


## Routes automatic saves/loads to [param path] (test hook). Pass "" to restore.
static func set_save_path_override(path: String) -> void:
	_save_path_override = path


## Loads saved keybinds once at application boot (called by GameSettings.ensure_loaded).
static func ensure_loaded() -> void:
	if _bootstrapped:
		return
	_bootstrapped = true
	load_and_apply(get_save_path())


## Managed actions in Controls-tab order.
static func get_actions() -> Array[StringName]:
	var actions: Array[StringName] = []
	for spec: Dictionary in ACTION_SPECS:
		actions.append(spec["action"] as StringName)
	return actions


## Display label for [param action] (falls back to the action name).
static func get_action_label(action: StringName) -> String:
	for spec: Dictionary in ACTION_SPECS:
		if (spec["action"] as StringName) == action:
			return String(spec["label"])
	return String(action)


## Display group for [param action] ("" when unknown).
static func get_action_group(action: StringName) -> String:
	for spec: Dictionary in ACTION_SPECS:
		if (spec["action"] as StringName) == action:
			return String(spec["group"])
	return ""


## Managed actions of [param group] in display order.
static func get_actions_in_group(group: String) -> Array[StringName]:
	var actions: Array[StringName] = []
	for spec: Dictionary in ACTION_SPECS:
		if String(spec["group"]) == group:
			actions.append(spec["action"] as StringName)
	return actions


## True when [param action] is managed by this service.
static func has_action(action: StringName) -> bool:
	return not get_action_group(action).is_empty()


## Normalized copy of the shipped project InputMap events for [param action].
static func get_default_events(action: StringName) -> Array[InputEvent]:
	var defaults: Array[InputEvent] = []
	var raw: Variant = ProjectSettings.get_setting("input/%s" % String(action), null)
	if raw is Dictionary:
		var raw_events: Variant = (raw as Dictionary).get("events", [])
		if raw_events is Array:
			for event: Variant in raw_events as Array:
				var normalized: InputEvent = _normalize_event(event as InputEvent, true, true)
				if normalized != null:
					defaults.append(normalized)
	if defaults.is_empty() and InputMap.has_action(action) and not _initialized:
		for event: InputEvent in InputMap.action_get_events(action):
			var normalized_live: InputEvent = _normalize_event(event, true, true)
			if normalized_live != null:
				defaults.append(normalized_live)
	return defaults


## Live InputMap events for [param action] (copy).
static func get_bound_events(action: StringName) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	if not InputMap.has_action(action):
		return events
	for event: InputEvent in InputMap.action_get_events(action):
		events.append(event.duplicate(true) as InputEvent)
	return events


## Formatted display labels for every live event bound to [param action].
static func get_bound_keys(action: StringName) -> Array[String]:
	var labels: Array[String] = []
	for event: InputEvent in get_bound_events(action):
		var label: String = format_event_label(event)
		if not label.is_empty() and not labels.has(label):
			labels.append(label)
	return labels


## Label of the primary (first) binding of [param action], "Unbound" when none.
static func get_primary_key_label(action: StringName) -> String:
	var keys: Array[String] = get_bound_keys(action)
	return keys[0] if not keys.is_empty() else "Unbound"


## True when [param action]'s live bindings differ from the shipped defaults.
static func is_rebound(action: StringName) -> bool:
	if not has_action(action):
		return false
	var live: Array = _event_descriptors(get_bound_events(action))
	var defaults: Array = _event_descriptors(get_default_events(action))
	return live != defaults


## Human-readable label for a keyboard or mouse event.
static func format_event_label(event: InputEvent) -> String:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		var code: int = key_event.physical_keycode
		if code == 0:
			code = key_event.keycode
		match code:
			KEY_UP:
				return "↑"
			KEY_DOWN:
				return "↓"
			KEY_LEFT:
				return "←"
			KEY_RIGHT:
				return "→"
			KEY_SPACE:
				return "Space"
			KEY_ENTER, KEY_KP_ENTER:
				return "Enter"
			KEY_ESCAPE:
				return "Esc"
			KEY_SHIFT:
				return "Shift"
			KEY_CTRL:
				return "Ctrl"
		var label: String = OS.get_keycode_string(code)
		if key_event.ctrl_pressed:
			label = "Ctrl+%s" % label
		if key_event.alt_pressed:
			label = "Alt+%s" % label
		if key_event.shift_pressed:
			label = "Shift+%s" % label
		if key_event.meta_pressed:
			label = "Meta+%s" % label
		return label
	if event is InputEventMouseButton:
		match (event as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT:
				return "Left Click"
			MOUSE_BUTTON_RIGHT:
				return "Right Click"
			MOUSE_BUTTON_MIDDLE:
				return "Middle Click"
			MOUSE_BUTTON_WHEEL_UP:
				return "Wheel Up"
			MOUSE_BUTTON_WHEEL_DOWN:
				return "Wheel Down"
	return ""


# --- Persistence --------------------------------------------------------------

## Loads keybinds from [param path] ("" uses [method get_save_path]) and applies
## them to InputMap. Missing or corrupt files fall back to the shipped defaults
## (and still apply them). Returns true only when a saved file was loaded OK.
static func load_and_apply(path: String = "") -> bool:
	_ensure_initialized()
	var target: String = path if not path.is_empty() else get_save_path()
	_reset_in_memory_to_defaults()
	var config := ConfigFile.new()
	var error: Error = config.load(target)
	if error == OK:
		for action: StringName in get_actions():
			if not config.has_section_key(SECTION, String(action)):
				continue
			var parsed: Array[InputEvent] = _parse_saved_events(
				config.get_value(SECTION, String(action), [])
			)
			if not parsed.is_empty():
				_events[action] = parsed
	elif error != ERR_FILE_NOT_FOUND:
		push_warning("KeyBindingService: could not read '%s' (error %d); using default keys." % [target, int(error)])
	apply_to_input_map()
	return error == OK


## Saves every managed action's current events to [param path] ("" uses
## [method get_save_path]). Returns true on success.
static func save(path: String = "") -> bool:
	_ensure_initialized()
	var target: String = path if not path.is_empty() else get_save_path()
	var config := ConfigFile.new()
	for action: StringName in get_actions():
		var serialized: Array = []
		for event: InputEvent in _events.get(action, []) as Array:
			serialized.append(_serialize_event(event))
		config.set_value(SECTION, String(action), serialized)
	var error: Error = config.save(target)
	if error != OK:
		push_warning("KeyBindingService: could not save '%s' (error %d)." % [target, int(error)])
		return false
	return true


## Writes the in-memory events of every managed action to the live InputMap.
static func apply_to_input_map() -> void:
	_ensure_initialized()
	for action: StringName in get_actions():
		_apply_action(action)


# --- Rebinding ----------------------------------------------------------------

## Rebinds the primary binding of [param action] to [param event] (a keyboard
## or mouse-button InputEvent). Returns a dictionary: {ok: bool, reason: String}
## plus conflict_action/conflict_label on rejection and swapped/conflict_action
## on an accepted swap. Reasons: "ok", "unchanged", "swapped", "conflict",
## "unknown_action", "invalid_event", "swap_blocked". With allow_swap = false a
## key held by another action is rejected without changing anything; with
## allow_swap = true the conflicting action receives the old primary event
## (or loses that shared key when a third action also uses the old key).
static func rebind(action: StringName, event: InputEvent, allow_swap: bool = false) -> Dictionary:
	_ensure_initialized()
	if not _events.has(action):
		return {"ok": false, "reason": "unknown_action"}
	var normalized: InputEvent = _normalize_event(event)
	if normalized == null:
		return {"ok": false, "reason": "invalid_event"}
	var current: Array = _events[action] as Array
	if _contains_conflicting(current, normalized):
		return {"ok": true, "reason": "unchanged", "swapped": false}
	var conflicts: Array[StringName] = _find_conflicts(action, normalized)
	if not conflicts.is_empty() and not allow_swap:
		var first: StringName = conflicts[0]
		return {
			"ok": false, "reason": "conflict", "conflict_action": first,
			"conflict_label": get_action_label(first),
			"conflict_actions": conflicts,
		}
	var old_primary: InputEvent = null
	if not current.is_empty():
		old_primary = (current[0] as InputEvent).duplicate(true) as InputEvent
	var updated: Array = current.duplicate(true)
	if updated.is_empty():
		updated.append(normalized)
	else:
		updated[0] = normalized
	# Validate every swap before mutating any action.
	var swap_plan: Dictionary = {}
	if allow_swap:
		for other: StringName in conflicts:
			var other_events: Array = (_events[other] as Array).duplicate(true)
			var index: int = _first_conflicting_index(other_events, normalized)
			if index < 0:
				continue
			var replacement: InputEvent = null
			if old_primary != null and _find_conflicts_excluding(old_primary, [action, other]).is_empty():
				replacement = _normalize_event(old_primary, true, true)
			if replacement != null:
				other_events[index] = replacement
			elif other_events.size() > 1:
				other_events.remove_at(index)
			else:
				return {
					"ok": false, "reason": "swap_blocked", "conflict_action": other,
					"conflict_label": get_action_label(other),
				}
			swap_plan[other] = other_events
	_events[action] = updated
	_apply_action(action)
	var swapped_actions: Array[StringName] = []
	for other: StringName in swap_plan.keys():
		_events[other] = swap_plan[other]
		_apply_action(other)
		swapped_actions.append(other)
	if not swapped_actions.is_empty():
		return {
			"ok": true, "reason": "swapped", "swapped": true,
			"conflict_action": swapped_actions[0],
			"conflict_label": get_action_label(swapped_actions[0]),
			"swapped_actions": swapped_actions,
		}
	return {"ok": true, "reason": "ok", "swapped": false}


## Restores the shipped default bindings of [param action]. Returns false for an
## unknown action. Changes stay in memory until [method save] or a UI save.
static func reset_action(action: StringName) -> bool:
	_ensure_initialized()
	if not _events.has(action):
		return false
	_events[action] = get_default_events(action)
	_apply_action(action)
	return true


## Restores the shipped default bindings of every managed action.
static func reset_all() -> void:
	_ensure_initialized()
	_reset_in_memory_to_defaults()
	apply_to_input_map()


# --- Internals ----------------------------------------------------------------

static func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	_reset_in_memory_to_defaults()


static func _reset_in_memory_to_defaults() -> void:
	_events = {}
	for action: StringName in get_actions():
		_events[action] = get_default_events(action)


static func _apply_action(action: StringName) -> void:
	if not InputMap.has_action(action):
		return
	InputMap.action_erase_events(action)
	for event: InputEvent in _events.get(action, []) as Array:
		InputMap.action_add_event(action, (event as InputEvent).duplicate(true) as InputEvent)


## Normalizes an event for storage/InputMap. Unless [param allow_reserved] is
## true (shipped defaults and swap targets), Esc and pure modifier keys are
## rejected so user rebinds cannot steal the capture-cancel or modifier actions.
static func _normalize_event(event: InputEvent, allow_reserved: bool = false, preserve_modifiers: bool = false) -> InputEvent:
	if event == null:
		return null
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		var code: int = key_event.physical_keycode
		if code == 0:
			code = key_event.keycode
		if code == 0:
			return null
		if not allow_reserved:
			if code == KEY_ESCAPE:
				return null
			if code == KEY_SHIFT or code == KEY_CTRL or code == KEY_ALT or code == KEY_META:
				return null
		var key_out := InputEventKey.new()
		key_out.physical_keycode = code
		key_out.device = KEY_DEVICE
		key_out.pressed = false
		if preserve_modifiers:
			key_out.shift_pressed = key_event.shift_pressed
			key_out.ctrl_pressed = key_event.ctrl_pressed
			key_out.alt_pressed = key_event.alt_pressed
			key_out.meta_pressed = key_event.meta_pressed
		return key_out
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_NONE:
			return null
		var mouse_out := InputEventMouseButton.new()
		mouse_out.button_index = mouse_event.button_index
		mouse_out.device = MOUSE_DEVICE
		mouse_out.pressed = false
		return mouse_out
	return null


## True when two events refer to the same physical key or mouse button
## (modifier state is intentionally ignored for conflict detection).
static func _events_conflict(first: InputEvent, second: InputEvent) -> bool:
	if first is InputEventKey and second is InputEventKey:
		return _key_code(first as InputEventKey) == _key_code(second as InputEventKey)
	if first is InputEventMouseButton and second is InputEventMouseButton:
		return (first as InputEventMouseButton).button_index == (second as InputEventMouseButton).button_index
	return false


static func _key_code(event: InputEventKey) -> int:
	return event.physical_keycode if event.physical_keycode != 0 else event.keycode


static func _contains_conflicting(events: Array, candidate: InputEvent) -> bool:
	for event: Variant in events:
		if _events_conflict(event as InputEvent, candidate):
			return true
	return false


static func _first_conflicting_index(events: Array, candidate: InputEvent) -> int:
	for index: int in range(events.size()):
		if _events_conflict(events[index] as InputEvent, candidate):
			return index
	return -1


static func _find_conflicts(action: StringName, candidate: InputEvent) -> Array[StringName]:
	return _find_conflicts_excluding(candidate, [action])


static func _find_conflicts_excluding(candidate: InputEvent, ignored: Array) -> Array[StringName]:
	var conflicts: Array[StringName] = []
	for other: StringName in get_actions():
		if ignored.has(other):
			continue
		if _contains_conflicting(_events.get(other, []) as Array, candidate):
			conflicts.append(other)
	return conflicts


static func _serialize_event(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		return {
			"type": "key", "code": _key_code(key_event),
			"shift": key_event.shift_pressed, "ctrl": key_event.ctrl_pressed,
			"alt": key_event.alt_pressed, "meta": key_event.meta_pressed,
		}
	if event is InputEventMouseButton:
		return {"type": "mouse", "button": int((event as InputEventMouseButton).button_index)}
	return {}


static func _parse_saved_events(raw: Variant) -> Array[InputEvent]:
	var parsed: Array[InputEvent] = []
	if not (raw is Array):
		return parsed
	for entry: Variant in raw as Array:
		if not (entry is Dictionary):
			return [] as Array[InputEvent]
		var data: Dictionary = entry as Dictionary
		var kind: String = String(data.get("type", ""))
		if kind == "key":
			var key_event := InputEventKey.new()
			key_event.physical_keycode = int(data.get("code", 0)) as Key
			key_event.device = KEY_DEVICE
			key_event.shift_pressed = bool(data.get("shift", false))
			key_event.ctrl_pressed = bool(data.get("ctrl", false))
			key_event.alt_pressed = bool(data.get("alt", false))
			key_event.meta_pressed = bool(data.get("meta", false))
			var normalized_key: InputEvent = _normalize_event(key_event, false, true)
			if normalized_key == null:
				return [] as Array[InputEvent]
			parsed.append(normalized_key)
		elif kind == "mouse":
			var mouse_event := InputEventMouseButton.new()
			mouse_event.button_index = int(data.get("button", 0)) as MouseButton
			mouse_event.device = MOUSE_DEVICE
			var normalized_mouse: InputEvent = _normalize_event(mouse_event)
			if normalized_mouse == null:
				return [] as Array[InputEvent]
			parsed.append(normalized_mouse)
		else:
			return [] as Array[InputEvent]
	return parsed


static func _event_descriptors(events: Array[InputEvent]) -> Array[String]:
	var descriptors: Array[String] = []
	for event: InputEvent in events:
		descriptors.append(JSON.stringify(_serialize_event(event)))
	return descriptors


# --- Test Hooks ---------------------------------------------------------------

## Test hook: check if service is initialized.
static func is_initialized() -> bool:
	return _initialized


## Test hook: reset for testing (clear bootstrapped state and in-memory events).
static func reset_for_testing() -> void:
	_bootstrapped = false
	_initialized = true
	_events.clear()
	_reset_in_memory_to_defaults()
	apply_to_input_map()
