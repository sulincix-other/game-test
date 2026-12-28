# Tree planting (sapling → mature tree)

## Gameplay

- Select one of your Workers, open the **Plant** tab (`Plant Sapling` tile, `action.plant` icon) and left-click valid ground; right-click/Esc cancels the cursor mode.
- Costs **25 food** (the food/meat stockpile fed by hunting, livestock and fishing). Cost, cap, spacing and terrain are validated **server-side** in `SkirmishWorld.can_plant_sapling` / `request_plant_sapling` (atomic `spend_cost`, refund only if spawn fails).
- Spawns a species **sapling** (`pine` / `oak` / `birch` / `maple`, deterministic from the planted position) with a **3:00 (180 s)** growth timer. While growing it is **walk-through**: `NaturalObstacleRules`/`ResourceNodeEntity` report zero blocking radius, no obstacle entry / route blocker, and `is_position_blocked_for_unit` is false. Up to 50 active saplings per player.
- After 180 s of authoritative simulation time the sapling mutates in place into a normal standing, harvestable tree of the same species (wood yields: pine 160, oak 195, birch 145, maple 175; normal chop hits/notable hand-axe notch/fall to log pile). Its land obstacle is registered and any land unit standing inside the footprint is pushed out; workers can then chop it like map trees. Saplings cannot be gathered/felled early.
- Placement validation rejects outside bounds, water/mountain/building/wall/natural-obstacle ground, close entity spacing (1.6 m clearance; 1.4 m between saplings), the sapling cap, and insufficient food with specific feedback.
- Planted nodes are owned by the planter (`owner_player_id`) for tint/wire owner and become neutral-yield logs when felled. Event bus topics `sapling_planted` / `sapling_matured` plus world signals exist for future audio/VFX/notifications.

## Implementation files

- `scripts/domain/economy/tree_planting_rules.gd` — pure tuning/helpers (`FOOD_COST=25`, `GROW_SECONDS=180`, yields, cap, deterministic species, feedback/status strings).
- `scripts/entities/skirmish/resource_node_entity.gd` — `STAGE_SAPLING`, `is_sapling`, `advance_sapling_growth`, `mature_sapling`, growth getters; visual rebuild delegated to `resource_node_visual_sync.gd` (model swap sapling→tree).
- `scripts/entities/skirmish/harvest_state.gd`, `scripts/domain/world/natural_obstacle_rules.gd` — new kind/stage, zero sapling blocking radius, sapling display/model keys.
- `scripts/presentation/content/sapling_model_factory.gd` + `placeholder_model_factory.gd` — primitive-only sapling models (`resource.sapling_pine/oak/birch/maple` + generic) registered in the model factory; fallback mesh added.
- `scripts/application/services/skirmish_world.gd` — `can_plant_sapling`/`request_plant_sapling`, growth tick + `_mature_sapling_node`, obstacle registration/unit push-out, gather rejection for saplings, signals/EventBus events.
- `scripts/presentation/skirmish/skirmish_command_input.gd` — `MODE_PLANT_SAPLING` cursor mode/hint/color; `issue()` calls `request_plant_sapling`.
- `scripts/presentation/skirmish/skirmish_hud.gd` — Worker `Plant` tab / single `order:plant_sapling` tile with cost + `3:00` tooltip + `press_plant_sapling_button()`; `skirmish_hud_icons.gd` procedural `action.plant` glyph; `skirmish_match.gd` selection status shows live countdown.
- Network: `skirmish_command_codec.gd` allowlist action `plant_sapling` with required `position` (allowlist now **39** actions; strict bounds/type/canonical checks), `skirmish_command_executor.gd`, `network_match_intents.gd`, `network_match_input.gd` (cursor-mode click → intent); `skirmish_wire.gd` adds resource kind code `sapling`; `network_match_presenter.gd` rebuilds a resource view when kind changes sapling→tree; `network_hud_entity.gd` updates kind and reads the sapling wire `remaining` u16 as remaining growth seconds; `skirmish_interest.gd` sends that countdown for saplings (mature trees keep wood-amount semantics).

## Tests & verification (2026-12-28)

- `test_tree_planting_rules.gd`: rules valid, 25-food cost, 180 s growth, deterministic species/yields, status/feedback strings — **3/3 PASS**.
- `test_sapling_entity.gd`: walk-through radius 0, 180 s timer/progress, maturity to standing tree/kind flip/chop hits/yield/fell, all four procedural models — **2/2 PASS**.
- `test_tree_planting_world.gd`: food deduction, too-close rejection spends nothing, walk-through pathing, 3:00 maturity, obstacle registration + unit push-out, insufficient-food rejection, planted tree felling→log pile, command executor path, wire kind + network wrapper kind/countdown + sapling model view, HUD Plant tab → cursor mode → command issue → selection countdown (`3:00`, matured `Maple Tree · 175 / 175 remaining`) — **3/3 PASS** (one HUD title expectation fixed and rerun alone).
- Regression batch (`command_layer_codec`, `command_codec_fuzz` fixtures updated 38→39, `network_match_mirror` 39-action intent matrix, `skirmish_hud_visibility` Worker tabs Build+Worker+Plant, `skirmish_hud_roster`, `skirmish_net_sync` command matrix): **47/47 PASS**. `test_skirmish_hud_icons` PASS.
- Validator PASSED; hygiene 4/4 LAST.
- Screenshot verification (`/tmp/opencode/tree_planting/`): `plant_tab_1600x900.png`, `sapling_selected_1600x900.png`, `tree_matured_1600x900.png`, `plant_tab_1280x720.png` — Worker Plant tab tile/cost, world sapling + blue ring + selection countdown + planted toast `Sapling planted (25 food). Matures in 3:00.`, matured Maple Tree selection (`175 / 175`) + mounted toast `Sapling matured into a Maple.`.

## Limits (honest)

- Planting requires a selected own unit in the current cursor pipeline (UI exposes it on the Worker tab) but no Worker walk/plant animation task is simulated; the cost/spawn is atomic server logic. There is no separate `meat` resource key: food (the meat/food stockpile) is used.
- Network clients receive the species only through generic sapling wire kind (view uses `resource.sapling_pine` fallback for saplings; mature upsert currently renders default `resource.tree_pine` style because resource wire records do not carry species variant — local visuals do use the planted species).
- Sapling maturation audio/VFX (beyond model swap/feedback toast) and help/tutorial copy for the new Plant tab are not added; the sapling countdown on network is one-second granularity (wire `remaining` u16).
