# Combat tactics (P1-01) — implementation status

Wired into `SkirmishWorld` on top of the pure rules in `scripts/domain/combat/`
(`DamageMatrix`, `CounterRules`, `MoraleRules`, `SiegeRules`, `AmphibiousRules`).
All gameplay effects are applied server-side inside the world simulation; the
UI/AI only read state through the read-only getters and signals listed below.
See `docs/integration/combat_tactics.md` for the original module contracts.

## 1. Files touched

| File | Change |
|---|---|
| `scripts/application/services/skirmish_combat_resolver.gd` (new, 239 L) | `SkirmishCombatResolver extends RefCounted`: damage pipeline wrapper (`resolve_damage` → `DamageMatrix.resolve` / `SiegeRules.compute_wall_damage`), optional per-unit morale tracking (`register_unit/remove_unit/has_unit`, `apply_morale_delta`, `tick`, `get_morale/get_morale_state/is_routed/get_modifiers/get_move_speed_multiplier/get_damage_multiplier/can_unit_act`, `mark_in_combat`, `compute_damage_shock`), counter hint pass-through. |
| `scripts/application/services/skirmish_world.gd` | Integrated resolver: hit pipeline, wall breach tracking + movement unblocking, opt-in morale shocks/rout/recovery/flee, amphibious landing & ship transport API, counter hint getters, signals + EventBus topics. |
| `scripts/domain/content/unit_definition.gd` | Inherited `tags` (from `BaseResource`) validated for empty/duplicate entries inside `validate()`. |
| `scripts/domain/content/building_definition.gd` | Added `damage_type` (default `slash`) and validated `tags`; legacy defaults unchanged. |
| `scripts/infrastructure/game_settings.gd` | Non-persisted `COMBAT_TACTICS_MATCH_OPTIONS = {"combat_morale_enabled": false}` + `get_combat_tactics_match_options()`; `get_match_options(include_territory := false, include_combat := false)` keeps its 3-key default and the legacy territory dict. |
| `data/units/*.tres` (68) | Added `tags`; migrated `damage_type` and `bonus_damage_by_tag` (table below). No HP/damage/cost/range/speed/train-time/population value changed. |
| `data/buildings/*.tres` (36) | Added `tags` (walls/towers/general); `damage_type` left at the legacy `slash` default so tower damage stays 14/22/36/46 vs Militia. |
| `tests/unit/test_counter_rules.gd` | Neutral legacy test now uses `UnitDefinition.new()`; separate assertion pins migrated `unit.spearman` data → ×1.5 vs `cavalry` tag and `"strong"` hint. |
| `tests/integration/test_skirmish_combat_tactics.gd` (new) | Integration coverage for the whole slice (section 10). |

Untouched by design: `scripts/ai/skirmish_ai_controller.gd`, HUD/menus/`skirmish_match.gd`/scenes, map/env/forest/archetype files, networking, `docs/GAME_DESIGN.md`, `docs/PROJECT_SCORECARD.md`, `docs/integration/LEAD_CHECKLIST.md`.

## 2. Damage pipeline (server-authoritative)

`SkirmishWorld._apply_damage_to_entity(target, amount, source)` is the single
path for unit melee/ranged hits, tower shots (`_tick_towers` passes the tower
`BuildingEntity` as `source`), projectiles and test/ability damage. Order:

1. Nation outgoing multiplier `get_nation_unit_damage_multiplier(owner, attacker_def)` (unit sources only).
2. Naval legacy multiplier `damage_multiplier_vs_naval` (unit vs naval unit).
3. Optional morale damage multiplier (only when `combat_morale_enabled`, routed = ×0.5, shaken = ×0.9, passed as `bonus_multiplier` in the resolution context).
4. `SkirmishCombatResolver.resolve_damage(attacker_def, target_def, base, context)`:
   - Fortified/wall/building targets → `SiegeRules.compute_wall_damage` (`DamageMatrix.resolve` × `SiegeRules.get_wall_damage_multiplier`).
   - Everything else → `DamageMatrix.resolve` (damage type × armor matrix × `CounterRules` tag bonus × extra `bonus_multiplier`).
5. `state.apply_damage(applied)`; wall breach state update; optional morale damage shock.

Returns from the resolver: `damage, raw_damage, base_damage, damage_type,
armor_type, matrix_multiplier, tag_multiplier, bonus_multiplier,
total_multiplier, wall_multiplier, pre_siege_damage, siege_keyword`.
`DamageMatrix.resolve` returns `1.0` neutral multipliers for unconfigured
definitions (`damage_type = slash`, `armor_type = light`, empty tags/bonus),
so legacy-neutral content keeps exact pre-P1-01 damage.

Siege physics against buildings/walls/towers (`SiegeRules`):
- Wall (`blocks_movement = true`): non-siege attackers ×0.5; siege role ×1.25 then tag multipliers (`ram` ×1.6, `bombard` ×1.4, `artillery` ×1.35, `sunder` ×1.25). `siege × fortified = 1.5` from the matrix stacks on top, so a Battering Ram hit is `base × 1.5 × 1.25 × 1.6 = ×3.0` before any counter bonus.
- Fortified non-wall buildings (all `building_id` definitions plus `armor_type = fortified` like Caravanserai/Dawnspire/Forgehold/Wardengrove): siege role ×1.2 (+ tag bonuses); non-siege ×0.5 only applies to walls.
- Breach threshold: `SiegeRules.BREACH_THRESHOLD_RATIO = 0.35` (wall is breached at ≤35% HP).

## 3. Morale / rout (opt-in, default off)

- Rule config: non-persisted `combat_morale_enabled` (default `false`) via `world.configure(map, nations, {"combat_morale_enabled": true})`, `world.set_match_options(...)`, or `GameSettings.get_combat_tactics_match_options()`. `GameSettings.get_snapshot()` stays 14 persisted keys; the default match-option dict stays 3 keys.
- Disabled (legacy default): resolver tracks no units, returns neutral modifiers, emits no morale signals, no rout can trigger → existing combat/balance behavior unchanged.
- Enabled: every spawned unit registers at `MoraleRules.DEFAULT_MORALE` (70).
  - Damage shock: health lost in one hit scales the table-driven `heavy_casualties` delta (−12) up to 100% at 25% max HP lost (`SkirmishCombatResolver.compute_damage_shock`).
  - Death shock: same-owner units within `MORALE_SHOCK_RADIUS` (8 m) of a dead unit take `ally_died` (−10); a dead hero applies `leader_died` (−20).
  - Rout (`morale ≤ 20`): unit stops, auto-flees toward own Town Center (else first completed building, else spawn) at routed speed ×0.8; cannot attack (`can_unit_act == false`) and deals ×0.5 if it could.
  - Recovery: out of combat for `COMBAT_LINGER_SECONDS` (3 s) morale regenerates 3/s while routed, 2/s otherwise; rout clears at `morale ≥ 50` (hysteresis), the retreat move is cancelled.
  - Shaken (`morale ≤ 45`): speed ×0.95, damage ×0.9.
- Signals: `unit_morale_changed(payload)` (entity_id, unit_id, morale, state, previous_state, changed, routed, became_routed, recovered, delta, reason, owner_player_id) and EventBus `morale_changed` / `unit_routed` (emitted on rout and recovery transitions).

## 4. Wall breach

- Tracked per wall segment (`definition.blocks_movement == true`) in `_wall_breach_states`; cleared on configure/start/death.
- When HP ratio ≤ 0.35 after a hit, once per segment: `set_meta(&"wall_breached", true)`, `set_meta(&"wall_breach_visual", &"breached")`, optional `get_damage_visual().advance(0.0)` hook, `wall_breached.emit(payload)` + EventBus `wall_breached` + owner/hostile feedback text.
- Movement/pathing: `is_position_blocked_by_wall(x, z, radius)` and `_find_blocking_enemy_wall` both consult `SiegeRules.blocks_movement(definition, hp, max_hp)`; breached walls stop blocking land movement, stop auto-switch attacks, while the building remains alive/targetable/destroyable.
- Read-only API: `get_wall_breach_state(building_entity_id)` → `SiegeRules.get_breach_state` (`is_wall, is_fortified, health_ratio, breach_ratio, breach_threshold, is_breached, blocks_movement`) plus `entity_id, breach_emitted, building_id, owner_player_id, health, max_health`; `is_wall_breached(id)`.
- Payload: `entity_id, owner_player_id, building_id, position, health, max_health, is_breached, breach_threshold, health_ratio, breach_ratio, blocks_movement, siege_keyword, ...` (full `SiegeRules.get_breach_state` fields + world context).

## 5. Amphibious landings & ship transport

World API (all return Dictionaries / bool, never trust client-supplied state):
- `validate_ship_landing(ship_entity_id, target_position, context := {}) -> Dictionary` — wraps `AmphibiousRules.validate_landing` with world-derived `target_is_water = is_water_position(x, z)`, `landing_blocked = out of bounds or is_position_blocked_by_wall`, `is_ford = is_ford_at(x, z)`, `near_dock` from nearest alive constructed own/any dock within 3.2 m (`dock_alive/dock_constructed/dock_owned`), `max_distance` = dock radius or 2.6 m. Result adds `ship_id`, `position`. Rejects invalid/non-naval ship (`reason = &"invalid_ship"`), open water (`target_in_water`), blocked footprint/wall/bounds (`blocked`), too far (`too_far`), invalid dock (`dock_invalid`).
- `get_ship_landing_target(ship_entity_id, context := {}) -> Dictionary` — nearest valid candidate through `AmphibiousRules.get_landing_target`: authored `ford_points` (kind `ford`), own constructed `building.dock` (kind `dock`), then rings of bounds-checked dry/ford shore points (kind `shore`/`ford`).
- `request_embark_unit(player_id, ship_entity_id, unit_entity_id) -> bool` — own land, non-naval, non-hero unit within 3.2 m of own living ship; capacity `SHIP_TRANSPORT_CAPACITY = 4`; stores `{unit_id, health, owner_player_id}` in `_ship_passengers[ship_id]`, removes the unit from the field (with population/auto-attack/attackers cleanup).
- `request_ship_landing(player_id, ship_entity_id, target_position) -> Dictionary` — validates via `validate_ship_landing`; lands the next passenger (restoring saved health) at the ground-snapped landing point, or (empty ship) records the ship landing itself; emits `amphibious_landing(payload)` + EventBus `amphibious_landing`; payload includes `ok, reason, kind, position, ship_id, owner_player_id, entity_id, unit_id, passenger_count, ...`. Rejected requests emit nothing and return the validation dict.
- `get_ship_cargo(ship_entity_id) -> Array[Dictionary]` (copy), `get_ship_passenger_count(ship_entity_id) -> int`.
- Cleanup: `_ship_passengers` cleared on configure/start_match and when a ship dies (`_on_unit_died` erases its cargo).
- Ford crossing: `is_ford_at(x, z)` wraps `AmphibiousRules.is_ford_position(get_map_definition(), x, z)`; `_tick_units` scales movement/worker task delta by `AmphibiousRules.get_ford_speed_multiplier(true)` (×0.65) while a land unit stands in a ford disc.

## 6. Counter hints (read-only, AI/UI)

All delegate to `CounterRules` and never mutate world state:
- `get_counter_hint(attacker_def, target_def, context := {}) -> Dictionary` — accepts `UnitDefinition`/`BuildingDefinition`, content ids (`&"unit.spearman"`) or entity ids (via `_resolve_counter_subject`).
- `get_counter_hint_for_entities(attacker_entity_id, target_entity_id, context := {}) -> Dictionary` — fills `attacker_id`/`target_id`; returns a neutral dict for unknown ids.
- `get_counter_hints_for_target(target_def, candidate_defs := [], context := {}) -> Array[Dictionary]` — ranked via `CounterRules.get_counter_units`; empty candidates ranks the whole unit registry sorted by definition id (deterministic).
- `get_counter_advice_for_target(target_type, candidate_defs := [], context := {}) -> Array[Dictionary]` — alias.

Hint fields: `attacker_id, target_id, attacker_def_id, target_def_id, multiplier,
matrix_multiplier, tag_multiplier, advantage (strong ≥1.15 / weak ≤0.9 / even),
matched_tags, damage_type, armor_type, text`.

## 7. Signals and EventBus topics

| World signal | EventBus topic | When |
|---|---|---|
| `combat_hit_resolved(payload)` | `combat_hit` | Every applied hit. Payload = `DamageMatrix.to_hit_payload` + `attacker_id, target_id, damage, raw_damage, total_multiplier, bonus_multiplier, wall_multiplier, siege_keyword, target_kind, target_owner_player_id, target_alive, attacker_def_id, target_def_id`. |
| `wall_breached(payload)` | `wall_breached` | First hit that drops a wall to ≤35% HP. |
| `unit_morale_changed(payload)` | `morale_changed` (+ `unit_routed` on rout/recovery) | Morale delta / rout / recovery transitions (morale enabled only). |
| `amphibious_landing(payload)` | `amphibious_landing` | Accepted `request_ship_landing`. |

## 8. Type / tag migration table — units (68)

`tags` is the inherited `BaseResource.tags` array. `<default>` means the field is
not overridden in the `.tres` and the definition default applies (`damage_type =
slash`, `armor_type = light`). Stat lines are unchanged.

Tag rules: `worker → worker`, `infantry/ranged/cavalry/siege/support → role tag`,
`naval → naval + ship` (fishing_boat stays role `worker` → tag `worker`);
infantry with `armor_type` medium/heavy also get `armored_infantry`, other
infantry get `light_infantry`. Counter triangle: spearman line `bonus_damage_by_tag
{"cavalry": 1.5/1.45/1.35}`; archer/longbowman/marksman `pierce` + `{"light_infantry":
1.35}`; skirmisher `pierce` + `{"light_infantry": 1.25}`; crossbowman `pierce` +
tag `crossbow` + `{"armored_infantry": 1.8}`; cavalry `{"ranged": 1.25, "siege":
1.25}`; siege units `damage_type = siege` with tags `siege` (+ `ram` for
battering_ram, `bombard` for bombard, `artillery` for trebuchet); expansion
ships keep their pinned empty `bonus_damage_by_tag` and legacy slash/light
types.

| Unit | Role | damage_type | armor_type | tags | bonus_damage_by_tag |
|---|---|---|---|---|---|
| alchemist | ranged | slash (default) | light (default) | ranged | - |
| archer | ranged | pierce | light (default) | ranged | {light_infantry: 1.35} |
| archmage | ranged | magic | ethereal | ranged | - |
| assassin | infantry | slash | light | infantry, light_infantry | - |
| axeman | infantry | slash | medium | infantry, armored_infantry | - |
| ballista | siege | siege | light (default) | siege | - |
| ballista_galley | naval | pierce | medium | naval, ship | {} |
| banner_bearer | support | slash (default) | light (default) | support | - |
| battering_ram | siege | siege | light (default) | siege, ram | - |
| battle_mage | ranged | slash (default) | light (default) | ranged | - |
| berserker | infantry | slash (default) | light (default) | infantry, light_infantry | - |
| bombard | siege | siege | light | siege, bombard | - |
| bombard_galleon | naval | siege | heavy | naval, ship | {} |
| cataphract | cavalry | slash | heavy | cavalry | {ranged: 1.25, siege: 1.25} |
| catapult | siege | siege | light (default) | siege | - |
| cavalry | cavalry | slash (default) | light (default) | cavalry | {ranged: 1.25, siege: 1.25} |
| champion | infantry | slash (default) | light (default) | infantry, light_infantry | - |
| crossbowman | ranged | pierce | light (default) | ranged, crossbow | {armored_infantry: 1.8} |
| dawnblade | infantry | slash | medium | infantry, armored_infantry | - |
| dragoon | cavalry | pierce | medium | cavalry | {ranged: 1.25, siege: 1.25} |
| dune_lancer | cavalry | pierce | light | cavalry | {ranged: 1.25, siege: 1.25} |
| fire_ship | naval | slash (default) | light (default) | naval, ship | - |
| fire_thrower | siege | fire | light (default) | siege | - |
| fishing_boat | worker | slash (default) | light (default) | worker | - |
| flagship | naval | slash (default) | light (default) | naval, ship | - |
| foot_knight | infantry | slash | heavy | infantry, armored_infantry | - |
| halberdier | infantry | slash (default) | light (default) | infantry, light_infantry | {cavalry: 1.35} |
| healer | support | slash (default) | light (default) | support | - |
| horse_archer | cavalry | slash (default) | light (default) | cavalry | {ranged: 1.25, siege: 1.25} |
| hunter | ranged | pierce | light | ranged | - |
| ironbreaker | infantry | blunt | heavy | infantry, armored_infantry | - |
| knight | cavalry | slash (default) | light (default) | cavalry | {ranged: 1.25, siege: 1.25} |
| lancer | cavalry | slash (default) | light (default) | cavalry | {ranged: 1.25, siege: 1.25} |
| legionnaire | infantry | slash | heavy | infantry, armored_infantry | - |
| longbowman | ranged | pierce | light (default) | ranged | {light_infantry: 1.35} |
| luminarch | ranged | magic | light | ranged | - |
| man_at_arms | infantry | slash (default) | light (default) | infantry, light_infantry | - |
| marksman | ranged | pierce | light (default) | ranged | {light_infantry: 1.35} |
| mercenary | infantry | slash (default) | light (default) | infantry, light_infantry | - |
| merchant_cog | naval | blunt | light | naval, ship | {} |
| militia | infantry | slash (default) | light (default) | infantry, light_infantry | - |
| monk | support | blunt | light | support | - |
| outrider | cavalry | slash | light | cavalry | {ranged: 1.25, siege: 1.25} |
| paladin | cavalry | slash (default) | light (default) | cavalry | {ranged: 1.25, siege: 1.25} |
| pikeman | infantry | slash (default) | light (default) | infantry, light_infantry | {cavalry: 1.45} |
| priest | support | magic | light | support | - |
| ram_ship | naval | slash (default) | light (default) | naval, ship | - |
| rogue | infantry | slash (default) | light (default) | infantry, light_infantry | - |
| royal_guard | infantry | slash (default) | light (default) | infantry, light_infantry | - |
| runebreaker | infantry | blunt | heavy | infantry, armored_infantry | - |
| sandcaller | ranged | fire | light | ranged | - |
| scorpion | siege | pierce | medium | siege | - |
| scout | cavalry | slash (default) | light (default) | cavalry | {ranged: 1.25, siege: 1.25} |
| scout_skiff | naval | pierce | light | naval, ship | {} |
| skirmisher | ranged | pierce | light (default) | ranged | {light_infantry: 1.25} |
| slinger | ranged | slash (default) | light (default) | ranged | - |
| spearman | infantry | slash (default) | light (default) | infantry, light_infantry | {cavalry: 1.5} |
| stagrider | cavalry | pierce | medium | cavalry | {ranged: 1.25, siege: 1.25} |
| swordsman | infantry | slash (default) | light (default) | infantry, light_infantry | - |
| templar | cavalry | slash | heavy | cavalry | {ranged: 1.25, siege: 1.25} |
| thornstalker | ranged | pierce | light | ranged | - |
| trebuchet | siege | siege | light (default) | siege, artillery | - |
| turtle_ship | naval | blunt | heavy | naval, ship | {} |
| war_galley | naval | slash (default) | light (default) | naval, ship | - |
| war_hound | infantry | slash (default) | light (default) | infantry, light_infantry | - |
| war_priest | support | blunt | medium | support | - |
| warlord | cavalry | slash | heavy | cavalry | {ranged: 1.25, siege: 1.25} |
| worker | worker | slash (default) | light (default) | worker | - |

## 9. Type / tag migration table — buildings (36)

`damage_type` stays the inherited legacy default `slash` on every building
(tower shots: Watchtower 14, Guard Tower 22, Ballista Tower 36, Grand Bastion
46 vs Militia — unchanged). `armor_type` untouched (`caravanserai`,
`dawnspire_sanctum`, `forgehold`, `wardengrove_lodge` already `fortified`).
Tags: walls (`blocks_movement = true`) → `wall, fortification, building`;
towers (`watchtower`, `guard_tower`, `ballista_tower`, `grand_bastion`) →
`tower, fortification, building`; every other building → `building`.

| Building | damage_type | armor_type | blocks_movement | tags |
|---|---|---|---|---|
| archery_range | slash (default) | light (default) | false | building |
| ballista_tower | slash (default) | light (default) | false | tower, fortification, building |
| barracks | slash (default) | light (default) | false | building |
| bazaar | slash (default) | light (default) | false | building |
| blacksmith | slash (default) | light (default) | false | building |
| campfire | slash (default) | light (default) | false | building |
| caravanserai | slash (default) | fortified | false | building |
| command_post | slash (default) | light (default) | false | building |
| dawnspire_sanctum | slash (default) | fortified | false | building |
| dock | slash (default) | light (default) | false | building |
| farm | slash (default) | light (default) | false | building |
| field | slash (default) | light (default) | false | building |
| forgehold | slash (default) | fortified | false | building |
| grand_armory | slash (default) | light (default) | false | building |
| grand_bastion | slash (default) | light (default) | false | tower, fortification, building |
| great_wall | slash (default) | light (default) | true | wall, fortification, building |
| guard_tower | slash (default) | light (default) | false | tower, fortification, building |
| healing_shrine | slash (default) | light (default) | false | building |
| house | slash (default) | light (default) | false | building |
| hunting_lodge | slash (default) | light (default) | false | building |
| market | slash (default) | light (default) | false | building |
| mill | slash (default) | light (default) | false | building |
| monastery | slash (default) | light (default) | false | building |
| reinforced_wall | slash (default) | light (default) | true | wall, fortification, building |
| resource_camp | slash (default) | light (default) | false | building |
| shipyard | slash (default) | light (default) | false | building |
| siege_foundry | slash (default) | light (default) | false | building |
| stable | slash (default) | light (default) | false | building |
| stone_wall | slash (default) | light (default) | true | wall, fortification, building |
| tavern | slash (default) | light (default) | false | building |
| town_center | slash (default) | light (default) | false | building |
| university | slash (default) | light (default) | false | building |
| wardengrove_lodge | slash (default) | fortified | false | building |
| watchtower | slash (default) | light (default) | false | tower, fortification, building |
| wooden_wall | slash (default) | light (default) | true | wall, fortification, building |
| workshop | slash (default) | light (default) | false | building |

## 10. Tests

### New integration suite: `tests/integration/test_skirmish_combat_tactics.gd` (7 tests)

Run command: `SUITES="res://tests/integration/test_skirmish_combat_tactics.gd" godot --headless --path . --script res://tests/run_suites.gd` → **7 tests, 0 failed**.

| Test | Covers |
|---|---|
| `test_counter_matchups_live_and_neutral_legacy_parity` | Live hits through `request_attack` + `advance` for spearman→cavalry (×1.5 tag), archer→militia (pierce 1.0 × light_infantry 1.35), crossbowman→legionnaire (pierce×heavy 0.7 × armored_infantry 1.8), cavalry→ranged/siege tag >1.0; neutral `UnitDefinition.new()` pair deals exact legacy 20.0. |
| `test_morale_rout_triggers_only_when_enabled_and_recovers` | Default world (`combat_morale_enabled=false`): no tracking, no morale signals, no rout. Opt-in world: damage shocks + 3 ally deaths within 8 m route the survivor, `can_unit_act=false`, `unit_morale_changed` rout event, 20 s out-of-combat recovery clears rout and emits `recovered=true`. |
| `test_wall_siege_breach_threshold_opens_movement` | Intact `building.wooden_wall` blocks; ram hit = base ×1.5 (siege×fortified) ×1.25 (siege role) ×1.6 (ram) = base ×3.0; hit above threshold leaves wall blocking and no signal; crossing ≤35% HP emits `wall_breached` once, leaves the wall alive/targetable, sets `wall_breached`/`wall_breach_visual` metadata, `is_position_blocked_by_wall` becomes false and `get_wall_breach_state` reports `is_breached=true, blocks_movement=false, breach_emitted=true`; payload carries `breach_threshold` + `siege_keyword`. |
| `test_amphibious_landing_valid_shore_ford_and_invalid_targets` | Shore landing accepted (`kind=shore`), nearest landing target found, embark (cargo copy + capacity + unit leaves field), disembark landing restores live land unit at the target and emits `amphibious_landing`; open-water rejected (`target_in_water`), distant dry rejected (`too_far`), wall-blocked landing rejected (`blocked`) without emitting; authored ford accepted with `kind=ford` and lands. |
| `test_counter_hint_getters_are_read_only_and_ranked` | `get_counter_hint` by id/definition, `get_counter_hint_for_entities`, `get_counter_hints_for_target` ranks whole registry with spearman first vs cavalry, `get_counter_advice_for_target` alias, no resource mutation. |
| `test_combat_options_contract_keeps_legacy_dicts` | `GameSettings.get_match_options()` stays 3 keys, `get_combat_tactics_match_options() == {"combat_morale_enabled": false}`, snapshot stays 14 keys, `get_match_options(true)` excludes combat keys, `get_match_options(true, true)` includes them; world `get_match_options()` stays exact 4-key legacy dict; non-bool option ignored. |
| `test_fixed_match_determinism_with_morale_enabled` | Two fresh worlds, same three matchups + morale enabled, 12 s fixed-step advance → identical unit ids, alive flags, morale, state, health and positions. |

### Regression suites (same working tree)

- Unit suites (`test_damage_matrix`, `test_counter_rules`, `test_siege_amphibious_rules`, `test_morale_rout_rules`, `test_skirmish_definitions`, `test_roster_wave2`, `test_ship_expansion`, `test_nation_definitions`, `test_base_resource_hierarchy`): **76 tests, 0 failed**.
- Integration suites (`test_skirmish_world`, `test_auto_attack_world`, `test_skirmish_naval`, `test_priest_conversion_world`, `test_multiplayer_world`, `test_territory_world`, `test_wall_line_building`, `test_wall_line_match`, `test_building_progression`): **88 tests, 0 failed** when run against the HEAD map generator (verification copy with the pre-rework map files, because `scripts/domain/maps/map_generator.gd` was mid-edit by AOE2-VISUAL during this slice).
- On the live working tree (with AOE2-VISUAL's new scarce-resource map layout) the same 88 tests show **84 passed, 4 failed**, all four in map-layout-sensitive fixtures owned by that concurrent map rework: `test_skirmish_world::test_ai_gathers_builds_trains_and_attacks_through_public_intents`, `::test_ai_specialization_sequence_is_deterministic`, `::test_scenario_setup_players_resources_and_nodes` (fish inside water) and `test_skirmish_naval::test_fishing_boat_gathers_fish_delivers_food_and_respects_gathering_rules`. None of them fail with the pre-rework map files, so they are not caused by the P1-01 wiring; `test_auto_attack_world`, `test_priest_conversion_world`, `test_multiplayer_world`, `test_territory_world`, `test_wall_line_building`, `test_wall_line_match`, `test_building_progression` and the other 29 `test_skirmish_world` tests pass in both trees.
- Content validator (`godot --headless --path . --script res://tools/run_content_validation.gd`): `RESULT: PASSED (0 error(s), 0 warning(s))`, 186 `.tres` scanned / 186 loaded.
- `tests/unit/test_code_hygiene.gd` (run last, live tree with all concurrent agents' scripts/tests): **4 tests, 0 failed** (`test_public_functions_are_fully_typed`, `test_script_size_budget`, `test_scripts_are_discoverable_and_non_empty`, `test_scripts_have_no_debug_or_unfinished_markers`).
- Note: `tests/integration/test_wall_line_world.gd` named in the brief does not exist in the repository; the available wall suites are `test_wall_line_building.gd`, `test_wall_line_match.gd` and unit `test_wall_line_planner.gd`.


## 11. Balance loop

P1-01 does **not** overwrite the official reports (`docs/BALANCE_REPORT.md`, `docs/balance_loop_latest.*` are refreshed by the following AoE2 balance pass). Both runs below wrote to temporary files only:

`godot --headless --path <tree> --script res://tools/run_balance_loop.gd -- --out=/tmp/opencode/<name>.json --md=/tmp/opencode/<name>.md`

### A. Live working tree (P1-01 + concurrent AOE2-VISUAL map resource-scarcity rework)

Outputs: `/tmp/opencode/combat_balance.json`, `/tmp/opencode/combat_balance.md` (exit 0, 5/5 scenarios ran, wall time 133.9 s).

- Finished: 4/5 | Match duration median 13:03 (mean 13:00) | one FFA hit the 18:00 cap without a winner.
- Feudal 3:33 (14/14, range 2:20–4:08) PASS | Castle 8:07 (11/14 reached, 5/14 by 8:00) FAIL | Imperial 8:46 (3/14 reached) PASS | Match end FAIL | Snowball first Feudal 2:20 PASS → **3/5 targets**.
- Unit efficiency: 68 units, composite median 0.2187, tiers S=3 A=19 B=19 C=23 D=2, **0 outliers above +40% / below −40%**.
- The slowdown vs. the pre-P1-01 baseline (Feudal 2:48, Castle 6:04, match 11:46, 5/5 finished) comes from two changes that landed together: the concurrent map rework (scarce gold/stone/sheep/berries, fish placement quirks seen in the 4 map-sensitive test failures above) and the P1-01 damage pipeline. Run B isolates P1-01.

### B. Pre-rework HEAD map + P1-01 code (verification copy `/tmp/opencode/p1_verify`)

Outputs: `/tmp/opencode/p1_verify_balance.json`, `/tmp/opencode/p1_verify_balance.md` (exit 0, 5/5 scenarios finished, wall time 97.3 s).

| Target | Window | Measured | Result |
|---|---|---|---|
| Feudal | 2:00–5:00 | 2:48 (14/14 reached, range 2:00–3:22) | PASS |
| Castle | ≤ 8:00 (most runs) | 6:50 (12/14 reached, 9/14 by 8:00) | PASS |
| Imperial | reachable | 8:25 (4/14 reached, range 7:42–9:45) | PASS |
| Match end | 8:00–12:00 | 12:58 (5/5 finished, range 11:22–15:39) | FAIL (+0:58) |
| Snowball guard | first Feudal ≥ 2:00 | first Feudal 2:00 | PASS |

- **4/5 targets**; unit efficiency unchanged (0 outliers above +40% / below −40%).
- Scenario durations: duel_authored_mirror 12:00, duel_seed101_mirror 11:22, duel_seed202_nations 15:12, four_seed7_ffa 15:39, four_seed11_2v2 12:58.
- Compared with the pre-P1-01 baseline (`docs/balance_loop_latest.md`: Feudal 2:48, Castle 6:04, Imperial 7:46 (2/14), match median 11:46, 5/5 finished), the P1-01 counter/armor rules make fights more attritional (e.g. slash × heavy 0.8, pierce × heavy 0.7, non-siege × fortified buildings): Feudal timing is identical, Castle is ~46 s slower, Imperial reach doubles (4/14), and the match median moves +1:12 past the 12:00 target. Result: **known limitation carried into the immediately following AoE2 balance pass**, which retunes age costs, unit stats and building costs against the live map and regenerates the official `docs/balance_loop_latest.*` + `docs/BALANCE_REPORT.md`.

## 12. Remaining gaps / follow-ups

- AI and HUD are not edited in this slice: AI does not yet use `get_counter_hints_for_target` for production/attack decisions, does not embark/land units, and does not react to `wall_breached`/`unit_morale_changed`. HUD does not display counter hints or morale state yet. Follow-up: wire `CounterRules` ranking into `SkirmishAiController` production scoring, show counter hints in selection panel, add wall-breach/rout indicators in HUD.
- `TacticsService` / `AbilityService` (standalone from the earlier integration note) are not wired here; formation modifiers and active abilities remain a separate follow-up.
- Ship transport is API-driven (no right-click boarding UI); cargo is lost if the ship is destroyed.
- Morale is opt-in and defaults off for legacy/balance parity; enabling it in AI matches is a follow-up once AI has rout/recovery awareness.
- Buildings without an explicit `armor_type` still resolve as `light`; the `SiegeRules` siege-role ×1.2 vs fortified non-wall buildings applies through `is_fortification` (all buildings).

