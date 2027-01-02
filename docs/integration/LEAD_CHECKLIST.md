# Lead Integration Checklist (rolling)

Open wiring tasks and current verification state. Completed history lives in `docs/HANDOFF.md`, `docs/PROJECT_SCORECARD.md` and git history.

## Rev 140 — Minimap runtime slicing + physics-free entity nodes (2027-01-02)

- [x] `request_refresh()` sliced minimap path + coalescing + runtime `refresh_minimap()` routing + duplicate startup refresh removal; physics-free `Node3D` unit/building bases; tests + full suite + rendered probe + bench probes.
- [ ] Remaining: ferry landing timing, Slice 2 churn, draw calls, multimesh/animation, world tick, route/flow, AI tail, 8p soak, GPU capture, Windows smoke, 60 FPS.

## Rev 139 — SKILLS.md playbook + Slice 1 hover cache correctness, broadphase & telemetry (2027-01-02)

- [x] Consulted Google AI Mode + ChatGPT with Rev 138 project brief; saved canonical `SKILLS.md` (1,031 lines) verbatim at repo root.
- [x] Fixed projection-cache permanent-skip bug (dense sweep 20/45 → 0/45 mismatches), lazy exact threshold + typed radius cache reuse, deterministic entity-id tie-break.
- [x] New `SkirmishPickBroadphase` (centre + 4 corner terrain rays, edge-pan plane fallback) + `SkirmishWorld.collect_pick_candidates_in_rect`/`get_pick_state_version`; hover cache camera revalidation/throttle/stop handling + stats; bench cursor moving/edge-pan/parity probes.
- [x] Validation: targeted 10 suites **71 tests / 0 failed**; validator 227 `.tres` 0/0; hygiene 4/4; rendered `/tmp/opencode/rev139_final2.log` state_hash `1567378135`, 0 errors, moving p95 0.364 ms, edge-pan p95 0.081 ms, parity 0/45 mismatches; `CODEBASE_MAP` clean; diff check clean.

## Open items

- [ ] Follow `/SKILLS.md` slices 2–12 (health-bar churn, minimap spike, draw calls, multimesh/animation, world/physics tick, route/flow fields, AI tail latency, 8-faction soak, GPU/present capture, full suite + ferry test, Windows smoke).
- [ ] Full suite green run at HEAD and pre-existing `test_ai_ferries_a_whole_squad_to_the_enemy_island` failure.
- [ ] 8-player liveness recheck after simulation/AI changes; native Windows runtime smoke; 1000v1000 60 FPS target.
