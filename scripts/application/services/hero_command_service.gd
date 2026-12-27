class_name HeroCommandService
extends RefCounted
## Validates hero command requests before they reach authoritative hero logic.
##
## This is the authoritative entry point on the host: callers submit intents
## (move here, stop) and the service validates rules such as liveness, finite
## coordinates and playable bounds. In multiplayer the host runs it; remote
## intents arrive through DuelNetworkBridge, which derives the acting player
## from the transport peer instead of trusting payload fields.

signal move_order_accepted(hero: HeroEntity, destination: Vector3)
signal move_order_rejected(hero: HeroEntity, reason: StringName)

const REASON_INVALID_HERO: StringName = &"invalid_hero"
const REASON_HERO_DEAD: StringName = &"hero_dead"
const REASON_OUT_OF_BOUNDS: StringName = &"out_of_bounds"
const REASON_INVALID_DESTINATION: StringName = &"invalid_destination"

var _playable_bounds: Rect2 = Rect2()
var _has_bounds: bool = false


## Sets the allowed X/Z world rectangle. Requests are rejected until configured.
func configure(playable_bounds: Rect2) -> void:
	_playable_bounds = playable_bounds
	_has_bounds = playable_bounds.size.x > 0.0 and playable_bounds.size.y > 0.0


## Validates and applies a move intent for [param hero].
## Returns true only when the order was applied; otherwise emits
## [signal move_order_rejected] with one of the REASON_* constants.
func request_move(hero: HeroEntity, destination: Vector3) -> bool:
	var rejection: StringName = _validate_hero(hero)
	if rejection != &"":
		move_order_rejected.emit(hero, rejection)
		return false
	if not destination.is_finite():
		move_order_rejected.emit(hero, REASON_INVALID_DESTINATION)
		return false
	if not _is_inside_bounds(destination):
		move_order_rejected.emit(hero, REASON_OUT_OF_BOUNDS)
		return false
	hero.apply_move_order(destination)
	move_order_accepted.emit(hero, destination)
	return true


## Validates and stops [param hero]. Rejections reuse [signal move_order_rejected]
## with the REASON_* constants.
func request_stop(hero: HeroEntity) -> bool:
	var rejection: StringName = _validate_hero(hero)
	if rejection != &"":
		move_order_rejected.emit(hero, rejection)
		return false
	hero.stop_movement()
	return true


## Returns an empty StringName when [param hero] may receive orders.
func _validate_hero(hero: HeroEntity) -> StringName:
	if hero == null or not is_instance_valid(hero):
		return REASON_INVALID_HERO
	var hero_state: HeroState = hero.get_hero_state()
	if hero_state == null:
		return REASON_INVALID_HERO
	if not hero_state.is_alive() or not hero.is_selectable():
		return REASON_HERO_DEAD
	return &""


## Inclusive X/Z bounds check: edges are valid destinations.
func _is_inside_bounds(destination: Vector3) -> bool:
	if not _has_bounds:
		return false
	var min_x: float = _playable_bounds.position.x
	var min_z: float = _playable_bounds.position.y
	var max_x: float = min_x + _playable_bounds.size.x
	var max_z: float = min_z + _playable_bounds.size.y
	return destination.x >= min_x and destination.x <= max_x \
		and destination.z >= min_z and destination.z <= max_z
