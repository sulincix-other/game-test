class_name NetworkMatchIntents
extends RefCounted
## Pure mapping from local player input to skirmish command intents.
##
## Every builder returns an unvalidated intent `{action, params}`; callers turn
## it into a wire request through [method to_request] (which runs the shared
## [SkirmishCommandCodec]) and send it with [SkirmishRoomClient.send_action].
## The builders never encode ownership or outcomes: they only name the local
## player's intent, and the server remains authoritative for every rule.

const MAX_IDS: int = 64
const BUILDING_FIELD_ID: StringName = &"building.field"

## Right-click target type ids.
const TARGET_NONE: StringName = &"none"
const TARGET_GROUND: StringName = &"ground"
const TARGET_ENTITY: StringName = &"entity"
const TARGET_RESOURCE: StringName = &"resource"


# --- Target descriptors --------------------------------------------------------

## Describes a mirrored entity under the cursor.
static func describe_entity_target(mirror: NetworkMatchMirror, entity_id: int) -> Dictionary:
	var entry: Dictionary = mirror.get_entity(entity_id)
	if entry.is_empty():
		return {"type": TARGET_NONE, "id": 0}
	var owner: int = int(entry.get("owner", 0))
	var def_id: StringName = StringName(String(entry.get("def_id", &"")))
	var kind: StringName = StringName(String(entry.get("kind", &"unit")))
	var is_worker: bool = kind == &"unit" and def_id == &"unit.worker"
	var definition: Resource = NetworkMatchMirror.definition_for_entity(entry)
	var has_convert: bool = definition is UnitDefinition and (definition as UnitDefinition).can_convert
	var is_field: bool = def_id == BUILDING_FIELD_ID or (
		definition is BuildingDefinition and (definition as BuildingDefinition).field_food_capacity > 0
	)
	var is_demolishable: bool = is_demolishable_entry(entry)
	return {
		"type": TARGET_ENTITY, "id": entity_id,
		"owner": owner, "kind": kind, "def_id": def_id,
		"is_own": mirror.is_own_owner(owner),
		"is_allied": mirror.is_allied_owner(owner),
		"is_enemy": mirror.is_enemy_owner(owner),
		"is_worker": is_worker,
		"is_hero": def_id.begins_with("hero."),
		"can_convert": has_convert,
		"is_field": is_field,
		"is_natural_feature": is_demolishable,
		"is_demolishable": is_demolishable,
		"is_bridge": def_id == &"building.wooden_bridge",
		"is_ditch": def_id == &"building.ditch",
		"is_ship": kind == &"unit" and definition is UnitDefinition
			and (definition as UnitDefinition).movement_domain == &"naval",
		"under_construction": kind == &"building" and float(entry.get("construction", 1.0)) < 0.999,
		"position": Vector3(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0))),
	}


## True for a mirrored completed neutral natural bridge/ditch entry that Workers
## may dismantle (owner 0, natural feature, constructed).
static func is_demolishable_entry(entry: Dictionary) -> bool:
	if entry.is_empty() or StringName(String(entry.get("kind", &""))) != &"building":
		return false
	if int(entry.get("owner", 0)) != 0 or float(entry.get("construction", 1.0)) < 0.999:
		return false
	var def_id: StringName = StringName(String(entry.get("def_id", &"")))
	return def_id == &"building.wooden_bridge" or def_id == &"building.ditch"


## Describes a mirrored resource node under the cursor.
static func describe_resource_target(mirror: NetworkMatchMirror, node_id: int) -> Dictionary:
	var node: Dictionary = mirror.get_resource(node_id)
	if node.is_empty():
		return {"type": TARGET_NONE, "id": 0}
	return {
		"type": TARGET_RESOURCE, "id": node_id,
		"owner": int(node.get("owner", 0)),
		"resource_kind": StringName(String(node.get("kind", &""))),
		"carried": bool(node.get("carried", false)),
		"position": Vector3(float(node.get("x", 0.0)), float(node.get("y", 0.0)), float(node.get("z", 0.0))),
	}


## Describes a picked ground position.
static func describe_ground_target(position: Vector3) -> Dictionary:
	return {"type": TARGET_GROUND, "id": 0, "position": position}


# --- Action builders -----------------------------------------------------------

static func build_move(
	entity_ids: Array, destination: Vector3, formation: StringName = &"", queued: bool = false
) -> Dictionary:
	var params: Dictionary = {"entity_ids": _ids(entity_ids), "destination": destination}
	if formation != &"":
		params["formation"] = formation
	if queued:
		params["queued"] = true
	return {"action": &"move", "params": params}


static func build_stop(entity_ids: Array) -> Dictionary:
	return {"action": &"stop", "params": {"entity_ids": _ids(entity_ids)}}


static func build_attack(unit_ids: Array, target_id: int, queued: bool = false) -> Dictionary:
	var params: Dictionary = {"unit_ids": _ids(unit_ids), "target_entity_id": target_id}
	if queued:
		params["queued"] = true
	return {"action": &"attack", "params": params}


static func build_attack_move(
	unit_ids: Array, destination: Vector3, formation: StringName = &"", queued: bool = false
) -> Dictionary:
	var params: Dictionary = {"unit_ids": _ids(unit_ids), "destination": destination}
	if formation != &"":
		params["formation"] = formation
	if queued:
		params["queued"] = true
	return {"action": &"attack_move", "params": params}


static func build_patrol(
	unit_ids: Array, destination: Vector3, formation: StringName = &"", queued: bool = false
) -> Dictionary:
	var params: Dictionary = {"unit_ids": _ids(unit_ids), "destination": destination}
	if formation != &"":
		params["formation"] = formation
	if queued:
		params["queued"] = true
	return {"action": &"patrol", "params": params}


static func build_cancel_queued_order(unit_ids: Array, index: int = -1) -> Dictionary:
	var params: Dictionary = {"unit_ids": _ids(unit_ids)}
	if index >= 0:
		params["index"] = index
	return {"action": &"cancel_queued_order", "params": params}


static func build_clear_order_queue(unit_ids: Array) -> Dictionary:
	return {"action": &"clear_order_queue", "params": {"unit_ids": _ids(unit_ids)}}


static func build_gather(worker_ids: Array, node_id: int) -> Dictionary:
	return {"action": &"gather", "params": {"worker_ids": _ids(worker_ids), "node_entity_id": node_id}}


static func build_build(
	worker_ids: Array, building_id: StringName, position: Vector3, yaw: float = 0.0
) -> Dictionary:
	return {"action": &"build", "params": {
		"worker_ids": _ids(worker_ids), "building_id": building_id, "position": position,
		"yaw": yaw,
	}}


static func build_wall_line(
	worker_ids: Array, building_id: StringName, positions: Array, yaws: Array = []
) -> Dictionary:
	return {"action": &"build_wall_line", "params": {
		"worker_ids": _ids(worker_ids), "building_id": building_id,
		"positions": positions.duplicate(), "yaws": yaws.duplicate(),
	}}


static func build_train(building_entity_id: int, unit_id: StringName) -> Dictionary:
	return {"action": &"train", "params": {"building_entity_id": building_entity_id, "unit_id": unit_id}}


static func build_research(tech_id: StringName) -> Dictionary:
	return {"action": &"research", "params": {"tech_id": tech_id}}


static func build_advance_age() -> Dictionary:
	return {"action": &"advance_age", "params": {}}


static func build_upgrade_building(building_entity_id: int, target_id: StringName = &"") -> Dictionary:
	var params: Dictionary = {"building_entity_id": building_entity_id}
	if String(target_id) != "":
		params["target_id"] = target_id
	return {"action": &"upgrade_building", "params": params}


static func build_cancel_construction(building_entity_id: int) -> Dictionary:
	return {"action": &"cancel_construction", "params": {"building_entity_id": building_entity_id}}


static func build_cancel_production(building_entity_id: int, index: int = -1) -> Dictionary:
	var params: Dictionary = {"building_entity_id": building_entity_id}
	if index >= 0:
		params["index"] = index
	return {"action": &"cancel_production", "params": params}


static func build_cancel_research(tech_id: StringName) -> Dictionary:
	return {"action": &"cancel_research", "params": {"tech_id": tech_id}}


static func build_cancel_upgrade(building_entity_id: int) -> Dictionary:
	return {"action": &"cancel_upgrade", "params": {"building_entity_id": building_entity_id}}


static func build_repair(worker_ids: Array, building_entity_id: int) -> Dictionary:
	return {"action": &"repair", "params": {
		"worker_ids": _ids(worker_ids), "building_entity_id": building_entity_id,
	}}


static func build_demolish(worker_ids: Array, building_entity_id: int) -> Dictionary:
	return {"action": &"demolish", "params": {
		"worker_ids": _ids(worker_ids), "building_entity_id": building_entity_id,
	}}


static func build_plant_sapling(worker_ids: Array, position: Vector3) -> Dictionary:
	return {"action": &"plant_sapling", "params": {"worker_ids": _ids(worker_ids), "position": position}}


static func build_specialize_worker(worker_entity_id: int, specialization_id: StringName) -> Dictionary:
	return {"action": &"specialize_worker", "params": {
		"worker_entity_id": worker_entity_id, "specialization_id": specialization_id,
	}}


static func build_drill_worker(worker_entity_id: int, building_entity_id: int, unit_id: StringName) -> Dictionary:
	return {"action": &"drill_worker", "params": {
		"worker_entity_id": worker_entity_id, "building_entity_id": building_entity_id, "unit_id": unit_id,
	}}


static func build_set_rally(building_ids: Array, position: Vector3) -> Dictionary:
	return {"action": &"set_rally", "params": {"building_ids": _ids(building_ids), "position": position}}


static func build_clear_rally(building_ids: Array) -> Dictionary:
	return {"action": &"clear_rally", "params": {"building_ids": _ids(building_ids)}}


static func build_assign_build(worker_ids: Array, building_entity_id: int) -> Dictionary:
	return {"action": &"assign_build", "params": {
		"worker_ids": _ids(worker_ids), "building_entity_id": building_entity_id,
	}}


static func build_work_field(worker_ids: Array, building_entity_id: int) -> Dictionary:
	return {"action": &"work_field", "params": {
		"worker_ids": _ids(worker_ids), "building_entity_id": building_entity_id,
	}}


static func build_move_livestock(sheep_ids: Array, destination: Vector3) -> Dictionary:
	return {"action": &"move_livestock", "params": {"sheep_ids": _ids(sheep_ids), "destination": destination}}


static func build_stop_livestock(sheep_ids: Array) -> Dictionary:
	return {"action": &"stop_livestock", "params": {"sheep_ids": _ids(sheep_ids)}}


static func build_carry_sheep(worker_ids: Array, sheep_entity_id: int) -> Dictionary:
	return {"action": &"carry_sheep", "params": {
		"worker_ids": _ids(worker_ids), "sheep_entity_id": sheep_entity_id,
	}}


static func build_embark(ship_entity_id: int, unit_entity_id: int) -> Dictionary:
	return {"action": &"embark", "params": {"ship_entity_id": ship_entity_id, "unit_entity_id": unit_entity_id}}


static func build_land(ship_entity_id: int, target_position: Vector3) -> Dictionary:
	return {"action": &"land", "params": {"ship_entity_id": ship_entity_id, "target_position": target_position}}


static func build_convert(priest_entity_id: int, target_entity_id: int) -> Dictionary:
	return {"action": &"convert", "params": {
		"priest_entity_id": priest_entity_id, "target_entity_id": target_entity_id,
	}}


static func build_hero_move(hero_entity_id: int, move_direction: Vector3, delta: float, sprint: bool = false) -> Dictionary:
	return {"action": &"hero_move", "params": {
		"hero_entity_id": hero_entity_id, "move_direction": move_direction, "delta": delta, "sprint": sprint,
	}}


static func build_hero_attack(hero_entity_id: int, target_entity_id: int) -> Dictionary:
	return {"action": &"hero_attack", "params": {
		"hero_entity_id": hero_entity_id, "target_entity_id": target_entity_id,
	}}


static func build_hero_ranged_attack(hero_entity_id: int, aim_direction: Vector3, aim_distance: float = -1.0) -> Dictionary:
	var params: Dictionary = {"hero_entity_id": hero_entity_id, "aim_direction": aim_direction}
	if aim_distance >= 0.0:
		params["aim_distance"] = aim_distance
	return {"action": &"hero_ranged_attack", "params": params}


static func build_hero_skill(ability_id: StringName, target_position: Vector3 = Vector3.ZERO, aim_direction: Vector3 = Vector3.ZERO) -> Dictionary:
	var params: Dictionary = {"ability_id": ability_id}
	if target_position != Vector3.ZERO:
		params["target_position"] = target_position
	if aim_direction != Vector3.ZERO:
		params["aim_direction"] = aim_direction
	return {"action": &"hero_skill", "params": params}


static func build_recall_hero() -> Dictionary:
	return {"action": &"recall_hero", "params": {}}


static func build_hero_toggle_mount(hero_entity_id: int = 0) -> Dictionary:
	var params: Dictionary = {}
	if hero_entity_id > 0:
		params["hero_entity_id"] = hero_entity_id
	return {"action": &"hero_toggle_mount", "params": params}


static func build_garrison_alarm(building_ids: Array = [], force: int = -1) -> Dictionary:
	return {"action": &"garrison_alarm", "params": {
		"building_ids": _ids(building_ids), "force": force,
	}}


# --- Contextual right-click ----------------------------------------------------

## Maps a right-click target onto the best matching command intent.
## [param selected_ids] are selected mirrored entity ids; [param selected_livestock]
## are selected livestock resource ids (sheep). Returns `{action, params, label}`
## or `{}` when nothing applies.
static func context_right_click(
	mirror: NetworkMatchMirror, selected_ids: Array, selected_livestock: Array, target: Dictionary,
	queued: bool = false
) -> Dictionary:
	var units: Array = []
	var workers: Array = []
	var buildings: Array = []
	var ships: Array = []
	var priests: Array = []
	for raw_id: Variant in selected_ids:
		var entity_id: int = int(raw_id)
		var entry: Dictionary = mirror.get_entity(entity_id)
		if entry.is_empty() or not mirror.is_own_owner(int(entry.get("owner", 0))):
			continue
		var kind: StringName = StringName(String(entry.get("kind", &"unit")))
		if kind == &"building":
			buildings.append(entity_id)
			continue
		units.append(entity_id)
		var def_id: StringName = StringName(String(entry.get("def_id", &"")))
		if def_id == &"unit.worker":
			workers.append(entity_id)
		var definition: Resource = NetworkMatchMirror.definition_for_entity(entry)
		if definition is UnitDefinition:
			var unit_def: UnitDefinition = definition as UnitDefinition
			if unit_def.movement_domain == &"naval":
				ships.append(entity_id)
			if unit_def.can_convert:
				priests.append(entity_id)
	var target_type: StringName = target.get("type", TARGET_NONE) as StringName
	if target_type == TARGET_ENTITY:
		var target_id: int = int(target.get("id", 0))
		if bool(target.get("is_demolishable", false)) and not workers.is_empty():
			return {
				"action": &"demolish",
				"params": {"worker_ids": workers, "building_entity_id": target_id},
				"label": "Dismantle",
			}
		if bool(target.get("is_enemy", false)):
			if not priests.is_empty() and StringName(String(target.get("kind", &"unit"))) == &"unit":
				return {
					"action": &"convert",
					"params": {"priest_entity_id": int(priests[0]), "target_entity_id": target_id},
					"label": "Convert",
				}
			if not units.is_empty():
				var attack_params: Dictionary = {"unit_ids": units, "target_entity_id": target_id}
				if queued:
					attack_params["queued"] = true
				return {"action": &"attack", "params": attack_params, "label": "Attack"}
			return {}
		if bool(target.get("is_allied", false)) and not workers.is_empty():
			if bool(target.get("under_construction", false)):
				return {
					"action": &"assign_build", "params": {"worker_ids": workers, "building_entity_id": target_id},
					"label": "Build",
				}
			if bool(target.get("is_field", false)):
				return {
					"action": &"work_field", "params": {"worker_ids": workers, "building_entity_id": target_id},
					"label": "Work field",
				}
			if bool(target.get("is_ship", false)) and not units.is_empty():
				return {
					"action": &"embark",
					"params": {"ship_entity_id": target_id, "unit_entity_id": int(units[0])},
					"label": "Embark",
				}
		return {}
	if target_type == TARGET_RESOURCE:
		var node_id: int = int(target.get("id", 0))
		var resource_kind: StringName = target.get("resource_kind", &"") as StringName
		if resource_kind == &"sheep" and not workers.is_empty():
			return {
				"action": &"carry_sheep", "params": {"worker_ids": workers, "sheep_entity_id": node_id},
				"label": "Carry sheep",
			}
		if not workers.is_empty():
			return {
				"action": &"gather", "params": {"worker_ids": workers, "node_entity_id": node_id},
				"label": "Gather",
			}
		if not units.is_empty():
			var destination: Vector3 = target.get("position", Vector3.ZERO) as Vector3
			var move_params: Dictionary = {"entity_ids": units, "destination": destination}
			if queued:
				move_params["queued"] = true
			return {"action": &"move", "params": move_params, "label": "Move"}
		return {}
	if target_type == TARGET_GROUND:
		var destination: Vector3 = target.get("position", Vector3.ZERO) as Vector3
		var sheep: Array = _ids(selected_livestock)
		if not sheep.is_empty():
			return {"action": &"move_livestock", "params": {"sheep_ids": sheep, "destination": destination}, "label": "Move livestock"}
		if not units.is_empty():
			var move_params: Dictionary = {"entity_ids": units, "destination": destination}
			if queued:
				move_params["queued"] = true
			return {"action": &"move", "params": move_params, "label": "Move"}
		if not buildings.is_empty():
			return {"action": &"set_rally", "params": {"building_ids": buildings, "position": destination}, "label": "Set rally"}
		if not ships.is_empty():
			return {"action": &"land", "params": {"ship_entity_id": int(ships[0]), "target_position": destination}, "label": "Land"}
	return {}


## Merges an intent with [param request_id] and runs the shared wire schema.
## Returns the normalized request dictionary or `{}` when invalid.
static func to_request(intent: Dictionary, request_id: int) -> Dictionary:
	if intent.is_empty():
		return {}
	var action: Variant = intent.get("action", null)
	if not (action is StringName or action is String):
		return {}
	var params: Variant = intent.get("params", {})
	if not (params is Dictionary):
		return {}
	var request: Dictionary = (params as Dictionary).duplicate(true)
	request["request_id"] = request_id
	request["action"] = StringName(String(action))
	return SkirmishCommandCodec.sanitize(request)


# --- Local placement advisory --------------------------------------------------

## Advisory wall/gate snap from mirrored wall/gate entries (never authoritative).
## Returns {snapped, position, yaw} using the shared WallLinePlanner helper so
## the network ghost sends the same aligned position/yaw the server will use.
static func wall_snap_advisory(
	mirror: NetworkMatchMirror, definition: BuildingDefinition, position: Vector3, yaw: float
) -> Dictionary:
	if definition == null:
		return {"snapped": false, "position": position, "yaw": yaw}
	var descriptors: Array = WallChainGhostPreview.collect_wall_descriptors_from_mirror(mirror)
	return WallChainGhostPreview.snap_wall_placement(definition, position, yaw, descriptors)

## Advisory-only placement check used for the ghost preview, mirroring the
## authoritative rotated footprint/bounds and terrain rules (including after
## wall/tower snap). The server remains final for cost, overlap and build-limit
## validation. Returns &"ok" or a reason id (&"out_of_bounds" / &"water" /
## &"mountain" / &"steep_slope" / &"too_far").
static func placement_advisory(
	map: TestValleyMap, definition: BuildingDefinition, position: Vector3,
	origin: Vector3 = Vector3.INF, yaw: float = 0.0
) -> StringName:
	if map == null or definition == null or not position.is_finite():
		return &"invalid"
	var bounds: Rect2 = map.get_playable_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return &"out_of_bounds"
	var footprint: Vector2 = definition.footprint
	if footprint.x <= 0.0 or footprint.y <= 0.0:
		return &"invalid"
	var effective_yaw: float = yaw if is_finite(yaw) else 0.0
	var obb: Dictionary = FootprintCollision.make_obb(
		Vector2(position.x, position.z), footprint, effective_yaw
	)
	var rect: Rect2 = FootprintCollision.obb_bounds(obb)
	if (
		rect.position.x < bounds.position.x - 0.001
		or rect.position.y < bounds.position.y - 0.001
		or rect.end.x > bounds.end.x + 0.001
		or rect.end.y > bounds.end.y + 0.001
	):
		return &"out_of_bounds"
	var map_definition: MapDefinition = map.get_definition()
	# Wooden bridges may be built on any water or land; ditches may sit on land
	# or shallow shoreline water (deep static water rejects like the server);
	# other dry buildings reject water under their whole rotated footprint.
	var is_ditch: bool = WallChainGhostPreview.is_ditch_definition(definition)
	if map_definition != null:
		if is_ditch:
			if not DitchRules.footprint_has_land(
				map_definition, position, definition.footprint, effective_yaw
			):
				return &"water"
			var half: Vector2 = definition.footprint * 0.5
			var dc: float = cos(effective_yaw)
			var ds: float = sin(effective_yaw)
			for local_x: float in [-half.x, 0.0, half.x]:
				for local_z: float in [-half.y, 0.0, half.y]:
					var sx: float = position.x + local_x * dc + local_z * ds
					var sz: float = position.z - local_x * ds + local_z * dc
					if TerrainShape.is_water(map_definition, sx, sz, 0.0):
						continue
					if TerrainShape.is_terrain_blocked(
						map_definition, sx, sz, -SkirmishWorld.MOUNTAIN_BUILDING_CLEARANCE
					):
						return &"mountain"
					if TerrainShape.get_slope_degrees(map_definition, sx, sz) > SkirmishWorld.MAX_BUILDING_SLOPE_DEGREES:
						return &"steep_slope"
		elif not definition.requires_water and not definition.is_bridge:
			if definition.blocks_movement:
				if TerrainShape.is_water(
					map_definition, position.x, position.z, SkirmishWorld.WALL_CENTER_WATER_INSET
				):
					return &"water"
				if TerrainShape.is_terrain_blocked(
					map_definition, position.x, position.z,
					-SkirmishWorld.WALL_CENTER_MOUNTAIN_INSET
				):
					return &"mountain"
			else:
				var terrain_reason: StringName = _dry_footprint_terrain_reason(
					map_definition, position, footprint, effective_yaw
				)
				if terrain_reason != &"":
					return terrain_reason
	if origin != Vector3.INF and origin.is_finite():
		var max_distance: float = 26.0 if (definition.blocks_movement or is_ditch) else 18.0
		if Vector2(position.x - origin.x, position.z - origin.z).length() > max_distance:
			return &"too_far"
	return &"ok"


## Rotated 9-sample dry-building terrain check mirroring the server placement
## validation (water, mountain core, steep slope). Returns &"" when valid.
static func _dry_footprint_terrain_reason(
	map_definition: MapDefinition, position: Vector3, footprint: Vector2, yaw: float
) -> StringName:
	var has_water: bool = map_definition.has_water()
	var has_features: bool = map_definition.has_terrain_features()
	if not has_water and not has_features:
		return &""
	var half: Vector2 = footprint * 0.5
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	for local_x: float in [-half.x, 0.0, half.x]:
		for local_z: float in [-half.y, 0.0, half.y]:
			var wx: float = position.x + local_x * c + local_z * s
			var wz: float = position.z - local_x * s + local_z * c
			if has_water and TerrainShape.is_water(map_definition, wx, wz, -0.3):
				return &"water"
			if has_features:
				if TerrainShape.is_terrain_blocked(
					map_definition, wx, wz, -SkirmishWorld.MOUNTAIN_BUILDING_CLEARANCE
				):
					return &"mountain"
				if TerrainShape.get_slope_degrees(map_definition, wx, wz) > SkirmishWorld.MAX_BUILDING_SLOPE_DEGREES:
					return &"steep_slope"
	return &""


## Clamps an arbitrary world point into the playable map rect (ground picking
## fallback when the cursor leaves the terrain collider).
static func clamp_to_bounds(bounds: Rect2, position: Vector3) -> Vector3:
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return position
	return Vector3(
		clampf(position.x, bounds.position.x, bounds.end.x),
		position.y,
		clampf(position.z, bounds.position.y, bounds.end.y)
	)


static func _ids(raw: Array) -> Array[int]:
	var out: Array[int] = []
	for item: Variant in raw:
		if typeof(item) != TYPE_INT and typeof(item) != TYPE_FLOAT:
			continue
		var value: int = int(item)
		if value <= 0 or out.has(value):
			continue
		out.append(value)
		if out.size() >= MAX_IDS:
			break
	return out
