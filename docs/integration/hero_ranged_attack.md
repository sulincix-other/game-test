> **Update:** hero ranged damage values were buffed +30% (Knight 34, Huntmaster 31, Dawnmarshal 25, etc.; see `combat_only_victory.md`). Mounted hero now takes +25% incoming damage.

# Hero aimed ranged attack — data, domain, service, FX and integration contract

Status: **agent slice complete, world hook NOT yet applied on disk** (skirmish_world.gd is owned
by the BOUNDS agent). Everything below except the world hook and the HERO-CAM wiring is
implemented and unit-tested. Request (TR): heroes get an aimed ranged attack (arrow-like) usable
from hero mode by aiming.

## 1. What was implemented (owned files)

| File | Role |
|---|---|
| `scripts/domain/content/hero_definition.gd` | 7 new exported ranged fields + `has_ranged_attack()` + `_validate_ranged_profile()`. `ranged_damage = 0` keeps legacy melee-only definitions valid. |
| `data/heroes/*.tres` (7) | Tuned ranged profile appended to each hero; melee stats untouched. |
| `scripts/domain/heroes/skirmish_hero_ranged_rules.gd` | NEW `SkirmishHeroRangedRules`: pure aim sanitize, aim-distance resolve, aim-cone test/select, muzzle/impact geometry, travel time/flight interpolation (linear + thrown arc), cooldown helpers, reason constants. |
| `scripts/application/services/hero_ranged_attack_service.gd` | NEW `HeroRangedAttackService`: authoritative per-hero cooldown + in-flight shots, target pick from world hostiles, delayed damage through the world's combat pipeline, `shot_fired` / `shot_resolved` signals. |
| `scripts/presentation/heroes/hero_ranged_fx_factory.gd` | NEW `HeroRangedFxFactory`: primitive low-poly arrow / bolt / dagger / javelin meshes, additive trail mesh, impact flash mesh. |
| `scripts/presentation/heroes/hero_ranged_projectile_fx.gd` | NEW `HeroRangedProjectileFx`: pooled deterministic projectile/trail/impact presentation bound to `world.get_hero_ranged_service()`. No physics, no per-frame allocations. |
| `project.godot` | InputMap action `hero_ranged_aim` (RMB / mouse button 2). No other setting touched. Fire reuses `hero_attack` (LMB). |
| `tests/unit/test_hero_ranged_rules.gd` | 11 unit tests (hero data, validation, aim/cone/selection, geometry/travel, cooldown, determinism, stub-world service rejections). |
| `tests/integration/test_hero_ranged_attack.gd` | 8 integration tests (7 world-API tests needing the hook below + 1 FX pool/flight test that runs standalone). |
| `/tmp/opencode/hero_ranged_preview.gd` | Standalone DISPLAY=:2 render preview (not in repo). |

### Hero tuning (all 7 heroes have `ranged_damage > 0`, `ranged_damage_type = pierce`)

| Hero (file) | Melee kept | Kind | Dmg | Range | Interval | Speed | Cone |
|---|---|---|---|---|---|---|---|
| Knight (`knight.tres`) | 18 / 1.9 / 0.9 | `bolt` | 26 | 16 m | 2.0 s | 46 m/s | 8° |
| Crimson Knight (`crimson_knight.tres`) | 18 / 1.9 / 0.9 | `bolt` | 28 | 18 m | 2.1 s | 48 m/s | 8° |
| Ironvale Warden (`ironvale_warden.tres`) | 26 / 2.0 / 1.05 | `bolt` | 16 | 14 m | 2.2 s | 42 m/s | 10° |
| Thornwood Huntmaster (`thornwood_huntmaster.tres`) | 25 / 7.0 / 1.15 | `arrow` | 24 | 26 m | 1.25 s | 38 m/s | 10° |
| Dunescar Sandblade (`dunescar_sandblade.tres`) | 30 / 1.8 / 0.85 | `dagger` | 18 | 13 m | 0.7 s | 26 m/s | 14° |
| Aurelith Dawnmarshal (`aurelith_dawnmarshal.tres`) | 22 / 2.0 / 1.0 | `javelin` | 19 | 17 m | 1.5 s | 30 m/s | 12° |
| Vanguard (`vanguard.tres`) | 12 / 1.9 / 1.1 | `javelin` | 12 | 15 m | 1.4 s | 28 m/s | 12° |

Archetype intent: knights/wardens = slow heavy crossbows (hard per-shot burst, long reload);
huntmaster = longbow (longest range, steady fire); sandblade = fast thrown daggers (short range,
0.7 s cadence); commanders = javelins. Arrow/bolt fly flat; dagger/javelin use a small visual arc
in FX only (domain flight time stays horizontal distance / speed).

## 2. Domain + service API

`HeroDefinition` fields: `ranged_damage`, `ranged_range`, `ranged_interval`,
`ranged_projectile_speed`, `ranged_aim_cone_degrees`, `ranged_damage_type`,
`ranged_projectile_kind` (`arrow|bolt|dagger|javelin`). `validate()` requires valid values when
`ranged_damage > 0`; `has_ranged_attack()` is the enable switch.

`SkirmishHeroRangedRules` (all static): `sanitize_aim_direction` (flatten XZ, unit length, zero on
degenerate/non-finite), `sanitize_aim_distance(requested, range)` (<=0/NaN -> full range, clamped
to `[0.5, range]`), `is_in_aim_cone` (half-cone + target angular radius, range + radius),
`select_target` (candidates `{entity_id, position, radius}`; smallest angle, then distance, then
entity id), `get_shot_origin` (0.6 m ahead, 1.25 m up), `compute_miss_impact`,
`compute_target_impact`, `compute_travel_time`, `compute_flight_position`, `get_arc_height`,
`get_facing_yaw`, `roll_cooldown` / `clamp_cooldown` / `is_ready` / `has_shot_arrived`.
Reasons: `match_inactive`, `invalid_hero`, `ranged_disabled`, `cooldown`, `invalid_aim`.

`HeroRangedAttackService extends RefCounted` (`class_name`):

- `configure(world: Node)` / `reset()`
- `request_fire(player_id, hero_entity_id, aim_direction, aim_distance = -1.0) -> Dictionary` with
  keys `ok, reason, cooldown_remaining, target_entity_id, impact_point, travel_time, damage,
  projectile_kind, shot_id`. Validation order: match live (world `is_match_live`, fallback
  `is_match_started && !is_match_over`) -> owned, alive, hero-flagged unit whose `hero_id` meta
  matches the nation's `HeroDefinition` -> ranged enabled -> cooldown -> non-zero horizontal aim.
  Target pick: hostile players from `get_hostile_player_ids` (sorted), `get_units` then
  `get_buildings`, alive, fog-visible via `is_entity_visible_to` when fog is enabled, inside cone
  and range. No target = valid skill shot (`ok = true`, `target_entity_id = 0`, flies to
  `aim_distance` or full range at muzzle height). On success starts cooldown = `ranged_interval`,
  turns the hero toward the aim yaw, queues the shot and emits `shot_fired(shot)`.
- `tick(delta)`: rolls cooldowns; advances shots; on arrival re-validates the target (alive,
  still hostile; dead/despawned/converted target -> miss) and applies `damage` via
  `world.apply_hero_ranged_damage(target, amount, hero_source)`; emits `shot_resolved(shot)`.
- Signals: `shot_fired(shot: Dictionary)`, `shot_resolved(shot: Dictionary)`. Shot payload keys:
  `shot_id, owner_player_id, hero_entity_id, kind, projectile_kind, damage, damage_type,
  target_entity_id, from, to, aim_direction, speed, travel_time, elapsed, hit, resolved,
  applied_damage` (internal `_source_entity` node ref is stripped from all copies/signals).
- `get_cooldown_remaining(hero_entity_id)`, `get_cooldown_total(hero_entity_id)`,
  `get_active_shots() -> Array[Dictionary]` (copies), `is_shot_in_flight(shot_id)`,
  `get_ranged_definition(player_id, hero_entity_id)`, static `build_failure_result(reason, cd)`.

Presentation/reporting note: `damage` is the definition value; the world pipeline may multiply it
by nation/tech modifiers (e.g. Thornwood +12% ranged) before health is reduced.

## 3. World hook patch for lead (`scripts/application/services/skirmish_world.gd`)

Not applied by this agent (file owned by BOUNDS agent). Anchors verified against the file as of
2026-12-27 21:43 (5321 lines, unchanged during this task). Apply with `edit` using the quoted
anchor lines; line numbers are guidance only.

### 3.1 Signals — after `signal hero_died(player_id: int, hero_id: StringName)` (~L56)

```gdscript
signal hero_ranged_shot_fired(shot: Dictionary)
signal hero_ranged_shot_resolved(shot: Dictionary)
```

### 3.2 Member — after `var _conversion_service: ConversionService = null` (~L189)

```gdscript
var _hero_ranged_service: HeroRangedAttackService = null
```

### 3.3 `_init()` — after `_conversion_service.conversion_reverted.connect(_on_conversion_reverted)` (~L249)

```gdscript
	_hero_ranged_service = HeroRangedAttackService.new()
	_hero_ranged_service.configure(self)
	_hero_ranged_service.shot_fired.connect(_on_hero_ranged_shot_fired)
	_hero_ranged_service.shot_resolved.connect(_on_hero_ranged_shot_resolved)
```

### 3.4 `start_match()` reset — after `_conversion_service.reset()` block (~L470-471)

Anchor (`if _conversion_service != null:` / `\t_conversion_service.reset()`), add below it:

```gdscript
	if _hero_ranged_service != null:
		_hero_ranged_service.reset()
```

### 3.5 `advance(delta)` tick — after `_tick_hero_respawns(delta)` (~L3289)

Anchor: the line `\t_tick_hero_respawns(delta)` inside `advance()` (unique; next line is
`\tif _conversion_service != null:`). Insert directly after it:

```gdscript
	if _hero_ranged_service != null:
		_hero_ranged_service.tick(delta)
```

### 3.6 API block — before `func _tick_hero_respawns(delta: float) -> void:` (~L4926)

Anchor: `\treturn hero\n\n\nfunc _tick_hero_respawns(delta: float) -> void:` (end of
`_owned_hero_unit`). Insert between `return hero` and `_tick_hero_respawns`:

```gdscript
func get_hero_ranged_service() -> HeroRangedAttackService:
	return _hero_ranged_service


## Public liveness query so services never depend on private world state.
func is_match_live() -> bool:
	return _is_match_live()


## Authoritative entry point for the hero-mode aimed ranged attack. The caller
## sends only an aim direction; ownership, cooldown, target pick and damage
## resolution happen in HeroRangedAttackService.
func request_hero_ranged_attack(
	player_id: int,
	hero_entity_id: int,
	aim_direction: Vector3,
	aim_distance: float = -1.0
) -> Dictionary:
	if _hero_ranged_service == null:
		return HeroRangedAttackService.build_failure_result(
			SkirmishHeroRangedRules.REASON_MATCH_INACTIVE
		)
	return _hero_ranged_service.request_fire(player_id, hero_entity_id, aim_direction, aim_distance)


## Applies ranged hero shot damage through the shared combat pipeline
## (nation multipliers, UnitState health, death/kill handlers).
func apply_hero_ranged_damage(target: Node3D, amount: float, source: Node3D = null) -> bool:
	if target == null or not is_instance_valid(target) or not is_finite(amount) or amount <= 0.0:
		return false
	if not (target is SkirmishUnitEntity or target is BuildingEntity):
		return false
	var state: UnitState = target.call("get_state") as UnitState
	if state == null or not state.is_alive():
		return false
	_apply_damage_to_entity(target, amount, source)
	return true


func _on_hero_ranged_shot_fired(shot: Dictionary) -> void:
	hero_ranged_shot_fired.emit(shot)


func _on_hero_ranged_shot_resolved(shot: Dictionary) -> void:
	hero_ranged_shot_resolved.emit(shot)
```

Notes:
- `hero_ranged_shot_fired` / `hero_ranged_shot_resolved` are convenience world-level mirrors
  (EventBus/HUD hooks); presentation should bind to `get_hero_ranged_service()` signals directly.
- No new `var`/`const` names collide with existing world members (checked by grep: no
  `hero_ranged` / `is_match_live` public symbol exists today; only private `_is_match_live`).
- `request_hero_ranged_attack` is intentionally NOT gated on `is_heroes_enabled()`: the service
  returns `invalid_hero` for non-hero units and `match_inactive` before start / after match end.

## 4. Integration contract for HERO-CAM agent

Files owned by HERO-CAM: `scripts/presentation/skirmish/hero_third_person_controller.gd`,
`scripts/presentation/skirmish/hero_mode_overlay.gd`, `tests/integration/test_hero_mode.gd`
(plus optional `skirmish_match.gd` FX node add if lead has not added it). Input actions already
exist in `project.godot`: `hero_ranged_aim` = RMB (mouse button 2), `hero_attack` = LMB (fire).

### 4.1 Controller (`hero_third_person_controller.gd`)

1. **Aim state**: aiming while RMB is held in hero mode:
   `var _ranged_aiming: bool = false`; in `_physics_process` (or `_process`) when active/controls
   enabled: `_set_ranged_aiming(Input.is_action_pressed("hero_ranged_aim"))`. Only react to the
   press while `_active and _controls_enabled`; consume the RMB press event in `_unhandled_input`
   (`if event.is_action_pressed("hero_ranged_aim"): _set_ranged_aiming(true); get_viewport().set_input_as_handled(); return`)
   so RTS-style RMB orders never leak through while in hero mode. Reset `_ranged_aiming = false`
   in `exit_hero_mode()` and emit signal `ranged_aim_changed(active: bool)` on change.
2. **Aim direction**: `aim = _get_camera_forward()` (the world/service flattens Y and rejects a
   fully vertical look with `reason = &"invalid_aim"`). Do not compute target picks client-side.
3. **LMB routing**: in `_unhandled_input`, on `event.is_action_pressed("hero_attack")`:
   if `_ranged_aiming` (or `Input.is_action_pressed("hero_ranged_aim")`) call
   `perform_ranged_attack()`; else call `perform_attack()` (existing melee) unchanged.
4. **`perform_ranged_attack() -> Dictionary`** (new public method):
   - guard `_active`, `_controls_enabled`, `_world != null`, hero valid (same as `perform_attack`);
   - call `var result: Dictionary = _world.call("request_hero_ranged_attack", _local_player_id, hero.entity_id, aim) as Dictionary` (omit `aim_distance` -> full range / auto target);
   - on `ok == false`: emit `feedback` toast by reason: `cooldown` -> `"Ranged attack recharging (%.1fs)." % cooldown_remaining`; `ranged_disabled` -> `"This hero has no ranged attack."`; `invalid_aim` -> `"Aim horizontally to shoot."`; `invalid_hero` -> fall through to `_handle_hero_lost()`. Do not emit `attack_performed`.
   - on `ok == true`: emit new signal `ranged_shot_fired(result: Dictionary)` and `attack_performed.emit(int(result.target_entity_id))`; optional `feedback` is not required on success (FX plays the shot).
5. **Resolution feedback**: connect in `enter_hero_mode` (or lazily) to
   `_world.get_hero_ranged_service().shot_resolved` -> re-emit `ranged_shot_resolved(shot: Dictionary)`
   (or call overlay directly). Disconnect on exit. `shot.hit`, `shot.damage`, `shot.kind`,
   `shot.target_entity_id`, `shot.to` are available. Ignore shots whose `owner_player_id != _local_player_id` for toast feedback.
6. **Aim scan**: while `_ranged_aiming`, skip the melee `_scan_aim_target(hero)` (or keep it for
   non-aiming); melee crosshair lock comes from `aim_target_changed` as today, ranged reticle
   comes from `ranged_aim_changed`.

### 4.2 Overlay (`hero_mode_overlay.gd`)

- Add `set_ranged_aim(active: bool)` / connect `controller.ranged_aim_changed`: crosshair changes
  look while aiming (e.g. gold/amber tint, tighter ring or 4 corner ticks) and reverts on release.
- Cooldown + range HUD (poll in existing `_refresh` every `POLL_INTERVAL`): resolve hero via
  `world.get_hero_unit(local_player_id)` and `service = world.get_hero_ranged_service()`; show
  `"Range %d m · %s" % [def.ranged_range, kind]` and cooldown `"Ready"` /
  `"Reloading %.1fs"` from `service.get_cooldown_remaining(hero.entity_id)` and
  `service.get_cooldown_total(hero.entity_id)` (hide when service/hero null or `not def.has_ranged_attack()`).
- Controls hint (must contain both): append `"RMB Aim  ·  LMB Shoot"` to `CONTROLS_TEXT`
  (e.g. `"WASD Move  ·  Mouse Look  ·  RMB Aim  ·  LMB Strike / Shoot  ·  Shift Sprint  ·  T Back to RTS"`),
  and/or a dedicated aim chip `"Aim: RMB / Shoot: LMB"` while aiming. Keep
  `get_controls_text()` returning the updated string (HERO-CAM updates `test_hero_mode.gd` assertions).
- Hit/miss feedback on `ranged_shot_resolved`: hit -> crosshair flash in gold + short toast
  `"Hit for %d" % roundi(shot.applied_damage)` (reuse `_apply_crosshair_flash`/toast path);
  miss (`hit == false`) -> muted flash + `"Missed."` with a ~0.6 s throttle so misses do not spam.
- Overlay getters to add for tests: `is_ranged_aim_active() -> bool`,
  `get_ranged_status_text() -> String` (range + ready/reloading).

### 4.3 Match FX wiring (`skirmish_match.gd`, HERO-CAM or lead)

```gdscript
var ranged_fx := HeroRangedProjectileFx.new()
ranged_fx.name = "HeroRangedProjectileFx"
add_child(ranged_fx)
ranged_fx.configure(_world)
```

`HeroRangedProjectileFx` polls `_refresh_service()` every `advance`/`_process`: it binds to
`world.get_hero_ranged_service()` when the world exposes it, disconnects and clears when the
world is freed or returns null, and never creates physics bodies or collision shapes. Free it with
the match (child of match). For deterministic tests call `fx.set_auto_process(false)` and
`fx.advance(delta)` manually.

## 5. Presentation FX (`HeroRangedProjectileFx` + `HeroRangedFxFactory`)

- Factory builds low-poly primitives pointing toward -Z: `arrow` (wood shaft, steel head,
  red/white fletching), `bolt` (thicker dark shaft, 4-sided steel head, leather vanes), `dagger`
  (steel blade + gold guard + grip), `javelin` (long shaft, steel head, red wrap, gold butt cap),
  plus per-instance additive trail mesh and impact-flash sphere. Opaque materials are cached
  statically; no external assets, no collision/physics nodes.
- `HeroRangedProjectileFx extends Node3D`: `configure(world: Node)` binds
  `world.get_hero_ranged_service()` (direct service signals, resilient to service being null or
  replaced), `set_auto_process(bool)`, `advance(delta)`, `reset_fx()`, `is_bound_to_service()`,
  `get_active_projectile_count()`, `get_pool_size(kind)`.
- Pools: 4 slots per kind (`POOL_PER_KIND`), 8 impact flashes (`IMPACT_POOL_SIZE`); exhausted pool
  steals the oldest active slot (no runtime allocation), hidden slots are reused. Flight is
  `compute_flight_position(from, to, elapsed, travel_time, arc_height)` — deterministic, no random
  calls, no per-frame allocations (slots are pre-built dictionaries; trail alpha fades on the
  pooled material). Hit flash gold, miss flash muted (from `shot_resolved.hit`); if resolution
  arrives before the visual lands the hit flag is held in `_resolved_hits` and applied on landing.
  World/node freed or service null → FX disconnects and clears on the next advance.

## 6. Tests and validation actually run (2026-12-27 ~21:52)

| Check | Command / artifact | Result |
|---|---|---|
| Import | `timeout 90 godot --headless --path /home/a/test/game --import` (`/tmp/opencode/hero_ranged_import_final.log`) | exit 0, no script errors |
| Unit + related live | `SUITES=test_hero_ranged_rules,test_hero_domain,test_combat_rules,test_nation_heroes,test_hero_progression` | **36 tests, 0 failed** (incl. 11/11 `test_hero_ranged_rules`) |
| Hygiene + content validator live | `SUITES=test_code_hygiene,test_content_validator` | **16 tests, 0 failed** |
| InputMap probe | `/tmp/opencode/hero_ranged_input_probe.gd` | `hero_ranged_aim` exists, `button_index=2` (RMB); `hero_attack` exists |
| Integration live (NO hook yet) | `SUITES=test_hero_ranged_attack` (`/tmp/opencode/hero_ranged_live_integration_final.log`) | **NOT VALID YET**: `Nonexistent function 'get_hero_ranged_service'/'request_hero_ranged_attack'`; the runner prints PASS because aborted tests record no failed assertions — do not count it |
| Integration in isolated copy WITH §3 patch | repo copied to `/tmp/opencode/hero_ranged_verify`, §3 applied verbatim in the copy only, `SUITES=test_hero_ranged_attack,test_hero_ranged_rules` (`/tmp/opencode/hero_ranged_verify_integration3.log`) | **19 tests, 0 failed** (8/8 integration: 7 on real `SkirmishWorld` + FX pool test; no runtime script errors from ranged code) |
| FX rendered preview | `DISPLAY=:2 godot --path /home/a/test/game --script /tmp/opencode/hero_ranged_preview.gd` | 3 PNGs 1600x900; log `PREVIEW_FINAL active=2 bound=true`, after `configure(null)`: `UNBOUND bound=false active=0` |
| Existing `test_nation_hero_world` | live | 7/8 — unrelated failure: `test_hero_attack_targeting_respects_aim_reach_and_damage_pipeline` gets entity 41 = sheep 2.79 m from the Ironvale hero spawn (`/tmp/opencode/hero_ranged_probe41.gd`), caused by concurrent livestock spawns, not hero data |

Note: the sandbox copy still contained another agent's transient map-builder parse errors in its
log, but world creation and all 7 integration tests executed normally; the live repo imported
clean afterwards. The sandbox copy `/tmp/opencode/hero_ranged_verify` was deleted after verification.

Integration tests covered: travel-time damage on real target (mid-flight no damage, arrival
applies `damage * nation multiplier`, `shot_fired`/`shot_resolved` payloads), cooldown blocks
rapid re-fire then allows after interval, skill-shot miss flies requested distance with no
friendly damage and full-range default, friendly unit in front is skipped and enemy behind is hit,
enemy building targeted at wall height and damaged, ownership/non-hero/unknown/dead hero →
`invalid_hero`, zero/vertical aim → `invalid_aim` without cooldown, pre-start and post-end →
`match_inactive`, fog-hidden enemy in range not targeted while visible enemy is. The standalone
FX test drives `HeroRangedProjectileFx` with a stub world: pool sizes per kind, pool cap + oldest
slot reuse, mid-flight persistence, resolution/zero-travel landing, invalid delta guard and
`configure(null)` unbinding. It passes live (no world hook needed) and in the patched copy.

## 7. Screenshots

`/tmp/opencode/hero_ranged/` (1600×900, DISPLAY=:2, inspected):
- `01_projectiles_midflight.png` — arrow, bolt, dagger and javelin at 60% flight, each with its
  additive trail, labeled lanes and target dummies.
- `02_projectiles_impact.png` — the same volley landed: pooled gold hit flashes at impact points.
- `03_pooled_reuse_impact.png` — second volley reusing pooled slots on angled paths.

## 8. Remaining work / limitations

1. Lead/BOUNDS: apply §3 world hook patch to `scripts/application/services/skirmish_world.gd`,
   then run `SUITES=res://tests/integration/test_hero_ranged_attack.gd,res://tests/unit/test_hero_ranged_rules.gd`
   on the live repo (expected 19/19) — check the log has **no** `Nonexistent function` lines.
2. HERO-CAM: wire §4 (RMB aim hold, LMB shoot when aiming, reticle/cooldown/range/hit-miss UI,
   `HeroRangedProjectileFx` added to the match and configured with `_world`; update
   `tests/integration/test_hero_mode.gd`).
3. No dedicated hero ranged hotkey (aim + fire only, as requested); no online/dedicated-server
   input path for hero mode (hero mode itself is local offline UI); no ammo/projectile-count limit;
   ranged shots do not trigger hero auto-attack or movement (hero can move while aiming/firing
   unless HERO-CAM decides otherwise); projectiles are not physically blocked by walls (target pick
   is aim-cone + range + fog visibility).
4. Damage type is carried in `shot.damage_type` but `_apply_damage_to_entity` is type-agnostic
   today (same as melee); if typed armour mitigation lands later, the hook already centralises it.

## 9. HERO-CAM follow-up status (2026-12-27 23:30)

§4 is implemented on the live repo; full file/behaviour details and rendered
evidence are in `docs/integration/hero_ranged_ui.md`.

- §4.1 controller: RMB hold (`hero_ranged_aim`) enters/leaves ranged aim and
  suppresses the melee scan; LMB (`hero_attack`) calls `perform_ranged_attack()`
  while aiming else melee. The controller sends only `_get_camera_forward()` to
  `world.request_hero_ranged_attack(player_id, hero.entity_id, aim)`, emits
  `ranged_shot_fired(result)` / `ranged_shot_resolved(shot)` (service
  `shot_resolved` re-emitted for the local owner while in hero mode) and maps
  failure reasons to toasts (`cooldown`, `ranged_disabled`, `invalid_aim`,
  `invalid_hero`, `match_inactive`).
- §4.2 overlay: amber ranged reticle (`CrosshairControl`) + aim chip panel
  `"Aim: RMB · Shoot: LMB"`, ranged status line `"Range %d m · <kind> ·
  Ready|Reloading %.1fs"`, hit (`Hit for N`, gold flash) / miss (`Missed.`,
  muted flash, throttled 0.6 s) on `shot_resolved`; launch `attack_performed`
  no longer pre-flashes. `CONTROLS_TEXT` updated with `RMB Aim · LMB Shoot /
  Strike`.
- §4.3 match wiring: `HeroRangedProjectileFx` child (`HeroRangedProjectileFx`)
  created after the tree-felling FX, bound via `_configure_hero_ranged_fx()`
  from `_ready` and `refresh_hud()` (idempotent via a `bound_world` meta so HUD
  refreshes keep in-flight shots; `configure(null)` when the world is gone),
  paused/resumed in `_set_menu_paused`, exposed as `get_hero_ranged_fx()`.
- Tests: `tests/integration/test_hero_mode.gd` 8/8 PASS (2 new ranged tests:
  aim/reticle/chip/LMB routing/cooldown toast, and real-target hit/miss with
  pooled FX). `test_hero_ranged_rules.gd` 11/11 PASS.
  `test_hero_ranged_attack.gd` 7/8: `test_enemy_building_in_aim_cone_is_targeted_and_damaged`
  now fails read-only with `Expected 432.0, got 441.0` because
  `_apply_damage_to_entity` runs the combat resolver's damage-type/armour
  matrix (18 raw -> 9 vs fortified barracks) while the test still expects raw
  damage — item 4 above is now partly superseded; the test expectation needs
  an owner update.
- Screenshots: `/tmp/opencode/hero_ranged_ui/01_idle_status.png` ..
  `07_reloaded_ready.png` (`/tmp/opencode/hero_ranged_ui_shots.gd`, DISPLAY=:2).

## 10. Ballistics follow-up (2026-12-28)

The flat linear shot described in sections 1–9 is superseded by the
gravity-driven exact-crosshair ballistic shot. Full details are in
`docs/integration/hero_ballistics.md`. Summary of contract changes:

- `request_fire(player, hero, aim_direction, aim_distance)` accepts either
  legacy flat intent or exact-intent (`aim_direction` = hero→aim-point
  displacement in metres, `aim_distance` = its horizontal length). Exact intent
  selects only a hostile whose hit volume contains the reconstructed point and
  lands at that exact point; legacy flat intent uses strict aim-line body-disc
  intersection instead of the old aim cone.
- Shots carry `from`, `to`, `aim_point`, `launch_velocity`, `gravity`,
  `launch_angle_degrees`, `arc_height`, `apex_height`, `travel_time`,
  `clamped_range`, `exact_aim`, `hit_kind`, `target_name`; tests and FX read
  these fields (FX falls back to the old formula for old shot dicts).
- `solve_ballistic_launch(from, to, speed, gravity, prefer_high_arc)` and
  `ARROW_GRAVITY = 14.0` live in `SkirmishHeroRangedRules`; launch speed comes
  from `HeroDefinition.ranged_projectile_speed`.
- World's 4-arg `_select_target` call remains compatible for the siege
  pre-check; the optional 6th `aim_distance` argument and suggested world
  one-liner are documented in `hero_ballistics.md` ("World hook note").
- `tests/integration/test_hero_ranged_attack.gd` updated: target/building tests
  use exact crosshair intent, damage expectation no longer hard-codes the old
  raw amount against the damage matrix, and the dead-hero match-over check no
  longer relies on automatic respawn. 8/8 PASS.
