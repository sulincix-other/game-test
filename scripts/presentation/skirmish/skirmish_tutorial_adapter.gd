class_name SkirmishTutorialAdapter
extends RefCounted
## Presentation adapter for the optional guided first-match tutorial.
##
## Builds the plain snapshot consumed by [GuidedTutorialModel], the view
## dictionary rendered by [GuidedTutorialPanel] and the model options from
## duck-typed world getters plus [SkirmishMatch] presentation state. Read-only:
## nothing here mutates gameplay, persistence or scene nodes.

const DEFAULT_AGE_ID: String = "age.outpost"
const BARRACKS_BUILDING_PREFIX: String = "building.barracks"
const DEFAULT_OPTIONS: Dictionary = {"heroes_enabled": true, "territory_enabled": false}
const HELP_CODEX_ACTION: StringName = &"toggle_help"
const HELP_CODEX_FALLBACK_KEY: String = "F1"
const CHIP_TEXT_DEFAULT: String = "Tutorial"
const CHIP_TEXT_DONE: String = "Tutorial done"


## Tutorial model options resolved from the world, falling back to match options.
static func build_options(world: Object, match_options: Dictionary) -> Dictionary:
	var options: Dictionary = DEFAULT_OPTIONS.duplicate()
	if world == null or not is_instance_valid(world):
		return options
	if world.has_method("is_heroes_enabled"):
		options["heroes_enabled"] = bool(world.call("is_heroes_enabled"))
	elif match_options.has("heroes_enabled"):
		options["heroes_enabled"] = bool(match_options.get("heroes_enabled", true))
	if world.has_method("is_territory_enabled"):
		options["territory_enabled"] = bool(world.call("is_territory_enabled"))
	return options


## Builds the plain tutorial snapshot from authoritative world getters and
## local presentation inputs. Returns the default snapshot when the world is
## missing/invalid, matching legacy/stub world tolerance.
static func build_snapshot(
	world: Object,
	local_player_id: int,
	selected_entities: Array,
	food: int,
	military_trained: int,
	hero_skill_used: bool,
	match_over: bool,
	fallback_winner_player_id: int
) -> Dictionary:
	var snapshot: Dictionary = {
		"selected_worker_count": 0,
		"wood_gathered": 0,
		"wood_carried": 0,
		"completed_buildings": [] as Array[String],
		"current_age_id": DEFAULT_AGE_ID,
		"food": food,
		"barracks_tier": 0,
		"military_trained": military_trained,
		"hero_skill_used": hero_skill_used,
		"hero_mounted": false,
		"sites_owned": 0,
		"site_capture_progress": 0.0,
		"match_won": false,
	}
	if world == null or not is_instance_valid(world):
		return snapshot
	for entity: Variant in selected_entities:
		if is_local_worker(world, entity, local_player_id):
			snapshot["selected_worker_count"] = int(snapshot["selected_worker_count"]) + 1
	var carried_wood: int = 0
	var units_raw: Variant = _world_call(world, &"get_units", [local_player_id])
	if units_raw is Array:
		for unit: Variant in units_raw as Array:
			if not entity_alive(unit):
				continue
			var unit_object: Object = unit as Object
			if (
				not unit_object.has_method("is_worker")
				or not bool(unit_object.call("is_worker"))
			):
				continue
			if (
				not unit_object.has_method("get_carried_kind")
				or not unit_object.has_method("get_carried_amount")
			):
				continue
			if StringName(str(unit_object.call("get_carried_kind"))) == &"wood":
				carried_wood += maxi(int(unit_object.call("get_carried_amount")), 0)
	snapshot["wood_carried"] = carried_wood
	var gathered_raw: Variant = _world_call(world, &"get_match_resources_gathered", [local_player_id])
	if gathered_raw is Dictionary:
		var gathered: Dictionary = gathered_raw as Dictionary
		snapshot["wood_gathered"] = maxi(int(gathered.get("wood", 0)), 0)
	var completed_buildings: Array[String] = []
	var barracks_tier: int = 0
	var buildings_raw: Variant = _world_call(world, &"get_buildings", [local_player_id])
	if buildings_raw is Array:
		for building: Variant in buildings_raw as Array:
			if building == null or not (building is Object) or not is_instance_valid(building as Object):
				continue
			var building_object: Object = building as Object
			if not building_object.has_method("is_alive") or not building_object.has_method("is_constructed"):
				continue
			if not bool(building_object.call("is_alive")) or not bool(building_object.call("is_constructed")):
				continue
			var definition: Variant = building_object.get("definition")
			if definition == null or not (definition is Object) or not is_instance_valid(definition as Object):
				continue
			var building_id: String = str((definition as Object).get("building_id"))
			if not completed_buildings.has(building_id):
				completed_buildings.append(building_id)
			if building_id.begins_with(BARRACKS_BUILDING_PREFIX):
				var tier_raw: Variant = (definition as Object).get("tier_level")
				if tier_raw is int or tier_raw is float:
					barracks_tier = maxi(barracks_tier, int(tier_raw))
	snapshot["completed_buildings"] = completed_buildings
	snapshot["barracks_tier"] = barracks_tier
	var age_raw: Variant = _world_call(world, &"get_current_age", [local_player_id])
	if age_raw != null:
		snapshot["current_age_id"] = str(age_raw)
	else:
		var age_definition: Variant = _world_call(world, &"get_current_age_definition", [local_player_id])
		if age_definition != null and age_definition is Object and is_instance_valid(age_definition as Object):
			snapshot["current_age_id"] = str((age_definition as Object).get("age_id"))
	var mounted_raw: Variant = _world_call(world, &"is_hero_mounted", [local_player_id])
	snapshot["hero_mounted"] = mounted_raw is bool and bool(mounted_raw)
	var local_team: int = SkirmishMatchResultAdapter.local_team_id(world, local_player_id)
	var sites_owned: int = 0
	var site_progress: float = 0.0
	var sites_raw: Variant = _world_call(world, &"get_capture_sites", [])
	if sites_raw is Array:
		for raw_site: Variant in sites_raw as Array:
			if not (raw_site is Dictionary):
				continue
			var site: Dictionary = raw_site as Dictionary
			if local_team > 0 and int(site.get("owner_team", 0)) == local_team:
				sites_owned += 1
				continue
			if local_team > 0 and int(site.get("capturing_team", 0)) == local_team:
				var raw_progress: Variant = site.get("progress", 0.0)
				if raw_progress is float or raw_progress is int:
					site_progress = maxf(site_progress, clampf(float(raw_progress), 0.0, 1.0))
	snapshot["sites_owned"] = sites_owned
	snapshot["site_capture_progress"] = site_progress if sites_owned == 0 else 1.0
	snapshot["match_won"] = local_match_won(
		world, match_over, fallback_winner_player_id, local_player_id
	)
	return snapshot


## True when the local player or local team won the authoritative match result.
static func local_match_won(
	world: Object,
	match_over: bool,
	fallback_winner_player_id: int,
	local_player_id: int
) -> bool:
	if world != null and is_instance_valid(world):
		var raw: Variant = _world_call(world, &"get_match_result", [])
		if raw is Dictionary:
			var result: Dictionary = raw as Dictionary
			if int(result.get("winner_player_id", 0)) == local_player_id:
				return true
			var winner_team: int = int(result.get("winner_team_id", 0))
			if winner_team > 0 and winner_team == SkirmishMatchResultAdapter.local_team_id(world, local_player_id):
				return true
			return false
	return match_over and fallback_winner_player_id == local_player_id


## True when [param unit] is a live, non-worker, non-hero unit entity.
static func is_military_unit(world: Object, unit: Variant) -> bool:
	if not entity_alive(unit):
		return false
	var object: Object = unit as Object
	if object.has_method("is_worker") and bool(object.call("is_worker")):
		return false
	var hero_raw: Variant = _world_call(world, &"is_hero_unit", [unit])
	if hero_raw is bool and bool(hero_raw):
		return false
	var kind_raw: Variant = object.call("get_entity_kind") if object.has_method("get_entity_kind") else &""
	return StringName(str(kind_raw)) == &"unit"


## True when [param entity] is a live unit owned by [param local_player_id].
static func is_local_worker(world: Object, entity: Variant, local_player_id: int) -> bool:
	if _owner_player_id(entity) != local_player_id or not entity_alive(entity):
		return false
	var object: Object = entity as Object
	if not object.has_method("is_worker") or not bool(object.call("is_worker")):
		return false
	var kind_raw: Variant = object.call("get_entity_kind") if object.has_method("get_entity_kind") else &"unit"
	return StringName(str(kind_raw)) == &"unit"


## True when [param entity] exists and either lacks is_alive() or reports alive.
static func entity_alive(entity: Variant) -> bool:
	if entity == null or not (entity is Object) or not is_instance_valid(entity as Object):
		return false
	var object: Object = entity as Object
	if object.has_method("is_alive"):
		return bool(object.call("is_alive"))
	return true


## Builds the panel view dictionary from the model, mode and latest snapshot.
static func build_view(
	model: GuidedTutorialModel, mode: StringName, snapshot: Dictionary
) -> Dictionary:
	var total: int = model.get_step_count()
	var completed: bool = model.is_completed()
	var view: Dictionary = {"mode": mode, "completed": completed, "chip_text": CHIP_TEXT_DEFAULT}
	if completed:
		view["mode"] = &"completed"
		view["kicker"] = "GUIDED TUTORIAL  ·  COMPLETE"
		view["title"] = "Tutorial complete!"
		view["instruction"] = "You finished every guided step. Well fought!"
		var help_keys: String = HelpContentBuilder.get_action_keys_text(
			HELP_CODEX_ACTION, HELP_CODEX_FALLBACK_KEY
		)
		view["hint"] = "Press %s for the full Help Codex at any time." % help_keys
		view["progress_visible"] = true
		view["progress_caption"] = "STEPS COMPLETE"
		view["progress_ratio"] = 1.0
		view["progress_text"] = "%d / %d steps" % [total, total]
		view["chip_text"] = CHIP_TEXT_DONE
		return view
	var step_view: Dictionary = model.get_step_view(snapshot)
	var safe_total: int = maxi(total, 1)
	var number: int = int(step_view.get("number", model.get_completed_count() + 1))
	view["chip_text"] = "Tutorial %d / %d" % [mini(number, safe_total), safe_total]
	if mode == &"launcher":
		view["chip_text"] = CHIP_TEXT_DEFAULT
		return view
	if mode == &"collapsed":
		return view
	if step_view.is_empty():
		view["mode"] = &"inactive"
		return view
	var progress: Dictionary = step_view.get("progress", {}) as Dictionary
	view["kicker"] = "GUIDED TUTORIAL  ·  %d / %d" % [number, safe_total]
	view["title"] = str(step_view.get("title", ""))
	view["instruction"] = str(step_view.get("instruction", ""))
	view["hint"] = str(step_view.get("hint", ""))
	view["progress_visible"] = bool(progress.get("visible", false))
	var progress_label: String = str(step_view.get("progress_label", ""))
	view["progress_caption"] = progress_label if not progress_label.is_empty() else "STEP PROGRESS"
	view["progress_ratio"] = float(progress.get("ratio", 0.0))
	view["progress_text"] = str(progress.get("text", ""))
	return view


static func _owner_player_id(entity: Variant) -> int:
	if entity == null or not (entity is Object) or not is_instance_valid(entity as Object):
		return -1
	var raw_owner: Variant = (entity as Object).get("owner_player_id")
	if (raw_owner is int or raw_owner is float) and not (raw_owner is bool):
		return int(raw_owner)
	return -1


static func _world_call(world: Object, method_name: StringName, args: Array = []) -> Variant:
	if world == null or not is_instance_valid(world) or not world.has_method(method_name):
		return null
	return world.callv(method_name, args)
