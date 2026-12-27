extends RefCounted
## Minimal zero-dependency test case used by tests/run_tests.gd.
##
## Test scripts extend this file, define `test_*` methods, and use the
## assertion helpers. Test methods may be coroutines (`await`) for integration
## tests that need physics frames.

var _failures: Array[String] = []
var _assertion_count: int = 0
var _root_nodes: Array[Node] = []


func before_each() -> void:
	pass


func after_each() -> void:
	pass


func reset_test_state() -> void:
	_failures.clear()
	_assertion_count = 0
	_root_nodes.clear()


func get_failures() -> Array[String]:
	return _failures.duplicate()


func get_failure_count() -> int:
	return _failures.size()


func get_assertion_count() -> int:
	return _assertion_count


func get_scene_tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## Registers a node for automatic cleanup after the current test.
func add_root_node(node: Node) -> void:
	if node == null:
		return
	_root_nodes.append(node)
	get_scene_tree().root.add_child(node)


## Frees tracked nodes and waits until they leave the tree.
func cleanup_root_nodes() -> void:
	for node: Node in _root_nodes:
		if is_instance_valid(node) and node.is_inside_tree():
			node.queue_free()
	_root_nodes.clear()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


## Awaits the requested number of physics frames (and one process frame each).
func wait_physics_frames(count: int) -> void:
	var tree: SceneTree = get_scene_tree()
	for _index: int in range(maxi(count, 0)):
		await tree.physics_frame
		await tree.process_frame


func fail(message: String) -> void:
	_failures.append(message)


func assert_true(condition: bool, message: String = "") -> void:
	_assertion_count += 1
	if not condition:
		_record("Expected true. %s" % message)


func assert_false(condition: bool, message: String = "") -> void:
	_assertion_count += 1
	if condition:
		_record("Expected false. %s" % message)


func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	_assertion_count += 1
	if actual != expected:
		_record("Expected %s, got %s. %s" % [var_to_str(expected), var_to_str(actual), message])


func assert_almost_eq(actual: float, expected: float, tolerance: float = 0.001, message: String = "") -> void:
	_assertion_count += 1
	if is_nan(actual) or is_nan(expected) or absf(actual - expected) > tolerance:
		_record("Expected %.5f +/- %.5f, got %.5f. %s" % [expected, tolerance, actual, message])


func assert_greater(actual: float, threshold: float, message: String = "") -> void:
	_assertion_count += 1
	if not (actual > threshold):
		_record("Expected %.5f > %.5f. %s" % [actual, threshold, message])


func assert_less_equal(actual: float, threshold: float, message: String = "") -> void:
	_assertion_count += 1
	if not (actual <= threshold):
		_record("Expected %.5f <= %.5f. %s" % [actual, threshold, message])


func assert_null(value: Variant, message: String = "") -> void:
	_assertion_count += 1
	if value != null:
		_record("Expected null, got %s. %s" % [var_to_str(value), message])


func assert_not_null(value: Variant, message: String = "") -> void:
	_assertion_count += 1
	if value == null:
		_record("Expected non-null value. %s" % message)


func _record(message: String) -> void:
	_failures.append(message.strip_edges())
