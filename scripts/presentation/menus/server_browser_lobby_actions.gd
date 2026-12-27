class_name ServerBrowserLobbyActions
extends RefCounted
## Pure helpers for [ServerBrowser]: skirmish-room classification, room-row
## copy/button state and skirmish-lobby launch-field validation.

const PORT_MIN: int = 1024
const PORT_MAX: int = 65535
const LOBBY_SCENE_PATH: String = "res://scenes/menus/skirmish_lobby.tscn"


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
