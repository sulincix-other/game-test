# Integration guide — vision, fog of war & auto-attack (phase 2)

Status:
- **Phase 1 (done):** data ranges, `FogGrid`, `VisibilityService`,
  `AutoAttackRules`, `FogOfWarController` + overlay shader, culling filters,
  selection/input guards, minimap fog, unit + presentation tests.
- **Phase 2 world (done in `scripts/application/services/skirmish_world.gd`):**
  options, visibility setup/tick, auto-attack tick + state, `request_attack`
  fog guard, read-only APIs, integration tests
  (`tests/integration/test_fog_of_war_world.gd`,
  `tests/integration/test_auto_attack_world.gd`).
- **Phase 2 match wiring (PENDING — HUD 3e owns `skirmish_match.gd`):** paste
  the snippet in section 2 after HUD 3e lands; then screenshot the overlay.

Contract: `docs/VISION_FOG_AUTO_ATTACK_CONTRACT.md`. Behaviour summary:
`docs/VISION_FOG_AUTO_ATTACK.md`.

## 1. `skirmish_world.gd` — implemented reference

- Options: `configure(map, nations = {}, match_options = {})`,
  `set_match_options(options)` (sanitized bools only, unknown keys and
  non-bools ignored, merges), `get_match_options()` (copy). Legacy defaults
  when omitted: `auto_attack_enabled=false`, `fog_of_war_enabled=false`,
  `fog_start_explored=false`. `FOG_CELL_SIZE = 2.0`.
- `start_match()` calls `_setup_visibility()`: clears `_auto_attack_state`,
  configures `_visibility_service` with `_map.get_playable_bounds()`,
  `fog_of_war_enabled`, `fog_start_explored`, cell 2.0, then `_update_visibility()`.
  Campfire + starting workers/militia light the camp immediately; with
  `fog_start_explored` every cell starts EXPLORED and only current vision is
  VISIBLE.
- Visibility tick: end of `advance(delta)` while fog enabled and match live.
  `start_match()`/`_setup_visibility()` refreshes immediately and arms the
  countdown; afterwards `advance()` refreshes when `_visibility_dirty` is set
  (unit/building spawn/remove and other source-change hooks) or every
  `FOG_UPDATE_INTERVAL_TICKS = 6` simulation ticks (deterministic 5 Hz at
  30 Hz). `_update_visibility()` → `VisibilityService.update_from_world(self)`
  (alive units + alive constructed buildings, sorted by `entity_id`; unchanged
  source lists skip grid rebuild), emits `visibility_updated(player_id)` only
  for viewers whose grid revision changed. Bounded fog staleness while fog is
  enabled: moving sources can lag up to one 6-tick refresh interval (~0.2 s at
  30 Hz), and dirty spawn/remove changes are flushed on the next visibility
  check (at most 1 tick ≈ 0.033 s). No public forced-refresh API
  currently; `FogOfWarController.update_now()` only re-renders the current
  committed grid revision, while tools/tests can drive
  `VisibilityService.begin_update()/add_vision_source()/commit_update()`
  manually. Fog disabled → no grid work, no signals.
- Auto-attack: `_tick_units` calls `_tick_auto_attack(units)` after task ticks
  only when `auto_attack_enabled`. Validates running auto-attacks first (drop
  state + `request_move(anchor)` when displaced > 1.5 m else `order_stop()`
  when target died / is no longer hostile / hidden by fog / outside 1.5×vision
  leash / task changed), then idle units (`TASK_IDLE`,
  `AutoAttackRules.can_auto_attack(unit, is_worker, is_priest_channeling)`)
  acquire the nearest visible hostile **unit** in own vision (planar,
  tie-break smaller `entity_id`) via `unit.order_attack`. State:
  `unit_id -> {target_id, anchor, vision_range}`. Workers, channeling priests
  and 0-damage units (e.g. fishing boat) never auto-attack; warships do;
  buildings/towers unchanged.
- Auto state cleared on: explicit `request_attack`, `request_move`,
  `request_stop`, `request_gather`, `request_assign_build`,
  `request_work_field`, `request_build`, `request_convert_unit` (priest +
  target), `stop_unit_orders_for_conversion` (also cancels channel), unit
  death (`_on_unit_died`), drill consumption (`_consume_worker_for_drill`),
  ownership change (`_transfer_converted_owner`). `_clear_attackers_of` leaves
  auto state intact so `_tick_auto_attack` walks the attacker back to its
  anchor when its target dies/is converted.
- `request_attack` rejects fog-hidden targets before collecting units:
  feedback `"Target is hidden by fog of war."` (error), returns false.
- Read-only APIs: `get_visibility_service()`, `is_fog_enabled()`,
  `is_auto_attack_enabled()`, `get_auto_attack_target_id(unit_id)`,
  `is_unit_auto_attacking(unit_id)`, `get_entity_vision_range(entity)`,
  `is_position_visible_to(player_id, pos)`, `is_position_explored_to(player_id, pos)`,
  `get_fog_state_at(player_id, pos)`, `is_entity_visible_to(player_id, entity_or_id)`
  (own always true; neutral/enemy needs VISIBLE cell; fog off → true; null or
  unknown id → false when fog on), `get_visible_enemy_unit_ids(player_id)`
  (sorted). Signal: `visibility_updated(player_id: int)`.

## 2. `skirmish_match.gd` wiring — copy-paste-ready (apply after HUD 3e)

### 2.1 Member + getter

Next to `var _visibility_culler: VisibilityCullingController = null` (line ~35):

```gdscript
var _fog_controller: FogOfWarController = null
```

Next to `func get_visibility_culler() -> VisibilityCullingController:` (~267):

```gdscript
func get_fog_controller() -> FogOfWarController:
	if _fog_controller != null and is_instance_valid(_fog_controller):
		return _fog_controller
	return null
```

### 2.2 Child creation

Right after `add_child(_visibility_culler)` in `_ready()` (~line 97):

```gdscript
	_fog_controller = FogOfWarController.new()
	_fog_controller.name = "FogOfWar"
	_fog_controller.set_auto_process(false)
	add_child(_fog_controller)
```

### 2.3 Options from GameSettings + configure call

Replace the configure/start lines in `_ready()` (~132-135) with:

```gdscript
	if _backend_ready:
		_connect_world_signals()
		var match_options: Dictionary = _read_match_options()
		_world.call("configure", _map, {1: _player_nation_id, 2: _enemy_nation_id}, match_options)
		_world.call("start_match")
```

Add helper near `_configure_minimap()`:

```gdscript
## Match-start options from GameSettings; falls back to fog ON, unexplored map,
## auto-attack ON when the accessor is unavailable.
func _read_match_options() -> Dictionary:
	var defaults: Dictionary = {
		"auto_attack_enabled": true,
		"fog_of_war_enabled": true,
		"fog_start_explored": false,
	}
	if not GameSettings.has_method(&"get_match_options"):
		return defaults
	var raw: Variant = GameSettings.call(&"get_match_options")
	if raw is Dictionary:
		return raw as Dictionary
	return defaults
```

### 2.4 Fog controller configure + refresh hook

In `_ready()` after `_configure_visibility_culling()` / `_configure_minimap()`
(~143-144), add `_configure_fog_of_war()`. Also call it in `refresh_hud()` right
after its `_configure_visibility_culling()` line (~333) and in
`_configure_visibility_culling()`-equivalent restart paths, so a restart or
forced refresh re-binds options.

```gdscript
func _configure_fog_of_war() -> void:
	if _fog_controller == null or not is_instance_valid(_fog_controller):
		return
	_fog_controller.configure(_world, _map, LOCAL_PLAYER_ID)
	_fog_controller.set_auto_process(not _menu_paused)
	_fog_controller.update_now()
	if _world != null and _world.has_signal(&"visibility_updated"):
		var sig: Signal = Signal(_world, &"visibility_updated")
		if not sig.is_connected(_on_world_visibility_updated):
			sig.connect(_on_world_visibility_updated)


func _on_world_visibility_updated(_player_id: int) -> void:
	if _menu_paused:
		return
	if _fog_controller != null and is_instance_valid(_fog_controller):
		_fog_controller.update_now()
	if _visibility_culler != null and is_instance_valid(_visibility_culler):
		_visibility_culler.update_now()
	_refresh_minimap()
	if _selection != null:
		_selection.flush_hidden()
```

`_fog_controller.configure` is idempotent and safe when fog is off
(`is_active()` false → overlay hidden).

### 2.5 Culling filters

Inside `_configure_visibility_culling()` (~587), right after
`_visibility_culler.configure(camera, world, _map)`:

```gdscript
	if world != null and world.has_method("is_entity_visible_to") and world.has_method("is_position_visible_to"):
		_visibility_culler.set_visibility_filter(
			func(entity: Node3D) -> bool:
				return bool(world.call("is_entity_visible_to", LOCAL_PLAYER_ID, entity)),
			func(position: Vector3) -> bool:
				return bool(world.call("is_position_visible_to", LOCAL_PLAYER_ID, position))
		)
	else:
		_visibility_culler.set_visibility_filter()
```

The existing `set_visibility_provider(_visibility_culler.is_position_visible)`
calls for animations/VFX/tree FX pick up the position filter automatically.

### 2.6 Pause wiring

In `_set_menu_paused(paused)` (~472), after
`_visibility_culler.set_auto_process(not paused)`:

```gdscript
	if _fog_controller != null and is_instance_valid(_fog_controller):
		_fog_controller.set_auto_process(not paused)
		if not paused and _backend_ready:
			_fog_controller.update_now()
```

### 2.7 Minimap + selection/input — zero code changes

- `_configure_minimap()` stays as is: the minimap reads the local player via
  `_input_controller.get_local_owner_id()` and auto-detects fog through
  `world.is_fog_enabled()` / `world.get_visibility_service().get_grid(local)`
  → cached fog texture over terrain, enemy/neutral/threat blip filters. The
  existing `minimap.set_auto_process(not paused)` in `_set_menu_paused` is
  enough.
- `SkirmishInputController.configure` already wires
  `_selection.set_visibility_context(_world, LOCAL_PLAYER_ID)`; hidden targets
  are skipped by pick/box-select/double-click and `request_attack` rejects
  them with `"Target is hidden by fog of war."`. `_on_world_visibility_updated`
  calls `_selection.flush_hidden()`.

### 2.8 Restart note

Scene reload re-runs `_ready()` (new world + new fog controller). If a future
restart path calls `_configure_visibility_culling()` without reloading the
scene, call `_configure_fog_of_war()` next to it too.

## 3. Verification checklist after wiring

1. Re-run `tests/unit/test_fog_of_war_presentation.gd`,
   `test_visibility_culling.gd`, `test_skirmish_minimap.gd`,
   `test_minimap_threat_provider.gd`, `test_pause_menu.gd`.
2. Re-run `tests/integration/test_fog_of_war_world.gd` and
   `test_auto_attack_world.gd` (both green in phase 2: 16 tests total).
3. **`test_skirmish_match.gd` caveat:** `SkirmishMatch` now starts with fog ON,
   unexplored map and auto-attack ON. Existing tests that pick/select the
   *enemy* campfire or distant enemy units for inspection (e.g.
   `_campfire(world, ENEMY)` in `test_geometric_picking_...`) will be
   hidden by fog; either move a unit to reveal first or set
   `GameSettings.set_value(&"fog_of_war_enabled", false)` (and
   `&"auto_attack_enabled"`) in those tests before spawning the match. Own
   camp / camp-adjacent entities stay pickable.
4. Screenshots (deferred to the wiring pass): `/tmp/opencode/fog/`
   1600×900 + 1280×720: match start (camp lit, rest unexplored), explored dim
   after moving militia, `fog_start_explored` full-map variant, fog-off legacy,
   Settings overlay Match Rules + NationSelect start-settings chips.
5. Manual checks: minimap fog tracks movement; pause freezes overlay refresh;
   fog-hidden enemies cannot be box-selected or right-click attacked; idle
   soldiers engage visible enemies inside their vision and return to post.
