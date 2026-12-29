class_name SkirmishClientContext
extends RefCounted
## Pure validation for [SkirmishRoomClient.restore_match_context]: a freshly
## created client may adopt a live room/match context handed off across a scene
## change only when room id, state, seat (1..8), roster and match options are
## well-formed. Keeps the room client file under its size budget.

const MAX_ROOM_ID_LENGTH: int = 32
const MATCH_OPTION_BOOL_KEYS: Array[String] = [
	"fog_of_war_enabled", "fog_start_explored", "auto_attack_enabled",
	"heroes_enabled", "combat_morale_enabled", "territory_enabled",
]


## True when [param room_state] is a valid in-match room context for
## [param local_slot] (seat 1..8 with a human roster entry).
static func is_valid(room_state: Dictionary, local_slot: int) -> bool:
	if room_state.is_empty() or local_slot < 1 or local_slot > MatchRoster.MAX_SLOTS:
		return false
	var room_id_value: Variant = room_state.get("room_id", null)
	if not (room_id_value is String or room_id_value is StringName):
		return false
	var room_id_text: String = String(room_id_value)
	if room_id_text.is_empty() or room_id_text.length() > MAX_ROOM_ID_LENGTH:
		return false
	if room_id_text.strip_edges() != room_id_text:
		return false
	for index: int in range(room_id_text.length()):
		var code: int = room_id_text.unicode_at(index)
		if code < 32 or code == 127:
			return false
	var state_value: Variant = room_state.get("state", null)
	if not (state_value is String or state_value is StringName) or String(state_value) != "in_match":
		return false
	if not is_valid_roster(room_state.get("roster", null), local_slot):
		return false
	var options_value: Variant = room_state.get("match_options", null)
	if options_value == null:
		return true
	if not (options_value is Dictionary):
		return false
	return is_valid_match_options(options_value as Dictionary)


static func is_valid_roster(raw: Variant, local_slot: int) -> bool:
	if not (raw is Dictionary):
		return false
	var roster: Dictionary = raw as Dictionary
	var size_value: Variant = roster.get("size_id", null)
	if not (size_value is String or size_value is StringName):
		return false
	if not MapSizePreset.is_valid_size_id(StringName(String(size_value))):
		return false
	var seed_value: Variant = roster.get("seed", null)
	if typeof(seed_value) != TYPE_INT or int(seed_value) < 0 or int(seed_value) > MatchRoster.MAX_SEED:
		return false
	var mode_value: Variant = roster.get("team_mode", null)
	if not (mode_value is String or mode_value is StringName):
		return false
	if not MatchRoster.TEAM_MODES.has(StringName(String(mode_value))):
		return false
	var slots_value: Variant = roster.get("slots", null)
	if not (slots_value is Array):
		return false
	var slots: Array = slots_value as Array
	if local_slot < 1 or local_slot > MatchRoster.MAX_SLOTS or slots.size() < local_slot:
		return false
	var slot_value: Variant = slots[local_slot - 1]
	if not (slot_value is Dictionary):
		return false
	var kind_value: Variant = (slot_value as Dictionary).get("kind", null)
	if not (kind_value is String or kind_value is StringName):
		return false
	return String(kind_value) == "human"


## Validates known world match option keys (unknown keys are ignored so newer
## servers can add options without breaking older clients).
static func is_valid_match_options(options: Dictionary) -> bool:
	for raw_key: Variant in options.keys():
		if not (raw_key is String or raw_key is StringName):
			return false
		var key: String = String(raw_key)
		var value: Variant = options[raw_key]
		match key:
			"starting_age_id":
				if not (value is String or value is StringName):
					return false
				if SkirmishContentRegistry.get_age_definition(StringName(String(value))) == null:
					return false
			"starting_resources_multiplier":
				if not GameSettings.is_valid_starting_resources_multiplier(value):
					return false
			"fog_of_war_enabled", "fog_start_explored", "auto_attack_enabled", "heroes_enabled", "combat_morale_enabled", "territory_enabled":
				if typeof(value) != TYPE_BOOL:
					return false
			"match_time_limit_seconds":
				# Matches are unlimited: any finite numeric >= 0 (0 or legacy
				# positive limits) is accepted and coerced to the 0.0 sentinel.
				if not _is_finite_number(value) or float(value) < 0.0:
					return false
			"score_target":
				if not _in_range(value, 1.0, 100000.0):
					return false
			"map_type_id":
				if not (value is String or value is StringName):
					return false
				if not MapArchetypeRegistry.is_valid_id(StringName(String(value))):
					return false
	return true


static func _is_finite_number(value: Variant) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	return is_finite(float(value))


static func _in_range(value: Variant, minimum: float, maximum: float) -> bool:
	if not _is_finite_number(value):
		return false
	var number: float = float(value)
	return number >= minimum and number <= maximum
