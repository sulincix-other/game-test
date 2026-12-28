extends "res://tests/framework/test_case.gd"
## Pure unit tests for LobbyUxHelpers (lobby copy, rematch labels, tooltips,
## launch/empty-state headings and map-type detail line).


func test_map_type_detail_and_empty_state_copy() -> void:
	assert_eq(LobbyUxHelpers.map_type_detail_text("Island", "Shared island."), "Island — Shared island.")
	assert_eq(LobbyUxHelpers.map_type_detail_text("Island", "  "), "Island")
	assert_eq(LobbyUxHelpers.map_type_detail_text("", "Only description."), "Only description.")
	assert_eq(LobbyUxHelpers.map_type_detail_text("", ""), "")
	# Empty-state heading: launch progress, failures, disconnected vs kicked/closed room.
	assert_eq(LobbyUxHelpers.empty_state_heading(true, "create", "connecting", true), "Connecting to server")
	assert_eq(LobbyUxHelpers.empty_state_heading(true, "create", "in_lobby", true), "Creating room")
	assert_eq(LobbyUxHelpers.empty_state_heading(true, "join", "in_lobby", true), "Joining room")
	assert_eq(LobbyUxHelpers.empty_state_heading(false, "join", "failed", true), "Connection failed")
	assert_eq(LobbyUxHelpers.empty_state_heading(false, "", "disconnected", true), "Not in a room")
	assert_eq(LobbyUxHelpers.empty_state_heading(false, "", "in_lobby", true), "Waiting for room state")
	assert_eq(LobbyUxHelpers.empty_state_heading(true, "create", "in_lobby", false), "", "non-empty rooms keep model state")
	assert_eq(LobbyUxHelpers.launch_hint(true, "create", "in_lobby"), "Creating the room.")
	assert_eq(LobbyUxHelpers.launch_hint(true, "join", "in_lobby"), "Joining the room.")
	assert_eq(LobbyUxHelpers.launch_hint(true, "join", "connecting"), "Connecting to the server.")
	assert_eq(LobbyUxHelpers.launch_hint(true, "join", "failed"), "Could not connect to the server.")
	assert_eq(LobbyUxHelpers.launch_hint(false, "join", "connecting"), "")


func test_rematch_labels_ready_start_and_leave_tooltips() -> void:
	assert_eq(LobbyUxHelpers.ready_button_text(false, "waiting"), "Ready")
	assert_eq(LobbyUxHelpers.ready_button_text(true, "waiting"), "Cancel Ready")
	assert_eq(LobbyUxHelpers.ready_button_text(false, "finished"), "Ready for Rematch")
	assert_eq(LobbyUxHelpers.ready_button_text(true, "finished"), "Cancel Rematch Ready")
	assert_eq(LobbyUxHelpers.start_button_text("waiting"), "Start Match")
	assert_eq(LobbyUxHelpers.start_button_text("finished"), "Start Rematch")
	assert_eq(LobbyUxHelpers.start_button_tooltip("waiting", "1 open seat must be filled or closed."), "1 open seat must be filled or closed.")
	assert_eq(LobbyUxHelpers.start_button_tooltip("waiting", ""), "Set ready and start the match once every seat is filled or closed.")
	assert_eq(LobbyUxHelpers.start_button_tooltip("finished", ""), "Start the rematch once every seat is filled or closed.")
	assert_eq(LobbyUxHelpers.ready_button_tooltip(false, false, "waiting", false), "Ready is unavailable because you are not seated in this room.")
	assert_eq(LobbyUxHelpers.ready_button_tooltip(false, true, "in_match", false), "Ready is unavailable while a match is in progress.")
	assert_eq(LobbyUxHelpers.ready_button_tooltip(true, true, "waiting", false), "Toggle ready. The match starts when every human is ready.")
	assert_eq(LobbyUxHelpers.ready_button_tooltip(true, true, "waiting", true), "Cancel ready.")
	assert_eq(LobbyUxHelpers.ready_button_tooltip(true, true, "finished", false), "Ready for the rematch. The rematch starts when every human is ready.")
	assert_eq(LobbyUxHelpers.ready_button_tooltip(true, true, "finished", true), "Cancel rematch ready.")
	assert_eq(LobbyUxHelpers.idle_hint(true, "waiting"), "Everyone set — press Ready or Start.")
	assert_eq(LobbyUxHelpers.idle_hint(false, "waiting"), "Waiting for the host to start the match.")
	assert_eq(LobbyUxHelpers.idle_hint(true, "finished"), "Ready up for a rematch.")
	assert_eq(LobbyUxHelpers.idle_hint(false, "finished"), "Waiting for the host to ready up for a rematch.")
	assert_eq(LobbyUxHelpers.leave_button_text(false, true, false), "Back to Browser")
	assert_eq(LobbyUxHelpers.leave_button_text(false, false, true), "Confirm Leave")
	assert_eq(LobbyUxHelpers.leave_button_text(false, false, false), "Leave Room")
	assert_eq(LobbyUxHelpers.leave_button_text(true, false, false), "Match in Progress")
	assert_true(LobbyUxHelpers.leave_button_tooltip(true, false).contains("Esc"))
	assert_true(LobbyUxHelpers.leave_button_tooltip(false, false).contains("Esc"))
	assert_eq(LobbyUxHelpers.leave_button_tooltip(false, true), "Press again to leave the room, or Esc to leave now.")
