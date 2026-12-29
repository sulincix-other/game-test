class_name NetworkMatchRematch
extends RefCounted
## Live lobby rematch flow — integrates with match result and room state.
##
## After a match ends, players can ready up for a rematch. This keeps them in
## the room, reuses existing team assignments and settings, and transitions to
## the next match without returning to the main menu.
##
## Owned state:
## - rematch_requested: local player has indicated readiness for a rematch
## - all_players_ready: all active players are ready for rematch
## - countdown_state: pre-match countdown (see MatchCountdownState)

signal rematch_countdown_started(remaining_seconds: float)
signal rematch_countdown_tick(remaining_seconds: float)
signal rematch_match_about_to_start


var _match: Object = null
var _rematch_requested: bool = false
var _all_players_ready: bool = false
var _countdown_state: Dictionary = {}


func setup(match_node: Object) -> void:
	_match = match_node
	_rematch_requested = false
	_all_players_ready = false
	_countdown_state = {}


func reset() -> void:
	_rematch_requested = false
	_all_players_ready = false
	_countdown_state = {}


## Local player requests rematch readiness (after match ends).
func request_rematch_ready() -> void:
	if _match == null or _match.is_match_over() == false:
		return
	_rematch_requested = true
	if _match.get_client() != null:
		_match.get_client().request_rematch_ready()


## Local player cancels rematch readiness (back to menu).
func cancel_rematch_ready() -> void:
	_rematch_requested = false
	if _match.get_client() != null:
		_match.get_client().set_lobby_choice(&"leave_room")


## Called when server notifies that all players in room are ready for rematch.
func on_all_players_ready_for_rematch() -> void:
	_all_players_ready = true
	_countdown_state = MatchCountdownState.make_state(3.0)
	rematch_countdown_started.emit(MatchCountdownState.remaining_seconds(_countdown_state))


## Called when a player unreadies (or disconnects). Reset countdown.
func on_player_unready_for_rematch() -> void:
	_all_players_ready = false
	_countdown_state = MatchCountdownState.make_state()


## Advance countdown by delta. Emits signal when countdown finishes.
func update_rematch_countdown(delta: float) -> void:
	if _countdown_state.is_empty() or not _all_players_ready:
		return
	
	if MatchCountdownState.is_finished(_countdown_state):
		return
	
	_countdown_state = MatchCountdownState.step(_countdown_state, delta, true)
	
	var remaining: float = MatchCountdownState.remaining_seconds(_countdown_state)
	if remaining > 0.0:
		rematch_countdown_tick.emit(remaining)
	
	if MatchCountdownState.is_finished(_countdown_state):
		rematch_match_about_to_start.emit()


## True if local player has requested rematch.
func is_rematch_requested() -> bool:
	return _rematch_requested


## True if all players are ready and countdown is active.
func is_countdown_active() -> bool:
	return _all_players_ready and MatchCountdownState.is_counting_down(_countdown_state)


## Remaining seconds in rematch countdown (0.0 if not active).
func get_rematch_countdown_seconds() -> float:
	return MatchCountdownState.remaining_seconds(_countdown_state)
