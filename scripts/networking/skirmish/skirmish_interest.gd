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
	var shared_ctx: Dictionary = shared if not shared.is_empty() else build_shared_context(world, roster)
	return _build_state_shared(world, roster, viewer_slot, shared_ctx)


## Second pass for fog-off culling: enemy entities beyond INTEREST_RADIUS from
## every own/allied entity are removed from the state.
static func _collect_candidates(
	world: SkirmishWorld, roster: MatchRoster, viewer_slot: int, viewer_team: int,
	fog_enabled: bool, anchors: Array[Vector3], entities: Dictionary,
	team_by_player: Dictionary = {}
) -> void:
	if fog_enabled or anchors.is_empty() or viewer_slot <= 0:
		return
	for raw_id: Variant in entities.keys():
		var eid: int = int(raw_id)
		var entry: Dictionary = entities[raw_id] as Dictionary
		var owner_id: int = int(entry["owner"])
		var owner_team: int = int(team_by_player.get(owner_id, -1))
		if owner_team < 0:
			owner_team = roster.get_team_id(owner_id)
		var allied: bool = owner_id == viewer_slot or (
			viewer_team > 0 and owner_team == viewer_team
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


## Active neutral relic pickups this viewer may know about (fog/explored
## filtered), sorted by entity id. Each record:
## {entity_id, relic_id, x, y, z, dropped, dropped_by_player_id}.
static func collect_relic_records(
	world: SkirmishWorld, viewer_slot: int, shared: Dictionary = {}
) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if world == null:
		return result
	var records: Array = []
	var positions: PackedVector3Array = PackedVector3Array()
	if not shared.is_empty() and shared.has("relics"):
		records = shared["relics"] as Array
		positions = shared["relic_positions"] as PackedVector3Array
	else:
		if not world.has_method("get_relic_pickups"):
			return result
		var raw_pickups: Variant = world.call("get_relic_pickups")
		if not (raw_pickups is Array):
			return result
		var built: Array[Dictionary] = []
		for raw_pickup: Variant in raw_pickups as Array:
			if not (raw_pickup is Dictionary):
				continue
			var pickup: Dictionary = raw_pickup as Dictionary
			var position: Vector3 = _pickup_position(pickup)
			if not position.is_finite():
				continue
			var entity_id: int = int(pickup.get("entity_id", 0))
			var relic_id: StringName = StringName(String(pickup.get("relic_id", &"")))
			if entity_id <= 0 or relic_id == &"":
				continue
			built.append({
				"record": _relic_record(pickup, entity_id, relic_id, position), "position": position,
			})
		built.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int((a["record"] as Dictionary)["entity_id"]) < int((b["record"] as Dictionary)["entity_id"])
		)
		for entry: Dictionary in built:
			records.append(entry["record"])
			positions.append(entry["position"] as Vector3)
	var fog_enabled: bool = world.is_fog_enabled()
	for index: int in range(records.size()):
		if fog_enabled and viewer_slot > 0:
			if not world.is_position_explored_to(viewer_slot, positions[index]):
				continue
		# Records hold only primitive values; shallow copy keeps callers isolated.
		result.append((records[index] as Dictionary).duplicate())
	return result


static func _pickup_position(pickup: Dictionary) -> Vector3:
	var raw_pos: Variant = pickup.get("position", null)
	if raw_pos is Vector3:
		return raw_pos as Vector3
	var x_raw: Variant = pickup.get("x", 0.0)
	var z_raw: Variant = pickup.get("z", 0.0)
	if not (x_raw is int or x_raw is float) or not (z_raw is int or z_raw is float):
		return Vector3.INF
	return Vector3(float(x_raw), 0.0, float(z_raw))


static func _relic_record(
	pickup: Dictionary, entity_id: int, relic_id: StringName, position: Vector3
) -> Dictionary:
	return {
		"entity_id": entity_id,
		"relic_id": relic_id,
		"x": SkirmishWire.quantize_position(position.x),
		"y": SkirmishWire.quantize_position(position.y),
		"z": SkirmishWire.quantize_position(position.z),
		"dropped": bool(pickup.get("dropped", false)),
		"dropped_by_player_id": clampi(int(pickup.get("dropped_by_player_id", 0)), 0, 8)
		if bool(pickup.get("dropped", false)) else 0,
	}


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
			"remaining": clampi((int(ceilf(node.get_growth_remaining_seconds())) if node.is_sapling() else node.get_remaining()), 0, SkirmishWire.MAX_REMAINING),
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


## Refreshes [param info] (entity_id -> {owner, position}) from the alive entity
## records already extracted into [param shared] so the room simulation does
## not rescan every unit/building a second time per snapshot.
static func apply_shared_entity_info(shared: Dictionary, info: Dictionary) -> void:
	for record: Dictionary in shared.get("entities", []) as Array:
		var entity_id: int = int(record["id"])
		var owner_id: int = int(record["owner"])
		var position: Vector3 = record["pos"] as Vector3
		var entry: Dictionary = info.get(entity_id, {}) as Dictionary
		if entry.is_empty():
			info[entity_id] = {"owner": owner_id, "position": position}
		else:
			entry["owner"] = owner_id
			entry["position"] = position


## Builds per-frame viewer-independent extraction data once for
## SkirmishViewSync.build_frames: global players/sites, alive entity entries
## with entity references, and static resource records/positions.
static func build_shared_context(world: SkirmishWorld, roster: MatchRoster) -> Dictionary:
	if world == null or roster == null:
		return {}
	var active_ids: Array[int] = roster.get_active_player_ids()
	var tech_index: Dictionary = _technology_index(world)
	var players: Dictionary = {}
	for player_id: int in active_ids:
		players[player_id] = _build_player_entry(world, roster, player_id, tech_index)
	var sites: Dictionary = _build_sites(world)
	var entity_records: Array[Dictionary] = []
	var owner_snapshot: Dictionary = world.get_alive_entities_by_owner()
	var units_by_owner: Dictionary = owner_snapshot.get("units", {}) as Dictionary
	var buildings_by_owner: Dictionary = owner_snapshot.get("buildings", {}) as Dictionary
	var passive_cache: Dictionary = {}
	for player_id: int in active_ids:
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
			entity_records.append(_build_building_record(world, player_id, building, passive_cache))
	# Completed neutral bridges/ditches are public natural features: viewers
	# still subject them to fog/interest filtering in _build_state_shared.
	var neutral_buildings: Array = buildings_by_owner.get(0, []) as Array
	for raw_building: Variant in neutral_buildings:
		var neutral: BuildingEntity = raw_building as BuildingEntity
		if (
			neutral == null or not is_instance_valid(neutral) or not neutral.is_alive()
			or neutral.definition == null or not neutral.is_constructed()
			or not neutral.is_natural_feature()
			or not (neutral.definition.is_bridge or neutral.definition.is_ditch)
		):
			continue
		entity_records.append(_build_building_record(world, 0, neutral, passive_cache))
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
			"remaining": clampi((int(ceilf(node.get_growth_remaining_seconds())) if node.is_sapling() else node.get_remaining()), 0, SkirmishWire.MAX_REMAINING),
			"owner": clampi(node.get_owner_player_id(), 0, 8),
			"carried": node.is_carried(),
		})
		resource_positions.append(position)
	if not ordered:
		_sort_resource_records(resource_records, resource_positions)
	var relic_records: Array[Dictionary] = []
	var relic_positions: PackedVector3Array = PackedVector3Array()
	if world.has_method("get_relic_pickups"):
		var raw_pickups: Variant = world.call("get_relic_pickups")
		if raw_pickups is Array:
			var built_relics: Array[Dictionary] = []
			for raw_pickup: Variant in raw_pickups as Array:
				if not (raw_pickup is Dictionary):
					continue
				var pickup: Dictionary = raw_pickup as Dictionary
				var pickup_pos: Vector3 = _pickup_position(pickup)
				if not pickup_pos.is_finite():
					continue
				var pickup_entity_id: int = int(pickup.get("entity_id", 0))
				var pickup_relic_id: StringName = StringName(String(pickup.get("relic_id", &"")))
				if pickup_entity_id <= 0 or pickup_relic_id == &"":
					continue
				built_relics.append({
					"record": _relic_record(pickup, pickup_entity_id, pickup_relic_id, pickup_pos),
					"position": pickup_pos,
				})
			built_relics.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int((a["record"] as Dictionary)["entity_id"]) < int((b["record"] as Dictionary)["entity_id"])
			)
			for entry: Dictionary in built_relics:
				relic_records.append(entry["record"] as Dictionary)
				relic_positions.append(entry["position"] as Vector3)
	return {
		"players": players, "sites": sites, "entities": entity_records,
		"resources": resource_records, "resource_positions": resource_positions,
		"relics": relic_records, "relic_positions": relic_positions,
	}


static func _build_player_entry(
	world: SkirmishWorld, roster: MatchRoster, player_id: int, tech_index: Dictionary = {}
) -> Dictionary:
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
	player_entry["researched_mask"] = _researched_mask(world, player_id, tech_index)
	return player_entry


static func _technology_index(world: SkirmishWorld) -> Dictionary:
	var index_of: Dictionary = {}
	if not world.has_method("get_researched_technologies") or not world.has_method("get_technology_ids"):
		return index_of
	var ids: Array = world.get_technology_ids()
	for index: int in range(mini(ids.size(), 32)):
		index_of[StringName(str(ids[index]))] = index
	return index_of


static func _researched_mask(
	world: SkirmishWorld, player_id: int, tech_index: Dictionary = {}
) -> int:
	if not world.has_method("get_researched_technologies") or not world.has_method("get_technology_ids"):
		return 0
	var index_of: Dictionary = tech_index
	if index_of.is_empty():
		index_of = _technology_index(world)
	var mask: int = 0
	var researched: Variant = world.call("get_researched_technologies", player_id)
	if not (researched is Array):
		return 0
	for raw_id: Variant in researched as Array:
		var index: int = int(index_of.get(StringName(str(raw_id)), -1))
		if index >= 0 and index < 32:
			mask |= 1 << index
	return mask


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
	var entry: Dictionary = {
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
	var allied: Dictionary = {}
	if unit.definition.is_naval() and world.has_method("get_ship_transport_capacity"):
		var capacity: int = clampi(int(world.call("get_ship_transport_capacity", unit.entity_id)), 0, 255)
		var passengers: int = clampi(int(world.call("get_ship_passenger_count", unit.entity_id)), 0, capacity)
		if capacity > 0 or passengers > 0:
			allied["cargo_count"] = passengers
			allied["cargo_capacity"] = capacity
	var own: Dictionary = {}
	if world.has_method("get_order_queue"):
		var raw_queue: Variant = world.call("get_order_queue", unit.entity_id)
		if raw_queue is Array:
			var queue: Array[Dictionary] = []
			for raw_entry: Variant in raw_queue as Array:
				if queue.size() >= SkirmishWireDetails.MAX_ORDER_QUEUE:
					break
				if not (raw_entry is Dictionary):
					continue
				var order: Dictionary = SkirmishWireDetails.normalize_order_entry(raw_entry as Dictionary)
				if not order.is_empty():
					queue.append(order)
			if not queue.is_empty():
				own["order_queue"] = queue
	return {
		"id": unit.entity_id, "owner": player_id, "kind": &"unit",
		"entity": unit, "pos": position, "entry": entry,
		"allied_interior": allied, "own_interior": own,
	}


static func _build_building_record(
	world: SkirmishWorld, player_id: int, building: BuildingEntity, passive_cache: Dictionary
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
	var entry: Dictionary = {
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
		"queue_count": 0, "queue_unit_id": &"", "queue_progress": 0.0,
	}
	var allied: Dictionary = {
		"queue_count": queue_count, "queue_unit_id": queue_unit,
		"queue_progress": queue_progress,
	}
	if complete:
		if building.is_upgrading():
			var upgrade_target: StringName = building.get_upgrade_target_id()
			if upgrade_target != &"":
				allied["upgrading"] = true
				allied["upgrade_target_id"] = upgrade_target
				allied["upgrade_progress"] = clampf(building.get_upgrade_progress(), 0.0, 1.0)
		if world.has_method("is_building_being_repaired") \
				and bool(world.call("is_building_being_repaired", building.entity_id)):
			var remaining_hp: float = float(world.call("get_repair_remaining_hp", building.entity_id)) \
				if world.has_method("get_repair_remaining_hp") else 0.0
			var crew_count: int = _count_repair_workers(world, player_id, building.entity_id)
			if remaining_hp > 0.0 and crew_count > 0:
				allied["repairing"] = true
				allied["repair_remaining_hp"] = remaining_hp
				allied["repair_worker_count"] = crew_count
		if not queue_entries.is_empty() and world.has_method("get_production_cancel_preview"):
			var exact_queue: Array[Dictionary] = []
			for queue_index: int in range(mini(queue_entries.size(), SkirmishWireDetails.MAX_PRODUCTION_QUEUE)):
				var preview_raw: Variant = world.call("get_production_cancel_preview", building.entity_id, queue_index)
				if not (preview_raw is Dictionary) or not bool((preview_raw as Dictionary).get("ok", false)):
					continue
				var preview: Dictionary = preview_raw as Dictionary
				exact_queue.append({
					"unit_id": preview.get("unit_id", &"") as StringName,
					"is_drill": bool(preview.get("is_drill", false)),
					"cost": preview.get("cost", {}) as Dictionary,
				})
			if not exact_queue.is_empty():
				allied["production_queue"] = exact_queue
	var building_id: StringName = building.definition.building_id
	if GarrisonCatalog.is_host(building_id) and world.has_method("get_garrison_state"):
		var raw_state: Variant = world.call("get_garrison_state", building.entity_id)
		if raw_state is Dictionary and not (raw_state as Dictionary).is_empty():
			var state: Dictionary = raw_state as Dictionary
			allied["garrison_count"] = clampi(int(state.get("worker_count", 0)), 0, 255)
			allied["garrison_capacity"] = clampi(int(state.get("capacity", 0)), 0, 255)
			allied["garrison_active"] = bool(state.get("active", false))
			allied["garrison_danger"] = bool(state.get("danger", false))
			allied["garrison_calm_remaining"] = maxf(float(state.get("calm_remaining", 0.0)), 0.0)
	if building.definition.income_food_per_second > 0.0 or building.definition.income_gold_per_second > 0.0:
		var row: Dictionary = _passive_row_for(world, player_id, building.entity_id, passive_cache)
		if not row.is_empty():
			var pactive: bool = bool(row.get("active", false))
			var peff: float = float(row.get("effective_rate", 0.0)) if pactive else 0.0
			var pcond: float = float(row.get("condition_rate", 0.0)) if pactive else 0.0
			var pfields: int = int(row.get("field_count", 0)) if pactive else 0
			if pactive or peff > 0.0 or pcond > 0.0 or pfields > 0:
				allied["passive_active"] = pactive
				allied["passive_effective_rate"] = peff
				allied["passive_condition_rate"] = pcond
				allied["passive_field_count"] = pfields
	if world.has_method("has_rally_point") and bool(world.call("has_rally_point", building.entity_id)):
		var rally_raw: Variant = world.call("get_rally_point", building.entity_id)
		if rally_raw is Vector3:
			var rally: Vector3 = rally_raw as Vector3
			if rally.is_finite():
				allied["has_rally"] = true
				allied["rally_x"] = SkirmishWire.quantize_position(rally.x)
				allied["rally_y"] = SkirmishWire.quantize_position(rally.y)
				allied["rally_z"] = SkirmishWire.quantize_position(rally.z)
	return {
		"id": building.entity_id, "owner": player_id, "kind": &"building",
		"entity": building, "pos": position, "entry": entry,
		"allied_interior": allied, "own_interior": {},
	}


static func _count_repair_workers(
	world: SkirmishWorld, owner_id: int, building_entity_id: int
) -> int:
	var count: int = 0
	for unit: SkirmishUnitEntity in world.get_units(owner_id):
		if unit == null or not is_instance_valid(unit) or not unit.is_alive():
			continue
		if unit.get_worker_task() == SkirmishUnitEntity.TASK_REPAIR \
				and unit.get_task_target_id() == building_entity_id:
			count += 1
			if count >= SkirmishWireDetails.MAX_REPAIR_WORKERS:
				break
	return count


static func _passive_row_for(
	world: SkirmishWorld, player_id: int, entity_id: int, cache: Dictionary
) -> Dictionary:
	if not cache.has(player_id):
		var rows_by_entity: Dictionary = {}
		if world.has_method("get_passive_income_breakdown"):
			var raw: Variant = world.call("get_passive_income_breakdown", player_id)
			if raw is Dictionary:
				for raw_row: Variant in (raw as Dictionary).get("rows", []) as Array:
					if not (raw_row is Dictionary):
						continue
					var row: Dictionary = raw_row as Dictionary
					if row.get("source_kind") != PassiveIncomeRules.SOURCE_KIND_BUILDING:
						continue
					var row_entity: int = int(row.get("entity_id", 0))
					if row_entity > 0:
						rows_by_entity[row_entity] = row
		cache[player_id] = rows_by_entity
	return (cache[player_id] as Dictionary).get(entity_id, {}) as Dictionary


static func _build_state_shared(
	world: SkirmishWorld, roster: MatchRoster, viewer_slot: int, shared: Dictionary
) -> Dictionary:
	var entities: Dictionary = {}
	var team_by_player: Dictionary = {}
	for active_id: int in roster.get_active_player_ids():
		team_by_player[active_id] = roster.get_team_id(active_id)
	var viewer_team: int = int(team_by_player.get(viewer_slot, 0)) if viewer_slot > 0 else 0
	if viewer_slot > 0 and not team_by_player.has(viewer_slot):
		viewer_team = roster.get_team_id(viewer_slot)
	var fog_enabled: bool = world.is_fog_enabled()
	var anchor_positions: Array[Vector3] = []
	var allied_cache: Dictionary = shared.get("_allied_entries", {}) as Dictionary
	var has_allied_cache: bool = shared.has("_allied_entries")
	for record: Dictionary in shared["entities"] as Array:
		var owner_id: int = int(record["owner"])
		var owner_team: int = int(team_by_player.get(owner_id, -1))
		if owner_team < 0:
			owner_team = roster.get_team_id(owner_id)
		var allied: bool = owner_id == viewer_slot or (
			viewer_slot > 0 and viewer_team > 0 and owner_team == viewer_team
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
		var entity_id: int = int(record["id"])
		if allied:
			anchor_positions.append(record["pos"] as Vector3)
			var entry: Dictionary = record["entry"] as Dictionary
			var allied_interior: Dictionary = record.get("allied_interior", {}) as Dictionary
			var own_interior: Dictionary = {}
			if owner_id == viewer_slot:
				own_interior = record.get("own_interior", {}) as Dictionary
			if allied_interior.is_empty() and own_interior.is_empty():
				entities[entity_id] = entry
			else:
				var merged: Dictionary = {}
				if not allied_interior.is_empty():
					if not has_allied_cache:
						allied_cache = {}
						shared["_allied_entries"] = allied_cache
						has_allied_cache = true
					merged = allied_cache.get(entity_id, {}) as Dictionary
					if merged.is_empty():
						merged = entry.duplicate()
						for key: Variant in allied_interior.keys():
							merged[key] = allied_interior[key]
						allied_cache[entity_id] = merged
				else:
					merged = entry
				if not own_interior.is_empty():
					var own_entry: Dictionary = merged.duplicate()
					for key: Variant in own_interior.keys():
						own_entry[key] = own_interior[key]
					entities[entity_id] = own_entry
				else:
					entities[entity_id] = merged
		else:
			entities[entity_id] = record["entry"]
	_collect_candidates(
		world, roster, viewer_slot, viewer_team, fog_enabled, anchor_positions, entities, team_by_player
	)
	var players_state: Dictionary = (shared["players"] as Dictionary).duplicate()
	if viewer_slot > 0 and players_state.has(viewer_slot) and world.has_method("get_hero_skills"):
		var raw_skills: Variant = world.call("get_hero_skills", viewer_slot)
		var own_skills: Array[Dictionary] = SkirmishWireDetails.normalize_hero_skills(raw_skills)
		if not own_skills.is_empty():
			var own_entry: Dictionary = (players_state[viewer_slot] as Dictionary).duplicate()
			own_entry["hero_skill_cooldowns"] = own_skills
			players_state[viewer_slot] = own_entry
	var relic_records: Array[Dictionary] = collect_relic_records(world, viewer_slot, shared)
	return {
		"players": players_state,
		"entities": entities,
		"sites": (shared["sites"] as Dictionary).duplicate(),
		"relic_pickups": relic_records,
	}
