# Release Checklist — Bannerfall

Use this gate before tagging or distributing any build. Rules: `AGENTS.md` §0.2/§15.3 (targeted tests; rerun **only** the failing test/method), `docs/RELEASE.md` (policy/commands), `docs/KNOWN_LIMITATIONS.md` (accepted gaps). Record exact commands/results and exceptions in the sign-off log at the bottom.

Current version: **0.1.0** (`prototype`) · Engine: **Godot 4.8.stable.official.6b1d9928d** · Baseline checked: `f7dad3a` (2026-12-28; runtime/content same as `26a8a8f`). CI workflow: **none in repo at baseline** (TEST-CI workstream owns; see §11 below).

## 0. Release decision & scope freeze

- [ ] Release type/version chosen per `docs/RELEASE.md` §2 (prototype patch/minor; SemVer-style `MAJOR.MINOR.PATCH`, label `prototype`).
- [ ] Target platform(s) chosen from the matrix: **Linux x86_64 client/server** verified gate; **Windows x86_64** export-only preview unless a Windows runtime smoke has actually passed (§6); macOS/consoles explicitly out of scope unless presets/signing exist.
- [ ] Commit/tag identified (`git rev-parse HEAD`, clean `git status` for files that ship; unrelated concurrent worktrees/uncommitted agent artifacts not included). Stage explicit paths only; no `git add -A`.
- [ ] Scope freeze: no in-flight agent edits to shipped files (`scripts/`, `scenes/`, `data/`, `project.godot`, `export_presets.cfg`, `tools/`). Docs/release artifacts only after freeze if possible.

## 1. Version, build stamp & documentation truth

- [ ] Version bumped everywhere required: `project.godot` `config/version`; `export_presets.cfg` Windows `application/file_version` / `application/product_version`; `tests/unit/test_release_config.gd` `EXPECTED_VERSION`; `docs/RELEASE.md`; `README.md` status; `docs/CHANGELOG.md` entry.
- [ ] `BuildInfo.menu_version_text()` shows `PROTOTYPE · vX.Y.Z`; `BuildInfo.summary()` prints version/engine/commit; exported builds get `BANNERFALL_BUILD_COMMIT` at export and set it at runtime if the commit must show in deployed binaries (otherwise builds correctly report `dev`).
- [ ] Core docs match the tree: `README.md`, `docs/GAME_DESIGN.md`, `docs/TECHNICAL_DESIGN.md`, `docs/NETWORKING.md`, `docs/TESTING.md`, `docs/RELEASE.md`, `docs/KNOWN_LIMITATIONS.md`, `docs/CHANGELOG.md`, `docs/ASSET_CREDITS.md`. Counts match `data/` (baseline: 197 `.tres`; 68 units, 40 buildings incl. 4 gates, 20 techs, 4 ages, 16 abilities, 8 relics data-only, 7 worker specs, 4 nations, 7 heroes, 5 AI profiles, 9 weather/seasons, 5 events, 3 sites). Hero RPG/relics, attack-move/queue and other non-live features are described as not live. Scorecard pointer current (`docs/PROJECT_SCORECARD.md`, 28 categories).

## 2. Clean-checkout quickstart (fresh clone, no cache)

Verified 2026-12-28 for `f7dad3a` in `/tmp/opencode/docs_clean_checkout` (`docs/integration/release_docs_truth.md`):

```bash
rm -rf /tmp/opencode/release_clean && git clone /home/a/test/game /tmp/opencode/release_clean
cd /tmp/opencode/release_clean
GODOT="${GODOT_BIN:-/home/a/test/Godot_v4.8-stable_linux.x86_64}"
timeout 120 "$GODOT" --headless --path . --import                      # expect exit 0, no SCRIPT ERROR/ERROR/Parse/Compile/Failed lines
timeout 60  "$GODOT" --headless --path . --quit-after 30              # expect exit 0, 0 errors, only known 2-ObjectDB warning
"$GODOT" --path . -- --skirmish --nation=aurelith --enemy-nation=ironvale   # optional interactive boot
```

- [ ] Fresh clone contains no `.godot/` or `build/`; import recreates `.godot/` cleanly (exit 0).
- [ ] Headless menu boot exits 0 with no engine/script errors (known warning allowed; record it).
- [ ] README quick-start commands are copy-paste correct (paths, `GODOT_BIN`, `--skirmish`, dedicated server, gallery, export/smoke).
- [ ] No stray tracked cache/build files (`git status` clean; `.gitignore` covers `.godot/`, `build/`, `dist/`, `*.pck`, exported binary names, logs).

## 3. Static/content/test gates

- [ ] Import: `timeout 120 "$GODOT" --headless --path . --import` → exit 0, 0 script/parse errors.
- [ ] Content validator: `timeout 120 "$GODOT" --headless --path . --script res://tools/run_content_validation.gd` → `RESULT: PASSED (0 errors, 0 warnings)` (warnings triaged if nonzero).
- [ ] Changed areas: **targeted** suites via `SUITES="res://...,..." timeout <sec> "$GODOT" --headless --path . --script res://tests/run_suites.gd`. On failure, fix and rerun **only the failing test/method** (or single small suite); never rerun passing batches.
- [ ] Hygiene last (after code edits): `SUITES="res://tests/unit/test_code_hygiene.gd" ...` → 4/4 pass (typed/markers/size budget/discoverability). Any failure is owned/fixed or explicitly waived with owner note.
- [ ] Full suite (release gate only, not every edit): `timeout 600 "$GODOT" --headless --path . --script res://tests/run_tests.gd` — record exact `Suites | Tests | Passed | Failed | Assertions` and `RESULT:`. If a test fails, rerun **only that failing suite/test** after a fix; known in-flight/stale fixtures must be listed with file/test name in the sign-off log (do not claim full green if failures remain). Baseline caveat: scorecard #27 lists known stale fixtures (`test_auto_attack_world`, `test_skirmish_world`, `test_fog_exploration_world`, `test_skirmish_hud_resource_panel`, `test_skirmish_match`), heavy suites under ~280 s, no single-method runner filter yet.
- [ ] Balance loop freshness: if gameplay data changed since last complete loop (`docs/BALANCE_REPORT.md`/`BALANCE_LOOP.md`), rerun or record explicit deferral (scorecard #4).

## 4. Release config & scripts

- [ ] `SUITES="res://tests/unit/test_release_config.gd,res://tests/unit/test_main_menu.gd" ...` → all pass (`test_release_config` checks presets/filters/scripts/BuildInfo/.gitignore/README+RELEASE vocabulary).
- [ ] `bash -n tools/export_common.sh tools/export_linux.sh tools/export_windows.sh tools/export_dedicated_server.sh tools/export_all.sh tools/release_smoke.sh tools/start_dedicated_server.sh` → exit 0.
- [ ] `export_presets.cfg` has `Linux Client`, `Windows Client`, `Linux Dedicated Server`; exclusions `tests/*,docs/*,tools/*,source_archives/*,*.md,AGENTS.md,export_presets.cfg`; no PCK encryption/custom templates; dedicated preset has `custom_features="dedicated_server"`.
- [ ] Matching official templates installed: `~/.local/share/godot/export_templates/4.8.stable/version.txt` reads `4.8.stable` (4.1.3 directory is ignored). Missing templates exit code 3 with install help.

## 5. Builds

```bash
tools/export_all.sh                       # or export_linux/windows/dedicated_server.sh individually
file build/Bannerfall.x86_64 build/BannerfallServer.x86_64 build/Bannerfall.exe
```

- [ ] `tools/export_all.sh` (or selected targets) exits 0; logs in `build/logs/export_*.log` contain no engine/script errors.
- [ ] Artifacts exist and are non-empty: `build/Bannerfall.x86_64` (ELF x86_64, embedded PCK), `build/BannerfallServer.x86_64` (ELF x86_64), `build/Bannerfall.exe` (PE32+ x86-64 GUI, embedded PCK). Baseline sizes observed: 80.8 MB Linux client, 80.8 MB server, 109.3 MB Windows exe (sizes drift with code changes; record exact bytes).
- [ ] Exclusions spot-check if preset/exports changed: `tests/`, `docs/`, `tools/`, `AGENTS.md` absent from packaged binary strings; `data/`, scenes, scripts, cursor assets present.
- [ ] `build/` remains git-ignored (no binaries/PCK/logs staged).
- [ ] Windows metadata decision: `application/modify_resources=false` (no embedded icon/version resources, no rcedit) unless rcedit configured per `docs/RELEASE.md` §9.

## 6. Packaged smoke & runtime verification

```bash
tools/release_smoke.sh                    # full: re-export Linux client+server, then smoke
SMOKE_REBUILD=0 tools/release_smoke.sh    # only when build/ artifacts are known fresh for this commit
```

- [ ] `RELEASE SMOKE PASSED` (exit 0): exported Linux client main menu (`--quit-after 45`) and skirmish (`--quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale`) exit 0 with 0 errors; exported dedicated server publishes `ready port=<p> max_rooms=2`, logs `listening port=<p>`, stays alive until stopped, 0 errors.
- [ ] Known warning tolerated and counted: `WARNING: 2 ObjectDB instances were leaked at exit` (1 warning line per headless client boot; not a failure).
- [ ] If templates are missing, `tools/release_smoke.sh` fallback runs PCK/project checks and exits **3** — treat as **not** a packaged release pass; install 4.8.stable templates and rerun full smoke.
- [ ] Artifacts smoke-tested correspond to the commit being released (if `SMOKE_REBUILD=0` was used, confirm `build/` binaries are newer than or exported from the frozen commit; otherwise full re-export).
- [ ] **Windows runtime smoke:** **NOT RUN at baseline** — no Wine or Windows host on the Linux build machine. `build/Bannerfall.exe` is format-checked/presence-noted only. Before any public Windows distribution, run on a Windows 10/11 x86_64 host or Windows CI runner: `Bannerfall.exe --headless --quit-after 45` (menu), `Bannerfall.exe --headless --quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale`, and a dedicated-server connect/room smoke; record exact command/results. Until then label Windows **exported preview, runtime unverified**.
- [ ] Network E2E (for network-affecting releases or nightly gate): run `tests/multiplayer/run_dedicated_server_test.sh`, `run_dedicated_reconnect_test.sh`, `run_chat_network_test.sh`, `run_skirmish_room_test.sh`, `run_network_skirmish_match_test.sh`; record PASS/FAIL. 8-seat human soak remains manual/unverified.

## 7. Security & data hygiene

- [ ] No credentials/tokens/private server addresses/personal data in repo, logs, artifacts, or docs (reconnect tokens are runtime-only, memory-only).
- [ ] No new external asset/addon without `docs/ASSET_CREDITS.md` register entry + license record; current baseline has **no third-party assets** (procedural primitives + self-authored SVG cursors).
- [ ] `.github/` untouched unless changes belong to the TEST-CI workflow owner; no CI secrets committed.
- [ ] Networking threat model/limitations reviewed: LAN-appropriate only (no auth/encryption/matchmaking/NAT traversal; do not expose server UDP port to untrusted internet without firewall/VPN). No new client-trusted outcomes added (server authority preserved).

## 8. Backup & rollback readiness

- [ ] Release commit tagged (`vX.Y.Z-prototype` recommended; no tags existed at baseline) and pushed per repo policy (tagging/pushing requires owner action; this checklist does not itself commit/push).
- [ ] Artifacts + SHA256 checksums + logs archived outside the repo/artifact store (retain previous release set for rollback; `build/` is disposable and git-ignored).
- [ ] Rollback plan recorded: redeploy previous tagged commit/artifact set with matching Godot 4.8 templates; server rooms/tokens/chat are in-memory only (restart clears them); client settings live in local `user://settings.cfg`/`keybinds.cfg`/`onboarding.cfg` (no server DB migration needed).
- [ ] If a release is rolled back, record reason + commit in `docs/CHANGELOG.md`/sign-off log.

## 9. Platform matrix, installer/signing decision

- [ ] Matrix recorded: Linux client/server **verified** (export + headless smoke); Windows client **exported only / runtime NOT verified**; macOS **no preset, out of scope**; consoles **out of scope** (SDK/certification not planned for prototype).
- [ ] Packaging decision recorded in `docs/RELEASE.md` §9: **no installer, no code signing/notarization, no auto-updater, no crash reporter** for v0.1.0 prototype (explicit deferral). Revisit triggers: public Windows distribution (Windows smoke + Authenticode decision), macOS (preset + Developer ID/notarization), Linux packaging wrapper if needed.
- [ ] Windows icon/version metadata decision recorded (`modify_resources=false` baseline or rcedit configured).

## 10. Known limitations sign-off

- [ ] `docs/KNOWN_LIMITATIONS.md` reviewed and current: hero RPG/XP/levels + live relics NOT implemented; attack-move (`R`)/Shift queue/patrol/formations pending; cancel/refund/repair gaps; AI difficulty selector absent; balance rerun pending; network snapshot parity gaps and LAN-only security; performance 4p/8p budgets not yet re-verified (PERF-BASELINE in progress); CI absent; Windows runtime unverified; some stale test fixtures (TEST-CI in progress).
- [ ] Any new limitation introduced by this release is added to `docs/KNOWN_LIMITATIONS.md` and, if it affects a scorecard category, reported to the lead for `PROJECT_SCORECARD.md`/`NEXT_TODO.md` updates (lead-owned docs are not edited by release agents).
- [ ] Release notes / `docs/CHANGELOG.md` summarize the changes, verification evidence and known gaps for this version.

## 11. CI artifact recommendation (reference; do not edit `.github/` here)

No automated CI workflow exists at baseline `f7dad3a`; TEST-CI owns it. Recommended stages: (1) fast gate — import + validator + targeted/unit-fast selection + hygiene last; (2) network gate — 5 E2E shell runners; (3) release job — install 4.8.stable templates → `tools/export_all.sh` → `tools/release_smoke.sh` with `BANNERFALL_BUILD_COMMIT=<sha>` → publish `build/Bannerfall.x86_64`, `build/BannerfallServer.x86_64`, `build/Bannerfall.exe`, export/smoke logs, `SHA256SUMS`, commit/version stamp; retain last N release artifact sets; (4) future Windows runtime job on a Windows runner. See `docs/RELEASE.md` §11 for full details.

---

## Sign-off log

| Date | Commit | Version | Scope | Commands / evidence | Result | Gaps / notes |
|---|---|---|---|---|---|---|
| 2026-12-28 | `f7dad3a` (docs truth reset; runtime = `26a8a8f`) | 0.1.0 prototype | Docs truth reset + clean-checkout verification | Fresh clone `/tmp/opencode/docs_clean_checkout`: `--headless --path . --import` → exit 0, 0 error lines; `--headless --path . --quit-after 30` → exit 0, 0 errors, only 2-ObjectDB warning. Main repo: `SMOKE_REBUILD=0 tools/release_smoke.sh` → `RELEASE SMOKE PASSED` exit 0 (client menu 45f 0 err / 1 warning; client skirmish 180f 0 err / 1 warning; server ready `max_rooms=2` + listening port + alive, 0 err). Details: `docs/integration/release_docs_truth.md`. | **PASS** (import/boot/smoke/docs) | Full test suite not run in this docs pass; validator/targeted release suites not rerun here (previous records only); **Windows runtime smoke NOT run (no Wine)**; CI workflow absent; installer/signing out of scope; hero RPG/relics and command-layer gaps remain as listed in `KNOWN_LIMITATIONS.md`. |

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
release_smoke: PASS/FAIL (mode: full | SMOKE_REBUILD=0; log path)
Windows runtime smoke: PASS/FAIL/NOT RUN (host/reason)
Network E2E: PASS/FAIL/NOT RUN (scripts)
Docs truth / ASSET_CREDITS / KNOWN_LIMITATIONS / CHANGELOG: reviewed (yes/no)
Signing/installer decision: recorded (yes/no)
Artifacts archived + checksums: (location)
Rollback target: (previous version/commit/location)
Exceptions/waivers:
Signed off by:
```
