# ADR 0001: Local-host authority and procedural Test Valley for the M0/M1 prototype

- **Status:** Accepted
- **Date:** 2026-12-27
- **Scope:** M0/M1 foundation (single-player local prototype)
- **Related:** `AGENTS.md` §3, §7, §13, §21, §23; `docs/TECHNICAL_DESIGN.md`; `docs/NETWORKING.md`

## Context

Wars of Zurna is a fresh Godot 4.8 project targeting competitive multiplayer hybrid RTS + hero action. The mandatory rules require server authority over all gameplay truth, strict separation of simulation from presentation, typed and testable code, data-driven content, and no unlicensed or unclear assets.

At M0/M1 there is no dedicated server, transport, replication, or final art. The first milestone needs a runnable, headlessly testable vertical slice that proves the RTS camera, world picking, hero selection, and point-and-click movement without painting the architecture into a corner or blocking later multiplayer work.

## Decision

### 1. The local single-player process is the authoritative host, behind `HeroCommandService`

- The prototype runs in one local process that acts as the host authority. There are no RPCs, no ENet peer, and no dedicated server yet.
- Presentation code (`PrototypeInputController`, `HeroSelectionController`, `WorldPicker`) never mutates hero state. It submits move and stop intents to `HeroCommandService` in the application layer.
- `HeroCommandService` validates intents and applies accepted orders to the entity; rejected intents are surfaced as feedback.
- This service boundary is deliberately the same seam a future server will use for command ingress: client intents will arrive over RPC and pass through equivalent validation before any state changes.

### 2. Movement simulation stays tied to a server-safe hero entity

- `HeroEntity` owns order execution via `NavigationAgent3D`; life/health/ownership state lives in the pure domain object `HeroState`. `HeroState` is the only owner of health and emits `health_changed` / `died`.
- Presentation (camera, selection torus, HUD) only reads state and renders it. The HUD health panel is read-only and never writes health.
- Physics layers are split with `CollisionLayers` (`WORLD = 1 << 0`, `HEROES = 1 << 1`); hero bodies collide with the world, not with each other yet. Navigation is baked from `WORLD` geometry only.
- Input actions live in `project.godot`; world commands use `_unhandled_input` so UI clicks never leak into gameplay.

### 3. Test Valley is generated at runtime from pure data, with navigation baked from static colliders

- `MapDefinition` (`data/maps/test_valley.tres`) authors the map: 48×44 m ground, 16 subdivisions, seed, hill height, spawn, playable bounds, and navigation agent/cell settings.
- `TerrainShape` is a pure, deterministic height field with no scene or renderer dependency. `TestValleyMap` samples it at runtime to build a flat-shaded low-poly mesh, vertex colors, and a trimesh static collider.
- Rocks, pines, and the spawn banner are Godot primitive meshes/materials with simplified static colliders; no external assets are imported.
- The `NavigationRegion3D` mesh is baked at runtime from static colliders (`PARSED_GEOMETRY_STATIC_COLLIDERS`, source geometry root children, mask `CollisionLayers.WORLD`) using the definition's agent settings. A zero-polygon bake is treated as an error.
- `HeroDefinition` (`data/heroes/knight.tres`) and `MapDefinition` validate themselves on load and expose human-readable errors.

## Consequences and trade-offs

### Positive

- The complete M0/M1 loop runs early with no external dependencies, addons, or asset-licensing debt.
- Pure rules (`HeroDefinition`, `MapDefinition`, `HeroState`, `TerrainShape`) and order validation are testable headlessly; scene integration tests cover selection, UI click exclusion, navigation movement, and HUD updates.
- The height field and terrain rules are renderer-independent and can be reused on a headless server for movement validation.
- Placeholder visuals are clearly identified and replaceable later without changing gameplay APIs.
- The application-layer command boundary and server-safe entity/state split make the M6 migration incremental rather than a rewrite.

### Negative / trade-offs

- **No real security or multiplayer guarantees yet.** A single local process cannot enforce trust boundaries; "authority" is an architectural discipline, not an enforceable network property until M6. Latency, replication, reconnection, and cheat resistance are unproven.
- **`HeroCommandService` could drift from future RPC needs.** Mitigation: keep validation in application/domain code, add request-ID/rate-limit hooks when the RPC contract is defined, and test rejection paths.
- **Runtime map generation cost.** Terrain meshing and navigation baking happen on scene load. Acceptable for a 48×44 m map with 16 subdivisions; larger maps or server startup budgets may require pre-baked/cached navigation or a server-side alternative.
- **Placeholder presentation.** Primitive rocks/pines/hero visuals are not final art; map layout is defined by data and script rather than hand-authored scenes.
- **Single-hero assumptions.** One hero, one local owner, and no collision between heroes are intentional M1 simplifications that must be revisited for multiple players and armies.

## Migration path to a dedicated server (M6+)

1. Keep domain rules and `HeroCommandService`-style validation authoritative inside a headless server process; the server owns `HeroState` and transforms.
2. Replace local intent submission with RPC ingress that maps validated wire messages (with request IDs and rate limits) to the same command requests; contract details will be documented in `docs/NETWORKING.md` before implementation.
3. Replicate authoritative state and discrete events to clients; clients render read-only view models and limit prediction to the local hero, reconciled to server snapshots.
4. Remove direct client authority paths, then add two-client dedicated-server, invalid-request, duplicate-spend, disconnect, and latency/packet-loss tests.
5. Revisit this ADR when the dedicated server lands: supersede it or add a new ADR covering the RPC contract, transport, tick rate, and disconnect/reconnect policy.

## Revisit triggers

- Starting M6 (dedicated headless server and RPC ingress).
- Adding a second player, hero, or unit type that breaks single-hero/single-owner assumptions.
- Map size or entity counts that make runtime navigation baking a measurable startup or server-budget problem.
- Introducing real art assets that replace procedural placeholders.
