# Building Roles & Construction Prerequisites Contract

User request (TR, 19:41):
1. "Her binanın kendine özel görevi ve işlevi olsun." → Every building has a unique, data-declared role/function; overlapping/role-less buildings are differentiated.
2. "bir bina inşa etmeden diğeri inşa edilebilir olmasın. örneğin sigele workshop için önce odun kampı gerekmesi gibi." → Data-driven building prerequisite graph: every buildable building except the starter Campfire requires at least one own, alive, **completed** prerequisite building before it can be placed (construction sites do not count). Example: Workshop (siege workshop) requires Resource Camp (+ Barracks); Siege Foundry requires Workshop + Blacksmith. Server-authoritative; UI shows locked tiles dimmed with "Requires X"; AI respects the graph.

## A. Data & unique roles (Agent B owns `data/buildings/*.tres`, `BuildingDefinition`, `skirmish_content_registry.gd`, validator)
- `BuildingDefinition` new exports (keep Agent V's `vision_range` intact):
  - `@export var role_summary: String = ""` — short unique role sentence per building (shown in tooltips/selection).
  - `@export var prerequisite_buildings: Array[StringName] = []` — building ids that must be owned + completed first.
  - `validate()`: `role_summary` non-empty after strip (shipped content; synthetic test defs may set it), prerequisites: no empty/self/duplicate ids. `get_prerequisites()` / `has_prerequisites()` helpers optional.
- Add `role_summary = "..."` and `prerequisite_buildings = Array[StringName]([...])` to all 34 `data/buildings/*.tres`. Role summaries must be unique (validator enforces non-empty + unique, case-insensitive trimmed).
- Role + prerequisite table (`buildable=false` upgrade-only entries keep `prerequisite_buildings` empty; upgrades already require owning the base):

| building | unique role (role_summary gist) | prerequisites |
|---|---|---|
| campfire | Settlement heart: trains workers, age advance host, universal resource dropoff | [] (starter root) |
| resource_camp | Raw-material depot (wood/stone/gold only) + economy research host | campfire |
| field | Worker-tended crop field: finite food capacity, auto-replants with wood | campfire |
| barracks | Core melee infantry trainer + infantry research host | campfire |
| watchtower | Early-defense and vision tower (upgrades to Guard Tower) | campfire |
| healing_shrine | Healing aura + healer/banner-bearer trainer | campfire |
| hunting_lodge | Hunter lodge, game food dropoff, Hunting Tactics research host | campfire |
| wooden_wall | Wooden barricade wall (upgrades to Stone Wall) | campfire |
| stone_wall | Stone wall (direct-buildable only after a Wooden Wall; upgrades Reinforced) | wooden_wall |
| archery_range | Ranged unit range + archery research host | barracks |
| stable | Cavalry stables + Husbandry research host | barracks |
| blacksmith | Weapon & armor forge research host + Castle Age requirement | resource_camp |
| workshop | Siege workshop: light siege engines + engineering research host + Imperial Age requirement | resource_camp, barracks |
| market | Trade post: gold income, dropoff, upgrades to Bazaar | resource_camp |
| dock | Coastal fishing port: ships, food dropoff (upgrades Shipyard) | resource_camp |
| tavern | Mercenary tavern: rogue/mercenary/assassin + large population | market |
| farm | Passive grain farm (upgrades Mill) | campfire |
| siege_foundry | Heavy siege foundry: trebuchet, battering ram, fire thrower, bombard | workshop, blacksmith |
| command_post | Mounted & champion command hall (knight/royal guard/paladin/champion/templar/cataphract/warlord) | barracks, blacksmith |
| grand_armory | Elite foot-guard armory (foot knight, legionnaire) | barracks, blacksmith |
| university | Arcane academy (battle mage, alchemist, archmage) | market, blacksmith |
| monastery | Cloister training monks, war priests and priests (conversion/support) | healing_shrine |
| forgehold (Ironvale) | Unique forge: ironbreaker, runebreaker | barracks |
| dawnspire_sanctum (Aurelith) | Unique sanctum: dawnblade, luminarch + healing | healing_shrine |
| wardengrove_lodge (Thornwood) | Unique lodge: thornstalker, stagrider + food dropoff | hunting_lodge |
| caravanserai (Dunescar) | Unique caravanserai: dune lancer, sandcaller + trade gold | market |

Upgrade-only (empty prereqs): bazaar (market), mill (farm), guard_tower (watchtower), ballista_tower (guard_tower), grand_bastion (ballista_tower), reinforced_wall (stone_wall), great_wall (reinforced_wall), shipyard (dock).
- Distinctness data tweaks: `resource_camp.dropoff_kinds = [wood, stone, gold]` (no food — Campfire stays universal starter hub; food goes to Campfire/Dock/Hunting Lodge/Mill/Market/nation lodges); `monastery.heal_per_second = 0.0` (Healing Shrine is the heal-aura building; Monastery is the conversion/support trainer). Update docs (`docs/GAME_DESIGN.md` building table) + tests that assert old values.

### Validator / registry rules (`skirmish_content_registry.gd` + `tools/content_validator.gd`)
- New `get_building_prerequisite_errors(definitions: Dictionary) -> PackedStringArray` (wired into content validation + `validate_building_tree`):
  - every prerequisite id exists, is not self, not duplicated, and is itself `buildable` (upgrade-only targets cannot be prerequisites);
  - prerequisite graph is acyclic (DFS);
  - every `buildable` building except `building.campfire` has at least one prerequisite; `campfire` is the only root (`buildable` + empty prereqs);
  - prerequisite building's unlocking age order ≤ dependent building's unlocking age order (use existing age definitions; nation-unique buildings unlock via NationRegistry → compare against the nation starting age / earliest);
  - shared buildings must not require nation-unique buildings; a nation-unique building may only require shared buildings (+ never another nation's unique);
  - every building has non-empty `role_summary`, and all role summaries are unique (case-insensitive trimmed).
- Keep validator 0 errors (warnings only for pre-existing uncovered folders).

## B. World rules & APIs (`skirmish_world.gd` — Agent B phase 2 only, after Progression agent finishes)
- Prerequisite check: missing = ids in `definition.prerequisite_buildings` not present in `_completed_building_ids(player_id)` (own, alive, constructed). Order preserved from definition.
- New typed APIs:
  - `get_building_prerequisites(building_id: StringName) -> Array[StringName]`
  - `get_missing_prerequisites(player_id: int, building_id: StringName) -> Array[StringName]`
  - `has_building_prerequisites(player_id: int, building_id: StringName) -> bool`
  - `can_build_building(player_id: int, building_id: StringName, include_cost: bool = true) -> Dictionary` — side-effect-free gate: `{"ok", "reason", "missing_prerequisites": Array[StringName]}`; reason order: `match_over` (not live), `unknown_building`, `not_buildable`, `nation_locked`/`age_locked` (existing helpers), `missing_prerequisite`, `not_enough_resources` (only when `include_cost`). No position/terrain/worker checks.
  - `get_building_role_summary(building_id: StringName) -> String`.
- `can_place_building(player_id, building_id, position, include_cost = true)`: run `can_build_building(player_id, building_id, false)` after the match/definition checks (before bounds/terrain/blocked), then existing bounds/terrain/overlap, then cost via `can_build_building(..., true)` or existing inventory check. Result carries `missing_prerequisites` through. `request_build` rejects with `missing_prerequisite` and **spends nothing**.
- `_placement_error_message(&"missing_prerequisite", building_id)` → `"Requires %s."` listing prerequisite display names (dynamic missing list when available from validation result); `request_build` emits this feedback. Build placement preview (`skirmish_build_placer.gd`) must treat it as invalid and show the same reason (check its local error text mapping — update if needed; file is not owned by HUD agent).
- Do not change upgrade rules: `request_upgrade_building` already requires owning/constructed base building; direct `not_buildable` reason stays before prerequisites. Existing `get_buildable_building_ids_for_player` stays the offers list (all unlocked buildable buildings); UI dims blocked ones via `can_build_building`.

## C. UI dimming (HUD agent 3e — send follow-up; contract already requires dimming)
- Build tiles: dim when `can_build_building(1, id, true)` is not ok (reasons: `not_enough_resources`, `missing_prerequisite`, `age_locked`, `nation_locked`), tooltip shows short reason (`Requires Barracks`, `Requires Resource Camp` etc.) + optional role summary line (`get_building_role_summary`). Call via `_world_call` and tolerate absent method (fallback to existing cost/unlock checks). Clicking a dimmed tile is a no-op. Granting prerequisites/building them must brighten dependent tiles live.

## D. AI (`scripts/ai/skirmish_ai_controller.gd`, Agent B may edit in phase 2; re-read before edit)
- Add prerequisite resolution helper(s): for any desired building id, if `world.get_missing_prerequisites(AI_PLAYER_ID, id)` is non-empty, return/attempt the first missing prerequisite (recursively, deterministic definition order) before the dependent building. Apply in `_try_start_construction` (regular plan entries + nation-unique anchor + `_required_building_for_next_age` + field), `_next_planned_building_id`, `_pending_building_id`/saving helpers so the AI banks for and builds prerequisites in order and never spams failed `request_build`.
- Verify AI suites: `test_skirmish_ages` (Feudal ≤120s + ≥1 research + keeps playing), `test_nation_world` (Ironvale builds Forgehold + trains Ironbreaker; other nation unique tests), `test_skirmish_world`, `test_roster_*`, `test_skirmish_field`, `test_harvest_world`, `test_skirmish_naval`. Adjust BUILD_PLAN ordering/resolution only if a deterministic test regresses; preserve research/age pacing.

## E. Tests & docs
- New `tests/unit/test_building_prerequisites.gd`: graph validation (every buildable except campfire has prereq, acyclic, prereqs known/buildable/shared, age order, role_summary non-empty/unique), specific chains (workshop → resource_camp+barracks; siege_foundry → workshop+blacksmith; stone_wall → wooden_wall; university → market+blacksmith; monastery → healing_shrine; nation uniques), BuildingDefinition.validate rejects empty role_summary/self/duplicate prerequisite, distinctness data (resource_camp raw dropoff, monastery heal 0).
- New `tests/integration/test_building_prerequisites_world.gd`: blocking/feedback/no-spend before prerequisite; allowed after own completed prerequisite; construction site does not count; enemy/ally prerequisite doesn't count; destroyed prerequisite re-blocks new builds; upgrade path still works; `can_build_building` reason precedence + missing list; `get_missing_prerequisites`/`get_building_prerequisites`/`get_building_role_summary`; fresh world campfire can be placed with starting resources but every non-root offer without prereqs returns `missing_prerequisite` at a valid position.
- Update every existing test/helper that calls `request_build`/`can_place_building` on non-root buildings (19 files, 110 call sites: test_skirmish_world, test_roster_*, test_ship_expansion, test_skirmish_naval, test_skirmish_ages, test_skirmish_technology, test_skirmish_field, test_nation_world, test_priest_conversion_world, test_resource_variety, test_battlefield_visuals/vfx, test_skirmish_animations/match_animations, test_worker_tool_rig, test_building_progression, HUD tests) plus data assertions (resource_camp dropoff, monastery heal, `test_skirmish_definitions`/`test_roster_wave2` etc.). Prefer a shared test helper that spawns prerequisite buildings directly (e.g. `world._spawn_building(player, prereq_id, pos, true)` as existing tests do) or builds the chain; do not weaken production validation.
- Docs: `docs/BUILDING_ROLES_AND_PREREQUISITES.md` (roles + graph + APIs + UI/AI), update `docs/GAME_DESIGN.md` building list, `docs/integration/building_prerequisites.md` (exact world/AI/test snippets), `docs/integration/LEAD_CHECKLIST.md` not yours.

## F. Ownership & phases (avoid conflicts)
- **Phase 1 NOW (Agent B)**: `data/buildings/*.tres` (preserve Agent V's `vision_range`), `BuildingDefinition` (`role_summary`, `prerequisite_buildings`; preserve `vision_range`), `skirmish_content_registry.gd` validation helpers, `tools/content_validator.gd`, new unit test, docs. Do **NOT** edit `skirmish_world.gd` (Progression agent active), `skirmish_ai_controller.gd`, `skirmish_match.gd`/HUD files, tests owned by active agents (`test_building_progression`, `test_skirmish_ages`, `test_skirmish_technology`, `test_skirmish_tech_bonuses`, `test_progression_conditions`, `test_ages`, `test_technology_*`, `test_skirmish_world`, HUD tests) — list them in `docs/integration/building_prerequisites.md`. You may update non-conflicting data assertions in `test_skirmish_definitions.gd`/`test_roster_wave2.gd` if quick. Run validator + new unit test; end phase 1 with a concise report; lead resumes you for phase 2 (world/AI/helper updates/full affected suites).
- Constraints: typed GDScript, edits/writes <6k chars, no print(/TODO/FIXME/HACK in `res://scripts`/`res://tests`, new scripts ≤1000 lines, hygiene last. Other active agents: Progression (`skirmish_world.gd`, data/technologies, data/ages, progression tests), HUD 3e (`skirmish_hud*`, `skirmish_command_menu.gd`, `skirmish_match.gd`, HUD tests), Agent V (vision/fog modules, `skirmish_minimap.gd`, `skirmish_selection.gd`, `skirmish_input_controller.gd`, unit data), Frontier/Wave2 models (`building_*models*`, transient parse errors possible).
