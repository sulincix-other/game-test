class_name NetworkMatchTargetModes
extends RefCounted
## Entity-target command modes for [NetworkMatchInput] (Dismantle, Carry Sheep):
## resolves the clicked mirrored entity/resource and sends the strict intent.
## Duck-typed against the input node; the server validates every request.


## Left-click while an entity-target mode is active. Clears the mode first.
static func handle_click(input: Object, mode: StringName, screen_pos: Vector2) -> void:
	input.call("cancel_command_mode")
	var presenter: Object = input.get("_presenter") as Object
	var camera: Camera3D = input.get("_camera") as Camera3D
	var mirror: NetworkMatchMirror = input.get("_mirror") as NetworkMatchMirror
	if presenter == null or mirror == null:
		return
	var picked: Dictionary = presenter.call("pick_attack_target_at_screen", screen_pos, camera) as Dictionary
	var picked_type: String = String(picked.get("type", "none"))
	var picked_id: int = int(picked.get("id", 0))
	if mode == SkirmishCommandInput.MODE_CARRY_SHEEP:
		_handle_carry(input, mirror, picked_type, picked_id)
		return
	var entry: Dictionary = mirror.get_entity(picked_id) if picked_type == "entity" and picked_id > 0 else {}
	if not NetworkMatchIntents.is_demolishable_entry(entry):
		input.emit_signal(&"feedback", "Select a neutral bridge or ditch.", true)
		return
	if int(input.call("issue_demolish", picked_id)) > 0:
		input.emit_signal(&"feedback", "Dismantling %s." % NetworkMatchMirror.display_name_for_entity(entry), false)


static func _handle_carry(input: Object, mirror: NetworkMatchMirror, picked_type: String, picked_id: int) -> void:
	var target: Dictionary = (
		NetworkMatchIntents.describe_resource_target(mirror, picked_id)
		if picked_type == "resource" and picked_id > 0 else {}
	)
	if not is_carryable_sheep_target(target):
		input.emit_signal(&"feedback", "Click a live sheep to carry it.", true)
		return
	if int(input.call("issue_carry_sheep", picked_id)) > 0:
		input.emit_signal(&"feedback", "Worker sent to carry the sheep.", false)


## True for a described resource target that is a live, uncarried sheep.
static func is_carryable_sheep_target(target: Dictionary) -> bool:
	return (
		target.get("type", NetworkMatchIntents.TARGET_NONE) == NetworkMatchIntents.TARGET_RESOURCE
		and target.get("resource_kind", &"") == &"sheep"
		and not bool(target.get("carried", false))
	)
