class_name HeroMountPresenter
extends Node3D
## Client-side presentation for the hero's Warhorse mount.
##
## Listens to the world's `hero_mount_changed`, `hero_skill_used`,
## `hero_spawned` and `hero_died` signals and, while a player's hero is mounted,
## attaches a primitive warhorse (`MountHorse`) under the hero's VisualRoot and
## lifts the rider model onto the saddle (+[constant SEAT_LIFT]). On dismount,
## death or hero replacement the horse is removed and every lifted node gets
## its rest transform back. Never mutates gameplay state (speed, movement and
## cooldowns stay server-authoritative).

const HORSE_NODE_NAME: String = "MountHorse"
const META_REST: StringName = &"hero_mount_rest"
## Vertical offset applied to the rider model so it sits on the saddle.
const SEAT_LIFT: float = 0.85
const SYNC_INTERVAL: float = 0.25
const MARKER_NAMES: Array[String] = ["TeamBaseDisc", "TeamBanner", "MountHorse"]

var _world: Node = null
var _connections: Array = []
## player_id -> {hero: SkirmishUnitEntity, visual_root: Node3D, horse: Node3D, lifted: Array[Dictionary]}
var _mounted: Dictionary = {}
var _sync_elapsed: float = 0.0


func _ready() -> void:
	set_process(true)


func _process(delta: float) -> void:
	if not _mounted.is_empty() or _world != null:
		_sync_elapsed += delta
		if _sync_elapsed >= SYNC_INTERVAL:
			_sync_elapsed = 0.0
			sync_now()


## Binds the presenter to the live world and syncs current mount states.
func configure(world: Node) -> void:
	_disconnect_world()
	clear_all()
	_world = world
	if _world != null and is_instance_valid(_world):
		_connect_world_signal(&"hero_mount_changed", _on_mount_changed)
		_connect_world_signal(&"hero_skill_used", _on_skill_used)
		_connect_world_signal(&"hero_spawned", _on_hero_spawned)
		_connect_world_signal(&"hero_died", _on_hero_died)
	sync_now()


## Immediately reconciles mount visual state with the authoritative world.
func sync_now() -> void:
	for raw_pid: Variant in _mounted.keys():
		var pid: int = int(raw_pid)
		var state: Dictionary = _mounted.get(pid, {}) as Dictionary
		var hero: Variant = state.get("hero")
		if not (hero is Node3D) or not is_instance_valid(hero) or _get_hero(pid) != hero:
			_dismount_player(pid)
	if _world == null or not is_instance_valid(_world) or not _world.has_method("is_hero_mounted"):
		return
	var player_ids: Array[int] = _active_player_ids()
	for pid: int in player_ids:
		var mounted_now: bool = bool(_world.call("is_hero_mounted", pid))
		if mounted_now and not _mounted.has(pid):
			_mount_player(pid)
		elif not mounted_now and _mounted.has(pid):
			_dismount_player(pid)


## Applies a mount state for [param player_id] (used by signals and tests).
func apply_mount_state(player_id: int, mounted: bool) -> void:
	if mounted:
		_mount_player(player_id)
	else:
		_dismount_player(player_id)


## True while the presenter shows a horse for [param player_id]'s hero.
func is_mounted(player_id: int) -> bool:
	return _mounted.has(player_id)


## The horse node shown for [param player_id] (null when not mounted).
func get_horse(player_id: int) -> Node3D:
	var state: Variant = _mounted.get(player_id)
	if state is Dictionary:
		var horse: Variant = (state as Dictionary).get("horse")
		if horse is Node3D and is_instance_valid(horse):
			return horse as Node3D
	return null


## Player ids currently shown mounted, sorted ascending.
func get_mounted_player_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_pid: Variant in _mounted.keys():
		ids.append(int(raw_pid))
	ids.sort()
	return ids


## Number of VisualRoot children lifted onto the saddle for [param player_id].
func get_lifted_node_count(player_id: int) -> int:
	var state: Variant = _mounted.get(player_id)
	if not (state is Dictionary):
		return 0
	var lifted: Variant = (state as Dictionary).get("lifted")
	return (lifted as Array).size() if lifted is Array else 0


## Rider lift applied while mounted (metres); exposed for tests and camera code.
func get_seat_lift() -> float:
	return SEAT_LIFT


## Restores every lifted rider and removes every horse, then disconnects.
func clear_all() -> void:
	for raw_pid: Variant in _mounted.keys():
		_dismount_player(int(raw_pid))
	_mounted.clear()


## One-shot teardown for match exit: restores visuals and drops world signals.
func detach() -> void:
	_disconnect_world()
	clear_all()
	_world = null


## Builds the primitive warhorse (faces +Z, hooves at y = 0, saddle ~1.6 m).
static func build_horse_model() -> Node3D:
	var root := Node3D.new()
	root.name = "WarhorseModel"
	# Horse body: bay barrel, arched neck, head, muzzle, ears, eyes, mane, tail and hooves.
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.62, 0.64, 1.45), Vector3(0.0, 1.15, 0.0))
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.36, 0.74, 0.42), Vector3(0.0, 1.55, 0.58), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.28, 0.30, 0.56), Vector3(0.0, 1.93, 0.88), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_dark", Vector3(0.22, 0.20, 0.26), Vector3(0.0, 1.82, 1.12), Vector3(18.0, 0.0, 0.0))
	for ear_side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(root, &"horse_bay", Vector3(0.08, 0.16, 0.07), Vector3(ear_side * 0.09, 2.12, 0.78), Vector3(-10.0, 0.0, ear_side * -8.0))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.05, 0.08, Vector3(ear_side * 0.135, 1.98, 0.99))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.045, 0.07, Vector3(ear_side * 0.095, 1.85, 1.23))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.10, 0.66, 0.20), Vector3(0.0, 1.70, 0.48), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.12, 0.56, 0.14), Vector3(0.0, 1.02, -0.80), Vector3(-18.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		for end_z: float in [-0.52, 0.52]:
			PlaceholderPalette.box(root, &"horse_bay", Vector3(0.17, 0.84, 0.19), Vector3(side * 0.20, 0.42, end_z))
			PlaceholderPalette.box(root, &"horse_dark", Vector3(0.185, 0.40, 0.205), Vector3(side * 0.20, 0.25, end_z))
			PlaceholderPalette.box(root, &"steel_dark", Vector3(0.21, 0.12, 0.23), Vector3(side * 0.20, 0.06, end_z + 0.02))
	# Team-tinted caparison with gold border, chest barding and side panels.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.68, 0.08, 0.64), Vector3(0.0, 1.51, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.74, 0.06, 0.70), Vector3(0.0, 1.465, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.76, 0.06, 0.10), Vector3(0.0, 1.45, 0.33))
	PlaceholderPalette.box(root, &"gold", Vector3(0.76, 0.06, 0.10), Vector3(0.0, 1.45, -0.37))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.66, 0.44, 0.08), Vector3(0.0, 1.12, 0.74))
	PlaceholderPalette.box(root, &"gold", Vector3(0.68, 0.42, 0.075), Vector3(0.0, 1.13, 0.79))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.16, 0.16, 0.05), Vector3(0.0, 1.14, 0.83), Vector3(0.0, 0.0, 45.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.06, 0.44, 0.48), Vector3(side * 0.37, 1.22, -0.02))
		PlaceholderPalette.box(root, &"gold", Vector3(0.065, 0.06, 0.50), Vector3(side * 0.37, 1.46, -0.02))
	# Empty saddle, pommel, cantle, stirrups, reins and bedroll.
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.40, 0.10, 0.52), Vector3(0.0, 1.56, -0.04))
	PlaceholderPalette.box(root, &"gold", Vector3(0.44, 0.05, 0.58), Vector3(0.0, 1.505, -0.04))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.10, 0.22, 0.10), Vector3(0.0, 1.66, 0.24))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.34, 0.24, 0.09), Vector3(0.0, 1.66, -0.34))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.05, 0.09, Vector3(0.0, 1.79, 0.24))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"leather_dark", Vector3(0.045, 0.50, 0.07), Vector3(side * 0.36, 1.22, 0.02))
		PlaceholderPalette.torus(root, &"steel_dark", 0.07, 0.11, Vector3(side * 0.37, 0.96, 0.02), Vector3(0.0, 0.0, 90.0), 8, 4)
		PlaceholderPalette.box(root, &"leather", Vector3(0.03, 0.04, 0.52), Vector3(side * 0.22, 1.80, 0.70), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.30, 0.12, 0.20), Vector3(0.0, 1.64, -0.44), Vector3(12.0, 0.0, 0.0))
	return root


func _mount_player(player_id: int) -> bool:
	if _mounted.has(player_id) or _world == null or not is_instance_valid(_world):
		return false
	var hero: SkirmishUnitEntity = _get_hero(player_id)
	if hero == null or not is_instance_valid(hero) or not hero.has_method("get_visual_root"):
		return false
	var visual_root: Node3D = hero.call("get_visual_root") as Node3D
	if visual_root == null or not is_instance_valid(visual_root):
		return false
	_restore_stale_horse(visual_root)
	var horse: Node3D = build_horse_model()
	horse.name = HORSE_NODE_NAME
	horse.position = Vector3.ZERO
	visual_root.add_child(horse)
	var lifted: Array[Dictionary] = []
	var rest_map: Dictionary = {}
	for child: Node in visual_root.get_children():
		if child == horse or not (child is Node3D):
			continue
		if MARKER_NAMES.has(String(child.name)):
			continue
		var node3d: Node3D = child as Node3D
		lifted.append({"node": node3d, "rest": node3d.position})
		rest_map[node3d] = node3d.position
		node3d.position = node3d.position + Vector3(0.0, SEAT_LIFT, 0.0)
	visual_root.set_meta(META_REST, rest_map)
	TeamColorApplier.apply_to_hero(visual_root, _resolve_team_color(player_id))
	_mounted[player_id] = {"hero": hero, "visual_root": visual_root, "horse": horse, "lifted": lifted}
	return true


func _dismount_player(player_id: int) -> void:
	var state: Variant = _mounted.get(player_id)
	_mounted.erase(player_id)
	if not (state is Dictionary):
		return
	var lifted: Variant = (state as Dictionary).get("lifted")
	if lifted is Array:
		for item: Variant in lifted as Array:
			if not (item is Dictionary):
				continue
			var entry: Dictionary = item as Dictionary
			var node: Variant = entry.get("node")
			if node is Node3D and is_instance_valid(node):
				(node as Node3D).position = entry.get("rest", Vector3.ZERO) as Vector3
	var horse: Variant = (state as Dictionary).get("horse")
	if horse is Node3D and is_instance_valid(horse):
		var horse_node: Node3D = horse as Node3D
		if horse_node.get_parent() != null:
			horse_node.get_parent().remove_child(horse_node)
		horse_node.queue_free()
	var visual_root: Variant = (state as Dictionary).get("visual_root")
	if visual_root is Node3D and is_instance_valid(visual_root) and (visual_root as Node3D).has_meta(META_REST):
		(visual_root as Node3D).remove_meta(META_REST)


func _restore_stale_horse(visual_root: Node3D) -> void:
	var existing: Node = visual_root.get_node_or_null(NodePath(HORSE_NODE_NAME))
	if existing != null:
		visual_root.remove_child(existing)
		existing.queue_free()
	if visual_root.has_meta(META_REST):
		var rest_map: Variant = visual_root.get_meta(META_REST)
		if rest_map is Dictionary:
			for node: Variant in (rest_map as Dictionary).keys():
				if node is Node3D and is_instance_valid(node):
					(node as Node3D).position = (rest_map as Dictionary).get(node, Vector3.ZERO) as Vector3
		visual_root.remove_meta(META_REST)


func _get_hero(player_id: int) -> SkirmishUnitEntity:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_hero_unit"):
		return null
	return _world.call("get_hero_unit", player_id) as SkirmishUnitEntity


func _active_player_ids() -> Array[int]:
	var ids: Array[int] = []
	if _world != null and is_instance_valid(_world) and _world.has_method("get_active_player_ids"):
		var raw: Variant = _world.call("get_active_player_ids")
		if raw is Array:
			for item: Variant in raw as Array:
				ids.append(int(item))
	if ids.is_empty():
		for raw_pid: Variant in _mounted.keys():
			ids.append(int(raw_pid))
	return ids


func _resolve_team_color(player_id: int) -> Color:
	if _world != null and is_instance_valid(_world):
		for method_name: StringName in [&"get_player_team_color", &"get_player_color"]:
			if _world.has_method(method_name):
				var raw: Variant = _world.call(method_name, player_id)
				if raw is Color:
					return raw as Color
	return TeamColors.get_team_color(player_id)


func _on_mount_changed(player_id: int, mounted: bool) -> void:
	apply_mount_state(player_id, mounted)


func _on_skill_used(payload: Dictionary) -> void:
	if StringName(payload.get("ability_id", &"")) != HeroSkillRules.ABILITY_WARHORSE:
		return
	apply_mount_state(int(payload.get("player_id", 0)), bool(payload.get("mounted", false)))


func _on_hero_spawned(player_id: int, _hero: Variant = null) -> void:
	# A recalled/respawned hero is never mounted; do not consult the service
	# here (its mount flag may still describe the previous hero until its tick).
	_dismount_player(player_id)
	_mounted.erase(player_id)


func _on_hero_died(player_id: int, _hero_id: Variant = null) -> void:
	_dismount_player(player_id)


func _connect_world_signal(signal_name: StringName, callback: Callable) -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_signal(signal_name):
		return
	var sig: Signal = Signal(_world, signal_name)
	if not sig.is_connected(callback):
		sig.connect(callback)
		_connections.append([sig, callback])


func _disconnect_world() -> void:
	for item: Variant in _connections:
		if not (item is Array):
			continue
		var pair: Array = item as Array
		if pair.size() != 2:
			continue
		var sig: Signal = pair[0] as Signal
		var callback: Callable = pair[1] as Callable
		if sig.is_connected(callback):
			sig.disconnect(callback)
	_connections.clear()
