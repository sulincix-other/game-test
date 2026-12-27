# Roster Expansion & Battle Realms Drill — Implementation Contract

Working document for parallel agents. Adds **10 new units** (19 trainable units total) and a **Battle Realms-style worker-to-soldier drill** mechanic. Direct building training (`request_train`) stays unchanged and is still a first-class way to produce soldiers; drill is an *additional* path that consumes an existing Worker and converts it into a soldier faster and cheaper.

Do not touch: networking files, `network_duel.*`, `prototype_match.*` (both deleted 2026-12-27; see `docs/integration/duel_removal.md`), duel/hero/combat files, docs (read-only), `project.godot`. Existing 9 units/buildings/tech data stay valid; keep backward compatibility with all existing tests (`test_skirmish_definitions.gd`, `test_skirmish_world.gd`, `test_content_models.gd`, HUD tests) — extend them where counts/rosters change.

## 1. New UnitDefinitions (`data/units/<name>.tres`, all `model_key = unit_id`)

| unit_id | display_name | role | HP | speed | dmg | range | interval | W/S/G | train s | pop | trained at |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `unit.man_at_arms` | Man-at-Arms | infantry | 150 | 4.0 | 22 | 1.8 | 1.3 | 75/0/45 | 19 | 2 | Barracks |
| `unit.halberdier` | Halberdier | infantry | 105 | 4.5 | 19 | 2.7 | 1.35 | 60/0/35 | 16 | 1 | Barracks |
| `unit.berserker` | Berserker | infantry | 90 | 5.5 | 22 | 1.6 | 0.8 | 55/0/30 | 15 | 1 | Barracks |
| `unit.skirmisher` | Skirmisher | ranged | 60 | 5.6 | 12 | 5.2 | 1.05 | 30/0/15 | 11 | 1 | Archery Range |
| `unit.longbowman` | Longbowman | ranged | 50 | 4.1 | 17 | 9.5 | 2.0 | 55/0/40 | 19 | 1 | Archery Range |
| `unit.scout` | Scout | cavalry | 85 | 7.2 | 10 | 1.8 | 0.9 | 40/0/15 | 10 | 1 | Stable |
| `unit.lancer` | Lancer | cavalry | 175 | 5.7 | 24 | 2.2 | 1.4 | 95/0/55 | 24 | 2 | Stable |
| `unit.war_hound` | War Hound | infantry | 45 | 7.6 | 8 | 1.4 | 0.7 | 20/0/20 | 7 | 1 | Stable |
| `unit.ballista` | Ballista | siege | 130 | 2.4 | 55 | 10.0 | 3.2 | 110/0/70 | 30 | 2 | Workshop |
| `unit.banner_bearer` | Banner Bearer | support | 70 | 4.6 | 6 | 1.6 | 1.2 | 45/0/30 | 15 | 1 | Healing Shrine |

Gathering fields 0 for all new units. `stone_cost = 0` for all rows above.

Update `trains` in `data/buildings/*.tres` (append, keep existing entries/order first):
- Barracks: militia, swordsman, spearman, **man_at_arms, halberdier, berserker**
- Archery Range: archer, crossbowman, **skirmisher, longbowman**
- Stable: cavalry, **scout, lancer, war_hound**
- Workshop: catapult, **ballista**
- Healing Shrine: **healer, banner_bearer** (fixes healer having no producing building)
- Campfire: worker only. Resource Camp / Watchtower / Blacksmith unchanged.

`SkirmishContentRegistry.UNIT_FILES` must list all 19 `.tres` paths. `PlaceholderModelFactory.CHARACTER_KEYS` + display names + `CharacterModelFactory` + `content_gallery.gd` `GALLERY_ORDER` must add the 10 keys (35 total keys; distinct readable low-poly silhouettes, reuse existing humanoid builder helpers; War Hound may be a quadruped primitive build; update `tests/unit/test_content_models.gd` counts/layout for 35 keys).

## 2. Battle Realms Drill mechanic (SkirmishWorld API)

Constants on `SkirmishWorld`: `DRILL_COST_MULTIPLIER: float = 0.6`, `DRILL_TIME_MULTIPLIER: float = 0.7`.

- `get_drill_cost(unit_id: StringName) -> Dictionary` — `{"wood","stone","gold"}` with each component `ceili(cost * DRILL_COST_MULTIPLIER)`; empty/unknown unit -> zeros.
- `get_drill_time(unit_id: StringName) -> float` — `train_time_seconds * DRILL_TIME_MULTIPLIER` (0.0 for unknown unit).
- `can_drill_worker(player_id: int, worker_entity_id: int, building_entity_id: int, unit_id: StringName) -> Dictionary` -> `{"ok": bool, "reason": StringName}` (no side effects; same validation order as request).
- `request_drill_worker(player_id: int, worker_entity_id: int, building_entity_id: int, unit_id: StringName) -> Dictionary` -> `{"ok": bool, "reason": StringName}`. Validation order and reasons:
  1. match live else `&"match_over"`.
  2. worker exists/alive and `owner_player_id == player_id` else `&"not_owner"`; `worker.is_worker()` else `&"not_worker"`.
  3. building exists/alive and owned by player else `&"not_owner"`; `is_constructed()` else `&"not_constructed"`; `definition.trains.has(unit_id)` and unit def exists and not a worker unit else `&"cannot_train"`.
  4. production queue length `< 5` else `&"queue_full"`.
  5. population: `used - 1 + target.population_cost <= cap` else `&"population_cap"`.
  6. affordable `get_drill_cost(unit_id)` else `&"not_enough_resources"`.
  On success (atomic): spend drill cost; **consume the worker** (cancel its task/gather/build orders, deselect, clear any attackers targeting it, remove from `_entities`, emit `entity_removed(worker_id)`, `queue_free()` worker — no death event, no resource drop; carried resources are returned to the owner's inventory via `inventory.add(kind, carried)` before removal); enqueue a **drill entry** `{unit_id, is_drill = true}` on the building's production queue with duration `get_drill_time(unit_id)`; emit feedback `"<Worker> entered <Building> for drill: <Unit>."` (non-error) and population/resource signals as appropriate. Target unit spawns on completion at the building's normal exit spot, emits `unit_trained(unit)`, and feedback `"Drill complete: <Unit>."`.
- `SkirmishProductionService`: queue entries support drill flag & per-entry duration (`enqueue(building_id, unit_id, duration_override: float = -1.0, is_drill: bool = false)` or equivalent); `advance` returns unit_id on completion; add `is_front_drill(building_id) -> bool`, `get_entries(building_id) -> Array[Dictionary]` (`{"unit_id": StringName, "is_drill": bool}` copies), `get_progress(building_id) -> float` unchanged semantics. If a building is destroyed/reaches 0 queue is cleared (existing).
- `SkirmishWorld.get_production_queue_entries(building_entity_id: int) -> Array[Dictionary]` exposes the queue copies; existing `get_production_queue` / `get_production_progress` stay compatible (return unit ids / front progress).
- Direct `request_train` continues to work for all units/buildings exactly as before (full cost/time, no worker consumed). Drill never bypasses ownership/construction/pop/queue/cost checks and never trusts client state (all state server-side in world).

## 3. AI use

`SkirmishAiController` (still intent-only via public `request_*`): when it owns a constructed building with drillable units, has at least 3 Workers, at least one Worker idle/not gathering? (any own worker is fine), spare population room, queue space and drill cost affordable, occasionally (e.g. cooldown 8–14 s, deterministic sequence, no RNG or seeded deterministic) call `request_drill_worker(player, worker_id, building_id, unit_id)`, keeping at least 2 Workers for economy/build. AI should also diversify: when choosing what to train, rotate across available units from its constructed buildings rather than always the first entry. AI must still pass `test_ai_gathers_builds_trains_and_attacks_through_public_intents` and stay disable-able.

## 4. Presentation / HUD (presentation owner)

- `SkirmishHud` / `SkirmishMatch`: when the current selection includes at least one own Worker, show a **Drill** section listing every own *constructed* building's trainable non-worker units as buttons labelled with unit name + building name + drill cost (e.g. `Drill Swordsman · Barracks (36 wood, 12 gold)`), clicking calls `world.request_drill_worker(1, first_selected_worker_id, building.entity_id, unit_id)` and shows toast; refresh on selection/resources/building events. When a building is selected, keep existing Train buttons (full cost, direct training) — both paths visible. Queue display should mark drill entries (e.g. `Swordsman (drill)`), using `get_production_queue_entries`.
- Public HUD getters for tests: `get_drill_buttons() -> Array[Button]` (or equivalent dictionary of unit_id→Button), and existing train getters must still work. HUD must fit 1600x900 without overlapping existing cards (may use a scroll container/two columns if button list is long).
- `SkirmishHudFormat` helpers for drill cost/label formatting + unit tests.
- Models/gallery keys as in §1.

## 5. Tests

- Definitions/data: all 19 units load/validate, building `trains` lists reference existing unit ids and contain new units, healer trainable at Healing Shrine.
- Content models: 35 keys build valid primitive models, labels, gallery fit/layout.
- Drill unit/integration tests: drill cost/time math; `can_drill_worker`/`request_drill_worker` rejection matrix (match over, wrong owner worker/building, non-worker, unconstructed, unit not in building trains, queue full, pop cap incl. pop-2 target needing spare pop, insufficient resources); success consumes worker (entity removed, selection cleared, attackers cleared, carried resources returned), deducts discounted cost once, enqueues drill entry visible via `get_production_queue_entries`, completes after `get_drill_time` (not full train time), spawns target at building, emits `unit_trained`, population correct; direct `request_train` still works for a new unit and is unaffected; AI uses drill at least once in a longer deterministic run while keeping ≥2 workers (or assert drill attempt path when conditions met); building destroyed mid-drill clears queue.
- HUD/integration: selecting a worker shows drill buttons for constructed buildings; clicking queues drill and consumes worker; selecting a building still shows full-cost Train buttons (including new units); queue marks drill entries; 1600x900 layout still non-overlapping.

## 6. Validation commands

```
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import
timeout 200 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_tests.gd
# Post-contract 2026-12-27: run_duel_network_test.sh was deleted with the LAN
# listen-server duel mode; use tests/multiplayer/run_dedicated_server_test.sh.
```
