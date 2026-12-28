# Known Limitations — Bannerfall

Baseline: **v0.1.0 prototype**, commit `26a8a8f` / HEAD `f7dad3a` (2026-12-28), Godot `4.8.stable.official.6b1d9928d`. This is the centralized honest list of what is **not** done or only partially works. It matches the 28-category rubric in `docs/PROJECT_SCORECARD.md` (79.6/100 baseline) and the prioritized queue in `docs/NEXT_TODO.md`; when a limitation is fixed, update this file and the lead-owned scorecard/NEXT_TODO.

> Release-agent note: Wave A workstreams (HERO-RPG, PERF-BASELINE, TEST-CI, MAP-ISLAND-EXPAND, DOCS-TRUTH) were in progress at/after this baseline. Anything they land in working-tree/branches after `f7dad3a` is **not** claimed here unless verified in a committed baseline; check `git log` and the relevant `docs/integration/*.md` before release.

## 1. Gameplay / content

- **Hero RPG progression & relics (scorecard #7, weakest):**
  - No hero **XP, levels, level-up stat/ability unlocks**, XP HUD or progression tests in live play. `HeroProgression`, `HeroAbilityTree`, `HeroRpgService` exist and are tested in isolation only; `HeroRpgService` is not wired into `SkirmishWorld`/HUD/network snapshots.
  - The **8 relic definitions** (`data/relics/*.tres`: Aegis Shard, Ancient Crown, Blood Chalice, Iron Seal, Mana Crystal, Storm Feather, Sunstone, Wolf Totem) are **data/domain only**: no pickup/acquisition source, carry/equip limits, live effects, death drop, HUD/inspect live state or network replication.
- **Command layer / controls (#24):**
  - **Attack-move (`R`)** and **Shift order queue** are mapped (`attack_move`, `queue_order`) and have pure rules (`OrderRules`, `OrderQueue`) but are **not wired** into world/input/HUD; there is no visible/cancellable queue strip. Help copy describes them aspirationally.
  - **Patrol** and **formations** (line/column/wedge/loose) are not implemented as live orders (pure rules only). Follow/retreat/hold are partial.
- **Economy/construction/production QoL (#1/#3):**
  - No **cancel construction/production with atomic refund-once**; no **repair**; no builder assignment/progress UI polish; no manual gate hold/open controls.
  - No depleted-node auto-retarget / idle-worker notification; worker task-cancel UX incomplete; trade route/price clarity, farm auto-reseed and fish yield/regrowth feedback missing; livestock pen/follow QoL limited.
  - Hero recall, training and research cancel/queue UX gaps.
- **AI (#8):**
  - 5 AI profile definitions exist (`aggressive_rusher`, `economic_boomer`, `turtle_defender`, `naval_dominator`, `magic_arcane`), but **no profile/difficulty selector** in Game Setup/lobby is persisted to `MatchSetupState`; planner defaults to `ai_profile.aggressive_rusher`.
  - Simplified counter-composition production, defense/retreat/repair/cancel, field/farm use, capture-site contest, sea/island crossing policy; no AI reveal summary; network/AI use of unique units incomplete.
- **Combat/tactics (#4/#5):**
  - Active formations/tactics modifiers, standalone active `AbilityService` coverage, ship boarding UI, morale AI awareness and combat event coverage audit incomplete.
  - Mounted model mesh is not swapped on mount (gait/horse presenter exists); aimed ground-target skills in crosshair mode limited; hero combat SFX depth.
- **Balance (#4):**
  - Last complete balance loop predates the COMBAT mega-slice, mirrored mountains and unlimited-match change; `docs/BALANCE_REPORT.md`/`BALANCE_LOOP.md` figures are historical. Known open issues: Castle timing and match-end target (4/5 in last run), unit niche/upgrade parity audit pending. Treat balance as prototype tuning, not competitive.
- **Maps/environments (#16):**
  - At baseline: 5 archetypes × five size presets with deterministic seed; sea/island AI crossing playability not proven end-to-end; heavy map-generation/preview suites slow; A* pathfinding cost at 100–200 units unprofiled. A Wave A map expansion (larger default maps/islands/more open space) was in progress under MAP-ISLAND-EXPAND — exact dimensions/features belong to `MapSizePreset`/`docs/integration/map_island_expansion.md`, not this baseline.

## 2. Match flow, UI, onboarding, accessibility, audio

- **Results/match flow (#9/#18):** Some result-panel rows show `—` when data is unavailable (full live stat coverage for trained/lost/buildings/heroes/sites and network end-screen parity incomplete); no optional start countdown; no post-match score timeline/score graph; no live-peer lobby rematch return path.
- **Lobby/session UX (#12):** No quick-match/room filter, host transfer/kick UX, polished empty/error states; map-type/rules discoverability audit pending; 1280×720 full lobby layout audit pending. Lobby map prewarm can hitch ~3 s.
- **Menus (#19):** Hotkey labels on buttons/tooltips audit, Esc/Back consistency across every screen and measured click-count UX audit pending.
- **Onboarding/help (#20):** No guided interactive tutorial/first-match objective flow, no progressive state-driven tips, no multiplayer-specific onboarding, help section coverage test pending (static Help Codex + first-match hint cards exist).
- **Audio (#21):** No measured listening/loop-seam/clipping verification; positional audio for combat/buildings missing; some event→cue holes; network-match audio parity unverified.
- **Feedback/alerts (#22):** No under-attack alert cue/minimap ping; no rate-limited alert aggregation; notification matrix test and network completion audio parity missing.
- **Accessibility (#23):** 21 persisted settings keys + rebinding/conflict/swap/reset, UI scale, text size, colorblind mode, reduced motion, HUD/toast/tooltip timing exist, but colorblind palette/team shapes are not applied to world entities/selection/validity overlays; text-size coverage for major panels unproven; controller/gamepad navigation absent; contrast/audit screenshots and accessible tooltip proof pending.
- **Architecture (#26):** `skirmish_world.gd` (~8.5k lines) and `skirmish_hud.gd` (~5.1k lines) are large grandfathered facades; mixed legacy/unused code paths; `docs/CODEBASE_MAP.md` and some integration docs lag the live tree.

## 3. Multiplayer, networking & operations

- **Security model:** LAN-appropriate only — **no accounts/authentication, encryption, matchmaking or NAT traversal**; anyone reaching the UDP port can connect; display/room names sanitized but unverified; reconnect tokens are unencrypted in-memory bearer secrets (lost on restart). Do not expose the server to untrusted internet without firewall/VPN. No threat-model doc/negative fuzz corpus/rate-limit matrix yet (#14).
- **Protocol/snapshot parity (#10/#11):**
  - Snapshots omit **hero skill cooldown/mana**, mid-join research history, and full production queue/rally/field state; hero HUD resources in network mode are approximate/missing.
  - No local client prediction or fog shader; clients render interpolated server snapshots only.
  - Command allowlist does not cover cancel/repair/manual deliver; no adaptive interest radius; no protocol fuzz/soak tests.
  - **8-seat human E2E/soak not run**; automated E2E covers 2-client match and 3-client sync/reconnect; no latency/jitter/packet-loss simulation tooling.
  - Legacy 1v1 duel rooms kept for compatibility/tests have no command request IDs (last-writer-wins, no economy commands); duel HUD remains a separate legacy `MatchHud`.
- **Dedicated server ops (#13):** No admin/kick/ban, metrics/observability, graceful-shutdown drain tests, log rotation/privacy audit, hosting dashboard or matchmaking. `docs/DEDICATED_SERVER.md` is focused on launch/protocol; rooms/tokens/chat are in-memory only.
- **Chat:** Room-scoped only (no server-wide/cross-room channel), in-memory, no moderation/profanity filter or report log; offline local skirmish has no chat panel (by design; no remote peers); AI never reads/answers chat.

## 4. Performance & scalability

- Last published baseline (`docs/PERFORMANCE_BASELINE.md`, 2026-12-27, before COMBAT/map/net/unlimited changes): 2-player scenarios pass; **4p and 8p server tick budgets fail** (4p ~55 ms avg, 8p ~153 ms avg vs 33.3 ms budget at 30 Hz); map generation/prewarm hitch ~3 s; A* cost at 100–200 units unprofiled; no CI perf regression gate. PERF-BASELINE Wave A re-measurement was in progress — do not claim budgets met until fresh numbers are published (#25).

## 5. Testing & CI

- **No automated CI workflow** at baseline `f7dad3a` (`.github/` absent); import/validator/tests/smoke/artifacts are manual. TEST-CI workstream owns adding it (#27). Recommended pipeline in `docs/RELEASE.md` §11.
- Known stale/failing fixtures at baseline per scorecard #27 (`test_auto_attack_world`, `test_skirmish_world`, `test_fog_exploration_world`, `test_skirmish_hud_resource_panel`, `test_skirmish_match`); TEST-CI cleanup in progress. A full green suite has **not** been demonstrated at this baseline and was not re-run for the docs pass.
- Runner lacks a **single-test method filter** (`run_suites.gd` is suite-level); heavy suites can exceed ~280 s; test-isolation leak historically between `test_integrated_command_menu` and `test_nation_select`.
- Automated tests are logic/layout/headless; no pixel-diff visual assertions or audio waveform/clipping checks; screenshots/audio are manual/advisory.
- No automated 8-seat/human soak, protocol fuzz corpus, or perf regression gate.

## 6. Release, packaging & platforms

- **Windows x86_64:** `build/Bannerfall.exe` exports with the official 4.8 template (PE32+ GUI, embedded PCK) but **runtime smoke has NOT been run** (no Wine/Windows host on the Linux build machine). No Windows input/render/audio/network verification; `application/modify_resources=false` so icon/version resources are not embedded (rcedit not configured).
- **macOS / consoles:** no presets, no builds, no signing/notarization/certification; out of scope for v0.1.0 prototype.
- **Packaging:** no installer, code signing, notarization, auto-updater, crash reporter or storefront package; decision recorded as deferred/out-of-scope in `docs/RELEASE.md` §9.
- **Export templates:** require exact Godot 4.8-stable templates in `~/.local/share/godot/export_templates/4.8.stable/`; missing/mismatched templates exit 3 with fallback PCK smoke only (exit 3 is not a full packaged pass).
- **Build stamp:** exported binaries report commit `dev` unless `BANNERFALL_BUILD_COMMIT` is set at runtime; no `.git` ships in builds.
- **Smoke scope:** Linux client + dedicated server headless smoke passes (`RELEASE SMOKE PASSED`, 2026-12-28 `SMOKE_REBUILD=0`), but smoke only boots menu/skirmish and checks server bind/ready-file — it does not exercise gameplay, room joins, Windows runtime, installer or signing. `SMOKE_REBUILD=0` can reuse stale artifacts.
- **Known harmless warning:** headless menu/skirmish boots log `WARNING: 2 ObjectDB instances were leaked at exit` (1 warning line each); pre-existing, not treated as smoke failure.
- **CI artifacts:** none published automatically at baseline; manual `build/` outputs are git-ignored; no checksums/release archive process yet.
- **Other docs:** some older integration/contract docs (e.g., `docs/DEDICATED_SERVER.md`, `docs/RTS_GAP_*`, historical `docs/integration/territory_victory.md` sections) predate unlimited matches/skirmish rooms/HUD unification; the core docs (README, GAME_DESIGN, TECHNICAL_DESIGN, NETWORKING, TESTING, RELEASE) and this file are the truth reset at baseline `f7dad3a`. `docs/integration/release_export.md` records historical pre-fix findings (server `free()` errors since fixed; old skirmish warning count).
