extends "res://tests/framework/test_case.gd"
## Pure rules tests for the sapling planting mechanic (cost, timer, species,
## deterministic selection, feedback strings and validation).


func test_rules_are_valid_and_cost_food() -> void:
	assert_eq(TreePlantingRules.validate_rules().size(), 0, "rule self-check passes")
	assert_eq(TreePlantingRules.FOOD_COST, 25, "planting costs food/meat")
	assert_eq(TreePlantingRules.get_cost(), {&"food": 25}, "cost dictionary uses food stockpile")
	assert_eq(TreePlantingRules.GROW_SECONDS, 180.0, "sapling grows for 3 minutes")
	assert_greater(TreePlantingRules.MAX_SAPLINGS_PER_PLAYER, 0.0, "sapling cap is positive")
	assert_greater(TreePlantingRules.WORKER_REACH, 0.0, "worker walk reach is positive")
	assert_true(TreePlantingRules.get_heading_feedback().contains("Worker"), "heading feedback mentions the Worker")
	assert_true(TreePlantingRules.get_no_worker_feedback().contains("Worker"), "missing worker feedback mentions the Worker")


func test_species_selection_is_deterministic_and_yields_wood() -> void:
	var first: StringName = TreePlantingRules.species_for_position(Vector3(12.34, 0.0, -45.67))
	for _index: int in range(5):
		assert_eq(
			TreePlantingRules.species_for_position(Vector3(12.34, 0.0, -45.67)), first,
			"species selection is stable for the same position"
		)
	assert_true(TreePlantingRules.is_valid_species(first), "selected species is one of the four trees")
	var seen: Dictionary = {}
	for step: int in range(64):
		var species: StringName = TreePlantingRules.species_for_position(Vector3(float(step) * 3.7, 0.0, float(step) * -2.1))
		seen[species] = true
		assert_greater(float(TreePlantingRules.get_mature_wood_amount(species)), 0.0, "mature tree yields wood")
	assert_greater(seen.size(), 1, "different positions produce different species")
	assert_eq(TreePlantingRules.get_mature_wood_amount(&"oak"), 195, "oak yield")
	assert_eq(TreePlantingRules.get_mature_wood_amount(&"birch"), 145, "birch yield")


func test_duration_status_and_feedback_texts() -> void:
	assert_eq(TreePlantingRules.format_grow_time(), "3:00", "grow duration formatted mm:ss")
	assert_eq(TreePlantingRules.format_duration(0.0), "0:00")
	assert_eq(TreePlantingRules.format_duration(65.2), "1:06", "ceil rounds partial seconds up")
	assert_eq(TreePlantingRules.format_sapling_status(154.2), "Sapling  ·  grows into a tree in 2:35")
	assert_true(TreePlantingRules.format_sapling_status(0.0).contains("maturing now"))
	assert_true(TreePlantingRules.get_planted_feedback(TreePlantingRules.FOOD_COST).contains("3:00"))
	assert_true(TreePlantingRules.get_matured_feedback(&"oak").contains("Oak"))
	assert_true(TreePlantingRules.get_not_enough_feedback().contains("25"))
	assert_true(TreePlantingRules.get_limit_feedback().contains(str(TreePlantingRules.MAX_SAPLINGS_PER_PLAYER)))
	assert_eq(TreePlantingRules.get_sapling_display_name(&"pine"), "Pine Sapling")
