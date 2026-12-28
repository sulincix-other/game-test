# Guided First-Match Tutorial

Status: implemented 2026-12-28 (presentation-only onboarding addition).

## Why this addition

Wars of Zurna already had two complementary onboarding layers:

- the **Help Codex** (F1) — a searchable reference for every rule, cost and unit;
- the **first-match tips** pill — four one-line hints shown once at the bottom of the first skirmish.

What was missing was a *guided, state-aware first match*: new RTS players are asked to gather,
build, age up, upgrade, train, use a hero skill, capture a site and win — all at once, with no
ordered path through those verbs. Hybrid RTS onboarding best practice (strategy-game campaign
openings and modern RTS tutorials) is to give **one concrete, achievable objective at a time**,
react to what the player actually did, and never block, punish or reward the player through the
tutorial layer.

The Guided Tutorial therefore:

- adds zero units, buildings, costs, stats, balance numbers or rewards; it only observes the
  authoritative world state through read-only getters;
- is **local Skirmish only** and lives outside the shared `SkirmishHud` scene, so networked
  matches and the local/network HUD parity contract are untouched;
- adapts its step list to the match's `heroes_enabled` and `territory_enabled` options;
- complements, rather than replaces, the existing Help Codex row and first-match tips (kept
  separate, with its own state file).

No new InputMap action was added (the project stays at 40 actions); every control is a
mouse-clickable button with `focus_mode = NONE` so gameplay focus and hotkeys are never stolen.

## Files

| File | Role |
|---|---|
| `scripts/domain/onboarding/guided_tutorial_model.gd` | Pure, deterministic `GuidedTutorialModel`: filtered step catalog, snapshot predicates/progress, cascade/skip/resume/restart rules. No scene-tree, world, filesystem or RNG access. |
| `scripts/presentation/ui/guided_tutorial_state.gd` | `GuidedTutorialState`: tiny persisted flags (`completed`, `skipped`) in `user://guided_tutorial.cfg`, independent of `OnboardingHints` and `GameSettings`; headless skip + test overrides. |
| `scripts/presentation/skirmish/guided_tutorial_panel.gd` | `GuidedTutorialPanel` (`CanvasLayer`, layer 12): expanded card, collapsed chip, launcher chip, completed card; Wars of Zurna slate/brass styling and fonts. Emits intent signals only. |
| `scripts/presentation/skirmish/skirmish_match.gd` | Adapter: builds plain snapshots from existing world getters/signals, throttles refreshes, owns mode transitions/persistence/timers/visibility, exposes public API. |
| `scripts/presentation/ui/help_content_sections.gd` | Start Here → Onboarding card gains one "Guided tutorial" row (Hide / Skip / Tutorial chip / auto-close / local-only / no rule changes). |
| `tests/unit/test_guided_tutorial_model.gd` | 6 pure tests: option filtering, copy hygiene + Help row, every predicate/progress value, out-of-order cascade and hostile snapshots, skip/resume/restart/complete_all, state persistence/environment. |
| `tests/integration/test_guided_tutorial_match.gd` | 5 real `SkirmishMatch` tests: layout/auto-show, full real-world progression to victory, collapse/skip/reopen + zero gameplay mutation, pause/Help/Inspect/HUD toggle/early result, persisted/headless startup + shared HUD/network isolation. |

## Step catalog and option adaptation

`GuidedTutorialModel` filters `STEP_CATALOG` by boolean options (`requires` / `forbids`). Unknown
or non-bool option values fall back to `true`.

| # | Step id | Title | Included when | Predicate (snapshot) | Progress shown |
|---|---|---|---|---|---|
| 1 | `select_worker` | Select a Worker | always | `selected_worker_count >= 1` | `0 / 1 selected` |
| 2 | `gather_wood` | Gather 20 Wood | always | `max(wood_gathered, wood_carried) >= 20` | `12 / 20 wood` |
| 3 | `build_house` | Build a House | always | `completed_buildings` contains `building.house` | hidden |
| 4 | `build_barracks` | Build a Barracks | always | `completed_buildings` contains `building.barracks` | hidden |
| 5 | `advance_feudal` | Advance to Feudal Age | always | age rank of `current_age_id` >= Feudal (2) | `100 / 250 food` |
| 6 | `upgrade_barracks` | Upgrade to Veteran Barracks | always | `barracks_tier >= 2` (Veteran or Elite) | hidden |
| 7 | `train_military` | Train a Military Unit | always | `military_trained >= 1` (any trained non-worker, non-hero) | hidden |
| 8 | `hero_skill` | Use a Hero Skill | `heroes_enabled` | `hero_skill_used` or `hero_mounted` | hidden |
| 9 | `capture_site` | Capture a Territory Site | `territory_enabled` | `sites_owned >= 1` (local team) | `45% captured` |
| 10a | `win_match` | Win the Match | `territory_enabled` | `match_won` | hidden |
| 10b | `destroy_town_center` | Destroy the Enemy Town Center | `!territory_enabled` | `match_won` | hidden |

Resulting lengths: heroes + territory = 10 (the current default local Skirmish because
`SkirmishMatch` forces `heroes_enabled` and merges the non-persisted territory defaults);
heroes off = 9; territory off = 9 (ends on `destroy_town_center`); both off = 8.

Notes:

- The order deliberately mirrors the real opening: starting resources (200 wood, 100 stone,
  50 gold, 100 food) cover House 25 wood, Barracks 80 wood and Veteran upgrade 70 wood + 25 stone;
  Feudal Age costs 250 food, so the early wood loop teaches gathering without creating a resource
  wall. Nothing in the economy or AI changes.
- `current_age_id` of Castle/Imperial (or a future starting-age option) satisfies step 5 as soon
  as it becomes current; steps already satisfied cascade automatically, so doing things
  out of order never dead-ends. A snapshot that only says `match_won` cannot skip unfinished steps.
- Completed steps are latched; malformed, negative or non-finite snapshot values clamp to zero and
  never move progress backwards.
- Combat/victory does not require the tutorial to be finished: winning early simply leaves the
  tutorial unfinished and the panel hidden under the result overlay (never persisted as complete).

### Snapshot contract

`SkirmishMatch._tutorial_snapshot()` supplies plain data from existing read-only APIs:

| Key | Source |
|---|---|
| `selected_worker_count` | `_selection.get_selected()` local alive Workers |
| `wood_gathered` | `get_match_resources_gathered(1).wood` (excludes starting grants/refunds) |
| `wood_carried` | own alive Workers with `get_carried_kind() == &"wood"` |
| `completed_buildings` | own alive, constructed buildings' `building_id`s |
| `barracks_tier` | highest `tier_level` among completed `building.barracks*` buildings |
| `current_age_id` | `get_current_age(1)` (fallback `get_current_age_definition`) |
| `food` | authoritative resource snapshot used by the HUD |
| `military_trained` | local latch incremented in `_on_world_unit_trained` for non-worker non-hero units |
| `hero_skill_used` | local latch set in `_on_world_hero_skill_used` / `_on_world_hero_mount_changed` |
| `hero_mounted` | `is_hero_mounted(1)` |
| `sites_owned` | `get_capture_sites()` rows whose `owner_team == local team` |
| `site_capture_progress` | max `progress` among rows with `capturing_team == local team` (0..1) |
| `match_won` | `get_match_result()` winner player/team matches the local player/team |

Refresh cadence: throttled to `TUTORIAL_REFRESH_INTERVAL = 0.25 s` during the 10 Hz HUD tick and
forced immediately on `refresh_hud()`, selection changes, world build/train/age/upgrade/hero
events, match end, and panel intents.

## UX, layout and lifecycle

- **Placement**: top-right, right edge 18 px logical, top 64 px logical (below the top-right chat /
  menu bar), width 330 px logical. In the 1600×900 logical layout (`canvas_items` stretch) it
  clears the Territory panel, objective strip, minimap, resource column, command menu,
  onboarding hint pill and feedback toast. At a 1280×720 physical window the logical 1600×900
  layout scales by 0.8, so the card stays inside the window and clears the scaled result panel.
- **Layer 12**: above the shared HUD (10) so the completed card can celebrate above the result
  overlay briefly; below pause (30), settings (40) and Help (45), which always cover it.
- **Modes**:
  - `expanded`: card with kicker `GUIDED TUTORIAL · step / total`, title, instruction,
    progress caption/bar/value, hint, `Hide` and `Skip` buttons.
  - `collapsed`: compact `Tutorial n / N` chip; click/`expand_guided_tutorial()` restores the card.
  - `launcher`: after `Skip` — tracking pauses, `skipped` is persisted, only a small `Tutorial`
    chip remains; clicking it (or `open_guided_tutorial()`) resumes from the kept step and clears
    the persisted skip.
  - `completed`: `Tutorial complete!` card (`10 / 10 steps`, Skip hidden, `Hide` becomes `Close`)
    shown for `TUTORIAL_COMPLETE_HOLD_SECONDS = 4.0 s` then auto-dismissed; reopening after
    completion shows it again without a countdown.
  - `inactive`: no UI (completed and dismissed, or headless default).
- **Visibility rules**: hidden when the HUD is hidden, pause menu is open, Help Codex or Inspect
  overlay is open, or when the result overlay is up while the tutorial is unfinished. The card
  uses `MOUSE_FILTER_STOP` (so clicks never leak into the world) while the full-screen root uses
  `MOUSE_FILTER_IGNORE`; buttons never take keyboard focus.
- **Visuals**: Wars of Zurna slate/brass `panel_box` (green-brass border + fill when complete),
  `WarsOfZurnaTheme` fonts/button roles, thin brass progress bar. The card itself is not scaled by
  the game's text-size preference (fixed compact HUD typography, same as the Territory panel).
- **State file**: `user://guided_tutorial.cfg`, section `guided_tutorial`, keys `completed` and
  `skipped`. Starting a local match:
  - fresh profile → `expanded` (auto-show);
  - `skipped` → `launcher` chip only (no card until reopened);
  - `completed` → `inactive` (model marked complete; `open_guided_tutorial()` can still show the
    completed card);
  - headless runner/dedicated server → skipped unless `GuidedTutorialState.set_force_visible(true)`
    (used by tests and screenshots); tests add `set_save_path_override()`.
- **Network**: `NetworkSkirmishMatch` and the shared `skirmish_hud.tscn` do not reference the
  panel/model/state at all; the network match never instantiates the tutorial and HUD parity
  (`test_shared_hud_parity.gd`) is unchanged.

## Public API

`GuidedTutorialModel` (pure):
- `_init(options := {})`, `static get_step_ids(options := {})`, `static sanitize_options(options)`
- `get_options()`, `get_steps()`, `get_step_count()`, `get_total_steps()`
- `get_current_index()`, `get_current_step()`, `get_current_step_id()`, `get_completed_count()`,
  `get_completed_step_ids()`, `is_step_completed(id)`, `get_progress_fraction()`
- `apply_snapshot(snapshot) -> Dictionary` (`completed_now`, `advanced`, `step_changed`,
  `newly_finished`, `finished`, `skipped`, `completed`, `current_index`, `current_step_id`,
  `completed_count`, `total_steps`)
- `get_step_view(snapshot := {})`, `skip()`, `resume()`, `restart()`, `complete_all()`,
  `is_skipped()`, `is_completed()`, `is_finished()`

`GuidedTutorialState` (static): `has_completed()`, `is_skipped()`, `mark_completed()`,
`mark_skipped()`, `clear_skipped()`, `clear_progress()`, `should_auto_show()`,
`should_skip_for_environment()`, `set_force_visible()`, `set_save_path_override()`,
`get_save_path()`.

`SkirmishMatch`:
- `get_guided_tutorial_model()`, `get_guided_tutorial_panel()`, `get_guided_tutorial_mode()`
  (`expanded` / `collapsed` / `launcher` / `completed` / `inactive`)
- `is_guided_tutorial_active()`, `is_guided_tutorial_visible()`,
  `is_guided_tutorial_card_visible()`, `get_guided_tutorial_complete_timer()`
- `collapse_guided_tutorial()`, `expand_guided_tutorial()`, `skip_guided_tutorial()`,
  `open_guided_tutorial()`, `refresh_guided_tutorial()`, `get_guided_tutorial_snapshot()`

`GuidedTutorialPanel` view/intent API: `apply_view(view)`, `get_mode()`, `is_card_visible()`,
`is_chip_visible()`, `get_card()`, `get_chip()`, labels/progress/buttons getters, `get_card_rect()`,
`get_chip_rect()`; signals `hide_requested`, `skip_requested`, `chip_requested`.

## Test plan and observed results

Commands (engine `/home/a/test/Godot_v4.8-stable_linux.x86_64`):

```bash
# Import/class cache check
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import

# Tutorial unit + integration (targeted)
SUITES="res://tests/unit/test_guided_tutorial_model.gd" timeout 180 \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd
SUITES="res://tests/integration/test_guided_tutorial_match.gd" timeout 300 \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd

# Related existing suites (Help content, copy hygiene, HUD parity, help flow)
SUITES="res://tests/unit/test_help_overlay.gd,res://tests/unit/test_ui_copy_hygiene.gd,res://tests/integration/test_help_flow.gd,res://tests/integration/test_shared_hud_parity.gd" \
  timeout 420 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd

# Final checks (run last)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd
SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd
```

Observed results for this change:

- Import: PASS (0 errors).
- `test_guided_tutorial_model.gd`: 6 tests, 0 failed (final combined tutorial rerun:
  `SUITES: 11 tests, 0 failed`).
- `test_guided_tutorial_match.gd`: 5 tests, 0 failed. Covers the complete real-world flow through
  all 10 steps (real tree gathering, House, Barracks, Feudal Age, Veteran Barracks upgrade,
  Militia training, Warhorse mount, neutral site capture with live progress, enemy Town Center
  destruction -> completed card over the result overlay -> auto-dismiss -> reopen/Close), plus
  layout/overlap checks at 1600×900 and 1280×720, Hide/chip/Skip/reopen wiring, pause/Help/
  Inspect/HUD-toggle/early-result hiding, resource/unit/building/clock non-mutation, persisted
  skip/completion, headless skip, and shared HUD/network isolation.
- Related suites: `test_help_overlay.gd` 9/9 PASS, `test_ui_copy_hygiene.gd` 3/3 PASS,
  `test_shared_hud_parity.gd` 1/1 PASS. `test_help_flow.gd` first failed
  `test_main_menu_help_button_opens_and_closes_overlay` because a concurrent workstream's
  untracked `SettingsAccessibilityControls` class was not yet in the class cache
  (`Parse Error` in `settings_overlay.gd`, not a tutorial file); after `--import` the single
  rerun of `test_help_flow.gd` passed 4/4.
- Content validator and final `test_code_hygiene.gd`: see final report / results below.

Final check results (recorded after the last code edit):

- Content validator: `RESULT: PASSED (0 error(s), 0 warning(s))` (exit 0; no data changes were
  made by this workstream).
- `test_code_hygiene.gd`: 4 tests, 3 passed / 1 failed. All three new scripts and the new tests
  pass the debug-marker, typed-public-API, size-budget and discoverability checks; the single
  reported violation is outside this workstream's ownership:
  `res://scripts/infrastructure/accessibility_palette.gd:319 readable_on — parameter '0.06'
  missing type` (in-flight edit by the concurrent accessibility workstream, not modified here).

## Screenshots (visual QA, outside the repository)

Capture harness: `/tmp/opencode/guided_tutorial/capture_guided_tutorial.gd` (scratch script using
the real `skirmish_match.tscn`, AI/physics disabled, test settings/tutorial state paths).

```bash
DISPLAY=:2 SHOT_SIZE=1600x900 godot --path /home/a/test/game --script /tmp/opencode/guided_tutorial/capture_guided_tutorial.gd
DISPLAY=:2 SHOT_SIZE=1280x720 godot --path /home/a/test/game --script /tmp/opencode/guided_tutorial/capture_guided_tutorial.gd
```

Files in `/tmp/opencode/guided_tutorial/`:

- `01_initial_1600x900.png`, `01_initial_1280x720.png` — first local match, step 1
  "Select a Worker", board + territory widget + objective strip + top-right bar.
- `02_mid_progress_1600x900.png`, `02_mid_progress_1280x720.png` — after real gather/House/
  Barracks construction, Town Center selected, step 5 "Advance to Feudal Age" with
  "Food stockpile 100 / 250 food" and 40 % bar.
- `03_completed_1600x900.png`, `03_completed_1280x720.png` — victory result overlay with the
  "Tutorial complete!" card (`10 / 10 steps`, green-brass border, Close only) top-right.

Visual review: at both sizes the card is fully inside the window, never overlaps the Territory
panel, objective strip, minimap, resource column, command menu, feedback toast, top-right
bar, onboarding hint pill area, or the result panel (1280×720 physical is the logical 1600×900
layout scaled by 0.8; text remains readable, card right edge ~14 px from the physical edge).
The mid-progress bar and value align; the completed card reads clearly above the dimmed result
backdrop.

## Known limitations and future ideas

- Local Skirmish currently always enables heroes and territory, so real local matches use the
  10-step catalog; the 8/9-step variants are exercised in the pure model tests and will engage
  automatically if the world exposes toggles (the adapter reads `is_heroes_enabled()` /
  `is_territory_enabled()`).
- Progress is per-match only (completed/skipped persist; partial step progress does not).
- The panel is mouse-driven by design (no new InputMap action, no focus stealing); keyboard-only
  players can ignore it (headless/never forced) and use the Help Codex. Text scaling follows fixed
  compact HUD sizes like the Territory panel rather than `WarsOfZurnaTheme.scale_font_size`.
- Reopening after completion is available through `open_guided_tutorial()` / tests (and the
  completed card if reopened before it is dismissed); once auto-dismissed, no permanent launcher
  chip remains by design. A paused/settings "Replay tutorial" button would require touching the
  pause/settings menus and was left out to avoid conflicting with concurrent UI work.
- Screenshot harness is a scratch script under `/tmp/opencode/guided_tutorial/`, not committed
  tooling.
