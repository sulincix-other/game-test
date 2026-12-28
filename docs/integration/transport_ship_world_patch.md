# Troop Transport — World & UI Patch Snippets (pending HERO-RPG completion)

Status: **SECTIONS 1–3 APPLIED** in the follow-up pass (world + local UI):
- `skirmish_world.gd` applied as specified (dynamic per-ship capacity, siege rejection, public APIs,
  configure/start-match reset; `request_ship_landing` unchanged).
- Local UI applied: `skirmish_input_controller.gd` delegates to the new
  `scripts/presentation/skirmish/skirmish_transport_input.gd` (`SkirmishTransportInput.try_command`)
  to keep the input controller within the 999-line budget; `skirmish_match.gd` + `skirmish_hud_format.gd`
  show `Cargo X / Y` / `Troop transport · Cargo X / Y`.
- Verified by `tests/integration/test_transport_ship_world.gd` (6/6 PASS) and
  `tests/integration/test_transport_ship_ui.gd` (1/1 PASS).
- **Section 4 (Inspect overlay) still pending** — `inspect_content_builder.gd` / `inspect_overlay.gd`
  are owned by INSPECT-GUIDE in this pass; snippet below is ready to apply.
- **Network HUD cargo line** intentionally not wired (no cargo/capacity fields in network
  snapshot/mirror; avoids snapshot wire change).
The data/rules/model side (`UnitDefinition.transport_capacity`, `TechnologyDefinition.transport_capacity_bonus`,
`TransportRules`, `unit.transport_ship`, `tech.reinforced_transports` +3 / `tech.armored_transports` +4,
Dock/Shipyard trains, ages, registry, model, HUD icon, gallery) is already applied and validated.

## 1. `scripts/application/services/skirmish_world.gd`

### 1.1 Legacy constant (anchor near line 172)

```gdscript
# OLD
const SHIP_TRANSPORT_CAPACITY: int = 4

# NEW (kept as legacy alias; per-ship capacity now comes from TransportRules)
const SHIP_TRANSPORT_CAPACITY: int = TransportRules.LEGACY_SHIP_TRANSPORT_CAPACITY
```

### 1.2 New public APIs (insert after `get_ship_passenger_count`, before `request_embark_unit`)

```gdscript
## Additive transport-capacity bonus from [param player_id]'s researched techs
## (Reinforced Transports +3, Armored Transports +4; hard cap 20).
func get_transport_capacity_bonus(player_id: int) -> int:
	if _technology_service == null:
		return 0
	var researched: Array[StringName] = _technology_service.get_researched(player_id)
	var definitions: Dictionary = {}
	for tech_id: StringName in researched:
		var definition: TechnologyDefinition = _technology_definitions.get(tech_id) as TechnologyDefinition
		if definition != null:
			definitions[tech_id] = definition
	return TransportRules.capacity_bonus_from_technologies(researched, definitions)


## Dynamic capacity for [param ship_entity_id]: authored benefit (Troop Transport 5)
## or legacy 4 for old ships, plus owner's researched tech bonus, clamped to 20.
## Researched upgrades apply immediately to ships already on the water.
func get_ship_transport_capacity(ship_entity_id: int) -> int:
	var ship: SkirmishUnitEntity = get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.definition == null or not ship.definition.is_naval():
		return 0
	return TransportRules.get_ship_capacity(
		ship.definition, get_transport_capacity_bonus(ship.owner_player_id)
	)


## Alias for HUD/inspect callers; same value as [method get_ship_transport_capacity].
func get_ship_max_capacity(ship_entity_id: int) -> int:
	return get_ship_transport_capacity(ship_entity_id)


## Free slots remaining on [param ship_entity_id] (0 for unknown/non-ship ids).
func get_ship_free_transport_slots(ship_entity_id: int) -> int:
	return TransportRules.get_free_slots(
		get_ship_transport_capacity(ship_entity_id), get_ship_passenger_count(ship_entity_id)
	)


## Side-effect-free embark gate used by the local right-click UI and tests:
## own living ship, own living non-hero land unit, not a siege weapon, free slot.
func can_embark_unit_on_ship(player_id: int, ship_entity_id: int, unit_entity_id: int) -> bool:
	var ship: SkirmishUnitEntity = get_unit_by_id(ship_entity_id)
	if ship == null or not ship.is_alive() or ship.owner_player_id != player_id:
		return false
	if ship.definition == null or not ship.definition.is_naval():
		return false
	var unit: SkirmishUnitEntity = get_unit_by_id(unit_entity_id)
	if unit == null or not unit.is_alive() or unit.owner_player_id != player_id:
		return false
	if unit.definition == null or unit.has_meta(&"is_hero"):
		return false
	if not TransportRules.can_embark_unit(unit.definition):
		return false
	var capacity: int = get_ship_transport_capacity(ship_entity_id)
	return capacity > 0 and TransportRules.can_board(get_ship_passenger_count(ship_entity_id), capacity)
```

State reset: `_ship_passengers.clear()` already runs in `start_match()` (line ~753) and
`configure()` (line ~434); no new per-match dictionary is introduced (`get_transport_capacity_bonus`
reads `_technology_service` per call, which resets with the match). No extra reset needed.

### 1.3 `request_embark_unit` — reject siege weapons, dynamic capacity

```gdscript
# OLD (inside request_embark_unit, lines ~5767-5779)
	if unit.definition == null or unit.definition.is_naval() or unit.has_meta(&"is_hero"):
		_emit_feedback(player_id, "That unit cannot embark on a ship.", true)
		return false
	if get_ship_passenger_count(ship_entity_id) >= SHIP_TRANSPORT_CAPACITY:
		_emit_feedback(player_id, "That ship is already full.", true)
		return false

# NEW
	if unit.definition == null or unit.has_meta(&"is_hero"):
		_emit_feedback(player_id, "That unit cannot embark on a ship.", true)
		return false
	if unit.definition.is_naval():
		_emit_feedback(player_id, "Only land units can embark on a ship.", true)
		return false
	if TransportRules.is_siege_weapon(unit.definition):
		_emit_feedback(player_id, "Siege weapons cannot board transports.", true)
		return false
	if not TransportRules.can_embark_unit(unit.definition):
		_emit_feedback(player_id, "That unit cannot embark on a ship.", true)
		return false
	var capacity: int = get_ship_transport_capacity(ship_entity_id)
	var passenger_count: int = get_ship_passenger_count(ship_entity_id)
	if capacity <= 0 or not TransportRules.can_board(passenger_count, capacity):
		_emit_feedback(
			player_id, "That ship is already full (%d / %d)." % [passenger_count, capacity], true
		)
		return false
```

And the success feedback (end of `request_embark_unit`, line ~5803):

```gdscript
# OLD
	_emit_feedback(player_id, "%s embarked." % ship.get_display_name(), false)
	return true

# NEW
	_emit_feedback(
		player_id, "%s embarked (%d / %d)." % [ship.get_display_name(), passenger_count + 1, capacity], false
	)
	return true
```

`request_ship_landing` needs **no change**: it already pops the next passenger and preserves saved
health on landing. It now benefits from any ship that boarded passengers under the new capacity.
Optional (recommended) guard: in `request_ship_landing` after validation, capacity remains valid even
if a tech state were rolled back; nothing else to update.

### 1.4 World test matrix to add after applying (new `tests/integration/test_transport_ship_world.gd`)

1. `unit.transport_ship` base capacity `get_ship_transport_capacity == 5`; legacy `unit.war_galley == 4`.
2. Siege rejected: `request_embark_unit` returns false for `unit.catapult`, `unit.trebuchet`,
   `unit.battering_ram`, `unit.ballista`, `unit.scorpion`, `unit.bombard`, `unit.fire_thrower`;
   feedback text `"Siege weapons cannot board transports."`; unit remains on field.
3. Non-siege accepted: worker/militia/archer/cavalry/healer board up to 5; 6th rejected with
   `"already full (5 / 5)"` feedback; cargo entries preserve `unit_id`/`health`.
4. Upgrades: research `tech.reinforced_transports` (Dock + Feudal) -> existing ship capacity 8;
   then `tech.armored_transports` (requires reinforced, Castle) -> capacity 12; board 8 then 12.
5. Per-owner separation: player 2 ship unaffected by player 1's researched techs.
6. Legacy ship (`unit.war_galley`) capacity 4; 5th passenger rejected.
7. Hero unit (`is_hero` meta) rejected; naval unit rejected as cargo.
8. Landing via `request_ship_landing` preserves damaged health (e.g. 60/100 militia lands at 60 HP)
   and frees a cargo slot; capacity upgrades remain after landing.
9. New match via `start_match()` resets researched techs (capacity back to 5) and `_ship_passengers`.

## 2. `scripts/presentation/skirmish/skirmish_input_controller.gd` (local right-click UI)

Insert a call in `handle_command` right after `target_kind`/`target_owner` are resolved (after the
block computing `target_kind` and `target_owner`, before the `resource_node` branch):

```gdscript
	# Troop transport: right-click own ship with selected land units to board;
	# selected own ships right-click shore/ground to land a passenger.
	if _try_command_transport(screen_position, own_units, target, target_kind, target_owner):
		return
```

Add helpers near `_request_move`:

```gdscript
func _selected_transport_ships(own_units: Array) -> Array:
	var ships: Array = []
	for unit: Variant in own_units:
		if unit == null or not is_instance_valid(unit):
			continue
		var definition: Variant = unit.get("definition")
		if definition != null and StringName(str(definition.get("movement_domain"))) == &"naval":
			ships.append(unit)
	return ships


## True when the right-click was consumed by boarding or landing.
func _try_command_transport(
	screen_position: Vector2, own_units: Array, target: Variant,
	target_kind: StringName, target_owner: int
) -> bool:
	if not _world_has("request_embark_unit") or not _world_has("request_ship_landing"):
		return false
	var own_ships: Array = _selected_transport_ships(own_units)
	# Selected own ship(s) only + right-click ground/shore: request landing at ground point.
	if not own_ships.is_empty() and own_ships.size() == own_units.size() and target_kind != &"unit":
		var destination: Dictionary = _pick_ground(screen_position)
		if bool(destination.get("hit", false)):
			var ship_id: int = int((own_ships[0] as Object).get("entity_id"))
			var landing: Variant = _world.call(
				"request_ship_landing", _local_player_id, ship_id,
				destination.get("position", Vector3.ZERO) as Vector3
			)
			if landing is Dictionary and bool((landing as Dictionary).get("ok", false)):
				return true
		return false
	# Selected land units + right-click own ship: board each unit until full/rejected.
	if target != null and target_kind == &"unit" and target_owner == _local_player_id:
		if _world_has("can_embark_unit_on_ship"):
			var ship_id: int = int(target.get("entity_id"))
			var boarded: int = 0
			for unit: Variant in own_units:
				if unit == null or not is_instance_valid(unit) or unit == target:
					continue
				if _selected_transport_ships([unit]).size() == 1:
					continue
				var unit_id: int = int((unit as Object).get("entity_id"))
				if bool(_world.call("can_embark_unit_on_ship", _local_player_id, ship_id, unit_id)) \
						and bool(_world.call("request_embark_unit", _local_player_id, ship_id, unit_id)):
					boarded += 1
				else:
					# Ask the world once for the rejection feedback (full/siege/far).
					if boarded == 0:
						_world.call("request_embark_unit", _local_player_id, ship_id, unit_id)
					break
			if boarded > 0:
				var capacity: int = int(_world.call("get_ship_transport_capacity", ship_id))
				var count: int = int(_world.call("get_ship_passenger_count", ship_id))
				feedback.emit("Embarked %d unit(s) (%d / %d)." % [boarded, count, capacity], false)
			return true
	return false
```

Notes:
- Selecting a transport ship and right-clicking open water fails landing and falls through to the
  normal `_request_move`; right-clicking a valid shore/dock/ford lands one passenger and consumes the click.
- Right-clicking an own ship with selected siege/naval/hero units consumes the click and lets the
  world's `_emit_feedback` explain why boarding was rejected.
- Network path already supports `embark` and `land` through `SkirmishCommandCodec` /
  `SkirmishCommandExecutor` / `SkirmishRoomClient.request_embark`; add a `request_land` wrapper only
  if the network input layer needs it (not required for server validation itself).

## 3. Selection card — "Cargo X / Y"

### 3.1 `scripts/presentation/skirmish/skirmish_match.gd` `_unit_status_text`

```gdscript
# Insert before `return status` at the end of _unit_status_text
	if definition != null and StringName(str(definition.get("movement_domain"))) == &"naval" \
			and _world != null and is_instance_valid(_world) \
			and _world.has_method("get_ship_transport_capacity"):
		var ship_id: int = int(entity.get("entity_id"))
		var capacity: int = int(_world_call(&"get_ship_transport_capacity", [ship_id]))
		var passengers: int = int(_world_call(&"get_ship_passenger_count", [ship_id]))
		if capacity > 0:
			var transport_line: String = "Cargo %d / %d" % [passengers, capacity]
			if int(definition.get("transport_capacity")) > 0:
				transport_line = "Troop transport  ·  %s" % transport_line
			status = "%s\n%s" % [status, transport_line]
```

If HERO moves the selection card into `skirmish_hud_format.gd`, add a pure helper there instead:
`trade-cargo`: `static func format_transport_cargo_line(passengers: int, capacity: int) -> String`
returning `"Cargo %d / %d" % [maxi(passengers, 0), maxi(capacity, 0)]`.

### 3.2 `scripts/presentation/match/network_hud_presenter.gd` `_unit_status_text`

Mirror the same block using `_world.call("get_ship_transport_capacity", ship_id)` and
`_world.call("get_ship_passenger_count", ship_id)` (the snapshot world exposes both public methods
through `SkirmishWorld`; if the network entity wrapper lacks the definition, fall back to
`_world.get_unit_definition(unit_id)`).

## 4. Inspect overlay (`scripts/presentation/ui/inspect_content_builder.gd`, HERO-owned)

In `_unit_extra_sections` next to `carry_capacity`:

```gdscript
	if definition.transport_capacity > 0:
		stat_rows.append(_row(
			"Transport capacity",
			"%d land units (siege weapons excluded)" % definition.transport_capacity,
			"Upgrade at the Dock: Reinforced Transports +3, Armored Transports +4 (cap 20)."
		))
```

In `_build_technology` after `effect_lines = InspectContentFormat.effect_lines(...)`:

```gdscript
	if definition.transport_capacity_bonus > 0:
		effect_rows.append(_row("Effect", "Transport capacity +%d" % definition.transport_capacity_bonus))
```

## 5. After applying — targeted verification (HERO files finished)

```
SUITES=res://tests/integration/test_transport_ship_world.gd \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd
```

Re-run existing `test_skirmish_combat_tactics` amphibious test (legacy `war_galley` 4 slots still work)
and run `tools/run_content_validation.gd` once more. Do not edit HERO-owned files in this pass.
