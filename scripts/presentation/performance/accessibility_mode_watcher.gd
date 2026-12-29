class_name AccessibilityModeWatcher
extends RefCounted
## Presentation-only shared watcher for the active colorblind palette mode.
##
## Replaces one engine `_process` callback per unit and per resource node with a
## single throttled processor node that emits `mode_changed` when the active
## [AccessibilityPalette] mode actually changes. Listeners are connected once
## and are released automatically when their target object is freed.

const POLL_INTERVAL: float = 0.12
const PROCESSOR_NAME: String = "AccessibilityModeWatcher"


class _Processor:
	extends Node
	signal mode_changed(mode: int)

	var _elapsed: float = 0.0
	var _last_mode: int = -1

	func _process(delta: float) -> void:
		_elapsed += maxf(delta, 0.0)
		if _elapsed < POLL_INTERVAL:
			return
		_elapsed = 0.0
		var mode: int = AccessibilityPalette.get_active_mode()
		if mode != _last_mode:
			_last_mode = mode
			mode_changed.emit(mode)


static var _processor: Node = null


## Connects [param callback] to shared mode-change notifications (idempotent).
## Returns true when the listener is connected.
static func watch(callback: Callable) -> bool:
	if not callback.is_valid():
		return false
	var processor: Node = _ensure_processor()
	if processor == null:
		return false
	var sig: Signal = Signal(processor, &"mode_changed")
	if not sig.is_connected(callback):
		sig.connect(callback)
	return true


static func is_watching(callback: Callable) -> bool:
	if _processor == null or not is_instance_valid(_processor) or not callback.is_valid():
		return false
	return Signal(_processor, &"mode_changed").is_connected(callback)


static func get_mode() -> int:
	return AccessibilityPalette.get_active_mode()


static func reset() -> void:
	if _processor != null and is_instance_valid(_processor):
		_processor.queue_free()
	_processor = null


static func _ensure_processor() -> Node:
	if _processor != null and is_instance_valid(_processor):
		return _processor
	var loop: MainLoop = Engine.get_main_loop()
	if not (loop is SceneTree):
		return null
	var tree: SceneTree = loop as SceneTree
	if tree.root == null:
		return null
	var node: _Processor = _Processor.new()
	node.name = PROCESSOR_NAME
	node.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(node)
	_processor = node
	return _processor
