# ADR 0005: Building roles and construction prerequisites

- **Status:** Accepted (phase 1 data/validator landed; phase 2 world/AI/HUD enforcement in progress)
- **Date:** 2026-12-27
- **Scope:** building content model, 34 building definitions, prerequisite graph validation, runtime/AI/UI enforcement
- **Related:** `AGENTS.md` §6, §9, §10, §12; `docs/BUILDING_ROLES_AND_PREREQUISITES.md`; `docs/BUILDING_ROLES_AND_PREREQUISITES_CONTRACT.md`; `docs/integration/building_prerequisites.md`; `docs/RTS_GAP_CHECKLIST.md` P0-01

## Context

Building data grew to 34 structures across four ages and four nations without a single statement of what each building is for or what must exist before it can be built. Several definitions overlapped (multiple drop-offs/healers), and nothing prevented a player or the AI from constructing late-tier buildings first. The UI needs to explain why a build tile is locked, the validator must catch broken graphs, and the rule must live on the server rather than in the HUD.

## Decision

### 1. Every building declares its role and hard prerequisites

- `BuildingDefinition` exports `role_summary` (distinct role text for docs/HUD) and `prerequisite_buildings: Array[StringName]` (direct completed buildings required). `validate()` rejects empty/duplicate/self prerequisites; `get_prerequisites()` / `has_prerequisites()` expose them.
- **Campfire is the only starter root** (settlement heart: workers, age advances, wood/stone/gold/food drop-off, destroyed = defeat). Every other directly buildable building requires at least one specific completed building (e.g., Archery Range/Stable ← Barracks; Blacksmith ← Resource Camp; Workshop ← Resource Camp + Barracks; Market/Dock ← Resource Camp; Tavern ← Market; Siege Foundry ← Workshop + Blacksmith; Command Post/Grand Armory ← Barracks + Blacksmith; University ← Market + Blacksmith; Monastery ← Healing Shrine; nation uniques ← Barracks/Healing Shrine/Hunting Lodge/Market).
- **Upgrade-only buildings** (Bazaar ← Market, Mill ← Farm, Guard Tower → Ballista Tower → Grand Bastion, Reinforced Wall → Great Wall, Shipyard ← Dock) are not directly buildable; they have empty prerequisites and are reached through the upgrade line. Distinctions fixed in data: Resource Camp accepts only wood/stone/gold; Monastery has `heal_per_second = 0` (Healing Shrine is the heal aura); food drop-offs are Campfire/Dock/Hunting Lodge/Mill/Market/Wardengrove Lodge.

### 2. Validation is registry-driven and data-only

- `SkirmishContentRegistry.get_building_prerequisite_errors()` + `ROOT_BUILDING_ID` validate the full graph: root existence, unknown prerequisite ids, cycles/unreachable buildings, upgrade-only vs direct-build consistency, duplicate ids/roles.
- `tools/content_validator.gd` surfaces `building_prerequisite` errors; `tests/unit/test_building_prerequisites.gd` asserts the 34-building graph and that no building can be built from nothing except Campfire.
- Phase 1 changed only data + domain/registry/validator/tests/docs; it preserved unit vision ranges, costs and existing upgrade lines.

### 3. Enforcement is server-authoritative and queried by AI/HUD

- Planned/contract phase 2 (tracked as P0-01, in progress at this ADR's date): only **owned, alive, completed** buildings by the same player count as prerequisites (sites, allies, enemy buildings, unfinished construction do not).
- `SkirmishWorld` exposes side-effect-free `can_build_building(player_id, building_id)` and `get_missing_prerequisites(player_id, building_id)`; `request_place_building` checks prerequisites **before** deducting cost and rejects with `missing_prerequisite` (or `not_buildable`/`missing_building` per contract) and spends nothing, emitting feedback naming the missing building.
- `SkirmishAiController._resolve_prerequisite_building()` already calls `get_missing_prerequisites` when available and plans prerequisite buildings first (recursively, definition order) so the AI never requests a locked building and keeps playing deterministically. The HUD command card queries the same world API to dim tiles and show the missing building; it never re-implements the graph.

## Consequences

- **Positive:** one graph for definition/docs/validator/AI/HUD/world; clear settlement progression; overlapping building roles removed; data-only balance edits.
- **Trade-offs / risks:** world/HUD/AI enforcement touches files owned by other in-flight agents (`skirmish_world.gd`, `skirmish_command_menu.gd`, `skirmish_ai_controller.gd`) and must be sequenced (see `docs/integration/rts_gap_notes.md`). Until phase 2 lands, the enforcement sentence in `docs/GAME_DESIGN.md`'s building section describes the target contract, not shipped behaviour — verify against `can_build_building` before claiming P0-01 complete.
