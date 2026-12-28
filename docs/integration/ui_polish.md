# UI Polish — Theme, HUD Layout, Resources and Top-Right Chat/Menu

Owner: UI-POLISH agent. This document records the visual polish pass, the
minimap-side resource addendum, the HUD layout revision (removed duplicate top
resource list and title card, added top-right menu button and compact chat box)
and the handoff notes for lead-owned files.

No external fonts, textures or UI packs were added. All icons are procedural
drawings and the theme uses `FontVariation` roles over the Godot fallback font.

---

## 1. Requested behavior (acceptance summary)

1. Remove the duplicated horizontal resource list at the top of the screen.
   Keep exactly one readout per resource: the vertical stockpile panel directly
   above the minimap, together with the idle-worker button.
2. Remove the top-left game title and map/nation subtitle card from the live
   skirmish HUD. Keep match objective information in a slim strip.
3. Add top-right controls: a clear Menu button (opens the existing pause/menu
   flow, keyboard focusable, tooltip `Menu (Esc)`) and a compact message/chat
   box wired to the existing chat rules/panel. Enter sends, Esc exits chat focus
   without opening pause, clicking the world releases chat focus. Supports the
   offline skirmish local echo and the existing dedicated room chat client
   contract for multiplayer rooms.
4. Borrow Age of Empires II UI/UX principles without changing Wars of Zurna's
   premium medieval-fantasy theme or breaking the icon-first 3D command menu.
5. Keep the HUD valid at 1600x900 and 1280x720: no overlaps between top-right
   controls, objective strip, toasts, resource column, minimap, command menu,
   right tool slots or overlays.

---

## 2. Theme, typography and copy pass

Shared theme: `scripts/presentation/ui/wars_of_zurna_theme.gd` (`WarsOfZurnaTheme`,
`RefCounted`). It exposes palette constants, `FontVariation` roles
(`body`, `strong`, `button`, `heading`, `display`, `hero`, `kicker`) and
styleboxes for panels, inputs and buttons, plus code helpers
(`apply_button_role`, `apply_line_edit`, `get_theme`). It is applied at menu,
overlay and HUD roots.

- Palette: deep navy/slate backgrounds, brass/gold borders and highlights,
  parchment/cream text, moss green for confirmation, crimson for danger.
- Type: serif/display headings, clean body/button text, tracked kicker labels,
  built on the engine fallback font with `FontVariation` weights and spacing.
- Variations: `HudPanel`, `CardPanel`, `KickerLabel`, `GhostButton`,
  `PrimaryButton`, `DangerButton`, `ToggleButton`, `TabButton` and related
  styles are reused across menus, pause/settings overlays and the in-match HUD.
- Copy: all user-facing text is English; no Turkish characters and no ellipsis
  abbreviations in scripts/scenes. Earlier copy fixes: map size preset
  `"Huge (Devasa)"` to `"Huge"`, nation setup caption
  `"MATCH SETUP · NEXT MATCH"`, main-menu skirmish blurb now describes
  destroying the enemy Town Center, and the settings helper text for the
  controls card now points at the skirmish command menu instead of the old
  top-right hint area.

Earlier verified fixes kept in place:
- `building.house` 2D glyph (timber-frame cottage) in `SkirmishHudIcons`.
- Town Center fixture migration in owned HUD tests (`building.town_center`).
- Menu music controller hookup in `main_menu.gd`, `nation_select.gd` and
  `server_browser.gd`.
- `SkirmishHud.set_local_player_id()` and `set_input_controller()` compatibility.

---

## 3. Minimap-side stockpile column, tooltips and idle button (addendum)

Files:
- `scripts/presentation/hud/resource_hud_rates.gd` (`ResourceHudRates`, pure
  rate/worker/copy helper).
- `scenes/ui/skirmish_hud.tscn` (` ResourceColumn`, `IdleWorkersButton`,
  `ResourceTooltip`; extended with `ResourceRowPopulation`).
- `scripts/presentation/skirmish/skirmish_hud.gd`.
- `tests/unit/test_resource_hud_rates.gd`.
- `tests/integration/test_skirmish_hud_resource_panel.gd`.

Behavior:
- Rows in fixed order Wood, Stone, Gold, Food with 2D resource glyphs, names
  and large readable numerals, then a Pop row (`used / cap`) added so the
  removed top population readout still has exactly one visible home.
- The column is stacked directly above the Idle workers button and minimap,
  sharing the minimap left edge and staying aligned at both resolutions.
- Hover tooltips use a custom `%ResourceTooltip` panel (not OS tooltips). Wood
  tooltip example: `Wood — +114 / min · 1 worker (1 gathering, 0 delivering)`.
  Rolling window is 30 seconds with a 5 second floor divisor and positive
  wallet deltas only.
- Idle worker button text: `Idle workers: N`; tooltip:
  `Select idle worker (.) — Shift+click selects all idle workers`. It uses the
  input controller idle API when present and falls back to world worker
  classification; Shift+click selects all idle workers. At zero the button is
  dimmed and disabled for selection.
- Tooltip hides on hover exit, HUD hide (`H`), pause input block and result
  overlay.
- Rates/worker classification normalizes node kinds (`wood`/`logs`/tree to
  wood and similar aliases; field buildings to food) and tracks gather,
  deliver and carry phases.

---

## 4. HUD layout revision (current request)

### 4.1 Removed from the live HUD

- `Root/TitleCard` (`GameTitleLabel`, `MapSubtitleLabel`, title rule, nation/map
  subtitle). Removed from `scenes/ui/skirmish_hud.tscn` and all HUD code.
- `Root/ResourceBar` and all top-bar resource/population icons, labels and
  value updates. No `ResourceBar` node exists anywhere in the HUD tree.
- Top-left title/subtitle no longer renders `WARS OF ZURNA` or the map/nation line
  during play. The minimap keeps its own small map title label (`Test Valley
  #4242`), which is a different control inside `SkirmishMinimap`.
- Match metadata is kept as data for hosts/tests: `set_map_name(text)` stores
  the string (no rendering), `get_map_name()` returns it, and
  `set_map_subtitle(text)` is a compatibility alias. The existing call in
  `skirmish_match.gd` line 187 continues to compile unchanged.

### 4.2 New top band

- `Root/MatchStrip` (`%MatchStrip`, `PanelContainer`, `HudPanel` style):
  slim centred objective pill. Contains `ObjectiveKicker` (`%ObjectiveKicker`,
  `OBJECTIVE`) and `ObjectiveLabel` (`%ObjectiveLabel`, text
  `Destroy the enemy Town Center (red)`). The kicker auto-hides only when the
  available centered width would collide with the top-right bar. Objective
  copy comes from `SkirmishHud.OBJECTIVE_TEXT`.
- `Root/TopRightBar` (`%TopRightBar`, `HBoxContainer`, 8 px separation):
  - `ChatBox` (`%ChatBox`, `PanelContainer`, `HudPanel` style, 288 px min width,
    319 px actual at current font metrics, 43 px tall):
    - `ChatGlyph` (`%ChatGlyph`, `action.chat` 2D glyph).
    - `ChatInput` (`%ChatInput`, `LineEdit`, focus clickable, max length
      `ChatPolicy.MAX_MESSAGE_LENGTH` = 160, placeholder `Message all`,
      tooltip `Message all — Enter to send, Esc to cancel`; unavailable
      placeholder `Chat unavailable`).
    - `ChatSendButton` (`%ChatSendButton`, `Send`, tooltip
      `Send message (Enter)`).
    - `ChatLogButton` (`%ChatLogButton`, `Chat`, tooltip `Toggle chat log`,
      appends unread count while messages are unread).
    - `ChatUnreadBadge` (`%ChatUnreadBadge`, hidden at zero, caps at `9+`).
  - `MenuButton` (`%MenuButton`, `Menu`, tooltip `Menu (Esc)`,
    `focus_mode = FOCUS_ALL`, fills the bar height, 88x43).
- `Root/ChatPanel` (runtime `ChatPanel` child created in `_ready`, full-rect
  host, rendered below the result overlay): runs in new log-only companion
  mode (`ChatPanel.set_log_only(true)`), docked below `TopRightBar` with a
  dynamic compact height (`CHAT_PANEL_MIN_HEIGHT` 112, max 240, base 78,
  18 px per rendered line, +18 when a notice is visible).

Measured geometry (logical pixels, headless + rendered checks):

| Node | 1600x900 rect (x, y, w, h) | 1280x720 rect (x, y, w, h) |
|---|---|---|
| `Root/MatchStrip` | 629, 16, 342, 32 | 469, 16, 342, 32 |
| `Root/TopRightBar` | 1165, 16, 415, 43 | 845, 16, 415, 43 |
| `Root/TopRightBar/ChatBox` | 1165, 16, 319, 43 | 845, 16, 319, 43 |
| `Root/TopRightBar/MenuButton` | 1492, 16, 88, 43 | 1172, 16, 88, 43 |
| `Root/ResourceColumn` | 20, 438, 168, 178 | 20, 258, 168, 178 |
| `Root/IdleWorkersButton` | 20, 620, 168, 34 | 20, 440, 168, 34 |
| `Root/Minimap` | 20, 664, 200, 216 | 20, 484, 200, 216 |
| `Root/CommandMenu` | 230, 664, 1298, 216 | 230, 484, 978, 216 |
| `ChatPanel` open (2 lines, 1600) | 1200, 67, 380, 114 | n/a |
| `ChatPanel` open (3 lines, 1280) | n/a | 880, 67, 380, 132 |

The top-right bar hugs the 20 px right margin, starts 16 px from the top and
keeps at least 34 px clear of the centred objective strip at 1280x720. The
open chat log right-aligns with the bar, sits 8 px below it and never overlaps
the match strip, minimap, command menu, stockpile column, idle button, feedback
toast, tool rail or result overlay.

### 4.3 Chat behavior

- Offline skirmish (default): the compact `ChatInput` text is copied into
  `ChatPanel.set_text()` and submitted through `submit_current_text()`, so
  `ChatPolicy.parse_input()` prefixes (`/t`, `/all`, plus the domain-policy
  Turkish aliases kept in `chat_policy.gd`) and validation notices are reused.
  Accepted messages clear the compact box, stay focused, open the log and
  append a local echo entry built with `ChatPolicy.make_entry()` and
  `append_local_entry()`. The offline log starts with
  `Local skirmish chat. AI opponents do not reply.`
- Enter in the compact box submits; the Send button submits the same path.
  Blank messages show `Message is empty.`; `/t` without an ally shows
  `No allies to message.` in the open log notice.
- Focus/typing opens the log; clicking outside the chat box/log (world click)
  releases focus and closes the log. Esc in the compact box is consumed with
  `accept_event()`, releases focus and closes the log, so `SkirmishMatch`
  `_unhandled_input` does not open the pause menu. Typing a HUD hotkey letter
  (for example `H`) in the focused box is consumed by the `LineEdit` and does
  not toggle the HUD.
- HUD hide (`H`), `set_input_blocked(true)` (pause), result overlay and
  `set_hud_visible(false)` close the log, release chat focus and lock the chat
  input/send button; restoring re-enables them. `close_secondary_panel()` closes
  an open chat log on Esc before the pause fallback.
- Menu button: emits `menu_requested` and calls
  `get_parent().open_pause_menu()` when the host exposes that method (the
  SkirmishMatch parent does), so a real click or keyboard activation opens the
  existing pause menu without editing `skirmish_match.gd`. The method is
  idempotent via the match's pause guard.
- Multiplayer relay adapter: `configure_chat(chat_client: Object, local_slot:
  int = 1, local_team_id: int = 0, local_player_name: String = "Player")` binds
  a `DedicatedRoomClient`-shaped object (signals `chat_changed`,
  `chat_notice(message)`; methods `can_use_chat()`, `send_chat(channel_or_text,
  text = null) -> Error`, `get_chat_entries()`, `get_unread_chat_count()`,
  `mark_chat_read()`, optional `has_team_ally()`, `get_local_team_id()`).
  Submitted messages are routed to `send_chat(channel, text)`; entries, unread
  count, availability/placeholder, read marking and relay notices sync from the
  client. Passing `null` returns to the offline local echo and resets the log.
- `ChatPanel` log-only mode hides its own input row, Enter/Esc/Tab key hint,
  ALL/TEAM channel chips and toggle button, and never grabs keyboard focus; the
  compact top-right input is the single input. `ChatPanel.set_entries`,
  `append_local_entry`, `submit_current_text`, `set_notice`, `open_chat`,
  `close_chat` and rendering stay unchanged for other hosts (lobby card, duel).

### 4.4 New / changed public API on `SkirmishHud`

Signals:
- `menu_requested()`
- `chat_message_submitted(channel: StringName, text: String)`

New query/command API (all typed):
- Top band: `get_match_strip() -> Control`, `get_objective_label() -> Label`,
  `get_objective_text() -> String`, `get_top_right_bar() -> Control`,
  `get_menu_button() -> Button`, `get_menu_button_text() -> String`,
  `get_menu_button_tooltip() -> String`, `press_menu_button() -> bool`.
- Chat: `get_chat_box() -> Control`, `get_chat_input() -> LineEdit`,
  `get_chat_send_button() -> Button`, `get_chat_log_button() -> Button`,
  `get_chat_unread_badge() -> Label`, `get_chat_panel() -> ChatPanel`,
  `is_chat_log_open() -> bool`, `is_chat_input_editable() -> bool`,
  `is_chat_input_focused() -> bool`, `get_chat_input_text() -> String`,
  `set_chat_input_text(text: String) -> void`,
  `press_chat_send_button() -> bool`, `get_chat_rendered_lines() -> Array[String]`,
  `get_chat_unread_count() -> int`,
  `configure_chat(chat_client: Object, local_slot: int = 1, local_team_id: int = 0, local_player_name: String = "Player") -> void`.
- Map metadata: `set_map_name(map_name: String) -> void` retained,
  `set_map_subtitle(map_name: String) -> void` compatibility alias,
  `get_map_name() -> String` retained.
- Population: existing `update_population(used, cap)`, `get_population_text()`
  and `get_population_used()`/cap style getters stay; the visible readout now
  lives at `%ResourceColumn/.../ColumnPopulationValue` as `used / cap`.

New theme/copy constants: `OBJECTIVE_TEXT`, `MENU_BUTTON_TEXT`,
`MENU_BUTTON_TOOLTIP`, `CHAT_PLACEHOLDER`, `CHAT_UNAVAILABLE_PLACEHOLDER`,
`CHAT_INPUT_TOOLTIP`, `CHAT_SEND_BUTTON_TEXT`, `CHAT_SEND_BUTTON_TOOLTIP`,
`CHAT_LOG_BUTTON_TEXT`, `CHAT_LOG_BUTTON_TOOLTIP`, `CHAT_SYSTEM_LINE`,
`LOCAL_PLAYER_NAME`, `TOP_RIGHT_BAR_WIDTH`, `CHAT_PANEL_WIDTH`,
`CHAT_PANEL_MIN_HEIGHT`, `CHAT_PANEL_MAX_HEIGHT`, `CHAT_PANEL_BASE_HEIGHT`,
`CHAT_PANEL_LINE_HEIGHT`, `CHAT_PANEL_NOTICE_HEIGHT`, `CHAT_PANEL_GAP`.

Removed HUD nodes / fields: `Root/TitleCard`, `Root/ResourceBar`,
`GameTitleLabel`, `MapSubtitleLabel`, `ResourceSubLabel`, top-bar
`WoodIcon`/`StoneIcon`/`GoldIcon`/`FoodIcon`/`PopulationIcon`,
`WoodLabel`/`StoneLabel`/`GoldLabel`/`FoodLabel`/`PopulationLabel`, and the
private `_title_card`, `_resource_bar`, `_map_subtitle_label`,
`_apply_map_subtitle()` styling helper. Formatting helpers such as
`SkirmishHudFormat.format_resources` and `get_resource_text()` remain for
compatibility with existing tests/tools; they no longer render in the live HUD.

Other files:
- `scripts/presentation/skirmish/skirmish_hud_icons.gd`: added `action.chat`
  and `action.menu` known keys and 48x48 procedural drawings.
- `scripts/presentation/hud/chat_panel.gd`: added `set_log_only(enabled: bool)`
  and `is_log_only() -> bool`; log-only mode hides toggle/channel chips/input
  row/key hint and keeps the toggle hidden across `close_chat()`.
- `scenes/ui/skirmish_hud.tscn`: removed TitleCard/ResourceBar, added
  MatchStrip, TopRightBar (ChatBox + MenuButton), ResourceRowPopulation.

### 4.5 Lead-owned `skirmish_match.gd` call sites

`skirmish_match.gd` is not edited by this pass. Current call sites remain
compatible:

```gdscript
# Line 187 — still compiles; now stores metadata only (no TitleCard render).
_hud.set_map_name("%s | %s vs %s | Skirmish" % [
    map_title, player_nation_name, enemy_nation_name
])

# Menu button needs no match change: HUD calls get_parent().open_pause_menu()
# when the parent exposes it (SkirmishMatch does), and also emits menu_requested.

# Optional multiplayer room chat binding where a room client is available:
_hud.configure_chat(room_client, local_slot, room_client.get_local_team_id(), display_name)
# Optional explicit menu hookup instead of the parent fallback:
_hud.menu_requested.connect(_on_menu_requested)
```

Existing `_hud.set_local_player_id(LOCAL_PLAYER_ID)` and
`_hud.set_input_controller(_input_controller)` calls stay unchanged. Esc chat
handling is consumed in the compact `LineEdit` before `SkirmishMatch`
`_unhandled_input`; `close_secondary_panel()` now also closes the chat log.

### 4.6 Lead-owned `tests/integration/test_skirmish_match.gd` migration notes

Not edited here. At handoff time these assertions still assume the old HUD:

- Around lines 831-834: `hud.get_node_or_null(^"Root/TitleCard")` and a click
  block assertion on it. Replace with `hud.get_match_strip()` and
  `hud.get_top_right_bar()` (both expose `get_global_rect()` and are returned
  by `_is_point_over_visible_card()`).
- Around line 886 and line 2854: `_visible_hud_cards` lists include
  `"TitleCard"` and `"ResourceBar"`. Replace them with `"MatchStrip"` and
  `"TopRightBar"`; chat log is a runtime `ChatPanel` child checked through
  `hud.get_chat_panel().get_panel_rect()` when open.
- Line 190 `hud.get_map_name()` still works (metadata string unchanged).
- Other failures observed when running the lead test earlier come from parallel
  agent changes (starter Campfire to Town Center fixtures, population/cost
  values, command tile width 76 and height 84) and are outside this UI pass.

---

## 5. Age of Empires II UI/UX reference (research notes)

Sources consulted on 2026-12-27 (no assets copied, only UX principles):

- Age of Empires Series Wiki — User interface:
  https://ageofempires.fandom.com/wiki/User_interface
- Age of Empires official — Controlling Your Empire & Gathering Resources
  (Lessons 2-7: stockpile, population, idle villagers, menu bar, command menu,
  minimap): https://www.ageofempires.com/learn-to-play/control-resources-aoe2/
- Age of Empires official — Match Goals & Hotkeys (grid hotkeys, idle villager
  `.` shortcut): https://www.ageofempires.com/learn-to-play/match-goals-aoe2/
- Age of Empires Series Wiki — Hotkey:
  https://ageofempires.fandom.com/wiki/Hotkey
- Raul Pineda — Age of Empires II UI & UX analysis (three-zone layout and
  information clarity): https://raulpinedadev.com/aoe
- Daniel Azar — Modding Age of Empires II: Definitive Edition for 4K UltraWide
  Displays (widgetui panel anatomy, eye-travel analysis):
  https://www.appzar.com.ar/posts/aoe2-de-4k-ultrawide-ui-mod/

Adopted principles:
- Keep the centre viewport clear and concentrate persistent information in
  compact clusters: resources, population and idle-worker control sit together
  with the minimap; the top edge carries only the objective strip and global
  utilities (chat, menu).
- Large readable resource numerals with icon plus name, hover details showing
  production rate and worker breakdown, and an idle-worker button with its
  cycle shortcut and Shift+click select-all hint.
- Contextual bottom command panel driven by selection, icon-first grid with
  hotkey hints and page controls; no hidden submenu menus bolted onto the HUD.
- Top-right global utilities: compact chat input plus log toggle with unread
  badge, tooltip shortcut hints (`Menu (Esc)`, Enter/Esc in chat), and a menu
  button that opens the pause/settings/resign flow.
- Avoid duplicated readouts: a resource or population value has one visible
  home; secondary detail appears on hover instead of adding permanent chrome.

Preserved Wars of Zurna differences (deliberate, concept intact):
- Minimap remains bottom-left with the command menu to its right; the stockpile
  column stacks directly above the minimap sharing its left edge (existing
  Wars of Zurna match tests pin the bottom-left minimap and menu geometry).
- Premium medieval-fantasy theme: slate/navy panels, brass/gold borders, serif
  display headings, procedural 2D glyphs and rendered 3D building thumbnails.
- Hybrid hero/RTS HUD elements (hero chip, selection card, combat log, controls
  list, result overlay, right tool rail) stay intact apart from removing the
  duplicated title and resource bar.
- No Age of Empires art, sprites, fonts, sounds or layout data were imported.

---

## 6. Tests

Owned test files updated/added:
- `tests/unit/test_resource_hud_rates.gd` (addendum pure helper, 13 tests).
- `tests/integration/test_skirmish_hud_resource_panel.gd` (resource column and
  tooltip tests, idle button, single readout and no TitleCard/ResourceBar,
  objective strip, top-right bar/menu/chat layout at 1600x900 and 1280x720,
  real click and keyboard pause flow, enter/esc/click-world chat focus rules,
  validation notices, HUD hide/pause/result states, relay client adapter with a
  fake `DedicatedRoomClient` shape).
- `tests/unit/test_skirmish_hud_icons.gd` (new `action.chat`/`action.menu`
  coverage, including distinct non-fallback pixels).
- `tests/unit/test_skirmish_hud_visibility.gd` (asserts TitleCard/ResourceBar
  removed, match strip/top-right bar/chat box/menu button visible).
- `tests/integration/test_skirmish_hud_contextual.gd`,
  `tests/integration/test_skirmish_hud_pass3b.gd`,
  `tests/integration/test_integrated_command_menu.gd` (no stale
  TitleCard/ResourceBar geometry checks; assert clear of MatchStrip,
  TopRightBar, ResourceColumn, IdleWorkersButton).
- `tests/unit/test_settings_menu.gd` (updated helper copy assertion).
- Earlier owned suites touched: `tests/unit/test_main_menu.gd`,
  `tests/unit/test_map_size_presets.gd`, `tests/unit/test_qa_menu_clicks.gd`,
  `tests/unit/test_match_hud.gd`, `tests/unit/test_menu_and_duel_hud_visuals.gd`
  (expectations kept in sync; `MatchHud` for dedicated duel was not redesigned).

Commands used:
- Import check: `timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64
  --headless --path /home/a/test/game --import`
- Suites: `SUITES="res://tests/...,res://tests/..." timeout 280
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path
  /home/a/test/game --script /tmp/opencode/run_suite.gd`
- Content validator: `timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64
  --headless --path /home/a/test/game --script
  res://tools/run_content_validation.gd`
- Code hygiene is always run last: `tests/unit/test_code_hygiene.gd`.

Final verification results are recorded in section 8.

---

## 7. Screenshots

Directory `/tmp/opencode/ui_polish/final/` (theme/copy pass plus minimap-side
resource addendum, old top layout): 38 images at 1600x900 and 1280x720 for
menus (main menu, settings Game/Controls, nation select, game setup, map
select, server browser), HUD (build page 1/2, worker, building, age, controls,
log, result, pause) and resource tooltips/idle zero. Logs:
`final_menus.log`, `final_match_1600.log`, `final_match_1280.log`.

Directory `/tmp/opencode/ui_polish/final2/` (current HUD layout, both
resolutions; logs `final2_match_1600.log` and `final2_match_1280.log`):
- Full HUD: `hud_build_*`, `hud_build_page2_*`, `hud_worker_*`,
  `hud_building_*`, `hud_age_*`, `hud_controls_*`, `hud_log_*`,
  `hud_result_*`, `pause_*`, `hud_chat_open_*`.
- Top-right close-up with Menu and compact message box:
  `hud_top_right_*`; chat log open: `hud_top_right_chat_open_*`.
- Bottom cluster: `hud_bottom_left_minimap_resources_*` (minimap, stockpile
  column with Pop row, idle button) and `hud_bottom_band_*` (adds command menu
  and right tool rail).
- Hover tooltip and idle button: `hud_resources_tooltip_*`,
  `hud_resources_tooltip_closeup_*`, `hud_idle_tooltip_*`,
  `hud_idle_tooltip_closeup_*`, `hud_idle_zero_*`.

Visual scorecard (self review, out of 10; current layout shots for HUD,
`final/` for menus since menus did not change apart from no visual changes):

| Surface | 1600x900 | 1280x720 | Notes |
|---|---|---|---|
| Main menu | 9.0 | 9.0 | Strong fantasy frame, clear hierarchy and primary action |
| Settings (Game/Controls) | 8.5 | 8.5 | Consistent modal, readable controls and footer |
| Nation select | 8.5 | 8.0 | Dense but organized; right detail card stays legible |
| Game setup | 8.5 | 8.5 | Clear cards, chips and live summary |
| Map select | 8.5 | 8.0 | Readable cards, previews and tags; lower row breathing room |
| Server browser | 8.0 | 7.5 | Functional and clean; empty state dominates by design |
| HUD build/worker | 8.5 | 8.0 | Single stockpile cluster, clear tiles and page hints |
| HUD building/age | 8.5 | 8.0 | Tabbed building actions, readable costs/states |
| HUD controls/log | 8.0 | 8.0 | Clear key hints and log rows; dense list rows |
| Result overlay | 8.5 | 8.5 | Clear victory/defeat hierarchy and restart prompt |
| Pause menu | 8.5 | 8.5 | Cohesive stack, hotkey hint matches actions |
| Top-right menu + chat | 8.5 | 8.0 | Compact, docked log, unread badge, clear Menu button |
| Minimap stockpile + idle | 8.5 | 8.0 | Large numerals, tooltip breakdown, clear idle state |

Known non-owned visual note: the hero-mode chip near the bottom centre can
overlap the CommandMenu footer in some captures; that chip belongs to the hero
HUD workstream, not this pass.

---

## 8. Final verification

Run on 2026-12-27 after the HUD multi-option upgrade pass and the map-select
visual pass (parallel agents were still editing `scripts/domain/maps/**` and
world content; see notes below).

| Check | Command | Result |
|---|---|---|
| Import | `timeout 90 Godot --headless --path /home/a/test/game --import` | Exit 0, 0 `SCRIPT ERROR` / parse errors (`final_import.log`) |
| Map-select + setup suites | `SUITES="res://tests/integration/test_map_select.gd,res://tests/unit/test_map_select_visuals.gd,res://tests/integration/test_game_setup_page.gd,res://tests/integration/test_map_archetypes.gd"` | 35 tests, 30 passed, 5 failed (all 5 in `test_map_archetypes.gd`; see note) |
| HUD upgrade + regressions | `SUITES="test_hud_upgrade_options,test_hud_building_tiles,test_skirmish_hud_visibility,test_skirmish_hud_icons,test_all_icon_thumbnails,test_integrated_command_menu,test_skirmish_hud_contextual"` | 42 tests, 0 failed (`final_hud_batch.log`) |
| HUD world upgrade flow | `SUITES="res://tests/integration/test_skirmish_hud_pass3b.gd"` | 7 tests, 6 passed, 1 failed (see note) |
| UI copy hygiene | `SUITES="res://tests/unit/test_ui_copy_hygiene.gd"` | 3 tests, 0 failed |
| Content validator | `Godot --headless --path /home/a/test/game --script res://tools/run_content_validation.gd` | `RESULT: PASSED (0 error(s), 0 warning(s))`, 186 `.tres` scanned |
| Code hygiene (LAST) | `SUITES="res://tests/unit/test_code_hygiene.gd"` | 4 tests, 0 failed |

- Map-select suites: `test_map_select.gd` (12 passed), `test_map_select_visuals.gd`
  (5 passed), `test_game_setup_page.gd` (13 passed).
- Note on parallel work: the 5 failures and 104 `SCRIPT ERROR` lines in
  `final_map_batch.log` all come from `test_map_archetypes.gd` /
  `scripts/domain/maps/**` (in-progress generator edits: forest zone counts,
  layout totals, sea island data, `Array` vs `Array[float]` assignments) - none
  are in files owned by this pass and `test_map_select`/`test_game_setup_page`
  pass unchanged.
- Note on `test_skirmish_hud_pass3b.gd`: the watchtower upgrade test
  (`test_building_upgrade_tab_real_click_dim_gate_and_world_feedback`) passes;
  the research completion assertion sees the world feedback
  `"Your nation claims a sheep."` emitted after research completion by parallel
  world/economy changes (research HUD path untouched here).
- All other logs (`final_hud_batch`, `final_copy_hygiene`,
  `final_code_hygiene`, `final_content_validator`) contain 0 `FAIL` and
  0 `SCRIPT ERROR` lines.

---

## 9. Known limitations and next steps

- Top-right chat log is an overlay of the last seven entries (ChatPanel line
  cap); there is no scrollback. Team channel is selected with the existing
  `/t` prefix in offline play; the log-only panel hides its channel chips so
  the compact input stays the single source of truth.
- Offline skirmish chat is local echo only; AI opponents do not reply. Real
  multiplayer skirmish rooms need the lead to call
  `SkirmishHud.configure_chat(client, slot, team_id, name)` with the room
  client. The dedicated duel chat (`DuelChatController` plus `MatchHud`) is a
  separate flow and was not changed.
- The Menu button invokes `get_parent().open_pause_menu()` through a
  `has_method` check and also emits `menu_requested`. Hosts embedding
  `SkirmishHud` under a different parent should connect `menu_requested` or
  expose an equivalent pause method.
- Lead-owned `tests/integration/test_skirmish_match.gd` still needs the
  migration listed in section 4.6; it is intentionally untouched by this pass.
- Next smallest task: wire `configure_chat` for dedicated skirmish rooms in
  `skirmish_match.gd` once the room lifecycle exposes its `DedicatedRoomClient`,
  then migrate the lead match test's HUD list assertions.

---

## 10. Map-select visuals addendum (hero detail + procedural previews)

### Layout and nodes (`scenes/menus/map_select.tscn`)
- Top bar: `WARS OF ZURNA  ·  MAP SELECT` and `Esc — Back` (footer `%BackButton`
  unchanged).
- Header: `%TitleLabel` ("Select Map Type"), `%SubtitleLabel`,
  `HeaderNote` ("NEXT MATCH").
- Body `HBoxContainer` (sep 24):
  - `%HeroPanel` (`PanelContainer`, min width 560, brass frame + shadow):
    `HeroTopRow` (`HeroKicker` "MAP PREVIEW", spacer, `%HeroPlayersLabel`
    "Recommended: 2-8 players"), `%HeroPreview` (`MapPreview`, expand, min
    height 280, ambient shimmer tween), `HeroTitleRow` (`%HeroTitleLabel` 28px,
    `%HeroStateBadge` "SELECTED"), `%HeroDescription` (14px wrap, full text,
    no ellipsis), `%HeroChips` (`HFlowContainer`: biome chip class
    `BiomeChip` + registry tags), `HeroFooter` (`HeroFooterHint` +
    `%HeroSelectButton` 210x46 "Select" / moss "Selected").
  - `PickerColumn` (`VBoxContainer`): `PickerHeader` ("MAP TYPES", spacer,
    `%PickerCountLabel` "N available"), `%CardsScroll` (`ScrollContainer`,
    `follow_focus=true`, horizontal scroll disabled), `%CardsGrid`
    (`GridContainer`, columns 2, 12px gaps), `%EmptyLabel`.
- Cards: toggle `Button` (`CARD_MIN_HEIGHT` 196, min width 160, clip contents,
  `CARD_SURFACE` behind the preview) with preview on top, title row
  (`Title`, `SelectedBadge`), one-line description (`Description`,
  `clip_text` + `OVERRUN_NO_TRIMMING`), tag chips (`Tags`). 5 archetypes fit
  in 3 rows; 12+ archetypes scroll inside `%CardsScroll` without overlap at
  1600x900 and 1280x720 (logical 1600x900 letterboxed canvas).
- Backdrop redraws subtle cartographic contour arcs, diagonal lines and
  vignette; entrance fade + gentle stagger; keyboard focus draw + explicit
  `focus_neighbor_*` wiring (arrows/Enter/Esc preserved).

### Preview keys consumed (`MapPreviewModel.build_draw_model`)
- Existing: `kind`, `land`, `water`, `ponds`, `river`, `accent`.
- New optional: `biome` (canonical keys + aliases in `BIOME_PALETTES`:
  temperate/woodland/marsh/highlands/desert/tundra/coastal/archipelago/
  savanna/riverlands/volcanic), `biome_label` (explicit label otherwise
  derived), `land_color`, `water_color`, `features`, `forests`, `starts`/
  `spawns`/`player_starts`, `recommended_players` (int, string, array or
  `{min,max}`), `paths`, `rivers`, `markers`.
- `features` accepts strings or dicts: forest/woods/trees/woodland/grove,
  ridge/mountain/highland/hill/contour, path/road/trade, river/stream,
  lake/pond/water, marsh/swamp/bog, start/spawn/player_start, resources
  (gold/stone/relic/shrine/iron/silver), with `center`/`position`/`at`,
  `radius`/`size`, `points`/`path`/`line`.
- Unknown keys, unknown biomes and malformed entries fall back safely; model
  keys: `kind`, `biome`, `biome_label`, `land`, `water`, `ponds`, `river`,
  `rivers`, `paths`, `accent`, `land_color`, `water_color`, `shoreline`,
  `forests`, `contours`, `features`, `starts`, `markers`,
  `recommended_players`, `has_data`.
- Layers drawn: deep-water gradient + glint/waves, shallow shoreline ring,
  irregular blob landmasses with inland tone patches and rim highlight,
  ridge lines / contour arcs, deterministic forest canopies (outline + 3-tone
  leaves), ponds with sand rim and highlight, smoothed rivers with banks and
  highlight, dashed paths, resource dots/marsh patches, centre objective star
  ring with shimmer pulse, team-colored player shield pips, parchment vignette,
  corner brackets, compass diamond and rounded frame. Hover lift/glow,
  selection ring and focus state are tweened (`set_interaction_state`,
  `set_surface_color`, `ambient_motion`); reduced-motion is respected via
  `MapPreview.prefers_reduced_motion()` (project setting
  `accessibility/reduced_motion` or future `GameSettings` motion keys).

### API additions (backward compatible)
- `MapPreview`: `ambient_motion`, `set_surface_color(color)`,
  `set_interaction_state(hovered, selected, focused=false, animate=true)`,
  `is_hover_state()`, `is_selected_state()`, `is_focus_state()`,
  `get_hover_amount()`, `get_select_amount()`, `prefers_reduced_motion()`,
  static `build_draw_model(preview)` / `recommended_players_text(raw)` moved to
  `MapPreviewModel` and forwarded; all previous constants and getters kept.
- `MapSelect`: `get_hero_panel/preview/type_id/title_text/description_text/
  players_text/chip_texts/select_button/select_button_text/state_badge`,
  `is_hero_selected_state()`, `get_picker_count_text()`, `preview_card(id)`,
  `hover_card(id)`, `press_hero_select()`, `compute_canvas_fit(...)` plus all
  existing APIs/signals/constants.
- `GameSetup`: `%MapTypePreview` enlarged to 224x126; map card reuses the same
  `MapPreview` (surface color already matches `CARD_SURFACE`).

### Tests and shots
- New `tests/unit/test_map_select_visuals.gd` (5 tests): every registered
  archetype produces shoreline/forest/contour/objective+player marker layers
  deterministically, optional metadata + unknown keys safe, recommendation
  formatting, malformed metadata fallback, interaction state machine.
- `tests/integration/test_map_select.gd` extended (12 tests): hero panel and
  card states, hover preview in hero (sticky) without changing selection,
  hero Select button commits, arrow-key focus moves preview and Enter commits,
  grid scroll budget 5 vs 12 rows at 1600x900 and 1280x720, Game Setup preview
  layers, copy without ellipsis.
- Shots in `/tmp/opencode/ui_polish/map_select/` (1600x900 and 1280x720):
  `map_select_default_*`, `map_select_hover_*`, `map_select_selected_*`,
  `map_select_keyboard_focus_*`, `map_select_hero_closeup_*`,
  `map_select_cards_closeup_*`, `game_setup_map_card_*`,
  `game_setup_map_preview_closeup_*` (16 PNGs; 5 archetypes fit without
  scroll, so no scrolled shot was generated by the harness - scroll behavior
  is covered by layout tests).

### AoE2 DE conventions referenced
- AoE2 DE map selection uses a large preview pane next to a compact list/grid
  of map names with one-line descriptions and a short rules/tag summary, plus
  a persistent confirm/back footer and keyboard focus navigation; this pass
  mirrors that hierarchy (large hero preview + scrollable card picker) inside
  the existing Wars of Zurna palette/theme. Earlier research sources recorded in
  section 5 remain the references for the theme/typography.

---

## 11. HUD multi-option upgrade tiles (wall gate / stone wall tower)

### World contract consumed (defensive, pre- and post-landing)
- When the world exposes `get_upgrade_options(entity_id, player_id = 0) ->
  Array[Dictionary]` (`has_method` check), `SkirmishMatch._sync_upgrade_option`
  calls it and passes the list to `SkirmishHud.show_upgrade_options(...)`; as a
  fallback, `_fill_upgrade_tab` also resolves world options when only the
  legacy `show_upgrade_option(...)` was called (legacy single entry tagged
  `legacy`). Entries follow `{option_id, target_id, name, cost, time,
  available, reason}`; malformed entries are skipped and an empty list hides
  the Upgrade tab.
- Without `get_upgrade_options` the legacy path synthesizes one option from
  `get_upgrade_target_definition` / `get_upgrade_cost` / `get_upgrade_time` /
  `can_upgrade_building` (unchanged tests and behavior).
- Action dispatch: upgrade tiles carry `target_id` and `option_id` in tile
  data and button meta; pressing one emits the existing
  `upgrade_requested(entity_id)` plus the new
  `upgrade_option_requested(entity_id, target_id)`.
  `SkirmishMatch._on_upgrade_option_requested` forwards `target_id` as the
  third argument to `request_upgrade_building(player_id, entity_id, target_id)`
  only when the world accepts it (exposes `get_upgrade_options` or a 3-arg
  method); otherwise it calls the legacy 2-arg method.
  `_on_upgrade_requested(entity_id)` remains as a wrapper for primary option.

### Tiles
- One premium gold-framed upgrade tile per option: primary tile keeps id
  `"upgrade"`, extra options use `"upgrade:<option_id or target>"` (e.g.
  stone wall -> gate tile `"upgrade"` + tower tile `"upgrade:wall_tower"`;
  wooden wall -> only `"upgrade"` gate tile; legacy building -> one tile).
- Tile name = target display name; cost strip = per-option cost; tooltip lists
  title ("Upgrade to <name>"), cost, build time ("Upgrade this building in
  <N>s.") and state/reason. Fallback 2D glyphs: known target ids reuse their
  building glyph (e.g. `building.guard_tower`), unknown targets resolve by name
  to new distinct icons `action.upgrade_gate` (gatehouse/portcullis) or
  `action.upgrade_tower` (crenellated tower), else `action.upgrade`; 3D
  thumbnails still take priority when cached.
- States: active option during an upgrade shows progress bar + `%` badge
  ("Upgrading — 50%"), other options dim with "Upgrade in progress";
  `available == false` dims/disables with the reason text (`not_constructed`
  -> "Finish construction first", `already_upgrading`, `age_locked`,
  `not_enough_resources` etc., unknown codes humanized); unaffordable options
  show per-option "Need X wood, Y stone" and re-enable when `update_resources`
  makes them affordable. Disabled/dim tiles ignore clicks.
- Status strip follows the active tile while upgrading or "Choose an upgrade"
  when multiple options are clickable; detail panel shows hovered tile
  name/cost/state/hint.

### API additions (`SkirmishHud`)
- `show_upgrade_options(building_entity_id, options, upgrading=false,
  progress=0.0, active_target_id=&"")`
- `show_upgrade_option(...)` gained optional trailing `target_id` and
  `time_seconds` (existing 6-arg calls unchanged).
- `upgrade_option_requested(building_entity_id, target_id)` signal,
  `get_upgrade_tile_ids()`, `get_upgrade_tile_target_id(tile_id="upgrade")`,
  `get_upgrade_tile_text(tile_id="upgrade")`, `get_upgrade_option_count()`.

### Files, tests and shots
- Changed: `scripts/presentation/skirmish/skirmish_hud.gd`,
  `scripts/presentation/skirmish/skirmish_match.gd` (upgrade wiring only),
  `scripts/presentation/skirmish/skirmish_hud_icons.gd` (+ gate/tower icons,
  KNOWN_KEYS), `tests/integration/test_skirmish_hud_pass3b.gd` (failure message
  detail only).
- New `tests/unit/test_hud_upgrade_options.gd` (7 tests): stone wall -> 2 tiles
  with names/costs/times/tooltips/target meta/distinct glyphs + click payload;
  wooden wall -> 1 gate tile only; legacy world fallback + world-option
  detection from legacy call; disabled construction/affordability reasons +
  resource recovery; active upgrade progress on the chosen option; malformed/
  empty options; match target-id forwarding to 2-arg vs 3-arg worlds.
- Regressions: `test_hud_building_tiles`, `test_skirmish_hud_visibility`,
  `test_skirmish_hud_icons`, `test_all_icon_thumbnails`,
  `test_integrated_command_menu`, `test_skirmish_hud_contextual` all pass
  (42 tests incl. new suite, 0 failed).
- Shots: not captured because the world-side gate/tower building data was not
  yet present from the parallel COMBAT-TACTICS pass at capture time; tile
  names/costs/glyphs/tooltips are covered by the unit tests above and existing
  upgrade tile captures remain valid.
- Limitation: real-match wall-to-gate/tower conversion end-to-end depends on
  the parallel world/data contract landing; HUD and match routing are ready
  defensively for both pre- and post-contract states.

## 12. Addendum: bottom-right HUD buttons removed

User request: "sag alttaki tuslari da kaldir." The three stacked bottom-right
HUD buttons (`CombatLogButton`, `HelpToggleTile`, `HudToggleTile`) are gone.

### Scene and layout
- `scenes/ui/skirmish_hud.tscn`: removed the three nodes; `CommandMenu`
  `offset_right` is `1580.0` (20 px right margin at 1600 px).
- `SkirmishHud`: removed their `@onready` refs, setup/style helpers, constants
  (`HUD_TOGGLE_BUTTON_TEXT`, `COMBAT_LOG_BUTTON_TEXT`, `HELP_BUTTON_TEXT`,
  `RIGHT_SLOT_WIDTH`, `RIGHT_SLOT_GAP`, `SLOT_BUTTON_GAP`) and getters/press
  helpers (`get_hud_toggle_button`, `get_hud_toggle_button_text`,
  `press_hud_toggle_button`, `get_help_toggle_button`, `get_combat_log_button`,
  `press_combat_log_button`, `_on_*_button_pressed`).
- `_apply_bottom_band_layout` no longer loops a right button slot: the command
  menu now stretches `menu_right = viewport_size.x - DEFAULT_BOTTOM_MARGIN` and
  reaches the 20 px right margin directly.
- Kept: `hud_toggle_button_pressed` signal declaration (match wiring still
  connects it), `combat_log_toggled`, `set_controls_visible`,
  `is_controls_card_visible`, `set_combat_log_open`, `toggle_combat_log`,
  `is_combat_log_open`, `update_combat_log`, `get_combat_log_entry_texts`.

### Input reachability (no `project.godot` edit)
- HUD visibility: `toggle_hud` input action (H / F10) still handled in
  `SkirmishMatch._unhandled_input` -> `SkirmishHud.toggle_hud()`.
- Help / controls: pause menu Controls, Settings controls tab,
  `show_controls_in_match` setting, and `set_controls_visible(true)` API.
- Combat log: HUD-local optional bridge in `SkirmishHud._handle_shortcut_input`
  (called from `_input`). It only reacts when `InputMap.has_action(&"toggle_combat_log")`,
  the result overlay is hidden, chat input is not focused and the action is
  pressed; then `toggle_combat_log()` + `set_input_as_handled()`. To bind a
  real key add this action to `project.godot` (example: L):

```ini
[input]

toggle_combat_log={
"deadzone": 0.5,
"events": [Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":76,"key_label":0,"unicode":0,"location":0,"echo":false,"script":null)
]
}
```

### Tests and screenshots
- Updated: `tests/unit/test_skirmish_hud_visibility.gd`,
  `tests/integration/test_integrated_command_menu.gd`,
  `tests/integration/test_skirmish_hud_contextual.gd`,
  `tests/integration/test_skirmish_hud_resource_panel.gd`,
  `tests/integration/test_skirmish_hud_pass3b.gd`,
  `tests/integration/test_qa_hud_real_clicks.gd`,
  `tests/integration/test_skirmish_match.gd` (minimal removed-button refs).
  Tests assert the three node names are absent, the command menu ends 20 px
  from the right edge, the corner point is not a HUD card, `toggle_hud()` and
  the optional `toggle_combat_log` action bridge work, and `InputMap` is left
  clean (`erase_action`).
- Unit batch (HUD visibility, building tiles, upgrade options, icons, combat
  log provider, hero recall, hero skills): 46 tests, 0 failed.
- Integration HUD suites: `test_skirmish_hud_contextual`,
  `test_skirmish_hud_resource_panel`, `test_qa_hud_real_clicks` pass fully.
  `test_integrated_command_menu` (2 failures) and `test_skirmish_hud_pass3b`
  (3 failures) fail only on parallel content drift (Feudal Age 250 food,
  Agriculture 20 wood / 0 gold, Guard Tower upgrade 25w 100s vs old test
  expectations), not on button/layout assertions.
- `test_skirmish_match.gd`: 23 tests, 6 passed; failures are parallel content
  drift (starting Campfire removed, start wallet 80w/0g, population cap 15,
  train costs in food, tile size 76x84, removed `%WoodIcon` nodes). The HUD
  toggle and full-HUD 1600x900 tests pass.
- Screenshots (1600x900 and 1280x720): `/tmp/opencode/ui_polish/hud_clean_worker_1600x900.png`,
  `hud_clean_tc_1600x900.png`, `hud_clean_worker_1280x720.png`,
  `hud_clean_tc_1280x720.png` (harness `/tmp/opencode/hud_cleanup_shots.gd`).
  Inspected: no bottom-right buttons, command menu reaches the right margin
  cleanly, no overlap with minimap or resource column.

## Chat / text-field focus guard (follow-up bug fix)

Clicking the top-right chat bubble focused the chat `LineEdit`, but polled
camera controls and game hotkeys kept firing while typing. Fixed with a shared
`TextFocusGuard` (`scripts/presentation/ui/text_focus_guard.gd`) consulted by
`RtsCameraController`, `SkirmishInputController`, `SkirmishMatch`,
`HeroThirdPersonController` and `SkirmishHud`; the chat bubble click now
focuses `ChatInput` and accepts the click, and a world click that blurs chat is
consumed so no stray order is issued. Full API, behavior, test results and
screenshots are documented in `docs/integration/match_flow_hud.md` (sections
"Chat and text-field focus guard", "Tests and exact results", "Screenshots").

## Worker nation-specific wood/food cost in the HUD (revised contract)

Workers cost a nation-specific wood/food mix instead of universal wood, and
never gold or stone. The revised contract (authored in `NationDefinition` as
`worker_cost_wood` + `worker_cost_food`, exposed through
`SkirmishWorld.get_unit_cost(player_id, &"unit.worker")`) is:

| Nation | Worker cost | Display |
|---|---|---|
| Aurelith | 15 wood + 35 food | two badges: wood 15, food 35 |
| Dunescar | 50 food | one badge: food 50 |
| Ironvale | 35 wood + 15 food | two badges: wood 35, food 15 |
| Thornwood | 50 wood | one badge: wood 50 |
| Fallback / no world getter | 50 wood | static `UnitDefinition` cost |

The HUD resolves the effective cost in one place in
`scripts/presentation/skirmish/skirmish_hud.gd`:

- `_effective_unit_cost(unit_id: StringName, definition: Variant) -> Dictionary`
  calls `get_unit_cost(_local_player_id, unit_id)` through the duck-typed
  `_world_call` helper when the world exposes it. `_normalize_cost_entries`
  converts String/StringName keys to StringName and keeps only positive
  entries, so mixed `{wood: 15, food: 35}` costs, String-keyed world payloads
  and zero extras all normalize cleanly. A missing method, non-Dictionary
  payload or all-zero table falls back to the authored `_definition_cost`.
- Every training surface resolves that dictionary: Train tab tile cost strip
  (`CostIcon_<kind>` / `CostAmount_<kind>` for each positive resource),
  tooltip cost line, hover detail panel icon rows, state text (`Click to
  train`, `Need 5 food`, `Need 11 wood, 25 food`, `Need 50 food`,
  `Need 30 wood`), affordability dimming, `press_train_button`, and the legacy
  `get_train_button_text(unit_id)` label (e.g. `Train Worker (15 wood, 35
  food)`).
- Affordability requires every resource in the mix: `_can_afford` checks each
  positive entry against the tracked wallet, and `_not_enough_text` lists each
  missing share in wood/stone/gold/food order. Aurelith at 170 wood / 30 food
  dims with `Need 5 food`; at 10 wood / 500 food with `Need 5 wood`; at 4
  wood / 10 food with `Need 11 wood, 25 food`.
- `_local_player_id` drives both the cost lookup and `is_unit_unlocked` /
  `_is_unit_ownable`; `set_local_player_id()` calls `_refresh_command_menu()`
  so a player change re-evaluates the Train tab immediately.
- Cost rendering is data-driven: `SkirmishHudFormat.format_cost` emits
  `"15 wood, 35 food"` (canonical order, zero entries stripped),
  `format_compact_cost` emits `"15w 35f"`, `format_tile_tooltip` adds
  `Cost: ...`, and the tile strip picks the widest of its badge styles that
  fits both entries. Existing `resource.wood` and `resource.food` icons are
  reused; worker tiles never render gold or stone badges.
- Refresh: the HUD rebuilds the command menu on world resource signals
  (`update_resources` / `update_food`), so mixed and single-resource Worker
  tiles dim and brighten live as the wood or food pool changes.
- Worker specialization/drill tiles are untouched: they show discounted
  non-Worker costs from `get_drill_cost(unit_id)`, which are not Worker costs.

Documentation/help copy had no hard-coded Worker cost, so no help edit was
needed.

### Tests and exact results

- `tests/unit/test_hud_worker_nation_cost.gd` (6 tests, 0 failed,
  `/tmp/opencode/wnc2_unit2.log`) with stub worlds: format/compact/tooltip/
  badge-order helpers for mixed and single wood/food costs without gold or
  stone; all four nation mixes (Aurelith 15w+35f, Dunescar 50f, Ironvale
  35w+15f, Thornwood 50w) on the Train tab tile strip, tooltip, tile data and
  legacy label, plus click intent; affordability requiring every share
  (Aurelith short in food only, wood only and both; Dunescar food-only;
  Thornwood wood-only; Ironvale `update_food` toggle; Aurelith `update_food`
  toggle); non-Worker militia cost still independent of the worker mix;
  `set_local_player_id(2)` lookup, String-key + zero-entry normalization,
  unusable payload fallback (`{}`, `null`, `"bad"`, `7`) and the no-getter
  fallback world (50 wood).
- `tests/integration/test_worker_nation_cost_hud.gd` (4 tests, 0 failed,
  `/tmp/opencode/wnc2_int1.log`) spawns the real `SkirmishMatch` for
  Aurelith, Dunescar, Ironvale and Thornwood, selects the own Town Center,
  checks `get_unit_cost` against the revised contract, verifies the Train tab
  Worker tile tooltip, cost strip badges, tile data and legacy label, clicks
  through Workers until a required share runs out, asserts every click changes
  each of wood/stone/gold/food by exactly that resource's cost share (gold and
  stone unchanged), the tile dims with the computed `Need ...` text, ignored
  clicks queue nothing, and `grant_territory_income` for the missing shares
  re-enables the tile. The test still branches to the definition-wood fallback
  if `get_unit_cost` is absent.
- The worker-tile unit test reads the revised cost table from stubs; legacy
  roster drift fixes from the first pass (`test_skirmish_hud_roster.gd`
  definition-driven Barracks/Campfire assertions) remain in place.
- Final HUD unit batch after the revision (`test_hud_worker_nation_cost`,
  `test_hud_building_tiles`, `test_skirmish_hud_roster`, `test_hud_hero_skills`,
  `test_hud_upgrade_options`): 27 tests, 0 failed
  (`/tmp/opencode/wnc2_hud_units.log`).
- Final HUD integration batch (`test_worker_nation_cost_hud`,
  `test_skirmish_hud_contextual`, `test_skirmish_hud_resource_panel`,
  `test_skirmish_hud_visibility`): 24 tests, 0 failed
  (`/tmp/opencode/wnc2_hud_int.log`).
- `res://tools/run_content_validation.gd`: PASSED (0 errors, 0 warnings);
  `--import` exit 0.

### Screenshots

Harness `/tmp/opencode/wnc_shots.gd` (real match + real world API), saved in
`/tmp/opencode/worker_nation_cost/`:

- `01_aurelith_train_worker_15_wood_35_food.png` (1600x900): Aurelith Town
  Center Train tab; Worker tile shows wood badge 15 + food badge 35; hover
  detail shows both icons and amounts with `Click to train`.
- `02_aurelith_mixed_dim_need_food.png` (1600x900): Aurelith after two Workers
  (wood 170, food 30); tile dimmed, detail shows `15 35` cost row and
  `Need 5 food` - wood is plentiful, only the food share gates the tile.
- `03_dunescar_train_worker_50_food_dim.png` (1600x900): Dunescar pure food
  cost 50; after three Workers (food 0) the tile dims with `Need 50 food`.
- `04_thornwood_train_worker_50_wood.png` (1600x900): Thornwood pure wood cost
  50; bright tile and detail `[wood icon] 50 / Click to train`.
- `05_aurelith_1280x720_mixed_cost.png` (1280x720): mixed wood/food tile at HD
  scale; no clipping or overlap.
