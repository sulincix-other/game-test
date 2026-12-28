# Changelog — Bannerfall

All notable changes to the Bannerfall prototype. Format loosely follows Keep a Changelog; versions follow the SemVer-style pre-release policy in `docs/RELEASE.md` §2 (`MAJOR.MINOR.PATCH`, label `prototype`). No git tags exist yet at baseline `f7dad3a` (157 commits, 2026-12-27 → 2026-12-28). Entries summarize the lead's wave commits; exact per-file details are in `git log` and `docs/integration/*.md`.

## [Unreleased / Wave A in progress — after `f7dad3a`]

- Wave A workstreams launched 2026-12-28: HERO-RPG (live XP/levels/relics), PERF-BASELINE (re-profile after COMBAT/map/net changes), DOCS-TRUTH (this docs truth reset + release artifacts), TEST-CI (fixture cleanup + automated CI workflow), MAP-ISLAND-EXPAND (larger default maps/islands/more open space), AUDIO-QUALITY. Nothing from uncommitted workstreams is claimed as landed here; see `git log` / `docs/integration/*.md`.
- Docs truth reset (this change): README/GAME_DESIGN/TECHNICAL_DESIGN/NETWORKING/TESTING/RELEASE/CONTRIBUTING truth-reset to baseline; added `RELEASE_CHECKLIST.md`, `KNOWN_LIMITATIONS.md`, `CHANGELOG.md`, `integration/release_docs_truth.md`; clean-checkout import/boot verified on fresh clone of `f7dad3a`; `SMOKE_REBUILD=0 tools/release_smoke.sh` re-verified PASS.

## [0.1.0-prototype] — 2026-12-28 (baseline `f7dad3a`; runtime/content = `26a8a8f`)

### Added

- **Foundation & RTS core (`88122e6` and early wave):** Godot 4.8 typed GDScript project, procedural Test Valley map/terrain/models/audio, 4 nations, ages/techs, 68-unit roster, 40 buildings incl. 4 gates, economy (wood/stone/gold/food + iron/mana), construction/production/research, combat/counters/stances, hero entities, HUD/minimap/selection/camera, dedicated server, docs/contracts/ADRs. Later waves added Game Setup page + Map Select (`35fcee2`, `b328c58`), rally/delivery, staged construction visuals/aura rings (`68d5a82`), open-field map archetypes (`61de5d9`), Town Center start + bounds/void (`905c06c`), hero ranged attacks/ballistics (`3794017`, `ce14d8e`), context cursor with 9 self-authored SVGs (`3c5c748`), House/population (`a338adb`), idle-worker/control groups/select-all-army (`019002d`), building ambient animation, procedural music/ambience/SFX (`2f7e770`), validator/perf/screenshot tooling (`cb22489`), fog presentation (`bb63a93`), weather/events/trade/livestock/fishing/fields, worker specializations, nations, naval/conversion.
- **Territory, match flow, onboarding, accessibility:** capture sites/score/sudden-death core (`1cccc74`), later unlimited-match conversion; Help Codex + first-match hints (`770e104`); 21 settings keys + key rebinding/conflict/swap/reset + UI scale/text size/colorblind/reduced motion/toasts/tooltips (`c1d9716`, `023e03d`); territory HUD, minimap objective markers, rich result overlay/surrender/rematch (`f426618`); hero GTA camera + skills 1–4/Warhorse/Mend/Retinue/nation skills + recall (`6b8e692`, `22f1010`, `cb392da`, `e23debd`); starting age (`37c9bb8`); wild animals/livestock/fishing/trader/farm-mill (`fb61240`).
- **COMBAT-TACTICS mega-slice (`fb61240`):** server-authoritative damage matrix/counters/morale, siege-only stone walls + breach, rotated walls + 4 gates with timed state machine, multi-option upgrades, 1.1 m build grid + OBB footprint collision + unit push-out, natural obstacles + A* route planner/reachability, paid TC hero recall + hero skill world hooks, sheep slaughter/carry + wild animals + fishing, trader Market/Bazaar conversion, nation wood/food Worker cost mixes, farm 0.35/mill 0.6, AoE2-inspired balance across 68 units/40 buildings/20 techs/4 ages, 4 gate models/gallery 125, resign + gathered-resource result stats, data-driven tests/fixtures.
- **Maps & environments:** mirrored snow-capped mountains/hills placement across archetypes/presets with cleared resource/tree/route rules and authored Test Valley sample (`f3e464d`, plus `5173284`, `c6eda0c`, `f660d11`, `d8fb06e`, `d92d1f4`, grass removal etc.).
- **Skirmish multiplayer:** dedicated skirmish rooms 2–8 seats, roster/settings/chat/sanitizer, simulation/client/wire (`c16d453`); fog/interest-filtered compact wire codec/delta/ack/keyframe/resync ≤1064 B frames, 28-action allowlist/executor, extended room settings, dedicated `free()->queue_free()` fix (`cebb863`); 1–8 seat reconnect/resume (`ace0164`); context restore/economy/population/age/research/production getters, multi-human forfeit broadcast, `map_type_id` (`c29f114`); networked skirmish match scene 2–8 seats (`64b2863`); **NET-HUD-UNIFY** — network match uses the identical single-player `SkirmishHud` + shared Pause/Settings/Inspect/Help/Result/chat, parity tests + 2-client E2E (`e01d9ed`); **main-menu Multiplayer button** (`eb2c331`); **TIMER-REMOVAL unlimited matches** — no time-limit victory/warnings/countdown, 0.0 sentinel, legacy positive limits coerced to unlimited, HUD elapsed + `No time limit`, lobby match-clock removed, score-target + tie sudden death + Town Center destruction intact (`af01447`).
- **Release/export (`ca833df`, `cebb863`):** Linux/Windows client + headless dedicated-server presets, `tools/export_*.sh`, `tools/release_smoke.sh` (PCK fallback exit 3), `BuildInfo` version/commit stamp + menu label + `dedicated_server` feature routing, `.gitignore` build outputs, `docs/RELEASE.md`, `tests/unit/test_release_config.gd`; real exports + Linux/server smoke; dedicated-server log errors fixed in `cebb863` (`RELEASE SMOKE PASSED`).
- **Process/docs:** 28-category scorecard rev 28 weighted 79.6/100 honest baseline + per-category gap plans (`26a8a8f`), NEXT_TODO rev 28 lowest-first Wave A–D, AGENTS mandatory rerun-only-failing-test rule (`0a13e1e`), Wave A launch checklist (`f7dad3a`).

### Changed

- Local **Duel vs Computer**, LAN listen-server duel and old main-menu Online Rooms card removed 2026-12-27 (`duel_removal.md`, `skirmish_only_mode.md`); legacy 1v1 dedicated duel rooms/server browser compatibility retained as internal tooling/tests.
- Main menu now offers Skirmish vs AI + Multiplayer (`eb2c331`); old Online Rooms card stays removed.
- Winning condition evolved: destroy enemy Town Center → + territory capture sites/score target/sudden death → **unlimited matches** (no timer victory; elapsed for stats only).
- HUD unified between local and networked skirmish (`e01d9ed`); network match shares Pause/Settings/Help/Inspect/Result/chat.
- Truth resets/README updates along the way (`e74b9df`, `1c2be28`, and this reset).

### Fixed

- Wall line chain continuation/single-worker assignment (`4f43d53`, `dad51df`); gather-after-collision/spawn-ring (`fb61240`); building OBB/collision push-out and tile-grid placement (`fb61240`); hero defensive opening rush (`8079c85`); GPU/CPU grass/layer cleanup and scenery LOD/zoom ranges; fog/last-seen building ghosts; pathfinding/reachability fixes; many data/fixture migrations from campfire-start to Town Center start; dedicated-server export `free()` parse errors (`cebb863`).

### Known limitations

- See `docs/KNOWN_LIMITATIONS.md`: no live hero XP/levels/relics (data/domain only); attack-move/Shift queue/patrol/formations pending; cancel/refund/repair gaps; AI difficulty selector absent; balance rerun stale; network snapshot parity gaps + LAN-only security; 4p/8p perf budgets fail in last baseline; no CI workflow; Windows runtime unverified (no Wine); installer/signing/notarization out of scope; some known stale test fixtures.

### Verification (historical records; re-observe before release)

- Docs truth pass 2026-12-28: fresh clone `f7dad3a` import + 30-frame headless menu boot PASS (0 errors, only 2-ObjectDB warning); `SMOKE_REBUILD=0 tools/release_smoke.sh` PASS (client menu/skirmish 0 errors/1 warning each; server ready/bind/alive 0 errors). Details `docs/integration/release_docs_truth.md`.
- Prior wave records (see `docs/integration/*.md`, `docs/PROJECT_SCORECARD.md`): release export/smoke `ca833df` + server fix `cebb863`; NET-HUD-UNIFY parity + 2-client E2E; NET-SYNC 3-client E2E; targeted suites/validator/hygiene per slice. Full-suite green is **not** claimed at baseline; see `docs/TESTING.md` and scorecard #27.
