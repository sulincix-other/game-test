class_name HeroEntity
extends CharacterBody3D
## Scene representation and local-authority movement body for one hero.
##
## The entity owns authoritative runtime state ([HeroState]) and follows
## navigation move orders issued by [HeroCommandService]. It never validates
## player input on its own: the command service rejects invalid orders before
## [method apply_move_order] is called. Presentation (VisualRoot, selection
## ring) is driven from this node but never feeds back into movement rules.

signal move_order_started(destination: Vector3)
signal move_order_finished()

const FALLBACK_ARRIVAL_DISTANCE: float = 0.35
# NavigationAgent3D measures waypoint arrival in 3D. The baked navmesh can sit
# up to ~0.5 m above the sampled ground on rolling terrain, so a tighter 3D
# threshold leaves the agent stuck on a waypoint whose XZ projection is already
# reached; 1.0 m lets it advance while steering still uses flat XZ direction.
const PATH_DESIRED_DISTANCE: float = 1.0
const AGENT_RADIUS: float = 0.45
const AGENT_HEIGHT: float = 1.8
const TURN_RESPONSE: float = 14.0
const DEFAULT_GRAVITY: float = 9.8
const DIRECTION_EPSILON_SQ: float = 0.0001
const VISUAL_ROOT_PATH: NodePath = ^"VisualRoot"
const SELECTION_INDICATOR_PATH: NodePath = ^"SelectionIndicator"
const NAVIGATION_AGENT_PATH: NodePath = ^"NavigationAgent3D"

@export var definition: HeroDefinition
@export var owner_peer_id: int = 1

## Authoritative runtime state, created in [method _ready] once [member definition] is known.
var state: HeroState

## Optional hero RPG key used by [HeroRpgService] (defaults to `definition.hero_id`).
var rpg_hero_id: StringName = &""
## Optional server-side RPG service attached through [method attach_rpg_service].
## While null the entity behaves exactly like the legacy hero (base stats only).
var rpg_service: HeroRpgService = null

var _visual_root: Node3D
var _selection_indicator: Node3D
var _agent: NavigationAgent3D
var _gravity: float = DEFAULT_GRAVITY
var _selected: bool = false
var _is_moving: bool = false
var _move_destination: Vector3 = Vector3.ZERO


func _ready() -> void:
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", DEFAULT_GRAVITY))
	collision_layer = CollisionLayers.HEROES
	collision_mask = CollisionLayers.WORLD
	_visual_root = get_node_or_null(VISUAL_ROOT_PATH) as Node3D
	_selection_indicator = get_node_or_null(SELECTION_INDICATOR_PATH) as Node3D
	_agent = get_node_or_null(NAVIGATION_AGENT_PATH) as NavigationAgent3D
	if definition == null:
		push_error("HeroEntity '%s' requires a HeroDefinition; movement orders are disabled." % name)
	_configure_agent()
	_ensure_state()
	_update_selection_indicator()


func _physics_process(delta: float) -> void:
	_apply_gravity(delta)
	if _is_moving:
		if _can_follow_orders():
			_update_movement(delta)
		else:
			_finish_move_order()
	if not _is_moving:
		_stop_horizontal()
	move_and_slide()


## Returns the runtime state, or null when no valid HeroDefinition is assigned.
func get_hero_state() -> HeroState:
	_ensure_state()
	return state


## Attaches the authoritative [HeroRpgService] and registers this hero instance
## when it is not registered yet. Safe to call before or after [method _ready].
func attach_rpg_service(service: HeroRpgService) -> void:
	rpg_service = service
	if rpg_service == null or definition == null:
		return
	var hero_key: StringName = get_rpg_hero_id()
	if hero_key == &"" or rpg_service.has_hero(hero_key):
		return
	rpg_service.register_hero(definition, owner_peer_id, hero_key)


func detach_rpg_service() -> void:
	rpg_service = null


## RPG state key: [member rpg_hero_id] when set, otherwise the definition id.
func get_rpg_hero_id() -> StringName:
	if rpg_hero_id != &"":
		return rpg_hero_id
	if definition != null:
		return definition.hero_id
	return &""


## Hero level from the attached RPG service (0 when no RPG state exists).
func get_rpg_level() -> int:
	if rpg_service == null:
		return 0
	return rpg_service.get_level(get_rpg_hero_id())


## Grants XP through the attached RPG service. Returns a failure Dictionary when
## no service is attached.
func grant_hero_xp(amount: int) -> Dictionary:
	if rpg_service == null:
		return {"ok": false, "reason": &"no_rpg_service", "hero_id": get_rpg_hero_id()}
	return rpg_service.grant_xp(get_rpg_hero_id(), amount)


## Movement speed including attached relic bonuses (e.g. Wolf Totem +8%).
func get_effective_move_speed() -> float:
	if definition == null:
		return 0.0
	var speed: float = definition.move_speed
	var inventory: RelicInventory = _get_rpg_relic_inventory()
	if inventory != null:
		speed *= inventory.get_effective_multiplier("move_speed_multiplier")
	return speed


## Effective max health: base definition plus hero level-up health bonuses.
func get_effective_max_health() -> float:
	if definition == null:
		return 0.0
	var health: float = definition.max_health
	if rpg_service != null and rpg_service.has_hero(get_rpg_hero_id()):
		var bonuses: Dictionary = rpg_service.get_level_bonuses(get_rpg_hero_id())
		health += float(bonuses.get("max_health_bonus", 0.0))
	return health


## Command aura modifiers from the attached RPG service ({} without one).
func get_command_aura_modifiers() -> Dictionary:
	if rpg_service == null:
		return {}
	return rpg_service.get_command_aura(get_rpg_hero_id())


## Aggregated bonuses from equipped relics ({} without an attached RPG service).
func get_relic_bonuses() -> Dictionary:
	var inventory: RelicInventory = _get_rpg_relic_inventory()
	if inventory == null:
		return {}
	return inventory.get_global_bonuses()


func _get_rpg_relic_inventory() -> RelicInventory:
	if rpg_service == null:
		return null
	var hero_key: StringName = get_rpg_hero_id()
	if hero_key == &"" or not rpg_service.has_hero(hero_key):
		return null
	return rpg_service.get_relic_inventory(hero_key)


## True while the hero is alive and may be selected or receive orders.
func is_selectable() -> bool:
	var hero_state: HeroState = get_hero_state()
	return hero_state != null and hero_state.is_alive()


## Toggles the gold selection ring. Dead heroes never show it.
func set_selected(selected: bool) -> void:
	_selected = selected
	_update_selection_indicator()


## Starts (or replaces) a move order. Only [HeroCommandService] should call this
## after validating the request. Already dead or unconfigured heroes ignore it.
func apply_move_order(destination: Vector3) -> void:
	if not _can_follow_orders() or not destination.is_finite():
		return
	if _is_moving:
		_finish_move_order()
	_move_destination = destination
	_is_moving = true
	_stop_horizontal()
	# Off-mesh targets are clamped by the navigation query; arrival is checked
	# against both the requested point and the resulting final path point.
	_agent.target_position = destination
	move_order_started.emit(destination)


## Cancels the current move order. Emits [signal move_order_finished] once if the
## hero was moving; safe to call while idle.
func stop_movement() -> void:
	_stop_horizontal()
	_finish_move_order()


func is_moving() -> bool:
	return _is_moving


## Requested destination of the active order, or Vector3.ZERO while idle.
func get_move_destination() -> Vector3:
	return _move_destination if _is_moving else Vector3.ZERO


func _ensure_state() -> void:
	if state != null or definition == null:
		return
	var errors: PackedStringArray = definition.validate()
	if not errors.is_empty():
		push_warning("HeroEntity definition '%s' has validation errors: %s" % [definition.hero_id, "; ".join(errors)])
	state = HeroState.new(definition, owner_peer_id)
	state.died.connect(_on_state_died)


func _configure_agent() -> void:
	if _agent == null:
		return
	_agent.path_desired_distance = PATH_DESIRED_DISTANCE
	_agent.target_desired_distance = _get_arrival_distance()
	_agent.avoidance_enabled = false
	_agent.radius = AGENT_RADIUS
	_agent.height = AGENT_HEIGHT
	if is_inside_tree():
		_agent.set_navigation_map(get_world_3d().navigation_map)


func _can_follow_orders() -> bool:
	if definition == null or state == null or not state.is_alive():
		return false
	if definition.move_speed <= 0.0:
		return false
	if _agent == null:
		_agent = get_node_or_null(NAVIGATION_AGENT_PATH) as NavigationAgent3D
	return _agent != null


func _update_movement(delta: float) -> void:
	var nav_map: RID = _agent.get_navigation_map()
	if not nav_map.is_valid() or NavigationServer3D.map_get_iteration_id(nav_map) == 0:
		_stop_horizontal()
		return
	if _is_at_flat_point(_move_destination):
		_finish_move_order()
		return
	# NavigationAgent3D only evaluates its lazy path query inside its non-const
	# getters (is_navigation_finished / get_next_path_position /
	# is_target_reachable). get_current_navigation_path() alone never triggers a
	# query, so always poll a state getter before reading the path.
	# Poll a state getter first to force the lazy query, but do not finish on
	# is_navigation_finished(): it trips in 3D once the agent is within
	# path_desired_distance (1.0 m) of the target, which would stop heroes up
	# to a metre short. Arrival is decided by flat XZ distance instead.
	_agent.is_navigation_finished()
	var path: PackedVector3Array = _agent.get_current_navigation_path()
	if path.is_empty():
		# No path yet: the navigation map has not answered for this target.
		_stop_horizontal()
		return
	# The final path point is the requested destination, or the closest
	# reachable point when the request is off the navigation mesh.
	if _is_at_flat_point(path[path.size() - 1]):
		_finish_move_order()
		return
	var next_position: Vector3 = _agent.get_next_path_position()
	var to_next: Vector3 = next_position - global_position
	to_next.y = 0.0
	if to_next.length_squared() <= DIRECTION_EPSILON_SQ:
		_stop_horizontal()
		return
	var direction: Vector3 = to_next.normalized()
	var speed: float = get_effective_move_speed()
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	_rotate_visual(direction, delta)


func _finish_move_order() -> void:
	if not _is_moving:
		return
	_is_moving = false
	_move_destination = Vector3.ZERO
	_stop_horizontal()
	if _agent != null:
		_agent.target_position = global_position
	move_order_finished.emit()


func _apply_gravity(delta: float) -> void:
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= _gravity * delta


func _stop_horizontal() -> void:
	velocity.x = 0.0
	velocity.z = 0.0


func _rotate_visual(direction: Vector3, delta: float) -> void:
	if _visual_root == null:
		_visual_root = get_node_or_null(VISUAL_ROOT_PATH) as Node3D
	if _visual_root == null:
		return
	# VisualRoot models face -Z, so yaw maps -Z onto the travel direction.
	var target_yaw: float = atan2(-direction.x, -direction.z)
	var weight: float = clampf(TURN_RESPONSE * delta, 0.0, 1.0)
	_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, weight)


func _get_arrival_distance() -> float:
	if definition != null and definition.arrival_distance > 0.0:
		return definition.arrival_distance
	return FALLBACK_ARRIVAL_DISTANCE


func _is_at_flat_point(point: Vector3) -> bool:
	var arrival: float = _get_arrival_distance()
	var dx: float = global_position.x - point.x
	var dz: float = global_position.z - point.z
	return dx * dx + dz * dz <= arrival * arrival


func _update_selection_indicator() -> void:
	if _selection_indicator == null:
		_selection_indicator = get_node_or_null(SELECTION_INDICATOR_PATH) as Node3D
	if _selection_indicator != null:
		_selection_indicator.visible = _selected and is_selectable()


func _on_state_died() -> void:
	_selected = false
	_update_selection_indicator()
	stop_movement()
