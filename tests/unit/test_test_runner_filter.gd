extends "res://tests/framework/test_case.gd"
## Unit tests for the SUITES/TEST_FILTER selection helpers used by
## tests/run_suites.gd.

const TestSelection: GDScript = preload("res://tests/framework/test_selection.gd")


func test_parse_suites_csv_alias_and_dedup() -> void:
	var paths: PackedStringArray = TestSelection.call(
		"parse_suite_paths",
		" res://tests/unit/test_a.gd , ,res://tests/unit/test_b.gd,res://tests/unit/test_a.gd, "
	) as PackedStringArray
	assert_eq(paths.size(), 2, "blank and duplicate suite paths are dropped")
	assert_eq(paths[0], "res://tests/unit/test_a.gd")
	assert_eq(paths[1], "res://tests/unit/test_b.gd")
	assert_eq(
		String(TestSelection.call("resolve_suites_env", "res://tests/unit/test_a.gd", "res://tests/unit/test_b.gd")),
		"res://tests/unit/test_a.gd",
		"SUITES takes precedence over the TEST_SUITES alias"
	)
	assert_eq(
		String(TestSelection.call("resolve_suites_env", "   ", "res://tests/unit/test_b.gd")),
		"res://tests/unit/test_b.gd",
		"TEST_SUITES alias is used when SUITES is empty"
	)
	var empty: Array[String] = TestSelection.call("parse_csv", " , , ") as Array[String]
	assert_eq(empty.size(), 0, "whitespace-only filter parses to empty")


func test_filter_exact_and_suffix_selects_only_matching_methods() -> void:
	var discovered: Array[String] = [
		"test_alpha_setup",
		"test_beta_run",
		"test_gamma_run",
		"test_run",
	]
	var patterns: Array[String] = TestSelection.call("parse_csv", "test_beta_run, gamma_run") as Array[String]
	assert_eq(patterns.size(), 2, "comma list parses two filter entries")
	assert_eq(patterns[0], "test_beta_run")
	assert_eq(patterns[1], "gamma_run")
	var selected: Array[String] = TestSelection.call("filter_methods", discovered, patterns) as Array[String]
	assert_eq(selected.size(), 2, "only exact and suffix matches are selected")
	assert_eq(selected[0], "test_beta_run", "exact method name matches")
	assert_eq(selected[1], "test_gamma_run", "suffix method name matches in original order")
	assert_false(
		bool(TestSelection.call("method_matches", "test_alpha_setup", patterns)),
		"non-matching method is excluded"
	)
	var exact_only: Array[String] = TestSelection.call(
		"filter_methods", discovered, ["test_run"] as Array[String]
	) as Array[String]
	assert_eq(exact_only.size(), 1, "exact filter excludes longer methods with the same suffix")
	assert_eq(exact_only[0], "test_run")
	var no_patterns: Array[String] = [] as Array[String]
	assert_eq(
		(TestSelection.call("filter_methods", discovered, no_patterns) as Array[String]).size(),
		discovered.size(),
		"empty filter keeps every discovered method"
	)


func test_filtered_summary_reports_selected_discovered_and_failures() -> void:
	var patterns: Array[String] = TestSelection.call("parse_csv", "test_beta_run") as Array[String]
	var summary: String = String(TestSelection.call(
		"format_summary", patterns, 1, 1, 4, 0
	))
	assert_true(summary.contains("FILTERED: 1/4 tests in 1 suite(s) (3 skipped) | TEST_FILTER=test_beta_run"), summary)
	assert_true(summary.contains("SUITES: 1 tests, 0 failed"), summary)
	var empty_patterns: Array[String] = [] as Array[String]
	var unfiltered: String = String(TestSelection.call(
		"format_summary", empty_patterns, 2, 4, 4, 1
	))
	assert_false(unfiltered.contains("FILTERED:"), "unfiltered summary omits FILTERED line")
	assert_eq(unfiltered, "SUITES: 4 tests, 1 failed", "legacy SUITES summary format preserved")
