# Hero RPG progression & relics (skirmish, live)

Status: **implemented, wired into `SkirmishWorld`, replicated in compact snapshots/events,
shown in the shared local/network HUD + Inspect overlay, and covered by unit,
world, network and HUD tests.** Server-authoritative: clients only move heroes
and cannot submit XP, levels, relic ownership or effect outcomes.

## 1. Files

| File | Role |
|---|---|
| `scripts/domain/heroes/hero_rpg_rules.gd` | NEW `HeroRpgRules`: XP source table, award validation, XP table helper, relic bonus summary/rows copy, armor math, pickup/channel constants, deterministic drop offsets. |
| `scripts/application/services/skirmish_hero_rpg_service.gd` | NEW `SkirmishHeroRpgService`: per-player progression/ability tree/relic inventory, `award_hero_xp`, relic pickups/channel/drop, passive mana income, public progress/relic/modifier queries, signals. |
| `scripts/domain/heroes/hero_progression.gd` | Reused existing pure XP/level curve + per-level stat bonuses. |
| `scripts/domain/heroes/hero_ability_tree.gd` | Reused existing level-gated ability unlock tree (HeroDefinition `ability_ids`). |
| `scripts/domain/heroes/relic_inventory.gd` | Reused existing per-hero relic slots/ownership/bonus aggregation. |
| `scripts/application/services/skirmish_world.gd` | Wires the service: spawn/register/refresh, kill/building/site/objective XP hooks, all 8 relic effect hooks, pickup placement/tick, death drop, recall persistence, public API/signals. |
| `scripts/application/services/hero_ranged_attack_service.gd` | Uses `world.get_hero_effective_ranged_range` so Storm Feather adds +1 m to ranged reach. |
| `scripts/entities/skirmish/skirmish_unit_entity.gd` | Hero level bonuses (`set_hero_level_bonuses`), armor bonus getter, relic move speed multiplier (`set_relic_move_speed_multiplier`), resolved-stat max-health preservation. |
| `scripts/domain/entities/unit_state.gd` | `apply_max_health_change(new_max, add_delta_to_current)` keeps damage taken on level-up (no full-heal exploit). |
| `scripts/ai/skirmish_ai_controller.gd` | AI hero relic policy: safely seeks/channels a nearby relic inside 5 m when no home threat and not fighting. |
| `scripts/networking/skirmish/skirmish_interest.gd` | Adds optional per-player `hero_level`, `hero_xp`, `hero_relic_id` fields when the world exposes progression. |
| `scripts/networking/skirmish/skirmish_wire.gd` / `skirmish_wire_decode.gd` | Optional `FLAG_HERO_RPG` (0x10) compact section after player meta; strict bounds; legacy frames/`legacy_format` omit it and decode defaults 0/0/empty. |
| `scripts/networking/skirmish/skirmish_snapshot.gd` | Reliable event allowlist + strict sanitizers for `hero_leveled_up`, `relic_picked_up`, `relic_dropped`. |
| `scripts/networking/skirmish/skirmish_room_simulation.gd` | Connects world hero RPG signals to per-viewer reliable events. |
| `scripts/networking/skirmish/skirmish_room_client.gd` | `get_hero_progression(player_id)` snapshot getter (empty for legacy/hero-less frames), plus `hero_*` keys in `get_player_economy_state`. |
| `scripts/presentation/skirmish/skirmish_hud_format.gd` | Hero progression/relic text formatters + selection context keys. |
| `scripts/presentation/skirmish/skirmish_match.gd` / `skirmish_hud.gd` | Local shared HUD header status shows `Lv N · XP x/y · Relic`, hero tab detail shows level/XP/next unlock/relic line, selection status/tooltip includes full lines, `open_relic_inspect(relic_id, pickup)`. |
| `scripts/presentation/match/network_hud_world.gd` / `network_hud_presenter.gd` / `network_match_view_model.gd` / `network_skirmish_match.gd` | Network HUD adapter enriches snapshot fields from content (`get_hero_progression`, `get_hero_relic`, `get_relic_effect_summary`), shared HUD shows the same lines, combat log humanizes new events. |
| `scripts/presentation/ui/inspect_content_builder.gd` + `inspect_hero_rpg_pages.gd` | Hero page PROGRESSION + RELICS & LOOT sections, live selection rows (Hero level/Experience/Next unlock/Relic), dedicated `relic`/`relic_pickup` inspect pages for all 8 relics. |
| `tests/unit/test_hero_rpg_rules.gd` | Pure rules tests (6). |
| `tests/integration/test_hero_rpg_world.gd` | Live world tests (5). |
| `tests/integration/test_hero_rpg_network.gd` | Wire/snapshot/events/client/HUD adapter/8p budget tests (3). |
| `tests/integration/test_hero_rpg_hud.gd` | Shared HUD hero card + Inspect page tests (2). |

## 2. XP & level rules

- Curve comes from `HeroProgression` and `HeroDefinition` (`max_level = 10`,
  `base_xp_to_level = 100`, `xp_growth_multiplier = 1.35` for all 7 authored
  heroes):
  `xp_to_next(level) = max(round(100 * 1.35 ^ (level - 1)), 1)`; max level 10
  needs 0 XP. Cumulative XP to reach level 10 is 3968; XP beyond max is
  discarded and further awards return `reason = &"max_level"`.
- XP table (levels 1–10): 100, 135, 182, 246, 332, 448, 605, 817, 1103, capped.
- XP sources (`HeroRpgRules.XP_BY_SOURCE`):
  | Source | Default XP | World trigger |
  |---|---:|---|
  | `kill_unit` | 25 | A player's living hero exists when that player's unit/building kills a hostile unit (`SkirmishWorld._apply_damage_to_entity` lethal hit). |
  | `kill_building` | 60 | Same attribution for hostile building destruction. |
  | `site_capture` | 50 | Territory `site_owner_changed` to a capturing team (`owner_team == capturing_team > 0`); every active player on that team with a living hero gets XP. |
  | `objective` | 75 | Explicit `world.award_objective_xp(player_id)` / `award_hero_xp(player_id, amount, &"objective")`. |
- Only **living own hero**: service gates match live, heroes enabled, active
  non-eliminated player, registered hero state and living hero. Friendly/own
  kills grant nothing; unknown/refund/cheat sources are rejected
  (`invalid_source`); non-positive or `> MAX_XP_AWARD = 500` per-call amounts
  are rejected (`invalid_amount`); dead hero (`hero_dead`), no hero (`no_hero`),
  eliminated (`eliminated`), match over (`match_over`), legacy heroes-disabled
  worlds (`heroes_disabled`).
- Level-up stat bonuses per level above 1: **+12 max health, +2 attack damage,
  +1 armor** (data-driven fallbacks from `HeroProgression.get_level_bonuses_for`;
  optional definition overrides supported by existing class). Max health change
  adds the same delta to current health (`UnitState.apply_max_health_change`)
  so damage already taken is preserved (no full heal). Attack damage applies to
  `SkirmishUnitEntity.get_attack_damage`; armor bonus is a flat damage reduction
  in `_apply_damage_to_entity` with a 25% minimum damage floor.
- Ability unlocks use the existing `HeroAbilityTree` over `HeroDefinition.ability_ids`
  (default order levels 1, 2, 3, 5, ...). `hero_leveled_up` emits newly unlocked
  ability ids; world feedback names them.
- Progression belongs to the player/hero for the match: it **persists across
  death and Town Center recall**; the new hero entity gets the level bonuses
  re-applied once (no duplication). New match / `configure()` resets it to
  level 1, 0 XP.

## 3. Relics live in skirmish (all 8)

`RelicDefinition` data in `data/relics/*.tres` is unchanged. World effects are
applied server-side through existing hooks:

| Relic id | Acquisition | Effect bonus | Live server implementation |
|---|---|---|---|
| `relic.sunstone` | map_collectible | `gold_income_multiplier: +0.10` | `_get_player_gold_income_multiplier` (building + trade gold income). |
| `relic.wolf_totem` | map_collectible | `move_speed_multiplier: +0.08` | `SkirmishUnitEntity.set_relic_move_speed_multiplier` for all living owned units (refreshed on spawn/equip/drop). |
| `relic.storm_feather` | map_collectible | `ranged_range_bonus: +1.0 m` | `world.get_hero_effective_ranged_range` consumed by `HeroRangedAttackService` (`max_range`, clamp, target selection). |
| `relic.iron_seal` | map_collectible | `building_health_multiplier: +0.12` | `_resolve_building_stats_for` (spawn + existing buildings rescaled on equip/drop, ratio preserved). |
| `relic.aegis_shard` | temple | `armor_multiplier: +0.10` | Incoming damage to owned units divided by `1.10` in `_apply_damage_to_entity`. |
| `relic.mana_crystal` | temple | `mana_per_second: +1.0` | Service `tick` accumulates passive mana and deposits whole units via `deposit_gathered_resource(&"mana")`. |
| `relic.blood_chalice` | temple | `lifesteal_fraction: +0.15` | Hero damage dealt to hostile units/buildings heals the bearer hero for 15% of applied damage. |
| `relic.ancient_crown` | temple | `hero_aura_radius_multiplier: +0.15` | `get_hero_command_aura` radius = `command_aura_radius * 1.15`; nearby allied owned units (not the hero itself) deal `command_aura_damage_multiplier` damage. |

### Acquisition, slots, drop, uniqueness

- At match start heroes register and receive `HeroDefinition.starting_relic_ids`
  (e.g. Aurelith Sunstone, Ironvale Iron Seal) when that relic id is not already
  owned by another player. Starting relics are granted once; recall does not
  re-grant dropped starting relics.
- Every relic definition not owned is placed as a neutral world relic pickup at
  a deterministic dry-land position inside the playable bounds
  (`_find_relic_pickup_position`: ellipse rings + grid fallback, `>= 12 m` from
  every player/hero spawn, `>= 5 m` apart, never water/blocked). All 8 relic
  definitions are therefore live each match as owned starting relics + map
  pickups (2 starting + 6 pickups in standard nation matches, more with
  duplicate nations because skipped starting relic copies remain on the map).
- Pickup rules: a living hero within `PICKUP_RADIUS = 2.5 m` channels for
  `PICKUP_CHANNEL_SECONDS = 1.0 s`; channel resets if the hero leaves/dies.
  Explicit `world.request_pickup_relic(player_id, entity_id, hero_id=0)` runs the
  same validations (match live, heroes enabled, active/not eliminated, living own
  hero, optional hero id matches, known pickup, in range, free slot, relic
  unowned). Results use reason codes: `ok`, `heroes_disabled`, `match_over`,
  `eliminated`, `no_hero`, `hero_dead`, `invalid_hero`, `unknown_pickup`,
  `too_far`, `relic_owned`, `relic_slots_full`, `unknown_relic`.
- Carry limit: data-driven `HeroDefinition.relic_slots` (3 for all nation
  heroes; Vanguard 4). One world copy per relic id, never owned by two heroes;
  duplicates rejected with `relic_owned`. Pickups are refused when all slots are
  full (no unequipped hoarding).
- On hero death, **all owned/equipped relics drop** as neutral `dropped=true`
  pickups around the death position (first on the exact spot, extras in a 1.1 m
  deterministic ring), tagged `dropped_by_player_id`; the dead hero's inventory
  and effects are cleared immediately. Any living hero (owner after recall or an
  enemy) can recover them. No pickup/XP after match end or while dead.
- Network replication carries the primary equipped relic id per player
  (`hero_relic_id`) plus level/XP; owned multi-relic inventory is local/server
  state and not fully replicated (documented limitation).

## 4. Public world API (`SkirmishWorld`)

| Method | Behaviour |
|---|---|
| `get_hero_rpg_service() -> SkirmishHeroRpgService` | Service handle (server/tests). |
| `get_hero_progression(player_id) -> Dictionary` | `{player_id, hero_id, level, xp, xp_to_next, xp_progress, max_level, total_xp, is_max_level, stat_bonuses, unlocked_abilities, next_unlock, relic_id, relic_name, relic_summary, owned_relic_ids, equipped_relic_ids, relic_bonuses, relic_slots, relic_slots_used}`; `{}` without hero/heroes disabled. |
| `get_hero_level(player_id) -> int` | Current level (0 without hero). |
| `get_hero_relic(player_id) -> Dictionary` | `{relic_id (primary equipped), relic_name, relic_summary, owned_relic_ids, equipped_relic_ids, bonuses, slots, slots_used, relics:[{relic_id, display_name, summary, equipped}]}`. |
| `get_relic_effect_summary(relic_id) -> String` | Human-readable summary from definition bonuses (e.g. `"+10% gold income"`). |
| `get_hero_relic_effect_summary(player_id) -> String` | Active relic summary for the player's hero. |
| `get_relic_pickups() -> Array[Dictionary]` | Deterministic read-only pickup records `{entity_id, relic_id, relic_name, relic_summary, acquisition, position, x, z, dropped, dropped_by_player_id}`. |
| `request_pickup_relic(player_id, entity_id, hero_id=0) -> Dictionary` | Validated explicit pickup intent returning `{ok, reason, entity_id, relic_id, relic_name, relic_summary, equipped, slot_index, position}`. |
| `award_hero_xp(player_id, amount, source) -> Dictionary` | Validated XP grant; returns `{ok, reason, player_id, hero_id, source, requested, gained, previous_level, level, levels_gained, xp, xp_to_next, total_xp, unlocked_abilities}`. |
| `award_objective_xp(player_id, amount=-1) -> Dictionary` | Objective bonus using default 75 when amount < 0. |
| `get_hero_command_aura(player_id) -> Dictionary` | `{player_id, radius, damage_multiplier, morale_bonus}` with relic-folded radius (`{}` without hero). |
| `get_hero_effective_ranged_range(player_id, definition) -> float` | Authored `ranged_range` + relic flat bonus. |

World signals: `hero_xp_changed(player_id, progression)`,
`hero_leveled_up(player_id, level, unlocked_abilities)`,
`hero_relic_picked_up(player_id, relic_id, position)`,
`hero_relic_dropped(player_id, relic_id, position)`.

Service (`SkirmishHeroRpgService`) also exposes `register_hero`, `reset`,
`get_hero_relic`, `get_player_modifiers`, `get_relic_bonus`,
`get_relic_multiplier`, `get_relic_definition`, `get_relic_ids`,
`get_relic_effect_summary`, `get_unowned_relic_ids`, `spawn_relic_pickup`,
`move_relic_pickup` (admin/tests), `drop_hero_relics`, `tick`.

## 5. Network replication

- Snapshot player entries gain optional fields `hero_level` (0–100), `hero_xp`
  (XP into current level, 0..MAX_STAT) and `hero_relic_id` (StringName) only when
  the world returns progression. Frames with any such field set header
  `FLAG_HERO_RPG = 0x10` and append compact section 7 after player meta: count
  u8, then per sorted player `pid u8`, `level u8`, `xp varint`, `relic_index+1
  u8` (0 = none; relic id string lives in the shared string table). Interior
  meta byte offsets are unchanged when the flag is absent.
- Backward compatibility: frames without `FLAG_HERO_RPG` (old encoder or
  `legacy_format = true`) decode with defaults `hero_level=0`, `hero_xp=0`,
  `hero_relic_id=&""`; `SkirmishRoomClient.get_hero_progression(player_id)`
  returns `{}` for legacy/hero-less players, otherwise `{player_id, level, xp,
  xp_to_next, xp_progress, max_level, total_xp, is_max_level, relic_id,
  stat_bonuses}` using the shared default curve.
- Decoder rejects out-of-range level, oversized xp, invalid relic string index,
  duplicate/unknown player ids, wrong count, truncated/trailing bytes
  (`bad_hero_rpg`).
- Reliable events (strictly sanitized, max 10 keys):
  - `hero_leveled_up`: `{seq, tick, type, owner, level}` (owner audience, hero position visibility gate for enemies).
  - `relic_picked_up`: `{seq, tick, type, owner, relic_id}` (owner audience).
  - `relic_dropped`: `{seq, tick, type, owner, relic_id}` (position audience; enemies see it only when the drop position is visible/in interest range).
- `NetworkHudWorld.get_hero_progression(player_id)` / `get_hero_relic(player_id)`
  enrich the snapshot fields with the player's authored hero definition
  (curve, stat bonuses, ability tree unlocks/next unlock, relic name/summary),
  and `NetworkHudPresenter` feeds the shared `SkirmishHud` the same status lines
  as single-player.
- Budget: 8-player 112-entity hero keyframes stay chunked under the existing
  `SkirmishWire.MAX_FRAME_BYTES = 1064 B` frame budget (each chunk RPC <= 1400 B);
  a small 8-player hero delta stays one chunk <= 400 B. Synthetic states without
  hero keys keep the exact pre-change layout/size.

## 6. HUD & inspect

- Local shared `SkirmishHud` + network shared HUD:
  - Hero identity header status line shows `Lv N · XP x/y · <Relic>` (compact);
    full tooltip has role status, level/XP, next unlock and relic name/effect
    (`SkirmishHudFormat.format_hero_progression_lines`).
  - Hero tab detail hint shows the progression lines; status strip tooltip
    repeats them.
  - Selection status text includes the progression lines (inspect CURRENT
    SELECTION section shows them too).
- Inspect overlay:
  - Hero page sections `HERO PROGRESSION` (level cap, XP curve, per-level
    bonus, XP table, ability unlocks, next unlock) and `RELICS & LOOT`
    (starting relic, pickup radius/channel, carry limit, drop rule, owned
    relics).
  - Live selection rows: Hero level, Experience, Next unlock, Relic (name and
    effect summary).
  - Dedicated relic/loot inspect page (`kind: "relic"` or `"relic_pickup"`):
    all bonus effect rows with authoritative explanations, acquisition/drop
    rules, pickup status/position when provided; HUD helper
    `SkirmishHud.open_relic_inspect(relic_id, pickup)`.

## 7. Tests (targeted only)

- `tests/unit/test_hero_rpg_rules.gd` — 6/6 passed.
- `tests/integration/test_hero_rpg_world.gd` — 5/5 passed (initial progression,
  deterministic pickups/uniqueness/legacy inert, kill/building/site XP,
  level-up stats + no heal exploit, award gates/cap, starting/pickup/channel
  relic effects, slot limit, death drop, recall persistence, enemy recovery,
  match-over rejects, ranged/mana/lifesteal/armor effects, AI safe relic policy).
- `tests/integration/test_hero_rpg_network.gd` — 3/3 passed (wire round-trip/
  delta/legacy/malformed, real room simulation snapshot + events + client getter
  + HUD adapter + legacy defaults, 8p 112-entity chunk <= 1064 B frame budget and
  delta <= 400 B).
- `tests/integration/test_hero_rpg_hud.gd` — 2/2 passed (shared HUD stub card
  text, all 8 relic inspect pages, pickup status page, live SkirmishMatch XP
  level-up + relic pickup HUD/inspect update).
- Regression suites re-run once at the end (targeted): existing hero tests,
  `test_hud_inspect_menu`, `test_hero_skills_hud`, `test_hero_recall_hud`,
  `test_ui_copy_hygiene`, `test_skirmish_net_sync`, code hygiene, content
  validator.

Commands:
```bash
SUITES="res://tests/unit/test_hero_rpg_rules.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
SUITES="res://tests/integration/test_hero_rpg_world.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```

## 8. Known limitations / future work

- Only the primary equipped relic id is replicated per player in compact
  snapshots; additional owned relics are visible on the server and hero inspect
  locally, but the network HUD shows one active relic until a fuller relic list
  is added to the wire.
- World relic pickups have no 3D pickup mesh/minimap marker yet (data/APIs and
  inspect page are live; presentation mesh is a follow-up).
- Relic slot count is data-driven 3 (Vanguard 4), not the suggested 1–2 cap;
  documented above.
- Command aura applies its damage multiplier and Crown-scaled radius; aura
  morale bonus is surfaced in API/inspect but not yet fed into the optional
  morale resolver.
- `move_speed_multiplier` (Wolf Totem) scales all living owned units, matching
  the relic description; it is reapplied on spawn/equip/drop but does not
  rewrite cached routes.
- Live 2-client E2E for hero RPG was not re-run; covered by wire/simulation/
  client/HUD tests and existing network regression suites.
