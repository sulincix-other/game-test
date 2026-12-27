# Integration: Map Sizes & Rosters (Phases 2–4)

Reference for `MapSizePreset`, `MapGenerator.generate_for_match`,
`TestValleyMap.get_spawn_position_for` and `MatchRoster` (phase 1). Domain
details live in `docs/MAP_SIZES_AND_ROSTERS.md`.

## Phase 2 — World multi-player + teams (LANDED)

Landed in `scripts/application/services/skirmish_world.gd`,
`scripts/ai/skirmish_ai_controller.gd`, optional viewer support in
`scripts/application/services/visibility_service.gd`, and
`tests/integration/test_multiplayer_world.gd`. `conversion_service.gd` is
untouched (allied targets are rejected in the world before delegating).

### World API (`skirmish_world.gd`)

```gdscript
world.configure(map, nations = {}, match_options = {}, roster = null)
# 1–3 arg callers stay valid. With roster == null the legacy defaults remain:
# active [1, 2], teams {1: 1, 2: 2}, hostile == distinct active pair.

world.set_roster(roster)             # copies, resolves names/nations, rebuilds AI
world.get_roster()                   # defensive copy (null in legacy worlds)
world.get_active_player_ids()        # sorted copy
world.is_active_player(player_id)
world.get_player_team(player_id)     # roster team or legacy {1:1, 2:2}; 0 inactive
world.is_hostile(a, b)               # false if either id inactive
world.get_hostile_player_ids(id)     # sorted copy, [] when inactive
world.get_allied_player_ids(id)      # sorted copy (excludes self), [] inactive
world.get_opposing_player_id(id = 1) # first hostile id or 0
world.get_player_display_name(id)    # roster name or "Player <id>"
world.get_player_name(id)            # alias
world.is_ai_player(id)               # roster AI slots; legacy _ai_enabled && id == 2
world.get_ai_controller(id = 2)      # per-player controller or null
world.get_ai_controllers()           # defensive dict copy (player id -> controller)
world.set_ai_enabled(bool)           # toggles every controller + world flag
world.get_winner_player_id()         # 0 until match_ended
world.get_winner_team_id()           # 0 until match_ended
world.is_player_eliminated(id)       # true once player_eliminated was emitted
```

- **Nation resolution order:** explicit `nations` dict → roster slot nation
  (filled by `resolve_names` on the duplicated roster) → existing defaults
  (player 1 default player nation, other active players default enemy nation).
  Explicit overrides can be `NationDefinition` or id/short-name strings.
- **Spawns & loops:** every active player gets the starting force at
  `_map.get_spawn_position_for(player_id)` (fallback to legacy
  `get_spawn_position()` / `get_opposing_spawn_position()` on maps without
  explicit spawns). Hard-coded `[PLAYER_ID, ENEMY_ID]` loops/guards became
  `_active_player_ids` / `is_active_player`; signals emit per active player in
  sorted player-id order (resources, population, visibility, elimination).
- **Diplomacy:** `request_attack`, auto-attack acquisition/validation, towers
  (`_find_nearest_hostile_unit`), wall-switch targeting, Priest conversion
  (`request_convert_unit` rejects allied targets with standard feedback before
  calling `ConversionService`), livestock hostility/ownership/gather/carry and
  all AI target scans use `is_hostile` / `get_hostile_player_ids`. Same-team
  units/buildings/sheep can never be damaged or converted by allies.
- **Vision:** `VisibilityService.configure(bounds, enabled, start_explored,
  cell_size, viewer_ids = [])` keeps the legacy two-viewer default when the
  optional list is empty. The world passes the active player ids; each viewer
  grid unions vision sources from the viewer plus `get_allied_player_ids`.
  `world.is_entity_visible_to(viewer, entity)` always returns true for own and
  active allied owners, and uses the viewer grid for hostiles/neutral entities.
- **Elimination & victory:** `player_eliminated(player_id)` fires once per
  active player (sorted order) when that player owns zero alive units, ships
  or buildings — checked on start, unit/building death, drill consumption and
  conversion ownership transfer.
  - Roster worlds use strict last-team-with-entities: the match ends only when
    one team still owns any entity (losing a campfire alone does not end it).
  - Legacy no-roster 2p worlds keep the original immediate campfire-destruction
    victory fallback after the elimination pass, so legacy tests/behavior are
    unchanged.
  - `match_ended(winner_player_id)` is emitted once; `get_winner_team_id()` is
    that player's team. The winner id is the lowest **human** player id of the
    winning team when the roster has one, else the team's lowest player id.

### AI per player (`skirmish_ai_controller.gd`)

```gdscript
# World creates one controller per roster AI slot (sorted); legacy: player 2 only.
for ai_id: int in _ai_player_ids():
    var controller := SkirmishAiController.new()
    controller.configure(self, ai_id)   # configure(world, player_id = 2)
    _ai_controllers[ai_id] = controller

# Controller: AI_PLAYER_ID / HUMAN_PLAYER_ID are gone; every query/order uses
# _player_id and sorted hostile ids from the world.
func _hostile_player_ids() -> Array[int]:
    return _world.get_hostile_player_ids(_player_id)
```

- Human slots never receive a controller (`get_ai_controller(human_id) == null`,
  `is_ai_player(human_id) == false`).
- Each AI uses only its own economy, nation, ages/research, workers,
  build plan/placement and army; there is no shared mutable state between
  controllers and all multi-player iteration is sorted/deterministic.
- Attack, naval and conversion target selection aggregate hostile players in
  sorted order (single-hostile legacy results preserved); sheep targeting
  checks `_is_hostile_owned_live_sheep` via world hostility.
- Legacy no-roster worlds still create one controller for player 2 and expose
  `get_ai_controller()` / `get_ai_controller(2)`, `get_ai_controllers()`,
  `set_ai_enabled(bool)` toggling all controllers.

### Tests & verification

- NEW `tests/integration/test_multiplayer_world.gd` (7 tests): 4p FFA spawns/
  hostiles/elimination order/last team/winner; 2v2 allied damage/auto-attack/
  attack/conversion rejection, tower ally-safety, shared vision, both-enemies
  elimination and human-preferred winner; swapped-team lowest-human winner;
  8p huge boot + deterministic fixed-seed advance snapshot comparison; sheep
  ownership/carry steering under roster teams; per-player AI economies/nation
  resolution (explicit dict overrides roster slot nations, isolated AI acts
  only for its own player); legacy no-roster 2p API/spawns/AI unchanged.
- Phase 2 suites are run with the repository suite runner:
  `SUITES="res://tests/integration/test_multiplayer_world.gd,..." timeout 280
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path
  /home/a/test/game --script /tmp/opencode/run_suite.gd` (run
  `--headless --import` first, `test_code_hygiene` + content validation last).
- New + phase 1/visibility batch: `test_multiplayer_world` (7),
  `test_map_size_presets`, `test_match_roster`,
  `test_multiplayer_map_generation`, `test_multiplayer_map_runtime`,
  `test_visibility_service` — **30 tests, 0 failed**; `test_code_hygiene`
  passes together with `test_multiplayer_world` (11 tests, 0 failed).
- Regression batches run green with the Phase 2 code before concurrent
  balance/HUD edits landed: `test_skirmish_world`,
  `test_fog_of_war_world`, `test_sheep_domestication_world`,
  `test_nation_world`, `test_auto_attack_world` — **77 tests, 0 failed**;
  `test_priest_conversion_world` — **9 tests, 0 failed**;
  `test_building_progression`, `test_worker_tool_rig`,
  `test_battlefield_visuals`, `test_battlefield_vfx`,
  `test_skirmish_animations`, `test_ai_profiles`,
  `test_duel_ai_controller`, `test_skirmish_technology` — **45 tests, 0 failed**.
- **Final required-list run (batch counts, same Phase 2 code):**
  - Batch 1 — `test_multiplayer_world` (7), `test_building_prerequisites_world`
    (8), `test_sheep_domestication_world` (18), `test_auto_attack_world` (8),
    `test_fog_of_war_world` (8), `test_priest_conversion_world` (9),
    `test_skirmish_field` (7), `test_skirmish_naval` (6), `test_skirmish_world`
    (33), `test_nation_world` (13): **117 tests, 3 failed**.
  - Batch 2 — `test_map_size_presets` (3), `test_match_roster` (9),
    `test_multiplayer_map_generation` (4), `test_multiplayer_map_runtime` (2),
    `test_visibility_service` (5), `test_harvest_world` (8),
    `test_roster_expansion` (8), `test_roster_wave2` (11),
    `test_ship_expansion` (8), `test_resource_variety` (4),
    `test_worker_tool_rig` (7), `test_battlefield_vfx` (6),
    `test_skirmish_animations` (4), `test_ai_profiles` (6),
    `test_duel_ai_controller` (3): **88 tests, 0 failed**.
  - Batch 3 — `test_skirmish_ages` (7), `test_skirmish_technology` (11),
    `test_building_progression` (5), `test_battlefield_visuals` (3),
    `test_nation_world` (13), `test_skirmish_naval` (6), `test_skirmish_world`
    (33), `test_skirmish_match` (23): **101 tests, 5 failed**.
  - `tools/run_content_validation.gd`: **PASSED** (0 errors, 6 warnings);
    `test_code_hygiene`: **4 tests, 0 failed**.
- **Concurrent-agent churn note (hand-off):** other agents continued editing
  `data/ages/*.tres`, `data/worker_specializations/*.tres`,
  `data/buildings/campfire.tres`, `scripts/domain/economy/sheep_behavior.gd`,
  `skirmish_match.gd`, HUD scripts and the legacy tests during verification.
  After those agents updated their own age/building tests, `test_skirmish_match`
  (23/23), `test_skirmish_ages`, `test_skirmish_technology` and
  `test_building_progression` are green. Five failures remain in suites we do
  not own, all balance/timing- or sheep-wander-related under the new data:
  1. `test_battlefield_visuals` (2) — its helper requests Feudal with starting
     resources and fails with `not_enough_resources` under the new 180 wood /
     40 stone Feudal cost.
  2. `test_nation_world::test_ironvale_ai_builds_forgehold_and_trains_ironbreaker`
     — AI reaches Feudal 62.1 s, Castle 152.1 s, Forgehold 266.5 s,
     Ironbreaker at **303.7 s** vs the test's 300 s (3000-tick) cap.
  3. `test_skirmish_naval::test_ai_builds_dock_on_shore_and_trains_ship_that_stays_in_water`
     — Dock completes at 47.8 s, first ship launches at **217.1 s** vs the
     test's 190 s bound.
  4. `test_skirmish_world::test_spawn_position_avoids_completed_walls` — a
     wandering player-owned sheep drifts into the wall placement candidate
     (blocked); placement code is unchanged by Phase 2.
  Phase 2's own logic is unaffected: legacy AI still progresses and wins
  (Feudal ~62–210 s, victory ~357 s under the new age costs). Re-run the
  legacy suites after the balance edits settle.

### Hand-off — Agent U (Phase 3: SkirmishMatch / NationSelect)

- Pass the resolved roster as the 4th arg: `world.configure(map, nations,
  GameSettings.get_match_options(), roster)` before `start_match()`. The world
  stores a copy and resolves names/nations again deterministically from
  `roster.seed` (use a positive fixed seed).
- Local human id is 1; AI slots are `roster.get_ai_player_ids()`; use
  `world.get_active_player_ids()` for HUD/minimap loops and
  `world.is_hostile(1, owner)` / `world.get_hostile_player_ids(1)` for
  colors (own blue, allied teal/green, hostile red). `world.get_player_team`
  and `world.get_player_display_name` supply badges/names.
- Result overlay: use `match_ended(winner_player_id)` plus
  `get_winner_player_id()` / `get_winner_team_id()`; roster worlds do not end
  on campfire destruction alone (listen to `player_eliminated(player_id)` for
  defeat feedback). `get_opposing_player_id` returns the first hostile or 0.
- `world.get_roster()` is a defensive copy; keep the authoritative roster in
  `SkirmishMatch` and pass it again on restart/`apply_map_seed` re-configure.
  `world.set_ai_enabled(bool)` toggles every AI slot; `get_ai_controller(id)`
  is null for human slots.

### Hand-off — Agent N (Phase 4: lobby + dedicated skirmish rooms)

- `SkirmishWorld` is headless-safe (no UI/camera dependency): build a fresh
  world per room match with the server roster (`MatchRoster.from_dict` →
  resolved with the shared seed), same `MapGenerator.generate_for_match`
  definition, options and fixed tick order (`world.advance(dt)`); the AI runs
  server-side only, one controller per AI slot in sorted order, using that
  slot's nation/economy.
- Use `world.is_hostile(a, b)` / `get_allied_player_ids` / `get_player_team`
  for team-chat and visibility filtering, and `get_winner_player_id()` /
  `get_winner_team_id()` for room result broadcast.
- `set_roster(roster)` rebuilds AI controllers from the roster's AI slots and
  re-resolves names/nations; call it before `start_match()` (or re-configure
  and restart the world). Phase 2 adds no mid-match human→AI conversion API:
  reconnect-policy `enable_ai_for_slot` should reconfigure a fresh world from
  the updated roster (slot kind AI) or add a dedicated world method — do not
  mutate `_ai_controllers` directly.
- `visibility_service.gd` supports arbitrary active viewer ids (pass through
  `configure(..., viewer_ids)`); keep `conversion_service.gd` unchanged and
  route conversion through `world.request_convert_unit`.

## Phase 3 — SkirmishMatch / NationSelect / MatchSetupState

```gdscript
# NationSelect.press_start(): build roster from UI selections.
var roster := MatchRoster.create_default(selected_player_count, selected_map_size, selected_seed, selected_team_mode)
roster.set_slot_nation(1, selected_player_nation)
for index: int in roster.get_ai_player_ids().size():
    roster.set_slot_nation(index + 2, picked_enemy_nation(index)) # &"" = random
MatchSetupState.configure_match(roster)

# SkirmishMatch boot:
var roster: MatchRoster = consumed.get("roster", {}) # via MatchRoster.from_dict(raw)
if roster == null or roster.get_player_count() < 2:
    roster = MatchRoster.create_default(2, &"duel", 0, &"ffa")
var match_seed: int = roster.seed if roster.seed > 0 else MapGenerator.random_seed()
roster.set_seed(match_seed)
roster.resolve_names(match_seed)
var definition: MapDefinition = MapGenerator.generate_for_match(match_seed, roster.size_id, roster.get_player_count(), base_definition)
map.rebuild_for_definition(definition)
world.configure(map, nations, GameSettings.get_match_options(), roster)
```

- Local skirmish player id = 1; AI slots are `roster.get_ai_player_ids()`.
- `apply_map_seed(seed)` regenerates with current `size_id` / player count;
  restart with `roster.seed == 0` rolls a new random positive seed.
- HUD map title: `"Test Valley · %s · Seed %d"` with `MapSizePreset.get_label(size_id)`
  (plus team size when `get_team_ids().size() > 1`).
- CLI helpers: `--players=<2..8>`, `--map-size=<id>`, `--seed=<int>`; pass through
  `MapSizePreset.normalize` / `is_valid_player_count` / `clampi(seed, 0, MAX_SEED)`.
- UI test hooks: map size chips (`2P/4P/6P/8P/HUGE` via `get_short_label`),
  players stepper 2..capacity, team mode chips from `MatchRoster.get_team_mode_ids()`
  with `MatchRoster.is_team_mode_valid_for_count(mode, count)` dimming, seed
  field + dice (`MapGenerator.random_seed() & MatchRoster.MAX_SEED`).
- Minimap/HUD colors: own blue, allies teal/green, hostiles red; use
  `world.is_hostile(1, owner)` and `world.get_hostile_player_ids(1)`.

## Phase 4 — Multiplayer lobby + dedicated rooms

- `RoomRegistry` / room state stores `roster = MatchRoster.create_lobby(host_peer_id, host_name, &"duel").to_dict()`
  and `host_peer_id`. First join after creation fills lowest open slot via
  `roster.set_player_kind(player_id, &"human", peer_id, display_name)`.
- Host-only RPC `room_settings_requested(peer_id, settings)` → bridge forwards to
  server; server validates `peer_id == room.host_peer_id`, rebuilds roster with
  `MatchRoster.from_dict(room.roster)` and applies bounded host edits:
  `set_map_size`, `set_seed`, `add_ai_slot`, `remove_ai_slot`,
  `set_player_kind` (close/open empty slots), `set_slot_nation`,
  `set_slot_team`/`cycle_slot_team`, `apply_team_mode`. Broadcast `room_updated`.
- Host lobby controls: size chips, AI toggle per slot, nation cycle
  (`NationRegistry.get_nation_ids()` + random), team cycle, team mode chips, seed
  field/random, summary from `get_human_count()/get_ai_count()/get_player_count()`.
  Non-host clients render read-only slots from `get_slot(player_id)`.
- Start gate: `roster.validate_for_start()` empty and all humans ready; show
  first error as reason label. Before simulating call `roster.resolve_names(seed)`
  and persist the resolved roster into room state.
- Simulation choice: `player_count == 2` and `ai_count == 0` → existing
  `DuelRoomSimulation`; otherwise `SkirmishRoomSimulation` builds the same map
  from `MapGenerator.generate_for_match(seed, roster.size_id, roster.get_player_count())`
  and configures an authoritative `SkirmishWorld` with the roster (AI server-only).

## Quick examples

```gdscript
var ffa := MatchRoster.create_default(8, &"huge", 31337, &"ffa")   # 8p FFA
var teams := MatchRoster.create_default(8, &"eight", 2024, &"two_teams") # 4v4
assert_eq(teams.get_team_members(1), [1, 3, 5, 7] as Array[int])

var lobby := MatchRoster.create_lobby(10, "Host", &"four")
lobby.add_ai_slot()                                        # player 2 AI
lobby.set_player_kind(3, &"human", 20, "Guest")            # fills lowest open
lobby.set_slot_ready(1, true); lobby.set_slot_ready(3, true)
lobby.set_player_kind(4, &"closed")
var errors: PackedStringArray = lobby.validate_for_start()
if errors.is_empty():
    lobby.resolve_names(lobby.seed if lobby.seed > 0 else 12345)
    var raw: Dictionary = lobby.to_dict()                  # send over ENet / store
```
