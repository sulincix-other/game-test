# Chat — Integration Guide (Phase 2 landed)

Team/global/system chat is implemented end to end for the **dedicated lobby +
duel** flow and the shared pieces for **offline skirmish** and **Agent N
skirmish rooms** are landed and verified. Rules and controls live in
[`docs/TEAM_AND_GLOBAL_CHAT.md`](../TEAM_AND_GLOBAL_CHAT.md); the contract is
[`docs/TEAM_AND_GLOBAL_CHAT_CONTRACT.md`](../TEAM_AND_GLOBAL_CHAT_CONTRACT.md).

Landed pieces:

| Area | Files |
|---|---|
| Domain | `scripts/domain/chat/{chat_policy,chat_history,chat_rate_limiter}.gd` |
| UI | `scripts/presentation/hud/{chat_panel,chat_panel_style,chat_panel_builder}.gd`, `scenes/bootstrap/chat_review.tscn` |
| Bridge | `scripts/networking/dedicated/dedicated_server_bridge.gd` (chat RPCs/signals/senders/limiters) |
| Registry | `scripts/networking/dedicated/room_registry.gd` (per-room `ChatHistory`, team adapter, roster hook) |
| Server | `scripts/networking/dedicated/dedicated_server.gd` (relay, notices, history pushes, system lines) |
| Client | `scripts/networking/dedicated_room_client.gd` + `scripts/networking/room_chat_client.gd` |
| Lobby | `scripts/presentation/menus/server_browser.gd` (embedded lobby `ChatPanel` card) |
| Duel | `scripts/presentation/match/dedicated_duel_client.gd` + `duel_chat_controller.gd` (`ChatLayer` 12) |
| Tests | `tests/integration/test_chat_relay.gd`, `test_chat_ui_wiring.gd`, `tests/unit/test_{room_registry,dedicated_bridge_protocol,dedicated_ui_scenes}.gd`, `tests/multiplayer/chat_runner.gd` + `run_chat_network_test.sh` |

## 1. Data flow

```
ChatPanel.message_submitted(channel, text)
  -> DedicatedRoomClient.send_chat(channel, text)      (RoomChatClient local validation)
  -> DedicatedServerBridge.request_chat(channel, text)  rpc submit_chat
  -> DedicatedServer._on_chat_requested(peer, ch, text) (rate limit -> registry -> recipients)
  -> RoomRegistry.add_chat_message(...)                 (ChatPolicy validate + ChatHistory ring 60)
  -> DedicatedServerBridge.send_chat_entry(peer, entry) rpc chat_received([entry])
  -> DedicatedRoomClient.chat_entry_added(entry) + chat_changed()
  -> ChatPanel refresh via get_chat_entries()
```

History snapshots travel through `chat_history_received` →
`chat_history_loaded` → `RoomChatClient.on_history_received` (replaces the ring,
resets the unread baseline) → `DedicatedRoomClient.chat_history_replaced` +
`chat_changed()`.

## 2. Landed wire contract (`DedicatedServerBridge`)

Signals: `chat_requested(peer_id: int, channel: StringName, text: String)`,
`chat_history_requested(peer_id: int)`, `chat_entries_received(entries: Array)`,
`chat_history_loaded(entries: Array)`,
`chat_notice(code: StringName, message: String)`.

| RPC | Direction | Notes |
|---|---|---|
| `submit_chat(channel: Variant, text: Variant)` | client → server, `any_peer`, reliable 0 | Sender from transport, must be in `_known_peers`. Channel non-empty ≤ 32 chars, raw text ≤ `ChatPolicy.MAX_RAW_LENGTH` (256); malformed/oversized → `_notify_rejected(sender, &"invalid_payload")`. Emits `chat_requested`. No chat rate limit here. |
| `submit_chat_history()` | client → server, `any_peer`, reliable 0 | Goes through `_accept_lobby_request()`; emits `chat_history_requested`. |
| `chat_received(entries: Array)` | server → client, `authority`, reliable 0 | Sanitized/deduped/capped batch; emits `chat_entries_received`. |
| `chat_history_received(entries: Array)` | server → client, `authority`, reliable 0 | Receiver-filtered snapshot; emits `chat_history_loaded`. |
| `chat_notice_received(code: StringName, message: String)` | server → client, `authority`, reliable 0 | Code allowlisted, message ≤ 160 chars; emits `chat_notice`. |

Public senders: `request_chat(channel, text) -> Error`,
`request_chat_history() -> Error`, `send_chat_entry(peer_id, entry)`,
`send_chat_entries(peer_id, entries)`, `send_chat_history(peer_id, entries)`,
`send_chat_notice(peer_id, code, message)`, `get_chat_rate_limiter()`.

## 3. Registry and server

- `RoomRegistry.set_room_roster(room_id, roster) -> bool` stores a skirmish
  roster dict for team resolution (see §7).
- `add_chat_message(room_id, sender_peer_id, raw_channel, raw_text,
  timestamp_ms = 0)` validates the seated human sender and message, stores a
  sanitized entry in the room's ring (60 max) and returns
  `{ok, error, entry, recipient_peers}`. Recipients pass
  `ChatPolicy.should_deliver` (global → everyone; team → same team only; AI
  seats and disconnected peers excluded).
- `add_system_message(room_id, text, team_id = 0, timestamp_ms = 0)` and
  `add_system_message_for_peer(peer_id, text, team_only = false)`.
- `get_chat_history_for(peer_id, room_id = "", limit = 60)` (alias
  `get_chat_history_for_peer`) returns receiver-filtered copies.
- Chat lives in the room's internal dictionary only: never in
  `get_room_state()` or room summaries, never contains tokens.
- `DedicatedServer._on_chat_requested` counts every request with the chat
  limiter before validation, sends notices (`rate_limited`, `unavailable`,
  `empty`, `no_team`, `invalid_channel`) and delivers accepted entries to
  `recipient_peers`. History is pushed on create/join, match start, resume and
  history resync requests. System lines are listed in
  `docs/TEAM_AND_GLOBAL_CHAT.md`; explicit mid-match leave emits the forfeit
  result line before the leave line to the remaining peer.

## 4. Client API (`DedicatedRoomClient` / `RoomChatClient`)

- `send_chat(text) -> Error` parses `/t `, `/team `, `/takim `, `/takım ` and
  `/a `, `/all `, `/g `, `/genel ` prefixes against the selected channel;
  `send_chat(channel, text) -> Error` takes an explicit channel.
- `get_chat_history() -> Array`, `get_chat_entries(filter = &"") ->
  Array[Dictionary]`, `get_chat_channel()`, `set_chat_channel(channel) -> bool`
  (false for invalid channels or TEAM without an ally),
  `can_use_chat()`, `has_team_ally()`, `get_local_team_id()`,
  `get_unread_chat_count()`, `mark_chat_read()`, `clear_chat_context()`.
- Signals: `chat_entry_added(entry)`, `chat_history_replaced(entries)`,
  `chat_notice_received(code, message)`, plus aliases `chat_changed()` and
  `chat_notice(message)`.
- `restore_room_context(room_state, local_slot)` (called when a new browser
  scene adopts the persistent connection) refreshes room context and calls
  `request_chat_history()` to pull the receiver-filtered log again.
- Unread counts live non-system entries from others after the last snapshot or
  `mark_chat_read()`. A snapshot sets the baseline to its last id.

## 5. Lobby and duel wiring (hosts)

- **Lobby (`server_browser.gd`)**: embedded `ChatPanel` card inside the lobby
  box: `set_embedded(true)`, `set_line_limit(5)`, minimum height 190.
  Refresh without calling `configure()`:
  `set_local_slot`, `set_has_team`, `set_entries(entries, local_team_id)`,
  `set_input_enabled(usable)`; while usable call `mark_chat_read()`.
  `message_submitted` → `client.send_chat(channel, text)`;
  `chat_notice` → `chat.set_notice(message)`. Leaving the lobby clears entries,
  notice and input.
- **Dedicated duel (`duel_chat_controller.gd`)**: creates `ChatLayer`
  (`CanvasLayer` layer 12) with a `ChatPanel`; the host calls `refresh(
  allow_input)` whenever session/pause/reconnect/result state changes. Chat is
  visible and enabled only when `_is_chat_input_available()`; otherwise it is
  hidden and closed so Enter/Esc keep reconnect/result behaviour. The layout
  reserves the HUD controls card (`HUD_BOTTOM_RESERVED = 312` px) and docks
  the panel/toggle above it. Host test helpers: `get_chat_panel()`,
  `is_chat_input_available()`, `press_open_chat()`.

## 6. Agent U — offline skirmish snippet (verified against landed `ChatPanel`)

`ChatPanel` exposes an embedded-free local mode that needs no networking and
no changes to its internals:

```gdscript
# SkirmishHud: create the panel once (full-rect child above minimap/command dock).
var _chat_panel: ChatPanel = ChatPanel.new()
_chat_panel.name = "ChatPanel"
_chat_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
add_child(_chat_panel)
_chat_panel.configure_local(false, 1, 0)   # team_available, local_slot, local_team_id
_chat_panel.set_band_rect(band_rect)       # command band slice right of the minimap
# _chat_panel.visible stays true; while closed it only shows the CHAT toggle.
```

```gdscript
# Band slice right of the minimap (never above the minimap top edge):
func _apply_chat_band() -> void:
	if _chat_panel == null:
		return
	var metrics: Dictionary = get_bottom_band_metrics()
	var right_edge: float = get_viewport_size().x - 20.0
	var gap: float = 16.0
	var width: float = clampf(right_edge - float(metrics["minimap_right"]) - gap, 300.0, 470.0)
	_chat_panel.set_band_rect(Rect2(
		right_edge - width, float(metrics["top"]), width, float(metrics["height"])
	))
```

```gdscript
# SkirmishMatch: local echo + system events (no server, no AI replies).
_chat_panel.message_submitted.connect(_on_chat_submitted)

func _setup_chat() -> void:
	var team_available: bool = _local_team_has_ally()
	_chat_panel.configure_local(team_available, 1, _local_team_id)
	_chat_panel.append_system("Match started — %d players." % _player_count)
	_chat_panel.append_system("Your team controls the left ridge.", _local_team_id)

func _on_chat_submitted(channel: StringName, text: String) -> void:
	var validated: Dictionary = ChatPolicy.validate_message(channel, text, _local_team_has_ally())
	if not bool(validated["ok"]):
		_chat_panel.set_notice(ChatPanel.NOTICE_EMPTY if validated["reason"] == &"empty" else ChatPanel.NOTICE_NO_TEAM)
		return
	var entry: Dictionary = ChatPolicy.make_entry(
		0, validated["channel"] as StringName, 1, _local_player_name, _local_team_id,
		String(validated["text"]), _match_time_ms()
	)
	var stored: Dictionary = _chat_panel.append_local_entry(entry)  # assigns a local id
	if stored.is_empty():
		return
	# Optionally mirror into the skirmish's own ChatHistory for match-end logs.

func _on_hero_eliminated(display_name: String, team_id: int) -> void:
	_chat_panel.append_system("%s was defeated." % display_name, team_id)

func _on_match_ended(summary: String) -> void:
	_chat_panel.append_system(summary, 0)  # team_id = 0 reaches everyone
```

Notes for Agent U:

- `configure_local(team_available: bool = false, local_slot: int = 1,
  local_team_id: int = 0)` clears the log and assigns local ids from 1;
  `append_local_entry(entry)` sanitizes, assigns an id when `id <= 0`, drops
  lines addressed to another team and returns the stored copy (`{}` if
  ignored). `append_system(text, team_id = 0)` is a shortcut for a local system
  entry (`team_id = 0` everyone, `> 0` that team only).
- `set_has_team(bool)` / `set_local_slot(int)` update context without clearing
  the log when the roster changes.
- `set_input_enabled(live_and_not_in_menu)` must be false while the result
  overlay, pause menu or settings overlay is open; with input disabled the
  panel's Enter-to-open returns false so the existing result-screen Enter
  restart path still fires. Opening chat never pauses the match; the focused
  `LineEdit` consumes typed keys and `handle_key_event` consumes Enter/Tab/Esc
  before world hotkeys.
- AI players never read, parse or answer chat — only real local/system events
  appear.
- `ChatPanel.NOTICE_EMPTY` / `NOTICE_NO_TEAM` constants match the panel's own
  messages.

## 7. Agent N — skirmish rooms hooks (verified against landed code)

Three independent hooks let skirmish rooms enable team chat without touching
chat internals:

1. **Server roster** — store the room roster with
   `RoomRegistry.set_room_roster(room_id, roster)`. Supported shapes:

   ```gdscript
   registry.set_room_roster(room_id, {"team_by_slot": {1: 1, 2: 1, 3: 2, 4: 2}})
   # or
   registry.set_room_roster(room_id, {"teams": {"1": 7, "2": 7, "3": 9, "4": 9}})
   ```

   `_roster_team_for` checks `roster["team_by_slot"]`, then `roster["teams"]`,
   accepting int/String keys (`slot`, `str(slot)`, `String.num_int64(slot)`)
   with int/float positive team ids. Values ≤ 0 or missing → fallback to
   slot-as-team. Rosters stay internal (not added to `get_room_state()`).
   With a roster present, `add_chat_message`, `get_chat_history_for`, system
   lines and `has_team_ally` (≥ 2 active members on the same team, humans or AI
   seats) all use the mapped team ids automatically.
2. **Client team context** — clients derive teams from room state when it
   carries `room_state.roster.team_by_slot`, `room_state.roster.teams` or
   `room_state.team_by_slot` (same key/value forms), so `has_team_ally()`,
   TEAM channel enablement and ally tinting work without extra calls. When
   room state does not carry the roster, call
   `DedicatedRoomClient.set_local_team_context(team_id, has_ally)` (pass `-1`
   for either argument to return to auto-detection).
3. **System lines and history** — use
   `add_system_message(room_id, text, team_id)` /
   `add_system_message_for_peer(peer_id, text, team_only)` and deliver returned
   `{entry, recipient_peers}` through the existing `_deliver_chat_result`
   pattern (or add room lifecycle hooks next to the duel ones in
   `DedicatedServer`). `start_match`/resume already send the receiver-filtered
   history snapshot; call `_send_chat_history(room_id, peer_id)` for other late
   context changes, and `request_chat_history()` from any fresh client scene
   that adopts the persistent connection.

Current limit: `RoomRegistry` rooms are still 2 seats until Agent N extends
them; team-isolation and roster adapter behaviour are covered with a 3-player
white-box injection in `tests/integration/test_chat_relay.gd`
(`test_team_chat_roster_adapter_and_isolation`).

## 8. Tests and verification

See `docs/TEAM_AND_GLOBAL_CHAT.md` → "Tests (phase 2)" for the file-by-file
matrix and run commands. Highlights already run on this worktree:

- `test_chat_relay.gd` — 11/11 pass (in-process server + registry + bridge).
- `test_chat_ui_wiring.gd` (5 tests incl. the Agent U offline snippet flow),
  `test_room_registry.gd`, `test_dedicated_bridge_protocol.gd`,
  `test_dedicated_ui_scenes.gd`, `test_chat_panel.gd`,
  `test_dedicated_reconnect_flow.gd` — 56/56 pass.
- `tests/multiplayer/run_chat_network_test.sh` (port 47880) —
  `MARKER shell result PASS`, alpha 59 checks / beta 48 checks, zero engine
  errors in server/alpha/beta logs.
- Screenshots inspected at 1600×900 and 1280×720 in
  `/tmp/opencode/chat/phase2/`.
