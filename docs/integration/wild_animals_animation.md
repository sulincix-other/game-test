# Wild Animals Animation — Deer & Boar Threat/Flee/Charge Presentation

Turkish request: **"domuz geyik vb hayvanlara hareket ekle. aoe2dekine benzer
mekanik olsun."** (add movement to boar/deer-like animals; make it feel like
Age of Empires II wild animals).

This change is **presentation only**. It adds deterministic procedural pose
drivers for deer and boar resource models plus controller wiring so their
authoritative behaviour (graze, walk, alert, flee, charge, attack, return,
death) is visible on screen. No entity transform, health, resource total, order,
cooldown, match timer or world rule is written by any script or test added here.
The authoritative behaviour lives in `resource_node_entity.gd` /
`skirmish_world.gd` (`DeerBehavior` / `BoarBehavior`); this layer only reads it
through defensive `has_method` getters and also derives movement from position
deltas, so it works with the landed getters below and degrades gracefully if a
getter is unavailable.

## Files

| File | Change |
|---|---|
| `scripts/presentation/animation/wild_animal_animator.gd` (new) | `WildAnimalAnimator` (`RefCounted`, 726 lines): pure procedural pose driver for the pivoted deer/boar models. |
| `scripts/presentation/animation/wild_animal_tracker.gd` (new) | `WildAnimalTracker` (`RefCounted`, 533 lines): owns wild-only records, model bind/rebind on `visual_rebuilt`, movement/yaw/attack/hit polling, culling baselines and per-tick advance. Kept separate from the controller so the controller stays under the 1000-line budget. |
| `scripts/presentation/content/frontier_structure_factory.gd` | `_build_deer()` / `_build_boar()` only: primitive meshes re-parented under `body`, `head`, `tail` and hip-pivoted `leg_fl/leg_fr/leg_rl/leg_rr` groups. Same sphere/box/prism/cylinder/torus counts (`deer` 46 meshes, `boar` 41 meshes), same materials, same authored rest transforms and AABB. |
| `scripts/presentation/animation/skirmish_animation_controller.gd` | Delegates wild nodes to `WildAnimalTracker`: refresh/discover from selectables + resource nodes, `entity_removed` retire, `harvest_strike` flinch hook, culling provider propagation, `_advance_animals()` wild pass, detach. Adds `get_wild_animal_animator_for(entity_id)` and `get_tracked_wild_animal_count()`. `get_sheep_animator_for()`, `get_tracked_animal_count()` (sheep only), `get_tracked_count()` (units/buildings only) keep their existing semantics. |
| `tests/unit/test_wild_animal_animator.gd` (new) | 11 deterministic animator/model tests. |
| `tests/integration/test_wild_animals_presentation.gd` (new) | 7 controller/tracker integration tests using real `ResourceNodeEntity` nodes (real deer flee and real boar gore ticks), a stub world and scripted behaviour getters. |

## Animator contract (`WildAnimalAnimator`)

- `bind(visual_root: Node3D, seed_value: int, kind: StringName = &"") -> bool`
  finds `body`, `head`, four legs (`leg_fl/fr/rl/rr`, also accepts
  `QuadLeg*` aliases) and optional `tail` anywhere under `visual_root` (model
  root or `VisualRoot`). Kind is explicit or inferred from the model/entity
  name (`deer`/`boar`); non-wild models return `false`. Authored pivot
  transforms are cached in metadata on first bind so rest poses survive
  rebinds. `reset_pose()` restores the exact rest pose; `unbind()` drops node
  references safely.
- `advance(delta: float, mode: StringName, moving: bool = false, speed_ratio: float = 0.0, yaw_delta: float = 0.0)`
  is the single clock. Invalid/negative/NaN deltas do nothing; NaN/Inf speed
  ratios clamp to 0; yaw deltas clamp to ±0.5 rad. Every pose channel is
  exponentially blended (`POSE_RATE = 13/s`, `alpha = 1 - exp(-rate * step)`)
  so mode changes never snap.
- `trigger_attack()` starts a 0.42 s lunge/tusk-swing envelope; entering
  `attack` mode or staying in it also auto-pulses every `ATTACK_CYCLE = 1.4 s`
  when no external pulse counter is exposed. `trigger_hit()` starts a 0.24 s
  flinch envelope.
- Locomotion stride phase only advances while `moving` and `speed_ratio > 0`:
  `phase += step * TAU * cadence * effective_ratio` (deer walk 1.45 Hz / flee
  1.9 Hz, boar walk 1.15 Hz / charge 1.55 Hz; effective ratio clamped
  0.25..2.5; swing amplitude scales with speed). Diagonal pairs are exact:
  `leg_fl == leg_rr`, `leg_fr == leg_rl`, `leg_fl == -leg_fr`. `moving=false`
  or ratio 0 freezes the phase and lets the legs blend back to rest.
- `get_pivot_snapshot()` returns mode/kind/stride phase/speed ratio/moving/
  attack/hit/turn lean and all 15 pose channels for diagnostics and tests;
  every channel stays finite under hostile inputs.
- Modes (StringName): `graze` (also bool aliases `idle`, `snuffle`, `root`),
  `walk`, `alert`, `flee`, `charge`, `attack`, `return`, `carried`, `carcass`
  / `dead`; unknown modes rest at the authored pose. `carried`, `carcass`,
  `dead` and unknowns freeze stride and rest all pivots.

| Kind | Pose highlights |
|---|---|
| Deer `graze` | Head lowered (`+head_pitch ≈ 0.86`), peck/nibble oscillation, look-around yaw window (4.0–6.9 s of a 9 s cycle), gentle body bob/sway, ear and tail flicks. |
| Deer `walk` | Moderate diagonal gait (`swing 0.48`), level head, body bob/roll. |
| Deer `alert` | Head high (`-0.28 rad`), lifted neck, tense backward lean, braced legs with shiver, flicking tail. |
| Deer `flee` | Large bounding swing (`0.95`), body pitched forward (`+0.13` + bounce), head stretched forward, faster cadence. |
| Boar `graze`/`idle` | Low rooting head (`+0.34` + bob), body sway, tail flick. |
| Boar `walk` | Stocky slow diagonal gait (`swing 0.34`), head slightly low. |
| Boar `alert` | Tense forward stance, body shake, front-right paw lift without gait. |
| Boar `charge`/`flee` | Lowered head/tusks forward (`+0.44`+), strong forward lean, fast heavy gait (`swing 0.62`), body shake and bounce. |
| Boar `attack` | Short forward lunge (`body_z +0.18`), head/tusk swing, leaning legs; decays back to the mode pose. |
| Boar `return` | Calmer lowered lean, slower walk gait, head lifted from charge. |

Turning: while moving, `yaw_delta` (wrapped heading change from gameplay
rotation or `get_behavior_yaw()`) feeds a smoothed `turn_lean` that adds a
bounded body bank/yaw so the model leans into turns without the controller
ever writing the root transform.

## Tracked behaviour API (used, optional and defaults)

`WildAnimalTracker` reads only through human-readable getters:

| Getter | Status | Use |
|---|---|---|
| `get_entity_kind() == &"resource_node"`, `get_resource_kind() in [&"deer", &"boar"]` | Present | Identify wild nodes (sheep stays in the controller's sheep records). |
| `get_behavior_mode() -> StringName` | Present | Drives animator mode directly: deer `graze/walk/alert/flee`, boar `graze/walk/charge/attack/return`, `carcass` when dead. `carcass`/`carried`/dead are also derived from `is_carcass()`, `is_carried()`, `is_alive()` first. |
| `was_moving_this_tick() -> bool` | Present (set by deer/boar ticks) | Combined with a position-delta detector (`> 0.0005 m`, teleports `> 3 m` ignored) and a 0.22 s movement hold to bridge world ticks between render frames. |
| `get_behavior_speed_ratio() -> float` | Present (0 idle, 1 walk, up to 2.5 flee/charge/return) | Preferred stride ratio when `> 0`. |
| `get_behavior_speed() -> float` | Present; also optional fallback | Used for ratio = speed / base walk speed (deer 0.85, boar 0.65 m/s, matching `DeerBehavior`/`BoarBehavior.WALK_SPEED`) only when the ratio getter returns 0. |
| `get_behavior_yaw() -> float` | Optional (`has_method`) | Fallback yaw source; otherwise `entity.rotation.y` (the entity already writes its authoritative yaw). |
| `get_attack_pulse_count() -> int` | Present on `ResourceNodeEntity` (boar gore counter) | First entry in the polled list. While no source is selected every available getter is sampled each tick (baseline first, then edges); the tracker locks onto the first getter that actually reports a rising value and triggers `trigger_attack()`. This lets defensive/optional getters still work on subclasses that inherit the real counter (always 0). Additional optional names polled: `get_attack_serial`, `get_attack_count`, `get_attack_sequence`, `get_behavior_attack_serial`, `get_boar_attack_serial`, `get_attack_pulse_serial`, `get_attack_event_count`, `get_behavior_attack_count`, `get_attack_pulse`, `has_attack_pulse`, `get_behavior_attack_pulse`. Numeric values trigger only on a rise (falling countdown timers are ignored); bools trigger on a `false -> true` edge. Hidden ticks clear the watch, so changed values never replay as a pulse on reveal. Without any getter, `attack` mode auto-pulses every 1.4 s. |
| `get_health()`, harvest strike signal | Present | Health drop or `harvest_strike` for the node triggers `trigger_hit()` (non-lethal flinch only). |
| `visual_rebuilt` signal, `get_visual_root()` | Present | Rebinds on model swap (including live rebuilds); carcass swaps yield a pivotless fallback model, so bind fails and the animator stays unbound/driven as `carcass` (static). |

**Defensive fallback if `get_behavior_mode()` ever returns the generic `idle`
placeholder:** a deer that actually moved this tick maps to `flee` (default
ratio 1.6); a moving boar maps to `charge` when the speed hint exceeds 2.0,
otherwise `walk`; stationary deer/boar map to `graze` (rooting for boar). With
the landed behaviour getters this fallback is normally bypassed; it exists so
the presentation layer keeps working against older/partial entity versions.

## Test & validation results

| Command | Result |
|---|---|
| `SUITES=res://tests/unit/test_wild_animal_animator.gd` | 11/11 PASS (pivot/rest/mesh/AABB preservation, seeds/determinism, diagonal gait pairs, zero-move stop, cadence scaling, pose differences, attack/hit pulses and auto-cycle, carcass/carried/unknown static, smooth blending, turn lean bounds, frame-rate independence and NaN/Inf safety). |
| `SUITES=res://tests/integration/test_wild_animals_presentation.gd` | 7/7 PASS (deer/boar alongside sheep with unchanged sheep counts, real `ResourceNodeEntity` deer alert → flee ticks → flee gait → graze rest → head-down graze cycle, real boar melee gore pulse → attack lunge, scripted boar charge/alert/attack/return/pulse/hit/carcass, bool + falling-countdown pulse handling, alive rebuild rebind + removal/free cleanup, visibility culling baselines). |
| Both new suites plus `test_sheep_animator.gd` + `test_walk_animation.gd` + `test_cavalry_gait.gd` + `test_skirmish_animations.gd` + `test_sheep_presentation.gd` (one run) | **54/54 PASS** (`/tmp/opencode/wild_anim_final.log`). |
| `test_content_models.gd` | 16 PASS, 4 pre-existing unrelated failures (gate key count 121 vs 125, building footprint contract, gallery missing gate exhibits, `test_model_dimensions_and_distinct_silhouettes`); `test_frontier_buildings_and_resources_have_readable_features` PASSES (deer/boar rest silhouettes and bounds unchanged). |
| `tools/run_content_validation.gd` | 1 pre-existing unrelated error (`map_point_outside_ground` for `data/maps/test_valley.tres`); 197 resources loaded, 0 warnings/other errors. |
| `test_code_hygiene.gd` (run last) | **4/4 PASS** (`/tmp/opencode/wild_anim_code_hygiene.log`): full typing, size budget (`wild_animal_animator.gd` 726, `wild_animal_tracker.gd` 533, `skirmish_animation_controller.gd` 951 lines), discoverability, no markers. |

## Visual verification

1600×900 software-rendered captures (real factory models driven through
`ResourceNodeEntity` + `SkirmishAnimationController` + `WildAnimalAnimator`,
re-captured against the final code with `/tmp/opencode/wild_animals_capture.gd`
and assembled with `/tmp/opencode/wild_animals_sheets.py`) live in
`/tmp/opencode/wild_animals_anim/`:

- `frames/<tag>_f<0..5>.png` — 6-frame sequences plus `deer_rest.png` /
  `boar_rest.png` rest references.
- `contact_deer.png`, `contact_boar.png` — rows: rest, graze/idle, walk, alert,
  flee/charge, attack, return.
- `strip_deer_graze.png`, `strip_deer_walk.png`, `strip_deer_flee.png`,
  `strip_boar_idle.png`, `strip_boar_charge.png`, `strip_boar_attack.png` —
  larger 3×2 strips for the requested key modes.

Inspection confirmed: rest silhouettes/antlers/tusks unchanged; deer graze
lowers the head to the grass with tail/ear motion; deer walk swaps diagonal
pairs under a level head; deer flee bounds with large alternating legs, forward
pitch and stretched neck; boar idles rooting low; boar charge drops the tusks
and leans forward with heavy gait; boar attack shows a short forward lunge that
decays; no limbs detach from hips and no NaN/exploded pivots appear.

## Limitations / next step

- The authoritative behaviour (`resource_node_entity.gd` / `skirmish_world.gd`
  / `DeerBehavior` / `BoarBehavior`) landed while this work was in progress;
  the tracker consumes its `get_behavior_mode()`, `get_behavior_speed_ratio()`,
  `get_behavior_speed()`, `was_moving_this_tick()` and
  `get_attack_pulse_count()` directly. If that task renames a getter, add it
  to `ATTACK_SERIAL_METHODS` (or return `attack` mode, which already
  auto-pulses).
- `test_content_models.gd` and `tools/run_content_validation.gd` each still
  report one or more failures owned by other concurrent tasks (see table);
  none touch wild animal models, tests, or data. Full live desktop match
  rendering with real `SkirmishWorld` wild behaviour was exercised through the
  headless integration tests plus the capture stage (real controller +
  `ResourceNodeEntity`), not a manually played match.
- Live deer/boar motion in a full `SkirmishWorld` match was exercised through
  the unit-level `advance_behavior` path; full world desktop rendering under a
  live match was not re-run beyond the headless suites and capture stage.
