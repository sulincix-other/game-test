# Dedicated Server Integration Notes

Status: **integrated** (dedicated headless server + online rooms). The main-menu
entry and CLI shortcut were added once `main_menu.gd`/`main_menu.tscn` had been
stale for > 8 minutes; backups made before the edit live outside the repo at
`/tmp/opencode/mm_backup/`. Full usage/protocol documentation is in
[`docs/DEDICATED_SERVER.md`](../DEDICATED_SERVER.md).

## Main-menu integration (landed)

- Button: `PageMargin/Page/Body/MultiplayerCard/MultiMargin/MultiColumn/OnlineRoomsButton`
  (`unique_name_in_owner = true`), text `Online Rooms — Dedicated Server`,
  wired to `MainMenu.select_server_rooms()` → `server_browser.tscn`.
- `MainMenu` constants: `SCENE_SERVER_BROWSER`, `SCENE_DEDICATED_SERVER`,
  `ACTION_DEDICATED_SERVER = "dedicated_server"`.
- CLI: `-- --dedicated-server [--port=N] [--max-rooms=M] [--ready-file=PATH] [--verbose]`.
  The menu validates `--port` (1024–65535) and rejects `--max-rooms`,
  `--ready-file`, `--verbose` without `--dedicated-server`, missing flag
  values, or combining `--dedicated-server` with another action; the server
  scene reads/clamps the values itself via `DedicatedServerConfig`.
- `OnlineRoomsButton` is optional at runtime (`if _online_rooms_button != null`)
  so a merge that drops the scene node still loads the menu without errors;
  the existing 17 `test_main_menu.gd` tests still pass.

If a later main-menu refactor needs to re-apply the entry, the minimal hook is:

```gdscript
const SCENE_SERVER_BROWSER: String = "res://scenes/multiplayer/server_browser.tscn"

func select_server_rooms() -> bool:
	_ensure_refs()
	_clear_status()
	_navigate(SCENE_SERVER_BROWSER)
	return true
```

and add the button under the multiplayer card's `MultiColumn`, connect its
`pressed` signal to `_on_online_rooms_pressed`, include it in the focus list
loop in `_ensure_refs`, and allow `--dedicated-server` in
`parse_launch_args` / `apply_launch_args` (see `scripts/presentation/menus/main_menu.gd`).

For `--max-rooms`, `--ready-file` and `--verbose` the parser accepts both
`--flag=value` and `--flag value`; the server scene receives the raw user args
via `OS.get_cmdline_user_args()`, so no extra launch config hand-off is needed.

## Lead checklist note

`docs/integration/LEAD_CHECKLIST.md` still lists the dedicated main-menu entry
as pending; it can be ticked once the lead verifies menu layout/docs. Do not
revert the main-menu edits unless the HUD/main-menu agent supersedes them with
an equivalent "Online Rooms" entry and `--dedicated-server` shortcut.

## NETWORKING.md status

`docs/NETWORKING.md` was updated (status banner, limitations and
"Path to a dedicated server") to state that a dedicated headless server and
online rooms exist, linking to `docs/DEDICATED_SERVER.md`. **Later on
2026-12-27** the listen-server LAN duel (`NetworkDuel` + its scene + menu
fields + `--host`/`--join`) was removed; dedicated Online Rooms is now the only
networked mode (see `docs/integration/duel_removal.md`) and `docs/NETWORKING.md`
marks the listen-server protocol as legacy reference.

## Files added / touched by this integration

New:
- `scripts/networking/dedicated/{dedicated_server_config,room_registry,duel_room_simulation,dedicated_server_bridge,dedicated_server,dedicated_client_command_endpoint}.gd`
- `scripts/networking/{dedicated_room_client,dedicated_connection_state}.gd`
- `scripts/presentation/match/dedicated_duel_client.gd`
- `scripts/presentation/menus/server_browser.gd`
- `scenes/server/dedicated_server.tscn`
- `scenes/multiplayer/server_browser.tscn`
- `scenes/match/dedicated_duel.tscn`
- `tools/start_dedicated_server.sh`
- `tests/unit/test_dedicated_server_config.gd`,
  `tests/unit/test_room_registry.gd`,
  `tests/unit/test_dedicated_bridge_protocol.gd`,
  `tests/unit/test_duel_room_simulation.gd`,
  `tests/unit/test_dedicated_ui_scenes.gd`
- `tests/multiplayer/dedicated_server_runner.gd`,
  `tests/multiplayer/dedicated_client_runner.gd`,
  `tests/multiplayer/run_dedicated_server_test.sh`
- `docs/DEDICATED_SERVER.md`, `docs/integration/dedicated_server.md`

Edited (existing files):
- `scripts/presentation/menus/main_menu.gd` and
  `scenes/menus/main_menu.tscn` — Online Rooms button + dedicated CLI shortcut
  (only after the 8-minute staleness check).
- `docs/NETWORKING.md` — status/limitations/path-to-dedicated updates only.

Untouched by contract: `duel_network_bridge.gd`, `duel_snapshot.gd`,
`command_rate_limiter.gd`, `network_client_command_endpoint.gd`,
`network_launch_config.gd`, `network_duel.gd/.tscn` (deleted later on
2026-12-27 with the LAN duel mode), `skirmish_world.gd`, `data/*`,
`project.godot`, other agents' tests.

## Known integration notes / limitations

- `ServerBrowser` deliberately builds its UI in code (root name
  `DedicatedServer`, child `Bridge`) and exposes test accessors for headless
  checks; it is not authored in the `.tscn` besides the root/bridge skeleton.
- The dedicated process is a Godot scene run from the project; there is no
  export preset yet. No authentication/encryption, reconnect/resume, AI
  takeover, spectators or >2 players per room.
- `main_menu.gd` is already ~1,240 lines (pre-existing size); the dedicated
  addition is small. New dedicated scripts stay under the 900-line budget.
- Verification summary lives in the final agent report; re-run the commands in
  `docs/DEDICATED_SERVER.md` after shared scene/environment changes from other
  agents (map/hero/navmesh edits can affect both duel modes).
- During this integration the listen-server ENet regression
  (`run_duel_network_test.sh`) failed at `client hero replicated adjacent to
  the host Knight (dist 2.03 > 1.8)` because shared
  `scripts/entities/hero/hero_entity.gd` sets `PATH_DESIRED_DISTANCE = 1.0`.
  Later on 2026-12-27 the listen-server mode and its runner
  (`run_duel_network_test.sh`, `duel_network_runner.gd`) were deleted with the
  local/LAN duel removal (`docs/integration/duel_removal.md`); the dedicated
  ENet tests remain the multiplayer regression target.
