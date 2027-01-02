# SKILLS.md — Wars of Zurna Engineering Playbook

> **Purpose:** The project-specific operating manual for safely advancing Wars of Zurna from its current Rev 138 baseline toward a reliable, deterministic, server-authoritative, 8-faction RTS/hero game that can sustain 2,000 fully modeled combat units at a practical 60 FPS target.
>
> **Baseline recorded:** Godot 4.8 stable, typed GDScript, Rev 138, commit `96e54be`, `master`, release `v1.5.8` (2027-01-02 context supplied by the project owner).
>
> **Important:** Numbers in this document are engineering targets and gates, not claims that the current build already meets them. The current rendered 1000v1000 benchmark is approximately 47 ms/frame in a noisy shared-host run; this is not 60 FPS. Preserve the distinction between measured, estimated, and desired values in every report.

---

## 0. How to use this playbook

This file is the default engineering contract for contributors, agents, and reviewers working on Wars of Zurna.

1. Read the relevant architecture section before changing a hot subsystem.
2. Establish a reproducible baseline before editing. Record commit, command, seed, faction/unit counts, renderer, resolution, hardware, and benchmark output.
3. Make one small, coherent vertical slice. Avoid mixing unrelated optimizations.
4. Add or update focused tests, run the relevant validator and hygiene checks, and run the smallest relevant benchmark.
5. Run the broader suite when the change crosses subsystem boundaries, changes shared data contracts, or is being prepared for release.
6. Compare results against the same baseline and disclose host noise. Never claim an optimization based on a single noisy run.
7. Update this file or the relevant project documentation when a durable architecture rule, command, or budget changes.

### Evidence labels

Use these labels in engineering notes and PR descriptions:

- **Measured:** directly captured by a named benchmark/tool on a specified machine and commit.
- **Derived:** calculated from measured values with the formula shown.
- **Target:** desired acceptance threshold, not yet achieved.
- **Hypothesis:** plausible explanation that still needs profiling.
- **Unknown:** not yet instrumented or verified.

Do not turn a hypothesis into a fact by repeating it.

---

## 1. Current-state audit

### 1.1 What is already strong

The project has a substantial foundation for a mass-scale RTS. Preserve and extend these systems rather than replacing them with per-entity scene-tree solutions.

| Area | Current baseline | Assessment |
|---|---|---|
| Authority and simulation | Dedicated-server, server-authoritative, deterministic simulation | Correct strategic foundation. Clients must remain presentation/input endpoints. |
| Content architecture | 227 `.tres` resources, 9 registries, 182 registry entries; 69+ units, 46+ buildings, 8 heroes, 4 nations, 10 map archetypes | Strong data-driven base. Continue to validate cross-resource references and defaults. |
| AI | 5 profiles, `AiRuntimeConfig`, strategic/operational/tactical layers, deterministic weighted scheduler with cost budget 4/tick | Good separation and scheduling. Need stronger measured worst-case and liveness guarantees. |
| Multiplayer scale | Up to 8 AI factions; 8-player all-AI games naturally collapse in roughly 10–12 minutes | Useful liveness evidence, but not a substitute for long-run stability, diplomacy edge cases, or human-player tests. |
| Unit rendering | MultiMesh batching, approximately 142 active groups, 2048 bindings, around 21,798 limb/part instances for 2,008 units | Excellent leverage. Keep full 3D models and procedural pose animation. |
| Animation | Procedural animation LOD at 28/44/56 m with 2/3/4 cadence | Correct direction: spread work over time without disabling animation. Validate visual quality and fairness at LOD boundaries. |
| Spatial queries | Spatial hash grids | Appropriate for mass entities. Keep query APIs bounded and deterministic where they affect simulation. |
| Navigation | Deterministic A* route planner, chunk-indexed caches, bounded budgets | Good reusable base. Investigate shared flow fields and congestion-aware reuse before multiplying per-unit searches. |
| AI scheduling | Deterministic weighted scheduler; cost budget 4/tick | Good control surface. Budget must include actual elapsed cost and starvation tracking, not only nominal task weights. |
| Simulation time slicing | Threat phases and planner-state phases sliced | Valuable. Continue slicing work with explicit progress state and bounded per-frame/tick work. |
| Visibility | Fog bitsets and sliced visibility culling | Good data representation. Verify no stale visibility leaks and no unbounded rebuilds. |
| UI | Event-driven HUD/minimap | Better than polling everything. Minimap refresh remains a measured spike. |
| VFX and health bars | Rev 138 added VFX phase-slice scanning and health-bar mass observe/priority precompute | Recent improvements are promising; first-cycle and entity-entry churn remain open. |
| Content validation | 227 `.tres`, 0 errors / 0 warnings; code hygiene 4/4 | Strong baseline. Keep validators authoritative and deterministic. |
| Automated tests | Approximately 107 suites / 793 tests in the full suite | Broad coverage exists, but the full suite has not been rerun at HEAD. |
| Known test issue | Pre-existing naval ferry landing-spread test failure | Track as a known baseline defect. Do not silently classify it as caused by an unrelated change. |

### 1.2 What is actually missing

The scorecard of 96.9/100 is a project-readiness indicator, not proof of the mass-scale performance goal. The principal remaining risks are measurable:

1. **60 FPS at 1000v1000 is not achieved.** Current rendered benchmark is about 47 ms/frame (~22 FPS) in a noisy shared-host run. A 60 FPS frame is 16.67 ms total, including simulation, rendering, driver submission, compositor, and present.
2. **World simulation is too expensive.** World advance is approximately 9.9–12.5 ms and physics tick approximately 13.6 ms in the supplied capture. Confirm whether these are overlapping scopes before adding them; do not sum overlapping profiler ranges.
3. **Animation synchronization has high aggregate work.** Full animator sync is approximately 16.9 ms in the supplied measurement, although LOD distributes actual frame work to around 1.1 ms. Protect the LOD design and profile the actual per-frame distribution, not only aggregate batch cost.
4. **Draw-call count is high.** Approximately 786 calls versus a stretch target below 150. Identify the sources and batchability of each call. Do not blindly merge objects that need different materials, shadows, transparency, or update rates.
5. **Submission/present/GPU cost is not isolated.** No RGP or PresentMon capture has been completed. CPU-side profiler totals cannot identify GPU saturation or compositor/present stalls.
6. **Cursor hover invalidation is expensive.** `SkirmishCursor` is approximately 3.7 ms because edge-pan camera motion invalidates hover picking each poll. Moving-cursor cache hit rate is unproven.
7. **Health-bar churn remains.** Manual update is approximately 0.76 ms, but observe phases can spike to approximately 4.3 ms during first-cycle or entity-entry churn.
8. **Minimap has a periodic spike.** Refresh is approximately 8.6 ms every second. The average hides the hitch.
9. **AI and server tick tail latency need tighter control.** 8-player headless tick average is approximately 4.6 ms, p99 approximately 9.7 ms, with decision average approximately 0.58 ms and maximum approximately 9.5 ms. At a 30 Hz simulation step, 33.33 ms is the hard tick interval; a robust system should use substantially less.
10. **Determinism evidence needs to be continuous.** Deterministic architecture is present, but every new cache, scheduler, parallel stage, and time-sliced job must preserve deterministic outcomes.
11. **Release confidence is incomplete.** Full suite green at HEAD, Windows runtime smoke, and graphics capture are outstanding.
12. **Known ferry landing-spread failure needs ownership.** Reproduce, classify, and fix or explicitly quarantine it with an issue and a test rationale. Do not normalize a known red test indefinitely.

### 1.3 Priority order

Optimize in this order unless profiling proves a different bottleneck:

1. Remove avoidable work and repeated invalidation.
2. Reduce hot-loop data movement, allocation, and scene-tree traversal.
3. Improve batching and reduce render submissions.
4. Reuse spatial/path/visibility results where correctness permits.
5. Spread noncritical work with deterministic budgets.
6. Tune GPU-heavy effects only after GPU capture identifies the cost.
7. Only then consider algorithmic rewrites.

Never trade server authority, deterministic outcomes, full 3D representation, or animation correctness for a superficial benchmark win.

---

## 2. Non-negotiable project rules

### 2.1 Simulation and networking

- The dedicated server is authoritative for every gameplay outcome: movement, hit validation, damage, deaths, resources, building placement, capture, fog state, AI decisions, diplomacy, cooldowns, and match results.
- A client may request an action; it may not declare that the action succeeded.
- Validate ownership, visibility, range, cooldown, resources, legal state transitions, and rate limits on the server.
- Treat all client payloads as hostile and malformed until validated.
- Do not let client frame rate, render LOD, animation cadence, or local prediction change simulation results.
- Use a fixed simulation timestep. Rendering may interpolate; simulation must not use variable frame delta to decide gameplay.
- Preserve deterministic ordering for all gameplay-affecting iteration. Do not depend on Dictionary iteration order, scene-tree child order, network arrival order, or thread completion order.
- Use stable entity IDs and stable tie-breakers for sorting, targeting, collision resolution, and scheduler selection.
- Never use wall-clock time, random global state, or unseeded randomness in deterministic gameplay logic.
- Keep presentation-only effects out of authoritative state and replay hashes.

### 2.2 GDScript and code organization

- Use typed GDScript for new and modified production code. Explicitly type fields, arguments, return values, arrays, dictionaries, and loop variables where practical.
- Keep scripts at or below 1000 lines unless the file is explicitly grandfathered. Do not grow a grandfathered file further without a refactor plan.
- Prefer small cohesive services with explicit inputs/outputs over giant managers and cross-singleton reach-through.
- Keep data definitions in `.tres` resources and registries. Do not hardcode unit/building balance values in combat, AI, UI, or network scripts.
- Separate immutable definitions from mutable runtime state.
- Avoid hidden scene dependencies and `get_node()` calls in per-unit hot loops. Resolve references once at setup or pass compact data views.
- Avoid generic Variant-heavy helper layers in hot paths. Use typed arrays, packed arrays, integer IDs, enums, and explicit structs/classes.
- Avoid `Callable`/signal dispatch per unit per frame when a batch or event queue can represent the same work.
- Use signals for meaningful coarse events, not as a substitute for a data-oriented update loop.
- Do not introduce a dependency on plugins or native extensions without a clear maintenance and deployment justification.

### 2.3 Forbidden shortcuts

The following are prohibited even if they appear to improve one benchmark:

- Per-unit `NavigationAgent3D` or RVO nodes.
- 2D impostors, billboard units, or replacing the low-poly 3D battlefield with sprites.
- Disabling animation, freezing pose updates globally, or dynamically dropping graphics quality to hit a target.
- Changing unit representation based on hidden performance pressure in a way that affects gameplay readability or fairness.
- Client-authoritative damage, movement, resource, visibility, or win-state outcomes.
- Unbounded per-frame loops over all units, buildings, VFX, health bars, or map cells.
- Allocating arrays, dictionaries, objects, lambdas, or temporary strings in high-frequency per-entity loops.
- Full cache rebuilds on every camera movement, selection change, or minor world event.
- Randomized or timing-dependent iteration that changes deterministic outcomes.
- `await`/yield-based control flow inside authoritative deterministic logic unless the state machine and resume order are explicitly deterministic.
- Thread access to live scene-tree objects or mutable authoritative state without a documented ownership/snapshot boundary.
- Silent test deletion, weakening assertions to make tests green, or hiding benchmark regressions behind averages.

---

## 3. Performance budgets and targets

These are target budgets for the 1000v1000 stress scenario and 8-faction AI scenario. Record hardware and renderer for every comparison. The 60 FPS target means the complete rendered frame should remain at or below 16.67 ms at the target percentile, not merely that one subsystem is below budget.

### 3.1 Rendered frame targets

| Metric | Current supplied observation | Target | Gate |
|---|---:|---:|---|
| Total frame time | ~47 ms average, noisy | ≤16.67 ms average; p95 ≤18 ms; p99 ≤22 ms | Stretch goal; report compositor/present separately |
| CPU game-thread frame work | Not isolated reliably | ≤10 ms p95 | Required before claiming CPU headroom |
| GPU frame time | Not captured | ≤12 ms p95 | Requires GPU timestamp/RGP/PresentMon evidence |
| Draw calls | ~786 | ≤250 near-term; <150 stretch | Keep material/shadow correctness |
| Primitive count | ~6.16M | Track by pass; no blind universal cap | Optimize only with visual evidence |
| Scene objects | ~1414 | Track stable count and churn | Avoid per-unit scene objects |
| Unit batch update | ~1.7–2.3 ms | ≤1.5 ms p95 | Measure 2,000 units and all active groups |
| Animation actual per-frame work | ~1.1 ms distributed | ≤1.5 ms p95 | Full animation remains enabled |
| Cursor hover/pick | ~3.7 ms | ≤0.5 ms p95; no repeated same-state repick | Preserve hit correctness |
| VFX maintenance | ~0.87 ms | ≤0.75 ms p95 | Budgeted scan; no dropped gameplay feedback |
| Health-bar update | ~0.76 ms typical; ~4.3 ms churn spike | ≤1.0 ms p95; churn ≤2.0 ms | No full-population rebuild on entry |
| Visibility culling | ~0.5–0.65 ms | ≤0.75 ms p95 | No stale fog/visibility |
| Minimap refresh | ~8.6 ms each second | ≤2 ms per refresh; spread across frames | Event-driven and sliced |
| HUD | ~0.67 ms | ≤0.8 ms p95 | Event-driven; no per-unit polling |

These are per-system goals, not additive guarantees. A total frame target is valid only after the full pipeline is measured.

### 3.2 Simulation and server budgets

Assume a 30 Hz authoritative tick unless the project configuration says otherwise. One tick is 33.33 ms. Aim to keep simulation work far below that so networking, OS scheduling, and occasional spikes have room.

| Metric | Current supplied observation | Target |
|---|---:|---:|
| World advance | ~9.9–12.5 ms | ≤5 ms average; ≤8 ms p99 |
| Physics tick | ~13.6 ms | ≤5 ms average; ≤8 ms p99 |
| Combined authoritative work | Must be measured without overlapping profiler scopes | ≤12 ms average; ≤20 ms p99 |
| 8-player headless tick | ~4.6 ms avg / ~9.7 ms p99 | ≤4 ms avg / ≤8 ms p99 |
| AI decision work | ~0.58 ms avg / ~9.5 ms max | ≤1 ms avg / ≤4 ms max per tick |
| Scheduler budget | cost budget 4/tick | Keep deterministic; add elapsed-time telemetry and starvation caps |
| Tick overruns | Not stated | 0 sustained overruns in a 30-minute stress run |
| AI task starvation | Not fully evidenced | No eligible high-priority task starved >2 seconds without a documented reason |

Do not combine “world advance” and “physics tick” until profiler scope nesting is known. Report inclusive and exclusive time separately.

### 3.3 Memory and loading targets

The exact current memory footprint is unknown; instrument it before declaring a baseline.

| Metric | Target |
|---|---|
| Dedicated server RSS | Establish baseline; initial target ≤2.0 GiB for 8 factions / 2,000 units on the reference scenario |
| Client working set | Establish baseline; initial target ≤3.0 GiB at 2,000 units, 720p, standard content |
| Runtime allocation | No recurring allocation proportional to unit count in steady-state hot loops |
| Resource loading | No synchronous content loads during combat; preload match-critical resources |
| Match startup | ≤10 seconds on reference SSD after process launch, excluding network matchmaking |
| Scene transition | No frame/tick stall >100 ms; asynchronous loading must not mutate authoritative state out of order |
| Long-run memory | No monotonic growth after warm-up during a 30-minute stress match |
| Entity churn | Bounded pools or reusable slots for frequent transient objects; stable IDs must not alias live entities |

These initial memory and load targets are provisional until a representative baseline is captured. Report peak and steady-state values, not only startup memory.

### 3.4 8-player liveness targets

- 8 factions, all AI, must complete or naturally resolve a match without deadlock.
- The existing observed 10–12 minute collapse is a useful baseline. Preserve it unless game design intentionally changes match pacing.
- No faction may remain permanently idle while it has a legal, affordable, reachable strategic action.
- No repeated build/attack/retreat oscillation may persist indefinitely without state change.
- Diplomacy, alliances, ceasefires, target changes, and faction elimination must converge to a valid state.
- Every scheduled AI job must either complete, be superseded, or be explicitly cancelled.
- No faction may be starved solely because another faction has more units, more sites, or more queued jobs.
- Run at least 30-minute liveness soak tests, including maps with blocked routes, low resources, naval access, and asymmetric starts.

---

## 4. Architecture requirements

### 4.1 Data-oriented runtime model

The scene tree is for composition and presentation, not for representing every simulation operation.

Recommended shape:

- **Definitions:** `.tres` resources for units, buildings, weapons, abilities, nations, maps, relics, AI profiles, and balance constants.
- **Registries:** validated lookup tables that resolve resource IDs to definitions once at load.
- **Runtime state:** compact typed records/arrays indexed by stable entity ID or dense slot.
- **Systems:** movement, combat, economy, construction, territory, fog, AI, and status effects operate over bounded data ranges.
- **Presentation:** MultiMesh batches, animation pose data, health-bar data, VFX data, HUD, and minimap consume snapshots/events from simulation.
- **Network boundary:** serialize explicit authoritative state deltas and validated commands, not scene nodes or arbitrary objects.

Keep the authoritative model independent of rendering nodes. A dedicated server should not need to instantiate visual unit scenes to simulate the match.

### 4.2 MultiMesh and instancing

The current MultiMesh implementation is a major project asset. Preserve its batching model and improve it with measurements.

Requirements:

1. Group by stable render compatibility: mesh, material, shader variant, shadow mode, transparency, nation tint strategy, and any other state that actually requires a separate draw.
2. Avoid a group key that changes every frame. Batch membership changes should be event-driven.
3. Use stable entity-to-instance bindings. Validate that removal, compaction, slot reuse, and faction changes do not leave stale bindings.
4. Batch transform, color, custom data, and visibility updates. Prefer contiguous writes over scattered per-instance scene operations.
5. Keep full low-poly 3D geometry. Do not replace distant units with impostors.
6. Preserve procedural limb/part instances and pose animation. LOD changes cadence and detail/update frequency only within approved animation rules; it does not disable animation.
7. Keep separate metrics for batch count, instances per batch, changed instances, transform upload time, custom-data upload time, and draw calls.
8. Test shadows, selection outlines, nation colors, water/naval units, siege units, and heroes separately; these often fragment batches.
9. Rebuild only affected groups when a definition or material changes. Do not rebuild every batch after a small entity event.
10. Ensure instance ordering is not used as gameplay identity.

**Review question:** Did this change reduce actual render submissions or CPU/GPU work, or did it only move work from one profiler scope to another?

### 4.3 Procedural animation

- Animation remains enabled for all units.
- Continue using the established 28/44/56 m LOD thresholds and 2/3/4 cadence as the current baseline until a measured and visually validated change is proposed.
- Keep pose evaluation deterministic from authoritative or presentation-stable inputs. Cosmetic phase offsets may be seeded by stable entity ID.
- Stagger work deterministically so the same entities are not always updated on the same expensive frame.
- Avoid allocating pose arrays or dictionaries every update. Reuse fixed-size buffers and packed data.
- Separate pose calculation from MultiMesh upload. Calculate only changed pose data and upload contiguous ranges.
- Ensure cadence transitions do not pop, freeze limbs, change hitboxes, or affect simulation movement.
- Keep gameplay collision independent from rendered limb pose.
- Validate all animation families: infantry, cavalry, large creatures, heroes, siege crews, naval units, and death/attack states.
- Add screenshots or short captures at LOD boundaries, including camera movement across each threshold.

### 4.4 Spatial hashing

Use spatial hashes for broadphase and local neighborhood queries. Do not replace them with one node per unit.

Requirements:

- Cell size must be justified by interaction radii and measured occupancy. Avoid a single universal cell size if combat, visibility, and movement have materially different scales.
- Maintain stable entity IDs in cell membership. Define deterministic insertion and query ordering for gameplay-affecting results.
- Update membership only when an entity crosses a cell boundary, not every time it moves within the same cell.
- Reuse query output buffers. Clear by logical length or generation stamp rather than allocate a new array.
- Bound query radius, inspected cells, and candidate count. Instrument overflow/fallback paths.
- Handle large entities and units spanning cell boundaries correctly.
- Keep separate broadphase queries for collision, attack range, threat, visibility, and cursor picking if their semantics differ.
- Validate cell-boundary movement, spawn/despawn, teleport, transport embark/disembark, and map-edge cases.
- Do not let hash iteration order decide target selection; sort by stable ID or use a deterministic minimum/tie-break rule.

### 4.5 Pathfinding and movement

Current deterministic A*, chunk-indexed caches, and bounded budgets are the baseline.

- Never add per-unit `NavigationAgent3D` or RVO.
- Use the existing route planner for authoritative route decisions.
- Keep path requests deduplicated by compatible route key: start/goal region, movement class, terrain/naval constraints, faction permissions, and relevant map revision.
- Reuse chunk-indexed cache entries while their invalidation version is valid.
- Bound expansions and queue work per tick. Persist planner state between slices.
- Keep all planner resumptions deterministic: stable queue tie-breakers, stable neighbor order, fixed expansion budgets, and explicit cancellation.
- Use flow fields or shared tactical fields when many units share a destination or objective. A flow field is a shared guidance structure, not a reason to discard exact local collision/formation behavior.
- Cache fields by goal region, movement class, terrain revision, and access policy. Invalidate by changed chunks rather than whole-map rebuild.
- Consider hierarchical routing: strategic region/portal route first, local path second.
- Add congestion-aware local steering without introducing per-unit RVO. Use spatial hash neighbors, formation slots, and deterministic separation/avoidance rules.
- Prevent oscillation around blocked cells and narrow passages with progress detection, route age, and bounded replanning.
- Naval, ferry, transport, siege, and amphibious constraints must be part of route keys and tests.
- Do not make pathfinding depend on render frame cadence.

**Required telemetry:** requests/tick, cache hits, cache misses, expansions, queue depth, max expansions per request, slices per route, invalidations, stale-result discards, blocked-route retries, and time spent.

### 4.6 VFX

- VFX is presentation-only unless a separately specified gameplay system says otherwise.
- Keep VFX scanning sliced and budgeted as introduced in Rev 138.
- Use pools or reusable slots for frequent effects.
- Store compact lifetime, position, type, and visual parameters; avoid a node per particle/effect when a batched representation is sufficient.
- Do not allocate a temporary list for every VFX pass.
- Prioritize important combat feedback, hero abilities, siege impacts, and objective events over low-value ambient effects.
- Never silently drop critical hit/death/ability feedback to meet a budget. If effects must be capped, define deterministic and visible prioritization rules.
- Ensure VFX does not affect server outcomes or replay determinism.
- Measure active count, spawn rate, pool misses, scan count, draw calls, and p95 maintenance time.

### 4.7 Health bars and selection overlays

- Use the Rev 138 observe/priority precompute architecture as the baseline.
- Avoid a full scan and sort of all 2,000 units on every frame.
- Use dirty flags/events for health changes, selection, visibility, death, and ownership.
- Maintain reusable priority buffers and stable tie-breakers.
- Separate “must show” bars (selected, hovered, hero, critical objective) from optional contextual bars.
- Budget observation and upload phases separately. A slice must make bounded progress and cannot repeatedly restart from the first entity.
- On entity entry, initialize only the new/dirty record; do not rebuild all health-bar records.
- Handle entity deletion and slot reuse with generation/version checks to prevent stale UI references.
- Keep fog-of-war privacy authoritative. Never render hidden enemy health through a stale bar.
- Test mass damage, mass death, selection churn, camera zoom, fog transitions, and rapid spawn/despawn.

### 4.8 Visibility and fog

- Keep fog bitsets as the authoritative visibility representation.
- Separate server visibility rules from client rendering/culling.
- Visibility culling is sliced and must have bounded work per frame.
- A stale visible result must never reveal hidden enemy information. Prefer conservative hiding over leaking.
- Track dirty cells/regions and update only affected areas.
- Use generation/version numbers for pending visibility jobs so stale slices can be discarded safely.
- Test vision overlap, allied vision, unit death, building destruction, transport, stealth/invisibility if present, and faction elimination.
- Ensure minimap and HUD consume the same visibility truth as the main world.

### 4.9 Cursor picking and camera movement

`SkirmishCursor` is a known hot spot (~3.7 ms) because camera edge-pan movement invalidates hover picking.

Required direction:

- Separate screen-space cursor movement from camera/world transform movement.
- Cache the last pick result with explicit invalidation inputs: cursor position, camera transform/projection version, terrain/map revision, selectable-entity spatial version, and relevant visibility version.
- Do not repick merely because a poll occurred. Repick only when an input to the pick result changed enough to affect the result.
- During continuous edge-pan, use a bounded cadence or dirty-region/broadphase approach. Do not let the cache return stale targets after meaningful camera movement.
- Use spatial-hash candidate selection before expensive ray/shape tests.
- Reuse candidate and hit buffers.
- Keep deterministic tie-breaking for overlapping selectable units.
- Instrument poll count, repick count, cache hit rate, invalidation reason, candidates tested, and time.
- Acceptance requires a demonstrated moving-cursor cache hit rate under realistic movement and no selection/hover correctness regression.

### 4.10 Minimap and HUD

- Preserve event-driven updates.
- Replace the 8.6 ms periodic minimap spike with dirty-region updates and/or deterministic multi-frame slicing.
- A refresh may be deferred only if the visible result remains acceptably fresh and never violates fog-of-war.
- Keep a full-refresh path for initial load, map changes, and recovery, but slice it where possible.
- Avoid per-unit UI nodes and per-unit signal fanout.
- Batch icon/marker data and update only changed records.
- Use stable IDs for minimap marker slots.
- Measure refresh age, dirty cell count, update slice duration, marker count, and worst frame.
- Test camera zoom, map edge, faction elimination, alliance changes, and mass unit movement.

### 4.11 Zero-allocation hot loops

For loops executed every tick or frame over many entities:

- No new `Array`, `Dictionary`, `Packed*Array`, `String`, `Callable`, `Resource`, `Node`, or custom object per entity.
- Reuse typed buffers and maintain a logical count.
- Avoid `duplicate()`, `filter()`, `map()`, `sort_custom()` and string formatting in hot loops unless a profile proves the operation is bounded and acceptable.
- Avoid repeated property-path lookup and dynamic method dispatch per entity.
- Cache resource/registry lookups outside the loop.
- Use integer enums and IDs rather than string comparisons.
- Use squared distances when only comparing ranges.
- Hoist invariant values out of loops.
- Avoid repeated `get_node`, `get_parent`, `get_tree`, group queries, and signal connections in hot paths.
- Pre-size buffers based on a measured upper bound; include overflow handling and telemetry.
- Be careful: a `Packed*Array` copy-on-write mutation can still cause hidden copying. Profile the actual code path.
- Prefer a single pass that computes multiple required fields over repeated full scans, but do not create a giant unreadable pass with unrelated responsibilities.
- Allocation-free does not mean unbounded. Every scan still needs a budget or a demonstrated small upper bound.

### 4.12 Fixed timestep and frame separation

- Authoritative simulation uses a fixed timestep and stable tick index.
- Rendering interpolates between authoritative snapshots; it does not feed interpolated positions back into simulation.
- Physics and simulation ordering must be documented and stable.
- Catch-up behavior must be bounded. Define what happens when the server falls behind; do not allow an unbounded spiral of death.
- Network snapshots must identify tick numbers and sequence/version information.
- Presentation may update at display refresh rate; simulation must not.
- Any time-sliced work must preserve a deterministic logical completion order and must not observe partially updated authoritative state.

### 4.13 Threading boundaries

Default policy: keep authoritative simulation single-threaded until profiling proves a safe, valuable parallel workload.

Safe candidates for worker threads:

- Read-only processing over immutable snapshots.
- Independent asset/resource preprocessing outside match-critical state.
- Non-authoritative presentation preparation where stale results can be discarded by version.
- Compression/encoding of immutable network snapshot data, with a clear ownership transfer.

Unsafe without an explicit design:

- Mutating live scene-tree nodes from workers.
- Concurrent writes to authoritative unit state.
- Running AI decisions whose completion order affects action order.
- Shared mutable spatial hash updates during queries.
- Resource loading that mutates registries during a match.
- Worker results applied without tick/version validation.

For any threaded feature, document:
1. Snapshot creation and ownership.
2. Input version/tick.
3. Output ownership.
4. Cancellation and stale-result behavior.
5. Deterministic merge order.
6. Failure/fallback path.
7. Tests for delayed, reordered, and missing results.

---

## 5. AI, diplomacy, and 8-faction liveness

### 5.1 Three-layer AI contract

Preserve the existing strategic/operational/tactical separation.

**Strategic layer**
- Chooses long-horizon goals: expand, defend, contest territory, gather, tech/progress, attack, recover, or pursue a victory condition.
- Evaluates faction state, economy, map control, threats, diplomacy, and strategic opportunities.
- Runs at a lower cadence than tactical response.
- Emits a compact goal with a reason code, priority, expiry, and revision.

**Operational layer**
- Converts strategic goals into plans: army composition, site selection, route objectives, building queues, resource allocation, transport/naval requirements, and reinforcement.
- Owns plan progress, blocked reasons, deadlines, and replan conditions.
- Must not rebuild the entire plan every tick if inputs have not materially changed.
- Uses bounded planner slices and reusable state.

**Tactical layer**
- Executes local combat and immediate responses: target choice, formation movement, retreat, focus fire, ability use, threat reaction, and local defense.
- Uses spatial hashes and existing formation/targeting systems.
- Must be responsive but bounded. Tactical urgency cannot starve other factions or strategic planning forever.

Every layer should expose decision reason codes and timing telemetry. “AI did nothing” must be diagnosable.

### 5.2 Deterministic scheduler

- Preserve the deterministic weighted scheduler and current cost budget 4/tick.
- Keep a stable order for faction/job tie-breaks.
- Record nominal cost, elapsed time, last-run tick, queue age, and starvation count.
- Use separate budgets or reserved capacity for critical work such as immediate threat response and stuck-plan recovery.
- Prevent a high-cost job from monopolizing all future slices.
- Do not use real-time CPU duration to decide gameplay outcomes. Elapsed time is telemetry; deterministic work units decide scheduling.
- When work is sliced, persist state and resume at the next deterministic cursor.
- On cancellation, release state and ensure no stale partial plan can be applied.
- Tests must prove same seed + same inputs + same tick sequence yields the same scheduled jobs and resulting commands.

### 5.3 AI profiles and runtime configuration

- Keep the 5 existing AI profiles and `AiRuntimeConfig` data-driven.
- Profiles may tune strategic risk, aggression, expansion, defense, tech preference, resource reserve, retreat threshold, and diplomacy temperament.
- Profiles must not bypass legality, authority, deterministic ordering, or liveness rules.
- Avoid hardcoding profile-specific branches in core systems. Prefer validated config fields and policy functions.
- Validate every profile at all 8 faction slots and on asymmetric map starts.
- Ensure profiles differ meaningfully in observable decisions, not merely in random cosmetic behavior.
- Avoid making difficulty equal to hidden resource cheating unless explicitly designed and surfaced.

### 5.4 Diplomacy and aggro

- Keep diplomatic state explicit and versioned: relation, alliance/hostility, ceasefire/truce expiry, shared vision if applicable, and transition reason.
- Make diplomatic transitions authoritative and deterministic.
- Define how existing orders react when relations change: cancel, retarget, hold, or continue under a documented rule.
- Prevent stale aggro references after death, transport, faction elimination, or alliance change.
- Target scoring must include legal hostility, visibility, range, threat, objective value, and stable tie-breakers.
- Avoid oscillation caused by small score changes. Use hysteresis or minimum commitment duration where appropriate.
- Ensure an AI cannot attack an allied faction through a stale target cache.
- Define neutral/third-party behavior explicitly.
- Test alliance break, truce expiry, faction elimination, shared vision loss, and simultaneous diplomacy changes.

### 5.5 Anti-snowball and site crisis

- Preserve the existing anti-snowball/site-crisis system.
- It should respond to observable game state, not hidden scripted outcomes.
- Keep modifiers bounded, explainable, and data-driven.
- Avoid rewarding the leader so strongly that the system reverses the match unfairly.
- Avoid punishing the leader in a way that makes early success strategically meaningless.
- Crisis detection must be stable: use windows/hysteresis so one noisy tick does not repeatedly toggle crisis state.
- Keep per-faction crisis state explicit, serializable, and deterministic.
- Test leader transitions, ties, comeback states, faction elimination, and 8-player free-for-all/team variants.
- Telemetry should show trigger reason, modifier applied, duration, and recovery condition.

### 5.6 Liveness invariants

For every living faction, at least one of these should be true:

- It has an active legal plan that is making progress.
- It is waiting for a bounded, explainable prerequisite (resource, cooldown, route, site, diplomacy, or construction).
- It is intentionally defending or preserving resources under a documented strategic policy.
- It is in a terminal/eliminated state.

If none apply, the AI is stuck and must enter a recovery path.

Recovery path:

1. Detect lack of progress over a bounded number of ticks.
2. Record the blocker and last successful action.
3. Invalidate only stale dependent plan/cache state.
4. Try a cheaper alternative: nearby site, alternate route, different resource, defensive fallback, or revised objective.
5. Escalate to strategic replanning after a bounded number of tactical/operational failures.
6. Emit telemetry and a reproducible test trace.

Do not let a recovery loop continuously rebuild expensive planner state.

---

## 6. Verification and benchmark protocol

### 6.1 Before every performance change

Record:

- Commit SHA and dirty/clean worktree.
- Godot version and renderer.
- OS, GPU, driver, CPU, RAM, display/compositor, resolution, and power profile.
- Exact benchmark command and arguments.
- Seed, map archetype, faction count, unit count, team composition, and duration.
- Warm-up count and measured run count.
- Average, p50, p95, p99, maximum, and variance where available.
- Whether the run is headless or rendered.
- Any competing workload or shared-host noise.

Do not compare a headless run with a rendered run as if they measured the same workload.

### 6.2 Existing project tools

Use the repository's existing scripts and test entry points. Do not invent new command names. First inspect the repository's documented commands, CI configuration, test runner, and benchmark scripts. Then preserve exact commands in the change report.

Typical Godot command forms (replace paths/arguments with the actual repository-defined entry points):

```bash
godot --version
godot --headless --path . --editor --quit
godot --headless --path . --path . -s res://path/to/project_test_runner.gd
```

The final two lines are templates only. Do not run them unless the corresponding script exists. Prefer the project's canonical test/validator scripts over ad hoc invocation.

For each benchmark, retain:
- Raw output/log.
- Summary table.
- Profiler capture when applicable.
- Screenshot or video for visual-sensitive changes.
- A short interpretation and limitations.

### 6.3 Test tiers

**Tier 0 — edit-local**
- Parse/import the touched script or resource.
- Run the smallest test for the changed function/system.
- Run formatting/hygiene checks relevant to the touched file.

**Tier 1 — subsystem**
- Run the full suite for the touched subsystem.
- Run resource validator if data, registries, or resource loading changed.
- Run deterministic replay/hash test if simulation order or state changed.
- Run focused stress test at the relevant scale.

**Tier 2 — integration**
- Run cross-system tests for movement/combat/visibility/economy/network/AI as applicable.
- Run 8-faction headless liveness test for AI, scheduler, diplomacy, pathfinding, or economy changes.
- Run rendered 1000v1000 benchmark for rendering, animation, UI, cursor, VFX, visibility, or minimap changes.

**Tier 3 — release**
- Run the complete suite at the exact release candidate HEAD.
- Run resource validation and code hygiene.
- Run a 30-minute 8-faction headless soak.
- Run rendered 1000v1000 stress benchmark on a named reference machine.
- Run Windows runtime smoke.
- Capture GPU/CPU submission evidence where available.
- Verify clean startup, match creation, reconnect/disconnect, faction elimination, and match end.

### 6.4 When to rerun only failing tests

A focused rerun is acceptable during development when:
- The failure is deterministic and isolated to a known test.
- The changed code is clearly unrelated to the failing subsystem.
- The focused test and relevant subsystem tests pass.
- The failure is recorded as pre-existing with a reproduction and issue reference.

A focused rerun is not sufficient:
- Before release or tagging.
- After changes to shared registries, serialization, common runtime state, deterministic ordering, networking, or scheduler infrastructure.
- When a failure is intermittent, timing-sensitive, or order-dependent.
- When the failure's cause is unknown.
- When a test has been modified or removed.

The known naval ferry landing-spread failure must remain visible in test reports until fixed or explicitly resolved. Do not count a suite with that failure as fully green.

### 6.5 Determinism checks

For authoritative simulation changes:

1. Run the same seed and command stream multiple times.
2. Compare per-tick authoritative state hashes or the project's equivalent deterministic trace.
3. Compare entity creation/destruction order, resource totals, positions, health, ownership, diplomacy, and match result.
4. Repeat with different process launch conditions where supported.
5. Verify that render frame rate and animation LOD do not change authoritative hashes.
6. Verify that worker completion timing (if any) does not change merge order or outcomes.
7. Test save/load or replay boundaries if the changed state is serialized.

A deterministic mismatch is a correctness failure, not a performance tradeoff.

### 6.6 Rendered benchmark protocol

For the 1000v1000 scenario:

- Use the same seed and map archetype for baseline and candidate.
- Warm up shaders/resources before measurement.
- Run at least 5 measured repetitions; use median and p95, and report the spread.
- Capture 1280×720 baseline for direct comparison, then separately test intended shipping resolutions.
- Keep camera path, zoom, selection state, and edge-pan behavior repeatable.
- Record frame time, CPU game-thread time, GPU time if available, draw calls, primitives, objects, batch count, active instances, and subsystem timings.
- Test stationary camera, continuous pan, edge-pan, mass combat, mass death, and high-VFX scenes.
- Do not use a single best run. Do not hide outliers; explain them.
- If shared-host noise is high, repeat on an isolated machine and compare process span separately from full frame time.

### 6.7 Headless 8-player protocol

- Run 8 AI factions on representative map archetypes.
- Include FFA and team configurations.
- Use fixed seeds and at least several seeds per release candidate.
- Record tick avg/p95/p99/max, AI decision avg/p95/max, scheduler queue age, faction progress, resources, sites, army size, stuck counters, and match duration.
- Include a 30-minute soak with no unbounded memory growth, scheduler starvation, or deadlock.
- Test naval/ferry maps, blocked routes, low-resource starts, asymmetric starts, and faction elimination.
- Confirm that the server does not instantiate or depend on visual unit scenes.

### 6.8 Visual verification

For any change touching MultiMesh, animation, materials, culling, fog, health bars, VFX, cursor, minimap, or camera:

- Capture before/after screenshots with identical camera, zoom, seed, and scene state.
- Inspect at least one dense combat scene and one sparse scene.
- Inspect near, middle, and far animation LOD ranges.
- Inspect selection, hover, health bars, fog boundaries, and faction colors.
- Check for popping, stale markers, missing units, z-fighting, transparency sorting, shadow regressions, and incorrect culling.
- Confirm full 3D models and procedural animation remain active.
- A performance win that causes visible correctness regressions is not accepted.

### 6.9 GPU and present profiling

The project has not yet completed RGP/PresentMon capture. Until that is done, do not attribute the whole 47 ms frame to game CPU work.

Capture:
- CPU game-thread and render-thread spans.
- GPU frame duration and pass breakdown where supported.
- Driver submission and present wait.
- Compositor/Wayland behavior.
- VSync/present mode and frame pacing.
- Overdraw/transparency and shadow cost.
- MultiMesh draw count and material/pass fragmentation.

Use AMD Radeon GPU Profiler (RGP) or an equivalent supported GPU capture for GPU pass analysis, and PresentMon or platform-equivalent tooling for frame pacing/present timing. Keep capture settings and tool versions with the report.

---

## 7. Prioritized next-wave roadmap

Execute these as separate, reviewable vertical slices. Reorder only when new profiling evidence demonstrates a more important bottleneck. File names below are subsystem search anchors, not permission to invent a path: inspect the repository and use the actual existing filenames/symbols before editing.

### Slice 1 — Cursor hover cache correctness and hit-rate proof

**Why first:** Known ~3.7 ms hot spot; edge-pan camera movement invalidates every poll.

**Likely subsystem/files:** `SkirmishCursor` implementation, camera controller/edge-pan, selectable spatial index, cursor picking tests.

**Work:**
- Add explicit cache key/version inputs for cursor, camera, terrain, selectable spatial state, and visibility.
- Separate camera-motion invalidation from cursor-motion invalidation.
- Use spatial-hash broadphase candidates and reusable buffers.
- Add counters for polls, repicks, hit rate, invalidation reason, candidates, and duration.

**Acceptance:**
- p95 cursor cost ≤0.5 ms in the same rendered stress scenario.
- Moving-cursor cache hit rate is measured and reported; stationary cursor during edge-pan does not trigger redundant full repicks.
- No stale hover/selection result after meaningful camera or world changes.
- Deterministic tie-breaking and all cursor tests pass.
- Before/after capture includes edge-pan and moving cursor.

### Slice 2 — Health-bar first-cycle and entity-entry churn

**Why:** Observe spike around 4.3 ms despite typical manual update around 0.76 ms.

**Likely subsystem/files:** Rev 138 health-bar observe/priority precompute, unit lifecycle events, selection/visibility event sources.

**Work:**
- Make entity entry/death/visibility/selection changes incremental.
- Add generation/version checks for slot reuse.
- Ensure sliced phases advance monotonically and do not restart.
- Reuse priority and output buffers; instrument dirty count and slice progress.

**Acceptance:**
- Churn spike ≤2 ms p95 in mass spawn/death/selection test.
- Steady-state health-bar work ≤1 ms p95.
- No stale bars, hidden-enemy leakage, or missing selected/hero bars.
- No recurring allocation proportional to all units.

### Slice 3 — Minimap spike elimination

**Why:** Current refresh costs around 8.6 ms every second.

**Likely subsystem/files:** minimap renderer/data model, fog bitsets, territory and unit marker event producers.

**Work:**
- Track dirty cells/markers and update incrementally.
- Slice unavoidable full refreshes across frames.
- Keep full refresh for initialization/recovery only.
- Make visibility versioning explicit.

**Acceptance:**
- Refresh work ≤2 ms per frame.
- No one-second periodic hitch above 2 ms attributable to minimap.
- Marker age and dirty backlog are instrumented.
- Fog privacy and faction/team visibility tests pass.

### Slice 4 — Draw-call inventory and batch fragmentation reduction

**Why:** Approximately 786 calls versus <150 stretch target.

**Likely subsystem/files:** MultiMesh batch manager, material/shader variants, shadows, selection outlines, buildings, VFX, terrain/decals.

**Work:**
- Produce a per-category draw-call inventory.
- Identify duplicate material/pass variants and one-off objects.
- Consolidate only compatible groups; use shared materials and batched overlays where safe.
- Add batch fragmentation diagnostics.

**Acceptance:**
- Near-term target ≤250 draw calls in the exact 1000v1000 scene.
- No visual regressions in shadows, selection, faction tint, water, siege, heroes, or transparency.
- Report calls by category and pass; show where each reduction came from.
- No new per-unit scene nodes.

### Slice 5 — MultiMesh upload and animation cadence profiling

**Why:** Unit batching is already strong, but full animator sync is a large aggregate cost.

**Likely subsystem/files:** MultiMesh batch upload, procedural pose evaluator, animation LOD scheduler, instance binding table.

**Work:**
- Separate pose calculation, changed-pose collection, and GPU upload timings.
- Count changed instances and bytes uploaded per frame.
- Validate deterministic stagger and cadence transition behavior.
- Avoid uploading unchanged transforms/custom data.

**Acceptance:**
- Unit batch update ≤1.5 ms p95 in the target stress scene.
- Actual per-frame animation work ≤1.5 ms p95.
- Full animation and full low-poly 3D geometry remain enabled.
- No pose popping or animation freeze at 28/44/56 m transitions.

### Slice 6 — World/physics tick attribution and hot-loop reduction

**Why:** World advance ~9.9–12.5 ms and physics ~13.6 ms need scope-level attribution.

**Likely subsystem/files:** world simulation coordinator, physics/broadphase, combat/movement systems, spatial hashes.

**Work:**
- Add exclusive timing scopes and per-system counters.
- Identify top five systems by inclusive and exclusive cost.
- Remove repeated full scans and per-entity allocations.
- Add bounded incremental work only where semantic correctness permits.

**Acceptance:**
- World advance ≤5 ms average and ≤8 ms p99, or a documented measured bottleneck plan with a material reduction.
- Physics ≤5 ms average and ≤8 ms p99.
- Combined authoritative work ≤12 ms average and ≤20 ms p99.
- Determinism hashes remain identical for same inputs.

### Slice 7 — Shared route/flow-field reuse and congestion telemetry

**Why:** A* is bounded and cached; large armies can still duplicate similar route work.

**Likely subsystem/files:** deterministic A* planner, chunk cache, planner-state slicing, formations, spatial hash.

**Work:**
- Instrument route-key duplication and shared-destination demand.
- Add a flow-field prototype for a high-volume shared objective class.
- Cache by goal region, movement class, terrain revision, and access rules.
- Keep local formation and separation behavior.
- Compare A* baseline and shared field under the same deterministic test.

**Acceptance:**
- Route planner p95 work reduced by at least 25% in the selected shared-goal scenario.
- No route correctness regression for naval, ferry, transport, siege, or blocked terrain.
- Cache invalidation is chunk-scoped and version-safe.
- Same seed produces same route choices.

### Slice 8 — AI scheduler tail-latency and starvation control

**Why:** Average decision work is low, but max around 9.5 ms is too spiky.

**Likely subsystem/files:** weighted AI scheduler, planner-state slices, threat phase slices, `AiRuntimeConfig`, AI telemetry/tests.

**Work:**
- Attribute max-cost jobs and queue age by faction/layer/job type.
- Add deterministic work-unit limits and reserved urgent capacity.
- Add starvation detection and bounded recovery.
- Avoid real elapsed time controlling authoritative scheduling.

**Acceptance:**
- AI decision average ≤1 ms and max ≤4 ms per tick in the standard 8-player stress scenario.
- Tick p99 ≤8 ms.
- No eligible critical task starved >2 seconds.
- Same seeds produce identical scheduled job sequence and outcomes.

### Slice 9 — 8-faction diplomacy and liveness soak suite

**Why:** Natural 10–12 minute collapse is encouraging but needs broader invariant coverage.

**Likely subsystem/files:** strategic AI, diplomacy/aggro state, anti-snowball/site crisis, match-end logic, headless test harness.

**Work:**
- Add progress invariants and stuck-plan diagnostics.
- Exercise FFA/team, alliances, ceasefires, faction elimination, blocked routes, low resources, and naval maps.
- Record faction-level progress traces and match-end reasons.

**Acceptance:**
- 30-minute soak completes without deadlock, unbounded memory growth, or scheduler starvation.
- No living faction violates the liveness invariant for more than the defined recovery window.
- At least several fixed seeds per map/configuration are stable and reproducible.
- Match collapse remains in the intended 10–12 minute range for the current baseline scenario unless design explicitly changes it.

### Slice 10 — GPU/present capture and frame-time decomposition

**Why:** The current 47 ms frame cannot be optimized rationally without isolating CPU, GPU, submission, and present.

**Likely subsystem/files:** benchmark harness, render diagnostics, build/run documentation; external capture configuration.

**Work:**
- Capture RGP or equivalent GPU pass data and PresentMon/platform-equivalent frame pacing.
- Separate CPU game thread, render thread, GPU, present wait, and compositor.
- Compare stationary, pan, mass combat, and high-transparency scenes.

**Acceptance:**
- Reproducible capture with tool versions and settings.
- Bottleneck classification supported by evidence.
- A prioritized follow-up list with measured cost by pass/system.
- No performance claim based solely on profiler inclusive time.

### Slice 11 — Full suite at HEAD and known ferry failure resolution

**Why:** The full suite has not been rerun at the current HEAD; one known ferry landing-spread test is red.

**Likely subsystem/files:** canonical test runner, ferry/transport landing placement, resource validator, hygiene scripts.

**Work:**
- Re-run the complete suite at a clean current HEAD.
- Reproduce the ferry failure and determine whether it is flaky, obsolete, or a real defect.
- Fix the behavior/test contract, or document a narrowly scoped known failure with an issue and owner.
- Preserve all assertions unrelated to the defect.

**Acceptance:**
- Full suite results reported with exact count and command.
- 0 unexplained failures.
- Ferry test is green or explicitly tracked with evidence and release sign-off.
- Resource validator remains 0 errors / 0 warnings; hygiene remains 4/4.

### Slice 12 — Windows runtime smoke and release evidence bundle

**Why:** Desktop-first requires a verified Windows path, not only Linux development confidence.

**Likely subsystem/files:** export presets, input/window/render startup, networking bootstrap, release scripts/docs.

**Work:**
- Export and launch on a clean supported Windows environment.
- Test host/client startup, dedicated server startup, match join/leave, input, rendering, audio, and match end.
- Capture logs and driver/runtime information.

**Acceptance:**
- No startup errors or missing resources.
- Dedicated server remains headless and authoritative.
- Client can complete a basic match lifecycle.
- Release evidence includes OS, GPU/driver, build hash, test result, and known limitations.

---

## 8. Review checklist

Every PR/agent task should answer these questions.

### Correctness and authority
- [ ] Is every gameplay outcome still server-authoritative?
- [ ] Are client inputs validated for ownership, visibility, range, resources, cooldown, and legal state?
- [ ] Does the change preserve deterministic ordering and stable tie-breakers?
- [ ] Can a render-rate, animation, or worker-thread timing difference alter simulation?
- [ ] Are stale entity IDs, slot reuse, and generation/version checks handled?
- [ ] Are fog and diplomacy privacy rules preserved?

### Performance
- [ ] Is the hot path identified with a baseline measurement?
- [ ] Are loops bounded or demonstrably small?
- [ ] Are allocations and scene-tree lookups avoided in mass-entity loops?
- [ ] Are buffers reused and capacities/overflow handled?
- [ ] Does the change reduce total work rather than move it elsewhere?
- [ ] Are p95/p99 and worst spikes reported, not only averages?
- [ ] Is cache invalidation precise and versioned?
- [ ] Are batch count, draw calls, and instance uploads measured where relevant?

### Architecture and maintainability
- [ ] Is new code typed GDScript?
- [ ] Is the responsibility cohesive and the API explicit?
- [ ] Is the script ≤1000 lines, or is grandfathering documented?
- [ ] Are definitions and balance values data-driven in `.tres`/registries?
- [ ] Are runtime state and immutable definitions separated?
- [ ] Are comments explaining invariants and reasons rather than narrating obvious code?
- [ ] Are diagnostics useful without adding hot-path overhead?

### Tests and evidence
- [ ] Is there a focused regression test?
- [ ] Are relevant subsystem tests and validators run?
- [ ] Are determinism tests run when authoritative state/order changes?
- [ ] Is the benchmark command exact and reproducible?
- [ ] Are screenshots/captures included for visual changes?
- [ ] Are known failures distinguished from newly introduced failures?
- [ ] Is the full suite run when the change requires it?

### Project constraints
- [ ] Full low-poly 3D models remain in use.
- [ ] Procedural limb/pose animation remains enabled.
- [ ] No per-unit `NavigationAgent3D` or RVO nodes.
- [ ] No 2D impostors/billboards.
- [ ] No animation disabling or dynamic graphics-quality drops.
- [ ] Fixed manual graphics quality remains intact.
- [ ] Server authority and typed GDScript are preserved.

---

## 9. Common pitfalls specific to Wars of Zurna

1. **Optimizing the wrong frame metric.** A 47 ms rendered frame may include GPU, present, and compositor waits. Isolate the pipeline before attributing it to GDScript.
2. **Treating aggregate animation time as per-frame cost.** The LOD scheduler distributes work. Inspect actual frame distribution and visual cadence.
3. **Assuming fewer draw calls always means faster rendering.** A merged material may increase shader complexity, overdraw, or shadow work. Measure GPU passes.
4. **Invalidating all hover picks during camera pan.** Camera movement does not automatically require a full pick on every poll; use versioned cache inputs and correctness tests.
5. **Rebuilding health-bar state on entity churn.** Spawn/death/visibility events should update affected records, not restart a full scan.
6. **Replacing a periodic minimap hitch with stale information.** Slicing must preserve fog privacy and a defined freshness bound.
7. **Adding a cache without an invalidation model.** Every cache needs a complete key, version source, invalidation rule, and stale-result test.
8. **Using wall-clock time for deterministic scheduling.** CPU time can be measured, but gameplay scheduling must use deterministic work units and stable order.
9. **Parallelizing mutable simulation too early.** Threading can add nondeterminism, synchronization overhead, and stale state. Snapshot first, merge deterministically.
10. **Using scene nodes as entity storage.** At 2,000 units, per-unit node behavior creates avoidable traversal, signal, and allocation costs.
11. **Assuming a passing small test proves scale.** A 100-unit test does not validate 2,000-unit allocation, cache, batch, or scheduler behavior.
12. **Trusting averages.** First-cycle, mass-entry, mass-death, minimap, and planner spikes are often the real user-visible problem.
13. **Ignoring test baseline debt.** The known ferry failure and unrerun full suite must remain explicit.
14. **Hardcoding balance in optimization code.** Performance refactors must not accidentally change unit stats, AI behavior, or faction fairness.
15. **Letting LOD affect gameplay.** Animation LOD is visual scheduling only. Hitboxes, movement, attack timing, and authoritative collision remain independent.
16. **Changing stable IDs during compaction.** Instance indices and dense slots are not entity identity. Use stable IDs plus generation/version checks.
17. **Over-slicing everything.** Slicing adds state complexity and latency. Slice only work that can safely span frames/ticks and define completion deadlines.
18. **Growing manager scripts indefinitely.** Split by responsibility before a manager becomes a second engine hidden inside one file.

---

## 10. Required engineering report format

Every meaningful optimization or architecture change should finish with a concise report:

```text
Wars of Zurna — Rev <N> / <short SHA>

Goal:
- One sentence describing the bottleneck or correctness issue.

Changed:
- Files and symbols.
- Data/API changes.
- Any cache, scheduler, or versioning rules.

Baseline:
- Machine / OS / renderer:
- Scenario / seed / units / factions:
- Exact command:
- Before: avg / p95 / p99 / max:
- Relevant counters:

After:
- Exact command:
- After: avg / p95 / p99 / max:
- Relevant counters:
- Difference and percentage:

Correctness:
- Focused tests:
- Subsystem tests:
- Validator / hygiene:
- Determinism result:
- Visual checks:

Constraints:
- Server authority preserved:
- Full 3D and procedural animation preserved:
- No forbidden node/impostor/quality shortcut:
- Allocation and script-size notes:

Known limitations:
- Host noise:
- Unrun tests:
- Existing failures:
- Follow-up work:
```

Do not report “X% faster” unless before/after use the same scenario, machine, renderer, and measurement method. If the environment differs, label the comparison non-equivalent.

---

## 11. Definition of done

A task is done only when all applicable conditions are met:

- The change solves one stated problem and does not silently change unrelated gameplay.
- Server authority, deterministic simulation, typed GDScript, data-driven content, and the project's visual constraints are preserved.
- New hot-path work is bounded, measured, and allocation-conscious.
- Focused tests pass; relevant subsystem tests and validators pass.
- Determinism is verified for authoritative changes.
- Visual behavior is inspected for presentation changes.
- Benchmark results include exact commands and percentile data.
- Known failures and unrun tests are stated plainly.
- Documentation and telemetry reflect the new behavior.
- The change is small enough to review and can be reverted independently.

### Final engineering principle

**Wars of Zurna should scale by doing less redundant work, organizing data for batch processing, and scheduling unavoidable work predictably—not by removing the 3D battlefield, turning off animation, weakening authority, or hiding quality loss.** Preserve the systems that already work, measure the real bottleneck, and make every optimization falsifiable with tests and repeatable benchmarks.
