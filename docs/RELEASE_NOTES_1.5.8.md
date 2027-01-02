# Wars of Zurna 1.5.8 — Release Notes

**Release date:** 2027-01-02 · **Version:** `1.5.8` (SemVer patch, build label `release`, menu stamp `RELEASE  ·  v1.5.8`) · **Engine:** Godot 4.8 stable (`4.8.stable.official.6b1d9928d`).

Wars of Zurna is a competitive hybrid **RTS + hero action** game built with typed GDScript and low-poly medieval-fantasy procedural 3D art/audio. 1.5.8 is a **gameplay, AI, pacing and performance patch** on top of 1.5.7 packaging the Rev 121–131 waves (`1482a59` source commit): same Skirmish-only modes, nations, units, buildings, maps, saves/settings and 38-action network allowlist; no breaking data-format or protocol change. Server authority, deterministic `RoutePlanner`, 5 AI profiles/`AiRuntimeConfig`, fixed manual graphics quality, full 3D models/limb animations, human fog/HUD behavior and the Web/Android cross-play setup remain intact; dynamic graphics quality reduction remains removed; no `NavigationAgent3D/RVO`.

## What is new in 1.5.8

### AI tactics, expansion and naval landings

- **Doctrine and forward bases:** new `AiDoctrineRules` gives each profile a deterministic opening and budget caps (rush, boom, naval, magic, turtle). New `AiForwardBasePlanner` sends a two-worker party to a resource cluster, builds a forward Resource Camp → Watchtower → Castle-age second Town Center, locks forward workers, reinforces losses, cancels/refunds stalled sites and freezes new works for 5+ matches at 9:00. New `AiWallPlanner` builds threat-facing open-flank wall wings with a central corridor gap, wooden/stone layers and 8p segment caps.
- **Naval task forces, bridges and rally:** `AiNavalCrossing`/`AiNavalShoreBase` use pre-Feudal 2 wood/2 food splits, deficit-driven worker allocation, construction freeze until a task force launches, organic coastline shore pairs, inward dock bias and spread landing spots. Island8 420 s probe landed **8/8 AIs**; sea8 600 s regression landed **7/8**. New `AiBridgePlanner` plans deterministic wooden bridge chains (≤8 segments), and `AiArmyRally` sets land-producer rally points and gathers idle fighters into spread loose-formation slots. `MapBiomeProfile.MIN_NAVAL_WATER_AREA=450 m²` prevents pointless docks/ships/crossings on small-water maps.
- **Combat decisions:** muster gate with base-defense bypass and 24 s max hold, cluster-cohesive advances, two-layer assault slots, 30 s threat-vector memory and counter-weighted production, local power-ratio retreat near friendly towers/TCs, hero emergency Mend/retreat thresholds, difficulty axes, `AiConcessionRules` (sustained 45 s hopeless state only; per-seat resign preserves FFA/teammates), and `AiAntiStallRules` (late force step-down, FFA TC scoring, idle-fighter forced attack, priority-TTL order lanes, site-crisis suppression).
- **Scheduler and route hot path:** deterministic weighted stage-cost budget `4/tick` (heavy stages cost 3, medium 2, light 1; at most one heavy stage), live `plan_tick_live` path, 16 m chunk-indexed move/generic/reachable caches with removal-only preservation, deterministic route budgets (AI moves 224, workers/attack/replan 256, land safety cap 768), partial-route caching/reuse, bounded coarse routing, single-key A* heap, blocked-only wall scans and non-siege stone-wall bypass, live placement deferral for wall lines/bridges/forward camps to `STAGE_PLACE`, and resource-index broadphase for upgrade footprints/forward anchors.

### Match pacing, balance and closure

- **Formations and ages:** Line/Column/Wedge/Loose now carry stat identity (movement/armor/damage/melee/siege multipliers via `FormationEffectsRules`); Iron requires Feudal and Mana requires Castle for gathering/retarget/AI selection via `ResourceAgeRules`; depleted-node auto-retarget radius is 12 m.
- **Territory and comeback:** all three sites score **1.50/s**; leader owned sites score ×0.75 at ≥450, trailing teams capture leader sites ×1.25, and hostile ≥350 score or 2+ sites triggers a temporary 45 s site-crisis push with construction/economy freeze; Castle research is 17 s and age-up priority is 1.25 after Feudal.
- **Natural finish and late closure:** removed the 13:00 timed no-TC AI surrender. Siege-role units deal **+25%** vs ordinary buildings/Town Centers; Town Center max HP is 1300; new `CollapseRules` exposes remaining buildings (+50% damage / 50% armor loss), reveals them on enemy minimaps when the last Town Center falls and completes a causal 10 s realm collapse. Territory-disabled matches reveal all remaining buildings at 13:00 and take ×8 closure damage (`PureCombatRevealRules`). 5+ territory matches escalate late push at 8:30 (510 s), freeze forward/wall expansion at 9:00 (540 s), start FFA TC scoring/reservation at 9:00 and scale building damage ×2/×4/×8 at 9:00/10:00/11:00 (`LargeMatchClosureRules`); 2–4p matches are unaffected.
- **Balance evidence:** 8p headless seed 4242 ends naturally at **717.4 s**; seed probes 4242/7/42 end **717.6 / 731.0 / 740.7 s** (all natural Town Center collapse). 4p territory seeds 1/7/42 end **675.9 / 686.9 / 682.0 s** and pure-combat seeds end **663.4 / 659.2 / 671.0 s**; all six end by collapse.

### Hero, HUD, weather and presentation

- **Hero recall and relic ping:** `HeroRecallRules` scales recall cost/time by hero level (gold `60+L*35`, seconds `12+L*2`) with server-authoritative delayed cast, cancel/refund and duplicate rejection; dropped relics ping all minimaps after 15 s via world signal, EventBus, network event and minimap ping.
- **HUD parity and weather:** Field `[N/4 slots, x]`, Market/Relic/Site passive rows, own hero cooldown badges, and a 3 s weather/map-event top banner with audio cue.
- **Presentation and loading:** desktop default renderer switched to **Forward+** with `gl_compatibility` overrides for mobile/Web (Rev 123); periodic animation reconciliation is sliced into 128-candidate frames (`AnimationReconcileJob`, Rev 123); nested animated MultiMesh pivot domains compose locally with remote-ancestor transform (`UnitMultiMeshBatch`, Rev 122); minimap blip collection is sliced at 192 entities/frame (`MinimapBlipJob`, Rev 122); animal animation sync, building visual hydration (1 building/frame), incremental contact-shadow updates and content template prewarm are live.

## Verification

- **Rev 131 final 8p headless bench (`/tmp/opencode/t41_final.log`):** match over at tick 21522 = **717.4 s**; world tick avg **4.488 ms**, p95 **7.701**, p99 **9.410**, max **16.860**; AI decision avg **0.654 ms**, p95 **3.349**, p99 **3.968**, max **8.466**; burst avg **1.108 ms**, p95 **3.930**, p99 **5.016**, max **10.284**, ticks over 8 ms **4**; deterministic fingerprint `state_hash=1925662339`. Tick avg/p95/p99 targets met; tick max (best observed 15.140 ms) and decision max (best observed 8.034 ms) sit slightly above strict 16/8 ms targets under shared-host timing variance.
- **8p multi-seed probes (`/tmp/opencode/t41_probe8_*.log`):** seeds 4242/7/42 = **717.6 / 731.0 / 740.7 s** (winners 3/6/6), all natural Town Center collapse within the 9–13 min target band.
- **4p QA (`/tmp/opencode/t42_qa_*.log`):** territory seeds 1/7/42 = **675.9 / 686.9 / 682.0 s**; pure-combat = **663.4 / 659.2 / 671.0 s**; all `ended=true reason=collapse`.
- **Targeted suite gate:** **17 suites / 100 tests / 100 passed / 0 failed** (`/tmp/opencode/t41_targeted_tests.log`). Last full-suite run was Rev 128 (`tests/run_tests.gd`: **107 suites / 793 tests / 792 passed / 1 failed**; `test_ambient_fx_worker_cache_event_driven` duck-type fix, filtered rerun **1/1 PASS**); the full suite was not rerun after Rev 129–131 per the targeted-test rule. The final targeted batch includes `test_route_cache_preserve.gd` 5 tests, anti-stall/priority-TTL and weighted-budget coverage, doctrine/expansion tests, and new Tur 2–6 rule tests.
- **Content validator:** **227 `.tres`, 9 registry maps/182 entries, 0 errors / 0 warnings**. **Code hygiene:** **4/4 PASS**. `docs/CODEBASE_MAP.md` regenerated (`1482a59-rev132`; `--check` clean); `git diff --check` clean.
- **Not run / blocked:** rendered 8p GPU/Vulkan visual and frame verification requires a display/`DISPLAY`/`WAYLAND_DISPLAY`/Xvfb, none of which exist in this environment; optional 1000v1000 stress was not rerun; Windows/Android/Web runtime limits remain as documented in `docs/KNOWN_LIMITATIONS.md`.

## Builds and assets

The GitHub Release for `v1.5.8` publishes fresh builds from the version-bump push via `.github/workflows/release.yml`:

- **Linux x86_64 client:** `WarsOfZurna.x86_64` (embedded PCK)
- **Linux x86_64 dedicated server:** `WarsOfZurnaServer.x86_64` (WebSocket TCP 7000 default, optional ENet)
- **Windows x86_64 client:** `WarsOfZurna.exe` (unsigned portable; advisory Windows runtime smoke)
- **WebGL/Web bundle:** `WarsOfZurna-web.zip` (single-threaded WebGL 2; GitHub Pages `https://sulincix-other.github.io/game-test/`)
- **Android APK:** `WarsOfZurna-debug.apk` (or owner-signed when keystore secrets are configured), arm64-v8a + x86_64, version 1.5.8 / code 16
- **Integrity manifests:** `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` (records `version: 1.5.8`)

## Known limitations

Authoritative list: [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md). Highlights: rendered GPU/Vulkan and interactive Windows/Android visual verification still need real display/hardware; 1000v1000 60 FPS target remains open and was not rerun in Rev 124–131; host timing variance leaves tick max/decision max slightly above strict targets; unsigned portable desktop binaries and debug Android APK; LAN/self-hosted trust model; AI late-game results are headless multi-seed evidence, not exhaustive all-map sweeps.
