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
## player_id -> HeroMountAnimator (one per mounted hero, bound to MountHorse).
var _animators: Dictionary = {}
var _auto_process: bool = true


func _ready() -> void:
	set_process(_auto_process)


func _process(delta: float) -> void:
	if _auto_process:
		advance(delta)


## Enables or disables automatic per-frame gait/idle animation (tests and the
## pause hook drive [method advance] deterministically while disabled).
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(enabled)


func is_auto_processing() -> bool:
	return _auto_process


## Advances every mounted horse's animation by [param delta] seconds and runs
## the mount-state sync poll. Deterministic: the same delta + hero motion
## sequence produces identical poses.
func advance(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if not _mounted.is_empty() or _world != null:
		_sync_elapsed += delta
		if _sync_elapsed >= SYNC_INTERVAL:
			_sync_elapsed = 0.0
			sync_now()
	for raw_pid: Variant in _mounted.keys():
		_advance_player(int(raw_pid), delta)


## Animator bound to [param player_id]'s horse (null when not mounted).
func get_animator(player_id: int) -> HeroMountAnimator:
	var raw: Variant = _animators.get(player_id)
	if raw is HeroMountAnimator:
		return raw as HeroMountAnimator
	return null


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


## Builds the primitive warhorse (faces +Z, hooves at y = 0, saddle ~1.6 m)
## with joint pivots for [HeroMountAnimator]: `Body` (barrel, gear, rider legs),
## `NeckHead` (+ `EarL`/`EarR`), `TailPivot` and four `QuadLeg*` leg pivots at
## the shoulder/hip (top of each leg). Pivot groups rest at zero rotation.
static func build_horse_model() -> Node3D:
	var root := Node3D.new()
	root.name = "WarhorseModel"
	var body: Node3D = PlaceholderPalette.group(root, "Body")
	PlaceholderPalette.box(body, &"horse_bay", Vector3(0.62, 0.64, 1.45), Vector3(0.0, 1.15, 0.0))
	# Team-tinted caparison with gold border, chest barding and side panels.
	PlaceholderPalette.box(body, &"team_blue", Vector3(0.68, 0.08, 0.64), Vector3(0.0, 1.51, -0.02))
	PlaceholderPalette.box(body, &"gold", Vector3(0.74, 0.06, 0.70), Vector3(0.0, 1.465, -0.02))
	PlaceholderPalette.box(body, &"gold", Vector3(0.76, 0.06, 0.10), Vector3(0.0, 1.45, 0.33))
	PlaceholderPalette.box(body, &"gold", Vector3(0.76, 0.06, 0.10), Vector3(0.0, 1.45, -0.37))
	PlaceholderPalette.box(body, &"team_blue", Vector3(0.66, 0.44, 0.08), Vector3(0.0, 1.12, 0.74))
	PlaceholderPalette.box(body, &"gold", Vector3(0.68, 0.42, 0.075), Vector3(0.0, 1.13, 0.79))
	PlaceholderPalette.box(body, &"gold_bright", Vector3(0.16, 0.16, 0.05), Vector3(0.0, 1.14, 0.83), Vector3(0.0, 0.0, 45.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(body, &"team_blue_dark", Vector3(0.06, 0.44, 0.48), Vector3(side * 0.37, 1.22, -0.02))
		PlaceholderPalette.box(body, &"gold", Vector3(0.065, 0.06, 0.50), Vector3(side * 0.37, 1.46, -0.02))
	# Saddle, pommel, cantle, stirrups and bedroll.
	PlaceholderPalette.box(body, &"leather_dark", Vector3(0.40, 0.10, 0.52), Vector3(0.0, 1.56, -0.04))
	PlaceholderPalette.box(body, &"gold", Vector3(0.44, 0.05, 0.58), Vector3(0.0, 1.505, -0.04))
	PlaceholderPalette.box(body, &"leather_dark", Vector3(0.10, 0.22, 0.10), Vector3(0.0, 1.66, 0.24))
	PlaceholderPalette.box(body, &"leather_dark", Vector3(0.34, 0.24, 0.09), Vector3(0.0, 1.66, -0.34))
	PlaceholderPalette.sphere(body, &"gold_bright", 0.05, 0.09, Vector3(0.0, 1.79, 0.24))
	PlaceholderPalette.box(body, &"cloth_cream", Vector3(0.30, 0.12, 0.20), Vector3(0.0, 1.64, -0.44), Vector3(12.0, 0.0, 0.0))
	# Gripping rider legs (thigh + boot) astride the barrel, pivoting at the hip.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(body, &"leather_dark", Vector3(0.045, 0.50, 0.07), Vector3(side * 0.36, 1.22, 0.02))
		PlaceholderPalette.torus(body, &"steel_dark", 0.07, 0.11, Vector3(side * 0.37, 0.96, 0.02), Vector3(0.0, 0.0, 90.0), 8, 4)
		var rider_leg: Node3D = PlaceholderPalette.group(body, "RiderLegLeft" if side < 0.0 else "RiderLegRight", Vector3(side * 0.40, 1.36, -0.02))
		PlaceholderPalette.box(rider_leg, &"team_blue_dark", Vector3(0.15, 0.52, 0.22), Vector3(0.0, -0.24, 0.0))
		PlaceholderPalette.box(rider_leg, &"iron_dark", Vector3(0.17, 0.18, 0.30), Vector3(0.0, -0.47, 0.04))
	# Neck/head pivot at the base of the neck: neck, head, muzzle, mane, ears, eyes and reins.
	var neck: Node3D = PlaceholderPalette.group(body, "NeckHead", Vector3(0.0, 1.42, 0.42))
	PlaceholderPalette.box(neck, &"horse_bay", Vector3(0.36, 0.74, 0.42), Vector3(0.0, 0.13, 0.16), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(neck, &"horse_bay", Vector3(0.28, 0.30, 0.56), Vector3(0.0, 0.51, 0.46), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(neck, &"horse_dark", Vector3(0.22, 0.20, 0.26), Vector3(0.0, 0.40, 0.70), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(neck, &"hair_dark", Vector3(0.10, 0.66, 0.20), Vector3(0.0, 0.28, 0.06), Vector3(25.0, 0.0, 0.0))
	for ear_side: float in [-1.0, 1.0]:
		var ear: Node3D = PlaceholderPalette.group(neck, "EarL" if ear_side < 0.0 else "EarR", Vector3(ear_side * 0.09, 0.70, 0.36))
		PlaceholderPalette.prism(ear, &"horse_bay", Vector3(0.08, 0.16, 0.07), Vector3.ZERO, Vector3(-10.0, 0.0, ear_side * -8.0))
		PlaceholderPalette.sphere(neck, &"hair_dark", 0.05, 0.08, Vector3(ear_side * 0.135, 0.56, 0.57))
		PlaceholderPalette.sphere(neck, &"hair_dark", 0.045, 0.07, Vector3(ear_side * 0.095, 0.43, 0.81))
		PlaceholderPalette.box(neck, &"leather", Vector3(0.03, 0.04, 0.52), Vector3(ear_side * 0.22, 0.38, 0.28), Vector3(18.0, 0.0, 0.0))
	# Tail pivot at the dock.
	var tail: Node3D = PlaceholderPalette.group(body, "TailPivot", Vector3(0.0, 1.28, -0.72))
	PlaceholderPalette.box(tail, &"hair_dark", Vector3(0.12, 0.56, 0.14), Vector3(0.0, -0.26, -0.08), Vector3(-18.0, 0.0, 0.0))
	# Four leg pivots at shoulder/hip (top of each leg) so legs swing from the body.
	for side: float in [-1.0, 1.0]:
		for end_z: float in [-0.52, 0.52]:
			var leg_name: String = "QuadLeg"
			leg_name += ("F" if end_z > 0.0 else "R")
			leg_name += ("L" if side < 0.0 else "R")
			var leg: Node3D = PlaceholderPalette.group(body, leg_name, Vector3(side * 0.20, 0.84, end_z))
			PlaceholderPalette.box(leg, &"horse_bay", Vector3(0.17, 0.84, 0.19), Vector3(0.0, -0.42, 0.0))
			PlaceholderPalette.box(leg, &"horse_dark", Vector3(0.185, 0.40, 0.205), Vector3(0.0, -0.59, 0.0))
			PlaceholderPalette.box(leg, &"steel_dark", Vector3(0.21, 0.12, 0.23), Vector3(0.0, -0.78, 0.02))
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
	var animator := HeroMountAnimator.new()
	animator.bind(horse, _resolve_reference_speed(hero))
	animator.play_mount_transition()
	_animators[player_id] = animator
	return true


func _dismount_player(player_id: int) -> void:
	var state: Variant = _mounted.get(player_id)
	_mounted.erase(player_id)
	_animators.erase(player_id)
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


func _advance_player(player_id: int, delta: float) -> void:
	var state: Variant = _mounted.get(player_id)
	var animator: HeroMountAnimator = get_animator(player_id)
	if not (state is Dictionary) or animator == null:
		return
	var hero: Variant = (state as Dictionary).get("hero")
	if not (hero is Node3D) or not is_instance_valid(hero):
		return
	var hero_node: Node3D = hero as Node3D
	var alive: bool = true
	if hero_node.has_method("is_alive"):
		alive = bool(hero_node.call("is_alive"))
	animator.advance(delta, hero_node.global_position, hero_node.rotation.y, alive, _resolve_reference_speed(hero_node))


func _resolve_reference_speed(hero: Node3D) -> float:
	if hero == null or not is_instance_valid(hero) or not hero.has_method("get_move_speed"):
		return 0.0
	var raw: Variant = hero.call("get_move_speed")
	if raw is float or raw is int:
		var value: float = float(raw)
		if is_finite(value) and value >= UnitGaitRules.MIN_REFERENCE_SPEED:
			return value
	return 0.0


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
	_animators.erase(player_id)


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
