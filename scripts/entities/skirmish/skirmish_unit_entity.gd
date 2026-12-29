class_name SkirmishUnitEntity
extends CharacterBody3D
## Runtime skirmish unit: health state, current task, worker carrying and movement.
##
## The entity stores task data and performs small deterministic movement steps;
## SkirmishWorld owns all rules (gathering, construction, combat, deaths).
## Movement is direct XZ steering without physics so the simulation runs the
## same headless and rendered; the world re-snaps Y to terrain height.

const UnitModelBatch = preload("res://scripts/presentation/performance/unit_model_batcher.gd")

const TASK_IDLE: StringName = &"idle"
const TASK_MOVE: StringName = &"move"
const TASK_GATHER: StringName = &"gather"
const TASK_DELIVER: StringName = &"deliver"
const TASK_BUILD: StringName = &"build"
const TASK_REPAIR: StringName = &"repair"
const TASK_DEMOLISH: StringName = &"demolish"
const TASK_ATTACK: StringName = &"attack"
const TASK_CARRY: StringName = &"carry"
const TASK_PLANT: StringName = &"plant"

const PHASE_TO_NODE: StringName = &"to_node"
const PHASE_HARVEST: StringName = &"harvest"
const PHASE_TO_DROPOFF: StringName = &"to_dropoff"

const TEAM_FALLBACK_COLORS: Dictionary = {
	1: Color("#3f7fbf"),
	2: Color("#bf4a3f"),
}

var entity_id: int = 0
var definition: UnitDefinition = null
var owner_player_id: int = 0

var _state: UnitState = null
var _task: StringName = TASK_IDLE
var _task_target_id: int = 0
var _gather_phase: StringName = &""
var _gather_node_id: int = 0
var _dropoff_id: int = 0
var _move_target: Vector3 = Vector3.ZERO
var _plant_target: Vector3 = Vector3.INF
var _move_via: Array[Vector3] = []
var _is_moving: bool = false
var _attack_cooldown: float = 0.0
var _carried_kind: StringName = &""
var _carried_amount: int = 0
var _carried_sheep_id: int = 0
var _harvest_buffer: float = 0.0
var _selected: bool = false
var _visual_root: Node3D = null
var _selection_indicator: MeshInstance3D = null
var _last_cue_mode: int = -1
var _specialization: WorkerSpecializationDefinition = null
var _specialization_gear: Node3D = null
var _economy_gather_multiplier: float = 1.0
var _economy_build_multiplier: float = 1.0
## Hero skill (Warhorse) movement multiplier; 1.0 for every unmounted unit.
var _mount_speed_multiplier: float = 1.0
## Incoming damage multiplier while mounted; 1.0 for every unmounted unit.
var _mount_damage_taken_multiplier: float = 1.0
## Relic army speed multiplier (Wolf Totem); 1.0 without an equipped relic.
var _relic_move_speed_multiplier: float = 1.0
## Hero RPG level bonuses applied on top of resolved definition/tech stats.
var _hero_level_max_health_bonus: float = 0.0
var _hero_level_attack_damage_bonus: float = 0.0
var _hero_armor_bonus: float = 0.0
var _movement_blocker: Callable = Callable()
var _movement_blocker_nav: SkirmishWorldNavigation = null
var _movement_blocker_radius: float = 0.0
var _movement_blocker_domain: StringName = &"land"
var _movement_blocked: bool = false
var _step_blocked: bool = false
## Last XZ position snapped to terrain height; spacing pushes only re-sample
## terrain once the body drifts far enough from this anchor.
var _ground_anchor_x: float = NAN
var _ground_anchor_z: float = NAN
## Resolved stat overrides from technology/age effects (empty = definition stats).
var _resolved_stats: Dictionary = {}
var _is_worker_cached: bool = false
var _is_naval_cached: bool = false
var _base_attack_damage: float = 0.0
var _base_attack_range: float = 0.0
var _base_move_speed: float = 0.0
var _vision_range_cached: float = 9.0
var _spacing_body_radius: float = -1.0


## Configures the unit before it enters the tree. Call once per instance.
## [param p_stats] optionally carries resolved stats from
## [method SkirmishTechBonuses.resolve_unit_stats]; an empty dictionary keeps
## the definition's base stats.
func setup(
	p_entity_id: int,
	p_definition: UnitDefinition,
	p_owner_player_id: int,
	p_stats: Dictionary = {}
) -> void:
	entity_id = p_entity_id
	definition = p_definition
	owner_player_id = p_owner_player_id
	_resolved_stats = _sanitize_resolved_stats(p_stats)
	_refresh_cached_stats()
	_state = UnitState.new(owner_player_id, _base_max_health())
	name = "Unit_%d" % entity_id
	_ensure_visuals()


func _ready() -> void:
	_ensure_visuals()
	set_process(false)
func _process(_delta: float) -> void:
	pass
func _is_friendly_owner() -> bool:
	return owner_player_id == TeamColors.PLAYER_ID


## Re-applies team palette colors, the non-color team shape emblem and the
## selection ring cue (double friendly / dashed enemy) for the active mode.
func refresh_accessibility_visuals(_mode: int = 0) -> void:
	_last_cue_mode = AccessibilityPalette.get_active_mode()
	AccessibilityModeWatcher.watch(Callable(self, "refresh_accessibility_visuals"))
	if _visual_root != null:
		var team_color: Color = TeamColors.get_team_color(owner_player_id)
		TeamColorApplier.apply_to_model(
			_visual_root,
			team_color,
			get_selection_radius() + 0.1,
			false,
			1.9,
			owner_player_id, 1, false
		)
		var fallback: MeshInstance3D = _visual_root.get_node_or_null("FallbackVisual") as MeshInstance3D
		if fallback != null:
			var fallback_material: StandardMaterial3D = fallback.material_override as StandardMaterial3D
			if fallback_material != null:
				var cues_on: bool = AccessibilityPalette.cues_enabled(_last_cue_mode)
				fallback_material.albedo_color = (
					team_color if cues_on
					else TEAM_FALLBACK_COLORS.get(owner_player_id, Color("#8a8a8a")) as Color
				)
	if _selection_indicator != null:
		SkirmishSelectionIndicator.apply_style(
			_selection_indicator,
			get_selection_radius() + 0.12,
			0.06,
			_is_friendly_owner(),
			owner_player_id,
			_last_cue_mode
		)
		_selection_indicator.visible = _selected


func get_state() -> UnitState:
	return _state


func get_definition() -> UnitDefinition:
	return definition


## Transfers ownership (Priest conversion / revert): updates the runtime state
## owner, clears carried cargo and every order, and re-tints teammate visuals.
func set_owner_player_id(new_owner_player_id: int) -> void:
	if new_owner_player_id <= 0:
		return
	owner_player_id = new_owner_player_id
	if _state != null:
		_state.owner_player_id = new_owner_player_id
	clear_carried()
	clear_carried_sheep()
	order_stop()
	refresh_accessibility_visuals()


func is_worker() -> bool:
	return _is_worker_cached


func is_naval() -> bool:
	return _is_naval_cached


func is_alive() -> bool:
	return _state != null and _state.is_alive()


func get_health() -> float:
	return _state.get_current_health() if _state != null else 0.0


func get_max_health() -> float:
	return _state.get_max_health() if _state != null else 0.0


# --- Resolved (technology/age-adjusted) stats -------------------------------

## Effective movement speed used by [method advance_towards]. Slowed by
## [constant LivestockRules.CARRY_SPEED_MULTIPLIER] while carrying a sheep and
## scaled by the hero mount multiplier (1.0 unless mounted via Warhorse).
func get_move_speed() -> float:
	if _carried_sheep_id <= 0:
		return _base_move_speed * _mount_speed_multiplier * _relic_move_speed_multiplier
	return _base_move_speed * LivestockRules.get_carry_speed_multiplier(true) \
		* _mount_speed_multiplier * _relic_move_speed_multiplier


## Sets the mount speed multiplier (sanitized to 1.0..3.0; invalid values
## restore 1.0). No-op when unchanged.
func set_mount_speed_multiplier(multiplier: float) -> void:
	var sanitized: float = 1.0
	if is_finite(multiplier) and multiplier > 0.0:
		sanitized = clampf(multiplier, 1.0, 3.0)
	if is_equal_approx(sanitized, _mount_speed_multiplier):
		return
	_mount_speed_multiplier = sanitized


## Current mount speed multiplier (1.0 when unmounted).
func get_mount_speed_multiplier() -> float:
	return _mount_speed_multiplier


## Sets the incoming damage multiplier applied while mounted (sanitized to
## 0.1..5.0; invalid values restore 1.0).
func set_mount_damage_taken_multiplier(multiplier: float) -> void:
	var sanitized: float = 1.0
	if is_finite(multiplier) and multiplier > 0.0:
		sanitized = clampf(multiplier, 0.1, 5.0)
	_mount_damage_taken_multiplier = sanitized


## Current mounted incoming-damage multiplier (1.0 when unmounted).
func get_mount_damage_taken_multiplier() -> float:
	return _mount_damage_taken_multiplier


## Sets the relic army speed multiplier (sanitized to 0.5..2.0; invalid = 1.0).
func set_relic_move_speed_multiplier(multiplier: float) -> void:
	var sanitized: float = 1.0
	if is_finite(multiplier) and multiplier > 0.0:
		sanitized = clampf(multiplier, 0.5, 2.0)
	_relic_move_speed_multiplier = sanitized


## Current relic move speed multiplier (1.0 without a relic).
func get_relic_move_speed_multiplier() -> float:
	return _relic_move_speed_multiplier


## Applies hero RPG level bonuses. Growing max health adds the same delta to
## current health (preserves damage taken, never a free full heal); negative
## or non-finite values are sanitized to 0.
func set_hero_level_bonuses(max_health_bonus: float, attack_damage_bonus: float, armor_bonus: float) -> void:
	var safe_hp: float = maxf(max_health_bonus, 0.0) if is_finite(max_health_bonus) else 0.0
	var safe_damage: float = maxf(attack_damage_bonus, 0.0) if is_finite(attack_damage_bonus) else 0.0
	var safe_armor: float = maxf(armor_bonus, 0.0) if is_finite(armor_bonus) else 0.0
	_hero_level_max_health_bonus = safe_hp
	_hero_level_attack_damage_bonus = safe_damage
	_hero_armor_bonus = safe_armor
	if _state != null and is_alive():
		var target_max: float = maxf(_base_max_health() + _hero_level_max_health_bonus, 1.0)
		_state.apply_max_health_change(target_max, true)


func get_hero_level_bonuses() -> Dictionary:
	return {
		"max_health_bonus": _hero_level_max_health_bonus,
		"attack_damage_bonus": _hero_level_attack_damage_bonus,
		"armor_bonus": _hero_armor_bonus,
	}


func get_hero_armor_bonus() -> float:
	return _hero_armor_bonus


## Effective attack damage used by the world combat tick (resolved stats plus
## hero RPG level damage bonus).
func get_attack_damage() -> float:
	return _base_attack_damage + _hero_level_attack_damage_bonus


## Effective attack range used by the world combat tick.
func get_attack_range() -> float:
	return _base_attack_range


## Vision radius in metres (definition value; fallback 9.0 when unavailable
## or invalid). Used for fog-of-war reveal and auto-attack acquisition.
func get_vision_range() -> float:
	return _vision_range_cached


## Effective base training time (tech/age adjusted; may differ from the
## definition's raw train time). Queue entries keep their own stored duration.
func get_train_time_seconds() -> float:
	if _resolved_stats.has("train_time_seconds"):
		return float(_resolved_stats["train_time_seconds"])
	return definition.train_time_seconds if definition != null else 0.0


## Installs resolved stat overrides and rescales live health preserving the
## current health ratio (alive units never drop below 1 HP and are never killed).
## Gather/build multipliers are applied separately via
## [method set_economy_multipliers] so specializations still stack.
func apply_resolved_stats(stats: Dictionary) -> void:
	_resolved_stats = _sanitize_resolved_stats(stats)
	_refresh_cached_stats()
	if _state == null or not is_alive():
		return
	_state.rescale_max_health(_base_max_health() + _hero_level_max_health_bonus, true)

func _refresh_cached_stats() -> void:
	_is_worker_cached = definition != null and definition.is_worker()
	_is_naval_cached = definition != null and definition.is_naval()
	var attack_fallback: float = definition.attack_damage if definition != null else 0.0
	_base_attack_damage = float(_resolved_stats.get("attack_damage", attack_fallback))
	var range_fallback: float = definition.attack_range if definition != null else 0.0
	_base_attack_range = float(_resolved_stats.get("attack_range", range_fallback))
	var speed_fallback: float = definition.move_speed if definition != null else 0.0
	_base_move_speed = float(_resolved_stats.get("move_speed", speed_fallback))
	var vision: float = definition.vision_range if definition != null else 9.0
	_vision_range_cached = vision if is_finite(vision) and vision >= 0.0 else 9.0


func _base_max_health() -> float:
	if _resolved_stats.has("max_health"):
		return float(_resolved_stats["max_health"])
	return definition.max_health if definition != null else 1.0


func _sanitize_resolved_stats(stats: Dictionary) -> Dictionary:
	var sanitized: Dictionary = {}
	if stats.is_empty():
		return sanitized
	var health: Variant = stats.get("max_health")
	if _is_valid_stat_number(health, 0.0, false):
		sanitized["max_health"] = float(health)
	for key: String in ["attack_damage", "attack_range", "move_speed"]:
		var value: Variant = stats.get(key)
		if _is_valid_stat_number(value, 0.0, true):
			sanitized[key] = float(value)
	var train_time: Variant = stats.get("train_time_seconds")
	if _is_valid_stat_number(train_time, 0.0, false):
		sanitized["train_time_seconds"] = float(train_time)
	return sanitized


func _is_valid_stat_number(value: Variant, minimum: float, allow_equal: bool) -> bool:
	var value_type: int = typeof(value)
	if value_type != TYPE_FLOAT and value_type != TYPE_INT:
		return false
	var number: float = float(value)
	if not is_finite(number):
		return false
	return number >= minimum if allow_equal else number > minimum


func get_entity_kind() -> StringName:
	return &"unit"


func get_display_name() -> String:
	if _specialization != null and not _specialization.display_name.is_empty():
		return _specialization.display_name
	return definition.display_name if definition != null else "Unit"


# --- Worker specialization --------------------------------------------------

const TRADER_SPECIALIZATION_ID: StringName = &"worker.trader"

func get_specialization() -> StringName:
	return _specialization.specialization_id if _specialization != null else &""


## True for a living or dead unit whose specialization is Trader. Trader
## cargo may only be deposited at a Market or Bazaar (world-enforced).
func is_trader_worker() -> bool:
	return is_worker() and get_specialization() == TRADER_SPECIALIZATION_ID


func get_specialization_definition() -> WorkerSpecializationDefinition:
	return _specialization


## Applies [param def] once to an alive Worker. Returns false for soldiers,
## dead units, already-specialized Workers or a null definition.
func apply_specialization(def: WorkerSpecializationDefinition) -> bool:
	if def == null or not is_worker() or not is_alive() or _specialization != null:
		return false
	_specialization = def
	_ensure_visuals()
	_refresh_specialization_gear()
	return true


## Gather rate for [param resource_kind] including technology multipliers and
## the specialization trade-off: bonus kinds get the boost, every other kind
## takes the specialization's off-role drawback (generic Workers stay at 1.0).
func get_effective_gather_rate(resource_kind: StringName) -> float:
	if definition == null:
		return 0.0
	var rate: float = definition.gather_rate * _economy_gather_multiplier
	if _specialization != null:
		rate *= _specialization.get_gather_multiplier_for(resource_kind)
	return rate


## Speed ratio for pre-harvest work (slaughter/hunt/chop): effective gather
## rate (technology/age multipliers + specialization bonus or off-role
## drawback) relative to the definition's base gather rate. 1.0 for a generic
## worker without bonuses and clamped to >= 0.1 so progress never stalls.
func get_harvest_work_multiplier(resource_kind: StringName) -> float:
	if definition == null or definition.gather_rate <= 0.0:
		return 0.0
	return maxf(get_effective_gather_rate(resource_kind) / definition.gather_rate, 0.1)


## Switches the gather target of a worker that is already in the gather/deliver
## loop (e.g. a chopped tree turned into a log pile) without losing cargo,
## phase or harvest buffer. No-op for any other task.
func retarget_gather_node(node_entity_id: int) -> void:
	if node_entity_id <= 0:
		return
	if _task == TASK_GATHER or _task == TASK_DELIVER:
		_gather_node_id = node_entity_id


## Construction power including technology multipliers and the specialization
## build bonus or its off-role/explicit build drawback.
func get_effective_build_power() -> float:
	if definition == null:
		return 0.0
	var power: float = definition.build_power * _economy_build_multiplier
	if _specialization != null:
		power *= _specialization.get_build_multiplier()
	return power


## Phase-2 technology hook: default multipliers are 1.0 (neutral).
func set_economy_multipliers(gather_rate_multiplier: float, build_speed_multiplier: float) -> void:
	_economy_gather_multiplier = (
		gather_rate_multiplier
		if is_finite(gather_rate_multiplier) and gather_rate_multiplier >= 0.0
		else 1.0
	)
	_economy_build_multiplier = (
		build_speed_multiplier
		if is_finite(build_speed_multiplier) and build_speed_multiplier >= 0.0
		else 1.0
	)

func get_spacing_body_radius() -> float:
	if _spacing_body_radius < 0.0:
		_spacing_body_radius = UnitSpacingRules.body_radius(definition, has_meta(&"is_hero"))
	return _spacing_body_radius

func get_selection_radius() -> float:
	if definition == null:
		return UnitSelectionRadiusRules.HUMANOID_RADIUS
	return UnitSelectionRadiusRules.selection_radius_for(
		definition.model_key,
		definition.role,
		definition.is_naval(),
		has_meta(&"is_hero")
	)


func is_selectable() -> bool:
	return is_alive()


func set_selected(selected: bool) -> void:
	_selected = selected and is_alive()
	if _selection_indicator != null:
		_selection_indicator.visible = _selected


func is_selected() -> bool:
	return _selected


# --- Task API (written only by SkirmishWorld intents/ticks) -----------------

func get_worker_task() -> StringName:
	return _task


func get_task() -> StringName:
	return _task


func get_task_target_id() -> int:
	if _task == TASK_GATHER or _task == TASK_DELIVER:
		return _gather_node_id
	return _task_target_id


func get_gather_phase() -> StringName:
	return _gather_phase


func get_dropoff_id() -> int:
	return _dropoff_id


func is_moving() -> bool:
	return _is_moving


func get_move_target() -> Vector3:
	return _move_target


## Records the latest XZ position whose Y matched terrain height.
func mark_ground_anchor(x: float, z: float) -> void:
	_ground_anchor_x = x
	_ground_anchor_z = z


## Squared XZ distance from the last terrain-snapped position, or INF when the
## unit has not been snapped yet.
func ground_anchor_drift_sq(x: float, z: float) -> float:
	if not is_finite(_ground_anchor_x) or not is_finite(_ground_anchor_z):
		return INF
	var dx: float = x - _ground_anchor_x
	var dz: float = z - _ground_anchor_z
	return dx * dx + dz * dz


## Ground target for TASK_PLANT (Vector3.INF when no planting order is active).
func get_plant_target() -> Vector3:
	return _plant_target


## Intermediate waypoints (e.g. river fords) consumed before the final target.
func set_move_via(points: Array[Vector3]) -> void:
	_move_via.clear()
	for point: Vector3 in points:
		_move_via.append(point)


func has_move_via() -> bool:
	return not _move_via.is_empty()


func peek_move_via() -> Vector3:
	return _move_via[0] if not _move_via.is_empty() else _move_target


func pop_move_via() -> void:
	if not _move_via.is_empty():
		_move_via.remove_at(0)


func get_carried_kind() -> StringName:
	return _carried_kind


func get_carried_amount() -> int:
	return _carried_amount


# --- Sheep carrying (additive; world owns pickup/drop rules) ----------------

## Entity id of the live sheep this unit is carrying (0 = none).
func get_carried_sheep_id() -> int:
	return _carried_sheep_id


func is_carrying_sheep() -> bool:
	return _carried_sheep_id > 0


## Records or clears the carried sheep id. The world drops the linked sheep
## through [method ResourceNodeEntity.clear_carried_by] before clearing this.
func set_carried_sheep_id(sheep_entity_id: int) -> void:
	_carried_sheep_id = maxi(sheep_entity_id, 0)


func clear_carried_sheep() -> void:
	_carried_sheep_id = 0


func get_attack_cooldown() -> float:
	return _attack_cooldown


func is_attack_ready() -> bool:
	return _attack_cooldown <= 0.0


func order_move(destination: Vector3) -> void:
	reset_harvest_buffer()
	_task = TASK_MOVE
	_task_target_id = 0
	_gather_node_id = 0
	_gather_phase = &""
	_dropoff_id = 0
	_plant_target = Vector3.INF
	_move_via.clear()
	_move_target = destination
	_is_moving = true


func order_stop() -> void:
	reset_harvest_buffer()
	_task = TASK_IDLE
	_task_target_id = 0
	_gather_node_id = 0
	_gather_phase = &""
	_dropoff_id = 0
	_plant_target = Vector3.INF
	_move_via.clear()
	_is_moving = false


func order_gather(node_entity_id: int) -> void:
	reset_harvest_buffer()
	_task = TASK_GATHER
	_move_via.clear()
	_task_target_id = 0
	_gather_node_id = node_entity_id
	_gather_phase = PHASE_TO_NODE
	_dropoff_id = 0
	_plant_target = Vector3.INF
	_is_moving = true


func order_deliver(node_entity_id: int, dropoff_entity_id: int) -> void:
	reset_harvest_buffer()
	_task = TASK_DELIVER
	_move_via.clear()
	_gather_node_id = node_entity_id
	_gather_phase = PHASE_TO_DROPOFF
	_task_target_id = 0
	_dropoff_id = dropoff_entity_id
	_plant_target = Vector3.INF
	_is_moving = true


func order_build(building_entity_id: int) -> void:
	reset_harvest_buffer()
	_task = TASK_BUILD
	_move_via.clear()
	_task_target_id = building_entity_id
	_gather_node_id = 0
	_gather_phase = &""
	_dropoff_id = 0
	_plant_target = Vector3.INF
	_is_moving = true


## Walks this worker to a damaged own constructed building and repairs it.
func order_repair(building_entity_id: int) -> void:
	reset_harvest_buffer()
	_task = TASK_REPAIR
	_move_via.clear()
	_task_target_id = building_entity_id
	_gather_node_id = 0
	_gather_phase = &""
	_dropoff_id = 0
	_plant_target = Vector3.INF
	_is_moving = true


func order_demolish(building_entity_id: int) -> void:
	order_build(building_entity_id)
	_task = TASK_DEMOLISH


## Walks this Worker to [param destination] and plants a neutral sapling once
## it arrives (the world validates ground/cost and spawns it on completion).
func order_plant(destination: Vector3) -> void:
	reset_harvest_buffer()
	_task = TASK_PLANT
	_move_via.clear()
	_task_target_id = 0
	_gather_node_id = 0
	_gather_phase = &""
	_dropoff_id = 0
	_plant_target = destination
	_is_moving = true


func order_attack(target_entity_id: int) -> void:
	reset_harvest_buffer()
	_task = TASK_ATTACK
	_move_via.clear()
	_task_target_id = target_entity_id
	_gather_node_id = 0
	_gather_phase = &""
	_dropoff_id = 0
	_plant_target = Vector3.INF
	_is_moving = false


## Walks this worker to a live sheep to pick it up. Any carried sheep id is
## left untouched: the world drops an existing carried sheep before re-tasking.
func order_carry_sheep(sheep_entity_id: int) -> void:
	reset_harvest_buffer()
	_task = TASK_CARRY
	_move_via.clear()
	_task_target_id = maxi(sheep_entity_id, 0)
	_gather_node_id = 0
	_gather_phase = &""
	_dropoff_id = 0
	_plant_target = Vector3.INF
	_is_moving = _task_target_id > 0


func set_gather_phase(phase: StringName) -> void:
	_gather_phase = phase
	if phase == PHASE_TO_NODE:
		_task = TASK_GATHER
		_is_moving = true
	elif phase == PHASE_TO_DROPOFF:
		_task = TASK_DELIVER
		_is_moving = true
	elif phase == PHASE_HARVEST:
		_task = TASK_GATHER
		_is_moving = false


func set_dropoff_id(dropoff_entity_id: int) -> void:
	_dropoff_id = dropoff_entity_id


func set_carried(kind: StringName, amount: int) -> void:
	_carried_kind = kind if amount > 0 else &""
	_carried_amount = maxi(amount, 0)


func clear_carried() -> void:
	_carried_kind = &""
	_carried_amount = 0


func reset_harvest_buffer() -> void:
	_harvest_buffer = 0.0


## Accumulates fractional gathering so small physics ticks still harvest whole
## resource units deterministically. Returns the whole units available now.
func accumulate_harvest(rate: float, delta: float) -> int:
	if rate <= 0.0 or delta <= 0.0:
		return 0
	_harvest_buffer += rate * delta
	var whole: int = int(floorf(_harvest_buffer + 0.000001))
	if whole > 0:
		_harvest_buffer = maxf(_harvest_buffer - float(whole), 0.0)
	return whole


func tick_attack_cooldown(delta: float) -> void:
	if delta > 0.0 and _attack_cooldown > 0.0:
		_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)


func start_attack_cooldown() -> void:
	if definition != null:
		_attack_cooldown = definition.attack_interval


# --- Movement ---------------------------------------------------------------

## Installs a wall/building blocker. [param check] receives a candidate
## (x, z) and returns true when that position is blocked.
func set_movement_blocker(check: Callable) -> void:
	_movement_blocker = check
	_movement_blocker_nav = null
	_step_blocked = false
	_movement_blocked = false

func set_navigation_blocker(navigation: SkirmishWorldNavigation, radius: float, domain: StringName) -> void:
	_movement_blocker_nav = navigation
	_movement_blocker_radius = radius
	_movement_blocker_domain = domain
	_movement_blocker = Callable()
	_step_blocked = false
	_movement_blocked = false

func _is_blocked_at(x: float, z: float) -> bool:
	if _movement_blocker_nav != null:
		return _movement_blocker_nav.is_position_blocked_for_unit(
			x, z, _movement_blocker_radius, _movement_blocker_domain
		)
	return _movement_blocker.is_valid() and bool(_movement_blocker.call(x, z))


## True when the unit's last movement step could not follow its full desired
## direction (including cases where it slid along a wall).
func is_movement_blocked() -> bool:
	return _movement_blocked


## True when the last [method advance_towards] call's full step was blocked.
func was_step_blocked() -> bool:
	return _step_blocked


## Steps the unit toward [param target] on the XZ plane, stopping at
## [param stop_distance]. Returns true when within stopping distance.
func advance_towards(target: Vector3, stop_distance: float, delta: float) -> bool:
	var pos: Vector3 = global_position
	var current_x: float = pos.x
	var current_z: float = pos.z
	var offset_x: float = target.x - current_x
	var offset_z: float = target.z - current_z
	var distance: float = sqrt(offset_x * offset_x + offset_z * offset_z)
	_step_blocked = false
	if distance <= stop_distance or delta <= 0.0 or definition == null:
		_is_moving = false
		_movement_blocked = false
		return true
	var step: float = minf(get_move_speed() * delta, distance - stop_distance)
	var dir_x: float = offset_x / distance
	var dir_z: float = offset_z / distance
	if _movement_blocker_nav == null and not _movement_blocker.is_valid():
		global_position = Vector3(
			current_x + dir_x * step, pos.y, current_z + dir_z * step
		)
		rotation.y = atan2(dir_x, dir_z)
		_is_moving = true
		_movement_blocked = false
		return distance - step <= stop_distance + 0.0001
	var desired_x: float = dir_x * step
	var desired_z: float = dir_z * step
	var moved_x: float = 0.0
	var moved_z: float = 0.0
	if not _is_blocked_at(current_x + desired_x, current_z + desired_z):
		moved_x = desired_x
		moved_z = desired_z
	else:
		_step_blocked = true
		_movement_blocked = true
		# Axis-separated sliding: try X-only, then Z-only from the moved X.
		if desired_x != 0.0 and not _is_blocked_at(current_x + desired_x, current_z):
			moved_x = desired_x
		if desired_z != 0.0 and not _is_blocked_at(current_x + moved_x, current_z + desired_z):
			moved_z = desired_z
	if moved_x == 0.0 and moved_z == 0.0:
		_is_moving = false
		return false
	var new_x: float = current_x + moved_x
	var new_z: float = current_z + moved_z
	global_position = Vector3(new_x, pos.y, new_z)
	rotation.y = atan2(moved_x, moved_z)
	_is_moving = true
	var remaining_x: float = target.x - new_x
	var remaining_z: float = target.z - new_z
	return remaining_x * remaining_x + remaining_z * remaining_z <= (stop_distance + 0.0001) * (stop_distance + 0.0001)


# --- Visuals ----------------------------------------------------------------

func get_visual_root() -> Node3D:
	return _visual_root


func _ensure_visuals() -> void:
	if _visual_root != null or definition == null:
		return
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)
	var model: Node3D = PlaceholderModelFactory.build_model(definition.model_key)
	if model != null:
		_visual_root.add_child(model)
		UnitModelBatch.merge_unit_model(model, String(definition.model_key))
	else:
		# Missing model keys (e.g. a not-yet-registered unit.worker) fall back to
		# a readable team-colored capsule instead of breaking gameplay.
		_visual_root.add_child(_build_fallback_visual())
	_selection_indicator = SkirmishSelectionIndicator.create(
		get_selection_radius() + 0.12, 0.06, _is_friendly_owner(), owner_player_id
	)
	add_child(_selection_indicator)
	if _selected:
		_selection_indicator.visible = true
	# Presentation-only: team-colored accents, ground disc + non-color cues.
	refresh_accessibility_visuals()
	if _specialization != null:
		_refresh_specialization_gear()


func _build_fallback_visual() -> MeshInstance3D:
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.32
	capsule.height = 1.3
	var material := StandardMaterial3D.new()
	var fallback_color: Color = TEAM_FALLBACK_COLORS.get(owner_player_id, Color("#8a8a8a")) as Color
	material.albedo_color = fallback_color
	var instance := MeshInstance3D.new()
	instance.name = "FallbackVisual"
	instance.mesh = capsule
	instance.material_override = material
	instance.position = Vector3(0.0, 0.65, 0.0)
	return instance


# --- Specialization gear (cosmetic primitive accessory) ---------------------

func _refresh_specialization_gear() -> void:
	if _visual_root == null:
		return
	var existing: Node = _visual_root.get_node_or_null("SpecializationGear")
	if existing != null:
		_visual_root.remove_child(existing)
		existing.queue_free()
	_specialization_gear = null
	if _specialization == null:
		return
	_specialization_gear = Node3D.new()
	_specialization_gear.name = "SpecializationGear"
	# Gear offsets/meshes are authored in legacy unit-local units; follow the
	# factory root scale so hats, helmets, mallets and markers sit on the model.
	var gear_scale: float = (
		ModelScalePolicy.get_character_scale(definition.model_key)
		if definition != null else 1.0
	)
	_specialization_gear.scale = Vector3.ONE * gear_scale
	_visual_root.add_child(_specialization_gear)
	match _specialization.specialization_id:
		&"worker.farmer":
			_build_farmer_gear()
		&"worker.miner":
			_build_miner_gear()
		&"worker.builder":
			_build_builder_gear()
		_:
			_add_gear_box("GearMarker", Vector3(0.16, 0.1, 0.1), Vector3(0.0, 2.02, 0.0), Color("#e0c060"))


func _build_farmer_gear() -> void:
	# Wide-brimmed straw hat.
	var brim := CylinderMesh.new()
	brim.top_radius = 0.17
	brim.bottom_radius = 0.46
	brim.height = 0.07
	brim.radial_segments = 10
	_add_gear_mesh("StrawHatBrim", brim, Vector3(0.0, 1.97, 0.0), Color("#d9b24c"))
	var crown := CylinderMesh.new()
	crown.top_radius = 0.15
	crown.bottom_radius = 0.2
	crown.height = 0.17
	crown.radial_segments = 10
	_add_gear_mesh("StrawHatCrown", crown, Vector3(0.0, 2.08, 0.0), Color("#e8c65a"))


func _build_miner_gear() -> void:
	# Dark hard helmet with a small glowing yellow lamp at the front.
	var helmet := SphereMesh.new()
	helmet.radius = 0.25
	helmet.height = 0.36
	helmet.radial_segments = 10
	helmet.rings = 5
	_add_gear_mesh("MinerHelmet", helmet, Vector3(0.0, 1.95, 0.0), Color("#34373d"))
	var lamp := SphereMesh.new()
	lamp.radius = 0.075
	lamp.height = 0.15
	lamp.radial_segments = 8
	lamp.rings = 4
	_add_gear_mesh("MinerLamp", lamp, Vector3(0.0, 1.9, 0.23), Color("#ffd84a"), 2.0)


func _build_builder_gear() -> void:
	# Upright wooden mallet on the left side and a plank across the back.
	_add_gear_box("MalletHandle", Vector3(0.07, 0.62, 0.07), Vector3(-0.52, 1.12, 0.08), Color("#8a5a2b"))
	_add_gear_box("MalletHead", Vector3(0.16, 0.17, 0.36), Vector3(-0.52, 1.44, 0.08), Color("#a06a35"))
	_add_gear_box("Plank", Vector3(0.62, 0.14, 0.07), Vector3(0.0, 1.3, -0.36), Color("#c79a5b"))


func _add_gear_box(node_name: String, size: Vector3, position: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	_add_gear_mesh(node_name, box, position, color)


func _add_gear_mesh(
	node_name: String, mesh: Mesh, position: Vector3, color: Color, emission_energy: float = 0.0
) -> void:
	if _specialization_gear == null:
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if emission_energy > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission_energy
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	_specialization_gear.add_child(instance)
