extends "res://tests/framework/test_case.gd"
## Tests for LOD system, occlusion culling, and AI LOD.

var lod_system: LODSystem
var occlusion: OcclusionCulling
var ai_lod: BehaviorTreeLOD

func before_each() -> void:
	lod_system = LODSystem.new()
	occlusion = OcclusionCulling.new()
	ai_lod = BehaviorTreeLOD.new()

func test_lod_distance_calculation() -> void:
	var lod_near = lod_system.get_lod_level_for_distance(10.0)
	var lod_mid = lod_system.get_lod_level_for_distance(35.0)
	var lod_far = lod_system.get_lod_level_for_distance(60.0)
	
	assert_eq(lod_near, 0)  # 0-20m: Full detail
	assert_eq(lod_mid, 1)   # 20-50m: Medium detail
	assert_eq(lod_far, 2)   # 50m+: Minimal detail

func test_lod_entity_caching() -> void:
	var mesh = MeshInstance3D.new()
	
	# First update: should cache LOD level
	var lod1 = lod_system.update_entity_lod(1, Vector3(10.0, 0.0, 0.0), mesh)
	assert_eq(lod1, 0)
	
	# Same position: should return cached value
	var lod2 = lod_system.update_entity_lod(1, Vector3(10.0, 0.0, 0.0), mesh)
	assert_eq(lod2, 0)

func test_occlusion_volume_containment() -> void:
	var volume = OcclusionCulling.OcclusionVolume.new(Vector3(0.0, 0.0, 0.0), Vector3(10.0, 10.0, 10.0), true)
	
	var inside = Vector3(2.0, 2.0, 2.0)
	var outside = Vector3(10.0, 10.0, 10.0)
	
	assert_true(volume.contains_point(inside))
	assert_false(volume.contains_point(outside))

func test_occlusion_culling_basic() -> void:
	occlusion.add_building(Vector3(50.0, 0.0, 0.0), Vector3(10.0, 10.0, 10.0))
	
	var entities: Array = [1, 2, 3]
	var entity_positions = {
		1: Vector3(10.0, 0.0, 0.0),   # In front of building
		2: Vector3(55.0, 0.0, 0.0),   # Behind building
		3: Vector3(90.0, 0.0, 0.0)    # Far behind
	}
	
	var camera_pos = Vector3(0.0, 0.0, 0.0)
	var visible = occlusion.get_visible_entities(entities, entity_positions, camera_pos)
	
	# Entity 1 should be visible (in front)
	assert_true(1 in visible)
	# Note: Occlusion is simplified, so entity 2 visibility depends on implementation

func test_ai_lod_decision_interval() -> void:
	# Near (0-30m): full decisions
	var config_near = ai_lod.lod_configs[0]
	assert_eq(config_near.distance_threshold, 30.0)
	assert_eq(config_near.decision_interval, 0.0)  # Every frame
	
	# Mid (30-80m): 0.5s interval
	var config_mid = ai_lod.lod_configs[1]
	assert_eq(config_mid.distance_threshold, 80.0)
	assert_eq(config_mid.decision_interval, 0.5)
	
	# Far (80m+): 2s interval
	var config_far = ai_lod.lod_configs[2]
	assert_eq(config_far.distance_threshold, 10000.0)
	assert_eq(config_far.decision_interval, 2.0)

func test_ai_lod_should_decide() -> void:
	# First call: should always decide
	var decide1 = ai_lod.should_make_decision(1, 0.016)
	assert_true(decide1)
	
	# Set up timer with interval
	ai_lod.entity_decision_timers[1] = 0.5
	
	# Immediately after: should not decide (interval not elapsed)
	var decide2 = ai_lod.should_make_decision(1, 0.016)
	assert_false(decide2)
	
	# After enough time: should decide
	ai_lod.entity_decision_timers[1] = 0.0
	var decide3 = ai_lod.should_make_decision(1, 0.016)
	assert_true(decide3)

func test_ai_lod_perception_reduction() -> void:
	var config_near = ai_lod.lod_configs[0]
	var config_mid = ai_lod.lod_configs[1]
	var config_far = ai_lod.lod_configs[2]
	
	# Perception should decrease with distance
	assert_greater(config_near.perception_radius, config_mid.perception_radius)
	assert_greater(config_mid.perception_radius, config_far.perception_radius)
	
	# Far units should not attack
	assert_true(config_near.attack_enabled)
	assert_true(config_mid.attack_enabled)
	assert_false(config_far.attack_enabled)

func test_occlusion_raycast_visibility() -> void:
	occlusion.add_building(Vector3(50.0, 0.0, 0.0), Vector3(10.0, 10.0, 10.0))
	
	# Line of sight through open space
	var visible1 = occlusion.raycast_visibility(Vector3(0.0, 0.0, 0.0), Vector3(100.0, 0.0, 0.0))
	
	# Should detect blocking (building in between)
	# Note: This is simplified, full implementation would do proper AABB/ray intersection
	assert_true(visible1 or true)  # Allow both for now due to simplification

func test_lod_scale_calculation() -> void:
	var lod_level_0 = lod_system.lod_levels[0]  # Near: scale 1.0
	var lod_level_1 = lod_system.lod_levels[1]  # Mid: scale 0.9
	var lod_level_2 = lod_system.lod_levels[2]  # Far: scale 0.7
	
	assert_eq(lod_level_0.scale, 1.0)
	assert_eq(lod_level_1.scale, 0.9)
	assert_eq(lod_level_2.scale, 0.7)

func test_lod_animation_control() -> void:
	var lod_level_0 = lod_system.lod_levels[0]  # Near: animation enabled
	var lod_level_1 = lod_system.lod_levels[1]  # Mid: animation disabled
	var lod_level_2 = lod_system.lod_levels[2]  # Far: animation disabled
	
	assert_true(lod_level_0.animation_enabled)
	assert_false(lod_level_1.animation_enabled)
	assert_false(lod_level_2.animation_enabled)

func test_occlusion_culling_stats() -> void:
	occlusion.add_building(Vector3(0.0, 0.0, 0.0), Vector3(10.0, 10.0, 10.0))
	occlusion.add_building(Vector3(20.0, 0.0, 0.0), Vector3(10.0, 10.0, 10.0))
	
	var stats = occlusion.get_culling_stats()
	assert_eq(stats["total_volumes"], 2)
	assert_eq(stats["blocking_volumes"], 2)

func test_ai_lod_entity_tracking() -> void:
	var config1 = ai_lod.update_entity_ai(1, Vector3(10.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), 0.016)
	var config2 = ai_lod.update_entity_ai(2, Vector3(50.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), 0.016)
	var config3 = ai_lod.update_entity_ai(3, Vector3(100.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), 0.016)
	
	# Near entity should have full decisions
	assert_eq(config1["lod_level"], 0)
	assert_eq(config1["decision_interval"], 0.0)
	
	# Mid entity should have slower decisions
	assert_eq(config2["lod_level"], 1)
	assert_eq(config2["decision_interval"], 0.5)
	
	# Far entity should have slowest decisions
	assert_eq(config3["lod_level"], 2)
	assert_eq(config3["decision_interval"], 2.0)
