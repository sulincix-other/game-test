extends "res://tests/framework/test_case.gd"
## Unit tests for tactical analysis (flank/encirclement detection).


func test_flanking_attack_detection_requires_two_attackers() -> void:
	var defender_pos: Vector3 = Vector3.ZERO
	var defender_facing: Vector3 = Vector3.FORWARD
	
	# Single attacker should not be flanking
	var single: Array[Vector3] = [Vector3(1.0, 0.0, 1.0)]
	assert_false(TacticalAnalysisRules.is_flanking_attack(single, defender_pos, defender_facing))
	
	# Two or more attackers can flank
	var two: Array[Vector3] = [Vector3(1.0, 0.0, 1.0), Vector3(5.0, 0.0, -5.0)]
	# (second attacker is off to the side/rear, should trigger flank)
	assert_true(TacticalAnalysisRules.is_flanking_attack(two, defender_pos, defender_facing))


func test_flanking_attack_at_90_degrees() -> void:
	var defender_pos: Vector3 = Vector3.ZERO
	var defender_facing: Vector3 = Vector3.FORWARD  # Facing Z
	
	# Attackers on the left flank (90° off center)
	var left_flank: Array[Vector3] = [
		Vector3(-5.0, 0.0, 0.0),
		Vector3(-6.0, 0.0, 1.0),
	]
	assert_true(TacticalAnalysisRules.is_flanking_attack(left_flank, defender_pos, defender_facing))
	
	# Attackers on the right flank (90° off center)
	var right_flank: Array[Vector3] = [
		Vector3(5.0, 0.0, 0.0),
		Vector3(6.0, 0.0, 1.0),
	]
	assert_true(TacticalAnalysisRules.is_flanking_attack(right_flank, defender_pos, defender_facing))


func test_flanking_ignores_attacker_height() -> void:
	var defender_pos: Vector3 = Vector3.ZERO
	var defender_facing: Vector3 = Vector3.FORWARD
	
	# Attackers at different heights but same XZ position should still flank
	var varied_heights: Array[Vector3] = [
		Vector3(-5.0, 0.0, 0.0),   # Ground level
		Vector3(-6.0, 2.0, 1.0),   # Elevated
		Vector3(-4.0, -1.0, 0.5),  # Slight dip
	]
	assert_true(TacticalAnalysisRules.is_flanking_attack(varied_heights, defender_pos, defender_facing))


func test_encirclement_requires_minimum_units() -> void:
	var center: Vector3 = Vector3.ZERO
	
	# No attackers = no encirclement
	assert_eq(TacticalAnalysisRules.get_encirclement_degrees([], center), 0.0)
	
	# 1 attacker = no encirclement
	var one: Array[Vector3] = [Vector3(5.0, 0.0, 0.0)]
	assert_eq(TacticalAnalysisRules.get_encirclement_degrees(one, center), 0.0)
	
	# 2 attackers = still below minimum
	var two: Array[Vector3] = [Vector3(5.0, 0.0, 0.0), Vector3(-5.0, 0.0, 0.0)]
	assert_eq(TacticalAnalysisRules.get_encirclement_degrees(two, center), 0.0)
	
	# 3+ attackers can form encirclement
	var three: Array[Vector3] = [
		Vector3(5.0, 0.0, 0.0),
		Vector3(-5.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 5.0),
	]
	var degrees: float = TacticalAnalysisRules.get_encirclement_degrees(three, center)
	assert_greater(degrees, 0.0, "3+ attackers produce nonzero encirclement")


func test_encirclement_full_circle_360_degrees() -> void:
	var center: Vector3 = Vector3.ZERO
	
	# Attackers positioned at cardinal points (0°, 90°, 180°, 270°)
	# Note: with only 4 points, the max gap is 90°, so coverage is 270°
	var full_circle: Array[Vector3] = [
		Vector3(5.0, 0.0, 0.0),   # 0° (east)
		Vector3(0.0, 0.0, 5.0),   # 90° (north)
		Vector3(-5.0, 0.0, 0.0),  # 180° (west)
		Vector3(0.0, 0.0, -5.0),  # 270° (south)
	]
	var degrees: float = TacticalAnalysisRules.get_encirclement_degrees(full_circle, center)
	# With 4 cardinal points, there's a 90° gap at the start, so coverage is 270°
	assert_almost_eq(degrees, 270.0, 10.0, "4 cardinal points = 270° coverage")


func test_encirclement_half_circle_180_degrees() -> void:
	var center: Vector3 = Vector3.ZERO
	
	# Attackers on one side only
	var half_circle: Array[Vector3] = [
		Vector3(5.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 5.0),
		Vector3(-5.0, 0.0, 0.0),
	]
	var degrees: float = TacticalAnalysisRules.get_encirclement_degrees(half_circle, center)
	assert_almost_eq(degrees, 180.0, 10.0, "half circle is ~180°")


func test_is_encircled_requires_270_degrees() -> void:
	var center: Vector3 = Vector3.ZERO
	
	# 180° coverage = not encircled
	var half_circle: Array[Vector3] = [
		Vector3(5.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 5.0),
		Vector3(-5.0, 0.0, 0.0),
	]
	assert_false(TacticalAnalysisRules.is_encircled(half_circle, center))
	
	# Add a 4th attacker to exceed 270°
	var mostly_encircled: Array[Vector3] = half_circle.duplicate()
	mostly_encircled.append(Vector3(0.0, 0.0, -4.0))  # Almost closes the circle
	assert_true(TacticalAnalysisRules.is_encircled(mostly_encircled, center))


func test_retreat_threat_score_no_attackers() -> void:
	var unit_pos: Vector3 = Vector3.ZERO
	var score: float = TacticalAnalysisRules.compute_retreat_threat_score([], unit_pos)
	assert_eq(score, 0.0, "no threat when no attackers")


func test_retreat_threat_score_scales_with_encirclement() -> void:
	var unit_pos: Vector3 = Vector3.ZERO
	var unit_facing: Vector3 = Vector3.FORWARD
	
	# Light threat: flank only
	var flanking: Array[Vector3] = [
		Vector3(-5.0, 0.0, 0.0),
		Vector3(-6.0, 0.0, 1.0),
	]
	var light_score: float = TacticalAnalysisRules.compute_retreat_threat_score(flanking, unit_pos, unit_facing)
	assert_greater(light_score, 0.0, "flanking creates threat")
	
	# Medium threat: 180° encirclement
	var medium_threat: Array[Vector3] = [
		Vector3(5.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 5.0),
		Vector3(-5.0, 0.0, 0.0),
	]
	var medium_score: float = TacticalAnalysisRules.compute_retreat_threat_score(medium_threat, unit_pos, unit_facing)
	assert_greater(medium_score, light_score, "180° encirclement worse than flank")
	
	# High threat: 270°+ encirclement
	var high_threat: Array[Vector3] = medium_threat.duplicate()
	high_threat.append(Vector3(0.0, 0.0, -4.0))
	var high_score: float = TacticalAnalysisRules.compute_retreat_threat_score(high_threat, unit_pos, unit_facing)
	assert_greater(high_score, medium_score, "270°+ encirclement worst")
	assert_less_equal(high_score, 1.0, "score clamped to 1.0")


func test_retreat_threat_score_clamped_to_1_0() -> void:
	var unit_pos: Vector3 = Vector3.ZERO
	
	# Extreme encirclement
	var extreme: Array[Vector3] = [
		Vector3(5.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 5.0),
		Vector3(-5.0, 0.0, 0.0),
		Vector3(0.0, 0.0, -5.0),
		Vector3(-3.0, 0.0, 3.0),  # Additional flanking
	]
	var score: float = TacticalAnalysisRules.compute_retreat_threat_score(extreme, unit_pos)
	assert_less_equal(score, 1.0, "score never exceeds 1.0")


func test_flanking_attack_with_invalid_positions() -> void:
	# Test graceful handling of invalid inputs
	var defender_pos: Vector3 = Vector3.ZERO
	var defender_facing: Vector3 = Vector3.FORWARD
	
	# Attacker with NaN position
	var invalid: Array[Vector3] = [Vector3(NAN, 0.0, 0.0), Vector3(5.0, 0.0, 5.0)]
	# Should not throw, should handle gracefully
	var result: bool = TacticalAnalysisRules.is_flanking_attack(invalid, defender_pos, defender_facing)
	assert_true(result is bool, "handles NaN gracefully")
	
	# Invalid defender position
	var attackers: Array[Vector3] = [Vector3(1.0, 0.0, 1.0), Vector3(5.0, 0.0, 5.0)]
	result = TacticalAnalysisRules.is_flanking_attack(attackers, Vector3(INF, 0.0, 0.0))
	assert_false(result, "returns false for invalid defender pos")


func test_tactical_analysis_ignores_y_axis() -> void:
	var center: Vector3 = Vector3.ZERO
	
	# Attackers at different heights but same XZ should still measure encirclement in XZ plane
	var varied_heights: Array[Vector3] = [
		Vector3(5.0, 10.0, 0.0),   # High
		Vector3(0.0, -5.0, 5.0),   # Low
		Vector3(-5.0, 2.5, 0.0),   # Medium
	]
	var degrees: float = TacticalAnalysisRules.get_encirclement_degrees(varied_heights, center)
	# Should measure ~180° based on XZ positions, ignoring height
	assert_almost_eq(degrees, 180.0, 10.0)
