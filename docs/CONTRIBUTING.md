# Contributing — Bannerfall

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
- **Application** (`scripts/application/`): use cases, intent validation, rules orchestration. Gameplay authority belongs here (`HeroCommandService` for move/stop, `CombatService` for attack/chase/damage, `DuelMatchService` for 1v1 results, and the `DuelCommandEndpoint` intent interface).
- **Entities** (`scripts/entities/`): scene-bound adapters/builders connecting domain/application state to Godot nodes.
- **Presentation** (`scripts/presentation/`): camera, picking, selection presentation, input interpretation, HUD/feedback. Never owns gameplay outcomes; UI callbacks never contain game rules.
- **Infrastructure** (`scripts/networking/`): ENet transport boundary, dedicated server/rooms (`dedicated/*`, `DedicatedRoomClient`, `DedicatedConnectionState`), RPC validation/rate limiting (`DuelNetworkBridge`), wire snapshots (`DuelSnapshot`), client intent proxy (`NetworkClientCommandEndpoint`), and launch config. Keep all RPCs on the bridge/server node, never on gameplay services.
- **Content/data** (`data/`): immutable authored resources plus balance config and asset/license metadata.
- Use shared constants such as `scripts/core/collision_layers.gd` (`CollisionLayers.WORLD = 1 << 0`, `HEROES = 1 << 1`) instead of raw layer integers.
- Input is read through InputMap actions (`project.godot`), never hard-coded physical keys. World input uses `_unhandled_input` so UI clicks are excluded.

See `docs/TECHNICAL_DESIGN.md` for the concrete module map and `docs/DEDICATED_SERVER.md` / `docs/NETWORKING.md` for the dedicated-server online-rooms authority/RPC model and its limitations (the legacy listen-server protocol notes remain in `docs/NETWORKING.md` for the retained bridge helpers; its client entry was removed 2026-12-27). Do not put RPCs on arbitrary gameplay nodes.

## Content and data

- Custom `Resource` definitions (`HeroDefinition`, `MapDefinition`, future `UnitDefinition`, `BuildingDefinition`, etc.) are immutable during a match; runtime state (health, cooldown, orders, owner) belongs to runtime entities/state objects.
- Validate definitions on load; reject negative costs, invalid cooldowns, missing scenes, bad bounds, and duplicate IDs.
- Never let clients send arbitrary resource paths; server-side code resolves stable IDs against its trusted registry.

## Workflow and validation

During implementation: make the smallest coherent change, keep scripts focused and names explicit, use signals for decoupled communication, handle invalid input/missing nodes/races, and keep gameplay rules testable without a live renderer.

After implementation:

1. Run the import/parse check: `/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import`
2. Run the headless tests: `/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_tests.gd`
3. For multiplayer changes, run the dedicated-server ENet tests (`bash tests/multiplayer/run_dedicated_server_test.sh`, `run_dedicated_reconnect_test.sh`, and `run_chat_network_test.sh` when touching chat/rooms) in addition to the headless suite and relevant manual checks. (The former `run_duel_network_test.sh` LAN listen-server test was removed with the mode on 2026-12-27.)
4. Update docs when behavior, setup, controls, configuration, or architecture changes.

See `docs/TESTING.md` for coverage, manual checklists, and the full command list.

## Assets

- Prefer genuinely free assets with a compatible license; verify the exact asset's license before import.
- Record each external asset in `docs/ASSET_CREDITS.md` using the register template, and keep license files beside the asset package.
- If no suitable free asset exists, use a consistent primitive placeholder and keep gameplay independent of the model.
- Wrap imported models in scenes; do not modify vendor files in place.

## Documentation and ADRs

Update the relevant document in the same change when behavior or decisions change: `README.md`, `docs/GAME_DESIGN.md`, `docs/TECHNICAL_DESIGN.md`, `docs/NETWORKING.md`, `docs/TESTING.md`, `docs/ASSET_CREDITS.md`. When a deliberate design decision changes the baseline, update both `AGENTS.md` §1 and `docs/GAME_DESIGN.md`.

For a new subsystem or non-obvious trade-off, add an ADR under `docs/adr/` using the existing numbering (for example `0003-...md`). Keep ADRs short: context, decision, consequences/trade-offs, migration or revisit trigger, references. Existing ADRs: `docs/adr/0001-local-host-authority-and-procedural-test-map.md`, `docs/adr/0002-duel-combat-ai-and-listen-server-multiplayer.md`.

## Version control

- Git is used for source control; `.godot/` is ignored. Do not commit caches, exported builds, logs, credentials, API keys, private server addresses, or player personal data.
- Commit small, coherent changes with descriptive messages; use feature branches for substantial systems where practical.
- Do not overwrite user or concurrent work without inspecting `git diff`. Do not reset, force-push, or delete branches unless explicitly requested.
- For `.tscn`/`.tres` files, avoid unnecessary reordering or full-file rewrites; they create noisy diffs.

## Definition of done

A task is complete only when:

- [ ] Acceptance criteria are met and code follows naming/typing conventions.
- [ ] Responsibility sits in the correct layer, with gameplay authority on the authoritative side.
- [ ] External inputs are validated; no new magic numbers or duplicated rules were introduced without justification.
- [ ] Relevant tests were added/updated and run; project parses/imports cleanly.
- [ ] Relevant multiplayer behavior was tested (or explicitly marked untested).
- [ ] No unrelated files were changed; docs and asset licenses were updated where needed.
- [ ] Final report lists what changed, files touched, exact commands/tests run and results, tests not run and why, known limitations, and suggested next task.
