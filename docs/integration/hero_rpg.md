# Hero & RPG integration hook (Agent 3)

Status: `HeroEntity` (`scripts/entities/hero/hero_entity.gd`) is wired (optional
`attach_rpg_service(service)`, relic move-speed multiplier, level/aura/relic
accessors).

> **Historical note (2026-12-27):** `PrototypeMatch`
> (`scripts/presentation/match/prototype_match.gd`) and the local/LAN duel
> scenes were deleted when those modes were removed (see
> `docs/integration/duel_removal.md`). Section 1 below is kept only as a
> record of the retired hook; do not re-create `prototype_match.gd`.
> `HeroRpgService` remains implemented and unit-tested in isolation
> (`tests/unit/test_hero_rpg_service.gd`); the skirmish wiring in section 2
> (and sections 3–4) still applies when a hero enters skirmish.

## 1. `scripts/presentation/match/prototype_match.gd` (DELETED 2026-12-27 — historical snippet)

Add member (near line 33, beside `_match_flow`):

```gdscript
var _rpg_service: HeroRpgService
```

In `_ready()` after `_hero.owner_peer_id = PLAYER_SLOT` / `_enemy.owner_peer_id = ENEMY_SLOT` (around line 59) and before `_ai_controller` setup:

```gdscript
	_rpg_service = HeroRpgService.new()
	_rpg_service.name = "HeroRpgService"
	add_child(_rpg_service)
	_hero.attach_rpg_service(_rpg_service)
	_enemy.attach_rpg_service(_rpg_service)
```

In `_on_attack_resolved(attacker, target, damage)` (line 293) after the `_match_over` guard:

```gdscript
	if _rpg_service != null:
		_rpg_service.grant_xp(attacker.get_rpg_hero_id(), int(round(damage * 0.25)))
```

Prefer the EventBus hook instead of per-hit grants: call
`_rpg_service.enable_event_bus_hooks(true)` once after creating the service and
publish `combat_hit` with `attacker_hero_id` (plus optional `xp_reward`) from the
world/combat adapter, and `unit_died` with `killer_hero_id` for kill XP.

Expose accessors next to `get_match_flow()` (line ~255):

```gdscript
func get_rpg_service() -> HeroRpgService:
	return _rpg_service
```

Reward example (on match end victory, line 304):

```gdscript
	if _rpg_service != null and outcome == DuelMatchService.OUTCOME_PLAYER_WON:
		_rpg_service.grant_xp(_hero.get_rpg_hero_id(), 150)
```

## 2. `scripts/application/services/skirmish_world.gd` (when stale / owned window opens)

- Create one `HeroRpgService` child in `start_match()`, call `configure()` (auto-loads
  `res://data/relics/*.tres` and `res://data/heroes/*.tres`), register each player's
  hero definition (`hero.knight` for the human player) with `player_id` and attach
  the service to the hero entity.
- In `advance(delta)`: call `_rpg_service.advance(delta)`, then for each registered
  hero `world.deposit_resource(player_id, &"mana", _rpg_service.take_pending_mana(hero_id))`
  (Agent 1 adds `ResourceInventory.MANA = &"mana"`).
- Gold income: multiply building gold income for `player_id` by
  `_rpg_service.get_relic_income(hero_id)["gold_income_multiplier"]` (Sunstone +10%).
- Relic pickups: map pickups call `_rpg_service.collect_map_relic(hero_id, relic_id, player_id)`;
  captured temple sites call `_rpg_service.collect_temple_relic(hero_id, relic_id, player_id)`.
  Source mismatches return `{ok: false, reason: &"source_mismatch"}`.
- Command aura: each simulation tick, gather allied unit dictionaries
  `{"id": unit.entity_id, "position": unit.global_position}` within
  `_rpg_service.get_command_aura_radius(hero_id)` of the hero and pass them to
  `_rpg_service.apply_command_aura(hero_id, hero.global_position, allies)`; add
  `morale_bonus` to Agent 2's morale system and multiply outgoing damage by
  `damage_multiplier`.
- Other relic bonuses to consume: `armor_multiplier` (Aegis Shard),
  `lifesteal_fraction` (Blood Chalice), `ranged_range_bonus` (Storm Feather, tiles),
  `building_health_multiplier` (Iron Seal, apply when spawning player buildings),
  `hero_aura_radius_multiplier` (already folded into `get_command_aura`).

## 3. `scripts/entities/hero/hero_entity.gd` (already wired)

- `attach_rpg_service(service)` registers the hero on the service (`rpg_hero_id`
  defaults to `definition.hero_id`; set `rpg_hero_id` before attaching to support
  several instances of one class).
- `get_effective_move_speed()` applies `move_speed_multiplier` (Wolf Totem) inside
  `_update_movement`.
- `grant_hero_xp(amount)`, `get_rpg_level()`, `get_effective_max_health()`,
  `get_command_aura_modifiers()`, `get_relic_bonuses()` delegate to the service.
- `HeroState` still starts from `definition.max_health`; apply level bonuses to the
  live health pool from the world hook (`HeroState` is outside Agent 3 ownership).

## 4. EventBus contract (published by `HeroRpgService`)

- `hero_xp_gained`: `{hero_id, player_id, amount, total_xp, level}`
- `hero_leveled_up`: `{hero_id, player_id, level, unlocks: Array[StringName], bonuses}`
- `relic_acquired`: `{hero_id, relic_id, player_id, equipped, slot_index, acquisition, source}`
- Optional hooks (off by default via `enable_event_bus_hooks(true)`): subscribes
  `unit_died` (`killer_hero_id`, `xp_reward`/`xp`) and `combat_hit`
  (`attacker_hero_id`, `xp_reward` or `round(damage * 0.25)`).
