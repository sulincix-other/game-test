# Hero skills — data, domain, service and world hook contract

Status: **implemented, hooked into `SkirmishWorld` and covered by unit + integration +
world + HUD tests** (hook landed by COMBAT-TACTICS; service/domain/data/tests/docs owned by
this slice). Request (TR): every hero gets mount/dismount (Warhorse), a nearby heal (Mend
Allies) and a soldier retinue (Call Retinue); each of the four nations adds one nation skill.

## 1. Files

| File | Role |
|---|---|
| `data/abilities/warhorse.tres` | `ability.warhorse` — mount toggle, `effect_id = mount`, move mult 1.45, cd 2 s. |
| `data/abilities/mend_allies.tres` | `ability.mend_allies` — heal burst, radius 6 m, +35 HP, cd 18 s. |
| `data/abilities/call_retinue.tres` | `ability.call_retinue` — retinue, radius 10 m, cd 12 s. |
| `data/abilities/dawn_benediction.tres` | `ability.dawn_benediction` — Aurelith, radius 8 m, +70 HP, cd 30 s. |
| `data/abilities/sandstorm.tres` | `ability.sandstorm` — Dunescar, radius 6 m, 40 pierce, cd 25 s. |
| `data/abilities/iron_oath.tres` | `ability.iron_oath` — Ironvale, radius 6 m heal 35 + `secondary_radius` 5 m damage 25 pierce, cd 28 s. |
| `data/abilities/hawkeye_volley.tres` | `ability.hawkeye_volley` — Thornwood, ground target `cast_range` 14 m, blast radius 3.5 m, 50 pierce, cd 22 s. |
| `scripts/domain/heroes/hero_skill_rules.gd` | NEW `HeroSkillRules`: ids, reason constants, nation mapping, geometry/slots/selection, ground-target resolution, cooldown math, `.tres` loader. |
| `scripts/domain/heroes/hero_retinue_controller.gd` | NEW `HeroRetinueController`: Call Retinue roster, formation slots, throttled follow orders, engage/resume loop, manual-order release heuristic. |
| `scripts/application/services/hero_skill_service.gd` | NEW `HeroSkillService`: authoritative validation, cooldowns, mount state, instant effects, feedback, signals, limit-order sync. |
| `scripts/domain/content/ability_definition.gd` | Additive: `VALID_EFFECTS` + `mount/retinue/benediction/sandstorm/iron_oath/hawkeye_volley`; `STATE_EFFECTS = [mount, retinue]` satisfy `_has_any_effect()`; exported `secondary_radius` (validated >= 0). |
| `tools/validators/folder_rules.gd` | Additive one-line fix: `_ability_has_effect()` accepts `AbilityDefinition.STATE_EFFECTS` so `call_retinue.tres` passes content validation. |
| `tests/unit/test_hero_skill_rules.gd` | 9 unit tests: per-hero/nation lists, legacy heroes, data values, slots/determinism, eligibility, ground targeting, cooldown math, reason constants. |
| `tests/integration/test_hero_skill_service.gd` | 14 tests with a stub world + real `SkirmishUnitEntity`: mount/death/respawn, Mend, Dawn, Sandstorm, Iron Oath, Hawkeye, Call Retinue follow/engage/release, reason matrix, info matrix, reset. |
| `tests/integration/test_hero_skills_world.gd` | 6 tests through the real `SkirmishWorld` delegates, world damage pipeline, `world.advance()` ticks and `SkirmishUnitEntity` mount speed. |
| `tests/unit/test_ability_definitions.gd` | `EXPECTED_IDS` extended with the 7 hero-skill abilities + seeded-value test. |

## 2. Skill data

All seven `.tres` files live in `data/abilities/` (filename = `<id without ability.>.tres`),
`kind = active` (the catalog test forbids `kind = toggle`; UI kind is derived by
`HeroSkillRules.get_skill_kind(definition)`, which reports `&"toggle"` for `EFFECT_MOUNT`),
`target_filter`, `enabled = true`, non-empty display name/description, tags include `hero_skill`.

| Skill id | Owner | `effect_id` | Target | Radius | Secondary | Range | Cooldown | Magnitude |
|---|---|---|---|---|---|---|---|---|
| `ability.warhorse` | all heroes | `mount` | self | — | — | — | 2 s | `move_speed_multiplier = 1.45` |
| `ability.mend_allies` | all heroes | `heal` | area/allies | 6 m | — | — | 18 s | `heal_per_tick = 35` (instant burst) |
| `ability.call_retinue` | all heroes | `retinue` | area/allies | 10 m | — | — | 12 s | state effect (max 8 followers) |
| `ability.dawn_benediction` | Aurelith (`hero.aurelith_dawnmarshal`) | `benediction` | area/allies | 8 m | — | — | 30 s | `heal_per_tick = 70` |
| `ability.sandstorm` | Dunescar (`hero.dunescar_sandblade`) | `sandstorm` | area/enemies | 6 m | — | — | 25 s | `damage_per_tick = 40`, pierce |
| `ability.iron_oath` | Ironvale (`hero.ironvale_warden`) | `iron_oath` | area/all | 6 m (heal) | 5 m (damage) | — | 28 s | heal 35, damage 25 pierce |
| `ability.hawkeye_volley` | Thornwood (`hero.thornwood_huntmaster`) | `hawkeye_volley` | ground/enemies | 3.5 m | — | 14 m | 22 s | `damage_per_tick = 50`, pierce |

Legacy heroes (`hero.knight`, `hero.vanguard`, `hero.crimson_knight`) and unknown non-empty
hero ids get only the three universal skills; an empty hero id gets `[]`.

## 3. Domain rules (`HeroSkillRules`, all static)

- Ids: `ABILITY_WARHORSE`, `ABILITY_MEND_ALLIES`, `ABILITY_CALL_RETINUE`,
  `ABILITY_DAWN_BENEDICTION`, `ABILITY_SANDSTORM`, `ABILITY_IRON_OATH`, `ABILITY_HAWKEYE_VOLLEY`;
  `UNIVERSAL_SKILL_IDS` (3), `ALL_SKILL_IDS` (7).
- Reasons: `REASON_OK = &""`, `heroes_disabled`, `match_inactive`, `eliminated`, `no_hero`,
  `hero_dead`, `unknown_skill`, `on_cooldown`, `out_of_range`, `no_targets`.
- `get_skill_ids_for_hero(hero_id) -> Array[StringName]` returns
  `[warhorse, mend_allies, call_retinue, nation_skill]` (or universal only).
- `get_nation_skill_id(hero_or_nation_id) -> StringName` accepts a hero id or a nation id.
- `resolve_mount_multiplier(definition) -> float`: data `move_speed_multiplier` when valid
  (> 1.0), else `MOUNTED_MOVE_SPEED_MULTIPLIER = 1.45`.
- Geometry: `planar_distance`, `is_in_radius` (XZ distance, non-negative finite radius),
  `get_hero_forward/right(yaw)`, `get_retinue_slot_position(origin, yaw, slot)` (8 deterministic
  slots behind/beside the hero using the entity convention `yaw = atan2(dx, dz)`),
  `get_hero_forward_position`, `is_within_bounds`, `clamp_position_to_bounds`.
- Selection: `is_retinue_eligible(is_alive, is_worker, is_naval, is_hero, attack_damage)`,
  `select_retinue_candidates(candidates, origin, radius, max_count)` (closest first, ties by
  entity id, capped at `RETINUE_MAX_UNITS = 8`), `select_ids_in_radius`,
  `select_nearest_candidate` (ties by lowest id; 0 when none).
- Ground targeting: `resolve_ground_target(hero_position, hero_yaw, target_position, cast_range,
  bounds) -> {ok, reason, impact_point}` — zero or non-finite target aims
  `HAWKEYE_DEFAULT_FORWARD_DISTANCE = 8.0` m along hero forward; rejects targets farther than
  `cast_range` or outside bounds (inset 0.5 m) with `out_of_range`; impact keeps the hero's Y.
- Cooldowns: `clamp_cooldown`, `roll_cooldown`, `is_ready`, `format_amount`.
- `load_skill_definitions(directory := "res://data/abilities") -> {ability_id: AbilityDefinition}`
  loads only valid definitions whose file stem matches the id.

Constants: `RETINUE_ENGAGE_RADIUS = 8.0`, `RETINUE_ENGAGE_MAX_FOLLOWER_DISTANCE = 8.0`,
`RETINUE_REISSUE_DISTANCE = 0.8`, `RETINUE_REISSUE_INTERVAL = 0.25`,
`RETINUE_SLOT_ARRIVAL_DISTANCE = 0.6`, `RETINUE_ARRIVED_TOLERANCE = 1.5`,
`RETINUE_ORDER_EPSILON = 0.05`, `GROUND_CAST_BOUNDS_INSET = 0.5`, `SLOT_BOUNDS_INSET = 1.0`.

## 4. Service API (`HeroSkillService extends RefCounted`)

Signals:
- `skill_used(payload: Dictionary)` — payload keys exactly:
  `player_id, hero_entity_id, ability_id, origin, radius, affected_ids, healed_total,
  damage_total, mounted, impact_point`.
- `mount_changed(player_id: int, mounted: bool)` — emitted on every successful mount toggle,
  when a mounted hero dies (false), on `reset()`/`configure()` for mounted heroes (false), and
  when a new hero entity (recall/respawn) replaces a mounted one (false).

Lifecycle:
- `configure(world: Node)` — binds the world (a `SkirmishWorld` or compatible stub), loads the
  seven definitions and calls `reset()`.
- `reset()` — clears cooldowns, mount flags, hero tracking and retinues. Live mounted heroes get
  `set_mount_speed_multiplier(1.0)` and a `mount_changed(player_id, false)` per mounted player.
- `tick(delta: float)` — ignores non-finite/non-positive deltas; advances cooldowns, syncs hero
  liveness (death clears mount + retinue; a new hero entity id resets that player's cooldowns,
  retinue and mount) and drives `HeroRetinueController.tick(delta)`.

Queries:
- `get_hero_skill_ids(player_id) -> Array[StringName]` — HUD order; `[]` when the player has no
  living hero and no resolvable hero definition.
- `get_hero_skill_info(player_id) -> Array[Dictionary]` — one entry per skill:
  `{ability_id, display_name, description, kind ("toggle"|"active"), cooldown,
  cooldown_remaining, ready, reason, radius, cast_range, target_type, icon_key}`;
  `icon_key = ability_id`.
- `can_use(player_id, ability_id) -> {ok, reason, cooldown_remaining}`.
- `get_skill_cooldown_remaining(player_id, ability_id) -> float` (0 when ready/unknown).
- `is_hero_mounted(player_id) -> bool`.
- `get_retinue_unit_ids(player_id) -> Array[int]` (slot order; `[]` when none).

Request:
- `request_skill(player_id, ability_id, target_position := Vector3.ZERO,
  aim_direction := Vector3.ZERO) -> Dictionary` — `aim_direction` is accepted for controller
  parity; instant effects use `target_position`. Result keys (always all 12):
  `{ok, reason, ability_id, cooldown_remaining, affected_ids, healed_total, damage_total,
  retinue_ids, mounted, impact_point, origin, radius}`. On failure `impact_point = Vector3.ZERO`,
  `affected_ids = []`, totals 0, `retinue_ids` = current roster, `mounted` = current state.
  On success `cooldown_remaining` starts at the ability's full cooldown, `origin` is the hero
  position, `radius` is the data radius, `impact_point` is the hero position (self/area casts)
  or the resolved strike point (Hawkeye Volley).

Validation order: `match_inactive` (world not live) -> `heroes_disabled` -> `eliminated`
(inactive or eliminated player) -> `unknown_skill` (not one of the 7, not in the hero's list,
or missing data) -> `no_hero` / `hero_dead` (`hero_dead` once a living hero was seen this match
or the world reports a respawn timer) -> `on_cooldown` -> `no_targets` (Mend Allies with no
wounded owned unit in 6 m; Call Retinue with no eligible owned unit in 10 m). Failed requests
never start a cooldown and never emit `skill_used` or feedback.

Effects (all server-authoritative instant resolves):
- **Warhorse**: toggles `_mounted[player_id]`; calls `hero.set_mount_speed_multiplier(mult)`
  when the entity exposes it (older/stub entities still toggle state); alternate mounts use
  the data multiplier (1.45), dismount restores 1.0. Feedback `Warhorse mounted.` /
  `Dismounted.`.
- **Mend Allies** (`effect_id = heal`): heals living owned units in radius (hero included),
  skipping full-health units, capped at max health; fails `no_targets` without cooldown when
  nobody is wounded. Feedback `Mend Allies restored N health to M units.`.
- **Dawn Benediction**: same heal burst with `radius`/`heal_per_tick`, never fails
  `no_targets` (always fires and spends cooldown). Feedback `<Display Name> restored N health to M units.`.
- **Sandstorm**: damages hostile **units** (not buildings, not neutral animals, not allies)
  within radius through `world._apply_damage_to_entity(target, amount, hero)`; `damage_total` is
  the measured health actually removed (armour/counter/nation multipliers included). Fires with
  zero targets and spends cooldown. Feedback `Sandstorm struck N enemies for D damage.`.
- **Iron Oath**: heals owned units in `radius` (35) and damages hostile units in
  `secondary_radius` (25, falls back to `radius` if unset) in one cast/cooldown. `affected_ids`
  is the sorted union of healed and damaged ids; feedback `Iron Oath restored N health to M
  allies and struck E enemies for D damage.`.
- **Hawkeye Volley**: resolves `target_position` with `resolve_ground_target` (zero target -> 8 m
  along hero facing; out-of-range/out-of-bounds -> `out_of_range` with no cooldown). Turns the
  hero toward the impact when it is not the origin, then damages hostile units and buildings
  within `radius` of the impact through the world pipeline. `impact_point` is the strike point.
  Feedback `Hawkeye Volley struck N enemies for D damage.`.
- **Call Retinue**: selects up to 8 eligible living owned combat units within 10 m (not the
  hero, not workers, not naval, attack damage > 0; closest first, ties by entity id), replaces
  any previous roster, assigns slot order and issues initial follow orders immediately.
  Feedback `N soldiers fell in beside your hero.`.

Amounts in feedback use `HeroSkillRules.format_amount` (whole numbers without `.0`).

## 5. Call Retinue behaviour (`HeroRetinueController`)

- **Slots**: 8 fixed offsets `(lateral right, back)` in hero facing:
  `(-1.5, 0.7), (1.5, 0.7), (-2.6, 2.0), (2.6, 2.0), (0.0, 2.6), (-1.3, 3.7), (1.3, 3.7),
  (0.0, 4.9)`; slot positions are clamped to map bounds (inset 1.0 m). Slot index = selection
  order (closest first).
- **Follow**: initial order is `order_move(slot)` when farther than 0.6 m from the slot, else
  `order_stop()`. Every tick: a mover within 0.6 m of its issued slot gets `order_stop()`. A
  new `order_move` is issued only when the hero moved > 0.8 m or the slot position moved
  > 0.8 m since the last issue, and never more often than every 0.25 s (per-follower timer).
- **Engage**: the nearest hostile **unit or building** (enemy-owned living entities; neutral
  animals/resources are never chosen) within 8 m of the hero is adopted as the engage target.
  Followers that are idle/moving and within 8 m of the hero get `order_attack(target_id)`. The
  attack order is held while the target stays valid; when the target dies/leaves validity the
  follower resumes following (slot order reissued). Followers farther than 8 m from the hero
  keep following instead of engaging.
- **Release**: the controller records what it last issued per follower
  (`issued_task`, `issued_target_id`, `issued_move_target`). A follower is released (dropped
  from the roster, its current order untouched) when its task no longer matches: a different
  move destination, stop far from the issued target, gather/build/carry/other worker tasks, or
  an attack while moving / on a target that is not the world's auto-attack target. A follower
  that settled at its slot and auto-attacks via the world (`get_auto_attack_target_id` or
  auto-attack enabled + hostile inside vision) is adopted as `MODE_ATTACK` and resumes
  following once that target dies. Membership also ends when the unit dies, stops being
  eligible, or the hero dies (cleared on the next tick), and `reset()` clears all retinues.
- **Determinism**: players ticked in sorted id order, members in slot order, hostiles collected
  from sorted hostile player ids and sorted entity ids, nearest-target ties pick the lowest id.

## 6. World hook contract (applied in `skirmish_world.gd` by COMBAT-TACTICS)

Signals: `hero_skill_used(payload: Dictionary)`, `hero_mount_changed(player_id: int, mounted: bool)`.

```gdscript
# configure() / _init()
_hero_skill_service = HeroSkillService.new()
_hero_skill_service.configure(self)
_hero_skill_service.skill_used.connect(_on_hero_skill_used)
_hero_skill_service.mount_changed.connect(_on_hero_mount_changed)

# start_match() reset
if _hero_skill_service != null:
	_hero_skill_service.reset()

# advance(delta)
if _hero_skill_service != null:
	_hero_skill_service.tick(delta)

func _on_hero_skill_used(payload: Dictionary) -> void:
	hero_skill_used.emit(payload)

func _on_hero_mount_changed(player_id: int, mounted: bool) -> void:
	hero_mount_changed.emit(player_id, mounted)

# Public delegates
func get_hero_skill_service() -> HeroSkillService
func get_hero_skills(player_id: int) -> Array[Dictionary]
func can_use_hero_skill(player_id: int, ability_id: StringName) -> Dictionary
func request_hero_skill(player_id: int, ability_id: StringName,
	target_position: Vector3 = Vector3.ZERO, aim_direction: Vector3 = Vector3.ZERO) -> Dictionary
func is_hero_mounted(player_id: int) -> bool
func request_hero_toggle_mount(player_id: int, hero_entity_id: int = 0) -> Dictionary
```

`request_hero_toggle_mount` with a positive `hero_entity_id` rejects stale/mismatched ids with
`no_hero` before toggling `ability.warhorse`. Delegates return safe shapes (empty arrays /
`HeroSkillService.build_failure_result`) if the service is missing or the match is inactive.

Entity hook (`SkirmishUnitEntity`, added by COMBAT-TACTICS):

```gdscript
var _mount_speed_multiplier: float = 1.0  # sanitized to 1.0..3.0

func get_move_speed() -> float:
	return base_speed * LivestockRules.get_carry_speed_multiplier(is_carrying_sheep()) \
		* _mount_speed_multiplier

func set_mount_speed_multiplier(multiplier: float) -> void: ...
func get_mount_speed_multiplier() -> float: ...
```

`HeroSkillService` calls `set_mount_speed_multiplier` only when the method exists, so stubs and
older entities never crash.

## 7. Notes for HERO-CAM / UI-POLISH

- HUD tiles should call `world.get_hero_skills(player_id)` each refresh (entries carry
  `cooldown_remaining`, `ready`, `reason`, `kind`, `icon_key`) and send intents through
  `world.request_hero_skill(player_id, ability_id, target_position, aim_direction)` or
  `world.request_hero_toggle_mount(player_id, hero_entity_id)`.
- Hawkeye Volley uses `target_type = &"ground"`: pass the cursor ground point as
  `target_position`; `Vector3.ZERO` deliberately means "8 m ahead". Use the returned
  `impact_point` and `radius` for the AoE preview/impact marker.
- Warhorse tile state comes from `world.is_hero_mounted(player_id)` and
  `world.hero_mount_changed`; do not read entity speed.
- `world.hero_skill_used(payload)` is sufficient for cosmetic VFX (origin/impact_point/radius/
  affected_ids/mounted); gameplay state is already applied by the service.
- Unit UI may show "mounted" while `hero.get_mount_speed_multiplier() > 1.0`.

## 8. Validation

Commands (Godot 4.8 headless binary `/home/a/test/Godot_v4.8-stable_linux.x86_64`):

- `SUITES="res://tests/unit/test_hero_skill_rules.gd,res://tests/unit/test_ability_definitions.gd,res://tests/integration/test_hero_skill_service.gd,res://tests/integration/test_hero_skills_world.gd" godot --headless --path . --script res://tests/run_suites.gd`
  -> 35 tests, 0 failed.
- `SUITES="res://tests/integration/test_ability_service.gd,res://tests/unit/test_hero_ability_tree.gd,res://tests/unit/test_content_validator.gd" ...` -> 42 tests, 0 failed.
- `SUITES="res://tests/integration/test_hero_skill_hooks_world.gd,res://tests/unit/test_hud_hero_skills.gd,res://tests/integration/test_hero_skills_hud.gd" ...` -> 10 tests, 0 failed (COMBAT/UI consumers).
- `godot --headless --path . --script res://tools/run_content_validation.gd` -> `RESULT: PASSED (0 error(s), 0 warning(s))`.
- `SUITES="res://tests/unit/test_code_hygiene.gd" ...` run last (see final report).

Known limitations / notes:
- No dedicated ability icon assets: `icon_key` is the ability id; UI maps it to its own glyphs.
- Effects are instant on request; there are no cast bars, projectiles or VFX in this slice.
- Retinue manual-order detection is a task-record heuristic; any order that produces the same
  move target within 0.05 m or the same attack target as the controller's own order is treated
  as still ours, and a follower that auto-attacks through the world while settled is adopted as
  defending until that target dies.
- Cooldowns live in memory per match and reset on `reset()`/`start_match()`, on a new hero
  entity id, and are not persisted across server restarts.
- Damaging skills route through `_apply_damage_to_entity`, so armour/counter/nation/morale
  multipliers apply and `damage_total` reflects the health actually removed.
