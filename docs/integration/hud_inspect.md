# HUD Full-Screen Inspect Menu (right-click)

User request (TR): "hud üzerindeki kutucuklara sağ tıklayarak o özelliğin veya
karakterin işlevini açıklamasını ve benzeri verileri yazan tam ekran menü
açılacak."

Right-clicking a command-menu tile or the selection card opens a full-screen
modal inspect page with the data-driven role, cost, statistics, effects,
requirements and instructions for that unit, hero, building, technology, age,
ability, Worker specialization or hero recall. Left-click behavior is
unchanged; right-click never triggers the tile action, never spends resources
and never closes the command menu.

## Files

New:
- `scripts/presentation/ui/inspect_content_builder.gd` (`InspectContentBuilder`)
  — turns an inspect target into a page dictionary. 980 lines.
- `scripts/presentation/ui/inspect_content_format.gd` (`InspectContentFormat`)
  — shared cost/number/effect formatting and definition lookups. 232 lines.
- `scripts/presentation/ui/inspect_overlay.gd` (`InspectOverlay`) — code-built
  full-viewport modal overlay (`CanvasLayer`, layer 46,
  `PROCESS_MODE_ALWAYS`). 655 lines.
- `tests/unit/test_inspect_content_builder.gd` — 9 tests.
- `tests/integration/test_hud_inspect_menu.gd` — 4 real-match tests.
- `docs/integration/hud_inspect.md` — this file.

Modified:
- `scripts/presentation/skirmish/skirmish_command_menu_tiles.gd` — new
  `consume_inspect_click(event, control)` helper (accepts a pressed right
  button on the control and reports true).
- `scripts/presentation/skirmish/skirmish_command_menu.gd` — new
  `tile_inspected(action, tile_id)` and `header_inspected()` signals; every grid
  tile and list row connects `gui_input`; the identity header (`Header`:
  selection card / hero status panel / selected building card) is
  `MOUSE_FILTER_STOP` with `gui_input` and tooltip "Right-click for full
  details"; new `get_header_panel()`. Stays inside the 999-line budget (982).
- `scripts/presentation/skirmish/skirmish_hud.gd` — new public inspect API,
  target resolvers, overlay lifecycle/pause ownership and disabled-tile
  right-click fallback (details below).
- `scripts/presentation/ui/help_content_sections.gd` — two small Help rows
  documenting right-click inspect (Start tips + Reading the HUD).
- `README.md` — controls table already notes HUD tile right-click inspect.

No gameplay/world/data/network files were modified for this feature.
`skirmish_world.gd`, `skirmish_match.gd`, nation/unit/building/map data and
`scripts/presentation/match/network_*` are untouched.

## Right-click detection and target routing

- Enabled grid tiles and list rows: the Button's `gui_input` receives the
  pressed right mouse button; `SkirmishCommandMenuTiles.consume_inspect_click`
  calls `accept_event()` on the button (the event is consumed, so the tile
  action `pressed` signal never fires and the event never reaches the world)
  and the menu emits `tile_inspected(action, tile_id)`.
- Disabled/dimmed tiles (locked by age, unaffordable, unavailable recall,
  active research/age, ...): Godot disabled `BaseButton`s receive no
  `gui_input` and swallow mouse events, so `SkirmishHud._input` checks a
  pressed right button against the current page's disabled tile rects
  (`_inspect_disabled_tile_at`) before the event is swallowed, marks it handled
  and opens the same tile inspect. Enabled tiles still go through `gui_input`.
- Selection card / hero status panel / selected character-building card: the
  command-menu identity header (`Header`) is `MOUSE_FILTER_STOP`; its labels
  ignore mouse so right-clicking anywhere on the card except the Focus button
  bubbles to the Header's `gui_input`, which consumes the click and emits
  `header_inspected()`. HUD resolves the current selection.
- List rows without a dedicated action (card body rows, multi unit chips) fall
  back to the selection target; multi-unit selections with one unit type
  inspect that unit, mixed groups render a selection overview.
- Left-click, hover detail, tooltips, wheel paging, tabs and the Focus button
  are unchanged.

Tile → target mapping in `SkirmishHud._resolve_inspect_target_for_tile`:

| Action / tile | Inspect target | Notes |
|---|---|---|
| `build` | `building` (tile building id) | cost/build time/HP/footprint/functions/defense |
| `train` | `unit` (tile unit id) or `hero` | `cost_override` = `_effective_unit_cost(...)` → `world.get_unit_cost(local_player_id, unit_id)` with `_definition_cost` fallback; Worker shows the nation wood/food mix |
| `research` | `technology` (tile tech id) | carries live tile `state` / `state_text` |
| `age` | `age` (`_next_age_id`, else `_current_age_id` / id suffix) | `final_age=true` when no next age is offered |
| `upgrade` | `building` (`meta.building_id` / `target_id` / display-name lookup) | `upgrade_from_id` = selected building id, tile cost + time + state |
| `hero_skill` | `ability` (`ability_id` from meta / tile) | carries tile `state_text` (ready / cooldown / mounted) |
| `recall_hero` | `recall` (`hero_id` from meta or local hero definition) | carries tile cost + state |
| `specialize` | `specialization` (meta or `spec:` suffix) | carries tile cost + state |
| `drill` | `unit` (meta unit id) + `drill` block | host building id, drill cost/time, tile state; unit train cost still effective |
| selection header | `unit` / `hero` / `building` / `resource` / `selection` | carries the full selection snapshot (HP, status, owner, construction) |

Selection hero detection: own living hero via `_selection_hero_entity_id()` and
`world.get_player_hero_definition(local_player_id)` (with nation fallback);
enemy/other heroes whose unit id equals a `NationHeroCatalog` hero id also open
the hero page. Missing definitions return a readable fallback page
(`ok=false`, `missing_definition=true`) instead of failing.

## Content sources

`InspectContentBuilder.build(target)` is static and data-driven; every number
comes from live definitions and registries (`SkirmishContentRegistry`,
`NationRegistry`, `NationHeroCatalog`, `HeroSkillRules`, ability resources in
`res://data/abilities`). No gameplay state is read or mutated.

- Unit / Character: name/kicker/role/summary, training cost (effective
  wood/food Worker mix when provided), train time, population, host buildings
  (scan of `BuildingDefinition.trains`), unlock age, nation owner, HP, attack
  damage, damage type, armor type, attack range, attack interval, DPS, move
  speed, vision, tags, `bonus_damage_by_tag`, naval bonus, unit abilities;
  worker/ship stats (gather rate, carry capacity, build power or "Cannot
  construct", movement domain, trade income, conversion profile, Worker
  specializations list); optional drill section; current HP/status/owner when
  selected. Worker training cost never includes stone or gold (only the
  effective wood and/or food mix; fallback is authored 50 wood).
- Hero: nation, class + class summary, level cap, command aura, relic slots,
  combat stats, Warhorse mount (+45% move speed while mounted, toggle cooldown
  from the ability resource), aimed ranged profile (damage, type, range,
  interval, projectile, speed, aim cone, DPS or "Melee only"), all hero
  abilities + universal/nation hero skills with effects and descriptions,
  Town Center recall cost and instructions, selected current HP/state.
  Thumbnail key resolves to the hero model key (`SkirmishHeroRules`).
- Building: role summary, cost, build time, HP, footprint in metres and grid
  tiles (`BuildingDefinition.get_footprint_tiles()`, walls/gates marked
  grid-exempt), population bonus, vision, prerequisites, unlock age, nation,
  tags, upgrade targets, buildable/upgrade-only note, drop-off kinds, current
  passive income rates (Farm +0.35 food/s, Mill +0.6 food/s, gold income),
  healing, trains, hosted researches, aura, Field capacity/replant, gate
  behaviour, siege-only / blocks movement / water placement, tower defense
  block, upgrade section when inspecting an upgrade tile, selected state.
  Icon and thumbnail use the building id through the shared HUD 3D thumbnail
  cache (2D fallback headless).
- Technology: description, cost, research time, host building, tier, unlock
  age, prerequisites (`get_all_prerequisite_ids()`), formatted stat modifiers,
  unlocked units/buildings, live status text.
- Age: description, order, cost, advance time, host building, required
  buildings, minimum buildings, required technologies, population bonus,
  non-neutral perks, unlocked units/buildings/technologies, live status; final
  age shows "Highest age reached" without a phantom advance cost.
- Ability / Hero skill: description, kind, target type/filter, cooldown,
  radius, secondary radius, cast range, duration, tick interval, live shortcut
  from InputMap, effect summary + numeric breakdown (heal/damage/siege/morale/
  multipliers/mount +45%/retinue cap), owning heroes (catalogue + skill ids)
  and units, live status text.
- Recall: hero name, recall cost (tile snapshot → hero `get_recall_cost()` →
  default hero definition), requirements, location (Town Center · Hero tab),
  instructions, live status.
- Worker specialization: fee, bonus resources + gather multiplier, off-role
  drawback, build speed, gold income, research speed, trade bonus, status.
- Resource node / multi selection / missing entries: readable fallback pages.

## Character guide sections (wired)

Unit and hero pages now append data-driven guide sections from
`InspectCharacterGuide` (`scripts/presentation/ui/inspect_character_guide.gd`,
helpers in `inspect_guide_format.gd`): `guide_actions` (command tiles/actions
with building/skill chips), `guide_training` (hosts, prerequisites, cost, drill
route), `guide_counters` (top 5 ranked counters from the damage matrix, tag
bonuses and naval bonuses), `guide_counter_tips` (armour profile, weak/strong,
range/speed, conversion, walls/towers, hero recall/relic drop) and
`guide_upgrades` (age perks, applicable technologies, host upgrades, Worker
specializations, transport capacity techs, hero relic options/army techs).
HERO-RPG `progression` and `relics` sections stay ahead of the hero guide
sections. The overlay renders optional section `chips` as wrapping tile panels
(`HFlowContainer` of `InspectChip`) and optional row `tone` tints
(`positive`/`warning`/`danger`/`muted`); existing sections without those keys
are unchanged. Details: `docs/integration/inspect_character_guide.md` and
`docs/integration/inspect_guide_hook.md`. Tests: `test_inspect_character_guide.gd`
(7/7), `test_inspect_content_builder.gd` (9/9), `test_hero_rpg_hud.gd` (2/2),
`test_hud_inspect_menu.gd` (4/4, guide headings/chips/overflow checks added).

## Overlay behavior (`InspectOverlay` + `SkirmishHud`)

- Full-viewport modal: `CanvasLayer` layer 46 (> Help layer 45 and HUD),
  `PROCESS_MODE_ALWAYS`. `Root` and `Backdrop` (dark 0.86 alpha) are full-rect
  `MOUSE_FILTER_STOP`. The panel fills the viewport minus an 18 px margin
  (1564×864 at 1600×900; 1244×684 at 1280×720) and uses WarsOfZurnaTheme
  golden-hour panel styles: brass frame, header with 3D thumbnail/icon, kicker,
  hero title, subtitle, close X, summary, scrollable section cards (2 columns
  at ≥1040 px wide, 1 column below), footer hint + "Esc closes" + Close button.
- Responsive: `viewport.size_changed` recomputes panel size/columns; vertical
  `ScrollContainer` (horizontal disabled) for long pages; every label wraps
  (`AUTOWRAP_WORD_SMART`, `clip_text=false`, `OVERRUN_NO_TRIMMING`) — no
  ellipsis or Turkish characters in any copy.
- Keyboard accessible: close X takes focus on open, Close button and X both
  close, Tab focuses buttons, Enter/Space activates the focused button.
  Esc / `cancel_action` closes inspect; `toggle_help` and `toggle_hud` are
  consumed while open.
- Pause/input ownership: `SkirmishHud.open_inspect` closes Help first, then
  pauses the scene tree only if it was not already paused
  (`_inspect_paused_tree`), and restores it on close only when the HUD owned
  the pause. An externally paused tree stays paused. While open the paused tree
  and full-screen STOP controls block world clicks, camera/WASD/arrow keys,
  command hotkeys, HUD toggles and selection changes; the backdrop consumes
  stray clicks.
- Coexistence: Help open + inspect closes Help and transfers pause ownership;
  pause menu open + inspect layers above it and Esc closes inspect while the
  pause menu/match stay paused underneath; result overlay visible + inspect
  layers above it and Esc closes inspect while the result stays up; combat log
  and secondary panels remain closed by `close_secondary_panel()` when inspect
  is open. `inspect_toggled(open)` reports state; `get_inspect_overlay()`,
  `get_inspect_target()`, `open_inspect_tile(tile_id)`,
  `open_selection_inspect()`, `open_inspect(target)`, `close_inspect()`,
  `is_inspect_open()` are the public HUD API. Resource tooltips hide while
  inspect is open.

## Worker nation cost HUD (wood/food contract)

The HUD Worker Train tile/tooltips/detail/legacy label use
`_effective_unit_cost(unit_id, definition)` → `world.get_unit_cost(local
player, unit_id)` → positive-entry normalization with `_definition_cost`
fallback. Only wood and/or food mixes are shown and required (Aurelith 15 wood +
35 food, Dunescar 50 food, Ironvale 35 wood + 15 food, Thornwood 50 wood,
legacy fallback 50 wood); affordability requires every resource in the mix and
live `update_resources` / `update_food` refresh re-enables the tile. No gold or
stone worker cost. Inspect pages use the same effective mix via
`cost_override`.

## Validation

Commands run from `/home/a/test/game` with Godot 4.8
(`/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script
res://tests/run_suites.gd` with `SUITES=...`):

- Unit batch (`/tmp/opencode/hud_inspect_unit_batch.log`): `test_main_menu`
  (13), `test_qa_menu_clicks` (3), `test_menu_and_duel_hud_visuals` (3),
  `test_release_config` (8), `test_hud_worker_nation_cost` (6),
  `test_hud_building_tiles` (5), `test_skirmish_hud_roster` (5),
  `test_inspect_content_builder` (9), `test_help_overlay` (8),
  `test_ui_copy_hygiene` (3), `test_hud_upgrade_options` (7),
  `test_hero_recall_hud` (3), `test_hud_hero_skills` (4) —
  **77 tests, 0 failed**.
- Integration batch (`/tmp/opencode/hud_inspect_integration_batch.log`):
  `test_worker_nation_cost_hud` (4 pass), `test_skirmish_hud_contextual`
  (3 pass), `test_skirmish_hud_resource_panel` (6 pass, 1 fail — see below),
  `test_hud_inspect_menu` (4 pass), `test_hero_skills_hud` (1 pass),
  `test_hero_recall_hud` (1 pass), `test_qa_hud_real_clicks` (3 pass),
  `test_help_flow` (4 pass) — **27 tests, 1 failed**.
  - The single failure is `test_skirmish_hud_resource_panel` /
    `test_single_resource_readout_objective_strip_and_no_title_card`:
    expected `Test Valley #4242 | ...`, got `Test Valley #317 | ...`. It
    fails in isolation too and comes from the map seed metadata
    (`map_generator.gd` was modified concurrently at 03:09 by another agent);
    no HUD map/seed code was changed by this task.
- `test_integrated_command_menu` (`/tmp/opencode/hud_inspect_integrated_command_menu.log`):
  3 pass, 2 fail — both failures are stale cost fixtures against current
  COMBAT-owned data, not inspect regressions:
  - `test_campfire_age_page_real_click_progress_and_train_queue`: expects
    Feudal Age to cost wood/stone and be affordable at start; current
    `data/ages/feudal.tres` costs 250 food.
  - `test_host_building_research_page_active_progress_completion_and_log`:
    expects Agriculture to cost 50 wood + 20 gold; current
    `data/technologies/agriculture.tres` costs 20 wood + 50 food.
  Not modified here (data/tests belong to COMBAT / shared fixtures).
- Content validator `tools/run_content_validation.gd`
  (`/tmp/opencode/hud_inspect_content_validator.log`): **PASSED** (0 errors,
  0 warnings; 197 `.tres` files scanned).
- `--import`: exit 0, no script parse errors.
- `tests/unit/test_code_hygiene.gd` (`/tmp/opencode/hud_inspect_code_hygiene.log`):
  run last after all edits — **4 tests, 0 failed** (typed public functions, no
  debug/unfinished markers, script size budget, discoverability).
- Final focused UI batch after the last overlay/help edits
  (`/tmp/opencode/hud_inspect_final_ui_batch.log`): 56 tests, 0 failed.

Screenshots (rendered at 1600×900 and 1280×720 with `DISPLAY=:2`):
- `/tmp/opencode/hud_inspect/1600x900_01_hero.png`,
  `02_worker_mixed_wood_food.png`, `03_building.png`, `04_technology.png`,
  `05_age.png`, `06_ability_warhorse.png`, `07_ability_nation.png` and the
  matching `1280x720_*` set (hero, worker with 15 wood + 35 food, Town Center
  building, Agriculture, Feudal Age, Warhorse, Dawn Benediction).
- `/tmp/opencode/skirmish_only/` (main menu + Help at 1600×900/1280×720,
  generated by the previous UI pass and still matching the current menu).
- `/tmp/opencode/worker_nation_cost/` (Aurelith mixed bright/dim, Dunescar
  food-only dim, Thornwood wood-only, 1280×720 mixed; generated at 02:53 after
  the wood/food cost revision).

## Known notes / limitations

- Inspect pages are snapshots built when opened; reopening refreshes data.
- Disabled `BaseButton` tiles cannot emit `gui_input` in Godot, so their
  right-click is caught by the HUD `_input` fallback instead of the menu
  signal; enabled tiles and the header use the menu signals/`gui_input`.
- `test_skirmish_hud_resource_panel` seed mismatch and the two stale
  `test_integrated_command_menu` cost expectations are external to this task
  (details above).
- `skirmish_hud.gd` is a legacy oversized script (grandfathered in
  `test_code_hygiene.gd`); all new inspect files are under the 999-line budget
  (builder 980, format 232, overlay 655), as are command menu (982), tiles
  (543), tests (435 / 759) and main menu (967).
- 3D thumbnails/hero renders need a renderer; headless falls back to 2D glyphs.
