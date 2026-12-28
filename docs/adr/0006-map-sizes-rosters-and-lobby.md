# ADR 0006: Map size presets, rosters, teams and dedicated skirmish rooms

- **Status:** Proposed / in progress (19:52 contract; phase 1 landing, phases 2–4 pending)
- **Date:** 2026-12-27
- **Scope:** 2–8 player skirmish setup, seeded multiplayer maps, teams, lobby AI slots, dedicated skirmish rooms
- **Related:** `AGENTS.md` §7, §8, §11, §14, §15; `docs/MAP_SIZES_PLAYERS_TEAMS_MULTIPLAYER_CONTRACT.md`; `docs/integration/rts_gap_notes.md`; `docs/RTS_GAP_CHECKLIST.md` P0-05 / P1-10; [ADR 0002](0002-duel-combat-ai-and-listen-server-multiplayer.md)

## Context

Wars of Zurna's skirmish is local 1v1 (player vs AI) on a single 48×44 m Test Valley, while multiplayer is limited to 1v1 duel rooms. The design baseline calls for 2–4 player team/FFA matches scaling to 6–8 before considering 12+. Supporting that needs: larger maps with fair multi-spawns and resources, one shared roster/team model for offline setup, lobby UI, server room registry and world/AI logic, plus a network model for authoritative RTS rooms that fits the existing dedicated `DuelRoomSimulation` without forking authority rules.

Constraints:

- Existing 2-player duel world/room behavior and tests must stay byte-compatible (legacy `DuelRoomSimulation`, 2 spawns, same resource counts).
- Server authority: the room server owns `SkirmishWorld`; clients only send validated intents. Hidden info (e.g. fog) must not leak in replication.
- Sequencing avoids concurrent edits on shared files (`skirmish_world.gd` >3500 lines, HUD, networking).

## Decision

### 1. One serializable roster model shared by offline setup, lobby and server

`MatchRoster` (new `scripts/domain/match/match_roster.gd`, Agent M phase 1) with fixed 8 slots (player id = slot index + 1): slot `kind` (`human`/`ai`/`open`/`closed`), `peer_id`, `name`, `nation_id`, `team_id`, `ready`; `size_id`, `seed` (0 = random resolved at start), `team_mode` (`auto`/`ffa`/`two_teams`/`three_teams`/`four_teams`). It provides bounded `to_dict`/`from_dict`, validation (`validate`, `validate_for_start`), deterministic `resolve_names`, team helpers (`is_hostile`, `get_team_members`, `apply_team_mode`) and host mutation helpers (add/remove AI, set nation/team/ready, resize clamps slots). The same model drives offline setup (Agent U), lobby UI, `RoomRegistry` room state and `SkirmishWorld` teams.

### 2. Map size presets and deterministic multi-spawn generation

`MapSizePreset` defines `duel` (2P, 48×44), `four` (4P, 68×64), `six` (6P, 84×78), `eight` (8P, 100×92) and `huge` (8P, 132×124, 1.5× resource density). `MapDefinition` adds `spawn_points`, `map_size_id`, `player_capacity` (legacy fallback when `spawn_points` is empty). `MapGenerator.generate_for_match(seed, size_id, player_count)` delegates to the unchanged legacy path for duel+2 and otherwise deterministically chooses spawns on a ring, lake, river+fords, ridges/passes and forests, validated by `validate_multiplayer_definition` (spawns dry and ≥8 m apart, every spawn connected to every other across fords, resource clusters per spawn plus contested center). `TestValleyMap` exposes `get_spawn_positions()`, `get_spawn_position_for(player_id)`, `get_player_capacity()`, `get_map_size_id()` and rebuilds terrain/nav/resources for larger presets.

### 3. World and AI become player-count agnostic with teams

Agent W phase 2 changes `SkirmishWorld.configure(map, nations, match_options, roster = null)` to use active player ids (legacy default `[1, 2]`, teams `{1:1, 2:2}`), `is_hostile/is_allied`, per-player spawn and economy, allied vision and no friendly-fire/auto-attack/conversion targets; match ends when only one team still owns entities. AI slots run server-side AI controllers; human slots never do. Existing 2-player callers behave identically.

### 4. Multiplayer: dedicated skirmish rooms, deterministic mirror preferred

Agent N phase 4 extends `DedicatedServer`/`RoomRegistry`/`DedicatedServerBridge`/`ServerBrowser` to rooms up to 8 players with host-driven roster settings (AI/team/map-size/seed/nation), `room_updated` broadcasts and `validate_for_start` gating. Rooms with exactly 2 humans and no AI keep the legacy `DuelRoomSimulation`; other rooms use a new server-authoritative `SkirmishRoomSimulation` (fixed tick `SkirmishWorld` + `MatchRoster` + server-side AI). Clients run a deterministic fixed-tick mirror world from the accepted command log seeded identically, with periodic checksum verification and resync snapshot; if deterministic mirroring proves unreliable, the documented fallback is server entity/state snapshot streaming. Human UI requests route through `DedicatedRoomClient` endpoint instead of calling `SkirmishWorld` directly. Minimum phase-4 deliverable: lobby AI/team/map-size/seed controls, server validation, skirmish room simulation and a real multi-process ENet test with at least 2 human clients + 1 AI completing a 3-player team/FFA match.

## Consequences

- **Positive:** one roster/team semantics across offline and online; deterministic seeded maps; legacy 1v1 duel untouched; P0-05 gets a concrete home on the existing dedicated server instead of a parallel skirmish network stack.
- **Trade-offs / risks:** deterministic mirror worlds demand strict separation of authoritative simulation from presentation and careful RNG/command ordering; checksum resync and snapshot fallback must be tested. `skirmish_world.gd` and HUD edits are serialized across Agents V → B → M → W → U → N per lead sequencing. Until phases 2–4 land, skirmish multiplayer is **not** available; checklist items stay `[ ]`.
- **Follow-up:** update `docs/NETWORKING.md`, `GAME_DESIGN.md` and the checklist when each phase lands; measure larger-map navigation bake time and 8-player server tick budget.
