# Skirmish-only main menu (Online Rooms entry removed)

Request (Turkish, verbatim): "sadece skirkish modu kalsın diğer modu kaldır."
Outcome: **Skirmish vs AI** is the only player-facing game mode. The main
menu no longer offers an Online Rooms card or any second mode; the dedicated
server, server browser, skirmish lobby and dedicated duel client stay in the
repository as internal server/developer tooling behind the CLI/export/tests.

## What changed

- `scenes/menus/main_menu.tscn`
  - Removed `MultiplayerCard` (and its `MultiMargin`, `MultiColumn`,
    `MultiTopRow`, `MultiGlyphHost`, `MultiHeadingBox`, `MultiKicker`,
    `MultiHeading`, `MultiHelper`, `OnlineRoomsButton`, `StatusSlot` nodes) and
    the four now-unused styleboxes (`StyleCard`, `StyleButtonNormal`,
    `StyleButtonHover`, `StyleButtonPressed`).
  - `Body` now holds one wide hero card (`SinglePlayerCard`, 1040 px design
    width, centred) with: glyph, kicker `SINGLE-PLAYER  ·  SKIRMISH`, heading
    `Skirmish vs AI`, an `AVAILABLE NOW` gold pill, a rewritten description
    ending in "Wars of Zurna currently offers Skirmish mode only.", a divider, a
    2-column x 3-row feature grid (Economy; Ages and Research; Army and
    Counters; Nations and Heroes; Fog of War and Stances; Test Valley), the
    existing primary gold `SkirmishButton` CTA and a one-line caption.
  - `StatusLabel` (launch-argument error feedback) moved out of the removed
    card to a hidden-by-default centred row in `PageMargin/Page`; it is still
    `%StatusLabel`, still driven by `apply_launch_args` errors.
- `scripts/presentation/menus/main_menu.gd` (967 lines)
  - Removed `SCENE_SERVER_BROWSER`, `select_server_rooms()`,
    `_online_rooms_button`, `_on_online_rooms_pressed()`, the
    `MultiplayerCard` glyph hookup and the unused `KIND_MULTIPLAYER` /
    `_draw_banners()` glyph path. `_set_menu_buttons_blocked()` now covers
    Skirmish, Quit, Settings and Help only.
  - Kept intact: `--skirmish [--nation=...] [--enemy-nation=...]`,
    `--gallery`, `--dedicated-server [--port=...] [--max-rooms=...]`,
    `--ready-file`, `--verbose`, the `dedicated_server` export feature route
    (`BuildInfo.is_dedicated_server_build()`), `SCENE_DEDICATED_SERVER` and
    the launch-arg error status path.
- `scripts/presentation/ui/help_content_sections.gd`: added an Onboarding row
  "Game modes / Skirmish only" stating Wars of Zurna currently offers Skirmish vs
  AI as its only game mode and that the main menu opens nation select and then
  a local match against the AI.
- `README.md`: status banner, main-menu overview, dedicated-server bullet,
  quick-start comment, dedicated-server details line and known limitations now
  describe Skirmish as the only player-facing mode and the dedicated 1v1 duel
  rooms/server browser/lobby as internal tooling (CLI, dedicated export, tests)
  not linked from the main menu.
- Left untouched on purpose: `scenes/multiplayer/server_browser.tscn`,
  `scenes/menus/skirmish_lobby.tscn`, `scenes/server/dedicated_server.tscn`,
  `scenes/match/dedicated_duel.tscn`, `scripts/networking/**`,
  `scripts/presentation/menus/server_browser.gd`/`skirmish_lobby.gd`, and
  `scripts/presentation/match/dedicated_duel_client.gd` (its
  "Not connected to a server room" text is internal tooling copy now that the
  client has no main-menu entry).

## Layout verification

Design canvas is 1600x900 scaled uniformly (0.8x at 1280x720).
Measured by `tests/unit/test_main_menu.gd` and the screenshot harness:

| Viewport | Card rect | CTA rect | Initial focus |
|---|---|---|---|
| 1600x900 | (280, 327) 1040x451, centred | (320, 658) 960x58 | `SkirmishButton` |
| 1280x720 | (224, 261.6) 832x360.8, centred | (256, 526.4) 768x46.4 | `SkirmishButton` |

Keyboard: initial focus is the Skirmish CTA; Tab cycles through all four
focusable buttons (Help, Settings, Quit, Skirmish) and wraps back to Skirmish;
Enter on Skirmish emits `navigation_requested` for
`res://scenes/menus/nation_select.tscn`.

## Tests and exact results

Updated tests:

- `tests/unit/test_main_menu.gd` (13 tests, all pass in
  `/tmp/opencode/sk_menu3.log`): no `MultiplayerCard`/`OnlineRoomsButton`/
  glyph/status-slot nodes, no "Online Rooms"/"Dedicated Server"/"MULTIPLAYER"
  label copy, `Body` has exactly one child, feature bullets present, 1600x900
  and 1280x720 hero-card layout/centring/no-overlap checks, Tab focus cycle +
  Enter navigation, `select_server_rooms`/`SCENE_SERVER_BROWSER` gone while
  internal tooling scenes still exist and `--dedicated-server` still parses,
  launch-arg error `StatusLabel` still works, Settings/Help blocking still
  works.
- `tests/unit/test_menu_and_duel_hud_visuals.gd` (3 tests, pass): single
  Skirmish card style, warm badge pill, gold CTA vs slate secondary buttons, no
  multiplayer card/glyph.
- `tests/unit/test_qa_menu_clicks.gd` (3 tests, pass): real mouse click on
  Skirmish opens nation select; removed Online Rooms nodes asserted absent;
  exactly four visible buttons, none labelled Online Rooms; Enter activates
  initial focus; Settings overlay real-click flow unchanged.
- `tests/unit/test_dedicated_ui_scenes.gd` (6 tests, pass): main menu has no
  Online Rooms entry/helper and the Skirmish click leaves dedicated connection
  state untouched; `server_browser.tscn` still instantiates as internal tooling
  with its lobby chat; direct `--dedicated-server` launch parsing still works.
- `tests/unit/test_release_config.gd` (8 tests, pass): presets, dedicated
  feature route in `main_menu.gd`, export scripts and README/RELEASE docs
  checks all pass.
- `tests/integration/test_help_flow.gd` (4 tests, pass): Help button opens the
  codex over the rewritten menu, menu buttons inert underneath, Esc restores
  focus (loop updated from removed `%OnlineRoomsButton` to `%SettingsButton`).
- `tests/unit/test_ui_copy_hygiene.gd`: passed on the menu/help/readme files
  touched here (`/tmp/opencode/sk_menu4.log`, 9 tests, 0 failed). A later
  final rerun (`/tmp/opencode/final_hygiene.log`) flags
  `scripts/presentation/match/network_match_hud.gd:286` (`"Waiting for match
  events..."`), a file owned by another agent and modified concurrently
  (02:50); it is not part of this task and was left untouched.
- `res://tools/run_content_validation.gd`: PASSED (0 errors, 0 warnings).
- `tests/unit/test_code_hygiene.gd`: the menu files changed here pass typed
  public functions, discoverability and debug-marker checks. The file size
  budget check on the final rerun (`/tmp/opencode/final_hygiene.log`) reports
  two concurrently edited files outside this task:
  `network_skirmish_match.gd` (1031 lines) and `skirmish_lobby.gd` (1013
  lines); both are owned by other agents and were not touched here.
  `main_menu.gd` is 967 lines.

Not run for this change: full `test_skirmish_lobby_ui.gd` suite (backend files
untouched); `test_dedicated_ui_scenes.gd` exercises the browser scene
instantiation and lobby chat.

## Screenshots

Harness `/tmp/opencode/sk_only_shots.gd`, saved under
`/tmp/opencode/skirmish_only/`:

- `01_main_menu_1600x900.png`: single centred Skirmish hero card, feature
  grid, gold CTA, top bar (Help / Settings / Quit), footer hint.
- `02_help_overlay_1600x900.png`: Help Codex Start Here over the menu.
- `03_main_menu_1280x720.png`: same layout at 0.8x, no clipping or overlap.
- `04_help_overlay_1280x720.png`: Help Codex at 1280x720.

Inspected: no empty second column, no Online Rooms copy, card and CTA stay
inside the frame with breathing room above the footer at both sizes.
