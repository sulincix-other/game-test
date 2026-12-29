class_name NetworkMatchFlow
extends RefCounted
## Reconnect/pause overlay + match-result flow for [NetworkSkirmishMatch].
##
## Split out of the scene controller to keep every owned script inside the
## per-file line budget. Owns the [ReconnectOverlay] node, translates pause/
## reconnect/AI-takeover signals into HUD feedback + input gating, and projects
## match end / terminal states into the shared [SkirmishHud] result overlay
## through [MatchResultModel].

const RESULT_RULES = preload("res://scripts/presentation/match/network_match_result_rules.gd")
const RECONNECT_LAYER: int = 20
const RESULT_PROMPT_ACTIVE: String = "Enter — Ready for Rematch  ·  Esc — Leave to Menu"
const RESULT_PROMPT_WAITING: String = "Waiting for other players to ready for a rematch"
const RESULT_PROMPT_COUNTDOWN: String = "Match starting in:"
const RESULT_PROMPT_TERMINAL: String = "Enter — Return to Menu"
const REMATCH_READY_LABEL: String = "Rematch Ready — Waiting"

var _match: NetworkSkirmishMatch = null
var _reconnect_overlay: ReconnectOverlay = null
var _rematch_flow: NetworkMatchRematch = null
var _pause_remaining_seconds: float = 0.0
var _final_snapshot: Dictionary = {}
var _final_winner_player_id: int = 0
var _final_winner_team_id: int = 0


func setup(match_node: NetworkSkirmishMatch) -> void:
	_match = match_node
	if _match == null:
		return
	var layer := CanvasLayer.new()
	layer.name = "ReconnectLayer"
	layer.layer = RECONNECT_LAYER
	_match.add_child(layer)
	_reconnect_overlay = ReconnectOverlay.new()
	_reconnect_overlay.name = "ReconnectOverlay"
	_reconnect_overlay.visible = false
	layer.add_child(_reconnect_overlay)
	
	# Rematch flow
	_rematch_flow = NetworkMatchRematch.new()
	_rematch_flow.setup(_match)
	if _rematch_flow.rematch_countdown_started.is_connected(_on_rematch_countdown_started):
		_rematch_flow.rematch_countdown_started.disconnect(_on_rematch_countdown_started)
	if _rematch_flow.rematch_countdown_tick.is_connected(_on_rematch_countdown_tick):
		_rematch_flow.rematch_countdown_tick.disconnect(_on_rematch_countdown_tick)
	_rematch_flow.rematch_countdown_started.connect(_on_rematch_countdown_started)
	_rematch_flow.rematch_countdown_tick.connect(_on_rematch_countdown_tick)


func get_overlay() -> ReconnectOverlay:
	return _reconnect_overlay


func reset() -> void:
	_pause_remaining_seconds = 0.0
	_final_snapshot = {}
	_final_winner_player_id = 0
	_final_winner_team_id = 0
	if _reconnect_overlay != null:
		_reconnect_overlay.hide_overlay()
	if _rematch_flow != null:
		_rematch_flow.reset()


func update_reconnect_overlay(delta: float) -> void:
	if _reconnect_overlay == null or _match.is_reconnect_failed():
		return
	if _match.is_reconnecting():
		_reconnect_overlay.update_countdown(_match.get_client().get_reconnect_remaining_seconds())
		return
	if _match.is_paused_for_reconnect():
		_pause_remaining_seconds = maxf(_pause_remaining_seconds - delta, 0.0)
		_reconnect_overlay.update_countdown(_pause_remaining_seconds)


func update_rematch_flow(delta: float) -> void:
	if _rematch_flow == null or not _match.is_match_over():
		return
	_rematch_flow.update_rematch_countdown(delta)


# --- Pause / reconnect / AI takeover handlers ----------------------------------

func on_pause_state_changed(pause_state: Dictionary) -> void:
	if _match.is_shutting_down() or _match.is_match_over() or not _match.is_session_active() or _match.is_reconnect_failed():
		return
	var paused: bool = bool(pause_state.get("paused", false))
	if paused:
		_match._paused_for_reconnect = true
		_match.close_pause_menu()
		_match.get_input().set_input_enabled(false)
		_pause_remaining_seconds = float(int(pause_state.get("min_remaining_ms", 0))) / 1000.0
		var players: Array = pause_state.get("players", []) as Array
		if _reconnect_overlay != null:
			if players.size() == 1:
				var entry: Dictionary = players[0] as Dictionary
				_reconnect_overlay.show_waiting(String(entry.get("name", "a player")), _pause_remaining_seconds)
			elif players.size() > 1:
				_reconnect_overlay.show_waiting_many(players.size(), _pause_remaining_seconds)
			else:
				_reconnect_overlay.show_waiting("a disconnected player", _pause_remaining_seconds)
		_match.get_hud().show_feedback("Match paused — waiting for a disconnected player.", false)
		_match.sync_input_state_public()
		return
	if _match._paused_for_reconnect:
		_match._paused_for_reconnect = false
		_pause_remaining_seconds = 0.0
		if _reconnect_overlay != null and _reconnect_overlay.get_kind() != ReconnectOverlay.KIND_AI_TAKEOVER:
			_reconnect_overlay.hide_overlay()
		_match.sync_input_state_public()
		_match.refresh_ui(true)


func on_skirmish_pause_changed(paused: bool, _pause_state: Dictionary) -> void:
	if _match.is_shutting_down() or _match.is_match_over() or not _match.is_session_active() or _match.is_reconnect_failed():
		return
	if paused and not _match.is_paused_for_reconnect():
		_match._paused_for_reconnect = true
		_match.get_input().set_input_enabled(false)
		_match.get_hud().show_feedback("Match paused — waiting for a disconnected player.", false)
	elif not paused:
		_match._paused_for_reconnect = false
		_pause_remaining_seconds = 0.0
	_match.sync_input_state_public()


func on_player_replaced_by_ai(slot: int, player_name: String) -> void:
	if _match.is_shutting_down() or not _match.is_session_active() or _match.is_match_over():
		return
	if slot == _match.get_local_slot():
		return
	_match.get_hud_presenter().add_combat_entry("AI took over %s's forces." % player_name, &"event")
	if _reconnect_overlay != null:
		_reconnect_overlay.show_ai_takeover(player_name)


func on_reconnect_state_changed() -> void:
	if _match.is_shutting_down() or _match.get_client() == null:
		return
	if _match.is_reconnecting():
		_match._paused_for_reconnect = true
		_match.close_pause_menu()
		_match.get_input().set_input_enabled(false)
		if _reconnect_overlay != null:
			_reconnect_overlay.show_self_reconnect(_match.get_client().get_reconnect_remaining_seconds())
		_match.sync_input_state_public()
		return
	if _match.get_client().get_resume_status() == &"resumed" and _reconnect_overlay != null and not _match.is_reconnect_failed():
		_reconnect_overlay.hide_overlay()
	_match.sync_input_state_public()


func on_reconnect_failed(_reason: StringName, message: String) -> void:
	if _match.is_shutting_down():
		return
	_match._reconnect_failed = true
	_match._terminal_kind = &"reconnect_failed"
	_match._session_active = false
	_match._match_over = true
	_match._paused_for_reconnect = false
	_match._room_state = {}
	_match.close_pause_menu()
	_match.get_input().set_input_enabled(false)
	_match.get_input().cancel_placement()
	_match.get_hud_world().set_match_state(false, true)
	if _reconnect_overlay != null:
		_reconnect_overlay.show_failed(message)
	show_terminal_result(message, &"disconnect")
	_match.sync_input_state_public()


func on_resumed_from_reconnect(_snapshot: Dictionary) -> void:
	if _match.is_shutting_down() or _match.is_match_over() or not _match.is_session_active():
		return
	_match._paused_for_reconnect = false
	_match._reconnect_failed = false
	_match._terminal_kind = &""
	_pause_remaining_seconds = 0.0
	if _reconnect_overlay != null:
		_reconnect_overlay.hide_overlay()
	var skirmish: SkirmishRoomClient = _match.get_skirmish_client()
	var room: Dictionary = skirmish.get_room_state()
	if not room.is_empty():
		_match._room_state = room.duplicate(true)
		_match._room_id = String(_match._room_state.get("room_id", _match._room_id))
	var resumed_slot: int = skirmish.get_local_slot()
	if resumed_slot > 0:
		_match._local_slot = resumed_slot
	_match.get_hud_world().refresh_room_state(_match._room_state, _match._local_slot)
	_match.update_chat_context_public()
	_match.sync_input_state_public()
	_match.get_hud().show_feedback("Reconnected — match resumed.", false)
	_match.get_hud_presenter().add_combat_entry("Reconnected to the match.", &"event")
	_match.refresh_ui(true)


# --- Result flow ---------------------------------------------------------------

## Terminal room/connection result through the shared rich result overlay:
## title/outcome come from [MatchResultModel] (DEFEAT + reason text such as
## "You surrendered the match." / "You disconnected from the match.") and the
## rematch button is disabled.
func show_terminal_result(detail: String, reason: StringName) -> void:
	var hud: SkirmishHud = _match.get_hud()
	if hud == null or _match.get_hud_presenter() == null:
		return
	hud.set_hud_visible(true)
	hud.show_feedback(detail, true)
	var opponent_id: int = _match.get_local_slot()
	var world: NetworkHudWorld = _match.get_hud_world()
	if world != null:
		for player_id: int in world.get_active_player_ids():
			if player_id != _match.get_local_slot():
				opponent_id = player_id
				break
	if opponent_id == _match.get_local_slot():
		opponent_id = _match.get_local_slot() + 1
	var snapshot: Dictionary = _match.get_hud_presenter().build_result_snapshot(opponent_id, 0, reason)
	hud.show_match_result(snapshot)
	configure_result_buttons(true)
	_match.get_hud_presenter().add_combat_entry(detail, &"general")


func on_match_finished(winner_player_id: int, winner_team_id: int, final_snapshot: Dictionary) -> void:
	if _match.is_shutting_down() or _match.get_hud_presenter() == null:
		return
	var hud: SkirmishHud = _match.get_hud()
	var world: NetworkHudWorld = _match.get_hud_world()
	_match._match_over = true
	_match._session_active = false
	_match._rematch_ready = false
	_match._paused_for_reconnect = false
	_match._terminal_kind = &""
	_match.close_pause_menu()
	if _reconnect_overlay != null:
		_reconnect_overlay.hide_overlay()
	_match.get_input().set_input_enabled(false)
	_match.get_input().cancel_placement()
	world.set_match_state(false, true)
	_final_snapshot = final_snapshot.duplicate(true) if not final_snapshot.is_empty() else {}
	_final_winner_player_id = winner_player_id
	_final_winner_team_id = winner_team_id
	var elapsed: float = _match.get_elapsed()
	if _final_snapshot.has("elapsed"):
		var raw_elapsed: Variant = _final_snapshot.get("elapsed")
		if (raw_elapsed is int or raw_elapsed is float):
			var final_elapsed: float = float(raw_elapsed)
			if is_finite(final_elapsed) and final_elapsed >= 0.0:
				elapsed = final_elapsed
	var reason: StringName = resolve_match_end_reason()
	var team_scores: Dictionary = {}
	if world.is_territory_enabled():
		for player_id: int in world.get_active_player_ids():
			var resolved_team: int = world.get_player_team(player_id)
			if resolved_team > 0:
				team_scores[resolved_team] = world.get_team_score(resolved_team)
		team_scores = RESULT_RULES.collect_team_scores_from_snapshot(
			world, _final_snapshot, team_scores
		)
	world.set_match_result({
		"winner_player_id": winner_player_id, "winner_team_id": winner_team_id,
		"reason": reason, "elapsed_seconds": elapsed, "team_scores": team_scores,
		"sudden_death": false,
	})
	var snapshot: Dictionary = _match.get_hud_presenter().build_result_snapshot(
		winner_player_id, winner_team_id, reason, elapsed
	)
	hud.set_hud_visible(true)
	hud.show_match_result(snapshot)
	configure_result_buttons(_match.is_local_ai_taken_over())
	_match.get_hud_presenter().add_combat_entry("%s — %s" % [hud.get_result_title(), hud.get_result_message()], &"world")
	_match.refresh_ui(true)
	_match.sync_input_state_public()
	_match.emit_signal("result_shown", winner_player_id)


func on_local_ai_takeover(slot: int, ai_name: String) -> void:
	if _match.is_shutting_down():
		return
	if slot != _match.get_local_slot():
		_match.get_hud_presenter().add_combat_entry("%s is now controlled by AI." % ai_name, &"event")
		return
	_match._local_ai_takeover = true
	_match.close_pause_menu()
	_match.get_hud().show_feedback("AI took over your seat (%s). Spectating." % ai_name, true)
	_match.get_hud_presenter().add_combat_entry("AI %s took over your seat — commands are disabled." % ai_name, &"general")
	if _match.is_result_visible():
		configure_result_buttons(true)
	_match.sync_input_state_public()
	_match.refresh_ui(true)


## Final snapshots carry no reason token: elimination flags (authoritative final
## snapshot first, then HUD world state) distinguish elimination from a
## surrender/forfeit without inventing score/time-limit outcomes.
func resolve_match_end_reason() -> StringName:
	if _match == null:
		return &"default"
	var world: NetworkHudWorld = _match.get_hud_world()
	if world == null:
		return &"default"
	return RESULT_RULES.resolve_end_reason(
		world, _match.get_local_slot(), _final_winner_player_id, _final_winner_team_id, _final_snapshot
	)


## Enables/labels the shared result overlay's buttons (rematch ready flow).
func configure_result_buttons(terminal: bool) -> void:
	var hud: SkirmishHud = _match.get_hud()
	if hud == null:
		return
	var rematch_ready: bool = _match.is_rematch_ready()
	var ai_takeover: bool = _match.is_local_ai_taken_over()
	var rematch_button: Button = hud.get_result_rematch_button()
	if rematch_button != null:
		rematch_button.disabled = terminal or rematch_ready or ai_takeover
		if terminal or ai_takeover:
			rematch_button.text = "Rematch Unavailable"
		elif rematch_ready:
			rematch_button.text = REMATCH_READY_LABEL
		else:
			rematch_button.text = "Ready for Rematch"
	var overlay: Control = hud.get_result_overlay()
	var prompt_label: Label = overlay.find_child("ResultPromptLabel", true, false) as Label if overlay != null else null
	if prompt_label != null:
		if terminal or ai_takeover:
			prompt_label.text = RESULT_PROMPT_TERMINAL
		elif _rematch_flow != null and _rematch_flow.is_countdown_active():
			var secs: float = _rematch_flow.get_rematch_countdown_seconds()
			prompt_label.text = "%s %d" % [RESULT_PROMPT_COUNTDOWN, maxi(1, int(secs + 0.5))]
		elif rematch_ready:
			prompt_label.text = RESULT_PROMPT_WAITING
		else:
			prompt_label.text = RESULT_PROMPT_ACTIVE


# --- Rematch countdown handlers ------------------------------------------------

func _on_rematch_countdown_started(remaining_seconds: float) -> void:
	if _match == null or _match.get_hud() == null:
		return
	_match.get_hud().show_feedback("Rematch starting — %.1f seconds" % remaining_seconds, false)
	_match.get_hud_presenter().add_combat_entry("Rematch countdown started.", &"event")
	configure_result_buttons(false)


func _on_rematch_countdown_tick(remaining_seconds: float) -> void:
	if _match == null or _match.get_hud() == null:
		return
	configure_result_buttons(false)
	# Update the prompt label with current countdown
	var hud: SkirmishHud = _match.get_hud()
	var overlay: Control = hud.get_result_overlay()
	var prompt_label: Label = overlay.find_child("ResultPromptLabel", true, false) as Label if overlay != null else null
	if prompt_label != null:
		prompt_label.text = "%s %d" % [RESULT_PROMPT_COUNTDOWN, maxi(1, int(remaining_seconds + 0.5))]
