extends RefCounted
## HUD state projection and selection/queue/carry sync for [SkirmishMatch].
## Reads authoritative world state into presentation caches and pushes it into
## [SkirmishHud]; delegates panel models to the existing match presenters.

const QUERIES: GDScript = preload("res://scripts/presentation/skirmish/match_presentation_queries.gd")
const ORDER_PRESENTER: GDScript = preload("res://scripts/presentation/skirmish/match_order_presenter.gd")
const WORKER_PANEL_PRESENTER: GDScript = preload("res://scripts/presentation/skirmish/match_worker_panel_presenter.gd")

var _match: Node3D = null
var _last_resources: Dictionary = {}
var _last_population: Dictionary = {}
var _last_selection_empty: bool = false
var _last_order_queue_empty: bool = false
var _last_hint_build: String = "__init__"
var _last_hint_context: String = "__init__"
var _last_build_menu_available: bool = false
var _last_rally_hidden: bool = false
var _last_aura_empty: bool = false
var _progression_dirty: bool = true


func setup(match_node: Node3D) -> void:
	_match = match_node
	_last_resources.clear()
	_last_population.clear()
	_last_selection_empty = false
	_last_order_queue_empty = false
	_last_hint_build = "__init__"
	_last_hint_context = "__init__"
	_last_build_menu_available = false
	_last_rally_hidden = false
	_last_aura_empty = false
	_progression_dirty = true


func _human_hud_view() -> bool:
	if _match == null or not is_instance_valid(_match):
		return false
	if _match.has_method("has_local_human_viewer"):
		return bool(_match.call("has_local_human_viewer"))
	return true


func sync_initial_state() -> void:
	if not _human_hud_view():
		# AI-only spectator: keep 3D world visuals, skip HUD/minimap state.
		_match._configure_territory_visuals()
		_match._refresh_relic_visuals()
		return
	var hud: SkirmishHud = _match._hud as SkirmishHud
	hud.begin_menu_batch()
	read_world_state()
	_match._resources["food"] = int(_match._resources.get("food", 0))
	hud.update_resources(
		int(_match._resources.wood), int(_match._resources.stone),
		int(_match._resources.gold), int(_match._resources.food)
	)
	hud.update_population(int(_match._population.used), int(_match._population.cap))
	_last_resources = _match._resources.duplicate()
	_last_population = _match._population.duplicate()
	refresh_selection_card(true)
	sync_train_panel(true)
	sync_worker_panel(true)
	update_build_hint()
	sync_progression(true)
	_match._sync_combat_log()
	refresh_rally_marker()
	if _match._carry_indicators != null:
		_match._carry_indicators.refresh()
	hud.end_menu_batch()
	_match._configure_territory_visuals()
	_match._refresh_minimap()
	_match._refresh_relic_visuals()
	_match._refresh_guided_tutorial(true)


func mark_progression_dirty() -> void:
	_progression_dirty = true


func progression_needs_update() -> bool:
	if not _human_hud_view():
		return false
	if _progression_dirty:
		return true
	var hud: SkirmishHud = _match._hud as SkirmishHud
	return hud != null and hud.is_progression_active()


## Event/action-driven full HUD refresh. Never called from a fixed poll: only
## own-world events, UI intents, coalesced event callbacks and initial sync.
func refresh_hud(force_train_panel: bool) -> void:
	if not _human_hud_view():
		return
	var hud: SkirmishHud = _match._hud as SkirmishHud
	var previous_used: int = int(_match._population.get("used", 0))
	var previous_cap: int = int(_match._population.get("cap", 0))
	hud.begin_menu_batch()
	if force_train_panel:
		read_world_state()
	if force_train_panel or _match._resources != _last_resources:
		_last_resources = _match._resources.duplicate()
		hud.update_resources(
			int(_match._resources.wood), int(_match._resources.stone),
			int(_match._resources.gold), int(_match._resources.food)
		)
	if (
		force_train_panel
		or int(_match._population.used) != previous_used
		or int(_match._population.cap) != previous_cap
		or _match._population != _last_population
	):
		_last_population = _match._population.duplicate()
		hud.update_population(int(_match._population.used), int(_match._population.cap))
	refresh_selection_card(force_train_panel)
	refresh_order_queue_strip(force_train_panel)
	sync_train_panel(force_train_panel)
	sync_worker_panel(force_train_panel)
	update_build_hint()
	if force_train_panel or _progression_dirty:
		sync_progression(false)
	_refresh_rally_cached(force_train_panel)
	hud.end_menu_batch()
	var selection_empty: bool = _last_selection_empty
	if force_train_panel or not (selection_empty and _last_aura_empty):
		_last_aura_empty = selection_empty
		_match._sync_income_aura_layer()
	_match._refresh_guided_tutorial(force_train_panel)


## 10 Hz selected-entity-only sync: refreshes only panels driven by the current
## selection (selection card, production queue/progress, worker actions, order
## queue, rally marker, build hint). No world-state reads, progression, combat
## log, relic/territory/minimap or unselected panel work.
func refresh_selected_entity() -> void:
	if not _human_hud_view():
		return
	if bool(_match._match_over) or _match._selection == null or _match._selection.get_count() == 0:
		return
	var hud: SkirmishHud = _match._hud as SkirmishHud
	if hud == null:
		return
	hud.begin_menu_batch()
	refresh_selection_card(false)
	refresh_order_queue_strip(false)
	sync_train_panel(false)
	sync_worker_panel(false)
	update_build_hint()
	_refresh_rally_cached(false)
	hud.end_menu_batch()


## Updates only the age/research progression panel when it is dirty or an age
## advance/research is actively ticking; idle worlds pay zero world calls.
func refresh_progression_if_due() -> void:
	if not _human_hud_view():
		return
	if not progression_needs_update():
		return
	var hud: SkirmishHud = _match._hud as SkirmishHud
	if hud == null:
		return
	hud.begin_menu_batch()
	sync_progression(false)
	hud.end_menu_batch()

func read_world_state() -> void:
	var resources_raw: Variant = _match._world_call(&"get_player_resources", [int(_match.LOCAL_PLAYER_ID)])
	if resources_raw is Dictionary:
		var res: Dictionary = resources_raw as Dictionary
		_match._resources = {
			"wood": int(res.get("wood", res.get(&"wood", 0))),
			"stone": int(res.get("stone", res.get(&"stone", 0))),
			"gold": int(res.get("gold", res.get(&"gold", 0))),
			"food": int(res.get("food", res.get(&"food", 0))),
		}
	var population_raw: Variant = _match._world_call(&"get_population", [int(_match.LOCAL_PLAYER_ID)])
	if population_raw is Dictionary:
		var pop: Dictionary = population_raw as Dictionary
		_match._population = {
			"used": int(pop.get("used", pop.get(&"used", 0))),
			"cap": int(pop.get("cap", pop.get(&"cap", 0))),
		}



func _refresh_rally_cached(force: bool) -> void:
	var hidden_now: bool = (
		not force and not bool(_match._match_over) and _match._selection != null
		and _match._selection.get_count() == 0
	)
	if hidden_now and _last_rally_hidden:
		return
	_last_rally_hidden = hidden_now
	refresh_rally_marker()

func refresh_selection_card(force: bool = false) -> void:
	if _match._selection != null and _match._selection.has_method("prune_invalid"):
		_match._selection.prune_invalid()
	var is_empty: bool = _match._selection == null or _match._selection.get_count() == 0
	if not force and is_empty and _last_selection_empty:
		return
	_last_selection_empty = is_empty
	_match._selection_presenter.refresh_selection_card(
		_match._hud, _match._world, _match._selection, bool(_match._match_over), _match._counter_hints,
		int(_match.LOCAL_PLAYER_ID), int(_match.ENEMY_PLAYER_ID)
	)


func sync_train_panel(force: bool) -> void:
	var building: Variant = null
	if _match._selection != null and not bool(_match._match_over) and _match._selection.get_count() == 1:
		building = _match._selection.find_owned_constructed_building(int(_match.LOCAL_PLAYER_ID))
	if building != null and StringName(building.call("get_entity_kind")) != &"building":
		building = null
	var signature: String = "0"
	if building != null:
		signature = "%d:%s" % [int(building.get("entity_id")), str(building.call("is_constructed"))]
	if force or signature != String(_match._train_panel_signature) or building != _match._selected_building_for_train:
		_match._train_panel_signature = signature
		_match._selected_building_for_train = building
		_match._hud.show_train_options(building)
	if building == null:
		return
	var building_entity_id: int = int(building.get("entity_id"))
	var queue_raw: Variant = _match._world_call(&"get_production_queue_entries", [building_entity_id])
	if not (queue_raw is Array):
		queue_raw = _match._world_call(&"get_production_queue", [building_entity_id])
	var queue: Array = queue_raw as Array if queue_raw is Array else []
	var progress_raw: Variant = _match._world_call(&"get_production_progress", [building_entity_id])
	var progress: float = 0.0
	if progress_raw is float or progress_raw is int:
		progress = float(progress_raw)
	_match._hud.update_training_queue(queue, progress)


func update_build_hint() -> void:
	var hud: SkirmishHud = _match._hud as SkirmishHud
	var worker_count: int = 0
	if _match._selection != null and not bool(_match._match_over):
		worker_count = _match._selection.get_owned_worker_ids(int(_match.LOCAL_PLAYER_ID)).size()
	# Contextual BuildBar: visible only while at least one own Worker is selected.
	var menu_available: bool = not bool(_match._match_over) and worker_count > 0
	if menu_available != _last_build_menu_available:
		_last_build_menu_available = menu_available
		hud.set_build_menu_available(menu_available)
	if bool(_match._match_over):
		_set_context_hint_cached(hud, "")
		_set_build_hint_cached(hud, "Skirmish complete — press Enter to skirmish again.")
		return
	var build_placer: SkirmishBuildPlacer = _match._build_placer as SkirmishBuildPlacer
	if build_placer != null and build_placer.is_active():
		_set_context_hint_cached(hud, "")
		var building_id: StringName = build_placer.get_active_building_id()
		var definition: Variant = build_placer.get_active_definition()
		var display_name: String = _match._building_display_name(building_id)
		var cost_text: String = "Free"
		if definition != null and definition.has_method("get_cost"):
			var cost: Variant = definition.call("get_cost")
			if cost is Dictionary:
				cost_text = SkirmishHudFormat.format_cost(cost as Dictionary)
		var reason_text: String = ""
		if build_placer.has_preview() and not build_placer.is_preview_valid():
			reason_text = "  ·  %s" % SkirmishHudFormat.describe_reason(build_placer.get_last_reason())
		elif build_placer.has_preview() and build_placer.is_preview_snapped():
			reason_text = "  ·  snapped to nearby wall"
		var instruction: String = "left-click valid ground, right-click / Esc cancels"
		if build_placer.is_wall_placement():
			var line_kind: String = "wall/gate"
			if WallChainGhostPreview.is_ditch_definition(definition):
				line_kind = "ditch"
			elif definition != null and definition is Object and bool((definition as Object).get("is_bridge")):
				line_kind = "bridge"
			if line_kind == "ditch":
				instruction = (
					"left-click to place or drag a ditch line (start at water edge to fill; bridge over it to cross); "
					+ "mouse wheel rotates single placement; right-click / Esc cancels"
				)
			elif line_kind == "bridge":
				instruction = (
					"left-click to place or drag a bridge line end-to-end like walls; "
					+ "mouse wheel rotates single placement; right-click / Esc cancels"
				)
			else:
				instruction = (
					"left-click to place or drag a wall/gate/bridge/ditch line (walls/gates snap flush to nearby walls; "
					+ "stone+ walls are 2.2 m wide like watchtowers, wooden walls 1.1 m with no gate); "
					+ "mouse wheel rotates single placement; right-click / Esc cancels"
				)
			var chain_positions: Array[Vector3] = build_placer.get_chain_positions()
			if not chain_positions.is_empty():
				var valid_count: int = 0
				for flag: bool in build_placer.get_chain_valid_flags():
					if flag:
						valid_count += 1
				var unit_wood: int = 0
				if definition != null and definition.has_method("get_cost"):
					var cost_now: Variant = definition.call("get_cost")
					if cost_now is Dictionary:
						unit_wood = int((cost_now as Dictionary).get("wood", 0))
				instruction = (
					"drag a %s line: %d segments (%d valid · %d wood) · LMB place · RMB/Esc cancels"
				) % [line_kind, chain_positions.size(), valid_count, unit_wood * valid_count]
		_set_build_hint_cached(hud, "Placing %s (%s) — %s%s  ·  Workers ready: %d" % [
			display_name, cost_text, instruction, reason_text, worker_count,
		])
		return
	var cursor_hint: String = ""
	if _match._cursor_controller != null and is_instance_valid(_match._cursor_controller):
		cursor_hint = _match._cursor_controller.get_context_hint().strip_edges()
	_set_context_hint_cached(hud, cursor_hint)
	if not cursor_hint.is_empty():
		_set_build_hint_cached(hud, cursor_hint)
		return
	if worker_count > 0:
		_set_build_hint_cached(hud, "Workers ready: %d — pick a building to place it." % worker_count)
	else:
		_set_build_hint_cached(hud, "Select a Worker, then choose a building to place.")


func _set_context_hint_cached(hud: SkirmishHud, text: String) -> void:
	if text == _last_hint_context:
		return
	_last_hint_context = text
	hud.set_context_hint(text)


func _set_build_hint_cached(hud: SkirmishHud, text: String) -> void:
	if text == _last_hint_build:
		return
	_last_hint_build = text
	hud.set_build_hint(text)


func selected_own_unit_ids() -> Array[int]:
	return ORDER_PRESENTER.selected_own_unit_ids(_match._selection, int(_match.LOCAL_PLAYER_ID))


## Pushes the first non-empty pending order queue among the selected own units
## to the HUD strip and highlights the current group formation.
func refresh_order_queue_strip(force: bool = false) -> void:
	var ids_empty: bool = _match._selection == null or selected_own_unit_ids().is_empty()
	if not force and ids_empty and _last_order_queue_empty and not bool(_match._match_over):
		return
	_last_order_queue_empty = ids_empty
	ORDER_PRESENTER.refresh_order_queue_strip(
		_match._hud, _match._world, _match._selection, bool(_match._match_over), int(_match.LOCAL_PLAYER_ID)
	)


func refresh_rally_marker() -> void:
	ORDER_PRESENTER.refresh_rally_marker(
		_match._rally_marker, _match._world, _match._selection, bool(_match._match_over),
		int(_match.LOCAL_PLAYER_ID)
	)


func sync_progression(force: bool = false) -> void:
	_match._progression_presenter.sync(
		_match._hud, _match._world, int(_match.LOCAL_PLAYER_ID), _match._resources,
		_match._population, force
	)
	_progression_dirty = false


func unit_display_name(unit_id: StringName) -> String:
	return QUERIES.unit_display_name(_match._world, unit_id)


func building_display_name(building_id: StringName) -> String:
	return QUERIES.building_display_name(_match._world, building_id)


func first_selected_own_worker() -> Variant:
	return WORKER_PANEL_PRESENTER.first_selected_own_worker(_match._selection, int(_match.LOCAL_PLAYER_ID))


func worker_specialization(worker: Variant) -> StringName:
	return WORKER_PANEL_PRESENTER.worker_specialization(worker)


func specialization_display_name(spec_id: StringName) -> String:
	return WORKER_PANEL_PRESENTER.specialization_display_name(_match._world, spec_id)


func worker_specialization_tradeoff_text(entity: Variant) -> String:
	return WORKER_PANEL_PRESENTER.worker_specialization_tradeoff_text(_match._world, entity)


func sync_worker_panel(force: bool) -> void:
	_match._worker_panel_presenter.sync(
		_match._hud, _match._world, _match._selection, bool(_match._match_over),
		int(_match.LOCAL_PLAYER_ID), force
	)


func worker_rates_text(entity: Variant) -> String:
	return WORKER_PANEL_PRESENTER.worker_rates_text(_match._world, entity)
