<!-- Raw Google AI Mode response captured 2027-01-02 while requesting SKILLS.md.
     Canonical project playbook: /SKILLS.md (received from ChatGPT, saved verbatim).
     Google response was malformed at a code-block boundary; kept for provenance. -->

# SKILLS.md — Wars of Zurna Engineering & Performance Playbook

**Target Stack:** Godot 4.8 Stable • Typed GDScript • Dedicated Server Authoritative • Forward+ Desktop
**Baseline:** Rev 138 (`96e54be` on `master`, `v1.5.8`) • Readiness `96.91/100` • Validator `227 .tres` (`0` errors / `0` warnings)
**North Star:** 2,000 active combat units (`1000v1000`) + 8 AI factions at **60 FPS (`16.67 ms` frame budget)** on desktop with full low-poly 3D limb animation and fixed manual graphics quality.

---

## 1. Current-State Audit (Rev 138)

### What Is Already Excellent (Preserve & Reuse)
* **Server-Authoritative & Data-Driven Core:** 227 `.tres` resources across 9 registries (182 entries) cleanly decouple simulation rules from scene nodes. Code hygiene is `4/4` with `<=1000` line module discipline.
* **Headless 8-Player Simulation Efficiency:** At `4.6 ms` avg tick (`9.7 ms` p99) and `0.58 ms` avg AI decision time (`9.5 ms` max), the multi-layer AI (strategic/operational/tactical) and deterministic weighted scheduler (cost budget `4/tick`) already fit comfortably inside a `16.67 ms` server budget for 8 factions. Matches naturally resolve in `10–12` minutes via anti-snowball and site-crisis logic.
* **Instanced Rendering Architecture:** `UnitMultiMeshBatch` (~142 active groups, 2,048 bindings, ~21,798 limb/part instances for 2,008 units) avoids per-unit `MeshInstance3D` node overhead while preserving distinct modular body parts.
* **Temporal Slicing & Spatial Partitioning:** Spatial hash grids, chunk-indexed deterministic A* with bounded budgets, fog bitsets, sliced `VisibilityCulling` (`0.5–0.65 ms`), procedural animation LOD (`28/44/56 m` at `2/3/4` frame cadence dropping `16.9 ms` full sync to `~1.1 ms` amortized), and Rev 138's `BattlefieldVfx` phase-slicing (`0.87 ms`, down from `2.06 ms`) demonstrate strong frame-budget discipline.

### What Is Actually Missing (The Gap to 60 FPS)
* **Frame Time & Submission Overhead (`~47 ms` / `~22 FPS` vs. `16.67 ms`):** Even accounting for Wayland shared-host jitter (`16–32 ms` process span), the rendered client is roughly `2.5x–3x` over budget.
* **Simulation Tick Spike at 2,000 Units (`9.9–12.5 ms` world advance / `13.6 ms` physics tick vs. `<= 8.0 ms` target):** Dense `1000v1000` melee engagements push spatial queries, separation/avoidance, and combat resolution past half the frame budget before rendering even starts.
* **Draw Call & Primitive Inflation (`~786` draw calls & `6.16M` primitives vs. `< 150` draw calls & `< 2.5M` primitives):** `UnitMultiMeshBatch` accounts for ~142 draw calls; the remaining `~644` draw calls come from static environment props, buildings, projectiles, health bars, decals/selection rings, and shadow passes (`DirectionalLight3D` cascades re-rendering `6.16M` primitives).
* **Periodic & Input-Driven CPU Spikes:**
  * `Minimap` full refresh spikes `~8.6 ms` every `1.0 s` (blows half a 60 FPS frame once per second).
  * `WorldHealthBars` observe phase spikes `~4.3 ms` on first-cycle/entry churn despite `0.76 ms` steady-state manual draw.
  * `SkirmishCursor` costs `~3.7 ms` per poll because edge-pan camera motion invalidates the hover raycast/pick cache every frame.
* **Verification & Profiling Blind Spots:** Full test suite (`~107` suites / `~793` tests) has not been executed at `HEAD`; pre-existing naval ferry landing-spread test failure remains unfixed; no native Windows runtime smoke or GPU hardware capture (RGP / PresentMon) exists to isolate Wayland compositor overhead from actual GPU raster/vertex bottlenecks.

---

## 2. Non-Negotiable Rules & Codebase Anti-Patterns

### Hard Project Constraints
1. **Strict Server Authority:** Simulation state mutates *only* on the authoritative server tick. Clients send validated intent commands (`move`, `attack_move`, `cast_ability`, `build`, `train`) and render replicated snapshots/deltas. Never trust client-reported hits, positions, fog state, or resource deltas.
2. **Strict Typed GDScript:** Every variable, parameter, return type, and array/dictionary (`Array[int]`, `Dictionary[int, UnitData]`) must be statically typed to enable GDScript VM typed opcode optimization and prevent variant boxing.
3. **Data-Driven Everything:** Stats, costs, cooldowns, AI weights, formations, and ability curves live in `.tres` resources validated by the resource validator (`0 errors / 0 warnings`). Hardcoding balance numbers in `.gd` scripts is forbidden.
4. **File Size & Slice Discipline:** Keep all `.gd` files `<= 1,000` lines (unless explicitly grandfathered; refactor grandfathered files downward when touched). Ship small, coherent vertical slices accompanied by unit/integration tests, `.tres` validator pass, hygiene check (`4/4`), and updated docs.
5. **Visual Fidelity Invariants:** Keep full low-poly 3D models and procedural limb/pose animation active for all 2,000 units. Keep graphics quality settings fixed/manual—**never** introduce dynamic resolution scaling, dynamic shadow disabling, or runtime quality downgrades.

### Forbidden Anti-Patterns (Immediate PR Rejection)
* **NO Per-Unit Scene Nodes for Simulation/Navigation:** Never attach `NavigationAgent3D`, `NavigationObstacle3D`, `CharacterBody3D`, `RigidBody3D`, `Area3D`, or `AnimationPlayer` to individual combat units.
* **NO 2D Impostors / Billboards for Units:** Never swap 3D unit meshes for camera-facing 2D quads/sprites at distance.
* **NO Animation Freezing/Disabling:** Distance LOD may reduce update cadence (`2/3/4` ticks) and simplify secondary limb bones, but units must never slide in T-pose or freeze mid-stride.
* **NO Per-Frame Heap Allocations in Hot Loops:** Never instantiate `Array`, `Dictionary`, `Vector3`, `Transform3D`, `Callable`, or string concatenations (`"unit_" + str(id)`) inside `1..2000` unit loops.
* **NO Unbounded `PhysicsDirectSpaceState3D` Raycasts:** Never fire physics raycasts per unit or per cursor poll without spatial-grid pre-filtering and dirty-flag gating.

---

## 3. Measurable Performance Budgets & Targets

All measurements target `1000v1000` (`2,000` active combat units + `8` AI factions) at `1280x720` Forward+ Desktop:

| Subsystem / Metric | Rev 138 Baseline | Target Budget (60 FPS) | Hard Ceiling (Fail Gate) |
| :--- | :--- | :--- | :--- |
| **Total Frame Time (Client)** | `~47.0 ms` (`~22 FPS`) | `<= 16.67 ms` (`60 FPS`) | `18.0 ms` (`p95`) |
| **Authoritative Sim Tick (2,000 units)** | `9.9 – 12.5 ms` | `<= 6.50 ms` | `8.00 ms` |
| **Physics Server Step (`_physics_process`)** | `13.6 ms` | `<= 2.50 ms` | `3.50 ms` |
| **Headless 8-Player Sim Tick (`avg / p99`)** | `4.6 ms / 9.7 ms` | `<= 4.50 ms / <= 8.50 ms` | `6.00 ms / 11.0 ms` |
| **AI Scheduler Decision (`avg / max`)** | `0.58 ms / 9.5 ms` | `<= 0.60 ms / <= 3.00 ms` | `1.00 ms / 4.50 ms` |
| **Procedural Animation Sync (Amortized)** | `~1.10 ms` (`16.9 ms` full) | `<= 1.00 ms` | `1.40 ms` |
| **UnitMultiMeshBatch Buffer Upload** | `1.70 – 2.30 ms` | `<= 1.20 ms` | `1.60 ms` |
| **VisibilityCulling (Sliced)** | `0.50 – 0.65 ms` | `<= 0.45 ms` | `0.65 ms` |
| **WorldHealthBars (`steady / peak`)** | `0.76 ms / 4.30 ms` | `<= 0.50 ms / <= 0.90 ms` | `1.20 ms` |
| **BattlefieldVfx (Phase-Sliced)** | `0.87 ms` | `<= 0.60 ms` | `0.85 ms` |
| **SkirmishCursor Hover Pick** | `3.70 ms` | `<= 0.25 ms` | `0.50 ms` |
| **Minimap Refresh (`amortized / spike`)** | `~0.14 ms / 8.60 ms` | `<= 0.35 ms / <= 0.60 ms` | `1.00 ms` |
| **HUD Update** | `0.67 ms` | `<= 0.40 ms` | `0.65 ms` |
| **Total Draw Calls (Main + Shadow)** | `~786` | `<= 140` | `180` |
| **Total Rendered Primitives** | `~6.16M` | `<= 2.20M` | `3.00M` |
| **Active Scene Objects (`Object` count)** | `~1,414` | `<= 1,200` | `1,500` |
| **8-Player Match Liveness (Natural Collapse)** | `10 – 12 min` | `8 – 14 min` (`100%` completion) | `> 18 min` or stalemate |

---

## 4. Architecture & Data-Oriented Requirements

### Data-Oriented Storage in GDScript
* **Structure of Arrays (SoA) for Hot Simulation State:** Store core unit attributes in parallel typed `Packed*Array` buffers indexed by dense slot `0..N-1` (with a `unit_id -> slot` integer lookup map and swap-remove free list):
  * `pos_x`, `pos_z`, `vel_x`, `vel_z`, `facing_rad`: `PackedFloat32Array`
  * `hp`, `max_hp`, `attack_cooldown`, `move_speed`, `radius`: `PackedFloat32Array`
  * `faction_id`, `unit_type_id`, `state_flags`, `lod_tier`, `target_slot`: `PackedInt32Array`
* **Why:** Iterating `PackedFloat32Array` in typed GDScript eliminates object pointer chasing, improves CPU cache locality, and enables direct slice copies into MultiMesh transform buffers.

### MultiMesh & Instancing Discipline
* **Preserve `UnitMultiMeshBatch` (`~142` groups, `2,048` bindings, `~21,798` limb instances):** Group instances strictly by `(mesh_rid, material_rid)`. Never break batching with per-instance shader uniforms (`instance_shader_parameters` breaks/splits batches if misconfigured); encode team color, faction trim, hit-flash, and selection tint into `MultiMesh` per-instance `Color` (`COLOR` semantic) and `custom_data` (`INSTANCE_CUSTOM` RGBA float).
* **Consolidate Non-Unit Draw Calls (`~644` -> `< 40`):**
  * Convert static environment props (trees, rocks, ruins, cliffs) into chunked `MultiMeshInstance3D` atlased batches (`1` draw call per prop archetype per visibility cluster).
  * Batch buildings by nation/material atlas or merged static chunk meshes.
  * Batch projectiles, arrows, selection rings, and ground decals into dedicated `MultiMeshInstance3D` pools—never individual `MeshInstance3D` nodes.
  * Audit shadow casters: disable `cast_shadow` on tiny ground clutter, distant small props, and minor particles; tune `DirectionalLight3D` cascade distances so distant LOD tiers do not duplicate `6.16M` primitives across 4 shadow splits.

### Procedural Animation & LOD (`28 / 44 / 56 m`)
* **Keep Tiered Cadence (`2 / 3 / 4` ticks):**
  * `Tier 0 (< 28 m)`: Update every frame; full limb articulation (torso, head, left/right arm, weapon, left/right leg).
• Tier 1 (28–44 m): Update every 2nd frame; full limb articulation with linear velocity extrapolation on skipped frames.
• Tier 2 (44–56 m): Update every 3rd frame; upper-body attack/idle + simplified leg stride cycle.
• Tier 3 (> 56 m, inside frustum): Update every 4th frame; root bob + primary limb swing (never frozen).
• Staggered Phase Modulo: Always gate updates via (slot_index + frame_counter) % cadence == 0 so workload distributes evenly across frames with zero synchronization spikes.
• Skip Off-Screen Transform Uploads: Units failing frustum + shadow-caster bounds check update logical animation phase counter only, skipping RenderingServer.multimesh_instance_set_transform() until re-entering view.

Spatial Hashing & Local Avoidance

• Flat Integer-Keyed Spatial Hash Grid: Use a uniform 2D grid (cell_size = 4.0 m for melee/separation, 16.0 m for aura/target acquisition) backed by pre-allocated PackedInt32Array head/next linked lists (cell_head[hash] -> next_unit[slot]). Clearing the grid each tick is a single cell_head.fill(-1) (O(cells) with zero allocations).
• Deterministic Separation Without RVO Nodes: Compute soft repulsion forces from immediate 3x3 neighbor cells using squared distance checks (dx*dx + dz*dz < combined_r_sq). Cap neighbor evaluations per unit to 12 closest slots to guarantee O(N) worst-case time even when 500 units stack on a chokepoint.

Pathfinding & Flow Fields

• Preserve Deterministic Chunk-Indexed A + Bounded Budgets:* Maintain macro waypoint paths via chunk-indexed A* with a strict node-expansion budget per tick (e.g., max 256 nodes/tick across all requesters).
• Shared Flow/Vector Fields for Mass Formations: When >= 16 units share a destination chunk within a 12 m radius, generate/reuse a cached chunk-local Dijkstra/integration flow field (TTL = 30 ticks) rather than running individual A* queries per unit.

VFX, Health Bars, Culling & Minimap

• WorldHealthBars Zero-Churn Pool: Pre-allocate a fixed ring/pool of MultiMesh quad instances (max 512 visible bars, prioritized by damaged/selected/hero/combat-active status). Eliminate first-cycle dictionary/array churn by reusing pre-sized PackedFloat32Array transform + custom-data buffers and updating only dirty/visible slots via phase-sliced scans.
• BattlefieldVfx Ring Buffers: Keep phase-sliced scanning (0.87 ms); enforce hard active caps per VFX category (e.g., 256 active projectiles, 128 impact bursts) with oldest-eviction ring buffers.
• SkirmishCursor Decoupled Hover Pick: Replace PhysicsDirectSpaceState3D mesh raycasts with an analytical ground-plane intersection (y = terrain_height(x, z)) + spatial hash cell query (3x3 cells around cursor world point) against unit/building bounding cylinders. Cache the result keyed by quantized (cursor_world_x_cm, cursor_world_z_cm) so smooth edge-pan camera motion costs < 0.15 ms instead of 3.7 ms.
• Minimap Time-Sliced Incremental Rendering: Eliminate the 8.6 ms 1-second spike by splitting minimap updates across 8 frames (125 ms per cycle, ~0.5–0.8 ms per frame): slice 1–2 updates fog-of-war Image bytes (PackedByteArray), slice 3–6 plots unit dots (250 units/frame) into a pre-allocated pixel buffer, slice 7–8 uploads via ImageTexture.update().

Fixed Timestep, Zero-Allocation & Threading Boundaries

• Deterministic Fixed Timestep: Run simulation at a fixed 20 Hz (50 ms sim step) or 30 Hz (33.33 ms sim step) decoupled from render FPS, with visual transform interpolation (alpha = accumulator / fixed_dt) during MultiMesh upload. Decoupling 1000v1000 combat/separation from 60 Hz rendering immediately cuts per-frame simulation CPU cost by 2x–3x while keeping 60 FPS camera/animation smooth.
• Zero-Allocation Hot Loops: Pre-allocate all scratch PackedInt32Array, PackedFloat32Array, and Transform3D variables as member fields on the subsystem class. Verify Performance.get_monitor(Performance.MEMORY_STATIC) delta is 0 bytes across steady-state combat ticks.
• Godot 4.8 Threading Rules:
	• WorkerThreadPool may read immutable/double-buffered SoA snapshots (pos_x, pos_z, lod_tier, anim_time) to compute PackedFloat32Array MultiMesh transform buffers in parallel across worker threads.
	• Never mutate SceneTree, Node, Resource, or non-thread-safe RenderingServer state from worker threads; commit the pre-computed PackedFloat32Array via RenderingServer.multimesh_set_buffer() on the main thread.

5. 8-Player AI Hierarchy, Diplomacy & Liveness Invariants


Three-Layer Architecture & Weighted Scheduler

• Deterministic Weighted Scheduler (cost budget = 4 / tick): Every AI faction has a deterministic priority accumulator incremented by urgency (under_attack, idle_army, resource_cap, hero_ready). Only factions whose selected action cost fits within the 4/tick budget execute that tick, bounding worst-case AI CPU time to <= 3.0 ms even with 8 active factions.
• Strategic Layer (Low Frequency — every 40–60 ticks): Evaluates macro economy, tech tier, expansion territory claims, relic control, and diplomatic posture (Alliance, Neutral, Rivalry, Total War).
• Operational Layer (Medium Frequency — every 10–20 ticks): Forms army groups, assigns rally points, coordinates naval transport embark/disembark staging, and triggers siege compositions against fortified territory nodes.
• Tactical Layer (High Frequency — sliced across units): Executes formation cohesion, hero ability targeting, focus-fire, kiting for ranged units, and tactical retreat when local strength ratio drops below profile threshold.

Diplomacy, Aggro & Anti-Snowball Rules

• Dynamic Threat/Aggro Matrix: Each AI tracks threat_score[faction_id] driven by territory proximity, military power delta, relic possession, and recent damage dealt.
• Anti-Snowball & Site-Crisis Escalation: When a faction exceeds 45% map control or holds majority relics, neighboring factions receive a diplomatic coalition bias (coalition_aggro_bonus) and target the leader's high-value territory sites (site_crisis), preventing passive turtling and ensuring decisive clashes.
• 5 Distinct AI Profiles (AiRuntimeConfig):
	1. Rusher / Aggressor: Early barracks, low retreat threshold, high raid frequency.
	2. Economist / Boomer: Fast worker saturation, defensive towers, late heavy tier-3 push.
	3. Tactician / Hero-Centric: Prioritizes hero XP creeps/relics, combined-arms micro, flanking.
	4. Siege / Territorial: Fortifies chokepoints, builds artillery/siege engines, methodical advance.
	5. Balanced / Adaptive: Counters dominant enemy unit tags (anti-cavalry, anti-siege) dynamically.

Liveness Invariants (Must Never Break)

1. No Naval/Island Deadlocks: If land pathfinding to all remaining enemies fails, the operational layer must queue naval transport capacity and validate valid coastal landing zones with sufficient unit-spread clearance (fix and guard the pre-existing naval ferry landing-spread test).
2. Stalemate Breaker Timer: After 8 minutes of match time, resource node regeneration decays and site-crisis capture timers accelerate so 8-player matches reliably conclude within 8–14 minutes.
3. Zero Idle-Army Lock: Any combat group idle outside base perimeter for > 15 seconds without valid orders automatically receives an aggressive recon/contest order toward the nearest contested territory or enemy structure.

6. Verification & Benchmark Protocol


Standard Gates (Run Before Every Commit)

1. Resource Validator Gate: Must report 227 .tres (or updated count), 0 errors / 0 warnings.
2. Code Hygiene Gate: Must score 4/4 (strict typing, line count <= 1000, naming conventions, no forbidden APIs).
3. Targeted Test Gate: Run the test suite(s) covering modified subsystems + any known failing tests immediately during iteration.
4. Full Test Suite Gate (~107 suites / ~793 tests): Mandatory before tagging a release, merging major simulation/AI changes, or closing an audit milestone.

Headless & Rendered Benchmark Commands

Use the project's existing benchmark entrypoints via CLI (godot --headless / desktop binary):
```bash

1. Resource Validator & Hygiene Check

godot --headless --path . --script res://tools/validate_resources.gd
godot --headless --path . --script res://tools/check_hygiene.gd

2. Targeted & Full Test Runner

godot --headless --path . --script res://tests/run_tests.gd --suite=naval_ferry
godot --headless --path . --script res://tests/run_tests.gd --all

3. 8-Player Headless Liveness & Determinism Bench (verify 10-12m collapse & identical state hash)

godot --headless --path . --script res://tools/bench_8p_headless.gd --seed=42001 --max-minutes=16
godot --headless --path . --script res://tools/bench_8p_headless.gd --seed=42001 --verify-determinism

4. 1000v1000 Rendered Stress Benchmark (1280x720 Forward+, fixed manual quality)

godot --path . --resolution 1280x720 --script res://tools/bench_1000v1000_render.gd --seed=10001 --frames=600
```
(Adjust exact flag names if wrapped by Makefile / scripts/bench.sh in repo root; always log raw CSV/JSON telemetry into artifacts/bench/.)

Determinism & Visual Verification Protocol

• Determinism Check: Run two identical seeds headless (--seed=42001) and assert identical rolling Zobrist/CRC32 simulation state hashes at ticks 500, 2000, and match_end. Any mismatch indicates unseeded randf(), dictionary iteration order dependence, or float non-determinism.
• Visual & Screenshot Regression Check: After any change to UnitMultiMeshBatch, procedural animation LOD, WorldHealthBars, BattlefieldVfx, or shaders, capture deterministic camera-bookmark screenshots at 20 m (close limb pose), 40 m (mid LOD), and 65 m (far LOD + full army silhouette) and verify:
	• All limbs attached with valid joint pivots (no exploded vertices or T-poses).
	• Faction colors, selection rings, and health bars readable without z-fighting.
	• Frame-time percentiles (p50, p95, p99) recorded alongside RenderingServer draw-call and primitive counters.
• Native GPU Capture (Closing the Linux/Wayland Blind Spot): Run a native Windows desktop smoke pass with AMD Radeon GPU Profiler (RGP) or Intel PresentMon to separate swapchain/compositor wait time from actual GPU vertex/fragment time.

7. Prioritized Next-Wave Roadmap (Top 10 Concrete Slices)


Priority	Slice Name	Target Subsystem / Files	Concrete Engineering Action	Acceptance Criteria
1	Fix Naval Ferry Landing-Spread & Green Full Suite	src/sim/naval/*, tests/sim/test_naval_ferry.gd	Fix landing slot dispersion ring/raycast validation so disembarking units never overlap/stall; run full 107-suite test suite at HEAD.	793/793 tests green (0 failures); validator 0/0; hygiene 4/4.
2	Decouple Fixed Sim Step (20/30 Hz) + Visual Interpolation	src/sim/world_clock.gd, src/render/unit_multimesh_batch.gd	Run authoritative world advance + separation on fixed 25–33.3 ms step; interpolate prev_pos -> curr_pos during render MultiMesh upload.	Client sim amortized cost <= 5.5 ms/frame at 1000v1000; determinism hash identical.
3	Draw Call Reduction Pass (786 -> < 150)	src/render/prop_batcher.gd, src/render/building_batcher.gd, src/render/shadow_rig.gd	Batch environment props & projectiles into MultiMeshInstance3D; disable shadows on small clutter/far passes; tune DirectionalLight3D cascade splits.	Total draw calls <= 150; rendered primitives <= 2.2M in 1000v1000 bench.
4	Analytical SkirmishCursor Hover Pick	src/ui/skirmish_cursor.gd, src/sim/spatial_hash.gd	Replace per-poll physics raycast with analytical terrain height intersection + 3x3 spatial hash cylinder check + quantized world-coord cache.	SkirmishCursor cost drops from 3.7 ms to <= 0.25 ms during continuous edge-pan.
5	Time-Sliced Incremental Minimap	src/ui/minimap_controller.gd	Split fog-of-war byte updates and unit dot plotting across an 8-frame round-robin schedule using pre-allocated PackedByteArray.	Eliminates 8.6 ms 1-second spike; max single-frame minimap cost <= 0.60 ms.
6	Zero-Churn WorldHealthBars Pool	src/render/world_health_bars.gd	Replace dynamic entry allocation/observe churn with a fixed 512-slot MultiMesh pool and dirty-bit ring update.	Steady-state <= 0.50 ms; first-cycle/churn spike drops from 4.3 ms to <= 0.90 ms.
7	SoA Hot-Loop & Physics Step Trim (13.6 ms -> <= 2.5 ms)	src/sim/unit_store.gd, src/sim/combat_solver.gd, src/sim/avoidance.gd	Audit remaining PhysicsServer3D queries in melee combat; move projectile/melee hit checks to spatial hash radius queries; cap neighbor separation to 12.	_physics_process <= 2.5 ms; world advance <= 6.5 ms in 1000v1000 melee clash.
8	WorkerThreadPool MultiMesh Transform Packing	src/render/unit_multimesh_batch.gd, src/render/limb_pose_solver.gd	Compute visible unit/limb PackedFloat32Array transform buffers across WorkerThreadPool group tasks from read-only SoA snapshot; upload on main thread.	UnitMultiMeshBatch + anim sync combined <= 1.6 ms for 21,798 limb instances.
9	Shared Chunk Flow-Fields for Mass Armies	src/sim/nav/route_planner.gd, src/sim/nav/flow_field_cache.gd	Reuse cached chunk-local flow fields when >= 16 units move to the same destination sector instead of individual A* queries.	Route planner p99 stays < 1.0 ms when ordering all 1,000 units simultaneously.
10	Windows Desktop Smoke & RGP/PresentMon GPU Capture	tools/bench_windows_smoke.ps1, docs/perf_baseline_v1_6.md	Run native Windows build (1000v1000), capture RGP/PresentMon trace, verify >= 60 FPS (<= 16.67 ms) sustained, and publish updated scorecard.	Verified >= 60 FPS (p95 <= 17.5 ms) on desktop GPU without Wayland host distortion.

7. Prioritized Next-Wave Roadmap (Top 10 Concrete Slices)Export to Sheets

8. Pre-Merge Review Checklist & Common Pitfalls


Mandatory PR / Slice Review Checklist

• Server Authority: Does all state mutation happen on the server simulation tick without trusting client inputs?
• Typed GDScript: Are all new variables, function signatures, and collection types explicitly typed (zero untyped Variant inference in hot paths)?
• Zero-Allocation Hot Loop: Are all Packed*Array, Transform3D, and scratch buffers pre-allocated outside 1..2000 loops?
• Visual Invariants: Are all 2,000 units rendered as full 3D low-poly MultiMesh limbs with procedural animation active and fixed quality settings intact?
• No Forbidden Nodes: Zero per-unit NavigationAgent3D, Area3D, CharacterBody3D, or 2D billboards introduced?
• File Size & Hygiene: Are all modified/new .gd files <= 1,000 lines and passing hygiene (4/4)?
• Validator & Tests: Did validate_resources pass (0 errors / 0 warnings) and relevant + full tests pass?
• Telemetry Delta: Did the 1000v1000 bench confirm equal or lower frame_ms, sim_ms, draw_calls, and primitives?

Common Pitfalls in This Codebase

1. Breaking MultiMesh Batching via Material Overrides: Setting material_override or per-instance shader parameters inconsistently splits UnitMultiMeshBatch groups and explodes draw calls from 142 back into thousands. Always pack visual state into INSTANCE_CUSTOM (Color).
2. Accidental PhysicsServer3D Queries Inside Unit Loops: Calling space_state.intersect_ray() or intersect_shape() per unit or per projectile causes PhysicsServer3D sync stalls (13.6 ms+). Always query the integer spatial hash grid first.
3. Dictionary Churn During Target/Health-Bar Updates: Creating or erasing Dictionary keys every frame for 2,000 units triggers GDScript hash-table rehashes and GC pressure. Use fixed-size PackedInt32Array slot maps and dirty bitsets.
4. Order-Dependent Iteration Breaking Determinism: Iterating over Dictionary.keys() where insertion order differs between client/server or across runs breaks lockstep/replay hashes. Always iterate over sorted integer slot or unit_id arrays.
5. Unthrottled Periodic Timers (1.0 s Spikes): Any system running on a 1.0 s timer (minimap, strategic AI, territory scan) will cause visible 60 FPS frame-time stutters if it processes all 2,000 units at once. Always slice work across N frames using (slot + tick) % N == 0.
