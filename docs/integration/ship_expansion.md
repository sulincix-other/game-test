# Ship Expansion — Integration Notes

Contract: `docs/SHIP_EXPANSION_CONTRACT.md` · Feature doc: `docs/SHIP_EXPANSION.md`

## Status: all hooks applied

No ship-expansion hooks are left unapplied. Shared files edited (each re-read right before the
edit; other agents' concurrent additions such as `unit.priest`, `unit.warlord`, nation hooks and
`building.field` were preserved):

- `scripts/domain/content/unit_definition.gd` — `trade_gold_per_second` export (+ range) and
  `_validate_trade_income()` (error names `trade_gold_per_second`).
- `scripts/application/services/skirmish_content_registry.gd` — 5 `UNIT_FILES` entries after
  `unit.warlord` (units now 68 = 60 shared + 8 nation-unique; priest entry kept).
- `data/ages/{feudal,castle,imperial}.tres` — new ships appended to `unlocked_units`.
- `data/buildings/{dock,shipyard}.tres` — `trains` lists of 9 / 10 entries in contract order.
- `scripts/application/services/skirmish_world.gd` — new `signal gold_changed(player_id, gold)`,
  `_unit_gold_income_accumulators` (cleared in `start_match`), `_tick_trade_income(delta)` called
  from `_tick_income`, trade-accumulator flush in `_flush_income`,
  `get_player_trade_gold_per_second(player_id)` (effective rate = living-unit sum ×
  `_get_player_gold_income_multiplier`, 1.0 by default), `get_unit_trade_gold_per_second(def)`,
  and `"trade_gold_per_second"` in `get_economy_layers()["income"]`.
- `scripts/ai/skirmish_ai_controller.gd` — `WARSHIP_IDS` extended with the 4 new warships;
  `_try_train_ships()` trains `unit.merchant_cog` after the first living fishing boat (max 2
  living, never queued twice, filtered by `dock.definition.trains` + `is_unit_unlocked`, so a
  Dock never requests `unit.bombard_galleon`). While a cog is pending but unaffordable,
  `_run_economy_step()` pauses optional spending (still gathers); cogs do not count against the
  `MAX_SHIPS` warship cap. Helpers: `_constructed_dock_or_shipyard()`,
  `_pending_merchant_cog_definition()`, `_is_saving_for_merchant_cog()`, `_count_merchant_cogs()`.
- `scripts/presentation/content/naval_expansion_factory.gd` (new, `class_name
  NavalExpansionFactory`), dispatched from `character_model_factory.gd`; keys/names added to
  `placeholder_model_factory.gd`.
- `scripts/presentation/content/content_gallery.gd` + `scenes/bootstrap/content_gallery.tscn` —
  `SHIP_ORDER` 10, second ship row `ROW_SHIPS_EXPANSION`, front row index now dynamic
  (`_layout_rows.size() - 1`), `CAMERA_DISTANCE` 100 → 104 so the 10th row's labels stay inside
  ±0.96 NDC, subtitle "118 project-owned primitive placeholder models".
- Tests: new `tests/unit/test_ship_expansion.gd` (8 tests); updated `tests/unit/test_naval.gd`
  (10 ships, dock trains 9, age unlocks), `tests/unit/test_content_models.gd` (118 keys,
  characters + 5 ships, 72/58/10 split, ship features/bounds, two ship rows, 123 labels, recolor
  78), `tests/unit/test_economy_layers.gd` (income keys 3 + trade 0), and
  `tests/unit/test_progression_conditions.gd` unlocked-unit count 54 → 60.

## Follow-ups owned elsewhere / observed during integration

- **`building.field` (Field plot contract)**: added a 34th building and 119th model key at
  18:55. The shared count tests (`test_content_models.gd`, `test_skirmish_definitions.gd`,
  `test_roster_expansion.gd`, `test_skirmish_ages.gd`, `test_ages.gd`,
  `test_progression_conditions.gd`) and the gallery order still expect 118 keys / 33 buildings
  (46 structures, 25 buildable, age building counts 9/17/26/29). These are field-plot follow-ups,
  not ship-expansion regressions; ship keys, 10-ship counts, 60 shared units and 72 character
  keys all pass.
- **Building visual pass (parallel agents)**: at test time some building factories exceeded the
  ≤ 145 mesh budget (`barracks` 254, `workshop` 204, `healing_shrine` 156, `ballista_tower` 164,
  `tavern` 152, `command_post` 168, `grand_bastion` 160, `dock` 148, `farm` 148, `mill` 152,
  `hunting_lodge` 160) and had footprint overhang failures (`watchtower`, `tavern`, `dock`,
  `farm`, `field`); `test_content_models.gd` also reports mounted unit heights (cavalry/lancer/
  knight/cataphract/stagrider/dune_lancer, warlord vs champion) from the weapons-rig pass.
  None of these involve ship models; ship mesh counts are 47/99/109/95/109 against flagship 112.
- **HUD**: no HUD/scene/presentation files outside the gallery were edited. The train panel uses
  definitions/`trains` automatically; the five new ships fall back to the generic unit glyph
  until a HUD icon pass adds unique icons. No dedicated trade-income HUD readout exists yet;
  listeners can bind to `SkirmishWorld.gold_changed(player_id, gold)` and
  `get_economy_layers(player_id)["income"]["trade_gold_per_second"]`.
- **Balance**: `docs/BALANCE_REPORT.md` was not regenerated; the simulator/validator load the new
  ships automatically (validator: 176 resources, `unit=68`, 0 errors, 7 uncovered-folder warnings).
- **`UnitDefinition` has no `tags` field**, so the optional `trade` tag for Merchant Cog was not
  added.

## Verification snapshot

- `tools/run_content_validation.gd`: PASS — 0 errors, 7 warnings (all `uncovered_folder`), 176
  resources, `unit=68`, `building=34`.
- `tests/unit/test_ship_expansion.gd`: 8/8 pass.
- `tests/unit/test_naval.gd`: 5/5 pass. `tests/unit/test_economy_layers.gd`: 4/4 pass.
- `tests/integration/test_skirmish_naval.gd`: 6/6 pass.
  `tests/integration/test_skirmish_world.gd`: 33/33 pass.
- `tests/unit/test_content_models.gd`: gallery fit, ship features, recolor and palette tests
  pass; remaining failures are the external building-mesh/footprint/field items listed above.
- `tests/unit/test_skirmish_world.gd` (integration): 33/33 pass.
- Combined contract run (`test_ship_expansion`, `test_naval`, `test_skirmish_naval`,
  `test_content_models`, `test_code_hygiene`): 43 tests, 5 failed — 4 in
  `test_content_models.gd` (`building.field` + building visual/mounted-rig regressions) and 1
  in `test_code_hygiene.gd` (`building_core_kit.gd:162 add_smoke` missing param type); all
  ship-expansion suites and assertions pass.
- `tests/unit/test_progression_conditions.gd` unit unlock count fixed 54 → 60; its remaining
  building count failure (29 → 30) is the `building.field` follow-up.
- Gallery render captured at `/tmp/opencode/vis_gallery_118.png` (1600×900): two ship rows of
  five under one SHIPS heading, all labels inside the frame, subtitle shows 118.
