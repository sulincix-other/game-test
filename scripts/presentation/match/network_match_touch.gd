class_name NetworkMatchTouch
extends RefCounted
## Hosts [SkirmishTouchControls] for the networked skirmish match scene.
##
## Mirrors the local SkirmishMatch wiring: the touch layer sits beside
## [NetworkMatchInput] (which stays the mouse/keyboard + intent owner) and is
## marked pausable so Help/Inspect scene-tree pauses stop touch input alongside
## the world input node. Commands route through
## [method TouchCommandController.handle_command] into the existing network
## intent path; gameplay authority stays on the dedicated server.

var _controls: SkirmishTouchControls = null


## Creates, names, parents and configures the touch layer under [param match_node].
## [param interactive_check] is an optional extra Callable gate supplied by the match.
func setup(
	match_node: Node,
	input: TouchCommandController,
	camera_rig: RtsCameraController,
	interactive_check: Callable = Callable()
) -> void:
	if match_node == null or input == null:
		return
	_controls = SkirmishTouchControls.new()
	_controls.name = "SkirmishTouch"
	_controls.process_mode = Node.PROCESS_MODE_PAUSABLE
	match_node.add_child(_controls)
	_controls.configure(input, camera_rig, interactive_check)


## The attached touch layer, or null before [method setup].
func get_controls() -> SkirmishTouchControls:
	return _controls


## Cancels any active touch gesture and clears emulated-mouse suppression.
func cancel_gesture() -> void:
	if _controls != null and is_instance_valid(_controls):
		_controls.cancel_gesture()
