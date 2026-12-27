@tool
extends EditorScript
## Editor entry point: File > Run (Ctrl+Shift+X) prints the content integrity
## report for res://data to the Output panel. Uses the same validator as the
## headless tools/run_content_validation.gd entry point.

const ValidatorScript: GDScript = preload("res://tools/content_validator.gd")


func _run() -> void:
	var validator: RefCounted = ValidatorScript.new()
	var report: Dictionary = validator.call("validate_all")
	print(validator.call("format_report", report))
