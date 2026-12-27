class_name VisibilityCullingRanges
extends RefCounted
## Runtime distance cutoffs for purely decorative MultiMesh scenery.
##
## Extracted from VisibilityCullingController so its data table can grow without
## pushing that controller past the script-size budget. Behaviour is unchanged:
## only MultiMeshInstance3D nodes named here receive a visibility_range_end.
## Cutoffs sit beyond the RTS camera max_distance (60 m, far plane 400 m) so
## decorative cover stays visible at max zoom (4 draw calls / ~282 instances).

const RANGE_END_MARGIN: float = 2.0
const MULTIMESH_RANGES: Dictionary = {
	"FlowerMultiMesh": 90.0,
	"PebbleMultiMesh": 90.0,
	"BushMultiMesh": 95.0,
	"EdgePineMultiMesh": 110.0,
}


static func configure_multimesh_ranges(map: Node3D, margin: float = RANGE_END_MARGIN) -> void:
	if map == null or not is_instance_valid(map):
		return
	for node_name: String in MULTIMESH_RANGES.keys():
		var range_end: float = float(MULTIMESH_RANGES[node_name])
		var matches: Array[Node] = map.find_children(node_name, "MultiMeshInstance3D", true, false)
		for candidate: Node in matches:
			var multimesh: MultiMeshInstance3D = candidate as MultiMeshInstance3D
			if multimesh == null:
				continue
			if not is_equal_approx(multimesh.visibility_range_end, range_end):
				multimesh.visibility_range_end = range_end
			if not is_equal_approx(multimesh.visibility_range_end_margin, margin):
				multimesh.visibility_range_end_margin = margin
