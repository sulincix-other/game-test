extends "res://tests/framework/test_case.gd"
## Entity/rules tests for saplings: walk-through, 3-minute growth, mutation
## into a normal standing harvestable tree, and procedural sapling models.


func _sapling(entity_id: int, species: StringName) -> ResourceNodeEntity:
	var node := ResourceNodeEntity.new()
	node.setup_with_home(entity_id, &"sapling", 0, Vector3.ZERO, species)
	add_root_node(node)
	return node


func test_sapling_is_walkthrough_and_matures_into_harvestable_tree() -> void:
	var sapling: ResourceNodeEntity = _sapling(9801, &"oak")
	assert_eq(sapling.get_stage(), HarvestState.STAGE_SAPLING)
	assert_true(sapling.is_sapling(), "starts as sapling")
	assert_true(sapling.is_alive() and sapling.is_selectable(), "sapling exists for selection/network")
	assert_eq(sapling.get_display_name(), "Oak Sapling")
	assert_eq(sapling.get_model_key(), &"resource.sapling_oak")
	assert_eq(sapling.get_remaining(), 0, "sapling carries no harvestable wood yet")
	assert_eq(sapling.take(50), 0, "sapling cannot be harvested")
	assert_false(sapling.requires_harvest_work(), "workers cannot chop a sapling")
	assert_false(sapling.is_fellable(), "sapling is not a tree yet")
	assert_false(sapling.blocks_land_movement(), "land units can walk through saplings")
	assert_almost_eq(sapling.get_blocking_radius(), 0.0, 0.0001)
	assert_false(NaturalObstacleRules.blocks_movement(&"sapling", HarvestState.STAGE_SAPLING, 0, false))
	assert_almost_eq(NaturalObstacleRules.get_blocking_radius(&"sapling", &"oak", HarvestState.STAGE_SAPLING), 0.0, 0.0001)
	assert_almost_eq(sapling.get_growth_remaining_seconds(), 180.0, 0.001, "3 minute grow timer")
	assert_almost_eq(sapling.get_growth_progress(), 0.0, 0.001)
	assert_false(sapling.advance_sapling_growth(179.9), "still growing before 180 s")
	assert_almost_eq(sapling.get_growth_remaining_seconds(), 0.1, 0.001)
	assert_almost_eq(sapling.get_growth_progress(), 179.9 / 180.0, 0.001)
	assert_true(sapling.advance_sapling_growth(0.2), "growth completes at 180 s")
	assert_eq(sapling.get_stage(), HarvestState.STAGE_SAPLING, "entity stays sapling until world matures it")
	assert_true(sapling.mature_sapling(), "matures once")
	assert_false(sapling.mature_sapling(), "second maturity call is rejected")
	assert_eq(sapling.get_stage(), HarvestState.STAGE_STANDING)
	assert_eq(sapling.get_resource_kind(), &"tree", "kind flips to tree for network/HUD parity")
	assert_false(sapling.is_sapling())
	assert_eq(sapling.get_display_name(), "Oak Tree")
	assert_eq(sapling.get_model_key(), &"resource.tree_oak")
	assert_eq(sapling.get_stage_hits(), Vector2i(0, 8), "oak needs 8 chop hits after maturity")
	assert_eq(sapling.get_remaining(), 195, "oak planted yield")
	assert_eq(sapling.get_max_amount(), 195)
	assert_true(sapling.blocks_land_movement(), "mature tree blocks land movement")
	assert_almost_eq(sapling.get_blocking_radius(), 0.55, 0.0001)
	assert_true(sapling.is_fellable() and sapling.requires_harvest_work())
	assert_eq(sapling.take(50), 0, "still needs chopping to fell")
	var fell: Dictionary = sapling.apply_harvest_work(0.75 * 8.0)
	assert_true(bool(fell.get("felled", false)), "mature planted tree can be felled")
	assert_eq(sapling.get_stage(), HarvestState.STAGE_FELLED)


func test_species_saplings_have_models_and_species_yields() -> void:
	assert_eq(HarvestState.validate_rules().size(), 0, "harvest rules valid with sapling kind")
	assert_true(NaturalObstacleRules.blocks_movement(&"tree", HarvestState.STAGE_SAPLING, 100, false) == false)
	for species: StringName in TreePlantingRules.SPECIES_ORDER:
		var key: StringName = StringName("resource.sapling_%s" % String(species))
		assert_true(PlaceholderModelFactory.is_known_key(key), "%s model key registered" % String(key))
		assert_true(SaplingModelFactory.is_known_key(key), "sapling factory handles %s" % String(key))
		var model: Node3D = PlaceholderModelFactory.build_model(key)
		add_root_node(model)
		assert_not_null(model, "sapling model builds for %s" % String(species))
		if model != null:
			assert_greater(float(PlaceholderPalette.count_meshes(model)), 3.0, "sapling has trunk/collar/leaves")
		var sapling: ResourceNodeEntity = _sapling(9820 + TreePlantingRules.SPECIES_ORDER.find(species), species)
		assert_true(sapling.advance_sapling_growth(TreePlantingRules.GROW_SECONDS))
		assert_true(sapling.mature_sapling())
		assert_eq(sapling.get_remaining(), TreePlantingRules.get_mature_wood_amount(species))
