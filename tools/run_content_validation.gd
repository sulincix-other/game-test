extends SceneTree
## Headless content integrity entry point.
## Usage: godot --headless --path <project> --script res://tools/run_content_validation.gd
## Exits 0 when the scan reports zero errors, 1 otherwise.

const ValidatorScript: GDScript = preload("res://tools/content_validator.gd")


func _initialize() -> void:
	var validator: RefCounted = ValidatorScript.new()
	var report: Dictionary = validator.call("validate_all")
	print(validator.call("format_report", report))
	var counts: Dictionary = report.get("counts", {})
	print("RESULT: %s (%d error(s), %d warning(s))" % [
		"PASSED" if bool(report.get("ok", false)) else "FAILED",
		int(counts.get("errors", 0)), int(counts.get("warnings", 0)),
	])
	quit(0 if bool(report.get("ok", false)) else 1)
