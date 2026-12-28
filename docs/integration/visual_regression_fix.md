# Visual Regression Fix (post final visual capture)

Scope: regressions/remaining issues from
`/tmp/opencode/final_visual_capture/REPORT.md` (clean `9b09161`), verified against
HEAD `3139760`. Presentation-only; no gameplay/balance/network-authority changes.
Captures/probes live in `/tmp/opencode/visual_regression_fix/`.

## Changes and files

- **P0 — hidden guided tutorial swallowed gamepad D-pad focus**
  - `scripts/presentation/skirmish/guided_tutorial_panel.gd`: `_input` still
    tracks the input device, but now returns before any focus handling unless
    the whole panel is actually on screen (`visible` + `_root.is_visible_in_tree()`;
    `CanvasLayer` has no `is_visible_in_tree()` in Godot 4.8). Focus grabbing
    checks the card/Hide button or chip with `is_visible_in_tree()` so a hidden
    `TutorialCard` (`visible=true` on a hidden CanvasLayer, e.g. completed
    profile) can never grab focus or consume D-pad events. `_has_tutorial_focus`
    (raw) vs `_is_tutorial_focus_owner` (visible) separates cleanup from
    ownership; hiding the layer or hiding the focused card/chip releases
    tutorial focus safely (`_release_tutorial_focus` / `_release_hidden_focus`).
  - No `skirmish_match.gd` edit needed (NET-owned). `_tutorial_view` still labels
    a completed inactive profile `"completed"`, but the hidden panel now ignores
    input; optional later cleanup for the match owner is a `_tutorial_mode ==
    &"inactive"` early-out in `_tutorial_view`.
- **P1 — map select card descriptions clipped mid-word**
  - `scripts/presentation/menus/map_select.gd`: card `Description` label keeps
    single-line height 156 px but uses `clip_text = true` +
    `TextServer.OVERRUN_TRIM_WORD_ELLIPSIS` instead of `OVERRUN_NO_TRIMMING`, so
    trimmed descriptions end on a clean word with `…`; full text stays in the
    tooltip and left hero detail panel. Eight of ten cards remain readable at
    1600×900 and 1280×720 (only bottom padding of row 4 is clipped by the scroll
    viewport, all tags/labels visible).
- **P1 — Tier II/III world differentiation weak**
  - `scripts/presentation/effects/team_color_applier.gd`: `TeamBanner` moved
    from behind the roof `(0.55r, 0, -0.35r)` to the visible front-right facade
    corner `(1.08r, 0, 1.0r)` (models face +Z; outside the wall/porch so the
    cloth reads at the default RTS camera). Cloth width grows 1.0 / 1.18 / 1.36
    per tier (pole height unchanged 2.8 / 3.25 / 3.7), and gold `TierBand_*`
    rank marks are larger (0.72×0.16×0.09) and sit proud of the cloth wave at
    `z=0.16` so tier II shows one bold gold band and tier III two. Tier I stays
    the unchanged base banner (no bands); team colors/golden-hour palette kept.
- **P2 — pause footer keyboard line vs gamepad hint pill**
  - `scripts/presentation/ui/pause_menu.gd`: `refresh_binding_hints` hides
    `%FooterHint` while `ControllerHintBar.is_gamepad_last_input()` is true and
    restores it on keyboard/mouse input, mirroring the result panel; controller
    hint pill remains.
- **P2 — sparse inspect pages kept full height / scrollbar trace**
  - `scripts/presentation/ui/inspect_overlay.gd`: panel fit now re-runs when
    content minimum size settles (`minimum_size_changed` on summary/grid) and
    re-measures until the target stabilizes (newly added autowrap cards report
    inflated min heights before layout). Content height formula includes the
    4 px panel border widths so the scroll viewport exactly fits fitted pages.
    `SCROLL_MODE_SHOW_ALWAYS` is kept for discoverability/contracts, but the
    scrollbar track fades to alpha 0 when the fitted panel has no overflow
    (dense pages keep it at alpha 1 and retain the footer scroll hint).
- **P2 — Farm vs Mill aura ring style**
  - `scripts/presentation/skirmish/income_aura_visual_layer.gd`: Farm stays a
    single gold ring (`#f4d35e`); Mill is a bolder orange double ring
    (`#ff8a2b`, thickness ×1.5, alpha 0.90, inner ring offset 0.42/alpha 0.86)
    so overlapping auras read apart.

## Tests added/updated

- `tests/unit/test_visual_fix_ui_widgets.gd`:
  `test_hidden_guided_tutorial_panel_releases_focus_and_does_not_capture_dpad`
  (hidden layer leaves external focus, visible Hide/Skip/chip still focusable,
  hiding releases focus).
- `tests/integration/test_guided_tutorial_match.gd`:
  `test_hidden_tutorial_panel_does_not_swallow_pause_gamepad_focus` (completed
  inactive match with hidden card=true + pause D-pad moves Resume→Settings and
  shows hint pill; fresh tutorial hidden by pause also navigates).
- `tests/integration/test_map_select.gd`:
  `test_card_descriptions_use_clean_word_ellipsis_and_keep_eight_cards_visible`
  (156 px height, word-ellipsis config/full text/tooltip, ≥8 readable cards at
  1600×900 and 1280×720).
- `tests/integration/test_visual_fix_world.gd`: tier loop now also asserts
  banner front `+Z`/right corner placement, bold band box size and `z ≥ 0.14`.
- `tests/unit/test_pause_menu.gd`:
  `test_pause_footer_hides_keyboard_line_for_gamepad_and_keeps_hint_pill`.
- `tests/integration/test_hud_inspect_menu.gd`: panel layout check updated from
  "nearly full height" to `>= PANEL_MIN_HEIGHT` and fits viewport (relic/market
  pages now legitimately shrink).

## Verification

- Targeted suites PASS (52 tests in 10 suites; 29 tests in 6 suites after final
  inspect edit; map_select new method filter-rerun PASS after relaxing the
  readable-card rect to exclude bottom padding). Details in final report.
- Screenshot batch (`/tmp/opencode/visual_regression_fix/`):
  `pause_gamepad_large_1280.png` (Settings focus ring + hint pill, keyboard
  footer hidden), `map_select_overview_1600/1280.png` +
  `map_select_hover_highlands_1600/1280.png` (clean word ellipsis, 8 cards),
  `tiers_barracks_1600.png` (flags front-right: 0/1/2 gold bands, taller pole),
  extras `fields_mill_aura_1600.png` (orange double Mill ring).
- Headless probe: market inspect fits 607 px (scroll 357 = content, bar alpha 0,
  hint hidden), relic 494 px; dense transport stays 864 px with bar alpha 1/hint.
- Known limitations: `inspect_market_1600.png` in the capture folder was taken
  before the final layout-signal refit edit (panel showed full height then);
  final fit verified by headless probe after the fix. Minimap relic blip size
  skipped (NET-PARITY-owned minimap files). Wall tile plaque polish untouched.
