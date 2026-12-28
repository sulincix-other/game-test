# Contributing — Wars of Zurna

`AGENTS.md` is the project-wide source of truth for engineering rules, design baseline, and milestones (precedence order in `AGENTS.md` §23). This document is the practical contributor guide. If anything here conflicts with `AGENTS.md`, `AGENTS.md` wins.

## Before you start

Read the relevant scenes, scripts, resources, and project settings before editing. Do not assume the repository is empty or that an existing convention does not matter.

For every task:

1. Restate the requested behavior as concrete acceptance criteria.
2. Inspect the current structure and reuse existing systems where they already solve part of the problem.
3. Identify the authoritative owner of the feature (client presentation, application service, domain rules, or shared data).
4. Identify network messages, validation rules, persistence implications, and failure cases (even if networking lands later).
5. Identify tests to add or update.

## Non-negotiable rules

- **Server authority is mandatory.** Gameplay truth (movement, combat, health, cooldowns, resources, construction, production, orders, territory, timer, victory) is validated and owned by the authoritative side. A client requests actions; it never declares outcomes. Never trust client-supplied health, damage, resources, cooldowns, ownership, production completion, positions, or results.
- **Separate simulation from presentation.** Domain/application rules must not depend on UI, camera, audio, animation, particles, or client-only effects.
- **Do not fake completion.** Only claim a feature is tested if you ran the relevant check; state clearly what was not run.
- **Keep it data-driven.** Stats, costs, timings, and balance live in `Resource` definitions under `data/`, not duplicated magic numbers in scripts. Use stable IDs (`hero.knight`, `building.barracks`); never display names.
- **Small, coherent changes.** One vertical slice at a time. Preserve working architecture; avoid broad refactors unless requested or technically necessary.
- **No casual dependencies or unlicensed assets.** Prefer Godot built-ins. External assets require license verification and a register entry (see `docs/ASSET_CREDITS.md`).
- **Keep the project runnable.** After any change, run the relevant parse/import and test checks and fix errors you introduced.

## Coding standards (GDScript)

- Typed GDScript everywhere practical: public APIs, exports, important locals, collections, signals, and return values. Avoid untyped `Variant` propagation.
- Naming: `snake_case` files/variables/functions, `PascalCase` classes, `UPPER_SNAKE_CASE` constants, event-like signals (`health_changed`, `unit_died`), clear node names. No vague names (`data`, `thing`, `manager2`, `do_action`, `temp`).
- Script layout order: `class_name` (when useful), `extends`, `@tool` only if truly needed, signals, enums, constants, exported properties, public properties, private state, lifecycle methods, public API, private helpers.
- Functions do one coherent thing; use guard clauses for invalid states; avoid deeply nested conditionals and long parameter lists (use a typed request object).
- Comments explain **why**, constraints, non-obvious behavior, and security/networking requirements — not obvious code. Use doc comments for public service APIs.
- Validate external input at boundaries; use explicit error results/signals for expected failures; log unexpected failures with context; never silently swallow errors or spam per-frame logs.
- No hidden scene-tree lookups or hard-coded node paths across unrelated systems; prefer composition and signals.
- Do not build speculative frameworks for one use case; introduce a narrow service only when it has a clear responsibility.

## Architecture and layers

```text
Presentation  →  Application  →  Domain
```

- **Domain** (`scripts/domain/`): pure, testable rules and definitions. No scene, UI, camera, audio, or concrete network dependencies.
- **Application** (`scripts/application/services/`): use cases, intent validation, rules orchestration. Gameplay authority belongs here (`SkirmishWorld` for local skirmish, worker/production/tech/age/combat/territory/hero-skill/visibility services). Networked skirmish authority lives in the server-side `SkirmishRoomSimulation` driving the same `SkirmishWorld`. Wars of Zurna 1.0.0 is a **Skirmish-only product**; legacy 1v1 duel code/scenes/UI/tests are removed in the 1.0.0 productization wave.
- **Entities** (`scripts/entities/`): scene-bound adapters/builders connecting domain/application state to Godot nodes.
- **Presentation** (`scripts/presentation/`): camera, picking, selection presentation, input interpretation, HUD/feedback. Never owns gameplay outcomes; UI callbacks never contain game rules. Local skirmish and networked skirmish share `scenes/ui/skirmish_hud.tscn` (`SkirmishHud`).
- **Infrastructure** (`scripts/infrastructure/`): `GameSettings`, `KeyBindingService`, `AudioSettingsApplier`, `MatchSetupState`, `BuildInfo`.
- **Networking** (`scripts/networking/`, `networking/dedicated/`, `networking/skirmish/`): ENet transport boundary, dedicated server/rooms (`DedicatedServer`, `RoomRegistry`, `SkirmishRoomSimulation`, ops/audit/log helpers), RPC validation/rate limiting (`DedicatedServerBridge`, `SkirmishBridgeSanitizer`, `BridgeTransportGuard`), wire/snapshots (`SkirmishWire`, `SkirmishWireDetails`, `SkirmishSnapshot`), client mirrors (`SkirmishRoomClient`, `DedicatedRoomClient`), reconnect/chat helpers. Keep all RPCs on the bridge/server node, never on gameplay services.
- **Content/data** (`data/`): immutable authored resources plus balance config and asset/license metadata.
- Use shared constants such as `scripts/core/collision_layers.gd` (`CollisionLayers.WORLD = 1 << 0`, `HEROES = 1 << 1`) instead of raw layer integers.
- Input is read through InputMap actions (`project.godot`: **44 entries = 42 managed/rebindable game actions + built-in `ui_accept`/`ui_cancel`**), never hard-coded physical keys. World input uses `_unhandled_input` so UI clicks are excluded. New actions must be added to `KeyBindingService` so Settings → Controls can rebind them (current managed actions include `attack_move`, `patrol`, `queue_order`).

See `docs/TECHNICAL_DESIGN.md` for the concrete module map and `docs/NETWORKING.md` / `docs/DEDICATED_SERVER.md` for the dedicated-server and room authority/RPC models and limitations. Do not put RPCs on arbitrary gameplay nodes.

## Content and data

- Custom `Resource` definitions (`UnitDefinition`, `BuildingDefinition`, `HeroDefinition`, `AbilityDefinition`, `RelicDefinition`, `WorkerSpecializationDefinition`, `NationDefinition`, `AiProfileDefinition`, `WeatherDefinition`, `MapEventDefinition`, `CaptureSiteDefinition`, `MapDefinition`, `MapArchetypeConfig`, `AgeDefinition`, `TechnologyDefinition`, etc.) are immutable during a match; runtime state (health, cooldown, orders, owner) belongs to runtime entities/state objects. Counts at committed baseline HEAD `b9aa354` (before legacy-duel deletion; see `KNOWN_LIMITATIONS.md`): **216 `.tres` files** (69 units, 46 buildings = 40 base incl. 4 gates + 6 tier variants, 22 techs, 4 ages, 16 abilities, 8 relics, 7 worker specs, 4 nations, 7 heroes, 5 AI profiles, 9 weather/seasons, 5 events, 3 sites, 1 authored map, 10 map archetype configs), **419 `.gd` scripts**, 23 scenes, 126 procedural models; network allowlist **38 actions**; rubric 40 categories (Rev 67, 1.0.0 release, 92.8/100 weighted 92.75). Final script/suite counts are finalized at the 1.0.0 release commit after legacy-duel removal.
- Validate definitions on load; reject negative costs, invalid cooldowns, missing scenes, bad bounds, and duplicate IDs.
- Never let clients send arbitrary resource paths; server-side code resolves stable IDs against its trusted registry.

## Workflow and validation

During implementation: make the smallest coherent change, keep scripts focused and names explicit, use signals for decoupled communication, handle invalid input/missing nodes/races, and keep gameplay rules testable without a live renderer.

After implementation:

1. Run the import/parse check: `/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import`
2. Run **targeted** tests for what you changed with `SUITES="res://tests/unit/test_x.gd,..." godot --headless --path . --script res://tests/run_suites.gd` (or `bash tools/run_fast_checks.sh`, or the relevant E2E shell runner). **Rerun only the failing test / test method** via `TEST_FILTER="method_name"` (or the single small suite when unavoidable) after a fix; never rerun the whole batch or already-passing suites. The full test suite (`res://tests/run_tests.gd`, **366 suites** at committed baseline `b9aa354`: 223 unit + 143 integration, before legacy-duel deletion) is a release gate, not an every-edit check; full-suite green at HEAD is not currently demonstrated—report exact observed counts and finalize counts after the duel-removal wave.
3. Run the content validator when touching `data/`/definitions: `godot --headless --path . --script res://tools/run_content_validation.gd`.
4. Run `tests/unit/test_code_hygiene.gd` last after code edits.
5. For multiplayer changes, run the relevant dedicated-server ENet tests (`bash tests/multiplayer/run_dedicated_server_test.sh`, `run_dedicated_reconnect_test.sh`, `run_chat_network_test.sh`, `run_skirmish_room_test.sh`, `run_network_skirmish_match_test.sh`) in addition to targeted headless suites and relevant manual checks.
6. For release/build/preset/script changes, run `tools/export_all.sh`, `tools/release_manifest.sh`, `(cd build && sha256sum -c release/SHA256SUMS)`, `SMOKE_REBUILD=0 tools/release_smoke.sh` (or full `tools/release_smoke.sh` when re-exporting) and the targeted `test_release_config.gd` suite; see `docs/RELEASE_CHECKLIST.md`.
7. Update docs when behavior, setup, controls, configuration, or architecture changes (README, GAME_DESIGN, TECHNICAL_DESIGN, NETWORKING, TESTING, RELEASE, RELEASE_ARTIFACTS, KNOWN_LIMITATIONS, CHANGELOG, ASSET_CREDITS as applicable).

See `docs/TESTING.md` for coverage, manual checklists, and the full command list. Do not assume the full suite is green; report exact counts and known in-flight failures honestly.

## Assets

- Prefer genuinely free assets with a compatible license; verify the exact asset's license before import.
- Record each external asset in `docs/ASSET_CREDITS.md` using the register template, and keep license files beside the asset package.
- Current repository has **no third-party assets**: geometry/materials/audio are procedural in-project and `assets/` holds only self-authored SVG cursor icons (`assets/ui/cursors/`). Any new external asset must add a register entry + license record in the same change.
- If no suitable free asset exists, use a consistent primitive placeholder and keep gameplay independent of the model.
- Wrap imported models in scenes; do not modify vendor files in place.

## Documentation and ADRs

Update the relevant document in the same change when behavior or decisions change: `README.md`, `docs/GAME_DESIGN.md`, `docs/TECHNICAL_DESIGN.md`, `docs/NETWORKING.md`, `docs/TESTING.md`, `docs/RELEASE.md`, `docs/RELEASE_ARTIFACTS.md`, `docs/RELEASE_CHECKLIST.md`, `docs/RELEASE_NOTES_1.0.0.md`, `docs/KNOWN_LIMITATIONS.md`, `docs/CHANGELOG.md`, `docs/ASSET_CREDITS.md` (product docs synced for 1.0.0 at committed baseline `b9aa354`; `docs/CODEBASE_MAP.md` is a stale 2026-12-27 inventory; some historical `NETWORKING.md`/`TESTING.md`/integration lines lag newer commits — see `KNOWN_LIMITATIONS.md`). When a deliberate design decision changes the baseline, update both `AGENTS.md` §1 and `docs/GAME_DESIGN.md`. Keep claims truthful against the live tree: counts must match `data/`, and features that exist only as data/pure modules belong under "not live yet". Do not claim tests passed without running them; do not claim active uncommitted worktree work (AI/UI waves) as part of the release.

For a new subsystem or non-obvious trade-off, add an ADR under `docs/adr/` using the existing numbering. Keep ADRs short: context, decision, consequences/trade-offs, migration or revisit trigger, references. Existing ADRs: `0001-local-host-authority-and-procedural-test-map.md`, `0002-duel-combat-ai-and-listen-server-multiplayer.md`, `0003-single-command-menu-and-building-hosted-progression.md`, `0004-vision-fog-and-auto-attack.md`, `0005-building-roles-and-prerequisites.md`, `0006-map-sizes-rosters-and-lobby.md`.

## Release/versioning and CI

- Versioning, build stamp and packaging policy live in `docs/RELEASE.md`; release gates in `docs/RELEASE_CHECKLIST.md`; artifact manifest/CI release pipeline in `docs/RELEASE_ARTIFACTS.md`; release summary in `docs/RELEASE_NOTES_1.0.0.md`; history in `docs/CHANGELOG.md` (Keep a Changelog-style + SemVer `MAJOR.MINOR.PATCH`, current 1.0.0 product release label `release`). Version bumps update `project.godot` `config/version` + description, `export_presets.cfg` Windows versions, `scripts/infrastructure/build_info.gd` label/docs if channel changes, `scenes/menus/main_menu.tscn` fallback version/subtitle, `tests/unit/test_release_config.gd` `EXPECTED_VERSION`, `docs/RELEASE.md`, `docs/RELEASE_ARTIFACTS.md`, `docs/RELEASE_NOTES_<version>.md`, `README.md`, `docs/KNOWN_LIMITATIONS.md`, `docs/CHANGELOG.md`, and `docs/RELEASE_CHECKLIST.md` sign-off. Release gate: targeted tests, validator/hygiene, export/manifest/checksum/smoke per checklist; no git tag is created by agents (`v1.0.0` recommended owner action).
- CI workflows: `.github/workflows/ci.yml` (fast gate via `tools/run_fast_checks.sh` on push/PR/dispatch + manual Linux release-smoke job) and `.github/workflows/release.yml` (dispatch or `v*` tag: Linux/Windows/server export artifacts + checksums/manifest + packaged Linux/server smoke + advisory `windows-latest` runtime smoke). Both are release-engineering files; hosted GitHub runs are not yet verified in repo records. Keep `release.yml` commands aligned with the real scripts and update `docs/RELEASE_ARTIFACTS.md` when changing artifacts.

## Version control

- Git is used for source control; `.godot/` and `build/` are ignored. Do not commit caches, exported builds, logs, credentials, API keys, private server addresses, or player personal data.
- Commit small, coherent changes with descriptive messages; use feature branches for substantial systems where practical. Stage explicit paths (avoid `git add -A` while other agents are active).
- Do not overwrite user or concurrent work without inspecting `git diff`. Do not reset, force-push, or delete branches unless explicitly requested.
- For `.tscn`/`.tres` files, avoid unnecessary reordering or full-file rewrites; they create noisy diffs. Do not commit generated `.uid` sidecars unless they belong to your own new files.

## Definition of done

A task is complete only when:

- [ ] Acceptance criteria are met and code follows naming/typing conventions.
- [ ] Responsibility sits in the correct layer, with gameplay authority on the authoritative side.
- [ ] External inputs are validated; no new magic numbers or duplicated rules were introduced without justification.
- [ ] Relevant tests were added/updated and run; project parses/imports cleanly.
- [ ] Relevant multiplayer behavior was tested (or explicitly marked untested).
- [ ] No unrelated files were changed; docs and asset licenses were updated where needed.
- [ ] Final report lists what changed, files touched, exact commands/tests run and results, tests not run and why, known limitations, and suggested next task.
