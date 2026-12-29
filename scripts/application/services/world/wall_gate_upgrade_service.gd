class_name WallGateUpgradeService
extends RefCounted
## Authoritative wall->gate two-segment pair rules for [SkirmishWorld]:
## validates the adjacent same-tier collinear neighbor pair plus remaining
## outer wall supports (line endpoints can never become gates), previews the
## merged 4.4x2.2 gate center/cost, completes the merged upgrade by moving the
## selected entity and cleanly absorbing the neighbor, and cleans pending
## pair state when participants die/despawn. Owns no state; pair state lives
## in SkirmishWorld._wall_gate_pairs.

var _world: SkirmishWorld = null


func configure(world: SkirmishWorld) -> void:
	_world = world


## Gate target id offered by a wall definition (first gate upgrade target),
## or &"" when [param definition] does not upgrade into a gate.
func wall_gate_target_id_for(definition: BuildingDefinition) -> StringName:
	if definition == null:
		return &""
	for raw_id: StringName in definition.get_upgrade_target_ids():
		var target: BuildingDefinition = _world.get_building_definition(raw_id)
		if target != null and target.is_gate:
			return raw_id
	return &""


func _wall_snap_descriptor_for(building: BuildingEntity) -> Dictionary:
	var descriptor: Dictionary = WallLinePlanner.make_wall_snap_descriptor(
		building.global_position, building.get_yaw(), building.definition.footprint
	)
	descriptor["entity_id"] = building.entity_id
	return descriptor


func is_reserved_as_gate_neighbor(entity_id: int) -> bool:
	for raw_entry: Variant in _world._wall_gate_pairs.values():
		if raw_entry is Dictionary and int((raw_entry as Dictionary).get("neighbor_id", 0)) == entity_id:
			return true
	return false


## Validates the two-wall gate conversion pair around [param building]:
## collinear flush same-tier own completed neighbor (+X/ahead preferred, then
## -X), plus a remaining wall segment on BOTH outer ends (line endpoints can
## never become gates), plus merged gate footprint bounds/terrain/clearance.
## Returns {ok, reason, neighbor_id, center, yaw}.
func validate_wall_gate_pair(
	player_id: int, building: BuildingEntity, target_def: BuildingDefinition
) -> Dictionary:
	var selected_pos: Vector3 = building.global_position
	var selected_yaw: float = WallLinePlanner.normalize_free_yaw(building.get_yaw())
	var failure: Dictionary = {
		"ok": false, "reason": &"wall_neighbor_missing", "neighbor_id": 0,
		"center": selected_pos, "yaw": selected_yaw,
	}
	if building.definition == null or target_def == null:
		failure["reason"] = &"no_upgrade"
		return failure
	var selected_desc: Dictionary = _wall_snap_descriptor_for(building)
	var wall_descriptors: Array[Dictionary] = []
	for other: BuildingEntity in _world._building_entities:
		if not is_instance_valid(other) or other == building or not other.is_alive():
			continue
		if other.definition == null or not WallLinePlanner.is_wall(other.definition):
			continue
		wall_descriptors.append(_wall_snap_descriptor_for(other))
	var first_reason: StringName = &""
	for side: float in [1.0, -1.0]:
		var neighbor_desc: Dictionary = WallLinePlanner.find_collinear_wall_neighbor(
			selected_desc, wall_descriptors, side
		)
		if neighbor_desc.is_empty():
			continue
		var neighbor_id: int = int(neighbor_desc.get("entity_id", 0))
		var neighbor: BuildingEntity = _world.get_building_by_id(neighbor_id)
		var side_reason: StringName = &""
		if neighbor == null or not is_instance_valid(neighbor) or not neighbor.is_alive():
			side_reason = &"wall_neighbor_missing"
		elif neighbor.owner_player_id != player_id:
			side_reason = &"wall_pair_not_owned"
		elif neighbor.definition == null or neighbor.definition.building_id != building.definition.building_id:
			side_reason = &"wall_pair_not_same_tier"
		elif not neighbor.is_constructed():
			side_reason = &"wall_pair_incomplete"
		elif neighbor.is_upgrading() or _world._wall_gate_pairs.has(neighbor.entity_id) or is_reserved_as_gate_neighbor(neighbor.entity_id):
			side_reason = &"wall_pair_busy"
		if side_reason != &"":
			if first_reason == &"":
				first_reason = side_reason
			continue
		# Both outer ends must keep a wall segment: gate never occupies a line end.
		var outer_away: Dictionary = WallLinePlanner.find_collinear_wall_neighbor(
			selected_desc, wall_descriptors, -side
		)
		var outer_beyond: Dictionary = WallLinePlanner.find_collinear_wall_neighbor(
			neighbor_desc, wall_descriptors, side
		)
		if outer_away.is_empty() or outer_beyond.is_empty():
			if first_reason == &"":
				first_reason = &"wall_endpoint"
			continue
		var neighbor_pos: Vector3 = neighbor.global_position
		var center := Vector3(
			(selected_pos.x + neighbor_pos.x) * 0.5,
			selected_pos.y,
			(selected_pos.z + neighbor_pos.z) * 0.5
		)
		var footprint_reason: StringName = _world._placement_service.validate_gate_pair_footprint(
			target_def, center, selected_yaw
		)
		if footprint_reason != &"":
			if first_reason == &"":
				first_reason = footprint_reason
			continue
		return {
			"ok": true, "reason": &"ok", "neighbor_id": neighbor.entity_id,
			"center": center, "yaw": selected_yaw,
		}
	if first_reason == &"":
		var geometric: Dictionary = WallLinePlanner.find_wall_gate_pair(
			selected_pos, selected_yaw, building.definition.footprint,
			[] as Array[Dictionary], wall_descriptors
		)
		first_reason = geometric.get("reason", &"wall_neighbor_missing") as StringName
	failure["reason"] = first_reason
	return failure


## Detailed preview for the wall->gate conversion on [param building_entity_id]:
## returns {ok, reason, building_id, target_id, neighbor_id, center, yaw,
## cost, time_seconds}. HUD/UX can call this to disable/hide the gate option
## at wall-line endpoints or without a valid adjacent pair.
func get_wall_gate_upgrade_preview(
	player_id: int, building_entity_id: int, check_affordability: bool = true
) -> Dictionary:
	var result: Dictionary = {
		"ok": false, "reason": &"no_upgrade", "building_id": &"", "target_id": &"",
		"neighbor_id": 0, "center": Vector3.ZERO, "yaw": 0.0,
		"cost": {}, "time_seconds": 0.0,
	}
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or not is_instance_valid(building) or building.definition == null:
		return result
	result["building_id"] = building.definition.building_id
	var target_id: StringName = wall_gate_target_id_for(building.definition)
	if target_id == &"":
		return result
	var target: BuildingDefinition = _world.get_building_definition(target_id)
	result["target_id"] = target_id
	if target != null:
		result["cost"] = BuildingUpgradeRules.get_upgrade_cost(
			building.definition, target, target_id
		)
		result["time_seconds"] = BuildingUpgradeRules.get_upgrade_time(
			building.definition, target, target_id
		)
	var validation: Dictionary = _world._world3_build_production.can_upgrade_building_to(
		player_id, building_entity_id, target_id, check_affordability
	)
	result["ok"] = bool(validation.get("ok", false))
	result["reason"] = validation.get("reason", &"no_upgrade") as StringName
	if validation.has("neighbor_id"):
		result["neighbor_id"] = int(validation["neighbor_id"])
	if validation.has("pair_center"):
		result["center"] = validation["pair_center"] as Vector3
	if validation.has("pair_yaw"):
		result["yaw"] = float(validation["pair_yaw"])
	return result


## Convenience validation helper returning only the gate-pair verdict.
func can_upgrade_wall_to_gate(
	player_id: int, building_entity_id: int, check_affordability: bool = true
) -> Dictionary:
	var preview: Dictionary = get_wall_gate_upgrade_preview(
		player_id, building_entity_id, check_affordability
	)
	return {
		"ok": bool(preview.get("ok", false)),
		"reason": preview.get("reason", &"no_upgrade") as StringName,
		"target_id": preview.get("target_id", &"") as StringName,
		"neighbor_id": int(preview.get("neighbor_id", 0)),
		"center": preview.get("center", Vector3.ZERO) as Vector3,
		"yaw": float(preview.get("yaw", 0.0)),
		"cost": preview.get("cost", {}) as Dictionary,
	}


## Completes a pending wall->gate pair: moves/rotates the upgraded entity to
## the two-wall midpoint (its definition/footprint are already the wide gate)
## and cleanly absorbs the paired neighbor without death score/refund/leak.
func complete_wall_gate_pair(building: BuildingEntity, entry: Dictionary) -> bool:
	if building == null or not is_instance_valid(building) or building.definition == null:
		return false
	var neighbor_id: int = int(entry.get("neighbor_id", 0))
	var neighbor: BuildingEntity = _world.get_building_by_id(neighbor_id)
	if neighbor == null or not is_instance_valid(neighbor) or not neighbor.is_alive():
		return false
	var center: Vector3 = entry.get("center", building.global_position) as Vector3
	var yaw: float = WallLinePlanner.normalize_free_yaw(float(entry.get("yaw", building.get_yaw())))
	var anchor_y: float = _world._building_anchor_y(building.definition, center, yaw)
	building.foundation_skirt_depth = _world._foundation_skirt_depth_for(
		building.definition, center, yaw, anchor_y
	)
	building.position = Vector3(center.x, anchor_y, center.z)
	building.rotation.y = yaw
	_world._world3_lifecycle._absorb_gate_neighbor(neighbor)
	_world._wall_gate_pairs.erase(building.entity_id)
	return true


## Cleans pending wall-gate pair state when a participant dies or despawns;
## if the absorbed neighbor vanished mid-upgrade, cancels and refunds the
## selected wall's upgrade so it stays a valid wall.
func handle_entity_removed(entity_id: int) -> void:
	if _world._wall_gate_pairs.is_empty():
		return
	var was_selected: bool = _world._wall_gate_pairs.erase(entity_id)
	var affected: Array[int] = []
	for raw_selected_id: Variant in _world._wall_gate_pairs.keys():
		var selected_id: int = int(raw_selected_id)
		var raw_entry: Variant = _world._wall_gate_pairs[raw_selected_id]
		if not (raw_entry is Dictionary):
			continue
		if int((raw_entry as Dictionary).get("neighbor_id", 0)) == entity_id:
			affected.append(selected_id)
	for selected_id: int in affected:
		_world._wall_gate_pairs.erase(selected_id)
		var selected: BuildingEntity = _world.get_building_by_id(selected_id)
		if selected == null or not is_instance_valid(selected) or not selected.is_upgrading():
			continue
		var raw_cost: Variant = _world._upgrade_paid_costs.get(selected_id)
		var refund: Dictionary = {}
		if raw_cost is Dictionary and not (raw_cost as Dictionary).is_empty():
			refund = _world._cost_snapshot(raw_cost as Dictionary)
		else:
			var target: BuildingDefinition = selected.get_upgrade_target_definition()
			if selected.definition != null and target != null:
				refund = _world._cost_snapshot(BuildingUpgradeRules.get_upgrade_cost(
					selected.definition, target, target.building_id
				))
		_world._upgrade_paid_costs.erase(selected_id)
		selected.cancel_upgrade()
		var inventory: ResourceInventory = _world._economies.get(selected.owner_player_id) as ResourceInventory
		if inventory != null and not refund.is_empty():
			inventory.refund_cost(refund)
		_world._emit_feedback(
			selected.owner_player_id,
			"Wall gate upgrade canceled: paired wall was lost.",
			true
		)
	if was_selected:
		return
