# Starting Resources Multiplier — Implementation Report

Status: **implemented, targeted tests + world probe + X11 screenshots verified**.
Task: add a persisted/selectable starting-resources multiplier setting
(0 / 0.5x / 1x / 5x / 50x / 500x; Standard = 1x) and apply it to every
player's match starting resources.

## Choices and labels

| Multiplier | Choice index | Stable name | Label |
|---|---|---|---|
| 0.0 | 0 | `none` | `0x (None)` |
| 0.5 | 1 | `low` | `0.5x (Low)` |
| 1.0 (default) | 2 | `standard` | `1x (Standard)` |
| 5.0 | 3 | `high` | `5x (High)` |
| 50.0 | 4 | `extreme` | `50x (Extreme)` |
| 500.0 | 5 | `maximum` | `500x (Maximum)` |

## Files / API

- `scripts/infrastructure/game_settings.gd`
  - Key `&"starting_resources_multiplier"` (float), added to `KEYS`,
    `DEFAULT_VALUES` (1.0), `MATCH_OPTION_KEYS`, and `get_match_options()`.
  - Constants: `STARTING_RESOURCES_KEY`, `STARTING_RESOURCES_DEFAULT_MULTIPLIER`,
    `STARTING_RESOURCES_MULTIPLIERS`, `STARTING_RESOURCES_NAMES`,
    `STARTING_RESOURCES_LABELS`, `STARTING_RESOURCES_EPSILON`.
  - Helpers: `normalize_starting_resources_multiplier(value)` (exact allowed
    numerics + text forms `"5"`, `"5x"`, `"50×"`, `"standard"`, unknown -> 1.0),
    `is_valid_starting_resources_multiplier(value)` (numeric int/float only;
    strings/NaN/negative/unknown rejected for fail-closed wire parsing),
    `get_starting_resources_multiplier()`,
    `get_starting_resources_choice_index(value = null)`,
    `get_starting_resources_multiplier_at_index(index)`,
    `get_starting_resources_name(value = null)`,
    `get_starting_resources_label(value = null)`, `is_starting_resources_key(key)`.
  - `is_toggle_key` excludes the key; `_sanitize` normalizes it so old configs
    missing the key, corrupt values and NaN all load as 1.0. Save/load/reset
    work through the existing `KEYS` loop.
- `scripts/infrastructure/match_setup_state.gd`
  - `OPTION_DEFAULTS["starting_resources_multiplier"] = 1.0`, added to
    `OPTION_KEYS`; `sanitize_options()` accepts numeric allowed ints/floats
    (returning normalized float) and falls back to 1.0 for missing, wrong-type,
    non-finite, negative or unknown values; snapshot/consume/resolve/plan carry
    it and freeze it at Start.
- `scripts/application/services/skirmish_world.gd`
  - `_match_options` default `"starting_resources_multiplier": 1.0`;
    `configure()` resets to 1.0 before applying options;
    `set_match_options()` validates/preserves the multiplier (both String and
    StringName option keys);
    `get_starting_resources_multiplier()` public getter;
    `scale_starting_resource_amount(base_amount, multiplier)` pure static
    helper; `MAX_STARTING_RESOURCE_AMOUNT = 2_000_000_000`.
  - `start_match()` scales each stack:
    `roundi((STARTING_<RES> + nation_bonus) * multiplier)` clamped to
    `0..MAX_STARTING_RESOURCE_AMOUNT`. **Decision:** the multiplier scales the
    full grant (base + nation bonus) so 0x always yields exactly zero resources
    even with nations active, and 1x reproduces the legacy totals/balance
    exactly. Starting units/buildings/population are untouched.
- `scripts/networking/dedicated/room_roster_support.gd`
  - `OPTION_DEFAULTS` default 1.0, `OPTION_SETTING_KEYS` /
    `SETTING_NUMBER_OPTIONS` plumbing, `public_match_options()` normalizes the
    stored/legacy value (invalid -> 1.0), `sanitize_option_patch()` accepts only
    numeric allowed values and rejects the rest atomically, `build_summary()`
    includes the multiplier.
- `scripts/networking/dedicated/skirmish_bridge_sanitizer.gd`
  - `sanitize_settings()` allows and validates the key (rejects non-numeric,
    non-finite, out-of-set values); `sanitize_room_summary()` emits a bounded
    normalized multiplier (invalid/missing -> 1.0).
- `scripts/networking/skirmish/skirmish_client_context.gd`
  - `is_valid_match_options()` validates the multiplier as a numeric allowed
    value; legacy payloads without the key remain valid.
- `scripts/networking/skirmish/skirmish_room_simulation.gd`: no edit needed —
  it already duplicates and forwards `match_options` into `SkirmishWorld.configure`.
- `scripts/presentation/menus/game_setup.gd`
  - New MATCH RULES row `Row_starting_resources_multiplier` with title
    "Starting Resources", inline helper ("Scales starting wood, stone, gold and
    food (with nation bonuses). 1x = default.") and 6 chips
    (`StartingResources_none/low/standard/high/extreme/maximum`) with the labels
    above; shared chip builder/refresher keeps the file under the 1000-line
    budget. Summary text shows `Starting Resources: <label>`.
  - Public API: `get_starting_resources_button(multiplier)`,
    `get_starting_resources_buttons()`, `get_starting_resources_multipliers()`,
    `get_starting_resources_multiplier()`, `press_starting_resources(multiplier)`
    (persists via `GameSettings.save_settings`, refreshes, emits
    `option_changed(&"starting_resources_multiplier", stored_float)`).
- `scripts/presentation/menus/match_setup_bar.gd`
  - Nation select summary appends `Starting Resources: <label>`; summary label
    now wraps at a 540 px minimum width so the header no longer overflows
    horizontally at 1600×900 / 1280×720.
- `scripts/presentation/menus/lobby_roster_model.gd`, `lobby_widgets.gd`,
  `skirmish_lobby.gd`
  - Extended settings key `starting_resources_multiplier`; `starting_resources_options()`;
    rules view exposes multiplier/label/options/supported flag; new action
    `&"starting_resources"` (`build_settings_request`) sanitizes numeric values
    and falls back to unsupported/local-rule handling when the server does not
    advertise it; host-only 6-chip "Start Res." row (0x..500x short labels with
    full tooltips) wired to `SkirmishLobby._on_starting_resources_pressed`,
    local-rule fallback, and `get_starting_resources_button(multiplier)`.
- `scripts/presentation/ui/settings_overlay.gd`: **intentionally unchanged**.
  Starting Resources is a setup-only match rule in `MATCH_OPTION_KEYS` (like
  Starting Age): the in-match pause Settings overlay never exposes or resets
  setup-only rules, and its "reset defaults" path already skips every
  `MATCH_OPTION_KEYS` entry. The persisted selector lives on Game Setup and the
  network lobby.
- Tests/report: new `tests/unit/test_starting_resources.gd`; updated
  `tests/unit/test_security_fuzz.gd` for the new optional key/summary; this report.

## Rounding / scaling math

`roundi(round-half-away-from-zero)` on `float(base + bonus) * allowed_multiplier`,
clamped to `0..2_000_000_000`. Examples: 200/100/50/100 at 0x -> 0/0/0/0;
0.5x -> 100/50/25/50; 1x -> 200/100/50/100 (Aurelith gold +50 -> 100, identical
to legacy); 5x -> 1000/500/250/500; 50x -> 10000/5000/2500/5000;
500x -> 100000/50000/25000/50000. 25 * 0.5 -> 13; 101 * 0.5 -> 51.
Unknown multiplier normalizes to 1x; safe clamp verified against 2e9 * 500.

## Validation (exact commands / results)

- `SUITES="res://tests/unit/test_starting_resources.gd" godot --headless --path . --script res://tests/run_suites.gd`
  -> `SUITES: 6 tests, 0 failed` (constants/defaults, normalization matrix,
  persistence/legacy configs, MatchSetupState sanitize/snapshot/plan, network
  room/bridge/client/lobby plumbing, scaling/rounding/clamp).
- `SUITES="res://tests/unit/test_starting_resources.gd,res://tests/unit/test_security_fuzz.gd,res://tests/unit/test_network_protocol.gd" ... run_suites.gd`
  -> `SUITES: 17 tests, 0 failed` (6 + 8 security fuzz + 3 network protocol).
- World integration probe `/tmp/opencode/starting_resources/probe_world.gd`
  (headless): `PROBE_RESULT: PASS (0 failures)` — 0x/0.5x/1x/5x/50x/500x for both
  players, nation bonus included (Aurelith 1x = 200/100/100/100, 0x = 0/0/0/0,
  0.5x = 100/50/50/50), units/buildings/pop unchanged (pop 3/15, 3 units,
  1 building at every multiplier), invalid values (3.5, -1, "banana", NaN) ->
  1x, room setting 5x via `RoomRosterSupport.apply_settings` ->
  `public_match_options` -> world gives 1000/500/250/500, late
  `set_match_options` 50x -> 10000/5000/2500/5000.
- UI signal probe `/tmp/opencode/starting_resources/probe_ui_signals.gd`:
  clicking real chip signals updates GameSettings/MatchSetupState for all six
  chips + Starting Age + toggles + map size + AI profile + seed roll/random/
  submit + map type/back (all OK after handler compaction).
- `godot --headless --path . --script res://tools/run_content_validation.gd`
  -> `RESULT: PASSED (0 error(s), 0 warning(s))`.
- `SUITES="res://tests/unit/test_code_hygiene.gd" ... run_suites.gd`
  - Owned-file checks: `test_public_functions_are_fully_typed` PASS,
    `test_scripts_have_no_debug_or_unfinished_markers` PASS,
    `test_scripts_are_discoverable_and_non_empty` PASS, and owned scripts are
    within the 1000-line budget (`game_setup.gd` 996, `lobby_roster_model.gd`
    997, `skirmish_lobby.gd` 999 lines as counted by the hygiene test).
  - Earlier run reported `SUITES: 4 tests, 0 failed` (4/4 PASS). A final rerun
    during concurrent work reported `test_script_size_budget` FAIL with 3
    **non-owned** files actively being edited by other agents
    (`network_hud_presenter.gd` 1050, `network_hud_world_rules.gd` 1001,
    `match_selection_presenter.gd` 1033); no owned file appears in any failure.
- `git diff --check` on all owned files -> clean (exit 0).
- `--check-only` on owned scripts: no errors from our code; standalone
  check-only reports false-positive `LoadingScreen` (autoload not registered in
  `--script` mode) for UI scripts, and concurrent WIP files outside this
  ownership produced transient parse warnings during parallel validation.

## Screenshots (X11, `DISPLAY=:99 XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority`, inspected)

Directory `/tmp/opencode/starting_resources/`:

| File | What it shows / assessment |
|---|---|
| `game_setup_1600x900.png` | MATCH RULES: "Starting Resources" row with inline helper and all six chips (`0x (None)`, `0.5x (Low)`, `1x (Standard)` selected, `5x (High)`, `50x (Extreme)`, `500x (Maximum)`); summary line shows `Starting Resources: 1x (Standard)`; Back button fully inside 900 px (bottom 880). Layout clean. |
| `game_setup_1280x720.png` | Same scene scaled at 1280×720; all chips, helper and footer visible, no overflow. |
| `game_setup_50x_1600x900.png` | After real 50x selection: 50x chip highlighted, summary `50x (Extreme)`. |
| `game_setup_500x_1280x720.png` | 500x chip highlighted, summary `500x (Maximum)`, footer visible at 720p. |
| `nation_select_1600x900.png`, `nation_select_1280x720.png` | Header summary wraps to two lines with `Starting Resources: 5x (High)`; right panel and Start button stay inside screen (no horizontal overflow). |
| `lobby_1600x900.png` | Lobby MATCH SETTINGS: "Start Res." row with 6 chips `0x 0.5x 1x 5x 50x 500x`, 5x highlighted, chat card still fits. |
| `settings_overlay_1600x900.png`, `settings_overlay_1280x720.png` | Settings overlay unchanged (no setup-only row, theme/layout intact). |

## Risks / notes

- In-match starting resources cannot be changed retroactively; the setting is
  frozen into `MatchSetupState` at Start (same as Starting Age and other
  match-rule options).
- A dedicated server that does not advertise `starting_resources_multiplier`
  makes the lobby keep the host choice as a local preference ("kept on this
  host"), matching existing extended-rule behavior; this repo's
  `RoomRosterSupport`/bridge/server flow does advertise and accept it.
- `lobby_roster_model.gd` and `skirmish_lobby.gd` are at 997–999 lines
  (hygiene budget 1000); future additions there should extract helpers.
- Concurrent WIP edits outside this ownership caused transient parse errors in
  unrelated files during validation; all final targeted runs above were green.
