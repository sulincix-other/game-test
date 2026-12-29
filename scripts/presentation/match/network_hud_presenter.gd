class_name NetworkHudPresenter
extends RefCounted
## Projects the networked match state into the shared [SkirmishHud].
##
## Port of the single-player `skirmish_match.gd` HUD refresh pipeline
## (`_refresh_hud`, `_refresh_selection_card`, `_build_selection_context`,
## `_apply_multi_selection_card`, `_sync_upgrade_option`, `_sync_train_panel`,
## `_sync_worker_panel`, `_update_build_hint`, `_sync_progression`,
## `_sync_combat_log`) against [NetworkHudWorld] wrappers and
## [NetworkMatchMirror] data. Read-only: every player action still goes through
## [NetworkMatchInput] command intents.

const RESULT_RULES = preload("res://scripts/presentation/match/network_match_result_rules.gd")
const MULTI_SELECTION = preload("res://scripts/presentation/skirmish/hud_multi_selection_presenter.gd")
const HUD_MAX_COMBAT_LOG_ENTRIES: int = 8
const STAT_KEYS: Array[String] = [
	"units_trained", "units_lost", "buildings_built", "buildings_lost", "heroes_recalled",
]

var _hud: SkirmishHud = null
var _world: NetworkHudWorld = null
var _mirror: NetworkMatchMirror = null
var _input: NetworkMatchInput = null
var _local_slot: int = 1
var _match_over: bool = false

var _combat_log: CombatLogProvider = null
var _counter_hints: CounterHintProvider = null
var _combat_entries: Array[Dictionary] = []
var _train_panel_signature: String = "0"
var _selected_building_for_train: NetworkHudEntity = null
var _worker_panel_signature: String = "0"
var _stats: Dictionary = {}
var _tracked_local_entities: Dictionary = {}
var _counter_hint_cache_key: String = ""
var _counter_hint_cache_text: String = ""


func configure(
	hud: SkirmishHud, world: NetworkHudWorld, mirror: NetworkMatchMirror, input: NetworkMatchInput, local_slot: int
) -> void:
	_hud = hud
	_world = world
	_mirror = mirror
	_input = input
	_local_slot = maxi(local_slot, 1)
	_combat_log = CombatLogProvider.new(64)
	_combat_log.set_local_player_id(_local_slot)
	_counter_hints = CounterHintProvider.new()


## Clears per-match HUD projections when a new match session starts.
func reset_session(local_slot: int) -> void:
	_local_slot = maxi(local_slot, 1)
	_match_over = false
	_combat_entries.clear()
	_train_panel_signature = "0"
	_selected_building_for_train = null
	_worker_panel_signature = "0"
	_stats = {}
	_tracked_local_entities.clear()
	_counter_hint_cache_key = ""
	_counter_hint_cache_text = ""
	if _hud == null:
		return
	_hud.set_selection_context({"empty": true})
	_hud.set_selection_chips([], 0)
	_hud.hide_upgrade_option()
	_hud.show_train_options(null)
	_hud.show_worker_actions([], [])
	_hud.update_training_queue([], 0.0)
	_hud.set_build_mode_active(&"")
	_hud.set_build_menu_available(false)
	_hud.set_build_hint("")
	_hud.update_combat_log([])
	_hud.set_combat_log_open(false)
	_hud.close_research_panel()
	_hud.show_feedback("", false)
	_hud.update_resources(0, 0, 0, 0)
	_hud.update_population(0, 0)


func set_match_over(over: bool) -> void:
	_match_over = over


func get_combat_log() -> CombatLogProvider:
	return _combat_log


func get_combat_entries() -> Array[Dictionary]:
	return _combat_entries.duplicate(true)


## Refreshes every HUD projection from the latest mirror/wrapper state.
func refresh_all(force_train_panel: bool = false) -> void:
	if _hud == null or _world == null:
		return
	var wallet: Dictionary = _world.get_player_resources(_local_slot)
	_hud.update_resources(
		int(wallet.get("wood", 0)), int(wallet.get("stone", 0)),
		int(wallet.get("gold", 0)), int(wallet.get("food", 0))
	)
	var population: Dictionary = _world.get_population(_local_slot)
	_hud.update_population(int(population.get("used", 0)), int(population.get("cap", 0)))
	_refresh_selection_card()
	_sync_order_queue_strip()
	_sync_train_panel(force_train_panel)
	_sync_worker_panel(force_train_panel)
	_update_build_hint()
	_sync_progression()
	_sync_combat_log()
	_sync_tracked_local_entities()
	_hud.refresh_territory_hud()
	_hud.refresh_resource_insights()


# --- Selection card ------------------------------------------------------------

func _selected_wrappers() -> Array:
	var wrappers: Array = []
	if _input == null or _world == null:
		return wrappers
	for raw_id: Variant in _input.get_selection():
		var wrapper: NetworkHudEntity = _world.get_entity_by_id(int(raw_id))
		if (
			wrapper != null and wrapper.is_alive() and not wrapper.is_resource_node
			and not _is_natural_bridge_wrapper(wrapper)
		):
			wrappers.append(wrapper)
	for raw_id: Variant in _input.get_livestock_selection():
		var resource: NetworkHudEntity = _world.get_resource_node_by_id(int(raw_id))
		if resource != null and resource.is_alive():
			wrappers.append(resource)
	return wrappers


func selection_wrappers() -> Array:
	return _selected_wrappers()


static func _is_natural_bridge_wrapper(wrapper: Variant) -> bool:
	if wrapper == null or typeof(wrapper) != TYPE_OBJECT or not is_instance_valid(wrapper):
		return false
	return NetworkMatchPresenter.is_natural_bridge_entry(wrapper.get("entry") as Dictionary)


func _refresh_selection_card() -> void:
	var selected: Array = _selected_wrappers()
	if selected.is_empty():
		_hud.set_selection_context({"empty": true})
		_hud.set_selection_chips([], 0)
		_hud.hide_upgrade_option()
		return
	var own_units: Array = []
	var own_buildings: Array = []
	var has_own_worker: bool = false
	for raw: Variant in selected:
		var wrapper: NetworkHudEntity = raw as NetworkHudEntity
		if wrapper == null or wrapper.owner_player_id != _local_slot:
			continue
		if wrapper.get_entity_kind() == &"unit":
			own_units.append(wrapper)
			if wrapper.is_worker():
				has_own_worker = true
		elif wrapper.get_entity_kind() == &"building":
			own_buildings.append(wrapper)
	if selected.size() > 1 and own_buildings.size() == selected.size():
		_hud.hide_upgrade_option()
		MULTI_SELECTION.apply_network_card(_hud, _world, own_buildings, _local_slot)
		return
	if own_units.size() > 1:
		_hud.hide_upgrade_option()
		_apply_multi_selection_card(own_units, has_own_worker)
		return
	var primary: NetworkHudEntity = selected[0] as NetworkHudEntity
	_hud.set_selection_chips([], 0)
	var status: String = _selection_status_text(primary)
	var counter_hint: String = _enemy_counter_hint(primary)
	if not counter_hint.is_empty():
		status = counter_hint if status.is_empty() else "%s\n%s" % [status, counter_hint]
	_hud.set_selection_context(_build_selection_context(primary, selected.size(), has_own_worker, status))
	_sync_upgrade_option(primary)


func _owner_key(owner_id: int) -> String:
	if owner_id == _local_slot:
		return "own"
	if owner_id > 0:
		return "enemy"
	return "neutral"


## Rich selection snapshot for the integrated CommandMenu (same contract as the
## single-player `SkirmishMatch._build_selection_context`).
func _build_selection_context(
	primary: NetworkHudEntity, selected_count: int, has_own_worker: bool, status: String
) -> Dictionary:
	var kind: StringName = primary.get_entity_kind()
	var kind_text: String = String(kind)
	var display_name: String = primary.get_display_name().strip_edges()
	var owner_id: int = primary.owner_player_id
	var owner_key: String = _owner_key(owner_id)
	var entity_id: int = primary.entity_id
	var definition: Variant = _entity_definition(primary)
	var icon_key: StringName = &""
	var kicker: String = "Selection"
	match kind:
		&"building":
			if definition != null:
				icon_key = StringName(str(definition.get("building_id")))
			kicker = "Your Building" if owner_key == "own" else ("Enemy Building" if owner_key == "enemy" else "Building")
		&"unit":
			if definition != null:
				icon_key = StringName(str(definition.get("unit_id")))
			if owner_key == "own" and primary.is_worker():
				kicker = "Your Worker"
			elif owner_key == "own":
				kicker = "Your Unit"
			else:
				kicker = "Enemy Unit" if owner_key == "enemy" else "Unit"
		&"resource_node":
			icon_key = StringName("resource.%s" % String(primary.resource_kind))
			kicker = "Resource Node"
	if display_name.is_empty():
		display_name = "Selection"
	if icon_key == &"":
		icon_key = &"action.focus"
	var hp_current: float = 0.0
	var hp_max: float = 0.0
	if kind == &"unit" or kind == &"building":
		hp_current = primary.get_health()
		hp_max = primary.get_max_health()
	var status_text: String = _selection_status_text(primary) if status.is_empty() else status
	var context: Dictionary = {
		"empty": false, "kind": kind_text, "owner": owner_key,
		"context_key": "%s:%d:%d" % [kind_text, entity_id, selected_count],
		"entity_id": entity_id, "icon_key": icon_key, "kicker": kicker,
		"title": display_name if selected_count <= 1 else "%s ×%d" % [display_name, selected_count],
		"hp_current": hp_current, "hp_max": hp_max,
		"health_text": _selection_health_text(primary),
		"status": status, "status_tooltip": status_text,
		"has_own_worker": has_own_worker,
		"building_id": &"", "building_entity_id": 0,
		"constructed": false, "build_progress": 0.0, "show_focus": true,
	}
	if kind == &"building":
		context["building_id"] = icon_key
		context["building_entity_id"] = entity_id
		context["constructed"] = primary.is_constructed()
		context["build_progress"] = clampf(primary.get_construction_progress(), 0.0, 1.0)
	elif kind == &"unit" and primary.is_hero():
		context.merge(SkirmishHudFormat.build_hero_rpg_context(_hero_rpg_progression(owner_id)), true)
	return context


func _hero_rpg_progression(player_id: int) -> Dictionary:
	if _world == null or not _world.has_method("get_hero_progression"):
		return {}
	var raw: Variant = _world.call("get_hero_progression", player_id)
	return raw as Dictionary if raw is Dictionary else {}


func _apply_multi_selection_card(units: Array, has_own_worker: bool = false) -> void:
	var names: Array = []
	var roles: Array = []
	var chips: Array = []
	var chip_index_by_key: Dictionary = {}
	var ids: Array[String] = []
	var total_current: float = 0.0
	var total_max: float = 0.0
	for raw: Variant in units:
		var unit: NetworkHudEntity = raw as NetworkHudEntity
		if unit == null or not is_instance_valid(unit):
			continue
		var display_name: String = unit.get_display_name().strip_edges()
		if display_name.is_empty():
			display_name = "Unit"
		names.append(display_name)
		var definition: Variant = _entity_definition(unit)
		var unit_id: StringName = &""
		var role: StringName = &""
		if definition != null:
			unit_id = StringName(str(definition.get("unit_id")))
			role = StringName(str(definition.get("role")))
		if unit.is_worker():
			role = &"worker"
		roles.append(String(role).capitalize() if role != &"" else "Unit")
		ids.append(str(unit.entity_id))
		var icon_key: StringName = unit_id
		if icon_key == &"":
			icon_key = StringName(display_name.to_lower().replace(" ", "_"))
		if chip_index_by_key.has(icon_key):
			var existing_index: int = int(chip_index_by_key[icon_key])
			var existing: Dictionary = chips[existing_index] as Dictionary
			existing["count"] = int(existing.get("count", 1)) + 1
		else:
			chip_index_by_key[icon_key] = chips.size()
			chips.append({"unit_id": icon_key, "icon_key": icon_key, "label": display_name, "count": 1})
		total_current += unit.get_health()
		total_max += unit.get_max_health()
	ids.sort()
	var title: String = SkirmishHudFormat.format_multi_selection_title(names)
	var health: String = "HP %s" % SkirmishHudFormat.format_health(total_current, total_max)
	var status: String = "%s\nRight-click ground to move all  ·  Space — Focus selection" % SkirmishHudFormat.format_role_mix(roles)
	var overflow: int = maxi(units.size() - 16, 0)
	var header_icon: StringName = &"action.focus"
	if chips.size() == 1:
		header_icon = StringName(str((chips[0] as Dictionary).get("icon_key", &"action.focus")))
	var all_workers: bool = not units.is_empty()
	for raw: Variant in units:
		var unit: NetworkHudEntity = raw as NetworkHudEntity
		if unit == null or not is_instance_valid(unit) or not unit.is_worker():
			all_workers = false
			break
	_hud.set_selection_chips(chips, overflow)
	_hud.set_selection_context({
		"empty": false, "kind": "multi", "owner": "own",
		"context_key": "multi:%s" % ",".join(ids),
		"icon_key": header_icon, "kicker": "Your Workers" if all_workers else "Your Units",
		"title": title, "hp_current": total_current, "hp_max": total_max,
		"health_text": health, "status": status, "status_tooltip": status,
		"has_own_worker": has_own_worker, "show_focus": true, "chips_overflow": overflow,
	})


func _selection_health_text(entity: NetworkHudEntity) -> String:
	var kind: StringName = entity.get_entity_kind()
	if kind != &"unit" and kind != &"building":
		return ""
	return "HP %s" % SkirmishHudFormat.format_health(entity.get_health(), entity.get_max_health())


func _selection_status_text(entity: NetworkHudEntity) -> String:
	var kind: StringName = entity.get_entity_kind()
	if kind == &"building":
		return _building_status_text(entity)
	if kind == &"unit":
		return _unit_status_text(entity)
	if kind == &"resource_node":
		return SkirmishHudFormat.format_resource_node_status(
			entity.resource_kind, entity.get_remaining(), entity.get_max_amount()
		)
	return ""


func _building_status_text(entity: NetworkHudEntity) -> String:
	var constructed: bool = entity.is_constructed()
	var progress: float = entity.get_construction_progress()
	var status: String = SkirmishHudFormat.format_building_status(constructed, progress)
	var definition: Variant = _entity_definition(entity)
	if definition == null:
		return status
	var extras: Array[String] = []
	var repair_prefix: String = ""
	if constructed:
		var field_line: String = _field_status_line(entity, definition)
		if not field_line.is_empty():
			extras.append(field_line)
		var trains: Variant = definition.get("trains")
		if trains != null and not (trains as Array).is_empty():
			var names: Array[String] = []
			for unit_id: Variant in trains as Array:
				names.append(_unit_display_name(StringName(str(unit_id))))
			extras.append("Trains: %s" % ", ".join(names))
			if _world.has_rally_point(entity.entity_id):
				extras.append("Rally point set — right-click ground to move it")
		var attack_damage: float = float(definition.get("attack_damage"))
		if attack_damage > 0.0:
			extras.append("Defense %d dmg" % int(round(attack_damage)))
		var heal: float = float(definition.get("heal_per_second"))
		if heal > 0.0:
			extras.append("Heals %d/s" % int(round(heal)))
		if entity.owner_player_id == _local_slot and definition is BuildingDefinition:
			var host_id: StringName = (definition as BuildingDefinition).building_id
			if GarrisonCatalog.is_host(host_id):
				var garrison_state: Dictionary = _world.get_garrison_state(entity.entity_id)
				if not garrison_state.is_empty():
					extras.append(GarrisonAlarmRules.format_hud_status(garrison_state))
			if RepairRules.is_damaged(entity.get_health(), entity.get_max_health()):
				if entity.is_repairing():
					repair_prefix = "Repairing — %d HP left" % int(ceilf(entity.get_repair_remaining_hp()))
				else:
					repair_prefix = "Damaged — select Workers to repair"
	else:
		extras.append("Right-click with Workers to help build")
	if not repair_prefix.is_empty():
		var body: String = status
		if not extras.is_empty():
			body = "%s  ·  %s" % [status, "  ·  ".join(extras)]
		return "%s\n%s" % [repair_prefix, body]
	if extras.is_empty():
		return status
	return "%s\n%s" % [status, "  ·  ".join(extras)]


func _field_status_line(_entity: NetworkHudEntity, definition: Variant) -> String:
	if definition == null or not definition.has_method("is_field") or not bool(definition.call("is_field")):
		return ""
	var capacity: int = int(definition.get("field_food_capacity"))
	return "Field: %d/%d food  ·  Right-click with Workers to tend" % [capacity, capacity]


func _unit_status_text(entity: NetworkHudEntity) -> String:
	if entity.is_worker():
		var task: StringName = entity.get_worker_task()
		var worker_status: String = SkirmishHudFormat.format_worker_status(task, &"", 0)
		return worker_status
	var definition: Variant = _entity_definition(entity)
	var role: StringName = &""
	if definition != null:
		role = StringName(str(definition.get("role")))
	var task_name: StringName = entity.get_worker_task()
	var status: String = SkirmishHudFormat.format_role_status(role, task_name == &"attack")
	if definition != null and bool(definition.get("can_convert")):
		return "%s\nConvert — Ready" % status
	if entity.is_hero():
		var lines: Array[String] = SkirmishHudFormat.format_hero_progression_lines(
			_hero_rpg_progression(entity.owner_player_id)
		)
		if not lines.is_empty():
			status = "%s\n%s" % [status, "\n".join(lines)]
	var cargo_line: String = _ship_cargo_status_text(entity, definition)
	if not cargo_line.is_empty():
		status = "%s\n%s" % [status, cargo_line]
	return status


func _ship_cargo_status_text(entity: NetworkHudEntity, definition: Variant) -> String:
	if definition == null or StringName(str(definition.get("movement_domain"))) != &"naval":
		return ""
	var capacity: int = _world.get_ship_transport_capacity(entity.entity_id)
	if capacity <= 0:
		return ""
	var passengers: int = _world.get_ship_passenger_count(entity.entity_id)
	var line: String = SkirmishHudFormat.format_ship_cargo_line(passengers, capacity)
	if int(definition.get("transport_capacity")) > 0:
		line = "Troop transport  ·  %s" % line
	if entity.owner_player_id == _local_slot:
		var instruction: String = SkirmishHudFormat.format_ship_transport_instruction(passengers)
		if not instruction.is_empty():
			line = "%s\n%s" % [line, instruction]
	return line


## Replicates the local match queue-strip feed from the synchronized own-unit
## order queue + a formation highlight derived from the local preference (or
## definition defaults when no preference was chosen this session).
func _sync_order_queue_strip() -> void:
	if _hud == null or _world == null or _input == null:
		return
	if _match_over:
		_hud.set_order_queue_entries([], "")
		return
	var selected_units: Array[NetworkHudEntity] = []
	for raw_id: Variant in _input.get_selection():
		var wrapper: NetworkHudEntity = _world.get_entity_by_id(int(raw_id))
		if wrapper == null or not wrapper.is_alive() or wrapper.is_resource_node:
			continue
		if wrapper.get_entity_kind() != &"unit" or wrapper.owner_player_id != _local_slot:
			continue
		selected_units.append(wrapper)
	if selected_units.is_empty():
		_hud.set_order_queue_entries([], "")
		return
	selected_units.sort_custom(func(a: NetworkHudEntity, b: NetworkHudEntity) -> bool:
		return a.entity_id < b.entity_id
	)
	_hud.set_current_formation(_formation_highlight(selected_units))
	for unit: NetworkHudEntity in selected_units:
		var queue: Array[Dictionary] = _world.get_order_queue(unit.entity_id)
		if queue.is_empty():
			continue
		var enriched: Array[Dictionary] = []
		for raw_entry: Dictionary in queue:
			var entry: Dictionary = raw_entry.duplicate(true)
			if StringName(str(entry.get("type", &""))) == &"attack":
				var target_id: int = int(entry.get("target_id", 0))
				var target: NetworkHudEntity = _world.get_entity_by_id(target_id)
				if target != null and target.is_alive():
					entry["target_label"] = target.get_display_name()
			enriched.append(entry)
		_hud.set_order_queue_entries(enriched, unit.get_display_name())
		return
	_hud.set_order_queue_entries([], "")


func _formation_highlight(selected_units: Array[NetworkHudEntity]) -> StringName:
	var preference: StringName = _input.get_formation_preference()
	if FormationRules.is_valid(preference):
		return FormationRules.normalize(preference)
	var counts: Dictionary = {}
	var best: StringName = FormationRules.DEFAULT_FORMATION
	var best_count: int = 0
	for unit: NetworkHudEntity in selected_units:
		var formation: StringName = FormationRules.get_preferred_formation(_entity_definition(unit))
		var count: int = int(counts.get(formation, 0)) + 1
		counts[formation] = count
		if count > best_count:
			best = formation
			best_count = count
	return best


func _enemy_counter_hint(entity: NetworkHudEntity) -> String:
	if _counter_hints == null or entity == null or not is_instance_valid(entity):
		return ""
	if not _world.is_hostile(int(entity.owner_player_id), _local_slot):
		return ""
	var kind: StringName = entity.get_entity_kind()
	if kind != &"unit" and kind != &"building":
		return ""
	var definition: Variant = _entity_definition(entity)
	if definition == null:
		return ""
	var unlocked: Array[StringName] = _world.get_unlocked_unit_ids(_local_slot)
	if unlocked.is_empty():
		return ""
	var definition_id: String = str(definition.get("unit_id")) if kind == &"unit" else str(definition.get("building_id"))
	var cache_key: String = "%d|%s|%d" % [entity.entity_id, definition_id, unlocked.size()]
	if cache_key == _counter_hint_cache_key:
		return _counter_hint_cache_text
	var counters: Array[Dictionary] = _counter_hints.get_counter_units(definition, unlocked)
	var names: Array[String] = []
	for counter: Dictionary in counters:
		var display_name: String = str(counter.get("display_name", "")).strip_edges()
		if display_name.is_empty() or names.has(display_name):
			continue
		names.append(display_name)
		if names.size() >= 3:
			break
	var text: String = "" if names.is_empty() else "Counter with: %s" % ", ".join(names)
	_counter_hint_cache_key = cache_key
	_counter_hint_cache_text = text
	return text


func _entity_definition(entity: Variant) -> Variant:
	if entity != null and typeof(entity) == TYPE_OBJECT and is_instance_valid(entity) and entity.has_method("get_definition"):
		return entity.call("get_definition")
	return null


func _unit_display_name(unit_id: StringName) -> String:
	var definition: UnitDefinition = _world.get_unit_definition(unit_id)
	if definition != null and not definition.display_name.strip_edges().is_empty():
		return definition.display_name
	return SkirmishHudFormat.humanize_unit_id(unit_id)


func _building_display_name(building_id: StringName) -> String:
	var definition: BuildingDefinition = _world.get_building_definition(building_id)
	if definition != null and not definition.display_name.strip_edges().is_empty():
		return definition.display_name
	return String(SkirmishHudFormat.BUILDING_DISPLAY_NAMES.get(building_id, String(building_id)))


# --- Upgrade option ------------------------------------------------------------

func _sync_upgrade_option(primary: Variant) -> void:
	if _match_over or primary == null or typeof(primary) != TYPE_OBJECT or not is_instance_valid(primary):
		_hud.hide_upgrade_option()
		return
	var entity: NetworkHudEntity = primary as NetworkHudEntity
	if entity == null or entity.get_entity_kind() != &"building" or entity.owner_player_id != _local_slot:
		_hud.hide_upgrade_option()
		return
	var options: Array[Dictionary] = _world.get_upgrade_options(entity.entity_id, _local_slot)
	if options.is_empty():
		_hud.hide_upgrade_option()
		return
	_hud.show_upgrade_options(
		entity.entity_id, options, entity.is_upgrading(),
		entity.get_upgrade_progress(), entity.get_upgrade_target_id()
	)


# --- Train panel ---------------------------------------------------------------

func _sync_train_panel(force: bool) -> void:
	var building: NetworkHudEntity = null
	if _input != null and not _match_over:
		var selected: Array = _selected_wrappers()
		if selected.size() == 1:
			var candidate: NetworkHudEntity = selected[0] as NetworkHudEntity
			if candidate != null and candidate.get_entity_kind() == &"building" \
					and candidate.owner_player_id == _local_slot and candidate.is_constructed():
				building = candidate
	var signature: String = "0"
	if building != null:
		signature = "%d:%s" % [building.entity_id, str(building.is_constructed())]
	if force or signature != _train_panel_signature or building != _selected_building_for_train:
		_train_panel_signature = signature
		_selected_building_for_train = building
		_hud.show_train_options(building)
	if building == null:
		return
	_hud.update_training_queue(
		_world.get_production_queue_entries(building.entity_id),
		_world.get_production_progress(building.entity_id)
	)


# --- Build hint ----------------------------------------------------------------

func _update_build_hint() -> void:
	var worker_count: int = 0
	if _input != null and not _match_over:
		for raw_id: Variant in _input.get_selection():
			var wrapper: NetworkHudEntity = _world.get_entity_by_id(int(raw_id))
			if wrapper != null and wrapper.owner_player_id == _local_slot and wrapper.is_worker():
				worker_count += 1
	_hud.set_build_menu_available(not _match_over and worker_count > 0)
	var placing: bool = _input != null and _input.is_placing()
	_hud.set_build_mode_active(_input.get_placement_building_id() if placing else &"")
	if _match_over:
		_hud.set_build_hint("Match complete.")
		return
	if placing:
		var building_id: StringName = _input.get_placement_building_id()
		var definition: BuildingDefinition = _world.get_building_definition(building_id)
		var cost_text: String = "Free"
		if definition != null:
			cost_text = SkirmishHudFormat.format_cost(definition.get_cost())
		var reason_text: String = ""
		if not _input.is_placement_valid() and _input.get_placement_reason() != &"":
			reason_text = "  ·  %s" % String(_input.get_placement_reason()).replace("_", " ")
		var instruction: String = "free placement · left-click valid ground · hold right mouse + drag, Shift+Q/E or wheel to rotate · tap right-click / Esc cancels · walls/gates/towers auto-snap"
		if _input.is_placement_wall_line():
			instruction = "free placement · left-click to add wall/bridge/ditch line segments · hold right mouse + drag, Shift+Q/E or wheel to rotate · tap right-click / Enter sends · Esc cancels · walls/gates/towers auto-snap"
		_hud.set_build_hint("Placing %s (%s) — %s%s  ·  Workers ready: %d" % [
			_building_display_name(building_id), cost_text, instruction, reason_text, worker_count,
		])
		return
	if worker_count > 0:
		_hud.set_build_hint("Workers ready: %d — pick a building to place." % worker_count)
	else:
		_hud.set_build_hint("Select a Worker, then choose a building to place.")


# --- Worker specialize + drill panel -------------------------------------------

func first_selected_own_worker() -> NetworkHudEntity:
	if _input == null:
		return null
	for raw_id: Variant in _input.get_selection():
		var wrapper: NetworkHudEntity = _world.get_entity_by_id(int(raw_id))
		if wrapper != null and wrapper.owner_player_id == _local_slot and wrapper.is_worker():
			return wrapper
	return null


func _collect_specialize_options(_worker: NetworkHudEntity) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for spec_id: StringName in _world.get_worker_specialization_ids():
		var definition: WorkerSpecializationDefinition = _world.get_worker_specialization_definition(spec_id)
		if definition == null or definition.display_name.strip_edges().is_empty():
			continue
		options.append({
			"spec_id": spec_id, "display_name": definition.display_name,
			"description": definition.description,
			"bonus_summary": definition.get_bonus_summary(),
			"drawback_summary": definition.get_drawback_summary(),
			"cost": definition.get_cost().duplicate(),
		})
	return options


func _collect_drill_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for raw: Variant in _world.get_buildings(_local_slot):
		var building: NetworkHudEntity = raw as NetworkHudEntity
		if building == null or not building.is_alive() or not building.is_constructed():
			continue
		var definition: Variant = building.get_definition()
		if not (definition is BuildingDefinition):
			continue
		var building_def: BuildingDefinition = definition as BuildingDefinition
		for unit_id: StringName in building_def.trains:
			var unit_def: UnitDefinition = _world.get_unit_definition(unit_id)
			# Only distinct land worker-type targets are valid drill options.
			if unit_def == null or not unit_def.is_worker() or unit_def.is_naval():
				continue
			if unit_id == &"unit.worker":
				continue
			options.append({
				"building_entity_id": building.entity_id,
				"building_id": building_def.building_id,
				"building_name": building_def.display_name,
				"unit_id": unit_id, "unit_name": unit_def.display_name,
				"cost": _world.get_drill_cost(unit_id),
				"time": _world.get_drill_time(unit_id),
			})
	return options


func _sync_worker_panel(force: bool) -> void:
	var worker: NetworkHudEntity = null if _match_over else first_selected_own_worker()
	if worker == null:
		if force or _worker_panel_signature != "0":
			_worker_panel_signature = "0"
			_hud.show_worker_actions([], [])
		return
	var spec_options: Array[Dictionary] = _collect_specialize_options(worker)
	var drill_options: Array[Dictionary] = _collect_drill_options()
	var parts: Array[String] = ["w%d" % worker.entity_id]
	for option: Dictionary in spec_options:
		parts.append("s:%s:%s" % [str(option.get("spec_id", &"")), str(option.get("display_name", ""))])
	for option: Dictionary in drill_options:
		parts.append("d:%d:%s" % [int(option.get("building_entity_id", 0)), str(option.get("unit_id", &""))])
	var signature: String = "|".join(parts)
	if force or signature != _worker_panel_signature:
		_worker_panel_signature = signature
		_hud.show_worker_actions(spec_options, drill_options)


# --- Age + research + combat log -----------------------------------------------

func _sync_progression() -> void:
	if _hud == null:
		return
	var current_age: AgeDefinition = _world.get_current_age_definition(_local_slot)
	var next_age: AgeDefinition = _world.get_next_age_definition(_local_slot)
	var current_age_id: StringName = current_age.age_id if current_age != null else &"age.outpost"
	var current_age_name: String = current_age.display_name if current_age != null else "Outpost Age"
	var next_age_name: String = next_age.display_name.strip_edges() if next_age != null else ""
	var next_age_id: StringName = next_age.age_id if next_age != null else &""
	var advancing: bool = _world.is_advancing_age(_local_slot)
	var progress: float = _world.get_age_advance_progress(_local_slot)
	var remaining: float = _world.get_age_advance_remaining(_local_slot)
	var cost: Dictionary = _world.get_age_advance_cost(_local_slot)
	var cost_text: String = SkirmishHudFormat.format_cost(cost) if next_age != null else ""
	var can_raw: Dictionary = _world.can_advance_age(_local_slot)
	var can_advance: bool = bool(can_raw.get("ok", false))
	var reason: StringName = StringName(String(can_raw.get("reason", &"ok")))
	var block_text: String = ""
	if not can_advance and next_age != null and not advancing:
		block_text = _age_block_text(reason, next_age)
	var host_building_id: StringName = next_age.host_building_id if next_age != null else &""
	_hud.update_age_status({
		"current_age_id": current_age_id, "current_age_name": current_age_name,
		"next_age_id": next_age_id, "next_age_name": next_age_name,
		"advancing": advancing, "progress": progress, "remaining": remaining,
		"cost": cost, "cost_text": cost_text, "can_advance": can_advance,
		"block_reason_text": block_text, "advance_visible": next_age != null,
		"host_building_id": host_building_id,
	})
	_sync_research_snapshot(current_age_name, next_age_name, advancing, progress, remaining, cost_text, can_advance, block_text)


func _age_block_text(reason: StringName, next_age: AgeDefinition) -> String:
	match reason:
		&"not_enough_resources":
			return "Not enough resources"
		&"missing_building":
			if not next_age.required_buildings.is_empty():
				var names: Array[String] = []
				for building_id: StringName in next_age.required_buildings:
					names.append(_building_display_name(building_id))
				return "Requires %s" % ", ".join(names)
			return "Required building missing"
		&"already_advancing":
			return "Already advancing"
		&"max_age":
			return "Highest age reached"
	return SkirmishHudFormat.describe_reason(reason).trim_suffix(".")


func _research_block_text(reason: StringName, tech_id: StringName, definition: TechnologyDefinition) -> String:
	match reason:
		&"missing_building":
			if definition != null and definition.required_building != &"":
				return "Requires %s" % _building_display_name(definition.required_building)
			return "Required building missing"
		&"missing_prerequisite":
			if definition != null and not definition.prerequisite_techs.is_empty():
				var names: Array[String] = []
				for prerequisite: StringName in definition.prerequisite_techs:
					var prereq_def: TechnologyDefinition = _world.get_technology_definition(prerequisite)
					names.append(prereq_def.display_name if prereq_def != null else String(prerequisite))
				return "Requires %s" % ", ".join(names)
			return "Prerequisites not met"
		&"age_locked":
			var unlocking_age: AgeDefinition = _world.get_unlocking_age_definition(tech_id)
			if unlocking_age != null and not unlocking_age.display_name.strip_edges().is_empty():
				return "Requires %s" % unlocking_age.display_name.strip_edges()
			return "Requires a later age"
	return SkirmishHudFormat.describe_reason(reason).trim_suffix(".")


func _sync_research_snapshot(
	current_age_name: String, next_age_name: String, age_advancing: bool,
	age_progress: float, age_remaining: float, cost_text: String, can_advance: bool, age_block_text: String
) -> void:
	var age_status: String = "Current age: %s" % current_age_name
	if age_advancing:
		age_status += "  ·  Advancing to %s — %d%% (%ds left)" % [
			next_age_name if not next_age_name.is_empty() else "next age",
			int(round(age_progress * 100.0)), int(ceil(age_remaining)),
		]
	elif next_age_name.is_empty():
		age_status += "  ·  Highest age reached."
	else:
		age_status += "  ·  Next: %s (%s)" % [next_age_name, cost_text if not cost_text.is_empty() else "free"]
		if not can_advance and not age_block_text.is_empty():
			age_status += "  ·  %s" % age_block_text
	var researched: Array[StringName] = _world.get_researched_technologies(_local_slot)
	var active_id: StringName = _world.get_active_research(_local_slot)
	var active_progress: float = _world.get_research_progress(_local_slot)
	var active_remaining: float = _world.get_research_remaining(_local_slot)
	var active_name: String = ""
	var entries: Array[Dictionary] = []
	for tech_id: StringName in _world.get_technology_ids():
		var definition: TechnologyDefinition = _world.get_technology_definition(tech_id)
		if definition == null:
			continue
		var display_name: String = definition.display_name.strip_edges()
		if display_name.is_empty():
			display_name = String(tech_id)
		var age_def: AgeDefinition = _world.get_unlocking_age_definition(tech_id)
		var entry_age_name: String = "Other"
		var age_order: int = 99
		if age_def != null:
			if not age_def.display_name.strip_edges().is_empty():
				entry_age_name = age_def.display_name.strip_edges()
			age_order = age_def.order
		var cost_dict: Dictionary = definition.get_cost()
		var status: StringName = &"locked"
		var status_text: String = ""
		if researched.has(tech_id):
			status = &"researched"
			status_text = "Researched"
		elif tech_id == active_id:
			status = &"active"
			status_text = "Researching — %d%% (%ds left)" % [
				int(round(active_progress * 100.0)), int(ceil(active_remaining)),
			]
			active_name = display_name
		else:
			var can_raw: Dictionary = _world.can_research(_local_slot, tech_id)
			if bool(can_raw.get("ok", false)):
				status = &"available"
				status_text = "Available — click to research"
			else:
				status = &"locked"
				var reason: StringName = StringName(String(can_raw.get("reason", &"locked")))
				status_text = _research_block_text(reason, tech_id, definition)
		entries.append({
			"tech_id": tech_id, "display_name": display_name,
			"description": definition.description.strip_edges(),
			"cost": cost_dict.duplicate(), "cost_text": SkirmishHudFormat.format_compact_cost(cost_dict),
			"status": status, "status_text": status_text,
			"host_building_id": _world.get_technology_host_building_id(tech_id),
			"age_name": entry_age_name, "age_order": age_order,
			"tier": definition.tier, "icon_key": tech_id,
		})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ah: String = str(a.get("host_building_id", &""))
		var bh: String = str(b.get("host_building_id", &""))
		if ah != bh:
			return ah < bh
		var aa: int = int(a.get("age_order", 99))
		var ba: int = int(b.get("age_order", 99))
		if aa != ba:
			return aa < ba
		var at: int = int(a.get("tier", 1))
		var bt: int = int(b.get("tier", 1))
		if at != bt:
			return at < bt
		return String(a.get("tech_id", &"")) < String(b.get("tech_id", &""))
	)
	_hud.update_research_snapshot({
		"age_status_text": age_status, "active_id": active_id, "active_name": active_name,
		"active_progress": active_progress, "active_remaining": active_remaining, "entries": entries,
	})


## Appends one line to the shared combat log panel (newest kept by the HUD).
func add_combat_entry(text: String, category: StringName = &"general") -> void:
	var clean: String = text.strip_edges()
	if clean.is_empty():
		return
	_combat_entries.append({"text": clean, "category": category})
	while _combat_entries.size() > HUD_MAX_COMBAT_LOG_ENTRIES:
		_combat_entries.pop_front()
	_sync_combat_log()


func _sync_combat_log() -> void:
	if _hud == null:
		return
	_hud.update_combat_log(_combat_entries)


## Tracks presentation stats from reliable events for the result panel.
func note_event(event: Dictionary) -> void:
	var event_type: StringName = event.get("type", &"") as StringName
	var owner_id: int = int(event.get("owner", 0))
	match event_type:
		&"unit_trained":
			if owner_id == _local_slot:
				_stats["units_trained"] = int(_stats.get("units_trained", 0)) + 1
				_track_local_entity(int(event.get("entity_id", 0)), &"unit")
		&"building_completed":
			if owner_id == _local_slot:
				_stats["buildings_built"] = int(_stats.get("buildings_built", 0)) + 1
				_track_local_entity(int(event.get("entity_id", 0)), &"building")
		&"building_placed":
			if owner_id == _local_slot:
				_track_local_entity(int(event.get("entity_id", 0)), &"building")
		&"hero_spawned":
			if owner_id == _local_slot:
				# The simulation connects after start_match, so the initial hero
				# spawn is never signalled; every received event is a paid recall.
				_stats["heroes_recalled"] = int(_stats.get("heroes_recalled", 0)) + 1
				_track_local_entity(int(event.get("entity_id", 0)), &"unit")
		&"unit_converted":
			var converted_id: int = int(event.get("entity_id", 0))
			if int(event.get("to_owner", 0)) == _local_slot:
				_track_local_entity(converted_id, &"unit")
			elif int(event.get("from_owner", 0)) == _local_slot:
				_tracked_local_entities.erase(converted_id)
		&"entity_removed":
			var kind: StringName = _consume_removed_local_kind(int(event.get("entity_id", 0)))
			if kind == &"unit":
				_stats["units_lost"] = int(_stats.get("units_lost", 0)) + 1
			elif kind == &"building":
				_stats["buildings_lost"] = int(_stats.get("buildings_lost", 0)) + 1


func _sync_tracked_local_entities() -> void:
	if _world == null:
		return
	for raw_id: Variant in _tracked_local_entities.keys():
		var tracked_id: int = int(raw_id)
		var existing: NetworkHudEntity = _world.get_entity_by_id(tracked_id)
		if existing != null and is_instance_valid(existing) and existing.owner_player_id != _local_slot:
			_tracked_local_entities.erase(tracked_id)
	for raw: Variant in _world.get_units(_local_slot):
		var unit: NetworkHudEntity = raw as NetworkHudEntity
		if unit != null and is_instance_valid(unit):
			_track_local_entity(unit.entity_id, &"unit")
	for raw: Variant in _world.get_buildings(_local_slot):
		var building: NetworkHudEntity = raw as NetworkHudEntity
		if building != null and is_instance_valid(building):
			_track_local_entity(building.entity_id, &"building")


func _track_local_entity(entity_id: int, kind: StringName) -> void:
	if entity_id <= 0 or (kind != &"unit" and kind != &"building"):
		return
	_tracked_local_entities[entity_id] = kind


func _consume_removed_local_kind(entity_id: int) -> StringName:
	if entity_id <= 0:
		return &""
	var tracked_kind: StringName = _tracked_local_entities.get(entity_id, &"") as StringName
	_tracked_local_entities.erase(entity_id)
	if _world != null:
		var wrapper: NetworkHudEntity = _world.get_entity_by_id(entity_id)
		if wrapper != null and is_instance_valid(wrapper):
			if wrapper.owner_player_id != _local_slot or wrapper.is_resource_node:
				return &""
			var wrapper_kind: StringName = wrapper.get_entity_kind()
			if wrapper_kind == &"unit" or wrapper_kind == &"building":
				return wrapper_kind
	return tracked_kind if (tracked_kind == &"unit" or tracked_kind == &"building") else &""


## Builds the rich result snapshot consumed by [MatchResultModel] through
## [method SkirmishHud.show_match_result].
func build_result_snapshot(
	winner_player_id: int, winner_team_id: int, reason: StringName, elapsed_seconds: float = -1.0
) -> Dictionary:
	return RESULT_RULES.build_result_snapshot(
		_world, _local_slot, _stats, winner_player_id, winner_team_id, reason, elapsed_seconds
	)
