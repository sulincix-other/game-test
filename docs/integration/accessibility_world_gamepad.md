# Accessibility World Cues, Gamepad Navigation & Text-Size Coverage

Follow-up to `docs/integration/accessibility_settings.md` (which added the
persisted settings, `AccessibilityPalette` and HUD toast/result cues). This
slice applies the palette and non-color cues to the **world, minimap and build
placement**, adds **controller/gamepad navigation** across menus/overlays/
lobby/result, and extends **text-size scaling/live refresh** to scene-authored
fonts in owned menus/overlays. Presentation-only: no gameplay, balance,
network, match-timing or rule code was touched; `GameSettings` still has the
same 21 keys.

## 1. Colorblind-safe world cues (off mode is unchanged)

Core: `scripts/infrastructure/accessibility_palette.gd`,
new `scripts/presentation/effects/accessibility_cue_kit.gd` (cached hatch
texture, shape meshes, dashed-ring mesh, check/cross glyph meshes and unshaded
materials), `team_colors.gd`, `team_color_applier.gd`,
`skirmish_selection_indicator.gd`, `skirmish_unit_entity.gd`,
`building_entity.gd`, `minimap_blip_renderer.gd` (new, keeps
`skirmish_minimap.gd` under the 1000-line budget),
`minimap_objective_layer.gd`, `skirmish_build_placer.gd`.

### Team palette & marker shapes

`TeamColors.get_team_color(player_id)` now delegates to
`get_team_color_for_mode(player_id, active_mode)`: Off mode returns the legacy
`PLAYER_COLOR`/`ENEMY_COLOR`/`NEUTRAL_COLOR`, colorblind modes 1–4 return the
`AccessibilityPalette` team palette for owners 1–4 (owner 0/other neutral).
Existing entity `_process` watches the active mode and refreshes live: palette
tint, ground shape emblem, building banner cloth + emblem, and selection ring
pattern.

| Mode | Team 1 | Team 2 | Team 3 | Team 4 | Team shapes |
|---|---|---|---|---|---|
| 0 Off | `#3f7fbf` (legacy) | `#c0453a` (legacy) | neutral | neutral | none (plain disc) |
| 1 Deuteranopia | `#0072B2` blue | `#E69F00` orange | `#56B4E9` sky | `#CC79A7` pink | circle / triangle / square / diamond |
| 2 Protanopia | `#56B4E9` sky | `#F0E442` yellow | `#009E73` teal | `#E69F00` orange | circle / triangle / square / diamond |
| 3 Tritanopia | `#009E73` teal | `#CC79A7` pink | `#56B4E9` sky | `#E69F00` orange | circle / triangle / square / diamond |
| 4 High contrast | white | `#FFC200` amber | `#66E6FF` | `#FF73B3` | circle / triangle / square / diamond |

In cue modes each entity's `TeamBaseDisc` gets a `TeamShapeEmblem` child (flat
3D shape mesh in a contrast color chosen by `AccessibilityPalette.readable_on`,
shared cached mesh/material). Building banners swap their diamond box emblem
for the team shape mesh in cue modes and restore the legacy box in Off mode.
`TeamColorApplier.apply_to_model(..., team_id)` / `apply_to_hero(..., team_id)`
stay backwards compatible for callers that omit `team_id` (no emblem).

### Selection rings

`SkirmishSelectionIndicator.create(radius, thickness, friendly, team_id)` and
`apply_style(indicator, radius, thickness, friendly, team_id, mode)`:

| State | Off mode | Cue modes |
|---|---|---|
| Friendly / own selection | single gold torus `#f2cf63` | pale gold/beam base ring + visible `SelectionOuterRing` (`double`) |
| Enemy selection | single gold torus | enemy palette color base ring + visible dashed `SelectionDashRing` (`dashed`, shared array mesh) in enemy color |
| Pattern tokens | `AccessibilityPalette.selection_pattern()` = `solid` | `double` / `dashed`; `selection_ring_count` 2 / 1 |

Units and buildings pass their owner id and friendly flag (`owner == 1`) when
creating/refreshing; resource nodes keep the default friendly indicator style
(see limitations for live refresh).

### Minimap blips & objectives

`MinimapBlipRenderer.draw_blip()` reproduces the legacy drawing in Off mode and
switches to palette colors + silhouettes in cue modes. Blips carry
`friendly`, `cue_shape`, `cue_color` for tests/consumers.

| Blip | Off shape | Cue shape | Cue color |
|---|---|---|---|
| Own unit | circle | circle | team 1 palette |
| Own building | square | square + bright core | team 1 palette lightened (darkened in high contrast white) |
| Enemy unit | circle | triangle (+ bright inner triangle) | team 2 palette |
| Enemy building | square | square stamped with diagonal cross | team 2 palette lightened |
| Resource | diamond | diamond (unchanged) | wood/stone/gold resource colors |
| Objective | lettered ring | lettered ring + owner team shape badge (top-right) | owner palette (`owner_shape` token) |

`MinimapObjectiveLayer.collect_markers()` adds `owner_shape`
(`circle`/`triangle`/`square`/`diamond`, empty in Off mode); neutral sites get
a white circle badge. Minimap refresh (0.1 s) recolors live after a setting
change. Minimap title text uses `WarsOfZurnaTheme.scale_font_size(11)`.

### Build placement validity

`SkirmishBuildPlacer._apply_tint` (core ghost) and `_apply_chain_tints` (wall
chain ghosts) use:

- Off: exact legacy `VALID_TINT`/`INVALID_TINT`/`CHAIN_*_TINT` and no glyph.
- Cues: palette `validity_color(valid)` at alpha `0.62`; valid ghost solid with
  a floor `✓` check glyph (`ValidityCue` node, `get_validity_cue_kind()` ==
  `"check"`), invalid ghost gets the cached diagonal hatch `albedo_texture`
  (triplanar UV, shared) and a floor `✕` cross glyph (`"cross"`).
  `get_validity_cue_glyph()` returns `✓`/`✕` (empty when Off/no preview).
- Toast errors already prefix `✕` via the existing HUD cue, so rejection
  feedback is also text/glyph based.

Performance: all textures/meshes/materials are cached static resources; no
per-frame node creation (shape/ring children are created once and toggled,
mode refresh only runs when the mode int changes).

## 2. Controller / gamepad navigation

### InputMap (`project.godot`)

`ui_up/down/left/right` already ship with D-pad + left-stick defaults in Godot
4.8. `ui_accept` and `ui_cancel` shipped keyboard-only, so they are now
explicitly defined with the keyboard defaults preserved plus joypad events:

| Action | Keyboard | Joypad |
|---|---|---|
| `ui_accept` | Enter, KP Enter, Space | A / Cross / Bottom action (button 0) |
| `ui_cancel` | Escape | B / Circle / Right action (button 1), Start / Menu (button 6) |
| `ui_up/down/left/right` | Arrow keys (built-in) | D-pad 11–14, left stick axes 0/1 (built-in) |

No existing gameplay action events or the 41 project input actions were
changed; `KeyBindingService`'s 39 managed actions are untouched.

### New UI helper `scripts/presentation/ui/controller_hint_bar.gd`

`ControllerHintBar.attach(root, hints)` adds a bottom hint bar that stays
hidden for keyboard/mouse and appears automatically on any joypad button or
stick motion (`_input`), remembering the last device (`sync_with_last_input()`
called when menu/overlays open). Text format: `[D-pad] Navigate   [A] Select
[B] Back` (+ `[L/R] Adjust` in Settings/Pause). `force_visible(bool)`,
`get_hint_text()`, `is_hint_visible()`, `reset_device_memory()` for tests.
Attached to: MainMenu, NationSelect, MapSelect, GameSetup, SettingsOverlay,
PauseMenu, HelpOverlay, InspectOverlay, SkirmishLobby. MatchResultPanel adds an
inline `ControllerHint` row (visible while last input was a gamepad) since the
HUD root is HUD-owned.

### Focus, modals and dead-end fixes

- **Main menu**: existing Tab cycle/overlay focus blocking kept; D-pad
  navigation, A accepts, B closes Settings/Help modals and restores focus to
  the opener button.
- **Nation select**: enemy nation buttons had `focus_mode = NONE` (mouse-only
  dead end) — now `FOCUS_ALL`; start-settings map-size chips in
  `match_setup_bar.gd` also changed from `NONE` to `FOCUS_ALL`.
- **Map select**: existing card grid focus neighbors kept; A selects card.
- **Game setup**: starting-age chips, map-size buttons, toggles, seed input and
  Back are all reachable; A activates.
- **Nation/Map/Setup/Lobby**: Esc/Back now checked via `ui_cancel` action
  (works for B/Start and Esc; keyboard echo ignored). Lobby grabs initial focus
  via `LobbyWidgets.grab_initial_focus()` deferred (primary action first, then
  Ready, then Leave) so D-pad navigation never starts from no focus.
- **Settings overlay**: Game/Controls tab buttons are next to each other for
  D-pad left/right + A; toggles respond to A. Godot's HSlider ignores joypad
  buttons and OptionButton popups need a windowed popup, so
  `SettingsAccessibilityControls.handle_joypad_adjust()` maps D-pad Left/Right
  on a focused slider/choice to step/cycle directly (choice cycling rebuilds
  rows and restores focus to the same setting via
  `focused_setting_key`/`focus_setting_key`). Focused sliders enlarge and
  brighten the grabber (18→22 px focus texture). Rebind capture dialog cancels
  with B (`ui_cancel`).
- **Pause menu**: D-pad moves through Resume/Settings/Controls/Help/Restart/
  Surrender/Main Menu; A emits the existing intents; surrender confirm modal
  focuses Cancel and D-pad right moves to Confirm Surrender (focus neighbors
  wired); menu buttons lose focus while modal/Help/Settings is open (existing
  behavior).
- **Help overlay**: D-pad/stick right/left cycles sections when search is not
  focused; B closes (`ui_cancel`); existing Tab/Close/Done/search behavior
  kept.
- **Inspect overlay**: close X focused on open; explicit focus cycle
  `CloseButton -> ContentScroll -> DoneButton -> CloseButton`
  (`_wire_focus_cycle()`); B closes, A on Close/Done closes.
- **Result panel**: when visible, Rematch is auto-focused (deferred, only when
  no control inside the panel owns focus); D-pad right/left wires Rematch ↔
  Return to Menu; A emits `rematch_requested`/`return_to_menu_requested`.

Visible focus states: shared theme focus outlines for buttons/tabs/toggles/
choices/cards plus the slider grabber focus texture; disabled/hover/popup
colors adjusted in `WarsOfZurnaTheme` for contrast (Section 3).

## 3. Text-size & contrast coverage

`WarsOfZurnaTheme` additions:
- `apply_scaled_font(control, base)` stores `base_font_size` meta and applies
  `scale_font_size(base)`; `apply_button_role`/`apply_line_edit` now route
  through it.
- `refresh_scaled_fonts(root)` re-applies the active scale to all registered
  controls (live refresh).
- `register_scene_fonts(root)` captures scene-authored
  `theme_override_font_sizes/font_size` values as base sizes and scales them.
- `bind_text_size_refresh(root)` registers scene fonts and adds a tiny
  `TextSizeRefreshProxy` child that forwards the shared Theme `changed` signal
  (auto-disconnects when the screen is freed).

| Surface | Text-size coverage |
|---|---|
| MainMenu | `bind_text_size_refresh(self)` — all scene font overrides (28 labels/buttons) scale, live on theme change |
| NationSelect / MapSelect / GameSetup | `bind_text_size_refresh(self)` + `_make_label`/buttons use `apply_scaled_font`; StartSettings bar via `match_setup_bar.gd` |
| SkirmishLobby / LobbyWidgets | `bind_text_size_refresh(self)`; every code-built label/option/chip uses `apply_scaled_font` |
| SettingsOverlay | `bind_text_size_refresh(_root)` for chrome + existing `_rebuild_for_scale()` for dynamic rows; focus now restored to the edited setting after rebuild |
| PauseMenu | `bind_text_size_refresh(_root)` for scene labels; `_process` detects text-size change while open and re-runs `_style_buttons()` + `refresh_scaled_fonts(_root)`; confirm modal labels registered |
| HelpOverlay | `bind_text_size_refresh(_root)` for scene header/nav/footer + `apply_scaled_font` for rendered cards/rows/chips; live refresh while open |
| InspectOverlay | all `_make_label`/cards/buttons registered; live refresh via bind + explicit refresh on `open()` |
| MatchResultPanel | labels/buttons registered, `theme.changed` refresh, refresh on `apply_view()` |
| Minimap | map title uses `scale_font_size(11)`; other canvas-drawn text (compass N, objective letters) stays fixed |
| ServerBrowser | not in owned scope; labels still unscaled (limitation) |
| HUD / CommandMenu / Inspect HUD panels | HUD-owned; not edited (hook snippet below) |

Labels use wrapping (`AUTOWRAP_WORD_SMART`) / `OVERRUN_NO_TRIMMING` where
applicable; `tests/unit/test_ui_copy_hygiene.gd` still guards against ellipsis
and Turkish characters. Layout tests cover 1600×900 and 1280×720 (logical
1600×900 canvas + physical window transform) at Normal and Large text.

Contrast fixes in `WarsOfZurnaTheme` (all checked ≥ 4.5:1 WCAG in tests):
- `PrimaryButton` disabled: bg `(0.20,0.19,0.16,0.94)`, font
  `(0.86,0.85,0.80,0.96)` (was dark-on-dark ~1.3:1).
- `GhostButton` disabled: bg `(0.11,0.14,0.18,0.94)`, font
  `(0.76,0.80,0.84,0.95)`; same disabled style/color added to `ToggleButton`
  and `TabButton` (previously fell back to a low-contrast style).
- `DangerButton` disabled: bg `(0.15,0.12,0.12,0.94)`, font
  `(0.82,0.78,0.78,0.95)`.
- `PopupMenu` (OptionButton dropdowns) now styled like the slate theme:
  panel `PANEL_RAISED` + `BRASS` border, gold hover row with `INK` text,
  readable disabled/accelerator/separator colors.

### HUD hook snippet (for the HUD owner; not edited here)

`skirmish_hud.gd` / `skirmish_match.gd` / `help_content_sections.gd` are owned
by other agents and were not modified. To extend text-size scaling to the HUD
when its theme is the shared one:

```gdscript
# skirmish_hud.gd (HUD-owned; suggested patch only)
func _ready() -> void:
    # ... existing setup; after root.theme = WarsOfZurnaTheme.get_theme()
    WarsOfZurnaTheme.bind_text_size_refresh(self)  # registers scene font overrides + live refresh

# For each code-built label/title with a base design size:
WarsOfZurnaTheme.apply_scaled_font(label, 14)   # replaces label.add_theme_font_size_override("font_size", 14)

# If the HUD uses a different root theme object, reconnect to the shared one:
# root.theme = WarsOfZurnaTheme.get_theme(); WarsOfZurnaTheme.bind_text_size_refresh(root)
```

## 4. Tests & results

New suites:
- `tests/unit/test_accessibility_world_cues.gd` (7 tests): palette selection/
  minimap shapes/contrast helpers, TeamColors per-mode mapping, shape emblem +
  banner emblem + Off removal/idempotence/cache reuse, selection indicator
  Off/double/dashed patterns, live unit/building refresh via `_process`,
  minimap blip cue tokens/colors + objective owner shape, build placer
  tint/hatch/cross-check cue + chain material + Off legacy tints.
- `tests/integration/test_gamepad_navigation.gd` (7 tests): InputMap joypad +
  keyboard mapping, ControllerHintBar visibility/force/hints, MainMenu D-pad/
  A/B + Settings/Help modals focus restore, Settings tabs/A toggles/D-pad
  slider + choice adjust with rebuild focus restore + slider focus grabber,
  NationSelect enemy buttons/map-size chips/A/B, MapSelect cards/A/B,
  GameSetup chips/A/B, PauseMenu D-pad/A + surrender confirm neighbors,
  HelpOverlay D-pad sections/B, InspectOverlay focus cycle/A/B, ResultPanel
  auto-focus/right/A/hint row, Lobby initial focus/hint/B (`ui_cancel`).
- `tests/integration/test_accessibility_text_layout.gd` (3 tests): theme
  contrast matrix (normal/hover/pressed/disabled/PopupMenu/labels), Help/
  Inspect/Pause/Result live scaling + viewport containment at 1600×900 and
  1280×720 (physical transform included), menus scaled labels + hint bars +
  MainMenu live theme scaling at 1280×720.

Commands & results (headless `Godot 4.8.stable`, project root):

| Command (SUITES) | Result |
|---|---|
| `test_accessibility_world_cues` (run after final palette change within combined below) | PASS |
| `test_accessibility_world_cues, test_gamepad_navigation, test_accessibility_text_layout, test_accessibility_options` | **22/22 PASS**, 0 errors (`/tmp/opencode/a11y_final_new.log`) |
| `test_main_menu, test_qa_menu_clicks, test_settings_menu, test_pause_menu, test_help_overlay, test_input_map, test_key_binding_service` (before settings helper extraction) | 52/52 PASS (`/tmp/opencode/a11y_batch1b.log`) |
| `test_settings_menu, test_pause_menu` (after helper extraction) | 16/16 PASS (`/tmp/opencode/a11y_batch7.log`) |
| `test_key_rebinding_ui, test_help_flow, test_nation_select, test_map_select, test_game_setup_page, test_skirmish_lobby_ui` | 48/50 PASS — 2 failures in `test_map_select` layout (`CardsGrid` height 1028 from 10 archetype cards; MAP-ARCHETYPES config working tree, unrelated to this slice) |
| `test_skirmish_minimap, test_team_colors, test_environment_visuals, test_unit_variation, test_building_damage_visual, test_rubble_visual, test_minimap_terrain` | 29/29 PASS (`/tmp/opencode/a11y_batch3.log`) |
| `test_shared_hud_parity, test_hud_inspect_menu, test_fog_of_war_presentation, test_sheep_presentation` | 29/29 PASS (`/tmp/opencode/a11y_batch4.log`) |
| `test_skirmish_match` filtered (`build_mode_requires_worker_ghost...`, `minimap_wired_blips...`, `geometric_picking...`, `result_overlay_blocks_input...`, `defeat_and_draw...`) | 4/5 PASS — `minimap_wired_blips` fails on resource counts (expected 158, world has 56; map/resource data changed concurrently by other agents; `_count_blips` logic untouched) |
| `test_battlefield_visuals, test_match_flow_hud, test_resign_and_gathered_world` | 9/12 PASS — 3 failures all pre-existing/concurrent world balance/map assertions (`not_enough_resources` to advance age, wooden wall placement, sheep claim count), not in edited presentation files |
| `test_code_hygiene` | full run 3/4 PASS (`test_public_functions_are_fully_typed` failed on comma-containing `Color(...)` defaults in `readable_on`; fixed with `READABLE_DARK`/`READABLE_LIGHT` constants); reran only that method with `TEST_FILTER=test_public_functions_are_fully_typed` → **PASS** (`/tmp/opencode/a11y_hygiene.log`, `/tmp/opencode/a11y_hygiene2.log`); palette check after the fix: `test_palette_selection_minimap_shapes_and_contrast_helpers` PASS (`/tmp/opencode/a11y_palette_check.log`) |
| `test_ui_copy_hygiene` | **3/3 PASS** (`/tmp/opencode/a11y_copy_hygiene.log`) |
| `tools/run_content_validation.gd` | **PASSED** 0 errors / 0 warnings, 216 .tres loaded (`/tmp/opencode/a11y_validator.log`) |
| `godot --headless --path . --import` | exit 0, no parse/script errors (`/tmp/opencode/a11y_import2.log`) |

## 5. Screenshots (inspected)

One batch, `DISPLAY=:2`, scratch capture script
`/tmp/opencode/capture_a11y_world_gamepad.gd`, settings redirected to scratch
`user://__a11y_shot_scratch.cfg`, output
`/tmp/opencode/accessibility_world_gamepad/`:

- `world_normal_1600x900.png` — Off mode: gold single selection rings, solid
  red/green ghosts (no glyphs), no team emblems, legacy minimap blips.
- `world_colorblind_1600x900.png` / `world_colorblind_1280x720.png` —
  Deuteranopia live: blue/orange team palette, ally circle emblem + pale double
  ring, enemy triangle emblem + dashed ring, invalid amber hatched ghost with
  `✕` cross, valid blue ghost with `✓` check, minimap circle/square/triangle/
  cross blips + objective owner shape badges.
- `menu_gamepad_focus_1600x900.png` — MainMenu after D-pad Down: Multiplayer
  focused with visible focus outline + bottom-left `[D-pad] Navigate [A] Select
  [B] Back` hint bar.
- `settings_gamepad_focus_1600x900.png` — Settings overlay Game tab, gamepad
  active, Colorblind palette OptionButton focused with focus outline and
  `[L/R] Adjust` hint.
- `help_text_large_1600x900.png` / `help_text_large_1280x720.png` — Help Codex
  Controls section at Text size Large: header/nav/cards scaled, scroll area
  contained in panel, panel fits both windows, no clipped headings.
- `pause_text_large_1600x900.png` — Pause menu at Large text with Resume focus
  and gamepad hint bar.

Inspected: world cues readable at both resolutions, no overlap/clipping in
large-text Help/Pause/Settings/menu shots, minimap silhouettes legible. The
validity ghosts intentionally dominate the foreground of the showcase (they
are close to the camera); in normal play only one ghost is shown at the cursor.

## 6. Limitations / follow-ups

- HUD-owned surfaces (`skirmish_hud.gd`, command menu, dedicated-room HUD,
  `help_content_sections.gd` copy) were not edited; HUD text-size hook snippet
  above. HUD team color stripes (if any hard-coded `WarsOfZurnaTheme.TEAM_BLUE/
  RED`) still use legacy constants; HUD `get_team_cue()` already exposes the
  palette cue for them to adopt.
- `server_browser.gd` labels are outside this slice's owned files and still
  use fixed font sizes with `ui_scale` only.
- Resource-node (sheep) live palette switch: `set_owner_player_id` uses the
  active `TeamColors` palette, but `resource_node_entity.gd` was at 998/1000
  lines so no `_process` refresh hook was added; already-owned sheep do not
  retint/update emblem until ownership/visual rebuild. Resource nodes have no
  team shape emblem (they are neutral); their selection ring gets the current
  mode style at creation.
- Network entity view (`network_entity_view.gd`) selection ring still uses the
  single-ring API; adopting friendly/enemy style + team id there is a small
  follow-up.
- Selection/team shape cues assume local player id 1 (skirmish convention) for
  friendly-vs-enemy ring style; network match owner ids other than 1/2 would
  need a local-player parameter.
- Gamepad OptionButton popup itself still opens with A; D-pad Left/Right direct
  cycle is the guaranteed pad path (headless popups do not receive joypad
  focus). No virtual keyboard is provided for text inputs (seed/chat) —
  controller users can navigate to them; text entry still needs a keyboard.
- `ControllerHintBar` is anchored to the bottom edge of the viewport; it
  overlays the backdrop at the very bottom for 1280×720 overlays (does not
  block panels or clicks — `MOUSE_FILTER_IGNORE`).
