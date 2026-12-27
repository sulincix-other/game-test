extends "res://tests/framework/test_case.gd"
## UI copy hygiene guardrails.
##
## Every user-facing label in the game must be English and must never fall back
## to an abbreviated "..." / "…" form: labels wrap, widen or scroll instead of
## trimming their text. This suite scans every GDScript and scene under
## res://scripts and res://scenes, ignoring comments and resource paths.

const SCAN_ROOTS: Array[String] = ["res://scripts", "res://scenes"]
## Chat input aliases only (typed by players, never displayed): the domain chat
## policy intentionally accepts Turkish team-channel prefixes such as "takım".
const TURKISH_INPUT_ALIAS_ALLOWLIST: Array[String] = [
	"res://scripts/domain/chat/chat_policy.gd",
]
const TURKISH_CHARACTERS: String = "çğıöşüÇĞİÖŞÜ"
const ELLIPSIS_CHAR: String = "…"
const ELLIPSIS_ASCII: String = "..."


func test_no_turkish_characters_in_user_facing_scripts_and_scenes() -> void:
	var violations: Array[String] = []
	for path: String in _collect_files():
		if TURKISH_INPUT_ALIAS_ALLOWLIST.has(path):
			continue
		var lines: PackedStringArray = _read_lines(path)
		for index: int in range(lines.size()):
			var code: String = _strip_comment(lines[index], path)
			if code.is_empty():
				continue
			if _contains_turkish_character(code):
				violations.append("%s:%d Turkish character in user-facing text" % [path, index + 1])
	assert_eq(violations.size(), 0, "Turkish text found in scripts/scenes:\n%s" % "\n".join(violations))


func test_no_ellipsis_or_ellipsis_trimming_in_scripts_and_scenes() -> void:
	var violations: Array[String] = []
	for path: String in _collect_files():
		var lines: PackedStringArray = _read_lines(path)
		for index: int in range(lines.size()):
			var code: String = _strip_comment(lines[index], path)
			if code.is_empty():
				continue
			if path.ends_with(".gd") and code.contains("OVERRUN_TRIM_ELLIPSIS"):
				violations.append("%s:%d OVERRUN_TRIM_ELLIPSIS abbreviates user-facing text" % [path, index + 1])
			var stripped: String = _strip_resource_paths(code)
			if stripped.contains(ELLIPSIS_ASCII) or stripped.contains(ELLIPSIS_CHAR):
				violations.append("%s:%d ellipsis abbreviation in user-facing text" % [path, index + 1])
	assert_eq(violations.size(), 0, "Ellipsis/truncation found in scripts/scenes:\n%s" % "\n".join(violations))


func test_scanner_ignores_comments_and_paths_but_flags_ui_strings() -> void:
	var comment_code: String = _strip_comment("var label := \"Save\" # Loading...", "res://scripts/sample.gd")
	assert_false(comment_code.contains(ELLIPSIS_ASCII), "comment ellipsis is ignored")
	var string_code: String = _strip_comment("var label := \"Loading...\"", "res://scripts/sample.gd")
	assert_true(string_code.contains(ELLIPSIS_ASCII), "string literal ellipsis is flagged")
	var scene_code: String = _strip_comment("text = \"Choose a map…\"", "res://scenes/sample.tscn")
	assert_true(scene_code.contains(ELLIPSIS_CHAR), "scene text ellipsis is flagged")
	assert_false(_strip_resource_paths("var path := \"res://data/.../item.tres\"").contains(ELLIPSIS_ASCII), "resource paths are ignored")
	assert_true(_contains_turkish_character("\"Seçim\""), "Turkish characters are detected")
	assert_false(_contains_turkish_character("\"Selection\""), "plain English passes")


func _collect_files() -> Array[String]:
	var found: Array[String] = []
	for root: String in SCAN_ROOTS:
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
		elif entry.ends_with(".gd") or entry.ends_with(".tscn"):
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


## Removes a trailing comment outside string literals. Scene files have no
## inline comment syntax, so only #-comment lines are stripped there.
func _strip_comment(line: String, path: String) -> String:
	if not path.ends_with(".gd"):
		return "" if line.strip_edges().begins_with("#") else line
	var quote: String = ""
	var escaped: bool = false
	for index: int in range(line.length()):
		var character: String = line[index]
		if quote.is_empty():
			if character == "\"" or character == "'":
				quote = character
			elif character == "#":
				return line.substr(0, index)
		elif escaped:
			escaped = false
		elif character == "\\":
			escaped = true
		elif character == quote:
			quote = ""
	return line


func _strip_resource_paths(code: String) -> String:
	var result: String = code
	var cursor: int = result.find("res://")
	while cursor >= 0:
		var end: int = cursor
		while end < result.length():
			var character: String = result[end]
			if character == "\"" or character == "'" or character == ")" or character == " " or character == "\t":
				break
			end += 1
		result = result.substr(0, cursor) + result.substr(end)
		cursor = result.find("res://")
	return result


func _contains_turkish_character(text: String) -> bool:
	for character: String in TURKISH_CHARACTERS:
		if text.contains(character):
			return true
	return false
