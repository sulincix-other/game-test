# Production rally points and worker resource delivery

Status: **landed** (parallel feature wave). Two linked quality-of-life features:
newly produced units walk to a selected production building's rally point, and
Workers show what they carry and can be sent to an own drop-off by right-click.

## Player-facing behaviour

- **Rally point:** select one or more own completed unit-production buildings
  (Campfire, Barracks, Archery Range, Stable, Workshop, Dock, Shipyard, ...)
  with no own units selected, then right-click ground.
  - Every selected own building receives the same rally point; the server
    resolves and validates it (bounds, ownership, construction, production).
  - A 3D flag (pole + team-colored pennant + ground ring) marks the stored
    rally point of the selected building. Hidden when deselected, destroyed,
    unset, or the match ends. With several selected buildings that have rally
    points the first one is marked.
  - Newly produced units (including drilled/converted ones) receive a move order
    to the rally point on spawn, routed with the normal `request_move` rules.
  - Land producers clamp the rally point to terrain height and route via fords.
  - Naval-only producers (Dock, Shipyard) require navigable lake water; a
    land click is rejected with `"Ships need a rally point on open water."`.
  - Mixed land + naval producer selections are rejected (`mixed_producers`).
  - The building status card mentions `"Rally point set — right-click ground to
    move it"` when a stored rally point exists.
  - Mixed unit + building selection keeps unit command priority (no rally
    change). Selecting only foreign buildings / nothing keeps the original
    `"Select your own units first."` error.
- **Worker inventory:** own Workers carrying resources show a `"Carrying: N kind"`
  line in the single-worker status card (the existing `(carrying N kind)` task
  suffix is kept), a pooled `"Carrying: 7 wood"` summary on the multi-selection
  card, and a small resource-tinted world-space crate with a billboarded
  `"7 wood"` label floating above the worker.
- **Delivery:** with own Workers selected, right-click an own completed drop-off
  building (Campfire, Resource Camp, Dock, Mill, ...) to send every carrying
  Worker to unload there.
  - Only Workers carrying something are commanded; empty Workers in the same
    selection are left untouched. If nobody carries anything the command fails
    with `"Those Workers are not carrying any resources."`.
  - Cargo is banked on arrival through the normal worker delivery tick, not at
    request time (the result reports `delivered: 0`).
  - Cargo a drop-off does not accept (e.g. wood at a Dock) is rejected atomically.
  - After unloading, Workers resume gathering the same node/Field, or resume
    building the same construction site, when that target is still valid;
    otherwise they stop idle.
  - Order priority: gather → field tending → under-construction build assist →
    completed own drop-off delivery → own-enemy attack / move. Own constructed
    Field work keeps priority over a drop-off click.

## World API (`scripts/application/services/skirmish_world.gd`)

```gdscript
request_set_rally_point(player_id: int, building_ids: Array[int], position: Vector3) -> Dictionary
# {ok, reason, message, building_ids, position, naval}  (failure: ok/reason/message)

has_rally_point(building_id: int) -> bool
get_rally_point(building_id: int) -> Vector3   # Vector3.INF when unset
clear_rally_point(building_id: int) -> void    # emits rally_point_changed(id, Vector3.INF)

signal rally_point_changed(building_entity_id: int, rally_point: Vector3)
```

Rally failure reasons: `match_inactive`, `no_buildings`, `invalid_position`,
`out_of_bounds`, `invalid_building`, `not_owned`, `not_constructed`,
`not_production`, `mixed_producers`, `naval_rally_needs_water`. Requests are
atomic: a failed batch leaves existing rally points untouched. `_on_building_died`
clears the building's rally point and emits `rally_point_changed(id, Vector3.INF)`.

```gdscript
request_deliver_resources(player_id: int, worker_ids: Array[int], building_id: int) -> Dictionary
# {ok, reason, message, worker_ids, cargo: {kind: amount}, dropoff_id, delivered}
```

Delivery failure reasons: `match_inactive`, `invalid_building`, `not_owned`,
`not_constructed`, `not_dropoff`, `no_workers`, `invalid_worker`, `not_worker`,
`incompatible_cargo`, `nothing_carried`. Non-carrying Workers in the selection
are ignored. The request itself never emits feedback; callers display `message`.

## Worker service (`scripts/application/services/skirmish_worker_service.gd`)

- `assign_deliver(unit, building, resume_target_id = 0)` clears the cached route
  and calls `unit.order_deliver(resume_target_id, building.entity_id)`.
- `_tick_delivery` after deposit resumes a valid resource node, a ready own
  Field, or an own still-unfinished construction site (new build-resume branch);
  otherwise stops. The lead's chained-wall-site guard in `_tick_build` is intact.

## Presentation files

| File | Role |
|---|---|
| `scripts/presentation/skirmish/skirmish_order_router.gd` | Pure helpers: `is_dropoff_building`, `is_production_building`, carrying/cargo text, resource colors. |
| `scripts/presentation/skirmish/skirmish_rally_marker.gd` | `SkirmishRallyMarker` (`Node3D`, primitives): `show_at`, `hide_marker`, `is_showing`, getters. |
| `scripts/presentation/skirmish/skirmish_carry_indicator.gd` | `SkirmishCarryIndicators` (`Node3D`): pooled crates + `Label3D`, `configure`, `refresh`, getters, bob in `_process`. |
| `scripts/presentation/skirmish/skirmish_input_controller.gd` | `_try_command_building_rally`, `_request_deliver_resources`, deliver branch after field/under-construction branches. |
| `scripts/presentation/skirmish/skirmish_match.gd` | Creates marker/indicators, wires `rally_point_changed`, refreshes status lines and multi-selection cargo summary, hides on match end. |
| `scripts/presentation/skirmish/skirmish_build_placer.gd` | Wall placement banner now mentions dragging a line (non-wall wording unchanged). |

Gameplay authority stays in `SkirmishWorld`; marker/badges only read world state.

## Tests

- `tests/integration/test_rally_point_world.gd` (5 tests): rally validation,
  land/naval resolution, signals, trained land unit and ship moving to rally,
  clearing on destruction, delivery validation matrix and atomicity, deposit on
  arrival, resume gather and resume build, food accepted at Dock.
- `tests/integration/test_rally_and_delivery_match.gd` (4 tests): right-click
  routing and priority, marker show/hide/move/destroy, enemy-only rejection text,
  trained worker walking to rally in real match, carrying status lines and world
  badge, real-gather right-click delivery with resume and empty-cargo error.

Run:

```bash
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import
SUITES="res://tests/integration/test_rally_point_world.gd,res://tests/integration/test_rally_and_delivery_match.gd" \
  timeout 280 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd
```

## Limitations

- One 3D marker is shown for the first selected own production building with a
  rally point; multi-selected buildings still store their own rally points.
- Naval rally points must be on navigable water; there is no mixed land/naval
  rally batch.
- `request_deliver_resources` deposits on arrival, so its `delivered` field is
  always `0`; use the resource totals after arrival to observe the deposit.
- Workers resume only gather/Field tending or construction after a manual
  delivery; any other previous task ends idle.
- World-space badges are presented only for the local player's Workers and are
  capped by a pool of 64 simultaneous badges.
- Hero units, ships and non-worker units cannot deliver resources.
