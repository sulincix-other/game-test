# ADR 0004: Match-start vision/fog of war and auto-attack options

- **Status:** Accepted (phase 1 pure modules/settings/presentation landed; phase 2 world/match wiring in progress)
- **Date:** 2026-12-27
- **Scope:** fog of war, shared team vision, visibility culling, auto-attack acquisition, persisted match-start options
- **Related:** `AGENTS.md` §7.1, §7.5, §8, §9, §12; `docs/VISION_FOG_AUTO_ATTACK.md`; `docs/VISION_FOG_AUTO_ATTACK_CONTRACT.md`; `docs/integration/vision_fog.md`; `docs/integration/match_start_settings.md`; `docs/RTS_GAP_CHECKLIST.md` P0-02

## Context

Skirmish combat previously assumed full map knowledge: every enemy was selectable/attackable and idle soldiers only reacted when explicitly ordered. For a competitive RTS, visibility must be server-owned (clients must not learn hidden enemy positions) and optional enough that legacy tests/behaviour remain deterministic. Auto-attack must be a rule, not an animation side effect. Both need player-facing toggles decided before a match, because toggling mid-match would change information rules mid-game.

## Decision

### 1. Visibility is a domain service with per-team grids

- `FogGrid` (pure domain, `scripts/domain/vision/fog_grid.gd`) stores unexplored/explored/visible cells per grid; `VisibilityService` (application) computes vision from living owned units/buildings' `vision_range` (data-driven) into per-viewer grids and answers `is_position_visible/explored`, `get_state_at(entity)`, `is_entity_visible(owner, target)`. Shared team vision for allied players is required by the roster contract §4 and is pending Agent W phase 2 (not implemented in `VisibilityService` yet).
- `SkirmishWorld` owns the service: `configure(..., match_options)` enables it; hidden enemies are excluded from direct attack/gather/ability targets and from AI/auto-attack candidate lists. Presentation (`FogOfWarController`, `VisibilityCullingController`, `SkirmishMinimap` fog texture, selection/order feedback) only renders what the world reports — it never decides visibility.
- Per contract, fog is not replicated as raw grids to opponents; for planned multiplayer rooms the server filters snapshots per viewer team (interest management).

### 2. Auto-attack is a deterministic acquisition rule

- `AutoAttackRules` (pure domain) defines planar distance, acquisition radius (unit vision range), leash (1.5× radius by default), candidate filters (alive, hostile, visible, targetable) and tie-breaks; `OrderRules` reuses the same helpers for attack-move.
- When `auto_attack_enabled` is on, `SkirmishWorld._tick_auto_attack` keeps idle combat units engaging the nearest valid visible enemy in vision and drops targets that die, become hidden or leave the leash anchored at acquisition; priests channeling conversion never auto-attack. Explicit player orders and stances retain priority; stances/retaliation (`CombatStance`, `StanceController`) remain a separate layer.

### 3. Options are persisted user settings read once at match start

- `GameSettings` persists booleans `auto_attack_enabled` (default true), `fog_of_war_enabled` (default true), `fog_start_explored` (default false); `get_match_options()` returns a sanitized snapshot for `SkirmishWorld.configure(map, nations, match_options)`.
- `SkirmishWorld` defaults all three options to **false** when no options are passed so legacy tests/world callers remain deterministic; `SkirmishMatch` is responsible for passing `GameSettings.get_match_options()` at start (P0-02 in progress). Changing settings never mutates a running match.

## Consequences

- **Positive:** one authority for visibility, reusable pure math for auto-attack and attack-move, toggles can be tested on/off, legacy behaviour reproducible with both off.
- **Trade-offs / risks:** `skirmish_world.gd` grows further; prefer small visibility/order adapters rather than more inline logic. Headless tests must pass explicit options for fog/auto-attack scenarios. Presentation fog/minimap must handle vision revision updates without per-frame full scans. Wiring pass-through and hidden-target rejection tests (`test_skirmish_fog_auto_attack.gd`) are required before P0-02 can be checked.
