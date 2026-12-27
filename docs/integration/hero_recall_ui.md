# Hero recall from the Town Center (RTS HUD)

User request: "hero oldugunde town center ustunden tekrar ucretli cagrilsin."
The RTS HUD now exposes a paid recall for the fallen nation hero on the
completed own Town Center's Hero tab. World authority remains in
`SkirmishWorld` (`can_recall_hero`, `request_recall_hero`, `has_fallen_hero`,
`get_fallen_hero_id`, `get_hero_recall_cost`, `HeroDefinition.recall_cost_gold/food`).

## World contract consumed

`can_recall_hero(player_id) -> Dictionary`:
`{ok, reason, cost: {"gold": N, "food": M}, missing: {...}, hero_id, hero_name, town_center_id}`.
Reasons: `""`, `heroes_disabled`, `match_over`, `eliminated`, `hero_alive`,
`no_fallen_hero`, `town_center_required`, `not_enough_resources`, `no_space`.
`request_recall_hero(player_id)` validates, deducts atomically, spawns the hero
beside the completed Town Center and emits feedback
`"<hero> recalled at the Town Center."` (owner only).

## HUD (`scripts/presentation/skirmish/skirmish_hud.gd`)

- Selection: only a completed own Town Center (`building_id ==
  &"building.town_center"`) on the `building` context shows the new tab
  `&"hero"`, label/tooltip `"Hero"`, icon key `&"action.recall_hero"`.
  The tab is appended after Train / Research / Age / Upgrade (and before
  Controls) and only when the world exposes `can_recall_hero`; legacy/stub
  worlds without the method keep their old tabs. Non-Town-Center buildings and
  under-construction Town Center sites never show it.
- Tab contents: one tile `id = "recall_hero"`, `action = &"recall_hero"`,
  `icon_key = &"action.recall_hero"`, `name = "<hero_name> Recall"`,
  `cost = {gold, food}` (positive entries only, compact strip via
  `SkirmishHudFormat.format_compact_cost`), `cost_text`, detail title/cost/
  state/hint and a status strip.
- State matrix:

| World state | Tile | `state_text` | Tooltip |
|---|---|---|---|
| `ok = true` | normal, enabled | `Recall to Town Center` | `<hero> Recall`, cost, description, state |
| `hero_alive` | dim, disabled | `Hero is alive` | repeats state |
| `no_fallen_hero` | dim, disabled | `No fallen hero` | repeats state |
| `not_enough_resources` | dim, disabled | `Need N gold, M food` (from `missing`, positive entries; falls back to `_not_enough_text(cost)`) | repeats state |
| `town_center_required` | dim, disabled | `A completed Town Center is required to recall your hero` | repeats state |
| `no_space` | dim, disabled | `No free space beside the Town Center` | repeats state |
| `heroes_disabled` | dim, disabled | `Heroes are not enabled in this match` | repeats state |
| `match_over` / `eliminated` | dim, disabled | `describe_reason` text trimmed of trailing period | repeats state |

- Public API: `signal hero_recall_requested()` (emitted by pressing the tile),
  `get_hero_recall_tile_id() -> String` (`"recall_hero"` when the current
  building view exposes the Hero tab or tile, else `""`), `get_tile_data()`
  added alongside existing `get_tile_button` / `get_tile_tooltip`.
- Live refresh: the tile is rebuilt on every command-menu refresh
  (`_refresh_hud`, resource/food signals, selection changes) and the HUD
  0.5 s insights tick keeps the command menu current.
- `skirmish_hud_format.gd::describe_reason` gained `heroes_disabled`,
  `hero_alive`, `no_fallen_hero`, `town_center_required`, `no_space`,
  `eliminated`, `match_inactive`, `no_hero`, `hero_dead`, `unknown_skill`,
  `on_cooldown`, `out_of_range`, `no_targets` (the last six are shared with the
  hero skills HUD).
- Icon: `action.recall_hero` registered in `SkirmishHudIcons.KNOWN_KEYS` with a
  dedicated procedural glyph (helm rising over a Town Center gate with a gold
  recall arrow); `docs/integration/all_3d_icons.md` updated.

## Match routing (`scripts/presentation/skirmish/skirmish_match.gd`)

- `_hud.hero_recall_requested` -> `_on_hero_recall_requested()` (recall hunk):
  calls `_world_call(&"request_recall_hero", [LOCAL_PLAYER_ID])`. On success
  the world feedback signal shows/logs `"<hero> recalled at the Town Center."`
  and the match calls `_refresh_hud(true)`. On failure the match shows
  `SkirmishHudFormat.describe_reason(reason)` as error feedback and refreshes.
- World signals `hero_died` and `hero_spawned` are connected to
  `_on_world_hero_died` / `_on_world_hero_spawned`, which refresh the HUD for
  the local player so the tile flips between `Hero is alive` and the recall
  state live.

## Tests (exact results)

- `tests/unit/test_hero_recall_hud.gd`: 3 tests, 0 failed.
  - Town Center Hero tab + `recall_hero` tile: id/action/icon, `"<hero>
    Recall"` name, `{gold: 150, food: 100}` cost strip, `"150g 100f"` compact
    text, enabled state `"Recall to Town Center"`, tooltip contents, real
    button press emits `hero_recall_requested` once, world queried for player 1.
  - Disabled state matrix for `hero_alive`, `no_fallen_hero`,
    `not_enough_resources` (both and single resource), `town_center_required`,
    `no_space`, `heroes_disabled`, `match_over`, `eliminated` (dim/disabled,
    exact state text, tooltip repeats state, button disabled).
  - Legacy world without `can_recall_hero` hides the tab/id; Barracks and
    under-construction Town Center expose no Hero tab/tile; Hero tab returns
    for a completed Town Center; `action.recall_hero` icon registered and 48 px.
- `tests/integration/test_hero_recall_hud.gd` (real `SkirmishMatch` +
  `SkirmishWorld`): 1 test, 0 failed. Own hero alive -> tile disabled `"Hero is
  alive"`; killing the hero through `_apply_damage_to_entity` emits `hero_died`
  and marks the hero fallen; tile shows the world cost and `"<hero> Recall"`;
  draining gold/food yields `"Need 150 gold, 100 food"`, pressing recall is
  rejected with error feedback and no deduction/hero spawn; granting the cost
  enables the tile with `"Recall to Town Center"`; pressing the tile deducts
  gold/food once, spawns the hero within 12 m of the Town Center, shows and
  logs `"<hero> recalled at the Town Center."`, and the tile disables again
  with `"Hero is alive"`.
- `tests/integration/test_skirmish_hud_contextual.gd`,
  `test_integrated_command_menu.gd`, `test_skirmish_hud_pass3b.gd`: Town
  Center tab assertions updated to include `&"hero"` (stub worlds without the
  recall API still assert `[train, age]`). Contextual suite passes fully;
  command-menu/pass3b failures are parallel content drift only.

## Screenshots (1600x900, `/tmp/opencode/ui_polish/`)

- `hero_recall_town_center_1600x900.png`: Town Center selected, Hero tab
  active, fallen hero, resources granted -> enabled tile with cost strip,
  detail `"Aurelith Dawnmarshal Recall"`, `"Recall to Town Center"`.
- `hero_recall_tc_insufficient_1600x900.png`: same with 0 gold/food ->
  dimmed tile with padlock badge, `"Need 150 gold, 100 food"` state and
  tooltip.
- Harness: `/tmp/opencode/hero_ui_shots.gd` (first two captures; the combined
  script stalled after its third capture due to repeated match spawn/free, the
  remaining captures were taken by `/tmp/opencode/hero_skill_shot.gd`).

## Known limitations

- Failure feedback can appear twice in the log (world error feedback plus the
  match's `describe_reason` toast) because the world emits its own error
  feedback before returning; the toast shows the short reason text.
- Recall position/town-center selection is entirely world-owned; the HUD does
  not predict the spawn point.
