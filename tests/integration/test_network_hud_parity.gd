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


func _push_snapshot(match_node: NetworkSkirmishMatch, seq: int, elapsed: float, entities: Array) -> void:
	match_node.get_skirmish_client().snapshot_accepted.emit({
		"kind": "skirmish", "seq": seq, "tick": seq * 2, "elapsed": elapsed,
		"players": _players(), "entities": entities, "resources": [], "sites": [],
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
