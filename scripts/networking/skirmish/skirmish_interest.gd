class_name SkirmishInterest
extends RefCounted
## Per-viewer interest management and fog-respecting state extraction for
## skirmish rooms. Pure static helpers on top of public SkirmishWorld queries.
##
## Inclusion matrix:
## - active players (economy/age/score/eliminated): always global;
## - territory capture sites: always global (when territory is enabled);
## - own + allied units/buildings: always included;
## - enemy units/buildings: included only when the world's fog/vision reports
##   the entity visible to this viewer (fog on) or it lies inside the viewer's
##   interest radius (fog off);
## - resource nodes: included only when the viewer has explored/visible the
##   position (fog on) or always (fog off); nearby nodes are streamed first.

const INTEREST_RADIUS: float = 55.0
const INTEREST_RADIUS_SQ: float = INTEREST_RADIUS * INTEREST_RADIUS


## Canonical viewer state: {players: {pid: entry}, entities: {eid: entry},
## sites: {site_id: entry}}. Entries match the legacy snapshot client shape.
static func build_state(
	world: SkirmishWorld, roster: MatchRoster, viewer_slot: int, shared: Dictionary = {}
) -> Dictionary:
	if world == null or roster == null:
		return {"players": {}, "entities": {}, "sites": {}}
	if not shared.is_empty():
		return _build_state_shared(world, roster, viewer_slot, shared)
	var players: Dictionary = {}
	var effective_players: Array[int] = []
	for player_id: int in roster.get_active_player_ids():
		var wallet: Dictionary = world.get_player_resources(player_id)
		var team_id: int = roster.get_team_id(player_id)
		var score: int = int(round(world.get_team_score(team_id)))
		var population: Dictionary = world.get_population(player_id)
		var advancing: bool = world.is_advancing_age(player_id)
		var research_id: StringName = world.get_active_research(player_id)
		var researching: bool = String(research_id) != ""
		var player_entry: Dictionary = {
			"wood": int(wallet.get("wood", 0)), "stone": int(wallet.get("stone", 0)),
			"gold": int(wallet.get("gold", 0)), "food": int(wallet.get("food", 0)),
			"age": world.get_current_age(player_id), "score": score,
			"eliminated": world.is_player_eliminated(player_id),
			"pop_used": int(population.get("used", 0)),
			"pop_cap": int(population.get("cap", 0)),
			"age_advancing": advancing,
			"age_progress": world.get_age_advance_progress(player_id) if advancing else 0.0,
			"age_remaining": world.get_age_advance_remaining(player_id) if advancing else 0.0,
			"research_id": research_id,
			"research_progress": world.get_research_progress(player_id) if researching else 0.0,
			"research_remaining": world.get_research_remaining(player_id) if researching else 0.0,
		}
		if world.has_method("get_hero_progression"):
			var progression_raw: Variant = world.call("get_hero_progression", player_id)
			if progression_raw is Dictionary and not (progression_raw as Dictionary).is_empty():
				var progression: Dictionary = progression_raw as Dictionary
				player_entry["hero_level"] = maxi(int(progression.get("level", 0)), 0)
				player_entry["hero_xp"] = maxi(int(progression.get("xp", 0)), 0)
				player_entry["hero_relic_id"] = StringName(str(progression.get("relic_id", &"")))
		players[player_id] = player_entry
		effective_players.append(player_id)
	var entities: Dictionary = {}
	var viewer_team: int = roster.get_team_id(viewer_slot) if viewer_slot > 0 else 0
	var fog_enabled: bool = world.is_fog_enabled()
	var anchor_positions: Array[Vector3] = []
	var owner_snapshot: Dictionary = world.get_alive_entities_by_owner()
	var units_by_owner: Dictionary = owner_snapshot.get("units", {}) as Dictionary
	var buildings_by_owner: Dictionary = owner_snapshot.get("buildings", {}) as Dictionary
	# Viewer-owned and allied alive entities are the interest anchors and are
	# always replicated; enemy relevance is resolved before insertion.
	for player_id: int in effective_players:
		var allied: bool = player_id == viewer_slot or (
			viewer_slot > 0 and viewer_team > 0 and roster.get_team_id(player_id) == viewer_team
		)
		var player_units: Array = units_by_owner.get(player_id, []) as Array
		for raw_unit: Variant in player_units:
			var unit: SkirmishUnitEntity = raw_unit as SkirmishUnitEntity
			if unit == null or not is_instance_valid(unit) or not unit.is_alive() or unit.definition == null:
				continue
			if not _unit_relevant(world, roster, viewer_slot, viewer_team, allied, unit):
				continue
			var position: Vector3 = unit.global_position
			if allied:
				anchor_positions.append(position)
			var task: StringName = unit.get_task()
			if String(task).is_empty():
				task = &"idle"
			entities[unit.entity_id] = {
				"id": unit.entity_id, "kind": &"unit", "owner": player_id,
				"def_id": unit.definition.unit_id,
				"x": SkirmishWire.quantize_position(position.x),
				"y": SkirmishWire.quantize_position(position.y),
				"z": SkirmishWire.quantize_position(position.z),
				"health": _clamp_health(unit.get_health(), unit.get_max_health()),
				"max_health": _clamp_health(unit.get_max_health(), unit.get_max_health()),
				"state": task, "construction": 1.0,
				"yaw": unit.global_rotation.y,
				"mounted": world.is_hero_unit(unit) and world.is_hero_mounted(player_id),
			}
		var player_buildings: Array = buildings_by_owner.get(player_id, []) as Array
		for raw_building: Variant in player_buildings:
			var building: BuildingEntity = raw_building as BuildingEntity
			if building == null or not is_instance_valid(building) or not building.is_alive() or building.definition == null:
				continue
			if not _unit_relevant(world, roster, viewer_slot, viewer_team, allied, building):
				continue
			var position: Vector3 = building.global_position
			if allied:
				anchor_positions.append(position)
			var complete: bool = building.is_constructed()
			var queue_count: int = 0
			var queue_unit: StringName = &""
			var queue_progress: float = 0.0
			var queue_entries: Array[Dictionary] = world.get_production_queue_entries(building.entity_id)
			if not queue_entries.is_empty():
				var first_unit: StringName = queue_entries[0].get("unit_id", &"") as StringName
				if String(first_unit) != "":
					queue_count = queue_entries.size()
					queue_unit = first_unit
					queue_progress = world.get_production_progress(building.entity_id)
			entities[building.entity_id] = {
				"id": building.entity_id, "kind": &"building", "owner": player_id,
				"def_id": building.definition.building_id,
				"x": SkirmishWire.quantize_position(position.x),
				"y": SkirmishWire.quantize_position(position.y),
				"z": SkirmishWire.quantize_position(position.z),
				"health": _clamp_health(building.get_health(), building.get_max_health()),
				"max_health": _clamp_health(building.get_max_health(), building.get_max_health()),
				"state": &"complete" if complete else &"construction",
				"construction": 1.0 if complete else building.get_construction_progress(),
				"yaw": building.get_yaw(),
				"queue_count": queue_count, "queue_unit_id": queue_unit,
				"queue_progress": queue_progress,
			}
	# Fog-off interest cull is applied inside _unit_relevant via anchors; when
	# the viewer has no own/allied entities (spectator/eliminated) all enemies
	# pass the distance gate.
	_collect_candidates(world, roster, viewer_slot, viewer_team, fog_enabled, anchor_positions, entities)
	var sites: Dictionary = {}
	if world.is_territory_enabled():
		for site: Dictionary in world.get_capture_sites():
			var site_id: StringName = StringName(str(site.get("site_id", &"")))
			if String(site_id).is_empty():
				continue
			var site_pos: Vector3 = site.get("position", Vector3.ZERO) as Vector3
			sites[site_id] = {
				"site_id": site_id,
				"x": SkirmishWire.quantize_position(site_pos.x),
				"z": SkirmishWire.quantize_position(site_pos.z),
				"owner_team": int(site.get("owner_team", 0)),
				"capturing_team": int(site.get("capturing_team", 0)),
				"progress": float(site.get("progress", 0.0)),
				"contested": bool(site.get("contested", false)),
			}
	return {"players": players, "entities": entities, "sites": sites}


## True when [param entity] is replicated to [param viewer_slot].
static func _unit_relevant(
	world: SkirmishWorld, roster: MatchRoster, viewer_slot: int, viewer_team: int,
	allied: bool, entity: Node3D
) -> bool:
	if allied or viewer_slot <= 0:
		return allied or viewer_slot <= 0
	if world.is_fog_enabled():
		return world.is_entity_visible_to(viewer_slot, entity)
	return true


## Second pass for fog-off culling: enemy entities beyond INTEREST_RADIUS from
## every own/allied entity are removed from the state.
static func _collect_candidates(
	world: SkirmishWorld, roster: MatchRoster, viewer_slot: int, viewer_team: int,
	fog_enabled: bool, anchors: Array[Vector3], entities: Dictionary
) -> void:
	if fog_enabled or anchors.is_empty() or viewer_slot <= 0:
		return
	for raw_id: Variant in entities.keys():
		var eid: int = int(raw_id)
		var entry: Dictionary = entities[raw_id] as Dictionary
		var owner_id: int = int(entry["owner"])
		var allied: bool = owner_id == viewer_slot or (
			viewer_team > 0 and roster.get_team_id(owner_id) == viewer_team
		)
		if allied:
			continue
		if not _within_interest(entry, anchors):
			entities.erase(eid)


static func _within_interest(entry: Dictionary, anchors: Array[Vector3]) -> bool:
	var ex: float = float(entry["x"])
	var ez: float = float(entry["z"])
	for anchor: Vector3 in anchors:
		var dx: float = ex - anchor.x
		var dz: float = ez - anchor.z
		if dx * dx + dz * dz <= INTEREST_RADIUS_SQ:
			return true
	return false


static func _clamp_health(value: float, max_value: float) -> float:
	var safe_max: float = maxf(max_value, 0.01) if is_finite(max_value) else 0.01
	if not is_finite(value):
		return 0.0
	return clampf(value, 0.0, safe_max)


## Resource nodes this viewer is allowed to know about, sorted by id. Each
## record: {id, kind, x, y, z, remaining, owner, carried}.
static func collect_resource_records(
	world: SkirmishWorld, viewer_slot: int, shared: Dictionary = {}
) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if world == null:
		return result
	if not shared.is_empty():
		var records: Array = shared["resources"] as Array
		var positions: PackedVector3Array = shared["resource_positions"] as PackedVector3Array
		var shared_fog: bool = world.is_fog_enabled()
		if shared_fog and viewer_slot > 0:
			for index: int in range(records.size()):
				if world.is_position_explored_to(viewer_slot, positions[index]):
					result.append(records[index] as Dictionary)
		else:
			for record: Variant in records:
				result.append(record as Dictionary)
		return result
	var fog_enabled: bool = world.is_fog_enabled()
	var ordered: bool = true
	var last_id: int = -1
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node == null or not is_instance_valid(node) or not node.is_alive() or node.is_carried():
			continue
		var position: Vector3 = node.global_position
		if fog_enabled and viewer_slot > 0:
			# FogGrid explored state includes currently VISIBLE cells, so the
			# separate visible check was redundant; one grid lookup per node.
			if not world.is_position_explored_to(viewer_slot, position):
				continue
		if node.entity_id < last_id:
			ordered = false
		last_id = node.entity_id
		result.append({
			"id": node.entity_id, "kind": node.resource_kind,
			"x": SkirmishWire.quantize_position(position.x),
			"y": SkirmishWire.quantize_position(position.y),
			"z": SkirmishWire.quantize_position(position.z),
			"remaining": clampi(node.get_remaining(), 0, SkirmishWire.MAX_REMAINING),
			"owner": clampi(node.get_owner_player_id(), 0, 8),
			"carried": node.is_carried(),
		})
	if not ordered:
		result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["id"]) < int(b["id"])
		)
	return result


## Builds a legacy strict snapshot dictionary (kind "skirmish") for
## resume/final delivery from one viewer state.
static func state_to_legacy(
	seq: int, tick: int, elapsed: float, state: Dictionary,
	winner_player: int, winner_team: int
) -> Dictionary:
	var players: Dictionary = {}
	for raw_id: Variant in (state.get("players", {}) as Dictionary).keys():
		var entry: Dictionary = (state["players"] as Dictionary)[raw_id] as Dictionary
		players[int(raw_id)] = SkirmishSnapshot.make_player_entry(
			int(entry.get("wood", 0)), int(entry.get("stone", 0)),
			int(entry.get("gold", 0)), int(entry.get("food", 0)),
			entry.get("age", &"") as StringName, int(entry.get("score", 0)),
			bool(entry.get("eliminated", false))
		)
	var entities: Array = []
	for raw_id: Variant in (state.get("entities", {}) as Dictionary).keys():
		var entry: Dictionary = (state["entities"] as Dictionary)[raw_id] as Dictionary
		entities.append(SkirmishSnapshot.make_entity_entry(
			int(entry.get("id", 0)), entry.get("kind", &"unit") as StringName,
			int(entry.get("owner", 0)), entry.get("def_id", &"") as StringName,
			Vector3(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0))),
			float(entry.get("health", 0.0)), float(entry.get("max_health", 0.0)),
			entry.get("state", &"idle") as StringName, float(entry.get("construction", 1.0))
		))
	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["id"]) < int(b["id"])
	)
	return SkirmishSnapshot.build(seq, tick, elapsed, players, entities, winner_player, winner_team)


## Builds per-frame viewer-independent extraction data once for
## SkirmishViewSync.build_frames: global players/sites, alive entity entries
## with entity references, and static resource records/positions.
static func build_shared_context(world: SkirmishWorld, roster: MatchRoster) -> Dictionary:
	if world == null or roster == null:
		return {}
	var players: Dictionary = {}
	for player_id: int in roster.get_active_player_ids():
		players[player_id] = _build_player_entry(world, roster, player_id)
	var sites: Dictionary = _build_sites(world)
	var entity_records: Array[Dictionary] = []
	var owner_snapshot: Dictionary = world.get_alive_entities_by_owner()
	var units_by_owner: Dictionary = owner_snapshot.get("units", {}) as Dictionary
	var buildings_by_owner: Dictionary = owner_snapshot.get("buildings", {}) as Dictionary
	for player_id: int in roster.get_active_player_ids():
		var player_units: Array = units_by_owner.get(player_id, []) as Array
		for raw_unit: Variant in player_units:
			var unit: SkirmishUnitEntity = raw_unit as SkirmishUnitEntity
			if unit == null or not is_instance_valid(unit) or not unit.is_alive() or unit.definition == null:
				continue
			entity_records.append(_build_unit_record(world, player_id, unit))
		var player_buildings: Array = buildings_by_owner.get(player_id, []) as Array
		for raw_building: Variant in player_buildings:
			var building: BuildingEntity = raw_building as BuildingEntity
			if building == null or not is_instance_valid(building) or not building.is_alive() or building.definition == null:
				continue
			entity_records.append(_build_building_record(world, player_id, building))
	var resource_records: Array[Dictionary] = []
	var resource_positions: PackedVector3Array = PackedVector3Array()
	var ordered: bool = true
	var last_id: int = -1
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node == null or not is_instance_valid(node) or not node.is_alive() or node.is_carried():
			continue
		var position: Vector3 = node.global_position
		if node.entity_id < last_id:
			ordered = false
		last_id = node.entity_id
		resource_records.append({
			"id": node.entity_id, "kind": node.resource_kind,
			"x": SkirmishWire.quantize_position(position.x),
			"y": SkirmishWire.quantize_position(position.y),
			"z": SkirmishWire.quantize_position(position.z),
			"remaining": clampi(node.get_remaining(), 0, SkirmishWire.MAX_REMAINING),
			"owner": clampi(node.get_owner_player_id(), 0, 8),
			"carried": node.is_carried(),
		})
		resource_positions.append(position)
	if not ordered:
		_sort_resource_records(resource_records, resource_positions)
	return {
		"players": players, "sites": sites, "entities": entity_records,
		"resources": resource_records, "resource_positions": resource_positions,
	}


static func _build_player_entry(world: SkirmishWorld, roster: MatchRoster, player_id: int) -> Dictionary:
	var wallet: Dictionary = world.get_player_resources(player_id)
	var team_id: int = roster.get_team_id(player_id)
	var score: int = int(round(world.get_team_score(team_id)))
	var population: Dictionary = world.get_population(player_id)
	var advancing: bool = world.is_advancing_age(player_id)
	var research_id: StringName = world.get_active_research(player_id)
	var researching: bool = String(research_id) != ""
	var player_entry: Dictionary = {
		"wood": int(wallet.get("wood", 0)), "stone": int(wallet.get("stone", 0)),
		"gold": int(wallet.get("gold", 0)), "food": int(wallet.get("food", 0)),
		"age": world.get_current_age(player_id), "score": score,
		"eliminated": world.is_player_eliminated(player_id),
		"pop_used": int(population.get("used", 0)),
		"pop_cap": int(population.get("cap", 0)),
		"age_advancing": advancing,
		"age_progress": world.get_age_advance_progress(player_id) if advancing else 0.0,
		"age_remaining": world.get_age_advance_remaining(player_id) if advancing else 0.0,
		"research_id": research_id,
		"research_progress": world.get_research_progress(player_id) if researching else 0.0,
		"research_remaining": world.get_research_remaining(player_id) if researching else 0.0,
	}
	if world.has_method("get_hero_progression"):
		var progression_raw: Variant = world.call("get_hero_progression", player_id)
		if progression_raw is Dictionary and not (progression_raw as Dictionary).is_empty():
			var progression: Dictionary = progression_raw as Dictionary
			player_entry["hero_level"] = maxi(int(progression.get("level", 0)), 0)
			player_entry["hero_xp"] = maxi(int(progression.get("xp", 0)), 0)
			player_entry["hero_relic_id"] = StringName(str(progression.get("relic_id", &"")))
	return player_entry


static func _build_sites(world: SkirmishWorld) -> Dictionary:
	var sites: Dictionary = {}
	if not world.is_territory_enabled():
		return sites
	for site: Dictionary in world.get_capture_sites():
		var site_id: StringName = StringName(str(site.get("site_id", &"")))
		if String(site_id).is_empty():
			continue
		var site_pos: Vector3 = site.get("position", Vector3.ZERO) as Vector3
		sites[site_id] = {
			"site_id": site_id,
			"x": SkirmishWire.quantize_position(site_pos.x),
			"z": SkirmishWire.quantize_position(site_pos.z),
			"owner_team": int(site.get("owner_team", 0)),
			"capturing_team": int(site.get("capturing_team", 0)),
			"progress": float(site.get("progress", 0.0)),
			"contested": bool(site.get("contested", false)),
		}
	return sites


static func _sort_resource_records(
	records: Array[Dictionary], positions: PackedVector3Array
) -> void:
	# Stable insertion sort keeps id order identical to the legacy per-viewer
	# sort while moving the parallel positions array in lockstep.
	for i: int in range(1, records.size()):
		var rec: Dictionary = records[i]
		var pos: Vector3 = positions[i]
		var j: int = i - 1
		var rid: int = int(rec["id"])
		while j >= 0 and int(records[j]["id"]) > rid:
			records[j + 1] = records[j]
			positions[j + 1] = positions[j]
			j -= 1
		records[j + 1] = rec
		positions[j + 1] = pos


static func _build_unit_record(
	world: SkirmishWorld, player_id: int, unit: SkirmishUnitEntity
) -> Dictionary:
	var position: Vector3 = unit.global_position
	var task: StringName = unit.get_task()
	if String(task).is_empty():
		task = &"idle"
	return {
		"id": unit.entity_id, "owner": player_id, "kind": &"unit",
		"entity": unit, "pos": position,
		"entry": {
			"id": unit.entity_id, "kind": &"unit", "owner": player_id,
			"def_id": unit.definition.unit_id,
			"x": SkirmishWire.quantize_position(position.x),
			"y": SkirmishWire.quantize_position(position.y),
			"z": SkirmishWire.quantize_position(position.z),
			"health": _clamp_health(unit.get_health(), unit.get_max_health()),
			"max_health": _clamp_health(unit.get_max_health(), unit.get_max_health()),
			"state": task, "construction": 1.0,
			"yaw": unit.global_rotation.y,
			"mounted": world.is_hero_unit(unit) and world.is_hero_mounted(player_id),
		},
	}


static func _build_building_record(
	world: SkirmishWorld, player_id: int, building: BuildingEntity
) -> Dictionary:
	var position: Vector3 = building.global_position
	var complete: bool = building.is_constructed()
	var queue_count: int = 0
	var queue_unit: StringName = &""
	var queue_progress: float = 0.0
	var queue_entries: Array[Dictionary] = world.get_production_queue_entries(building.entity_id)
	if not queue_entries.is_empty():
		var first_unit: StringName = queue_entries[0].get("unit_id", &"") as StringName
		if String(first_unit) != "":
			queue_count = queue_entries.size()
			queue_unit = first_unit
			queue_progress = world.get_production_progress(building.entity_id)
	return {
		"id": building.entity_id, "owner": player_id, "kind": &"building",
		"entity": building, "pos": position,
		"entry": {
			"id": building.entity_id, "kind": &"building", "owner": player_id,
			"def_id": building.definition.building_id,
			"x": SkirmishWire.quantize_position(position.x),
			"y": SkirmishWire.quantize_position(position.y),
			"z": SkirmishWire.quantize_position(position.z),
			"health": _clamp_health(building.get_health(), building.get_max_health()),
			"max_health": _clamp_health(building.get_max_health(), building.get_max_health()),
			"state": &"complete" if complete else &"construction",
			"construction": 1.0 if complete else building.get_construction_progress(),
			"yaw": building.get_yaw(),
			"queue_count": queue_count, "queue_unit_id": queue_unit,
			"queue_progress": queue_progress,
		},
	}


static func _build_state_shared(
	world: SkirmishWorld, roster: MatchRoster, viewer_slot: int, shared: Dictionary
) -> Dictionary:
	var entities: Dictionary = {}
	var viewer_team: int = roster.get_team_id(viewer_slot) if viewer_slot > 0 else 0
	var fog_enabled: bool = world.is_fog_enabled()
	var anchor_positions: Array[Vector3] = []
	for record: Dictionary in shared["entities"] as Array:
		var owner_id: int = int(record["owner"])
		var allied: bool = owner_id == viewer_slot or (
			viewer_slot > 0 and viewer_team > 0 and roster.get_team_id(owner_id) == viewer_team
		)
		var include: bool = false
		if allied or viewer_slot <= 0:
			include = true
		elif fog_enabled:
			include = world.is_entity_visible_to(viewer_slot, record["entity"] as Node3D)
		else:
			include = true
		if not include:
			continue
		if allied:
			anchor_positions.append(record["pos"] as Vector3)
		entities[int(record["id"])] = record["entry"]
	_collect_candidates(world, roster, viewer_slot, viewer_team, fog_enabled, anchor_positions, entities)
	return {
		"players": (shared["players"] as Dictionary).duplicate(),
		"entities": entities,
		"sites": (shared["sites"] as Dictionary).duplicate(),
	}
