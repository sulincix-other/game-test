extends "res://tests/framework/test_case.gd"
## Unit tests for choppable tree species, wood stacks and tree metadata.

const MAP_PATH: String = "res://data/maps/test_valley.tres"
const SPECIES_ORDER: Array[StringName] = [&"pine", &"oak", &"birch", &"maple"]


func test_tree_species_display_names_model_keys_and_radii() -> void:
	var expected_names: Dictionary = {
		&"pine": "Pine Tree", &"oak": "Oak Tree", &"birch": "Birch Tree", &"maple": "Maple Tree",
	}
	# COMBAT tile-fit radii: pick radius 0.6 m and trunk blocking radius 0.55 m
	# match one 1x1 tile (MapBiomeProfile.TILE_SIZE 1.1 m, half = 0.55 m).
	var expected_radii: Dictionary = {&"pine": 0.6, &"oak": 0.6, &"birch": 0.6, &"maple": 0.6}
	assert_eq(ResourceNodeEntity.TREE_SPECIES, SPECIES_ORDER, "registry lists all four tree species")
	for index: int in range(SPECIES_ORDER.size()):
		var species: StringName = SPECIES_ORDER[index]
		var tree := ResourceNodeEntity.new()
		tree.setup(8000 + index, &"tree", 170, species)
		add_root_node(tree)
		assert_eq(tree.get_resource_kind(), &"tree")
		assert_eq(tree.get_variant(), species)
		assert_eq(tree.get_display_name(), String(expected_names[species]), "display %s" % String(species))
		assert_eq(tree.get_model_key(), StringName("resource.tree_%s" % String(species)))
		assert_eq(tree.get_gathered_kind(), &"wood", "tree yields wood")
		assert_true(tree.is_fellable(), "tree is fellable")
		assert_false(tree.is_naval_kind())
		assert_almost_eq(tree.get_selection_radius(), float(expected_radii[species]), 0.0001, "radius %s" % String(species))
		assert_almost_eq(tree.get_blocking_radius(), 0.55, 0.0001, "trunk blocking radius %s fits 1x1 tile" % String(species))
		assert_less_equal(tree.get_blocking_radius(), MapBiomeProfile.TILE_SIZE * 0.5 + 0.001, "blocking radius within half a tile")
		assert_true(tree.is_alive() and tree.is_selectable())
	var fallback := ResourceNodeEntity.new()
	fallback.setup(8010, &"tree", 150)
	add_root_node(fallback)
	assert_eq(fallback.get_variant(), &"pine", "empty variant defaults to pine")
	assert_eq(fallback.get_model_key(), &"resource.tree_pine")
	var stack := ResourceNodeEntity.new()
	stack.setup(8011, &"wood", 120)
	add_root_node(stack)
	assert_eq(stack.get_display_name(), "Wood Stack")
	assert_eq(stack.get_gathered_kind(), &"wood")
	assert_eq(stack.get_model_key(), &"resource.wood")
	assert_false(stack.is_fellable(), "wood stacks are not trees")
	assert_almost_eq(stack.get_selection_radius(), 0.6, 0.0001, "wood stack pick radius matches 1x1 tile")
	assert_almost_eq(stack.get_blocking_radius(), 0.55, 0.0001, "wood stack blocking radius fits 1x1 tile")


func test_authored_layout_trees_and_wood_stacks_respect_contract() -> void:
	var definition: MapDefinition = load(MAP_PATH) as MapDefinition
	assert_not_null(definition)
	if definition == null:
		return
	var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
	var tree_amounts: Dictionary = {}
	var tree_entries: Array[Dictionary] = []
	var stack_positions: Array[Vector2] = []
	var spawn_points: Array[Vector2] = [
		Vector2(definition.spawn_position.x, definition.spawn_position.z),
		Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z),
	]
	for entry: Dictionary in layout:
		var kind: StringName = entry["kind"] as StringName
		if kind == &"tree":
			tree_entries.append(entry)
			var variant: StringName = entry.get("variant", &"") as StringName
			var amount: int = int(entry.get("amount", 0))
			if not tree_amounts.has(variant):
				tree_amounts[variant] = []
			(tree_amounts[variant] as Array).append(amount)
		elif kind == &"wood":
			stack_positions.append(entry["pos"] as Vector2)
	# AoE2-style biome contract: compact 16-tree woodlines per zone (expanded map)
	# duel = 3 zones per base x 2 bases) plus per-player stragglers.
	var expected_trees: int = MapBiomeProfile.tree_budget(definition)
	assert_eq(expected_trees, 152, "meadow duel budget = 8 zones x 16 trees + 12 stragglers + 2 wild grove pairs x 6")
	assert_eq(tree_entries.size(), expected_trees, "all budgeted choppable trees are placed on the map")
	assert_eq(stack_positions.size(), MapBiomeProfile.WOOD_STACKS_PER_PLAYER * spawn_points.size(), "2 starter wood stacks per spawn")
	assert_eq(tree_amounts.size(), 4, "layout uses all four species")
	for species: StringName in SPECIES_ORDER:
		assert_true(tree_amounts.has(species), "species %s present" % String(species))
		var amount_range: Vector2i = MapGenerator.SPECIES_AMOUNTS[species]
		for raw_amount: Variant in tree_amounts.get(species, []) as Array:
			var amount: int = int(raw_amount)
			assert_true(
				amount >= amount_range.x and amount <= amount_range.y,
				"%s amount %d within %s" % [String(species), amount, str(amount_range)]
			)
	# Wood stacks sit on the ring just outside the flat buildable base clearing
	# (clearing radius + WOOD_STACK_BAND in MapBiomeProfile).
	var clearing: float = MapBiomeProfile.clearing_radius(definition) + MapBiomeProfile.NODE_CLEARING_MARGIN
	var stack_min: float = MapBiomeProfile.clearing_radius(definition) + MapBiomeProfile.WOOD_STACK_BAND.x - 0.05
	var stack_max: float = MapBiomeProfile.clearing_radius(definition) + MapBiomeProfile.WOOD_STACK_BAND.y + 0.05
	for stack_position: Vector2 in stack_positions:
		var nearest_spawn: float = INF
		for spawn: Vector2 in spawn_points:
			nearest_spawn = minf(nearest_spawn, stack_position.distance_to(spawn))
		assert_true(nearest_spawn >= stack_min, "wood stack stays outside the base clearing (>= %.2f m)" % stack_min)
		assert_less_equal(nearest_spawn, stack_max, "wood stack within the outer starter band (<= %.2f m)" % stack_max)
	for spawn: Vector2 in spawn_points:
		var nearby_stacks: int = 0
		for stack_position: Vector2 in stack_positions:
			if stack_position.distance_to(spawn) >= clearing and stack_position.distance_to(spawn) <= stack_max:
				nearby_stacks += 1
		assert_true(nearby_stacks >= MapBiomeProfile.WOOD_STACKS_PER_PLAYER, "at least 2 wood stacks near spawn %s" % str(spawn))


func test_standing_tree_requires_chop_work_and_wood_stack_takes_directly() -> void:
	var tree := ResourceNodeEntity.new()
	tree.setup(8020, &"tree", 20, &"oak")
	add_root_node(tree)
	assert_eq(tree.get_stage(), &"standing")
	assert_eq(tree.get_gathered_kind(), &"wood")
	assert_eq(tree.take(5), 0, "standing tree yields no wood through take()")
	assert_eq(tree.get_remaining(), 20)
	assert_true(tree.is_alive(), "standing tree is alive until felled")
	var hits: int = HarvestState.get_tree_chop_hits(&"oak")
	assert_eq(hits, 8)
	var interval: float = HarvestState.TREE_CHOP_STRIKE_INTERVAL
	var fell_result: Dictionary = {}
	for hit: int in range(hits):
		fell_result = tree.apply_harvest_work(interval)
		assert_eq(int(fell_result["strikes"]), 1, "one chop strike per %.2f s" % interval)
		if hit < hits - 1:
			assert_false(bool(fell_result["felled"]), "tree standing before final hit")
	assert_true(bool(fell_result["felled"]), "final chop fells the tree")
	assert_true(tree.awaiting_felling())
	assert_false(tree.is_alive(), "felled tree is no longer alive")
	assert_false(tree.is_selectable(), "felled tree is not selectable")
	assert_eq(tree.get_remaining(), 20, "yield carries into the log pile")
	var stack := ResourceNodeEntity.new()
	stack.setup(8021, &"wood", 20)
	add_root_node(stack)
	assert_eq(stack.get_stage(), &"intact")
	assert_eq(stack.take(5), 5)
	assert_eq(stack.get_remaining(), 15)
	assert_eq(stack.take(100), 15, "take never exceeds remaining")
	assert_eq(stack.get_remaining(), 0)
	assert_false(stack.is_alive())
	assert_false(stack.is_selectable(), "depleted stack is not selectable")
	assert_eq(stack.take(5), 0, "depleted stack yields nothing further")
