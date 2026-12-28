# Team & Global Chat

User request (TR, 19:47): "oyun için takımlı ve genel mesajlaşma sistemi ekle."
Wars of Zurna has one chat system with **general/all** and **team** channels, used in
lobby rooms, dedicated-server matches and offline skirmish. Contract:
`docs/TEAM_AND_GLOBAL_CHAT_CONTRACT.md`; phase-2 wiring snippets:
`docs/integration/chat.md`.

**Status:** Phase 1 (pure domain, rate limiter, `ChatPanel`, unit/integration
tests, review harness) and phase 2 (server-authoritative relay in
`DedicatedServerBridge`/`RoomRegistry`/`DedicatedServer`/`DedicatedRoomClient`,
lobby chat card, dedicated-duel chat layer, history resync, tests and 2-client
ENet test) are **implemented and tested**. Offline skirmish and online
skirmish-room integration hooks are ready in `ChatPanel` / `RoomRegistry` /
`DedicatedRoomClient` and documented in `docs/integration/chat.md`; wiring them
into `SkirmishMatch`/`SkirmishHud` is Agent U and skirmish rooms are Agent N.

## Channels

| Channel | Wire id | Who receives it | Notes |
|---|---|---|---|
| General (all) | `global` | Every connected peer in the room, including the sender | Rendered with a small `ALL` badge. Keeps the sender's `team_id` (0 when none) so clients can tint allies teal on ALL. |
| Team | `team` | Connected peers in the same team (`receiver_team > 0` and `team_id` equal) | Rendered with a `TEAM` badge. Unavailable (chip dimmed, non-clickable, tooltip "No allies in this match.") when the local player has no active ally — e.g. every 1v1 duel and a 1-player team. |
| System | `system` | Server-authored only; `team_id = 0` reaches everyone, `team_id > 0` only that team | Rendered muted-gold italic without a badge. Clients cannot send it (`validate_message` → `invalid_channel`). |

Aliases accepted by `ChatPolicy.normalize_channel`: `all`, `global`, `g`,
`genel` → `global`; `team`, `t`, `takim`, `takım` → `team`; `system` → `system`.

## Controls and input

- **Enter** opens chat (only while closed and input is enabled) and submits the
  typed line while open; chat stays open after sending.
- **Tab** (while chat is open) switches ALL ↔ TEAM when the TEAM channel is
  available. **Esc** closes chat and releases input focus.
- **`✕`** closes, **CHAT** toggle button opens; the toggle shows an unread badge
  (`1`…`9`, then `9+`) while closed.
- Leading prefixes override the active channel: `/t `, `/team `, `/takim `,
  `/takım ` → team; `/a `, `/all `, `/g `, `/genel ` → global (case-insensitive,
  first word only). Unknown prefixes such as `/w hi` stay plain text. A known
  prefix alone (`/t`) selects the channel and then reports an empty message.
- The input is a `LineEdit` capped at 160 characters, so world hotkeys do not
  fire while typing; hosts must still treat `ChatPanel.handle_key_event` (or
  `_unhandled_input`) as the first consumer of Enter/Tab/Esc.

## Rules (shared by server, clients and offline skirmish)

All rules live in `scripts/domain/chat/chat_policy.gd` (`ChatPolicy`):

- **Sanitizing:** control characters (including newlines/tabs/DEL) become word
  separators, whitespace runs collapse to one space, text is trimmed and cut to
  160 characters. Sender names are limited to 24 characters (fallback
  `Player`); system lines to 160.
- **Raw payload limit:** 256 characters (`MAX_RAW_LENGTH`,
  `ChatPolicy.is_acceptable_raw`); the bridge rejects longer wire payloads as
  `invalid_payload` before sanitizing.
- **Validation (`validate_message`):** `invalid_channel` (not global/team,
  `system` is server-only), `no_team` (TEAM while `sender_has_team` is false),
  `empty` (nothing left after sanitizing).
- **Delivery (`should_deliver`):** global → everyone; team → only receivers with
  `receiver_team > 0` and the same `team_id`; system → everyone when `team_id`
  is 0, otherwise only that team; unknown channel → nobody. The server computes
  `recipient_peers` with this function, so hidden team messages are never sent
  to opponents.
- **Entries:** `{id, channel, sender_slot, sender_name, team_id, text,
  timestamp_ms}` with non-negative ints. System entries have `sender_slot = 0`
  and an empty `sender_name`; team entries require `team_id > 0`.
  `sanitize_entry` never throws on malformed payloads (returns `{}`);
  `is_valid_entry` checks every bound. A global message without `sender_slot > 0`
  is still a valid entry (`sender_slot >= 0`).
- **Formatting:** `format_line` → `[ALL] Name: text`, `[TEAM] Name: text`,
  `[SYSTEM] text`.

### History

`scripts/domain/chat/chat_history.gd` (`ChatHistory`) is a ring buffer capped at
60 entries (`ChatPolicy.MAX_HISTORY_ENTRIES`), oldest dropped:

- `add_entry` assigns the next monotonic id when the entry has none, rejects
  unknown channels/empty text/duplicate ids and returns a stored copy.
- `append_sanitized` keeps server ids for network history, dedupes by id, keeps
  entries sorted by id and caps at 60.
- `merge_history` adds unseen ids and returns the count; re-sending the same
  history never duplicates lines.
- `get_entries(channel)` / `get_entries_for_team(receiver_team)` return copies;
  `to_dict` / `from_dict` are bounded and tolerate junk (arrays truncated to
  240 raw items, `next_id` clamped); `clear()` resets ids to 1.

### Rate limiting

The existing `CommandRateLimiter` (sliding window per key, no minimum interval,
no retry-after query, unbounded keys) does not cover chat throttling, so chat
uses its own `scripts/domain/chat/chat_rate_limiter.gd` (`ChatRateLimiter`):

- Defaults: **3 messages / 3.0 s** sliding window and a **0.35 s** minimum gap
  between two messages (`configure(max_messages, window_seconds,
  min_interval_seconds)` clamps to sane bounds).
- Deterministic millisecond clock: `try_consume(peer_id, now_ms) -> bool`,
  `get_retry_after_ms(peer_id, now_ms) -> int`. Rejected attempts do not consume
  budget. `reset()` clears all peers, `reset_peer(peer_id)` on disconnect.
- Tracks at most 256 peers (oldest tracked peer evicted first); peer state is
  reset on `register_peer`/`unregister_peer` and `reset_transport_state`.
- Server use: `DedicatedServer._on_chat_requested` calls `try_consume(peer_id,
  _clock_ms)` **before** validation, so every request (including empty,
  invalid-channel or no-team attempts) consumes budget. Over-limit requests get
  notice code `rate_limited`, text `"You are sending messages too fast."`, and
  are dropped before storage. Server-authored system lines bypass the limiter.

## Chat UI — `ChatPanel`

`scripts/presentation/hud/chat_panel.gd` (`class_name ChatPanel extends
Control`) is a reusable, presentation-only panel in the HUD brass/dark palette:

- **Header:** `ALL` / `TEAM` chips (selected brass highlight, unselected dark;
  TEAM dimmed, disabled and tooltip-explained when no ally), `Tab · Esc` hint
  and `✕` close button.
- **Log:** bounded to the last `MAX_VISIBLE_LINES = 7` entries, newest pinned to
  the bottom, older lines clipped above the frame. **No `ScrollContainer`.**
  Each line is a `RichTextLabel` (BBCode, word wrap) with a small `ALL`/`TEAM`
  badge: own sender names cream/gold, allies (same `team_id` or TEAM channel)
  teal, enemies soft red, system lines muted gold italic.
- **Input row:** `LineEdit` (max length 160, placeholder `Message all…` /
  `Message team…` / `Chat unavailable`) and a `Send` button.
- **Notice line:** transient feedback (empty message, no allies, rate limit)
  styled in soft red and auto-cleared after 2 s by a `Timer`.
- **Closed state:** a compact `CHAT` toggle button with an unread badge (`9+`
  cap). Opening hides the toggle; hosts clear unread with `set_unread_count(0)`
  on `chat_opened`.
- **Disabled input:** `set_input_enabled(false)` (paused, disconnected, not in a
  room) clears the draft, disables the `LineEdit`/Send button, shows
  `Chat unavailable`, releases focus, and blocks Enter-to-open; the panel can
  still be opened read-only to read the log.

### Placement rule (never above the minimap top)

Hosts hand the panel a band rect with `set_band_rect(rect)` — for example the
HUD command band slice right of the minimap. While open the panel fills exactly
that rect, clamped inside the host/viewport; it never grows upward with wrapped
log content, so it cannot rise above the minimap top edge or overlap the
minimap. While closed the toggle sits inside the band's bottom-right corner (or
`set_toggle_rect(rect)`), and without a band rect the panel docks bottom-right
with a 20 px margin. The band rect must be chosen by the host to exclude the
minimap (see `docs/integration/chat.md` for the HUD numbers).

### API summary

`configure(local_slot, has_team, entries)`, `set_local_slot(slot)`,
`set_has_team(has_team)`, `set_entries(entries, local_team_id)`,
`append_entry(entry, local_team_id)`, `set_notice(message)`,
`set_input_enabled(enabled)`, `open_chat()`, `close_chat()`, `toggle_chat()`,
`is_open()`, `select_channel(channel) -> bool`, `get_channel()`, `set_text(text)`,
`get_text()`, `submit_current_text() -> Dictionary`, `press_channel(channel)`,
`press_send() -> bool`, `press_toggle()`, `handle_key_event(event) -> bool`,
`get_rendered_lines()`, `get_unread_count()`, `set_unread_count(count)`,
`set_band_rect(rect)`, `set_toggle_rect(rect)`, `get_panel_rect()`,
`get_toggle_rect()`, `get_toggle_button()`, `get_input_line_edit()`,
`get_channel_button(channel)`, `get_close_button()`, `get_send_button()`,
`get_notice_label()`, `get_unread_badge()`, `get_name_color_class(entry)`,
`get_name_color(entry)`. Signals: `message_submitted(channel, text)`,
`chat_opened()`, `chat_closed()`.

### Review harness

`scenes/bootstrap/chat_review.tscn` (script
`scripts/presentation/hud/chat_review.gd`) is a presentation-only harness: it
draws a mock minimap and HUD command band and places a `ChatPanel` in the band
rect. Scratch capture `/tmp/opencode/chat_capture.gd` produced (inspected):
`/tmp/opencode/chat/{team_open,duel_1v1_notice,input_disabled,closed_unread_9plus,closed_unread_3}_{1600x900,1280x720}.png`.

## Network relay (phase 2, server-authoritative)

All relay state lives on the dedicated server. Clients send intent only; the
server validates, stores, addresses and echoes the sanitized entry. Raw client
payloads are never stored verbatim.

### Bridge RPCs and signals (`DedicatedServerBridge`)

| RPC (all reliable, channel 0) | Direction | Annotation | Payload / bounds | Signal emitted |
|---|---|---|---|---|
| `submit_chat(channel, text)` | client → server | `any_peer` | Sender from `get_remote_sender_id()`, known peer only. Channel non-empty and ≤ 32 chars; raw text ≤ 256 (`ChatPolicy.is_acceptable_raw`). Malformed/oversized → `_notify_rejected(sender, &"invalid_payload")`, no signal. Bridge does **not** rate-limit chat. | `chat_requested(peer_id, channel: StringName, text: String)` |
| `submit_chat_history()` | client → server | `any_peer` | Goes through `_accept_lobby_request()` (lobby limiter + known peer). | `chat_history_requested(peer_id: int)` |
| `chat_received(entries: Array)` | server → client | `authority` | Re-sanitized, deduped, capped at 60 entries; empty batch dropped. Entries arrive as a batch (usually one live entry). | `chat_entries_received(entries: Array)` |
| `chat_history_received(entries: Array)` | server → client | `authority` | Receiver-filtered snapshot, sanitized and capped at 60. | `chat_history_loaded(entries: Array)` |
| `chat_notice_received(code: StringName, message: String)` | server → client | `authority` | Code normalized from an allowlist; message sanitized to 160 chars; empty dropped. | `chat_notice(code: StringName, message: String)` |

Outgoing senders (all check `_check_outbound_peer` so unknown/offline peers
never log engine errors): `request_chat(channel, text) -> Error`,
`request_chat_history() -> Error`, `send_chat_entry(peer_id, entry)`,
`send_chat_entries(peer_id, entries)`, `send_chat_history(peer_id, entries)`,
`send_chat_notice(peer_id, code, message)`, `get_chat_rate_limiter()`.

The client-side `DedicatedRoomClient` re-exposes these as
`chat_entry_added(entry)`, `chat_history_replaced(entries)`,
`chat_notice_received(code, message)` plus aliases `chat_changed()` and
`chat_notice(message)`.

### `RoomRegistry` chat storage and team adapter

- Every room owns a `ChatHistory` ring (max 60) keyed in the room's internal
  dictionary. It is **never** part of `get_room_state()` or room summaries;
  tokens and private state never appear in chat entries or payloads.
- `add_chat_message(room_id, sender_peer_id, raw_channel, raw_text, timestamp_ms = 0)`
  validates sender seated/connected/human, `ChatPolicy.validate_message` and
  stores a sanitized entry; returns `{ok, error, entry, recipient_peers}` where
  `recipient_peers` are connected human room peers passing
  `ChatPolicy.should_deliver` (sender included). AI seats never receive or send
  chat.
- `add_system_message(room_id, text, team_id = 0, timestamp_ms = 0)` and
  `add_system_message_for_peer(peer_id, text, team_only = false)` store
  server-authored `system` entries (`team_id = 0` everyone, `> 0` that team).
- `get_chat_history_for(peer_id, room_id = "", limit = 60)` (alias
  `get_chat_history_for_peer`) returns the receiver-filtered copies of the
  peer's current room log; non-seated peers get `[]`.
- Team adapter: room roster hook `set_room_roster(room_id, roster)` stores the
  skirmish roster dict (read through `roster.team_by_slot` or `roster.teams`
  keyed by slot, int or String keys). Duel rooms without a roster fall back to
  slot-as-team, so 1v1 has no ally. Helpers: `get_peer_team_id`,
  `get_slot_team_id`, `is_team_room`, `has_team_ally` (≥ 2 active members on
  the team, connected humans or AI seats), `get_room_chat_count`.
- History is cleared when the room is closed/erased and survives
  `finish_match` so rematches keep the log.

### `DedicatedServer` relay behaviour

- `_on_chat_requested(peer_id, channel, text)`: unknown/unseated peer →
  `unavailable`; `try_consume` fails → `rate_limited`; validation/store error →
  matching notice; success → `send_chat_entry` to every recipient peer.
- Notice codes and messages: `rate_limited` `"You are sending messages too
  fast."`, `unavailable` `"Chat is not available right now."`, `empty`
  `"Message is empty."`, `no_team` `"No allies to message."`, `invalid_channel`
  `"Invalid channel."`.
- History snapshots are pushed to the affected peer on room create/join,
  `start_match` (all seated peers), successful resume, and on
  `_on_chat_history_requested` for seated known peers.
- System lines: `"<Name> joined the room."`, `"<Name> left the room."`,
  `"Match started."`, `"<Name> lost connection — game paused."`, `"AI now
  controls <Name>'s forces."` (the `AI · ` name prefix is stripped for the chat
  line while the room state keeps `AI · <Name>`), `"<Name> reconnected."`.
  Match end: duel `"<Name> wins the duel."` / `"AI (<Name>) wins the duel."` /
  `"The duel ended in a draw."`; roster-team rooms `"Team N wins the match."` /
  `"The match ended in a draw."`. An explicit leave mid-match is a forfeit: the
  remaining peer receives the result line and then `"<Name> left the room."`
  (the leaver receives neither).

### `DedicatedRoomClient` chat API

State is implemented in `scripts/networking/room_chat_client.gd`
(`RoomChatClient`); `DedicatedRoomClient` delegates to it.

- Sending: `send_chat(text) -> Error` (single-argument form parses `/t `, `/a `
  and other aliases via `ChatPolicy.parse_input` against the selected channel)
  and `send_chat(channel, text) -> Error` (explicit channel). Local validation
  emits the same notice codes as the server for instant feedback; the server
  re-validates. The active channel only changes when the single-arg request
  passes validation (a failed `/t secret` does not switch to TEAM). Offline or
  when chat is unavailable, `send_chat` returns `ERR_UNCONFIGURED` /
  `ERR_UNAVAILABLE` after emitting the unavailable notice.
- Reading: `get_chat_history() -> Array`, `get_chat_entries(filter = &"") ->
  Array[Dictionary]`, `get_chat_channel()`, `set_chat_channel(channel) -> bool`
  (false for invalid channels or TEAM without an ally), `can_use_chat()` (true
  when connected, not reconnecting, not AI-taken-over, phase in `IN_ROOM`,
  `IN_MATCH` or `MATCH_OVER`), `has_team_ally()`, `get_local_team_id()`,
  `get_unread_chat_count()`, `mark_chat_read()`, `clear_chat_context()`.
- Unread tracking: a history snapshot (join, start, resume, resync) is the
  seen baseline. Unread counts live non-system entries from other seats newer
  than the last read id; hosts clear it with `mark_chat_read()` and update the
  panel badge.
- Context: `restore_room_context(room_state, local_slot)` (used when a fresh
  browser scene adopts the persistent peer after the duel result overlay)
  refreshes chat context and calls `request_chat_history()` to pull the
  receiver-filtered log again. Team detection reads `room_state.roster.
  team_by_slot`, `roster.teams` or `room_state.team_by_slot`, falling back to
  slot-as-team; `set_local_team_context(team_id = -1, has_ally = -1)` is the
  Agent N override hook.
- Leave/room close/disconnect calls `clear_chat_context()` and clears the
  log; rematch keeps it.

### Lobby and duel wiring

- **Lobby card (`server_browser.gd`)**: an embedded `ChatPanel` (`set_embedded
  (true)`, `set_line_limit(5)`, minimum height 190) inside the room lobby box.
  It has no toggle/close and no Enter/Esc/Tab hotkeys; the log is always
  visible while in the lobby, so every refresh while usable calls
  `mark_chat_read()`. TEAM is dimmed/disabled in duel rooms. Submit calls
  `client.send_chat(channel, text)`; server/local notices go to the panel
  notice line; leaving the lobby clears entries, notice and input.
- **Dedicated duel (`dedicated_duel_client.gd` + `duel_chat_controller.gd`)**:
  `DuelChatController` adds a `ChatLayer` (`CanvasLayer`, layer 12 — above
  `MatchHud` layer 10, below `ReconnectLayer` layer 20) with a `ChatPanel`.
  The panel is visible/enabled only during an active match when
  `_is_chat_input_available()` holds (not paused for reconnect, not
  auto-reconnecting, not terminal, no result overlay, session active, match not
  over, `client.can_use_chat()`). Otherwise it is hidden and closed, so
  Enter/Esc keep their reconnect/result meanings. Enter opens chat only in an
  active match; Esc closes chat before pause/result handling; result-overlay
  Enter/Esc still run the result actions. A closed panel shows the unread
  badge; opening calls `mark_chat_read()`. Layout reserves the bottom-right
  HUD controls card (`HUD_BOTTOM_RESERVED = 312` px): the panel (440×252) and
  toggle sit above it at both 1600×900 and 1280×720.
- **Screenshots (phase 2, inspected):**
  `/tmp/opencode/chat/phase2/{lobby_chat,duel_chat_unread,duel_chat_open,duel_team_chat_open}_{1600x900,1280x720}.png`
  — lobby card, duel closed with unread badge, open 1v1 chat with TEAM dimmed,
  and team-enabled preview with ALL/TEAM/SYSTEM rows.

## Offline skirmish honesty

In offline skirmish the chat is a local channel plus real system events only.
**AI players never read, parse, or answer chat — there are no fake replies or
scripted banter.** Team chat is available only when the human player's roster
team has at least two members (human or AI teammate); team lines addressed to
other teams are never shown. Opening chat does not pause the match; the
`LineEdit` consumes typed keys so world hotkeys do not fire while typing.
The `ChatPanel` local API (`configure_local`, `append_system`,
`append_local_entry`), the Agent U snippet and the Agent N room hooks are in
`docs/integration/chat.md`; the shipped `SkirmishMatch`/`SkirmishHud` do not
wire them yet.

## Tests (phase 1)

| File | Covers |
|---|---|
| `tests/unit/test_chat_policy.gd` | Channel aliases, sanitizing (control chars/newlines/truncation), prefix parsing incl. unknown prefix and empty, validation reasons, delivery rules (global, team, system all/team), entry bounds/sanitizing/validity, line formatting, raw limit. |
| `tests/unit/test_chat_history.gd` | Id assignment, positive ids, duplicate/unknown/empty rejection, ring cap 60, server-id history append + sort, merge count, channel and team filters, `to_dict`/`from_dict` round-trip and malformed bounds, clear. |
| `tests/unit/test_chat_rate_limiter.gd` | 3 / 3 s window and 0.35 s gap, retry-after values, rejected attempts not recorded, peer independence, configure bounds, reset, 256-peer eviction, clock jump. |
| `tests/integration/test_chat_panel.gd` | Toggle open/close/focus/signals, Enter/Tab/Esc through `handle_key_event` and the real input pipeline, submit + `/t` `/all` `/genel` prefix parsing, TEAM disabled/dimmed without allies, color-coded rows and 7-line cap, dedupe, team filtering, unread badge `9+`, notice auto-clear, disabled input state, band-rect geometry (1600×900 and 1280×720) never overlapping the minimap, no `ScrollContainer`. |

## Tests (phase 2)

| File | Covers |
|---|---|
| `tests/integration/test_chat_relay.gd` | In-process `DedicatedServer` + registry + recording bridge (11 tests): join history and system lines, tokens never in payloads/room state, global delivery incl. sender, sanitizing and truncation, empty/invalid/no-team notices, rate-limit notice and no-spam (invalid requests still consume budget), roster team adapter and 3rd-player isolation, 60-entry cap and team-scoped system lines, leave/close clearing vs history preserved across `finish_match`, pause/AI takeover/duel and team end lines, resume reconnected line + missed history, history resync filtering/room scoping, mid-match leave forfeit result then leave line. |
| `tests/integration/test_chat_ui_wiring.gd` | `RoomChatClient`/`DedicatedRoomClient` API, `/t` `/a` prefixes, channel rules, team override, unread/history semantics; lobby card embedded/height/input/TEAM dimmed; lobby updates/notices/clear/5-line cap; duel visibility, Enter/Esc routing, unread, result overlay hides chat; offline skirmish local snippet (`configure_local`, `append_system`, `append_local_entry`, `message_submitted` → local echo, team filtering) — 5 tests. |
| `tests/unit/test_room_registry.gd` | Extended with `test_chat_relay_storage_filtering_and_caps` (per-room ring, filtering, roster adapter, clear on close, survive `finish_match`). |
| `tests/unit/test_dedicated_bridge_protocol.gd` | Extended with `test_chat_wrappers_and_sanitizing` (chat request bounds, `invalid_payload`, wrappers and notice sanitizing). |
| `tests/unit/test_dedicated_ui_scenes.gd` | Extended with `test_chat_controls_exist_on_lobby_and_duel_scenes` (lobby card + duel ChatLayer/panel nodes). |
| `tests/multiplayer/chat_runner.gd` + `run_chat_network_test.sh` | Real 2-process ENet test (alpha + beta + headless dedicated server via `dedicated_server_runner.gd`): join system lines, lobby card global message, raw control-char sanitizing, 200-char overlong truncated to 160, 4th rapid request rate-limited with notice and never stored, cooldown send, beta reply, ready → duel start history incl. `Match started.`, Enter opens chat, in-match exchange, beta leaves mid-match → forfeit result + leave lines, alpha result overlay hides chat, Esc back to browser → `submit_chat_history` resync, clean leave/disconnect. Logs must be free of `SCRIPT ERROR|ERROR:|Parse Error`. |

Commands run (headless Godot 4.8):

```bash
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import
SUITES="res://tests/integration/test_chat_relay.gd,..." timeout 280 \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd
PORT=47880 timeout 200 bash tests/multiplayer/run_chat_network_test.sh
```

Results: chat relay 11/11, UI wiring (5) + room registry + bridge protocol +
dedicated UI scenes + chat panel + reconnect flow 56/56, panel suite 14/14,
ENet chat test `MARKER shell result PASS` (alpha 59 checks, beta 48 checks,
exit 0, no engine errors). Dedicated server and dedicated reconnect ENet
regressions also pass. `run_duel_network_test.sh` is not present in the
workspace (its runner script was removed together with the LAN listen-server
duel mode on 2026-12-27; see `docs/integration/duel_removal.md`), so that legacy
regression could not be run from this worktree. `test_code_hygiene.gd::test_script_size_budget`
currently fails only on the unrelated `procedural_animator.gd` (1015 lines,
edited by another agent); all chat-owned files are within budget with no
`print`/`TODO`/`FIXME`/`HACK`.
