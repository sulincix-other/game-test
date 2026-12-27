# Maintainability & Readability Contract

User request (TR): "kod okunaklılığı ve sürdürülebilirliği düzelt ve düzenli tut."
→ Make the codebase readable and maintainable, and keep it tidy going forward. Guardrails are enforced by `tests/unit/test_code_hygiene.gd` (already landing): typed public functions, no `print()`/`breakpoint` debug leftovers, no TODO/FIXME/HACK markers, every script declares `class_name`/`extends`, and a hard size budget (`MAX_SCRIPT_LINES = 1000`, legacy oversized scripts grandfathered in `LEGACY_LARGE_SCRIPTS`).

## Current audit (lead, baseline)

- 82 scripts (`scripts/`): ~31.3k lines; 53 test files: ~21.5k lines. Public functions fully typed, zero `print()`/TODO markers, no function over 80 lines outside drawing/model builders — good baseline.
- Oversized scripts (>1000 lines, in `LEGACY_LARGE_SCRIPTS`): `skirmish_world.gd` 1890, `skirmish_hud.gd` 1690, `skirmish_hud_icons.gd` 1164, `character_model_factory.gd` 1232, `battlefield_vfx_controller.gd` 1156, `structure_model_factory.gd` 1151, `skirmish_match.gd` 1041, `roster_character_factory.gd` 1004. (Post-2026-12-27 duel removal: `main_menu.gd` dropped to 934 lines under the 1000-line budget and left the allowlist; `network_duel.gd` was deleted with the LAN duel mode.)
- Near budget / long functions: `map_generator.gd` 776, `valley_forests.gd` 901, `frontier_structure_factory.gd` 745, `frontier_structure_factory`/`naval_model_factory` builders 86–96 lines, `main_menu._attach_glyph` 169, `skirmish_hud_icons._draw_roster_unit` 166, `hero_status_panel._ensure_ui` 110, `skirmish_content_registry.get_age_validation_errors` 92, `main_menu.parse_launch_args` 92.
- Oversized tests: `test_skirmish_match.gd` 2499, `test_skirmish_world.gd` 2072, `test_skirmish_technology.gd` 928, `test_main_menu.gd` 914.

## Refactor rules (apply while feature passes are active vs after)

- Do NOT refactor files currently owned by an active feature agent; the lead sequences splits between passes once the owning agent reports.
- Behaviour-preserving only: no gameplay/balance/visual changes inside a refactor; keep every public method, signal, constant, node path and `.tres`/test contract stable; delegate from the facade to new modules instead of rewriting logic.
- One split per agent task; run `--import` + full suite (`tests/run_tests.gd`) after each; zero new warnings/errors; update `LEGACY_LARGE_SCRIPTS` in `test_code_hygiene.gd` as each script drops under 1000 lines (the allowlist must only shrink; remove an entry as soon as the file is ≤ 1000 lines) and adjust `MAX_SCRIPT_LINES` down later (target: scripts ≤ 700, tests ≤ 1000, then keep).
- Every new module gets a `##` class doc comment stating its single responsibility; layout order per AGENTS.md 5.2; typed params/returns/collections; no hidden scene-tree lookups; no duplicated constants (move shared helpers to a named utility instead of copy-paste).
- Long drawing/model-builder functions (>80 lines) get split into named sub-assembly helpers during their file's split (e.g., `_build_shield`, `_build_saddle`) for readability, not behavior change.
- Tests may be split by scenario into multiple `test_*.gd` files (same coverage, shared tiny helpers via fixtures/utilities if needed); do not delete assertions.

## Planned split map (owner after active passes)

1. **Core world** (`skirmish_world.gd` → façade + services under `scripts/application/services/world/`): placement validation/messages, income tick (gold+food), resource-node depletion/behaviour helpers, naval/dock spawn + water queries delegation, age/tech wrappers kept thin. Target ≤ ~600 lines in façade. Highest care; after frontier + roster wave 2 + stance/rally + spatial passes.
2. **HUD** (`skirmish_hud.gd` → façade + panel components/helpers in `scripts/presentation/skirmish/hud/`): resource bar, build bar, train/drill/specialize panel, selection card, worker panel, visibility/toggle; `skirmish_hud_icons.gd` → icon core/cache + `unit_icons.gd`, `building_icons.gd`, `resource_icons.gd`, `action_icons.gd`; split long draw funcs.
3. **Model factories**: shared primitive kit helper (or keep palette kit) + per-group builder modules; remove duplication between `character_model_factory.gd`/`roster_character_factory.gd`/`naval_model_factory.gd` and split `structure_model_factory.gd` (buildings/fortifications/resources/helpers); keep `PlaceholderModelFactory` public API intact; split >80-line builders into sub-assemblies.
4. **Match/menu**: `skirmish_match.gd` → façade + `skirmish_match_ui_wiring.gd`-style helpers (overlay/menu wiring, HUD binding); `main_menu.gd` → backdrop/sky/scenery draw helpers in separate files (`menu_art.gd` or inner-free helper scripts); `battlefield_vfx_controller.gd` → facade + effect modules (`vfx_projectiles.gd`, `vfx_bursts.gd`, `vfx_env.gd` etc.); `valley_forests.gd` → placement + builders helpers. (`network_duel.gd` was deleted on 2026-12-27 with the LAN duel mode; `dedicated_duel_client.gd` is the remaining duel composition root.)
5. **Tests**: split `test_skirmish_match.gd` (hud interaction / input & selection / overlays & restart) and `test_skirmish_world.gd` (economy & building / combat & orders / ages-tech wrappers) into focused files; keep all scenarios.
6. **Final sweep**: `LEGACY_LARGE_SCRIPTS` empty (or documented exceptions), `MAX_SCRIPT_LINES` lowered, hygiene test green, full suite + import + screenshots green.

## Ongoing hygiene habits (all agents)

- Prefer small, single-responsibility scripts; review signal > ~500 lines, hard cap 1000 enforced by test.
- When adding a feature to a grandfathered file, do not add another 100+ lines without considering a delegated module; new code should live in a new focused file when it has a distinct responsibility.
- Run the hygiene test (`res://tests/unit/test_code_hygiene.gd`) with the rest of the suite; fix violations in your own files before reporting.
