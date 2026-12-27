# Building Visuals — Aura Overlay & Staged Construction

Presentation-only feature slice:

1. **Aura buildings** (`BuildingDefinition.has_aura()`) render a translucent, pulsing
   ground ring/disc whose outer radius equals the resolved `AbilityDefinition.radius`,
   plus a subtle rising glow pillar and orbiting motes.
2. **Unfinished buildings** render staged construction models driven by
   `get_construction_progress()` instead of only a vertical squash:
   - Stage 0 (`< 33%`): foundation pad + 4-post wooden scaffold, ladder, brace.
   - Stage 1 (`33% .. < 66%`): pad + partial low plaster walls/door frame + raised scaffold.
   - Stage 2 (`66% .. < 100%`): partial finished model (upper meshes hidden) +
     top scaffold frame + roof rafters + canvas tarp.
   - Complete (`constructed == true`): full finished model returns with the existing pop.

No simulation, networking, RPC, or data authority was changed.

## Files

| File | Role |
|---|---|
| `scripts/presentation/buildings/building_aura_visual.gd` (new) | `BuildingAuraVisual extends Node3D`. Static `resolve_ability/resolve_radius/resolve_color`, `attach(building)`, `configure`, `refresh`, `advance`, pulse/mote tick, small typed getters for tests. |
| `scripts/presentation/buildings/building_construction_visual.gd` (new) | `BuildingConstructionVisual extends Node3D`. `stage_for_progress`, `configure`, `update_state`, lazy per-stage geometry (released on completion), typed getters for tests. |
| `scripts/entities/skirmish/building_entity.gd` | Owns both visuals, wires them to construction/field/damage/upgrade lifecycles, adds content counter-scale (see below), exposes `get_primary_model()`, `get_construction_visual()`, `get_aura_visual()`. |
| `tests/integration/test_building_aura_visual.gd` (new) | 8 tests: data resolution, ring radius/cheapness, hidden while building, hidden on death, field-depleted hide/refill, command aura radius/colour, pulse/motes without allocation or state change, upgrade swaps ability/radius without duplicating nodes. |
| `tests/integration/test_building_construction_stages.gd` (new) | 5 tests: thresholds/ids, 0/20/45/70/95/100% transitions, legacy squash + animator-squash counter-scale, completion full height + `advance_construction` semantics, cheap budget for representative models + fallback primitive, upgrade rebuild. |

Not touched: `procedural_animator.gd`, `skirmish_animation_controller.gd`,
`procedural_animation_binder.gd`, `worker_tool_rig.gd`, `skirmish_match.gd`,
`skirmish_world.gd`, `skirmish_hud.gd`, model factories, `LEAD_CHECKLIST.md`,
`GAME_DESIGN.md`.

## Data edits (for lead review — strictly necessary for real auras)

`BuildingDefinition.has_aura()` was implemented earlier but **no building `.tres`
set `aura_ability_id`**, so Healing Shrine and Dawnspire Sanctum would have stayed
aura-less. Two one-line additions:

- `data/buildings/healing_shrine.tres`: `aura_ability_id = &"ability.healing_aura"`
- `data/buildings/dawnspire_sanctum.tres`: `aura_ability_id = &"ability.healing_aura"`

Both already reference `--ability.healing_aura` in their ability lists; the values
were validated against `BuildingDefinition.validate()` and `SkirmishContentRegistry`.
If the lead prefers different abilities (e.g. `ability.command_aura` for the
Sanctum), only these two lines need changing — the visuals resolve radius and colour
from the referenced `AbilityDefinition` at runtime.

## Aura visual design

- Parented directly to `BuildingEntity` (not `VisualRoot`) so construction squash,
  animator bob/tilt and the completion pop never distort the ground ring.
- Ability resolution: `ABILITY_PATHS` map (`ability.healing_aura` →
  `res://data/abilities/healing_aura.tres`, `ability.command_aura` →
  `command_aura.tres`), fallback `res://data/abilities/<suffix>.tres`, default
  radius `5.0`. Server authority is untouched: the aura is pure presentation of an
  already-defined ability radius.
- Geometry (12 meshes total, no collision, no physics, no lights):
  `AuraDisc` (additive, radius `R - 0.05`), `AuraRing` (alpha-mix torus with
  `outer_radius == R`, `inner_radius == R - 0.17`), `AuraInnerRing`
  (alpha-mix torus at `0.5 R`), 3 stacked `AuraPillar` cylinder segments
  (bottom radius `0.82` → top `0.34`, additive, fading to `alpha 0.055`), 5
  `AuraMote` spheres. Colours: heal `#3ddc78`, command `#ffb43a`, default `#6fb9ff`.
- The ring uses `BLEND_MODE_MIX` so its hue stays saturated on bright grass; the
  disc, pillar and motes are additive `BLEND_MODE_ADD`, `SHADING_MODE_UNSHADED`,
  `CULL_DISABLED`, `cast_shadow = OFF`.
- Pillar height derives from the building's primary model AABB
  (`BuildingGrounding.model_bounds`): `clamp(max(height, 3.2) + 1.6, 4.2, 9.5)`.
  Mote orbit radius derives from `get_footprint_radius() + 0.95`, clamped inside
  the aura radius.
- Visibility (`_should_be_visible`): definition exists and `has_aura()`,
  `is_constructed()`, `is_alive()`, and for field buildings
  `field_state.get_state() == FieldState.STATE_READY`. Refreshed on
  `_update_construction_visual()`, `apply_field_visual()`, `ensure_field_state()`,
  upgrade rebuild, and `UnitState.died`. Hidden aura stops processing
  (`set_process(false)`) and becomes visible/processing again on completion
  or field refill.
- Performance: no per-frame allocations; `_process` only mutates material colours,
  node transforms, and a 5-element `PackedFloat32Array` for motes. `advance(delta)`
  is the deterministic test equivalent of `_process`.

## Staged construction design

- `BuildingConstructionVisual` is a `VisualRoot` child (added **after**
  `TeamColorApplier.apply_to_model` so the stage-2 duplicate of the finished model
  copies team-tinted materials). Node names avoid animator limb/tool tokens
  (`arm*`, `leg*`, `head*`, sword/hammer/tool/etc.).
- Stage selection: `stage_for_progress(progress, constructed)` → `3` when
  constructed; else `0` for `< 0.33`, `1` for `< 0.66`, `2` above; non-finite
  progress → stage `0`. `update_state` is incremental: geometry is built lazily
  the first time an unfinished building is configured, and all stage nodes are
  released (`remove_child` + `queue_free`) on completion. Constructed buildings
  that were never unfinished (spawned completed, upgraded) allocate zero stage
  geometry.
- Stage 2 duplicates the finished factory model (`duplicate()`, transform reset),
  keeps it visible, and hides meshes above a vertical cutoff (~70% of model height,
  falling back to ~55% if that hides too much) so the lower built shell remains
  under a scaffold/rafter/tarp crown.
- Preserved contracts:
  - `CONSTRUCTION_MIN_SCALE = 0.35`, `get_visual_rest_scale()` (Y-squash
    `0.35 → 1.0` by progress) and `get_visual_base_scale() == Vector3.ONE` are
    unchanged; `VisualRoot.scale` still follows the legacy squash and the
    procedural animator's construction scale/pop.
  - `advance_construction(amount)` semantics unchanged (ignores calls once
    constructed, rejects non-finite, clamps progress to 1.0).
- Counter-scale: because `VisualRoot` keeps its legacy/animator squash, `BuildingEntity`
  now counter-scales only its owned content (`_primary_model`, `_foundation`,
  `_construction_visual`) by `1 / VisualRoot.scale` while unfinished, so staged
  models, the foundation pad and (ignored) hidden finished model render at world
  scale `1.0`. `TeamBaseDisc`/`TeamBanner` are not counter-scaled. On completion the
  content scale resets to `Vector3.ONE` so the animator's pop applies normally, and
  per-frame processing stops (`set_process(false)`).
  This keeps both non-owned legacy tests passing:
  `test_building_entity_foundation.gd::test_construction_squash_keeps_foundation_under_visual_root`
  (`VisualRoot.scale.y == 0.35` at 0%, `0.675` at 50%) and
  `test_skirmish_animations.gd` VisualRoot scale/pop/settle assertions.

## Validation

Run from `/home/a/test/game` with `/home/a/test/Godot_v4.8-stable_linux.x86_64`
(`SUITES="res://...,..." <godot> --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd`).
Final results:

- Headless import: `timeout 90 <godot> --headless --path /home/a/test/game --import`
  → clean, no parse/script errors reported.
- New suites: `test_building_aura_visual.gd` (8/8 pass) +
  `test_building_construction_stages.gd` (5/5 pass) → **13 tests, 0 failed**.
- Regression batch 1: `test_building_progression.gd`,
  `test_building_grounding.gd` (6/6), `test_building_entity_foundation.gd` (5/5),
  `test_procedural_animation_binder.gd` (5/5), `test_skirmish_animations.gd` (4/4),
  `test_skirmish_match_animations.gd` (1/1) → **39 tests, 36 pass, 3 failed**.
  All 3 failures are in `test_building_progression.gd` and are unrelated
  concurrent tuning changes (age/research duration values: e.g. `advance_player(48.0)`
  yields `0.025` instead of `0.02083`, research cost `39` vs `47`); none touch
  building visuals or the edited files.
- Regression batch 2: `test_skirmish_field.gd`, `test_building_damage_visual.gd`,
  `test_team_colors.gd`, `test_content_validator.gd`,
  `test_wall_line_building.gd`, `test_battlefield_visuals.gd` → all pass;
  `test_qa_content_integrity.gd` fails with 6 pre-existing unregistered ability
  data files (`data/abilities/{frost_field,incendiary_volley,poison_cloud,rally_cry,shield_wall,siege_sunder}.tres`
  missing from `ABILITY_PATHS` — another agent's content, not the aura/construction
  files). Batch total: **41 tests, 40 pass, 1 failed**.
- Hygiene run **last**: `tests/unit/test_code_hygiene.gd` → **4 tests, 0 failed**
  (`building_entity.gd` 565 lines, `building_aura_visual.gd` 503,
  `building_construction_visual.gd` 426 — all ≤1000; public funcs typed; no debug
  or TODO markers).
- Rendered screenshots (1600×900, `DISPLAY=:2`, `/tmp/opencode/shot_building_visuals.gd`)
  saved to `/tmp/opencode/building_aura_construction/`:
  `aura_01_healing_shrine.png`, `aura_02_dawnspire_sanctum.png`,
  `aura_03_both_rts.png`, `aura_04_shrine_top_down.png`,
  `aura_05_sanctum_wide.png`, `aura_06_barracks_no_aura.png`,
  `aura_07_shrine_pulse_later.png`, and `constr_00/20/45/70/95_pct.png`,
  `constr_100_pop.png`, `constr_100_settled.png`, `constr_100_site_close.png`.

## Known limitations / notes

- Upgrading an aura building into a definition without an aura keeps the
  (hidden, non-processing) aura node under the entity rather than freeing it. It
  stays invisible and inert; only one aura node ever exists.
- Aura visuals are purely cosmetic: they do not apply healing/buffs, do not check
  friendly units inside the radius, and do not affect targeting (server authority
  untouched).
- Concurrent work by other agents was observed in the workspace during validation
  (a transient `skirmish_world.gd` parse error that resolved on the final import,
  unregistered `data/abilities/*.tres` files still flagged by
  `test_qa_content_integrity.gd`, and `test_building_progression.gd` age/research
  timing values failing against the current balance data). `test_battlefield_visuals.gd`
  failed transiently mid-session and passes on the final run. None of these involve
  the files listed above.
- Screenshot harness uses direct `_spawn_building(...)` calls with `constructed`
  flags to stage the shots; it does not modify gameplay files.
