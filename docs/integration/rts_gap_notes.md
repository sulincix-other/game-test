# RTS Gap Audit — Integration Notes for the Lead (overlap, owners, sequencing)

> Written by the RTS completeness auditor, phase 1 (read-only), 2026-12-27 ~19:35.
> Purpose: tell the lead which audit checklist items collide with in-flight agents/files,
> which items are safe to start immediately, and in what order to dispatch implementation
> batches. No code was changed in phase 1. See `docs/RTS_GAP_AUDIT.md` (evidence) and
> `docs/RTS_GAP_CHECKLIST.md` (P0/P1/P2 tasks + acceptance tests).

## 0. Snapshot caveat

The repo was under active concurrent edits during the audit (mtimes 19:17–19:31):
`skirmish_hud.gd`, `skirmish_command_menu.gd`, `skirmish_match.gd`, `skirmish_content_registry.gd`,
`building_definition.gd`, all 34 `data/buildings/*.tres`, `data/technologies/*.tres`,
`data/ages/*.tres`, building model factories, `skirmish_ai_controller.gd` tests, HUD tests.
The full suite ended **138 suites / 946 tests / 917 pass / 29 fail**; every failure maps to
those in-flight files (see audit §9). Do not treat the audit's "current" state as final for
those files — re-check mtimes and the full suite before dispatching work on them.

## 1. In-flight ownership / overlap map

| In-flight workstream | Files they own / touch | Overlaps audit items | Conflict risk & rule |
|---|---|---|---|
| **HUD pass 3e** (`skirmish_hud*`, `skirmish_command_menu.gd`, `skirmish_match.gd`, `scenes/ui/skirmish_hud.tscn`) | `skirmish_hud.gd` (2427 L+), `skirmish_command_menu.gd` (972 L), `skirmish_match.gd` HUD wiring, HUD tests | **P0-06, P1-10**, touches of P0-01/P0-02/P0-03 (HUD signals), P1-07/P1-08 | **Do not edit** these files while active. `skirmish_command_menu.gd` is at 972/1000 lines — any new tile/control must be split into a new helper script, not appended. `%SelectionChips` node was missing in `skirmish_hud.tscn` at 19:31 → cascade failures in all 17 `test_skirmish_match` tests. HUD phases call `_world_call` with fallback: new world APIs (prereq reasons, stances, queue, rally) should be exposed as read-only getters with safe defaults. |
| **Building-hosted progression** (`skirmish_world.gd`, tech/age data) | `skirmish_world.gd` (`can_advance_age`, `_tick_research`, `_tick_age_advance`, helpers), `data/technologies/*.tres`, `data/ages/*.tres`, `age_definition.gd`, `tools/content_validator.gd` | **P0-01** (prereqs), **P0-06**, P1-11 (validator), P0-02/P0-03 world hooks | `SkirmishMatch._sync_progression` at `skirmish_match.gd:1110` calls `.get(...)` on `AgeDefinition` (not a Dictionary) → engine error every frame; this is the top transient breakage. `skirmish_world.gd` is 3500+ lines / grandfathered; add narrow services or helpers instead of growing it. Progression host docs (`progression_hosts.md`, `BUILDING_PROGRESSION.md`) updated 19:31 — re-read before editing. |
| **Building roles & prerequisites (data/validator)** | `data/buildings/*.tres` (roles, prereq fields), `building_definition.gd`, `skirmish_content_registry.gd`, `tools/content_validator.gd`, role tests, `docs/BUILDING_ROLES_AND_PREREQUISITES_CONTRACT.md` | **P0-01** (phase 2 world/AI/HUD enforcement), P1-05 AI gating, P1-06 cancel/build | Contract phase 1 (data + definition) appears landed; phase 2 world/AI/HUD is the audit's P0-01. Coordinate: do not re-edit `.tres` or `building_definition.gd`; add world API `can_build_building`/`get_missing_prerequisites` once lead confirms role agent is done. Currently failing `test_building_definition_field_manifest` and `test_wave2_building_definitions_match_contract` — verify they turn green before layering enforcement. |
| **Building visuals / models wave 2** | `scripts/presentation/content/building_frontier_models_{a,c}.gd`, `building_wave2_models_{a,b}.gd`, `character_model_factory.gd`/`structure_model_factory.gd`, `content_gallery`, model tests | P2-07, part of **P0-06**, unrelated to domain work | **No domain overlap.** 4 model/gallery/footprint tests + resource node model test currently red (`test_content_models`, `test_food_resource`). Wait for visuals agent; do not edit model factories. |
| **Vision / Fog / Auto-attack** (`fog_*`, `visibility_*`, minimap, selection, input) | `fog_grid.gd`, `visibility_service.gd`, `fog_of_war_controller.gd`, `auto_attack_rules.gd`, `visibility_culling_controller.gd`, minimap fog cache (42 fog hits in `skirmish_minimap.gd`), selection/input/culling tests, `GameSettings` match options, `docs/VISION_FOG_AUTO_ATTACK_CONTRACT.md` | **P0-02** (phase 2 world+match), P0-03 (auto-attack vs stances/attack-move), P1-02 (stance), P1-05 (AI visibility/fairness), P0-05 (interest management uses vision) | Phase 1 presentation/pure services are landed (and healthy in full suite: `test_fog_grid`, `test_visibility_service`, `test_auto_attack_rules`, `test_fog_of_war_presentation`, `test_visibility_culling_runtime` passed). Phase 2 = `SkirmishWorld`/`SkirmishMatch` wiring: options from `get_match_options()` not passed (`world.configure(_map, nations)` 2-arg only), no visibility tick, no hidden-target rejection, no auto-attack in world. **This is the cleanest next big slice** but touches `skirmish_world.gd` + `skirmish_match.gd` in small hooks; coordinate with progression/HUD owners or land after P0-06. |
| **Settings** (`game_settings.gd`, `settings_overlay.gd`, `nation_select.gd`) | 11 keys (window/vsync/4 camera/HUD 3 booleans/start_hud), `get_match_options()`, Settings overlay Game tab MATCH RULES (3 toggles), Nation Select start-setting chips | P0-02 (consumer), P2-01/P2-02/P2-08 (future audio/rebind/a11y settings), P1-05 difficulty picker | Settings agent is stable/landed; edits are low-frequency. Adding keys later must update `KEYS`/`DEFAULT_VALUES`/`MATCH_OPTION_KEYS`/`is_toggle_key` + tests. Do not change match-option semantics mid-match. |
| **AI / field / expansion agents (earlier landed work)** | `skirmish_ai_controller.gd` (1510 L), field hooks, ship expansion, nation/age data | P1-05 (AI upgrade), P0-01 (AI prereq gating), P0-03 (AI queue/rally if any) | No active edits detected at snapshot beyond `skirmish_ai_controller.gd` mtime 19:17. AI field path exists but probe found AI never builds Field (threshold 110); `test_ai_reaches_feudal...` red due to progression host mismatch. Add AI improvements in helper scripts, not by growing the 1510-line controller. |
| **Dedicated server / duel networking** | `scripts/networking/dedicated/*`, `dedicated_room_client.gd`, `dedicated_server_bridge.gd`, `server_browser`, docs `DEDICATED_SERVER.md` | **P0-05** (new RTS rooms/protocol), P1-09 (hardening) | Duel-only server is stable. New skirmish networking should live in new files (`scripts/networking/skirmish/*`) and call into a headless room simulation; do not overload `DuelRoomSimulation` or `dedicated_server_bridge.gd` beyond mode dispatch. |
| **NEW 19:52 user request — Map sizes/players/teams/multiplayer** (`docs/MAP_SIZES_PLAYERS_TEAMS_MULTIPLAYER_CONTRACT.md`) | **Agent M phase 1 (active):** `map_size_preset.gd` (new), `match_roster.gd` (new), `map_definition.gd`, `map_generator.gd`, `test_valley_map.gd`, map/roster tests + docs. Later: **Agent W** phase 2 (`skirmish_world.gd` + `skirmish_ai_controller.gd` multi-player/teams), **Agent U** phase 3 (`match_setup_state.gd`, `nation_select.gd`, `skirmish_match.gd`, HUD after HUD 3e), **Agent N** phase 4 (lobby/registry/bridge/server/dedicated skirmish rooms) | **P0-05** (authoritative RTS multiplayer now delivered via Agent N dedicated skirmish rooms — **coordinate, do not duplicate; keep P0-05 open with note pointing to contract §6 until it lands**), P0-03 (spawn offsets/rally around N spawns), P0-04 (team/FFA victory + elimination), P1-05 (one AI controller per AI slot, hostility), P1-08 (teams/result), P1-09 (teams/8-slot capacity, reconnect), P0-02/P1-07 (shared allied vision, minimap team colors), P1-10 (lobby/offline size/player/team/seed UI) | **Do not edit Agent M's map/roster files** (`map_*`, `match_roster*`, `test_valley_map.gd`). `skirmish_world.gd` edit queue is now **Agent V → Agent B → Agent M → lead** (plus Agent W phase 2 after M phase 1); no auditor edits to it until lead go-ahead. Agent N owns lobby/server/networking files now. Offline UI `nation_select.gd`/`skirmish_match.gd` waits for HUD 3e and Agent V phase 2. P0-05 checklist item must not be implemented separately in `scripts/networking/skirmish/*` — reference contract §6 (Agent N) and verify its acceptance criteria there. Team semantics: ids 1..8 = slot+1, same team = allied (no friendly fire/auto-attack/attack/conversion, shared vision), last team standing wins; legacy 2p must stay byte-identical in behavior. |

## 2. Not overlapping anyone (safe to start after lead go-ahead)

These touch little or no in-flight-owned code and can be dispatched in parallel if needed:

- **P0-04 Territory capture + score/timer victory** — mostly new domain/service files + map
  site placement + HUD provider (coordinate result overlay with HUD owner or defer overlay
  text until HUD lands). Avoid editing `skirmish_hud.gd` directly at first: expose world
  signals/read-only providers and add HUD in a follow-up small patch after P0-06.
- **P1-06 Worker repair + cancel/refund** — `skirmish_worker_service.gd`, small world methods,
  building/unit entities (not in active HUD edit path); sequence after P0-01 world API merge.
- **P1-07 Control groups / idle-worker cycle / alerts** — mostly input/selection/minimap + tiny
  HUD/world hooks; wait for HUD 3e to settle, then add via new HUD helper scripts.
- **P1-05 AI upgrade** — self-contained in `scripts/ai/` + profile data + Nation Select
  difficulty option (settings/nation_select currently stable); depends on P0-01 prereq API
  and optionally P1-01 counter data.
- **P1-11 Validator coverage** — `tools/content_validator.gd` may be touched by building-role
  progression agent; check mtime/stale first. Ability/relic/weather/event/hero/map validators
  are additive and low conflict if role validator changes are already merged.
- **P0-07 Core docs truth reset** — docs-only, but do near end of P0 so counts/status are final;
  coordinate with lead so other agents don't overwrite the same docs.

## 3. Hard ordering constraints (why first slices are what they are)

1. **P0-06 first.** 29 red tests + runtime error every frame in `SkirmishMatch._sync_progression`
   mask everything else and make new failures ambiguous. Lead should collect in-flight agents'
   hand-offs (HUD 3e, progression hosts, building roles/visuals), verify mtimes stale ≥8 min,
   re-run import + validator + full suite. Only then dispatch new edits on shared files.
2. **P0-01 + P0-02 next (wire already-landed contracts).** Both are phase-2 integrations with
   existing tests on both sides and clear contracts. They touch `skirmish_world.gd` + AI/HUD
   lightly; do them one at a time (not concurrent edits on `skirmish_world.gd`) and use narrow
   services/adapters so the 3500-line facade doesn't grow.
3. **P0-03 command layer** builds on P0-02 (vision-aware auto-attack/attack-move) and shares
   queue/rally concepts with P1-02; world API first, input/HUD wiring second.
4. **P1-01 combat tactics** should precede serious AI counter work (P1-05) and hero combat
   (P1-03) so damage/counter numbers are single-source. Compare legacy flat damage vs
   `damage_matrix` expectations on existing test fixtures before switching; keep a
   data-driven baseline to avoid surprise regressions.
5. **P1-02 stance/formations** shares order-queue/rally plumbing with P0-03; implement stance
   controller + auto-attack semantics together so there is one acquisition rule set.
6. **P1-03 hero** after damage pipeline + command protocol fields; first slice = 1 hero + 2–3
   abilities, HUD panel as its own script.
7. **P0-04 victory** can proceed in parallel with P0-01/02 (new files), but its HUD panel must
   land after P0-06 HUD stabilization. Its result reasons should be finalized before P1-08.
8. **P0-05 authoritative RTS multiplayer** is now delivered through the 19:52 contract
   (`docs/MAP_SIZES_PLAYERS_TEAMS_MULTIPLAYER_CONTRACT.md` §6, **Agent N** dedicated
   skirmish rooms: `SkirmishRoomSimulation`, host lobby AI/team/map-size/seed controls,
   2 humans + 1 AI E2E). Sequence: Agent M phase 1 (map/roster model) → Agent W phase 2
   (multi-player/team world + AI) → Agent U phase 3 (offline UI + `SkirmishMatch` roster
   consumption) → Agent N phase 4 (lobby + skirmish rooms + network client mirror).
   **Do not duplicate** with a separate `scripts/networking/skirmish/*` effort; keep
   checklist P0-05 open pointing to contract §6 until Agent N lands and its acceptance tests
   (plus the audit's forged-owner/duplicate-request/multi-client requirements) are verified.
9. **P1-09 multiplayer hardening** follows Agent N's phase 4 MVP and the audit's
   hardening criteria (teams/FFA up to 4–8, reconnect policy, fog-respecting interest
   management, per-peer rate limits, export preset).
10. **P0-07 docs + P1-12 doc sync** after the P0 features are merged (truth reset), then
    incrementally per P1 slice.

## 4. Recommended batch plan for the lead

| Batch | Items | Why together / notes |
|---|---|---|
| **0 — Hand-off gate** | P0-06, then P0-01, P0-02 (sequential on `skirmish_world.gd`) | Restore green baseline, finish contracts already in flight. Verify with full suite + validator. |
| **1 — RTS command + tactics vertical slice** | P0-03 (+ P1-02 stance/formation core), P1-01, P1-06 | World/API + input/HUD minimal; makes skirmish feel like an RTS (attack-move, queue, rally, stances, counters, repair/cancel). |
| **2 — Objective + hero slice** | P0-04, P1-03, P1-08 (match flow) | Territory/timer/score + one hero/abilities + countdown/resign/rematch/result stats. HUD panels as separate scripts after P0-06. |
| **3 — AI + world depth** | P1-05, P1-04, P1-07, P1-11 | Smarter opponent, weather/events/trade/diplomacy, selection QoL, validator/map/seed/balance. |
| **4 — Multiplayer** | P0-05, then P1-09 | Authoritative 2-client RTS MVP first; then teams/reconnect/interest/export. |
| **5 — Close-out** | P0-07, P1-10, P1-12, then P2 items by priority | Docs truth reset + HUD surfaces + tests/docs sync; P2 as capacity allows. |

## 5. Working agreement for later implementation phases

- **Shared-file gate:** before editing a file owned/touched by another agent, check
  `stat -c '%y' <file>`; require ≥ 8 minutes stale and re-read; otherwise wait for lead
  go-ahead. Re-read `docs/integration/LEAD_CHECKLIST.md` at the start of every batch.
- **No cross-owner edits:** don't touch `.tres` building/tech/age data or HUD 3e layout files
  for domain wiring; consume their public fields/getters instead.
- **World facade discipline:** `skirmish_world.gd` is 3500+ L / grandfathered. New mechanics
  get a small domain/service/helper file + thin typed calls; never grow HUD/menu/command code
  past 1000 lines (new scripts ≤ 1000; `skirmish_command_menu.gd` at 972 must be split before
  adding tiles).
- **Test commands:** targeted
  `SUITES="res://tests/unit/x.gd,..." timeout 240 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd`;
  full `res://tests/run_tests.gd`; validator `res://tools/run_content_validation.gd`; import
  `--headless --import`. Run hygiene suite last; write/edit chunks < 6k chars; no
  `print(`/TODO/FIXME/HACK in `res://scripts|tests`.
- **No fake completion:** red suite failures in in-flight areas must be re-run and reported
  explicitly; don't claim a checklist item done until its acceptance criteria + tests pass.
- **Out of scope reminders:** everything in `RTS_GAP_CHECKLIST.md` "Not doing" (campaign,
  12+ players, 1000×1000 world, living resources/firefighting, Yin/Yang, Wonder/influence/
  stealth forests, garrisoning, lockstep/rollback) must not creep into slices.
