class_name ResourceNodeEntity
extends Node3D
## Harvestable skirmish resource node (wood stack, tree, stone, gold, berry,
## sheep, deer, boar or fish). Remaining amount is mutated only through
## [method take] by SkirmishWorld worker ticks; visuals never affect rules.
## Livestock (sheep): ownership/carry rules live in [LivestockRules], the
## deterministic graze/walk/alert/flee cycle in [SheepBehavior]; the world
## writes state fields, the entity stores them and drives its visuals/signals.

signal owner_changed(node: ResourceNodeEntity, previous_owner: int, new_owner: int)
signal visual_rebuilt(node: ResourceNodeEntity)

const DEFAULT_SELECTION_RADIUS: float = 1.4
const STAGE_INTACT: StringName = HarvestState.STAGE_INTACT
const STAGE_ALIVE: StringName = HarvestState.STAGE_ALIVE
const STAGE_STANDING: StringName = HarvestState.STAGE_STANDING
const STAGE_SAPLING: StringName = HarvestState.STAGE_SAPLING
const STAGE_CARCASS: StringName = HarvestState.STAGE_CARCASS
const STAGE_REGROWING: StringName = HarvestState.STAGE_REGROWING
const STAGE_FELLED: StringName = HarvestState.STAGE_FELLED

const KIND_DISPLAY_NAMES: Dictionary = {
	&"wood": "Wood Stack",
	&"logs": "Log Pile",
	&"tree": "Tree",
	&"stone": "Stone",
	&"gold": "Gold",
	&"iron": "Iron Vein",
	&"berry": "Berry Bush",
	&"sheep": "Sheep",
	&"deer": "Deer",
	&"boar": "Wild Boar",
	&"fish": "Fish Shoal",
}
const TREE_DISPLAY_NAMES: Dictionary = {
	&"pine": "Pine Tree",
	&"oak": "Oak Tree",
	&"birch": "Birch Tree",
	&"maple": "Maple Tree",
}
const SELECTION_RADII: Dictionary = {
	&"wood": 0.6,
	&"logs": 1.4,
	&"iron": 1.4,
	&"tree": 0.6,
	&"sapling": 0.5,
	&"stone": 1.4,
	&"gold": 1.4,
	&"berry": 1.2,
	&"sheep": 0.8,
	&"deer": 1.0,
	&"boar": 1.1,
	&"fish": 1.3,
}
## Matches the smaller AoE2-style 1x1 tile tree visuals (~0.55-0.7 m pick).
const TREE_SELECTION_RADII: Dictionary = {
	&"pine": 0.6,
	&"oak": 0.6,
	&"birch": 0.6,
	&"maple": 0.6,
}
const SHEEP_WANDER_RADIUS: float = SheepBehavior.WANDER_RADIUS
const SHEEP_WANDER_SPEED: float = SheepBehavior.WALK_SPEED
## Legacy public aliases read by existing tests/docs; authoritative tuning
## lives in [DeerBehavior] and [BoarBehavior].
const DEER_FLEE_TRIGGER_RANGE: float = DeerBehavior.ALERT_RADIUS
const DEER_FLEE_STOP_RANGE: float = DeerBehavior.FLEE_STOP_RANGE
const DEER_FLEE_SPEED: float = DeerBehavior.FLEE_SPEED
const DEER_LEASH_RADIUS: float = DeerBehavior.LEASH_RADIUS
const BOAR_ATTACK_INTERVAL: float = BoarBehavior.ATTACK_INTERVAL
const BOAR_ATTACK_RANGE: float = BoarBehavior.ATTACK_RANGE
const BOAR_DAMAGE: float = BoarBehavior.ATTACK_DAMAGE
const TREE_SPECIES: Array[StringName] = [&"pine", &"oak", &"birch", &"maple"]

var entity_id: int = 0
var owner_player_id: int = 0
var resource_kind: StringName = &"wood"
var variant: StringName = &""

var _max_amount: int = 0
var _remaining: int = 0
var _selected: bool = false
var _visual_root: Node3D = null
var _selection_indicator: MeshInstance3D = null
## Last colorblind palette mode applied to owner tint / selection ring cues.
var _last_cue_mode: int = -1
var _home_position: Vector3 = Vector3.ZERO
var _home_ready: bool = false
var _sheep_behavior: SheepBehavior = null
var _deer_behavior: DeerBehavior = null
var _boar_behavior: BoarBehavior = null
var _stage: StringName = STAGE_INTACT
var _health: float = 0.0
var _max_health: float = 0.0
var _hit_progress: float = 0.0
var _hits_done: int = 0
var _hits_total: int = 0
var _regrow_timer: float = 0.0
var _grow_total: float = 0.0
var _grow_remaining: float = 0.0
var _kill_event_pending: bool = false
var _regrow_event_pending: bool = false
var _carried_by: Node3D = null
var _carrier_entity_id: int = 0
var _moving_this_tick: bool = false
var _visual_carried: bool = false
var _owner_tint_active: bool = false
var _owner_color: Color = TeamColors.NEUTRAL_COLOR
var _owner_color_is_team: bool = true
var _livestock_move_target: Vector3 = Vector3.ZERO
var _livestock_has_move_target: bool = false


## Configures the node before it enters the tree. Call once per instance.
## [param p_variant] selects the tree species (pine/oak/birch/maple); empty
## falls back to pine for trees and is ignored for other kinds.
func setup(
	p_entity_id: int,
	p_kind: StringName,
	p_amount: int,
	p_variant: StringName = &""
) -> void:
	entity_id = p_entity_id
	owner_player_id = 0
	resource_kind = p_kind
	variant = p_variant
	if resource_kind == &"tree" and variant == &"":
		variant = &"pine"
	if resource_kind == &"sapling" and not TreePlantingRules.is_valid_species(variant):
		variant = &"pine"
	_max_amount = maxi(p_amount, 0)
	if resource_kind == &"sapling":
		_max_amount = 0
	_remaining = _max_amount
	_stage = HarvestState.get_initial_stage(resource_kind)
	_hit_progress = 0.0
	_hits_done = 0
	_hits_total = 0
	_regrow_timer = 0.0
	_grow_total = TreePlantingRules.GROW_SECONDS if resource_kind == &"sapling" else 0.0
	_grow_remaining = _grow_total
	_kill_event_pending = false
	_regrow_event_pending = false
	_carried_by = null
	_carrier_entity_id = 0
	_home_ready = false
	_livestock_has_move_target = false
	_livestock_move_target = Vector3.ZERO
	_moving_this_tick = false
	_visual_carried = false
	_owner_tint_active = false
	_owner_color_is_team = true
	if _stage == STAGE_ALIVE:
		_max_health = HarvestState.get_animal_max_health(resource_kind)
		_health = _max_health
		var strike_damage: float = HarvestState.get_animal_strike_damage(resource_kind)
		_hits_total = int(ceilf(_max_health / strike_damage)) if strike_damage > 0.0 else 0
	elif _stage == STAGE_STANDING:
		_hits_total = HarvestState.get_tree_chop_hits(variant)
	name = "ResourceNode_%d" % entity_id
	_sheep_behavior = SheepBehavior.new(entity_id) if resource_kind == &"sheep" else null
	_deer_behavior = DeerBehavior.new(entity_id) if resource_kind == &"deer" else null
	_boar_behavior = BoarBehavior.new(entity_id) if resource_kind == &"boar" else null
	ResourceNodeVisualSync.ensure_visuals(self)


## Optional convenience setup used by callers that already know the spawn
## position. The world also calls [method set_home_position] after positioning.
func setup_with_home(
	p_entity_id: int,
	p_kind: StringName,
	p_amount: int,
	home_position: Vector3,
	p_variant: StringName = &""
) -> void:
	setup(p_entity_id, p_kind, p_amount, p_variant)
	set_home_position(home_position)


func set_home_position(home_position: Vector3) -> void:
	var initial: bool = not _home_ready
	_home_position = home_position
	_home_ready = true
	if _sheep_behavior != null:
		_sheep_behavior.reset_home(home_position, initial)
	if _deer_behavior != null:
		_deer_behavior.reset_home(home_position, initial)
	if _boar_behavior != null:
		_boar_behavior.reset_home(home_position, initial)


func get_home_position() -> Vector3:
	_ensure_home_ready()
	return _home_position


func _ensure_home_ready() -> void:
	if _home_ready:
		return
	_home_position = position
	_home_ready = true
	if _sheep_behavior != null:
		_sheep_behavior.reset_home(_home_position, true)
	if _deer_behavior != null:
		_deer_behavior.reset_home(_home_position, true)
	if _boar_behavior != null:
		_boar_behavior.reset_home(_home_position, true)


func _ready() -> void:
	_ensure_home_ready()
	set_process(false)
	ResourceNodeVisualSync.ensure_visuals(self)


func get_remaining() -> int:
	return _remaining


func get_max_amount() -> int:
	return _max_amount


## Removes up to [param amount] from the node and returns how much was taken.
## Only directly harvestable nodes (intact stacks/minerals/fish/ripe berries and
## dead carcasses) give resources; live animals, standing trees and regrowing
## bushes yield nothing until their stage transition happens.
func take(amount: int) -> int:
	if amount <= 0 or _remaining <= 0 or not _can_take():
		return 0
	var taken: int = mini(amount, _remaining)
	_remaining -= taken
	if _remaining <= 0 and _selected:
		set_selected(false)
	return taken


func _can_take() -> bool:
	return _stage == STAGE_INTACT or _stage == STAGE_CARCASS


func get_stage() -> StringName:
	return _stage


func is_animal_kind() -> bool:
	return HarvestState.is_animal_kind(resource_kind)


## True while the animal is still alive and must be slaughtered/hunted first.
func is_live_animal() -> bool:
	return _stage == STAGE_ALIVE and HarvestState.is_animal_kind(resource_kind)


func is_carcass() -> bool:
	return _stage == STAGE_CARCASS


## Living game animals are valid combat targets for any player's units.
func is_attackable_game() -> bool:
	return is_live_animal() and _remaining > 0


## True while a worker must perform pre-harvest work (chop/slaughter/hunt)
## instead of directly collecting resources.
func requires_harvest_work() -> bool:
	if _stage == STAGE_ALIVE and HarvestState.is_animal_kind(resource_kind):
		return true
	return _stage == STAGE_STANDING and resource_kind == &"tree"


## True after the final chop hit landed and before the world spawns the log pile.
func awaiting_felling() -> bool:
	return resource_kind == &"tree" and _stage == STAGE_FELLED


## True for a ripe berry bush; depletion starts the regrow timer instead of
## removing the entity.
func can_regrow() -> bool:
	return resource_kind == &"berry" and _stage == STAGE_INTACT


## Potential yield still stored in the node (wood/meat/food amount).
func get_yield_amount() -> int:
	return _remaining


## Pre-harvest / regrow progress in 0..1 for selection UI (0 when not applicable).
func get_harvest_progress() -> float:
	if _stage == STAGE_ALIVE and _max_health > 0.0:
		return clampf(1.0 - _health / _max_health, 0.0, 1.0)
	if _stage == STAGE_STANDING and _hits_total > 0:
		return clampf(float(_hits_done) / float(_hits_total), 0.0, 1.0)
	if _stage == STAGE_FELLED:
		return 1.0
	if _stage == STAGE_REGROWING:
		var total: float = HarvestState.get_regrow_seconds(resource_kind)
		if total > 0.0:
			return clampf(1.0 - _regrow_timer / total, 0.0, 1.0)
	return 0.0


## Completed / total worker or combat hits for the current pre-harvest stage.
func get_stage_hits() -> Vector2i:
	return Vector2i(_hits_done, _hits_total)


## Advances worker-driven pre-harvest work (slaughter/hunt/chop). Returns
## `{strikes: int, killed: bool, felled: bool}`; `killed`/`felled` are true only
## on the call that performed the transition. Safe with parallel workers.
func apply_harvest_work(work_seconds: float) -> Dictionary:
	var result: Dictionary = {"strikes": 0, "killed": false, "felled": false}
	if work_seconds <= 0.0 or not is_finite(work_seconds) or not is_alive():
		return result
	if _stage == STAGE_ALIVE and HarvestState.is_animal_kind(resource_kind):
		var interval: float = HarvestState.get_animal_strike_interval(resource_kind)
		var damage: float = HarvestState.get_animal_strike_damage(resource_kind)
		if interval <= 0.0 or damage <= 0.0:
			return result
		_hit_progress += work_seconds
		while _hit_progress >= interval and _stage == STAGE_ALIVE:
			_hit_progress -= interval
			result["strikes"] = int(result["strikes"]) + 1
			_hits_done = mini(_hits_done + 1, _hits_total)
			_health = maxf(_health - damage, 0.0)
			if _health <= 0.0:
				_hits_done = _hits_total
				_enter_carcass()
				result["killed"] = true
			else:
				_note_damage_without_source()
		if _stage != STAGE_ALIVE:
			_hit_progress = 0.0
		return result
	if _stage == STAGE_STANDING and resource_kind == &"tree":
		var chop_interval: float = HarvestState.TREE_CHOP_STRIKE_INTERVAL
		if chop_interval <= 0.0 or _hits_total <= 0:
			return result
		_hit_progress += work_seconds
		while _hit_progress >= chop_interval and _stage == STAGE_STANDING:
			_hit_progress -= chop_interval
			result["strikes"] = int(result["strikes"]) + 1
			_hits_done = mini(_hits_done + 1, _hits_total)
			if _hits_done >= _hits_total:
				_stage = STAGE_FELLED
				_hit_progress = 0.0
				result["felled"] = true
				break
		return result
	return result


## Combat damage against a living animal. Returns true when this hit kills it
## (alive -> carcass). Ignored for carcasses, trees, plants and nodes.
func apply_damage(amount: float) -> bool:
	if amount <= 0.0 or not is_finite(amount) or _stage != STAGE_ALIVE:
		return false
	if not HarvestState.is_animal_kind(resource_kind) or _remaining <= 0:
		return false
	_health = maxf(_health - amount, 0.0)
	_hit_progress = 0.0
	if _health > 0.0:
		_note_damage_without_source()
		return false
	_hits_done = _hits_total
	_enter_carcass()
	return true


## Immediate reaction for direct damage/harvest calls that did not report a
## source position; the world's note_threat() call afterwards refines it.
func _note_damage_without_source() -> void:
	if resource_kind == &"sheep":
		if _sheep_behavior != null and _stage == STAGE_ALIVE:
			_sheep_behavior.startle()
	elif resource_kind == &"deer" and _deer_behavior != null:
		_deer_behavior.startle_unknown()
	elif resource_kind == &"boar" and _boar_behavior != null:
		_boar_behavior.enrage_unknown()


func _enter_carcass() -> void:
	_stage = STAGE_CARCASS
	_health = 0.0
	_hit_progress = 0.0
	_livestock_has_move_target = false
	if _sheep_behavior != null:
		_sheep_behavior.stop()
	if _deer_behavior != null:
		_deer_behavior.stop()
	if _boar_behavior != null:
		_boar_behavior.stop()
	_moving_this_tick = false
	_kill_event_pending = true
	if _carried_by != null or _carrier_entity_id != 0:
		clear_carried_by()
	_refresh_visual()


## One-shot death event flag consumed by the world when it reports the kill.
func consume_kill_event() -> bool:
	var pending: bool = _kill_event_pending
	_kill_event_pending = false
	return pending


## Depleted berry bush: keeps the entity, starts regrowing. Returns false for
## every other kind/stage (those deplete and are removed).
func begin_regrow() -> bool:
	if not can_regrow() or _remaining > 0:
		return false
	_stage = STAGE_REGROWING
	_regrow_timer = HarvestState.get_regrow_seconds(resource_kind)
	_hit_progress = 0.0
	_refresh_visual()
	return true


func consume_regrow_event() -> bool:
	var pending: bool = _regrow_event_pending
	_regrow_event_pending = false
	return pending


func get_resource_kind() -> StringName:
	return resource_kind


## Resource kind actually carried/deposited when gathering from this node:
## choppable trees and felled log piles yield wood, every other node yields
## its own kind.
func get_gathered_kind() -> StringName:
	return HarvestState.get_gathered_kind(resource_kind)


func get_variant() -> StringName:
	return variant


## Presentation model key matching PlaceholderModelFactory keys.
func get_model_key() -> StringName:
	var species: StringName = variant
	if resource_kind == &"tree" and not TREE_SPECIES.has(species):
		species = &"pine"
	return HarvestState.get_model_key(resource_kind, species, _stage)


func is_fellable() -> bool:
	return resource_kind == &"tree"


func is_domestic() -> bool:
	return resource_kind == &"sheep"


# --- Livestock ownership, carrying and behavior state (additive) ------------

## Nation/player that owns this sheep (0 = neutral/wild).
func get_owner_player_id() -> int:
	return owner_player_id


## Transfers livestock ownership. Emits [signal owner_changed] on change and
## re-tints the owner-colored accents (player 0 restores the default blue).
func set_owner_player_id(player_id: int) -> void:
	var normalized: int = maxi(player_id, 0)
	var previous: int = owner_player_id
	if previous == normalized:
		return
	owner_player_id = normalized
	_owner_tint_active = normalized > 0
	if _owner_tint_active:
		_owner_color = TeamColors.get_team_color(normalized)
		_owner_color_is_team = true
		ResourceNodeVisualSync.apply_owner_tint(self)
	elif _visual_root != null:
		_refresh_visual()
	owner_changed.emit(self, previous, normalized)


## Tints the owner-colored accents (team_blue / team_blue_light collar ribbons,
## tags and base marker) with an explicit color via [TeamColorApplier].
func set_owner_color(color: Color) -> void:
	_owner_color = color
	_owner_color_is_team = false
	_owner_tint_active = true
	if _visual_root == null:
		ResourceNodeVisualSync.ensure_visuals(self)
	else:
		ResourceNodeVisualSync.apply_owner_tint(self)


## Restores the default neutral team-blue palette materials and drops the
## owner base marker (no-op when no tint was applied).
func clear_owner_color() -> void:
	if not _owner_tint_active:
		return
	_owner_tint_active = false
	_refresh_visual()


## Marks this live sheep as carried by [param carrier]. The world keeps the
## node transform in sync with the carrier; the entity offsets its visual root
## onto the carrier's shoulders and hides selection/wander.
func set_carried_by(carrier: Node3D) -> void:
	if carrier == null or not is_instance_valid(carrier):
		return
	if resource_kind != &"sheep" or not is_live_animal():
		return
	_carried_by = carrier
	_carrier_entity_id = _read_entity_id(carrier)
	_livestock_has_move_target = false
	if _sheep_behavior != null:
		_sheep_behavior.cancel_walk()
	if _visual_root == null:
		ResourceNodeVisualSync.ensure_visuals(self)
	set_selected(false)
	ResourceNodeVisualSync.sync_carried(self)


## Releases the carrier link (sheep set down, dropped or turned into a carcass).
func clear_carried_by() -> void:
	_carried_by = null
	_carrier_entity_id = 0
	ResourceNodeVisualSync.sync_carried(self)


## Clears a carrier reference whose node was freed without clear_carried_by and
## re-homes the sheep where it was last carried so it never treks back to an
## old pickup spot.
func _prune_stale_carrier() -> void:
	if _carried_by != null and not is_instance_valid(_carried_by):
		clear_carried_by()
		set_home_position(position)
	elif _carried_by == null and _visual_carried:
		set_home_position(position)
		ResourceNodeVisualSync.sync_carried(self)


func is_carried() -> bool:
	if _carried_by != null and not is_instance_valid(_carried_by):
		_carried_by = null
		_carrier_entity_id = 0
	return _carried_by != null


func get_carrier() -> Node3D:
	return _carried_by if is_carried() else null


func get_carrier_entity_id() -> int:
	return _carrier_entity_id if is_carried() else 0

## True when the sheep changed position on the last behavior tick (or the world
## marked a carried sheep's carrier moving).
func was_moving_this_tick() -> bool:
	return _moving_this_tick


## World hook for carried sheep: mirrors the carrier's movement into the gait.
func set_moving_this_tick(moving: bool) -> void:
	_moving_this_tick = moving


## World hook: hit/attack origin and (optional) attacker entity id. Sheep
## panic away from it; deer bolt immediately; boar enrages and targets the
## attacker.
func note_threat(source_position: Vector3, source_id: int = 0) -> void:
	if not is_live_animal():
		return
	if _sheep_behavior != null:
		_sheep_behavior.set_threat(source_position)
	elif _deer_behavior != null:
		_deer_behavior.alert_threat(source_position, source_id)
	elif _boar_behavior != null:
		_boar_behavior.enrage(source_position, source_id)


## Idempotent proximity/herd startle for deer (no-op for sheep/boar).
func sense_threat(source_position: Vector3, source_id: int = 0) -> void:
	if _deer_behavior != null and is_live_animal() and _stage == STAGE_ALIVE:
		_deer_behavior.sense_threat(source_position, source_id)


## Gait speed relative to normal walk speed (0 idle, 1 walk, >1 flee/charge).
func get_behavior_speed_ratio() -> float:
	if _sheep_behavior != null:
		return _sheep_behavior.get_speed_ratio()
	if _deer_behavior != null:
		return _deer_behavior.get_speed_ratio()
	if _boar_behavior != null:
		return _boar_behavior.get_speed_ratio()
	return 0.0


## Authoritative behavior speed in m/s for the current tick (0 when resting).
func get_behavior_speed() -> float:
	if _deer_behavior != null:
		return _deer_behavior.get_speed()
	if _boar_behavior != null:
		return _boar_behavior.get_speed()
	if _sheep_behavior != null and _sheep_behavior.get_speed_ratio() > 0.0:
		return _sheep_behavior.get_speed_ratio() * SheepBehavior.WALK_SPEED
	return 0.0


## True while a struck sheep is alert or bolting; ownership ticks should leave
## such a sheep with its current owner so combat cannot flip it mid-fight.
func is_sheep_distressed() -> bool:
	if resource_kind != &"sheep" or _sheep_behavior == null or not is_live_animal():
		return false
	return _sheep_behavior.is_distressed()


## Threat position recorded from the last hit/startle (Vector3.ZERO when none).
func get_behavior_threat_position() -> Vector3:
	if _deer_behavior != null and _deer_behavior.has_threat():
		return _deer_behavior.get_threat_position()
	if _boar_behavior != null and _boar_behavior.has_threat():
		return _boar_behavior.get_threat_position()
	return Vector3.ZERO


## True while a deer is alerted/fleeing or a boar is enraged (harmless for
## sheep/other nodes).
func is_wild_distressed() -> bool:
	if not is_live_animal():
		return false
	if _deer_behavior != null:
		return _deer_behavior.has_threat() or _deer_behavior.is_fleeing()
	if _boar_behavior != null:
		return _boar_behavior.is_enraged()
	return false


## Attacker entity id a boar is chasing (0 when calm or unknown).
func get_behavior_target_id() -> int:
	if _boar_behavior != null:
		return _boar_behavior.get_target_id()
	if _deer_behavior != null:
		return _deer_behavior.get_threat_source_id()
	return 0

## True while the boar is enraged and chasing/attacking.
func is_boar_enraged() -> bool:
	return _boar_behavior != null and _boar_behavior.is_enraged()

## Monotonic count of boar gore attacks landed; drives the animation lunge.
func get_attack_pulse_count() -> int:
	return _boar_behavior.get_attack_pulse_count() if _boar_behavior != null else 0


## Presentation mode: sheep `graze/walk/alert/flee/carried`; deer
## `graze/walk/alert/flee`; boar `graze/walk/charge/attack/return`;
## `carcass` when dead, `idle` for non-animal nodes.
func get_behavior_mode() -> StringName:
	if _stage == STAGE_CARCASS:
		return &"carcass"
	if resource_kind == &"sheep":
		if _stage != STAGE_ALIVE:
			return &"idle"
		if is_carried():
			return &"carried"
		if _livestock_has_move_target:
			return &"walk" if _moving_this_tick else &"graze"
		if _sheep_behavior != null:
			return _sheep_behavior.get_mode()
		return &"walk" if _moving_this_tick else &"graze"
	if _stage != STAGE_ALIVE:
		return &"idle"
	if _deer_behavior != null:
		return _deer_behavior.get_mode()
	if _boar_behavior != null:
		return _boar_behavior.get_mode()
	return &"idle"


# --- Player-ordered livestock drive (server authoritative) ------------------

func set_livestock_move_target(target: Vector3) -> bool:
	if resource_kind != &"sheep" or not is_live_animal() or is_carried():
		return false
	if not is_finite(target.x) or not is_finite(target.z):
		return false
	_livestock_move_target = target
	_livestock_has_move_target = true
	if _sheep_behavior != null:
		_sheep_behavior.cancel_walk()
	_moving_this_tick = false
	return true


func clear_livestock_move_target() -> void:
	_livestock_has_move_target = false
	_moving_this_tick = false


func has_livestock_move_target() -> bool:
	return _livestock_has_move_target and is_live_animal() and not is_carried()


func get_livestock_move_target() -> Vector3:
	return _livestock_move_target


func advance_livestock_move(
	delta: float, speed: float, walkable: Callable, ground: Callable = Callable()
) -> bool:
	_moving_this_tick = false
	if not has_livestock_move_target():
		return false
	var step: Dictionary = LivestockRules.advance_drive(
		position, rotation.y, _livestock_move_target, speed, delta, walkable, ground
	)
	if bool(step.get("moved", false)):
		position = step["position"] as Vector3
		rotation.y = float(step["yaw"])
		_moving_this_tick = true
	return bool(step.get("arrived", false))


func is_wild() -> bool:
	return resource_kind == &"deer" or resource_kind == &"boar"


func is_naval_kind() -> bool:
	return resource_kind == &"fish"


func get_entity_kind() -> StringName:
	return &"resource_node"


func get_display_name() -> String:
	if resource_kind == &"tree":
		var tree_name: Variant = TREE_DISPLAY_NAMES.get(variant)
		if tree_name != null and _stage != STAGE_CARCASS:
			return String(tree_name)
	return HarvestState.get_display_name(resource_kind, variant, _stage)


## Health bar value: living animals show their remaining hit points, every
## other node (including carcasses, trees and regrowing bushes) shows the
## remaining / maximum yield amount.
func get_health() -> float:
	if _stage == STAGE_ALIVE:
		return _health
	return float(_remaining)


func get_max_health() -> float:
	if _stage == STAGE_ALIVE:
		return _max_health
	return float(_max_amount)


func is_alive() -> bool:
	if _stage == STAGE_REGROWING or _stage == STAGE_FELLED:
		return false
	if _stage == STAGE_SAPLING:
		return true
	return _remaining > 0


## True while this node is a planted sapling waiting to mature into a tree.
func is_sapling() -> bool:
	return resource_kind == &"sapling" and _stage == STAGE_SAPLING


## Seconds left until a sapling becomes a standing, harvestable tree.
func get_growth_remaining_seconds() -> float:
	return _grow_remaining if is_sapling() else 0.0


## Sapling growth progress in 0..1 (0 for every non-sapling node).
func get_growth_progress() -> float:
	if not is_sapling() or _grow_total <= 0.0:
		return 0.0
	return clampf(1.0 - _grow_remaining / _grow_total, 0.0, 1.0)


## Advances the growth timer; returns true on the call that reaches maturity.
func advance_sapling_growth(delta: float) -> bool:
	if not is_sapling() or not is_finite(delta) or delta <= 0.0:
		return false
	_grow_remaining = maxf(_grow_remaining - delta, 0.0)
	return _grow_remaining <= 0.0


## Mutates a mature sapling into a normal standing tree of its species. The
## world is responsible for registering its land obstacle and syncing routes.
func mature_sapling() -> bool:
	if not is_sapling():
		return false
	if not TreePlantingRules.is_valid_species(variant):
		variant = &"pine"
	resource_kind = &"tree"
	_stage = STAGE_STANDING
	_max_amount = TreePlantingRules.get_mature_wood_amount(variant)
	_remaining = _max_amount
	_hits_total = HarvestState.get_tree_chop_hits(variant)
	_hits_done = 0
	_hit_progress = 0.0
	_grow_remaining = 0.0
	_refresh_visual()
	return true


func is_selectable() -> bool:
	return is_alive() and not is_carried()


func get_selection_radius() -> float:
	if resource_kind == &"tree":
		var tree_radius: Variant = TREE_SELECTION_RADII.get(variant)
		if tree_radius != null:
			return float(tree_radius)
	var radius: Variant = SELECTION_RADII.get(resource_kind)
	if radius != null:
		return float(radius)
	return DEFAULT_SELECTION_RADIUS


## Static blocking radius in metres for land units (0 when not an obstacle).
func get_blocking_radius() -> float:
	if is_carried():
		return 0.0
	return NaturalObstacleRules.get_blocking_radius(resource_kind, variant, _stage)


## True when land units are forbidden from entering this node's footprint.
func blocks_land_movement() -> bool:
	if is_carried():
		return false
	return NaturalObstacleRules.blocks_movement(resource_kind, _stage, _remaining, false)


func set_selected(selected: bool) -> void:
	_selected = selected and is_alive() and not is_carried()
	if _selection_indicator != null:
		_selection_indicator.visible = _selected


func is_selected() -> bool:
	return _selected


func get_visual_root() -> Node3D:
	return _visual_root


## Deterministic per-node behavior ticked by the world before worker ticks.
## [param units] is the array of living units (any owner); [param map_context]
## optionally provides `bounds: Rect2`, `is_dry: Callable(x, z) -> bool` and
## `ground_height: Callable(x, z) -> float`. Returns the damage dealt this tick
## (boar attacks), 0 otherwise. [param prefilter_boar_units] opts into the
## world-only calm-boar prefilter; default false preserves direct callers.
var _behavior_context: WildAnimalBehaviorContext = WildAnimalBehaviorContext.new()
func advance_behavior(
	delta: float, units: Array, map_context: Variant = null,
	skip_deer_proximity_check: bool = false, prefilter_boar_units: bool = false
) -> int:
	_moving_this_tick = false
	if _carried_by != null or _visual_carried: _prune_stale_carrier()
	if delta <= 0.0 or not is_finite(delta):
		return 0
	if _stage == STAGE_REGROWING:
		_advance_berry(delta)
		return 0
	if not is_alive():
		return 0
	if not _home_ready: _ensure_home_ready()
	# Carcasses are inert: only living animals wander, flee or fight back.
	# Sheep under a player drive order are moved by the world's livestock tick.
	match resource_kind:
		&"sheep":
			if _stage == STAGE_ALIVE and not has_livestock_move_target():
				_advance_sheep(delta, units, map_context)
		&"deer":
			if _stage == STAGE_ALIVE:
				_advance_deer(delta, units, map_context, skip_deer_proximity_check)
		&"boar":
			if _stage == STAGE_ALIVE:
				return _advance_boar(delta, units, map_context, prefilter_boar_units)
	return 0

## Deterministic berry regrow: a picked-clean bush returns to full ripeness
## after [constant HarvestState.REGROW_SECONDS]. Entities never disappear.
func _advance_berry(delta: float) -> void:
	_regrow_timer = maxf(_regrow_timer - delta, 0.0)
	if _regrow_timer > 0.0:
		return
	_remaining = _max_amount
	_stage = STAGE_INTACT
	_regrow_event_pending = true
	_refresh_visual()


## Delegates to the pure [SheepBehavior] state machine (graze rest <-> walk
## with yaw <-> alert -> flee); carried sheep follow their carrier only.
func _advance_sheep(delta: float, units: Array, map_context: Variant) -> void:
	if _sheep_behavior == null or is_carried():
		return
	if _sheep_behavior.is_distressed() and not _sheep_behavior.has_threat():
		# Fallback when the attacker did not report via note_threat(): use the
		# nearest living unit so a struck sheep still bolts away from danger.
		var nearest: Variant = SheepBehavior.nearest_living_unit(units, position)
		if nearest is Node3D:
			var nearest_pos: Vector3 = (nearest as Node3D).position
			if Vector2(nearest_pos.x - position.x, nearest_pos.z - position.z).length() <= SheepBehavior.THREAT_DETECT_RADIUS:
				_sheep_behavior.set_threat(nearest_pos)
	_behavior_context.ensure(map_context)
	var result: Dictionary = _sheep_behavior.advance(
		delta, position, rotation.y, _behavior_context.sheep_walkable, _behavior_context.ground)
	if result.get("position") is Vector3:
		position = result["position"] as Vector3
	rotation.y = float(result.get("yaw", rotation.y))
	_moving_this_tick = bool(result.get("moved", false))


func _advance_deer(
	delta: float, units: Array, map_context: Variant, skip_proximity_check: bool = false
) -> void:
	if _deer_behavior == null:
		return
	_behavior_context.ensure(map_context)
	var result: Dictionary = _deer_behavior.advance(
		delta, position, rotation.y, units, _behavior_context.walkable, _behavior_context.ground, _behavior_context.plan_route, not skip_proximity_check)
	if result.get("position") is Vector3:
		position = result["position"] as Vector3
	rotation.y = float(result.get("yaw", rotation.y))
	_moving_this_tick = bool(result.get("moved", false))
	if bool(result.get("home_changed", false)):
		_home_position = _deer_behavior.get_home_position()


func _advance_boar(
	delta: float, units: Array, map_context: Variant, prefilter_boar_units: bool = false
) -> int:
	if _boar_behavior == null:
		return 0
	var use_prefilter: bool = prefilter_boar_units or _is_world_resource_context(map_context)
	_behavior_context.ensure(map_context)
	var boar_units: Array = units
	if use_prefilter and not _boar_behavior.is_enraged():
		AnimalBehaviorBridge.filter_melee_units_in_place(boar_units, position, AnimalBehaviorBridge.boar_prefilter_reach(delta))
	var result: Dictionary = _boar_behavior.advance(
		delta, position, rotation.y, boar_units, _behavior_context.walkable, _behavior_context.ground, _behavior_context.plan_route)
	if result.get("position") is Vector3:
		position = result["position"] as Vector3
	rotation.y = float(result.get("yaw", rotation.y))
	_moving_this_tick = bool(result.get("moved", false))
	if bool(result.get("home_changed", false)):
		_home_position = _boar_behavior.get_home_position()
	var dealt: int = 0
	var attacks: Variant = result.get("attacks", null)
	if attacks is Array:
		for target: Variant in attacks as Array:
			if _damage_unit(target, BOAR_DAMAGE):
				dealt += int(BOAR_DAMAGE)
	return dealt


## World resource context has valid walkable+plan_route callables; direct callers do not opt in.
static func _is_world_resource_context(map_context: Variant) -> bool:
	if not (map_context is Dictionary):
		return false
	var context: Dictionary = map_context as Dictionary
	var walkable: Variant = context.get("walkable")
	var plan_route: Variant = context.get("plan_route")
	return walkable is Callable and (walkable as Callable).is_valid() and plan_route is Callable and (plan_route as Callable).is_valid()


func _damage_unit(unit: Variant, amount: float) -> bool:
	if not (unit is Object):
		return false
	var node: Object = unit as Object
	if not node.has_method("get_state"):
		return false
	var state: UnitState = node.call("get_state") as UnitState
	if state == null or not state.is_alive():
		return false
	state.apply_damage(amount)
	return true
func _process(_delta: float) -> void:
	pass
func refresh_accessibility_visuals(_mode: int = 0) -> void:
	ResourceNodeVisualSync.refresh_accessibility(self)
## Swaps the model subtree when the harvest/growth stage changes (alive ->
## carcass, berry ripe -> regrowing -> ripe, sapling -> tree). Cosmetic only.
func _refresh_visual() -> void:
	ResourceNodeVisualSync.refresh_visual(self)


static func _read_entity_id(source: Object) -> int:
	if source == null or not is_instance_valid(source):
		return 0
	var value: Variant = source.call("get_entity_id") if source.has_method("get_entity_id") else source.get("entity_id")
	return int(value) if value is int or value is float else 0
