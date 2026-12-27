# Skirmish HUD (pass 3d)

Owner files: `scripts/presentation/skirmish/skirmish_hud.gd`,
`scripts/presentation/skirmish/skirmish_match.gd` (HUD wiring only),
`scenes/ui/skirmish_hud.tscn`, HUD tests. Contract:
`docs/HUD_CONTEXTUAL_LAYOUT_CONTRACT.md`.

## Contextual auto show/hide

| Panel | Visible when | Notes |
|---|---|---|
| `BuildBar` | At least one **own** Worker is selected | Hidden by default; mixed selections (Worker + soldier/building) keep it; enemy Worker, soldier-only, building-only, resource node, empty selection and match end hide it. |
| `TrainPanel` | Exactly one own **constructed** building with a non-empty `trains` roster is selected | Under-construction buildings, enemy buildings and non-training buildings hide it. Data-driven: own Campfire trains Workers so it shows `TrainPanel`; Field/Farm/Watchtower show only `SelectionPanel`. |
| `WorkerPanel` | Any own Worker is selected and it has specialization or drill options | Mixed selection uses the first own Worker; enemy Workers never show it. Hidden when the Worker has neither options (drill-only panel appears once a military building exists). |
| `SelectionPanel` | Any selectable entity is selected | Empty selection / cleared selection / death prunes the panel. Multi-select chips and the Upgrade button live inside it. |
| `ControlsCard` | User/settings toggle only | Never auto-shown; default hidden. |
| Research, Combat log, Result | Existing toggle/state behavior | Not auto-driven by selection. Combat log docks below `ResourceBar` when a right-docked log would overlap it (narrow logical widths). |

APIs on `SkirmishHud`:

- `set_build_menu_available(available: bool)` / `is_build_menu_available()` —
  drives BuildBar visibility; disabling also clears `_build_mode_id`.
- `is_build_bar_visible()` / `is_train_panel_visible()` /
  `is_worker_panel_visible()` / `is_selection_panel_visible()` — all use
  `is_visible_in_tree()`, so a hidden HUD or hidden panel is never reported
  visible (and never counted by `_is_point_over_visible_card` /
  `_scroll_area_at`).
- `SkirmishMatch._update_build_hint()` drives the BuildBar API on every
  selection change and periodic HUD refresh from
  `_selection.get_owned_worker_ids(LOCAL_PLAYER_ID)`.
  `_on_selection_changed()` cancels an active build placement (and shows an
  error toast) when the last own Worker leaves the selection, so no dangling
  ghost remains. `_on_world_match_ended()` disables the menu.

## Minimap-height layout band

`SkirmishHud.get_bottom_band_metrics()` derives the band from the runtime
`Minimap` rect (`top`, `bottom`, `height`, `bottom_margin`, `left`); constants
(216 px height, 20 px bottom margin, 20 px left) are only a pre-layout
fallback. `_apply_bottom_band_layout()` runs deferred after `_ready`, on
`Root.resized` / `Minimap.resized`, and when panels show/hide.

- **BuildBar / TrainPanel / WorkerPanel**: bottom edge = minimap bottom
  (20 px from the logical viewport bottom), height ≤ minimap height (216 px at
  the base logical resolution), so their top edge never rises above the
  minimap top. BuildBar top aligns with the minimap top; corners on the right
  share the minimap bottom.
- **BuildBar**: 470 px wide, centered, 6-column grid (26 buildables → 5 rows)
  inside `BuildScroll` (header + fixed-height 34 px hint box stay static).
  470 px keeps a clear gap from the 316 px WorkerPanel at 1280 logical width.
- **TrainPanel** (252 px, right) and **WorkerPanel** (316 px, right): fixed
  216 px band with `TrainScroll` / `DrillScroll` expanding and scrolling
  vertically. Build/train/worker scroll positions survive periodic refresh:
  identical rosters/options keep existing nodes, only changed action sets
  rebuild and reset scroll.
- **SelectionPanel**: left edge aligned with the minimap (x = 20), bottom
  10 px above the minimap top, height capped to the minimap height minus
  margin/content overhead (`_update_selection_scroll_height()`); short cards
  shrink to content, tall cards scroll inside `SelectionScroll`.
- **No overlap** at 1600×900 and 1280×720 (also safe at 1920×1080 by the same
  bottom-anchored math): bottom panels vs each other, minimap, HudToggleTile,
  TitleCard, ResourceBar, ProgressionCard and SelectionPanel.

### Stretch / resolution note

The project uses `canvas_items` stretch, 1600×900 base, aspect `expand`: a
16:9 window keeps a 1600×900 logical viewport and scales it (physical
1280×720 = 0.8×). Layout is computed from the runtime viewport/minimap rect, so
it remains correct at any logical size; the pass 3d tests and screenshots set
`content_scale_size` to 1280×720 to verify a true 1:1 logical 1280×720 layout
(minimap top y = 484, band 216 px, 20 px margins).

### Mouse wheel and hidden-input rules

`SkirmishHud._input()` does not consume clicks over live GUI controls and lets
the GUI handle non-wheel presses over scroll areas (scrollbars remain
draggable). Mouse-wheel presses over any **visible** scroll area (`BuildScroll`,
`TrainScroll`, `DrillScroll`, `SelectionScroll`, found via `_scroll_area_at()`)
are consumed and change `scroll_vertical` by 69 px, so the camera never zooms
while the pointer is over a menu or scrollbar track. Hidden panels and hidden
scroll containers fail `is_visible_in_tree()` and therefore never intercept
input or count as visible cards.

## Tests and screenshots

- `tests/unit/test_skirmish_hud_visibility.gd`: default BuildBar hidden, build
  menu API, band layout, wheel scroll + refresh persistence, capped
  SelectionPanel, hidden panels not intercepting input.
- `tests/unit/test_skirmish_hud_roster.gd`: 6-column BuildBar inside the band
  with scroll reachability; TrainPanel band height / scrolling.
- `tests/integration/test_skirmish_hud_contextual.gd`: real `SkirmishMatch`
  selection states (empty, own Worker, soldier, mixed, enemy unit/building,
  constructed/under-construction Barracks, Field, Campfire, death/removal),
  dangling placement cancellation, 1600×900 + 1280×720 band metrics, no
  overlaps, wheel scroll not zooming camera, combat log clear of ResourceBar.
- Screenshot harness: `/tmp/opencode/vis_pass3d.gd` →
  `/tmp/opencode/hud_pass3d/` (`clean`, `worker`, `soldier`, `barracks`,
  `field`, `worker_scrolled`, `research`, `log` at 1600×900 and 1280×720).

## Known limitations

- Free scrolling inside the fixed-height band can show a partial row at a
  scroll boundary (e.g. the scrolled WorkerPanel shows the bottom of the
  specialization row above the Drill section); this is standard
  `ScrollContainer` clipping and signals more content.
- 64×64 square specialization tiles ellipsize long bonus captions; the full
  description remains in the tile tooltip.
- At very small logical widths (< ~1100 px) the centered BuildBar and
  right-docked panels could eventually collide; nothing is hidden
  automatically. Documented for future responsive work.
