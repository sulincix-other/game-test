class_name ServerBrowserLobbyActions
extends RefCounted
## Pure helpers for [ServerBrowser]: skirmish-room classification, room-row
## copy/button state and skirmish-lobby launch-field validation.

const PORT_MIN: int = 1024
const PORT_MAX: int = 65535
const LOBBY_SCENE_PATH: String = "res://scenes/menus/skirmish_lobby.tscn"
const FILTER_MODES: Array[String] = ["all", "joinable", "skirmish", "duel"]


## True when a room summary needs the 8-seat lobby instead of the inline duel
## flow (mode badge, capacity above 2 or any non-duel map size).
static func is_skirmish_summary(summary: Dictionary) -> bool:
	if summary.is_empty():
		return false
	if String(summary.get("mode", "duel")) == "skirmish":
		return true
	if int(summary.get("max_players", 2)) > 2:
		return true
	var size_id: String = String(summary.get("size_id", "duel"))
	return not size_id.is_empty() and size_id != "duel"


static func room_state_text(state_name: StringName) -> String:
	if state_name == &"in_match":
		return "In match"
	if state_name == &"finished":
		return "Rematch"
	return "Waiting"


static func room_detail_text(summary: Dictionary, state_text: String) -> String:
	var mode_text: String = "Skirmish" if is_skirmish_summary(summary) else "Duel"
	var detail: String = "%s · %d/%d players · %s" % [
		mode_text, int(summary.get("player_count", 0)), int(summary.get("max_players", 2)), state_text,
	]
	var names: Array = summary.get("player_names", []) as Array
	var names_text: String = ", ".join(PackedStringArray(names))
	return detail + ("  —  %s" % names_text) if not names_text.is_empty() else detail


static func room_button_text(summary: Dictionary) -> String:
	var state_name: StringName = summary.get("state", &"waiting") as StringName
	if state_name == &"in_match":
		return "In match"
	if room_button_disabled(summary):
		return "Full"
	return "Open Lobby" if is_skirmish_summary(summary) else "Join"


static func room_button_disabled(summary: Dictionary) -> bool:
	var state_name: StringName = summary.get("state", &"waiting") as StringName
	if state_name == &"in_match":
		return true
	return int(summary.get("player_count", 0)) >= int(summary.get("max_players", 2))


## Human label for a room-list filter mode id.
static func filter_mode_label(mode: String) -> String:
	match mode:
		"joinable":
			return "Joinable"
		"skirmish":
			return "Skirmish"
		"duel":
			return "Duel"
	return "All rooms"


## Filters room summaries by a case-insensitive multi-token query (room name,
## room id, player names, mode or state text) and a mode filter. Malformed
## summaries and entries without a room id are skipped. Returns copies.
static func filter_rooms(rooms: Array, query: String, mode: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var tokens: Array[String] = _query_tokens(query)
	var normalized_mode: String = mode if FILTER_MODES.has(mode) else "all"
	for raw: Variant in rooms:
		if not (raw is Dictionary):
			continue
		var summary: Dictionary = raw as Dictionary
		if String(summary.get("room_id", "")).strip_edges().is_empty():
			continue
		if not _matches_mode(summary, normalized_mode):
			continue
		if not _matches_query(summary, tokens):
			continue
		result.append(summary.duplicate(true))
	return result


static func is_filtered(query: String, mode: String) -> bool:
	return not query.strip_edges().is_empty() or (mode != "all" and FILTER_MODES.has(mode))


static func count_joinable(rooms: Array) -> int:
	var count: int = 0
	for raw: Variant in rooms:
		if not (raw is Dictionary):
			continue
		var summary: Dictionary = raw as Dictionary
		if String(summary.get("room_id", "")).strip_edges().is_empty():
			continue
		if not room_button_disabled(summary):
			count += 1
	return count


## Room-list count caption, e.g. "3 rooms · 2 joinable" or "1 of 4 rooms · 1 joinable".
static func filter_summary_text(total: int, shown: int, joinable_shown: int, filtered: bool) -> String:
	if total <= 0:
		return "No rooms listed"
	var room_word: String = "room" if total == 1 else "rooms"
	if filtered:
		return "%d of %d %s · %d joinable" % [shown, total, room_word, joinable_shown]
	return "%d %s · %d joinable" % [total, room_word, joinable_shown]


## Empty-state copy for the room list. Empty string means rows are visible.
static func empty_state_text(
	connected: bool, connecting: bool, total: int, shown: int, filtered: bool
) -> String:
	if connecting:
		return "Connecting to the server."
	if not connected:
		return "Connect to a server to see open rooms."
	if total <= 0:
		return "No open rooms on this server. Create a room below."
	if shown <= 0 and filtered:
		return "No rooms match your filter. Clear the filter to see all rooms."
	if shown <= 0:
		return "No open rooms on this server. Create a room below."
	return ""


## Quick Match target plan: prefer joinable skirmish rooms in waiting state,
## then any joinable skirmish room, then waiting/joinable duel rooms. Falls back
## to creating a skirmish room when nothing can be joined.
static func quick_match_plan(rooms: Array) -> Dictionary:
	var best: Dictionary = {}
	var best_score: int = -1
	for raw: Variant in rooms:
		if not (raw is Dictionary):
			continue
		var summary: Dictionary = raw as Dictionary
		if String(summary.get("room_id", "")).strip_edges().is_empty():
			continue
		if room_button_disabled(summary):
			continue
		var skirmish: bool = is_skirmish_summary(summary)
		var waiting: bool = (summary.get("state", &"waiting") as StringName) == &"waiting"
		var score: int = (2 if skirmish else 0) + (1 if waiting else 0)
		if score > best_score:
			best_score = score
			best = summary
	if best.is_empty():
		return {"action": "create", "room_id": "", "room_name": ""}
	return {
		"action": "join_skirmish" if is_skirmish_summary(best) else "join_duel",
		"room_id": String(best.get("room_id", "")),
		"room_name": String(best.get("name", "")),
	}


static func quick_match_tooltip(connected: bool, in_room: bool) -> String:
	if in_room:
		return "Leave the room before quick match."
	if not connected:
		return "Connect to the server first."
	return "Join the first open skirmish room, or create one when none is open."


static func _query_tokens(query: String) -> Array[String]:
	var tokens: Array[String] = []
	for raw: String in query.strip_edges().to_lower().split(" ", false):
		tokens.append(raw)
	return tokens


static func _matches_mode(summary: Dictionary, mode: String) -> bool:
	match mode:
		"joinable":
			return not room_button_disabled(summary)
		"skirmish":
			return is_skirmish_summary(summary)
		"duel":
			return not is_skirmish_summary(summary)
	return true


static func _matches_query(summary: Dictionary, tokens: Array[String]) -> bool:
	if tokens.is_empty():
		return true
	var haystack: String = _summary_haystack(summary)
	for token: String in tokens:
		if not haystack.contains(token):
			return false
	return true


static func _summary_haystack(summary: Dictionary) -> String:
	var parts: Array[String] = [
		String(summary.get("name", "")), String(summary.get("room_id", "")),
		"skirmish" if is_skirmish_summary(summary) else "duel",
		room_state_text(summary.get("state", &"waiting") as StringName),
	]
	var names: Array = summary.get("player_names", []) as Array
	for raw_name: Variant in names:
		parts.append(String(raw_name))
	return " ".join(PackedStringArray(parts)).to_lower()


## Connection status line for a [DedicatedRoomClient.Phase] int value.
static func status_text_for(
	phase: int, address: String, port: int, server_name: String, player_name: String, last_error: String
) -> String:
	match phase:
		DedicatedRoomClient.Phase.DISCONNECTED:
			return "Not connected."
		DedicatedRoomClient.Phase.CONNECTING:
			return "Connecting to %s:%d" % [address, port]
		DedicatedRoomClient.Phase.CONNECTED:
			return "Connected — loading rooms"
		DedicatedRoomClient.Phase.IN_LOBBY, DedicatedRoomClient.Phase.IN_ROOM:
			return "Connected to %s as %s." % [server_name, player_name]
		DedicatedRoomClient.Phase.IN_MATCH:
			return "Starting the match"
		DedicatedRoomClient.Phase.MATCH_OVER:
			return "Match finished."
		DedicatedRoomClient.Phase.FAILED:
			return last_error
	return "Not connected."


static func find_player_by_slot(players: Array, slot: int) -> Dictionary:
	for entry: Variant in players:
		if entry is Dictionary and int((entry as Dictionary).get("slot", 0)) == slot:
			return entry as Dictionary
	return {}


static func room_has_slot(room_state: Dictionary, slot: int) -> bool:
	if room_state.is_empty():
		return false
	return not find_player_by_slot(room_state.get("players", []) as Array, slot).is_empty()


## Strict port parser: whole number 1024..65535, otherwise -1.
static func parse_port(raw: String) -> int:
	var trimmed: String = raw.strip_edges()
	if trimmed.is_empty() or trimmed.length() > 5:
		return -1
	for index: int in range(trimmed.length()):
		var code: int = trimmed.unicode_at(index)
		if code < 48 or code > 57:
			return -1
	var port: int = trimmed.to_int()
	return port if port >= PORT_MIN and port <= PORT_MAX else -1


## Validates the server-browser connection fields before handing off to the
## lobby scene. Returns {ok, error, address, port, player_name}.
static func validate_launch_fields(address_raw: String, port_text: String, player_name_raw: String) -> Dictionary:
	var address: String = address_raw.strip_edges()
	var port: int = parse_port(port_text)
	if address.is_empty():
		return {"ok": false, "error": "Enter the server address (for example 127.0.0.1).", "address": "", "port": -1, "player_name": ""}
	if port < 0:
		return {"ok": false, "error": "Port must be a whole number between %d and %d." % [PORT_MIN, PORT_MAX], "address": address, "port": -1, "player_name": ""}
	return {
		"ok": true, "error": "", "address": address, "port": port,
		"player_name": DedicatedServerBridge.sanitize_display_name(player_name_raw),
	}
