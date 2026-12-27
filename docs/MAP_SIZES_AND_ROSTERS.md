# Map Sizes, Multi-Spawn Generation & Match Roster

Phase 1 domain reference for selectable map sizes (2/4/6/8 players + Huge),
adjustable player counts, seeded N-player valley generation and the shared
roster / lobby configuration model. Integration snippets for world, AI, UI and
lobby live in `docs/integration/map_sizes_rosters.md`.

## 1. Map size presets — `MapSizePreset`

`res://scripts/domain/maps/map_size_preset.gd` (`class_name MapSizePreset`)
is the single table for selectable sizes. Playable bounds are always
`Rect2(-playable_size * 0.5, playable_size)`; ground is centered at origin.

| id | label | short | max players | ground | playable | ring radius | subdivisions | resource mult |
|---|---|---|---|---|---|---|---|---|
| `duel` | 2 Players | 2P | 2 | 72×66 | 64×58 | 18.5 | 32 | 1.0 |
| `four` | 4 Players | 4P | 4 | 90×82 | 82×74 | 26.0 | 40 | 1.25 |
| `six` | 6 Players | 6P | 6 | 110×100 | 102×92 | 33.5 | 48 | 1.5 |
| `eight` | 8 Players | 8P | 8 | 136×124 | 126×114 | 42.5 | 60 | 1.75 |
| `huge` | Huge (Devasa) | HUGE | 8 | 176×162 | 164×150 | 56.0 | 80 | 2.0 |

Open-field pass: every preset grew ~25–50% linearly over the legacy table
(playable area > 1.5×), and `resource_multiplier` rises monotonically with map
size (1.0 → 1.25 → 1.5 → 1.75 → 2.0) so larger maps never reduce node counts.
The `duel` footprint equals the authored `Test Valley` map (64×58 playable on
72×66 ground). Preset IDs and the public API are unchanged.

Each preset dictionary has keys: `id`, `label`, `short_label`, `description`,
`max_players`, `ground_size`, `playable_size`, `ring_radius`, `subdivisions`,
`resource_multiplier`, `map_name_suffix`.

API: `all_ids()`, `get_preset(size_id)` (defensive copy), `normalize(size_id)`
(unknown → `duel`), `get_label`, `get_short_label`, `get_capacity`,
`is_valid_size_id` (alias `isValid_size_id`), `is_valid_player_count(size_id, count)`
(2..capacity). `PRESET_ORDER` and `ID_DUEL/ID_FOUR/ID_SIX/ID_EIGHT/ID_HUGE`
constants are public.

## 2. `MapDefinition` multi-spawn fields

Added while keeping every legacy field, default and validation rule:

- `spawn_points: PackedVector2Array = []` — xz positions, index 0 = player 1.
  Empty keeps the legacy `spawn_position` + `opposing_spawn`/mirror behavior.
- `map_size_id: StringName = &"duel"` — must be a valid preset id.
- `player_capacity: int = 2` (`@export_range(2, 8, 1)`).

`validate()` checks preset id / capacity; when `spawn_points` is non-empty it
requires at least 2 points, all inside `playable_bounds`, finite, and every
pair ≥ 8 m apart. Legacy checks are unchanged when `spawn_points` is empty
(the authored `data/maps/test_valley.tres` stays untouched and valid).

Helpers: `get_spawn_count()` (explicit size, else 2) and
`get_spawn_xz(slot_index)` (clamped; legacy index 0 = `spawn_position`, index 1
= `opposing_spawn` or center + 5 m mirror formula).

## 3. Seeded multi-player generation — `MapGenerator`

`MapGenerator.generate_for_match(seed, size_id, player_count = 0, base = null)`

- Sanitizes: size `normalize`; count `clampi(player_count <= 0 ? capacity : player_count, 2, capacity)`.
- `duel` (always 2 players) delegates to `create_definition(seed, base)` and stamps
  `map_size_id = &"duel"`, `player_capacity = 2`, `spawn_points = [spawn, opposing]`.
  Its resource layout stays byte-identical to the legacy 55-node layout.
- Other presets resize a duplicated `base` (or the preset template derived from
  `MapSizePreset` duel) to the preset footprint/subdivisions and scale hill
  height gently (~+8% per size step, base 0.85 m) to stay gentle and open.
  Each attempt seeds a private RNG from `"bannerfall.map.multi.<seed>.<size>.<count>.<attempt>"`
  and retries deterministically up to 12 times until `MapDefinition.validate()`
  and `validate_multiplayer_definition()` are both empty.
- Stamps `map_id = &"generated_<size>"`, `display_name = "Test Valley"`,
  `spawn_position = spawn 0`, `opposing_spawn = spawn 1`, biome/theme as today.

Generation rules (`MultiplayerMapBuilder`) — open-field layout:

- **Central battle plain**: radius `min(playable.x, playable.y) * 0.16`
  (`MapOpenness.central_plain_radius`). No lake, forest canopy or ridge hill may
  intersect this disc, keeping the centre dry and open for field battles.
- **Spawns**: `player_count` points evenly spaced on an ellipse (`ring_radius`
  scaled by playable aspect) around the playable center with seeded rotation and
  small jitter, slot order = ring order, inside playable bounds inset 2.5 m, dry,
  pairwise ≥ 8 m.
- **Lake**: offset outside the central plain, radius 4.2–5.2 (huge 5.2–6.4),
  inside bounds, centre ≥ `radius + 9.5 m` from every spawn.
- **River**: corner-cut 4-point polyline joining two adjacent map edges (so it
  never splits the central plain), spans ≥ 0.4 × short playable side, clear of
  spawns/lake. Fords on the centerline: 3 for four/six, 4 for eight/huge, all
  `ford_radius = 2.8 m` (wide crossings, spaced ≥ `2 * ford_radius + 0.8 m`).
  A 1 m grid flood fill over dry/ford samples (ridge cores blocked) verifies
  every spawn reaches every other spawn before a candidate is accepted.
- **Ridges**: exactly one low flanking pair, radius 2.6–3.2 m, height 0.55–0.75 m,
  surface pass gap 6.5–8.5 m (≥ 5.0 m), offset outside the central plain, away
  from spawns, lake, river and fords.
- **Forests**: one compact edge-biased zone per spawn (radius 3.9–4.5 m, centre
  inside the outer 34% edge band, outside the central plain, ≥ 5 m + radius from
  spawns, dry, non-overlapping), themes cycled from the legacy 3-theme pick.

Validation: `MapGenerator.validate_multiplayer_definition(definition)` (implemented
by `MultiplayerMapValidator`) returns `PackedStringArray` errors covering capacity,
spawns, lake, river, fords, ridges/passes, forest-per-spawn, open-field rules
(central plain exclusion, ridge low/compact/gap, compact edge-biased forests),
resource counts/kinds, amounts, spacing, dry land, bounds inset and connectivity.

### Multi-spawn resource layout

`MapGenerator.build_resource_layout(definition)` routes to
`MultiplayerMapBuilder.build_resource_layout` when `spawn_points.size() > 2`
or `map_size_id != &"duel"`; legacy definitions keep the old code path.

Per-player cluster around every spawn:

- 2 wood starter stacks (amount 110–140) at 4.5–8.5 m from that spawn;
- groves of trees, each grove a compact 4-tree ring (spacing 2.6 m, tree-tree
  ≥ 2.4 m); at least 4 trees within 20 m of every spawn;
- 3 sheep (4.2–7.0 m);
- 1 berry (5.5–8.5 m), 1 stone (7–10 m), 1 gold (8.5–12 m) in an inward arc
  toward the map center.

Contested center ring: the remaining berries/stone/gold plus all deer and boars,
evenly phased around the map center and scaled by `resource_multiplier`. Fish sit
in the lake (`MultiplayerMapBuilder.fish_total(mult) = max(3, ceil(3 × mult))`).

Totals (N = player count, `m = resource_multiplier`; `ceil` for
trees/stone/gold/berries/deer/boar/fish):

| kind | general formula | four (m 1.25, N=4) | six (m 1.5, N=6) | eight (m 1.75, N=8) | huge (m 2.0, N=8) |
|---|---|---|---|---|---|
| tree | ceil(8N·m) | 40 | 72 | 112 | 128 |
| wood | 2N | 8 | 12 | 16 | 16 |
| stone / gold / berry | ceil(2N·m) each | 10 each | 18 each | 28 each | 32 each |
| sheep | 3N | 12 | 18 | 24 | 24 |
| deer / boar | ceil(N·m) each | 5 each | 9 each | 14 each | 16 each |
| fish | max(3, ceil(3m)) | 4 | 5 | 6 | 6 |

Legacy baselines (all presets at multiplier 1.0): tree 8N, wood 2N, stone/gold/
berry 2N each, sheep 3N, deer/boar N each, fish 3. Every preset keeps ≥ the
legacy count for its player count and strictly more for larger maps. Total layout
sizes at full capacity: four 104, six 179, eight 270, huge 302 nodes.

Hard rules enforced by generator + validator: all nodes dry land (fish in lake),
inside playable bounds inset 1.2 m, pairwise ≥ 2.2 m (grove trees ≥ 2.4 m and
compact ≤ 3.05 m nearest tree), outside ridge cores/pass pinches, ≥ 3 m from every
spawn. Layouts are fresh copies and deterministic from the definition alone.

## 4. `TestValleyMap` runtime API

- `get_spawn_positions() -> Array[Vector3]` — all spawns ground-projected; legacy
  maps return `[get_spawn_position(), get_opposing_spawn_position()]`.
- `get_spawn_position_for(player_id) -> Vector3` — 1-based, clamped to available
  spawns (player 1 = first).
- `get_player_capacity() -> int`, `get_map_size_id() -> StringName`.
- `get_spawn_position()` / `get_opposing_spawn_position()` keep legacy semantics
  (multi maps map them to spawn 1 and spawn 2).
- `rebuild_for_definition(definition)` rebuilds terrain, collision, water, props,
  forests, nav mesh and biome ground for every preset; `get_generated_resource_layout()`
  and `get_forest_zones()` reflect the active definition.

## 5. Roster / lobby model — `MatchRoster`

`res://scripts/domain/match/match_roster.gd` (`class_name MatchRoster`) is the
one serializable model shared by offline skirmish setup, lobby UI, room registry,
dedicated server and world.

State: `size_id: StringName = &"duel"`, `seed: int = 0` (0 = random at resolve
time, positive fixed), `team_mode: StringName = &"auto"`, `slots: Array[Dictionary]`
(fixed length 8, index 0 = player 1; player id = slot index + 1).

Slot keys: `kind` (`&"human"`, `&"ai"`, `&"open"`, `&"closed"`), `peer_id`
(human only, 0 otherwise), `name`, `nation_id` (empty = random/auto),
`team_id` (1..8), `ready`. Open/closed slots are inactive; active slots are
human/ai slots within the size preset capacity.

Constructors:

- `MatchRoster.new()` — duel, seed 0, auto teams, 8 closed slots.
- `create_default(player_count = 2, map_size_id = &"duel", seed = 0, team_mode = &"ffa")`
  — offline skirmish: player 1 human (local peer 1) + AI slots 2..N, clamped to
  capacity; repeats teams through `apply_team_mode`.
- `create_lobby(host_peer_id, host_name, map_size_id = &"duel")` — slot 1 human
  host, slots up to capacity open, rest closed, `team_mode = &"auto"`.
- `from_dict(raw)` — bounded + sanitized, unknown/missing values fall back to
  defaults, never throws. Invalid human slots (missing/duplicate peer) become
  open; slots beyond capacity clamp to closed; names truncate to 32 chars;
  unknown nations become empty.
- `to_dict()` — plain JSON/ENet-safe types (String ids, ints, bools, arrays).
- `duplicate_roster()` — deep copy.

Queries: `get_capacity`, `get_active_slot_indices`, `get_active_player_ids`,
`get_human_player_ids`, `get_ai_player_ids`, `get_human_count`, `get_ai_count`,
`get_player_count`, `get_open_slot_indices`, `get_closed_slot_indices`,
`is_active`, `get_slot(player_id)` (copy), `get_slot_kind/name/nation/team`,
`get_player_name` (`name` or `"AI <n>"` / `"Player <n>"`).

Team helpers: `get_team_id` (0 inactive), `get_team_ids` (sorted unique),
`get_team_members`, `is_hostile(a, b)` (active and different team),
`get_hostile_player_ids`, `apply_team_mode(mode)`, `get_team_mode_label`,
`get_team_mode_ids()` (`ffa`, `two_teams`, `three_teams`, `four_teams`),
`is_valid_team_mode`, `is_team_mode_valid_for_count` (ffa ≥2, two ≥2, three ≥3,
four ≥4), `resolve_effective_team_mode(mode, count)`.

Team mode assignment over active slots in ascending player id order:

- `ffa` → `team_id = player_id`.
- `two_teams` → 1,2,1,2…; `three_teams` → 1,2,3,1…; `four_teams` → 1,2,3,4,1…
- `auto` table (explicit in code + tests): ≤3 players → FFA; 4–6 → Two Teams;
  7 → FFA; 8 → Two Teams (4v4).

Mutations (bool ok unless noted; only within capacity; structural changes
re-apply the stored team mode):

- `set_map_size(size_id)` — unknown id false; closes slots beyond capacity;
  if fewer than 2 active, opens the next closed slot.
- `set_seed(value)` — clamps 0..2147483647.
- `set_player_kind(player_id, kind, peer_id = 0, display_name = "")` — human
  needs positive unique peer id; non-human clears peer/name/ready; slot 1 must
  stay human and the last human cannot be removed; human re-join on same
  slot/peer keeps ready unless renamed.
- `set_slot_nation(player_id, nation_id)` — valid `NationRegistry` id, empty/random
  stores empty, invalid false.
- `set_slot_team(player_id, team_id)` (active, 1..8);
  `cycle_slot_team(player_id) -> int` advances in `1..max(2, team count)+1`.
- `set_slot_ready(player_id, ready)` (human slots only);
  `set_slot_name(player_id, name)` (trimmed/truncated).
- `add_ai_slot(map_size_id = &"") -> int` — optional size switch, converts first
  open/closed slot within capacity to AI, returns player id or 0.
- `remove_ai_slot(player_id)` — AI → open.
- `set_host_peer(peer_id, display_name)` — slot 1 human host; frees duplicate peer.

Lobby validation: `validate()` (valid size, 2..capacity active, player 1 human,
unique positive human peers, AI peer 0, no active beyond capacity, ≥1 human,
valid nations, team ids 1..8). `validate_for_start()` adds: no open slots within
capacity, all human slots ready (AI needs no ready), explicit team mode valid for
player count. `resolve_names(rng_seed = 0)` fills empty names (`"AI <n>"` /
`"Player <n>"`) and assigns AI slots deterministic distinct random nations when
empty (fixed RNG when `rng_seed > 0`, random otherwise). `get_host_player_id()` =
lowest human player id.

## 6. World multi-player & teams (Phase 2 landed)

`SkirmishWorld` now consumes `MatchRoster` directly (optional 4th arg of
`configure(map, nations = {}, match_options = {}, roster = null)` or
`set_roster(roster)`):

- **Player queries:** `get_active_player_ids()` (sorted copy),
  `is_active_player`, `get_player_team`, `is_hostile(a, b)`,
  `get_hostile_player_ids`, `get_allied_player_ids`, `get_opposing_player_id`
  (first hostile or 0), `get_player_display_name` / `get_player_name`,
  `get_roster()` (copy). Legacy no-roster worlds keep active `[1, 2]`, teams
  `{1: 1, 2: 2}`, hostile `a != b` (both active) and default nations.
- **Nation resolution:** explicit `nations` dict → roster slot nation (after
  `resolve_names` on the copied roster) → existing defaults (player 1 player
  default, other active players enemy default).
- **Spawning & loops:** every active player gets the starting campfire,
  workers and militia at `map.get_spawn_position_for(player_id)` (legacy
  fallback on maps without explicit spawns). Hard-coded 2-player loops,
  guards, signal emissions and AI iteration were replaced with sorted active
  player ids.
- **Diplomacy everywhere:** attack orders, auto-attack, towers, wall-switch
  targeting, conversion (allied targets rejected before `ConversionService`),
  livestock hostility/gather/carry and AI targeting use `is_hostile` /
  `get_hostile_player_ids`. Allies share vision: `VisibilityService` accepts
  optional active `viewer_ids` and unions own + allied vision sources per
  viewer; `is_entity_visible_to` always reveals own/allied entities.
- **Elimination & victory:** `player_eliminated(player_id)` is emitted once
  (sorted order) when a player owns no alive units, ships or buildings
  (checked on start, deaths, drill consumption, conversion transfer).
  Roster worlds end when one team still owns any entity; legacy no-roster 2p
  worlds keep the immediate campfire-destruction victory fallback.
  `match_ended(winner_player_id)` stays; `get_winner_player_id()` is the
  lowest human id of the winning team (else lowest id);
  `get_winner_team_id()` and `is_player_eliminated(player_id)` are added.
- **AI per player:** `SkirmishAiController.configure(world, player_id = 2)`
  removes `AI_PLAYER_ID`/`HUMAN_PLAYER_ID`; all actions use `_player_id`,
  that slot's nation/economy/ages/build plan and sorted hostile ids. The
  world owns `_ai_controllers: Dictionary` with one controller per roster AI
  slot (legacy: player 2 only), exposes `get_ai_controller(player_id = 2)`,
  `get_ai_controllers()` and `set_ai_enabled(bool)`; human slots never get a
  controller and there is no shared mutable state between controllers.

Integration details, hand-off notes for Phase 3/4 and test commands live in
`docs/integration/map_sizes_rosters.md`.

## 6b. Open-field metrics (`MapOpenness`) and map archetypes

`scripts/domain/maps/map_openness.gd` is a pure, deterministic metrics helper
over `MapDefinition` (no scene/renderer dependency). Sampled grid over
`playable_bounds` (step = max(1.25, long side / 52)):

- `open_area_fraction`, `blocked_fraction` (hard water: lake, ponds, ocean,
  river; fords excluded), `cover_fraction` (forest canopy + ridge discs),
  `constricted_fraction` (open cells with obstacle clearance < 2.5 m),
  `central_plain_open_fraction` (open share inside
  `central_plain_radius = min(playable.x, playable.y) * 0.16`),
  `forest_coverage_fraction`, `forest_zone_count`, `ford_count`,
  `min_ford_width`, `plain_radius`.
- `min_spawn_lane_width` / `pair_lane_widths`: widest obstacle-free corridor
  between every spawn pair (maximin clearance path via descending-clearance
  union-find; the river itself is not a lane obstacle). Ocean maps report 0
  across disconnected islands by design.

Measured on mainland (`seed in {1, 317, 9001}`, full capacity): four open
>= 0.923, six >= 0.934, eight >= 0.948, huge >= 0.967, central plain 1.0,
min lane >= 8.8 m, forest <= 0.041, constricted <= 0.099, blocked <= 0.028,
cover <= 0.047. Duel seeds 1..9001: open 0.896-0.907, lane 8.1-9.9 m, forest
0.043-0.049. Authored Test Valley (seed 317): open 0.907, lane 9.8 m,
forest 0.048. Test thresholds in `test_open_field_metrics_meet_preset_thresholds`:
multi open > 0.90/0.91/0.92/0.94 (four/six/eight/huge), plain > 0.999,
lane > 6.0, forest < 0.05, constricted < 0.15, blocked < 0.06, cover < 0.08,
min ford width > 5.0, forest zones == capacity; duel open > 0.87, plain >
0.999, lane > 6.0, forest < 0.06.

Modular map generation **types** (archetypes) live in
`scripts/domain/maps/map_archetype.gd` + `map_archetype_registry.gd` +
`scripts/domain/maps/archetypes/*`; `MapGenerator.generate_for_match(seed,
size_id, player_count, base, map_type_id)` dispatches through the registry
(empty/unknown -> `mainland`, output unchanged). `MapDefinition` adds
`map_type_id`, `extra_water_centers/radii`, `land_centers/radii`,
`land_elevation`, `has_ocean()`, `get_water_bodies()`. See
`docs/integration/map_archetypes.md` for the contract, per-archetype rules,
adding a new type, screenshots and lead hand-off notes.

## 7. Tests

- `tests/integration/test_map_archetypes.gd` (registry contract, dispatch,
  all archetypes x presets validation, determinism, land/water/fish rules,
  ocean/pond heights, open-field preservation, MapDefinition validation)
- `tests/unit/test_map_size_presets.gd`
- `tests/unit/test_multiplayer_map_generation.gd` (determinism, sanitization,
  authored base, full sweep four/six/eight/huge × seeds {1,2,3,7,24,317,9001} ×
  counts 2..capacity with counts/clusters/fords/connectivity)
- `tests/unit/test_match_roster.gd`
- `tests/integration/test_multiplayer_map_runtime.gd` (TestValleyMap rebuild,
  spawn projection, world resource nodes, nav connectivity, legacy duel untouched)
- `tests/integration/test_multiplayer_world.gd` (Phase 2: 4p FFA spawns/hostiles/
  elimination order/victory; 2v2 ally safety, tower ally-safety, shared vision,
  both-enemies elimination, human-preferred winner; 8p huge deterministic boot/
  advance; sheep ownership/carry under teams; per-player AI economies + nation
  resolution; legacy 2p no-roster behavior/AI unchanged)
