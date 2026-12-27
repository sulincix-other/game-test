# Integration: Tools & Weapons (B1 + B2)

## Applied (B1)

- `scripts/presentation/content/equipment_profiles.gd` (new): 55 explicit humanoid
  profiles; 12+ non-humanoid keys excluded. `describe()`, `WEAPON_KINDS`, `TOOL_KINDS`,
  `OFFHAND_KINDS`, `PRIMARY_HANDS`.
- `scripts/presentation/content/hand_attachment_rig.gd` (new): `apply`, anchors,
  reparenting, grip/rotation styles, silhouette height/ground clamp, B2 switching API,
  generated `JobTool_<kind>` primitive builders.
- `scripts/presentation/content/placeholder_model_factory.gd`: one-line integration in
  `build_character_model` (`HandAttachmentRig.apply(model, key)`).
- `scripts/presentation/animation/procedural_animator.gd`: equipment-aware limb discovery,
  weapon/offhand/tool kind state and accessors, ATTACK/GATHER/BUILD/MOVE pose families,
  damped attack arm offsets for already-raised authored arms, animator→rig tool sync.
- `scripts/presentation/animation/procedural_animation_binder.gd`:
  `sync_equipment_kinds(animator, entity)` in `attach_to_unit` and `attach_to_hero`.
- `scripts/presentation/animation/skirmish_animation_controller.gd`: calls
  `sync_equipment_kinds` in `_ensure_tracked` after attach (keeps kinds on re-attach).
- Tests added: `tests/unit/test_equipment_profiles.gd`,
  `tests/unit/test_hand_attachment_rig.gd`, `tests/unit/test_animator_weapon_poses.gd`,
  `tests/integration/test_unit_weapon_animations.gd`.
- Docs: `docs/TOOLS_AND_WEAPONS.md`, this file. `docs/integration/LEAD_CHECKLIST.md` is
  untouched (owned by lead).

## Applied (B2)

- `scripts/presentation/animation/worker_tool_rules.gd` (new): pure `WorkerToolRules`
  job/target/carried/specialization → tool kind mapping (see `docs/TOOLS_AND_WEAPONS.md`).
- `scripts/presentation/animation/worker_tool_rig.gd` (new): read-only
  `WorkerToolRig.resolve_for_unit(unit, world)` + `resolve_target_kind` /
  `is_field_building` (resource node `get_gathered_kind()`, field building →
  `&"field"`, defensive `is_field()` / `definition.field_food_capacity > 0`).
- `scripts/presentation/animation/skirmish_animation_controller.gd`: `TrackedEntity`
  tool-kind cache + `_update_worker_tool(record)` at attach and each `_update_record`
  tick; workers switch `animator.set_tool_kind(kind)` live, non-workers get `&""`
  (`generic`), no world leaves the authored tool untouched, B1 weapon/offhand preserved.
- `scripts/presentation/content/hand_attachment_rig.gd`: explicit `set_tool_kind(model,
  &"axe")` on the tool bearer still shows the authored `FellingAxe` and now also
  registers a hidden `JobTool_axe` placeholder under `HandAnchorRight` (B1 authored-axe
  tests stay green, B2 job-tool queries find `JobTool_axe`).
- Tests added: `tests/unit/test_worker_tool_rules.gd` (7),
  `tests/integration/test_worker_tool_rig.gd` (7).
- Docs: `docs/TOOLS_AND_WEAPONS.md` (B2 section), this file.

## B2 behavior — worker tools are automatic

1. `SkirmishAnimationController` now picks worker tools itself on attach and on every
   update from live unit state (`get_worker_task`, `get_task_target_id`,
   `get_carried_kind`, `get_specialization`) + world target lookup; no extra hook is
   needed from world/worker service/HUD/AI. Order changes (gather → build → deliver →
   idle, or a new target) switch the visible tool on the next controller tick without
   re-attaching the animator.
2. Manual override remains available: `animator.set_tool_kind(tool_kind)` (rig + pose) or
   `HandAttachmentRig.set_tool_kind(rig_model, tool_kind)` (rig only). The controller
   re-resolves on its next tick and will overwrite a manual override unless unit state
   matches; pause/disable the controller or change the unit's order if a persistent
   override is needed.
3. Tool kinds (`EquipmentProfiles.TOOL_KINDS`): `axe`, `pickaxe`, `hammer`, `knife`,
   `sickle`, `hoe`, `rod`, `net`, `scroll`, `ledger`. Mapping implemented in
   `WorkerToolRules`: gather `tree`/`logs`/`wood` → `axe`, `stone`/`gold`/`iron` →
   `pickaxe`, `berry` → `sickle`, `sheep`/`deer`/`boar` → `knife`, `field` → `hoe`,
   `fish` → `rod`, unknown → `axe`; `build`/`repair` → `hammer`; `deliver` carried
   `wood`/`logs` → `axe`, `stone`/`gold`/`iron` → `pickaxe`, `food` → `sickle`, other
   cargo → specialization default; `idle` → lumberjack `axe`, miner `pickaxe`, builder
   `hammer`, farmer `hoe`, fisherman `rod`, scholar `scroll`, trader `ledger`, none →
   `axe`.
4. `animator.set_tool_kind(&"generic")` / `HandAttachmentRig.set_tool_kind(model,
   &"generic")` still restores the authored `FellingAxe` and legacy poses.
5. `HandAttachmentRig.get_rig_info(model)` gives `attachments[]`, `anchors`, `tool_kind`,
   `weapon_kind`, `offhand_kind` for UI/debug or tests. `set_weapon_kind` (soldier weapon
   swaps) and `set_offhand_kind` (`none`/`shield`/`book`/`banner`/`profile`) remain
   available; B2 does not change soldier weapon/offhand kinds.
6. Do not reparent or rename `HandAnchor*`, `JobTool_*` or `FellingAxe` nodes; rig
   ownership stays in `HandAttachmentRig`. `UnitVariation.apply_to_visual_root` only
   scales/tints root nodes and does not conflict.

## Validation snapshot (B2)

- `--import` then targeted command (8 suites): 49 tests, 0 failed
  (`test_worker_tool_rules` 7, `test_worker_tool_rig` 7 + 6 existing animation suites).
- Extra run: `test_equipment_profiles`, `test_hand_attachment_rig`, `test_unit_variation`,
  `test_code_hygiene` → 24 tests, 0 failed.
- Real Field path verified: `building.field` exists in the repo, so field construction
  uses `hammer` and `request_work_field` → `hoe` is tested against the real
  `SkirmishWorld`; the defensive stub path (no `is_field()` method, capacity-only
  definition) is also tested.
- Visual proof (`/tmp/opencode/tools_review/b2_*.png`, `/tmp/opencode/b2_render.gd`):
  inspected; tools sit in the right hand and follow the arm across frames. No code
  changes were needed after inspection.

## Validation snapshot (B1)

- Command: `SUITES="<4 new suites>,<5 existing animation suites>" godot --headless --path
  /home/a/test/game --script /tmp/opencode/run_suite.gd` → 52 tests, 0 failed.
- Also run: `test_content_models`, `test_team_colors`, `test_code_hygiene`; `--import`
  refreshed before runs.
  - `test_team_colors`: pass.
  - `test_content_models`: humanoid/equipment/height assertions pass; remaining failures
    are cross-agent (building mesh counts/footprints/fortification details, structure key
    count 47 vs 46, total keys 119 vs 118, `building.field` height, gallery key mismatch).
  - `test_code_hygiene`: script size, no-debug/unfinished markers, discoverability pass;
    one cross-agent failure in `scripts/presentation/content/building_core_kit.gd:165`
    (`add_smoke` untyped default parameter).
- Visual proof (`/tmp/opencode/tools_review/b1_*.png`, rendered with
  `/tmp/opencode/b1_render.gd`, not committed): 16 soldiers mid-attack across sword,
  axe, spear, polearm, lance, bow, crossbow, staff, sling, dagger/double dagger and
  dual axe; 10 worker tool states (axe, pickaxe, sickle,
  knife, hoe, hammer build, rod, net, scroll, ledger). Inspected renders; iterated:
  fixed crossbow overhead arms via raised-arm damping, restored authored silhouette
  heights/ground clearance via vertical grip clamp, added couched forward tilt for
  mounted `Lance`. Final images show all weapons/tools inside their hand anchors, no
  detached or ground-clipped items observed.

## Unapplied / known notes

- B2 hooks are all applied; no unapplied snippets. No world/worker service/HUD/data/
  model factory/field agent files were edited. Shared edit: small additions to
  `skirmish_animation_controller.gd` and one branch in `hand_attachment_rig.gd`.
- B2 axe note: `unit.worker`'s visible axe is the authored `FellingAxe`; `JobTool_axe`
  is registered hidden under `HandAnchorRight` on explicit axe selection (no duplicate
  visible axe). Other tools (`pickaxe`, `hammer`, `knife`, `sickle`, `hoe`, `rod`, `net`,
  `scroll`, `ledger`) use visible generated `JobTool_<kind>` nodes.
- In-game `scenes/entities/heroes/*.tscn` and `hero.knight` etc. hand-authored scenes are
  not rigged (gallery factory `hero.*` models are).
- `unit.horse_archer` root `Arrow` remains a non-equipment prop; `unit.hunter` belt
  `Dagger` stays on the belt (rigged model has no separate `tool` slot).
- Generated job tools are primitives with palette materials; replace with authored meshes
  later without changing the rig API.
