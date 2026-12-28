# Wild Animals — AoE2-style Deer & Boar Movement

Turkish request: **"domuz geyik vb hayvanlara hareket ekle. aoe2dekine benzer
mekanik olsun."** Wild deer and boar now move, react, flee, herd-startle,
enrage, chase and return like Age of Empires II huntables. Sheep behavior is
unchanged. All simulation state is server-authoritative and deterministic;
presentation only reads it (see `wild_animals_animation.md`).

## Architecture

| File | Role |
|---|---|
| `scripts/domain/economy/deer_behavior.gd` (`DeerBehavior`) | Pure deterministic deer state machine: graze / walk / alert / flee, threat memory, herd startle hook, flee leash + settle-at-new-home. All deer tuning constants live here. |
| `scripts/domain/economy/boar_behavior.gd` (`BoarBehavior`) | Pure deterministic boar state machine: calm / charge / return, calm melee defense, attacker retarget, aggro leash/timer, attack interval pulses, route/slide steering. All boar tuning constants live here. |
| `scripts/domain/economy/wild_animal_context.gd` (`WildAnimalContext`) | Helpers that pull the optional `walkable`, `ground_height`, `plan_route` callables from the world map-context dictionary plus the legacy bounds/`is_dry` fallback. |
| `scripts/domain/economy/sheep_behavior.gd` | Unchanged sheep behavior; gained one static helper (`nearest_living_unit`) used by the entity fallback. |
| `scripts/entities/skirmish/resource_node_entity.gd` | Thin adapter (`ResourceNodeEntity`, 998 lines): owns one behavior object per wild node, forwards `advance_behavior()` results to `global_position`/`rotation.y`, applies boar `attacks` through `UnitState.apply_damage`, exposes the presentation/query API, stops behavior on carcass. Legacy `DEER_*`/`BOAR_*` constants are aliases to the behavior constants. |
| `scripts/application/services/skirmish_world.gd` | Resource tick wiring: `_is_wild_animal_position_walkable`, `_startle_deer_herds` (fresh-startle waves), damage/harvest `note_threat` dispatch, map context with `walkable` + `plan_route`. |
| `scripts/application/services/skirmish_worker_service.gd` | `_perform_harvest_work` passes attacker position/entity id to `world.report_harvest_strikes`. |

The world tick order in `_tick_resource_nodes(delta)` is deterministic
(`_entities` insertion order): `_startle_deer_herds(nodes, units)` prepass,
then each node `advance_behavior(delta, units, map_context)`, then livestock.

## Deer (`DeerBehavior`)

Cycle: **graze** (rest 3–7 s) → **walk** slowly to a point within 3.8 m of
home → **graze**. When a living land unit comes within 4.5 m or the deer is
damaged, it snaps to **alert** for 0.35 s, then bolts **flee** away from the
recorded threat. Flee ends after 2.6 s or once the threat is > 7 m away and
at least 0.6 s has elapsed, and the deer settles a **new home** at the landing
spot (it grazes there and never snaps back to the old spot). One bolt stays
inside a 9 m leash from the home it started at, so repeated bolts walk a herd
across the map gradually.

| Constant | Value | Meaning |
|---|---|---|
| `WALK_SPEED` / `WANDER_RADIUS` | 0.85 m/s / 3.8 m | calm snuffle walk speed and home radius |
| `MIN_TARGET_DISTANCE` / `ARRIVAL_DISTANCE` | 1.2 m / 0.15 m | wander target spacing / arrival |
| `GRAZE_REST_MIN/MAX` | 3.0 / 7.0 s | rest between calm wander legs |
| `INITIAL_REST_MIN/MAX` | 0.5 / 1.8 s | staggered first rest at spawn |
| `ALERT_RADIUS` | 4.5 m | living land unit proximity startle radius |
| `ALERT_SECONDS` | 0.35 s | freeze before bolting |
| `FLEE_SPEED` | 4.5 m/s | bolt speed (≈ 4.2–4.8 target band) |
| `FLEE_SECONDS` / `FLEE_STOP_RANGE` | 2.6 s / 7.0 m | burst duration / early stop once threat is far |
| `LEASH_RADIUS` | 9.0 m | max distance from start home during one bolt |
| `HERD_RADIUS` | 4.5 m | herd startle propagation radius |
| `CALM_REST_MIN/MAX` | 1.5 / 3.0 s | rest after settling at a new home |

Herd startle: `_startle_deer_herds` finds living **land** units (naval units
ignored) within `ALERT_RADIUS` of each calm deer and any **fresh** damage
threat recorded via `note_threat()`, then propagates the threat position
through deer within `HERD_RADIUS` (iterative closure) and calls
`sense_threat()` (idempotent: only graze/walk → alert; never resets a running
alert/flee). Propagation only uses *fresh* waves (new contact/damage since the
last tick), tracked in `_deer_distressed_last`, so settled deer are not
re-panicked by neighbours still fleeing. Direct proximity sensing also runs
inside `DeerBehavior.advance()` for pure/headless use.

Obstacles: every substep (0.05 s, max 40 substeps per call) tries forward then
rotated/slide candidates and rejects any candidate failing `walkable` or
exceeding the flee leash; if all candidates fail the deer stops in place (no
jitter). Walk steering is restricted to `WANDER_RADIUS + 0.4` around home.

## Boar (`BoarBehavior`)

Calm: graze rest 4–8 s → slow **walk** within 2.8 m of home → rest. A living
land unit inside melee range 1.8 m is gored every 1.4 s for 6 damage without
the boar leaving home (calm self-defense; does not enrage). When attacked or
damaged the boar becomes **enraged** (`charge`): it targets the attacker
(`enrage(source, source_id)`), or the nearest living land unit when the source
is unknown, charges at 4.1 m/s and stops at 1.8 m to gore every 1.4 s for 6
damage (applied by the entity through `UnitState.apply_damage`, so the died
signal/world pipeline stays authoritative). Repeated hits refresh the aggro
timer and retarget the new attacker. The boar gives up and **returns**
(`return`, 2.6 m/s) when its known target dies/leaves the world, the target
gets farther than 15 m from the boar's home, or the 7 s aggro timer expires
(refreshed while the target is within 8 m). Returning reaches home and calms
(health is never restored). Boars never target sheep/deer/animals/buildings
(only living land `SkirmishUnitEntity` objects).

| Constant | Value | Meaning |
|---|---|---|
| `WALK_SPEED` / `WANDER_RADIUS` | 0.65 m/s / 2.8 m | calm snuffle speed/radius |
| `GRAZE_REST_MIN/MAX`, `INITIAL_REST_MIN/MAX` | 4–8 s, 1.2–2.4 s | calm rest / first rest |
| `CHARGE_SPEED` | 4.1 m/s | enraged chase speed |
| `RETURN_SPEED` | 2.6 m/s | walk-home speed |
| `ATTACK_RANGE` / `ATTACK_INTERVAL` / `ATTACK_DAMAGE` | 1.8 m / 1.4 s / 6.0 | melee stop distance, gore interval, gore damage |
| `AGGRO_LEASH_RADIUS` | 15.0 m | max target distance from home before giving up |
| `AGGRO_SECONDS` | 7.0 s | aggro timeout |
| `AGGRO_REFRESH_RADIUS` | 8.0 m | target proximity keeps the timer refreshed |
| `RETARGET_RADIUS` | 12.0 m | fallback nearest-unit search radius (unknown attacker) |
| `REPATH_INTERVAL` / `REPATH_TARGET_MOVE` | 0.4 s / 1.0 m | route planner cache cadence |

Chase/return movement uses the optional world `plan_route` callback
(`SkirmishWorld.plan_land_route`, A* over the shared route grid; cached per
boar and refreshed at `REPATH_INTERVAL` or when the goal moves > 1 m), then
validated slide candidates (forward, ±0.6 rad, axis-separated). Every
candidate must pass `walkable`; the boar never enters blockers and stops if
cornered.

## Obstacles, water, mountains, bounds, buildings

`SkirmishWorld._is_wild_animal_position_walkable(x, z)` is passed as
`map_context["walkable"]` and requires:

- `get_bounds().grow(-0.25)` contains the point (map bounds inset),
- `not is_position_blocked_for_unit(x, z, 0.35, &"land")` — which covers open
  water/river/lake/ocean, mountains, natural obstacle circles (trees, rocks,
  wood stacks), blocking wall/gate OBBs (open gates pass, closed/opening/
  closing block) and completed blocking building footprints via
  `FootprintCollision`.

Naval units are ignored as deer threats (`is_naval()` filtered) and boats are
not affected by animals (fish/animals never block movement). `ground_height`
is the world `_ground_height_at` sampler so moved animals follow terrain.
Sheep keep their existing `is_dry` + natural obstacle path (unchanged).

Hunting: workers chase the live node position (`_tick_gathering` reads
`node.global_position` every tick), harvest/auto-attack/ranged/hero damage all
go through `world._apply_damage_to_entity` → `animal.apply_damage()` (and
`report_harvest_strikes(node, strikes, source_position, source_entity_id)`
for worker strikes) → `animal.note_threat(source_position, attacker_id)`.
Carcasses preserve their food yield (deer 150, boar 200) and are inert.

## Entity query/behavior API (`ResourceNodeEntity`)

- `get_behavior_mode() -> StringName` — `graze`, `walk`, `alert`, `flee`
  (deer/sheep), `charge`, `attack`, `return` (boar), `carried` (sheep),
  `carcass` (dead animal), `idle` (other/non-alive).
- `was_moving_this_tick() -> bool`
- `get_behavior_speed() -> float` (m/s), `get_behavior_speed_ratio() -> float`
  (0 idle, 1 walk, >1 flee/charge; tracker clamps to 2.5)
- `get_attack_pulse_count() -> int` (boar; monotonic, drives the lunge)
- `get_behavior_target_id() -> int` (boar target, deer threat source id)
- `is_boar_enraged() -> bool`, `is_wild_distressed() -> bool`,
  `is_fleeing` via mode, `get_behavior_threat_position() -> Vector3`
- `get_home_position() -> Vector3` (deer updates it on settle; boar home is
  its calm anchor)
- `sense_threat(source_position, source_id := 0)` (idempotent deer/h herd),
  `note_threat(source_position, source_id := 0)` (sheep panic / deer alert /
  boar enrage), `apply_damage(amount)`, `apply_harvest_work(seconds)`
- Legacy aliases: `DEER_FLEE_TRIGGER_RANGE`, `DEER_FLEE_STOP_RANGE`,
  `DEER_FLEE_SPEED`, `DEER_LEASH_RADIUS`, `BOAR_ATTACK_INTERVAL`,
  `BOAR_ATTACK_RANGE`, `BOAR_DAMAGE`.

Presentation contract (consumed by `WildAnimalTracker` /
`WildAnimalAnimator`, see `wild_animals_animation.md`): mode strings above,
`was_moving_this_tick`, `get_behavior_speed_ratio`, `get_behavior_speed`,
`get_attack_pulse_count`, `get_health`.

## Tests

- `tests/integration/test_wild_animals_world.gd` (8 tests, all passing):
  calm deer wander + speed bound; herd proximity startle → flee → settle new
  home within leash, no herd re-panic ping-pong; damage flee + threat source,
  carcass inert; deer cornered at lake shore never enters water/blockers/out
  of bounds; calm boar wander + melee-only defense (6 dmg once per interval,
  no chase at 5 m); boar enrage → chase around a blocking wall → gore attacker
  with attack pulse; leash/kite → return → calm without healing, target death
  ends chase, 200-food carcass; sheep unchanged + deterministic pure behavior
  traces for identical seeds/inputs.
- Related regression suites passing: `test_harvest_world.gd` (incl.
  `test_wild_boar_fights_back_while_hunted_and_deer_flees_before_dying`),
  `test_sheep_domestication_world.gd`, `test_natural_obstacles_world.gd`,
  `test_resource_variety.gd` animal test, `test_harvest_logic.gd`,
  `test_fishing_world.gd`, `test_skirmish_naval.gd`.

## Limitations

- Deer route around obstacles with local slide steering only; the optional
  `plan_route` parameter is accepted but not yet used by `DeerBehavior`.
- Herd startle propagation uses a linear neighbour scan (fine for a handful of
  deer per map; O(deer²) only on startle ticks).
- Boar retargets only on a new hit or unknown source; it does not scan for
  additional attackers while chasing a known surviving target.
- Wild animals are not affected by heroes' third-person collision physically;
  they are server nodes like sheep.
