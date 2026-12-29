extends "res://tests/framework/test_case.gd"
## Unit tests for formation debug overlay rendering data.


func test_debug_slots_empty_input() -> void:
	var origin: Vector3 = Vector3.ZERO
	var empty: Array[int] = []
	
	var slots: Array[FormationDebugOverlay.DebugSlot] = FormationDebugOverlay.compute_debug_slots(
		empty, origin, Vector3.FORWARD
	)
	
	assert_true(slots.is_empty(), "empty input yields empty slots")


func test_debug_slots_invalid_origin() -> void:
	var origin: Vector3 = Vector3(INF, 0.0, 0.0)
	var unit_ids: Array[int] = [1, 2, 3]
	
	var slots: Array[FormationDebugOverlay.DebugSlot] = FormationDebugOverlay.compute_debug_slots(
		unit_ids, origin, Vector3.FORWARD
	)
	
	assert_true(slots.is_empty(), "invalid origin yields empty slots")


func test_debug_slots_single_unit() -> void:
	var origin: Vector3 = Vector3(10.0, 0.0, 10.0)
	var unit_ids: Array[int] = [42]
	
	var slots: Array[FormationDebugOverlay.DebugSlot] = FormationDebugOverlay.compute_debug_slots(
		unit_ids, origin, Vector3.FORWARD, FormationRules.LINE
	)
	
	assert_eq(slots.size(), 1, "one unit yields one slot")
	var slot: FormationDebugOverlay.DebugSlot = slots[0]
	assert_eq(slot.unit_id, 42)
	assert_eq(slot.slot_index, 0)
	assert_true(slot.is_leader, "first slot is always leader")
	assert_eq(slot.formation, FormationRules.LINE)
	assert_true(slot.world_position.is_finite())


func test_debug_slots_line_formation() -> void:
	var origin: Vector3 = Vector3.ZERO
	var unit_ids: Array[int] = [1, 2, 3, 4, 5]
	var facing: Vector3 = Vector3.FORWARD
	
	var slots: Array[FormationDebugOverlay.DebugSlot] = FormationDebugOverlay.compute_debug_slots(
		unit_ids, origin, facing, FormationRules.LINE, 1.6
	)
	
	assert_eq(slots.size(), 5, "5 units = 5 slots")
	
	# Leader should be at origin
	assert_true(slots[0].is_leader, "slot 0 is leader")
	
	# All others should not be leaders
	for i: int in range(1, slots.size()):
		assert_false(slots[i].is_leader)
	
	# All should have finite positions
	for slot: FormationDebugOverlay.DebugSlot in slots:
		assert_true(slot.world_position.is_finite())
		assert_eq(slot.formation, FormationRules.LINE)


func test_debug_slots_wedge_formation() -> void:
	var origin: Vector3 = Vector3.ZERO
	var unit_ids: Array[int] = [10, 20, 30, 40]
	
	var slots: Array[FormationDebugOverlay.DebugSlot] = FormationDebugOverlay.compute_debug_slots(
		unit_ids, origin, Vector3.FORWARD, FormationRules.WEDGE
	)
	
	assert_eq(slots.size(), 4)
	for slot: FormationDebugOverlay.DebugSlot in slots:
		assert_eq(slot.formation, FormationRules.WEDGE)
		assert_true(slot.world_position.is_finite())


func test_debug_slots_loose_formation() -> void:
	var origin: Vector3 = Vector3(5.0, 0.0, 5.0)
	var unit_ids: Array[int] = [100, 101, 102]
	
	var slots: Array[FormationDebugOverlay.DebugSlot] = FormationDebugOverlay.compute_debug_slots(
		unit_ids, origin, Vector3.FORWARD, FormationRules.LOOSE, 2.4
	)
	
	assert_eq(slots.size(), 3)
	for slot: FormationDebugOverlay.DebugSlot in slots:
		assert_eq(slot.formation, FormationRules.LOOSE)
		# Loose formation should spread units further apart
		if not slot.is_leader:
			# Non-leader slots should be offset from origin
			var distance: float = slot.world_position.distance_to(origin)
			assert_greater(distance, 0.1, "loose formation spreads units")


func test_debug_slots_different_facing() -> void:
	var origin: Vector3 = Vector3.ZERO
	var unit_ids: Array[int] = [1, 2, 3]
	
	# Test with different facing directions using WEDGE (more sensitive to facing)
	var forward: Array[FormationDebugOverlay.DebugSlot] = FormationDebugOverlay.compute_debug_slots(
		unit_ids, origin, Vector3.FORWARD, FormationRules.WEDGE
	)
	
	var backward: Array[FormationDebugOverlay.DebugSlot] = FormationDebugOverlay.compute_debug_slots(
		unit_ids, origin, Vector3.BACK, FormationRules.WEDGE
	)
	
	# Leader should be at same position regardless of facing
	assert_true(forward[0].world_position.distance_to(backward[0].world_position) < 0.001)
	
	# Non-leaders should be positioned differently when facing changes
	# (wedge expands in the facing direction)
	assert_greater(forward[1].world_position.distance_to(backward[1].world_position), 0.1)


func test_debug_slots_preserve_unit_ids() -> void:
	var origin: Vector3 = Vector3.ZERO
	var unit_ids: Array[int] = [999, 888, 777, 666]
	
	var slots: Array[FormationDebugOverlay.DebugSlot] = FormationDebugOverlay.compute_debug_slots(
		unit_ids, origin, Vector3.FORWARD
	)
	
	# Unit IDs should be preserved in sorted order
	for i: int in range(slots.size()):
		assert_eq(slots[i].unit_id, unit_ids[i])


func test_debug_slot_data_structure() -> void:
	var slot: FormationDebugOverlay.DebugSlot = FormationDebugOverlay.DebugSlot.new(
		42,
		0,
		Vector3(1.0, 0.0, 2.0),
		true,
		FormationRules.WEDGE
	)
	
	assert_eq(slot.unit_id, 42)
	assert_eq(slot.slot_index, 0)
	assert_eq(slot.world_position, Vector3(1.0, 0.0, 2.0))
	assert_true(slot.is_leader)
	assert_eq(slot.formation, FormationRules.WEDGE)


func test_debug_slots_column_formation() -> void:
	var origin: Vector3 = Vector3.ZERO
	var unit_ids: Array[int] = [1, 2, 3, 4, 5]
	
	var slots: Array[FormationDebugOverlay.DebugSlot] = FormationDebugOverlay.compute_debug_slots(
		unit_ids, origin, Vector3.FORWARD, FormationRules.COLUMN
	)
	
	assert_eq(slots.size(), 5)
	for slot: FormationDebugOverlay.DebugSlot in slots:
		assert_eq(slot.formation, FormationRules.COLUMN)
		# Column should stack units front-to-back
		if not slot.is_leader:
			# Should be behind the leader
			assert_greater(slot.world_position.z, origin.z - 0.1)


func test_debug_slots_deterministic_ordering() -> void:
	var origin: Vector3 = Vector3(10.0, 0.0, 10.0)
	var unit_ids_unordered: Array[int] = [555, 111, 333, 222, 444]
	
	# Call twice with same input
	var first: Array[FormationDebugOverlay.DebugSlot] = FormationDebugOverlay.compute_debug_slots(
		unit_ids_unordered, origin, Vector3.FORWARD
	)
	
	var second: Array[FormationDebugOverlay.DebugSlot] = FormationDebugOverlay.compute_debug_slots(
		unit_ids_unordered, origin, Vector3.FORWARD
	)
	
	# Results should be identical
	assert_eq(first.size(), second.size())
	for i: int in range(first.size()):
		assert_eq(first[i].unit_id, second[i].unit_id)
		assert_eq(first[i].slot_index, second[i].slot_index)
		assert_eq(first[i].world_position, second[i].world_position)
		assert_eq(first[i].is_leader, second[i].is_leader)
