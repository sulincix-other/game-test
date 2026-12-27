# HUD pass 3e integration notes

Hand-off notes for the integrated command menu + building-hosted progression HUD pass.
Feature reference: `docs/INTEGRATED_MENU.md`. Contract:
`docs/INTEGRATED_MENU_AND_BUILDING_PROGRESSION_CONTRACT.md`.

## 1. Files changed (HUD-owned only)

| File | Change |
|---|---|
| `scripts/presentation/skirmish/skirmish_command_menu.gd` | New `SkirmishCommandMenu` (`PanelContainer`, 965 lines): programmatic header/tabs/grid-or-list/detail/status layout, pager, wheel page turn, tile + list-row factory, dim/lock visual, cost strips, detail wrapping, list mode. |
| `scripts/presentation/skirmish/skirmish_command_menu_styles.gd` | New (89 lines) `SkirmishCommandMenuStyles.build()` StyleBox table (panel, detail, tile states, tabs, rows, icon buttons, keycaps). |
| `scripts/presentation/skirmish/skirmish_hud.gd` | Integrated single menu; removed old panels and scroll special-casing; bottom-band layout (`_apply_bottom_band_layout`), new top-band wrap (`_apply_top_band_layout`), context resolution, per-context views (build/worker/train/research/age/upgrade/card/multi/log/controls), world-gated build block text, age-locked drill dimming, card body-row dedupe, in-band log/help toggles. |
| `scripts/presentation/skirmish/skirmish_hud_format.gd` | Tooltip/cost/short-text formatting helpers (`format_tile_tooltip`, `get_cost_entries`, `first_line`, building name table). |
| `scripts/presentation/skirmish/skirmish_hud_icons.gd` | Action/tab/resource/lock/check/unit/building icon glyphs used by the menu tiles and tabs. |
| `scripts/presentation/skirmish/skirmish_match.gd` | Nations section 1 wiring; selection context snapshots for worker / building / unit / multi / enemy / node; host-grouped research + age snapshots; drill options; Esc closes log via `close_secondary_panel()`. |
| `scenes/ui/skirmish_hud.tscn` | Removed BuildBar/TrainPanel/WorkerPanel/SelectionPanel/ProgressionCard/ResearchOverlay/CombatLogPanel/ControlsCard + all ScrollContainers; added single `CommandMenu` and right-slot toggle buttons; TitleCard subtitle wrapping support. |
| `tests/integration/test_integrated_command_menu.gd` | New integration suite (5 tests) for the single menu on the real `SkirmishMatch`. |
| `tests/unit/test_skirmish_hud_visibility.gd`, `tests/unit/test_skirmish_hud_pass3b.gd`, `tests/unit/test_skirmish_hud_roster.gd`, `tests/integration/test_skirmish_hud_pass3b.gd`, `tests/integration/test_skirmish_hud_contextual.gd`, `tests/integration/test_qa_hud_real_clicks.gd`, `tests/integration/test_skirmish_match.gd` | Updated/new-menu assertions: no ScrollContainer, band geometry, paging, dim states/clicks, drill age-lock dimming, card rows, CostStrip `HFlowContainer`. |

No world/AI/data/tech/age/building/model files or non-HUD progression tests were edited by this
pass.

## 2. Nations wiring (`skirmish_match.gd`, `docs/integration/nations.md` section 1)

- `MatchSetupState.consume()` runs in `_ready()` before `_hud.set_map_name(...)`; `reset()` is not
  called so a restart keeps the resolved nations.
- Members `_player_nation_id` / `_enemy_nation_id` default to `nation.aurelith` / `nation.ironvale`
  (via `NationRegistry.get_default_player_nation_id()` / `get_default_enemy_nation_id()`), and
  `nation_setup.get(..., default)` fills them from the nation select / CLI flags.
- Subtitle: `"%s | %s vs %s | Skirmish" % [_map_title_with_seed(), _nation_display_name(player),
  _nation_display_name(enemy)]` (e.g. `Test Valley #317 | Aurelith Compact vs Ironvale Clans |
  Skirmish`). At 1280 wide the HUD wraps it onto two lines so it never collides with ResourceBar.
- `world.configure(_map, {1: _player_nation_id, 2: _enemy_nation_id})` is called before
  `start_match()`.
- Getters: `get_player_nation_id() -> StringName`, `get_enemy_nation_id() -> StringName`, plus
  `_nation_display_name(nation_id)` (registry display name, falls back to the raw id).
- Build tiles are resolved through `_resolve_buildable_ids()` ->
  `world.get_buildable_building_ids_for_player(1)` (fallback to `get_buildable_building_ids()` when
  absent). Nation-unique buildings of the enemy nation are never listed.
- Train roster keeps age-locked units visible but dimmed and filters out other nations' unique
  units using `NationRegistry.get_item_owner_nation(unit_id)` vs `world.get_player_nation_id(1)`
  (falling back to the snapshot owner when the world helper is absent).

## 3. World helpers used through `_world_call` (with fallbacks)

| Helper | Used for | Fallback when absent |
|---|---|---|
| `get_buildable_building_ids_for_player(1)` | Worker Build tab tile list | `get_buildable_building_ids()` |
| `is_building_unlocked(1, id)` | age/nation unlock short reason | unlocked (optimistic) |
| `can_build_building(1, id, true)` -> `{ok, reason, missing_prerequisites}` | authoritative build tile gate; reasons `match_over`, `unknown_building`, `not_buildable`, `age_locked`, `nation_locked`, `missing_prerequisite`, `not_enough_resources` | local prereq comparison + affordability |
| `get_missing_prerequisites(1, id)` | prerequisite names for the tooltip/state text | `definition.prerequisite_buildings` vs constructed `world.get_buildings(1)` |
| `get_building_role_summary(id)` | optional role sentence in build tile tooltip + detail hint | `definition.role_summary` |
| `get_technologies_for_building(building_id)` | Research tab tiles (only host building techs) | snapshot entries already grouped by `host_building_id` |
| `get_technology_host_building_id(tech_id)` | host filter for research entries | entry `host_building_id` |
| `get_age_host_building_id(1)` | whether the selected building gets the Age tab / age host detail | `building.campfire` or entry host |
| `is_unit_unlocked(1, unit_id)` | age-locked drill tiles dim with `Requires <Age>` | unlocked |
| `can_drill_worker` / drill options from `SkirmishMatch` | drill tile costs/times and affordability | snapshot costs |

`_world_call(method_name, args)` is `_has_world_method` guarded and returns `null` when the
method is missing; `_bool_world_call` takes a fallback. The HUD never assumes a helper exists.

Status at hand-off: the world landed `can_build_building`, `get_missing_prerequisites`,
`get_building_role_summary` (plus `get_technologies_for_building`,
`get_technology_host_building_id`, `get_age_host_building_id`) during this pass; all suites were
rerun with the real gate active (Workshop/Archery Range/etc. show lock cues from
`missing_prerequisite`). If the world reason set grows, extend the `match reason:` block in
`SkirmishHud._build_block_text()`; unknown reasons keep the local affordability guard so a tile is
never bright when unaffordable.

## 4. Addenda notes

### 4.1 Dimmed-but-visible tiles
- `dim` flag on a tile -> `SkirmishCommandMenu._apply_tile_visual()` sets `button.disabled = true`,
  `modulate = (0.60, 0.63, 0.68, 1.0)` and shows `LockIcon`. `_on_tile_button_pressed()` returns
  early for dim tiles; HUD `press_*` helpers also check `button.disabled`, so neither synthetic
  nor real clicks emit requests.
- Covered for: build (cost, unlock age, nation lock, prerequisites), train (cost, population cap,
  queue full, unlock age), research (cost, prerequisites, host, active research, unlock age),
  age (cost, required buildings, missing Campfire, advancing), upgrade (cost, `Requires a later
  age`), worker specialize (cost) and drill (cost, unlock age).
- Distinct non-dim states: selected build tile (bright gold `●`), researched (green `✓`), active
  research/age (green border, `%` badge, `MiniBar` progress, status strip bar + `NN% · Ns`).
- Live refresh: every `SkirmishMatch.refresh_hud()` rebuilds the view; `SkirmishCommandMenu`
  reuses the tile buttons keyed by context and re-applies state, so granting resources or
  completing a building brightens tiles without a manual reselect (unit test
  `test_build_tiles_dim_when_unaffordable_ignore_clicks_and_brighten_live`, prerequisite gate
  test, integration real-click test).

### 4.2 Build prerequisite gate
- Tooltip + state text: `Requires <Missing 1>, <Missing 2>` using display names (e.g.
  `Requires Resource Camp, Barracks`), plus the role summary in the tooltip and detail hint when
  available. Age-locked tiles read `Requires <Age Name>`.
- Tests: `tests/unit/test_skirmish_hud_roster.gd::test_build_prerequisite_gate_dims_tiles_until_met`
  (fake gate, dim + tooltip + click ignored + brightens when gate opens),
  `tests/integration/test_integrated_command_menu.gd::test_real_clicks_on_pager_tabs_build_tiles_specialize_and_dim_ignored`
  (real world gate: Archery Range dimmed, tooltip `Requires Barracks`, real click starts nothing,
  building count unchanged), `test_age_locked_build_tile_dims_with_short_unlock_reason`.
- Screenshots: `worker_build1_*.png` (page 1: 4 affordable tiles bright, prerequisite/age-locked
  tiles dimmed with lock cues, e.g. Archery Range, Stable, Workshop), `worker_build2_*.png`
  (page 2: mostly dimmed late-roster tiles with one bright tile), `worker_tab_*.png`
  (5 age-locked drill tiles dimmed with lock cue next to 2 affordable drills), plus the locked
  Research page (`barracks_research_*.png`) and Upgrade tab (`watchtower_upgrade_*.png`).

## 5. Test results at hand-off

Run with `/tmp/opencode/hud_runner.gd` (headless, each suite parse-checked with `--check-only`
first):

| Suite | Result |
|---|---|
| `tests/unit/test_skirmish_hud_visibility.gd` | FAILURES=0 ASSERTIONS=196 TESTS=10 |
| `tests/unit/test_skirmish_hud_pass3b.gd` | FAILURES=0 ASSERTIONS=128 TESTS=3 |
| `tests/unit/test_skirmish_hud_roster.gd` | FAILURES=0 ASSERTIONS=92 TESTS=5 |
| `tests/integration/test_skirmish_hud_pass3b.gd` | FAILURES=0 ASSERTIONS=209 TESTS=7 |
| `tests/integration/test_skirmish_hud_contextual.gd` | FAILURES=0 ASSERTIONS=298 TESTS=3 |
| `tests/integration/test_integrated_command_menu.gd` | FAILURES=0 ASSERTIONS=349 TESTS=5 |
| `tests/integration/test_qa_hud_real_clicks.gd` | FAILURES=0 ASSERTIONS=19 TESTS=3 |
| `tests/integration/test_skirmish_match.gd` | FAILURES=0 ASSERTIONS=3436 TESTS=23 (incl. age-locked drill dim assertions) |
| `tests/unit/test_skirmish_hud_icons.gd` | FAILURES=0 ASSERTIONS=2200 TESTS=6 |
| `tests/unit/test_match_hud.gd` | FAILURES=0 ASSERTIONS=209 TESTS=6 |
| `tests/integration/test_skirmish_match_animations.gd` | FAILURES=0 ASSERTIONS=215 TESTS=1 |
| `tests/integration/test_nation_select.gd` | FAILURES=0 ASSERTIONS=810 TESTS=8 |
| `tests/integration/test_nation_world.gd` | FAILURES=0 ASSERTIONS=523 TESTS=13 |
| `tests/integration/test_skirmish_field.gd` | FAILURES=0 ASSERTIONS=192 TESTS=7 |
| `tests/unit/test_pause_menu.gd` | FAILURES=0 ASSERTIONS=180 TESTS=5 |
| `tests/unit/test_dedicated_ui_scenes.gd` | FAILURES=0 ASSERTIONS=106 TESTS=6 |
| `tests/unit/test_main_menu.gd` | FAILURES=0 ASSERTIONS=1020 TESTS=17 |
| `tests/unit/test_qa_menu_clicks.gd` | FAILURES=0 ASSERTIONS=45 TESTS=3 |

- Headless `--import`: exit 0, 0 errors.
- `tests/unit/test_code_hygiene.gd`: debug-marker / discoverability / signature checks pass for all
  files; the only size-budget failure is `scripts/presentation/animation/procedural_animator.gd`
  (1015 lines, owned by another agent, not touched by this pass). HUD scripts are within budget
  (`skirmish_command_menu.gd` 965, `skirmish_command_menu_styles.gd` 89; `skirmish_hud.gd`,
  `skirmish_hud_icons.gd`, `skirmish_match.gd` are grandfathered).
- Transient failures observed earlier (`test_pause_menu`, `test_dedicated_ui_scenes`) were caused
  by concurrent edits to `skirmish_world.gd` / networking scripts mid-run and pass on the closing
  rerun.

## 6. Screenshots

`/tmp/opencode/hud_pass3e/` - 21 states x 1600x900 and 1280x720 (42 PNGs), script
`/tmp/opencode/vis_pass3e.gd`: `clean`, `worker_build1`, `worker_build2`, `worker_tab`,
`barracks_train`, `barracks_research`, `blacksmith_research`, `research_active`,
`research_done`, `age_idle`, `age_progress`, `field`, `soldier`, `multi`,
`watchtower_upgrade`, `log_p1`, `log_p2`, `help`, `enemy_building`, `enemy_unit`, `node`.

## 7. Follow-ups / limitations

- Combat log raw ids come from `CombatLogProvider` (not HUD-owned).
- Single-line identity cards repeat the header status line as their one body row (kept so the
  identity card still renders an `info:0` row for legacy `set_selection_summary` callers).
- Menu script budget: `skirmish_command_menu.gd` is 965 lines (limit 1000); put new style data in
  `skirmish_command_menu_styles.gd` and new formatting helpers in `skirmish_hud_format.gd`.
