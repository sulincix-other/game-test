# Main menu Multiplayer option button

Newest user request (Turkish verbatim): "ana ekrana multiplayer seçeneği tuşunu da koy gerisine sonra devam edelim."

The main menu's single mode card now carries a prominent **Multiplayer** button under
the gold **Skirmish vs AI** CTA. It opens the existing online room browser
(`res://scenes/multiplayer/server_browser.tscn`), from which players connect to a
dedicated server, host or join a skirmish room (up to 8 seats), enter the
skirmish lobby and hand off to the shared-HUD networked skirmish match scene.

## Behavior

- `%MultiplayerButton` (`MultiplayerButton` in `SinglePlayerCard/SingleColumn`):
  visible, keyboard focusable, secondary slate/gold-border style, 48 px design height,
  tooltip "Browse or host online skirmish rooms". It emits
  `navigation_requested("res://scenes/multiplayer/server_browser.tscn")` via
  `MainMenu.select_multiplayer()`; with navigation disabled it only emits, matching
  the Skirmish flow. Navigation does not touch `NetworkLaunchConfig` or
  `DedicatedConnectionState`.
- `%SkirmishButton` keeps initial keyboard focus and still opens nation select.
- Focus order / Tab cycle: Skirmish → Multiplayer → Help → Settings → Quit → wrap.
  Settings/Help modals disable the Multiplayer button's focus along with the others.
- Card copy: "Play locally against the AI or go online in Multiplayer." and caption
  "Skirmish vs AI is local; Multiplayer opens the online room browser and lobby."
  The old `MultiplayerCard` / `OnlineRoomsButton` nodes remain removed.

## Files

- `scenes/menus/main_menu.tscn`: `MultiplayerButton` added under `SingleColumn`
  before `SkirmishCaption`; description/caption copy updated.
- `scripts/presentation/menus/main_menu.gd`: `SCENE_SERVER_BROWSER`,
  `select_multiplayer()`, `_on_multiplayer_pressed()`, ref/focus wiring.
- `scripts/presentation/ui/help_content_sections.gd`: Game modes card now explains
  local Skirmish vs AI and online Multiplayer room browser/lobby.
- Tests updated: `tests/unit/test_main_menu.gd`, `tests/unit/test_qa_menu_clicks.gd`,
  `tests/unit/test_dedicated_ui_scenes.gd`, `tests/unit/test_menu_and_duel_hud_visuals.gd`.
- README updated; `skirmish_only_mode.md` documents the earlier removed Online Rooms
  card, now superseded by the new Multiplayer button.

## Validation

Targeted batch once: `test_main_menu`, `test_qa_menu_clicks`,
`test_dedicated_ui_scenes`, `test_menu_and_duel_hud_visuals`, `test_help_flow`,
`test_ui_copy_hygiene`, `test_code_hygiene` (see LEAD_CHECKLIST for exact results).
