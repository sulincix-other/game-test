extends "res://tests/framework/test_case.gd"
## Unit tests for resource scarcity tuning and drop-off distance validation.


func test_dropoff_validates_alive_constructed_owned_building() -> void:
	var building := BuildingEntity.new()
	var def := BuildingDefinition.new()
	def.building_id = &"building.town_center"
	building.setup(1, def, 1, true)  # true = constructed
	add_root_node(building)
	
	# Alive and constructed
	assert_true(DropoffDistanceRules.is_valid_dropoff(building, 1, &"wood"))
	
	# Wrong owner
	assert_false(DropoffDistanceRules.is_valid_dropoff(building, 2, &"wood"))
	
	# Not constructed
	var building2 := BuildingEntity.new()
	building2.setup(2, def, 1, false)  # false = not constructed
	add_root_node(building2)
	assert_false(DropoffDistanceRules.is_valid_dropoff(building2, 1, &"wood"))


func test_dropoff_validates_resource_kind_matches_building_type() -> void:
	var tc_def := BuildingDefinition.new()
	tc_def.building_id = &"building.town_center"
	var tc := BuildingEntity.new()
	tc.setup(1, tc_def, 1, true)  # true = constructed
	add_root_node(tc)
	
	# Town center accepts wood
	assert_true(DropoffDistanceRules.is_valid_dropoff(tc, 1, &"wood"))
	
	# Town center does not accept fish
	assert_false(DropoffDistanceRules.is_valid_dropoff(tc, 1, &"food"))


func test_dropoff_distance_is_validated() -> void:
	var worker_pos := Vector3(0.0, 0.0, 0.0)
	var gathering_pos := Vector3(10.0, 0.0, 0.0)
	var dropoff_close := Vector3(20.0, 0.0, 0.0)  # 20 m from worker
	var dropoff_far := Vector3(100.0, 0.0, 0.0)  # 100 m from worker
	
	var close_result: Dictionary = DropoffDistanceRules.can_reach_dropoff(worker_pos, gathering_pos, dropoff_close)
	assert_true(close_result["ok"])
	
	var far_result: Dictionary = DropoffDistanceRules.can_reach_dropoff(worker_pos, gathering_pos, dropoff_far)
	assert_false(far_result["ok"])
	assert_eq(far_result["reason"], &"dropoff_too_far")


func test_exhausted_node_telemetry() -> void:
	# Create a simple test list with nodes at different levels
	var nodes: Array = []
	
	# Full tree node
	var node1 := ResourceNodeEntity.new()
	node1.setup_with_home(1, &"tree", 100, Vector3.ZERO)
	add_root_node(node1)
	nodes.append(node1)
	
	# Empty stone node
	var node2 := ResourceNodeEntity.new()
	node2.setup_with_home(2, &"stone", 200, Vector3.ZERO)
	add_root_node(node2)
	node2.take(200)  # Completely exhaust it
	nodes.append(node2)
	
	var telemetry: Dictionary = ExhaustedNodeRules.get_scarcity_telemetry(nodes, 1)
	
	# The telemetry should only count alive, non-sapling nodes with remaining > 0
	assert_true("node_counts" in telemetry, "Has node_counts")
	assert_true("total_resources" in telemetry, "Has total_resources")
	
	# Exhausted nodes should not be counted
	assert_less_equal(telemetry["node_counts"].get(&"stone", 0), 0)


func test_scarcity_config_applies_multiplier() -> void:
	var config := ResourceScarcityConfig.new()
	config.starting_resource_multiplier = 2.0
	
	var amount: int = config.apply_multiplier(100)
	assert_eq(amount, 200)


func test_scarcity_config_identifies_low_resources() -> void:
	var config := ResourceScarcityConfig.new()
	
	assert_true(config.is_resource_critical(&"gold", 25))
	assert_false(config.is_resource_critical(&"gold", 100))
	
	assert_true(config.is_resource_critical(&"wood", 50))
	assert_false(config.is_resource_critical(&"wood", 200))
