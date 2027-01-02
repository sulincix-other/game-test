# NEXT TODO — Wars of Zurna (Rev 139, SKILLS.md + hover broadphase/correctness)

> **Rev 139 (2027-01-02): SKILLS.md consult + Slice 1 hover cache correctness, broadphase & hit-rate telemetry (uncommitted on `96e54be`) — snapshot 96.9/100 weighted 96.91 unchanged.** Project brief sent to Google AI Mode and ChatGPT; canonical `SKILLS.md` (1,031 lines) saved verbatim at repo root. Applied SKILLS.md Slice 1: fixed projection-cache `usable=false` permanent-skip bug (dense sweep 20/45 mismatches → 0/45); new `SkirmishPickBroadphase` (centre + 4 corner terrain rays, 16 px margin, 1.5 m pad, edge-pan ray-plane fallback) + `SkirmishWorld.get_pick_state_version`/`collect_pick_candidates_in_rect` (unit spacing grid + all buildings + resource spatial index); hover cache camera-only revalidation + 120 ms background-repick throttle + camera-stop immediate repick + full stats (`polls/hits/hit_rate/repicks/broadphase/full/suppressed/camera_revalidations/candidates/timings/invalidation reasons`); deterministic score/camera-distance/entity-id tie-break; typed radius fast paths. Rendered 1000v1000 Wayland `/tmp/opencode/rev139_final2.log`: `SkirmishCursor` manual **3.658→0.024 ms**, cursor process probe **2.310→0.025 ms**, `input_pick_entity` avg **1.381→0.029 ms** (p95 5.517→0.108), moving-cursor p95 **0.364 ms** (20 broadphase repicks, 0 full, hit_rate 0.0, avg 55.8 candidates), edge-pan p95 **0.081 ms** (1 repick, 5 camera revalidations, 14 suppressed, 0 full), parity **45/18 non-null/0 mismatches**, state_hash `1567378135` unchanged, 0 errors. Validation: targeted 10 suites **71 tests / 0 failed** (`/tmp/opencode/rev139_tests.log`); validator 227 0/0; hygiene 4/4; `CODEBASE_MAP` `96e54be-rev139` clean; diff check clean. Remaining: SKILLS.md slices 2–12 (health-bar churn, minimap spike, draw calls, multimesh/animation, world tick, route/flow fields, AI tail, 8p soak, GPU capture, full suite/ferry, Windows smoke).

## Active queue (follow `/SKILLS.md`)

- [ ] **Slice 2 — Health-bar first-cycle/entry churn:** remove full-population rebuild; churn spike ≤2 ms p95, steady ≤1 ms p95; no stale bars/hidden-enemy leaks.
- [ ] **Slice 3 — Minimap spike:** dirty-cell/incremental marker updates, ≤2 ms per frame, no 1 s periodic hitch; keep fog privacy tests.
- [ ] **Slice 4 — Draw-call inventory:** ~786 → near-term ≤250 (stretch <150); per-category/pass report, no visual regression, no per-unit nodes.
- [ ] **Slice 5 — MultiMesh/animation profile:** split pose/cache/upload; batch update ≤1.5 ms p95, actual animation ≤1.5 ms p95; full 3D animation preserved.
- [ ] **Slice 6 — World/physics tick:** attribute overlapping scopes; world advance ≤5 ms avg / ≤8 ms p99, physics tick ≤5 ms avg / ≤8 ms p99.
- [ ] **Slice 7 — Route/flow fields:** shared destination-sector flow-field reuse + congestion telemetry; mass-order route p99 <1 ms.
- [ ] **Slice 8 — AI scheduler tail:** decision ≤1 ms avg / ≤4 ms max; elapsed cost + starvation telemetry/caps.
- [ ] **Slice 9 — 8-faction liveness soak:** 30-min soak FFA/team/naval/blocked-route invariants; natural 10–12 min collapse preserved.
- [ ] **Slice 10 — GPU/present capture:** RGP/PresentMon/Wayland decomposition before attributing frame cost to CPU.
- [ ] **Slice 11 — Full suite + ferry:** complete suite at HEAD; fix/classify pre-existing `test_ai_ferries_a_whole_squad_to_the_enemy_island` failure.
- [ ] **Slice 12 — Windows runtime smoke + release evidence bundle.**

## Known open gaps

- Full suite not rerun at HEAD; pre-existing naval ferry landing-spread failure.
- 1000v1000 60 FPS open (rendered frame ~33–52 ms depending host noise; world advance ~9–19 ms; draw calls ~786).
- Rendered 8p GPU/Vulkan smoke; native Windows runtime smoke.
- Broadphase fallback on hills/horizon verified conservatively on 45-point bench sweep; moving-cursor hit rate 0.0 by design (screen key changes).
