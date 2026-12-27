extends "res://tests/framework/test_case.gd"
## Unit tests for TextFocusGuard: only visible, editable LineEdit/TextEdit
## controls with GUI focus count as typing focus.


func _root_control() -> Control:
	var root := Control.new()
	root.name = "GuardRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_root_node(root)
	return root


func test_guard_detects_only_visible_editable_text_fields() -> void:
	var root: Control = _root_control()
	await get_scene_tree().process_frame
	var viewport: Viewport = root.get_viewport()
	assert_not_null(viewport, "root control has a viewport")
	if viewport == null:
		return
	assert_false(TextFocusGuard.is_text_input_focused(viewport), "no focus owner is not text focus")
	assert_false(TextFocusGuard.is_text_input_focused(null), "null viewport safe")
	assert_false(TextFocusGuard.is_text_control_focused(null), "null control safe")
	assert_false(TextFocusGuard.has_text_focus(null), "null node safe")

	var button := Button.new()
	root.add_child(button)
	var line := LineEdit.new()
	root.add_child(line)
	var text_edit := TextEdit.new()
	root.add_child(text_edit)
	await get_scene_tree().process_frame
	button.grab_focus()
	assert_false(TextFocusGuard.is_text_input_focused(viewport), "button focus is not text input")
	assert_false(TextFocusGuard.is_text_control_focused(button), "button is not a text field")

	line.grab_focus()
	assert_true(TextFocusGuard.is_text_input_focused(viewport), "editable LineEdit with focus detected")
	assert_true(TextFocusGuard.is_text_control_focused(line), "LineEdit control detected")
	assert_true(TextFocusGuard.has_text_focus(line), "has_text_focus true on field")
	assert_true(TextFocusGuard.has_text_focus(button), "sibling node shares viewport text focus")
	var orphan := LineEdit.new()
	assert_false(TextFocusGuard.is_text_control_focused(orphan), "field outside the tree ignored")
	assert_false(TextFocusGuard.has_text_focus(orphan), "outside-tree node has no viewport")
	orphan.free()

	line.editable = false
	assert_false(TextFocusGuard.is_text_input_focused(viewport), "read-only LineEdit never blocks input")
	line.editable = true
	line.visible = false
	assert_false(TextFocusGuard.is_text_input_focused(viewport), "hidden LineEdit never blocks input")
	line.visible = true
	line.grab_focus()
	assert_true(TextFocusGuard.is_text_input_focused(viewport), "visible editable LineEdit blocks again")

	text_edit.grab_focus()
	assert_true(TextFocusGuard.is_text_input_focused(viewport), "editable TextEdit with focus detected")
	text_edit.editable = false
	assert_false(TextFocusGuard.is_text_input_focused(viewport), "read-only TextEdit never blocks input")
	text_edit.editable = true
	assert_true(TextFocusGuard.is_text_input_focused(viewport), "editable TextEdit blocks again")

	text_edit.release_focus()
	assert_false(TextFocusGuard.is_text_input_focused(viewport), "released focus clears guard")
