# Online skirmish lobby UI (NET-LOBBY, P0-05 client presentation)

**Status: implemented and verified against the current working tree; network match scene hand-off is pending NET-MATCH (see section 9).**
This slice adds the 8-seat online skirmish lobby screen to the dedicated-server
flow: roster (humans / AI / open / closed), host match settings, ready-up,
room chat, leave/back navigation and server-browser entry points. It does not
modify `scripts/networking/**`, the dedicated server or `skirmish_match.gd`.

## 1. Files

| File | Role | Lines |
|---|---|---|
| `scenes/menus/skirmish_lobby.tscn` | Lobby scene. Root `DedicatedServer` (`Control`, script `skirmish_lobby.gd`) with child `Bridge` (`DedicatedServerBridge`), keeping the RPC path `/root/DedicatedServer/Bridge`. | 16 |
| `scripts/presentation/menus/skirmish_lobby.gd` | `SkirmishLobby`: transport hookup, launch hand-off, intents, local rate limits, leave/Esc flow, match-start hand-off, public test/automation API. | 995 |
| `scripts/presentation/menus/lobby_widgets.gd` | `LobbyWidgets`: builds every Control (header, 8 slot rows, settings panel, chat card, footer) and applies read-only view sync (`refresh_settings`, `refresh_footer`). No client/server access. | 748 |
| `scripts/presentation/menus/lobby_roster_model.gd` | `LobbyRosterModel`: pure view model (roster rows, host/guest control matrix, start readiness, settings request builder/sanitizer, team/nation labels, chat/error formatting, rate-limit helper). | 997 |
| `scripts/presentation/menus/server_browser_lobby_actions.gd` | `ServerBrowserLobbyActions`: pure helpers extracted to keep `server_browser.gd` inside the hygiene budget (skirmish summary classification, room-row copy/button state, strict port parser, launch-field validation). | 83 |
| `scripts/presentation/menus/server_browser.gd` | Hooks: `Create Skirmish Room` button, skirmish row badge + `Open Lobby` button, lobby launch hand-off, `navigation_requested`, `navigation_enabled` test switch. Duel flow untouched. | 978 |
| `tests/unit/test_skirmish_lobby_model.gd` | 11 pure unit tests for `LobbyRosterModel`. | - |
| `tests/integration/test_skirmish_lobby_ui.gd` | 9 headless scene tests using the real lobby scene, real `DedicatedRoomClient` + `SkirmishRoomClient` mirrors and a lightweight `FakeBridge` stub. | - |

No `main_menu.gd` change was needed: the existing `Online Rooms — Dedicated Server` entry already reaches the server browser, which now exposes the skirmish lobby entry points. No networking/skirmish server file was edited.

## 2. Architecture and data flow

```text
ServerBrowser (scenes/multiplayer/server_browser.tscn)
  ├─ Create Skirmish Room / room row "Open Lobby"
  │    └─ SkirmishLobby.prepare_launch(action, address, port, player_name, room_name, room_id)
  │       + DedicatedConnectionState.address/port/player_name
  │       + tree.change_scene_to_file("res://scenes/menus/skirmish_lobby.tscn")
  ▼
SkirmishLobby (root DedicatedServer, child Bridge) — fresh ENet connection
  ├─ DedicatedRoomClient   transport, phase, room state, chat, reconnect, set_local_team_context
  ├─ SkirmishRoomClient    skirmish room mirror (room_changed, roster_changed, match_started,
  │                        feedback_received, match_finished, local_ai_takeover, request_settings, request_ready)
  ├─ LobbyRosterModel      pure view/state mapping (build_view, build_settings_request, compute_start)
  └─ LobbyWidgets          Controls + read-only view sync
```

- The lobby opens its own fresh ENet connection (`DedicatedRoomClient.connect_to_server`) and then sends `request_create_room` or `request_join_room` once the server `welcome_received` puts the client in `IN_LOBBY` (`_process` drives this; tests can call `start_from_launch(launch, false)` to reuse a transport). A fresh connection is used deliberately because the persistent-peer hand-off helpers still clamp seats to 1..2 (section 9.1).
- After `room_joined_received` the lobby renders purely from `SkirmishRoomClient.get_room_state()` (fallback `DedicatedRoomClient.get_room_state()`); every roster/settings/ready change is applied only when the server broadcasts `room_updated`/`room_joined`.
- Host scalar edits (map size, seed, team mode) show an optimistic value for the frame(s) until `room_updated` arrives; any `room_updated`, `feedback_received` or `error_received` clears the optimistic layer. Rejected requests therefore snap back to server truth.
- Extended rule keys (map type, Starting Age, Fog of War, map starts explored, Auto-attack, territory score target) are held in `_local_rules` when the server does not advertise them. `room_updated` reconciles them: values echoed by the server (`room_state[key]` or `room_state.match_options[key]`) drop the local override and win.
- `LobbyRosterModel.build_view` is pure and deterministic: given `(room_state, local_peer_id, local_slot, local_rules)` it returns the header texts, 8 slot rows, local seat controls, host-control matrix, rules state, start readiness/hint and supported keys.

## 3. Client API mapping

| Lobby action | Call | Notes |
|---|---|---|
| Connect (launch) | `DedicatedRoomClient.connect_to_server(address, port, player_name)` | Validated by `ServerBrowserLobbyActions.validate_launch_fields` in the browser and again by the client. |
| Create room | `DedicatedRoomClient.request_create_room(room_name)` | Sent once after welcome; room name from browser input (optional). |
| Join room | `DedicatedRoomClient.request_join_room(room_id)` | Sent once after welcome; empty room id rejected locally. |
| Host settings | `SkirmishRoomClient.request_settings(patch)`; fallback `DedicatedServerBridge.request_room_settings(patch)` | Patch is built and sanitized by `LobbyRosterModel.build_settings_request` before sending. Local guard: 100 ms between settings requests. |
| Ready / Start Match | `SkirmishRoomClient.request_ready(bool)`; fallback `DedicatedServerBridge.request_set_ready(bool)` | Ready toggles the local human seat. Start Match (host) sends `request_ready(true)` only when the client-side structure check passes; the server starts when every human is ready. Local guard: 250 ms. |
| Chat | `DedicatedRoomClient.send_chat(channel, text)` via embedded `ChatPanel` (`message_submitted`) | Entries come from `DedicatedRoomClient.get_chat_entries()`; notices from `chat_notice`. Local UI guard: 300 ms; `ChatPanel`/`RoomChatClient` keep validation, 160-char limit and sanitization. |
| Team chat context | `DedicatedRoomClient.set_local_team_context(team_id, has_ally ? 1 : 0)` | Computed from the skirmish roster view (see 9.4) because `RoomChatClient` does not read `roster.slots[].team_id` yet. |
| Leave | `DedicatedRoomClient.request_leave_room()` then navigate to `server_browser.tscn` | Browser scene stays the existing scene; `DedicatedConnectionState` keeps address/port/name so the browser fields stay filled. |
| Signals consumed | `DedicatedRoomClient`: `state_changed`, `chat_changed`, `chat_notice`, `reconnect_state_changed`; `SkirmishRoomClient`: `room_changed`, `feedback_received`, `match_started`, `match_finished`, `local_ai_takeover`; bridge: `error_received`, `room_joined_received`, `room_left_received`, `room_closed_received` | `DedicatedServerBridge` is typed; calls use the existing methods only. |

Lobby-emitted signals for hosts/tests: `match_start_requested(room_state)`, `back_to_browser_requested()`, `state_changed(phase_name)`, `room_left(reason)`.

## 4. Room settings keys

`LobbyRosterModel.build_settings_request(room_state, action, args, supported_keys = [])` returns
`{ok, patch, unsupported: Array[String], error}`. When `supported_keys` is omitted it derives them from
`LobbyRosterModel.supported_settings_keys(room_state)`.

### 4.1 Server-supported keys (always sent when the action is valid)

| Action (`StringName`) | Args | Patch |
|---|---|---|
| `map_size` | `{size_id: "duel"\|"four"\|"six"\|"eight"\|"huge"}` | `{"map_size": size_id}` — locally rejects shrinking onto a human seat beyond the new capacity; ignores AI seats (server collapses them). `in_match` rejects. |
| `team_mode` | `{mode: "auto"\|"ffa"\|"two_teams"\|"three_teams"\|"four_teams"}` | `{"team_mode": mode}` — `three_teams` needs 3 active seats, `four_teams` needs 4; `auto`/`ffa`/`two_teams` need 2. |
| `seed` | `{seed: int}` | `{"seed": seed}` — strict int 0..2147483647. UI parses text via `parse_seed_text` (digits only, at most 10 characters) and offers a random roll. |
| `cycle_team` | `{slot: 1..8}` | `{"cycle_team": slot}` — active seat only. |
| `set_team` | `{slot: 1..8, team_id: 1..8}` | `{"slots": {slot: {"team_id": team_id}}}` — used by the local Team picker. |
| `nation` | `{slot: 1..8, nation_id: "random"\|"aurelith"\|...}` | `{"slots": {slot: {"nation_id": "random"\|"nation.<id>"}}}` — normalized with `NationRegistry.normalize_choice`. |
| `add_ai` | `{}` or `{slot: N}` | `{"add_ai": true}` (lowest open seat) or `{"slots": {N: {"kind": "ai"}}}` when a slot is given (the seat-row Add AI button targets the clicked open seat). Rejected when no open seat exists. |
| `remove_ai` | `{slot: 1..8}` | `{"remove_ai": slot}` — AI seat only. |
| `seat_open` | `{slot: N, open: bool}` | `{"slots": {N: {"kind": "open"\|"closed"}}}` — non-human seat inside capacity; opens/closes a seat. |

### 4.2 Extended keys (capability-gated)

`EXTENDED_SETTINGS_KEYS = ["map_type_id", "starting_age_id", "fog_of_war_enabled", "fog_start_explored", "auto_attack_enabled", "territory_enabled", "score_target"]`. Matches are unlimited: there is no match-clock control and `match_time_limit_seconds` is no longer emitted by the lobby (the server still accepts it as a compatibility alias and coerces it to `0.0`).

- A room advertises support through `room_state["settings_capabilities"]` (array of key names) and/or `room_state["match_options"]` (dictionary carrying any of those keys). `supported_settings_keys` returns the server keys plus advertised extended keys.
- Advertised: the sanitized key lands in `patch` (e.g. `{"map_type_id": "island"}`, `{"starting_age_id": "age.castle"}`, `{"fog_of_war_enabled": false}`, `{"score_target": 800}`) and `unsupported` is empty. `territory_config` only patches `score_target`; any legacy `match_time_limit_seconds` argument is ignored.
- Not advertised: `patch` is `{}`, the key is listed in `unsupported`, and the lobby stores the choice in `_local_rules` ("Kept on this host — the server does not accept this setting yet."). Values are sanitized regardless: map type via `MapArchetypeRegistry.normalize/is_valid_id`, Starting Age via `GameSettings.is_valid_starting_age_id`, rules strictly bool, score target 100..5000. The territory UI offers only the score-target dropdown and the summary reads `Capture sites, score target N. No match time limit.`.
- Default local values when neither server nor local rules define them: map type `mainland`, Starting Age `age.outpost`, Fog of War on, Map starts explored off, Auto-attack on, Territory off, score target 600, no match time limit.
- AI difficulty: the server protocol has no AI difficulty field. AI seats render `AI — Normal` as a read-only tier label; no fake difficulty control is sent.

## 5. Roster, controls and behaviour matrix

| Surface / control | Host (waiting / finished) | Guest (waiting / finished) | In match |
|---|---|---|---|
| Slot row identity | Slot number, nation emblem, name, HOST / YOU / AI badge, nation name, team pill, ready or AI state | Same, read-only | Same |
| Slot Team button / Nation option | Enabled on active seats (human and AI) | Visible, disabled | Disabled |
| Slot Remove (AI seat) | Enabled | Disabled | Disabled |
| Slot Add AI / Close (open seat) | Enabled | Disabled | Disabled |
| Slot Open (closed seat inside capacity) | Enabled | Disabled | Disabled |
| Closed seats beyond capacity | `Closed` / `Locked`, no actions | Same | Same |
| Map size chips (2P/4P/6P/8P/Huge) | Enabled unless shrinking would displace a human seat (tooltip shows `Seat N is occupied by a human player.`) | Disabled | Disabled |
| Team mode chips (Auto/Free-for-all/2 Teams/3 Teams/4 Teams) | Modes needing more active seats are disabled with a reason tooltip | Disabled | Disabled |
| Map type picker + `MapPreview` | Enabled (local rule until advertised) | Disabled | Disabled |
| Seed input + Random | Editable / enabled; invalid text rejected locally with a message | Read-only / disabled | Disabled |
| Starting Age chips (Outpost/Feudal/Castle/Imperial) | Enabled (local rule until advertised) | Disabled | Disabled |
| Rule toggles (Fog of War, Map starts explored, Auto-attack, Territory control) + clock/score | Enabled (local rules until advertised) | Disabled | Disabled |
| Local Nation / Team pickers (footer) | Enabled, edit the host's own seat (`slots[local]`) | Disabled (server settings are host-only; see 9.3) | Disabled |
| Ready / Cancel Ready | Enabled for the local human seat | Enabled | Disabled |
| Start Match button | Visible; enabled only when the structure is valid, the host is not ready and the room is not in match; tooltip carries the blocking reason | Hidden | Disabled |
| Leave Room | First press arms `Confirm Leave` for 3 s; second press inside the window leaves; expired confirmation resets | Same | Disabled (`Match in Progress`) |
| Esc | Leaves immediately to the server browser (no confirmation) | Same | Ignored |
| Room chat (embedded `ChatPanel`, 7 lines) | Input enabled while seated; ALL + TEAM (TEAM enabled when the local seat has an active team mate) | Same | Disabled outside room phase |

Roster/start rules mirrored client-side in `LobbyRosterModel.compute_start` (same conditions as `RoomRosterSupport.is_startable/is_ready_to_start`):
minimum 2 active seats; every seat inside capacity must be human or AI (no open seat); no human beyond capacity; connected human players; team mode valid for the active count; all humans must be ready for the server to start. Hints: `N open seats must be filled or closed.`, `At least 2 players are required.`, `Waiting for <names> to ready up.`, `All players ready — starting the match.`, `Match in progress.`.
AI takeover: `player_replaced_by_ai_received` shows `AI took over seat N for <AI name>.`; the next `room_updated` moves the HOST badge/controls to the remaining human, shows the takeover AI seat with its preserved name/nation/team (`AI (Alpha)`) and lets the new host remove it. Empty/closed room state shows `Waiting for room state`, 8 locked slots, disabled controls and the Leave button relabelled `Back to Browser`.

UI structure (`LobbyWidgets.build`): root `Control` (full-rect anchors and offsets) → `LobbyMargin` (24/14/24/12) → `LobbyColumn`: `HeaderPanel` (kicker, room title, room-id pill, mode badge, state + connection labels, Leave), `LobbyBody` (left `RosterPanel` with 8 × 54 px slot rows + hint; right `RightColumn` with `SettingsPanel` + `ChatPanelCard`), `FooterPanel` (local emblem/summary, local nation/team pickers, feedback label with tooltip, Ready, Start Match). Styling uses `WarsOfZurnaTheme` (`get_theme`, `panel_box`, `apply_button_role`, `apply_line_edit`, type variations `KickerLabel`, `HeadingLabel`, `StrongLabel`, `TabButton`, `GhostButton`, `PrimaryButton`, palette constants) plus a procedural slate/brass backdrop in `_draw`; no new assets or fonts. All copy is English, without ellipsis truncation or Turkish characters (verified by the copy scan in the UI test and `test_ui_copy_hygiene`).

## 6. Navigation

- Main menu → `Online Rooms — Dedicated Server` → `scenes/multiplayer/server_browser.tscn` (unchanged path).
- Server browser connection card fields (address, port, player name) feed two new entry points:
  - `Create Skirmish Room` button (`CreateSkirmishButton`): validates fields (`Enter the server address...`, `Port must be a whole number between 1024 and 65535.`), calls `SkirmishLobby.prepare_launch("create", ...)` and opens `scenes/menus/skirmish_lobby.tscn`. Room name comes from the existing optional room-name input.
  - Room list rows: summaries are classified by `ServerBrowserLobbyActions.is_skirmish_summary` (`mode == "skirmish"`, `max_players > 2` or `size_id != "duel"`). Skirmish rows show `Skirmish · n/m players · state — names` and an `Open Lobby` button (disabled `In match` / `Full`); pressing it runs `_join_room` → `open_join_skirmish_lobby` → launch `"join"` with the room id. Duel rows keep the existing detail prefix `Duel`, the `Join` button and the inline 2-slot duel lobby/ready/duel-scene flow unchanged.
- Lobby `back_to_browser_requested`: Leave (confirmed) / Esc / `Back to Browser` return to `scenes/multiplayer/server_browser.tscn`; `DedicatedConnectionState` keeps the last address/port/name so fields stay prefilled (`connected_before_scene_change = false`).
- `navigation_enabled` (browser and lobby) lets tests assert the hand-off without switching scenes. `SkirmishLobby.pending_launch` is consumed once by `_ready` (or manually via `consume_launch()`).
- Match start: `SkirmishRoomClient.match_started` emits `match_start_requested(room_state)` and shows `Match starting. Network match handoff is pending.`; `NETWORK_MATCH_SCENE_PATH` is currently empty (no network match scene yet). If set to an existing scene, `_handoff_to_network_match_scene` writes `DedicatedConnectionState` (`remember_room`) and changes scene (blocked for seats 3..8 until 9.1 lands).

## 7. Tests and exact results

All commands ran on `/home/a/test/Godot_v4.8-stable_linux.x86_64` (Godot 4.8.stable) against `/home/a/test/game` with the current working tree (NET-SYNC edits to `scripts/networking/**` were in flight; no networking file was modified here).

| Check | Command | Result |
|---|---|---|
| Import / class cache | `timeout 100 Godot --headless --path /home/a/test/game --import` (`/tmp/opencode/lobby_import.log`) | exit 0, 0 `SCRIPT ERROR` / parse errors |
| Own suites | `SUITES="res://tests/unit/test_skirmish_lobby_model.gd,res://tests/integration/test_skirmish_lobby_ui.gd" Godot --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd` (`/tmp/opencode/lobby_own_tests.log`) | `SUITES: 20 tests, 0 failed` (11 unit + 9 UI), 0 `SCRIPT ERROR` / `ERROR` lines |
| Own + menu/browser regressions | adds `test_dedicated_ui_scenes.gd`, `test_main_menu.gd`, `test_qa_menu_clicks.gd`, `test_chat_ui_wiring.gd`, `test_ui_copy_hygiene.gd` (`/tmp/opencode/lobby_batch.log`) | `SUITES: 49 tests, 0 failed`, 0 error lines |
| Extra regressions | `test_menu_and_duel_hud_visuals.gd`, `test_room_roster_settings.gd` (`/tmp/opencode/lobby_extra2.log`) | `SUITES: 14 tests, 0 failed` |
| Content validator | `Godot --headless --path /home/a/test/game --script res://tools/run_content_validation.gd` (`/tmp/opencode/lobby_validator.log`) | `RESULT: PASSED (0 error(s), 0 warning(s))`, 197 `.tres` scanned |
| Code hygiene (LAST) | `SUITES="res://tests/unit/test_code_hygiene.gd"` (`/tmp/opencode/lobby_hygiene.log`) | `SUITES: 4 tests, 0 failed` |

Unit suite (`test_skirmish_lobby_model.gd`, 11 tests): 8-slot roster/team/open/AI/host/local highlight; guest read-only matrix; start-readiness progression and in-match lock; 2-seat capacity and shrink protection; team labels/FFA colours/count gating; settings request mapping and sanitization (map size, seed, team mode, cycle/set team, nation, add/remove AI, open/close seat); extended settings local-until-advertised + clamp + reconcile; seed/rate-limit/chat sanitizers; chat line formatting and error/roster-issue humanizing; roster update/AI takeover/leave/empty recompute; local picker choices and nation/map/age option tables.

Integration suite (`test_skirmish_lobby_ui.gd`, 9 tests, real lobby scene + real mirror clients + `FakeBridge`): scene/RPC-path + host view rendering + layout at 1600×900 and 1280×720; guest disabled controls + Ready toggle intent + server echo refresh; host roster actions produce exact patches (`{"slots": {4: {"kind": "ai"}}}`, `{"remove_ai": 4}`, `{"cycle_team": 2}`, `{"slots": {2: {"nation_id": "nation.thornwood"}}}`, `{"slots": {1: {"team_id": 3}}}`, `{"slots": {4: {"kind": "closed"}}}`, `{"slots": {4: {"kind": "open"}}}`) + local rate limit + friendly server error mapping; map size/team mode/seed (valid, invalid, random)/Starting Age/map type/rules/territory local-then-synced patches + server echo precedence; Start Match conditions + `match_start_requested` + in-match lock + finish notice; chat send/echo/team channel/blank validation/local rate limit/notice; leave confirmation, expiry, Esc immediate leave, host-left notice; server browser entries (create/join launch hand-off, validation, summary classification, `Open Lobby` vs `Join`, create/join request dispatch); AI takeover state update, copy scan (no ellipsis/Turkish), full 8-player room layout at both resolutions.

Not run / blocked:
- `tests/unit/test_dedicated_bridge_protocol.gd` currently fails to parse because NET-SYNC's in-flight edit removed `DedicatedServerBridge._sanitize_chat_code()` while that unowned test still references it (lines 206-208); unrelated to this pass, re-run after NET-SYNC lands.
- No real two-process ENet lobby E2E was run here: the lobby UI was exercised headlessly against the real client mirror classes with a stub bridge; protocol/ENet behaviour is covered by `tests/multiplayer/run_skirmish_room_test.sh` (SKIRMISH-NET). A UI-driven two-client ENet test is the natural follow-up once NET-MATCH lands.
- No real screen-reader/keyboard-navigation E2E beyond focusable controls and Esc handling; no gamepad-specific focus neighbour wiring was added.

## 8. Screenshots (rendered, 1600×900 and 1280×720)

Directory `/tmp/opencode/net_lobby/`, harness `/tmp/opencode/net_lobby_capture.gd` (windowed X11, `DISPLAY=:2`, log `/tmp/opencode/net_lobby_capture.log`):

| File | Content |
|---|---|
| `lobby_host_view_1600x900.png` | Host Alpha, 4-seat room, 2 humans + AI + open seat, closed seats 5-8, host controls, disabled Start with open-seat reason |
| `lobby_guest_view_1600x900.png` | Guest Bob: read-only settings note, disabled host controls, YOU highlight, `Cancel Ready`, Start hidden |
| `lobby_guest_ai_takeover_host_1600x900.png` | AI takeover: `AI (Alpha)` seat with Remove, HOST moved to Bob, enabled controls, takeover notice in footer |
| `lobby_settings_rules_1600x900.png` | Map type `Island` with preview, Starting Age `Castle Age`, Fog of War Off, Auto-attack Off, Territory control On, score target 800, local-preference notice |
| `lobby_chat_1600x900.png` | Chat card with system + global entries and a typed message |
| `lobby_full_8p_1600x900.png` | 8-player room (4 humans + 4 AI, 2 Teams), Start Match enabled |
| `lobby_full_8p_1280x720.png` | Same 8-player room at 1280×720, no clipping or overlap |
| `lobby_host_view_1280x720.png` | Standard host view after local rule changes at 1280×720 |

Inspection notes: panels sit inside the brass frame at both resolutions; the 8th seat row clears the footer; the right column keeps the settings panel and a usable chat card (at least 150 px) at 720 px height; nation names fit the widened statically sized dropdowns (`Aurelith Compact`, `Ironvale Clans`); the footer Team picker follows the active team-mode labels (Team A/B vs FFA colour names). Visual self-rating: coherence with menus 8.5/10, hierarchy/readability 8.5/10, density at 1280×720 8/10 (settings panel is compact; roster names are clipped without ellipsis only in extreme long-name cases).

## 9. Known limitations and pending snippets

### 9.1 Network match transition (NET-MATCH / NET-SYNC)
- `SkirmishLobby.NETWORK_MATCH_SCENE_PATH` is empty; `_on_match_started` emits `match_start_requested(room_state)` and shows a status line. Set the constant to the new match scene once it exists.
- Before that hand-off can work for seats 3..8, `scripts/networking/dedicated_connection_state.gd` and `scripts/networking/dedicated_room_client.gd` still assume 2 seats:

```gdscript
# dedicated_connection_state.gd — accept 1..MatchRoster.MAX_SLOTS
static func has_room_context() -> bool:
    return not room_id.is_empty() and local_slot >= 1 and local_slot <= MatchRoster.MAX_SLOTS

static func remember_room(state: Dictionary, slot: int) -> void:
    ...
    local_slot = clampi(slot, 0, MatchRoster.MAX_SLOTS)

# dedicated_room_client.gd — accept 1..8 in both places
func restore_room_context(room_state: Dictionary, local_slot: int) -> void:
    if room_state.is_empty() or local_slot < 1 or local_slot > MatchRoster.MAX_SLOTS:
        return
# _finish_reconnect_success(): same bound check (currently `assigned_slot < 1 or assigned_slot > 2`)
```

Once those accept 8 seats, the lobby can also adopt the browser's persistent ENet peer instead of opening a fresh connection.

### 9.2 Extended room settings keys (NET-SYNC)
The lobby already emits sanitized `map_type_id`, `starting_age_id`, `fog_of_war_enabled`, `fog_start_explored`, `auto_attack_enabled`, `territory_enabled`, `score_target` whenever the room advertises them (the server also accepts the legacy `match_time_limit_seconds` alias and coerces it to `0.0` = unlimited). To enable them end-to-end on the server:
1. `RoomRosterSupport.apply_settings` allowed keys + `MatchRoster` fields (`map_type_id`, `starting_age_id`, rules, territory options) and `to_dict` echo.
2. `SkirmishBridgeSanitizer.sanitize_settings` allowlist + type/bounds validation for the same keys (bool rules, valid archetype id, valid Starting Age id, time-limit compatibility keys finite numeric >= 0 (coerced to 0.0 unlimited), score 100..5000).
3. Room state advertisement, e.g.:

```gdscript
# room_registry.gd get_room_state() — add once settings are stored on the roster/room
"settings_capabilities": ["map_type_id", "starting_age_id", "fog_of_war_enabled",
    "fog_start_explored", "auto_attack_enabled", "territory_enabled",
    "score_target"],
# and/or: "match_options": {"starting_age_id": ..., "fog_of_war_enabled": ..., ...}
```

`LobbyRosterModel.supported_settings_keys` reads either shape, so no lobby change is needed when the server starts advertising. Optional AI difficulty would follow the same pattern (`slots[slot].ai_difficulty`), rendering `AI — Normal` until then.

### 9.3 Non-host own-seat nation/team edits
`RoomRegistry.apply_room_settings` is host-only, so guest nation/team pickers are visible but disabled (`Only the host can change nations.` / `Only the host can change teams.`). A guest self-service option needs either a server rule allowing `slots[self]` `nation_id`/`team_id` from non-hosts (e.g. a dedicated `submit_seat_preferences({nation_id?, team_id?})` RPC on the bridge) or the host editing on their behalf (already supported). When such an RPC exists, route `_on_local_nation_selected` / `_on_local_team_selected` to it for guests.

### 9.4 Team chat context
`RoomChatClient._team_for_slot` only reads legacy `team_by_slot`/`teams` maps and otherwise falls back to the slot number, so it cannot detect skirmish team mates (AI seats are also absent from `room_state.players`). The lobby compensates with the existing hook `_client.set_local_team_context(team_id, has_ally)` computed from the roster view. Optional cleanup for NET-SYNC:

```gdscript
# room_chat_client.gd _team_for_slot() — read skirmish roster slots before the slot fallback
var raw_slots: Variant = (roster as Dictionary).get("slots", null)
if raw_slots is Array:
    var index: int = slot - 1
    if index >= 0 and index < (raw_slots as Array).size() and (raw_slots as Array)[index] is Dictionary:
        var entry: Dictionary = (raw_slots as Array)[index] as Dictionary
        if entry.has("team_id"):
            return maxi(int(entry["team_id"]), 0)
# has_team_ally(): count active roster slots sharing the local team (humans + AI) when roster.slots exists
```

### 9.5 Other limitations
- Optimistic updates cover scalar settings (map size, seed, team mode) only; roster slot operations wait for `room_updated` (normally one round-trip). Extended local rules before server support are host-local preferences and are not shared with guests; guests see the server state plus the local-prefs note instead.
- Chat backlog uses the shared `ChatPanel` ring (last 7 lines visible, no scrollback); history remains available from `DedicatedRoomClient.get_chat_entries()`.
- Leave during a live match is intentionally blocked in the lobby (match UI/reconnect owns that path); Esc is ignored while the room state is `in_match`.
- `DedicatedConnectionState` keeps only connection fields on return to the browser; the lobby does not auto-reconnect to the last server.
- The lobby relies on the current `DedicatedRoomClient`/`SkirmishRoomClient` API (`request_settings`, `request_ready`, `request_create_room`, `request_join_room`, `request_leave_room`, `send_chat`, `set_local_team_context`, `get_room_state`, `get_rooms`, `get_phase`, `get_local_slot`, `get_local_peer_id`, `tick`, `disconnect_from_server`, `detach_transport_signals`) and bridge signals listed in section 3; NET-SYNC changes to those signatures should keep the headless UI suite green.

---

## Rev 50+ UX polish follow-up (see `docs/integration/lobby_ux_polish.md`)

`docs/integration/lobby_ux_polish.md` records the lobby/server-browser/menu UX
polish shipped on top of this baseline:

- **New helpers:** `lobby_ux_helpers.gd` (copy/state/tooltip/rematch helpers,
  connection text), `server_browser_filter_bar.gd` (search + mode filter row),
  `server_browser_room_row.gd` (room row builder) and
  `server_browser_duel_lobby.gd` (inline duel lobby extracted to keep
  `server_browser.gd` inside the 1000-line budget; server browser is 997
  lines, lobby 993, widgets 764, model 990).
- **Lobby:** visible map-type caption (`MapTypeDetailLabel`), rematch button
  wording (`Ready for Rematch` / `Cancel Rematch Ready` / `Start Rematch`) and
  shorter finished/idle hints (`Everyone set — press Ready or Start.` /
  `Ready up for a rematch.`), launch/empty-state heading and hints
  (`Connecting to server`, `Creating room`, `Joining room`,
  `Connection failed`, `Not in a room`), `Back to Browser` label whenever the
  room state is empty, disabled-reason Ready tooltips, initial focus skips
  disabled buttons, and Esc in the editable seed field releases focus (handled
  in `_input` because LineEdit consumes `ui_cancel`). True 1280x720 logical
  layout now fits the footer and keeps the chat >= 150 px (previously the
  footer overflowed by about 27 px).
- **Server browser:** text search + mode filter (`All rooms`, `Joinable`,
  `Skirmish`, `Duel`), clear button, room/joinable count summary, distinct
  empty-state copy for disconnected / no rooms / no matches, client-side Quick
  Match (join first joinable skirmish room -> duel fallback -> create skirmish
  room), Enter-to-submit connection/room fields, F5 refresh, Esc levels (text
  focus release -> inline room leave -> back to menu), live text-size scaling
  registration and a true 1280x720 five-row layout.
- **Deferred:** host kick/transfer (no server RPC/registry policy) and live
  match-to-lobby rematch return (match result/menu owner outside lobby files)
  are documented with reasons in `lobby_ux_polish.md`; no fake client-only
  controls were added.
- **Tests:** new `tests/unit/test_lobby_ux_helpers.gd`,
  `tests/unit/test_server_browser_ux.gd`,
  `tests/integration/test_lobby_ux_polish.gd`,
  `tests/integration/test_server_browser_ux_ui.gd`; existing lobby UI/model,
  dedicated UI scenes, chat wiring and copy-hygiene suites stay green (exact
  runs in the follow-up doc).

