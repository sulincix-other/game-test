# Ship Expansion (5 new ships → 10 total)

Source contract: `docs/SHIP_EXPANSION_CONTRACT.md` (user request TR: "gemi türlerini arttır.").
The five existing ships (Fishing Boat, War Galley, Ram Ship, Fire Ship, Flagship) are unchanged.
The expansion adds five **shared** naval units (never nation-unique, never listed in `NationDefinition`).

## Roster

| Id | Name | Age | Trainers | wood/stone/gold/food | HP | Speed | Dmg | Range | Interval | Train | Pop | Dmg type | Armor | vs Naval | Trade gold/s |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `unit.scout_skiff` | Scout Skiff | Feudal | dock, shipyard | 60/0/20/10 | 130 | 7.4 | 9 | 5.5 | 1.0 | 12 s | 1 | pierce | light | 1.0 | 0 |
| `unit.merchant_cog` | Merchant Cog | Feudal | dock, shipyard | 70/0/35/15 | 180 | 4.8 | 6 | 4.5 | 1.4 | 18 s | 2 | blunt | light | 1.0 | 0.5 |
| `unit.ballista_galley` | Ballista Galley | Castle | dock, shipyard | 110/30/60/25 | 230 | 4.5 | 30 | 10.5 | 2.0 | 28 s | 3 | pierce | medium | 1.0 | 0 |
| `unit.turtle_ship` | Turtle Ship | Castle | dock, shipyard | 120/50/55/25 | 460 | 4.2 | 24 | 2.2 | 1.4 | 30 s | 3 | blunt | heavy | 1.35 | 0 |
| `unit.bombard_galleon` | Bombard Galleon | Imperial | **shipyard only** | 150/60/90/40 | 420 | 4.3 | 44 | 9.5 | 2.4 | 36 s | 4 | siege | heavy | 1.0 | 0 |

All five use `role = &"naval"`, `movement_domain = &"naval"`, `model_key = unit_id`,
`gather_rate 0`, `carry_capacity 0`, `build_power 0`, `iron_cost 0`, `mana_cost 0`,
`preferred_formation &"loose"`, `bonus_damage_by_tag {}`, `ability_ids []`.
Node availability today uses wood/stone/gold/food only (no iron/mana map nodes yet).

## Roles

- **Scout Skiff** — cheapest, fastest harasser/patrol hull. Low HP and damage; wins by
  outrunning heavier ships and picking off fishing boats or exposed flank targets.
- **Merchant Cog** — armed trade ship. Weak in a fight, but pays `+0.5` gold per second
  while alive (stacks per cog, stops on death). Turns naval control into economy.
- **Ballista Galley** — long-range (10.5) naval artillery platform. Fragile if closed on;
  needs a screen of galleys/rams. Best siege range among dock hulls.
- **Turtle Ship** — slow armored ram/tank (460 HP, heavy armor, `1.35×` vs naval) that
  closes distance and brawls.
- **Bombard Galleon** — Imperial, shipyard-exclusive heavy cannon ship (44 siege damage,
  9.5 range). Cannot be queued from a Dock; requires a Shipyard.

## Trainers and ages

- `data/buildings/dock.tres` trains (9, in order): fishing_boat, war_galley, scout_skiff,
  merchant_cog, ram_ship, fire_ship, ballista_galley, turtle_ship, flagship.
- `data/buildings/shipyard.tres` trains (10, in order): the dock list + bombard_galleon.
- Age unlocks: Feudal += scout_skiff, merchant_cog; Castle += ballista_galley, turtle_ship;
  Imperial += bombard_galleon; Outpost gains none. Shared roster: 60 shared units
  (68 total including 8 nation-unique units).

## Merchant Cog trade income (`SkirmishWorld`)

- `UnitDefinition.trade_gold_per_second: float = 0.0` (`@export_range(0.0, 100.0, 0.05)`),
  validated to `[0, 100]` with an error naming `trade_gold_per_second`. Only Merchant Cog
  sets `0.5`; every other unit stays at `0.0`.
- Each simulation `advance()` step, `_tick_income` sums `trade_gold_per_second` over living
  units for players 1 and 2 and feeds a per-player fractional accumulator
  (`_unit_gold_income_accumulators`, cleared in `start_match`).
- The rate passes through the same gold-income multiplier chain as building gold income
  (`_get_player_gold_income_multiplier`, e.g. Trader worker specialization `+10%`; `1.0` by
  default). Whole coins are banked through the player's `ResourceInventory.add(GOLD, n)`
  (which emits `resources_changed`), and `SkirmishWorld.gold_changed(player_id, gold)` is
  emitted alongside it. Fractional remainders are kept between ticks.
- Getters: `get_player_trade_gold_per_second(player_id)` returns the effective rate
  (living-unit sum × gold-income multiplier; equal to the raw sum at the default 1.0
  multiplier), and `get_unit_trade_gold_per_second(definition)` returns a sanitized
  per-unit rate. `get_economy_layers(player_id)["income"]` gains
  `trade_gold_per_second`.
- Killing/removing a cog removes it from `_entities` immediately, so income stops on the
  next tick. Multiple cogs stack linearly.

## AI (`SkirmishAiController`)

- `WARSHIP_IDS` now rotates: war_galley, scout_skiff, ram_ship, fire_ship,
  ballista_galley, turtle_ship, flagship, bombard_galleon. Each candidate is still filtered
  through the building's own `definition.trains` and the AI player's unlocked units, so a
  Dock never attempts a Bombard Galleon and a Shipyard never attempts a locked hull.
- Merchant Cog: after the AI owns a constructed Dock/Shipyard and at least one living
  fishing boat, if it has fewer than 2 living merchant cogs, none is queued, the building
  lists `unit.merchant_cog`, and the unit is unlocked and population room exists, the AI
  trains a Merchant Cog before rotating warships. While a cog is pending but not yet
  affordable, optional spending (construction, research, land units, fortifications) is
  paused so resources accumulate for it; workers keep gathering and normal spending
  resumes the moment the cog is queued. Merchant cogs are trade vessels and do not consume
  the `MAX_SHIPS` warship fleet cap. This keeps core economy from being starved and is
  deterministic.

## Models and gallery

- `NavalExpansionFactory` (`scripts/presentation/content/naval_expansion_factory.gd`,
  `class_name`, static `build(key: StringName) -> Node3D`) builds the five new hulls and is
  dispatched from `CharacterModelFactory.build`. All hulls lie along +Z with bow +Z, sit on
  waterline y=0, use only `PlaceholderPalette` materials and primitives (`Node3D` /
  `MeshInstance3D`), carry `team_blue*` accents for team recolour and `rope` rigging.
  - Scout Skiff: small narrow hull, single slim raked mast, lateen sail, lookout basket,
    oars, pennant, 2 crew figures (47 meshes).
  - Merchant Cog: broad round-bellied hull, stern cabin with lit windows, cargo deck with
    crates/barrels/sacks, loading crane, wide square sail with gold coin/cargo emblem,
    escort pennants (99 meshes).
  - Ballista Galley: long slim hull, two staggered oar rows, foredeck ballista with winch
    and spare bolt rack, deck shield row, raised stern command deck with banner (109 meshes).
  - Turtle Ship: low wide armored hull, curved spiked iron "turtle shell" roof plates,
    carved dragon-like ram prow (fictional), oar ports, ember lanterns, low mast (95 meshes).
  - Bombard Galleon: tall three-mast (main/fore/mizzen) galleon, high stern castle,
    broadside cannon barrels in black gun ports, bow chasers, powder barrels/shot crate,
    gilded trim, grand blue pennants, gilded figurehead (109 meshes).
- Flagship remains the tallest and most detailed ship (112 meshes, 4.00 m tall); new hulls
  stay below it.
- Keys and display names ("Scout Skiff", "Merchant Cog", "Ballista Galley", "Turtle Ship",
  "Bombard Galleon") live in `PlaceholderModelFactory.CHARACTER_KEYS` / `DISPLAY_NAMES`;
  totals are 118 keys (72 characters = 4 heroes + 58 land units + 10 ships; 46 structures).
- `ContentGallery`: ship order has 10 hulls laid out as two rows of five (classic hulls in
  back, expansion hulls in front) under the single SHIPS heading; subtitle reads
  "118 project-owned primitive placeholder models". `_build_floor()` now treats the last
  layout row dynamically as the front (heroes + resources) row.

## Tests

- `tests/unit/test_ship_expansion.gd` — contract table, registry/trainer/age matrix,
  dock rejects / shipyard accepts Bombard Galleon, trade field validation, world trade
  income accumulation/stacking/death stop/start_match clear, models/gallery, AI cog.
- Updated: `tests/unit/test_naval.gd` (10 ships, trainer list, age unlocks),
  `tests/unit/test_content_models.gd` (118 keys/72 characters/10 ships, new ship features
  and hull-class bounds, 2 ship rows, 123 label rects, recolor 78),
  `tests/unit/test_economy_layers.gd` (3 income layers incl. trade).

## Limitations

- No dedicated HUD trade-income widget or unique ship icons yet; the train panel derives
  buttons from definitions/`trains` automatically and new units fall back to the generic
  HUD glyph until a HUD pass picks them up.
- Trade gold is passive only (no manual trade route/cargo mechanic).
- `UnitDefinition` has no `tags` field; the optional `trade` tag was therefore not added.
- Balance targets are first-pass contract values; `docs/BALANCE_REPORT.md` was not
  regenerated.
