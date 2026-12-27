# Context-sensitive mouse cursors (Skirmish match)

Status: **landed**. The real skirmish match now swaps the OS arrow for a
contextual icon derived from the current selection and the entity under the
pointer (for example: worker selected + hovering a tree → axe). The feature is
presentation-only: it reads world/selection state, never issues commands, and
never mutates gameplay state.

## Mapping

| Selection | Pointer target | Cursor id | Icon (48×48 SVG, hotspot) |
|---|---|---|---|
| anything | paused / match over / menus disabled | `default` | system arrow |
| anything | any visible HUD Control (panels, minimap, command menu, tooltips) | `default` | system arrow |
| any | empty ground, fog-hidden or invalid target, own entity, unknown data | `default` | system arrow |
| hero mode active | hostile in the hero aim cone (`get_aim_target() > 0`) | `attack` | `sword.svg` (40, 8) blade tip |
| hero mode active | no aim target | `default` | system arrow |
| build placement mode | ghost / wall chain currently valid | `build` | `hammer.svg` (33, 14) head |
| build placement mode | ghost / chain invalid (blocked, out of bounds, no resources) | `invalid` | `not_allowed.svg` (24, 24) centre |
| own worker(s) selected | resource node `tree` / `wood` / `logs` (gatherable) | `gather_wood` | `axe.svg` (10, 12) cutting edge |
| own worker(s) selected | resource node `stone` / `gold` / `iron` (gatherable) | `gather_stone` | `pickaxe.svg` (33, 12) pick apex |
| own worker(s) selected | resource node `berry` / `fish` / `deer` / `boar` / `sheep` (not live, gatherable) | `gather_food` | `basket.svg` (24, 9) handle top |
| own worker(s) selected | live sheep (`is_live_animal()`) | `carry` | `hand.svg` (27, 8) middle fingertip |
| own worker(s) selected | own **incomplete** building (construction site) | `build` | `hammer.svg` (33, 14) |
| own worker(s) selected | own **ready** field (`FieldState.is_ready()` and not renewing) | `gather_food` | `basket.svg` (24, 9) |
| own worker(s) selected | own constructed drop-off that accepts **every** cargo kind carried by the selected workers | `deliver` | `sack.svg` (24, 18) rope tie |
| own unit(s) selected (worker or military) | visible enemy unit or enemy building (workers on enemy included) | `attack` | `sword.svg` (40, 8) |
| own **buildings only** selected (no own units) | empty valid ground, every selected building is a constructed producer of the same land/naval class | `rally` | `flag.svg` (14, 43) pole base |
| own buildings only selected | over any entity, non-producer, incomplete, mixed naval/land group, or invalid ground | `default` | system arrow |

Notes that mirror the authoritative world:

- **Depleted / carried nodes** (`get_remaining() <= 0`, `is_carried()`) never
  show a gather cursor.
- **Live sheep** shows the grab hand only when the world exposes
  `request_carry_sheep`; without it the input router falls back to gathering
  (basket).
- **Delivery** mirrors `SkirmishWorld.request_deliver_resources`: the building
  must own a non-empty `definition.dropoff_kinds` (so `building.campfire` is not
  a drop-off; Town Center, Resource Camp, Market, Dock, Mill … are) and *all*
  carried kinds of the selected workers must be accepted, because the world
  rejects the whole batch atomically.
- **Rally** mirrors `SkirmishWorld.set_rally_point`: only constructed buildings
  with a non-empty `definition.trains`, and a mixed group is allowed only when
  all producers share the same naval/land class (`UnitDefinition.is_naval()`).
  Naval rally points require navigable ship water
  (`is_naval_water_position(x, z, 0.85)`); land rally points require dry ground
  inside `world.get_bounds()`.
- **Fog**: enemies are only hovered while `is_entity_visible_to(local_player,
  entity)` is true; neutral resource nodes additionally accept explored
  positions. Hidden enemies resolve to `default`, never to the sword.
- **Repair** does not exist as a world/input action today, so the hammer is
  intentionally limited to incomplete own sites and valid build placement.
- A military-only selection never shows worker job cursors; own-unit command
  cursors take priority over building rally when both are selected.

## Priority order (`SkirmishCursorRules.resolve`)

1. `hero_mode` → `attack` when an aim target is live, else `default`
2. `commands_enabled == false` (pause, match over, hero-mode RTS lock) → `default`
3. `ui_hovered` (`Viewport.gui_get_hovered_control() != null`) → `default`
4. `build_mode` → `build` when valid, else `invalid`
5. own units selected → unit command resolver (resources, buildings, enemy
   units, else `default`)
6. own buildings only selected + rally-ready → `rally` on empty valid ground,
   else `default`
7. otherwise → `default`

Hero mode is evaluated before step 2 on purpose: while hero mode is active the
match disables RTS commands by design, and pause / match-over / hero death all
exit hero mode, so the hero controller's aim target alone decides between the
sword and the arrow.

## Files

| File | Role |
|---|---|
| `scripts/presentation/skirmish/skirmish_cursor_rules.gd` | Pure, static rules (`SkirmishCursorRules`): cursor id constants, `CursorContext`, `resolve()`, `resource_cursor_for_kind()`, `dropoff_accepts()`, `can_deliver_cargo()`, `is_producer_definition()`, `is_naval_producer()`, `is_known_cursor()`, `ALL_CURSORS`. No scene-tree or world access. |
| `scripts/presentation/skirmish/skirmish_cursor_controller.gd` | `SkirmishCursorController extends Node`: polls the pointer every `POLL_INTERVAL = 0.04 s` in its own `_process`, fills a `CursorContext` from read-only queries, applies the cursor with `Input.set_custom_mouse_cursor(texture, Input.CURSOR_ARROW, hotspot)` and restores with `Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW, Vector2.ZERO)`. Caches textures; skips the DisplayServer call when `DisplayServer.get_name() == "headless"` while still tracking logical state. |
| `assets/ui/cursors/{axe,pickaxe,sword,hammer,basket,hand,sack,flag,not_allowed}.svg` | Nine self-authored 48×48 flat low-poly icons (warm dark outline `#190f09`, steel/wood/gold fills, baked offset shadow group). No third-party assets, no license/attribution obligations. Default uses the OS arrow. |
| `scripts/presentation/skirmish/skirmish_match.gd` | Minimal wiring (6 small hunks): `_cursor_controller` member, creation + `configure(...)` after the input controller, `set_hero_controller(_hero_controller)`, `get_cursor_controller()`, `update_now()` in the throttled HUD refresh block, and `restore_default_cursor()` in `_exit_tree()`. |
| `tests/unit/test_skirmish_cursor_rules.gd` | 9 unit tests for every mapping, priority interaction, helper and the asset/hotspot table. |
| `tests/integration/test_context_cursor.gd` | 4 integration tests against the real `skirmish_match.tscn` scene (staged resources/buildings/units, real camera projection, real fog, pause menu, hero mode aim scan, scene exit). |

### Controller API (for tests / automation)

- `configure(world, selection, input_controller, local_player_id, world_picker, camera)`
- `set_hero_controller(hero_controller)` (duck-typed: `is_hero_mode_active()`, `get_aim_target()`)
- `set_enabled(enabled)`, `is_enabled()`, `update_now() -> StringName`,
  `refresh_on_selection_changed()`, `restore_default_cursor()`
- `get_active_cursor_id()`, `is_custom_cursor_active()`, `get_cursor_texture(id)`,
  `get_cursor_hotspot(id)`
- test hooks: `set_mouse_position_override(Vector2 | null)`,
  `set_ui_hover_override(bool | null)`
- static display state: `last_display_cursor_id`, `display_apply_count`,
  `display_restore_count`

The controller also connects `selection.selection_changed` and
`build_placer.placement_mode_changed` itself, and its own `_process` keeps
polling while the match `_process` is early-returning during pause, so opening
the pause menu always swaps back to the system arrow and closing it restores
the hover cursor.

## Rendered evidence

Harness (windowed, real `skirmish_match.tscn`, HUD visible, 1600×900):
`/tmp/opencode/cursor/cursor_shots.gd` (real pointer warp + matching mouse
motion events + read-only controller overrides for determinism). The composer
`/tmp/opencode/cursor/compose_evidence.py` rasterizes the **actual project
SVGs** at 48×48 and places each icon at `pointer − hotspot` on the clean
in-engine frame (default states use the live 32×32 system arrow captured with
`/tmp/opencode/cursor/xcursor_dump.py`).

All 16 states resolved to the expected cursor id in the run log
(`/tmp/opencode/cursor/shots_run5.log`):

| # | Shot (`/tmp/opencode/cursor/shots/`) | Cursor id |
|---|---|---|
| 01 | `01_default_empty_ground_composite.png` | `default` |
| 02 | `02_worker_tree_axe_composite.png` | `gather_wood` |
| 03 | `03_worker_stone_pickaxe_composite.png` | `gather_stone` |
| 04 | `04_worker_berry_basket_composite.png` | `gather_food` |
| 05 | `05_worker_sheep_hand_composite.png` | `carry` |
| 06 | `06_worker_site_hammer_composite.png` | `build` |
| 07 | `07_worker_field_basket_composite.png` | `gather_food` |
| 08 | `08_worker_deliver_sack_composite.png` | `deliver` |
| 09 | `09_soldier_enemy_sword_composite.png` | `attack` |
| 10 | `10_rally_flag_composite.png` | `rally` |
| 11 | `11_build_valid_hammer_composite.png` | `build` |
| 12 | `12_build_invalid_not_allowed_composite.png` | `invalid` |
| 13 | `13_ui_hover_default_composite.png` (minimap hovered) | `default` |
| 14 | `14_hero_mode_aim_sword_composite.png` (aim target 72) | `attack` |
| 15 | `15_hero_mode_no_target_default_composite.png` | `default` |
| 16 | `16_pause_paused_default_composite.png` (axe underneath, restored on resume) | `default` |

Aggregate images:

- `/tmp/opencode/cursor/contact_sheet.png` — all nine icons on dark, grass and
  dirt backgrounds at 4× / 1× / 2×.
- `/tmp/opencode/cursor/hotspots_check.png` — hotspot markers on 4× icons.
- `/tmp/opencode/cursor/evidence_sheet.png` — 16 labeled 1:1 context crops
  around the pointer with the composited cursor.
- `/tmp/opencode/cursor/composites_overview.png` — 16 full 1600×900 frames
  with the composite cursor and HUD.
- `/tmp/opencode/cursor/shots/zoom_<name>.png` — 2× close-up per shot.

## Tests

```bash
# Import (also imports the new SVGs)
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless \
  --path /home/a/test/game --import

# Targeted suites
SUITES="res://tests/unit/test_skirmish_cursor_rules.gd,res://tests/integration/test_context_cursor.gd" \
  timeout 280 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless \
  --path /home/a/test/game --script /tmp/opencode/run_suite.gd

# Content validation and final hygiene
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless \
  --path /home/a/test/game --script res://tools/run_content_validation.gd
SUITES="res://tests/unit/test_code_hygiene.gd" timeout 280 \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless \
  --path /home/a/test/game --script /tmp/opencode/run_suite.gd
```

Coverage highlights:

- **Unit** (`test_skirmish_cursor_rules.gd`): cursor catalog + all nine textures
  exist at 48×48 with in-bounds hotspots; default on empty/disabled/UI hover;
  build valid/invalid and UI priority; hero mode aim rule; every wood/stone/food
  kind, live sheep, depleted/unknown/hidden nodes, military-only selection;
  incomplete site, ready field, drop-off cargo acceptance (compatible, mixed
  compatible, incompatible, empty cargo, non-drop-off); enemy units/buildings
  for workers and soldiers vs fog-hidden; own units/buildings/neutral; rally
  flag and its blockers; helper parity (`resource_cursor_for_kind`,
  `dropoff_accepts`, `can_deliver_cargo`, `is_producer_definition`,
  `is_naval_producer`).
- **Integration** (`test_context_cursor.gd`): real match scene with staged
  tree/wood/stone/gold/berry/sheep, incomplete barracks, ready field,
  watchtower, enemy raider, own worker/soldier/Town Center; verifies hover
  picks, cursor id + texture + static display state, that hovering never issues
  worker orders or spawns entities, cargo delivery rules with `set_carried`,
  fog-hidden enemy Town Center → `default` and not pickable, real HUD minimap
  hover via viewport input → `default`, pause menu → `default` and resume →
  `attack`, manual disable → `default`, hero mode (RTS commands disabled by
  design, no target → `default`, staged aim-cone enemy → aim lock → `attack`,
  moving it out of the cone → `default`), build placement valid/invalid ghost
  with `update_build_preview` and UI-hover override, rally flag on empty ground
  vs. entity/mixed selections, and `queue_free()` restoring
  `last_display_cursor_id == &"default"` with no controller left behind.

## Known limitations

- **Hero mode pointer capture**: `HeroThirdPersonController` captures (hides)
  the OS pointer on entering hero mode and draws its own crosshair overlay, so
  in hero mode the sword/default arrow state is tracked logically and applied
  for `CURSOR_ARROW` but the captured pointer is not visibly drawn. This
  controller deliberately does not touch the hero controller.
- **No repair cursor**: there is no repair request in `SkirmishInputController`
  / `SkirmishWorld`; the hammer covers incomplete own sites and build placement
  only.
- **Live X11 cursor grab**: while other windowed harnesses hold/overlay the
  shared `:2` display (hero camera mouse capture), `x11grab`/XFixes only sees
  the other window's cursor. Rendered evidence therefore composites the real
  SVG icons onto clean in-engine frames; the DisplayServer call itself is
  exercised in every non-headless run (and guarded for headless).
- **Drop-off definitions**: `building.campfire` defines no `dropoff_kinds`, so
  it never shows the sack; cargo with a kind the hovered drop-off refuses
  resolves to `default` (the world would reject the whole batch).
- **Rally**: flag only appears over empty ground (`pick_entity == null`), so it
  never competes with entity hovers.

## Suggested next steps

- Add a repair order to the input/world layer, then extend the hammer rule to
  completed damaged own buildings.
- If hero mode later switches to a visible software cursor, surface the
  resolved cursor id through `HeroModeOverlay` (already exposed via
  `get_cursor_controller().get_active_cursor_id()`).
- Optional settings toggle to disable custom cursors (controller already has
  `set_enabled(false)` and `restore_default_cursor()`).
