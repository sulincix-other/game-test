class_name GarrisonAlarmRules
extends RefCounted
## Pure, deterministic rules for the city-raid garrison alarm.
##
## Accepts plain record dictionaries or duck-typed runtime entities (anything
## exposing entity_id, owner_player_id, definition/global_position/is_alive/
## is_constructed). Nothing here touches the scene tree, physics or UI, so the
## full aura-chaining, eligibility, capacity and danger/calm state machine is
## unit-testable headless.
##
## Aura cluster model: a cluster is built around one anchor host (Town Center or
## defensive tower). The anchor contributes its own aura circle; every own,
## alive, constructed defensive tower whose centre lies inside any circle
## already in the cluster adds its own aura circle, repeating transitively until
## the set is stable. Other Town Centers are never linked (they are independent
## anchors); only defensive towers extend a cluster.

const BOUNDARY_EPSILON: float = 0.0001
const MIN_DANGER_RADIUS: float = 10.0
const DANGER_RADIUS_MARGIN: float = 2.0
const DAMAGE_MEMORY_SECONDS: float = 3.0
const CALM_SECONDS: float = 5.0

const REASON_OK: StringName = &"ok"
const REASON_NO_HOSTS: StringName = &"no_hosts"
const REASON_NO_WORKERS: StringName = &"no_workers"
const REASON_FULL: StringName = &"full"
const REASON_MATCH_OVER: StringName = &"match_over"


# --- Record adapters ---------------------------------------------------------

## Normalized building record from a runtime [BuildingEntity]-like object.
## Returns `{}` when the object does not expose a usable host/building shape.
static func building_record_from_entity(building: Variant) -> Dictionary:
	if building is Dictionary:
		return _normalize_building_record(building as Dictionary)
	if building == null or not (building is Object) or not is_instance_valid(building):
		return {}
	var obj: Object = building as Object
	var raw_entity_id: Variant = obj.get("entity_id")
	var raw_owner: Variant = obj.get("owner_player_id")
	if raw_entity_id == null or raw_owner == null:
		return {}
	var building_id: StringName = &""
	var definition: Variant = null
	if obj.has_method("get_definition"):
		definition = obj.call("get_definition")
	elif obj.get("definition") != null:
		definition = obj.get("definition")
	if definition is Dictionary:
		var raw_id: Variant = (definition as Dictionary).get("building_id", &"")
		building_id = _to_string_name(raw_id)
	elif definition is Object and is_instance_valid(definition):
		building_id = _to_string_name((definition as Object).get("building_id"))
	if building_id == &"":
		building_id = _to_string_name(obj.get("building_id"))
	var position: Variant = _entity_position(building)
	if not (position is Vector3):
		return {}
	var constructed: bool = true
	if obj.has_method("is_constructed"):
		constructed = bool(obj.call("is_constructed"))
	elif obj.get("constructed") is bool:
		constructed = bool(obj.get("constructed"))
	var alive: bool = true
	if obj.has_method("is_alive"):
		alive = bool(obj.call("is_alive"))
	elif obj.get("alive") is bool:
		alive = bool(obj.get("alive"))
	return {
		"entity_id": int(raw_entity_id),
		"owner_player_id": int(raw_owner),
		"building_id": building_id,
		"position": position as Vector3,
		"constructed": constructed,
		"alive": alive,
	}


## Normalized worker record from a runtime [SkirmishUnitEntity]-like object.
static func worker_record_from_entity(unit: Variant) -> Dictionary:
	if unit is Dictionary:
		return _normalize_worker_record(unit as Dictionary)
	if unit == null or not (unit is Object) or not is_instance_valid(unit):
		return {}
	var obj: Object = unit as Object
	var raw_entity_id: Variant = obj.get("entity_id")
	var raw_owner: Variant = obj.get("owner_player_id")
	if raw_entity_id == null or raw_owner == null:
		return {}
	var position: Variant = _entity_position(unit)
	if not (position is Vector3):
		return {}
	var is_worker: bool = false
	if obj.has_method("is_worker"):
		is_worker = bool(obj.call("is_worker"))
	elif obj.get("is_worker") is bool:
		is_worker = bool(obj.get("is_worker"))
	var is_naval: bool = false
	if obj.has_method("is_naval"):
		is_naval = bool(obj.call("is_naval"))
	elif obj.get("is_naval") is bool:
		is_naval = bool(obj.get("is_naval"))
	var alive: bool = true
	if obj.has_method("is_alive"):
		alive = bool(obj.call("is_alive"))
	elif obj.get("alive") is bool:
		alive = bool(obj.get("alive"))
	var is_hero: bool = false
	if obj.has_method("has_meta"):
		is_hero = bool(obj.call("has_meta", &"is_hero"))
	elif obj.get("is_hero") is bool:
		is_hero = bool(obj.get("is_hero"))
	return {
		"entity_id": int(raw_entity_id),
		"owner_player_id": int(raw_owner),
		"position": position as Vector3,
		"is_worker": is_worker,
		"is_naval": is_naval,
		"alive": alive,
		"is_hero": is_hero,
	}


## Normalized hostile threat record from a runtime unit/building-like object.
## Hostility itself is decided by the world (diplomacy/teams) before calling.
static func threat_record_from_entity(entity: Variant) -> Dictionary:
	if entity == null:
		return {}
	if entity is Dictionary:
		return _normalize_threat_record(entity as Dictionary)
	if not (entity is Object) or not is_instance_valid(entity):
		return {}
	var obj: Object = entity as Object
	var position: Variant = _entity_position(entity)
	if not (position is Vector3):
		return {}
	var alive: bool = true
	if obj.has_method("is_alive"):
		alive = bool(obj.call("is_alive"))
	elif obj.get("alive") is bool:
		alive = bool(obj.get("alive"))
	return {
		"entity_id": int(obj.get("entity_id") if obj.get("entity_id") != null else 0),
		"position": position as Vector3,
		"alive": alive,
	}


# --- Aura cluster resolution -------------------------------------------------

## Resolves the effective aura cluster around [param anchor].
## Returns `{}` for invalid/inactive/non-host anchors, otherwise:
## `{anchor_id, owner_player_id, anchor_building_id, anchor_radius,
##   anchor_center, radius, effective_radius, rings, centers, linked_tower_ids,
##   host_ids}` where `radius`/`effective_radius` is the farthest reach from
## the anchor centre (max over rings of distance(anchor, ring centre) + ring radius).
static func resolve_aura_cluster(anchor: Variant, buildings: Array) -> Dictionary:
	var anchor_record: Dictionary = _as_building_record(anchor)
	if not _is_active_host_record(anchor_record):
		return {}
	var owner_id: int = int(anchor_record["owner_player_id"])
	var anchor_id: int = int(anchor_record["entity_id"])
	var anchor_pos: Vector3 = anchor_record["position"] as Vector3
	var anchor_building_id: StringName = anchor_record["building_id"] as StringName
	var anchor_radius: float = GarrisonCatalog.get_aura_radius(anchor_building_id)
	var candidates: Dictionary = {}
	var candidate_ids: Array[int] = []
	for raw_building: Variant in buildings:
		var record: Dictionary = _as_building_record(raw_building)
		if not _is_active_host_record(record):
			continue
		if int(record["entity_id"]) == anchor_id:
			continue
		if int(record["owner_player_id"]) != owner_id:
			continue
		var building_id: StringName = record["building_id"] as StringName
		if not GarrisonCatalog.is_defensive_tower(building_id):
			continue
		var tower_id: int = int(record["entity_id"])
		if candidates.has(tower_id):
			continue
		candidates[tower_id] = record
		candidate_ids.append(tower_id)
	candidate_ids.sort()
	var linked: Dictionary = {}
	var changed: bool = true
	while changed:
		changed = false
		var probe_rings: Array[Dictionary] = [{
			"entity_id": anchor_id,
			"building_id": anchor_building_id,
			"position": anchor_pos,
			"radius": anchor_radius,
			"is_anchor": true,
		}]
		for tower_id: int in candidate_ids:
			if not linked.has(tower_id):
				continue
			var linked_record: Dictionary = linked[tower_id] as Dictionary
			probe_rings.append({
				"entity_id": tower_id,
				"building_id": linked_record["building_id"] as StringName,
				"position": linked_record["position"] as Vector3,
				"radius": GarrisonCatalog.get_aura_radius(linked_record["building_id"] as StringName),
				"is_anchor": false,
			})
		for tower_id: int in candidate_ids:
			if linked.has(tower_id):
				continue
			var tower_record: Dictionary = candidates[tower_id] as Dictionary
			if _point_in_rings(probe_rings, tower_record["position"] as Vector3):
				linked[tower_id] = tower_record
				changed = true
	var linked_ids: Array[int] = []
	var rings: Array[Dictionary] = [{
		"entity_id": anchor_id,
		"building_id": anchor_building_id,
		"position": anchor_pos,
		"radius": anchor_radius,
		"is_anchor": true,
	}]
	for tower_id: int in candidate_ids:
		if not linked.has(tower_id):
			continue
		linked_ids.append(tower_id)
		var tower_record: Dictionary = linked[tower_id] as Dictionary
		rings.append({
			"entity_id": tower_id,
			"building_id": tower_record["building_id"] as StringName,
			"position": tower_record["position"] as Vector3,
			"radius": GarrisonCatalog.get_aura_radius(tower_record["building_id"] as StringName),
			"is_anchor": false,
		})
	var centers: Array[Vector3] = []
	var effective_radius: float = anchor_radius
	for ring: Dictionary in rings:
		var ring_pos: Vector3 = ring["position"] as Vector3
		centers.append(ring_pos)
		effective_radius = maxf(
			effective_radius,
			_planar_distance(anchor_pos, ring_pos) + float(ring["radius"])
		)
	var host_ids: Array[int] = [anchor_id]
	host_ids.append_array(linked_ids)
	return {
		"anchor_id": anchor_id,
		"owner_player_id": owner_id,
		"anchor_building_id": anchor_building_id,
		"anchor_radius": anchor_radius,
		"anchor_center": anchor_pos,
		"radius": effective_radius,
		"effective_radius": effective_radius,
		"rings": rings,
		"centers": centers,
		"linked_tower_ids": linked_ids,
		"host_ids": host_ids,
	}


## Effective aura reach (metres from the anchor centre) or 0.0 for invalid anchors.
static func get_effective_aura_radius(anchor: Variant, buildings: Array) -> float:
	var cluster: Dictionary = resolve_aura_cluster(anchor, buildings)
	return float(cluster.get("radius", 0.0))


## True when [param point] (XZ plane) lies inside any circle of the anchor's
## effective aura cluster. Boundary is inclusive.
static func is_point_in_effective_aura(anchor: Variant, buildings: Array, point: Vector3) -> bool:
	if not point.is_finite():
		return false
	var cluster: Dictionary = resolve_aura_cluster(anchor, buildings)
	if cluster.is_empty():
		return false
	var rings: Array = cluster["rings"] as Array
	return _point_in_rings(rings, point)


## True when [param point] lies inside any ring of a resolved cluster.
static func is_point_in_cluster_rings(cluster: Dictionary, point: Vector3) -> bool:
	if cluster.is_empty() or not point.is_finite():
		return false
	var raw_rings: Variant = cluster.get("rings", [])
	if not (raw_rings is Array):
		return false
	return _point_in_rings(raw_rings as Array, point)


## Sorted ids of own eligible workers inside [param anchor]'s effective aura.
static func workers_in_aura(workers: Array, anchor: Variant, buildings: Array) -> Array[int]:
	var records: Array[Dictionary] = eligible_workers_in_aura(workers, anchor, buildings)
	var ids: Array[int] = []
	for record: Dictionary in records:
		ids.append(int(record["entity_id"]))
	ids.sort()
	return ids


## Own eligible worker records inside [param anchor]'s effective aura, sorted
## by entity id ascending (deterministic).
static func eligible_workers_in_aura(
	workers: Array, anchor: Variant, buildings: Array
) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var cluster: Dictionary = resolve_aura_cluster(anchor, buildings)
	if cluster.is_empty():
		return result
	var owner_id: int = int(cluster["owner_player_id"])
	var rings: Array = cluster["rings"] as Array
	var seen: Dictionary = {}
	for raw_worker: Variant in workers:
		var record: Dictionary = _as_worker_record(raw_worker)
		if not _is_eligible_worker_record(record, owner_id):
			continue
		var worker_id: int = int(record["entity_id"])
		if seen.has(worker_id):
			continue
		if not _point_in_rings(rings, record["position"] as Vector3):
			continue
		seen[worker_id] = true
		result.append(record)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["entity_id"]) < int(b["entity_id"])
	)
	return result


## Worker eligibility rule shared by aura lookup and capacity planning:
## own, living, non-hero, non-naval worker with a positive entity id.
static func is_eligible_worker(worker: Variant, owner_player_id: int) -> bool:
	var record: Dictionary = _as_worker_record(worker)
	return _is_eligible_worker_record(record, owner_player_id)


# --- Capacity planning -------------------------------------------------------

## Deterministic shelter plan across [param hosts] (active anchor records).
## Hosts are processed by entity_id ascending; each host takes eligible own
## workers inside its effective aura, nearest to the anchor centre first and
## entity_id ascending on ties, up to `capacity - occupied_by_host[host_id]`.
## A worker in overlapping auras goes to the first host (ascending id) with a
## free slot. Returns `{by_host: {host_id: Array[int]}, in_aura: Array[int],
## overflow: Array[int]}` with sorted id arrays (`by_host` values keep fill order).
static func plan_garrison_fill(
	hosts: Array,
	workers: Array,
	buildings: Array,
	occupied_by_host: Dictionary = {}
) -> Dictionary:
	var host_records: Array[Dictionary] = []
	var seen_hosts: Dictionary = {}
	for raw_host: Variant in hosts:
		var record: Dictionary = _as_building_record(raw_host)
		if not _is_active_host_record(record):
			continue
		var host_id: int = int(record["entity_id"])
		if seen_hosts.has(host_id):
			continue
		seen_hosts[host_id] = true
		host_records.append(record)
	host_records.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["entity_id"]) < int(b["entity_id"])
	)
	var worker_records: Dictionary = {}
	for raw_worker: Variant in workers:
		var record: Dictionary = _as_worker_record(raw_worker)
		if record.is_empty():
			continue
		var worker_id: int = int(record["entity_id"])
		if worker_id <= 0 or worker_records.has(worker_id):
			continue
		worker_records[worker_id] = record
	var by_host: Dictionary = {}
	var assigned: Dictionary = {}
	var in_aura: Dictionary = {}
	for host_record: Dictionary in host_records:
		var host_id: int = int(host_record["entity_id"])
		by_host[host_id] = [] as Array[int]
		var cluster: Dictionary = resolve_aura_cluster(host_record, buildings)
		if cluster.is_empty():
			continue
		var owner_id: int = int(cluster["owner_player_id"])
		var anchor_pos: Vector3 = cluster["anchor_center"] as Vector3
		var rings: Array = cluster["rings"] as Array
		var candidates: Array[Dictionary] = []
		for worker_id: int in _sorted_int_keys(worker_records):
			if assigned.has(worker_id):
				continue
			var record: Dictionary = worker_records[worker_id] as Dictionary
			if not _is_eligible_worker_record(record, owner_id):
				continue
			if not _point_in_rings(rings, record["position"] as Vector3):
				continue
			in_aura[worker_id] = true
			candidates.append(record)
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var dist_a: float = _planar_distance(anchor_pos, a["position"] as Vector3)
			var dist_b: float = _planar_distance(anchor_pos, b["position"] as Vector3)
			if absf(dist_a - dist_b) > BOUNDARY_EPSILON:
				return dist_a < dist_b
			return int(a["entity_id"]) < int(b["entity_id"])
		)
		var capacity: int = GarrisonCatalog.get_capacity(host_record["building_id"] as StringName)
		var occupied: int = maxi(int(occupied_by_host.get(host_id, 0)), 0)
		var free_slots: int = maxi(capacity - occupied, 0)
		var chosen: Array[int] = []
		for candidate: Dictionary in candidates:
			if chosen.size() >= free_slots:
				break
			var chosen_id: int = int(candidate["entity_id"])
			chosen.append(chosen_id)
			assigned[chosen_id] = true
		by_host[host_id] = chosen
	var in_aura_ids: Array[int] = _sorted_int_keys(in_aura)
	var overflow: Array[int] = []
	for worker_id: int in in_aura_ids:
		if not assigned.has(worker_id):
			overflow.append(worker_id)
	return {
		"by_host": by_host,
		"in_aura": in_aura_ids,
		"overflow": overflow,
	}


# --- Danger, damage memory and calm state machine ----------------------------

## Danger radius around an active host: max(10.0, effective_aura_radius + 2.0).
static func get_danger_radius(effective_aura_radius: float) -> float:
	var radius: float = effective_aura_radius
	if not is_finite(radius) or radius < 0.0:
		radius = 0.0
	return maxf(MIN_DANGER_RADIUS, radius + DANGER_RADIUS_MARGIN)


## Planar distance from [param center] to the nearest living hostile threat
## record, or INF when none exists.
static func nearest_threat_distance(center: Vector3, hostile_threats: Array) -> float:
	var best: float = INF
	for raw_threat: Variant in hostile_threats:
		var record: Dictionary = _as_threat_record(raw_threat)
		if record.is_empty() or not bool(record.get("alive", true)):
			continue
		var distance: float = _planar_distance(center, record["position"] as Vector3)
		if distance < best:
			best = distance
	return best


## True when any living hostile threat centre is within [param radius]
## (inclusive) of [param center].
static func has_hostile_within(center: Vector3, hostile_threats: Array, radius: float) -> bool:
	if not is_finite(radius) or radius < 0.0:
		return false
	var nearest: float = nearest_threat_distance(center, hostile_threats)
	return nearest <= radius + BOUNDARY_EPSILON


## True while the host took hostile damage within the last 3.0 s (inclusive).
static func is_damage_memory_active(now_seconds: float, last_damage_time: float) -> bool:
	if not is_finite(now_seconds) or not is_finite(last_damage_time):
		return false
	if last_damage_time < 0.0:
		return false
	var elapsed: float = now_seconds - last_damage_time
	return elapsed >= -BOUNDARY_EPSILON and elapsed <= DAMAGE_MEMORY_SECONDS + BOUNDARY_EPSILON


## True when [param anchor] is threatened: any living hostile unit/building
## centre inside its danger radius (max(10, effective aura radius + 2)) or a
## recent-damage timestamp within 3.0 s.
static func host_is_threatened(
	anchor: Variant,
	buildings: Array,
	hostile_threats: Array,
	now_seconds: float,
	last_damage_time: float
) -> bool:
	var cluster: Dictionary = resolve_aura_cluster(anchor, buildings)
	if cluster.is_empty():
		return false
	if is_damage_memory_active(now_seconds, last_damage_time):
		return true
	var danger_radius: float = get_danger_radius(float(cluster["radius"]))
	return has_hostile_within(cluster["anchor_center"] as Vector3, hostile_threats, danger_radius)


## Fresh per-host alarm state (inactive).
static func create_alarm_state() -> Dictionary:
	return {
		"active": false,
		"danger": false,
		"calm_remaining": 0.0,
		"last_damage_time": -1.0,
	}


## Activates the alarm. The calm countdown starts at 5.0 s; the next tick/
## evaluation decides whether a threat keeps it in danger.
static func activate_alarm(state: Dictionary, _now_seconds: float = 0.0) -> Dictionary:
	var out: Dictionary = _normalize_alarm_state(state)
	out["active"] = true
	out["danger"] = false
	out["calm_remaining"] = CALM_SECONDS
	return out


## Releases the alarm immediately (manual dismiss, host lost, match end).
## Keeps `last_damage_time` so a quick re-activation still remembers damage.
static func release_alarm(state: Dictionary) -> Dictionary:
	var out: Dictionary = _normalize_alarm_state(state)
	out["active"] = false
	out["danger"] = false
	out["calm_remaining"] = 0.0
	return out


## Records that the host took hostile damage at [param now_seconds].
static func note_host_damage(state: Dictionary, now_seconds: float) -> Dictionary:
	var out: Dictionary = _normalize_alarm_state(state)
	if is_finite(now_seconds) and now_seconds >= 0.0:
		out["last_damage_time"] = now_seconds
	return out


## Advances an active alarm by [param delta] seconds. [param threatened] must
## already combine proximity and damage-memory checks for the current tick.
## Returns `{state, auto_released}`. While threatened the state is danger=true
## and calm_remaining resets to 5.0; otherwise calm_remaining ticks down and
## auto-releases at zero (active=false, danger=false).
static func step_alarm(state: Dictionary, delta: float, threatened: bool) -> Dictionary:
	var out: Dictionary = _normalize_alarm_state(state)
	if not bool(out["active"]):
		out["danger"] = false
		out["calm_remaining"] = 0.0
		return {"state": out, "auto_released": false}
	var step_delta: float = delta
	if not is_finite(step_delta) or step_delta < 0.0:
		step_delta = 0.0
	if threatened:
		out["danger"] = true
		out["calm_remaining"] = CALM_SECONDS
		return {"state": out, "auto_released": false}
	out["danger"] = false
	var remaining: float = maxf(float(out["calm_remaining"]) - step_delta, 0.0)
	if remaining <= BOUNDARY_EPSILON:
		out["active"] = false
		out["danger"] = false
		out["calm_remaining"] = 0.0
		return {"state": out, "auto_released": true}
	out["calm_remaining"] = remaining
	return {"state": out, "auto_released": false}


# --- HUD / feedback text (pure) ----------------------------------------------

## Short HUD status line for a `get_garrison_state`-shaped dictionary.
static func format_hud_status(state: Dictionary) -> String:
	var active: bool = bool(state.get("active", false))
	var danger: bool = bool(state.get("danger", false))
	var capacity: int = int(state.get("capacity", 0))
	var count: int = int(state.get("worker_count", 0))
	var calm_remaining: float = float(state.get("calm_remaining", 0.0))
	var parts: PackedStringArray = PackedStringArray()
	parts.append("Garrison %d / %d" % [count, capacity])
	if active:
		if danger:
			parts.append("Alarm active")
			parts.append("Danger")
		else:
			parts.append("Alarm active")
			parts.append("Calm %.1f s" % maxf(calm_remaining, 0.0))
	else:
		parts.append("Alarm off")
	return " · ".join(parts)


## Command-menu tile label for a host state: "Dismiss Workers" while active,
## "Call Workers" otherwise.
static func format_tile_label(state: Dictionary) -> String:
	return "Dismiss Workers" if bool(state.get("active", false)) else "Call Workers"


## Stable tile id used by HUD/input wiring.
static func get_tile_id() -> String:
	return "garrison_alarm"


## Tooltip text for the command tile; [param hotkey_label] comes from InputMap.
static func format_tooltip(state: Dictionary, hotkey_label: String = "G") -> String:
	var count: int = int(state.get("worker_count", 0))
	var capacity: int = int(state.get("capacity", 0))
	var lines: PackedStringArray = PackedStringArray()
	lines.append("%s (%s) — %s" % [
		format_tile_label(state), hotkey_label, format_hud_status(state),
	])
	lines.append("Shelters own Workers inside the effective aura (linked defensive tower auras included); up to %d. Automatically releases after 5.0 s without danger." % capacity)
	lines.append("Currently sheltered: %d." % count)
	return "\n".join(lines)


## Release feedback line for sheltered/released counts.
static func format_call_message(host_count: int, garrisoned: int, released: int) -> String:
	if released > 0 and garrisoned == 0:
		return "Garrison alarm dismissed: %d worker(s) released." % released
	return "Garrison alarm called: %d worker(s) sheltered in %d host(s)." % [garrisoned, host_count]


## Inspect/help row text for a host building (empty when not a host).
static func format_inspect_summary(building_id: StringName) -> String:
	if not GarrisonCatalog.is_host(building_id):
		return ""
	return "%s: aura %s m, capacity %d workers." % [
		GarrisonCatalog.get_display_name(building_id),
		_format_metres(GarrisonCatalog.get_aura_radius(building_id)),
		GarrisonCatalog.get_capacity(building_id),
	]


# --- Internals ---------------------------------------------------------------

static func _as_building_record(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return _normalize_building_record(raw as Dictionary)
	if raw is Object:
		return building_record_from_entity(raw)
	return {}


static func _normalize_building_record(source: Dictionary) -> Dictionary:
	var raw_entity_id: Variant = source.get("entity_id", null)
	var raw_owner: Variant = source.get("owner_player_id", null)
	if raw_entity_id == null or raw_owner == null:
		return {}
	var raw_position: Variant = source.get("position", source.get("global_position", null))
	if not (raw_position is Vector3) or not (raw_position as Vector3).is_finite():
		return {}
	var building_id: StringName = _to_string_name(source.get("building_id", &""))
	if building_id == &"":
		return {}
	return {
		"entity_id": int(raw_entity_id),
		"owner_player_id": int(raw_owner),
		"building_id": building_id,
		"position": raw_position as Vector3,
		"constructed": bool(source.get("constructed", true)),
		"alive": bool(source.get("alive", true)),
	}


static func _as_worker_record(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return _normalize_worker_record(raw as Dictionary)
	if raw is Object:
		return worker_record_from_entity(raw)
	return {}


static func _normalize_worker_record(source: Dictionary) -> Dictionary:
	var raw_entity_id: Variant = source.get("entity_id", null)
	var raw_owner: Variant = source.get("owner_player_id", null)
	if raw_entity_id == null or raw_owner == null:
		return {}
	var raw_position: Variant = source.get("position", source.get("global_position", null))
	if not (raw_position is Vector3) or not (raw_position as Vector3).is_finite():
		return {}
	return {
		"entity_id": int(raw_entity_id),
		"owner_player_id": int(raw_owner),
		"position": raw_position as Vector3,
		"is_worker": bool(source.get("is_worker", false)),
		"is_naval": bool(source.get("is_naval", false)),
		"alive": bool(source.get("alive", true)),
		"is_hero": bool(source.get("is_hero", false)),
	}


static func _as_threat_record(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return _normalize_threat_record(raw as Dictionary)
	if raw is Object:
		return threat_record_from_entity(raw)
	return {}


static func _normalize_threat_record(source: Dictionary) -> Dictionary:
	var raw_position: Variant = source.get("position", source.get("global_position", null))
	if not (raw_position is Vector3) or not (raw_position as Vector3).is_finite():
		return {}
	return {
		"entity_id": int(source.get("entity_id", 0)),
		"position": raw_position as Vector3,
		"alive": bool(source.get("alive", true)),
	}


static func _is_active_host_record(record: Dictionary) -> bool:
	if record.is_empty():
		return false
	if int(record.get("entity_id", 0)) <= 0 or int(record.get("owner_player_id", 0)) <= 0:
		return false
	if not bool(record.get("constructed", false)) or not bool(record.get("alive", false)):
		return false
	var position: Variant = record.get("position", null)
	if not (position is Vector3) or not (position as Vector3).is_finite():
		return false
	return GarrisonCatalog.is_host(record.get("building_id", &"") as StringName)


static func _is_eligible_worker_record(record: Dictionary, owner_player_id: int) -> bool:
	if record.is_empty():
		return false
	if int(record.get("entity_id", 0)) <= 0:
		return false
	if int(record.get("owner_player_id", 0)) != owner_player_id:
		return false
	if not bool(record.get("alive", false)):
		return false
	if not bool(record.get("is_worker", false)):
		return false
	if bool(record.get("is_naval", false)) or bool(record.get("is_hero", false)):
		return false
	return true


static func _normalize_alarm_state(state: Dictionary) -> Dictionary:
	return {
		"active": bool(state.get("active", false)),
		"danger": bool(state.get("danger", false)),
		"calm_remaining": maxf(float(state.get("calm_remaining", 0.0)), 0.0),
		"last_damage_time": float(state.get("last_damage_time", -1.0)),
	}


static func _point_in_rings(rings: Array, point: Vector3) -> bool:
	for raw_ring: Variant in rings:
		if not (raw_ring is Dictionary):
			continue
		var ring: Dictionary = raw_ring as Dictionary
		var position: Variant = ring.get("position", null)
		if not (position is Vector3):
			continue
		var radius: float = float(ring.get("radius", 0.0))
		if radius <= 0.0:
			continue
		if _planar_distance(point, position as Vector3) <= radius + BOUNDARY_EPSILON:
			return true
	return false


static func _planar_distance(first: Vector3, second: Vector3) -> float:
	return Vector2(first.x - second.x, first.z - second.z).length()


static func _sorted_int_keys(source: Dictionary) -> Array[int]:
	var keys: Array[int] = []
	for raw_key: Variant in source.keys():
		keys.append(int(raw_key))
	keys.sort()
	return keys


## Position accessor that works for in-tree Node3D entities (global_position),
## detached Node3D stubs (local position, avoiding engine errors outside the
## tree) and plain duck-typed objects/dictionaries.
static func _entity_position(source: Variant) -> Variant:
	if source is Node3D:
		var node: Node3D = source as Node3D
		if node.is_inside_tree():
			return node.global_position
		return node.position
	if source is Object and is_instance_valid(source):
		var obj: Object = source as Object
		var raw: Variant = obj.get("global_position")
		if raw is Vector3:
			return raw
		raw = obj.get("position")
		if raw is Vector3:
			return raw
	return null


static func _to_string_name(raw: Variant) -> StringName:
	if raw is StringName:
		return raw as StringName
	if raw is String:
		return StringName(String(raw).strip_edges())
	return &""


static func _format_metres(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return "%d" % int(roundf(value))
	return "%.1f" % value
