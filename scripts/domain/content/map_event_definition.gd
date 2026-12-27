class_name MapEventDefinition
extends ContentResource
## Authored definition for a random map event (bandit raid, trade caravan or
## natural disaster such as drought, flood and storm). [MapEventScheduler]
## selects events deterministically from these templates.

const KIND_BANDIT_RAID: StringName = &"bandit_raid"
const KIND_TRADE_CARAVAN: StringName = &"trade_caravan"
const KIND_DROUGHT: StringName = &"drought"
const KIND_FLOOD: StringName = &"flood"
const KIND_STORM: StringName = &"storm"
const VALID_KINDS: Array[StringName] = [
	&"bandit_raid", &"trade_caravan", &"drought", &"flood", &"storm",
]
const DISASTER_KINDS: Array[StringName] = [&"drought", &"flood", &"storm"]
const EVENT_PREFIX: String = "event."

@export var event_id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var event_kind: StringName = &"bandit_raid"
## Relative chance to be picked when the scheduler rolls a new event.
@export_range(0.0, 10.0, 0.05) var weight: float = 1.0
@export_range(1.0, 600.0, 1.0) var duration_seconds: float = 45.0
## Per-event cooldown counted from the moment the event ends.
@export_range(0.0, 600.0, 1.0) var cooldown_seconds: float = 60.0
## Earliest match time (seconds) at which the event may start.
@export_range(0.0, 600.0, 1.0) var min_start_seconds: float = 20.0
@export var repeatable: bool = true
## Placement scatter radius around the chosen anchor position.
@export_range(0.0, 60.0, 0.5) var spawn_radius: float = 6.0
## Gameplay parameters interpreted by the consuming system (spawn counts,
## reward gold, temporary multipliers, ...). Numeric values where applicable.
@export var effects: Dictionary = {}


func get_resource_id() -> StringName:
	return event_id


func get_content_kind() -> StringName:
	return &"event"


func get_event_kind() -> StringName:
	return event_kind


func is_disaster() -> bool:
	return DISASTER_KINDS.has(event_kind)


func get_effects() -> Dictionary:
	return effects.duplicate(true)


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if String(event_id).strip_edges().is_empty():
		errors.append("event_id must not be empty.")
	elif not String(event_id).begins_with(EVENT_PREFIX):
		errors.append("event_id must start with '%s'." % EVENT_PREFIX)
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty.")
	if not VALID_KINDS.has(event_kind):
		errors.append("event_kind '%s' is not supported." % String(event_kind))
	if weight < 0.0 or not is_finite(weight):
		errors.append("weight must not be negative.")
	if duration_seconds <= 0.0 or not is_finite(duration_seconds):
		errors.append("duration_seconds must be positive.")
	if cooldown_seconds < 0.0 or not is_finite(cooldown_seconds):
		errors.append("cooldown_seconds must not be negative.")
	if min_start_seconds < 0.0 or not is_finite(min_start_seconds):
		errors.append("min_start_seconds must not be negative.")
	if spawn_radius < 0.0 or not is_finite(spawn_radius):
		errors.append("spawn_radius must not be negative.")
	if effects.is_empty():
		errors.append("effects must not be empty.")
	for raw_key: Variant in effects.keys():
		var value: Variant = effects[raw_key]
		if value is float and not is_finite(float(value)):
			errors.append("effects.%s must be finite." % String(raw_key))
		elif value is float and float(value) < 0.0:
			errors.append("effects.%s must not be negative." % String(raw_key))
		elif value is int and int(value) < 0:
			errors.append("effects.%s must not be negative." % String(raw_key))
	return errors
