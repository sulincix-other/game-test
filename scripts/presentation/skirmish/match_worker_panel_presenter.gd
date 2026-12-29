class_name MatchWorkerPanelPresenter
extends RefCounted
## Projects worker specialization and drill options into [SkirmishHud].
## Keeps the last worker panel signature so unchanged selections skip rebuilds.
## Presentation-only: every request target is resolved from duck-typed world reads.

const QUERIES: GDScript = preload("res://scripts/presentation/skirmish/match_presentation_queries.gd")

var _worker_panel_signature: String = "0"


func reset_signature() -> void:
	_worker_panel_signature = "0"


func sync(
	hud: SkirmishHud,
	world: Object,
	selection: SkirmishSelection,
	match_over: bool,
	local_player_id: int,
	force: bool
) -> void:
	if hud == null:
		return
	var worker: Variant = null
	if selection != null and not match_over:
		worker = first_selected_own_worker(selection, local_player_id)
	if worker == null:
		if force or _worker_panel_signature != "0":
			_worker_panel_signature = "0"
			hud.show_worker_actions([], [])
		return
	var spec_options: Array[Dictionary] = collect_specialize_options(world, worker)
	var drill_options: Array[Dictionary] = collect_drill_options(world, local_player_id)
	var parts: Array[String] = ["w%d" % int(worker.get("entity_id"))]
	parts.append("spec:%s" % String(worker_specialization(worker)))
	for option: Dictionary in spec_options:
		parts.append("s:%s" % str(option.get("spec_id", &"")))
	for option: Dictionary in drill_options:
		parts.append("d:%d:%s" % [
			int(option.get("building_entity_id", 0)), str(option.get("unit_id", &"")),
		])
	var signature: String = "|".join(parts)
	if force or signature != _worker_panel_signature:
		_worker_panel_signature = signature
		hud.show_worker_actions(spec_options, drill_options)


static func first_selected_own_worker(
	selection: SkirmishSelection, local_player_id: int
) -> Variant:
	if selection == null:
		return null
	var workers: Array = selection.get_owned_workers(local_player_id)
	return workers[0] if not workers.is_empty() else null


static func worker_specialization(worker: Variant) -> StringName:
	if worker == null or typeof(worker) != TYPE_OBJECT or not is_instance_valid(worker):
		return &""
	if worker.has_method("get_specialization"):
		return StringName(str(worker.call("get_specialization")))
	return &""


static func specialization_display_name(world: Object, spec_id: StringName) -> String:
	var definition: Variant = QUERIES.world_call(
		world, &"get_worker_specialization_definition", [spec_id]
	)
	if definition != null:
		var display_name: String = str(definition.get("display_name")).strip_edges()
		if not display_name.is_empty():
			return display_name
	return String(spec_id).replace("worker.", "").capitalize()


static func specialization_bonus_summary(definition: Variant) -> String:
	if definition != null and definition.has_method("get_bonus_summary"):
		var authored: String = str(definition.call("get_bonus_summary")).strip_edges()
		if not authored.is_empty():
			return authored
	var bonus_resources: Array = []
	var gather_multiplier: float = 1.0
	var build_multiplier: float = 1.0
	if definition != null:
		var raw_resources: Variant = definition.get("bonus_resources")
		if raw_resources is Array:
			bonus_resources = raw_resources as Array
		gather_multiplier = float(definition.get("gather_rate_multiplier"))
		build_multiplier = float(definition.get("build_speed_multiplier"))
	return SkirmishHudFormat.format_specialization_bonus(
		bonus_resources, gather_multiplier, build_multiplier
	)


static func worker_specialization_definition(world: Object, worker: Variant) -> Variant:
	var spec_id: StringName = worker_specialization(worker)
	if spec_id.is_empty():
		return null
	return QUERIES.world_call(world, &"get_worker_specialization_definition", [spec_id])


static func specialization_drawback_summary(definition: Variant) -> String:
	if definition != null and definition.has_method("get_drawback_summary"):
		var authored: String = str(definition.call("get_drawback_summary")).strip_edges()
		if not authored.is_empty():
			return authored
	if definition != null:
		return SkirmishHudFormat.format_specialization_drawback(
			float(definition.get("off_role_multiplier")),
			float(definition.get("build_speed_multiplier"))
		)
	return "No drawback"


static func worker_specialization_tradeoff_text(world: Object, entity: Variant) -> String:
	var definition: Variant = worker_specialization_definition(world, entity)
	if definition == null:
		return ""
	return SkirmishHudFormat.format_specialization_terms(
		specialization_bonus_summary(definition),
		specialization_drawback_summary(definition)
	)


static func collect_specialize_options(world: Object, worker: Variant) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	if worker == null or not worker_specialization(worker).is_empty():
		return options
	var ids_raw: Variant = QUERIES.world_call(world, &"get_worker_specialization_ids", [])
	if not (ids_raw is Array):
		return options
	for entry: Variant in ids_raw as Array:
		var spec_id: StringName = StringName(str(entry))
		var definition: Variant = QUERIES.world_call(
			world, &"get_worker_specialization_definition", [spec_id]
		)
		if definition == null:
			continue
		var display_name: String = str(definition.get("display_name")).strip_edges()
		if display_name.is_empty():
			continue
		var spec_cost: Dictionary = {}
		if definition.has_method("get_cost"):
			var raw_cost: Variant = definition.call("get_cost")
			if raw_cost is Dictionary:
				spec_cost = (raw_cost as Dictionary).duplicate()
		options.append({
			"spec_id": spec_id,
			"display_name": display_name,
			"description": str(definition.get("description")),
			"bonus_summary": specialization_bonus_summary(definition),
			"drawback_summary": specialization_drawback_summary(definition),
			"cost": spec_cost,
		})
	return options


static func collect_drill_options(world: Object, local_player_id: int) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var buildings_raw: Variant = QUERIES.world_call(world, &"get_buildings", [local_player_id])
	if not (buildings_raw is Array):
		return options
	for building: Variant in buildings_raw as Array:
		if building == null or typeof(building) != TYPE_OBJECT or not is_instance_valid(building):
			continue
		if not bool(building.call("is_alive")) or not bool(building.call("is_constructed")):
			continue
		var definition: Variant = QUERIES.entity_definition(building)
		if definition == null:
			continue
		var building_entity_id: int = int(building.get("entity_id"))
		var building_id: StringName = StringName(str(definition.get("building_id")))
		var building_name: String = str(definition.get("display_name")).strip_edges()
		if building_name.is_empty():
			building_name = String(
				SkirmishHudFormat.BUILDING_DISPLAY_NAMES.get(building_id, String(building_id))
			)
		var trains_raw: Variant = definition.get("trains")
		if not (trains_raw is Array):
			continue
		for unit_entry: Variant in trains_raw as Array:
			var unit_id: StringName = StringName(str(unit_entry))
			var unit_def: Variant = QUERIES.world_call(world, &"get_unit_definition", [unit_id])
			# Worker drill conversions may only target distinct land worker types
			# — never soldiers, ships or the generic Worker itself.
			if unit_def == null or not is_worker_unit_def(unit_def, unit_id):
				continue
			if unit_id == &"unit.worker":
				continue
			if unit_def.has_method("is_naval") and bool(unit_def.call("is_naval")):
				continue
			if StringName(str(unit_def.get("movement_domain"))) == &"naval":
				continue
			var unit_name: String = str(unit_def.get("display_name")).strip_edges()
			if unit_name.is_empty():
				unit_name = SkirmishHudFormat.humanize_unit_id(unit_id)
			options.append({
				"building_entity_id": building_entity_id,
				"building_id": building_id,
				"building_name": building_name,
				"unit_id": unit_id,
				"unit_name": unit_name,
				"cost": drill_cost_for(world, unit_def, unit_id),
				"time": drill_time_for(world, unit_def, unit_id),
			})
	return options


static func is_worker_unit_def(unit_def: Variant, unit_id: StringName) -> bool:
	if unit_id == &"unit.worker":
		return true
	if unit_def.has_method("is_worker") and bool(unit_def.call("is_worker")):
		return true
	var role: Variant = unit_def.get("role")
	return role != null and StringName(str(role)) == &"worker"


static func drill_cost_for(world: Object, unit_def: Variant, unit_id: StringName) -> Dictionary:
	var raw: Variant = QUERIES.world_call(world, &"get_drill_cost", [unit_id])
	if raw is Dictionary:
		return raw as Dictionary
	var cost: Dictionary = {}
	if unit_def.has_method("get_cost"):
		var def_cost: Variant = unit_def.call("get_cost")
		if def_cost is Dictionary:
			cost = def_cost as Dictionary
	var drill_cost: Dictionary = {"wood": 0, "stone": 0, "gold": 0}
	for kind: StringName in [&"wood", &"stone", &"gold"]:
		var amount: int = int(cost.get(kind, cost.get(String(kind), 0)))
		drill_cost[kind] = ceili(float(amount) * 0.6)
	return drill_cost


static func drill_time_for(world: Object, unit_def: Variant, unit_id: StringName) -> float:
	var raw: Variant = QUERIES.world_call(world, &"get_drill_time", [unit_id])
	if raw is float or raw is int:
		return float(raw)
	return float(unit_def.get("train_time_seconds")) * 0.7


static func worker_rates_text(world: Object, entity: Variant) -> String:
	var definition: Variant = QUERIES.entity_definition(entity)
	var base_gather: float = 0.8
	var base_build: float = 1.0
	if definition != null:
		base_gather = float(definition.get("gather_rate"))
		base_build = float(definition.get("build_power"))
	var rates: Array[float] = []
	for kind: StringName in [&"wood", &"stone", &"gold"]:
		var rate: float = base_gather
		if entity.has_method("get_effective_gather_rate"):
			rate = float(entity.call("get_effective_gather_rate", kind))
		rates.append(rate)
	var build_power: float = base_build
	if entity.has_method("get_effective_build_power"):
		build_power = float(entity.call("get_effective_build_power"))
	return SkirmishHudFormat.format_effective_rates(rates[0], rates[1], rates[2], build_power)
