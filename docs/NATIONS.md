# Fictional Nations

Wars of Zurna ships four fictional nations. Each has data-driven economic, military and construction traits plus one unique building and two unique units. Nation outcomes are decided at match setup only; the simulation itself stays server-authoritative.

The authoritative contract is `docs/NATIONS_CONTRACT.md`. Lead-facing follow-ups (HUD pass 3c, `skirmish_match.gd` wiring) are tracked in `docs/integration/nations.md`.

## Nations and traits

| Id | Nation | Motto | Strengths | Weaknesses |
|---|---|---|---|---|
| `nation.aurelith` | Aurelith Compact | "Gold, lore and the long dawn." | +15% gold income, +15% research speed, starts with +50 gold | −10% wood gathering, −10% building health |
| `nation.ironvale` | Ironvale Clans | "Stone remembers every oath." | +20% building health, +10% melee damage, +15% stone gathering, starts with +50 stone | −10% gold income, −5% unit speed |
| `nation.thornwood` | Thornwood Wardens | "The forest looses, the arrow answers." | +20% wood gathering, +12% ranged damage, starts with +60 wood | −10% building health, −10% gold income |
| `nation.dunescar` | Dunescar Nomads | "Where the sand moves, we ride." | +15% cavalry speed, +15% food income, starts with +50 food | −15% building health, −10% research speed |

Definition data lives in `data/nations/*.tres` (`NationDefinition`: colors, description, strengths/weaknesses arrays, unique items, unlock ages, starting resources and 13 multipliers in the 0.5–1.5 range). `NationRegistry` (`scripts/domain/nations/nation_registry.gd`) owns lookup, random resolution, item-owner lookup and `validate_registry()`.

## Unique content

Each nation unlocks its unique building and first unique unit in the Feudal Age and its second unique unit in the Castle Age, via `unique_unlock_ages` in the nation definition. Nation-unique items are **never** listed in age `.tres` unlock lists; the content validator enforces "covered exactly once" (age list or one nation).

| Nation | Unique building | Trains (Feudal / Castle) | Signature |
|---|---|---|---|
| Aurelith | Dawnspire Sanctum (`building.dawnspire_sanctum`) | Dawnblade / Luminarch | heals 2.0 HP/s |
| Ironvale | Forgehold (`building.forgehold`) | Ironbreaker / Runebreaker | heavy melee |
| Thornwood | Wardengrove Lodge (`building.wardengrove_lodge`) | Thornstalker / Stagrider | food drop-off |
| Dunescar | Caravanserai (`building.caravanserai`) | Dune Lancer / Sandcaller | +0.4 gold/s |

Membership rule: every unit/building is either **shared** (pre-nation roster, gated by age) or **nation-unique** (owned by exactly one nation). A player can always use shared content unlocked by their age plus their own nation's uniques whose unlock age has been reached. Other nations' uniques are rejected.

## Skirmish simulation rules (`SkirmishWorld`)

- `configure(map, nations: Dictionary = {})` accepts optional `{1: <nation id|definition>, 2: <nation id|definition>}` and activates nations for the match.
- `set_player_nation(player_id, nation_id) -> bool` assigns a nation to player 1 or 2 (id or short id; rejects random, unknown ids and invalid players). It is a server-side setup API and remains allowed after `start_match` for authoritative custom setups.
- **Neutral when unconfigured:** a world that never received nations through `configure(..., nations)` or a successful `set_player_nation` keeps default identities for reporting (`player 1` → Aurelith, `player 2` → Ironvale) but applies **no** nation modifiers and no starting bonus, and unlocked lists contain only shared content. This keeps sandbox/legacy worlds and tests deterministic. Real matches must pass both nations explicitly (see `docs/integration/nations.md`).
- `start_match()` adds `starting_resources` on top of the base starting inventory and emits resource updates.
- Applied modifiers:
  - unit max HP (`unit_hp_multiplier`) and land move speed (`unit_speed_multiplier`, plus `cavalry_speed_multiplier` when `role == cavalry`) on spawn/refresh;
  - outgoing unit damage in `_apply_damage_to_entity` (`melee_damage_multiplier` for infantry/cavalry/support and naval with range ≤ 3, `ranged_damage_multiplier` for ranged and naval with range > 3; other roles such as siege stay neutral);
  - building max HP on spawn and on upgrade completion (`building_hp_multiplier`);
  - gather rate by actually gathered kind (`wood`/`stone`/`gold`/`food`; fish and meat normalize to food);
  - gold income on building/trader income, food income on farm/income ticks, research and age-advance speed (`advance_player(player_id, delta * multiplier)` in `TechnologyService` and `AgeService`).
- Age perks from `data/ages/*.tres` stack multiplicatively on top of nation modifiers.
- Gating + feedback: foreign nation-unique building/unit → reason `nation_locked`, feedback `"Not available to your nation."`; own unique below its unlock age → reason `age_locked`, feedback `"Requires <Age Name>."`; shared content below age → `age_locked` as before. `SkirmishContentRegistry.get_unlocking_age_definition(item_id)` resolves nation-unique items too.
- Read helpers: `get_player_nation`, `get_player_nation_id`, `get_nation_modifiers` (13 keys plus copied `starting_resources`; neutral 1.0 when inactive), `get_nation_unit_max_health`, `get_nation_unit_damage_multiplier`, `get_nation_unit_speed_multiplier`, `get_nation_gather_multiplier`, `get_nation_gold_income_multiplier`, `get_nation_food_income_multiplier`, `get_nation_research_speed_multiplier`, `get_nation_building_hp_multiplier`, `get_buildable_building_ids_for_player(player_id)` (every shared buildable building plus that player's own unique — 22 entries for the 21 shared + 1 unique baseline; empty for invalid player), `get_trainable_unit_ids_for_player(player_id, trainer_building_id)`.
- `SkirmishContentRegistry.get_buildable_building_ids()` intentionally stays global (shared buildable entries plus all 4 nation buildings: 25 at the baseline, 26 if the shared `building.field` expansion is present). Filtering by player is a HUD/presentation concern (pass 3c).
- The Field expansion (`building.field`, work kind `&"farm"`) is treated as its own work kind; `NationDefinition.get_gather_multiplier` maps `food`/`fish`/`meat` to the food axis, so `&"farm"` currently stays neutral. If the field should benefit from food-gather nations, add `&"farm" -> &"food"` in `get_nation_gather_multiplier` (not done here because `skirmish_world.gd` was being edited concurrently).
- Two worlds hold independent nation state; nothing is stored in static globals inside the simulation.

## Selection screen and match setup

- `scenes/menus/nation_select.tscn` + `scripts/presentation/menus/nation_select.gd` (`NationSelect`): four nation cards plus a Random card, detail panel (description, strengths, weaknesses, unique roster and unlock ages), five AI opponent buttons (default Random), Start/Back footer and status line.
- Clicking Start resolves both choices through `MatchSetupState.resolve_and_store()` — Random is rolled once with a fresh seed at Start, explicit picks are stored verbatim, and the status line reports rolled results. Start emits `start_requested(player_nation_id, enemy_nation_id)` and `navigation_requested("res://scenes/match/skirmish_match.tscn")`; Back/Esc emits `back_requested()` and navigates to the main menu. `navigation_enabled` can be disabled in tests.
- `MatchSetupState` (`scripts/infrastructure/match_setup_state.gd`) is a static handoff carrier: `configure`, `resolve_and_store(rng_seed)`, `get_player_nation_id`/`get_enemy_nation_id` (fallback Aurelith/Ironvale), `consume`, `reset`. `consume()` reports `had_setup`, resolved ids, rolled flags and seed, then clears pending state.
- Main menu "Skirmish" routes to the nation select screen (`SCENE_NATION_SELECT`). Direct `--skirmish` launches skip selection and default to Aurelith vs Ironvale; `--skirmish --nation=<id|random> --enemy-nation=<id|random>` configure `MatchSetupState` from the CLI.

## AI, validator, balance

- `SkirmishAI` uses its assigned nation through the same `is_building_unlocked` / `is_unit_unlocked` gates. Unique buildings are planned once after the shared `BUILD_PLAN` (so they never starve core economy), and unique units train through the existing `building.definition.trains` loop. See `docs/integration/nations.md` for the exact construction/planning patch status.
- `tools/content_validator.gd` validates `data/nations` through `NationRegistry.NATION_FILES` (kind `nation`), checks unique references, unlock ages, cross-nation uniqueness and that nation items are not duplicated in age unlock lists.
- `tools/balance_simulator.gd` continues to read shared unit/building definitions; nation-unique units are optional and not required for its baseline output.

## Tests

- `tests/unit/test_nation_definitions.gd` — definitions, exact traits/colors/multipliers/text, registry validation, unique ids, seeded random distribution and fallbacks, owner lookup.
- `tests/unit/test_match_setup_state.gd` — configure/resolve/store/consume/reset, deterministic seeded random, explicit picks, invalid fallback, defaults.
- `tests/integration/test_nation_world.gd` — real `SkirmishWorld` + map: activation/validation, offers and gating messages, starting bonuses, gather/income/research/age-speed modifiers, HP/speed/damage modifiers, unique building training, two-world isolation, legacy shared content, deterministic Ironvale AI building Forgehold and training Ironbreaker.
- `tests/integration/test_nation_select.gd` — real scene build, real mouse/keyboard input, selection/detail/status updates, Random vs explicit Start through `MatchSetupState`, Back/Esc signals, layout containment at 1600×900 and 1280×720 (canvas `canvas_items` stretch keeps the 1600×900 logical canvas scaled to the window).
- Shared roster/age suites (`test_ages`, `test_skirmish_ages`, `test_roster_expansion`, `test_skirmish_definitions`, `test_roster_wave2`, `test_qa_content_integrity`, `test_content_validator`) treat nation-unique items as outside age unlock lists (never unlocked exactly once by an age) and count them in registry totals (8 unique units / 4 unique buildings added to the shared roster). `test_nation_world` and `test_nation_definitions` derive the shared buildable count dynamically so new shared buildings (e.g. `building.field`) do not break nation assertions.

## Screenshots

Captured with `DISPLAY=:2` via `/tmp/opencode/capture_nations.gd`:

- `/tmp/opencode/vis_nations_1600.png` (1600×900 default, Aurelith selected)
- `/tmp/opencode/vis_nations_1600_thornwood.png`, `/tmp/opencode/vis_nations_1600_random.png`
- `/tmp/opencode/vis_nations_1280.png` (1280×720 default), `/tmp/opencode/vis_nations_1280_ironvale.png`, `/tmp/opencode/vis_nations_1280_random.png`

## Limitations / follow-ups

- HUD build bar still lists global buildable buildings (25 at baseline, 26 with `building.field`) until HUD pass 3c switches to `get_buildable_building_ids_for_player(1)` (shared + own unique: 22 baseline, 23 with `building.field`) and adds a nation badge/subtitle.
- `SkirmishMatch` must pass resolved nations into `world.configure(_map, {...})` before `start_match()` for selected nations to take effect in the playable scene; the exact snippet is in `docs/integration/nations.md` (HUD agent owns that file).
- Dedicated-server transport does not yet negotiate nations per client; when multiplayer networking lands, the server should assign nations from lobby/setup state, never from client gameplay requests. `set_player_nation` is the intended server-side entry point.
