extends RefCounted
## Full-screen inspect and Help Codex overlay glue: lazy overlay creation,
## scene-tree pause ownership, tile/selection/relic target resolution.
## Presentation only; mutates host overlays and signals via _host.

const HELP_OVERLAY_SCENE_PATH: String = "res://scenes/ui/help_overlay.tscn"

const HUD_INSPECT_TARGETS_SCRIPT = preload("res://scripts/presentation/skirmish/hud_inspect_targets.gd")

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func open_inspect_tile(tile_id: String) -> bool:
	if not _host.is_node_ready() or not is_instance_valid(_host._command_menu):
		return false
	if not _host._command_menu.get_all_tile_ids().has(tile_id):
		return false
	var target: Dictionary = _resolve_inspect_target_for_tile(tile_id)
	if target.is_empty():
		return false
	return open_inspect(target)

func open_selection_inspect() -> bool:
	if not _host.is_node_ready():
		return false
	var target: Dictionary = _resolve_selection_inspect_target()
	if target.is_empty():
		return false
	return open_inspect(target)

func open_relic_inspect(relic_id: StringName, pickup: Dictionary = {}) -> bool:
	if relic_id == &"":
		return false
	var target: Dictionary = {
		"kind": &"relic", "id": String(relic_id), "icon_key": &"action.hero",
	}
	if not pickup.is_empty():
		target["pickup"] = pickup.duplicate(true)
	return open_inspect(target)

func open_inspect(target: Dictionary) -> bool:
	if not _host.is_node_ready() or target.is_empty():
		return false
	_ensure_inspect_overlay()
	if _host._inspect_overlay == null:
		return false
	if _host.is_help_open():
		close_help()
	var was_open: bool = _host._inspect_overlay.is_open()
	if not was_open:
		_host._inspect_paused_tree = false
		var tree: SceneTree = _host.get_tree()
		if tree != null and not tree.paused:
			tree.paused = true
			_host._inspect_paused_tree = true
	_host._inspect_target = target.duplicate(true)
	var page: Dictionary = InspectContentBuilder.build(_host._inspect_target)
	_host._inspect_overlay.set_thumbnail_cache(_host._building_thumbnails)
	_host._inspect_overlay.open(page)
	if not was_open:
		_host.emit_signal(&"inspect_toggled", true)
	return true

func close_inspect() -> void:
	if _host._inspect_overlay != null and _host._inspect_overlay.is_open():
		_host._inspect_overlay.close()
	else:
		_release_inspect_pause()

func _ensure_inspect_overlay() -> void:
	if _host._inspect_overlay != null and is_instance_valid(_host._inspect_overlay):
		return
	if not _host.is_node_ready():
		return
	_host._inspect_overlay = InspectOverlay.new()
	_host._inspect_overlay.name = "InspectOverlay"
	_host.add_child(_host._inspect_overlay)
	if _host._building_thumbnails != null:
		_host._inspect_overlay.set_thumbnail_cache(_host._building_thumbnails)
	if not _host._inspect_overlay.closed.is_connected(_on_inspect_closed):
		_host._inspect_overlay.closed.connect(_on_inspect_closed)

func _on_inspect_closed() -> void:
	_release_inspect_pause()
	_host.emit_signal(&"inspect_toggled", false)

func _release_inspect_pause() -> void:
	if not _host._inspect_paused_tree:
		return
	_host._inspect_paused_tree = false
	var tree: SceneTree = _host.get_tree()
	if tree != null:
		tree.paused = false

func _inspect_disabled_tile_at(point: Vector2) -> bool:
	if not is_instance_valid(_host._command_menu) or not _host._command_menu.is_visible_in_tree():
		return false
	if not _host._command_menu.get_global_rect().has_point(point):
		return false
	for tile_id: String in _host._command_menu.get_tile_ids():
		var button: Button = _host._command_menu.get_tile_button(tile_id)
		if button == null or not button.is_visible_in_tree() or not button.disabled:
			continue
		if button.get_global_rect().has_point(point):
			_host.get_viewport().set_input_as_handled()
			open_inspect_tile(tile_id)
			return true
	return false

func _on_menu_tile_inspected(_action: StringName, tile_id: String) -> void:
	open_inspect_tile(tile_id)

func _on_menu_header_inspected() -> void:
	open_selection_inspect()

func _inspect_targets_deps() -> Dictionary:
	return {
		"world": _host._world,
		"local_player_id": _host._local_player_id,
		"lookup_definition": Callable(_host, "_lookup_definition"),
		"effective_unit_cost": Callable(_host, "_effective_unit_cost"),
		"building_id_for_display_name": Callable(_host, "_building_id_for_display_name"),
		"selected_building_info": Callable(_host, "_selected_building_info"),
		"hero_skill_tile_ability_id": Callable(_host, "get_hero_skill_tile_ability_id"),
		"selection_hero_entity_id": Callable(_host, "_selection_hero_entity_id"),
		"next_age_id": _host._next_age_id,
		"current_age_id": _host._current_age_id,
		"age_advance_visible": _host._age_advance_visible,
		"drill_options": _host._drill_options,
		"selection_present": _host._selection_present,
		"selection_ctx": _host._selection_ctx,
		"selection_chips": _host._selection_chips,
	}

func _resolve_inspect_target_for_tile(tile_id: String) -> Dictionary:
	var tile: Dictionary = _host._command_menu.get_tile_data(tile_id)
	return HUD_INSPECT_TARGETS_SCRIPT.resolve_for_tile(tile_id, tile, _inspect_targets_deps())

func _resolve_selection_inspect_target() -> Dictionary:
	return HUD_INSPECT_TARGETS_SCRIPT.resolve_selection(_inspect_targets_deps())

func open_help(section_id: StringName = &"") -> void:
	if not _host.is_node_ready():
		return
	_ensure_help_overlay()
	if _host._help_overlay == null:
		return
	if _host._help_overlay.is_open():
		_host._help_overlay.open(section_id)
		return
	_host._help_paused_tree = false
	var tree: SceneTree = _host.get_tree()
	if tree != null and not tree.paused:
		tree.paused = true
		_host._help_paused_tree = true
	_host._help_overlay.open(section_id)
	_host.emit_signal(&"help_toggled", true)

func close_help() -> void:
	if _host._help_overlay != null and _host._help_overlay.is_open():
		_host._help_overlay.close()
	else:
		_release_help_pause()

func _ensure_help_overlay() -> void:
	if _host._help_overlay != null and is_instance_valid(_host._help_overlay):
		return
	if not _host.is_node_ready():
		return
	var packed: PackedScene = load(HELP_OVERLAY_SCENE_PATH) as PackedScene
	if packed == null:
		return
	_host._help_overlay = packed.instantiate() as HelpOverlay
	if _host._help_overlay == null:
		return
	_host._help_overlay.name = "HelpOverlay"
	_host.add_child(_host._help_overlay)
	if not _host._help_overlay.closed.is_connected(_on_help_closed):
		_host._help_overlay.closed.connect(_on_help_closed)

func _on_help_closed() -> void:
	_release_help_pause()
	_host.emit_signal(&"help_toggled", false)

func _release_help_pause() -> void:
	if not _host._help_paused_tree:
		return
	_host._help_paused_tree = false
	var tree: SceneTree = _host.get_tree()
	if tree != null:
		tree.paused = false
