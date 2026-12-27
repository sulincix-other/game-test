# Building Roles & Construction Prerequisites

> **Status:** Phase 1 complete — data, `BuildingDefinition`, registry/validator rules and unit tests.
> Phase 2 (world enforcement, HUD dimming, AI resolution, integration tests) is pending and specified in
> [integration/building_prerequisites.md](integration/building_prerequisites.md).
> Contract: [BUILDING_ROLES_AND_PREREQUISITES_CONTRACT.md](BUILDING_ROLES_AND_PREREQUISITES_CONTRACT.md).

## 1. Rules

1. **Every building has one unique role.** Each `BuildingDefinition` declares a unique `role_summary`
   (short sentence for tooltips/selection). The validator rejects empty or duplicate summaries
   (case-insensitive, trimmed).
2. **No building without a prerequisite.** Every `buildable` building except the starter
   **Campfire** must declare at least one `prerequisite_buildings` id. The prerequisite must be owned by
   the same player and **alive + completed** — construction sites, enemy buildings and ally buildings do
   not count. If a prerequisite is destroyed, new construction of dependents is blocked again until it is
   rebuilt.
3. **Upgrade-only buildings keep empty prerequisites** (`buildable = false`): upgrading already requires
   owning the constructed base structure (`request_upgrade_building` unchanged).
4. **Server authority.** Prerequisites are data-declared and enforced by `SkirmishWorld` (phase 2); no
   per-building rules live in UI or AI code. The HUD only dims/labels tiles and the AI only resolves
   build order.

## 2. Data model (`scripts/domain/content/building_definition.gd`)

| Field | Meaning |
|---|---|
| `role_summary: String = ""` | Short unique role sentence (non-empty after strip). |
| `prerequisite_buildings: Array[StringName] = []` | Building ids that must be owned + completed first, in display order. |
| `vision_range: float` | Existing vision radius (Agent V) — unchanged. |

`validate()` additions: `role_summary` non-empty; prerequisite ids non-empty after trim, never the
building itself, never duplicated. Helpers: `get_prerequisites() -> Array[StringName]` (defensive copy)
and `has_prerequisites() -> bool`.

## 3. Roles & prerequisite graph (34 authored buildings)

| Building | Unique role | Prerequisites |
|---|---|---|
| `building.campfire` | Settlement heart: trains workers, hosts age advances, accepts every resource | — (root) |
| `building.resource_camp` | Raw-material depot (wood/stone/gold) + economy research host | campfire |
| `building.field` | Worker-tended crop field: finite food capacity, auto-replants with wood | campfire |
| `building.barracks` | Core melee infantry trainer + infantry research host | campfire |
| `building.watchtower` | Early-defense and vision tower (upgrades to Guard Tower) | campfire |
| `building.healing_shrine` | Healing aura + healer/banner-bearer trainer | campfire |
| `building.hunting_lodge` | Hunter lodge, game food dropoff, Hunting Tactics research host | campfire |
| `building.wooden_wall` | Wooden barricade wall (upgrades to Stone Wall) | campfire |
| `building.stone_wall` | Stone wall direct-buildable only after a Wooden Wall (upgrades to Reinforced Wall) | wooden_wall |
| `building.archery_range` | Ranged unit range + archery research host | barracks |
| `building.stable` | Cavalry stables + Husbandry research host | barracks |
| `building.blacksmith` | Weapon & armor forge research host + Castle Age requirement | resource_camp |
| `building.workshop` | Siege workshop: light siege engines, engineering research, Imperial Age requirement | resource_camp, barracks |
| `building.market` | Trade post: gold income, dropoffs, upgrades to Bazaar | resource_camp |
| `building.dock` | Coastal fishing port: ships, food dropoff (upgrades to Shipyard) | resource_camp |
| `building.tavern` | Mercenary tavern: rogue/mercenary/assassin + large population | market |
| `building.farm` | Passive grain farm (upgrades to Mill) | campfire |
| `building.siege_foundry` | Heavy siege foundry: trebuchet, battering ram, fire thrower, bombard | workshop, blacksmith |
| `building.command_post` | Mounted & champion hall (knight/royal guard/paladin/champion/templar/cataphract/warlord) | barracks, blacksmith |
| `building.grand_armory` | Elite foot-guard armory (foot knight, legionnaire) | barracks, blacksmith |
| `building.university` | Arcane academy (battle mage, alchemist, archmage) | market, blacksmith |
| `building.monastery` | Cloister training monks, war priests and priests (conversion/support) | healing_shrine |
| `building.forgehold` (Ironvale) | Unique forge: ironbreaker, runebreaker | barracks |
| `building.dawnspire_sanctum` (Aurelith) | Unique sanctum: dawnblade, luminarch + healing aura | healing_shrine |
| `building.wardengrove_lodge` (Thornwood) | Unique lodge: thornstalker, stagrider + food dropoff | hunting_lodge |
| `building.caravanserai` (Dunescar) | Unique caravanserai: dune lancer, sandcaller + trade gold | market |
| `building.bazaar` | Upgrade-only market tier: stronger trade gold | — |
| `building.mill` | Upgrade-only farm tier: stronger grain income | — |
| `building.guard_tower` | Upgrade-only watchtower tier: stronger defense/vision | — |
| `building.ballista_tower` | Upgrade-only guard tower tier: long-range ballista | — |
| `building.grand_bastion` | Upgrade-only ballista tower tier: strongest tower | — |
| `building.reinforced_wall` | Upgrade-only stone wall tier | — |
| `building.great_wall` | Upgrade-only reinforced wall tier | — |
| `building.shipyard` | Upgrade-only dock tier: adds Bombard Galleon | — |

All role summaries are stored verbatim in `data/buildings/*.tres` (`role_summary`,
`prerequisite_buildings`).

## 4. Distinctness decisions

- **Resource Camp** drops raw materials only: `dropoff_kinds = [wood, stone, gold]` (no food). The
  Campfire stays the universal starter hub (wood/stone/gold/food); food is also accepted by the Dock,
  Hunting Lodge, Mill, Market and Wardengrove Lodge.
- **Monastery** is the conversion/support trainer only: `heal_per_second = 0.0`. The **Healing Shrine**
  (`heal_per_second = 4.0`) remains the heal-aura building.
- **Workshop** covers light siege engines (catapult/ballista/scorpion) + engineering research and is the
  Imperial Age requirement building; **Siege Foundry** is the heavy siege line
  (trebuchet/battering ram/fire thrower/bombard).
- **Dawnspire Sanctum** keeps its own `heal_per_second = 2.0` (nation-unique sanctum identity, requires
  Healing Shrine).

## 5. Validation

`SkirmishContentRegistry` (`scripts/application/services/skirmish_content_registry.gd`):

- `ROOT_BUILDING_ID = &"building.campfire"` — the only allowed root.
- `get_building_prerequisite_errors(definitions: Dictionary = {}) -> PackedStringArray` (empty argument
  falls back to the loaded building registry) enforces:
  - every prerequisite id exists, is not self, is not duplicated within the list and is itself
    `buildable` (upgrade-only targets cannot be prerequisites);
  - the prerequisite graph is acyclic (three-colour DFS, deterministic sorted ids, cycles reported once
    as `building prerequisite cycle: a -> b -> a.`);
  - every `buildable` building except `building.campfire` has at least one prerequisite; `campfire` is
    present, buildable and has no prerequisites (only root);
  - prerequisite unlocking age order ≤ dependent unlocking age order, resolved through
    `get_unlocking_age_definition` (age definitions) and `NationRegistry` for nation-unique buildings
    (owning nation's `unique_unlock_ages`, fallback: the nation's earliest unique unlock age). Synthetic
    ids without a resolvable unlocking age skip the order check;
  - shared buildings must not require nation-unique buildings; nation-unique buildings may only require
    shared buildings (never their own or another nation's unique);
  - every building has a non-empty `role_summary` and all summaries are unique (case-insensitive,
    trimmed).
- `validate_building_tree()` returns `get_building_upgrade_errors(definitions)` +
  `get_building_prerequisite_errors(definitions)`.

`tools/content_validator.gd` runs the same helper over loaded `BuildingDefinition` records and reports
each message as error code `building_prerequisite`, attributed to the building named first in the
message. Partial fixture sets without `building.campfire` skip the graph rules (pre-existing fixture
tests carry no complete construction graph).

Headless check: `godot --headless --path . --script res://tools/run_content_validation.gd` → PASS with
0 errors (7 pre-existing uncovered-folder warnings).

## 6. Runtime behaviour (phase 2 contract)

- A prerequisite counts only when the player owns an alive, constructed building of that id
  (`_completed_building_ids(player_id)`).
- World APIs: `get_building_prerequisites(building_id)`, `get_missing_prerequisites(player_id,
  building_id)` (definition order), `has_building_prerequisites(player_id, building_id)`,
  `can_build_building(player_id, building_id, include_cost = true)` (side-effect-free gate returning
  `{"ok", "reason", "missing_prerequisites"}`; reason order: `match_over`, `unknown_building`,
  `not_buildable`, `nation_locked` / `age_locked`, `missing_prerequisite`, `not_enough_resources`),
  `get_building_role_summary(building_id)`.
- `can_place_building(player_id, building_id, position, include_cost = true)` runs the build gate after
  match/definition checks and before bounds/terrain/overlap, and keeps `missing_prerequisites` in its
  result. `request_build` rejects with `missing_prerequisite`, spends nothing and emits feedback
  `"Requires <Display Names>."`.
- Upgrades are unchanged: `request_upgrade_building` keeps requiring the constructed base building and
  the direct-build `not_buildable` reason stays ahead of prerequisites.
- UI (HUD pass 3e): build tiles dim when `can_build_building(1, id, true)` is not ok; tooltips show the
  short reason (`Requires Barracks`, `Requires Resource Camp`, …) plus the role summary; dimmed tiles
  ignore clicks and brighten live once the prerequisite completes.
- AI: resolves any desired building to its first missing prerequisite (recursively, definition order) and
  banks for/builds the chain before the dependent; never spams rejected `request_build`.
- Build placement preview treats `missing_prerequisite` as invalid and shows the same
  `Requires <X>.` reason.

## 7. Tests

`tests/unit/test_building_prerequisites.gd` (phase 1, 9 tests):

- shipped graph valid + complete (34 buildings, single root, unique roles, buildable prereqs, age order);
- specific chains (`workshop → resource_camp + barracks`, `siege_foundry → workshop + blacksmith`,
  `stone_wall → wooden_wall`, `university → market + blacksmith`, `monastery → healing_shrine`, nation
  uniques, campfire-root buildings, upgrade-only empty prerequisites);
- `BuildingDefinition.validate()` rejects blank role summary, self/duplicate/empty prerequisites;
- validator rejects missing root, rootless buildable, campfire with prerequisites, unknown/upgrade-only
  prerequisites, self/duplicate entries;
- cycle detection (two-node and three-node);
- age order + nation isolation (shared vs nation-unique, nation-unique unlock age order);
- role summary non-empty + uniqueness (case/whitespace insensitive);
- distinctness data (Resource Camp raw-only dropoff, Monastery heal 0, Healing Shrine heal 4);
- `ContentValidator.validate_loaded` wiring reports prerequisite graph violations (`building_prerequisite`)
  attributed to the offending building path.

Phase 2 adds `tests/integration/test_building_prerequisites_world.gd` and updates existing tests that
call `request_build`/`can_place_building` on non-root buildings (see the integration doc).

