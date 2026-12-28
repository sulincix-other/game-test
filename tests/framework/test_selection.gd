extends RefCounted
## Pure suite/method selection helpers shared by the headless test runner.
##
## `tests/run_suites.gd` reads `SUITES` (or the `TEST_SUITES` alias) and the
## optional `TEST_FILTER` comma list. A filter entry matches a `test_*` method
## by exact name or suffix, so a single failing method can be rerun alone.

## Splits a comma-separated environment value, trimming blanks and duplicates
## while preserving input order.
static func parse_csv(raw: String) -> Array[String]:
	var items: Array[String] = []
	for raw_item: String in raw.split(","):
		var item: String = raw_item.strip_edges()
		if item.is_empty() or items.has(item):
			continue
		items.append(item)
	return items


## Resolves the suite list from `SUITES` with `TEST_SUITES` as a fallback alias.
static func resolve_suites_env(suites_value: String, alias_value: String) -> String:
	if not suites_value.strip_edges().is_empty():
		return suites_value
	return alias_value


## Parses and de-duplicates res:// suite paths, preserving order.
static func parse_suite_paths(raw: String) -> PackedStringArray:
	var paths: PackedStringArray = PackedStringArray()
	for item: String in parse_csv(raw):
		if not paths.has(item):
			paths.append(item)
	return paths


## True when an empty filter list is provided or any pattern matches the method
## exactly or as a suffix.
static func method_matches(method_name: String, patterns: Array[String]) -> bool:
	if patterns.is_empty():
		return true
	for pattern: String in patterns:
		if method_name == pattern or method_name.ends_with(pattern):
			return true
	return false


## Filters discovered test method names, preserving their order.
static func filter_methods(method_names: Array[String], patterns: Array[String]) -> Array[String]:
	var selected: Array[String] = []
	for method_name: String in method_names:
		if method_matches(method_name, patterns):
			selected.append(method_name)
	return selected


## Formats the runner summary lines. The final `SUITES:` line keeps the legacy
## format; an explicit `FILTERED:` line precedes it when a filter is active.
static func format_summary(
	patterns: Array[String],
	suite_count: int,
	selected_tests: int,
	discovered_tests: int,
	failed_tests: int
) -> String:
	var lines: Array[String] = []
	if not patterns.is_empty():
		var skipped_tests: int = maxi(discovered_tests - selected_tests, 0)
		lines.append("FILTERED: %d/%d tests in %d suite(s) (%d skipped) | TEST_FILTER=%s" % [
			selected_tests, discovered_tests, suite_count, skipped_tests, ",".join(patterns),
		])
	lines.append("SUITES: %d tests, %d failed" % [selected_tests, failed_tests])
	return "\n".join(lines)
