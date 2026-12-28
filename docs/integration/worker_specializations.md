# Worker Specializations — Paid Fees + Drawbacks

Status: **complete — domain/data/entity/world backend, match tests, and HUD tradeoff display all
landed and passing** (0 failed in the specialization/HUD tests; only unrelated parallel-agent
age-ordering failures remain in shared suites). The HUD tradeoff wiring was applied by the HUD
agent at 20:59:44 to `skirmish_match.gd`, `skirmish_hud.gd` and `skirmish_hud_format.gd` using the
patch contract below; this task did not edit those files. Reference snippets are kept under
[HUD tradeoff patches](#hud-tradeoff-patches-reference--applied-by-hud-agent-205944).

Requested behavior: selecting a Worker specialization must cost a fee and every specialization must
have a drawback as well as an advantage, data-driven and server-authoritative.

## Authoritative table

Fee weight = `wood + stone + 2 * gold` (gold is weighted double because it is the slowest early
resource). AI-used profiles (Farmer, Miner, Builder) are weighted **40** so the unmodified
`SkirmishAiController` can still afford two opening Workers and its first four specializations
(Miner, Farmer, Builder, Farmer) on the 200/100/50 start wallet; the other four profiles are
weighted **50–55**. Every profile has a unique cost mix.

| Specialization | Fee (wood/stone/gold) | Weight | Advantage (`get_bonus_summary()`) | Drawback (`get_drawback_summary()`) | Off-role / build |
|---|---|---|---|---|---|
| `worker.farmer` | 5 / 5 / 15 | 40 | `+60% wood` (wood, tree, berry, sheep, deer, boar, farm ×1.6) | `-20% other gathering · -25% build speed` | 0.80 / 0.75 |
| `worker.miner` | 5 / 15 / 10 | 40 | `+60% stone & gold` (×1.6) | `-20% other gathering & build` | 0.80 / 0.80 (neutral build inherits off-role) |
| `worker.builder` | 10 / 10 / 10 | 40 | `+80% build speed` | `-30% gathering` | 0.70 / 1.80 |
| `worker.lumberjack` | 10 / 5 / 20 | 55 | `+80% wood & tree` (×1.8) | `-25% other gathering & build` | 0.75 / 0.75 |
| `worker.fisherman` | 5 / 10 / 20 | 55 | `+90% fish` (×1.9) | `-25% other gathering & build` | 0.75 / 0.75 |
| `worker.trader` | 5 / 0 / 25 | 55 | `+10% gold income · +15% trade` (no gold-mining bonus; `bonus_resources = []`, gather ×1.0, gold/wood/stone all 0.80 off-role) | `-20% gathering & build` | 0.80 / 0.80 |
| `worker.scholar` | 5 / 15 / 15 | 50 | `+25% research speed` | `-20% gathering & build` | 0.80 / 0.80 |

No profile dominates another: each bonus applies only to its role kinds/resources, while
everything outside the role is penalized (and Builder/Scholar never get a gather bonus at all;
Farmer pays an extra build penalty of 25% for its broad 7-kind bonus).

## Rules and semantics

- `WorkerSpecializationDefinition` (`scripts/domain/content/worker_specialization_definition.gd`)
  - Existing fee fields/API (`wood_cost`, `stone_cost`, `gold_cost`, `has_cost()`, `get_cost()`)
    are kept; validation still rejects negative or non-finite costs.
  - New exported `off_role_multiplier: float = 1.0`, validated to `[0.5, 1.0]`
    (`DRAWBACK_MIN = 0.5`, `DRAWBACK_MAX = 1.0`). Default `1.0` keeps legacy zero-cost,
    drawback-free synthetic definitions valid. `get_off_role_multiplier()` sanitizes invalid
    values back to `1.0`.
  - `get_gather_multiplier_for(kind)` returns the sanitized `gather_rate_multiplier` when
    `kind` is in `bonus_resources`, otherwise `get_off_role_multiplier()`.
  - `get_build_multiplier()` returns sanitized `build_speed_multiplier` when it is not `1.0`
    (boosted Builder or explicit penalty); a neutral build (`1.0`) inherits
    `get_off_role_multiplier()` so non-builder specs pay their off-role penalty on construction
    without double-applying it. Builder's `1.8` is never multiplied by `0.7`.
  - `get_bonus_summary()` lists only positive advantages (>1.0); `get_drawback_summary()` lists
    penalties and returns `"No drawback"` when none; `has_drawback()` is the corresponding check.
- Entity application (`SkirmishUnitEntity`):
  - `get_effective_gather_rate(kind)` composes `unit base * tech economy multiplier * specialization.get_gather_multiplier_for(kind)`.
  - `get_effective_build_power()` composes `unit base * tech build multiplier * specialization.get_build_multiplier()`.
  - `get_harvest_work_multiplier(kind)` inherits the same gather multiplier, so harvest timing is
    penalized for off-role kinds too. Generic (unspecialized) Workers are untouched.
- Registry/helpers (`SkirmishTechBonuses`): `resolve_worker_specialization(definition)` now also
  returns `build_multiplier` and `off_role_multiplier` (neutral `1.0` when `definition == null`);
  `get_worker_gather_multiplier(definition, kind)` already delegates to
  `get_gather_multiplier_for(kind)`, so registry hooks expose drawbacks too.
- Server authority (`SkirmishWorld`, unchanged because the cost path already existed):
  `can_specialize_worker` returns `not_enough_resources` when `has_cost()` is set and the wallet
  cannot cover the full cost; `request_specialize_worker` spends atomically once via
  `ResourceInventory.spend_cost`, refunds if `apply_specialization` fails, emits
  `worker_specialized` only on success, and reports `"Not enough resources to specialize."`
  (`is_error = true`) on failure. Rejected/insufficient calls mutate nothing. Enemy wallets and
  Workers are never touched (`not_owner`).
- Economy hooks already consumed by the live world: gold gather rate and Trader's passive
  `gold_income_multiplier` via `_get_player_gold_income_multiplier`
  (`get_player_gold_income_per_second`), and Trader's `trade_bonus_multiplier` now drives the
  Market/Bazaar delivery conversion (`gold_added = roundi(floor(N/2) * 1.15)` for
  wood/stone/food cargo; gold cargo banks 1:1). **Trader delivery rule:** Trader Workers may
  only deposit at own completed Market or Bazaar buildings, never Town Centers/camps/docks;
  see `docs/integration/trader_delivery.md`. Scholar's `research_speed_multiplier` remains
  exposed by `SkirmishTechBonuses`/registry but is not consumed by the live research timer.
  Fishing Boats are rejected as before by the existing `is_worker`/naval check (`not_worker`).

## Files changed

- `scripts/domain/content/worker_specialization_definition.gd` — drawback field, validation,
  gather/build multiplier helpers, advantage/drawback summaries.
- `data/worker_specializations/{farmer,miner,builder,lumberjack,fisherman,trader,scholar}.tres` —
  authored fees, `off_role_multiplier`, explicit neutral multipliers and updated descriptions
  (advantage + drawback wording).
- `scripts/entities/skirmish/skirmish_unit_entity.gd` — apply `get_gather_multiplier_for(kind)` and
  `get_build_multiplier()` in effective gather/build(harvest) calculations.
- `scripts/application/services/skirmish_tech_bonuses.gd` — `resolve_worker_specialization`
  returns `build_multiplier` and `off_role_multiplier`.
- `tests/unit/test_worker_specialization_costs.gd` — NEW (12 tests): authored table (fee,
  advantage, drawback, distinct role), definition validation/defaults, summary split, generic
  Worker unaffected, Farmer role math, all 7 role/drawback matrix, multiplicative tech stacking,
  world exact spend once/feedback, insufficient wood/gold/stone without side effects and exact
  wallet success, all 7 fees charged per Worker, inventory refund round-trip + enemy isolation,
  gold-income live hook + registry trade/research hooks.
- `tests/unit/test_worker_specialization.gd` — paid/drawback assertions for all 7, legacy
  summary split, drawback bounds/defaults, helper tests.
- `tests/unit/test_worker_specializations_extra.gd` — paid/drawback assertions and registry
  hook expectations for expansion profiles.
- `tests/unit/test_food_resource.gd`, `tests/unit/test_harvest_logic.gd`,
  `tests/unit/test_skirmish_technology.gd`, `tests/integration/test_skirmish_field.gd`,
  `tests/integration/test_skirmish_world.gd` — expectations updated for fees and off-role
  drawbacks; AI pacing test now simulates to 235 s (Barracks ~210.3 s, drill 218.0 s, first
  trained Militia 225.0 s) because specialization fees shift the unmodified AI's opening wood.
- `tests/integration/test_skirmish_match.gd` — updated free-specialization assumptions: rates with
  drawbacks (`Stone/Gold 0.64/s`, `Build 0.8x`, etc.), wallet after Farmer+Miner+Worker
  (140/80/75), scroll-test wallet after paid Farmer (5/45/85) and `Need 19 wood` tooltip,
  specialize tooltip `Cost:` check. HUD agent was active; if it rewrites this test, re-apply the
  same expectations (values listed under [Match test updates](#4-testsintegrationtest_skirmish_matchgd--landed)).
- `docs/GAME_DESIGN.md` — paid specialization table and drawback model.
- `docs/integration/worker_specializations.md` — this file.

No changes by this task to `skirmish_world.gd`, `skirmish_ai_controller.gd`,
`skirmish_command_menu.gd`. Presentation files `skirmish_match.gd`, `skirmish_hud.gd` and
`skirmish_hud_format.gd` were updated by the HUD agent at 20:59:44 to consume
`drawback_summary` / `get_drawback_summary()` / `format_specialization_terms` (verified by
`test_skirmish_match.gd` at 21:00: only unrelated age failure remains).

## Validation

Commands run from `/home/a/test/game` with
`/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game`:

- `SUITES="res://tests/unit/test_worker_specialization.gd,res://tests/unit/test_worker_specializations_extra.gd,res://tests/unit/test_worker_specialization_costs.gd" --script res://tests/run_suites.gd`
  → **20 tests, 0 failed** (4 + 4 + 12; new costs suite 12/12).
- `SUITES="res://tests/integration/test_skirmish_world.gd" --script res://tests/run_suites.gd`
  → **33 tests, 32 passed, 1 unrelated failure**: `test_spawn_position_avoids_completed_walls`
  (`request_build building.wooden_wall at fixed spot: blocked`) comes from parallel
  world/building changes, not specialization. All specialization, cost-path, AI pacing
  (`test_ai_gathers_builds_trains_and_attacks_through_public_intents` at 235 s),
  `test_ai_specialization_sequence_is_deterministic`, gather and build-speed tests pass.
- `SUITES="res://tests/integration/test_skirmish_field.gd"` → **7 tests, 0 failed**.
- Affected batch (`test_food_resource`, `test_harvest_logic`, `test_base_resource_hierarchy`,
  `test_skirmish_technology`, `test_skirmish_ages`, `test_economy_layers`,
  `test_skirmish_tech_bonuses`, `test_content_models`, `test_worker_tool_rig`,
  `test_resource_variety`, `test_nation_world`, `test_skirmish_field`,
  `test_integrated_command_menu`) → **105 tests, 12 failed, all unrelated parallel-agent age
  work**: failures reference `age.outpost` vs `age.feudal`, Castle/Imperial age pages or AI age
  pacing (`test_skirmish_technology`, `test_skirmish_ages`, `test_skirmish_tech_bonuses`,
  `test_nation_world`, `test_integrated_command_menu`). The specialization/gather/build tests in
  the same batch pass, including `test_food_resource`, `test_harvest_logic`,
  `test_worker_tool_rig`, `test_resource_variety`, `test_economy_layers`, `test_content_models`.
- `--script res://tools/run_content_validation.gd` → **PASSED, 0 errors, 6 warnings** (180 `.tres`
  loaded, 7 worker specializations; warnings are pre-existing uncovered-folder notes for
  `ai_profiles`, `events`, `maps`, `relics`, `weather`, ...).
- `SUITES="res://tests/integration/test_skirmish_match.gd" --script res://tests/run_suites.gd`
  → **23 tests, 22 passed, 1 unrelated failure**: `test_food_changed_signal_updates_bar_and_food_cost_training_spends_food`
  fails on `Feudal age unlocks Tavern` / Market placement because of the parallel age-ordering
  change (`age.outpost` now precedes `age.feudal`). Both worker specialization/HUD tests and the
  Worker scroll/drill panel test pass. The HUD agent modified `skirmish_hud.gd` at 20:56 while
  this was running; re-run this suite after its next pass.
- `SUITES="res://tests/unit/test_skirmish_hud_icons.gd,res://tests/unit/test_skirmish_tech_bonuses.gd"`
  → `test_skirmish_hud_icons` passes; `test_skirmish_tech_bonuses` has one unrelated failure
  (`test_combine_effects_with_age_perks_and_tech_service`, expects `age.feudal` but gets
  `age.outpost` from the parallel age change); its specialization-related tests pass.
- `test_code_hygiene` → run last; see addendum.

## HUD tradeoff patches (reference — applied by HUD agent 20:59:44)

The HUD already renders `option.cost` on specialize tiles as cost badges, dims tiles the player
cannot afford via `_can_afford(cost)` / `_not_enough_text(cost)`, and puts `Cost: ...` in
`SkirmishHudFormat.format_tile_tooltip`. The patches below add `drawback_summary` (advantage +
drawback tradeoff) on tiles, tooltips, detail panel and the selected Worker card. They are now
present in the working tree (applied concurrently by the HUD agent at 20:59:44); kept verbatim as
the integration contract in case of conflicts or reverts.

### 1. `scripts/presentation/skirmish/skirmish_match.gd`

Add `_worker_specialization_definition` + `_specialization_drawback_summary` helpers next to
`_specialization_bonus_summary` (anchors: `func _specialization_bonus_summary`, `func _collect_specialize_options`):

```gdscript
func _worker_specialization_definition(worker: Variant) -> Variant:
	var spec_id: StringName = _worker_specialization(worker)
	if spec_id.is_empty():
		return null
	return _world_call(&"get_worker_specialization_definition", [spec_id])


func _specialization_drawback_summary(definition: Variant) -> String:
	if definition != null and definition.has_method("get_drawback_summary"):
		var authored: String = str(definition.call("get_drawback_summary")).strip_edges()
		if not authored.is_empty():
			return authored
	if definition != null:
		return SkirmishHudFormat.format_specialization_drawback(
			float(definition.get("off_role_multiplier")),
			float(definition.get("build_speed_multiplier"))
		)
	return "No drawback"
```

In `_collect_specialize_options`, add `"drawback_summary"` to the option dictionary:

```gdscript
		options.append({
			"spec_id": spec_id,
			"display_name": display_name,
			"description": str(definition.get("description")),
			"bonus_summary": _specialization_bonus_summary(definition),
			"drawback_summary": _specialization_drawback_summary(definition),
			"cost": spec_cost,
		})
```

In `_unit_status_text`, show the tradeoff line on specialized Workers:

```gdscript
		if _worker_specialization(entity).is_empty():
			return worker_status
		var tradeoff: String = _worker_specialization_tradeoff_text(entity)
		if tradeoff.is_empty():
			return "%s\n%s" % [_worker_rates_text(entity), worker_status]
		return "%s\n%s\n%s" % [_worker_rates_text(entity), tradeoff, worker_status]
```

and add the helper next to `_unit_status_text`:

```gdscript
func _worker_specialization_tradeoff_text(entity: Variant) -> String:
	var definition: Variant = _worker_specialization_definition(entity)
	if definition == null:
		return ""
	return SkirmishHudFormat.format_specialization_terms(
		_specialization_bonus_summary(definition),
		_specialization_drawback_summary(definition)
	)
```

### 2. `scripts/presentation/skirmish/skirmish_hud_format.gd`

Add next to `format_specialization_bonus`:

```gdscript
## Fallback drawback text from definition fields when no authored summary exists.
static func format_specialization_drawback(
	off_role_multiplier: float, build_speed_multiplier: float
) -> String:
	var parts: Array[String] = []
	if is_finite(off_role_multiplier) and off_role_multiplier >= 0.0 and off_role_multiplier < 1.0:
		parts.append("-%d%% other gathering" % int(round((1.0 - off_role_multiplier) * 100.0)))
	if is_finite(build_speed_multiplier) and build_speed_multiplier > 0.0 and build_speed_multiplier < 1.0:
		parts.append("-%d%% build speed" % int(round((1.0 - build_speed_multiplier) * 100.0)))
	if parts.is_empty():
		return "No drawback"
	return " · ".join(parts)


## "Advantage: +60% wood · Drawback: -20% other gathering · -25% build speed".
static func format_specialization_terms(bonus_summary: String, drawback_summary: String) -> String:
	var bonus: String = bonus_summary.strip_edges()
	if bonus == "No bonus":
		bonus = ""
	var drawback: String = drawback_summary.strip_edges()
	if drawback == "No drawback":
		drawback = ""
	var parts: Array[String] = []
	if not bonus.is_empty():
		parts.append("Advantage: %s" % bonus)
	if not drawback.is_empty():
		parts.append("Drawback: %s" % drawback)
	return " · ".join(parts)
```

`format_specialize_button_text` and `format_tile_tooltip` keep their signatures and current
output, so existing HUD expectations (`"Farmer · +60% wood"`, `"Cost: ..."`) stay valid.

### 3. `scripts/presentation/skirmish/skirmish_hud.gd` — `_fill_worker_tab`

Replace the specializations loop (`for option: Dictionary in _spec_options:`) with:

```gdscript
	for option: Dictionary in _spec_options:
		var spec_id: StringName = StringName(str(option.get("spec_id", &"")))
		if spec_id == &"":
			continue
		var display_name: String = str(option.get("display_name", String(spec_id))).strip_edges()
		var description: String = str(option.get("description", "")).strip_edges()
		var bonus: String = str(option.get("bonus_summary", "")).strip_edges()
		var drawback: String = str(option.get("drawback_summary", "")).strip_edges()
		var terms: String = SkirmishHudFormat.format_specialization_terms(bonus, drawback)
		var icon_key: StringName = spec_id if SkirmishHudIcons.is_known_key(spec_id) else StringName("specialization.%s" % String(spec_id))
		var raw_cost: Variant = option.get("cost", {})
		var cost: Dictionary = raw_cost as Dictionary if raw_cost is Dictionary else {}
		var block: String = "" if _can_afford(cost) else _not_enough_text(cost)
		var state_text: String = block if not block.is_empty() else (terms if not terms.is_empty() else "Click to specialize")
		var tooltip_state: String = state_text if block.is_empty() else ("%s\n%s" % [terms, block] if not terms.is_empty() else block)
		var tile_id: String = "spec:%s" % String(spec_id)
		tile_ids.append(tile_id)
		tiles.append({
			"id": tile_id, "action": &"specialize", "icon_key": icon_key, "name": display_name,
			"meta": {"specialization_id": spec_id},
			"cost": cost, "state": "normal", "dim": not block.is_empty(), "disabled": false,
			"tooltip": SkirmishHudFormat.format_tile_tooltip(display_name, cost, description, tooltip_state),
			"state_text": state_text, "hint": terms if not block.is_empty() else "",
		})
```

Result: tile cost strip shows the fee; unaffordable tiles stay dimmed with `Need X ...` as the
detail state and advantage+drawback in the hint; affordable tiles show the full
`Advantage: ... · Drawback: ...` text in the detail panel; tooltips list fee, description,
tradeoff and block reason. No changes are needed in `skirmish_command_menu.gd` (it already renders
`cost`, `state_text` and `hint`).

### 4. `tests/integration/test_skirmish_match.gd` — landed

Applied in `test_worker_specialize_buttons_specialize_worker_and_show_effective_rates`:

- Every specialize tile tooltip must contain `"Cost:"` (fee is already rendered by the current
  HUD cost badge/tooltip code).
- Farmer: `"Wood 1.28/s · Stone 0.64/s · Gold 0.64/s · Build 0.8x"` (note
  `SkirmishHudFormat.format_effective_rates` uses `%.1fx`, so `0.75` renders as `0.8x`);
  effective stone `0.64`, build `0.75`.
- Miner: `"Wood 0.64/s · Stone 1.28/s · Gold 1.28/s · Build 0.8x"`; wood rate `0.64`.
- Wallet after Farmer (5/5/15) + Miner (5/15/10) + Worker (50 wood) from 200/100/100:
  `_assert_resources(world, 140, 80, 75, "after training Worker")`.
- Builder: `"Wood 0.56/s · Stone 0.56/s · Gold 0.56/s · Build 1.8x"`.
- Layout test keeps `"Farmer · +60% wood"` / `"Miner · +60% stone & gold"` /
  `"Builder · +80% build speed"` (unchanged helper output).

Applied in `test_worker_panel_scrolls_multiple_buildings_and_specialized_workers_stay_drillable`:

- After paid Farmer specialization the wallet is `5 / 45 / 85`, and the unaffordable Militia drill
  tooltip reads `"Need 19 wood"` (24 − 5) instead of `"Need 14 wood"`.

Optional follow-up now that the HUD tradeoff display has landed: extend the specialize test with
`farmer_text.contains("Advantage: +60% wood · Drawback: -20% other gathering · -25% build speed")`
and `farmer_tile.tooltip_text.contains("Drawback:")`.

## Remaining work / limitations

- HUD tradeoff display is live via the HUD agent's 20:59:44 edits (`drawback_summary` in
  `_collect_specialize_options`, `_specialization_drawback_summary` /
  `_worker_specialization_tradeoff_text` in `skirmish_match.gd`, `format_specialization_drawback` /
  `format_specialization_terms` in `skirmish_hud_format.gd`, `_fill_worker_tab` terms/block reason/
  tooltip/hint in `skirmish_hud.gd`). Optional follow-up: add explicit
  `Advantage: ... · Drawback: ...` assertions to `test_skirmish_match.gd` (currently the test
  asserts `Cost:` tooltips, effective-rate strings with drawbacks and post-fee wallets).
- Live world does not yet consume Scholar `research_speed_multiplier` or Trader
  `trade_bonus_multiplier` (`SkirmishTechBonuses.apply_research_speed_multiplier` /
  `apply_trade_bonus_multiplier` and registry getters exist and are tested). Gold income and gold
  gather are live.
- AI pays specialization fees and is unaware of them (controller untouched by scope): first four
  specialties settle by 18 s with the chosen costs, but AI pacing shifts by ~35 s (Barracks
  ~210 s vs ~175 s with free specs); test horizon updated accordingly. A future AI follow-up
  could budget for specialization fees or defer Builder until after Feudal Age.
- Unrelated parallel-agent failures observed while running shared suites: `age.outpost` age
  ordering changes (`test_skirmish_ages`, `test_skirmish_technology`, `test_skirmish_tech_bonuses`,
  `test_nation_world`, `test_integrated_command_menu`), wall placement
  (`test_skirmish_world.test_spawn_position_avoids_completed_walls`) and campfire health 1500 vs
  600 in an earlier run. These are outside this task's files.

## Addendum — final hygiene + file state (20:59)

- `SUITES="res://tests/unit/test_code_hygiene.gd" --script res://tests/run_suites.gd` →
  **4 tests, 0 failed** (run last): public functions typed, script size budget, scripts
  discoverable/non-empty, no debug/unfinished markers. Changed scripts stay under budget:
  `worker_specialization_definition.gd` 237 lines, `skirmish_unit_entity.gd` 754,
  `skirmish_tech_bonuses.gd` 225; new test 496 lines (under `tests/`).
- `SUITES="res://tests/unit/test_skirmish_hud_icons.gd,res://tests/unit/test_skirmish_tech_bonuses.gd"`
  → `test_skirmish_hud_icons` passes; `test_skirmish_tech_bonuses` has only the unrelated
  `age.outpost` failure described above.
- HUD-owned files `skirmish_match.gd`, `skirmish_hud.gd`, `skirmish_hud_format.gd` were not
  edited by this task. (They were later updated by the HUD agent at 20:59:44 — see Addendum 2.)

## Addendum 2 — HUD integration + final match suite (21:00)

- HUD agent landed the tradeoff patches in `skirmish_match.gd` (79,825 bytes),
  `skirmish_hud.gd` (97,466 bytes), `skirmish_hud_format.gd` (16,967 bytes) at 20:59:44. Verified
  by grep: `_specialization_drawback_summary`, `"drawback_summary"` option key,
  `_worker_specialization_tradeoff_text` in the Worker status card, `format_specialization_terms` /
  `format_specialization_drawback` helpers, and `_fill_worker_tab` reading `drawback_summary` with
  tooltip `Cost:` + block reason and `hint` tradeoff.
- `SUITES="res://tests/integration/test_skirmish_match.gd"` after the HUD edits →
  **23 tests, 22 passed, 1 unrelated failure** (`test_food_changed_signal_updates_bar_and_food_cost_training_spends_food`,
  `Feudal age unlocks Tavern` due to parallel `age.outpost` ordering). Both specialization tests
  (`test_worker_specialize_buttons_specialize_worker_and_show_effective_rates`,
  `test_worker_panel_scrolls_multiple_buildings_and_specialized_workers_stay_drillable`) pass.

## Addendum 3 — final validation pass (21:01)

Commands run from `/home/a/test/game` with
`/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game`:

- Targeted batch `SUITES="res://tests/unit/test_worker_specialization.gd,res://tests/unit/test_worker_specializations_extra.gd,res://tests/unit/test_worker_specialization_costs.gd,res://tests/unit/test_content_models.gd,res://tests/integration/test_worker_tool_rig.gd,res://tests/integration/test_skirmish_field.gd" --script res://tests/run_suites.gd`
  → **54 tests, 0 failed** (4 + 4 + 12 + content models + worker tool rig + field 7).
- `SUITES="res://tests/integration/test_skirmish_world.gd" --script res://tests/run_suites.gd`
  → **33 tests, 32 passed, 1 unrelated failure**: `test_spawn_position_avoids_completed_walls`
  (`request_build building.wooden_wall at fixed spot: blocked`, parallel world/wall work). The
  earlier campfire-health failure is gone; all AI pacing (235 s horizon), deterministic
  specialization sequence, cost-path and gather/build tests pass.
- `--script res://tools/run_content_validation.gd` → **RESULT: PASSED (0 error(s), 6 warning(s))**;
  180 `.tres` loaded including 7 `worker_specialization` definitions; warnings are pre-existing
  uncovered-folder notes (`ai_profiles`, `events`, `maps`, `relics`, `weather`).
- `SUITES="res://tests/integration/test_skirmish_match.gd" --script res://tests/run_suites.gd`
  → **23 tests, 22 passed, 1 unrelated failure** (`test_food_changed_signal_updates_bar_and_food_cost_training_spends_food`,
  `Feudal age unlocks Tavern` / Market placement from the parallel age-ordering change). Both
  worker specialization/HUD tests pass.
- `SUITES="res://tests/unit/test_code_hygiene.gd" --script res://tests/run_suites.gd` (run last)
  → **4 tests, 0 failed**.
