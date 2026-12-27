# Integration notes — Priest & Conversion

Status of shared-file integration for the Priest & Conversion feature
(`unit.priest`, `ConversionRules`, `ConversionService`, `SkirmishWorld`, AI,
player input/HUD, tests, docs). Every shared edit below was applied only after
the target file had been idle for at least 8 minutes (`mtime` vs `date`), and
only after re-reading the exact region.

## 1. Applied to shared files

| File | Change |
|---|---|
| `scripts/domain/content/unit_definition.gd` | 6 exported conversion fields (`can_convert`, `conversion_range`, `conversion_channel_seconds`, `conversion_cooldown_seconds`, `conversion_duration_seconds`, `conversion_interrupt_cooldown_seconds`) + `_validate_conversion_profile(errors)` called from `validate()`. Defaults keep every existing unit unchanged. |
| `data/ages/castle.tres` | `unit.priest` appended to `unlocked_units` (after `unit.war_priest`). |
| `data/buildings/monastery.tres` | `unit.priest` appended to `trains` (`[unit.monk, unit.war_priest, unit.priest]`). |
| `scripts/application/services/skirmish_content_registry.gd` | `UNIT_FILES` entry `&"unit.priest": "res://data/units/priest.tres"` after `unit.war_priest` (55 shared units; 63 with the 8 nation-unique units). |
| `scripts/application/services/skirmish_world.gd` | `_conversion_service` member/init/reset; 4 signals (`unit_conversion_started`, `unit_converted`, `unit_conversion_reverted`, `unit_conversion_cancelled`); `advance()` tick + channel skip in `_tick_units` / `_tick_attack_task`; `notify_unit_removed` on death and drill-worker consumption; order-cancel hooks in `request_move`, `request_stop`, `request_attack`, `request_gather`, `request_assign_build`; API block (`get_conversion_service`, `request_convert_unit`, `is_priest_channeling`, `get_priest_conversion_progress`, `get_priest_cooldown_remaining`, `get_unit_conversion_status`, `get_converted_unit_ids`, `stop_unit_orders_for_conversion`); handlers, ownership transfer, feedback/EventBus emission. |
| `scripts/entities/skirmish/skirmish_unit_entity.gd` | `set_owner_player_id(new_owner_player_id)` updates `owner_player_id` and `UnitState.owner_player_id`, clears carried cargo, stops orders and re-applies `TeamColorApplier` (team color for the new owner; same call restores original color on revert). |
| `scripts/ai/skirmish_ai_controller.gd` | Trains up to `MAX_PRIESTS = 2` `unit.priest` (living + queued) from a constructed Monastery, excluded from generic monastery rotation; `_run_conversion_step()` throttled to ~1 s picks nearest eligible enemy (ties: lowest entity id) for each ready, non-channeling Priest; channeling Priests excluded from AI attack orders. |
| `scripts/presentation/skirmish/skirmish_input_controller.gd` | Right-click on an enemy unit with own selected living/ready Priests calls `world.request_convert_unit(local_player_id, priest_id, target_id)` for each ready selected Priest; if any channel started, Priests get no attack order while other selected units still receive `request_attack`; if none accepted, the normal attack flow runs unchanged. |
| `scripts/presentation/skirmish/skirmish_match.gd` | Connects `unit_converted` / `unit_conversion_reverted` to `_handle_unit_owner_changed` (drops selection the local player no longer owns, prunes, refreshes selection card / train / worker panels / minimap); `_unit_status_text` appends `_priest_conversion_status_text` ("Convert — Ready" / "Convert — 7.4s" / "Converting Archers 45%") for own Priests and `_converted_unit_status_text` ("Converted — returns in 18s") for own converted units. |
| `tests/unit/test_ages.gd` | 68 registered units (60 shared + 8 nation-unique), 33 buildings, `EXPECTED_AGES` unit lists include `unit.priest` + 5 concurrent naval units, cumulative sizes 9/26/52/60, nation-unique items excluded from "unlocked exactly once" checks via `NationRegistry.is_nation_unique_item`. |
| `tests/unit/test_skirmish_definitions.gd` | 68 units, 33 buildings, 25 buildable ids (includes the 4 nation-unique buildable buildings). |
| `tests/unit/test_skirmish_ages.gd` | Feudal unlocked units 24 -> 26, Castle 47 -> 52, Imperial 54 -> 60. |
| `tests/unit/test_roster_expansion.gd` | 68 units (`UNIT_FILES`, definitions), 33 buildings, 25 buildable, cumulative sizes `[[9,9,5],[26,17,12],[52,26,17],[60,29,20]]`, Imperial unlocked units 60. |
| `tests/integration/test_skirmish_world.gd` | Worker specialization ids/count updated 3 -> 7 (concurrent specialization expansion). |
| `tests/unit/test_nation_definitions.gd` | Edited 62 -> 63, then superseded by the Nations agent's computed shared/nation-unique assertions at 18:51:57; current version passes. |

`tests/unit/test_roster_wave2.gd` needed no edit: its count assertions are
floors (`>= 54`), age checks are membership, and its Monastery `trains` check
is a subset + duplicate-free check, so the extra `unit.priest` satisfies it.

Registry counts at landing: `UNIT_FILES` has 68 entries (60 shared + 8
nation-unique, including 5 naval units registered concurrently at 18:51:28);
age cumulative unlocks 9/26/52/60 units, 9/17/26/29 buildings, 5/12/17/20
technologies; 25 buildable buildings.

## 2. Not applied — owned by other agents

### 2.1 `unit.priest` low-poly model (models agent files)

Not applied because `scripts/presentation/content/*`, `content_gallery.gd` and
`tests/unit/test_content_models.gd` were in active use and being refactored by
the models agent at landing time. Until a model exists,
`SkirmishUnitEntity` / `PlaceholderModelFactory` falls back to the capsule
primitive; gameplay, HUD and tests are unaffected because the model key is
resolved defensively.

Spec to apply (keeps `unit.priest` distinct from `unit.monk`,
`unit.war_priest`, `unit.luminarch`, `unit.templar`):

- Register `&"unit.priest"` once in `PlaceholderModelFactory.CHARACTER_KEYS`
  (new character key, appended after `&"unit.war_priest"` so it becomes the
  113th key = 1 new character) and in the display-name map as
  `&"unit.priest": "Priest"` / the model factory display name table
  ("Priest").
- Add a builder (e.g. `_build_priest()` in `character_model_factory.gd` or the
  wave-2/frontier factory the models agent prefers) returning a `Node3D`
  primitive humanoid, origin at feet (`y = 0`), fitting the standard humanoid
  footprint (~0.7–0.9 m wide, ~1.7–1.8 m tall; collision handled by the entity,
  not the model):
  - hooded ivory/cream cloak (`placeholder_cloth_white`) with gold trim
    (`placeholder_gold_bright`), simple mitre/hood (small box or cone on head)
    — no plate armor, no censer (those belong to war_priest/templar);
  - team-blue sash/stole (`placeholder_team_blue`, optional light variant)
    that reads as team color at RTS zoom, recolored by `TeamColorApplier`;
  - long staff in the right hand (node `Staff`) topped with a glowing
    sun-disc emblem (`placeholder_ember_red` or `placeholder_gold_bright` glow
    disc + small halo ring) and a small book at the left hand or belt (node
    `PrayerBook`), clearly different silhouette from the monk's plain staff and
    the war_priest's mace + censer.
- Add an `equipment_profiles.gd` entry:
  `&"unit.priest": {"weapon_kind": &"staff", "primary_hand": &"right", "weapon_nodes": [&"Staff"], "offhand_kind": &"book", "offhand_nodes": [&"PrayerBook"]}`.
- Add `&"unit.priest"` to any exhaustive model lists / galleries
  (`content_gallery.gd`, character key coverage, model-name tables) and a
  focused assertion in `tests/unit/test_content_models.gd` for the key, the
  hooded ivory/gold cloak, the glowing sun-disc staff and the team-blue sash,
  matching the pattern used for `unit.war_priest`.

### 2.2 Optional presentation polish (HUD pass 3b / frontier)

Not required for acceptance — conversion status is already shown in the
selection summary through `skirmish_match.gd` as described in §1, so
`skirmish_hud.gd` did not need a code change and its layout is untouched.

If a dedicated HUD status tile or a world-space channel bar is wanted later:

- Channel progress bar above a channeling Priest/target: listen to
  `SkirmishWorld.unit_conversion_started` / `unit_converted` /
  `unit_conversion_reverted` / `unit_conversion_cancelled`, poll
  `world.get_priest_conversion_progress(priest_id)` (0..1) and
  `world.is_priest_channeling(priest_id)` each frame for active channels;
  hide on any terminal event. Progress is server-authoritative.
- A dedicated HUD tile can read the same strings from
  `_priest_conversion_status_text()` / `_converted_unit_status_text()` in
  `skirmish_match.gd` and pass them to `SkirmishHud.set_selection_summary`;
  keep the existing multi-line `status` contract.

## 3. Verification status

Run at landing (~18:57, after all edits above):

- `godot --headless --path . --import`: exit 0 (import completed; transient
  parse errors were printed from other agents' scripts that were being edited
  during the import; `--check-only` on `skirmish_match.gd` passed afterwards).
- New suites: `tests/unit/test_conversion_rules.gd` (8/8) and
  `tests/integration/test_priest_conversion_world.gd` (9/9): 17 tests, 0 failed.
- `tests/unit/test_roster_wave2.gd` plus both new suites: 28 tests, 0 failed.
- `tests/unit/test_skirmish_definitions.gd` + `tests/integration/test_skirmish_world.gd`:
  40 tests, 0 failed.
- `tests/unit/test_ages.gd` + `test_skirmish_definitions.gd` +
  `test_roster_expansion.gd` + `test_roster_wave2.gd`: 35 tests, 0 failed after
  the count updates. `test_skirmish_ages.gd` and `test_nation_definitions.gd`:
  0 failed in the earlier batch.
- `tools/run_content_validation.gd`: PASSED, 0 errors, 7 warnings (all
  pre-existing `uncovered_folder` warnings), 175 `.tres` scanned.
- `tests/integration/test_skirmish_match.gd`: 23 tests, 6 failed — all
  concurrent content/UI drift, none conversion-related: BuildBar overlaps
  box-select ground (HUD pass 3b layout), minimap blips 14 vs 55 (resource /
  map gen changes), map title now `Test Valley #317 | Skirmish` (seeded title),
  worker specialization tiles 7 vs 3 (specialization expansion). No script
  errors in the run; the selection-status/Priest HUD helpers parsed and ran.
- `tests/unit/test_content_models.gd`: failed on concurrent models-agent work
  in progress (mesh counts over 145, footprint overhangs, mounted heights).
  Only run for awareness; models agent owns those files.
- `test_ai_skirmish`: no such test file exists in the repo
  (`find tests -name "*ai_skirmish*"` is empty). AI skirmish coverage lives in
  `tests/integration/test_skirmish_world.gd` (passed) and the new AI test in
  `tests/integration/test_priest_conversion_world.gd` (passed).
- `tests/unit/test_code_hygiene.gd` (run last, 18:57:57): 4 tests, 1 failed —
  script size budget, discoverability and no-debug-markers PASS (all new Priest
  scripts/tests clean); `test_public_functions_are_fully_typed` fails on
  concurrent models file `scripts/presentation/content/building_core_kit.gd:165`
  (`add_smoke` default `drift: Vector3 = Vector3(0.20, 0.0, -0.06)`), where the
  hygiene parameter regex splits the `Vector3(...)` literal and reports
  `parameter '0.0' missing type`. Not a Priest file; models agent owns it.
- Concurrent-agent note: `scripts/presentation/content/hand_attachment_rig.gd`
  briefly failed `--check-only` with unary minus on a `Basis`; the models agent
  fixed it at 18:50:36 and `skirmish_match.gd` compiles again. Other agents
  were still actively editing `skirmish_world.gd`, `skirmish_match.gd`,
  `field_state.gd` and `scripts/presentation/content/*` during the final
  verification window.
