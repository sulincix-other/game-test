# Ambient Building Animations

Presentation-only ambient motion for every constructed building model (all 36
registry ids): rotating mill sails, spinning cogwheels, scanning ballistae,
swaying banners/pennants/rugs/crops, pulsing flames and glowing windows, bobbing
ships/smoke/embers, plus small decorator props (smoke plumes, lanterns, bells,
beacons, braziers, crystals) for buildings whose factory model had too little
built-in motion.

No model factory, building entity, world, match, HUD, `procedural_animator.gd`,
or `procedural_animation_binder.gd` file was modified. No materials are touched
and no model node is renamed, so `TeamColorApplier` and all existing model-based
tests remain valid.

## Files

| File | Role |
|---|---|
| `scripts/presentation/buildings/building_ambient_specs.gd` (new) | `BuildingAmbientSpecs`: static `SPECS` table for all 36 building ids (`nodes` exact-name overrides, `positions`/`mesh_positions` local-position matches, `decor` prop descriptors) + `get_spec/has_spec/get_building_ids`. |
| `scripts/presentation/buildings/building_ambient_kit.gd` (new) | `BuildingAmbientKit`: `decorate(model_root, building_id, model_key)` (idempotent, root meta `ambient_decorated`/`ambient_motion_count`), name-pattern classifier `rule_for`, `tag_motion`, `is_ambient_node`, `collect_motion_nodes`, `get_motion_count`, `local_model_bounds`, decorator prop builders (`smoke`, `flame`, `pennant`, `lantern`, `bell`, `beacon`, `crystal`). |
| `scripts/presentation/buildings/building_ambient_animator.gd` (new) | `BuildingAmbientAnimator extends RefCounted`: shared clock, rest-transform cache, deterministic per-entity phase, active/inactive gating, prune/release. |
| `scripts/presentation/animation/skirmish_animation_controller.gd` | Compact glue: lazily owns `_ambient_animator` (`get_ambient_animator()`), registers/retracks building models, toggles active on hidden/culled/unconstructed, advances with the controller step, unregisters on entity removal/detach. |

All three new scripts are plain `RefCounted` data/static helpers with no scene
tree, UI, or signal dependencies; they can be unit-tested headlessly.

## Metadata contract

Ambient nodes are ordinary `Node3D` nodes inside the factory model (or child
nodes of a decorator prop group). Nothing is stored in node names; motion is
read from node metadata:

| Meta key | Type | Meaning |
|---|---|---|
| `ambient_motion` | `StringName` | `spin_x`, `spin_y`, `spin_z`, `sway_x`, `sway_y`, `sway_z`, `bob_y`, or `pulse`. |
| `ambient_speed` | `float` | Radians/second (spin, sway) or cycles multiplier for `sin`. |
| `ambient_amplitude` | `float` | Radians for sway, metres for `bob_y`, fraction of rest scale for `pulse` (spin ignores it). |
| `ambient_phase` | `float` | Authored phase offset in radians (per-node variation inside a mesh). |

Existing model nodes keep their factory names and hierarchy. Decorator props
are added under the model root with names prefixed `Ambient*` (e.g.
`AmbientSmoke`, `AmbientLantern`, `AmbientFlame`, `AmbientPennant`).

## Motion table (all 36 buildings)

Generated from the live kit over the content registry (`36` buildings, `136`
tagged motion nodes in total). `decor` = decorator prop added by the kit,
`factory nodes` = existing model nodes tagged by name/position rules.

| Building id | Motions | By type | Source |
|---|---|---|---|
| `building.town_center` | 6 | bob_y x1, pulse x1, sway_z x4 | decor: beacon |
| `building.campfire` | 8 | bob_y x3, pulse x4, sway_z x1 | factory nodes |
| `building.house` | 7 | bob_y x4, pulse x1, sway_x x1, sway_z x1 | decor: smoke, lantern |
| `building.resource_camp` | 3 | bob_y x1, pulse x1, sway_z x1 | decor: flame |
| `building.barracks` | 4 | pulse x3, sway_z x1 | factory nodes |
| `building.archery_range` | 1 | sway_z x1 | generic fallback pennant |
| `building.stable` | 2 | bob_y x1, sway_z x1 | factory nodes |
| `building.workshop` | 2 | spin_z x1, sway_z x1 | factory nodes |
| `building.watchtower` | 2 | pulse x2 | factory nodes |
| `building.blacksmith` | 6 | bob_y x4, sway_z x2 | decor: smoke |
| `building.healing_shrine` | 4 | pulse x1, sway_x x1, sway_z x2 | decor: lantern |
| `building.wooden_wall` | 1 | sway_z x1 | generic fallback pennant |
| `building.stone_wall` | 3 | bob_y x1, pulse x1, sway_z x1 | decor: pennant, flame |
| `building.reinforced_wall` | 2 | pulse x2 | factory nodes |
| `building.guard_tower` | 4 | pulse x3, sway_z x1 | factory nodes |
| `building.ballista_tower` | 4 | pulse x2, spin_y x1, sway_z x1 | factory nodes |
| `building.market` | 3 | sway_x x2, sway_z x1 | factory nodes |
| `building.tavern` | 2 | sway_x x1, sway_z x1 | factory nodes |
| `building.siege_foundry` | 3 | pulse x1, spin_x x1, sway_z x1 | factory nodes |
| `building.command_post` | 5 | pulse x2, sway_z x3 | factory nodes |
| `building.university` | 3 | pulse x2, spin_z x1 | factory nodes |
| `building.grand_bastion` | 5 | spin_y x2, sway_z x3 | factory nodes |
| `building.dock` | 3 | sway_x x1, sway_z x2 | factory nodes |
| `building.farm` | 2 | sway_z x2 | factory nodes |
| `building.field` | 3 | sway_x x1, sway_z x2 | factory nodes |
| `building.mill` | 5 | spin_z x4, sway_z x1 | factory nodes |
| `building.hunting_lodge` | 4 | sway_z x4 | factory nodes |
| `building.grand_armory` | 3 | sway_z x3 | factory nodes |
| `building.monastery` | 5 | pulse x2, sway_x x1, sway_z x2 | decor: bell |
| `building.bazaar` | 9 | pulse x4, sway_x x4, sway_z x1 | factory nodes |
| `building.great_wall` | 2 | sway_z x2 | factory nodes |
| `building.shipyard` | 3 | bob_y x1, sway_z x2 | factory nodes |
| `building.dawnspire_sanctum` | 5 | bob_y x1, pulse x2, sway_z x2 | decor: crystal |
| `building.forgehold` | 8 | bob_y x5, pulse x2, sway_z x1 | decor: flame, smoke |
| `building.wardengrove_lodge` | 1 | sway_z x1 | generic fallback pennant |
| `building.caravanserai` | 3 | pulse x1, sway_x x1, sway_z x1 | factory nodes |
## Kit classification rules (`BuildingAmbientKit.rule_for`)

`decorate()` resolves motions once per model and returns the tagged count:

1. **Spec `nodes`** — exact-name overrides (e.g. `Sail0..3`, `CapPennant`,
   `HangingBanner`, `Cogwheel`, `BrassBallista*`).
2. **Name-pattern classifier** on untagged non-mesh `Node3D` groups (skips
   already-tagged subtrees, plural containers ending in `banners`/`lanterns`/
   `lamps`, names containing `pole`, and auto names starting `@`). Order: sail,
   cogwheel/gear, wheel/winch/paddle, vane (`spin_y`), astrolabe, flag/pennant/
   gatebanner, banner, awning, rug/curtain, bell, sign, scale, pelt, nets,
   scarecrow, crop, ballista/turret (`spin_y`; checked before `star` so
   `BrassBallistaRight` is not misread as a star), star, torch, firebowl/
   brazier, forge/furnace/glow/flame/fire/ember, lamp/lantern, crystal,
   ship/boat/hull (`bob_y`, names containing `house` excluded so `Boathouse`
   stays put), horse, smoke/steam.
3. **Spec `positions`** — root-relative local position match (tolerance in the
   spec) on untagged groups, used for factory meshes with auto names.
4. **Spec `mesh_positions`** — untagged `MeshInstance3D` matches (campfire flame
   prisms and spark prisms, forge coals).
5. **Spec `decor`** — decorator props from the neutral palette (`crimson`,
   `gold`, `iron_dark`, `wood_dark`, `bronze`, `smoke`, `flame_*`,
   `window_glow`, `heal_glow`, `holy_glow`, `rune_glow`). Never `team_*`
   materials because `TeamColorApplier` has already run.
6. **Generic fallback** — if the model still has zero motion, the kit adds a
   small swaying pennant (`building.archery_range`, `building.wooden_wall`,
   `building.wardengrove_lodge`).

`decorate()` stores `ambient_decorated = true` and `ambient_motion_count` on the
model root; a second call is a no-op returning the cached count.

### Decorator props

| Kind | Visual | Motion |
|---|---|---|
| `smoke` | 4 grey puffs stacked above a point, growing upward | `bob_y` with staggered phases |
| `flame` | 2–3 nested flame prisms + ember prism | `pulse` (plus ember `bob_y`) |
| `pennant` | pole + cloth + gold trim | cloth `sway_z` |
| `lantern` | hanging bracket, cage, glowing core, glow halo | group `sway_x`, glow `pulse` |
| `bell` | yoke + bronze bell on the gable | `sway_x` |
| `beacon` | capped tower bowl with cone flame + spark | flame `pulse`, spark `bob_y` |
| `crystal` | floating faceted prism above a finial | `bob_y` + slow `spin_y` |

Decorator placements are authored in `building_ambient_specs.gd` and were
checked visually against rendered shots; decor stays within the model's
widened footprint (unit test asserts the house and stone wall bounds).

## Animator semantics (`BuildingAmbientAnimator`)

- **Registration**: `register(model_root, entity_id, building_id = &"", model_key = &"")`
  runs `BuildingAmbientKit.decorate` once, caches each motion node's rest
  transform (position/rotation/scale), records the entity and applies the pose
  at the current shared clock. Returns the number of driven motion nodes.
- **Clock**: one shared clock advanced by `advance(delta)` from the controller
  step; `get_time()` returns elapsed clock seconds. `reset()` rewinds the clock
  to `0` and restores every tracked rest pose while keeping registrations.
- **Determinism**: effective time per node is
  `_time * speed + ambient_phase + entity_phase_offset(entity_id)`, where
  `entity_phase_offset(entity_id)` is a pure hash of the entity id
  (`[0, TAU)`). Two clients or a reload produce identical poses for the same
  entity and elapsed time, while neighbors are out of phase.
- **Motion math**: `spin_*` adds `t` to the rest rotation on that axis;
  `sway_*` adds `sin(t) * amplitude`; `bob_y` adds `sin(t) * amplitude` to rest
  position Y; `pulse` sets `rest_scale * (1 + sin(t) * amplitude)`.
- **Active gating**: `set_entity_active(entity_id, active)`. Inactive entities
  are restored to rest immediately and skipped by `advance` (the shared clock
  keeps moving). Unknown ids are ignored. `is_entity_active` queries state.
- **Teardown**: `unregister(entity_id)` and `unregister_all()` restore rest
  transforms. Freed nodes are pruned lazily during `advance` (partial node loss
  keeps the entity; freed root drops the entity). No per-frame scene-tree scans.

## Controller integration (`skirmish_animation_controller.gd`)

- `get_ambient_animator()` lazily creates the animator owned by the controller.
- `_ambient_sync_model(entity, entity_id)` runs on ensure/retrack: reads the
  building model root (`_read_building_model_root`), building id
  (`_read_building_id`), and model key (`_read_unit_model_key`), registers the
  model in the animator (re-registering if the primary model object changed),
  and registers unfinished sites (`is_constructed() == false`) or hidden
  buildings as inactive so they rest at 0 motion.
- `set_entity_active(entity_id, constructed and entity.is_visible_in_tree())`
  runs on visibility/culling updates and entity activation. Combined with the
  visibility provider this means culled buildings, unfinished construction
  sites, and dead/removed entities never animate.
- `advance(step)` forwards to `_ambient_animator.advance(step)` after records
  are pruned, so ambient motion shares the controller's simulation-independent
  presentation step (no real-time dependency, no gameplay writes).
- `unregister` on `_on_entity_removed`, `_retire`, `_prune_dead_records`, and
  invalid-record cleanup; `unregister_all()` (+ `reset()`) in `detach_all` and
  `unregister_all()` in `_drop_all_records`.

## Tests

| Suite | Type | Tests | Result |
|---|---|---|---|
| `tests/unit/test_building_ambient_animator.gd` (new) | unit | 11 | 11 passed, 0 failed |
| `tests/integration/test_building_animations.gd` (new) | integration | 1 | 1 passed, 0 failed |
| `tests/unit/test_content_models.gd` | unit | — | passed |
| `tests/unit/test_building_grounding.gd` | unit | — | passed |
| `tests/integration/test_skirmish_animations.gd` | integration | — | passed |
| `tests/integration/test_skirmish_match_animations.gd` | integration | — | passed |
| `tests/unit/test_procedural_animation_binder.gd` | unit | — | passed |
| `tests/unit/test_rubble_visual.gd` | unit | — | passed |
| `tests/unit/test_team_colors.gd` | unit | — | passed |

Combined related run: **56 tests, 0 failed**. `--headless --import` clean (0
parse/script errors). `tests/unit/test_code_hygiene.gd` passes (all scripts
≤ 1000 lines, no debug prints/markers, typed public APIs).

### Unit coverage (`test_building_ambient_animator.gd`)

Spec table covers every registry building id; every building gets ≥ 1 motion;
name-pattern classifier rules; deterministic sine/spin math and entity phase
offset; rest-transform restore on `unregister`/`reset`; inactive entities hold
rest and resume; freed child nodes and freed roots are pruned safely; mill four
sails each net +0.55 rad/s around Z and `CapPennant` sways; house chimney smoke
(4 puffs) + swaying lantern (9 meshes) decorator, bounds check; stone wall
fallback pennant + flame and campfire flame/ember motifs; `decorate()` is
idempotent and preserves root names.

### Integration coverage (`test_building_animations.gd`)

Runs the real `res://scenes/match/skirmish_match.tscn` (`SkirmishMatch` +
`SkirmishWorld` + `SkirmishAnimationController`, AI off, explicit `advance`):
constructed home building registered and active; town-center banner sways with
`sway_z` meta and beacon flame pulses; constructed mill `Sail0..3` rotate
+0.55 rad/s × 0.5 s = 0.275 rad; unfinished workshop site is inactive and has
zero motion (and animator never touches the squashed VisualRoot), then spins
its `Cogwheel` after `advance_construction`; culling via
`set_visibility_provider` and `mill.visible = false` freeze then resume motion;
destroying the mill unregisters it and restores factory rest; `detach_all` +
`configure` re-registers.

### Commands run

```bash
# New unit suite
SUITES="res://tests/unit/test_building_ambient_animator.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  -s /tmp/opencode/run_suite.gd
# -> SUITES: 11 tests, 0 failed

# New integration suite
SUITES="res://tests/integration/test_building_animations.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  -s /tmp/opencode/run_suite.gd
# -> SUITES: 1 tests, 0 failed

# All related suites
SUITES="res://tests/unit/test_content_models.gd,res://tests/unit/test_building_grounding.gd,res://tests/integration/test_skirmish_animations.gd,res://tests/integration/test_skirmish_match_animations.gd,res://tests/unit/test_procedural_animation_binder.gd,res://tests/unit/test_rubble_visual.gd,res://tests/unit/test_team_colors.gd,res://tests/unit/test_building_ambient_animator.gd,res://tests/integration/test_building_animations.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  -s /tmp/opencode/run_suite.gd
# -> SUITES: 56 tests, 0 failed

# Import + hygiene (last)
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import
SUITES="res://tests/unit/test_code_hygiene.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  -s /tmp/opencode/run_suite.gd
```

## Rendered proof shots (`/tmp/opencode/building_anim/`)

Rendered in Godot 4.8 (OpenGL 4.6, AMD RX 7900 XT, `DISPLAY=:2`, 1600×900) by
`/tmp/opencode/building_anim/render_building_anim.gd` (temporary script, not in
repo):

- `mill_t0.png` / `mill_t1.png` / `contact_mill_t0_t1.png` — mill at t = 0 and
  t = 1.6 s: sails rotated, cap pennant swaying.
- `town_center_t0/t1.png`, `house_t0/t1.png`, `campfire_t0/t1.png`,
  `forgehold_t0/t1.png`, `monastery_t0/t1.png`,
  `dawnspire_sanctum_t0/t1.png`, `stone_wall_t0/t1.png`,
  `healing_shrine_t0/t1.png` + `contact_pairs_t0_t1.png` — before/after pairs
  for decorated buildings (mill, town-center beacon, house smoke + lantern,
  campfire flames/embers, forgehold forge flame + chimney smoke, monastery
  gable bell, dawnspire floating crystal, stone-wall pennant + parapet flame,
  healing-shrine hanging lantern).
- `hero_<slug>.png` (16 shots) + `contact_heroes_a.png` /
  `contact_heroes_b.png` — one labeled beauty shot for mill, town center,
  forgehold, monastery, dawnspire sanctum, bazaar, house, campfire, stone wall,
  healing shrine, shipyard, workshop, blacksmith, field, grand bastion,
  barracks.

## Known limitations

- Ambient motion is purely cosmetic and purely local (deterministic from entity
  id + presentation clock); it is not replicated and never feeds gameplay.
- Unfinished construction sites, hidden buildings, culled buildings, and dead
  entities hold their factory rest pose by design.
- Decorator props use fixed neutral materials (no team tint) to avoid touching
  materials after `TeamColorApplier` has run; only factory team-colored nodes
  keep team color.
- Name-pattern classification is heuristic for auto-named meshes; buildings
  with too few recognizable group names rely on position matches, decorator
  specs, or the generic fallback pennant.
- Visual verification is limited to offline single-model render shots; no live
  multiplayer session was recorded.
