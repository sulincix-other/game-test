# DOCS-TRUTH — Release docs truth reset, checklist & clean-checkout verification

Date: 2026-12-28 (Linux host, Godot `4.8.stable.official.6b1d9928d`). Task: scorecard rev 28 **#28 Release readiness, docs & packaging = 64/100** (weight 3) — raise via docs truth reset + release verification artifacts. No git commit/push. Ownership: documentation/release artifacts only.

Baseline note: the lead's Wave A launch commit `f7dad3a` landed while this task started (after `26a8a8f`; it changes only `docs/integration/LEAD_CHECKLIST.md`). All truth claims here are based on committed `f7dad3a` (runtime/content same as `26a8a8f`) and the live tree inspected at start. Other agents' uncommitted files appeared during the task (`docs/performance/bench_latest.json` modified, `tests/unit/test_unlimited_match_rules.gd.uid` untracked — PERF/TEST workstreams) and were **not** touched or relied on. Wave A workstreams (HERO-RPG, PERF-BASELINE, TEST-CI, MAP-ISLAND-EXPAND, AUDIO-QUALITY) are treated as in progress/not landed; uncommitted features are **not** claimed. MAP-ISLAND-EXPAND note: map dimensions/island details are described generically (see `MapSizePreset` / `docs/integration/map_island_expansion.md`) rather than hardcoding baseline dimensions.

## 1. Facts verified in the repo before writing

| Claim | Verified evidence at baseline `f7dad3a` |
|---|---|
| Data counts | `find data -name '*.tres'` = **197**: units 68, buildings 40 (4 gates: wooden/stone/reinforced/great), technologies 20, ages 4, abilities 16 (7 hero skills + 9 shared), relics 8, worker_specializations 7, nations 4, heroes 7, ai_profiles 5, weather 9 (4 seasons + 5 weather), events 5, territory 3, maps 1 |
| Project config | `project.godot`: version `0.1.0`, main scene `res://scenes/menus/main_menu.tscn`, viewport 1600×900, GL Compatibility, physics 30; **40** `[input]` actions (confirmed via live `InputMap` dump; includes `toggle_help` F1, `select_idle_worker` Period, `select_all_army` Ctrl+A/F2, hero skill keys 1–4, modifier `force_gather`/`carry_sheep` Ctrl, `toggle_combat_log` L) |
| Settings | `GameSettings.KEYS` = **21** persisted keys; `KeyBindingService` has 40 action entries incl. `toggle_help`, persists `user://keybinds.cfg`; match-option keys 4 (auto-attack, fog, fog_start_explored, starting_age_id); territory defaults non-persisted (`territory_enabled=true`, `score_target=600`, time limit 0) |
| Repo size | 360 `.gd` under `scripts/`, 23 `.tscn` under `scenes/`, tests 187 unit + 109 integration = **296** headless suites, 5 `tests/multiplayer/run_*.sh` runners + 6 `*_runner.gd` |
| Main menu | `main_menu.tscn`/`main_menu.gd`: Skirmish vs AI + Multiplayer buttons, Help, Settings, Quit, version label from `BuildInfo.menu_version_text()`; `select_multiplayer()` → `server_browser.tscn`; removed `--host`/`--join` rejected; `--port` requires `--dedicated-server` |
| Skirmish | `SkirmishMatch`: merges territory defaults (enabled/600/no time), sets `heroes_enabled=true`; starts Town Center + 2 workers (`STARTING_WORKERS=2`) + 1 militia (`STARTING_MILITIA=1`) + nation hero (`_spawn_nation_hero`); victory reasons `town_center_destroyed`, `score_target`, `sudden_death`, `resign`; HUD elapsed + `No time limit` per `unlimited_matches.md` |
| Heroes/RPG | `SkirmishWorld` has nation hero spawn, hero mode controller/overlay, `HeroSkillService` hooks, paid TC recall (`request_recall_hero`); grep shows **no** `relic` refs in `skirmish_world.gd` / skirmish snapshot / room sim and no XP/level in `skirmish_hud.gd` → relics/XP live loop NOT implemented (pure `HeroRpgService`/domain only) |
| Territory | `data/territory/{crossroads,river_ford,old_watch}.tres` (3); `territory_victory.md` updated note: no time limit, 0.0 sentinel, score target + tie sudden death + TC/elimination precedence |
| Multiplayer | Main menu Multiplayer → `ServerBrowser` (`Create Skirmish Room` + `Create Room`/join) → `SkirmishLobby` (8-slot, host settings, chat, ready/start) → `network_skirmish_match.tscn`; `RoomRosterSupport.OPTION_DEFAULTS`: starting_age outpost, fog false, heroes false, territory false, score_target 600, time limit 0.0; `network_match.md`: shared `SkirmishHud` scene/script + parity test; `main_menu_multiplayer.md`: Multiplayer button; skirmish rooms 2–8 seats + legacy duel rooms |
| Server config | `DedicatedServerConfig`: `--port` (1024–65535 default 7000), `--max-rooms` (1–64 default 16), `--max-players`/`--max-players-per-room` (2–8 default 8), `--server-name`, `--ready-file`, `--reconnect-timeout` (default 60, 5–300 s), `--verbose`; max_clients log observed 32 for max_rooms=2 |
| Export/release | `export_presets.cfg`: `Linux Client` → build/WarsOfZurna.x86_64, `Windows Client` → build/WarsOfZurna.exe, `Linux Dedicated Server` → build/WarsOfZurnaServer.x86_64; `application/modify_resources=false`; Windows file/product version `0.1.0.0`; templates `~/.local/share/godot/export_templates/4.8.stable` installed (4.1.3 also present); build artifacts present: WarsOfZurna.x86_64 80,803,080 B, WarsOfZurnaServer.x86_64 80,803,160 B, WarsOfZurna.exe 109,298,200 B, WarsOfZurna.pck 4,753,596 B |
| CI | No `.github/` directory at baseline → no automated CI workflow; TEST-CI owns it. Release docs recommend stages/artifacts, do not claim CI exists |
| Assets | `assets/ui/cursors/` has 9 self-authored SVGs + `.import`; no third-party assets/addons; procedural models/galleries incl. 125-model catalogue |
| Stale lines found | README: 34 buildings, Campfire victory/training, 14 keys, 26 actions, "Online Rooms card removed / internal tooling only / Multiplayer not linked", stale in-progress list; GAME_DESIGN: 36 buildings, Online Rooms main menu, 2–4 players not playable, 1v1 duel only, no timer/territory, heroes only in duels, 183 resources, old control status; TECHNICAL_DESIGN: 26 actions/14 keys, 213 scripts/18 scenes/180 tres, "skirmish multiplayer not implemented", "no dedicated-server export preset / no interest management"; NETWORKING: "skirmish not implemented", "no dedicated-server export preset", "no interest management", Online Rooms only; TESTING: 174 scripts, 14 keys, 168 suites, stale manual checklist (Online Rooms/Campfire), stale "not available"; RELEASE: "no packaged skirmish multiplayer", old smoke warning/skirmish warning count, missing versioning/checklist/platform/signing details |

## 2. Docs updated/created

| File | Change |
|---|---|
| `README.md` | Full truth reset: status/version/counts (197 tres, 40 buildings/4 gates, 16 abilities, 3 sites, unlimited matches, shared HUD, Multiplayer button/flow), 40-action controls table with real bindings + pending attack-move/queue, scope/known gaps, layout, validation commands + rerun-only-failing rule, known limitations, docs index. Keeps all needles required by `test_release_config.gd`. |
| `docs/GAME_DESIGN.md` | Full truth reset: modes table (local skirmish / online skirmish rooms / legacy duel tooling), setup flow, skirmish rules (Town Center start, economy, 40 buildings/4 gates, 4 ages/20 techs, 68 units, heroes + hero mode/skills/recall, no XP/relics live, territory 3 sites + unlimited victory precedence, result/resign, AI 5 profiles no selector), networked skirmish, chat, legacy duel rules, 40-action controls table, content table (197 resources/68/40/20/4/16/8/7/4/7/5/9/5/3/1), design baseline vs current status, pending roadmap, balance assumptions, scope boundaries. Map sizes/archetypes described generically (no hardcoded dimensions). |
| `docs/TECHNICAL_DESIGN.md` | Full truth reset: engine/settings table (40 actions, 21 keys, 360 scripts/23 scenes/197 tres/296 suites), layers/module map (skirmish wire/interest/codec, dedicated room registry, network match shared-HUD module chain, territory, hero skills, key rebinding, BuildInfo), local skirmish data flow (territory/heroes defaults, unlimited victory, result/rematch), network skirmish data flow (lobby → SkirmishRoomSimulation → fog-filtered compact wire → shared HUD mirror/input/flow), legacy duel flow, dedicated server config args, settings/audio/rebinding, content/validation, 23-scene table, collision layers, test/tool layout + no-CI note, authority boundaries + not-hardened list, extension constraints. |
| `docs/NETWORKING.md` | Full truth reset: dedicated server topology/flow, 2–8 seat skirmish room settings + RPC table + 28-action command contract/validation order, compact/fog-filtered snapshots/wire + gaps, reconnect/pause/AI-takeover policy, server-authoritative chat, legacy duel room protocol, removed listen-server history, implemented vs missing security/ops, related files. |
| `docs/TESTING.md` | Full truth reset: mandatory test-efficiency rule (targeted; rerun only failing test/method; suite-level runner limitation), automated commands (import/targeted/full/validator/smoke/5 E2E runners), inventory 296 suites, status honesty (no full-suite green claim at baseline; known stale fixtures per scorecard #27; docs pass verified only clean-clone import/boot + smoke), updated coverage table with verified suite names, not-covered list, updated manual checklist (Skirmish + Multiplayer/unlimited/hero mode/territory), perf/screenshot harness, adding tests, future pyramid, reporting. |
| `docs/CONTRIBUTING.md` | Updated layers/modules to current authority/HUD/networking, content definitions + baseline counts, workflow with targeted tests + rerun-only-failing rule + validator/hygiene/E2E/release gates, assets status (no third-party; SVG cursors), docs/ADR list (0001–0006), release/versioning/CI ownership + git rules. |
| `docs/RELEASE.md` | Truth reset + expanded: versioning policy (SemVer-style pre-release, bump checklist), build stamp (BuildInfo/commit env/dev), presets, templates, commands/exit codes, launching builds + server args, smoke behavior + observed baseline result (`SMOKE_REBUILD=0` PASS, 1 warning line per client boot), clean-checkout commands/result, cross-platform matrix (Linux verified / Windows export-only runtime NOT run / macOS+console out of scope), Windows metadata/rcedit note, installer/code-signing/notarization/updater decision deferred/out-of-scope + revisit triggers, backup/rollback, known limitations, CI artifact recommendation (no workflow at baseline; TEST-CI owner), related docs. |
| `docs/RELEASE_CHECKLIST.md` (new) | Pre-release gate sections 0–11: scope/version/docs truth, clean-checkout quickstart, static/content/targeted/full-suite (rerun-only-failing)/hygiene/balance gates, release config/scripts, exports/artifacts, release smoke + Windows runtime NOT RUN policy, security/asset hygiene, backup/rollback, platform matrix + installer/signing decision, known-limitations sign-off, CI artifact recommendation; sign-off log with baseline `f7dad3a` evidence + reusable template. |
| `docs/KNOWN_LIMITATIONS.md` (new) | Categorized honest gaps at baseline: gameplay/content (hero RPG/relics, command layer, economy QoL, AI, balance, maps generic), flow/UI/onboarding/accessibility/audio, multiplayer/networking/ops/chat, performance (4p/8p budget misses historical, re-profile pending), testing/CI (no CI, stale fixtures, no method filter), release/platform (Windows runtime unverified/no Wine, macOS/console out of scope, no installer/signing/updater, dev commit stamp, smoke scope, 2-ObjectDB warning, no CI artifacts, historical integration docs). |
| `docs/CHANGELOG.md` (new) | `[Unreleased / Wave A]` notes + `[0.1.0-prototype] — 2026-12-28` Added/Changed/Fixed/Known limitations/Verification grouped by waves with commit hashes (foundation/early waves, territory/match-flow/accessibility/onboarding, COMBAT-TACTICS `fb61240`, MAP-MOUNTAINS `f3e464d`, skirmish net `c16d453`/`cebb863`/`ace0164`/`c29f114`, NET-MATCH `64b2863`, NET-HUD-UNIFY `e01d9ed`, Multiplayer button `eb2c331`, unlimited matches `af01447`, RELEASE-EXPORT `ca833df` + server fix, scorecard rev 28 `26a8a8f`, checklist `f7dad3a`). |
| `docs/ASSET_CREDITS.md` | Clarified truth baseline (no third-party assets verified at `f7dad3a`), added self-authored cursor icon row, review showrooms/125 models wording. |
| `docs/integration/release_docs_truth.md` (new) | This report: verified facts, files changed, clean-checkout verification evidence, smoke evidence, targeted check result, remaining gaps/next tasks. |

Not edited (ownership/lead-only): `docs/PROJECT_SCORECARD.md`, `docs/NEXT_TODO.md`, `docs/integration/LEAD_CHECKLIST.md`, other agents' integration docs (`hero_rpg.md`, `performance_baseline.md`, `testing_ci.md`, etc.), any `scripts/**`, `tests/**`, `tools/**`, `.github`, `AGENTS.md`, map files/tests/docs. No build artifacts committed; no git commit/push.

## 3. Clean-checkout verification (fresh clone at `f7dad3a`)

Commands (2026-12-28; `/tmp/opencode/docs_clean_checkout`; `rm -rf` then `git clone --quiet /home/a/test/game /tmp/opencode/docs_clean_checkout`):

| Check | Command | Result |
|---|---|---|
| Clone commit | `git rev-parse --short HEAD` (in clone) | `f7dad3a` (branch `master`; includes `26a8a8f` runtime/content + lead checklist commit) |
| Clean state | `ls -d .godot build` | neither exists in fresh clone (no cache, no build artifacts) |
| Headless import | `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --import` | **exit 0**; log ends with reimport DONE; grep for `SCRIPT ERROR|ERROR:|Parse Error|Compile Error|Failed to load` = 0 matches. Log `/tmp/opencode/docs_clean_import.log` |
| Headless menu boot | `timeout 60 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --quit-after 30` | **exit 0**; log: Godot banner + `WARNING: 2 ObjectDB instances were leaked at exit` only; 0 error lines. Log `/tmp/opencode/docs_clean_menu.log` |

README quick-start correctness: the clean-checkout block in `README.md` ("Quick start" steps 1–7: `--import`, headless `--quit-after 30`, interactive run, `--skirmish --nation=aurelith --enemy-nation=ironvale`, `tools/start_dedicated_server.sh 7000 16`, `--gallery`, `tools/export_all.sh` + `tools/release_smoke.sh`) matches verified repo commands/scripts and the fresh-clone import/boot results above. Note: the clone was not exported (`export_all`/full smoke run on main repo artifacts instead); the README does not claim Windows runtime verification.

## 4. Packaged smoke (main repo, existing artifacts)

Command: `SMOKE_REBUILD=0 timeout 120 tools/release_smoke.sh` (run from `/home/a/test/game`; artifacts in git-ignored `build/` from 02:55 warm export; header detected `v0.1.0, commit f7dad3a`, Godot `4.8.stable.official.6b1d9928d`, templates `/home/a/.local/share/godot/export_templates/4.8.stable`):

```text
[INFO] SMOKE_REBUILD=0: reusing existing build/WarsOfZurna.x86_64 and build/WarsOfZurnaServer.x86_64
== Smoke: exported Linux client ==
[PASS] exported client main menu (exit 0, 45 frames, 0 errors, 1 warning line(s))
[PASS] exported client skirmish (exit 0, 180 frames, 0 errors, 1 warning line(s))
== Smoke: exported Linux dedicated server ==
[PASS] exported dedicated server (ready 'ready port=46357 max_rooms=2' on port 46357, process alive until stopped, 0 errors)
[INFO] build/WarsOfZurna.exe present (105M); Windows binaries are not executed on this Linux host.
Artifacts in build/:
  build/WarsOfZurna.x86_64 (78M, 80803080 bytes)
  build/WarsOfZurnaServer.x86_64 (78M, 80803160 bytes)
  build/WarsOfZurna.exe (105M, 109298200 bytes)
  build/WarsOfZurna.pck (4.6M, 4753596 bytes)
RELEASE SMOKE PASSED: exported Linux client (menu + skirmish) and exported dedicated server are clean.
smoke_rc=0
```

Notes: (1) smoke reuses existing artifacts (`SMOKE_REBUILD=0`) that were exported before HEAD `f7dad3a`; commits after 02:55 touched docs/tests/AGENTS/checklist/scorecard only (runtime code unchanged since the smoke-tested build per `git log`), but a release gate must re-export with full `tools/release_smoke.sh`. (2) Observed skirmish boot now logs 1 warning line (the known 2-ObjectDB exit warning) whereas `release_export.md` recorded 0 warnings on skirmish; both are warnings, not failures — docs updated. (3) Server log has 0 errors (`queue_free` fix effective since `cebb863`). (4) `build/WarsOfZurna.exe` is present but never executed on Linux (no Wine).

## 5. Targeted doc verification

Command (2026-12-28, from `/home/a/test/game`):

```bash
SUITES="res://tests/unit/test_release_config.gd" timeout 180 \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```

Result: **exit 0**, `SUITES: 8 tests, 0 failed` — all 8 PASS (`test_build_info_commit_resolution_is_safe`, `test_build_info_exposes_version_build_and_engine_fields`, `test_dedicated_server_and_menu_hooks_match_presets`, `test_export_presets_define_three_valid_presets`, `test_export_scripts_are_executable_and_pass_bash_syntax`, `test_gitignore_covers_build_outputs`, `test_readme_and_release_docs_cover_clean_checkout_flow`, `test_scripts_match_presets_and_cover_export_and_smoke_flow`). Log: `/tmp/opencode/docs_release_config_test.log`. This suite asserts README/RELEASE required vocabulary, preset/script/BuildInfo/.gitignore consistency, and doc existence. Note: the run happened while other Wave A agents had uncommitted edits in `scripts/`/`tests/`/`tools/`-adjacent areas (HERO-RPG, map, audio, TEST-CI); those files were not touched here and the suite reads docs/presets/export scripts only. Only this single suite was run; no failures occurred, so no rerun was needed.

- Full test suite, content validator, E2E scripts and Windows runtime were **not** run in this docs-only pass (not needed / not possible on host); documented as release-gate items in `docs/RELEASE_CHECKLIST.md`.

## 6. Remaining release gaps (outside this docs task)

1. **Windows runtime smoke:** not run — no Wine/Windows host on build machine; `.exe` format-verified/presence-noted only. Needs Windows 10/11 host or Windows CI runner exercising menu, skirmish, dedicated-server room connect; release-blocking for public Windows distribution (tracked in checklist §6).
2. **CI / release artifacts:** no `.github/` workflow at baseline; TEST-CI workstream owns adding it. Recommended pipeline/artifacts/checksums in `docs/RELEASE.md` §11 + `RELEASE_CHECKLIST.md` §11. No automated artifact publishing/retention yet.
3. **Installer / code signing / notarization / auto-updater / crash reporter:** explicitly not implemented, deferred/out-of-scope for v0.1.0 prototype; decision + revisit triggers recorded in `docs/RELEASE.md` §9. Windows metadata (`rcedit`) not embedded (`modify_resources=false`).
4. **macOS/console:** no presets/builds; out of scope (policy in `docs/RELEASE.md` §9).
5. **Product gaps still reflected in scorecard #7/#25/#27/#23/#24 etc.:** hero XP/levels + live relics (HERO-RPG in progress), performance 4p/8p budgets (PERF-BASELINE in progress), stale fixtures + single-method runner filter + CI (TEST-CI in progress), map expansion (MAP-ISLAND-EXPAND in progress) — these docs do not claim any uncommitted Wave A work.
6. **Smoke coverage:** boot/bind only; does not test gameplay/online joins/Windows; `SMOKE_REBUILD=0` can reuse stale artifacts; full re-export required at release gate.
7. **Tagging/backup:** no git tags exist; release tagging/archiving/checksums are process steps in `RELEASE_CHECKLIST.md` (not performed/committed here per instruction).
