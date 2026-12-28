class_name NetworkCommandMode
extends RefCounted
## Client-side command-layer mode + formation preference for the networked
## match. Holds no authoritative state: orders carry the preference to the
## server, which validates and executes them.

var _mode_input: SkirmishCommandInput = SkirmishCommandInput.new()
var _formation: StringName = &""


func is_active() -> bool:
	return _mode_input.is_active()


func get_mode() -> StringName:
	return _mode_input.get_mode()


func get_hint_text() -> String:
	return _mode_input.get_hint_text()


func get_cursor_color() -> Color:
	return _mode_input.get_cursor_color()


func begin(mode: StringName) -> bool:
	return _mode_input.begin(mode)


func cancel() -> void:
	_mode_input.cancel()


func get_formation_preference() -> StringName:
	return _formation


func set_formation_preference(formation: StringName) -> bool:
	if not FormationRules.is_valid(formation):
		return false
	_formation = FormationRules.normalize(formation)
	return true
