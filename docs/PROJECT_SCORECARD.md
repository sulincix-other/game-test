# Wars of Zurna — Project Readiness Scorecard (40-category rubric)

## Revision 140 — Minimap runtime refresh slicing + physics-free entity nodes (2027-01-02, on `2d5f6d9`)

- **Snapshot 96.9 / 100 (weighted 96.91, 40 categories) unchanged.** Server authority, deterministic simulation, fixed manual graphics quality, full 3D/procedural animation preserved.
- **Applied:** `SkirmishMinimap.request_refresh()` routes runtime selection/relic/territory/HUD refreshes through sliced `MinimapBlipJob` with in-flight coalescing; duplicate startup refresh removed; `SkirmishUnitEntity`/`BuildingEntity` now extend `Node3D` (no per-unit/building PhysicsServer bodies).
- **Evidence:** full suite 110/825/824 pass (only pre-existing ferry timing fail); validator 227 `.tres` 0/0; rendered `/tmp/opencode/rev140_final.log`: minimap sync 8.93 ms → request 1.30 ms + slice p95 0.56 ms, state_hash `1567378135`, pick parity 0/45, 0 errors.
- **Remaining:** ferry landing timing, Slice 2 health-bar churn, draw calls, multimesh/animation, world tick, route/flow fields, AI tail/8p soak, GPU capture, Windows smoke, 1000v1000 60 FPS.

## Revision 139 — SKILLS.md playbook + Slice 1 hover cache correctness, broadphase & telemetry (2027-01-02, on `96e54be`)

- **Snapshot 96.9 / 100 (weighted 96.91, 40 categories) unchanged.** Server authority, deterministic simulation/RoutePlanner, fixed manual graphics quality, full 3D models + procedural limb animation preserved; no NavigationAgent3D/RVO, 2D impostors, animation disabling or dynamic quality drops.
- **Playbook:** project brief sent to Google AI Mode and ChatGPT; canonical `SKILLS.md` (1,031 lines) saved verbatim at repo root. Work follows SKILLS.md Slice 1.
- **Applied (Rev 139):** fixed projection-cache `usable=false` permanent-skip bug (dense sweep 20/45 → 0/45 mismatches), lazy exact radius threshold, typed radius reuse, deterministic entity-id tie-break; new `SkirmishPickBroadphase` (centre + 4 corner terrain rays, edge-pan plane fallback) + `SkirmishWorld.collect_pick_candidates_in_rect`/`get_pick_state_version`; hover cache camera-only revalidation + 120 ms background throttle + camera-stop repick + full stats; bench moving/edge-pan/parity probes.
- **Evidence:** rendered Wayland Forward+ 1000v1000 (`/tmp/opencode/rev139_final2.log`): state_hash `1567378135` unchanged, 0 errors; `SkirmishCursor` manual avg 3.658→0.024 ms, cursor process probe 2.310→0.025 ms, `input_pick_entity` avg 1.381→0.029 ms (p95 5.517→0.108); moving-cursor p95 0.364 ms (20 broadphase repicks, 0 full, hit rate 0.0); stationary edge-pan p95 0.081 ms (1 repick, 5 camera revalidations, 14 suppressed, 0 full); parity 45 positions/18 non-null/0 mismatches. Targeted 10 suites 71 tests/0 failed; validator 227 `.tres` 0/0; hygiene 4/4; `CODEBASE_MAP` `96e54be-rev139` clean.
- **Remaining:** SKILLS.md slices 2–12 (health-bar churn, minimap spike, draw-call inventory, multimesh/animation, world/physics tick, route/flow fields, AI scheduler tail, 8-faction soak, GPU/present capture, full suite + ferry test, Windows smoke); 1000v1000 60 FPS open; 8p liveness not rerun after presentation-only wave.

## Score at Rev 140 — 40 categories (weighted 96.91 / snapshot 96.9)

| # | Category | Weight | Score | Weighted | Current state / gap |
|---:|---|---:|---:|---:|---|
| 1 | Core gathering/worker economy | 3 | 98 | 2.94 | 4 resources, finite nodes/regrowth, farm/field, sheep/livestock, 7 specs, carry/retire/telemetry. |
| 2 | Trade/passive income | 2 | 96 | 1.92 | PassiveIncomeRules auras, Market/Relic/Site conditions; farm auto-reseed/livestock pen polish open. |
| 3 | Construction | 3 | 99 | 2.97 | free placement, walls/gates, 1.1 m grid, OBB push-out, staged sites; manual gate control/unit repair open. |
| 4 | Production/population | 3 | 99 | 2.97 | queues, rally, houses, tier upgrades, lineage defs; network preview/footprint residual. |
| 5 | Repair/cancel/refund | 2 | 94 | 1.88 | construction/production/research/upgrade cancel + building repair; manual gate/unit repair open. |
| 6 | Transport/naval logistics | 2 | 97 | 1.94 | capacity upgrades, embark/land, bridge/ditch, AI crossing; multi-ship fleet UX residual. |
| 7 | Roster/balance | 3 | 92 | 2.76 | 69 units, 4 nations, counters, AI composition; fresh broad balance/unique-roster audit open. |
| 8 | Combat | 3 | 96 | 2.88 | server damage pipeline, armor/tags, morale, weather/status/hero modifiers, castle auto-fire; wiring audit open. |
| 9 | Army orders | 3 | 95 | 2.85 | attack-move, patrol, Shift queue, formations, multi-building HUD; network formation-preference residual. |
| 10 | Stance/morale/auto-combat | 2 | 95 | 1.90 | stances, morale states, auto-attack chase/leash; deeper formation/tactics modifiers open. |
| 11 | Hero action | 3 | 97 | 2.91 | 8 heroes, 7 skills, hero camera, mount gait, ballistic arrows, recall; mounted mesh swap/aim polish open. |
| 12 | Hero RPG/relics | 3 | 96 | 2.88 | XP/levels, 8 relics, recall persistence, HUD parity; AI progression policy/inspect density residual. |
| 13 | Siege/fortifications | 2 | 97 | 1.94 | siege walls/gates, wall→gate, tiers, towers, garrison alarm; manual gate/deeper UX residual. |
| 14 | Naval | 2 | 98 | 1.96 | ships, docks, fishing, transport, 10 archetypes, AI landings/crossing; full naval balance loop open. |
| 15 | AI economy/ages | 3 | 96 | 2.88 | build orders, reserves, fields, research, age pacing; all-archetype/long-run economy proof open. |
| 16 | AI tactics/UX | 3 | 97 | 2.91 | profiles, counter-composition, rally, site/forward base/walls, difficulty; 8p liveness soak open. |
| 17 | Match flow/victory | 3 | 92 | 2.76 | territory/conquest, collapse finish, results/rematch, resignation; countdown/network rematch parity open. |
| 18 | Map generation | 3 | 99 | 2.97 | 10+ archetypes, deterministic seeds, biomes, forests/resources, preview; heavy-preview performance residual. |
| 19 | Navigation/reachability | 2 | 98 | 1.96 | RoutePlanner, chunk caches, bounded budgets, blockers, ditch/building push-out; route tail telemetry open. |
| 20 | World environments | 2 | 99 | 1.98 | terrain/water/forests/mountains/backdrop/biomes/atmosphere; weather VFX wiring open. |
| 21 | Server authority | 3 | 97 | 2.91 | server-owned state/validation, strict command codec, rate limits, fuzz; auth/ops model documented limit. |
| 22 | Network protocol | 3 | 97 | 2.91 | fog/interest filtering, compact wire, delta/ack/resync; legacy snapshot/adaptive interest/soak residual. |
| 23 | Network parity/HUD | 3 | 99 | 2.97 | shared HUD, mirror interpolation, selection/orders/relics/progression; 2-client visual E2E residual. |
| 24 | Reconnect/AI takeover | 2 | 95 | 1.90 | grace tokens, pause/resume, takeover, overlay; live lobby rematch/WAN soak residual. |
| 25 | Lobby/browser | 3 | 96 | 2.88 | 8-slot lobby, teams/nations/rules, server browser, Quick Match; live rematch/accessibility E2E residual. |
| 26 | Dedicated server | 2 | 95 | 1.90 | headless multi-room, reconnect/takeover, readiness/export smoke; metrics/ops/8-seat WS soak open. |
| 27 | Security/privacy | 2 | 94 | 1.88 | fuzz suites, sanitizers, payload caps, scrub/rate limits; auth/TLS/moderation persistence open. |
| 28 | Multiplayer E2E/soak | 1 | 93 | 0.93 | in-process reconnect/duel/network flows, WS cross-play; 3+ human/8-seat/lag-loss soak open. |
| 29 | Art direction/models | 3 | 99 | 2.97 | 126+ models, low-poly identity, terrain/water/forests/buildings; mounted swap/final unified capture open. |
| 30 | VFX/animation | 2 | 98 | 1.96 | procedural limbs/poses, LOD, VFX slices, health bars, decals; health-bar churn/minimap visual cadence open. |
| 31 | HUD | 3 | 99 | 2.97 | shared local/network HUD, resources, minimap, selection/hero cards, queues, responsiveness; final 1280 contrast audit open. |
| 32 | Menus/overlays/inspect | 2 | 99 | 1.98 | unified theme, pause/settings/help/inspect/result/tutorial; screen-reader/virtual keyboard E2E open. |
| 33 | Onboarding/tutorial/help | 2 | 98 | 1.96 | 10-step guided tutorial, help codex, contextual hints; multiplayer onboarding residual. |
| 34 | Controls/camera/input | 3 | 99 | 2.97 | RTS camera, edge/drag/zoom, picking, contextual cursor, 42 rebindable actions, gamepad nav; physical touch polish. |
| 35 | Audio | 2 | 94 | 1.88 | procedural music, 43-cue catalog, positional pool, buses/sliders, parity tests; human listening/ambience variety open. |
| 36 | Accessibility/settings | 3 | 97 | 2.91 | persisted settings, rebinding, UI scale, colorblind shapes, reduced motion, gamepad; screen-reader audit open. |
| 37 | Performance | 3 | 99 | 2.97 | 2,000-unit MultiMesh batch, LOD, VFX/health cuts, cursor broadphase (Rev 139), 8p ~4.6 ms tick; 1000v1000 60 FPS open. |
| 38 | Architecture/quality | 2 | 97 | 1.94 | typed GDScript, server-authority boundaries, data-driven .tres, extracted helpers, hygiene 4/4; world/HUD facades grandfathered. |
| 39 | Testing/CI | 2 | 99 | 1.98 | broad unit/integration suites, targeted runner, validator 0/0, hygiene 4/4, release workflow; full suite green at HEAD open. |
| 40 | Release/docs | 2 | 99 | 1.98 | v1.5.8 hosted release/CI/Pages verified, Linux/server/Web/Android artifacts; Windows smoke/signing/cleanup follow-ups open. |

## Standing delivery rule

After every verified item update this scorecard, `HANDOFF.md`, `NEXT_TODO.md` and `LEAD_CHECKLIST.md` once at the end, regenerate `CODEBASE_MAP.md`, run validator + hygiene, stage explicit paths only, commit and push `origin master`, and report the full 40-row table.
