extends "res://tests/framework/test_case.gd"
## Unit tests for audio parity validation and network sync.

func test_audio_parity_recording() -> void:
	var parity := NetworkAudioParity.new("session_1", 1)
	parity.set_enabled(true)

	# Record a playback event
	parity.record_playback(&"cue.combat_hit", 100, 42, false)

	var snapshot := parity.get_audit_snapshot()
	assert_eq(snapshot[&"total_events"], 1)
	assert_eq(snapshot[&"completion_events"], 0)


func test_audio_parity_completion_event() -> void:
	var parity := NetworkAudioParity.new("session_2", 1)
	parity.set_enabled(true)

	# Record completion events
	parity.record_playback(&"building_completed", 100, 10, false)
	parity.record_playback(&"unit_trained", 101, 11, false)
	parity.record_playback(&"research_completed", 102, 12, false)

	var snapshot := parity.get_audit_snapshot()
	assert_eq(snapshot[&"total_events"], 3)
	assert_eq(snapshot[&"completion_events"], 3)


func test_audio_parity_out_of_order_detection() -> void:
	var parity := NetworkAudioParity.new("session_3", 1)
	parity.set_enabled(true)

	# Record events in order
	var valid1 := parity.validate_completion_event_parity(&"building_completed", 100)
	assert_true(valid1)

	# Record out-of-order event
	var valid2 := parity.validate_completion_event_parity(&"unit_trained", 95)
	assert_false(valid2)

	var snapshot := parity.get_audit_snapshot()
	assert_eq(snapshot[&"out_of_order"], 1)


func test_audio_parity_event_history() -> void:
	var parity := NetworkAudioParity.new("session_4", 2)
	parity.set_enabled(true)

	# Record several events
	for i in range(5):
		parity.record_playback(&"cue.unit_selected", i, 100 + i, true)

	var history := parity.get_event_history(10)
	assert_eq(history.size(), 5)

	# Test limit
	var limited_history := parity.get_event_history(2)
	assert_eq(limited_history.size(), 2)


func test_audio_parity_cue_statistics() -> void:
	var parity := NetworkAudioParity.new("session_5", 1)
	parity.set_enabled(true)

	# Record mixed local and replayed events
	parity.record_playback(&"cue.combat_hit", 100, 1, true)
	parity.record_playback(&"cue.combat_hit", 101, 2, false)
	parity.record_playback(&"cue.combat_hit", 102, 3, false)

	var stats := parity.get_cue_stats(&"cue.combat_hit")
	assert_eq(stats[&"count"], 3)
	assert_eq(stats[&"local"], 1)
	assert_eq(stats[&"replayed"], 2)


func test_ambience_context_rules_valid() -> void:
	var context := AmbienceContextRules.resolve_ambience_context(&"mainland", false)
	assert_true(AmbienceContextRules.is_valid_context(context))
	assert_eq(context[&"primary_bed"], &"wind_birds")
	assert_eq(context[&"activity_level"], &"moderate")


func test_ambience_context_biome_mapping() -> void:
	var biomes := [
		&"mainland", &"island", &"highlands", &"marshlands", &"badlands",
		&"oasis", &"ponds", &"riverlands", &"sea", &"twin_lakes",
	]

	for biome: StringName in biomes:
		var bed := AmbienceContextRules.get_biome_ambience(biome)
		assert_true(bed in [&"wind_birds", &"water"])


func test_ambience_context_activity_levels() -> void:
	for activity: StringName in [&"quiet", &"moderate", &"intense"]:
		var context := AmbienceContextRules.resolve_ambience_context(&"mainland", false, &"clear", activity)
		assert_eq(context[&"activity_level"], activity)


func test_ambience_context_description() -> void:
	var context := AmbienceContextRules.resolve_ambience_context(&"island", false, &"clear", &"moderate")
	var desc := AmbienceContextRules.describe_context(context)
	assert_true(&"Primary: water" in desc)
	assert_true(&"Activity: moderate" in desc)


func test_ambience_context_invalid() -> void:
	var invalid_context := {}
	assert_false(AmbienceContextRules.is_valid_context(invalid_context))

	var partial_context := {&"primary_bed": &"wind_birds"}
	assert_false(AmbienceContextRules.is_valid_context(partial_context))


func test_audio_parity_export_report() -> void:
	var parity := NetworkAudioParity.new("test_session", 1)
	parity.set_enabled(true)

	parity.record_playback(&"cue.combat_hit", 100, 1, true)
	parity.record_playback(&"building_completed", 101, 2, false)

	var report := parity.export_audit_report()
	assert_true("Audio Parity Audit" in report)
	assert_true("test_session" in report)
	assert_true("2" in report)


func test_audio_cue_catalog_completeness() -> void:
	# Verify that all cues have entries in the catalog
	var all_cues := [
		AudioCueCatalog.CUE_COMBAT_HIT,
		AudioCueCatalog.CUE_UNIT_DIED,
		AudioCueCatalog.CUE_UNIT_TRAINED,
		AudioCueCatalog.CUE_BUILDING_COMPLETED,
		AudioCueCatalog.CUE_VICTORY,
		AudioCueCatalog.CUE_DEFEAT,
	]

	for cue: StringName in all_cues:
		assert_true(cue in AudioCueCatalog.TOPIC_TO_CUE.values() or cue == AudioCueCatalog.CUE_CAMPFIRE_CRACKLE)


func test_audio_parity_disabled() -> void:
	var parity := NetworkAudioParity.new("session_6", 1)
	parity.set_enabled(false)

	# Record with parity disabled
	parity.record_playback(&"cue.combat_hit", 100, 1, true)

	# Should not record when disabled
	var snapshot := parity.get_audit_snapshot()
	assert_eq(snapshot[&"total_events"], 0)
