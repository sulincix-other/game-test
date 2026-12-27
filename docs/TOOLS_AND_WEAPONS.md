# Hand-Held Equipment Rig & Weapon/Tool Poses (B1)

Status: implemented (B1). Job-aware worker tool selection (B2) builds on the API in
`docs/integration/tools_and_weapons.md`.

## Design

- `scripts/presentation/content/equipment_profiles.gd` (`EquipmentProfiles`, pure static)
  is the single registry for what every humanoid factory model carries. Every one of the
  55 humanoid keys in `PlaceholderModelFactory.CHARACTER_KEYS` has an explicit profile;
  non-humanoid keys (siege engines, war hound, ships) return an empty profile.
  Profile fields: `model_key`, `weapon_kind`, `primary_hand` (`right`/`left`/`both`),
  `weapon_nodes: Array[StringName]`, `offhand_kind` (`none`/`shield`/`book`/`banner`),
  `offhand_nodes: Array[StringName]`, `tool_bearer: bool` (true for `unit.worker`).
  Diagnostics: `describe(key)`, `get_all_profile_keys()`, `is_weapon_kind()`,
  `is_tool_kind()`.
- `scripts/presentation/content/hand_attachment_rig.gd` (`HandAttachmentRig`, pure static)
  attaches equipment to hands. `apply(model, key)` is idempotent (stored in model meta
  `equipment_rig_info`) and safe on unknown/non-humanoid keys (`applied=false`,
  `reason="no_profile"`).
  - Creates `HandAnchorLeft` / `HandAnchorRight` (`Node3D`) under `ArmLeft` / `ArmRight`
    at the fist center: local `(0, min_mesh_y + 0.09, 0)` (approx. `-(arm_len + 0.05)`).
  - Reparents each profile weapon/offhand node group under the proper hand anchor with
    that root's grip point at the anchor origin, sets meta `equipment_attached = true`
    and `equipment_slot`/`equipment_kind` on every attached equipment root. Non-equipment
    root nodes (quivers, pavise, censer, holster, trophy rack, back banners) stay put.
  - Rest orientation is specified in **model space** (so authored arm rotations do not
    tilt the item): upright blades/poles, bow vertical in the left hand, crossbow level,
    shields/books/banners at the left hand, couched forward tilt for mounted `Lance`.
  - Grip heights (`_GRIP_Y`) place bottom-origin poles/staves near the hand; an automatic
    vertical clamp slides the grip along the prop so the item top never exceeds the model's
    original authored height (capped at 3.58 m for units, 3.78 m for hero gallery models)
    and the bottom never sinks below ground. This keeps every unit silhouette in its
    existing height band (e.g. cavalry 3.10 m, lancer 3.46 m, cataphract 3.50 m).
- `PlaceholderModelFactory.build_character_model(key)` calls
  `HandAttachmentRig.apply(model, key)` after `CharacterModelFactory.build(key)`; all
  factory consumers (gallery, skirmish units, previews, tests) get hand-held equipment.

## Profile summary

| Weapon kind | Models (examples) |
|---|---|
| `sword` | swordsman, man_at_arms, foot_knight, legionnaire, paladin, templar, dawnblade, hero.knight |
| `greatsword` | champion |
| `axe` / `dual_axe` | worker/axeman (`axe`), berserker (`dual_axe`) |
| `mace` / `hammer` | war_priest, ironbreaker (`mace`), runebreaker (`hammer`) |
| `spear` / `polearm` / `lance` / `pitchfork` | skirmisher, outrider, scout, stagrider / pikeman, halberdier, warlord / cavalry, lancer, knight, cataphract, dune_lancer / militia |
| `bow` / `crossbow` | archer, longbowman, marksman, hunter, hero.ranger, thornstalker, horse_archer / crossbowman, dragoon, fire_thrower |
| `staff` | priest, monk, healer, battle_mage, alchemist, archmage, sandcaller, luminarch |
| `dagger` / `sling` / `unarmed` | hero.rogue, unit.rogue, assassin / slinger / banner_bearer |
| offhand `shield`/`book`/`banner` | shields on sword/spear/axe units, `SpellBook`/`PrayerBook` on casters/priests, `Banner` on banner_bearer and `hero.commander` (left hand) |

`unit.worker` is the tool bearer: profile weapon is the authored `FellingAxe` (`axe`),
switchable live to generated job tools.

## Animator poses (`ProceduralAnimator`)

- `_discover_limbs` skips `equipment_attached` nodes and `HandAnchor*` descendants and
  ignores the legacy `tool` token inside rigged models, so weapons follow arm pivots only
  and belt props (e.g. hunter Dagger) are never picked up. Legacy dummy models without
  rig meta keep the exact old discovery and poses.
- Kinds: `set_weapon_kind`/`get_weapon_kind` (default `generic`),
  `set_offhand_kind`/`get_offhand_kind` (default `none`),
  `set_tool_kind`/`get_tool_kind` (default `generic`). `generic` keeps legacy poses.
- ATTACK families: `sword`/`greatsword` diagonal slash, `axe`/`mace`/`hammer` overhead
  chop/smash, `spear`/`polearm`/`lance`/`pitchfork` forward thrust, `bow` left arm extend +
  right draw with string snap at ~58-70 %, `crossbow` level aim + recoil, `staff` raise +
  forward cast pulse, `sling` overhead whirl + release, `dagger`/`dual_axe` alternating
  right/left stabs, `unarmed` jab. Offhand `shield`/`book`/`banner` replaces the left arm
  with a steady brace. On real models whose authored arm pivot is already raised
  (bowmen, crossbowmen, casters), ATTACK arm offsets are damped so they stay natural.
- GATHER by tool kind: `axe` chop, `pickaxe` steeper strike, `knife`/`sickle` low crouch
  saw/cut, `hoe` pull stroke, `hammer` tapping, `rod`/`net` cast-and-reel sway,
  `scroll`/`ledger` study sway (head nod), `generic` legacy. BUILD uses hammer-style
  tapping with per-tool amplitude for any non-generic tool kind.
- MOVE scales arm swing per weapon/offhand/tool (bows, shields, two-handers swing less);
  legs and root stride stay identical.

## Binder / controller wiring

`ProceduralAnimationBinder.sync_equipment_kinds(animator, entity)` resolves the model key
(`get_model_key()` → `definition.model_key`/`hero_id` → visual root `model_key` meta →
rig info) to a profile and pushes weapon/offhand kinds; tool bearers default to tool
kind `axe` (or the recorded rig tool kind). Called from `attach_to_unit`,
`attach_to_hero` and `SkirmishAnimationController._ensure_tracked` so kinds survive
re-attach and reused entity ids.

## B2 API (implemented on the rig, ready for job-tool scheduling)

- `HandAttachmentRig.set_tool_kind(model, kind) -> bool`: `""`/`generic` restores the
  profile (worker axe); a tool kind matching the profile shows the authored node; other
  kinds from `EquipmentProfiles.TOOL_KINDS` (`axe`, `pickaxe`, `hammer`, `knife`,
  `sickle`, `hoe`, `rod`, `net`, `scroll`, `ledger`) hide profile weapon nodes and show a
  generated `JobTool_<kind>` under the right hand anchor (also works on non-bearers).
- `HandAttachmentRig.set_weapon_kind(model, kind) -> bool`: `""`/`profile`/profile kind
  restores; tool kinds delegate to `set_tool_kind` on tool bearers; other weapon kinds
  swap visible weapon attachments and record the kind for poses.
- `HandAttachmentRig.set_offhand_kind(model, kind) -> bool`: `""`/`profile` restores the
  profile offhand, `none` hides it, `shield`/`book`/`banner` filters attachments.
- `set_tool_kind` on the animator also calls `HandAttachmentRig.set_tool_kind` in sync
  when its visual root is a rigged tool bearer. Rig info keys: `applied`, `reason`,
  `model_key`, `weapon_kind`, `profile_weapon_kind`, `offhand_kind`,
  `profile_offhand_kind`, `tool_kind`, `primary_hand`, `tool_bearer`,
  `profile_weapon_nodes`, `profile_offhand_nodes`, `attached_nodes`, `missing_nodes`,
  `anchors`, `anchor_hand_y`, `original_top`, `top_limit`, `attachments[]`.

## B2 — Job-aware worker tools (implemented)

- `scripts/presentation/animation/worker_tool_rules.gd` (`WorkerToolRules`, pure static)
  maps `resolve_tool_kind(job_kind, target_kind, carried_kind, specialization_id)`:
  - `gather`/`harvest` → target kind: `tree`/`logs`/`wood` → `axe`; `stone`/`gold`/`iron`
    → `pickaxe`; `berry` → `sickle`; `sheep`/`deer`/`boar` → `knife`; `field` → `hoe`;
    `fish` → `rod`; unknown/empty → `axe`.
  - `build`/`repair` → `hammer`.
  - `deliver` → carried kind: `wood`/`logs` → `axe`; `stone`/`gold`/`iron` → `pickaxe`;
    `food` → `sickle`; other/unknown cargo keeps the specialization's default tool.
  - `idle` (and any other/unknown/empty job) → specialization default:
    `worker.lumberjack` → `axe`, `worker.miner` → `pickaxe`, `worker.builder` → `hammer`,
    `worker.farmer` → `hoe`, `worker.fisherman` → `rod`, `worker.scholar` → `scroll`,
    `worker.trader` → `ledger`; none/unknown → `axe`. Inputs are trimmed/lowercased;
    invalid input never crashes. Helpers: `tool_for_gather_target`,
    `tool_for_carried_kind`, `default_tool_for_specialization`, `is_tool_kind`,
    `has_specialization_tool`, `get_specialization_ids`.
- `scripts/presentation/animation/worker_tool_rig.gd` (`WorkerToolRig`, static read-only
  adapter): `resolve_for_unit(unit, world) -> StringName` returns `&""` for non-workers,
  null/freed nodes or a missing world. Reads `is_worker()`, `get_worker_task()`,
  `get_task_target_id()`, `get_carried_kind()`, `get_specialization()`.
  `resolve_target_kind(unit, world)` resolves the gather target: resource node
  `get_gathered_kind()` (`tree`/`logs`/`wood` → `wood`, `sheep`/`deer`/`boar` stay their
  animal kind), or a field building → `&"field"`. `is_field_building(building)` checks
  `building.is_field()` when present and falls back to `definition.is_field()` /
  `definition.field_food_capacity > 0`, so it works both before and after the Field agent
  landed `building.field`.
- `SkirmishAnimationController` wiring: `TrackedEntity` stores `has_tool_kind` /
  `last_tool_kind`. `_update_worker_tool(record)` runs once at attach
  (`_ensure_tracked`) and on every `_update_record` tick; it resolves worker tools via
  `WorkerToolRig.resolve_for_unit(entity, _world)`, calls `animator.set_tool_kind(kind)`
  only when the kind changed, and never re-attaches the animator. Non-workers get
  `set_tool_kind(&"")` once (normalized to `generic`, no tool pose); the B1 weapon/offhand
  kinds from `sync_equipment_kinds` are untouched. Without a world (`_world == null`) the
  authored tool is left as-is. `resolve_for_unit` returns `&""` if a worker cannot be
  resolved; the controller falls back to `WorkerToolRules.DEFAULT_TOOL` (`axe`).
- Axe detail: for the tool-bearer `unit.worker`, the visible `axe` stays the authored
  `FellingAxe`; an explicit `set_tool_kind(model, &"axe")` also registers a hidden
  `JobTool_axe` placeholder under `HandAnchorRight` (so job-tool queries find it while
  B1's authored-axe tests stay green). All other tool kinds show their generated
  `JobTool_<kind>` under `HandAnchorRight` and hide `FellingAxe`.

## Tests & visual proof

- B1 tests: `tests/unit/test_equipment_profiles.gd`, `tests/unit/test_hand_attachment_rig.gd`,
  `tests/unit/test_animator_weapon_poses.gd`, `tests/integration/test_unit_weapon_animations.gd`.
- B2 tests: `tests/unit/test_worker_tool_rules.gd` (7 tests: full mapping matrix,
  fallbacks, invalid inputs, all outputs valid rig tool kinds),
  `tests/integration/test_worker_tool_rig.gd` (7 tests: real `SkirmishWorld` +
  controller for tree→axe, stone→pickaxe, berry→sickle, sheep→knife, build site→hammer,
  deliver stone/wood/food, idle miner→pickaxe, idle farmer→hoe + stop defaults, real
  field work→hoe, defensive field stub without `is_field()`, soldier keeps weapon/offhand
  + generic tool kind). B1/B2 animation suites stay green.
- Screenshots in `/tmp/opencode/tools_review/`: B1 `b1_soldiers_melee_attack.png`,
  `b1_soldiers_ranged_attack.png`, `b1_workers_tools_gather.png`,
  `b1_workers_tools_study.png`, `b1_closeup_soldiers.png`, `b1_closeup_workers.png`;
  B2 `b2_workers_midjob.png` / `b2_workers_midjob_frame2.png` (two animation frames: axe chop,
  pickaxe mine, sickle berries, knife sheep, hammer build), `b2_field_specialists.png`
  (field hoe + 7 idle specialists axe/pickaxe/hammer/hoe/rod/scroll/ledger),
  `b2_switch_axe_to_pickaxe.png` (same worker: tree→axe, stone→pickaxe, build→hammer,
  stop→axe), `b2_closeup_tools.png` (axe, pickaxe, hammer, hoe close-up). Rendered with
  `/tmp/opencode/b2_render.gd` (fake world driving the real controller/rig/animator).

## Limitations

- In-game hero scenes (`scenes/entities/heroes/*.tscn`) are hand-authored scenes and out
  of scope; only the 4 gallery `hero.*` factory models are rigged.
- Poses are single-pivot procedural offsets (no elbow/shoulder IK); aiming poses are
  approximations, damped on models with already-raised authored arms.
- Generated job tools are primitive low-poly placeholders attached at the right hand
  anchor; the horse_archer `Arrow` stays at the root (not profiled as equipment).
- B2 resolves tools only from live worker state each controller tick (no event hooks);
  worker tool selection is presentation-only and never changes gameplay. Land workers
  cannot gather fish in gameplay, so `fish` → `rod` is covered by the pure rules tests;
  `net` stays available through `set_tool_kind(&"net")` but is not picked by the current
  rules. Build/repair and field tending share the same `hammer`/`hoe` poses across all
  workers regardless of specialization.
