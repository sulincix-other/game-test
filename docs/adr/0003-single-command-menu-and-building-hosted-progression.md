# ADR 0003: Single contextual command menu and building-hosted progression

- **Status:** Accepted (core integrated; HUD/menu polish in progress)
- **Date:** 2026-12-27
- **Scope:** skirmish command UI, building-hosted research/age advances, worker drill/specialization, HUD show/hide + rally contract
- **Related:** `AGENTS.md` §3, §6, §9, §10, §12, §17; `docs/INTEGRATED_MENU_AND_BUILDING_PROGRESSION_CONTRACT.md`; `docs/HUD_CONTEXTUAL_LAYOUT_CONTRACT.md`; `docs/HUD_SHOW_HIDE_RALLY_CONTRACT.md`; `docs/BUILDING_PROGRESSION.md`; `docs/integration/progression_hosts.md`

## Context

The skirmish HUD originally exposed separate, scattered controls for training, research, worker actions and age advances. As content grew (68 units, 34 buildings, 20 technologies, 4 ages, 7 worker specializations), several problems appeared:

- Multiple overlapping panels covered the battlefield, required extra clicks, and did not adapt to what was selected.
- Research and age advances were not tied to concrete buildings, so the player could lose track of where to click and buildings had weak identity.
- `SkirmishWorld` already owned the authoritative rules; UI duplication of costs/prerequisites would risk drift and double validation.

## Decision

### 1. One contextual command menu per selection

- A single `SkirmishCommandMenu` + `SkirmishHud` command card renders the context of the current selection: own units show stance/worker/specialization actions; one own building shows its train/research/upgrade/age actions; build mode shows the build grid. HUD providers (`scripts/presentation/ui_providers/`) supply read-only view data from world getters.
- The menu never mutates domain state: button presses call the same `SkirmishWorld.request_*` APIs that input/mouse orders use, and disabled tiles show explicit reasons from world validation (cost, population, prerequisite, age lock, match state) instead of failing silently.
- The HUD can be hidden/shown (`toggle_hud`, `H`); selection-driven panels and the command card collapse to a minimal state rather than leaving invisible hot areas that swallow clicks.

### 2. Progression is hosted by buildings

- Every technology has a `required_building` host (`data/technologies/*.tres`); every age has `host_building_id` (`data/ages/*.tres`, all four hosted at the Campfire). `AgeService`/`TechnologyService` validate research against completed owned buildings.
- Worker drill/specialization actions are hosted by the Campfire/appropriate buildings (`SkirmishWorkerService` + `SkirmishCommandMenu`); building upgrades are hosted by the building itself.
- Progression state remains per-player in `SkirmishWorld`; buildings are the spatial/temporal gate (build → complete → research/advance), giving opponents meaningful targets and making the settlement layout matter.
- `SkirmishTechBonuses` applies researched effects to unit/building stats deterministically; saves-free tests step `advance(delta)` with injected time.

### 3. Data-driven mapping, no UI-side rules

- Host/requirements/names/icons live in `.tres` files and the content registry; the HUD formats strings via `SkirmishHudFormat` and reads icons via `SkirmishHudIcons`.
- Adding a technology or age only requires data + (optional) bonus mapping; the command menu discovers hosted actions from the registry. `docs/integration/progression_hosts.md` records the host remapping already applied (6 tech files changed, 14 already correct; all 4 ages at `building.campfire`).

## Consequences

- **Positive:** fewer panels, selection-driven discoverability, one validation path (world) for UI/AI/input, data-only content additions, testable via unit suites (`test_skirmish_technology`, `test_skirmish_ages`, `test_skirmish_tech_bonuses`, `test_skirmish_drill`, `test_skirmish_hud_contextual`, `test_integrated_command_menu`, `test_qa_hud_real_clicks`).
- **Trade-offs / risks:** the contextual menu depends on world queries returning consistent reasons; an empty/partial HUD node tree can fail match-start progression sync (seen during concurrent HUD 3e work — `SkirmishMatch._sync_progression` must tolerate missing optional nodes). Command-menu/rally visual polish (`HUD_SHOW_HIDE_RALLY_CONTRACT.md`) remains in progress; attack-move/Shift-queue entries in the same card are pending P0-03.
- **Superseded assumptions:** separate always-visible research/age panels and free-floating age buttons are intentionally not supported.

## Follow-up

- Finish the in-flight HUD 3e pass, then wire queued-order display/cancel (P0-03) into the same command card and rally marker feedback.
- Keep progression-host lookups in `SkirmishContentRegistry`/world APIs only; never duplicate host ids in HUD code.
