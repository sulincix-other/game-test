# Release Checklist — Bannerfall

Use this gate before tagging or distributing any build. Rules: `AGENTS.md` §0.2/§15.3 (targeted tests; rerun **only** the failing test/method via `TEST_FILTER`), `docs/RELEASE.md` (policy/commands), `docs/RELEASE_ARTIFACTS.md` (artifacts/checksums/pipeline), `docs/KNOWN_LIMITATIONS.md` (accepted gaps). Record exact commands/results and exceptions in the sign-off log at the bottom.

Current version: **0.1.0** (`prototype`) · Engine: **Godot 4.8.stable.official.6b1d9928d** · Baseline: HEAD `d3eca32` (runtime/data through `66650da`, scorecard **Rev 61 — 91.4/100**, 40 categories, weighted 91.38). CI workflows: `.github/workflows/ci.yml` (fast gate + manual Linux release smoke) and `.github/workflows/release.yml` (Linux/Windows/server artifacts + checksums + packaged smoke + advisory Windows smoke); hosted GitHub runs are **not yet verified** in repo records.

## 0. Release decision & scope freeze

- [ ] Release type/version chosen per `docs/RELEASE.md` §2 (SemVer-style pre-release `MAJOR.MINOR.PATCH`, label `prototype`; current 0.1.0 until first tag).
- [ ] Target platform(s) chosen from matrix: **Linux x86_64 client/server** verified gate; **Windows x86_64** export-only preview unless a Windows runtime smoke has actually passed (§6); macOS/consoles out of scope.
- [ ] Commit/tag identified (`git rev-parse HEAD`, clean `git status` for shipped files; unrelated in-flight worktree/agent edits not included). Stage explicit paths only; no `git add -A`.
- [ ] Scope freeze: no in-flight edits to shipped files (`scripts/`, `scenes/`, `data/`, `project.godot`, `export_presets.cfg`, `tools/`). Docs/release artifacts only after freeze if possible.

## 1. Version, build stamp & documentation truth

- [ ] Version bumped everywhere required (on a versioned release): `project.godot` `config/version`; `export_presets.cfg` Windows `application/file_version`/`application/product_version`; `tests/unit/test_release_config.gd` `EXPECTED_VERSION`; `docs/RELEASE.md`; `README.md`; `docs/CHANGELOG.md` entry (post-baseline work may stay under `[Unreleased]` until tagged).
- [ ] `BuildInfo.menu_version_text()` shows `PROTOTYPE · vX.Y.Z`; `BuildInfo.summary()` prints version/engine/commit; exported builds get `BANNERFALL_BUILD_COMMIT` at export (`BUILD_INFO.txt` records it) and set env at runtime if commit must show in deployed binary (otherwise reports `dev`).
- [x] Core docs match tree at HEAD `d3eca32` (runtime/data through `66650da`; docs truth sync pass, 2026-12-31): `README.md`, `docs/GAME_DESIGN.md`, `docs/TECHNICAL_DESIGN.md`, `docs/NETWORKING.md`, `docs/TESTING.md`, `docs/KNOWN_LIMITATIONS.md`, `docs/CHANGELOG.md`, `docs/RELEASE_CHECKLIST.md`, `docs/ASSET_CREDITS.md`, `docs/CONTRIBUTING.md`, `docs/AGES_CONTRACT.md`, `docs/BALANCE_AUDIT_CONTRACT.md`, `docs/CODEBASE_MAP.md` (lag note only; inventory not regenerated), `docs/RELEASE.md` (count/balance pointer only), `docs/integration/balance_loop.md` (historical banner + current age/balance pointer), `docs/integration/aoe2_visual_layout.md` (age/balance note). `docs/RELEASE_ARTIFACTS.md` remains release-wave doc (not edited; release manifest follow-up `d070350`). Counts: **216 `.tres`** = 69 units, 46 buildings (40 base incl. 4 gates + 6 tier variants), 22 techs, 4 ages (Outpost 0/0/0/0 5 s; Feudal 250 food/45 s = 312.5; Castle 70 gold + 150 food/32 s = 327.5; Imperial 75 gold + 185 food/25 s = 381.25), 16 abilities, 8 live relics, 7 worker specs, 4 nations, 7 heroes, 5 AI profiles, 9 weather/seasons, 5 events, 3 sites, 1 authored map, 10 map archetype configs; **411 scripts**, 23 scenes, **355 headless suites** (217 unit + 138 integration), **44 InputMap entries** (42 managed + ui_accept/ui_cancel), **38 network command actions** (incl. cancel construction/production/research/upgrade + repair; strict empty-formation rejection), 21 settings keys, 126 procedural models. Hero RPG, repair/cancel/refund lifecycle, command layer (attack-move/patrol/Shift queue + strip/formations/under-attack alerts), network parity (`0xA7` details/research mask/alert event/network HUD parity), security hardening and PERF-4X are live at HEAD; balance loop is fresh **5/5 PASS** after `66650da` with honest AI resign-concession caveat (all finishes via `request_resign`, not elimination; other 9 archetypes/transport/garrison/command-layer AI/all 22 tech end-to-end effects untested); residual gaps listed in `KNOWN_LIMITATIONS.md`. Scorecard pointer current (`docs/PROJECT_SCORECARD.md` Rev 61, 91.4/100, 40 categories, weighted 91.38).

## 2. Clean-checkout quickstart (fresh clone, no cache)

Last clean-checkout verification: 2026-12-28 for `5aa0160` in `/tmp/opencode/release_artifacts/clean_checkout` (`docs/integration/release_readiness.md`; historical, not repeated at HEAD `d3eca32` — rerun for release):

```bash
rm -rf /tmp/opencode/release_clean && git clone /home/a/test/game /tmp/opencode/release_clean
cd /tmp/opencode/release_clean
GODOT="${GODOT_BIN:-/home/a/test/Godot_v4.8-stable_linux.x86_64}"
timeout 120 "$GODOT" --headless --path . --import                      # exit 0, no SCRIPT ERROR/ERROR/Parse/Compile/Failed lines
timeout 60  "$GODOT" --headless --path . --quit-after 30              # exit 0, 0 errors, only known 2-ObjectDB warning
"$GODOT" --path . -- --skirmish --nation=aurelith --enemy-nation=ironvale   # optional interactive boot
```

- [ ] Fresh clone has no `.godot/` or `build/`; import recreates `.godot/` cleanly (exit 0, 0 error lines).
- [ ] Headless menu boot exits 0 with no engine/script errors (record known 2-ObjectDB warning).
- [ ] README quick-start commands are copy-paste correct (paths, `GODOT_BIN`, `--skirmish`, dedicated server, gallery, export/manifest/smoke).
- [ ] No stray tracked cache/build files (`git status` clean; `.gitignore` covers `.godot/`, `build/`, `dist/`, `*.pck`, exported binary names, logs).

## 3. Static/content/test gates

- [ ] Import: `timeout 120 "$GODOT" --headless --path . --import` → exit 0, 0 script/parse errors.
- [ ] Content validator: `timeout 120 "$GODOT" --headless --path . --script res://tools/run_content_validation.gd` → `RESULT: PASSED (0 error(s), 0 warning(s))` (216 loaded, 9 registries/172 entries at HEAD; not re-run in the docs sync — data unchanged).
- [ ] Changed areas: **targeted** suites via `SUITES="res://...,..." timeout <sec> "$GODOT" --headless --path . --script res://tests/run_suites.gd`; single-method reruns via `TEST_FILTER="method"`. On failure fix and rerun **only the failing test/method**, never passing batches.
- [ ] Local fast gate: `bash tools/run_fast_checks.sh` (import → validator → 12 fast unit suites → shared-HUD parity → hygiene LAST). `tools/run_fast_checks.sh` mirrors `ci.yml` fast-checks.
- [ ] Hygiene last (after code edits): `SUITES="res://tests/unit/test_code_hygiene.gd" ...` → 4/4 pass (typed/markers/size budget/discoverability). Any failure owned/fixed or explicitly waived with owner note.
- [ ] Full suite (release gate only, not every edit): `timeout 600 "$GODOT" --headless --path . --script res://tests/run_tests.gd` — record exact `Suites | Tests | Passed | Failed | Assertions` and `RESULT:`. **Full-suite green at HEAD has not been demonstrated**; if failures remain, list file/test name in sign-off log (do not claim full green). Known slow suites (`test_skirmish_world`, `test_skirmish_match`) and historical test-isolation leak (`test_integrated_command_menu` → `test_nation_select`) are documented in `docs/TESTING.md`.
- [ ] Balance loop freshness: fresh 4× full batch after `66650da` (`docs/BALANCE_LOOP.md`, `docs/BALANCE_REPORT.md`, `docs/balance_loop_latest.*`, `docs/integration/balance_fix_ai.md`) is published and **PASSES 5/5** (wall 654.7 s, default wall-cap 0/no abort): unit report clean (69 units/66 combat pool/3 non-combat excluded/median 0.3148/0 composite outliers); Feudal 14/14 median 3:10 (2:08–3:47), Castle 12/14 median 6:19 with 11/14 ≤8:00, Imperial 10/14 median 9:12, match end 5/5 median 11:37 (636–820 s), snowball 2:08 + costs 312.5→327.5→381.25 (Castle 70g+150f/32 s, Imperial 75g+185f/25 s, Feudal 250f/45 s). Honest caveat: all 5 finishes are AI `request_resign` concessions (no TC/workers/≤1 fighter vs Imperial, ≥480 s), not elimination; server first-resign rule ends FFA/2v2 (lead follow-up); other 9 archetypes (sea/island), transport/garrison/command-layer AI usage and all 22 tech effects end-to-end are untested. Rerun/require review for release; prior 64×58 PASS and `1be576e` wall-capped FAIL are historical.

## 4. Release config & scripts

- [ ] `SUITES="res://tests/unit/test_release_config.gd,res://tests/unit/test_main_menu.gd" ...` → all pass (`test_release_config` 11 tests: presets/filters/scripts/BuildInfo/.gitignore/README+RELEASE tokens, release manifest script, `release.yml`/`ci.yml`, artifacts/limitations docs). Docs sync ran only `test_release_config.gd` (see sign-off log); full release suite still to rerun.
- [ ] `bash -n tools/export_common.sh tools/export_linux.sh tools/export_windows.sh tools/export_dedicated_server.sh tools/export_all.sh tools/release_manifest.sh tools/release_smoke.sh tools/start_dedicated_server.sh tools/run_fast_checks.sh` → exit 0.
- [ ] `export_presets.cfg` has `Linux Client`, `Windows Client`, `Linux Dedicated Server`; exclusions `tests/*,docs/*,tools/*,source_archives/*,*.md,AGENTS.md,export_presets.cfg`; no PCK encryption/custom templates; dedicated preset has `custom_features="dedicated_server"`; Windows `application/modify_resources=false`.
- [ ] Matching official templates installed: `~/.local/share/godot/export_templates/4.8.stable/version.txt` reads `4.8.stable` (4.1.3 dir ignored). Missing templates exit 3 with install help.
- [ ] Workflows parse as YAML and reference real scripts: `ci.yml` fast-checks (`tools/run_fast_checks.sh`) + manual `release-smoke`; `release.yml` `release-export` (`tools/export_all.sh`, `tools/release_manifest.sh`, checksum verify), `linux-server-smoke` (`SMOKE_REBUILD=0 tools/release_smoke.sh`), advisory `windows-smoke` (`windows-latest`, `continue-on-error`).

## 5. Builds, checksums & manifest

```bash
BANNERFALL_BUILD_COMMIT="$(git rev-parse --short HEAD)" tools/export_all.sh
BANNERFALL_BUILD_COMMIT="$(git rev-parse --short HEAD)" tools/release_manifest.sh
(cd build && sha256sum -c release/SHA256SUMS)
file build/Bannerfall.x86_64 build/BannerfallServer.x86_64 build/Bannerfall.exe
```

- [ ] `tools/export_all.sh` (or selected targets) exits 0; logs `build/logs/export_*.log` contain no engine/script errors.
- [ ] Artifacts exist non-empty: `build/Bannerfall.x86_64` (ELF x86_64, embedded PCK), `build/BannerfallServer.x86_64` (ELF x86_64), `build/Bannerfall.exe` (PE32+ GUI x86_64, embedded PCK). Historical clean-clone sizes at `5aa0160`: 81,502,056 / 81,502,136 / 110,218,856 bytes (drift with later code; record exact current bytes — not re-exported at `d3eca32`).
- [ ] `build/release/SHA256SUMS` + `build/release/BUILD_INFO.txt` exist; `sha256sum -c` shows 3× OK; `BUILD_INFO.txt` records version/label/commit/engine/bytes (historical clean-clone example commit `5aa0160`; `tools/release_manifest.sh` tracked via `d070350`).
- [ ] Exclusions spot-check if presets changed: `tests/`, `docs/`, `tools/`, `AGENTS.md` absent from packaged binary strings; `data/`, scenes, scripts, cursor assets present.
- [ ] `build/` remains git-ignored (no binaries/PCK/logs/manifest staged).
- [ ] Windows metadata decision: `application/modify_resources=false` (no embedded icon/version resources, no rcedit) unless rcedit configured per `docs/RELEASE.md` §9.

## 6. Packaged smoke & runtime verification

```bash
tools/release_smoke.sh                    # full: re-export Linux client+server, then smoke
SMOKE_REBUILD=0 tools/release_smoke.sh    # only when build/ artifacts are known fresh for this commit
```

- [ ] `RELEASE SMOKE PASSED` (exit 0): exported Linux client menu (`--quit-after 45`) and skirmish (`--quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale`) exit 0 with 0 errors; exported dedicated server publishes `ready port=<p> max_rooms=2`, logs `listening port=<p>`, stays alive until stopped, 0 errors.
- [ ] Known warning tolerated/counted: `WARNING: 2 ObjectDB instances were leaked at exit` (1 warning line per headless client boot; not a failure).
- [ ] If templates are missing, `tools/release_smoke.sh` fallback runs PCK/project checks and exits **3** — treat as **not** a packaged release pass; install 4.8.stable templates and rerun full smoke.
- [ ] Artifacts smoke-tested correspond to the commit being released (if `SMOKE_REBUILD=0` was used, verify checksum manifest + export logs/commit; otherwise full re-export).
- [ ] **Windows runtime smoke:** **not run** locally at HEAD (NOT RUN) — no Wine or Windows host on the Linux build machine. `build/Bannerfall.exe` is format-checked/presence-noted only. Automated path: `.github/workflows/release.yml` `windows-smoke` job on `windows-latest` (advisory `continue-on-error`, dispatch input `run_windows_smoke`, untested locally). Manual path on Windows 10/11 x86_64: `Bannerfall.exe --headless --quit-after 45` (menu), `Bannerfall.exe --headless --quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale`, plus a Linux-dedicated-server connect/room smoke; record exact commands/results. Until a Windows pass is recorded, label Windows **exported preview, runtime unverified**.
- [ ] Network E2E (network-affecting releases/nightly): run `tests/multiplayer/run_{dedicated_server,dedicated_reconnect,chat_network,skirmish_room,network_skirmish_match}_test.sh`; record PASS/FAIL. 8-seat human soak remains manual/unverified.

## 7. Security & data hygiene

- [ ] No credentials/tokens/private server addresses/personal data in repo, logs, artifacts, or docs (reconnect tokens runtime-only, memory-only).
- [ ] No new external asset/addon without `docs/ASSET_CREDITS.md` register entry + license record; current HEAD has **no third-party assets** (procedural primitives + self-authored SVG cursors).
- [ ] No CI secrets committed; workflows use `permissions: contents: read` only; no signing keys/certificates yet (deferred decision).
- [ ] Networking threat model/limitations reviewed: LAN-appropriate only (no auth/encryption/matchmaking/NAT traversal/admin/IP limits; do not expose server UDP port to untrusted internet without firewall/VPN). No client-trusted outcomes (server authority preserved). **38-action** allowlist (incl. cancel construction/production/research/upgrade + repair; strict empty-formation rejection `c3f45dc`), request IDs/rate limits (incl. ack 60/s, bounded category limiter), chat/display sanitizers, canonical strict parsers and `test_security_fuzz.gd` documented in `docs/NETWORKING.md`, `docs/integration/repair_cancel_lifecycle.md`, `docs/SECURITY_THREAT_MODEL.md`, `docs/integration/security_hardening.md`; residual token/ACK/codec-fuzz follow-ups listed there. Network lifecycle display limits documented (upgrade-in-progress/cancel_upgrade tile hidden, repair crew/remaining HP local-only, approximate production preview, definition-cost construction refund preview; server refunds authoritative).

## 8. Backup & rollback readiness

- [ ] Release commit tagged (`vX.Y.Z-prototype` recommended; no tags exist at HEAD) and pushed per repo policy (tagging/pushing requires owner action; this checklist does not commit/push).
- [ ] Artifacts + `SHA256SUMS` + `BUILD_INFO.txt` + logs archived outside repo/artifact store (retain previous release set for rollback; `build/` disposable/git-ignored; GitHub artifact retention 14 days is not permanent storage).
- [ ] Rollback plan recorded (`docs/RELEASE_ARTIFACTS.md` §5): redeploy previous tagged commit/artifact set with matching Godot 4.8 templates; server rooms/tokens/chat in-memory only (restart clears); client settings under `user://` (`settings.cfg`, `keybinds.cfg`, `onboarding.cfg`, `guided_tutorial.cfg`); no server DB migration.
- [ ] If rolled back, record reason + commit in `docs/CHANGELOG.md`/sign-off log.

## 9. Platform matrix, installer/signing decision

- [ ] Matrix recorded: Linux client/server **verified** (export + headless smoke); Windows client **exported only / runtime NOT verified** (advisory CI job untested); macOS **no preset, out of scope**; consoles **out of scope**.
- [ ] Packaging decision recorded (`docs/RELEASE_ARTIFACTS.md` §4, `docs/RELEASE.md` §9): **no installer, no code signing/Authenticode/Linux signing, no notarization, no auto-updater, no crash reporter** for v0.1.0 prototype — unsigned portable binaries; explicit deferral with revisit triggers (Windows runtime pass, distribution format choice, certificate cost/custody/CI secret plan before public download).
- [ ] Windows icon/version metadata decision recorded (`modify_resources=false` baseline or rcedit configured).

## 10. Known limitations sign-off

- [x] `docs/KNOWN_LIMITATIONS.md` reviewed/current at HEAD `d3eca32` (runtime/data through `66650da`): hero RPG live with network relic visuals/multi-relic snapshot/morale aura/2-client E2E pending; repair/cancel/refund lifecycle live (cancel construction/production/research/upgrade refund-once, worker building repair) with manual gate control intentionally skipped/unit repair absent + network display limits (upgrade-in-progress/cancel_upgrade tile hidden, repair crew/remaining HP local-only, approximate production preview, definition-cost construction refund preview); command layer live (R/P/Shift queue strip/formations/under-attack alerts) with server-formation-pref/mixed-queue-badge/queued-worker/AI-use residuals; AI profile selector absent; balance loop fresh 4× **5/5 PASS** after `66650da` with AI resign-concession caveat (all finishes via `request_resign`, not elimination; FFA/2v2 first-resign rule follow-up; other 9 archetypes/transport/garrison/command-layer AI/all 22 tech effects untested); network residual parity/local-prediction/8-seat soak; PERF-4X residual 8p max ~1.2 ms over / cold prewarm 3.30 s > 2 s / gate ignores scene-net rows; LAN-only security (hardened surfaces + residual token/ACK/codec-fuzz follow-ups); hosted CI unverified; full-suite green not demonstrated (355 suites, fixture sweep queued); Windows runtime unverified; installer/signing deferred.
- [ ] Any new limitation introduced by this release added to `docs/KNOWN_LIMITATIONS.md`; report scorecard-impacting items to lead for `PROJECT_SCORECARD.md`/`NEXT_TODO.md` (lead-owned docs not edited here).
- [ ] Release notes/`docs/CHANGELOG.md` summarize changes, verification evidence and known gaps; no uncommitted in-progress work claimed.

## 11. CI pipeline reference

See `docs/RELEASE_ARTIFACTS.md` §3 and `docs/RELEASE.md` §11 for exact jobs/steps. Summary: `ci.yml` = per-push/PR fast gate (`tools/run_fast_checks.sh`, hygiene last) + manual Linux `release-smoke` workflow dispatch; `release.yml` = dispatch/`v*` tag → `release-export` (pinned Godot 4.8 + required Linux/Windows templates, `tools/export_all.sh`, `tools/release_manifest.sh`, checksum verify, upload `bannerfall-release`) → `linux-server-smoke` (download artifact, checksum verify, `SMOKE_REBUILD=0 tools/release_smoke.sh`) + advisory `windows-smoke` (`windows-latest`, untested locally). Hosted GitHub verification of both workflows is still a release-owner action.

---

## Sign-off log

| Date | Commit | Version | Scope | Commands / evidence | Result | Gaps / notes |
|---|---|---|---|---|---|---|
| 2026-12-28 | `f7dad3a` (docs truth reset; runtime = `26a8a8f`) | 0.1.0 prototype | Historical docs truth reset + clean-checkout verification (superseded) | Fresh clone `/tmp/opencode/docs_clean_checkout`: import/boot PASS; `SMOKE_REBUILD=0 tools/release_smoke.sh` PASS. Details: `docs/integration/release_docs_truth.md`. | **PASS** (historical; docs/tree superseded by HEAD `5aa0160`) | Historical; CI workflow absent then, hero RPG/command layer gaps listed then. Kept for audit trail only. |
| 2026-12-28 | `5aa0160` (clean clone for runtime/export) + release-engineering edits in working tree (tools/release_manifest.sh, tools/export_all.sh hint, `.github/workflows/release.yml`, docs, `test_release_config.gd`) | 0.1.0 prototype | Release readiness truth reset + export manifest + CI release workflow + clean-checkout verification | Clean clone `/tmp/opencode/release_artifacts/clean_checkout` of `5aa0160` (release tooling copied): `--import` exit 0 (0 errors); `--quit-after 30` exit 0 (only 2-ObjectDB warning); `tools/export_all.sh` exit 0 (Linux 81,502,056 B / server 81,502,136 B / Windows 110,218,856 B); `tools/release_manifest.sh` exit 0; `sha256sum -c release/SHA256SUMS` 3× OK; `SMOKE_REBUILD=0 tools/release_smoke.sh` exit 0 (`RELEASE SMOKE PASSED`: menu 45f 0 err/1 warn, skirmish 180f 0 err/1 warn, server ready `max_rooms=2` + alive 0 err). Main repo: validator PASSED (216 loaded, 0 errors/warnings, 17 info); targeted `test_release_config` + `test_main_menu` first run 24 tests/1 failed (3 docs-expectation mismatches in the new docs test), fixed and reran ONLY failing method `test_release_docs_cover_artifacts_truth_and_limitations` → 1/1 PASS (`test_release_config` 11 tests total); `test_code_hygiene.gd` LAST → 3/4 pass, size-budget failure only on concurrent-workstream files `dedicated_server.gd` 1009 lines and `skirmish_minimap.gd` 1073 lines (not touched here). YAML parse of `ci.yml` + `release.yml` OK. Exact logs: `docs/integration/release_readiness.md`. | **PASS** (historical clean-clone export/checksum/smoke + targeted release checks; superseded by later waves per `CHANGELOG.md`) | Full test suite NOT run; hosted GitHub workflows NOT run/verified; **Windows runtime smoke NOT run locally (no Wine)**; advisory `windows-smoke` job untested; perf open failures then (`match_scene_2p` 8.14 s spike, 8p net 54–56 ms > 50 ms, cold prewarm 3.31 s — later fixed by PERF-4X); command layer/security/lobby in-progress working-tree changes not claimed; balance loop stale then; installer/signing deferred. |
| 2026-12-28 | `02d7cb1` (docs-truth sync; runtime/FX waves landed through `390aaaf`/`1be576e`/`22ba546`/`3ef4561`/`f7261f6`/`8f31fac`/`c63b690`) | 0.1.0 prototype | Core docs truth sync after COMMAND-LAYER/PERF-4X/SECURITY/LOBBY-UX/VISUAL/NET-PARITY/BALANCE-LOOP-4X (no gameplay/data/release-doc changes) | Targeted `SUITES="res://tests/unit/test_release_config.gd" timeout 180 .../Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd` → `SUITES: 11 tests, 0 failed` (all 11 PASS). Docs updated: README, GAME_DESIGN, TECHNICAL_DESIGN, NETWORKING, TESTING, KNOWN_LIMITATIONS, CHANGELOG, RELEASE_CHECKLIST, AGES_CONTRACT, BALANCE_AUDIT_CONTRACT, ASSET_CREDITS, CONTRIBUTING, CODEBASE_MAP lag note. Counts re-verified from tree: 410 `.gd`, 23 scenes, 216 `.tres`, 352 suites (216 unit + 136 integration), 44 InputMap / 42 managed / 33 network actions, 126 models; scorecard Rev 58 40-cat 89.9/100 weighted 89.88. | **PASS** for docs/targeted release-config check only | Validator NOT re-run (data unchanged); full suite/network E2E/export/checksum/smoke/balance/perf NOT run at `02d7cb1`; clean-checkout evidence remains historical `5aa0160` (manifest follow-up `d070350`); **Windows runtime smoke NOT run locally**, hosted CI unverified; BALANCE-FIX-AI in progress (fresh 4× loop currently FAIL); PERF-4X residual 8p max ~1.2 ms over / cold prewarm 3.30 s; installer/code-signing deferred. |
| 2026-12-31 | `d3eca32` (docs sync; runtime/data through `66650da`; REPAIR-CANCEL `aa0a853`, codec `c3f45dc`, NET-PARITY `22ba546`, BALANCE-FIX-AI `66650da`) | 0.1.0 prototype | Final core/support docs truth sync after REPAIR-CANCEL/BALANCE-FIX-AI/NET-PARITY/scorecard Rev 61 (docs-only; no scripts/tests/data/lead/performance/balance-report files touched) | Targeted `SUITES="res://tests/unit/test_release_config.gd" timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd` → `SUITES: 11 tests, 0 failed` (all 11 PASS); `git diff --check` clean. Docs updated: README, GAME_DESIGN, TECHNICAL_DESIGN, NETWORKING, TESTING, KNOWN_LIMITATIONS, CHANGELOG, RELEASE_CHECKLIST, AGES_CONTRACT, BALANCE_AUDIT_CONTRACT, ASSET_CREDITS, CODEBASE_MAP warning, CONTRIBUTING, RELEASE (count/balance pointer), integration/balance_loop + aoe2_visual_layout age/balance notes. Counts from tree: 411 `.gd` scripts, 23 scenes, 216 `.tres`, 355 suites (217 unit + 138 integration), 44 InputMap / 42 managed / 38 network actions, 126 models; ages 312.5/327.5/381.25; scorecard Rev 61 40-cat 91.4/100 weighted 91.38. | **PASS** for docs/targeted release-config check only | Validator/full suite/network E2E/export/checksum/smoke/balance/perf NOT re-run in this docs-only pass (wave evidence: `repair_cancel_lifecycle.md`, `balance_fix_ai.md`, `network_parity.md`); clean-checkout evidence historical `5aa0160` not repeated at `d3eca32`; **Windows runtime smoke NOT run locally**, hosted CI unverified; balance PASS has AI `request_resign` concession caveat (all 5 finishes, not elimination; FFA/2v2 first-resign rule lead follow-up) and other 9 archetypes/transport/garrison/command-layer AI/all 22 tech end-to-end effects untested; fixture sweep queued; PERF-4X residual 8p max ~1.2 ms over / cold prewarm 3.30 s; installer/code-signing deferred. |

## Sign-off template (copy per release)

```text
Date:
Commit / tag:
Version / label:
Target platforms:
Clean checkout import/boot: PASS/FAIL (log path)
Content validator: PASS/FAIL (errors/warnings)
Targeted suites run: <names, counts>
Full suite (if release gate): Suites | Tests | Passed | Failed | RESULT (known failures listed)
Hygiene: PASS/FAIL
Release config suites: PASS/FAIL
export_all: PASS/FAIL (artifact names/bytes)
release_manifest + checksum verify: PASS/FAIL
release_smoke: PASS/FAIL (mode: full | SMOKE_REBUILD=0; log path)
Windows runtime smoke: PASS/FAIL/NOT RUN (host/reason; CI job result if run)
Network E2E: PASS/FAIL/NOT RUN (scripts)
Hosted CI run (ci.yml / release.yml): PASS/FAIL/NOT RUN (run URL)
Docs truth / ASSET_CREDITS / KNOWN_LIMITATIONS / CHANGELOG: reviewed (yes/no)
Signing/installer decision: recorded (yes/no)
Artifacts archived + checksums: (location)
Rollback target: (previous version/commit/location)
Exceptions/waivers:
Signed off by:
```
