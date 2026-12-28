# Hero Recall (Paid Town Center Revive)

Fallen nation heroes no longer respawn on a free timer. They stay fallen until
their owner pays to recall them at a **completed Town Center**. World authority
stays in `SkirmishWorld`; the HUD tile is documented separately in
`docs/integration/hero_recall_ui.md`.

## Data

`HeroDefinition` (`scripts/domain/content/hero_definition.gd`):

- `recall_cost_gold: int = 150`
- `recall_cost_food: int = 100`
- `get_recall_cost() -> Dictionary` returns positive entries only
  (`{"gold": 150, "food": 100}` by default; `{}` when both are zero or no hero).
- Validator rejects negative recall costs.

## World API (`scripts/application/services/skirmish_world.gd`)

| Method | Behaviour |
|---|---|
| `has_fallen_hero(player_id) -> bool` | True only when heroes are enabled, match is live, player is active and not eliminated, a hero was spawned, and the current hero unit is dead. |
| `get_fallen_hero_id(player_id) -> StringName` | Hero id of the fallen hero (`&""` when none). |
| `get_hero_recall_cost(player_id) -> Dictionary` | Recall price from the nation hero definition (`{"gold": N, "food": M}`, `{}` without a hero). |
| `can_recall_hero(player_id) -> Dictionary` | Side-effect-free gate returning `{ok, reason, cost, missing, hero_id, hero_name, town_center_id}`. |
| `request_recall_hero(player_id) -> Dictionary` | Validates, deducts the cost atomically, spawns the hero beside the completed Town Center, emits feedback, returns the gate result plus `{entity_id, deducted, town_center_id}`. |
| `get_hero_respawn_remaining(player_id) -> float` | Deprecated; always `0.0` (auto-respawn removed). |

### Gate reasons

| Reason | Meaning |
|---|---|
| `&""` | Recall allowed (`ok = true`). |
| `heroes_disabled` | Match has heroes disabled. |
| `match_over` | Match not live (ended / not started). |
| `eliminated` | Player is inactive or eliminated. |
| `hero_alive` | Current hero unit is still alive. |
| `no_fallen_hero` | No fallen hero record for this player (or unknown player hero). |
| `town_center_required` | No completed, alive Town Center owned by the player. Sites under construction do not count. |
| `not_enough_resources` | Missing gold and/or food reported in `missing`. |
| `no_space` | No valid free tile around the Town Center (`_find_hero_recall_position`). |

### Atomicity and spawn

1. `request_recall_hero` re-runs `can_recall_hero` immediately before charging.
2. `ResourceInventory.spend_cost(cost)` deducts once (no partial deduction when
   the player cannot afford the full price).
3. The hero spawns at `_find_hero_recall_position(town_center)`, outside the
   Town Center footprint, clear of blockers, units and natural obstacles.
4. If spawn fails after charging, the cost is refunded and `no_space` returned.
5. `_spawn_nation_hero_at` clears the fallen-hero record and emits
   `hero_spawned`; repeating `request_recall_hero` while alive returns
   `hero_alive` without charging.

### Feedback

- Success (owner): `"<hero display name> recalled at the Town Center."`
- Failure (owner): reason-specific error via `_hero_recall_error_message`
  (`heroes_disabled`, `match_over`, `eliminated`, `hero_alive`,
  `no_fallen_hero`, `town_center_required`, `not_enough_resources`, `no_space`).
- On hero death the owner receives
  `"<hero name> has fallen — recall at the Town Center."` and the hero is
  recorded in `_fallen_heroes` (no respawn timer is started).

## Tests

`tests/integration/test_hero_recall_world.gd` — 6/6 passed:

- death marks fallen, blocks old free timer respawn;
- recall requires a completed living Town Center (destroyed site / under
  construction rejected with `town_center_required`);
- insufficient resources report `missing` without partial deduction;
- paid recall deducts once, spawns beside the Town Center and guards repeats;
- match-over / eliminated players are rejected;
- API is safe when heroes are disabled.

`tests/unit/test_hero_recall_hud.gd` covers the HUD tile/state matrix.

Command:
```bash
SUITES="res://tests/integration/test_hero_recall_world.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```

## Limitations

- Recall is instant (no channel/cast time or interrupt) and has no cooldown
  beyond the hero having to be alive/fallen.
- Only the nation hero can be recalled; there is no building/upgrade revive.
- Recall placement uses a ring search around the Town Center; a Town Center
  completely boxed in returns `no_space`.
