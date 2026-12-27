extends "res://tests/framework/test_case.gd"
## Maintainability guardrails (AGENTS.md sections 5, 16, 22).
##
## Scans every GDScript file under res://scripts and res://tests and enforces
## the habits that keep the codebase readable: typed public APIs, no debug
## leftovers, no unfinished markers and a file-size budget. Legacy oversized
## scripts are grandfathered in LEGACY_LARGE_SCRIPTS and must be split by the
## maintainability pass; new scripts may not exceed MAX_SCRIPT_LINES.

const MAX_SCRIPT_LINES: int = 1000
const LEGACY_LARGE_SCRIPTS: Array[String] = [
	"res://scripts/application/services/skirmish_world.gd",
	"res://scripts/presentation/skirmish/skirmish_hud.gd",
	"res://scripts/presentation/skirmish/skirmish_hud_icons.gd",
	"res://scripts/presentation/content/character_model_factory.gd",
	"res://scripts/presentation/animation/battlefield_vfx_controller.gd",
	"res://scripts/presentation/content/structure_model_factory.gd",
	"res://scripts/presentation/skirmish/skirmish_match.gd",
	"res://scripts/presentation/content/roster_character_factory.gd",
	"res://scripts/domain/maps/map_generator.gd",
	"res://scripts/ai/skirmish_ai_controller.gd",
]


func test_scripts_have_no_debug_or_unfinished_markers() -> void:
	var violations: Array[String] = []
	for path: String in _collect_scripts("res://scripts") + _collect_scripts("res://tests"):
		var lines: PackedStringArray = _read_lines(path)
		for index: int in range(lines.size()):
			var line: String = lines[index]
			if line.begins_with("\t") or line.begins_with(" "):
				pass
			var code: String = line.strip_edges()
			if code.begins_with("#"):
				if _contains_marker(code, "TODO") or _contains_marker(code, "FIXME") or _contains_marker(code, "HACK"):
					violations.append("%s:%d unfinished marker" % [path, index + 1])
				continue
			if path.begins_with("res://scripts/") and _has_print_call(code):
				violations.append("%s:%d print() debug call" % [path, index + 1])
			if code.begins_with("breakpoint"):
				violations.append("%s:%d breakpoint call" % [path, index + 1])
	assert_eq(violations.size(), 0, "Debug/unfinished markers:\n%s" % "\n".join(violations))


func test_public_functions_are_fully_typed() -> void:
	var violations: Array[String] = []
	for path: String in _collect_scripts("res://scripts"):
		var lines: PackedStringArray = _read_lines(path)
		var index: int = 0
		while index < lines.size():
			var line: String = lines[index]
			var signature: String = line
			var name_match: RegExMatch = _func_name_regex().search(line)
			if name_match == null:
				index += 1
				continue
			var function_name: String = name_match.get_string(1)
			var cursor: int = index
			while _paren_balance(signature) > 0 and cursor + 1 < lines.size():
				cursor += 1
				signature += " " + lines[cursor].strip_edges()
			if not function_name.begins_with("_"):
				var problem: String = _typing_problem(signature, function_name)
				if problem != "":
					violations.append("%s:%d %s — %s" % [path, index + 1, function_name, problem])
			index = cursor + 1
	assert_eq(violations.size(), 0, "Untyped public functions:\n%s" % "\n".join(violations))


func test_script_size_budget() -> void:
	var violations: Array[String] = []
	for path: String in _collect_scripts("res://scripts"):
		if LEGACY_LARGE_SCRIPTS.has(path):
			continue
		var line_count: int = _read_lines(path).size()
		if line_count > MAX_SCRIPT_LINES:
			violations.append("%s: %d lines (budget %d)" % [path, line_count, MAX_SCRIPT_LINES])
	assert_eq(violations.size(), 0, "Scripts over the size budget (split by responsibility):\n%s" % "\n".join(violations))


func test_scripts_are_discoverable_and_non_empty() -> void:
	var scripts: Array[String] = _collect_scripts("res://scripts")
	assert_greater(float(scripts.size()), 40.0, "expected project scripts to be discovered")
	for path: String in scripts:
		var lines: PackedStringArray = _read_lines(path)
		assert_greater(float(lines.size()), 0.0, "%s should not be empty" % path)
		var has_type_declaration: bool = false
		for line: String in lines:
			if line.begins_with("class_name ") or line.begins_with("extends "):
				has_type_declaration = true
				break
		assert_true(has_type_declaration, "%s must declare class_name or extends" % path)


func _typing_problem(signature: String, function_name: String) -> String:
	var open: int = signature.find("(")
	var close: int = signature.rfind(")")
	if open < 0 or close < 0 or close < open:
		return "malformed signature"
	var params: String = signature.substr(open + 1, close - open - 1).strip_edges()
	if params != "":
		for raw_param: String in params.split(","):
			var param: String = raw_param.strip_edges()
			if param == "":
				continue
			if not param.contains(":"):
				return "parameter '%s' missing type" % param
			if param.contains("=") and not param.split("=")[0].contains(":"):
				return "parameter '%s' missing type" % param
	if not signature.substr(close).contains("->"):
		return "missing return type"
	return ""


func _paren_balance(text: String) -> int:
	return text.count("(") - text.count(")")


func _func_name_regex() -> RegEx:
	if _cached_func_regex == null:
		_cached_func_regex = RegEx.new()
		_cached_func_regex.compile("^(?:static )?func ([A-Za-z0-9_]+)\\(")
	return _cached_func_regex


var _cached_func_regex: RegEx = null


func _has_print_call(code: String) -> bool:
	if _cached_print_regex == null:
		_cached_print_regex = RegEx.new()
		_cached_print_regex.compile("(^|[^A-Za-z0-9_\\.])prints?\\s*\\(")
	var without_comment: String = code.split("#")[0]
	return _cached_print_regex.search(without_comment) != null


var _cached_print_regex: RegEx = null


func _contains_marker(line: String, marker: String) -> bool:
	var pattern: RegEx = RegEx.new()
	pattern.compile("\\b%s\\b" % marker)
	return pattern.search(line) != null


func _collect_scripts(root: String) -> Array[String]:
	var found: Array[String] = []
	_collect_recursive(root, found)
	found.sort()
	return found


func _collect_recursive(directory_path: String, found: Array[String]) -> void:
	var directory: DirAccess = DirAccess.open(directory_path)
	if directory == null:
		return
	directory.list_dir_begin()
	var entry: String = directory.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = directory.get_next()
			continue
		var full_path: String = "%s/%s" % [directory_path, entry]
		if directory.current_is_dir():
			_collect_recursive(full_path, found)
		elif entry.ends_with(".gd"):
			found.append(full_path)
		entry = directory.get_next()
	directory.list_dir_end()


func _read_lines(path: String) -> PackedStringArray:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return PackedStringArray()
	var text: String = file.get_as_text()
	file.close()
	return text.split("\n")
