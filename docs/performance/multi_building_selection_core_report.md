# Multi-building selection core report (MULTI-CORE)

Scope: selection mechanics, selected-building visuals and local/network command
dispatch for multi-building selection. HUD merged menus/presenters are owned by
MULTI-HUD; this change only feeds their existing intent signals.

## Files changed

- `scripts/presentation/skirmish/skirmish_selection.gd`
  - `toggle_many()` for Shift box selection (toggle semantics, duplicates collapsed, max 64).
  - `get_owned_training_buildings()` (constructed + trait filter, entity-id de-dupe).
  - Public `building_trains()` helper; `find_owned_constructed_building()` kept compatible.
- `scripts/presentation/skirmish/skirmish_picking.gd`
  - `buildings_in_screen_rect()` geometric box selection for own buildings.
  - Shared `box_selection_candidates()` rule: units win when boxed; buildings are
    chosen when no own unit is boxed, or additionally for additive (Shift) boxes.
- `scripts/presentation/skirmish/skirmish_selection_box_rules.gd` (new, preloaded helper)
  - Own unit/building queries, additive commandable-click classification (own unit,
    own building, own live sheep), box entity gathering for local input.
- `scripts/presentation/skirmish/skirmish_input_controller.gd` (998 lines)
  - Shift+click toggles own buildings as well as units/sheep; never mixes inspected
    enemy/resource selection with own commandables.
  - Box selection uses the shared building fallback/additive rule and toggles on
    additive; double-click same-type and Ctrl+A behavior unchanged; hotkeys/control
    groups already preserve buildings.
- `scripts/presentation/match/network_match_input.gd` (988 lines)
  - Uses `network_match_selection_rules.gd` (new preloaded helper): additive toggle,
    duplicate collapse, max 64 cap, own-entity validation, shared box rule parity.
- `scripts/presentation/skirmish/match2_ui_intents.gd`
  - `on_train_button_pressed()` sends one `request_train` per selected own
    constructed building whose definition trains the unit (deduped, unrelated
    categories untouched), aggregates success count or first failure reason.
  - Research/upgrade/repair/cancel/garrison remain single requests to the HUD id.
- `scripts/presentation/match/network_match_hud_glue.gd`
  - `on_train_button_pressed()` sends `issue_train` to every selected own constructed
    mirror wrapper whose definition trains the unit (respects `can_issue_commands`,
    dedupes ids, aggregates feedback); static `collect_training_building_ids()` is
    headless-testable. Single selection feedback remains "Training X.".
- `scripts/entities/skirmish/skirmish_selection_indicator.gd`
  - Building emphasis style: footprint-exact thicker/brighter base ring, always-on
    outer footprint outline ring, four emissive ground beacons, friendly gold and
    distinct enemy color (palette cue modes preserved: double/dashed + contrast ring).
  - Pure helpers: `building_ring_radius()`, `get_building_style()`,
    `get_building_marker_positions()`, `has_building_emphasis()`,
    `has_visible_building_emphasis()`.
- `scripts/entities/skirmish/building_entity.gd` (selection indicator setup/style lines only)
  - Uses `building_ring_radius(get_footprint_radius())` and emphasis style; preserves
    visibility on `set_selected`, rebuild and natural-feature/cancel hides.
- `scripts/presentation/match/network_entity_view.gd` (selection ring style/visibility only)
  - Mirror building views use the same footprint radius helper and building emphasis
    style with own/enemy ownership; deselection hides the ring (and all children).

## Validation (executed)

- `--check-only` on changed standalone scripts: skirmish_selection.gd,
  skirmish_picking.gd, skirmish_selection_box_rules.gd, skirmish_input_controller.gd,
  skirmish_selection_indicator.gd, building_entity.gd, network_match_input.gd,
  network_match_selection_rules.gd, network_entity_view.gd: clean.
  `match2_ui_intents.gd` / `network_match_hud_glue.gd` standalone `--check-only`
  currently hit an unrelated concurrent WIP parse error in
  `scripts/ai/ai2_controller_state.gd` (plus `LoadingScreen` autoload resolution
  under `--check-only`); their runtime probe loading passed.
- Temp headless probe `/tmp/opencode/multi_core/probe_multi_core.gd`: **ALL PASS**
  (50 checks): Shift click/toggle own buildings, additive box mixed units+buildings,
  building-only box fallback, camera-projected building box, selection cap 64,
  network additive toggle/dedupe/cap, trait/constructed/owner filters, local train
  dispatch N calls only to trait buildings, partial/all-fail aggregate feedback,
  research exactly 1, upgrade/repair/cancel/garrison exactly 1 single target,
  network glue wrapper filter, ring radius parity for footprints 0.5/1.0/1.5/2.0,
  friendly gold vs enemy distinct, cue patterns, outline+4 beacons visibility and
  deselection hiding.
- `SUITES="res://tests/unit/test_code_hygiene.gd" ...`: 4 tests, 0 failed.
- `tools/run_content_validation.gd`: PASSED (0 errors, 0 warnings, 17 info).
- `git diff --check` on all touched/new files: clean.

## Risks / notes

- Concurrent WIP outside this scope (`scripts/ai/ai2_controller_state.gd` parse
  failure) causes dependency warnings in standalone checks; not modified here.
- Building beacons are cosmetic MeshInstance3D children created lazily per selected
  building indicator; shared cached material from `AccessibilityCueKit`, 4 shared
  cylinder meshes per indicator.
- No commit/push performed.
