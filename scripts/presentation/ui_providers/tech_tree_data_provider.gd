class_name TechTreeDataProvider
extends RefCounted
## Builds a presentation-ready technology node graph from the trusted
## [SkirmishContentRegistry] definitions plus replicated player state.
##
## The provider never mutates gameplay state: it only reports a snapshot with
## per-node state (`locked`, `available`, `researching`, `researched`,
## `age_locked`), costs, prerequisites, unlocks and stat modifiers. All reads
## of authored definitions are duck-typed so both legacy field names
## (`prerequisites`, `effects`, `wood_cost`) and canonical fields
## (`prerequisite_techs`, `stat_modifiers`, `resource_cost`) work.
## Cycle detection uses an iterative Kahn pass, so cyclic graphs can never
## recurse infinitely and cyclic nodes are never reported as available.

const STATE_LOCKED: StringName = &"locked"
const STATE_AVAILABLE: StringName = &"available"
const STATE_RESEARCHING: StringName = &"researching"
const STATE_RESEARCHED: StringName = &"researched"
const STATE_AGE_LOCKED: StringName = &"age_locked"
const VALID_STATES: Array[StringName] = [
	STATE_LOCKED, STATE_AVAILABLE, STATE_RESEARCHING, STATE_RESEARCHED, STATE_AGE_LOCKED,
]
const COST_KEYS: Array[String] = ["wood", "stone", "gold", "food", "iron", "mana"]
const TOPIC_REFRESHED: StringName = &"tech_tree_refreshed"


## Full graph snapshot for [param player_state]. Accepted state keys:
## `researched` (Array[StringName]), `active_research` (StringName),
## `research_progress` (float), `current_age` (StringName) or
## `current_age_order` (int), `completed_buildings` (Array[StringName]).
func build(player_state: Dictionary = {}) -> Dictionary:
	return build_from_definitions(
		SkirmishContentRegistry.get_technology_definitions(),
		SkirmishContentRegistry.get_age_definitions(),
		player_state
	)


## Same as [method build] but with injected definition dictionaries (used by
## tests and previews to render hypothetical tech/age graphs).
func build_from_definitions(definitions: Dictionary, age_definitions: Dictionary, player_state: Dictionary = {}) -> Dictionary:
	var age_info: Dictionary = _collect_age_info(age_definitions)
	var age_orders: Dictionary = age_info["age_orders"] as Dictionary
	var tech_age: Dictionary = age_info["tech_age"] as Dictionary

	var researched: Array[StringName] = _to_sname_array(player_state.get("researched", player_state.get("researched_techs", [])))
	var researched_set: Dictionary = _to_set(researched)
	var active_research: StringName = _to_sname(player_state.get("active_research", player_state.get("researching", &"")))
	var research_progress: float = clampf(_to_float(player_state.get("research_progress", 0.0), 0.0), 0.0, 1.0)
	var completed_buildings: Array[StringName] = _to_sname_array(player_state.get("completed_buildings", []))
	var completed_set: Dictionary = _to_set(completed_buildings)
	var current_age_id: StringName = _to_sname(player_state.get("current_age", &""))
	var current_age_order: int = _resolve_current_age_order(player_state, current_age_id, age_orders, age_info)

	var all_ids: Array[StringName] = []
	var prereq_map: Dictionary = {}
	for raw_id: Variant in definitions.keys():
		var tech_id: StringName = StringName(raw_id)
		if not (definitions[raw_id] is Object):
			continue
		var definition: Object = definitions[raw_id] as Object
		all_ids.append(tech_id)
		var prereqs: Array[StringName] = _get_prerequisites(definition)
		var unknown: Array[StringName] = []
		for prereq_id: StringName in prereqs:
			if not definitions.has(prereq_id):
				unknown.append(prereq_id)
		prereq_map[tech_id] = {"prereqs": prereqs, "unknown": unknown}

	var cyclic_ids: Array[StringName] = _find_cycle_blocked_ids(all_ids, prereq_map, definitions)
	var cyclic_set: Dictionary = _to_set(cyclic_ids)

	var nodes: Array[Dictionary] = []
	var edges: Array[Dictionary] = []
	var by_id: Dictionary = {}
	var available_tech_ids: Array[StringName] = []
	for tech_id: StringName in all_ids:
		var definition: Object = definitions.get(tech_id) as Object
		var entry: Dictionary = prereq_map.get(tech_id, {}) as Dictionary
		var prereqs: Array[StringName] = entry.get("prereqs", []) as Array[StringName]
		var unknown_prereqs: Array[StringName] = entry.get("unknown", []) as Array[StringName]
		var missing: Array[StringName] = []
		for prereq_id: StringName in prereqs:
			if not researched_set.has(prereq_id):
				missing.append(prereq_id)
		var age_id: StringName = StringName(tech_age.get(tech_id, &""))
		var age_order: int = int(age_orders.get(age_id, 0))
		var required_age_order: int = _get_required_age_order(definition)
		age_order = maxi(age_order, required_age_order)
		var age_locked: bool = age_order > 0 and age_order > current_age_order
		var cycle_blocked: bool = cyclic_set.has(tech_id)
		var required_building: StringName = _to_sname(_field(definition, "required_building", &""))
		var state: StringName = _resolve_state(
			tech_id, researched_set, active_research, age_locked, cycle_blocked, missing
		)
		var node: Dictionary = {
			"id": tech_id,
			"tech_id": tech_id,
			"display_name": _get_display_name(definition, tech_id),
			"description": _get_description(definition),
			"tier": int(_to_float(_field(definition, "tier", 1), 1.0)),
			"state": state,
			"cost": _get_cost(definition),
			"research_time": _get_research_time(definition),
			"prerequisites": prereqs.duplicate(),
			"missing_prerequisites": missing,
			"unknown_prerequisites": unknown_prereqs.duplicate(),
			"unlocked_units": _to_sname_array(_field(definition, "unlocked_units", [])),
			"unlocked_buildings": _to_sname_array(_field(definition, "unlocked_buildings", [])),
			"stat_modifiers": _get_stat_modifiers(definition),
			"required_building": required_building,
			"building_requirement_met": required_building == &"" or completed_set.has(required_building),
			"age_id": age_id,
			"age_order": age_order,
			"age_locked": age_locked,
			"cycle_blocked": cycle_blocked,
			"icon_path": String(_field(definition, "icon_path", "")),
			"tags": _to_sname_array(_field(definition, "tags", [])),
		}
		nodes.append(node)
		by_id[tech_id] = node
		if state == STATE_AVAILABLE:
			available_tech_ids.append(tech_id)
		for prereq_id: StringName in prereqs:
			edges.append({"from": prereq_id, "to": tech_id, "known": definitions.has(prereq_id)})

	var ages: Array[Dictionary] = []
	for age_entry: Dictionary in age_info["ages"] as Array:
		var entry_id: StringName = age_entry["id"] as StringName
		var entry_order: int = int(age_entry["order"])
		ages.append({
			"id": entry_id,
			"display_name": String(age_entry["display_name"]),
			"order": entry_order,
			"current": entry_order == current_age_order,
			"unlocked": entry_order <= current_age_order,
			"icon_path": String(age_entry.get("icon_path", "")),
		})
	if current_age_id == &"":
		for age_entry: Dictionary in ages:
			if bool(age_entry["current"]):
				current_age_id = age_entry["id"] as StringName
				break

	return {
		"nodes": nodes,
		"edges": edges,
		"by_id": by_id,
		"ages": ages,
		"current_age_id": current_age_id,
		"current_age_order": current_age_order,
		"researched": researched,
		"active_research": active_research,
		"research_progress": research_progress,
		"completed_buildings": completed_buildings,
		"cyclic_ids": cyclic_ids,
		"available_tech_ids": available_tech_ids,
		"generated_count": nodes.size(),
	}


## Ordered node list for [param player_state] (registry order).
func get_nodes(player_state: Dictionary = {}) -> Array[Dictionary]:
	var nodes: Array[Dictionary] = []
	for raw: Variant in (build(player_state).get("nodes", []) as Array):
		nodes.append(raw as Dictionary)
	return nodes


## Prerequisite edges (`{from, to, known}`) for [param player_state].
func get_edges(player_state: Dictionary = {}) -> Array[Dictionary]:
	var edges: Array[Dictionary] = []
	for raw: Variant in (build(player_state).get("edges", []) as Array):
		edges.append(raw as Dictionary)
	return edges


## Single node snapshot, or an empty Dictionary for an unknown tech id.
func get_node(tech_id: StringName, player_state: Dictionary = {}) -> Dictionary:
	var by_id: Dictionary = build(player_state).get("by_id", {}) as Dictionary
	var found: Variant = by_id.get(tech_id, null)
	if found is Dictionary:
		return (found as Dictionary).duplicate(true)
	return {}


## Tech ids currently in the `available` state for [param player_state].
func get_available_tech_ids(player_state: Dictionary = {}) -> Array[StringName]:
	var snapshot: Dictionary = build(player_state)
	return _to_sname_array(snapshot.get("available_tech_ids", []))


## Builds the graph and publishes `tech_tree_refreshed` on the [EventBus].
## Returns the number of subscribers notified.
func publish_refresh(player_id: int, player_state: Dictionary = {}) -> int:
	var snapshot: Dictionary = build(player_state)
	var payload: Dictionary = {
		"player_id": player_id,
		"available_techs": (snapshot.get("available_tech_ids", []) as Array[StringName]).duplicate(),
		"researched_techs": (snapshot.get("researched", []) as Array[StringName]).duplicate(),
		"active_research": snapshot.get("active_research", &""),
		"node_count": snapshot.get("generated_count", 0),
	}
	return EventBus.publish(TOPIC_REFRESHED, payload)


## Extracts replicated player state from a world-like object (for example
## [SkirmishWorld]) using guarded method calls. Missing methods are skipped.
static func state_from_world(world: Object, player_id: int) -> Dictionary:
	var state: Dictionary = {}
	if world == null or not is_instance_valid(world):
		return state
	if world.has_method("get_researched_technologies"):
		state["researched"] = world.call("get_researched_technologies", player_id)
	if world.has_method("get_active_research"):
		state["active_research"] = world.call("get_active_research", player_id)
	if world.has_method("get_research_progress"):
		state["research_progress"] = world.call("get_research_progress", player_id)
	if world.has_method("get_current_age"):
		state["current_age"] = world.call("get_current_age", player_id)
	if world.has_method("get_buildings"):
		var building_ids: Array[StringName] = []
		var buildings: Variant = world.call("get_buildings", player_id)
		if buildings is Array:
			for entry: Variant in buildings as Array:
				var id: StringName = _extract_building_id(entry)
				if id != &"":
					building_ids.append(id)
		state["completed_buildings"] = building_ids
	return state


static func _extract_building_id(entry: Variant) -> StringName:
	if entry == null:
		return &""
	if entry is Object:
		var target: Object = entry as Object
		if target.has_method("is_constructed") and not bool(target.call("is_constructed")):
			return &""
		var definition: Variant = null
		if target.has_method("get_definition"):
			definition = target.call("get_definition")
		else:
			definition = _field(target, "definition", null)
		if definition is Object:
			if (definition as Object).has_method("get_resource_id"):
				var resource_id: StringName = StringName((definition as Object).call("get_resource_id"))
				if resource_id != &"":
					return resource_id
			return _to_sname(_field(definition as Object, "building_id", &""))
	return &""


func _resolve_state(
	tech_id: StringName,
	researched_set: Dictionary,
	active_research: StringName,
	age_locked: bool,
	cycle_blocked: bool,
	missing: Array[StringName]
) -> StringName:
	if researched_set.has(tech_id):
		return STATE_RESEARCHED
	if active_research != &"" and tech_id == active_research:
		return STATE_RESEARCHING
	if age_locked:
		return STATE_AGE_LOCKED
	if cycle_blocked or not missing.is_empty():
		return STATE_LOCKED
	return STATE_AVAILABLE


func _collect_age_info(age_definitions: Dictionary) -> Dictionary:
	var ages: Array[Dictionary] = []
	var age_orders: Dictionary = {}
	var tech_age: Dictionary = {}
	for raw_id: Variant in age_definitions.keys():
		if not (age_definitions[raw_id] is Object):
			continue
		var age_def: Object = age_definitions[raw_id] as Object
		var age_id: StringName = StringName(raw_id)
		var order: int = int(_to_float(_field(age_def, "order", 1), 1.0))
		ages.append({
			"id": age_id,
			"order": order,
			"display_name": _get_display_name(age_def, age_id),
			"icon_path": String(_field(age_def, "icon_path", "")),
		})
		age_orders[age_id] = order
		for tech_id: StringName in _to_sname_array(_field(age_def, "unlocked_technologies", [])):
			var existing: int = int(age_orders.get(tech_age.get(tech_id, &""), 0))
			if not tech_age.has(tech_id) or order < existing:
				tech_age[tech_id] = age_id
	ages.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["order"]) != int(b["order"]):
			return int(a["order"]) < int(b["order"])
		return String(a["id"]) < String(b["id"])
	)
	return {"ages": ages, "age_orders": age_orders, "tech_age": tech_age}


func _resolve_current_age_order(
	player_state: Dictionary, current_age_id: StringName, age_orders: Dictionary, age_info: Dictionary
) -> int:
	var explicit_order: Variant = player_state.get("current_age_order", null)
	if explicit_order is int or explicit_order is float:
		return int(explicit_order)
	if current_age_id != &"" and age_orders.has(current_age_id):
		return int(age_orders[current_age_id])
	var lowest: int = 0
	for age_entry: Dictionary in age_info.get("ages", []) as Array:
		var order: int = int(age_entry["order"])
		if lowest == 0 or order < lowest:
			lowest = order
	return lowest


## Iterative Kahn pass: every id left with unresolved in-edges is part of a
## cycle or depends on one, and is treated as cycle-blocked (never available).
func _find_cycle_blocked_ids(all_ids: Array[StringName], prereq_map: Dictionary, definitions: Dictionary) -> Array[StringName]:
	var indegree: Dictionary = {}
	var dependents: Dictionary = {}
	for tech_id: StringName in all_ids:
		indegree[tech_id] = 0
		dependents[tech_id] = []
	for tech_id: StringName in all_ids:
		var entry: Dictionary = prereq_map.get(tech_id, {}) as Dictionary
		var prereqs: Array[StringName] = entry.get("prereqs", []) as Array[StringName]
		var seen: Dictionary = {}
		for prereq_id: StringName in prereqs:
			if not definitions.has(prereq_id) or seen.has(prereq_id):
				continue
			seen[prereq_id] = true
			indegree[tech_id] = int(indegree.get(tech_id, 0)) + 1
			var bucket: Array = dependents.get(prereq_id, []) as Array
			bucket.append(tech_id)
			dependents[prereq_id] = bucket
	var queue: Array[StringName] = []
	for tech_id: StringName in all_ids:
		if int(indegree.get(tech_id, 0)) == 0:
			queue.append(tech_id)
	var resolved: int = 0
	var cursor: int = 0
	while cursor < queue.size():
		var current: StringName = queue[cursor]
		cursor += 1
		resolved += 1
		var next_bucket: Array = dependents.get(current, []) as Array
		for raw_dependent: Variant in next_bucket:
			var dependent: StringName = StringName(raw_dependent)
			var remaining: int = int(indegree.get(dependent, 0)) - 1
			indegree[dependent] = remaining
			if remaining == 0:
				queue.append(dependent)
	var blocked: Array[StringName] = []
	if resolved < all_ids.size():
		for tech_id: StringName in all_ids:
			if int(indegree.get(tech_id, 0)) > 0:
				blocked.append(tech_id)
	return blocked


func _get_prerequisites(definition: Object) -> Array[StringName]:
	var canonical: Variant = definition.get("prerequisite_techs")
	if canonical is Array or canonical is PackedStringArray:
		var parsed: Array[StringName] = _to_sname_array(canonical)
		if not parsed.is_empty():
			return parsed
		var legacy_probe: Variant = definition.get("prerequisites")
		if legacy_probe == null:
			return parsed
	var legacy: Variant = definition.get("prerequisites")
	if legacy is Array or legacy is PackedStringArray:
		return _to_sname_array(legacy)
	return []


func _get_required_age_order(definition: Object) -> int:
	for key: String in ["required_age_order", "min_age_order"]:
		var value: Variant = definition.get(key)
		if value is int or value is float:
			return int(value)
	return 0


func _get_cost(definition: Object) -> Dictionary:
	var result: Dictionary = {}
	var raw: Variant = null
	if definition.has_method("get_cost"):
		raw = definition.call("get_cost")
	if raw is Dictionary:
		for key: Variant in (raw as Dictionary).keys():
			var amount: int = int(_to_float((raw as Dictionary)[key], 0.0))
			if amount > 0:
				result[String(key)] = amount
	if result.is_empty():
		for key: String in COST_KEYS:
			var value: Variant = definition.get("%s_cost" % key)
			if value is int or value is float:
				var amount: int = int(value)
				if amount > 0:
					result[key] = amount
	return result


func _get_research_time(definition: Object) -> float:
	if definition.has_method("get_research_time"):
		return maxf(_to_float(definition.call("get_research_time"), 0.0), 0.0)
	for key: String in ["research_time", "research_time_seconds"]:
		var value: Variant = definition.get(key)
		if value is int or value is float:
			return maxf(float(value), 0.0)
	return 0.0


func _get_stat_modifiers(definition: Object) -> Dictionary:
	var canonical: Variant = definition.get("stat_modifiers")
	if canonical is Dictionary and not (canonical as Dictionary).is_empty():
		return (canonical as Dictionary).duplicate(true)
	var legacy: Variant = definition.get("effects")
	if legacy is Dictionary:
		return (legacy as Dictionary).duplicate(true)
	if canonical is Dictionary:
		return (canonical as Dictionary).duplicate(true)
	return {}


static func _get_display_name(definition: Object, fallback_id: StringName) -> String:
	if definition.has_method("get_display_name"):
		var resolved: String = String(definition.call("get_display_name")).strip_edges()
		if not resolved.is_empty():
			return resolved
	var value: Variant = definition.get("display_name")
	if value is String and not (value as String).strip_edges().is_empty():
		return value as String
	return String(fallback_id)


static func _get_description(definition: Object) -> String:
	if definition.has_method("get_description"):
		var resolved: Variant = definition.call("get_description")
		if resolved is String:
			return resolved as String
	var value: Variant = definition.get("description")
	return value as String if value is String else ""


static func _field(object: Object, field: String, fallback: Variant) -> Variant:
	if object == null:
		return fallback
	var value: Variant = object.get(field)
	return value if value != null else fallback


static func _to_sname(value: Variant) -> StringName:
	if value is StringName:
		return value as StringName
	if value is String:
		return StringName((value as String).strip_edges())
	return &""


static func _to_float(value: Variant, fallback: float) -> float:
	if value is int or value is float:
		return float(value)
	if value is String and (value as String).is_valid_float():
		return float(value)
	return fallback


static func _to_sname_array(value: Variant) -> Array[StringName]:
	var result: Array[StringName] = []
	if value is Array:
		for item: Variant in (value as Array):
			var id: StringName = _to_sname(item)
			if id != &"" and not result.has(id):
				result.append(id)
	elif value is PackedStringArray:
		for item: String in (value as PackedStringArray):
			var id: StringName = _to_sname(item)
			if id != &"" and not result.has(id):
				result.append(id)
	return result


static func _to_set(ids: Array[StringName]) -> Dictionary:
	var result: Dictionary = {}
	for id: StringName in ids:
		result[id] = true
	return result
