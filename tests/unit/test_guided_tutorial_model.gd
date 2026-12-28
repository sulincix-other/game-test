extends "res://tests/framework/test_case.gd"
## Unit tests for the pure guided tutorial model: option adaptation, step
## predicates/progress on plain snapshots, cascade/out-of-order robustness,
## skip/resume/restart rules, copy hygiene and the separate persisted state.

const TEMP_STATE_PATH: String = "user://test_guided_tutorial_state.cfg"
const TURKISH_CHARACTERS: String = "çğıöşüÇĞİÖŞÜ"
const DEFAULT_IDS: Array[StringName] = [
	&"select_worker", &"gather_wood", &"build_house", &"build_barracks",
	&"advance_feudal", &"upgrade_barracks", &"train_military", &"hero_skill",
	&"capture_site", &"win_match",
]


func before_each() -> void:
	GuidedTutorialState.set_save_path_override(TEMP_STATE_PATH)
	GuidedTutorialState.clear_progress()
	GuidedTutorialState.set_force_visible(true)


func after_each() -> void:
	GuidedTutorialState.set_force_visible(false)
	GuidedTutorialState.set_save_path_override("")
	GuidedTutorialState.clear_progress()


func test_catalog_filters_steps_by_options_and_returns_copies() -> void:
	var default_model := GuidedTutorialModel.new()
	assert_eq(default_model.get_steps().size(), 10, "default options include every step")
	assert_eq(GuidedTutorialModel.get_step_ids({}), DEFAULT_IDS, "default order is deterministic")
	assert_eq(default_model.get_current_step_id(), &"select_worker", "starts on Select a Worker")
	assert_eq(default_model.get_completed_count(), 0, "nothing completed initially")
	assert_false(default_model.is_finished(), "fresh model is active")

	var no_heroes := GuidedTutorialModel.new({"heroes_enabled": false})
	var no_hero_ids: Array[StringName] = GuidedTutorialModel.get_step_ids({"heroes_enabled": false})
	assert_eq(no_hero_ids.size(), 9, "hero step filtered out when heroes are disabled")
	assert_false(no_hero_ids.has(&"hero_skill"), "no hero skill step without heroes")
	assert_true(no_hero_ids.has(&"capture_site"), "territory step stays with default territory option")

	var no_territory := GuidedTutorialModel.new({"territory_enabled": false})
	var no_territory_ids: Array[StringName] = GuidedTutorialModel.get_step_ids({"territory_enabled": false})
	assert_eq(no_territory_ids.size(), 9, "capture step filtered out when territory is disabled")
	assert_false(no_territory_ids.has(&"capture_site"), "no capture step without territory")
	assert_false(no_territory_ids.has(&"win_match"), "territory victory title is swapped out")
	assert_eq(no_territory_ids[no_territory_ids.size() - 1], &"destroy_town_center", "non-territory ending step present")
	assert_eq(no_territory.get_step_count(), 9)

	var base_ids: Array[StringName] = GuidedTutorialModel.get_step_ids({
		"heroes_enabled": false, "territory_enabled": false,
	})
	assert_eq(base_ids.size(), 8, "both optional steps removed")
	assert_eq(base_ids.count(&"hero_skill"), 0)
	assert_eq(base_ids.count(&"capture_site"), 0)
	assert_eq(base_ids[base_ids.size() - 1], &"destroy_town_center")
	# StringName option keys and malformed values fall back safely to defaults.
	var sanitized: Dictionary = GuidedTutorialModel.sanitize_options({
		&"heroes_enabled": false, "territory_enabled": "no",
	})
	assert_false(bool(sanitized.get("heroes_enabled", true)), "StringName key accepted")
	assert_true(bool(sanitized.get("territory_enabled", false)), "non-bool value keeps default true")
	assert_eq(GuidedTutorialModel.get_step_ids(sanitized).size(), 9)

	# Returned collections are copies: callers cannot corrupt the model.
	var steps: Array[Dictionary] = default_model.get_steps()
	(steps[0] as Dictionary)["title"] = "Mutated"
	assert_eq(str(default_model.get_current_step().get("title", "")), "Select a Worker", "get_steps is a copy")
	var current: Dictionary = default_model.get_current_step()
	current["title"] = "Changed"
	assert_eq(str(default_model.get_current_step().get("title", "")), "Select a Worker", "get_current_step is a copy")
	# Two models with the same options produce identical steps and results.
	var a := GuidedTutorialModel.new({"heroes_enabled": true, "territory_enabled": true})
	var b := GuidedTutorialModel.new({"heroes_enabled": true, "territory_enabled": true})
	assert_eq(a.get_steps(), b.get_steps(), "catalog is deterministic")
	var snap: Dictionary = {"selected_worker_count": 1}
	assert_eq(a.apply_snapshot(snap), b.apply_snapshot(snap), "snapshot result is deterministic")


func test_step_copy_is_hygienic_and_progress_labels_exist() -> void:
	var model := GuidedTutorialModel.new()
	var strings: Array[String] = []
	for raw_step: Variant in model.get_steps() as Array:
		var step: Dictionary = raw_step as Dictionary
		for key: String in ["title", "instruction", "hint"]:
			var text: String = str(step.get(key, ""))
			assert_true(not text.strip_edges().is_empty(), "%s has %s copy" % [str(step.get("id", "")), key])
			strings.append(text)
		if str(step.get("progress", "none")) != "none":
			var label: String = str(step.get("progress_label", ""))
			assert_true(not label.strip_edges().is_empty(), "%s has a progress label" % str(step.get("id", "")))
			strings.append(label)
	assert_greater(float(strings.size()), 30.0, "catalog carries substantial copy")
	for text: String in strings:
		assert_false(text.contains("...") or text.contains("…"), "no ellipsis in '%s'" % text)
		for character: String in TURKISH_CHARACTERS:
			assert_false(text.contains(character), "no Turkish characters in '%s'" % text)
	# Help Codex onboarding row documents the guided tutorial panel.
	var start: Dictionary = HelpContentSections.build(&"start")
	var found_row: bool = false
	for raw_card: Variant in start.get("cards", []) as Array:
		for raw_row: Variant in (raw_card as Dictionary).get("rows", []) as Array:
			var row: Dictionary = raw_row as Dictionary
			if str(row.get("label", "")) == "Guided tutorial":
				found_row = true
				var detail: String = str(row.get("detail", ""))
				for needle: String in ["local Skirmish", "Hide", "Skip", "Tutorial chip", "never changes resources"]:
					assert_true(detail.contains(needle), "help row mentions '%s'" % needle)
				assert_false(detail.contains("...") or detail.contains("…"), "help row has no ellipsis")
	assert_true(found_row, "Start Here onboarding card lists the Guided tutorial row")


func test_predicates_and_progress_advance_through_every_step() -> void:
	var model := GuidedTutorialModel.new({"heroes_enabled": true, "territory_enabled": true})
	var snapshot: Dictionary = {
		"selected_worker_count": 0, "wood_gathered": 0, "wood_carried": 0,
		"completed_buildings": [] as Array[String], "current_age_id": "age.outpost",
		"food": 100, "barracks_tier": 0, "military_trained": 0,
		"hero_skill_used": false, "hero_mounted": false, "sites_owned": 0,
		"site_capture_progress": 0.0, "match_won": false,
	}
	# Step 1: select worker (+ progress text).
	var view: Dictionary = model.get_step_view(snapshot)
	assert_eq(str(view.get("title", "")), "Select a Worker")
	assert_eq(str((view.get("progress", {}) as Dictionary).get("text", "")), "0 / 1 selected")
	var result: Dictionary = model.apply_snapshot(snapshot)
	assert_eq(int(result.get("advanced", -1)), 0, "empty snapshot completes nothing")
	assert_eq(model.get_current_step_id(), &"select_worker")
	snapshot["selected_worker_count"] = 1
	result = model.apply_snapshot(snapshot)
	assert_eq(result.get("completed_now", []), [&"select_worker"] as Array[StringName], "step 1 completes")
	assert_true(bool(result.get("step_changed", false)))
	assert_eq(int(result.get("advanced", 0)), 1)
	assert_eq(model.get_current_step_id(), &"gather_wood", "advances to gather wood")
	assert_true(model.is_step_completed(&"select_worker"))

	# Step 2: gather wood progress + carried-wood alternative.
	snapshot["selected_worker_count"] = 0
	snapshot["wood_gathered"] = 12
	view = model.get_step_view(snapshot)
	var progress: Dictionary = view.get("progress", {}) as Dictionary
	assert_true(bool(progress.get("visible", false)))
	assert_eq(int(progress.get("value", 0)), 12)
	assert_eq(str(progress.get("text", "")), "12 / 20 wood")
	assert_almost_eq(float(progress.get("ratio", 0.0)), 0.6, 0.001)
	result = model.apply_snapshot(snapshot)
	assert_eq(int(result.get("advanced", -1)), 0, "12 wood is not enough")
	snapshot["wood_gathered"] = 0
	snapshot["wood_carried"] = 20
	result = model.apply_snapshot(snapshot)
	assert_eq(result.get("completed_now", []), [&"gather_wood"] as Array[StringName], "20 carried wood also completes")
	snapshot["wood_carried"] = 0

	# Step 3: House completion.
	snapshot["completed_buildings"] = ["building.house"]
	result = model.apply_snapshot(snapshot)
	assert_eq(result.get("completed_now", []), [&"build_house"] as Array[StringName])
	assert_eq(model.get_current_step_id(), &"build_barracks")

	# Step 4: Barracks completion (Tier 1 alone is enough).
	snapshot["completed_buildings"] = ["building.house", "building.barracks"]
	snapshot["barracks_tier"] = 1
	result = model.apply_snapshot(snapshot)
	assert_eq(result.get("completed_now", []), [&"build_barracks"] as Array[StringName])
	assert_eq(model.get_current_step_id(), &"advance_feudal")

	# Step 5: Feudal food stockpile progress, then age rank change.
	view = model.get_step_view(snapshot)
	progress = view.get("progress", {}) as Dictionary
	assert_eq(str(progress.get("text", "")), "100 / 250 food")
	assert_almost_eq(float(progress.get("ratio", 0.0)), 0.4, 0.001)
	result = model.apply_snapshot(snapshot)
	assert_eq(int(result.get("advanced", -1)), 0, "food alone does not advance the age")
	snapshot["current_age_id"] = "age.feudal"
	result = model.apply_snapshot(snapshot)
	assert_eq(result.get("completed_now", []), [&"advance_feudal"] as Array[StringName])
	assert_eq(model.get_current_step_id(), &"upgrade_barracks")

	# Step 6: Veteran Barracks tier.
	result = model.apply_snapshot(snapshot)
	assert_eq(int(result.get("advanced", -1)), 0, "tier 1 Barracks is not Veteran yet")
	snapshot["barracks_tier"] = 2
	result = model.apply_snapshot(snapshot)
	assert_eq(result.get("completed_now", []), [&"upgrade_barracks"] as Array[StringName])
	assert_eq(model.get_current_step_id(), &"train_military")

	# Step 7: any trained military unit.
	snapshot["military_trained"] = 1
	result = model.apply_snapshot(snapshot)
	assert_eq(result.get("completed_now", []), [&"train_military"] as Array[StringName])
	assert_eq(model.get_current_step_id(), &"hero_skill")

	# Step 8: hero skill latch or mounted state.
	result = model.apply_snapshot(snapshot)
	assert_eq(int(result.get("advanced", -1)), 0, "no hero skill used yet")
	snapshot["hero_mounted"] = true
	result = model.apply_snapshot(snapshot)
	assert_eq(result.get("completed_now", []), [&"hero_skill"] as Array[StringName])
	snapshot["hero_mounted"] = false
	assert_eq(model.get_current_step_id(), &"capture_site")

	# Step 9: capture progress, then owned site.
	snapshot["site_capture_progress"] = 0.45
	view = model.get_step_view(snapshot)
	progress = view.get("progress", {}) as Dictionary
	assert_eq(str(progress.get("text", "")), "45% captured")
	assert_almost_eq(float(progress.get("ratio", 0.0)), 0.45, 0.001)
	result = model.apply_snapshot(snapshot)
	assert_eq(int(result.get("advanced", -1)), 0, "progress alone does not own the site")
	snapshot["sites_owned"] = 1
	result = model.apply_snapshot(snapshot)
	assert_eq(result.get("completed_now", []), [&"capture_site"] as Array[StringName])
	assert_eq(model.get_current_step_id(), &"win_match")
	assert_false(model.is_finished(), "win step still open")

	# Step 10: match won completes and finishes the tutorial.
	result = model.apply_snapshot(snapshot)
	assert_eq(int(result.get("advanced", -1)), 0, "match not won yet")
	snapshot["match_won"] = true
	result = model.apply_snapshot(snapshot)
	assert_eq(result.get("completed_now", []), [&"win_match"] as Array[StringName])
	assert_true(bool(result.get("newly_finished", false)))
	assert_true(bool(result.get("completed", false)))
	assert_true(model.is_completed())
	assert_true(model.is_finished())
	assert_eq(model.get_current_index(), 10)
	assert_eq(model.get_completed_count(), 10)
	assert_almost_eq(model.get_progress_fraction(), 1.0, 0.0001)
	assert_eq(model.get_current_step_id(), &"")
	assert_true(model.get_step_view(snapshot).is_empty(), "no step view after completion")
	# Further snapshots are inert and never regress state.
	var after_done: Dictionary = model.apply_snapshot({})
	assert_eq(int(after_done.get("advanced", -1)), 0)
	assert_eq(int(after_done.get("completed_count", 0)), 10)
	assert_false(bool(after_done.get("newly_finished", true)))


func test_out_of_order_cascade_and_negative_snapshot_robustness() -> void:
	# Malformed or negative values never complete steps or move progress back.
	var model := GuidedTutorialModel.new({"heroes_enabled": true, "territory_enabled": true})
	var hostile: Dictionary = {
		"selected_worker_count": -3, "wood_gathered": -50, "wood_carried": -9,
		"completed_buildings": "building.house", "current_age_id": 42,
		"food": -250, "barracks_tier": -2, "military_trained": -1,
		"hero_skill_used": "yes", "hero_mounted": 1, "sites_owned": -1,
		"site_capture_progress": -0.9, "match_won": "true",
	}
	var result: Dictionary = model.apply_snapshot(hostile)
	assert_eq(int(result.get("advanced", -1)), 0, "hostile snapshot completes nothing")
	assert_eq(model.get_current_index(), 0)
	var progress: Dictionary = (model.get_step_view(hostile).get("progress", {}) as Dictionary)
	assert_eq(int(progress.get("value", -1)), 0, "negative selection clamps to zero")
	assert_eq(str(progress.get("text", "")), "0 / 1 selected")
	# NaN / infinity are sanitized as zero.
	result = model.apply_snapshot({"selected_worker_count": NAN, "site_capture_progress": INF})
	assert_eq(int(result.get("advanced", -1)), 0, "non-finite numbers are ignored")
	# A snapshot satisfying only the final step does not skip earlier steps.
	result = model.apply_snapshot({"match_won": true})
	assert_eq(int(result.get("advanced", -1)), 0, "winning alone cannot skip earlier steps")
	assert_eq(model.get_current_step_id(), &"select_worker")

	# Out-of-order: everything except wood is already done; one wood snapshot
	# completes step 1 then cascades through every remaining satisfied step.
	var ready_late: Dictionary = {
		"selected_worker_count": 1, "wood_gathered": 0, "wood_carried": 0,
		"completed_buildings": ["building.house", "building.barracks", "building.barracks_veteran"],
		"current_age_id": "age.feudal", "food": 300, "barracks_tier": 2,
		"military_trained": 2, "hero_skill_used": true, "hero_mounted": false,
		"sites_owned": 1, "site_capture_progress": 1.0, "match_won": true,
	}
	result = model.apply_snapshot(ready_late)
	assert_eq(result.get("completed_now", []), [&"select_worker"] as Array[StringName], "stops at the unmet wood step")
	assert_eq(model.get_current_step_id(), &"gather_wood")
	ready_late["wood_gathered"] = 25
	result = model.apply_snapshot(ready_late)
	assert_eq(int(result.get("advanced", 0)), 9, "remaining nine steps cascade in one snapshot")
	assert_true(bool(result.get("newly_finished", false)))
	assert_true(model.is_completed())
	# Snapshot reset to zero values never removes completed steps.
	result = model.apply_snapshot({})
	assert_eq(int(result.get("completed_count", 0)), 10)
	assert_true(model.is_step_completed(&"gather_wood") and model.is_step_completed(&"win_match"))

	# Non-territory catalog finishes on destroy_town_center with the same predicate.
	var no_territory := GuidedTutorialModel.new({"heroes_enabled": false, "territory_enabled": false})
	var all_done: Dictionary = {
		"selected_worker_count": 1, "wood_gathered": 20, "wood_carried": 0,
		"completed_buildings": ["building.house", "building.barracks"],
		"current_age_id": "age.castle", "food": 0, "barracks_tier": 3,
		"military_trained": 1, "hero_skill_used": false, "hero_mounted": false,
		"sites_owned": 0, "site_capture_progress": 0.0, "match_won": true,
	}
	result = no_territory.apply_snapshot(all_done)
	assert_eq(result.get("completed_now", []), GuidedTutorialModel.get_step_ids({
		"heroes_enabled": false, "territory_enabled": false,
	}), "non-territory catalog completes in one cascading snapshot")
	assert_true(no_territory.is_completed())
	assert_true(no_territory.is_step_completed(&"destroy_town_center"))


func test_skip_resume_restart_and_complete_all_rules() -> void:
	var model := GuidedTutorialModel.new({"heroes_enabled": true, "territory_enabled": true})
	assert_eq(model.apply_snapshot({"selected_worker_count": 1}).get("completed_now", []), [&"select_worker"] as Array[StringName])
	assert_true(model.skip(), "skip accepted on an active tutorial")
	assert_true(model.is_skipped())
	assert_true(model.is_finished())
	assert_false(model.is_completed(), "a skipped tutorial is not completed")
	assert_false(model.skip(), "second skip is rejected")
	var inert: Dictionary = model.apply_snapshot({"wood_gathered": 999})
	assert_eq(int(inert.get("advanced", -1)), 0, "snapshots are inert while skipped")
	assert_true(bool(inert.get("skipped", false)))
	assert_eq(model.get_current_index(), 1, "completed step kept while skipped")
	assert_true(model.get_step_view({"wood_gathered": 10}).is_empty(), "no step view while skipped")

	assert_true(model.resume(), "resume clears the skip")
	assert_false(model.is_skipped())
	assert_false(model.is_finished())
	assert_true(model.resume() == false, "resume is inert when not skipped")
	assert_eq(model.get_current_step_id(), &"gather_wood", "resume continues from the kept step")
	assert_eq(model.apply_snapshot({"wood_gathered": 20}).get("completed_now", []), [&"gather_wood"] as Array[StringName])

	assert_true(model.skip(), "skip again mid-tutorial")
	model.restart()
	assert_false(model.is_skipped())
	assert_false(model.is_finished())
	assert_false(model.is_completed())
	assert_eq(model.get_current_index(), 0, "restart returns to step 1")
	assert_false(model.is_step_completed(&"select_worker"), "restart clears completed steps")
	assert_eq(model.apply_snapshot({"selected_worker_count": 1}).get("completed_now", []), [&"select_worker"] as Array[StringName])

	# complete_all models an already-finished profile; skip becomes a no-op.
	model.complete_all()
	assert_true(model.is_completed())
	assert_true(model.is_finished())
	assert_eq(model.get_completed_count(), 10)
	assert_false(model.skip(), "completed tutorial cannot be skipped")


func test_guided_tutorial_state_persists_flags_and_respects_environment() -> void:
	GuidedTutorialState.clear_progress()
	assert_false(GuidedTutorialState.has_completed(), "fresh profile is not completed")
	assert_false(GuidedTutorialState.is_skipped(), "fresh profile is not skipped")
	assert_true(GuidedTutorialState.should_auto_show(), "first local match auto-shows when forced")
	assert_eq(GuidedTutorialState.get_save_path(), TEMP_STATE_PATH, "save path override active")

	assert_true(GuidedTutorialState.mark_skipped(), "skip persists")
	assert_true(GuidedTutorialState.is_skipped())
	assert_false(GuidedTutorialState.has_completed())
	assert_false(GuidedTutorialState.should_auto_show(), "skipped profile does not auto-expand again")
	assert_true(FileAccess.file_exists(TEMP_STATE_PATH), "state file written at the override path")
	var config := ConfigFile.new()
	assert_eq(config.load(TEMP_STATE_PATH), OK)
	assert_true(bool(config.get_value(GuidedTutorialState.SECTION, GuidedTutorialState.KEY_SKIPPED, false)))
	assert_true(GuidedTutorialState.clear_skipped(), "reopen clears the skip flag")
	assert_true(GuidedTutorialState.should_auto_show(), "cleared skip auto-shows again")
	assert_true(GuidedTutorialState.clear_skipped(), "clearing an absent skip is a no-op")

	assert_true(GuidedTutorialState.mark_completed(), "completion persists")
	assert_true(GuidedTutorialState.has_completed())
	assert_false(GuidedTutorialState.is_skipped())
	assert_false(GuidedTutorialState.should_auto_show(), "completed profile never auto-shows")
	assert_false(GuidedTutorialState.mark_skipped(), "skip rejected after completion")
	assert_false(GuidedTutorialState.is_skipped())
	config = ConfigFile.new()
	assert_eq(config.load(TEMP_STATE_PATH), OK)
	assert_true(bool(config.get_value(GuidedTutorialState.SECTION, GuidedTutorialState.KEY_COMPLETED, false)))
	assert_false(bool(config.get_value(GuidedTutorialState.SECTION, GuidedTutorialState.KEY_SKIPPED, true)))

	assert_true(GuidedTutorialState.clear_progress(), "reset removes the state file")
	assert_false(FileAccess.file_exists(TEMP_STATE_PATH))
	assert_true(GuidedTutorialState.clear_progress(), "reset on missing file succeeds")
	assert_true(GuidedTutorialState.should_auto_show(), "reset profile can auto-show again")

	# Headless runner skips the panel unless force-visible is on.
	GuidedTutorialState.set_force_visible(false)
	assert_true(GuidedTutorialState.should_skip_for_environment(), "headless environment skips by default")
	assert_false(GuidedTutorialState.should_auto_show(), "headless auto-show stays off without force")
	GuidedTutorialState.set_force_visible(true)
	assert_false(GuidedTutorialState.should_skip_for_environment(), "force-visible overrides the headless skip")
	assert_true(GuidedTutorialState.should_auto_show())
