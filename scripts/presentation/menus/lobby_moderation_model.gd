class_name LobbyModerationModel
extends RefCounted
## Pure view helpers for host moderation controls in the online skirmish lobby
## ([SkirmishLobby]): per-seat Kick / Transfer Host visibility, enabled state,
## tooltips and request validation/sending. The server stays authoritative
## ([RoomRegistry.kick_player]/[transfer_host]); this model only makes the
## client-side intent matrix deterministic and unit-testable without rendering.

const ACTION_KICK: StringName = &"kick"
const ACTION_TRANSFER: StringName = &"transfer"
const KICK_TEXT: String = "Kick"
const TRANSFER_TEXT: String = "Transfer"
const KICK_TOOLTIP_READY: String = "Remove this player from the room and free their seat."
const KICK_TOOLTIP_IN_MATCH: String = "Players cannot be removed while a match is in progress."
const KICK_TOOLTIP_NOT_HOST: String = "Only the host can remove players."
const KICK_TOOLTIP_INVALID: String = "Only another seated human player can be removed."
const TRANSFER_TOOLTIP_READY: String = "Make this player the room host."
const TRANSFER_TOOLTIP_IN_MATCH: String = "Host cannot be transferred while a match is in progress."
const TRANSFER_TOOLTIP_NOT_HOST: String = "Only the host can transfer host."
const TRANSFER_TOOLTIP_INVALID: String = "Pick another seated human player to transfer host to."


## Moderation capability matrix for one seat row. Returns
## {show_moderation, can_kick, kick_tooltip, can_transfer_host, transfer_tooltip}.
## Only the current host sees the buttons, and only on another seated human
## (non-host, non-local); they are disabled while a match is running.
static func slot_actions(
	room_state: Dictionary, slot: int, kind: String, peer_id: int,
	local_peer_id: int, local_slot: int
) -> Dictionary:
	var room_empty: bool = room_state.is_empty()
	var state_name: String = String(room_state.get("state", &"waiting")) if not room_empty else "empty"
	var host: bool = not room_empty and LobbyRosterModel.is_host(room_state, local_peer_id)
	var is_self: bool = peer_id == local_peer_id or (local_slot > 0 and slot == local_slot)
	var is_host_slot: bool = kind == "human" and peer_id > 0 and _peer_is_host(room_state, peer_id)
	var target_ok: bool = kind == "human" and peer_id > 0 and not is_host_slot and not is_self
	var state_ok: bool = state_name != "in_match" and state_name != "empty"
	var show: bool = host and kind == "human" and peer_id > 0 and not is_host_slot and not is_self
	var can_kick: bool = host and target_ok and state_ok
	var can_transfer: bool = host and target_ok and state_ok
	return {
		"show_moderation": show,
		"can_kick": can_kick,
		"kick_tooltip": KICK_TOOLTIP_READY if can_kick else _disabled_tooltip(false, host, target_ok, state_ok, is_self),
		"can_transfer_host": can_transfer,
		"transfer_tooltip": TRANSFER_TOOLTIP_READY if can_transfer else _disabled_tooltip(true, host, target_ok, state_ok, is_self),
	}


static func _disabled_tooltip(transfer: bool, host: bool, target_ok: bool, state_ok: bool, is_self: bool) -> String:
	if not host:
		return TRANSFER_TOOLTIP_NOT_HOST if transfer else KICK_TOOLTIP_NOT_HOST
	if not state_ok:
		return TRANSFER_TOOLTIP_IN_MATCH if transfer else KICK_TOOLTIP_IN_MATCH
	return TRANSFER_TOOLTIP_INVALID if transfer else KICK_TOOLTIP_INVALID


static func _peer_is_host(room_state: Dictionary, peer_id: int) -> bool:
	var host_peer: int = int(room_state.get("host_peer_id", room_state.get("owner_peer_id", 0)))
	return host_peer > 0 and host_peer == peer_id


## Validates a moderation intent against the current view/room state before any
## request is sent. Returns {ok, error, message}. [param action] is
## [constant ACTION_KICK] or [constant ACTION_TRANSFER]; [param target_slot] is
## the 1-based seat slot the host clicked.
static func validate_action(view: Dictionary, room_state: Dictionary, action: StringName, target_slot: int) -> Dictionary:
	if room_state.is_empty() or bool(view.get("empty", true)):
		return {"ok": false, "error": &"not_in_room", "message": "You are not in a room."}
	if not bool(view.get("is_host", false)):
		return {"ok": false, "error": &"not_host", "message": "Only the host can manage players."}
	if String(room_state.get("state", &"waiting")) == "in_match":
		return {"ok": false, "error": &"room_in_match", "message": "Players cannot be managed while a match is in progress."}
	if action != ACTION_KICK and action != ACTION_TRANSFER:
		return {"ok": false, "error": &"invalid_action", "message": "That action is not available."}
	var slots: Array = view.get("slots", []) as Array
	if target_slot < 1 or target_slot > slots.size():
		return {"ok": false, "error": &"invalid_target", "message": LobbyRosterModel.humanize_error(&"invalid_target")}
	var row: Dictionary = slots[target_slot - 1] as Dictionary
	if bool(row.get("is_host", false)):
		if action == ACTION_KICK:
			return {"ok": false, "error": &"cannot_kick_self", "message": LobbyRosterModel.humanize_error(&"cannot_kick_self")}
		return {"ok": false, "error": &"invalid_target", "message": LobbyRosterModel.humanize_error(&"invalid_target")}
	if not bool(row.get("is_human", false)) or bool(row.get("is_local", false)) or int(row.get("peer_id", 0)) <= 0:
		return {"ok": false, "error": &"invalid_target", "message": LobbyRosterModel.humanize_error(&"invalid_target")}
	return {"ok": true, "error": &"", "message": ""}


## Sends the validated intent through the dedicated bridge RPC boundary.
static func send_request(bridge: DedicatedServerBridge, action: StringName, target_slot: int) -> Error:
	if bridge == null:
		return ERR_UNCONFIGURED
	if action == ACTION_KICK:
		return bridge.request_kick_player(target_slot)
	if action == ACTION_TRANSFER:
		return bridge.request_transfer_host(target_slot)
	return ERR_INVALID_PARAMETER


## Local feedback copy after a send attempt. Errors show a local failure notice;
## accepted requests wait for the authoritative room update/server error.
static func result_message(action: StringName, target_slot: int, error: Error) -> Dictionary:
	var is_kick: bool = action == ACTION_KICK
	if error != OK:
		return {
			"ok": false, "is_error": true,
			"message": "Could not remove that player." if is_kick else "Could not transfer host.",
		}
	return {
		"ok": true, "is_error": false,
		"message": ("Removal request sent for seat %d." % target_slot) if is_kick else ("Host transfer requested for seat %d." % target_slot),
	}
