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
| `duel` | 2 Players | 2P | 2 | 48×44 | 44×38 | 11.5 | 24 | 1.0 |
| `four` | 4 Players | 4P | 4 | 68×64 | 64×58 | 19.0 | 32 | 1.0 |
| `six` | 6 Players | 6P | 6 | 84×78 | 78×72 | 24.5 | 40 | 1.0 |
| `eight` | 8 Players | 8P | 8 | 100×92 | 94×86 | 31.0 | 48 | 1.0 |
| `huge` | Huge (Devasa) | HUGE | 8 | 132×124 | 124×116 | 42.0 | 64 | 1.5 |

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
- Other presets resize a duplicated `base` (or the default test-valley template) to
  the preset footprint/subdivisions and scale hill height ~+15% per size step.
  Each attempt seeds a private RNG from `"bannerfall.map.multi.<seed>.<size>.<count>.<attempt>"`
  and retries deterministically up to 12 times until `MapDefinition.validate()`
  and `validate_multiplayer_definition()` are both empty.
- Stamps `map_id = &"generated_<size>"`, `display_name = "Test Valley"`,
  `spawn_position = spawn 0`, `opposing_spawn = spawn 1`, biome/theme as today.

Generation rules (`MultiplayerMapBuilder`):

- **Spawns**: `player_count` points evenly spaced on an ellipse (`ring_radius`
  scaled by playable aspect) around the playable center with seeded rotation and
  small jitter, slot order = ring order, inside playable bounds inset 2.5 m, dry,
  pairwise ≥ 8 m.
- **Lake**: off-center, radius 4.2–5.2 (huge 5.5–7.0), inside bounds, ≥
  `ring_radius * 0.45 + radius` from every spawn.
- **River**: edge-to-edge 4-point polyline clear of spawns and the lake; 2–4 fords
  on the centerline (walkable, spaced, clear of lake/spawns). A 1 m grid flood fill
  over dry/ford samples (ridge cores blocked) verifies every spawn reaches every
  other spawn before a candidate is accepted.
- **Ridges**: 1–3 flanking pairs with 3.5–4.6 m surface gaps (≥ 2.6 m) around pass
  points, away from spawns, lake, river and fords.
- **Forests**: one home zone per spawn (center 9–14.6 m away, radius 4.6–5.6),
  dry choppable core, non-overlapping, themes cycled from the legacy 3-theme pick.

Validation: `MapGenerator.validate_multiplayer_definition(definition)` (implemented
by `MultiplayerMapValidator`) returns `PackedStringArray` errors covering capacity,
spawns, lake, river, fords, ridges/passes, forest-per-spawn, resource counts/kinds,
amounts, spacing, dry land, bounds inset and connectivity.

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
in the lake (3; huge 5).

Totals (mult 1.0; huge ×1.5 rounded up for trees/stone/gold/berries/deer/boar):

| kind | general N players | huge (mult 1.5) |
|---|---|---|
| tree | 8N | 12N |
| wood | 2N | 2N |
| stone / gold / berry | 2N each | 3N each |
| sheep | 3N | 3N |
| deer / boar | N each | ceil(1.5N) each |
| fish | 3 | 5 |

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

## 7. Tests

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
