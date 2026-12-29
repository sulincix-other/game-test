class_name SkirmishCommandInput
extends RefCounted
## One-shot attack-move / patrol / worker target cursor mode state and order
## dispatch helper.
## Pure state: the controller owns picking and SkirmishWorld owns validation.

const MODE_NONE: StringName = &""
const MODE_ATTACK_MOVE: StringName = &"attack_move"
const MODE_PATROL: StringName = &"patrol"
const MODE_PLANT_SAPLING: StringName = &"plant_sapling"
const MODE_DEMOLISH: StringName = &"demolish"
const MODE_CARRY_SHEEP: StringName = &"carry_sheep"
const MODES: Array[StringName] = [MODE_ATTACK_MOVE, MODE_PATROL, MODE_PLANT_SAPLING, MODE_DEMOLISH, MODE_CARRY_SHEEP]
## Modes whose left-click targets an entity (resolved by the input router), not ground.
const ENTITY_TARGET_MODES: Array[StringName] = [MODE_DEMOLISH, MODE_CARRY_SHEEP]
const MODE_COLORS: Dictionary = {
	MODE_ATTACK_MOVE: Color(0.95, 0.42, 0.30, 1.0),
	MODE_PATROL: Color(0.36, 0.72, 0.95, 1.0),
	MODE_PLANT_SAPLING: Color(0.56, 0.86, 0.48, 1.0),
	MODE_DEMOLISH: Color(0.92, 0.66, 0.34, 1.0),
	MODE_CARRY_SHEEP: Color(0.96, 0.93, 0.80, 1.0),
}

var _mode: StringName = MODE_NONE


func get_mode() -> StringName:
	return _mode


func is_active() -> bool:
	return _mode != MODE_NONE


func begin(mode: StringName) -> bool:
	if not MODES.has(mode):
		return false
	_mode = mode
	return true


func cancel() -> void:
	_mode = MODE_NONE


func get_hint_text() -> String:
	return hint_for(_mode)


func get_cursor_color() -> Color:
	return color_for(_mode)


static func hint_for(mode: StringName) -> String:
	match mode:
		MODE_ATTACK_MOVE:
			return "Attack-move: left-click ground (Shift queues) — right-click / Esc cancels"
		MODE_PATROL:
			return "Patrol: left-click ground (Shift queues) — right-click / Esc cancels"
		MODE_PLANT_SAPLING:
			return "Plant sapling: left-click ground to send a Worker (%d food, grows in %s) — right-click / Esc cancels" % [
				TreePlantingRules.FOOD_COST, TreePlantingRules.format_grow_time()
			]
		MODE_DEMOLISH:
			return "Dismantle: left-click a neutral wooden bridge or ditch to send Workers (Delete) — right-click / Esc cancels"
		MODE_CARRY_SHEEP:
			return "Carry sheep: left-click a live sheep — a Worker picks it up; move him to set it down — right-click / Esc cancels"
	return ""


static func color_for(mode: StringName) -> Color:
	return MODE_COLORS.get(mode, Color(0.95, 0.91, 0.78, 1.0)) as Color


## Issues the active one-shot order through the authoritative world API. Always
## clears the mode. Returns `{ok, message, is_error, mode, queued}`.
func issue(
	world: Object, player_id: int, unit_ids: Array[int], destination: Vector3, queued: bool = false
) -> Dictionary:
	var mode: StringName = _mode
	_mode = MODE_NONE
	if mode == MODE_NONE:
		return {"ok": false, "message": "No command mode active.", "is_error": true, "mode": mode, "queued": queued}
	if world == null or not is_instance_valid(world):
		return {"ok": false, "message": "Skirmish world is not ready.", "is_error": true, "mode": mode, "queued": queued}
	if unit_ids.is_empty():
		return {"ok": false, "message": "Select your own units first.", "is_error": true, "mode": mode, "queued": queued}
	if mode == MODE_DEMOLISH:
		return {"ok": false, "message": "Click a neutral bridge or ditch to dismantle.", "is_error": true, "mode": mode, "queued": false}
	if mode == MODE_CARRY_SHEEP:
		return {"ok": false, "message": "Click a live sheep to carry it.", "is_error": true, "mode": mode, "queued": false}
	if mode == MODE_PLANT_SAPLING:
		if not world.has_method("request_plant_sapling"):
			return {"ok": false, "message": "Skirmish world is not ready.", "is_error": true, "mode": mode, "queued": false}
		var planted_raw: Variant = world.call("request_plant_sapling", player_id, destination, unit_ids)
		var planted: Dictionary = planted_raw as Dictionary if planted_raw is Dictionary else {}
		var planted_ok: bool = bool(planted.get("ok", false))
		return {
			"ok": planted_ok,
			"message": str(planted.get("message", "Worker heading to plant a sapling." if planted_ok else "Cannot plant there.")),
			"is_error": not planted_ok,
			"mode": mode, "queued": false,
		}
	var method: StringName = &"request_attack_move" if mode == MODE_ATTACK_MOVE else &"request_patrol"
	if not world.has_method(method):
		return {"ok": false, "message": "Skirmish world is not ready.", "is_error": true, "mode": mode, "queued": queued}
	var ok: bool = bool(world.call(method, player_id, unit_ids, destination, &"", queued))
	var noun: String = "Attack-move" if mode == MODE_ATTACK_MOVE else "Patrol"
	var message: String = ""
	if ok:
		message = "Queued: %s." % noun if queued else "%s." % ("Attack-moving" if mode == MODE_ATTACK_MOVE else "Patrolling")
	else:
		message = "Cannot %s there." % ("attack-move" if mode == MODE_ATTACK_MOVE else "patrol")
	return {"ok": ok, "message": message, "is_error": not ok, "mode": mode, "queued": queued}
