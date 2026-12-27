# Hero Ballistics — Exact Crosshair Arcing Shots

Follow-up to `docs/integration/hero_ranged_attack.md` and
`docs/integration/hero_ranged_ui.md` (2026-12-28). Presentation-side plus
authoritative service/rules; no gameplay data files or HUD scripts were changed.

## Goal

Ranged hero shots (`arrow`, `bolt`, `dagger`, `javelin`) follow a real gravity
parabola driven by the aim point, never exceed the hero's horizontal weapon
range, and land at the exact world point under the camera-centre reticle. An
enemy whose body volume contains that point is damaged on arrival; ground,
water, walls, friendly units, misses and clamped shots land on the same point
with no damage.

## Aim math (presentation: `HeroRangedAimSolver`)

`scripts/presentation/heroes/hero_ranged_aim_solver.gd` is pure/read-only and
returns a full-shaped info dict for the controller:

1. Cast the active `Camera3D` centre ray (`-basis.z` from `global_position`, max
   200 m) and keep the nearest hit among:
   - physics ray on `CollisionLayers.WORLD` (terrain trimesh, rocks, tree bodies),
   - water plane when `has_water()` and `is_water_position(x, z, 0.0)`,
   - analytic terrain fallback `map.get_ground_height(Vector3(x, 0, z))` when
     physics returns no hit (0.6 m march + 16-step bisection),
   - visible selectables from `world.get_selectables()` using the shared hit
     volumes below. Own hero (`entity == hero` or same `entity_id`) is excluded;
     fog-hidden entities are skipped through `is_entity_visible_to`.
2. `crosshair_point` is the raw ray hit. Horizontal distance `d_hit` is measured
   from `hero.global_position` to that point.
   - `d_hit in [0.5, ranged_range]`: `aim_point = crosshair_point`.
   - `d_hit > ranged_range`: clamped. When the ray hit a point, the aim point is
     `hero_pos + (crosshair_point - hero_pos) * (ranged_range / d_hit)` (the
     same rounding the service applies). When the ray hit nothing (sky/horizon),
     the landing point is the ground/water surface at `ranged_range` along the
     camera's horizontal direction.
   - `d_hit < 0.5`: minimum-distance clamp to the surface 0.5 m ahead (not
     reported as range-clamped).
3. Relation classes: `hostile`, `friendly`, `neutral` (resources/neutral), or
   the surface kind (`world`/`ground`/`water`). State:
   - `target` when the raw hit is a visible hostile entity within range and the
     point lies in its hit volume (`target_entity_id`, `target_name`,
     `target_in_range = true`);
   - `clamped` when range-clamped (never reports target lock/target-in-range);
   - `neutral` otherwise (ground, wall, water, friendly).
4. The info dict exposes `aim_point`, `aim_direction` (hero→aim_point
   displacement in metres), `aim_distance`, `max_range`, `clamped`, `in_range`,
   `target_entity_id`, `target_name`, `target_in_range`, `hit_kind`,
   `hit_entity_id`, `hit_relation`, `state`, `mounted`, `shot_origin`,
   `launch_velocity`, `gravity`, `launch_angle_degrees`, `arc_height`,
   `travel_time`, plus the exact-intent pair `raw_aim_direction` /
   `raw_aim_distance` (unclamped hero→raw-crosshair displacement and horizontal
   distance; for a sky clamp a synthetic collinear far point so the service
   reproduces the clamped ground point exactly).

Controller (`hero_third_person_controller.gd`) getters:
`get_ranged_aim_info()`, `get_ranged_aim_point()`, `get_ranged_aim_distance()`,
`get_ranged_max_range()`, `get_ranged_target_id()`, `get_ranged_target_name()`,
`is_ranged_target_in_range()`, `is_ranged_aim_clamped()`,
`is_ranged_aim_valid()`. `perform_ranged_attack()` refreshes the aim, sends
`raw_aim_direction` and `raw_aim_distance` to
`world.request_hero_ranged_attack(player, hero, aim_direction, aim_distance)`
and emits `ranged_shot_fired(result)` plus `attack_performed(target_id)`.

### Exact-intent protocol (no world signature change)

`aim_direction` is either the legacy flat unit direction (old 3-arg calls) or
the hero→aim-point displacement in metres with `aim_distance` equal to its XZ
length. `SkirmishHeroRangedRules.is_exact_aim_intent` detects the exact form
when the planar vector length matches `aim_distance` within
`max(0.05 m, 1%)` and both are finite/positive. `reconstruct_aim_point` rebuilds
the point and clamps horizontal distance to `ranged_range` while preserving the
vertical slope. The range-clamped flag is true when the raw requested distance
exceeds `ranged_range + 0.001`.

For a clamped shot the controller sends the raw (already beyond-range)
intent, so the service reconstructs the identical clamped point and reports
`clamped_range = true`. The on-screen marker uses the controller's clamped
`aim_point`, which equals the shot's `to` / `impact_point`.

### Shared hit volumes

Units use vertical cylinders (`radius = max(get_selection_radius(), 0.25)`,
height `UNIT_HIT_HEIGHT = 2.0 m`); buildings use oriented boxes from
`get_footprint_half_extents()` (or footprint radius), yaw = `rotation.y`,
height `BUILDING_HIT_HEIGHT = 4.5 m`; resource nodes use cylinders (radius from
`get_selection_radius() * 0.8`, height `RESOURCE_HIT_HEIGHT = 3.0 m`, sheep
1.1 m). `ray_volume_distance` is used for the camera ray; `point_in_volume`
with `HIT_VOLUME_TOLERANCE = 0.05 m` is used for exact target selection.
`select_crosshair_target` picks the hostile volume containing the point
(smallest horizontal distance to volume base, then lowest entity id).

## Ballistic launch solver (`SkirmishHeroRangedRules`)

Constants: `ARROW_GRAVITY = 14.0 m/s²`, `HIGH_ARC_ELEVATION_DEGREES = 38.0`,
`MUZZLE_HEIGHT = 1.25 m`, `MOUNTED_MUZZLE_HEIGHT = 2.1 m`,
`MUZZLE_FORWARD_OFFSET = 0.6 m`. Launch speed is the data-driven
`HeroDefinition.ranged_projectile_speed` (for example Aurelith Dawnmarshal:
speed 30 m/s, range 17 m, damage 19, javelin).

`get_shot_origin(hero_pos, aim, mounted)` places the bow/muzzle 0.6 m forward
along flat aim at +1.25 m on foot or +2.1 m mounted. Given `from`, `to`,
`speed`, `gravity`:

- horizontal distance `x = |to.xz - from.xz|`, height delta `h = to.y - from.y`;
- low-arc flight time squared `t² = (v² - g h - sqrt(v⁴ - 2 g h v² - g² x²)) / (0.5 g²)`;
  high arc uses `+ sqrt(...)` (selected when the chord elevation is at least
  38°, i.e. aiming steeply upward);
- `vx = dx / t`, `vz = dz / t`, `vy = (h + 0.5 g t²) / t`;
  `t` is the smaller root normally and the larger root for high arc;
- `launch_angle_degrees = degrees(atan2(vy, horizontal_speed))`,
  `arc_height = g t² / 8` (maximum lift above the chord at mid-flight),
  `apex_height = vy² / (2 g)` (above launch when `vy > 0`).

`solve_ballistic_launch(from, to, speed, gravity = ARROW_GRAVITY,
prefer_high_arc = false)` returns a full-shaped dictionary:
`valid`, `reason` (`&""`, `&"invalid"`, `&"unreachable"`), `launch_velocity`,
`launch_angle_degrees`, `travel_time`, `arc_height`, `apex_height`, `gravity`,
`from`, `to`, `horizontal_distance`. `compute_ballistic_position(from, v, g, t)`
returns `from + v t + (0, -0.5 g t², 0)` and
`compute_ballistic_velocity(v, g, t)` returns `v + (0, -g t, 0)`; both coerce
non-finite/negative `t` to 0 and non-finite gravity to `ARROW_GRAVITY`.
Invalid speeds/gravity/NaN inputs are rejected. Zero-length shots are valid
instant hits. At the shipped speeds/ranges (13–26 m, 26–48 m/s) every in-range
flat shot is reachable, so the solver's `unreachable` path is a defensive
guard. If a custom definition were unreachable, `HeroRangedAttackService`
bisects along the shot line to the largest reachable distance, clears the
target, marks `clamped_range = true`, and lands there as a ground miss.

Service request flow (`hero_ranged_attack_service.gd::request_fire`):

- validates match live, owned live hero, ranged profile, cooldown and finite
  horizontal aim exactly as before;
- exact intent: reconstructs the clamped `impact_point`, sets
  `clamped_range`, selects a hostile only if its hit volume contains that exact
  point and it is within range + 0.001 (fog-visible only);
- legacy flat intent: line-target selection (`select_line_target`, the former
  cone replaced by strict body-disc intersection of the aim ray) or miss at
  `aim_distance`/range; this keeps world's 4-arg siege pre-check and old calls
  working;
- solves the launch; if unreachable applies the reachable clamp described above;
- spends cooldown, turns the hero yaw toward flat aim, stores and emits the
  shot.

Shot/result fields added (all exposed on the public shot and `request_fire`
result; failure results are full-shaped with zero/false defaults):
`from`, `to`, `aim_point`, `impact_point`, `aim_distance`, `max_range`,
`launch_velocity`, `gravity`, `launch_angle_degrees`, `arc_height`,
`apex_height`, `travel_time`, `speed`, `target_name`, `hit`, `hit_kind`,
`clamped_range`, `exact_aim`, `intent_direction` (shot only), `applied_damage`
(shot), plus existing `shot_id`, `owner_player_id`, `hero_entity_id`,
`projectile_kind`, `kind`, `damage`, `damage_type`, `target_entity_id`.

Arrival policy (`tick` -> `_resolve_shot`): elapsed advances by server delta;
when `elapsed >= travel_time` the shot resolves exactly once at `to`. Damage is
applied only when the stored target still exists, is hostile, alive, match is
live, the landing point lies in the target's hit volume with tolerance
`TARGET_IMPACT_TOLERANCE = 0.45 m`, and the world combat pipeline accepts it
(siege-only buildings still refuse non-siege damage). A target killed,
despawned, converted, or moved off the landing point before impact turns the
shot into a miss (`hit = false`, `applied_damage = 0`). Friendly units and
world surfaces are never in the hostile set, so they never take damage.

## Reticle, overlay and FX

- `HeroAimMarker` (`scripts/presentation/heroes/hero_aim_marker.gd`) is a small
  `Control` ring with diagonal ticks drawn at the world-projected `aim_point`:
  gold `neutral`, red-orange `target`, dim blue-grey `clamped` with a horizontal
  lock bar. It is created in `HeroModeOverlay` as `AimMarker`, sits in
  `_hero_root`, ignores mouse input and is hidden when not aiming, when the
  hero HUD is hidden, or in RTS view. `HeroAimMarker.format_readout` formats
  `"12.4 / 17 m  ·  arc 3.2°"`, `"<Target>  ·  9.7 / 17 m  ·  arc -3.3°"` or
  `"Max range 17 m  ·  arc 19.1°"`.
- Overlay getters: `get_ranged_aim_readout_text()`,
  `is_ranged_aim_marker_visible()`, `get_ranged_aim_marker_state()`,
  `get_ranged_aim_marker_screen_position()`. The readout label (`AimReadout`)
  has a dark outline for HUD readability. The aim chip and readout were moved
  to the right of the reticle (`AimChip` offsets 58..282, `-14..14`; readout
  `48..448`, `17..39`, left aligned) so the centre flight path is not covered
  by UI. Existing amber crosshair, aim chip text, `Range %d m · <kind> ·
  Ready|Reloading` status line, `Hit for N` / `Missed.` toasts and gold/muted
  crosshair flash are unchanged.
- `HeroRangedProjectileFx` consumes `from`, `to`, `launch_velocity`, `gravity`,
  `travel_time` and follows the identical parabola each `advance(delta)`
  (fallback to the legacy arc formula when `launch_velocity`/`gravity` are
  absent, so old shots/tests still work). The pooled visual is positioned with
  `compute_ballistic_position(from, v, g, elapsed)` and oriented along
  `compute_ballistic_velocity(v, g, elapsed)` (mesh nose is -Z; near-vertical
  guard skips `look_at`). Trails fade with progress; on arrival the slot is
  hidden and returned to the pool and a pooled impact flash spawns at `to`
  (hit gold / miss muted, duration 0.28 s, sphere radius 0.32 m, scale
  0.55→1.9). Test getters: `get_active_visual_position(shot_id)`,
  `get_active_visual_forward(shot_id)`, `get_last_impact_position()`,
  `get_last_impact_hit()`, `has_active_impact()`.

## World hook note (read-only; suggested lead patch)

`skirmish_world.gd::request_hero_ranged_attack` (~L7880) performs the siege
pre-check before delegating: it flattens the aim with
`sanitize_aim_direction(aim_direction)` and calls the 4-argument
`_hero_ranged_service._select_target(player_id, hero, hero.global_position,
sanitized_aim, hero_def)`. Because the sanitized direction has already lost
the exact reticle distance and raw displacement, the pre-check uses the legacy
line-target path. Aiming directly at a siege-only wall under the exact reticle
still returns `needs_siege` without spending cooldown (covered by the new
test), but a siege wall that lies further along the same horizontal line behind
a non-siege reticle point could produce a false `needs_siege`. Recommended
one-line world update (backward compatible; `_select_target` accepts the
optional sixth argument and sanitizes legacy vectors internally):

```gdscript
var target_id: int = _hero_ranged_service._select_target(
	player_id, hero, hero.global_position, aim_direction, hero_def, aim_distance
)
```

`request_fire(player_id, hero_entity_id, aim_direction, aim_distance)` already
receives the world's raw arguments unchanged.

## Scope / files

- `scripts/domain/heroes/skirmish_hero_ranged_rules.gd` — exact-intent helpers,
  ballistics solver/parabola/tangent, range clamp, hit volumes and strict line
  target helper, mounted origin.
- `scripts/application/services/hero_ranged_attack_service.gd` — exact
  crosshair targeting, ballistic shot fields, reachable clamp, arrival
  near-landing policy, mounted muzzle, strict `_select_target`.
- `scripts/presentation/heroes/hero_ranged_aim_solver.gd` (new) — camera ray
  crosshair solver and range clamp.
- `scripts/presentation/heroes/hero_aim_marker.gd` (new) — projected marker
  control and readout formatter.
- `scripts/presentation/heroes/hero_ranged_projectile_fx.gd` and
  `hero_ranged_fx_factory.gd` — parabola flight/tangent, impact getters,
  larger impact flash.
- `scripts/presentation/skirmish/hero_camera_occlusion_math.gd` (new, extracted
  unchanged helper) and `scripts/presentation/skirmish/hero_third_person_controller.gd`
  — aim refresh/getters, exact-intent submission, size budget.
- `scripts/presentation/skirmish/hero_mode_overlay.gd` — marker/readout
  lifecycle and layout.
- Tests: `tests/unit/test_hero_ballistics.gd` (new 8 tests),
  `tests/integration/test_hero_crosshair_shot.gd` (new 6 tests),
  updated `tests/integration/test_hero_ranged_attack.gd` (exact crosshair
  targeting, reconciled building damage expectation and recall-era hero check).

## Test results

See final report for exact batch logs; targeted suites (headless):

- `tests/unit/test_hero_ballistics.gd` — 8/8 PASS
- `tests/unit/test_hero_ranged_rules.gd` — 11/11 PASS
- `tests/integration/test_hero_ranged_attack.gd` — 8/8 PASS
- `tests/integration/test_hero_crosshair_shot.gd` — 6/6 PASS
- `tests/integration/test_hero_mode.gd` — 10/10 PASS
- `tests/integration/test_hero_camera.gd` — 8/8 PASS
- `tests/integration/test_hero_skills_presentation.gd` — 5/5 PASS;
  `test_hero_mount_animation.gd` — 3/3 PASS;
  `test_wall_siege_only.gd` — 5/6 (the hero ranged `needs_siege` test passes;
  unrelated `test_mixed_selection_filters_to_siege_only_and_orders_them` fails
  in the world attack-task simulation, file not touched);
  `tests/unit/test_ui_copy_hygiene.gd` — 2/3 (unrelated pre-existing ellipsis in
  `scripts/presentation/match/network_match_hud.gd:286`).
  Combined batch log: `/tmp/opencode/ballistics_batch1.log` (**68 tests, 2
  failed, both unrelated files**).
- `tests/unit/test_code_hygiene.gd` — run last after all other checks: 3/4;
  our files pass public typing, discovery and debug-marker checks and stay
  inside the 1000-line budget (controller 995, overlay 998); the size check
  fails on unrelated `network_skirmish_match.gd` (1032) and
  `skirmish_lobby.gd` (1014). Log: `/tmp/opencode/hygiene_ballistics_final.log`.
- `--headless --import` exit 0 (`/tmp/opencode/ballistics_import_final.log`);
  content validator `PASSED (0 errors, 0 warnings, 16 info)` with no data files
  changed (`/tmp/opencode/content_val_ballistics_final.log`).

New coverage highlights: near/mid/max exact impacts, arc height/tangent,
elevated vs flat launch, high-arc preference, unreachable/invalid guards,
determinism, exact-intent round trip/clamp, cylinder/box ray+point tests,
off-reticle enemy ignored, ground/friendly/clamped shots exact landing,
beyond-range enemy undamaged, target death/movement before impact, mounted
higher muzzle, siege-only `needs_siege` without cooldown, camera ray crosshair
== shot `to`, marker projection/state/readout, FX position/tangent at sampled
times matching the service parabola, mid-arc lift, impact at exact point, hit
toast/flash, clamped state/`"Max range 17 m"` and hidden marker on release/RTS.

## Rendered shots

`/tmp/opencode/hero_ballistics/` (1600×900, DISPLAY=:2,
`/tmp/opencode/hero_ballistics_shot.gd`, inspected):

- `01_reticle_ground_neutral.png` — hero-mode neutral gold marker at the
  crosshair, readout `10.3 / 17 m · arc -3.6°`.
- `02_reticle_enemy_locked.png` — Militia placed at the reticle point (staged
  for the shot, world physics disabled), red-orange target lock, readout
  `Militia · 9.7 / 17 m · arc -3.3°`.
- `03_flight_f0.png`, `03_flight_f1.png`, `03_flight_f2.png` — full frames at
  t = 22%, 46%, 72% of the 0.304 s flight; logged FX vs parabola error 0.0000.
- `04_flight_contact_sheet.png` — 2×2 (3 flight frames + impact), each cell a
  cropped 520×292 → 800×450 zoom around the arrow/impact; arrow and trail are
  readable, bottom-right shows red health bar, impact glow, hit toast.
- `05_impact_at_marker.png` — impact at the exact target marker, `Hit for 19`
  toast, Reloading status, enemy health bar reduced.
- `06_out_of_range_clamped.png` — looking toward the horizon: dim blue-grey
  locked marker, readout `Max range 17 m · arc 19.1°`, marker state `clamped`.

## Known limitations

1. World siege pre-check still uses the sanitized 4-argument target call; see
   the suggested world patch above for exact reticle pre-check distance.
2. Controller range-clamp with no ray hit uses the ground/water surface at the
   range edge; the marker/landing are at that clamped point, not literally on
   the sky ray. With a hit beyond range, the clamped point lies on the
   hero→raw-crosshair line (slope preserved), which is the point the service
   reconstructs; it is not on the camera ray beyond the range edge.
3. The camera ray tests entity volumes analytically (units/buildings have no
   physics colliders by design); physics colliders are queried only for
   `WORLD` layer geometry. An arrow can pass over an enemy not under the
   reticle without hitting it (intended exact-crosshair behaviour).
4. Target impact tolerance 0.45 m means a target that shifts less than ~0.45 m
   from the landing point can still be hit; larger movement, death or
   despawn turns the shot into a miss. No friendly fire, no surface decals.
5. `HeroRangedAimSolver` runs one physics ray plus analytic checks per frame
   while RMB aim is held; fine for a single local hero, not a server path.
6. The hero-mode movement/camera staging in the rendered script does not change
   gameplay rules: world physics is off, the enemy is spawned at the reticle
   for the lock shot, and service/FX are stepped deterministically for frames;
   `test_hero_crosshair_shot.gd` exercises the same flow through normal
   `world.advance` in headless integration tests.
