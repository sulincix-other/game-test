extends "res://tests/framework/test_case.gd"
## Network HUD parity integration tests on the real shared SkirmishHud scene:
## transport cargo card/hints, garrison header/tab/status/dismiss tile, rally
## line, production queue text, live passive-income inspect/tooltip contract,
## hero progression class-unlock vs active-skill wording (local vs network),
## own-unit order queue strip, and owner-only under-attack alert toast/ping/audio.

class FakeBridge extends DedicatedServerBridge:
	var commands: Array[Dictionary] = []
	var acks: Array = []
	var resyncs: Array = []
	var server_side: bool = false

	func is_connected_client() -> bool:
		return true

	func is_server_side() -> bool:
		return server_side

	func request_skirmish_command(request: Dictionary) -> Error:
		commands.append(request.duplicate(true))
		return OK

	func request_skirmish_ack(room_id: String, seq: int) -> Error:
		acks.append([room_id, seq])
		return OK

	func request_skirmish_resync(room_id: String) -> Error:
		resyncs.append(room_id)
		return OK

	func request_set_ready(_ready: bool) -> Error:
		return OK

	func request_leave_room() -> Error:
		return OK

	func request_chat(_channel: StringName, _text: String) -> Error:
		return OK

	func request_chat_history() -> Error:
		return OK


const SEED: int = 4242
const ROOM_ID: String = "parity-hud-room"


func before_each() -> void:
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()
	NetworkMatchMapCache.dispose()
	if get_scene_tree() != null:
		get_scene_tree().paused = false


func after_each() -> void:
	get_scene_tree().paused = false
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()
	NetworkMatchMapCache.dispose()


func _room_state() -> Dictionary:
	var roster: MatchRoster = MatchRoster.create_lobby(1001, "Alpha", &"four")
	roster.set_seed(SEED)
	roster.set_player_kind(2, MatchRoster.KIND_HUMAN, 2002, "Beta")
	roster.set_player_kind(3, MatchRoster.KIND_AI)
	roster.set_player_kind(4, MatchRoster.KIND_CLOSED)
	roster.apply_team_mode(&"two_teams")
	roster.set_slot_nation(1, &"nation.aurelith")
	roster.set_slot_nation(2, &"nation.ironvale")
	roster.set_slot_team(1, 1)
	roster.set_slot_team(2, 2)
	roster.set_slot_team(3, 2)
	roster.resolve_names(SEED)
	return {
		"room_id": ROOM_ID, "name": "Parity HUD Arena", "state": &"in_match",
		"max_players": 4, "mode": &"skirmish", "roster": roster.to_dict(),
		"match_options": {
			"fog_of_war_enabled": false, "fog_start_explored": true,
			"heroes_enabled": true, "territory_enabled": true,
			"starting_age_id": "age.outpost", "score_target": 600,
			"match_time_limit_seconds": 900, "auto_attack_enabled": false,
		},
		"players": [
			{"slot": 1, "name": "Alpha", "is_ai": false, "connected": true},
			{"slot": 2, "name": "Beta", "is_ai": false, "connected": true},
			{"slot": 3, "name": "AI 3", "is_ai": true, "connected": true},
		],
	}


func _mount_match(room_state: Dictionary, local_slot: int) -> Dictionary:
	NetworkSkirmishMatch.remember_handoff(room_state, local_slot, "")
	var packed: PackedScene = load("res://scenes/match/network_skirmish_match.tscn") as PackedScene
	var match_node: NetworkSkirmishMatch = packed.instantiate() as NetworkSkirmishMatch
	var old_bridge: Node = match_node.get_node("Bridge")
	match_node.remove_child(old_bridge)
	old_bridge.free()
	var fake := FakeBridge.new()
	fake.name = "Bridge"
	match_node.add_child(fake)
	add_root_node(match_node)
	await wait_physics_frames(3)
	return {"match": match_node, "bridge": fake}


func _players() -> Dictionary:
	return {
		1: {"wood": 300, "stone": 100, "gold": 80, "food": 300, "age": &"age.outpost", "score": 65,
			"eliminated": false, "pop_used": 4, "pop_cap": 20, "age_advancing": false,
			"age_progress": 0.0, "age_remaining": 0.0, "research_id": &"", "research_progress": 0.0,
			"research_remaining": 0.0, "hero_level": 2, "hero_xp": 60, "hero_relic_id": &"relic.sunstone",
			"researched_mask": _tech_mask([&"tech.agriculture", &"tech.masonry"])},
		2: {"wood": 150, "stone": 80, "gold": 40, "food": 90, "age": &"age.outpost", "score": 40,
			"eliminated": false, "pop_used": 1, "pop_cap": 10, "age_advancing": false,
			"age_progress": 0.0, "age_remaining": 0.0, "research_id": &"", "research_progress": 0.0,
			"research_remaining": 0.0, "hero_level": 0, "hero_xp": 0, "hero_relic_id": &"",
			"researched_mask": 0},
	}


func _tech_mask(ids: Array[StringName]) -> int:
	var all_ids: Array[StringName] = SkirmishContentRegistry.get_technology_ids()
	var mask: int = 0
	for tech_id: StringName in ids:
		var index: int = all_ids.find(tech_id)
		if index >= 0 and index < 32:
			mask |= 1 << index
	return mask


func _ent(id: int, kind: StringName, owner: int, def_id: StringName, x: float, z: float, extra: Dictionary = {}) -> Dictionary:
	var entry: Dictionary = {
		"id": id, "kind": kind, "owner": owner, "def_id": def_id, "x": x, "y": 0.0, "z": z,
		"health": 100.0, "max_health": 100.0, "state": &"idle", "construction": 1.0,
	}
	for key: Variant in extra.keys():
		entry[key] = extra[key]
	return entry


func _parity_entities() -> Array:
	return [
		_ent(10, &"building", 1, &"building.town_center", 0.0, 0.0, {
			"health": 800.0, "max_health": 800.0, "state": &"complete", "construction": 1.0,
			"queue_count": 2, "queue_unit_id": &"unit.worker", "queue_progress": 0.5,
			"garrison_count": 2, "garrison_capacity": 10, "garrison_active": true,
			"garrison_danger": false, "garrison_calm_remaining": 4.2,
			"has_rally": true, "rally_x": 6.0, "rally_y": 0.0, "rally_z": 3.0,
		}),
		_ent(11, &"unit", 1, &"unit.worker", 2.0, 2.0, {"health": 45.0, "max_health": 45.0}),
		_ent(12, &"unit", 1, &"hero.aurelith_dawnmarshal", 1.0, 3.0, {
			"health": 520.0, "max_health": 520.0, "mounted": false,
		}),
		_ent(13, &"unit", 2, &"unit.worker", 20.0, 20.0, {"health": 45.0, "max_health": 45.0}),
		_ent(14, &"building", 1, &"building.farm", 8.0, 0.0, {
			"health": 320.0, "max_health": 320.0, "state": &"complete",
			"passive_active": true, "passive_effective_rate": 0.525,
			"passive_condition_rate": 0.525, "passive_field_count": 2,
		}),
		_ent(15, &"unit", 1, &"unit.transport_ship", 14.0, 14.0, {
			"health": 260.0, "max_health": 260.0, "cargo_count": 3, "cargo_capacity": 8,
		}),
		_ent(16, &"unit", 1, &"unit.swordsman", 3.0, 3.0, {
			"health": 100.0, "max_health": 100.0, "state": &"move",
			"order_queue": [
				{"type": &"move", "formation": &"wedge", "target_id": 0},
				{"type": &"attack", "formation": &"", "target_id": 13},
				{"type": &"patrol", "formation": &"line", "target_id": 0},
			],
		}),
		_ent(20, &"building", 2, &"building.town_center", 30.0, 30.0, {
			"health": 800.0, "max_health": 800.0, "state": &"complete",
		}),
	]


func _settle() -> void:
	for _index: int in range(2):
		await get_scene_tree().process_frame
	await wait_physics_frames(2)
	await get_scene_tree().process_frame


func _push_snapshot(
	match_node: NetworkSkirmishMatch, seq: int, elapsed: float, entities: Array,
	players: Dictionary = {}, relic_pickups: Array = []
) -> void:
	match_node.get_skirmish_client().snapshot_accepted.emit({
		"kind": "skirmish", "seq": seq, "tick": seq * 2, "elapsed": elapsed,
		"players": players if not players.is_empty() else _players(), "entities": entities,
		"resources": [], "sites": [], "relic_pickups": relic_pickups,
		"winner_player_id": 0, "winner_team_id": 0, "you_slot": 0,
	})


func test_transport_garrison_queue_passive_progression_hud_parity() -> void:
	var mounted: Dictionary = await _mount_match(_room_state(), 1)
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var hud: SkirmishHud = match_node.get_hud()
	var input: NetworkMatchInput = match_node.get_input()
	var world: NetworkHudWorld = match_node.get_hud_world()
	_push_snapshot(match_node, 1, 5.0, _parity_entities())
	await wait_physics_frames(2)
	# --- Town Center: garrison status/header/tab + rally line + queue readout.
	input.select_ids([10])
	await wait_physics_frames(1)
	var tc_state: Dictionary = world.get_garrison_state(10)
	assert_true(bool(tc_state.get("active", false)), "network world exposes replicated garrison state")
	assert_eq(int(tc_state.get("worker_count", 0)), 2)
	assert_eq(int(tc_state.get("capacity", 0)), 10)
	var expected_garrison: String = GarrisonAlarmRules.format_hud_status(tc_state)
	assert_eq(expected_garrison, "Garrison 2 / 10 · Alarm active · Calm 4.2 s", "garrison status matches local formatting")
	var tc_status: String = hud.get_selection_status_text()
	assert_true(tc_status.contains("Operational"), "TC status operational: " + tc_status)
	assert_true(tc_status.contains(expected_garrison), "selection card carries full garrison status: " + tc_status)
	assert_true(tc_status.contains("Rally point set — right-click ground to move it"), "rally line parity: " + tc_status)
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var header_status: String = menu.get_header_status_label().text
	assert_eq(header_status, "Operational · Garrison 2 / 10 · Alarm active", "header shows compact garrison line")
	if menu.get_active_tab() != &"garrison":
		menu.tab_selected.emit(&"garrison")
		await _settle()
	assert_true(menu.get_tab_ids().has(&"garrison"), "own host exposes Garrison tab")
	assert_eq(hud.get_garrison_tile_label(), "Dismiss Workers", "active alarm shows dismiss tile")
	assert_eq(hud.get_garrison_status_text(), expected_garrison, "Garrison tab status matches local")
	var tile: Dictionary = hud.get_tile_data("garrison_alarm")
	assert_true(String(tile.get("tooltip", "")).contains(expected_garrison), "tile tooltip carries garrison status")
	# Dismiss tile press routes an authoritative garrison_alarm intent.
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	assert_true(hud.press_garrison_alarm_tile(), "Dismiss tile press works")
	assert_eq(bridge.commands.back().get("action"), &"garrison_alarm")
	assert_eq(bridge.commands.back().get("force", 99), -1)
	if menu.get_active_tab() != &"train":
		menu.tab_selected.emit(&"train")
		await _settle()
	var expected_queue: String = SkirmishHudFormat.format_short_queue_text(
		world.get_production_queue_entries(10), world.get_production_progress(10),
		{&"unit.worker": world.get_unit_definition(&"unit.worker").display_name}
	)
	assert_eq(hud.get_queue_text(), expected_queue, "production queue text matches shared formatter")
	assert_true(hud.get_queue_text().contains("50%") and hud.get_queue_text().contains("×2"), "queue count + progress parity: " + hud.get_queue_text())
	# Enemy building has no replicated interior state (no leak even if selected).
	assert_true(world.get_garrison_state(20).is_empty(), "enemy host state not exposed")
	# --- Transport ship: cargo line + right-click instruction parity.
	input.select_ids([15])
	await wait_physics_frames(1)
	var ship_def: UnitDefinition = world.get_unit_definition(&"unit.transport_ship")
	var expected_ship_line: String = SkirmishHudFormat.format_ship_cargo_line(3, 8)
	assert_eq(expected_ship_line, "Cargo 3 / 8")
	var expected_ship_status: String = "%s\nTroop transport  ·  %s\n%s" % [
		SkirmishHudFormat.format_role_status(ship_def.role, false), expected_ship_line,
		SkirmishHudFormat.format_ship_transport_instruction(3),
	]
	assert_eq(hud.get_selection_status_text(), expected_ship_status, "ship selection status matches local cargo/instruction lines")
	assert_true(hud.get_selection_status_text().contains("Right-click a valid shore to land next passenger."))
	# --- Live passive income: inspect contract + breakdown/tooltip lines.
	var farm_def: BuildingDefinition = world.get_building_definition(&"building.farm")
	var passive_contract: Dictionary = SkirmishInspectLiveFields.build_passive_income_dict(world, 1, &"building.farm", farm_def, 14)
	assert_true(bool(passive_contract.get("active", false)), "network inspect passive active")
	assert_almost_eq(float(passive_contract.get("effective_rate", 0.0)), 0.525, 0.006)
	assert_almost_eq(float(passive_contract.get("condition_rate", 0.0)), 0.525, 0.006)
	assert_eq(int(passive_contract.get("field_count", 0)), 2)
	assert_false(bool(passive_contract.get("preview", true)), "live row, not preview")
	var local_computed: Dictionary = PassiveIncomeRules.compute_building_income(farm_def, PassiveIncomeRules.RESOURCE_FOOD, {"field_count": 2})
	assert_eq(str(passive_contract.get("summary", "")), PassiveIncomeRules.format_rate_line(PassiveIncomeRules.RESOURCE_FOOD, local_computed), "passive summary matches local Farm/Field wording")
	var breakdown: Dictionary = world.get_passive_income_breakdown(1)
	assert_almost_eq(float(breakdown.get("food_per_second", 0.0)), 0.525, 0.006, "breakdown total equals replicated Farm rate")
	var farm_row: Dictionary = PassiveIncomeRules.find_breakdown_row(
		breakdown.get("rows", []) as Array, PassiveIncomeRules.SOURCE_KIND_BUILDING,
		&"building.farm", PassiveIncomeRules.RESOURCE_FOOD, 14
	)
	assert_true(bool(farm_row.get("active", false)), "breakdown exposes active Farm row")
	var tooltip_lines: Array[String] = PassiveIncomeRules.format_hud_passive_lines(breakdown, PassiveIncomeRules.RESOURCE_FOOD)
	var expected_tooltip_prefix: String = "Farm: +%s food/s" % PassiveIncomeRules.format_number(0.525)
	assert_true(not tooltip_lines.is_empty() and tooltip_lines[0].begins_with(expected_tooltip_prefix), "resource tooltip passive line: " + str(tooltip_lines))
	# --- Hero progression: class unlock wording + active skill bar parity.
	input.select_ids([12])
	await wait_physics_frames(1)
	var network_progression: Dictionary = world.get_hero_progression(1)
	var hero_def: HeroDefinition = world.get_player_hero_definition(1)
	var service := SkirmishHeroRpgService.new()
	var dummy_world := Node.new()
	service.configure(dummy_world)
	service.register_hero(1, hero_def)
	var state: Variant = service._players[1]
	state.progression.set_level(2, 60)
	var local_progression: Dictionary = service.get_hero_progression(1)
	for key: String in ["level", "xp", "xp_to_next", "max_level", "hero_id", "relic_id", "relic_name", "relic_summary"]:
		assert_eq(network_progression.get(key), local_progression.get(key), "progression %s matches local service" % key)
	assert_eq(network_progression.get("class_unlock_entries"), local_progression.get("class_unlock_entries"), "class unlock entries parity")
	assert_eq(network_progression.get("active_skill_ids"), local_progression.get("active_skill_ids"), "active skill ids parity")
	assert_eq(network_progression.get("active_skill_names"), local_progression.get("active_skill_names"), "active skill names parity")
	var net_next: Dictionary = network_progression.get("next_unlock", {}) as Dictionary
	var local_next: Dictionary = local_progression.get("next_unlock", {}) as Dictionary
	assert_eq(net_next, local_next, "next unlock contract parity")
	assert_eq(str(net_next.get("category", "")), "class_ability")
	assert_eq(bool(net_next.get("is_active_skill", true)), false)
	assert_true(str(net_next.get("headline", "")).begins_with("Next class unlock: "))
	var net_lines: Array[String] = SkirmishHudFormat.format_hero_progression_lines(network_progression)
	var local_lines: Array[String] = SkirmishHudFormat.format_hero_progression_lines(local_progression)
	assert_eq(net_lines, local_lines, "network HUD progression lines equal local HUD lines")
	var hero_status: String = hud.get_selection_status_text()
	for line: String in net_lines:
		assert_true(hero_status.contains(line), "hero status contains local progression line: " + line)
	assert_true(hero_status.contains("Next class unlock: "), "hero status uses class unlock wording")
	assert_true(hero_status.contains("Active skill bar: "), "hero status lists active skill bar")
	assert_true(hero_status.contains("usable from level 1"), "active skill bar distinguishing wording")
	# Mid-join researched technologies come from the snapshot mask (no events).
	var researched: Array[StringName] = world.get_researched_technologies(1)
	assert_true(researched.has(&"tech.agriculture") and researched.has(&"tech.masonry"), "researched tech mask populates HUD state")
	dummy_world.free()
	match_node.queue_free()
	await wait_physics_frames(2)


func test_order_queue_strip_under_attack_alert_and_audio_parity() -> void:
	var mounted: Dictionary = await _mount_match(_room_state(), 1)
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var hud: SkirmishHud = match_node.get_hud()
	var input: NetworkMatchInput = match_node.get_input()
	_push_snapshot(match_node, 1, 5.0, _parity_entities())
	await wait_physics_frames(2)
	# --- Own-unit order queue strip: chips + cancel/clear intents.
	input.select_ids([16])
	await wait_physics_frames(1)
	var strip: OrderQueueStrip = hud.get_order_queue_strip()
	assert_true(strip != null and strip.is_showing(), "pending own order queue shows the shared strip")
	var chips: Array[String] = strip.get_chip_texts()
	assert_eq(chips.size(), 3, "three queued order chips")
	assert_eq(chips[0], "1 Move · Wedge")
	assert_eq(chips[1], "2 Attack Worker")
	assert_eq(chips[2], "3 Patrol · Line")
	assert_true(strip.get_title_text().contains("Swordsman"), "strip title uses unit display name: " + strip.get_title_text())
	var swordsman_def: UnitDefinition = match_node.get_hud_world().get_unit_definition(&"unit.swordsman")
	assert_eq(hud.get_current_formation(), FormationRules.get_preferred_formation(swordsman_def), "formation highlight falls back to definition default")
	hud.formation_selected.emit(&"wedge")
	assert_eq(hud.get_current_formation(), &"wedge", "formation selection highlights locally")
	strip.get_chip_button(1).pressed.emit()
	assert_eq(bridge.commands.back().get("action"), &"cancel_queued_order")
	assert_eq(bridge.commands.back().get("index"), 1)
	strip.get_cancel_button().pressed.emit()
	assert_eq(bridge.commands.back().get("action"), &"cancel_queued_order")
	assert_eq(bridge.commands.back().get("index"), -1)
	strip.get_clear_button().pressed.emit()
	assert_eq(bridge.commands.back().get("action"), &"clear_order_queue")
	# Clearing replicated queue hides the strip again.
	var cleared_entities: Array = _parity_entities()
	(cleared_entities[6] as Dictionary)["order_queue"] = [] as Array
	_push_snapshot(match_node, 2, 5.2, cleared_entities)
	await wait_physics_frames(1)
	assert_false(strip.is_showing(), "empty replicated queue hides the strip")
	# --- Owner-only under-attack alert: toast + minimap ping + audio cue.
	var local_block := Vector3(2.0, 0.0, 2.0)
	var skirmish: SkirmishRoomClient = match_node.get_skirmish_client()
	skirmish.event_received.emit({
		"seq": 1, "tick": 3, "type": &"under_attack_alert", "owner": 1, "entity_id": 10,
		"def_id": &"building.town_center", "severity": &"building",
		"x": local_block.x, "y": 0.0, "z": local_block.z,
	})
	await wait_physics_frames(1)
	assert_true(hud.is_under_attack_alert_visible(), "under-attack toast visible")
	assert_true(hud.get_under_attack_alert_text().contains("Town Center"), "toast names the attacked building: " + hud.get_under_attack_alert_text())
	assert_eq(hud.get_under_attack_alert_severity(), &"building")
	var minimap: SkirmishMinimap = hud.get_minimap()
	assert_greater(float(minimap.get_ping_count()), 0.0, "under-attack minimap ping added")
	var audio_service: AudioCueService = match_node.get_audio_controller().get_audio_service()
	assert_eq(audio_service.get_played_count(AudioCueService.CUE_UNDER_ATTACK), 1, "under-attack audio cue played once")
	# Enemy-owned alert payload must never surface on the local HUD.
	var ping_count_before: int = minimap.get_ping_count()
	skirmish.event_received.emit({
		"seq": 2, "tick": 4, "type": &"under_attack_alert", "owner": 2, "entity_id": 20,
		"def_id": &"building.town_center", "severity": &"building",
		"x": 30.0, "y": 0.0, "z": 30.0,
	})
	await wait_physics_frames(1)
	assert_eq(hud.get_under_attack_alert_position(), local_block, "enemy alert does not replace local toast")
	assert_eq(minimap.get_ping_count(), ping_count_before, "enemy alert adds no local minimap ping")
	match_node.queue_free()
	await wait_physics_frames(2)


func _relics_for_hud() -> Array:
	return [
		{"entity_id": 501, "relic_id": &"relic.sunstone", "x": 8.5, "y": 0.0, "z": 8.5,
			"dropped": false, "dropped_by_player_id": 0},
		{"entity_id": 502, "relic_id": &"relic.ancient_crown", "x": -5.0, "y": 0.0, "z": 6.0,
			"dropped": true, "dropped_by_player_id": 2},
	]


func _lifecycle_entities() -> Array:
	var list: Array = _parity_entities()
	list.append(_ent(17, &"building", 1, &"building.watchtower", 6.0, 4.0, {
		"health": 300.0, "max_health": 360.0, "state": &"complete",
		"upgrading": true, "upgrade_target_id": &"building.guard_tower", "upgrade_progress": 0.4,
	}))
	list.append(_ent(18, &"building", 1, &"building.barracks", -6.0, 4.0, {
		"health": 300.0, "max_health": 520.0, "state": &"complete",
		"queue_count": 3, "queue_unit_id": &"unit.militia", "queue_progress": 0.2,
		"repairing": true, "repair_remaining_hp": 180.0, "repair_worker_count": 2,
		"production_queue": [
			{"unit_id": &"unit.militia", "is_drill": false, "cost": {"wood": 50, "food": 10}},
			{"unit_id": &"unit.spearman", "is_drill": false, "cost": {"wood": 30, "gold": 15}},
			{"unit_id": &"unit.archer", "is_drill": true, "cost": {"wood": 25, "food": 20}},
		],
	}))
	return list


func _lifecycle_players() -> Dictionary:
	var players: Dictionary = _players()
	var p1: Dictionary = players[1] as Dictionary
	p1["age"] = &"age.imperial"
	p1["hero_skill_cooldowns"] = [
		{"ability_id": &"ability.warhorse", "cooldown_remaining": 12.3},
	]
	return players


func _relic_blips(minimap: SkirmishMinimap) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for blip: Dictionary in minimap.get_last_blips():
		if StringName(str(blip.get("kind", &""))) == &"relic":
			out.append(blip)
	return out


func test_network_lifecycle_details_hero_cooldowns_and_relic_visuals_parity() -> void:
	var room: Dictionary = _room_state()
	(room["match_options"] as Dictionary)["fog_of_war_enabled"] = true
	(room["match_options"] as Dictionary)["fog_start_explored"] = false
	var mounted: Dictionary = await _mount_match(room, 1)
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var hud: SkirmishHud = match_node.get_hud()
	var input: NetworkMatchInput = match_node.get_input()
	var world: NetworkHudWorld = match_node.get_hud_world()
	_push_snapshot(match_node, 1, 5.0, _lifecycle_entities(), _lifecycle_players(), _relics_for_hud())
	await wait_physics_frames(2)
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	# --- Upgrading building: Upgrade tab cancel tile + refund preview.
	input.select_ids([17])
	await _settle()
	assert_true(world.get_building_by_id(17).is_upgrading(), "network wrapper exposes upgrading")
	assert_eq(world.get_building_by_id(17).get_upgrade_target_id(), &"building.guard_tower")
	assert_almost_eq(world.get_building_by_id(17).get_upgrade_progress(), 0.4, 0.001)
	var upgrade_preview: Dictionary = world.get_upgrade_cancel_preview(1, 17)
	assert_true(bool(upgrade_preview.get("ok", false)), "upgrade cancel preview valid: %s" % str(upgrade_preview))
	assert_eq(upgrade_preview.get("target_name"), "Guard Tower")
	var guard_cost: Dictionary = world.get_building_definition(&"building.guard_tower").get_cost()
	var expected_upgrade_cost: Dictionary = {}
	for kind: String in ["wood", "stone", "gold", "food"]:
		if int(guard_cost.get(kind, 0)) > 0:
			expected_upgrade_cost[kind] = int(guard_cost.get(kind, 0))
	assert_eq(upgrade_preview.get("cost"), expected_upgrade_cost, "upgrade refund preview equals positive target cost snapshot")
	assert_eq(upgrade_preview.get("refund"), expected_upgrade_cost)
	if menu.get_tab_ids().has(&"upgrade") and menu.get_active_tab() != &"upgrade":
		menu.tab_selected.emit(&"upgrade")
		await _settle()
	var upgrade_cancel: Button = menu.get_tile_button("cancel_upgrade")
	assert_not_null(upgrade_cancel, "network HUD shows cancel_upgrade tile while upgrading")
	if upgrade_cancel != null:
		var upgrade_tip: String = menu.get_tile_tooltip("cancel_upgrade")
		assert_true(upgrade_tip.contains("Cancel upgrade to Guard Tower") and upgrade_tip.contains("refund"), "cancel upgrade tooltip: " + upgrade_tip)
		upgrade_cancel.pressed.emit()
		await _settle()
		assert_eq(bridge.commands.back().get("action"), &"cancel_upgrade")
		assert_eq(int(bridge.commands.back().get("building_entity_id", 0)), 17)
		assert_false(bridge.commands.back().has("refund"), "client never sends refund outcome")
	# --- Repairing building: status/remaining HP, repair info/crew, exact queue/cancel.
	input.select_ids([18])
	await _settle()
	var repaired_status: String = hud.get_selection_status_text()
	assert_true(repaired_status.contains("Repairing — 180 HP left"), "repairing status + remaining HP: " + repaired_status)
	var repair_info: Dictionary = world.get_repair_info(18, 1)
	assert_true(bool(repair_info.get("repairing", false)), "repair info repairing flag")
	assert_eq(repair_info.get("reason"), &"repair_in_progress")
	assert_false(bool(repair_info.get("ok", true)))
	assert_almost_eq(float(repair_info.get("remaining_hp", 0.0)), 180.0, 0.01)
	assert_eq(int(repair_info.get("worker_count", 0)), 2, "repair crew count exposed")
	assert_true(world.is_building_being_repaired(18))
	assert_almost_eq(world.get_repair_remaining_hp(18), 180.0, 0.01)
	assert_eq(world.get_building_by_id(18).get_repair_worker_count(), 2)
	if menu.get_tab_ids().has(&"train") and menu.get_active_tab() != &"train":
		menu.tab_selected.emit(&"train")
		await _settle()
	var exact_entries: Array[Dictionary] = world.get_production_queue_entries(18)
	assert_eq(exact_entries.size(), 3, "exact production queue entries used")
	assert_eq(exact_entries[0]["unit_id"], &"unit.militia")
	assert_eq(exact_entries[1]["unit_id"], &"unit.spearman")
	assert_eq(exact_entries[2]["unit_id"], &"unit.archer")
	assert_true(bool(exact_entries[2]["is_drill"]), "drill queue entry flag preserved")
	var unit_names: Dictionary = {}
	for entry: Dictionary in exact_entries:
		var uid: StringName = entry["unit_id"] as StringName
		unit_names[uid] = world.get_unit_definition(uid).display_name
	var expected_queue: String = SkirmishHudFormat.format_short_queue_text(exact_entries, 0.2, unit_names)
	assert_eq(hud.get_queue_text(), expected_queue, "mixed exact queue text matches shared formatter")
	assert_true(hud.get_queue_text().contains("Militia 20%  ×3"), "exact queue front/label/count: " + hud.get_queue_text())
	var preview_last: Dictionary = world.get_production_cancel_preview(18, -1)
	assert_true(bool(preview_last.get("ok", false)))
	assert_eq(preview_last.get("unit_id"), &"unit.archer")
	assert_true(bool(preview_last.get("is_drill", false)))
	assert_eq(preview_last.get("cost"), {"wood": 25, "food": 20}, "cancel preview uses stored paid drill cost")
	var preview_mid: Dictionary = world.get_production_cancel_preview(18, 1)
	assert_eq(preview_mid.get("unit_id"), &"unit.spearman")
	assert_eq(preview_mid.get("cost"), {"wood": 30, "gold": 15}, "indexed cancel preview exact cost")
	assert_false(bool(world.get_production_cancel_preview(18, 5).get("ok", true)), "out-of-range cancel index rejected")
	var prod_cancel: Button = menu.get_tile_button("cancel_production")
	assert_not_null(prod_cancel, "cancel production tile shown")
	if prod_cancel != null:
		var prod_tip: String = menu.get_tile_tooltip("cancel_production")
		assert_true(prod_tip.contains("Cancel Archer") and prod_tip.contains("25 wood") and prod_tip.contains("20 food"), "cancel tooltip uses exact entry/refund: " + prod_tip)
		prod_cancel.pressed.emit()
		await _settle()
		assert_eq(bridge.commands.back().get("action"), &"cancel_production")
		assert_eq(int(bridge.commands.back().get("building_entity_id", 0)), 18)
		assert_eq(int(bridge.commands.back().get("index", 99)), -1)
	# --- Worker repair tile reflects in-progress crew + remaining HP.
	input.select_ids([11])
	await _settle()
	if menu.get_active_tab() != &"worker" and menu.get_tab_ids().has(&"worker"):
		menu.tab_selected.emit(&"worker")
		await _settle()
	var repair_tile: Dictionary = hud.get_tile_data("repair:18")
	assert_false(repair_tile.is_empty(), "worker repair tile present for repairing building")
	assert_eq(str(repair_tile.get("state_text", "")), "Repairing — 180 HP left", "repair tile shows remaining HP")
	assert_true(bool(repair_tile.get("dim", false)), "repair tile dimmed while in progress")
	# --- Repair stops -> Damaged status returns; legacy snapshot fallback still works.
	var damaged_entities: Array = _lifecycle_entities()
	var b18: Dictionary = damaged_entities[damaged_entities.size() - 1] as Dictionary
	b18["repairing"] = false
	b18["repair_remaining_hp"] = 0.0
	b18["repair_worker_count"] = 0
	_push_snapshot(match_node, 2, 5.2, damaged_entities, _lifecycle_players(), _relics_for_hud())
	await wait_physics_frames(2)
	input.select_ids([18])
	await _settle()
	assert_true(hud.get_selection_status_text().contains("Damaged — select Workers to repair"), "damaged status returns when repair stops")
	assert_false(world.is_building_being_repaired(18))
	# Legacy snapshot without exact production_queue still falls back to summary.
	var legacy_entities: Array = _lifecycle_entities()
	var legacy_b18: Dictionary = legacy_entities[legacy_entities.size() - 1]
	legacy_b18.erase("production_queue")
	legacy_b18.erase("repairing")
	legacy_b18.erase("repair_remaining_hp")
	legacy_b18.erase("repair_worker_count")
	_push_snapshot(match_node, 3, 5.4, legacy_entities, _lifecycle_players(), _relics_for_hud())
	await wait_physics_frames(2)
	assert_eq(world.get_production_queue_entries(18).size(), 3, "legacy summary queue fallback preserves count")
	assert_eq(world.get_production_cancel_preview(18, -1).get("unit_id"), &"unit.militia", "legacy fallback uses front unit")
	# --- Hero skill cooldown replicated to HUD tiles and cleared on expiry.
	input.select_ids([12])
	await wait_physics_frames(1)
	var warhorse_tile: String = "hero_skill:ability.warhorse"
	var hero_skill: Dictionary = {}
	for entry: Dictionary in world.get_hero_skills(1):
		if entry.get("ability_id") == &"ability.warhorse":
			hero_skill = entry
			break
	assert_false(hero_skill.is_empty(), "network world exposes hero skill entries")
	assert_almost_eq(float(hero_skill.get("cooldown_remaining", 0.0)), 12.3, 0.06)
	assert_false(bool(hero_skill.get("ready", true)), "skill on cooldown not ready")
	if menu.get_active_tab() != &"hero" and menu.get_tab_ids().has(&"hero"):
		menu.tab_selected.emit(&"hero")
		await _settle()
	var tile: Dictionary = hud.get_tile_data(warhorse_tile)
	assert_eq(String(tile.get("badge", "")), "13s", "hero tile cooldown badge uses ceil remaining")
	assert_true(str(tile.get("state_text", "")).contains("On cooldown — 13s"), "hero tile state text cooldown: " + str(tile.get("state_text", "")))
	assert_true(bool(tile.get("disabled", false)) and bool(tile.get("dim", false)), "cooldown tile dim/disabled")
	var ready_players: Dictionary = _lifecycle_players()
	(ready_players[1] as Dictionary)["hero_skill_cooldowns"] = [] as Array
	_push_snapshot(match_node, 4, 5.6, legacy_entities, ready_players, _relics_for_hud())
	await wait_physics_frames(2)
	var ready_skill: Dictionary = {}
	for entry: Dictionary in world.get_hero_skills(1):
		if entry.get("ability_id") == &"ability.warhorse":
			ready_skill = entry
			break
	assert_true(bool(ready_skill.get("ready", false)), "cleared cooldown makes skill ready")
	assert_almost_eq(float(ready_skill.get("cooldown_remaining", -1.0)), 0.0, 0.001)
	assert_eq(str(hud.get_tile_data(warhorse_tile).get("badge", "x")), "", "cooldown expiry clears HUD badge")
	# --- Relic pickups: replicated world API, 3D beacons and shared minimap blips.
	var pickups: Array[Dictionary] = world.get_relic_pickups()
	assert_eq(pickups.size(), 2, "network world replicas relic pickups")
	assert_eq(pickups[0].get("relic_id"), &"relic.sunstone")
	assert_eq(str(pickups[0].get("relic_name", "")), "Sunstone", "relic display name enriched from content")
	assert_true((pickups[0].get("position", Vector3.INF) as Vector3).is_equal_approx(Vector3(8.5, 0.0, 8.5)))
	assert_true(bool(pickups[1].get("dropped", false)))
	var layer: RelicPickupVisualLayer = match_node.get_relic_visual_layer()
	assert_not_null(layer, "network match exposes relic beacon layer")
	if layer != null:
		assert_eq(layer.get_pickup_count(), 2, "beacons mirror replicated pickups")
		assert_true(layer.visible)
		assert_true(layer.has_pickup(501) and layer.has_pickup(502))
		assert_eq(layer.get_pickup_relic_id(501), &"relic.sunstone")
		assert_true(layer.get_pickup_position(501).is_equal_approx(Vector3(8.5, 0.0, 8.5)), "beacon at replicated position")
		assert_eq(layer.get_physics_body_count(), 0, "network beacons add no physics bodies")
	var minimap: SkirmishMinimap = hud.get_minimap()
	minimap.refresh()
	var relic_blips: Array[Dictionary] = _relic_blips(minimap)
	assert_eq(relic_blips.size(), 2, "shared minimap draws replicated relic blips under fog")
	# Ping-picked: one relic removed -> beacon/blip/world update; then all cleared.
	var one_left: Array = [_relics_for_hud()[1]]
	_push_snapshot(match_node, 5, 5.8, legacy_entities, ready_players, one_left)
	await wait_physics_frames(2)
	assert_eq(world.get_relic_pickups().size(), 1, "picked relic dropped from world API")
	if layer != null:
		assert_eq(layer.get_pickup_count(), 1, "picked relic beacon removed")
		assert_false(layer.has_pickup(501))
		assert_true(layer.has_pickup(502))
	minimap.refresh()
	assert_eq(_relic_blips(minimap).size(), 1, "picked relic minimap blip removed")
	_push_snapshot(match_node, 6, 6.0, legacy_entities, ready_players, [] as Array)
	await wait_physics_frames(2)
	assert_eq(world.get_relic_pickups().size(), 0, "cleared relic list empties world API")
	if layer != null:
		assert_false(layer.visible, "empty pickups hide beacon layer")
		assert_eq(layer.get_pickup_count(), 0)
	minimap.refresh()
	assert_eq(_relic_blips(minimap).size(), 0, "empty pickups remove minimap blips")
	match_node.queue_free()
	await wait_physics_frames(2)
