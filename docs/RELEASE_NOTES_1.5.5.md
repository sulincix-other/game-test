# Wars of Zurna 1.5.5 — Release Notes

**Release date:** 2026-12-30 · **Version:** `1.5.5` (SemVer patch, build label `release`, menu stamp `RELEASE  ·  v1.5.5`) · **Engine:** Godot 4.8 stable (`4.8.stable.official.6b1d9928d`).

Wars of Zurna is a competitive hybrid **RTS + hero action** game built with typed GDScript and low-poly medieval-fantasy procedural 3D art/audio. 1.5.5 is a **performance patch** on top of 1.5.4 packaging the Rev 109 (`d84e34a`) and Rev 110 (`1fb318d`) waves: same Skirmish-only modes, content, rules, saves/settings and network protocol; no breaking changes. Server authority, deterministic `RoutePlanner`, 5 AI profiles, 5 Hz fog, camera-distance 28/44/56 m animation LOD (2/3/4 frame cadence) and full 3D models/limb animations remain intact; dynamic graphics quality reduction remains removed.

## What is new in 1.5.5

### Rev 109 — 8p AI/fog time-slicing + 2,000-unit world/presentation cuts

- **AI budget/queue/routes:** `AiRuntimeConfig` route-plan cost 3, max 2 stages/tick; routes drained/issued inside stages, retargets and conversions are charged to the shared deterministic tick budget; `AiOrderGate.begin_tick(can_drain)` drains by deterministic priority; `SkirmishMoveRouteCache` shares line-clear-validated A* routes per start cell + destination.
- **Fog/time-slicing:** 5 Hz viewer schedule with shared 384 source-circle tick budget and per-viewer scheduling; fog presentation deferred to next frame; culler/minimap no longer force-updated on visibility; minimap wakes coalesce on unit-scaled cadence; markers/health bars/picking reject off-frustum entities before unproject; hover-pick empty-ground cache; staggered culling refresh; animation/ambient spawns avoid full selectable rescans; auto-attack/spacing grids clear only touched cells; massive idle acquisition 3-tick (later 6-tick in Rev 110); static resource bounds validated per revision.
- **Bench:** frame p99 and 8p subsystem/world probes added.
- **Paired X11 evidence:** 8p frame **19.89→17.30 ms / 59.44→71.91 FPS** (p50 16.33→12.95, p95 37.28→37.37, p99 58.40→58.42; AI/frame 2.68→1.77, world 10.29→8.76); 1000v1000 **90.00→83.30 ms / 12.106→12.627 FPS** (p95 136.11→119.52, p99 157.31→124.84, max 158.19→125.91, `world_advance` 25.52→21.34, visibility 7.89→2.89). State hashes changed intentionally (`1027909240→654926454`; 8p state 67/25/1762→66/23/1765); same-seed determinism tests pass.

### Rev 110 — 2,000-unit frame wave

- **World:** typed `get_selectables`; terrain-height cached sampling and navigation default-land clear-grid fast paths; direct per-unit formation multipliers + cached scaled attack range/target ref; packed `PackedInt64Array` hostility masks; mass-battle pushout candidate queries from the spacing grid per blocker rect (`world_resolve_units_inside_buildings` **1.33→0.02 ms**; small-world live scan retained for stale-grid safety); territory spacing-grid capture counts (**1.42→0.11 ms**); auto-attack values-copy validation/source id + massive 6-tick idle acquisition (**1.68→0.46 ms**); spacing light query grid/`SkirmishSpacingBounds`/large-index list; deterministic 4-chunk `WorkerThreadPool` fog rasterizer `VisibilityRasterChunk` with bit-identical OR merge (**2.9→0.85 ms**).
- **Presentation:** flattened `SkirmishAnimRecord` LOD fields + cached-camera `SkirmishAnimationLod.refresh_record`; hidden records in divisor-8 low-cadence bucket; typed `SkirmishAnimUnitUpdater`; far steady-idle MultiMesh 8-phase root-only cadence; VFX 8-phase scan, bounded effect pools, same-kind root reuse, 2 s mass reconcile; health bars direct typed Skirmish candidate lists, 0.5 s mass observe interval and exact top-K `HealthBarCandidates.rank_observations`; `VisibilityCullingMassPass` 16 deterministic auto-process slices (node spike max **15.0→0.84 ms**, avg 0.54); extracted `SkirmishUnitGearBuilder`; hover/minimap/marker event-driven folds.
- **Paired X11 evidence:** 8p **19.68→17.61 ms / 65.79→71.29 FPS** (p95 44.13→38.33, p99 65.36→54.34, max 135.20→64.31; advance 9.31→9.09, non-AI 7.38→7.20). 1000v1000 pair 1 **85.92→47.26 ms** (12.10→21.91 FPS), pair 2 **79.70→40.79 ms** (13.02→25.09 FPS), pair avg **82.81→44.02 ms / 12.56→23.50 FPS** (~47% lower frame), `world_advance` 21.11→13.57 avg; state_hash `654926454→956699790` identical across both after runs. Final profile: frame **42.42 ms / 24.40 FPS**, world_advance **12.83 ms**, nodes **16.77 ms** (animation 7.06, MultiMesh 3.28, VFX 2.23, health 1.13, HUD 1.06, culling 0.54 max 0.84); probes tick_units 9.27, spacing 4.61 (p95 8.78), attack tasks 3.14, auto-attack 0.46, visibility 0.85, territory 0.11, pushout 0.02, animation_advance 7.60, multimesh 2.10, health 2.24, VFX 2.50.

## Verification

- Full suite: **88 suites / 717 tests / 717 passed / 0 failed**; final targeted rerun of the 11 affected suites: **65 tests / 0 failed**.
- Content validator: **227 `.tres`, 9 registry maps / 182 entries, 0 errors / 0 warnings**. Code hygiene: **4/4 PASS**. `git diff --check` clean; editor class-cache import exit 0.
- 60 FPS is **not yet reached**: 1000v1000 average ~42–44 ms; remaining main costs animation ~7 ms, MultiMesh ~3.3 ms, VFX ~2.2 ms, world ~13 ms (spacing apply p95 ~8.8, attack tasks ~3.1), health observe phase p95 ~7 ms, render/swap ~6 ms; 8p `stage.place` ~15 ms.
- Screenshots `/tmp/opencode/rev110_paired_*` and `/tmp/opencode/rev110_final_profile.png` saved (not manually inspected; visuals unchanged).

## Builds and assets

The GitHub Release for `v1.5.5` publishes fresh builds from the version-bump push via `.github/workflows/release.yml`:

- **Linux x86_64 client:** `WarsOfZurna.x86_64` (embedded PCK)
- **Linux x86_64 dedicated server:** `WarsOfZurnaServer.x86_64` (WebSocket TCP 7000 default, optional ENet)
- **Windows x86_64 client:** `WarsOfZurna.exe` (unsigned portable; advisory Windows runtime smoke)
- **WebGL/Web bundle:** `WarsOfZurna-web.zip` (single-threaded WebGL 2; GitHub Pages `https://sulincix-other.github.io/game-test/`)
- **Android APK:** `WarsOfZurna-debug.apk` (or owner-signed when keystore secrets are configured), arm64-v8a + x86_64, version 1.5.5 / code 13
- **Integrity manifests:** `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` (records `version: 1.5.5`)

Hosted release verified: `.github/workflows/release.yml` run 52803643216 published **v1.5.5** (target `37fd585`, published 2026-12-30T17:36:55Z, 8 assets); export, checksum/manifest, Linux client + dedicated server packaged smoke and advisory Windows smoke all succeeded. CI run 52803643055 and Pages run 52803643433 succeeded; pages build/deployment run 52803892248 succeeded. Details in `docs/integration/github_release_pages.md` and `docs/RELEASE_CHECKLIST.md`.

## Known limitations

Authoritative list: [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md). Highlights: 60 FPS target still open (~23–25 FPS at 1000v1000 on the shared host); spacing pair apply and health observe phase spikes; render/swap residual; unsigned portable desktop binaries + debug Android APK; LAN/self-hosted trust model; no resource exchange for zero-gold island AIs.
