extends "res://tests/framework/test_case.gd"
## Presentation-only checks for ReconnectOverlay and its duel-scene wiring.


func test_overlay_api_states_and_auto_hide() -> void:
	var overlay := ReconnectOverlay.new()
	add_root_node(overlay)
	await wait_physics_frames(2)
	assert_false(overlay.is_overlay_visible())
	assert_eq(overlay.get_kind(), ReconnectOverlay.KIND_NONE)
	assert_false(overlay.is_failed())
	assert_eq(overlay.get_title_text(), "")
	# Self reconnect (local player dropped; seat reserved).
	overlay.show_self_reconnect(47.0)
	assert_true(overlay.is_overlay_visible())
	assert_eq(overlay.get_kind(), ReconnectOverlay.KIND_SELF_RECONNECT)
	assert_false(overlay.is_failed())
	assert_eq(overlay.get_title_text(), "RECONNECTING")
	assert_true(overlay.get_body_text().contains("Connection lost"))
	assert_eq(overlay.get_countdown_text(), "0:47")
	assert_true(overlay.get_hint_text().contains("seat is reserved"))
	overlay.update_countdown(5.2)
	assert_eq(overlay.get_countdown_text(), "0:06", "countdown rounds up partial seconds")
	overlay.update_countdown(-3.0)
	assert_eq(overlay.get_countdown_text(), "0:00", "negative countdown clamps to zero")
	# Waiting for one named opponent.
	overlay.show_waiting("Alice", 47.0)
	assert_true(overlay.is_overlay_visible())
	assert_eq(overlay.get_kind(), ReconnectOverlay.KIND_WAITING)
	assert_eq(overlay.get_title_text(), "MATCH PAUSED")
	assert_eq(overlay.get_body_text(), "Waiting for Alice to reconnect\u2026")
	assert_eq(overlay.get_countdown_text(), "0:47")
	assert_true(overlay.get_hint_text().contains("resumes automatically"))
	# Blank names fall back safely.
	overlay.show_waiting("   ", 9.0)
	assert_eq(overlay.get_body_text(), "Waiting for opponent to reconnect\u2026")
	# Waiting for multiple players.
	overlay.show_waiting_many(2, 8.0)
	assert_eq(overlay.get_kind(), ReconnectOverlay.KIND_WAITING)
	assert_eq(overlay.get_body_text(), "Waiting for 2 players to reconnect\u2026")
	assert_eq(overlay.get_countdown_text(), "0:08")
	overlay.show_waiting_many(-4, 8.0)
	assert_eq(overlay.get_body_text(), "Waiting for 1 player to reconnect\u2026")
	# AI takeover notice: visible immediately, hides after ~4 s.
	overlay.show_ai_takeover("AI \u00b7 Bob")
	assert_true(overlay.is_overlay_visible())
	assert_eq(overlay.get_kind(), ReconnectOverlay.KIND_AI_TAKEOVER)
	assert_eq(overlay.get_title_text(), "AI TAKEOVER")
	assert_eq(overlay.get_body_text(), "AI now controls Bob's forces.")
	assert_eq(overlay.get_countdown_text(), "")
	assert_true(overlay.get_hint_text().contains("continues without them"))
	overlay.show_ai_takeover("   ")
	assert_eq(overlay.get_body_text(), "AI now controls a disconnected player's forces.")
	overlay._process(3.9)
	assert_true(overlay.is_overlay_visible(), "AI notice still visible before 4 s")
	overlay._process(0.2)
	assert_false(overlay.is_overlay_visible(), "AI takeover notice auto-hides after ~4 s")
	assert_eq(overlay.get_kind(), ReconnectOverlay.KIND_NONE)
	assert_eq(overlay.get_title_text(), "")
	# Terminal failure state does not auto-hide.
	overlay.show_failed("Reconnect window expired. AI now controls your forces.")
	assert_true(overlay.is_overlay_visible())
	assert_true(overlay.is_failed())
	assert_eq(overlay.get_kind(), ReconnectOverlay.KIND_FAILED)
	assert_eq(overlay.get_title_text(), "RECONNECT FAILED")
	assert_eq(overlay.get_body_text(), "Reconnect window expired. AI now controls your forces.")
	assert_eq(overlay.get_countdown_text(), "")
	assert_true(overlay.get_hint_text().contains("Enter or Esc"))
	overlay.show_failed("   ")
	assert_true(overlay.get_body_text().contains("Reconnect window expired"))
	overlay.hide_overlay()
	assert_false(overlay.is_overlay_visible())
	assert_eq(overlay.get_kind(), ReconnectOverlay.KIND_NONE)
	assert_eq(overlay.get_title_text(), "")
	assert_eq(overlay.get_body_text(), "")
	assert_eq(overlay.get_countdown_text(), "")
	assert_eq(overlay.get_hint_text(), "")


func test_duel_scene_exposes_hidden_overlay_and_defaults() -> void:
	DedicatedConnectionState.reset()
	var packed: PackedScene = load("res://scenes/match/dedicated_duel.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return
	var duel: DedicatedDuelClient = packed.instantiate() as DedicatedDuelClient
	add_root_node(duel)
	await wait_physics_frames(2)
	var overlay: ReconnectOverlay = duel.get_reconnect_overlay()
	assert_not_null(overlay)
	if overlay == null:
		return
	assert_eq(overlay, duel.get_node_or_null(^"ReconnectLayer/ReconnectOverlay"))
	assert_eq(overlay.get_kind(), ReconnectOverlay.KIND_NONE)
	assert_false(overlay.is_overlay_visible())
	assert_false(duel.is_paused_for_reconnect())
	assert_false(duel.is_reconnecting())
	assert_false(duel.is_reconnect_failed())
	var pause_state: Dictionary = duel.get_pause_state()
	assert_false(bool(pause_state.get("paused", true)))
	assert_true((pause_state.get("players", []) as Array).is_empty())
	assert_eq(int(pause_state.get("min_remaining_ms", -1)), 0)
	# The overlay must not swallow input while hidden.
	assert_false(overlay.is_visible_in_tree())
	DedicatedConnectionState.reset()
