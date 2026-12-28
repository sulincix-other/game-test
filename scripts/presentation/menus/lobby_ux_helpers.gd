class_name LobbyUxHelpers
extends RefCounted
## Pure copy/state helpers for lobby UX polish ([SkirmishLobby] widgets).
##
## Keeps launch/empty-state headings, rematch button labels, disabled-reason
## tooltips and the map-type detail line deterministic and unit-testable
## without rendering or transport.

const STATE_WAITING: String = "waiting"
const STATE_FINISHED: String = "finished"
const STATE_IN_MATCH: String = "in_match"

## Visible line under the map type picker: "Label — Description" (or just the
## label when the archetype has no description). Never uses ellipsis.
static func map_type_detail_text(label: String, description: String) -> String:
	var clean_label: String = label.strip_edges()
	var clean_description: String = description.strip_edges()
	if clean_label.is_empty():
		return clean_description
	if clean_description.is_empty():
		return clean_label
	return "%s — %s" % [clean_label, clean_description]

## Header state heading while the lobby has no room state yet. Falls back to
## the model's empty-state text ("Waiting for room state") for kicked/closed
## rooms so existing behaviour is preserved.
static func empty_state_heading(
	launch_pending: bool, launch_action: String, phase_name: String, room_empty: bool
) -> String:
	if not room_empty:
		return ""
	if launch_pending:
		if phase_name == "in_lobby":
			return "Creating room" if launch_action == "create" else "Joining room"
		return "Connecting to server"
	if phase_name == "failed":
		return "Connection failed"
	if phase_name == "disconnected":
		return "Not in a room"
	return "Waiting for room state"

## Footer hint while a create/join launch is still waiting for room state.
static func launch_hint(launch_pending: bool, launch_action: String, phase_name: String) -> String:
	if not launch_pending:
		return ""
	if phase_name == "in_lobby":
		return "Creating the room." if launch_action == "create" else "Joining the room."
	if phase_name == "failed":
		return "Could not connect to the server."
	return "Connecting to the server."

## Ready button label: rematch wording after a finished match, normal otherwise.
static func ready_button_text(ready: bool, state_name: String) -> String:
	if state_name == STATE_FINISHED:
		return "Cancel Rematch Ready" if ready else "Ready for Rematch"
	return "Cancel Ready" if ready else "Ready"

## Host primary action label: "Start Rematch" in a finished room.
static func start_button_text(state_name: String) -> String:
	return "Start Rematch" if state_name == STATE_FINISHED else "Start Match"

## Start button tooltip: disabled reason wins, otherwise state-aware action copy.
static func start_button_tooltip(state_name: String, disabled_reason: String) -> String:
	if not disabled_reason.is_empty():
		return disabled_reason
	if state_name == STATE_FINISHED:
		return "Start the rematch once every seat is filled or closed."
	return "Set ready and start the match once every seat is filled or closed."

## Ready button tooltip with the blocking reason when disabled.
static func ready_button_tooltip(
	can_toggle: bool, present: bool, state_name: String, ready: bool
) -> String:
	if not can_toggle:
		if state_name == STATE_IN_MATCH:
			return "Ready is unavailable while a match is in progress."
		if not present:
			return "Ready is unavailable because you are not seated in this room."
		return "Ready is unavailable right now."
	if state_name == STATE_FINISHED:
		if ready:
			return "Cancel rematch ready."
		return "Ready for the rematch. The rematch starts when every human is ready."
	if ready:
		return "Cancel ready."
	return "Toggle ready. The match starts when every human is ready."

## Short idle roster hint (host/guest) for waiting vs finished rooms.
static func idle_hint(is_host: bool, state_name: String) -> String:
	if state_name == STATE_FINISHED:
		return "Ready up for a rematch." if is_host else "Waiting for the host to ready up for a rematch."
	return "Everyone set — press Ready or Start." if is_host else "Waiting for the host to start the match."

## Leave/back button copy: empty room state always means "back to browser".
static func leave_button_text(in_match: bool, room_empty: bool, confirming: bool) -> String:
	if in_match:
		return "Match in Progress"
	if room_empty:
		return "Back to Browser"
	if confirming:
		return "Confirm Leave"
	return "Leave Room"

## Connection status line for the lobby header (phase names match
## [method DedicatedRoomClient.get_phase_name]).
static func connection_text(
	reconnecting: bool, phase_name: String, address: String, port: int,
	server_label: String, player_name: String, last_error: String
) -> String:
	if reconnecting:
		return "Reconnecting to %s:%d" % [address, port]
	match phase_name:
		"disconnected":
			return "Not connected"
		"connecting":
			return "Connecting to %s:%d" % [address, port]
		"failed":
			return last_error if not last_error.is_empty() else "Connection failed"
		_:
			var label: String = server_label.strip_edges()
			if label.is_empty():
				label = "Dedicated Server"
			return "%s  ·  %s:%d  ·  %s" % [label, address, port, player_name]


## Leave/back button tooltip matching the active action.
static func leave_button_tooltip(room_empty: bool, confirming: bool) -> String:
	if room_empty:
		return "Back to Browser (Esc)."
	if confirming:
		return "Press again to leave the room, or Esc to leave now."
	return "Leave the room. Esc leaves immediately."

## Bounded, single-line chat text for lobby input previews and tests. Mirrors
## ChatPolicy.sanitize_text (trim, strip control characters, cap length).
static func sanitize_chat_text(raw: String) -> String:
	var cleaned: String = ""
	for index: int in range(raw.length()):
		var code: int = raw.unicode_at(index)
		if code < 32 or code == 127:
			cleaned += " "
		else:
			cleaned += raw[index]
	cleaned = cleaned.strip_edges().substr(0, ChatPolicy.MAX_MESSAGE_LENGTH).strip_edges()
	return cleaned


## Renders one sanitized chat entry as a single log line, "" when malformed.
static func format_chat_line(entry: Dictionary) -> String:
	return ChatPolicy.format_line(entry)
