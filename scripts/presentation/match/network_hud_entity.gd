class_name NetworkHudEntity
extends Node3D
## Duck-typed presentation wrapper for one mirrored network entity or resource
## node, exposing the entity API [SkirmishHud], [SkirmishMinimap],
## [TerritoryHudPanel], [ResourceHudRates] and [InspectContentBuilder] read from
## local [SkirmishWorld] entities. Backed only by the latest server snapshot
## entry: nothing here mutates gameplay state.

const RESOURCE_KINDS: Array[StringName] = [
	&"tree", &"sapling", &"wood", &"logs", &"stone", &"gold", &"berry", &"sheep", &"deer", &"boar", &"fish",
]
const ANIMAL_KINDS: Array[StringName] = [&"sheep", &"deer", &"boar"]
const GATHERED_KIND_BY_RESOURCE: Dictionary = {
	&"tree": &"wood", &"wood": &"wood", &"logs": &"wood",
	&"stone": &"stone", &"gold": &"gold", &"berry": &"food",
	&"sheep": &"food", &"deer": &"food", &"boar": &"food", &"fish": &"food",
}

var entity_id: int = 0
var owner_player_id: int = 0
var resource_kind: StringName = &""
var entry: Dictionary = {}
var definition: Resource = null
var is_resource_node: bool = false
var alive: bool = true

var _selected: bool = false
var _max_amount: int = 0


## Configures this wrapper as a mirrored unit/building entry.
func setup_entity(snapshot_entry: Dictionary, resolved_definition: Resource) -> void:
	is_resource_node = false
	entity_id = int(snapshot_entry.get("id", 0))
	owner_player_id = int(snapshot_entry.get("owner", 0))
	entry = snapshot_entry.duplicate(true)
	definition = resolved_definition
	resource_kind = &""
	alive = true
	name = "HudEntity_%d" % entity_id


## Refreshes the cached snapshot fields (definition only re-resolved if changed).
func update_entity(snapshot_entry: Dictionary, resolved_definition: Resource) -> void:
	owner_player_id = int(snapshot_entry.get("owner", 0))
	entry = snapshot_entry.duplicate(true)
	if resolved_definition != null or definition == null:
		definition = resolved_definition


## Configures this wrapper as a mirrored resource node record.
func setup_resource(node: Dictionary, max_amount: int = 0) -> void:
	is_resource_node = true
	entity_id = int(node.get("id", 0))
	owner_player_id = int(node.get("owner", 0))
	resource_kind = StringName(String(node.get("kind", &"")))
	entry = node.duplicate(true)
	definition = null
	alive = true
	_max_amount = maxi(max_amount, int(node.get("remaining", 0)))
	name = "HudResource_%d" % entity_id


func update_resource(node: Dictionary, max_amount: int = 0) -> void:
	owner_player_id = int(node.get("owner", 0))
	resource_kind = StringName(String(node.get("kind", &"")))
	entry = node.duplicate(true)
	if max_amount > 0:
		_max_amount = maxi(_max_amount, max_amount)


## Sapling wire records reuse the `remaining` u16 as whole seconds until
## maturity; mature trees switch back to the wood-amount meaning.
func get_growth_remaining_seconds() -> float:
	if resource_kind == &"sapling":
		return float(maxi(int(entry.get("remaining", 0)), 0))
	return -1.0


## Keeps the wrapper's world position synced to the interpolated presentation.
func sync_position(world_position: Vector3) -> void:
	position = world_position


func set_alive(value: bool) -> void:
	alive = value


func set_selected(value: bool) -> void:
	_selected = value


func is_selected() -> bool:
	return _selected


# --- Identity / definition -----------------------------------------------------

func get_entity_kind() -> StringName:
	if is_resource_node:
		return &"resource_node"
	return StringName(String(entry.get("kind", &"unit")))


func get_definition() -> Resource:
	return definition


func get_definition_id() -> StringName:
	if is_resource_node:
		return StringName("resource.%s" % String(resource_kind))
	return StringName(String(entry.get("def_id", &"")))


func get_display_name() -> String:
	if is_resource_node:
		return String(resource_kind).capitalize()
	if definition is UnitDefinition:
		return (definition as UnitDefinition).display_name
	if definition is BuildingDefinition:
		return (definition as BuildingDefinition).display_name
	return SkirmishHudFormat.humanize_unit_id(get_definition_id())


func is_alive() -> bool:
	return alive


func is_worker() -> bool:
	if is_resource_node or get_entity_kind() != &"unit":
		return false
	if definition is UnitDefinition:
		return (definition as UnitDefinition).role == &"worker" or get_definition_id() == &"unit.worker"
	return get_definition_id() == &"unit.worker"


func is_naval() -> bool:
	if is_resource_node or definition is not UnitDefinition:
		return false
	return (definition as UnitDefinition).movement_domain == &"naval"


func is_hero() -> bool:
	return not is_resource_node and String(get_definition_id()).begins_with("hero.")


func is_constructed() -> bool:
	if is_resource_node:
		return true
	if get_entity_kind() != &"building":
		return true
	return float(entry.get("construction", 1.0)) >= 0.999 or String(entry.get("state", "")) == "complete"


func get_construction_progress() -> float:
	if is_resource_node or get_entity_kind() != &"building":
		return 1.0
	return clampf(float(entry.get("construction", 1.0)), 0.0, 1.0)


func get_construction_scale() -> float:
	return get_construction_progress()


func is_upgrading() -> bool:
	if is_resource_node or get_entity_kind() != &"building":
		return false
	return bool(entry.get("upgrading", false))


func get_upgrade_progress() -> float:
	if not is_upgrading():
		return 0.0
	return clampf(float(entry.get("upgrade_progress", 0.0)), 0.0, 1.0)


func get_upgrade_target_id() -> StringName:
	if not is_upgrading():
		return &""
	return StringName(String(entry.get("upgrade_target_id", &"")))


func is_repairing() -> bool:
	if is_resource_node or get_entity_kind() != &"building":
		return false
	return bool(entry.get("repairing", false))


func get_repair_remaining_hp() -> float:
	if not is_repairing():
		return 0.0
	return maxf(float(entry.get("repair_remaining_hp", 0.0)), 0.0)


func get_repair_worker_count() -> int:
	if not is_repairing():
		return 0
	return maxi(int(entry.get("repair_worker_count", 0)), 0)


## Exact replicated own/allied production queue entries
## (`{unit_id, is_drill, cost}`); empty when unavailable.
func get_production_queue() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var raw: Variant = entry.get("production_queue", [])
	if not (raw is Array):
		return out
	for item: Variant in raw as Array:
		if not (item is Dictionary):
			continue
		var queue_entry: Dictionary = item as Dictionary
		var cost: Dictionary = {}
		var raw_cost: Variant = queue_entry.get("cost", {})
		if raw_cost is Dictionary:
			for raw_key: Variant in (raw_cost as Dictionary).keys():
				var amount: Variant = (raw_cost as Dictionary)[raw_key]
				if amount is int or amount is float:
					var parsed: int = int(amount)
					if parsed > 0:
						cost[String(raw_key)] = parsed
		out.append({
			"unit_id": StringName(String(queue_entry.get("unit_id", &""))),
			"is_drill": bool(queue_entry.get("is_drill", false)),
			"cost": cost,
		})
	return out


func get_production_queue_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for queue_entry: Dictionary in get_production_queue():
		out.append({
			"unit_id": queue_entry["unit_id"] as StringName,
			"is_drill": bool(queue_entry["is_drill"]),
		})
	return out


func get_health() -> float:
	if is_resource_node:
		return 1.0 if alive else 0.0
	return maxf(float(entry.get("health", 0.0)), 0.0)


func get_max_health() -> float:
	if is_resource_node:
		return 1.0
	return maxf(float(entry.get("max_health", 0.0)), 0.0)


func get_yaw() -> float:
	return float(entry.get("yaw", 0.0))


func is_mounted() -> bool:
	return bool(entry.get("mounted", false))


# --- Unit / building state -----------------------------------------------------

func get_task() -> StringName:
	if is_resource_node:
		return &"idle"
	var raw: StringName = StringName(String(entry.get("state", &"idle")))
	return raw if raw != &"" else &"idle"


func get_worker_task() -> StringName:
	return get_task()


func get_task_target_id() -> int:
	return 0


func get_gather_phase() -> StringName:
	return &"to_node"


func get_carried_kind() -> StringName:
	return &""


func get_carried_amount() -> int:
	return 0


func get_move_target() -> Vector3:
	return Vector3.ZERO


func get_specialization() -> StringName:
	return &""


func get_effective_gather_rate(_resource_kind: StringName) -> float:
	if definition is UnitDefinition:
		return (definition as UnitDefinition).gather_rate
	return 0.0


func get_effective_build_power() -> float:
	if definition is UnitDefinition:
		return (definition as UnitDefinition).build_power
	return 0.0


func get_selection_radius() -> float:
	if is_resource_node:
		return 0.55
	if get_entity_kind() == &"building":
		if definition is BuildingDefinition:
			var footprint: Vector2 = (definition as BuildingDefinition).footprint
			return maxf(maxf(footprint.x, footprint.y) * 0.5, 0.7)
		return 1.1
	var model_key: StringName = StringName(String(entry.get("def_id", &"")))
	var role: StringName = &""
	var naval: bool = is_naval()
	if definition is UnitDefinition:
		var unit_definition: UnitDefinition = definition as UnitDefinition
		if not String(unit_definition.model_key).is_empty():
			model_key = unit_definition.model_key
		role = unit_definition.role
	return UnitSelectionRadiusRules.selection_radius_for(
		model_key, role, naval, is_hero()
	)


func is_field() -> bool:
	if is_resource_node or not (definition is BuildingDefinition):
		return false
	return (definition as BuildingDefinition).is_field()


func is_production_building() -> bool:
	if is_resource_node or not (definition is BuildingDefinition):
		return false
	var trains: Variant = (definition as BuildingDefinition).trains
	return trains is Array and not (trains as Array).is_empty()


func get_queue_count() -> int:
	return int(entry.get("queue_count", 0))


func get_queue_unit_id() -> StringName:
	return StringName(String(entry.get("queue_unit_id", &"")))


func get_queue_progress() -> float:
	return clampf(float(entry.get("queue_progress", 0.0)), 0.0, 1.0)


# --- Resource node fields ------------------------------------------------------

func get_remaining() -> int:
	if not is_resource_node:
		return 0
	return maxi(int(entry.get("remaining", 0)), 0)


func get_max_amount() -> int:
	if not is_resource_node:
		return 0
	return maxi(_max_amount, get_remaining())


func get_gathered_kind() -> StringName:
	if not is_resource_node:
		return &""
	return GATHERED_KIND_BY_RESOURCE.get(resource_kind, &"") as StringName


func is_resource_kind(kind: StringName) -> bool:
	return is_resource_node and resource_kind == kind


func is_live_animal() -> bool:
	return is_resource_node and ANIMAL_KINDS.has(resource_kind)


func is_animal_kind() -> bool:
	return is_live_animal()


func get_stage() -> StringName:
	return &"alive"
