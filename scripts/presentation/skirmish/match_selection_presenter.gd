class_name MatchSelectionPresenter
extends RefCounted
## Builds the HUD selection card, status lines and contextual Upgrade/counter
## hints from duck-typed world reads. Presentation-only; never mutates gameplay.
## Keeps the last enemy-counter cache key so affordability refreshes stay cheap.

const QUERIES: GDScript = preload("res://scripts/presentation/skirmish/match_presentation_queries.gd")
const WORKER_PANEL: GDScript = preload("res://scripts/presentation/skirmish/match_worker_panel_presenter.gd")
const MULTI_SELECTION: GDScript = preload("res://scripts/presentation/skirmish/hud_multi_selection_presenter.gd")

var _counter_hint_cache_key: String = ""
var _counter_hint_cache_text: String = ""


static func _is_natural_feature(entity: Variant) -> bool:
	if entity == null or typeof(entity) != TYPE_OBJECT or not is_instance_valid(entity):
		return false
	return entity.has_method("is_natural_feature") and bool(entity.call("is_natural_feature"))


func invalidate_counter_cache() -> void:
	_counter_hint_cache_key = ""


func refresh_selection_card(
	hud: SkirmishHud,
	world: Object,
	selection: SkirmishSelection,
	match_over: bool,
	counter_hints: CounterHintProvider,
	local_player_id: int,
	enemy_player_id: int
) -> void:
	if hud == null:
		return
	if selection == null:
		hud.set_selection_context({"empty": true})
		hud.set_selection_chips([], 0)
		hud.hide_upgrade_option()
		return
	var selected: Array = selection.get_selected()
	if selected.size() == 1 and _is_natural_feature(selected[0]):
		selected.clear()
	if selected.is_empty():
		hud.set_selection_context({"empty": true})
		hud.set_selection_chips([], 0)
		hud.hide_upgrade_option()
		return
	var own_units: Array = selection.get_owned_units(local_player_id)
	var own_worker_ids: Array = selection.get_owned_worker_ids(local_player_id)
	var has_own_worker: bool = not own_worker_ids.is_empty()
	var own_buildings: Array = selection.get_owned_buildings(local_player_id)
	if selected.size() > 1 and own_buildings.size() == selected.size():
		hud.hide_upgrade_option()
		MULTI_SELECTION.apply_local_card(hud, world, own_buildings, local_player_id)
		return
	if own_units.size() > 1:
		hud.hide_upgrade_option()
		apply_multi_selection_card(hud, world, own_units, has_own_worker, local_player_id)
		return
	var primary: Variant = selected[0]
	hud.set_selection_chips([], 0)
	var status: String = selection_status_text(world, primary, local_player_id)
	var counter_hint: String = enemy_counter_hint(
		world, counter_hints, primary, local_player_id, enemy_player_id
	)
	if not counter_hint.is_empty():
		status = counter_hint if status.is_empty() else "%s\n%s" % [status, counter_hint]
	hud.set_selection_context(build_selection_context(
		world, primary, selected.size(), has_own_worker, status,
		local_player_id, enemy_player_id
	))
	sync_upgrade_option(hud, world, match_over, primary, local_player_id)


## Rich selection snapshot for the integrated CommandMenu. `context_key`
## changes only when the selected entity/group changes, so the menu keeps its
## active tab/page across affordability refreshes.
func build_selection_context(
	world: Object,
	primary: Variant,
	selected_count: int,
	has_own_worker: bool,
	status: String,
	local_player_id: int,
	enemy_player_id: int
) -> Dictionary:
	var kind: StringName = StringName(str(primary.call("get_entity_kind")))
	var kind_text: String = String(kind)
	var display_name: String = str(primary.call("get_display_name")).strip_edges()
	var owner_id: int = int(primary.get("owner_player_id"))
	var owner_key: String = "neutral"
	if owner_id == local_player_id:
		owner_key = "own"
	elif owner_id == enemy_player_id:
		owner_key = "enemy"
	var entity_id: int = int(primary.get("entity_id"))
	var definition: Variant = QUERIES.entity_definition(primary)
	var icon_key: StringName = &""
	var kicker: String = "Selection"
	match kind:
		&"building":
			if definition != null:
				icon_key = StringName(str(definition.get("building_id")))
			kicker = (
				"Your Building" if owner_key == "own"
				else ("Enemy Building" if owner_key == "enemy" else "Building")
			)
		&"unit":
			if definition != null:
				icon_key = StringName(str(definition.get("unit_id")))
			if (
				owner_key == "own" and primary.has_method("is_worker")
				and bool(primary.call("is_worker"))
			):
				kicker = "Your Worker"
			elif owner_key == "own":
				kicker = "Your Unit"
			else:
				kicker = "Enemy Unit" if owner_key == "enemy" else "Unit"
		&"resource_node":
			var resource_kind: StringName = StringName(str(primary.get("resource_kind")))
			icon_key = StringName("resource.%s" % String(resource_kind))
			kicker = "Resource Node"
	if display_name.is_empty():
		display_name = "Selection"
	if icon_key == &"":
		icon_key = &"action.focus"
	var hp_current: float = 0.0
	var hp_max: float = 0.0
	if kind == &"unit" or kind == &"building":
		hp_current = float(primary.call("get_health"))
		hp_max = float(primary.call("get_max_health"))
	var health_text: String = selection_health_text(primary)
	var context: Dictionary = {
		"empty": false,
		"kind": kind_text,
		"owner": owner_key,
		"context_key": "%s:%d:%d" % [kind_text, entity_id, selected_count],
		"entity_id": entity_id,
		"icon_key": icon_key,
		"kicker": kicker,
		"title": display_name if selected_count <= 1 else "%s ×%d" % [display_name, selected_count],
		"hp_current": hp_current,
		"hp_max": hp_max,
		"health_text": health_text,
		"status": status,
		"status_tooltip": status,
		"has_own_worker": has_own_worker,
		"building_id": &"",
		"building_entity_id": 0,
		"constructed": false,
		"build_progress": 0.0,
		"show_focus": true,
	}
	if kind == &"building":
		var constructed: bool = bool(primary.call("is_constructed"))
		context["building_id"] = icon_key
		context["building_entity_id"] = entity_id
		context["constructed"] = constructed
		context["build_progress"] = clampf(
			float(primary.call("get_construction_progress")), 0.0, 1.0
		)
	elif kind == &"unit" and is_hero_entity(world, primary):
		var progression: Dictionary = hero_rpg_progression_for_player(world, owner_id)
		context.merge(SkirmishHudFormat.build_hero_rpg_context(progression), true)
	if (
		kind == &"unit" and owner_key == "own" and not bool(primary.call("is_worker"))
		and world_supports_stances(world)
	):
		context["stance_supported"] = true
		context["unit_stance"] = unit_stance(world, primary)
		context["stance_mixed"] = false
	return context


func sync_upgrade_option(
	hud: SkirmishHud,
	world: Object,
	match_over: bool,
	primary: Variant,
	local_player_id: int
) -> void:
	# Compute first, then show/hide once: toggling visibility every HUD refresh
	# would drop hover/press state on the Upgrade button mid-click.
	if hud == null:
		return
	if match_over or primary == null or typeof(primary) != TYPE_OBJECT or not is_instance_valid(primary):
		hud.hide_upgrade_option()
		return
	if StringName(str(primary.call("get_entity_kind"))) != &"building":
		hud.hide_upgrade_option()
		return
	if int(primary.get("owner_player_id")) != local_player_id:
		hud.hide_upgrade_option()
		return
	var entity_id: int = int(primary.get("entity_id"))
	var upgrading: bool = primary.has_method("is_upgrading") and bool(primary.call("is_upgrading"))
	var upgrade_progress: float = 0.0
	if primary.has_method("get_upgrade_progress"):
		upgrade_progress = float(primary.call("get_upgrade_progress"))
	if world != null and is_instance_valid(world) and world.has_method(&"get_upgrade_options"):
		var options_raw: Variant = QUERIES.world_call(
			world, &"get_upgrade_options", [entity_id, local_player_id]
		)
		if options_raw is Array and not (options_raw as Array).is_empty():
			var active_target_id: StringName = &""
			if primary.has_method("get_upgrade_target_id"):
				active_target_id = StringName(str(primary.call("get_upgrade_target_id")))
			hud.show_upgrade_options(
				entity_id, options_raw as Array, upgrading, upgrade_progress, active_target_id
			)
			return
	var target: Variant = QUERIES.world_call(world, &"get_upgrade_target_definition", [entity_id])
	if target == null:
		hud.hide_upgrade_option()
		return
	var target_name: String = str(target.get("display_name")).strip_edges()
	if target_name.is_empty():
		target_name = "Upgrade"
	var target_id: StringName = StringName(str(target.get("building_id")))
	var cost_raw: Variant = QUERIES.world_call(world, &"get_upgrade_cost", [entity_id])
	var cost: Dictionary = cost_raw as Dictionary if cost_raw is Dictionary else {}
	if cost.is_empty() and target.has_method("get_cost"):
		var target_cost: Variant = target.call("get_cost")
		if target_cost is Dictionary:
			cost = target_cost as Dictionary
	var upgrade_time: float = -1.0
	var time_raw: Variant = QUERIES.world_call(world, &"get_upgrade_time", [entity_id])
	if time_raw is float or time_raw is int:
		upgrade_time = maxf(float(time_raw), 0.0)
	var reason_text: String = ""
	if not upgrading:
		var validation_raw: Variant = QUERIES.world_call(
			world, &"can_upgrade_building", [local_player_id, entity_id]
		)
		if validation_raw is Dictionary and not bool((validation_raw as Dictionary).get("ok", false)):
			var reason: StringName = StringName(str(
				(validation_raw as Dictionary).get("reason", &"")
			))
			reason_text = SkirmishHudFormat.describe_reason(reason)
	hud.show_upgrade_option(
		entity_id, target_name, cost, upgrading, upgrade_progress, reason_text, target_id, upgrade_time
	)


## True when the authoritative world exposes the stance request/read pair.
static func world_supports_stances(world: Object) -> bool:
	return SkirmishStanceUi.world_supports_stances(world)


## Current stance of [param entity] via the world read API (&"" when absent).
static func unit_stance(world: Object, entity: Variant) -> StringName:
	if entity == null or typeof(entity) != TYPE_OBJECT or not is_instance_valid(entity):
		return &""
	if not world_supports_stances(world):
		return &""
	var raw: Variant = QUERIES.world_call(world, &"get_unit_stance", [int(entity.get("entity_id"))])
	if raw is StringName or raw is String:
		var stance: StringName = StringName(str(raw))
		if CombatStance.is_valid(stance):
			return stance
	return &""


## Shared morale resolver lookup for status text and state token.
static func _morale_resolver(world: Object, entity: Variant) -> Variant:
	if entity == null or typeof(entity) != TYPE_OBJECT or not is_instance_valid(entity):
		return null
	if world == null or not is_instance_valid(world):
		return null
	if not world.has_method("is_combat_morale_enabled") or not bool(
		world.call("is_combat_morale_enabled")
	):
		return null
	if not world.has_method("get_combat_resolver"):
		return null
	var resolver: Variant = world.call("get_combat_resolver")
	if resolver == null or typeof(resolver) != TYPE_OBJECT or not is_instance_valid(resolver):
		return null
	var unit_id: int = int(entity.get("entity_id"))
	if resolver.has_method("has_unit") and not bool(resolver.call("has_unit", unit_id)):
		return null
	return resolver


## Morale status line for [param entity] ("" when morale is disabled/untracked).
static func morale_status_text(world: Object, entity: Variant) -> String:
	var resolver: Variant = _morale_resolver(world, entity)
	if resolver == null:
		return ""
	var unit_id: int = int(entity.get("entity_id"))
	var morale: float = MoraleRules.DEFAULT_MORALE
	if resolver.has_method("get_morale"):
		morale = float(resolver.call("get_morale", unit_id))
	var state: StringName = MoraleRules.STATE_STEADY
	if resolver.has_method("get_morale_state"):
		state = StringName(str(resolver.call("get_morale_state", unit_id)))
	return SkirmishHudFormat.format_morale_line(morale, state)


## Morale state token for [param entity] ("" when morale is disabled/untracked).
static func unit_morale_state(world: Object, entity: Variant) -> StringName:
	var resolver: Variant = _morale_resolver(world, entity)
	if resolver == null:
		return &""
	if resolver.has_method("get_morale_state"):
		return StringName(str(resolver.call("get_morale_state", int(entity.get("entity_id")))))
	return &""


func enemy_counter_hint(
	world: Object,
	counter_hints: CounterHintProvider,
	entity: Variant,
	local_player_id: int,
	enemy_player_id: int
) -> String:
	if (
		counter_hints == null or entity == null or typeof(entity) != TYPE_OBJECT
		or not is_instance_valid(entity)
	):
		return ""
	if int(entity.get("owner_player_id")) != enemy_player_id:
		return ""
	var kind: StringName = StringName(str(entity.call("get_entity_kind")))
	if kind != &"unit" and kind != &"building":
		return ""
	var definition: Variant = QUERIES.entity_definition(entity)
	if definition == null:
		return ""
	var unlocked_raw: Variant = QUERIES.world_call(
		world, &"get_unlocked_unit_ids", [local_player_id]
	)
	var unlocked: Array[StringName] = []
	var unlocked_key_parts: Array[String] = []
	if unlocked_raw is Array:
		for raw_id: Variant in unlocked_raw as Array:
			var unit_id: StringName = StringName(str(raw_id))
			if unit_id != &"":
				unlocked.append(unit_id)
				unlocked_key_parts.append(String(unit_id))
	if unlocked.is_empty():
		return ""
	var definition_id: String = ""
	if kind == &"unit":
		definition_id = str(definition.get("unit_id"))
	else:
		definition_id = str(definition.get("building_id"))
	var cache_key: String = "%d|%s|%s" % [
		int(entity.get("entity_id")), definition_id, ",".join(unlocked_key_parts),
	]
	if cache_key == _counter_hint_cache_key:
		return _counter_hint_cache_text
	var counters: Array[Dictionary] = counter_hints.get_counter_units(definition, unlocked)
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


func apply_multi_selection_card(
	hud: SkirmishHud,
	world: Object,
	units: Array,
	has_own_worker: bool,
	local_player_id: int
) -> void:
	if hud == null:
		return
	var names: Array = []
	var roles: Array = []
	var chips: Array = []
	var chip_index_by_key: Dictionary = {}
	var ids: Array[String] = []
	var total_current: float = 0.0
	var total_max: float = 0.0
	var cargo: Dictionary = {}
	var ship_count: int = 0
	var land_count: int = 0
	var loaded_ship_count: int = 0
	var ship_passengers: int = 0
	var ship_capacity: int = 0
	for unit: Variant in units:
		if unit == null or typeof(unit) != TYPE_OBJECT or not is_instance_valid(unit):
			continue
		var display_name: String = str(unit.call("get_display_name")).strip_edges()
		if display_name.is_empty():
			display_name = "Unit"
		names.append(display_name)
		var definition: Variant = QUERIES.entity_definition(unit)
		var unit_id: StringName = &""
		var role: StringName = &""
		if definition != null:
			unit_id = StringName(str(definition.get("unit_id")))
			role = StringName(str(definition.get("role")))
		if SkirmishTransportInput.is_naval_unit(unit):
			ship_count += 1
			if (
				world != null and is_instance_valid(world)
				and world.has_method("get_ship_transport_capacity")
			):
				var ship_entity_id: int = int(unit.get("entity_id"))
				var capacity: int = int(
					QUERIES.world_call(world, &"get_ship_transport_capacity", [ship_entity_id])
				)
				var passengers: int = int(
					QUERIES.world_call(world, &"get_ship_passenger_count", [ship_entity_id])
				)
				if capacity > 0:
					ship_capacity += capacity
					ship_passengers += passengers
				if passengers > 0:
					loaded_ship_count += 1
		else:
			land_count += 1
		if bool(unit.call("is_worker")):
			role = &"worker"
			var carried_kind: StringName = StringName(str(unit.call("get_carried_kind")))
			var carried_amount: int = int(unit.call("get_carried_amount"))
			if carried_amount > 0 and carried_kind != &"":
				cargo[carried_kind] = int(cargo.get(carried_kind, 0)) + carried_amount
		roles.append(String(role).capitalize() if role != &"" else "Unit")
		ids.append(str(int(unit.get("entity_id"))))
		var icon_key: StringName = unit_id
		if icon_key == &"":
			icon_key = StringName(display_name.to_lower().replace(" ", "_"))
		if chip_index_by_key.has(icon_key):
			var existing_index: int = int(chip_index_by_key[icon_key])
			var existing: Dictionary = chips[existing_index] as Dictionary
			existing["count"] = int(existing.get("count", 1)) + 1
		else:
			chip_index_by_key[icon_key] = chips.size()
			chips.append({
				"unit_id": icon_key, "icon_key": icon_key, "label": display_name, "count": 1,
			})
		total_current += float(unit.call("get_health"))
		total_max += float(unit.call("get_max_health"))
	ids.sort()
	var title: String = SkirmishHudFormat.format_multi_selection_title(names)
	var health: String = "HP %s" % SkirmishHudFormat.format_health(total_current, total_max)
	var role_mix: String = SkirmishHudFormat.format_role_mix(roles)
	var move_hint: String = "Right-click ground to move all"
	var transport_line: String = ""
	if ship_count > 0:
		transport_line = SkirmishHudFormat.format_group_transport_line(
			ship_count, land_count, loaded_ship_count, ship_passengers, ship_capacity
		)
		if land_count > 0:
			move_hint = "Right-click water for ships, ground for land"
		else:
			move_hint = "Right-click water to move ships"
	var status: String = ""
	if not transport_line.is_empty():
		# Keep cargo + embark/land guidance on the visible status line
		# (the card renders only the first status line; roles stay in tooltip).
		status = "%s\n%s\n%s  ·  Space — Focus selection" % [
			transport_line, role_mix, move_hint,
		]
	else:
		status = "%s\n%s  ·  Space — Focus selection" % [role_mix, move_hint]
	var cargo_text: String = SkirmishOrderRouter.format_cargo_summary(cargo)
	if not cargo_text.is_empty():
		status = "%s\nCarrying: %s" % [status, cargo_text]
	var morale_states: Array[StringName] = []
	var military_units: Array = []
	for unit: Variant in units:
		if unit == null or typeof(unit) != TYPE_OBJECT or not is_instance_valid(unit):
			continue
		var morale_state: StringName = unit_morale_state(world, unit)
		if morale_state != &"":
			morale_states.append(morale_state)
		if not bool(unit.call("is_worker")):
			military_units.append(unit)
	var morale_summary: String = SkirmishHudFormat.format_morale_summary(morale_states)
	if not morale_summary.is_empty():
		status = "%s\n%s" % [status, morale_summary]
	var stance_supported: bool = world_supports_stances(world) and not military_units.is_empty()
	var stance_value: StringName = &""
	var stance_mixed: bool = false
	if stance_supported:
		for unit: Variant in military_units:
			var unit_current_stance: StringName = unit_stance(world, unit)
			if stance_value == &"" and not stance_mixed:
				stance_value = unit_current_stance
			elif unit_current_stance != stance_value:
				stance_mixed = true
		if stance_mixed:
			stance_value = &""
		if not stance_mixed and not SkirmishHudFormat.format_stance_line(stance_value, true).is_empty():
			status = "%s\n%s" % [status, SkirmishHudFormat.format_stance_line(stance_value, true)]
	var overflow: int = maxi(units.size() - 16, 0)
	var header_icon: StringName = &"action.focus"
	if chips.size() == 1:
		header_icon = StringName(str((chips[0] as Dictionary).get("icon_key", &"action.focus")))
	var all_workers: bool = not units.is_empty()
	for unit: Variant in units:
		if not (unit != null and is_instance_valid(unit) and bool(unit.call("is_worker"))):
			all_workers = false
			break
	hud.set_selection_chips(chips, overflow)
	hud.set_selection_context({
		"empty": false,
		"kind": "multi",
		"owner": "own",
		"context_key": "multi:%s" % ",".join(ids),
		"icon_key": header_icon,
		"kicker": "Your Workers" if all_workers else "Your Units",
		"title": title,
		"hp_current": total_current,
		"hp_max": total_max,
		"health_text": health,
		"status": status,
		"status_tooltip": status,
		"has_own_worker": has_own_worker,
		"show_focus": true,
		"chips_overflow": overflow,
		"stance_supported": stance_supported,
		"unit_stance": stance_value,
		"stance_mixed": stance_mixed,
	})


static func selection_health_text(entity: Variant) -> String:
	var kind: StringName = StringName(str(entity.call("get_entity_kind")))
	if kind != &"unit" and kind != &"building":
		return ""
	var current: float = float(entity.call("get_health"))
	var maximum: float = float(entity.call("get_max_health"))
	return "HP %s" % SkirmishHudFormat.format_health(current, maximum)


static func selection_status_text(
	world: Object, entity: Variant, local_player_id: int
) -> String:
	var kind: StringName = StringName(str(entity.call("get_entity_kind")))
	if kind == &"building":
		return building_status_text(world, entity, local_player_id)
	if kind == &"unit":
		return unit_status_text(world, entity, local_player_id)
	if kind == &"resource_node":
		var resource_kind: StringName = StringName(str(entity.get("resource_kind")))
		if resource_kind == &"sapling":
			if entity.has_method("get_growth_remaining_seconds"):
				var grow_left: float = float(entity.call("get_growth_remaining_seconds"))
				if grow_left > 0.0:
					return TreePlantingRules.format_sapling_status(grow_left)
			return "Sapling  ·  growing into a tree"
		var remaining: int = int(entity.call("get_remaining"))
		var maximum: int = int(entity.call("get_max_amount"))
		return SkirmishHudFormat.format_resource_node_status(resource_kind, remaining, maximum)
	return ""


static func building_status_text(
	world: Object, entity: Variant, local_player_id: int
) -> String:
	var constructed: bool = bool(entity.call("is_constructed"))
	var progress: float = float(entity.call("get_construction_progress"))
	var status: String = SkirmishHudFormat.format_building_status(constructed, progress)
	var definition: Variant = QUERIES.entity_definition(entity)
	if definition == null:
		return status
	var extras: Array[String] = []
	var repair_prefix: String = ""
	if constructed:
		var field_line: String = field_status_line(world, entity, definition)
		if not field_line.is_empty():
			extras.append(field_line)
		var trains: Variant = definition.get("trains")
		if trains != null and not (trains as Array).is_empty():
			var names: Array[String] = []
			for unit_id: Variant in trains as Array:
				names.append(QUERIES.unit_display_name(world, StringName(str(unit_id))))
			extras.append("Trains: %s" % ", ".join(names))
			if selection_has_rally_point(world, entity, local_player_id):
				extras.append("Rally point set — right-click ground to move it")
		var attack_damage: float = float(definition.get("attack_damage"))
		if attack_damage > 0.0:
			extras.append("Defense %d dmg" % int(round(attack_damage)))
		var heal: float = float(definition.get("heal_per_second"))
		if heal > 0.0:
			extras.append("Heals %d/s" % int(round(heal)))
		if int(entity.get("owner_player_id")) == local_player_id:
			var host_building_id: StringName = StringName(str(
				definition.get("building_id")
			))
			if GarrisonCatalog.is_host(host_building_id):
				var host_entity_id: int = int(entity.get("entity_id"))
				var garrison_raw: Variant = QUERIES.world_call(
					world, &"get_garrison_state", [host_entity_id]
				)
				if garrison_raw is Dictionary:
					var garrison_line: String = GarrisonAlarmRules.format_hud_status(
						garrison_raw as Dictionary
					)
					if not garrison_line.is_empty():
						extras.append(garrison_line)
				if (
					world != null and is_instance_valid(world)
					and world.has_method("get_garrison_occupants")
				):
					var occupants_raw: Variant = world.call(
						"get_garrison_occupants", host_entity_id
					)
					if occupants_raw is Array and not (occupants_raw as Array).is_empty():
						var occ_counts: Dictionary = {}
						var occ_order: Array[String] = []
						for raw_occ: Variant in occupants_raw as Array:
							if not (raw_occ is Dictionary):
								continue
							var occ_name: String = str(
								(raw_occ as Dictionary).get("display_name", "Unit")
							)
							if not occ_counts.has(occ_name):
								occ_counts[occ_name] = 0
								occ_order.append(occ_name)
							occ_counts[occ_name] = int(occ_counts[occ_name]) + 1
						var occ_parts: Array[String] = []
						for occ_name: String in occ_order:
							occ_parts.append("%d × %s" % [
								int(occ_counts[occ_name]), occ_name,
							])
						if not occ_parts.is_empty():
							extras.append("Inside: %s" % ", ".join(occ_parts))
			var passive_line: String = building_passive_rate_text(world, entity, definition)
			if not passive_line.is_empty():
				extras.append(passive_line)
			var building_health: float = float(entity.call("get_health"))
			var building_max_health: float = float(entity.call("get_max_health"))
			if RepairRules.is_damaged(building_health, building_max_health):
				var remaining_raw: Variant = QUERIES.world_call(
					world, &"get_repair_remaining_hp", [int(entity.get("entity_id"))]
				)
				var is_repairing: bool = (
					(float(remaining_raw) > 0.0)
					if (remaining_raw is float or remaining_raw is int) else false
				)
				if is_repairing:
					repair_prefix = "Repairing — %d HP left" % int(ceilf(float(remaining_raw)))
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


## Compact worker-tended Field status line ("Field: 120/150 food  ·  ..."),
## or "" for every other building definition.
static func field_status_line(world: Object, entity: Variant, definition: Variant) -> String:
	if definition == null or not definition.has_method("is_field"):
		return ""
	if not bool(definition.call("is_field")):
		return ""
	var capacity: int = int(definition.get("field_food_capacity"))
	var replenish_wood: int = int(definition.get("field_renew_wood_cost"))
	var remaining: int = capacity
	var state: Dictionary = {}
	var raw: Variant = QUERIES.world_call(
		world, &"get_field_state", [int(entity.get("entity_id"))]
	)
	if raw is Dictionary:
		state = raw as Dictionary
	remaining = int(state.get("remaining", capacity))
	capacity = int(state.get("capacity", capacity))
	replenish_wood = int(state.get("renew_wood_cost", replenish_wood))
	var field_state: StringName = StringName(str(state.get("state", &"ready")))
	if field_state == &"renewing":
		var seconds_left: int = int(ceilf(float(state.get("renew_seconds_left", 0.0))))
		return "Field: replanting %ds (−%d wood)  ·  %d/%d food" % [
			seconds_left, replenish_wood, remaining, capacity,
		]
	if field_state == &"depleted":
		return "Field: exhausted — needs %d wood to replant  ·  %d/%d food" % [
			replenish_wood, remaining, capacity,
		]
	return "Field: %d/%d food  ·  Right-click with Workers to tend" % [remaining, capacity]


## True when [param entity] is an own completed production building with a
## stored server rally point.
static func selection_has_rally_point(
	world: Object, entity: Variant, local_player_id: int
) -> bool:
	if entity == null or typeof(entity) != TYPE_OBJECT or not is_instance_valid(entity):
		return false
	if int(entity.get("owner_player_id")) != local_player_id:
		return false
	if not SkirmishOrderRouter.is_production_building(entity):
		return false
	if world == null or not is_instance_valid(world) or not world.has_method("has_rally_point"):
		return false
	return bool(world.call("has_rally_point", int(entity.get("entity_id"))))


static func unit_status_text(world: Object, entity: Variant, local_player_id: int) -> String:
	if bool(entity.call("is_worker")):
		var task: StringName = StringName(str(entity.call("get_worker_task")))
		var carried_kind: StringName = StringName(str(entity.call("get_carried_kind")))
		var carried_amount: int = int(entity.call("get_carried_amount"))
		var worker_status: String = SkirmishHudFormat.format_worker_status(
			task, carried_kind, carried_amount
		)
		var carrying_line: String = SkirmishOrderRouter.format_carrying_line(
			carried_kind, carried_amount
		)
		if not carrying_line.is_empty():
			worker_status = "%s\n%s" % [carrying_line, worker_status]
		if WORKER_PANEL.worker_specialization(entity).is_empty():
			return worker_status
		var rates: String = WORKER_PANEL.worker_rates_text(world, entity)
		var tradeoff: String = WORKER_PANEL.worker_specialization_tradeoff_text(world, entity)
		if tradeoff.is_empty():
			return "%s\n%s" % [rates, worker_status]
		return "%s\n%s\n%s" % [rates, tradeoff, worker_status]
	var definition: Variant = QUERIES.entity_definition(entity)
	var role: StringName = &""
	if definition != null:
		role = StringName(str(definition.get("role")))
	var task_name: StringName = StringName(str(entity.call("get_worker_task")))
	var status: String = SkirmishHudFormat.format_role_status(role, task_name == &"attack")
	if definition != null and bool(definition.get("can_convert")):
		return "%s\n%s" % [status, priest_conversion_status_text(world, entity)]
	var converted_status: String = converted_unit_status_text(world, entity, local_player_id)
	if not converted_status.is_empty():
		return "%s\n%s" % [status, converted_status]
	if is_hero_entity(world, entity):
		var hero_lines: Array[String] = hero_rpg_lines_for_player(
			world, int(entity.get("owner_player_id"))
		)
		if not hero_lines.is_empty():
			status = "%s\n%s" % [status, "\n".join(hero_lines)]
	if int(entity.get("owner_player_id")) == local_player_id and not bool(
		entity.call("is_worker")
	):
		var stance_line: String = SkirmishHudFormat.format_stance_line(
			unit_stance(world, entity), world_supports_stances(world)
		)
		if not stance_line.is_empty():
			status = "%s\n%s" % [status, stance_line]
	var morale_line: String = morale_status_text(world, entity)
	if not morale_line.is_empty():
		status = "%s\n%s" % [status, morale_line]
	var cargo_line: String = ship_cargo_status_text(world, entity, definition, local_player_id)
	if not cargo_line.is_empty():
		status = "%s\n%s" % [status, cargo_line]
		var manifest: String = ship_manifest_text(world, int(entity.get("entity_id")))
		if not manifest.is_empty():
			status = "%s\n%s" % [status, manifest]
	return status


static func ship_manifest_text(world: Object, ship_entity_id: int) -> String:
	if ship_entity_id <= 0 or world == null or not is_instance_valid(world):
		return ""
	if not world.has_method("get_ship_cargo"):
		return ""
	var raw: Variant = world.call("get_ship_cargo", ship_entity_id)
	if not (raw is Array):
		return ""
	var counts: Dictionary = {}
	var order: Array[StringName] = []
	for entry: Variant in raw as Array:
		if not (entry is Dictionary):
			continue
		var unit_id: StringName = StringName(str((entry as Dictionary).get("unit_id", &"")))
		if unit_id == &"":
			continue
		if not counts.has(unit_id):
			counts[unit_id] = 0
			order.append(unit_id)
		counts[unit_id] = int(counts[unit_id]) + 1
	if order.is_empty():
		return ""
	var parts: Array[String] = []
	for unit_id: StringName in order:
		parts.append("%d × %s" % [
			int(counts[unit_id]), QUERIES.unit_display_name(world, unit_id),
		])
	return "Inside: %s" % ", ".join(parts)


## Live passive production line for buildings with authored passive income
## (Farm/Mill food aura, Market/Bazaar trade gold, etc.).
static func building_passive_rate_text(
	world: Object, entity: Variant, definition: Variant
) -> String:
	if definition == null or not definition.has_method("has_passive_income"):
		return ""
	if not bool(definition.call("has_passive_income")):
		return ""
	var building_id: StringName = StringName(str(definition.get("building_id")))
	var resource_kind: StringName = PassiveIncomeRules.RESOURCE_FOOD
	if float(definition.get("income_food_per_second")) <= 0.0:
		resource_kind = PassiveIncomeRules.RESOURCE_GOLD
	var entity_id: int = int(entity.get("entity_id"))
	var row: Dictionary = {}
	if (
		world != null and is_instance_valid(world)
		and world.has_method("get_passive_income_breakdown")
	):
		var raw: Variant = world.call(
			"get_passive_income_breakdown", int(entity.get("owner_player_id"))
		)
		if raw is Dictionary:
			var rows: Array = (raw as Dictionary).get("rows", []) as Array
			row = PassiveIncomeRules.find_breakdown_row(
				rows, PassiveIncomeRules.SOURCE_KIND_BUILDING, building_id,
				resource_kind, entity_id
			)
	if row.is_empty():
		row = {
			"resource_kind": resource_kind,
			"effective_rate": 0.0,
			"active": false,
			"reason": PassiveIncomeRules.REASON_UNKNOWN_CONDITION,
			"message": "Under construction",
			"condition_text": "",
		}
	return "Production: %s" % PassiveIncomeRules.format_rate_line(resource_kind, row)


## "Cargo 3 / 8" (live dynamic capacity incl. researched tech bonus) for ships;
## "" for non-ships, unknown ships and worlds without transport capacity APIs.
static func ship_cargo_status_text(
	world: Object, entity: Variant, definition: Variant, local_player_id: int
) -> String:
	if definition == null or StringName(str(definition.get("movement_domain"))) != &"naval":
		return ""
	if world == null or not is_instance_valid(world) or not world.has_method(
		"get_ship_transport_capacity"
	):
		return ""
	var ship_id: int = int(entity.get("entity_id"))
	var capacity: int = int(
		QUERIES.world_call(world, &"get_ship_transport_capacity", [ship_id])
	)
	if capacity <= 0:
		return ""
	var passengers: int = int(
		QUERIES.world_call(world, &"get_ship_passenger_count", [ship_id])
	)
	var line: String = SkirmishHudFormat.format_ship_cargo_line(passengers, capacity)
	if int(definition.get("transport_capacity")) > 0:
		line = "Troop transport  ·  %s" % line
	if int(entity.get("owner_player_id")) == local_player_id:
		var instruction: String = SkirmishHudFormat.format_ship_transport_instruction(passengers)
		if not instruction.is_empty():
			line = "%s\n%s" % [line, instruction]
	return line


static func is_hero_entity(world: Object, entity: Variant) -> bool:
	if entity == null or typeof(entity) != TYPE_OBJECT or not is_instance_valid(entity):
		return false
	if StringName(str(entity.call("get_entity_kind"))) != &"unit":
		return false
	if entity.has_method("has_meta") and bool(entity.call("has_meta", &"is_hero")):
		return true
	var definition: Variant = QUERIES.entity_definition(entity)
	if definition == null:
		return false
	var unit_id: StringName = StringName(str(definition.get("unit_id")))
	return NationHeroCatalog.get_hero_definition(unit_id) != null


static func hero_rpg_progression_for_player(world: Object, player_id: int) -> Dictionary:
	if world == null or not is_instance_valid(world) or not world.has_method(
		"get_hero_progression"
	):
		return {}
	var raw: Variant = QUERIES.world_call(world, &"get_hero_progression", [player_id])
	return raw as Dictionary if raw is Dictionary else {}


static func hero_rpg_lines_for_player(world: Object, player_id: int) -> Array[String]:
	return SkirmishHudFormat.format_hero_progression_lines(
		hero_rpg_progression_for_player(world, player_id)
	)


## HUD line for an own selected Priest: "Convert — Ready" / "Convert — 7.4s" /
## "Converting Archers 45%".
static func priest_conversion_status_text(world: Object, entity: Variant) -> String:
	var entity_id: int = int(entity.get("entity_id"))
	if world == null or not is_instance_valid(world):
		return "Convert — Ready"
	if world.has_method("is_priest_channeling") and bool(
		world.call("is_priest_channeling", entity_id)
	):
		var progress: float = 0.0
		if world.has_method("get_priest_conversion_progress"):
			progress = clampf(
				float(world.call("get_priest_conversion_progress", entity_id)), 0.0, 1.0
			)
		var target_name: String = "target"
		var service: Variant = null
		if world.has_method("get_conversion_service"):
			service = world.call("get_conversion_service")
		if service != null and service.has_method("get_channel_target"):
			var target_id: int = int(service.call("get_channel_target", entity_id))
			var target: Variant = world.call("get_entity_by_id", target_id)
			if target != null and is_instance_valid(target) and target.has_method("get_display_name"):
				target_name = str(target.call("get_display_name"))
		return "Converting %s %d%%" % [target_name, int(floorf(progress * 100.0))]
	var cooldown: float = 0.0
	if world.has_method("get_priest_cooldown_remaining"):
		cooldown = float(world.call("get_priest_cooldown_remaining", entity_id))
	if cooldown > 0.0:
		return "Convert — %.1fs" % cooldown
	return "Convert — Ready"


## HUD line for a unit converted to the local player: "Converted — returns in 18s".
static func converted_unit_status_text(
	world: Object, entity: Variant, local_player_id: int
) -> String:
	if world == null or not is_instance_valid(world):
		return ""
	if not world.has_method("get_unit_conversion_status"):
		return ""
	if int(entity.get("owner_player_id")) != local_player_id:
		return ""
	var status: Dictionary = world.call(
		"get_unit_conversion_status", int(entity.get("entity_id"))
	) as Dictionary
	if status.is_empty():
		return ""
	return "Converted — returns in %ds" % int(
		ceilf(float(status.get("remaining_seconds", 0.0)))
	)
