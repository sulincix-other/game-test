# Wars of Zurna — Feature Addition Research (2026-12-29)

User request (TR): "bu oyuna neler eklenebilir veya neler eklense güzel olur araştır ve ekle. oyunun
dengesini veya yapısal bütünlüğünü bozma veya tekrara düşme."

## Method & sources

- **Internal audit:** 28-category scorecard (`docs/PROJECT_SCORECARD.md`, Rev 42 = 86.6/100), gap
  checklists, known-limitations list and per-category evidence. Current content is already broad:
  69 units, 46 buildings (incl. 12 wall/gate/tier variants), 4 ages, 22 technologies, 4 nations,
  7 heroes, 16 abilities, 8 live relics, 5 AI profiles, 9 weather/5 event data, 5→10 map archetypes
  (configurable base in flight), 29 network commands, 41 rebindable actions.
- **External design scan (RTS / hybrid RTS, 2025–2026):** recurring lessons from hybrid-game and RTS
  design write-ups: polish the core loop's sensory/readability layer, onboard players with small
  achievable goals, support accessible input/display, and add command *depth* instead of raw content
  volume. Hybrid successes keep the core loop front and centre; feature sprawl dilutes it.
- **Constraints applied:** server authority, data-driven content, no new paid/restricted assets, no
  balance-altering passives/units without a designed counter, no second game mode (Skirmish-only user
  rule), no duplicate systems (reuse Help/Inspect/HUD/Result/accessibility settings).

## Selection criteria

1. Fills the lowest-scoring categories first (Accessibility 68, Controls 78, AI 79, Onboarding 84).
2. Adds a distinct *layer* of play/usability, not another near-duplicate unit/building.
3. Zero or controlled balance impact; server-authoritative and testable; works on the shared HUD.
4. Coherent with Wars of Zurna's hybrid RTS + hero-action + low-poly golden-hour identity.

## Implemented / in-flight additions from this research

| Addition | Category impact | Why it is valuable | Not repetitive because |
|---|---|---|---|
| **Interactive guided first-match tutorial** (`GUIDED-TUTORIAL`) | Onboarding & help ↑ | Teaches the real loop (select Worker → gather → build → Barracks tiers → train → hero skill → capture/win) with live check-off steps adapting to heroes/territory options | Replaces/supplements static help & pill hints with state-driven coaching; no rewards, no balance change |
| **Accessibility world cues + gamepad navigation + text/contrast coverage** (`ACCESSIBILITY-WORLD-GAMEPAD`) | Accessibility & settings 68↑, Menus/UI ↑ | Colorblind-safe team palette + shape cues on units/buildings/selection/validity/minimap, controller focus navigation across every menu/overlay, text-size/contrast audit at 1600×900 & 1280×720 | Builds on existing 21 settings keys/rebinding instead of duplicating them; pure presentation/input |
| **Map count 5→10 + configurable archetype base + 3D bird's-eye picker + spaced Claim Spire sites** (MAP-ISLAND-EXPAND, MAP-PREVIEW-3D, MAP-ARCHETYPES-CONFIG in flight) | Map/environment, UI, Visual | Variation without new mechanics: data-driven `MapArchetypeConfig` base, size-based big islands, open-space guarantees, real 3D diorama selection, distant capture sites with landmark building | Reuses existing generator/open-space/validator/capture rules; authoring new maps is config-only |

## Planned next (after active agents free their files)

| Addition | Category | Status |
|---|---|---|
| **Command-layer depth:** attack-move (`R`), Shift order queue + visible cancellable queue strip, patrol, formations (line/column/wedge/loose), under-attack alerts/minimap ping | Controls 78↑, Combat/Feedback ↑ | Prepared as next slice once AI-RECOVERY releases `skirmish_world.gd`; reuse existing `CombatStance`/`preferred_formation`/`OrderQueue` domain concepts and server-authoritative intents |
| **Hero relic pickup 3D beacons + minimap markers** | Hero RPG/Visual/UI | Candidate follow-up (pickups already live server-side; only presentation missing) |
| **Match timeline / score graph in result panel** | Objectives/Onboarding | Candidate after command-layer; requires small `match_stats_tracker`/result-panel time-series extension |

## Ideas considered and deliberately deferred/rejected

- **More units/buildings/techs without unique roles:** would repeat content and risk balance; existing
  roster covers every counter/role after COMBAT + tiers + transport.
- **Extra game modes / battle royale / online menu modes:** user explicitly restricted the game to
  Skirmish (main menu has Skirmish + Multiplayer for online skirmish rooms only).
- **New resource/currency layer:** economy already has wood/stone/gold/food/iron/mana and strict
  passive conditions; extra currencies would dilute readability.
- **Meta progression / paid cosmetics / accounts:** out of prototype scope and could conflict with
  asset/licensing/security rules; no tracking/backend exists.
- **Random weather/event gameplay modifiers:** weather/event data exists but wiring into balance
  would require another balance pass; lower value than onboarding/accessibility/command depth now.
- **Tutorial rewards / cheat bonuses:** rejected to preserve server authority and competitive
  balance; tutorial is purely informational and dismissible.

## Guardrails for every addition

- Server authority unchanged; new actions validated server-side with bounds/rate limits and tests.
- Data-driven `.tres` values + validator; no magic numbers in gameplay scripts without justification.
- Shared `SkirmishHud`/theme/copy hygiene (English UI, no ellipsis/Turkish characters).
- Targeted tests only; rerun only the failing test; validator + code hygiene last.
- Balance loop is rerun once after the wave settles; any tuning change is documented with numbers.
