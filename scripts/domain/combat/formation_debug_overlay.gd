class_name FormationDebugOverlay
extends RefCounted
## Debug-only visual slot rendering for formations. Pure data structure.
##
## This module provides world-space slot positions and metadata for rendering
## debug formation overlays without graphics dependencies. Use these positions
## to draw gizmos, wireframes or debug meshes in a presentation layer.

const DEBUG_SLOT_RADIUS: float = 0.3
const DEBUG_LEADER_RADIUS: float = 0.5


## Pure data record for a slot debug visualization.
class DebugSlot:
	var unit_id: int
	var slot_index: int
	var world_position: Vector3
	var is_leader: bool  # Slot 0, the formation lead
	var formation: StringName
	
	func _init(
		p_unit_id: int,
		p_slot_index: int,
		p_world_position: Vector3,
		p_is_leader: bool,
		p_formation: StringName,
	) -> void:
		unit_id = p_unit_id
		slot_index = p_slot_index
		world_position = p_world_position
		is_leader = p_is_leader
		formation = p_formation


## Renders debug slot data for a group of units in formation.
static func compute_debug_slots(
	unit_ids: Array[int],
	origin: Vector3,
	facing: Vector3,
	formation: StringName = FormationRules.DEFAULT_FORMATION,
	spacing: float = -1.0
) -> Array[DebugSlot]:
	var debug_slots: Array[DebugSlot] = []
	if not origin.is_finite() or unit_ids.is_empty():
		return debug_slots
	
	var normalized: StringName = FormationRules.normalize(formation)
	var slot_positions: Dictionary = FormationRules.plan_slots(unit_ids, origin, facing, normalized, spacing)
	
	for index: int in range(unit_ids.size()):
		if index >= unit_ids.size():
			break
		var unit_id: int = unit_ids[index]
		if not slot_positions.has(unit_id):
			continue
		var position: Vector3 = slot_positions[unit_id] as Vector3
		var is_leader: bool = (index == 0)
		debug_slots.append(DebugSlot.new(unit_id, index, position, is_leader, normalized))
	
	return debug_slots
