class_name ConversionService
extends RefCounted
## Authoritative Priest conversion state machine for one [SkirmishWorld].
##
## Owns channels (priest -> target), per-priest cooldowns and active converted
## units. It only reads unit state from the world; ownership transfer, order
## clearing, population refresh and presentation feedback live in the world's
## signal handlers. All iteration orders are explicit arrays so results are
## deterministic across runs and platforms.

signal conversion_started(priest_entity_id: int, target_entity_id: int, owner_player_id: int)
signal conversion_completed(
	target_entity_id: int, from_player_id: int, to_player_id: int, duration_seconds: float
)
signal conversion_cancelled(
	priest_entity_id: int, target_entity_id: int, owner_player_id: int, reason: StringName
)
signal conversion_failed(
	player_id: int, priest_entity_id: int, target_entity_id: int, reason: StringName
)
signal conversion_reverted(target_entity_id: int, to_player_id: int)

## Extra flat distance allowed after a channel starts before it breaks.
const RANGE_GRACE: float = 0.5

var _world: SkirmishWorld = null
## priest_entity_id -> channel Dictionary.
var _channels: Dictionary = {}
var _channel_order: Array[int] = []
## priest_entity_id -> cooldown remaining seconds.
var _cooldowns: Dictionary = {}
## target_entity_id -> conversion Dictionary.
var _active: Dictionary = {}
var _active_order: Array[int] = []


## Binds the service to [param world]. Starts from a clean state.
func configure(world: SkirmishWorld) -> void:
	_world = world
	reset()


## Clears every channel, cooldown and active conversion (new match / tests).
func reset() -> void:
	_channels.clear()
	_channel_order.clear()
	_cooldowns.clear()
	_active.clear()
	_active_order.clear()


# --- Requests ---------------------------------------------------------------

## Validates a conversion order for [param player_id]'s priest against
## [param target_entity_id]. Returns {ok: bool, reason: StringName}.
func request_convert(player_id: int, priest_entity_id: int, target_entity_id: int) -> Dictionary:
	var reason: StringName = _validate_request(player_id, priest_entity_id, target_entity_id)
	if reason != &"":
		conversion_failed.emit(player_id, priest_entity_id, target_entity_id, reason)
		return {"ok": false, "reason": reason}
	var priest: SkirmishUnitEntity = _get_unit(priest_entity_id)
	var definition: UnitDefinition = priest.definition
	_stop_priest_orders(priest)
	_channels[priest_entity_id] = {
		"owner_player_id": player_id,
		"target_entity_id": target_entity_id,
		"elapsed": 0.0,
		"channel_seconds": definition.conversion_channel_seconds,
		"cooldown_seconds": definition.conversion_cooldown_seconds,
		"interrupt_cooldown_seconds": definition.conversion_interrupt_cooldown_seconds,
		"duration_seconds": definition.conversion_duration_seconds,
	}
	_channel_order.append(priest_entity_id)
	conversion_started.emit(priest_entity_id, target_entity_id, player_id)
	return {"ok": true, "reason": &""}


func _validate_request(player_id: int, priest_entity_id: int, target_entity_id: int) -> StringName:
	var priest: SkirmishUnitEntity = _get_unit(priest_entity_id)
	if priest == null:
		return ConversionRules.REASON_INVALID_PRIEST
	if not priest.is_alive():
		return ConversionRules.REASON_PRIEST_DEAD
	if priest.owner_player_id != player_id:
		return ConversionRules.REASON_NOT_OWNER
	var definition: UnitDefinition = priest.definition
	if definition == null or not definition.can_convert:
		return ConversionRules.REASON_NOT_A_PRIEST
	if _channels.has(priest_entity_id):
		return ConversionRules.REASON_PRIEST_CHANNELING
	if get_cooldown_remaining(priest_entity_id) > 0.0:
		return ConversionRules.REASON_COOLDOWN
	var target: SkirmishUnitEntity = _get_unit(target_entity_id)
	if target == null:
		return ConversionRules.REASON_INVALID_TARGET
	if not target.is_alive():
		return ConversionRules.REASON_TARGET_DEAD
	var target_owner: int = target.owner_player_id
	if target_owner <= 0 or target_owner == player_id:
		return ConversionRules.REASON_TARGET_NOT_ENEMY
	if not ConversionRules.is_convertible_unit(target.definition):
		return ConversionRules.REASON_TARGET_NOT_CONVERTIBLE
	if _active.has(target_entity_id):
		return ConversionRules.REASON_TARGET_CONVERTED
	if _is_target_reserved(target_entity_id):
		return ConversionRules.REASON_TARGET_RESERVED
	if not ConversionRules.is_within_range(
		priest.global_position, target.global_position, definition.conversion_range
	):
		return ConversionRules.REASON_OUT_OF_RANGE
	return &""


func _is_target_reserved(target_entity_id: int) -> bool:
	for priest_id: int in _channel_order:
		var channel: Dictionary = _channels.get(priest_id, {}) as Dictionary
		if not channel.is_empty() and int(channel["target_entity_id"]) == target_entity_id:
			return true
	return false


# --- Simulation -------------------------------------------------------------

## Advances cooldowns, active conversions and channels by [param delta] seconds.
func advance(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_advance_cooldowns(delta)
	_advance_active_conversions(delta)
	_advance_channels(delta)


func _advance_cooldowns(delta: float) -> void:
	for raw_id: Variant in _cooldowns.keys():
		var priest_id: int = int(raw_id)
		var remaining: float = float(_cooldowns[raw_id])
		var next: float = ConversionRules.roll_cooldown(remaining, remaining, delta)
		if next <= 0.0:
			_cooldowns.erase(priest_id)
		else:
			_cooldowns[priest_id] = next


func _advance_active_conversions(delta: float) -> void:
	var order: Array[int] = _active_order.duplicate()
	for target_id: int in order:
		if not _active.has(target_id):
			continue
		var entry: Dictionary = _active[target_id] as Dictionary
		var remaining: float = float(entry["remaining_seconds"])
		if ConversionRules.should_revert(remaining, delta):
			var original: int = int(entry["original_player_id"])
			_active.erase(target_id)
			_active_order.erase(target_id)
			conversion_reverted.emit(target_id, original)
			continue
		entry["remaining_seconds"] = remaining - delta


func _advance_channels(delta: float) -> void:
	var order: Array[int] = _channel_order.duplicate()
	for priest_id: int in order:
		if not _channels.has(priest_id):
			continue
		_tick_channel(priest_id, delta)


func _tick_channel(priest_id: int, delta: float) -> void:
	var channel: Dictionary = _channels[priest_id] as Dictionary
	var owner_id: int = int(channel["owner_player_id"])
	var target_id: int = int(channel["target_entity_id"])
	var priest: SkirmishUnitEntity = _get_unit(priest_id)
	if priest == null or not priest.is_alive():
		_cancel_channel(priest_id, ConversionRules.REASON_PRIEST_DIED, false)
		return
	var definition: UnitDefinition = priest.definition
	if definition == null:
		_cancel_channel(priest_id, ConversionRules.REASON_PRIEST_DIED, false)
		return
	var target: SkirmishUnitEntity = _get_unit(target_id)
	if target == null or not target.is_alive():
		_cancel_channel(priest_id, ConversionRules.REASON_TARGET_DIED, true)
		return
	if target.owner_player_id == owner_id:
		_cancel_channel(priest_id, ConversionRules.REASON_TARGET_OWNER_CHANGED, true)
		return
	if not ConversionRules.is_within_range(
		priest.global_position, target.global_position, definition.conversion_range, RANGE_GRACE
	):
		_cancel_channel(priest_id, ConversionRules.REASON_TARGET_OUT_OF_RANGE, true)
		return
	var elapsed: float = float(channel["elapsed"]) + delta
	var channel_seconds: float = float(channel["channel_seconds"])
	if not ConversionRules.is_channel_complete(elapsed, channel_seconds):
		channel["elapsed"] = elapsed
		return
	_complete_channel(priest_id, target, channel)


func _complete_channel(priest_id: int, target: SkirmishUnitEntity, channel: Dictionary) -> void:
	var target_id: int = target.entity_id
	var owner_id: int = int(channel["owner_player_id"])
	_remove_channel(priest_id)
	var cooldown_seconds: float = ConversionRules.clamp_cooldown(
		float(channel["cooldown_seconds"])
	)
	if cooldown_seconds > 0.0:
		_cooldowns[priest_id] = cooldown_seconds
	var duration: float = float(channel["duration_seconds"])
	var original_player_id: int = target.owner_player_id
	_active[target_id] = {
		"original_player_id": original_player_id,
		"converted_player_id": owner_id,
		"remaining_seconds": duration,
		"total_seconds": duration,
	}
	_active_order.append(target_id)
	conversion_completed.emit(target_id, original_player_id, owner_id, duration)


# --- Cancellation / removal -------------------------------------------------

## Cancels [param priest_entity_id]'s channel (e.g. the player issued another
## order). Applies the interrupt cooldown. False when not channeling.
func cancel_for_priest(priest_entity_id: int, reason: StringName = &"order_changed") -> bool:
	if not _channels.has(priest_entity_id):
		return false
	_cancel_channel(priest_entity_id, reason, true)
	return true


## Called by the world when a unit is removed (death, drill consumption, etc.).
func notify_unit_removed(entity_id: int) -> void:
	if _channels.has(entity_id):
		_cancel_channel(entity_id, ConversionRules.REASON_PRIEST_DIED, false)
	_cooldowns.erase(entity_id)
	for priest_id: int in _channel_order.duplicate():
		var channel: Dictionary = _channels.get(priest_id, {}) as Dictionary
		if not channel.is_empty() and int(channel["target_entity_id"]) == entity_id:
			_cancel_channel(priest_id, ConversionRules.REASON_TARGET_DIED, true)
	if _active.has(entity_id):
		_active.erase(entity_id)
		_active_order.erase(entity_id)


func _cancel_channel(priest_id: int, reason: StringName, apply_cooldown: bool) -> void:
	if not _channels.has(priest_id):
		return
	var channel: Dictionary = _channels[priest_id] as Dictionary
	_remove_channel(priest_id)
	if apply_cooldown:
		var full: float = ConversionRules.clamp_cooldown(float(channel["cooldown_seconds"]))
		var interrupt: float = ConversionRules.clamp_cooldown(
			float(channel["interrupt_cooldown_seconds"])
		)
		var cooldown: float = minf(interrupt, full)
		if cooldown > 0.0 and _get_unit(priest_id) != null:
			_cooldowns[priest_id] = cooldown
	conversion_cancelled.emit(
		priest_id,
		int(channel["target_entity_id"]),
		int(channel["owner_player_id"]),
		reason
	)


func _remove_channel(priest_id: int) -> void:
	_channels.erase(priest_id)
	_channel_order.erase(priest_id)


# --- Queries ----------------------------------------------------------------

func get_cooldown_remaining(priest_entity_id: int) -> float:
	return float(_cooldowns.get(priest_entity_id, 0.0))


func is_channeling(priest_entity_id: int) -> bool:
	return _channels.has(priest_entity_id)


func get_channel_target(priest_entity_id: int) -> int:
	if not _channels.has(priest_entity_id):
		return 0
	return int((_channels[priest_entity_id] as Dictionary)["target_entity_id"])


## Channel progress in [0.0, 1.0]; 0.0 when not channeling.
func get_channel_progress(priest_entity_id: int) -> float:
	if not _channels.has(priest_entity_id):
		return 0.0
	var channel: Dictionary = _channels[priest_entity_id] as Dictionary
	var channel_seconds: float = float(channel["channel_seconds"])
	if not is_finite(channel_seconds) or channel_seconds <= 0.0:
		return 0.0
	return clampf(float(channel["elapsed"]) / channel_seconds, 0.0, 1.0)


## Copy of the active conversion record for [param unit_entity_id] or {}.
func get_active_conversion(unit_entity_id: int) -> Dictionary:
	if not _active.has(unit_entity_id):
		return {}
	return (_active[unit_entity_id] as Dictionary).duplicate(true)


func is_converted(unit_entity_id: int) -> bool:
	return _active.has(unit_entity_id)


func get_conversion_remaining(unit_entity_id: int) -> float:
	if not _active.has(unit_entity_id):
		return 0.0
	return float((_active[unit_entity_id] as Dictionary)["remaining_seconds"])


## Sorted ids of living-record conversions currently owned by [param converted_player_id].
func get_converted_unit_ids(converted_player_id: int) -> Array[int]:
	var result: Array[int] = []
	for target_id: int in _active_order:
		var entry: Dictionary = _active.get(target_id, {}) as Dictionary
		if not entry.is_empty() and int(entry["converted_player_id"]) == converted_player_id:
			result.append(target_id)
	result.sort()
	return result


## Plain, serializable copy of channels, cooldowns and active conversions.
func get_state_snapshot() -> Dictionary:
	var channels: Dictionary = {}
	for priest_id: int in _channel_order:
		if _channels.has(priest_id):
			channels[priest_id] = (_channels[priest_id] as Dictionary).duplicate(true)
	var cooldowns: Dictionary = {}
	for raw_id: Variant in _cooldowns.keys():
		cooldowns[int(raw_id)] = float(_cooldowns[raw_id])
	var conversions: Dictionary = {}
	for target_id: int in _active_order:
		if _active.has(target_id):
			conversions[target_id] = (_active[target_id] as Dictionary).duplicate(true)
	return {
		"channels": channels,
		"channel_order": _channel_order.duplicate(),
		"cooldowns": cooldowns,
		"conversions": conversions,
		"conversion_order": _active_order.duplicate(),
	}


# --- Helpers ----------------------------------------------------------------

func _get_unit(entity_id: int) -> SkirmishUnitEntity:
	if _world == null or entity_id <= 0:
		return null
	return _world.get_unit_by_id(entity_id)


func _stop_priest_orders(priest: SkirmishUnitEntity) -> void:
	if _world == null or priest == null:
		return
	_world.stop_unit_orders_for_conversion(priest.entity_id)
