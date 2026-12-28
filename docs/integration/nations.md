# Nations integration notes (lead / HUD / follow-up agents)

Feature docs and test overview: `docs/NATIONS.md`. Contract: `docs/NATIONS_CONTRACT.md`.

## Already applied to shared files

- `scripts/application/services/skirmish_content_registry.gd` — 8 unique units and 4 unique buildings appended to `UNIT_FILES` / `BUILDING_FILES`; `get_unlocking_age_definition` falls back to `NationRegistry` for nation-unique items; `get_age_validation_errors` skips shared-coverage errors for nation-owned items and adds an error if a nation item appears in any age unlock list.
- `scripts/application/services/skirmish_world.gd` — nation state/activation, starting bonuses, gating (`nation_locked` / `age_locked` + feedback), buildable/trainable helpers, HP/speed/damage/gather/income/research/age-speed hooks. **Unconfigured worlds stay neutral** (see `docs/NATIONS.md`).
- `scripts/application/services/skirmish_worker_service.gd` — gather rate multiplied by `world.get_nation_gather_multiplier(owner, gathered_kind)`.
- `scripts/application/services/technology_service.gd`, `scripts/application/services/age_service.gd` — `advance_player(player_id, delta)` added; `advance(delta)` loops through it; world passes `delta * nation_research_speed_multiplier`.
- `tools/content_validator.gd` — `nation` kind, `NationRegistry.NATION_FILES` auto-discovery, nation definition/reference/unlock/cross-nation/age-duplication checks.
- `scripts/presentation/menus/main_menu.gd` (+ `test_main_menu.gd`, `test_qa_menu_clicks.gd`) — Skirmish routes to `res://scenes/menus/nation_select.tscn`; `--skirmish --nation=<id|random> --enemy-nation=<id|random>` configure `MatchSetupState` (requires `--skirmish`; invalid ids rejected with the existing launch-error flow). Direct `--skirmish` without flags clears setup and uses default Aurelith vs Ironvale.
- `scripts/ai/skirmish_ai_controller.gd` — nation-unique building planning/training support applied (details in section 3 below).
- Legacy roster/age suites (`test_skirmish_ages.gd`, `test_roster_wave2.gd`, `test_roster_expansion.gd`, `test_ages.gd`, `test_skirmish_definitions.gd`) — shared counts/unlocks reconciled with the ships/priest/field expansions; nation-unique items are excluded from age-list coverage assertions and counted in registry totals.

## 1. `scripts/presentation/skirmish/skirmish_match.gd` (HUD agent owns this file — not edited here)

The playable skirmish scene does **not** yet pass resolved nations to the world. Until this patch lands, the world behaves as an unconfigured neutral sandbox (default identities shown, no nation modifiers, shared build/train list only). Apply after HUD pass finishes (mtime ≥ 8 min old):

**A. Members (near the other `_..._id` / state vars at the top of the class):**

```gdscript
var _player_nation_id: StringName = &"nation.aurelith"
var _enemy_nation_id: StringName = &"nation.ironvale"
```

**B. In `_ready()`, read setup once before the HUD map name is set (around line 113):**

```gdscript
	# Nation outcomes come from MatchSetupState (nation select / CLI flags).
	# consume() clears pending choices but keeps resolved ids readable so a
	# restart reload keeps the same nations; never reset() here.
	var nation_setup: Dictionary = MatchSetupState.consume()
	_player_nation_id = nation_setup.get("player_nation_id", NationRegistry.get_default_player_nation_id()) as StringName
	_enemy_nation_id = nation_setup.get("enemy_nation_id", NationRegistry.get_default_enemy_nation_id()) as StringName
	_hud.set_map_name("%s | %s vs %s | Skirmish" % [
		_map_title_with_seed(),
		_nation_display_name(_player_nation_id),
		_nation_display_name(_enemy_nation_id),
	])
```

**C. In `_ready()` backend start block (around lines 119-124):**

```gdscript
	_backend_ready = _world != null and _world.has_method("configure") and _world.has_method("start_match")
	if _backend_ready:
		_connect_world_signals()
		_world.call("configure", _map, {1: _player_nation_id, 2: _enemy_nation_id})
		_world.call("start_match")
```

**D. Public getters + helper (next to `get_map()`):**

```gdscript
func get_player_nation_id() -> StringName:
	return _player_nation_id


func get_enemy_nation_id() -> StringName:
	return _enemy_nation_id


func _nation_display_name(nation_id: StringName) -> String:
	var definition: NationDefinition = NationRegistry.get_nation_definition(nation_id)
	if definition != null:
		return definition.display_name
	return String(nation_id)
```

Optional polish in the same file: pause-menu subtitle (line ~404) and minimap label (line ~601) can include `_nation_display_name(...)`; existing HUD tests assert the old `"<map> | Skirmish"` / `"Skirmish vs AI"` strings, so update those assertions if the subtitle changes. If a test drives `SkirmishMatch` directly without setup, `MatchSetupState.consume()` returns defaults (Aurelith vs Ironvale) and `had_setup == false`; worlds receive explicit nations and start applying modifiers — verify existing HUD/skirmish integration suites after applying (their `_spawn_match()` helpers create fresh worlds and should stay deterministic because defaults are fixed).

## 2. HUD pass 3c (NOT this agent — HUD agent/lead)

- Build bar: filter tiles with `_world.get_buildable_building_ids_for_player(1)` (all shared buildable buildings + own unique: 22 tiles at baseline, 23 if the shared `building.field` expansion is present) instead of global `SkirmishContentRegistry.get_buildable_building_ids()` (25 baseline, 26 with `building.field`). Existing HUD tests that assert exact build-tile counts should derive them from the world helper once wired; until then the HUD shows the global list and the server rejects foreign uniques with `nation_locked` feedback `"Not available to your nation."`.
- Train panel already goes through `world.get_units_for_building` / `is_unit_unlocked`, so unique-unit training works without HUD changes once the nation is passed to the world.
- Nation badge/subtitle, tooltips for nation traits/uniques, and icons for the 12 unique model keys (generic fallback is fine; models agent added dedicated placeholder factories).
- `get_buildable_building_ids_for_player` and `get_trainable_unit_ids_for_player` are already covered by `tests/integration/test_nation_world.gd`.

## 3. `scripts/ai/skirmish_ai_controller.gd` (applied)

Applied to the shared AI controller after it went stale (after the ships/priest/field edits):

- `NATION_UNIQUE_PLAN_ANCHOR: StringName = &"building.archery_range"` — the unique building is tried right before the Archery Range entry, i.e. after the first core plan entries (Barracks, Resource Camp, Market, Dock) and before late-plan/wave-2 structures, so core economy is not starved and the unique building still completes within the bounded Ironvale test window.
- `_nation_unique_building_id()` returns the first `unique_buildings` entry of `_world.get_player_nation(AI_PLAYER_ID)`; `_wants_nation_unique_building()` is true when no copy exists yet and `is_building_unlocked` says the unlock age has been reached (unconfigured/neutral worlds never unlock nation items, so legacy AI runs are unchanged).
- `_try_start_construction()` tries `_try_start_building(builder, _nation_unique_building_id())` at the anchor entry; `_next_planned_building_id()` returns the unique building at the same anchor (and as a final fallback) so `_should_save_for_construction` / `_should_hold_for_building` bank for it.
- Unique unit training needed no AI change: `_try_train_units()` already iterates `building.definition.trains` and filters with `is_unit_unlocked`, so the constructed unique building trains its unlocked unique units through the existing rotation.

Verified: `tests/integration/test_nation_world.gd::test_ironvale_ai_builds_forgehold_and_trains_ironbreaker` passes (Feudal → Forgehold → Ironbreaker, deterministic replay), plus `test_roster_wave2`, `test_roster_expansion`, `test_skirmish_ages`, `test_skirmish_world`, `test_harvest_world`, `test_skirmish_field` AI/determinism tests all pass. Backup of the pre-patch file: `/tmp/opencode/skirmish_ai_controller.backup_nations.gd`.

## 4. Remaining follow-ups / limitations

- Dedicated server / multiplayer: nations must be assigned by the server from lobby/setup state (`world.configure(map, nations)` or `world.set_player_nation(player_id, nation_id)`); clients must never send nation outcomes during a match. Not wired into any transport yet (no multiplayer match transport exists in this slice).
- `tools/balance_simulator.gd` was reviewed only; it reads shared definitions and does not need nation changes for baseline balance output. Nation-unique units are not included in its default simulation matrix.
- `docs/NATIONS.md` documents the neutral-when-unconfigured behavior for sandbox worlds; once `skirmish_match.gd` passes explicit nations, every playable match applies them.


## 5. Nation-specific Worker cost (applied)

Workers no longer cost universal wood in nation-configured matches. Each
`NationDefinition` carries `worker_cost_wood` / `worker_cost_food` (validated
non-negative within 0..10000, total must be > 0; no stone/gold fields) and
`get_worker_cost()`; authored data totals 50 wood+food per nation: Aurelith
15 wood + 35 food (low wood / high food), Dunescar 50 food (pure food),
Ironvale 35 wood + 15 food (high wood / low food), Thornwood 50 wood (pure
wood). `SkirmishWorld.get_unit_cost(player_id, unit_id)` resolves the effective
mix (`unit.worker` + active nations -> nation cost; legacy/unconfigured
worlds and all other units -> authored `UnitDefinition.get_cost()`), and
`request_train` (atomic afford/spend/refund of both pools), AI affordability
and the AI gather plan (covering both low pools) use it. Stone and gold are
never charged for Workers. Drill/specialization/tech/age/upgrade costs are
unchanged. Full details and tests: `docs/integration/worker_nation_cost.md`,
`tests/integration/test_worker_nation_cost_world.gd`,
`tests/integration/test_worker_nation_cost_hud.gd`.
