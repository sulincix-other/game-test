# AGENTS.md — WARS OF ZURNA

> **Project type:** Competitive multiplayer Hybrid RTS + Hero Action  
> **Engine:** Godot 4.x  
> **Language:** GDScript (typed)  
> **Visual direction:** Low-poly medieval fantasy  
> **Core pillars:** Hero action, hybrid RTS command, player-built forward settlements, resource economy, territory control  
> **Primary target:** Desktop (Windows/Linux); architecture should not block later macOS or console support  
> **Document role:** This file is the project-wide source of truth for AI coding agents and human contributors.

---

# 0. Instructions for the coding agent

You are working on **Wars of Zurna**, a modular, readable, testable multiplayer game. Your job is not merely to make a feature appear to work in one local scene. Your job is to implement features in a way that remains understandable, testable, network-safe, performant, and extendable.

## 0.1 Non-negotiable rules

1. **Read before changing.** Before editing, inspect the relevant scenes, scripts, resources, project settings, and existing conventions. Do not assume the repository is empty.
2. **Preserve working architecture.** Do not replace systems wholesale when a focused change will solve the problem. Avoid broad refactors unless explicitly requested or technically necessary.
3. **Server authority is mandatory.** The dedicated server owns gameplay truth: movement validation, combat, health, cooldowns, resources, construction, production, unit orders, territory, match timer, and victory. A client may request an action; it may not declare the result.
4. **Never trust client-supplied outcomes.** Do not accept client-submitted health, damage, resource totals, cooldown completion, ownership, production completion, final positions, or match results.
5. **Separate simulation from presentation.** Gameplay rules must not depend on UI nodes, camera nodes, animation state, particles, sound, or client-only effects.
6. **Use typed GDScript.** Add explicit types to public APIs, exported properties, important locals, collections, signals, and return values where practical. Avoid untyped `Variant` propagation.
7. **Prefer composition over giant managers.** Keep systems small and single-purpose. Avoid monolithic `GameManager`, `UnitManager`, `NetworkManager`, or hero scripts.
8. **Data-drive content.** Unit stats, hero abilities, buildings, costs, build times, weapon values, and balance parameters belong in data resources/configuration, not duplicated magic numbers in gameplay code.
9. **Do not add dependencies casually.** Prefer Godot built-ins. Any addon/plugin must have a clear need, license review, version pin, documented setup, and removal plan.
10. **Do not silently add paid or restricted assets.** Prefer genuinely free assets with a compatible license and retain attribution/license records.
11. **No fake completion.** Do not claim a feature is tested unless you actually ran the relevant test or clearly state that it was not run.
12. **Small, reviewable changes.** Implement one coherent vertical slice at a time. Avoid generating hundreds of placeholder files or speculative abstractions.
13. **Keep the project runnable.** After a change, run the most relevant headless/editor/import/test checks available. Fix errors introduced by the change.
14. **Document architectural decisions.** For a new subsystem or non-obvious trade-off, update the relevant docs and, when appropriate, add an ADR under `docs/adr/`.
15. **Do not invent APIs.** Check the installed Godot version and official documentation for exact method names, signal signatures, node properties, and multiplayer behavior.

## 0.2 Speed-first required workflow (mandatory)

**Goal:** finish verified work quickly without weakening server authority, typing, tests, or documentation truth. The user is usually Turkish-speaking, wants concrete results rather than long plans, and expects work to be committed and pushed unless they explicitly say otherwise.

### Fast recon (one pass only)

1. Run `git status --short` and `git log --oneline -5` first. Never overwrite unrelated/uncommitted work; leave unrelated map/WIP files unstaged.
2. Use `grep`/targeted reads for the exact symbols, scenes, tests, and data files touched by the task. Read only relevant ranges; do not re-read the whole repository or repeat prior searches.
3. State acceptance criteria in ≤5 bullets internally/response; skip long speculative designs. Reuse existing services/helpers before adding new ones.
4. Check `docs/HANDOFF.md` and `docs/NEXT_TODO.md` for the current prioritized queue before starting new work.

### Fast implementation

- Make the smallest coherent change. Do not refactor unrelated code or reformat whole files.
- Keep gameplay truth server-side, use typed GDScript, data-drive balance/content, preserve scene/resource references.
- Batch independent tool calls in parallel (multiple greps/reads/shell commands when they do not depend on each other).
- For visual tasks, capture/inspect one focused screenshot or probe instead of iterating blindly; score from screenshots as requested.
- Update `docs/PROJECT_SCORECARD.md`, `docs/NEXT_TODO.md`, `docs/integration/LEAD_CHECKLIST.md` once at the end (new revision, full table, evidence), not repeatedly during work.

### Fast test protocol (this repository)

- Godot binary: `/home/a/test/Godot_v4.8-stable_linux.x86_64`
- Targeted suites command:
  `SUITES="res://tests/unit/foo.gd,res://tests/integration/bar.gd" timeout 240 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd`
- Single method/case after a failure (mandatory rerun scope):
  `SUITES="res://tests/..." TEST_FILTER="test_method_name" timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd`
- **Never** rerun an entire passing suite/batch just to confirm a fix. On failure, rerun only the failing method(s); report exact command/result honestly.
- Long map-generation/scarcity/multiplayer sweeps: run each suite separately or in the background with an adequate timeout (600–1200s). Do **not** bundle many generation sweeps into one 300s command; check output once, do not poll in a loop.
- New/changed `class_name`: refresh class cache once with
  `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --editor --quit`
- **Last two checks (always after code/test changes):**
  1. `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_content_validation.gd`
  2. `SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd`
- Script size budget: ≤1000 lines unless a focused extraction/helper is appropriate; extract helpers (`*_rules.gd`, `*_pose.gd`, `*_sync.gd`) rather than leaving oversized facades.
- For visual changes, record screenshot paths inspected and a brief honest score/assessment.

### Fast delivery / git protocol

- Stage **explicit paths only** (never `git add -A` while unrelated WIP exists; do not stage untracked `.uid` files unless the task explicitly requires them).
- Run `git diff --cached --check`; commit with a concise message covering rules/tests/docs; `git push origin master` when requested or expected by the standing workflow. Subagents never commit/push.
- GitHub release/tag updates: only when explicitly requested; tag pushes (`v*`) trigger `.github/workflows/release.yml` (no `gh` CLI installed locally; monitor public API/curl if needed).
- Update handoff docs at the end if work remains (`docs/HANDOFF.md`, `docs/NEXT_TODO.md`).

### Response format (concise)

Use: **Plan** (≤5 bullets) → **Changes** (files/rules) → **Validation** (exact commands + pass/fail/not run) → **Remaining** (known limits/next step). Always include the FULL 40-row scorecard table as required by the standing user rule; do not paste large code blocks into chat.

---

# 1. Game vision and design pillars

## 1.1 High concept

Wars of Zurna is a real-time competitive multiplayer game combining:

- **Hero action:** each player directly commands one hero using RTS-style point-and-click movement and targeted abilities.
- **Hybrid RTS:** players select groups of units and issue high-level orders instead of micro-managing every soldier continuously.
- **Field construction:** there is no permanent pre-existing main base. Players establish forward camps, production buildings, resource depots, towers, and support structures across the map.
- **Economy:** workers gather wood, stone, and gold from contested locations.
- **Territory control:** strategic sites generate score and/or economic advantages.
- **Counter-based combat:** infantry, spearmen, archers, cavalry, siege, and support units have clear strengths and weaknesses.

The intended feel is a readable, approachable RTS with meaningful hero combat and short competitive matches—not a full-length traditional RTS and not a pure MOBA.

## 1.2 Current design baseline

Treat these as initial design targets, not immutable balance truths:

| Area | Baseline |
|---|---|
| Camera | 3D RTS camera, mouse edge pan/drag, wheel zoom, Q/E rotate |
| Hero movement | Right-click ground to move; right-click valid enemy to attack |
| Selection | Left-click select; drag box-select; Shift add/remove or queue |
| Army | Hybrid group orders: move, attack, attack-move, defend, follow, retreat, hold |
| Construction | Place buildings on valid terrain during match |
| Permanent base | None |
| Resources | Wood, stone, gold |
| Workers | Gather, deliver, build, repair |
| Hero classes | Knight, Ranger, Rogue, Commander (initial design set) |
| Units | Militia, Swordsman, Spearman, Archer, Crossbowman, Cavalry, Catapult, Healer |
| Buildings | Campfire, Barracks, Archery Range, Stable, Workshop, Watchtower, Resource Camp, Blacksmith, Healing Shrine |
| Match length | Target 8–15 minutes; tune around 12 minutes |
| Initial modes | 2v2 Conquest and FFA prototype; prioritize one mode first |
| Initial prototype | 2–4 players; one map; two heroes; four unit types; five building types |
| Later scale target | Test 6–8 players before considering 12+ |
| Visuals | Low-poly medieval fantasy; clear silhouettes and strong team readability |

Do not implement all content at once. Keep this baseline in `docs/GAME_DESIGN.md` and update both places when a deliberate design decision changes.

## 1.3 Design principles

- **Readability over visual noise.** Players must understand units, teams, selection, attack range, health, and territory at a glance.
- **Decisions over clicks.** Group orders and sensible unit AI should reduce repetitive micro.
- **Counterplay over hard counters.** Unit matchups should matter without making a unit completely useless.
- **Comebacks over snowballing.** Economic advantage should matter but not make the match decided too early.
- **Short feedback loops.** Gathering, building, producing, fighting, and capturing should create visible progress quickly.
- **Fair competition.** Server validation and deterministic rules are more important than client-side convenience.
- **Content should be replaceable.** A free placeholder model should be replaceable by a better model without rewriting gameplay logic.

---

# 2. Scope control and milestone priorities

## 2.1 Vertical slice first

The first playable vertical slice must prove this complete loop:

1. Two or more clients join one dedicated server.
2. Each player spawns one hero.
3. Player selects and moves the hero with RTS mouse controls.
4. Player selects a worker and orders it to gather a resource.
5. Player requests a building placement.
6. Server validates cost, terrain, distance, ownership, and build limits.
7. Worker constructs the building.
8. Player produces a basic unit.
9. Player selects a unit group and issues a move/attack order.
10. Players can fight and capture one objective.
11. Match ends correctly and all clients agree on the result.

A feature is not “done” if only the host can use it, if clients disagree on state, or if it works only with a single unit.

## 2.2 Recommended milestones

### M0 — Project foundation
- Godot project and version documented.
- Input map configured.
- Folder conventions established.
- Basic test map and placeholder assets.
- CI/headless validation command documented.
- No multiplayer gameplay complexity yet.

### M1 — RTS controls and hero
- Camera pan/zoom/rotate.
- Ground picking and UI input exclusion.
- Hero selection and point-and-click movement.
- Navigation path following.
- Basic attack target selection.
- Selection indicator and health display.

### M2 — Unit selection and orders
- Click and drag selection.
- Selection filtering by ownership.
- Group selection and hotkeys.
- Move, attack, attack-move, defend, follow, retreat, hold.
- Basic formation slots.
- Server-side order validation, even in a local-host prototype.

### M3 — Economy and workers
- Resource nodes and finite/regenerating resource rules.
- Worker gathering and delivery.
- Resource accounting on server.
- Resource UI as a replicated read-only view.
- Worker death, cancellation, and reassignment.

### M4 — Construction and production
- Building ghost preview.
- Terrain, overlap, slope, distance, and ownership validation.
- Construction progress and interruption.
- Production queue and unit spawn.
- Building damage, destruction, repair.

### M5 — Combat and hero abilities
- Damage pipeline.
- Armor and damage types if needed.
- Unit counter relationships.
- Hero abilities, cooldowns, targeting, death, respawn.
- Combat event replication and visual feedback.

### M6 — Multiplayer hardening
- Dedicated headless server export.
- Join/leave and disconnect handling.
- Server authority for all gameplay.
- Reconnection policy.
- Interest management.
- Lag simulation and packet-loss testing.
- Anti-cheat validation and rate limits.

### M7 — Match and territory
- Lobby/team assignment.
- Match phases and timer.
- Capture objectives.
- Score and victory rules.
- Post-match result.
- Rematch/return-to-lobby flow.

### M8 — Content and polish
- Additional heroes, units, buildings, maps.
- Audio, VFX, animation, UI polish.
- Accessibility and settings.
- Performance profiling.
- Closed playtest and balance iteration.

Do not skip milestones just to add more units or decorative content.

---

# 3. Architecture principles

## 3.1 Layer boundaries

Keep the following layers separate:

### Presentation layer (client)
Owns:
- Camera and camera input.
- Selection visuals.
- UI and HUD.
- Animation playback.
- Particles, sounds, floating damage text.
- Local prediction/interpolation.
- Building placement preview.
- Input interpretation.

Must not own:
- Final damage.
- Final health.
- Resource totals.
- Construction completion.
- Unit ownership.
- Match score.
- Victory result.

### Application/gameplay layer
Owns:
- Game use cases and commands.
- Rules orchestration.
- Match flow.
- Unit orders.
- Construction requests.
- Production requests.
- Territory capture logic.

### Domain/simulation layer
Owns:
- Authoritative game state.
- Health and damage rules.
- Movement constraints.
- Economy rules.
- Unit state machines.
- Building state.
- Ability cooldowns.
- Match scoring.

Should be as independent of scene presentation as practical. Pure logic should be testable without rendering.

### Infrastructure layer
Owns:
- ENet peer setup.
- RPC transport.
- Serialization.
- Persistence.
- Logging.
- Server bootstrap.
- Metrics and diagnostics.

### Content/data layer
Owns:
- Unit definitions.
- Hero definitions.
- Ability definitions.
- Building definitions.
- Resource definitions.
- Balance configuration.
- Asset/license metadata.

## 3.2 Avoid a monolithic manager

Do not create one `GameManager.gd` that handles networking, combat, economy, AI, UI, spawning, and victory.

Prefer narrow services such as:

- `MatchFlowService`
- `PlayerRegistry`
- `EntityRegistry`
- `CommandValidator`
- `HeroService`
- `UnitOrderService`
- `CombatService`
- `EconomyService`
- `ConstructionService`
- `ProductionService`
- `TerritoryService`
- `SpawnService`
- `ReplicationService`

Only introduce a service when it has a clear responsibility. Avoid creating abstractions for hypothetical future needs.

## 3.3 Dependency direction

Use this dependency direction:

`Presentation -> Application -> Domain`

Infrastructure implements interfaces/adapters needed by application/domain. Domain must not depend on UI, audio, camera, or concrete network nodes.

Avoid circular dependencies. Use signals/events or narrow interfaces to communicate across boundaries.

## 3.4 Scene composition

Prefer small scenes composed from reusable components. Example hero scene:

```text
Hero (CharacterBody3D)
├── VisualRoot
│   ├── Model
│   ├── AnimationTree
│   └── WeaponSocket
├── CollisionShape3D
├── NavigationAgent3D
├── SelectionIndicator
├── HealthBarAnchor
└── Audio/VFX anchors
```

Gameplay components should be reusable and not rely on exact visual child names where avoidable.

---

# 4. Recommended repository structure

Use this structure as a target. Adapt to the existing repository rather than moving everything in one disruptive refactor.

```text
res://
├── addons/                       # Reviewed third-party addons only
├── assets/
│   ├── characters/
│   │   ├── heroes/
│   │   ├── infantry/
│   │   ├── cavalry/
│   │   └── workers/
│   ├── buildings/
│   ├── environment/
│   │   ├── terrain/
│   │   ├── vegetation/
│   │   ├── rocks/
│   │   └── props/
│   ├── animations/
│   ├── audio/
│   │   ├── music/
│   │   ├── sfx/
│   │   └── ambience/
│   ├── vfx/
│   ├── materials/
│   ├── textures/
│   ├── fonts/
│   └── ui/
├── data/
│   ├── heroes/
│   ├── abilities/
│   ├── units/
│   ├── buildings/
│   ├── resources/
│   ├── maps/
│   └── balance/
├── scenes/
│   ├── bootstrap/
│   ├── menus/
│   ├── lobby/
│   ├── match/
│   ├── maps/
│   ├── entities/
│   │   ├── heroes/
│   │   ├── units/
│   │   ├── workers/
│   │   ├── buildings/
│   │   └── resource_nodes/
│   ├── effects/
│   └── ui/
├── scripts/
│   ├── core/
│   ├── domain/
│   │   ├── entities/
│   │   ├── combat/
│   │   ├── economy/
│   │   ├── construction/
│   │   ├── production/
│   │   ├── territory/
│   │   └── match/
│   ├── application/
│   │   ├── commands/
│   │   └── services/
│   ├── presentation/
│   │   ├── camera/
│   │   ├── selection/
│   │   ├── hud/
│   │   └── feedback/
│   ├── networking/
│   ├── ai/
│   ├── infrastructure/
│   └── utilities/
├── tests/
│   ├── unit/
│   ├── integration/
│   ├── multiplayer/
│   └── fixtures/
├── docs/
│   ├── GAME_DESIGN.md
│   ├── TECHNICAL_DESIGN.md
│   ├── NETWORKING.md
│   ├── ASSET_CREDITS.md
│   ├── TESTING.md
│   ├── CONTRIBUTING.md
│   └── adr/
├── server/
│   └── export_presets/           # If server exports are stored separately
└── project.godot
```

Keep files grouped by feature once the project grows. If `scripts/` becomes hard to navigate, prefer a feature folder with its scene, script, data, and tests together, but keep the chosen convention consistent.

---

# 5. GDScript readability and coding standards

## 5.1 Naming

Use Godot conventions consistently:

- Files and folders: `snake_case.gd`, `snake_case/`
- Variables/functions: `snake_case`
- Classes: `PascalCase`
- Constants: `UPPER_SNAKE_CASE`
- Signals: past-tense or event-like names (`health_changed`, `unit_died`)
- Enums: descriptive names; enum members in `UPPER_SNAKE_CASE` if project convention supports it.
- Node names: concise `PascalCase` or descriptive names consistently.

Examples:
- `HeroController.gd`
- `EconomyService.gd`
- `health_changed`
- `request_building_placement()`
- `MAX_UNITS_PER_PLAYER`

Avoid vague names such as `data`, `thing`, `manager2`, `do_action`, `temp`, `x1`, or `new_script`.

## 5.2 Script layout

Use a predictable order:

1. `class_name` (when useful)
2. `extends`
3. `@tool` only when truly needed
4. Signals
5. Enums
6. Constants
7. Exported properties
8. Public properties
9. Private/internal state
10. Lifecycle methods
11. Public API
12. Private helpers

Keep one main responsibility per script. A script that regularly exceeds roughly 300–500 lines is a review signal, not an automatic violation. Split by responsibility when it improves clarity.

## 5.3 Types and return values

Prefer:

```gdscript
var current_health: float = 100.0
var owner_peer_id: int = 0
var selected_unit_ids: Array[int] = []

func apply_damage(amount: float, source_id: int) -> void:
    if amount <= 0.0:
        return

    current_health = maxf(current_health - amount, 0.0)
```

Avoid ambiguous APIs:

```gdscript
func do_thing(data):
    ...
```

Use a named type, typed dictionary contract, or dedicated Resource for structured data.

## 5.4 Functions

- One function should perform one coherent operation.
- Keep functions short enough to understand without scrolling excessively.
- Use guard clauses for invalid states.
- Avoid deeply nested conditionals.
- Avoid long parameter lists; use a typed request object when there are many related values.
- Avoid hidden side effects in getters.
- Avoid returning mutable internal collections directly when callers could corrupt state.
- Do not use `await` in authoritative simulation paths unless the asynchronous behavior is intentional and race-safe.

## 5.5 Comments and documentation

Comments should explain **why**, constraints, non-obvious behavior, or a networking/security requirement. Do not narrate obvious code.

Use doc comments for public service APIs and non-trivial algorithms. Update comments when behavior changes.

## 5.6 Error handling

- Validate external input at boundaries.
- Use explicit error results or signals for expected failures.
- Log unexpected failures with enough context.
- Do not silently swallow errors.
- Do not spam logs every frame.
- Never log passwords, tokens, private player data, or authentication secrets.

## 5.7 Magic numbers

Do not scatter balance values through scripts. Put gameplay tuning in data resources/configuration. Constants are appropriate for true technical invariants, protocol limits, or fixed algorithm thresholds.

## 5.8 Avoid premature abstraction

Do not build a generic framework for one use case. Implement the simplest clean design that supports current requirements and the next known extension. Refactor when a second real use case proves the abstraction.

---

# 6. Data-driven game content

Use custom `Resource` classes for authored game definitions.

Recommended definitions:

- `HeroDefinition`
- `AbilityDefinition`
- `UnitDefinition`
- `BuildingDefinition`
- `ResourceNodeDefinition`
- `WeaponDefinition`
- `MapDefinition`
- `MatchRulesDefinition`

A definition is immutable during a match. Runtime state (health, cooldown remaining, current order, inventory, owner) belongs to runtime entities, not the shared definition resource.

Example:

```gdscript
class_name UnitDefinition
extends Resource

@export var unit_id: StringName
@export var display_name: String
@export var max_health: float = 100.0
@export var move_speed: float = 4.0
@export var attack_damage: float = 10.0
@export var attack_range: float = 2.0
@export var attack_interval: float = 1.0
@export var wood_cost: int = 0
@export var stone_cost: int = 0
@export var gold_cost: int = 0
@export var train_time_seconds: float = 5.0
@export var population_cost: int = 1
@export var scene: PackedScene
```

Rules:
- Give every content item a stable ID (`unit.spearman`, `building.barracks`).
- Do not use display names as identifiers.
- Validate definitions on load.
- Reject negative costs, invalid cooldowns, missing scenes, and duplicate IDs.
- Keep balance data versioned.
- Never let clients send arbitrary resource paths to the server.
- Server resolves IDs against its trusted registry.

---

# 7. Multiplayer architecture and security

## 7.1 Authority model

Use a dedicated server as the only authority for match state.

The server owns:
- Entity creation and destruction.
- Peer-to-player mapping.
- Player/team ownership.
- Hero movement validation and final transform.
- Unit movement and orders.
- Damage, healing, death, respawn.
- Cooldowns and ability outcomes.
- Resource gathering and spending.
- Building placement, construction, repair, destruction.
- Unit production and population.
- Territory and score.
- Match timer and result.

Clients own:
- Input capture.
- Camera.
- Selection UI.
- Local visual effects.
- Local animation presentation.
- Interpolation and permitted prediction.
- Audio and cosmetic presentation.

## 7.2 Command-request model

A client sends an intent/request, not an outcome.

Good:
- “Move my hero toward this world position.”
- “Order my selected group to attack entity 412.”
- “Request a barracks at this location.”
- “Request one archer from building 90.”

Bad:
- “Set my hero position to this transform.”
- “Set enemy health to zero.”
- “Add 500 gold.”
- “Finish this building.”
- “Spawn 20 cavalry.”
- “Declare my team winner.”

Every command must validate:
- Sender is connected and assigned to a player.
- Entity belongs to that player or is an allowed shared entity.
- Match phase allows the action.
- Target exists and is valid.
- Position is within world bounds and allowed range.
- Cooldown is ready.
- Resources/population/building caps are sufficient.
- Command frequency is within rate limits.
- The command is not stale or duplicated where sequence IDs are used.

## 7.3 RPC safety

- Use explicit RPC modes and transfer modes.
- Do not expose unrestricted client-callable server methods.
- Do not use `any_peer` without validating `multiplayer.get_remote_sender_id()`.
- Do not trust a peer ID included in the request payload; derive sender identity from the network layer.
- Avoid reliable delivery for high-frequency movement snapshots.
- Use reliable delivery for important discrete events such as building created, purchase accepted, match ended.
- Add sequence numbers or request IDs where duplicate requests could spend resources twice.
- Keep payloads compact and bounded.
- Validate arrays and strings to prevent oversized or malformed payloads.
- Rate-limit requests per peer and per command category.

## 7.4 Networking update strategy

Initial targets for profiling (not guarantees):
- Server simulation: 20–30 ticks per second.
- Hero snapshots: 10–20 per second.
- Nearby combat units: 10–15 per second.
- Distant units: 2–5 per second or event-based.
- Economy/building changes: event-driven.
- UI-only cosmetic events: client-side.

Use interpolation for remote entities. Use carefully bounded local prediction for the local hero only if required for responsiveness. Reconcile to server snapshots. Do not let client prediction alter authoritative resources, damage, construction, or match outcomes.

## 7.5 Interest management

Partition the map into spatial cells/sectors. For each client, replicate:
- Nearby visible enemies.
- Nearby allies.
- Owned units/buildings.
- Relevant objective state.
- Team-shared information allowed by game rules.

Do not send hidden enemy positions merely because the server knows them. Visibility and fog-of-war rules must be applied before replication. Start with simple radius/cell filtering; optimize only after profiling.

## 7.6 Disconnect and reconnect

Define and document:
- Whether a disconnected player becomes AI-controlled, idle, or leaves.
- Reconnect window.
- Whether the hero becomes invulnerable during reconnect (prefer no special invulnerability unless designed).
- What happens to that player's units and buildings.
- How abandoned matches are resolved.
- How team size imbalance is handled.

Do not improvise inconsistent behavior in separate scripts. Centralize policy in match rules.

## 7.7 Dedicated server

The server should run headless and not load unnecessary visual assets. It should not instantiate cameras, UI, audio, particles, or high-detail render models. Prefer shared gameplay scenes with server-safe presentation components disabled, or separate server entity representations if profiling justifies it.

Test server export separately from editor play mode.

---

# 8. Movement, navigation, and group formations

## 8.1 Hero movement

- Client raycasts from mouse position to walkable world.
- Client sends a desired destination.
- Server validates map bounds, movement state, ownership, and allowed terrain.
- Server updates authoritative navigation/movement.
- Client displays predicted/interpolated motion.
- Server snapshots reconcile the client.

Do not trust client-supplied velocity or final position.

## 8.2 Unit movement

Use high-level group destinations and formation slots. Do not assign every unit the exact same destination.

Initial formations:
- Line
- Column
- Wedge
- Loose/defensive spread

A formation system should:
1. Receive group destination and facing.
2. Calculate slot positions.
3. Assign units to slots.
4. Reassign when a unit dies or becomes blocked.
5. Avoid excessive slot reshuffling.
6. Fall back to local steering when a slot is unreachable.

## 8.3 Navigation performance

- Do not force every unit to recalculate a path every frame.
- Repath only on destination change, blocked path, or timed interval.
- Stagger path updates across frames.
- Use simple steering for short local movement.
- Profile navigation with the maximum intended unit count.
- Keep collision geometry simpler than render geometry.
- Consider shared group paths with local offsets at scale.

---

# 9. Combat, abilities, and AI

## 9.1 Combat pipeline

All combat should pass through a centralized, testable damage pipeline:

1. Validate attacker and target.
2. Validate range and line of sight if applicable.
3. Validate attacker state and cooldown.
4. Resolve base damage.
5. Apply damage modifiers and armor.
6. Apply shields/resistances.
7. Apply damage to authoritative health.
8. Trigger death if health reaches zero.
9. Emit combat event.
10. Replicate the result.
11. Play client-side feedback.

Avoid each unit script implementing its own inconsistent damage rules.

## 9.2 Ability definitions

An ability definition should include:
- Stable ID.
- Display name and description.
- Cooldown.
- Cast time if applicable.
- Range.
- Target type.
- Area radius.
- Resource/mana cost if used.
- Gameplay effect parameters.
- Icon and optional presentation scene.
- Server validation policy.

Client may show an aim preview, but server resolves the final effect.

## 9.3 Unit AI

Use small state machines or behavior components. Avoid a single giant AI script.

Typical states:
- Idle
- Moving
- Following
- Attacking
- Defending
- Gathering
- Delivering
- Building
- Repairing
- Retreating
- Dead

AI decisions should be authoritative and preferably run on the server. Use decision intervals rather than recalculating every unit's full decision tree every frame.

## 9.4 Counter system

Use soft counters and clear visual/audio cues:
- Spearmen threaten cavalry.
- Cavalry threatens ranged units and siege.
- Archers pressure light infantry.
- Crossbowmen pressure armored infantry.
- Siege threatens buildings and towers.
- Infantry protects ranged and siege units.

Avoid absolute counters. A counter should usually win with sensible positioning, not automatically.

---

# 10. Economy and construction rules

## 10.1 Resource authority

The server owns all resource totals. Clients display replicated values.

Every spending request should be atomic:
1. Validate player and match state.
2. Validate cost.
3. Validate limits.
4. Deduct resources once.
5. Create/queue the requested action.
6. Return success/failure.
7. Replicate updated state.

If creation fails after deduction, refund according to a defined transaction policy. Prevent double spending with request IDs or server-side action IDs.

## 10.2 Worker behavior

Workers can:
- Gather wood, stone, gold.
- Deliver to a valid drop-off.
- Construct owned buildings.
- Repair eligible owned buildings.
- Receive move/stop/return commands.

Define what happens when:
- Resource node is depleted.
- Drop-off is destroyed.
- Worker is interrupted.
- Worker dies while carrying resources.
- Building placement is cancelled.
- Player disconnects.

## 10.3 Construction placement

Client:
- Shows a transparent placement preview.
- Shows valid/invalid state based on local approximate checks.
- Sends building ID and transform request.

Server:
- Resolves building ID from trusted content registry.
- Validates player ownership and build limits.
- Validates resource cost.
- Validates map bounds, slope, terrain tags, water, collision/overlap, exclusion zones, proximity, and territory restrictions.
- Deducts cost atomically.
- Spawns authoritative construction site.
- Assigns workers and progresses construction.

The client preview is advisory only. Server validation is final.

## 10.4 Anti-spam and build limits

- Set a per-player building cap.
- Set a maximum number of active construction requests.
- Enforce minimum spacing where needed.
- Prevent construction inside protected spawn zones or objective volumes unless explicitly allowed.
- Prevent excessive production queues.
- Validate worker/building assignment distance.

---

# 11. Match flow and territory

## 11.1 Match states

Use a clear state machine:
- WaitingForPlayers
- Lobby
- Loading
- Countdown
- InProgress
- SuddenDeath (optional)
- Completed
- ReturningToLobby

Only the match flow service should transition match state.

## 11.2 Territory capture

Each objective should have:
- Stable ID.
- Capture radius/volume.
- Capture duration/rate.
- Team ownership.
- Contest rules.
- Score or resource benefit.
- Visibility/notification settings.

Server calculates capture. Clients render progress. Define tie/contested behavior and what happens when no team remains in the area.

## 11.3 Victory

Start with one clear victory condition: conquest score at target or highest score when time expires. Add structure destruction as an alternate mode later.

The server alone decides the result. Clients must never calculate a final winner.

---

# 12. UI, input, accessibility, and feedback

## 12.1 Input map

Centralize input actions in Project Settings or a documented input configuration:
- `camera_pan_up/down/left/right`
- `camera_drag`
- `camera_zoom_in/out`
- `camera_rotate_left/right`
- `select`
- `command`
- `add_to_selection`
- `queue_order`
- `stop`
- `attack_move`
- `group_1` through `group_5`
- `toggle_build_menu`
- `cancel_action`

Do not hard-code physical key checks throughout scripts. Use action names and support rebinding.

## 12.2 UI rules

- UI must not directly modify domain state.
- UI sends application commands.
- UI reads replicated state/view models.
- UI should show disabled reasons (not enough resources, invalid terrain, max buildings).
- Avoid blocking gameplay with oversized modal windows.
- Use consistent iconography and color.
- Distinguish team colors with shape/silhouette as well as color for accessibility.
- Support scalable UI and configurable text size.
- Keep critical information readable at common desktop resolutions.

## 12.3 Feedback

Every important action should have feedback:
- Valid/invalid building placement.
- Resource gathered.
- Unit production started/completed.
- Command accepted/rejected.
- Ability ready/cooldown.
- Objective contested/captured.
- Unit selected/deselected.
- Building damaged/destroyed.

Use sound/VFX for feedback, but never use visual effects as the source of gameplay truth.

---

# 13. Low-poly art direction and free asset pipeline

## 13.1 Art direction

Visual target:
- Low-poly medieval fantasy.
- Readable silhouettes.
- Clear team identity.
- Saturated but controlled palette.
- Terrain with broad color blocks.
- Buildings with distinct rooflines.
- Units readable at normal RTS zoom.
- Minimal tiny surface detail.
- Strong selection rings and health bars.
- Consistent scale and lighting.

Avoid mixing realistic PBR assets, cartoon assets, pixel art, and unrelated stylized packs without a deliberate art pass.

## 13.2 Asset source policy

Prefer assets from sources with explicit, verifiable licenses. Potential discovery sources include:
- Kenney (many assets use CC0; verify each package's included license).
- Quaternius (check the license attached to the specific pack and current terms).
- OpenGameArt (license varies per asset; verify each item).
- itch.io free asset packs (license varies; verify the individual pack).
- Poly Haven (CC0 assets; verify suitability and download terms).
- ambientCG (CC0 assets; primarily materials/HDRIs).
- Freesound (license varies by sound; verify attribution and commercial-use terms).

These are discovery sources, not blanket permission to use every asset they host. Never assume a website's entire catalog has one license.

## 13.3 License rules

Before importing an external asset:
1. Identify the exact creator and asset/package name.
2. Find the license attached to that exact asset.
3. Confirm whether commercial use is allowed.
4. Confirm whether modification is allowed.
5. Confirm whether redistribution inside a game is allowed.
6. Confirm attribution requirements.
7. Confirm whether source files or editable files have separate terms.
8. Save a copy of the license text or a stable license reference.
9. Record the original source URL and download date.
10. Record modifications made by this project.

Do not import:
- “Free for personal use” assets into a commercial-intended project without permission.
- Assets marked non-commercial (NC) if commercial release is possible.
- Assets with unclear or missing license.
- Assets ripped from commercial games.
- Trademarked characters/logos without permission.
- AI-generated or marketplace assets with unclear ownership/terms.
- Paid assets from unauthorized mirrors.

When uncertain, do not use the asset until the license is clarified or a replacement is found.

## 13.4 Attribution and asset register

Maintain `docs/ASSET_CREDITS.md` with one entry per external asset/package:

```text
Asset/package:
Creator:
Source URL:
Download date:
License:
License URL or local license file:
Commercial use allowed:
Modification allowed:
Attribution required:
Required attribution text:
Files imported:
Project modifications:
Notes:
```

Keep license files beside the relevant asset package where practical, e.g. `assets/characters/kenney_pack/LICENSE.txt`. Do not remove original attribution or license files.

## 13.5 Import pipeline

- Keep original downloaded archives outside the runtime asset folder or in a clearly marked `source_archives/` directory excluded from export.
- Import only files actually used.
- Use consistent naming and directory structure.
- Convert textures to suitable Godot import settings.
- Prefer GLB/glTF for 3D assets where practical.
- Verify scale, orientation, origin, skeleton, animation names, material setup, and collision.
- Use simplified collision meshes; do not use detailed render meshes as dynamic collision by default.
- Create reusable scenes around imported models rather than attaching gameplay scripts to third-party model files.
- Do not modify vendor files in-place if a wrapper scene/material override can do the job.
- Keep a record of asset replacements so licenses remain traceable.

## 13.6 Free asset fallback strategy

If a suitable free asset cannot be found:
1. Use a consistent primitive placeholder.
2. Keep the gameplay scene and data definition independent from the model.
3. Add an `art_status` note to the asset tracker.
4. Do not block core gameplay on final art.
5. Replace the placeholder later without changing gameplay APIs.

Use simple low-poly placeholders made from primitive meshes when needed. Do not generate or download unlicensed assets just to make a scene look finished.

---

# 14. Performance and scalability

## 14.1 Performance targets

Initial goals to measure on agreed reference hardware:
- Stable frame pacing at 60 FPS on target client hardware.
- No repeated long frame spikes during mass movement or combat.
- Server tick remains within its simulation budget.
- Network traffic scales with nearby relevant entities, not total map entity count.
- Loading and match transition times are measured and tracked.

Do not claim targets are met without profiling on actual hardware.

## 14.2 Rendering

- Use MultiMesh for repeated vegetation/rocks where suitable.
- Use LOD/visibility ranges for distant objects.
- Use occlusion culling where scene geometry benefits.
- Avoid excessive transparent materials and overdraw.
- Limit dynamic shadow casters.
- Use baked lighting for static environments where appropriate.
- Keep VFX short-lived and pooled if spawn volume is high.
- Profile draw calls, GPU time, memory, and frame time.

## 14.3 Simulation

- Use fixed/tick-based authoritative simulation where practical.
- Stagger AI decision updates.
- Avoid per-frame expensive searches.
- Use spatial partitioning for nearby entity queries.
- Use squared-distance comparisons when only comparing distances.
- Pool frequently spawned short-lived effects/projectiles if profiling shows allocation overhead.
- Avoid unnecessary physics bodies for decorative objects.
- Use simplified collision for large armies.

## 14.4 Large map

Start with one compact but strategically varied map. Expand to larger maps only after proving:
- Players encounter each other often enough.
- Resource travel time is acceptable.
- Camera navigation remains comfortable.
- Network replication remains bounded.
- AI navigation remains stable.

Do not build a 1000×1000 m streamed world before the core loop is fun.

---

# 15. Testing strategy

## 15.1 Test pyramid

### Unit tests
Test pure rules:
- Resource cost and affordability.
- Damage and armor calculations.
- Cooldown timing.
- Building placement validation.
- Population limits.
- Capture progress.
- Victory score.
- Unit counter modifiers.

### Integration tests
Test interactions:
- Worker gathers and delivers.
- Worker constructs building.
- Building produces unit.
- Unit group receives order.
- Hero ability damages valid target.
- Building destruction updates ownership/production.
- Match ends at correct score/time.

### Multiplayer tests
Test:
- Two clients join one dedicated server.
- Different clients cannot control each other's units.
- Invalid resource spend is rejected.
- Duplicate build/train requests do not double-spend.
- Disconnected client is handled according to policy.
- Late/invalid commands do not corrupt state.
- Clients converge to the same authoritative state.
- High latency and packet loss do not break match logic.

### Performance tests
Test maximum intended:
- Players.
- Units per player.
- Workers.
- Buildings.
- Resource nodes.
- Projectiles/effects.
- Simultaneous path requests.

## 15.2 Manual test checklist

Before merging a gameplay feature:
- [ ] Works for host and remote client.
- [ ] Works with two or more players.
- [ ] Invalid requests are rejected.
- [ ] Ownership is enforced.
- [ ] Disconnect behavior is safe.
- [ ] No repeated errors/warnings in output.
- [ ] No UI input leaks into world commands.
- [ ] Scene can be loaded independently where intended.
- [ ] Performance is acceptable at expected entity count.
- [ ] Relevant documentation is updated.

## 15.3 Test reporting

Every implementation summary must list:
- What was implemented.
- Files created/changed.
- Tests executed.
- Exact result of each test.
- Tests not run and why.
- Known bugs/limitations.
- Suggested next task.

Never state “all tests pass” if only the editor opened successfully.

When fixing a test failure, rerun only the failing test/case (not the whole suite or batch). Report which single test was rerun and its exact result; do not present previously passing tests as freshly rerun.

---

# 16. Version control and collaboration

- Use Git.
- Commit small, coherent changes.
- Do not commit `.godot/` cache contents.
- Do not commit exported builds unless the repository explicitly tracks releases.
- Do not commit credentials, API keys, private server addresses, or player personal data.
- Keep `.gitignore` appropriate for Godot and the chosen tooling.
- Use descriptive commit messages.
- Avoid unrelated formatting churn.
- Do not overwrite user changes without inspecting `git diff`.
- Do not reset, force-push, or delete branches unless explicitly requested.
- Use feature branches for substantial systems where practical.

For scenes/resources, avoid unnecessary reordering or full-file rewrites because they create noisy diffs.

---

# 17. Documentation requirements

Keep these documents current:

- `README.md`: project overview, requirements, how to open/run.
- `docs/GAME_DESIGN.md`: current rules, modes, content, controls, balance assumptions.
- `docs/TECHNICAL_DESIGN.md`: architecture and scene/system boundaries.
- `docs/NETWORKING.md`: authority model, RPC contracts, replication, ports, server launch.
- `docs/TESTING.md`: how to run unit, integration, multiplayer, and performance tests.
- `docs/ASSET_CREDITS.md`: every third-party asset and license.
- `docs/CONTRIBUTING.md`: code conventions, branching, review, asset intake.
- `docs/adr/`: architectural decision records for significant choices.

When a decision changes, update the source document in the same task.

---

# 18. Security, privacy, and operational concerns

- Do not store passwords or authentication tokens in the repository.
- Use environment variables or a secure deployment secret store for server secrets.
- Do not expose administrative server actions to normal clients.
- Validate player display names and chat input.
- Rate-limit chat and gameplay command traffic.
- Avoid logging private information.
- Do not trust client timestamps for match logic.
- Use server monotonic/game tick time for cooldowns and match timing.
- Keep server logs useful but privacy-conscious.
- Define moderation/reporting requirements before public release.
- Do not implement client-side anti-cheat as the only security measure; server validation is primary.

---

# 19. Definition of done

A task is complete only when all applicable items are true:

- [ ] Acceptance criteria are met.
- [ ] Code follows project naming and typing conventions.
- [ ] Responsibility is in the correct layer.
- [ ] Gameplay authority is server-side.
- [ ] External inputs are validated.
- [ ] No new magic numbers or duplicated rules were introduced without justification.
- [ ] Relevant tests were added/updated and run.
- [ ] Project parses/imports successfully.
- [ ] Relevant multiplayer behavior was tested or explicitly marked untested.
- [ ] No unrelated files were changed.
- [ ] Documentation and asset licenses were updated where needed.
- [ ] Final report accurately lists changes, test results, and limitations.

---

# 20. How the agent should respond to tasks

For each task, use this response structure:

## Plan
- Brief implementation plan.
- Existing systems/files to reuse.
- Risks and validation points.

## Changes
- Files created/modified.
- Important design decisions.
- Any data/config changes.

## Validation
- Exact commands run.
- Tests passed/failed/not run.
- Multiplayer scenarios tested.

## Remaining work
- Known limitations.
- Next smallest logical task.

Do not dump huge code blocks into chat when the code belongs in the repository. Make the changes in files, then summarize them. If the user asks for code only, follow that request while still preserving safety and test reporting.

---

# 21. First task for a fresh repository

If the repository is empty, do not attempt the entire game. Build the foundation in this order:

1. Inspect installed Godot version and available project files.
2. Create the minimal Godot project structure and `.gitignore`.
3. Configure input actions.
4. Create a test map with low-poly placeholder terrain.
5. Implement RTS camera pan, zoom, and rotation.
6. Implement mouse ground picking and UI exclusion.
7. Implement a single hero with click-to-move navigation.
8. Add a selection indicator and minimal health UI.
9. Add a small automated test or repeatable manual test scene.
10. Document how to run the project.

Only after this foundation is verified should the next task add unit selection and group commands.

---

# 22. Important implementation constraints

- Use the actual Godot version installed in the repository. Do not assume APIs from another minor version.
- Check official Godot documentation when unsure about multiplayer annotations, node properties, navigation, import settings, or export behavior.
- Do not add an addon solely because a tutorial uses it.
- Do not put networking RPCs on arbitrary gameplay nodes without a clear authority/ownership contract.
- Do not synchronize every property of every node by default.
- Do not use client-side physics outcomes as authoritative combat results.
- Do not use `get_nodes_in_group()` every frame for large-scale searches; maintain registries or spatial indexes when needed.
- Do not use `call_deferred()` as a blanket fix for lifecycle/authority bugs; understand the actual ordering problem.
- Do not use `@tool` scripts for runtime gameplay unless there is a clear editor-time purpose.
- Do not put large binary assets or generated caches into Git without an explicit repository policy.
- Do not rename/move many resources at once without checking scene/resource references.
- Do not delete unused-looking assets until confirming they are not referenced by scenes, resources, or export presets.
- Do not make a gameplay feature dependent on a specific third-party model, animation, or sound.
- Keep placeholder assets legal, clearly identified, and replaceable.
- Keep game balance configurable and version-controlled.
- Keep all critical game rules testable without a live renderer.

---

# 23. Source-of-truth priority

If instructions conflict, use this order:

1. Explicit current user request.
2. This `AGENTS.md` for project-wide engineering rules.
3. The latest approved design/architecture documents.
4. Existing code conventions where they do not conflict with the above.
5. Official Godot documentation for engine API behavior.
6. Third-party tutorials only as supplementary examples.

If a user request conflicts with server authority, asset licensing, data integrity, or security, explain the conflict and propose the smallest safe alternative. Do not silently weaken the architecture.

---

**End of project instructions.**
