# Garrison Alarm (City Raid Worker Shelter) — domain + input + selection visuals

User request (Turkish): "şehir baskını olduğunda town center ve savunma kulelerine içine işçileri çağırma tehlike geçince geri gönderme ekle. bunun için bir tuş olsun. aurası içinde kalan birimler için geçerli olsun. aurası içinde savunma kulesi varsa aura savunma kulesininki de dahil hale gelsin. auraları üstüne tıklanmadığı sürece gösterme"

Status: **APPLIED (lead follow-up after ECONOMY-CONDITIONS `133b6b1`).** Domain rules/catalogue, input action `garrison_alarm` (G) + rebinding, selection-only aura layer, SkirmishWorld alarm state/APIs/signals/auto-release tick, HUD Garrison tab/tile + selection-card status, input controller G handling, network 29th action codec/executor/intents/input/HUD glue, inspect/help copy and integration tests are in tree. Patch reference remains in `docs/integration/garrison_alarm_world_patch.md` (historical/optional snippets: `BuildingDefinition` override fields, AI auto-alarm, emergency-eject alternative, future host-aura gating).

## 1. Garrison catalogue (`scripts/domain/defense/garrison_catalog.gd`)

All numbers are constants keyed by stable building id (no `BuildingDefinition` edits in this slice, so the BUILDING-TIERS agent's file stays untouched).

| Host building id | Display | Host kind | Aura radius | Capacity | Defensive tower |
|---|---|---|---:|---:|---|
| `building.town_center` | Town Center | `town_center` | 12.0 m | 10 | no |
| `building.watchtower` | Watchtower | `tower` | 7.0 m | 4 | yes |
| `building.guard_tower` | Guard Tower | `tower` | 8.0 m | 6 | yes |
| `building.ballista_tower` | Ballista Tower | `tower` | 8.0 m | 6 | yes |
| `building.grand_bastion` | Grand Bastion | `tower` | 9.0 m | 8 | yes |

Tower-tag audit: `data/buildings/*.tres` has exactly four resources with tag `tower`: Watchtower, Guard Tower, Ballista Tower, Grand Bastion. All four are purely defensive towers (Grand Bastion role: "strongest defensive tower") and are included. Walls, gates, Barracks, Campfire, Healing Shrine, Dawnspire Sanctum and every other building are **not** hosts (their existing auras are unrelated). Optional `BuildingDefinition` fields (`garrison_aura_radius`, `garrison_capacity`) and override-resolution snippet are in the patch doc for the BUILDING-TIERS follow-up; `GarrisonCatalog` remains the fallback/authoritative table.

Public API: `is_host`, `is_town_center`, `is_defensive_tower`, `get_entry` (copy), `get_aura_radius`, `get_capacity`, `get_display_name`, `get_host_ids`, `get_defensive_tower_ids`, `get_entries`.

## 2. Aura cluster rule (`scripts/domain/defense/garrison_alarm_rules.gd`)

Cluster resolution is deterministic and pure (`resolve_aura_cluster(anchor, buildings)`):

1. Anchor must be an own (`owner_player_id`), alive, constructed host record/entity.
2. Initial circle = anchor centre + anchor aura radius.
3. Every own alive constructed **defensive tower** whose centre lies inside any circle already in the cluster adds its own aura circle (tower aura radius by `GarrisonCatalog`). Repeat to a fixed point; candidates are scanned by `entity_id` ascending, final rings are anchor first then linked towers by `entity_id` ascending.
4. Other Town Centers are **never** linked into a cluster (each TC is its own anchor; only defensive towers extend auras). Enemy, unbuilt and dead towers are ignored. Boundary is inclusive (`distance <= radius + 0.0001`).
5. `linked_tower_ids` excludes the anchor itself; `host_ids = [anchor_id] + linked_tower_ids`.
6. `radius` / `effective_radius` = farthest reach from the anchor centre: `max(anchor_radius, max_i(distance(anchor, ring_i.centre) + ring_i.radius))`.

Examples:

- TC at `(0,0)`, Watchtower at `(10,0)`: TC links tower; radius `10 + 7 = 17 m`; a worker at `(15,0)` is inside the effective aura (linked tower aura) even though outside the TC's own 12 m circle.
- Tower at `(12.5,0)`: outside TC aura → not linked; radius stays 12 m. Tower at exactly `(12,0)`: linked.
- Transitive chain TC `(0)` → Watchtower `(10)` → Guard `(16)` → Ballista `(23.5)`: all link; radius `23.5 + 8 = 31.5 m`; a Bastion at `(31.6)` is outside the last circle and not linked.
- Tower-only anchor: Watchtower `(0)` links Guard `(6)` and Ballista `(13.5)`; a TC inside the aura is not pulled in. Selecting the TC later links the towers back (TC cluster includes TC + towers).

API: `resolve_aura_cluster`, `get_effective_aura_radius`, `is_point_in_effective_aura(anchor, buildings, point)`, `is_point_in_cluster_rings`, `workers_in_aura` (sorted ids), `eligible_workers_in_aura` (sorted records), `is_eligible_worker`, `plan_garrison_fill`, `get_danger_radius`, `nearest_threat_distance`, `has_hostile_within`, `is_damage_memory_active`, `host_is_threatened`, `create_alarm_state`, `activate_alarm`, `release_alarm`, `note_host_damage`, `step_alarm`, formatting helpers. Records accept plain dictionaries or duck-typed entities (`entity_id`, `owner_player_id`, `definition`/`building_id`, `global_position`/`position`, `is_alive()`, `is_constructed()`, `is_worker()`, `is_naval()`), so world/visual tests can pass entities directly.

### Worker eligibility & capacity

- Eligible: own, living, non-hero, non-naval worker (`unit.is_worker()`), positive entity id, centre inside the effective aura (XZ distance; Y ignored). Heroes, soldiers, enemies, dead, naval and non-workers are excluded.
- `plan_garrison_fill(hosts, workers, buildings, occupied_by_host)` processes active hosts by `entity_id` ascending; per host it takes eligible own workers in its effective aura sorted by planar distance to the anchor centre ascending, `entity_id` ascending on ties, up to `capacity - occupied_by_host[host_id]`. A worker in overlapping auras assigned by the lower-id host first; if that host's free slots are filled by nearer workers, the next host may take it. Workers beyond all capacities are returned in `overflow` and stay on the battlefield. Output `{by_host: {host_id: Array[int]}, in_aura: Array[int], overflow: Array[int]}`.

### Danger, damage memory, calm and auto-release

- Danger radius per active host: `max(10.0, effective_aura_radius + 2.0)` around the anchor centre. TC = 14 m; Watchtower = 10 m (7+2 clamped); TC + linked Watchtower at 10 m = 19 m. Any living hostile unit/building centre inside (inclusive) is a threat; the world prefilters hostility (teams/diplomacy).
- Damage memory: hostile damage timestamp keeps the host threatened for `3.0 s` inclusive (`now - last_damage_time <= 3.0`).
- Calm window: `5.0 s` of continuous no-threat/no-damage. Every threatened tick sets `danger = true` and resets `calm_remaining = 5.0`; every calm tick sets `danger = false` and decrements `calm_remaining` by `delta`; reaching `0` (epsilon `0.0001`) auto-releases (`auto_released = true`, `active = false`, `danger = false`). Activation starts `calm_remaining = 5.0`, so an alarm called with no threat also releases after 5.0 calm seconds. Manual release is immediate and preserves `last_damage_time`.
- Each host's alarm state is independent: a calm host auto-releases while another host that is still threatened stays active.
- API `step_alarm(state, delta, threatened) -> {state, auto_released}`; `host_is_threatened(anchor, buildings, hostile_threats, now, last_damage_time)` combines proximity + damage memory.

## 3. Input action & rebinding

| Action | Default | Physical keycode | Where |
|---|---|---|---|
| `garrison_alarm` | `G` | 71 (`KEY_G`, free; verified unused in `project.godot`/scripts) | `project.godot` `[input]` (device 16, no modifiers) |

- `KeyBindingService.ACTION_SPECS` gains `{"action": &"garrison_alarm", "label": "Garrison alarm", "group": GROUP_SELECTION}` → **41 managed actions** (CAMERA 10, SELECTION & ORDERS 17, HERO & ACTIONS 10, MATCH & HUD 4). Rebind, conflict/swap, persistence and reset work through the existing service; `test_key_binding_service.gd` covers rebind J, conflict with HUD `H`, reset to `G`.
- Updated tests: `tests/unit/test_input_map.gd` (action required + G binding), `tests/unit/test_key_binding_service.gd` (41 count, group size 17, G label/keys, rebind/conflict/reset), `tests/unit/test_settings_menu.gd` (41 rebind rows, label "Garrison alarm", key `G`).
- Docs/help references outside this slice (`README.md`, `docs/GAME_DESIGN.md`, `release_docs_truth.md`, onboarding/help text, inspect) are lead/other-agent owned → exact text snippets are in the patch doc.

## 4. Selection-only aura visuals (`scripts/presentation/skirmish/garrison_aura_visual_layer.gd`)

- `GarrisonAuraVisualLayer` (Node3D, name `GarrisonAuraVisualLayer`) starts **hidden**, `visible = false`, zero children, zero meshes; it creates rings only after `sync_selection(selected_entities, local_player_id, buildings)` or `show_for_building(building, linked_rings, buildings, local_player_id)` is called with at least one own, living, constructed Town Center or defensive tower. `sync_from_world(world, selected_entities, local_player_id)` reads `world.get_buildings(local_player_id)` for linked towers.
- Anchor ring: translucent gold (`#f2cf63`, alpha 0.62), `TorusMesh` outer radius = host aura radius, thickness 0.16 m, unshaded/emissive, cast shadow off, placed at world `(x, 0.08, z)`. Linked defensive tower rings: translucent blue (`#6fb9ff`, same thickness/alpha). Deduped per ring entity id; a ring that is itself a selected host renders as gold anchor style. Transitive chains resolved by `GarrisonAlarmRules.resolve_aura_cluster`.
- Empty selection, enemy building selected, dead/unbuilt host, non-host own building (Barracks), own unit, or `clear()` → all ring nodes removed from the layer immediately and `visible = false` (no lingering visuals). Identical repeated sync is a no-op rebuild (signature compare). No physics bodies/colliders/shapes are ever created; picking and movement are unaffected.
- Audit of existing visuals: only `BuildingAuraVisual` (Campfire `ability.campfire_warmth`, Healing Shrine / Dawnspire Sanctum `ability.healing_aura`) draws ground aura rings for buildings with `aura_ability_id`; Town Center and all four defensive towers have `aura_ability_id = ""`, so **no existing always-on aura/range ring exists for these hosts**. No other tower/TC range ring exists (grep `TorusMesh` / `RangeRing` / `aura_ability_id`). The new layer is the single aura visual for TC/towers and is selection-gated by construction; no existing visual needs gating. (If a future aura ability is assigned to TC/towers, gate `BuildingAuraVisual` visibility on selection — snippet in patch doc.)
- Match/input glue snippet (in patch doc): create/attach the layer in `skirmish_match.gd`, call `garrison_aura_visual_layer.sync_from_world(world, selection.get_entities? / selected entity list, local_player_id)` on `selection_changed` and on building removed/destroyed; HUD/input selection of own host triggers the same sync. World does not own presentation nodes.

## 5. HUD / inspect / feedback formatting helpers (pure, in rules)

- `format_hud_status(state)` → `"Garrison 4 / 10 · Alarm active · Danger"`, `"Garrison 2 / 6 · Alarm active · Calm 3.2 s"`, `"Garrison 0 / 10 · Alarm off"`.
- `format_tile_label(state)` → `"Call Workers"` / `"Dismiss Workers"`; `get_tile_id()` → `"garrison_alarm"`; `format_tooltip(state, hotkey_label = "G")` explains effective aura incl. linked tower auras, capacity, current sheltered count, 5.0 s calm auto-release.
- `format_call_message(host_count, garrisoned, released)`, `format_inspect_summary(building_id)` → `"Town Center: aura 12 m, capacity 10 workers."`, `"Guard Tower: aura 8 m, capacity 6 workers."` (empty for non-hosts).
- HUD tile / inspect / help snippets: see patch doc sections 6–8. HUD must show the tile only for own constructed TC/defensive tower selection; label/status from helpers; pressing emits `garrison_alarm_requested(building_ids)` / calls `world.request_garrison_alarm(local_player_id, selected_host_ids)`; no aura shows unless the host is selected/clicked.

## 6. World integration (APPLIED in `scripts/application/services/skirmish_world.gd`)

Applied exactly per `garrison_alarm_world_patch.md` (plus typed `Array[int]` signal emissions and executor typed-array conversion). All items below are live in the tree:

- `scripts/application/services/skirmish_world.gd` (+~590 lines, grandfathered large script): signals `garrison_alarm_changed`, `workers_garrisoned`, `workers_released(player_id, host_entity_id, worker_ids, reason)`; `_garrison_alarm_states` / `_garrison_workers` / `_garrison_worker_hosts`; `request_garrison_alarm(player_id, building_ids=[], force=-1)`; `can_call_garrison`, `get_garrison_hosts`, `get_garrison_effective_aura`, `get_garrison_state`, `get_garrisoned_worker_ids`, `get_worker_garrison_host`; call fill via `GarrisonAlarmRules.plan_garrison_fill` (effective aura incl. linked tower auras, capacity, nearest-first); removal preserves `unit_id`, health, carried kind/amount, specialization, task, target, gather phase, dropoff, move target; release via `_find_spawn_position(host)` restores health/cargo/spec and resumes valid task else `order_stop` idle; danger tick in `advance` after `_tick_units`; hostile building damage hook in `_apply_damage_to_entity` (`still_alive` only); `_on_building_died` → host-destroyed loss policy (`workers_released` reason `host_destroyed`, no respawn); `_end_match` → all garrisons discarded `match_ended`; elimination → `owner_eliminated`; `configure()`/`start_match()` clear all garrison maps.
- `scripts/presentation/skirmish/garrison_alarm_input.gd` (new helper) + `skirmish_selection_hotkeys.gd` (`plan_hotkey` returns kind `garrison_alarm` for the InputMap action/event) + `skirmish_input_controller.gd` (`&"garrison_alarm"` match arm calls `GarrisonAlarmInput.handle(self, _world, _selection, _local_player_id)`, 1000 lines budget-max). Selected own completed host(s) toggle those; no selected host → empty ids → all own hosts. Chat/help/inspect/pause gating is the existing `_unhandled_input` gates.
- `scripts/presentation/skirmish/skirmish_hud.gd`: signal `garrison_alarm_requested(building_ids: Array[int])`; own constructed TC/tower building selection exposes a **Garrison** tab (`action.hud`); `_fill_garrison_tab` renders tile id `garrison_alarm` with `Call Workers`/`Dismiss Workers`, status `Garrison X / Y · Alarm active · Danger/Calm N.N s / Alarm off`, tooltip with live G key, effective aura + linked tower aura + capacity + 5.0 s calm text; `press_garrison_alarm_tile()`, `get_garrison_tile_label()`, `get_garrison_status_text()`; tile press emits typed host id list. Network/fallback without `get_garrison_state` still shows capacity from catalogue.
- `scripts/presentation/skirmish/skirmish_match.gd`: attaches `GarrisonAuraVisualLayer`; `_sync_garrison_aura_layer()` on `selection_changed`, entity removed, alarm changed and tile/G requests; `_on_garrison_alarm_requested(building_ids)` forwards to world; world `garrison_alarm_changed` connected to refresh HUD + aura; match end clears aura; `get_garrison_aura_layer()` accessor; `_building_status_text` appends `GarrisonAlarmRules.format_hud_status` for own host buildings so the selection card shows garrison status.
- Network: `skirmish_command_codec.gd` 29th action `garrison_alarm` (`building_ids` optional array ≤64 positive ints, `force` optional int -1/0/1; strict allowlist rejects forged keys), `skirmish_command_executor.gd` converts ids to typed `Array[int]` and calls `world.request_garrison_alarm(slot, ids, force)`, `network_match_intents.gd` `build_garrison_alarm`, `network_match_input.gd` G key / `issue_garrison_alarm` (selected own host ids or empty) with existing `CommandRateLimiter`, `network_match_hud_glue.gd` `on_garrison_alarm_requested`, `network_skirmish_match.gd` connects HUD signal. No new snapshot/wire occupancy fields (network HUD shows `Alarm off`/capacity fallback; remote occupancy/status still not replicated — documented limitation).
- Inspect/help: `inspect_content_builder.gd` adds "Garrison alarm" row (`format_inspect_summary` + G key + 5.0 s/chain/destroyed-host explanation) for host buildings; `help_content_sections.gd` adds the `garrison_alarm` action row inside the existing SELECTION & ORDERS controls card (keeps 4 control cards and 4-card help layout tests green).

## 6b. Historical world contract (original patch reference; now implemented)

- Per-player `_garrison_alarm_states[player_id][host_id]` (pure alarm state), `_garrison_workers[host_id]` (ordered saved snapshots), `_garrison_worker_hosts[worker_id] -> host_id`.
- `request_garrison_alarm(player_id, building_ids = [], force = -1) -> {ok, active, hosts, garrisoned, released, reason, message}`: `force -1` toggle, `1` activate, `0` release; empty `building_ids` targets all own valid hosts; invalid/non-host ids ignored; all targets active → toggle releases, otherwise targets activate (and fill all active own hosts). Empty selection / no valid host → `ok=false`, reason `no_hosts`, error feedback, no state change.
- Call shelters only own eligible workers inside active hosts' effective auras (linked tower auras included), capacity respected, nearest-first deterministic; removes them from the battlefield while saving `unit_id` (definition), health, carried cargo kind/amount, specialization, previous task/target/gather phase/dropoff/move target. Outside/overflow workers are untouched.
- Release respawns workers at nearest safe passable free spots around the host using existing `_find_spawn_position(host)`/`_resolve_unit_spawn_position` fallback, restores health/cargo/specialization, resumes prior task only when target is still valid/alive/in bounds else idle (`order_stop`), restores population signal, emits `workers_released`.
- Calm auto-release runs from `advance(delta)` (`_tick_garrison_alarm(delta)`); manual toggle-off/force 0 releases immediately; recent hostile building damage recorded in `_apply_damage_to_entity` keeps danger for 3 s.
- Host destroyed while garrisoned → **garrisoned workers are lost with the building** (snapshots discarded, no respawn; `workers_released` reason `host_destroyed`; population freed). Documented alternative not implemented: emergency eject to `_find_spawn_position` before collapse (risk of spawning under fire/inside blocker); follow-up may switch by calling `_release_garrison_host` with reason `host_destroyed` before erasing entities if product wants it. Match end → all garrisons discarded (`match_ended`), owner elimination → discarded (`owner_eliminated`), configure/start_match clear all.
- APIs: `get_garrison_hosts(player_id)`, `get_garrison_effective_aura(building_entity_id) -> {radius, effective_radius, rings, centers, linked_tower_ids, ...}`, `get_garrison_state(building_entity_id) -> {host, host_entity_id, building_id, active, danger, calm_remaining, capacity, worker_count, workers}`, `can_call_garrison(player_id, building_ids)`, `get_garrisoned_worker_ids(building_entity_id)`, `get_worker_garrison_host(worker_id)`. Signals: `garrison_alarm_changed(player_id, host_ids, active)`, `workers_garrisoned(player_id, host_entity_id, worker_ids)`, `workers_released(player_id, host_entity_id, worker_ids, reason)`.
- Network: new command action `garrison_alarm` (optional `building_ids`, optional `force` validated -1/0/1; bounded 64 ids; server validates ownership; rate limit existing per-sender). No new snapshot fields; occupancy replicated only via feedback/signals in local mode; network mirror limitation documented in patch doc (no remote occupancy UI until a wire field is added).

## 7. Tests run (applied slice)

Rules/visual/input (from first slice, all passing):
- `tests/unit/test_garrison_alarm_rules.gd` (14 tests): catalogue audit, single TC boundary, tower inside/outside/boundary, transitive chain, tower-only anchor, TC never linked, enemy/unbuilt/dead exclusion, entity adapters, worker eligibility, deterministic capacity fill + overflow, occupied/overlapping/full host ordering, danger radius/proximity/linked extension, 3 s damage memory, 5 s calm auto-release state machine, independent multi-host timeline, formatting helpers.
- `tests/unit/test_garrison_aura_visual.gd` (8 tests): hidden by default/empty/non-host/enemy/dead/unbuilt/unit selections, selected TC gold ring geometry/color/translucency/no physics, linked tower blue ring + boundary, transitive chain + exclusions, tower-only anchor/TC never linked, deselect/clear/switch hiding, `show_for_building`, dedupe/idempotent sync/`sync_from_world`.
- `tests/unit/test_input_map.gd` (5), `tests/unit/test_key_binding_service.gd` (6), `tests/unit/test_settings_menu.gd` (9): G binding, 41 managed actions, rebind/conflict/reset, Settings row.

New integration tests (applied follow-up):
- `tests/integration/test_garrison_alarm_world.gd` (9 tests): TC-only aura call + capacity 10 / overflow remain / soldier-enemy-outside unaffected / toggle release; linked Watchtower+transitive Guard expand effective aura (radius 24 m, danger 26 m) and shelter linked-only worker; tower-only anchor links Guard in its aura (radius 14 m) and calls chained worker (capacity 4); TC capacity overflow stays on battlefield then watchtower host takes overflow (cap 4, 2 overflow + far worker stay); danger keeps alarm active/resets calm 5.0 and 5.0 s calm auto-release returns worker to passable spot near host; hostile damage memory 3.0 s inclusive then calm release; manual toggle/force=1/force=0, snapshot restore of health/cargo/specialization/gather task + invalid target → idle; watchtower destroyed while garrisoned → `host_destroyed`, workers lost (no respawn), match continues; invalid player/non-owner/non-host/unbuilt/eliminated(`invalid_player` + `owner_eliminated`)/match end (`match_ended` + `match_over`)/configure resets.
- `tests/integration/test_garrison_alarm_ui.gd` (1 test): real `SkirmishMatch` — aura layer hidden by default/empty/unit/enemy/deselect and visible only for own selected TC (gold 12 m) + linked Watchtower blue 7 m; Garrison tab/tile on own host; labels `Call Workers`/`Dismiss Workers`; status `Garrison 0 / 10 · Alarm off` → `Garrison 2 / 10 · Alarm active …`; selection card includes garrison status; tile press shelters 2 starting workers; G dismisses selected host, calls selected host, and with empty selection toggles all own hosts (activate inactive then dismiss all); unselected alarm never shows aura.
- `tests/integration/test_garrison_alarm_network.gd` (2 tests): 29-action allowlist, minimal/ids/force sanitize, 64-id cap, bad ids/force/forged keys rejected, intents builder round-trip, rate limiter budget; executor enemy ownership rejected, empty ids force -1 activates + shelters 2 starting workers, toggle/force 0/1, invalid host false.

Existing tests impacted/relevant (targeted once; failing reran alone):
- `test_selection_hotkeys` (5), `test_idle_worker_key` (2), `test_control_groups_army` (3), `test_shared_hud_parity` (1) → all PASS (plan_hotkey/input/HUD changes).
- `test_skirmish_combat_tactics` (7), `test_passive_income_world` (6), `test_input_map` (5), `test_key_binding_service` (6) → all PASS.
- `test_hud_inspect_menu` (4) → PASS.
- `test_help_overlay`: 8/9 in batch, `test_layout_fits_1600x900_and_1280x720_without_side_effects` failed only in batch (window stretch scale 1.0 after prior scene test) and PASSES alone via `TEST_FILTER`; content/controls/ellipsis checks PASS.
- `test_network_match_mirror`: `test_intent_builders_cover_all_actions_and_match_codec` initially expected 28/missing builder; updated to 29 + garrison_alarm builder entry, rerun alone → PASS.
- `test_skirmish_hud_contextual`: updated expected tabs for own host (`Town Center` Train+Age+garrison, `Watchtower` Upgrade+Garrison). Batch run had 1 unrelated failure: `test_constructed_buildings_construction_progress_tabs_and_death_cleanup` expects Barracks `[train, research]` but gets `[train, research, upgrade]` — caused by BUILDING-TIERS uncommitted `data/buildings/barracks.tres` tier upgrade data (reproduced alone; not garrison-related, owned by BUILDING-TIERS).

## 8. Known limitations / next task

- No remote occupancy replication; garrisoned workers have no wire/snapshot field. Network HUD tile is wired and sends `garrison_alarm` intents, but remote state/status falls back to `Alarm off`/catalogue capacity; local match has full status/aura.
- Newly trained/arriving workers are not auto-sheltered while an alarm is already active (next request/force=1 re-plans all active hosts); optional production-tick improvement in patch doc.
- Upgrading a host in place (Watchtower→Guard Tower etc.) keeps entity id and state; capacity/aura update on next tick/query via catalogue keyed by current definition id (no separate world test method added; pure catalogue/rule path covered).
- `skirmish_input_controller.gd` is at exactly 1000 lines (budget max); future additions must extract helper code.
- UI strings in code are English (existing project convention); Turkish request mapped to English labels `Call Workers` / `Dismiss Workers` / `Garrison alarm`.
- Unrelated concurrent failure remains in `test_skirmish_hud_contextual` (Barracks upgrade tab from BUILDING-TIERS data); not touched by this slice.
