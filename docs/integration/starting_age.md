# Starting Age (pre-match setup rule)

Status: settings → snapshot → planner → `AgeService` API → Game Setup UI →
Nation Select read-only summary are **implemented and tested**. The
`SkirmishWorld` consumer side is owned by the COMBAT-TACTICS pass and is
already present in the working tree (see "World integration contract" below);
`skirmish_world.gd` was **not** edited by this change.

## Setting (`GameSettings`, `scripts/infrastructure/game_settings.gd`)

| Item | Value |
|---|---|
| Key | `&"starting_age_id"` (persisted in `[settings]` of `user://settings.cfg`) |
| Stored type | `String` (e.g. `"age.outpost"`) |
| Default | `"age.outpost"` (Outpost Age) |
| Valid ids (`STARTING_AGE_IDS`, progression order) | `age.outpost` (1), `age.feudal` (2), `age.castle` (3), `age.imperial` (4) |
| Labels (`STARTING_AGE_LABELS`) | Outpost Age, Feudal Age, Castle Age, Imperial Age |

- `KEYS`, `DEFAULT_VALUES` and `MATCH_OPTION_KEYS` include `&"starting_age_id"`
  (15 persisted keys total; 4 setup-only match option keys).
- Sanitization (`_sanitize`): accepts `String`/`StringName` matching one of the
  4 ids and stores the normalized `String`; unknown ids, empty strings and
  wrong types (int/bool/null/array…) fall back to `"age.outpost"`.
- `reset_defaults()` restores `"age.outpost"`. `load_settings()` normalizes
  invalid file entries to the default.
- Helpers:
  - `get_starting_age_id() -> StringName` (always a valid id)
  - `normalize_starting_age_id(value: Variant) -> StringName`
  - `is_valid_starting_age_id(value: Variant) -> bool` (String/StringName only)
  - `get_starting_age_label(value: Variant = &"") -> String`
  - `is_starting_age_key(key: StringName) -> bool`
  - constants `STARTING_AGE_KEY`, `STARTING_AGE_DEFAULT_ID`, `STARTING_AGE_IDS`,
    `STARTING_AGE_LABELS`
- `is_toggle_key(&"starting_age_id")` is `false`: it is an id choice, not a
  boolean toggle. The Settings overlay builds its rows from `TOGGLE_KEYS` /
  `SLIDER_KEYS` and its reset path skips every key in `MATCH_OPTION_KEYS`, so
  the runtime overlay neither shows nor resets `starting_age_id` (verified by
  `test_settings_menu.gd`).

### `GameSettings.get_match_options(include_territory := false, include_combat := false)`

```gdscript
# default ->
{
	"auto_attack_enabled": true,
	"fog_of_war_enabled": true,
	"fog_start_explored": false,
	"starting_age_id": "age.outpost",   # validated String, never StringName
}
```

`include_territory` / `include_combat` append their non-persisted keys exactly
as before. Legacy callers reading the three booleans are unaffected; only the
exact-key-count assertions in tests were updated (3 → 4 setup keys, 14 → 15
persisted keys).

## Snapshot (`MatchSetupState`, `scripts/infrastructure/match_setup_state.gd`)

- `OPTION_DEFAULTS["starting_age_id"] = "age.outpost"`;
  `OPTION_KEYS` = `[&"auto_attack_enabled", &"fog_of_war_enabled",
  &"fog_start_explored", &"starting_age_id"]`.
- `sanitize_options(options)`: booleans behave as before; `starting_age_id`
  accepts a valid `String`/`StringName` and returns the normalized `String`
  (`&"age.feudal"` → `"age.feudal"`), anything else → `"age.outpost"`; extra
  keys are still dropped and the result has exactly 4 keys.
- `configure(..., p_options)` snapshots the passed options or (when empty)
  `GameSettings.get_match_options()`; `resolve_and_store()`, `consume()`,
  `get_match_options_snapshot()` and `resolve_match_plan()` all carry
  `options.starting_age_id`.
- Snapshot semantics are unchanged: the value is frozen at Start; later
  `GameSettings` edits only apply to the next `configure()` / Start. A
  standalone match (no pending setup) freezes the current `GameSettings`
  starting age on first `consume()`.

## UI

### Game Setup → MATCH RULES card (`scripts/presentation/menus/game_setup.gd`)

- New first row `Row_starting_age_id` inside `%OptionsColumn`, above the three
  toggle rows (`Row_fog_of_war_enabled`, `Row_fog_start_explored`,
  `Row_auto_attack_enabled` — unchanged names/behavior).
- Layout: title "Starting Age" + helper "Begin the match in this age." on the
  left, 4 segmented chips on the right (`StartingAgeRow`):
  `StartingAge_outpost` "Outpost Age", `StartingAge_feudal` "Feudal Age",
  `StartingAge_castle` "Castle Age", `StartingAge_imperial` "Imperial Age".
  Selected chip uses the same brass fill/dark text as the selected map-size
  chip; unselected chips use the dark chip style.
- Clicking stores `GameSettings.set_value(&"starting_age_id", String(id))` →
  `save_settings(GameSettings.get_save_path())` → `_refresh_options()` (which
  also calls `_refresh_starting_age_buttons()`) → `_refresh_summary()` → emits
  `option_changed(&"starting_age_id", id)` (value is the `StringName` age id).
- Public test/automation API:
  - `get_starting_age_buttons() -> Dictionary` (copy of id → Button)
  - `get_starting_age_button(age_id) -> Button` (null for unknown ids)
  - `get_starting_age_ids() -> Array[StringName]`
  - `press_starting_age(age_id) -> bool` (unknown → false, no write/emit)
  - `get_starting_age_id() -> StringName`
- `_summary_label` now reads:
  `Map: … · Map Type: … · Seed: …` /
  `Fog of War: … · Map starts explored: … · Auto-attack: … · Starting Age: <label>`.
- `game_setup.tscn` needed no structural change (row is built in code).
- Screenshots (rendered, inspected):
  `/tmp/opencode/starting_age/game_setup_1600x900.png`,
  `/tmp/opencode/starting_age/game_setup_1280x720.png`,
  `/tmp/opencode/starting_age/game_setup_castle_1600x900.png` (Castle chip
  selected + summary), `nation_select_1600x900.png`,
  `nation_select_1280x720.png`, `nation_select_castle_1600x900.png`,
  `settings_overlay_1600x900.png`, `settings_overlay_1280x720.png`.
  At 1600×900 and 1280×720 the Starting Age card stays inside the MATCH RULES
  card, all four chips fit on one line, the summary wraps to the second line
  without clipping, and the Settings overlay shows no starting-age row.

### Nation Select read-only summary (`scripts/presentation/menus/match_setup_bar.gd`)

- `_refresh_setup_summary()` appends
  `Starting Age: <label>` to the joined summary parts:
  `Map Type: <label>  ·  Fog of War: On  ·  Explored start: Off  ·  Auto-attack: On  ·  Starting Age: Outpost Age`.
- Read-only: the bar only reads `GameSettings.get_match_options()`; the
  static `%SetupSummaryLabel` default text in `scenes/menus/nation_select.tscn`
  was updated to the same format (runtime overwrites it in `refresh()`).
- Fits the header at 1600×900 and 1280×720 (tested in `test_nation_select.gd`).

## `AgeService` starting-age API (`scripts/application/services/age_service.gd`)

Pure simulation API; no scene/UI/resource dependencies.

```gdscript
func configure(age_definitions: Variant, starting_age_id: StringName = &"") -> void
func set_starting_age(age_id: StringName) -> bool
func get_starting_age() -> StringName      # resolved id, &"" when no ages
func get_starting_age_order() -> int       # order of the starting age, 0 when no ages
func configure_player(player_id: int) -> void   # new player starts at starting index
func reset_player(player_id: int) -> void       # resets to starting index (not always 0)
```

Behavior:

- Default is unchanged: with no starting-age selection every player starts at
  index 0 (`age.outpost`, order 1). `configure(ages)` keeps backward
  compatibility (existing 1-argument callers).
- `configure(ages, &"age.feudal")` validates the id against the installed
  definitions; unknown/empty falls back to the lowest-order age. Calling
  `configure(ages)` again without an id keeps a previously selected starting
  age **if it still exists** in the new definitions (re-validated against
  `_ages`, otherwise falls back to index 0). `configure(null)` / empty
  definitions clear the starting age to `&""`.
- `set_starting_age(age_id)` requires configured ages and a known id; unknown
  or empty ids return `false` and leave the current starting age unchanged.
  It does not retroactively change players already configured; new
  `configure_player()` calls and `reset_player()` use the new starting age.
- Unconfigured players queried through `get_current_age()` /
  `get_current_age_order()` / perks / population bonus report the starting
  age.
- `configure_player(player_id)` is still idempotent (existing progress kept);
  it creates the state at `current_index = _starting_index`, with
  `advancing_to_index = -1` (no advance in progress).
- From a non-first starting index everything derives from `current_index`:
  - e.g. starting at Feudal (index 1, order 2): current `age.feudal`, next
    `age.castle`, `can_start_advance` / `start_advance` gate against Castle's
    required buildings (barracks + blacksmith) and report `ok`; completing
    Castle → Imperial requires barracks + blacksmith + workshop; at Imperial
    `get_next_age_definition` is null and gating returns `max_age`.
  - population bonus and perks (`get_population_bonus`, `get_perk_effects`)
    reflect the starting age immediately (Feudal +5 pop / 1.05 gather, Castle
    +10 / 1.10 unit & building health, Imperial +20 / full perks).
  - signals (`age_advance_started`, `age_advanced`) report transitions from
    the starting age (e.g. `age.feudal > age.castle`); no signals are emitted
    at start or by `reset_player`.
  - advancing a player past their starting age and later calling
    `reset_player` returns them to the starting age.

## World integration contract (for COMBAT-TACTICS, `skirmish_world.gd`)

`skirmish_world.gd` is COMBAT-TACTICS's file and was not modified here. The
contract is:

1. `world.set_match_options(options)` / `configure(..., options)`:
   - read `starting_age_id` (String or StringName) from `options`;
   - validate against `SkirmishContentRegistry.get_age_definition(id)`; unknown
     or missing falls back to `"age.outpost"` (first registered age);
   - store the validated `String` in the world's `_match_options["starting_age_id"]`
     so `world.get_match_options()` returns it alongside the legacy keys
     (+ `heroes_enabled`);
   - call `_age_service.set_starting_age(resolved_id)` **before** the
     `configure_player(player_id)` loop in `start_match` / roster setup (and
     re-apply before that loop on restart, since `configure(ages)` clears
     per-player state).
2. `world.configure` already creates `_age_service` with
   `_age_service.configure(SkirmishContentRegistry.get_age_definitions())` in
   `_ready()`, so `set_starting_age()` after that point succeeds.
3. Do not call `set_starting_age()` after players are configured without
   resetting them (`reset_player`) — `configure_player` is idempotent and keeps
   existing progress.

Status in the working tree at hand-off: `skirmish_world.gd` already consumes
this API (`set_match_options` validates/stores `starting_age_id` and calls
`_apply_starting_age` → `_age_service.set_starting_age`; `start_match`
re-applies before the `configure_player` loop; default is
`_match_options["starting_age_id"] = "age.outpost"`). Its world tests
(`test_skirmish_combat_tactics.gd`, `test_territory_world.gd`,
`test_fog_of_war_world.gd`) were updated for the 4th world option key.

## Tests

Commands (headless, Godot 4.8 stable; `run_suite.gd` is a scratch selective
runner in `/tmp/opencode`; the repo-wide entry point is `tests/run_tests.gd`):

| Suite | Result | Notes |
|---|---|---|
| `tests/unit/test_game_settings.gd` | 8/8 pass | defaults/snapshot 15 keys, starting-age sanitize/save/load/reset/invalid, labels, `get_match_options` 4 keys + optional territory/combat groups, `MATCH_OPTION_KEYS` |
| `tests/unit/test_match_setup_state.gd` | 15/15 pass | snapshot/configure/consume/resolve/sanitize carry `starting_age_id`; frozen against later edits; StringName accepted; extra keys dropped |
| `tests/unit/test_starting_age_setting.gd` (new) | 4/4 pass | end-to-end pure flow GameSettings → MatchSetupState → `resolve_match_plan` → `AgeService`; invalid normalization at every layer |
| `tests/unit/test_ages.gd` | 7 pass / 5 fail (pre-existing) | 3 new starting-age tests pass (`test_age_service_starting_age_selection_defaults_and_reset`, `test_age_service_advance_from_starting_age_gates_next_age_and_max`, `test_age_service_configure_starting_age_param_and_revalidation`). The 5 failures are pre-existing drift from uncommitted `data/ages/*.tres` edits (costs changed to food, research times 45/48/65 vs stale 42/38/50 in the old assertions); no data file was edited here |
| `tests/unit/test_settings_menu.gd` | 8/8 pass | overlay hides and never resets `starting_age_id` (covered by the generic `MATCH_OPTION_KEYS` loops) |
| `tests/integration/test_game_setup_page.gd` | 8/8 pass | Starting Age row/4 chips/helper, real click + API persist/emit/highlight/summary/frozen snapshot, reopened page restore, layout clean at 1600×900 and 1280×720 |
| `tests/integration/test_nation_select.gd` | 10/10 pass | summary text with Starting Age, read-only + refresh, Start snapshot carries chosen age, header layout at both sizes |
| `tests/integration/test_map_select.gd` | 12/12 pass | menu navigation regression |
| `tests/unit/test_main_menu.gd` / `test_pause_menu.gd` / `test_room_roster_settings.gd` / `test_menu_and_duel_hud_visuals.gd` / `test_qa_menu_clicks.gd` | 12 / 5 / 11 / 3 / 3 pass | menu/settings regression |
| `tests/integration/test_fog_of_war_world.gd` | 8/8 pass | updated `DEFAULT_OPTIONS` for the 4th world option key |
| `tests/integration/test_territory_world.gd` | 10/10 pass | updated GameSettings/world option dicts (4 setup keys, 15 persisted keys) |
| `tests/integration/test_skirmish_combat_tactics.gd` | 7/7 pass | updated GameSettings/world option dicts |
| `tests/integration/test_fog_visibility_presentation.gd` / `test_multiplayer_world.gd` / `test_nation_hero_world.gd` | 5 / 7 / 8 pass | world regression; partial option dicts gain the Outpost default through sanitization |

Validation checks that do **not** pass in the current working tree for reasons
outside this change:

- `tools/run_content_validation.gd`: 1 unrelated error
  `[ability_effect_missing] res://data/abilities/call_retinue.tres` (an
  untracked ability added by another pass).
- `tests/integration/test_skirmish_match.gd`, `test_integrated_command_menu.gd`,
  `test_rally_and_delivery_match.gd`, `test_wall_line_match.gd`,
  `test_hero_ranged_attack.gd` currently fail on concurrent uncommitted work
  (HUD `%WoodIcon` rework, population 3/15 vs 3/10, Town Center Hero tab,
  food-based age costs and starting resources, hero respawn). None of the
  failure messages reference starting age, `GameSettings` or
  `MatchSetupState`.

## Limitations / not wired

- Dedicated server rooms, multiplayer room/skirmish-room settings and any
  network transport path do not carry `starting_age_id` yet (only the local
  skirmish flow through `MatchSetupState` → `skirmish_match.gd` →
  `SkirmishWorld` does, once COMBAT-TACTICS's world integration is included).
- The runtime pause Settings overlay intentionally never edits setup-only match
  rules, including Starting Age.
- `data/ages/*.tres` balance values are outside this change; the stale
  expectations in `test_ages.gd` noted above should be refreshed by whoever
  owns the data progression pass.
