class_name LobbyRosterModel
extends RefCounted
## Pure view model for the online skirmish lobby ([SkirmishLobby]).
##
## Turns authoritative [SkirmishRoomClient] / [DedicatedRoomClient] room-state
## dictionaries into presentation-ready roster rows, host-control matrices,
## start-readiness hints and sanitized room-settings patches. It never touches
## the scene tree, transport or server: everything here is deterministic and
## unit-testable without rendering.
##
## Server-supported room settings keys (see docs/integration/skirmish_rooms.md):
## map_size, seed, team_mode, slots, add_ai, remove_ai, cycle_team. Extended
## match-rule keys (map type, starting age, starting resources, fog,
## auto-attack, territory) are sanitized here as well and only sent over the wire when the room state
## advertises them (see [method supported_settings_keys]); otherwise the lobby
## keeps them as local host preferences and reports them as unsupported.

const SLOT_COUNT: int = 8
const MIN_PLAYERS: int = 2
const OPEN_SLOT_TEXT: String = "Open seat"
const CLOSED_SLOT_TEXT: String = "Closed"
const EMPTY_ROOM_TEXT: String = "Waiting for room state"

const SERVER_SETTINGS_KEYS: Array[String] = [
	"map_size", "size_id", "seed", "team_mode", "slots",
	"add_ai", "remove_ai", "cycle_team",
]
const EXTENDED_SETTINGS_KEYS: Array[String] = [
	"map_type_id", "starting_age_id", "starting_resources_multiplier",
	"fog_of_war_enabled", "fog_start_explored",
	"auto_attack_enabled", "territory_enabled", "score_target",
]
const RULE_TOGGLE_KEYS: Array[String] = [
	"fog_of_war_enabled", "fog_start_explored", "auto_attack_enabled", "territory_enabled",
]
const TEAM_MODE_ORDER: Array[StringName] = [
	&"auto", &"ffa", &"two_teams", &"three_teams", &"four_teams",
]
const RULE_TOGGLE_DEFAULTS: Dictionary = {
	"fog_of_war_enabled": true,
	"fog_start_explored": false,
	"auto_attack_enabled": true,
	"territory_enabled": false,
}
const RULE_TOGGLE_LABELS: Dictionary = {
	"fog_of_war_enabled": "Fog of War",
	"fog_start_explored": "Map starts explored",
	"auto_attack_enabled": "Auto-attack",
	"territory_enabled": "Territory control",
}
const RULE_TOGGLE_HELPERS: Dictionary = {
	"fog_of_war_enabled": "Hide units and terrain outside your vision.",
	"fog_start_explored": "The whole map begins dimmed; enemies still need vision.",
	"auto_attack_enabled": "Idle soldiers engage enemies within their vision.",
	"territory_enabled": "Capture sites for resources and score. Victory is by combat only.",
}

const DEFAULT_SCORE_TARGET: int = 600
const MIN_SCORE_TARGET: int = 100
const MAX_SCORE_TARGET: int = 5000
const SCORE_TARGET_STEP: int = 200
const DEFAULT_MAP_TYPE_ID: StringName = &"mainland"
const DEFAULT_STARTING_AGE_ID: StringName = &"age.outpost"
const MIN_SETTINGS_INTERVAL_MS: int = 100
const MIN_READY_INTERVAL_MS: int = 250
const MAX_SEED_TEXT_LENGTH: int = 10

const TEAM_LETTERS: Array[String] = ["A", "B", "C", "D", "E", "F", "G", "H"]
const FFA_TEAM_NAMES: Array[String] = [
	"Blue", "Red", "Green", "Gold", "Purple", "Teal", "Orange", "White",
]
const TEAM_COLORS: Array[Color] = [
	Color(0.294, 0.565, 0.902, 1.0),
	Color(0.780, 0.240, 0.200, 1.0),
	Color(0.451, 0.847, 0.722, 1.0),
	Color(0.858, 0.714, 0.420, 1.0),
	Color(0.647, 0.514, 0.902, 1.0),
	Color(0.902, 0.553, 0.302, 1.0),
	Color(0.596, 0.812, 0.420, 1.0),
	Color(0.780, 0.820, 0.860, 1.0),
]
const COLORS: Dictionary = {
	"cream": Color(0.945, 0.925, 0.875, 1.0),
	"muted": Color(0.690, 0.740, 0.800, 1.0),
	"dim": Color(0.560, 0.620, 0.690, 1.0),
	"brass": Color(0.882, 0.753, 0.490, 1.0),
	"ok": Color(0.720, 0.860, 0.620, 1.0),
	"warn": Color(0.960, 0.800, 0.480, 1.0),
	"error": Color(1.0, 0.655, 0.596, 1.0),
	"ai": Color(0.690, 0.780, 0.950, 1.0),
	"blue": Color(0.294, 0.565, 0.902, 1.0),
}

const ERROR_TEXT: Dictionary = {
	&"not_host": "Only the host can change room settings.",
	&"room_in_match": "Settings cannot change while a match is in progress.",
	&"invalid_target": "That player cannot be selected for this action.",
	&"cannot_kick_self": "You cannot remove yourself from the room.",
	&"draining": "The server is shutting down for maintenance and not accepting new rooms.",
	&"kicked_cooldown": "You were removed from a room recently. Wait a moment before joining again.",
	&"invalid_settings": "That setting is not allowed by the server.",
	&"capacity_exceeded": "That map size is larger than this server allows.",
	&"slot_occupied": "That change would displace a seated player.",
	&"rate_limited": "You are changing settings too quickly. Wait a moment and try again.",
	&"not_in_room": "You are no longer in this room.",
	&"full": "This room is full.",
	&"already_in_room": "You are already in another room.",
	&"not_found": "That room no longer exists.",
	&"room_not_found": "That room no longer exists.",
	&"not_ready": "The room is not ready to start yet.",
	&"host_left": "The host left the room.",
	&"room_closed": "The room was closed.",
	&"connection_failed": "The connection to the server was lost.",
	&"room_full": "This room is full.",
	&"invalid_room": "That room is no longer available.",
}

# --- Capability + team helpers -------------------------------------------------

## Settings keys the server accepts for [param room_state]. Extended rule keys
## are included only when the room state advertises them through
## `settings_capabilities` (array) or `match_options` (dictionary).
static func supported_settings_keys(room_state: Dictionary) -> Array[String]:
	var keys: Array[String] = SERVER_SETTINGS_KEYS.duplicate()
	var capabilities: Variant = room_state.get("settings_capabilities", null)
	if capabilities is Array:
		for raw: Variant in capabilities as Array:
			if not (raw is String or raw is StringName):
				continue
			var key: String = String(raw)
			if EXTENDED_SETTINGS_KEYS.has(key) and not keys.has(key):
				keys.append(key)
	var match_options: Variant = room_state.get("match_options", null)
	if match_options is Dictionary:
		var option_map: Dictionary = match_options as Dictionary
		for key: String in EXTENDED_SETTINGS_KEYS:
			if option_map.has(key) and not keys.has(key):
				keys.append(key)
	return keys

## True when [param key] is an extended key the server currently accepts.
static func is_extended_supported(room_state: Dictionary, key: String) -> bool:
	return EXTENDED_SETTINGS_KEYS.has(key) and supported_settings_keys(room_state).has(key)

static func is_host(room_state: Dictionary, local_peer_id: int) -> bool:
	if room_state.is_empty() or local_peer_id <= 0:
		return false
	var host_peer: int = int(room_state.get("host_peer_id", room_state.get("owner_peer_id", 0)))
	return host_peer > 0 and host_peer == local_peer_id

static func team_label(team_id: int, team_mode: String = "") -> String:
	var index: int = clampi(team_id - 1, 0, SLOT_COUNT - 1)
	if team_mode == "ffa":
		return String(FFA_TEAM_NAMES[index])
	return "Team %s" % String(TEAM_LETTERS[index])

static func team_short(team_id: int, team_mode: String = "") -> String:
	var index: int = clampi(team_id - 1, 0, SLOT_COUNT - 1)
	if team_mode == "ffa":
		return String(FFA_TEAM_NAMES[index])
	return String(TEAM_LETTERS[index])

static func team_color(team_id: int) -> Color:
	return TEAM_COLORS[clampi(team_id - 1, 0, TEAM_COLORS.size() - 1)]

static func team_mode_label(mode: String) -> String:
	match mode:
		"ffa":
			return "Free-for-all"
		"two_teams":
			return "2 Teams"
		"three_teams":
			return "3 Teams"
		"four_teams":
			return "4 Teams"
		"auto":
			return "Auto"
	return "Auto"

## Effective mode label for the current active count (Auto resolves via roster).
static func effective_team_mode_label(team_mode: String, player_count: int) -> String:
	var mode: StringName = StringName(team_mode) if MatchRoster.is_valid_team_mode(StringName(team_mode)) else MatchRoster.TEAM_MODE_AUTO
	var effective: StringName = MatchRoster.resolve_effective_team_mode(mode, maxi(player_count, 2))
	return team_mode_label(String(effective))

static func _random_nation_view() -> Dictionary:
	return {
		"id": "", "name": "Random", "glyph": "?", "primary": Color(0.84, 0.69, 0.40, 1.0),
		"accent": Color(0.97, 0.90, 0.70, 1.0), "is_random": true,
	}

static func nation_display(nation_id: String) -> Dictionary:
	var choice: StringName = NationRegistry.normalize_choice(nation_id)
	var definition: NationDefinition = null if choice == &"" or choice == NationRegistry.RANDOM_CHOICE else NationRegistry.get_nation_definition(choice)
	if definition == null:
		return _random_nation_view()
	var initial: String = definition.display_name.substr(0, 1).to_upper()
	return {
		"id": String(definition.nation_id), "name": definition.display_name, "glyph": initial if not initial.strip_edges().is_empty() else "?",
		"primary": definition.primary_color, "accent": definition.accent_color, "is_random": false,
	}

## Nation picker options: Random first, then every registered nation in order.
static func nation_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = [{"id": "random", "label": "Random", "glyph": "?"}]
	for nation_id: StringName in NationRegistry.get_nation_ids():
		var definition: NationDefinition = NationRegistry.get_nation_definition(nation_id)
		if definition == null:
			continue
		options.append({
			"id": String(nation_id), "label": definition.display_name,
			"glyph": definition.display_name.substr(0, 1).to_upper(),
		})
	return options

static func starting_age_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for age_id: StringName in GameSettings.STARTING_AGE_IDS:
		options.append({"id": String(age_id), "label": GameSettings.get_starting_age_label(age_id)})
	return options

static func starting_resources_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for multiplier: float in GameSettings.STARTING_RESOURCES_MULTIPLIERS: options.append({"id": String(GameSettings.get_starting_resources_name(multiplier)), "multiplier": multiplier, "label": GameSettings.get_starting_resources_label(multiplier)})
	return options

static func map_type_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for map_type_id: StringName in MapArchetypeRegistry.get_ids():
		options.append({
			"id": String(map_type_id), "label": MapTypeCatalog.get_label(map_type_id),
			"description": MapTypeCatalog.get_description(map_type_id),
		})
	return options

# --- Room view -----------------------------------------------------------------

## Builds the complete presentation view for [param room_state]. [param local_rules]
## carries host-side extended rule preferences when the server does not accept
## those keys yet; server-echoed values always win when present.
static func build_view(
	room_state: Dictionary, local_peer_id: int, local_slot: int, local_rules: Dictionary = {}
) -> Dictionary:
	var empty: bool = room_state.is_empty()
	var roster: MatchRoster = MatchRoster.from_dict(room_state.get("roster", {}) as Dictionary)
	var capacity: int = roster.get_capacity() if not empty else MIN_PLAYERS
	var state_name: String = String(room_state.get("state", &"waiting"))
	if empty:
		state_name = "empty"
	var host: bool = is_host(room_state, local_peer_id) and not empty
	var can_edit: bool = host and state_name != "in_match"
	var team_mode: String = String(roster.team_mode)
	var active_count: int = roster.get_player_count() if not empty else 0
	var effective_mode: String = String(MatchRoster.resolve_effective_team_mode(roster.team_mode, maxi(active_count, 2)))
	var display_mode: String = "ffa" if effective_mode == "ffa" else "teams"
	var supported: Array[String] = supported_settings_keys(room_state)
	var start: Dictionary = compute_start(room_state, local_peer_id, local_slot)
	var slots: Array[Dictionary] = []
	var local_slot_view: Dictionary = {}
	var wire_names: Array[String] = _wire_slot_names(room_state)
	for index: int in range(SLOT_COUNT):
		var row: Dictionary = _build_slot_row(
			index + 1, roster, room_state, local_slot, local_peer_id, host, can_edit, display_mode, capacity, empty, wire_names[index]
		)
		slots.append(row)
		if int(row["slot"]) == local_slot and bool(row["is_local"]):
			local_slot_view = row
	var rules: Dictionary = _build_rules(room_state, local_rules, can_edit, supported)
	var human_total: int = roster.get_human_count() if not empty else 0
	var human_ready: int = _count_ready_humans(roster) if not empty else 0
	var human_count_label: String = "%d / %d players" % [human_total, capacity]
	var size_label: String = MapSizePreset.get_label(roster.size_id)
	var visible_name: String = String(room_state.get("name", "Skirmish Room"))
	if visible_name.strip_edges().is_empty():
		visible_name = "Skirmish Room"
	return {
		"empty": empty,
		"room_id": String(room_state.get("room_id", "")),
		"room_name": visible_name,
		"state": state_name,
		"state_text": state_text(state_name),
		"mode": String(room_state.get("mode", &"skirmish")),
		"is_host": host,
		"is_guest": not host and not empty,
		"can_edit_settings": can_edit,
		"can_moderate": host and state_name != "in_match" and state_name != "empty",
		"local_slot": local_slot,
		"local_peer_id": local_peer_id,
		"host_peer_id": int(room_state.get("host_peer_id", room_state.get("owner_peer_id", 0))),
		"slots": slots,
		"local": _build_local(local_slot_view, room_state, roster, local_slot, host, can_edit, state_name, display_mode, empty),
		"host_controls": _build_host_controls(room_state, roster, host, can_edit, supported, active_count),
		"rules": rules,
		"start": start,
		"supported_keys": supported,
		"extended_supported": _extended_supported_list(supported),
		"size_id": String(roster.size_id),
		"capacity": capacity,
		"active_count": active_count,
		"human_count": human_total,
		"ai_count": roster.get_ai_count() if not empty else 0,
		"open_count": _open_within_capacity(roster) if not empty else 0,
		"human_ready": human_ready,
		"capacity_text": human_count_label,
		"size_label": size_label,
		"team_mode": team_mode,
		"team_mode_label": team_mode_label(team_mode),
		"effective_team_mode": effective_mode,
		"effective_team_mode_label": effective_team_mode_label(team_mode, active_count),
		"display_mode": display_mode,
		"seed": roster.seed,
		"seed_text": str(roster.seed),
		"mode_badge": "SKIRMISH",
		"roster_hint": String(start["hint"]),
		"roster_hint_tone": String(start["tone"]),
	}

static func state_text(state_name: String) -> String:
	return "Match in progress" if state_name == "in_match" else ("Match finished — ready up for a rematch" if state_name == "finished" else (EMPTY_ROOM_TEXT if state_name == "empty" else "Waiting for players"))

# --- Slot rows -----------------------------------------------------------------

static func _wire_slot_names(room_state: Dictionary) -> Array[String]:
	var names: Array[String] = []
	for _index: int in range(SLOT_COUNT):
		names.append("")
	var raw_roster: Variant = room_state.get("roster", null)
	if not (raw_roster is Dictionary):
		return names
	var raw_slots: Variant = (raw_roster as Dictionary).get("slots", null)
	if not (raw_slots is Array):
		return names
	var list: Array = raw_slots as Array
	for index: int in range(mini(list.size(), SLOT_COUNT)):
		if list[index] is Dictionary:
			names[index] = String((list[index] as Dictionary).get("name", "")).strip_edges()
	return names


static func _build_slot_row(
	slot: int, roster: MatchRoster, room_state: Dictionary, local_slot: int, local_peer_id: int, host: bool,
	can_edit: bool, display_mode: String, capacity: int, empty: bool, wire_name: String = ""
) -> Dictionary:
	var index: int = slot - 1
	var raw: Dictionary = roster.slots[index] if not empty else {"kind": "closed"}
	var kind: String = "closed"
	if not empty:
		kind = String(raw.get("kind", &"closed"))
		if index >= capacity:
			kind = "closed"
	var within_capacity: bool = (not empty) and slot <= capacity
	var human: bool = kind == "human"
	var ai: bool = kind == "ai"
	var open: bool = kind == "open"
	var raw_name: String = String(raw.get("name", "")) if human else ""
	var peer_id: int = int(raw.get("peer_id", 0)) if human else 0
	var is_local: bool = human and local_slot == slot and local_slot > 0
	var is_host_slot: bool = human and peer_id > 0 and _peer_is_host(room_state, peer_id)
	var team_id: int = int(raw.get("team_id", 1))
	var nation_id: String = String(raw.get("nation_id", ""))
	var nation: Dictionary = nation_display(nation_id)
	var ready: bool = bool(raw.get("ready", false)) and human
	var display_name: String = raw_name
	var state_label: String = CLOSED_SLOT_TEXT
	var state_tone: String = "dim"
	var badge: String = ""
	if human:
		if display_name.strip_edges().is_empty():
			display_name = "Player %d" % slot
		state_label = "Ready" if ready else "Not Ready"
		state_tone = "ok" if ready else "warn"
		if is_host_slot:
			badge = "HOST"
		elif is_local:
			badge = "YOU"
	elif ai:
		display_name = wire_name if not wire_name.strip_edges().is_empty() else "AI Commander"
		state_label = "AI — Normal"
		state_tone = "ai"
		badge = "AI"
	elif open:
		display_name = OPEN_SLOT_TEXT
		state_label = "Waiting for a player" if within_capacity else CLOSED_SLOT_TEXT
		state_tone = "muted" if within_capacity else "dim"
	else:
		display_name = CLOSED_SLOT_TEXT
		state_label = "Locked" if not within_capacity else "Not in play"
		state_tone = "dim"
	var active: bool = human or ai
	var editable: bool = can_edit and within_capacity
	var moderation: Dictionary = LobbyModerationModel.slot_actions(room_state, slot, kind, peer_id, local_peer_id, local_slot)
	return {
		"slot": slot,
		"kind": kind,
		"within_capacity": within_capacity,
		"name": display_name,
		"raw_name": raw_name,
		"peer_id": peer_id,
		"is_human": human,
		"is_ai": ai,
		"is_open": open,
		"is_closed": not active and not open,
		"is_active": active,
		"is_local": is_local,
		"is_host": is_host_slot,
		"badge_text": badge,
		"nation_id": String(nation["id"]),
		"nation_name": String(nation["name"]),
		"nation_glyph": String(nation["glyph"]),
		"nation_primary": nation["primary"] as Color,
		"nation_accent": nation["accent"] as Color,
		"nation_is_random": bool(nation["is_random"]),
		"team_id": team_id,
		"team_label": team_label(team_id, display_mode),
		"team_short": team_short(team_id, display_mode),
		"team_color": team_color(team_id),
		"ready": ready,
		"state_text": state_label,
		"state_tone": state_tone,
		"can_cycle_team": editable and active,
		"can_pick_nation": editable and active,
		"can_remove_ai": editable and ai,
		"can_add_ai": editable and open,
		"can_close": editable and open,
		"can_open": editable and within_capacity and kind == "closed",
		"show_moderation": bool(moderation.get("show_moderation", false)),
		"can_kick": bool(moderation.get("can_kick", false)), "kick_tooltip": String(moderation.get("kick_tooltip", "")),
		"can_transfer_host": bool(moderation.get("can_transfer_host", false)), "transfer_tooltip": String(moderation.get("transfer_tooltip", "")),
	}

static func _peer_is_host(room_state: Dictionary, peer_id: int) -> bool: return int(room_state.get("host_peer_id", room_state.get("owner_peer_id", 0))) > 0 and int(room_state.get("host_peer_id", room_state.get("owner_peer_id", 0))) == peer_id

static func _build_local(
	row: Dictionary, _room_state: Dictionary, _roster: MatchRoster, local_slot: int, host: bool,
	can_edit: bool, state_name: String, display_mode: String, empty: bool
) -> Dictionary:
	var present: bool = not empty and local_slot > 0 and not row.is_empty() and bool(row.get("is_human", false))
	var ready: bool = bool(row.get("ready", false)) if present else false
	var editable: bool = present and host and can_edit
	var team_choices: Array[Dictionary] = []
	for team_id: int in range(1, SLOT_COUNT + 1):
		team_choices.append({
			"id": team_id, "label": team_label(team_id, display_mode),
			"color": team_color(team_id), "selected": present and int(row.get("team_id", 0)) == team_id,
		})
	return {
		"present": present,
		"slot": local_slot,
		"name": String(row.get("name", "")) if present else "Not seated",
		"nation_id": String(row.get("nation_id", "random")) if present and not bool(row.get("nation_is_random", true)) else "random",
		"nation_name": String(row.get("nation_name", "Random")),
		"nation_glyph": String(row.get("nation_glyph", "?")),
		"nation_primary": row.get("nation_primary", Color(0.84, 0.69, 0.40, 1.0)) as Color,
		"nation_accent": row.get("nation_accent", Color(0.97, 0.90, 0.70, 1.0)) as Color,
		"nation_is_random": bool(row.get("nation_is_random", true)),
		"team_id": int(row.get("team_id", 1)),
		"team_label": String(row.get("team_label", "Team A")),
		"team_color": row.get("team_color", team_color(1)) as Color,
		"ready": ready,
		"ready_button_text": LobbyUxHelpers.ready_button_text(ready, state_name),
		"ready_state_text": ("Ready" if ready else "Not Ready") if present else "Not seated",
		"can_toggle_ready": present and state_name != "in_match",
		"can_pick_nation": editable,
		"can_pick_team": editable,
		"nation_choices": nation_options(),
		"team_choices": team_choices,
	}

# --- Rules, host controls and start readiness ----------------------------------

static func _build_rules(
	room_state: Dictionary, local_rules: Dictionary, can_edit: bool, supported: Array[String]
) -> Dictionary:
	var map_type_id: StringName = _rule_map_type(room_state, local_rules)
	var age_id: StringName = _rule_starting_age(room_state, local_rules)
	var resources_multiplier: float = _rule_starting_resources(room_state, local_rules)
	var options: Variant = room_state.get("match_options", {})
	var option_map: Dictionary = options as Dictionary if options is Dictionary else {}
	var toggles: Array[Dictionary] = []
	for key: String in RULE_TOGGLE_KEYS:
		var value: bool = _rule_bool(room_state, local_rules, key)
		var is_supported: bool = supported.has(key)
		toggles.append({
			"key": key, "label": String(RULE_TOGGLE_LABELS.get(key, key)),
			"helper": String(RULE_TOGGLE_HELPERS.get(key, "")), "value": value,
			"text": "On" if value else "Off", "supported": is_supported,
			"can_toggle": can_edit,
		})
	var score_target: int = _rule_int(room_state, local_rules, "score_target", DEFAULT_SCORE_TARGET, MIN_SCORE_TARGET, MAX_SCORE_TARGET)
	var age_options: Array[Dictionary] = []
	for option: Dictionary in starting_age_options():
		age_options.append({
			"id": String(option["id"]), "label": String(option["label"]),
			"selected": String(age_id) == String(option["id"]),
		})
	var resource_options: Array[Dictionary] = []
	for option: Dictionary in starting_resources_options():
		resource_options.append({"id": String(option["id"]), "label": String(option["label"]), "multiplier": float(option["multiplier"]), "selected": is_equal_approx(float(option["multiplier"]), resources_multiplier)})
	var type_options: Array[Dictionary] = []
	for option: Dictionary in map_type_options():
		type_options.append({
			"id": String(option["id"]), "label": String(option["label"]),
			"description": String(option["description"]),
			"selected": map_type_id == StringName(String(option["id"])),
		})
	var extended_supported: bool = _extended_supported_list(supported).size() > 0
	return {
		"map_type_id": String(map_type_id),
		"map_type_label": MapTypeCatalog.get_label(map_type_id),
		"map_type_description": MapTypeCatalog.get_description(map_type_id),
		"map_type_options": type_options,
		"map_type_supported": supported.has("map_type_id"),
		"starting_age_id": String(age_id),
		"starting_age_label": GameSettings.get_starting_age_label(age_id),
		"starting_age_options": age_options,
		"starting_age_supported": supported.has("starting_age_id"),
		"starting_resources_multiplier": resources_multiplier,
		"starting_resources_label": GameSettings.get_starting_resources_label(resources_multiplier),
		"starting_resources_options": resource_options,
		"starting_resources_supported": supported.has("starting_resources_multiplier"),
		"toggles": toggles,
		"fog_of_war_enabled": _rule_bool(room_state, local_rules, "fog_of_war_enabled"),
		"fog_start_explored": _rule_bool(room_state, local_rules, "fog_start_explored"),
		"auto_attack_enabled": _rule_bool(room_state, local_rules, "auto_attack_enabled"),
		"territory_enabled": _rule_bool(room_state, local_rules, "territory_enabled"),
		"match_time_limit_seconds": 0,
		"score_target": score_target,
		"territory_summary": "Capture sites for resources and score. Victory is by combat only.",
		"territory_supported": supported.has("territory_enabled"),
		"extended_supported_any": extended_supported,
		"has_server_match_options": not option_map.is_empty() and _has_any_extended_key(option_map),
		"can_edit": can_edit,
	}

static func _extended_supported_list(supported: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for key: String in EXTENDED_SETTINGS_KEYS:
		if supported.has(key):
			result.append(key)
	return result

static func _has_any_extended_key(option_map: Dictionary) -> bool:
	for key: String in EXTENDED_SETTINGS_KEYS:
		if option_map.has(key):
			return true
	return false

static func _rule_source(room_state: Dictionary) -> Dictionary: return room_state.get("match_options", {}) as Dictionary if room_state.get("match_options", {}) is Dictionary else {}

static func _rule_map_type(room_state: Dictionary, local_rules: Dictionary) -> StringName:
	var raw: Variant = local_rules.get("map_type_id", room_state.get("map_type_id", _rule_source(room_state).get("map_type_id", DEFAULT_MAP_TYPE_ID)))
	return MapArchetypeRegistry.normalize(StringName(String(raw)))

static func _rule_starting_age(room_state: Dictionary, local_rules: Dictionary) -> StringName:
	var raw: Variant = local_rules.get("starting_age_id", room_state.get("starting_age_id", _rule_source(room_state).get("starting_age_id", String(DEFAULT_STARTING_AGE_ID))))
	return GameSettings.normalize_starting_age_id(raw)

static func _rule_starting_resources(room_state: Dictionary, local_rules: Dictionary) -> float:
	var raw: Variant = local_rules.get("starting_resources_multiplier", room_state.get("starting_resources_multiplier", _rule_source(room_state).get("starting_resources_multiplier", GameSettings.STARTING_RESOURCES_DEFAULT_MULTIPLIER)))
	return GameSettings.normalize_starting_resources_multiplier(raw)

static func _rule_bool(room_state: Dictionary, local_rules: Dictionary, key: String) -> bool:
	var default_value: bool = bool(RULE_TOGGLE_DEFAULTS.get(key, false))
	if local_rules.has(key): return bool(local_rules[key])
	if room_state.has(key): return bool(room_state[key])
	return bool(_rule_source(room_state).get(key, default_value))

static func _rule_int(
	room_state: Dictionary, local_rules: Dictionary, key: String, default_value: int, minimum: int, maximum: int
) -> int:
	var raw: Variant = null
	if local_rules.has(key):
		raw = local_rules[key]
	elif room_state.has(key):
		raw = room_state[key]
	else:
		raw = _rule_source(room_state).get(key, default_value)
	return clampi(_to_int(raw, default_value), minimum, maximum)

static func _build_host_controls(
	room_state: Dictionary, roster: MatchRoster, host: bool, can_edit: bool,
	supported: Array[String], active_count: int
) -> Dictionary:
	var size_options: Array[Dictionary] = []
	for size_id: StringName in MapSizePreset.all_ids():
		var capacity: int = MapSizePreset.get_capacity(size_id)
		var blocked: String = _size_blocked_reason(roster, size_id)
		size_options.append({
			"id": String(size_id), "label": MapSizePreset.get_label(size_id),
			"short_label": MapSizePreset.get_short_label(size_id), "capacity": capacity,
			"selected": roster.size_id == size_id, "disabled": not can_edit or not blocked.is_empty(),
			"blocked_reason": blocked,
		})
	var team_modes: Array[Dictionary] = []
	for mode_id: StringName in TEAM_MODE_ORDER:
		var valid: bool = mode_id == MatchRoster.TEAM_MODE_AUTO or MatchRoster.is_team_mode_valid_for_count(mode_id, maxi(active_count, 1))
		var reason: String = "" if valid else _team_mode_blocked_reason(mode_id, maxi(active_count, 1))
		team_modes.append({
			"id": String(mode_id), "label": team_mode_label(String(mode_id)),
			"selected": roster.team_mode == mode_id, "disabled": not can_edit or not valid,
			"blocked_reason": reason,
		})
	var open_count: int = _open_within_capacity(roster)
	return {
		"enabled": host,
		"can_edit": can_edit,
		"read_only_text": "Host controls" if host else "Read-only — the host sets room settings",
		"size_options": size_options,
		"team_modes": team_modes,
		"can_add_ai": can_edit and open_count > 0,
		"add_ai_blocked_reason": "" if open_count > 0 else "No open seat. Pick a larger map size first.",
		"seed": roster.seed,
		"can_edit_seed": can_edit,
		"can_submit_seed": can_edit,
		"supported_keys": supported.duplicate(),
	}

static func _size_blocked_reason(roster: MatchRoster, size_id: StringName) -> String:
	var capacity: int = MapSizePreset.get_capacity(size_id)
	for index: int in range(capacity, SLOT_COUNT):
		if (roster.slots[index]["kind"] as StringName) == MatchRoster.KIND_HUMAN:
			return "Seat %d is occupied by a human player." % (index + 1)
	return ""

static func _team_mode_blocked_reason(mode_id: StringName, active_count: int) -> String:
	match mode_id:
		MatchRoster.TEAM_MODE_THREE:
			return "3 Teams needs at least 3 active players."
		MatchRoster.TEAM_MODE_FOUR:
			return "4 Teams needs at least 4 active players."
	return "This team mode needs more active players."

## Mirrors RoomRosterSupport.is_startable / is_ready_to_start for UI hints.
## Returns {structure_ok, all_ready, ready_humans, human_total, open_slots,
## can_start, start_disabled_reason, hint, tone, waiting_names}.
static func compute_start(room_state: Dictionary, local_peer_id: int, local_slot: int) -> Dictionary:
	if room_state.is_empty():
		return _start_result(false, false, 0, 0, 0, false, EMPTY_ROOM_TEXT, "muted", [])
	var state_name: String = String(room_state.get("state", &"waiting"))
	var roster: MatchRoster = MatchRoster.from_dict(room_state.get("roster", {}) as Dictionary)
	var host: bool = is_host(room_state, local_peer_id)
	var capacity: int = roster.get_capacity()
	var open_slots: int = _open_within_capacity(roster)
	var humans: Array[int] = roster.get_human_player_ids()
	var human_total: int = humans.size()
	var ready_humans: int = 0
	var waiting_names: Array[String] = []
	var structure_reasons: Array[String] = []
	for player_id: int in humans:
		var slot: Dictionary = roster.slots[player_id - 1]
		if bool(slot.get("ready", false)):
			ready_humans += 1
		else:
			var player_name: String = String(slot.get("name", "")).strip_edges()
			if player_name.is_empty():
				player_name = "Player %d" % player_id
			waiting_names.append(player_name)
	if open_slots > 0:
		structure_reasons.append("1 open seat must be filled or closed." if open_slots == 1 else "%d open seats must be filled or closed." % open_slots)
	if roster.get_player_count() < MIN_PLAYERS:
		structure_reasons.append("At least 2 players are required.")
	if roster.team_mode != MatchRoster.TEAM_MODE_AUTO and not MatchRoster.is_team_mode_valid_for_count(roster.team_mode, roster.get_player_count()):
		structure_reasons.append(_team_mode_blocked_reason(roster.team_mode, roster.get_player_count()))
	for error_text: String in roster.validate():
		var humanized: String = humanize_roster_issue(error_text)
		if not humanized.is_empty() and not structure_reasons.has(humanized):
			structure_reasons.append(humanized)
	for entry: Variant in room_state.get("players", []) as Array:
		if not (entry is Dictionary):
			continue
		var player: Dictionary = entry as Dictionary
		if bool(player.get("is_ai", false)) or bool(player.get("connected", true)):
			continue
		var name_text: String = String(player.get("name", "A player"))
		structure_reasons.append("Waiting for %s to reconnect." % name_text)
	# A human seat present in the roster without a connected player entry.
	for player_id: int in humans:
		if _find_player(room_state, player_id).is_empty():
			structure_reasons.append("Waiting for Player %d to reconnect." % player_id)
	if state_name == "in_match":
		var in_match_result: Dictionary = _start_result(false, false, ready_humans, human_total, open_slots, false, "Match in progress.", "muted", waiting_names)
		in_match_result["start_disabled_reason"] = "Match in progress."
		return in_match_result
	var structure_ok: bool = structure_reasons.is_empty()
	var all_ready: bool = structure_ok and human_total > 0 and ready_humans >= human_total
	var local_human: bool = local_slot > 0 and local_slot <= capacity and (roster.slots[local_slot - 1]["kind"] as StringName) == MatchRoster.KIND_HUMAN
	var local_ready: bool = local_human and bool(roster.slots[local_slot - 1]["ready"])
	var can_start: bool = host and structure_ok and not local_ready and human_total > 0
	var disabled_reason: String = ""
	if not host:
		disabled_reason = "Only the host can start the match."
	elif not structure_ok:
		disabled_reason = structure_reasons[0]
	elif local_ready:
		disabled_reason = "You are ready — waiting for the other players." if not all_ready else "All players ready — starting the match."
	elif local_slot <= 0:
		disabled_reason = "You are not seated in this room."
	var hint: String = ""
	var tone: String = "muted"
	if state_name == "in_match":
		hint = "Match in progress."
	elif not structure_ok:
		hint = structure_reasons[0]
		tone = "warn"
	elif all_ready:
		hint = "All players ready — starting the match."
		tone = "ok"
	elif ready_humans == 0:
		hint = LobbyUxHelpers.idle_hint(host, state_name)
	elif waiting_names.size() > 0:
		hint = "Waiting for %s to ready up." % ", ".join(PackedStringArray(waiting_names))
		tone = "muted"
	else:
		hint = "Ready up for the next match." if state_name == "finished" else "Ready check in progress."
	return {
		"structure_ok": structure_ok,
		"all_ready": all_ready,
		"ready_humans": ready_humans,
		"human_total": human_total,
		"open_slots": open_slots,
		"can_start": can_start,
		"start_disabled_reason": disabled_reason,
		"hint": hint,
		"tone": tone,
		"waiting_names": waiting_names,
		"local_ready": local_ready,
	}

static func _start_result(
	structure_ok: bool, all_ready: bool, ready_humans: int, human_total: int, open_slots: int,
	can_start: bool, hint: String, tone: String, waiting_names: Array[String]
) -> Dictionary:
	return {
		"structure_ok": structure_ok, "all_ready": all_ready, "ready_humans": ready_humans, "human_total": human_total,
		"open_slots": open_slots, "can_start": can_start, "start_disabled_reason": "" if structure_ok else hint,
		"hint": hint, "tone": tone, "waiting_names": waiting_names, "local_ready": false,
	}

static func _count_ready_humans(roster: MatchRoster) -> int:
	var count: int = 0
	for player_id: int in roster.get_human_player_ids():
		if bool(roster.slots[player_id - 1].get("ready", false)):
			count += 1
	return count

static func _open_within_capacity(roster: MatchRoster) -> int:
	var count: int = 0
	for index: int in range(roster.get_capacity()):
		if (roster.slots[index]["kind"] as StringName) == MatchRoster.KIND_OPEN:
			count += 1
	return count

static func _find_player(room_state: Dictionary, slot: int) -> Dictionary:
	for entry: Variant in room_state.get("players", []) as Array:
		if entry is Dictionary and int((entry as Dictionary).get("slot", 0)) == slot:
			return entry as Dictionary
	return {}

static func _to_int(raw: Variant, fallback: int) -> int:
	return int(raw) if raw is int or raw is float else (String(raw).to_int() if raw is String and String(raw).is_valid_int() else fallback)

## Friendly text for a MatchRoster.validate()/validate_for_start() issue, or ""
## when the issue is a readiness-only message handled elsewhere.
static func humanize_roster_issue(issue: String) -> String:
	var text: String = issue.strip_edges()
	if text.is_empty() or (text.begins_with("human player ") and text.ends_with(" is not ready.")):
		return ""
	if text.begins_with("slot ") and text.ends_with(" is still open."):
		return "Slot %s is still open — fill it with a player or AI, or close it." % text.trim_prefix("slot ").trim_suffix(" is still open.")
	if text.begins_with("team mode "):
		if text.begins_with("team mode three_teams"):
			return "3 Teams needs at least 3 active players."
		if text.begins_with("team mode four_teams"):
			return "4 Teams needs at least 4 active players."
		return "The selected team mode needs more active players."
	match text:
		"roster needs at least 2 active players.":
			return "At least 2 players are required."
		"roster needs at least one human player.":
			return "At least one human player is required."
		"player 1 must be an active human slot.":
			return "Slot 1 must be a human host."
	if text.begins_with("active player count must not exceed capacity"):
		return "The map size cannot hold every seated player."
	if text.begins_with("human slot ") and text.ends_with(" needs a positive peer id."):
		return "A human seat is missing its connection."
	if text.begins_with("size_id must be"):
		return "The map size is not valid."
	if text.begins_with("AI slot "):
		return "An AI seat has an invalid owner."
	if text.contains("unknown nation") or text.contains("invalid kind") or text.contains("active beyond capacity"):
		return "A seat is not valid for the current map size."
	return text.substr(0, 1).to_upper() + text.substr(1)

## Friendly text for a server error code, with optional raw server message.
static func humanize_error(code: StringName, fallback: String = "") -> String:
	if ERROR_TEXT.has(code):
		return String(ERROR_TEXT[code])
	if not fallback.strip_edges().is_empty():
		return fallback.strip_edges()
	return "The server rejected the request."

# --- Settings requests ---------------------------------------------------------

## Parses a seed text field. Returns -1 for invalid input (non-digits, empty or
## out of the 0..MAX_SEED range).
static func parse_seed_text(text: String) -> int:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty() or trimmed.length() > MAX_SEED_TEXT_LENGTH:
		return -1
	for index: int in range(trimmed.length()):
		var code: int = trimmed.unicode_at(index)
		if code < 48 or code > 57:
			return -1
	var value: int = trimmed.to_int()
	if value < 0 or value > MatchRoster.MAX_SEED:
		return -1
	return value

static func sanitize_seed(value: int) -> int:
	return clampi(value, 0, MatchRoster.MAX_SEED)

static func random_seed_value(rng: RandomNumberGenerator = null) -> int:
	var generator: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		generator.randomize()
	return generator.randi_range(0, MatchRoster.MAX_SEED)

## Builds a sanitized room-settings request for one semantic lobby action.
## Returns {ok, patch, unsupported: Array[String], error}. Server-supported keys
## always land in `patch`; extended keys land in `patch` only when listed in
## [param supported_keys] (defaults to SERVER_SETTINGS_KEYS) and otherwise are
## reported in `unsupported` so the UI can keep them as local preferences.
static func build_settings_request(
	room_state: Dictionary, action: StringName, args: Dictionary, supported_keys: Array = []
) -> Dictionary:
	var supported: Array = supported_keys if not supported_keys.is_empty() else supported_settings_keys(room_state)
	var roster: MatchRoster = MatchRoster.from_dict(room_state.get("roster", {}) as Dictionary)
	match action:
		&"map_size":
			return _request_map_size(room_state, roster, StringName(String(args.get("size_id", ""))))
		&"team_mode":
			return _request_team_mode(roster, StringName(String(args.get("mode", ""))))
		&"seed":
			return _request_seed(args.get("seed", null))
		&"cycle_team", &"set_team", &"nation", &"remove_ai", &"seat_open":
			var value: Variant = args.get("team_id", args.get("nation_id", args.get("open", null)))
			return _request_slot_action(roster, action, _to_int(args.get("slot", 0), 0), value)
		&"add_ai":
			return _request_add_ai(roster, _to_int(args.get("slot", 0), 0))
		&"map_type":
			return _request_extended(supported, "map_type_id", _sanitize_map_type(args.get("map_type_id", null)))
		&"starting_age":
			return _request_extended(supported, "starting_age_id", _sanitize_starting_age(args.get("starting_age_id", null)))
		&"starting_resources":
			return _request_extended(supported, "starting_resources_multiplier", _sanitize_starting_resources(args.get("starting_resources_multiplier", null)))
		&"rule":
			return _request_rule(supported, String(args.get("key", "")), args.get("value", null))
		&"territory_config":
			return _request_territory_config(supported, args)
	return _request_error("Unknown settings action.")

static func _request_map_size(room_state: Dictionary, roster: MatchRoster, size_id: StringName) -> Dictionary:
	if not MapSizePreset.is_valid_size_id(size_id):
		return _request_error("Choose a valid map size.")
	var blocked: String = _size_blocked_reason(roster, size_id)
	if not blocked.is_empty():
		return _request_error(blocked)
	if String(room_state.get("state", &"waiting")) == "in_match":
		return _request_error("Settings cannot change while a match is in progress.")
	return _request_ok({"map_size": String(size_id)})

static func _request_team_mode(roster: MatchRoster, mode: StringName) -> Dictionary:
	if not MatchRoster.TEAM_MODES.has(mode):
		return _request_error("Choose a valid team mode.")
	if mode != MatchRoster.TEAM_MODE_AUTO and not MatchRoster.is_team_mode_valid_for_count(mode, roster.get_player_count()):
		return _request_error(_team_mode_blocked_reason(mode, roster.get_player_count()))
	return _request_ok({"team_mode": String(mode)})

static func _request_seed(raw: Variant) -> Dictionary:
	if (typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT) or int(raw) < 0 or int(raw) > MatchRoster.MAX_SEED:
		return _request_error("Seed must be a whole number from 0 to %d." % MatchRoster.MAX_SEED)
	return _request_ok({"seed": int(raw)})

static func _request_slot_action(roster: MatchRoster, action: StringName, slot: int, arg: Variant) -> Dictionary:
	if slot < 1 or slot > roster.get_capacity():
		return _request_error("That seat is outside the current map size.")
	var kind: StringName = roster.slots[slot - 1]["kind"] as StringName
	match action:
		&"cycle_team":
			return _request_ok({"cycle_team": slot}) if roster.is_active(slot) else _request_error("That seat cannot change teams.")
		&"set_team":
			var team_id: int = _to_int(arg, 0)
			if not roster.is_active(slot):
				return _request_error("That seat cannot change teams.")
			if team_id < MatchRoster.MIN_TEAM_ID or team_id > MatchRoster.MAX_TEAM_ID:
				return _request_error("Team must be between 1 and %d." % MatchRoster.MAX_TEAM_ID)
			return _request_ok({"slots": {slot: {"team_id": team_id}}})
		&"nation":
			if not roster.is_active(slot):
				return _request_error("That seat cannot change nations.")
			var choice: StringName = NationRegistry.normalize_choice(arg)
			if choice == &"":
				return _request_error("Choose a nation from the list.")
			return _request_ok({"slots": {slot: {"nation_id": "random" if choice == NationRegistry.RANDOM_CHOICE else String(choice)}}})
		&"remove_ai":
			return _request_ok({"remove_ai": slot}) if kind == MatchRoster.KIND_AI else _request_error("Only an AI seat can be removed.")
		&"seat_open":
			var open: bool = bool(arg)
			if kind == MatchRoster.KIND_HUMAN:
				return _request_error("A human seat cannot be opened or closed.")
			var desired: StringName = MatchRoster.KIND_OPEN if open else MatchRoster.KIND_CLOSED
			if kind == desired:
				return _request_error("That seat is already %s." % ("open" if open else "closed"))
			return _request_ok({"slots": {slot: {"kind": String(desired)}}})
	return _request_error("Unknown settings action.")

static func _request_add_ai(roster: MatchRoster, slot: int = 0) -> Dictionary:
	if slot > 0:
		if slot > roster.get_capacity() or (roster.slots[slot - 1]["kind"] as StringName) != MatchRoster.KIND_OPEN:
			return _request_error("Pick an open seat for the AI commander.")
		return _request_ok({"slots": {slot: {"kind": "ai"}}})
	if _open_within_capacity(roster) <= 0:
		return _request_error("No open seat. Pick a larger map size first.")
	return _request_ok({"add_ai": true})

static func _request_extended(supported: Array, key: String, value: Variant) -> Dictionary:
	if value == null:
		return _request_error("That value is not valid for %s." % key)
	if not supported.has(key):
		var unsupported: Array[String] = [key]
		return {"ok": true, "patch": {}, "unsupported": unsupported, "error": ""}
	return _request_ok({key: value})

static func _request_rule(supported: Array, key: String, value: Variant) -> Dictionary:
	if not RULE_TOGGLE_KEYS.has(key):
		return _request_error("Unknown match rule.")
	if typeof(value) != TYPE_BOOL:
		return _request_error("Match rules are on or off.")
	return _request_extended(supported, key, value)

## Matches are unlimited: only the score target is sent; any legacy
## match_time_limit_seconds argument is ignored (the server coerces stored
## compatibility keys to the 0.0 unlimited sentinel).
static func _request_territory_config(supported: Array, args: Dictionary) -> Dictionary:
	var patch: Dictionary = {}
	var unsupported: Array[String] = []
	var score_raw: Variant = args.get("score_target", DEFAULT_SCORE_TARGET)
	var score_target: int = clampi(_to_int(score_raw, DEFAULT_SCORE_TARGET), MIN_SCORE_TARGET, MAX_SCORE_TARGET)
	if supported.has("score_target"): patch["score_target"] = score_target
	else: unsupported.append("score_target")
	return {"ok": true, "patch": patch, "unsupported": unsupported, "error": ""}

static func _sanitize_map_type(raw: Variant) -> Variant:
	if not (raw is String or raw is StringName):
		return null
	var candidate: StringName = StringName(String(raw).strip_edges().to_lower())
	if String(candidate).is_empty() or not MapArchetypeRegistry.is_valid_id(candidate):
		return null
	return String(MapArchetypeRegistry.normalize(candidate))

static func _sanitize_starting_age(raw: Variant) -> Variant:
	return String(GameSettings.normalize_starting_age_id(raw)) if (raw is String or raw is StringName) and GameSettings.is_valid_starting_age_id(raw) else null

static func _sanitize_starting_resources(raw: Variant) -> Variant: return float(GameSettings.normalize_starting_resources_multiplier(raw)) if GameSettings.is_valid_starting_resources_multiplier(raw) else null

static func _request_ok(patch: Dictionary) -> Dictionary:
	return {"ok": true, "patch": patch, "unsupported": [] as Array[String], "error": ""}

static func _request_error(message: String) -> Dictionary:
	return {"ok": false, "patch": {}, "unsupported": [] as Array[String], "error": message}

## Drops local rule overrides that the server has started echoing back.
static func reconcile_local_rules(local_rules: Dictionary, room_state: Dictionary) -> Dictionary:
	var source: Dictionary = _rule_source(room_state)
	var cleaned: Dictionary = local_rules.duplicate(true)
	for key: String in cleaned.keys():
		if room_state.has(key) or source.has(key):
			cleaned.erase(key)
	return cleaned

# --- Small shared helpers ------------------------------------------------------

## Local spam guard: true while [param now_ms] is still inside the cooldown
## window after [param last_ms].
static func is_rate_limited(last_ms: int, now_ms: int, min_interval_ms: int) -> bool:
	if last_ms <= 0:
		return false
	return now_ms >= last_ms and (now_ms - last_ms) < min_interval_ms

## Bounded, single-line chat text for lobby input previews and tests.
static func sanitize_chat_text(raw: String) -> String:
	return LobbyUxHelpers.sanitize_chat_text(raw)
## Renders one sanitized chat entry as a single log line, "" when malformed.
static func format_chat_line(entry: Dictionary) -> String:
	return LobbyUxHelpers.format_chat_line(entry)
