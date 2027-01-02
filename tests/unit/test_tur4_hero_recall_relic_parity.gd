extends "res://tests/framework/test_case.gd"
## Tur 4 integration: level-scaled Hero Recall cast, 15 s dropped-relic minimap
## ping timer, Field slot/passive/hero-skill HUD parity projection.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const HUD_HERO_VIEW_SCRIPT: GDScript = preload("res://scripts/presentation/skirmish/hud_hero_view.gd")


func _make_world(options_extra: Dictionary = {}) -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	assert_not_null(map, "test valley instantiates")
	if map == null:
		return null
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "Tur4IntegrationWorld"
	add_root_node(world)
	var options: Dictionary = {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": true, "territory_enabled": false,
		"starting_age_id": "age.outpost",
	}
	for key: Variant in options_extra.keys():
		options[key] = options_extra[key]
	world.configure(map, {}, options)
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	return world


func _find_open_spot(world: SkirmishWorld, clearance: float = 2.5) -> Vector3:
	for ring: int in range(0, 50):
		var radius: float = float(ring) * 1.5
		for step: int in range(0, 32):
			var angle: float = TAU * float(step) / 32.0
			var x: float = cos(angle) * radius
			var z: float = sin(angle) * radius
			if not world.get_bounds().grow(-(clearance + 3.0)).has_point(Vector2(x, z)):
				continue
			if world.is_position_blocked_for_unit(x, z, clearance, &"land"):
				continue
			if not world._is_resource_position_dry(x, z):
				continue
			return Vector3(x, world.get_land_ground_y(x, z), z)
	return Vector3.INF


func test_hero_recall_uses_level_formula_and_delays_spawn() -> void:
	var world: SkirmishWorld = await _make_world({"player_hero_id": "hero.stormcaller"})
	if world == null:
		return
	var hero: SkirmishUnitEntity = world.get_hero_unit(1)
	assert_not_null(hero, "hero spawned")
	if hero == null:
		return
	var state: Object = world._hero_rpg_service._get_state(1)
	assert_not_null(state, "hero rpg state exists")
	var progression: HeroProgression = state.get("progression") as HeroProgression
	if progression != null:
		progression.set_level(3)
	assert_eq(world.get_hero_recall_level(1), 3, "recall level reads progression")
	world._apply_damage_to_entity(hero, 999999.0)
	assert_true(world.has_fallen_hero(1), "hero is fallen")
	assert_null(world.get_hero_unit(1), "no living hero after death")
	assert_eq(
		world.get_hero_recall_cost(1), {"gold": 165},
		"level 3 recall cost = 60 + 3*35 gold"
	)
	assert_almost_eq(world.get_hero_recall_duration(1), 18.0, 0.0001, "level 3 recall = 12 + 6 s")
	var validation: Dictionary = world.can_recall_hero(1)
	assert_eq(validation.get("hero_level"), 3, "snapshot exposes hero level")
	assert_almost_eq(float(validation.get("recall_seconds", 0.0)), 18.0, 0.0001)
	world.deposit_resource(1, &"gold", 500)
	var gold_before: int = world.get_player_resources(1).get("gold", 0)
	var started: Dictionary = world.request_recall_hero(1)
	assert_true(bool(started.get("ok", false)), "recall request accepted: %s" % str(started))
	assert_eq(started.get("state"), &"recalling", "recall enters casting state")
	assert_almost_eq(float(started.get("recall_seconds", 0.0)), 18.0, 0.0001)
	assert_true(world.is_hero_recall_pending(1), "pending recall tracked")
	assert_null(world.get_hero_unit(1), "hero is not spawned immediately")
	assert_eq(
		int(world.get_player_resources(1).get("gold", 0)),
		gold_before - 165,
		"cost deducted once at cast start"
	)
	var duplicate: Dictionary = world.request_recall_hero(1)
	assert_false(bool(duplicate.get("ok", true)), "duplicate recall rejected during cast")
	assert_eq(duplicate.get("reason"), &"recall_in_progress")
	assert_eq(
		int(world.get_player_resources(1).get("gold", 0)),
		gold_before - 165,
		"rejected duplicate spends nothing"
	)
	world.advance(17.7)
	assert_null(world.get_hero_unit(1), "hero still casting at 17.7 s")
	assert_almost_eq(world.get_hero_recall_remaining(1), 0.3, 0.1)
	world.advance(0.4)
	assert_false(world.is_hero_recall_pending(1), "pending cleared after completion")
	assert_not_null(world.get_hero_unit(1), "hero spawned after recall duration")
	assert_eq(world.get_hero_level(1), 3, "progression level persists across recall")


func test_relic_drop_pings_all_minimaps_after_15_seconds() -> void:
	var world: SkirmishWorld = await _make_world({"player_hero_id": "hero.stormcaller"})
	if world == null:
		return
	var hero: SkirmishUnitEntity = world.get_hero_unit(1)
	assert_not_null(hero, "stormcaller hero spawned")
	if hero == null:
		return
	assert_almost_eq(HeroRpgRules.DROP_PING_DELAY_SECONDS, 15.0, 0.0001, "15 s ping delay")
	var pings: Array[Dictionary] = []
	world.relic_drop_ping.connect(func(player_id: int, relic_id: StringName, position: Vector3) -> void:
		pings.append({"player_id": player_id, "relic_id": relic_id, "position": position}))
	world._apply_damage_to_entity(hero, 999999.0)
	var dropped: Dictionary = {}
	for pickup: Dictionary in world.get_relic_pickups():
		if bool(pickup.get("dropped", false)) and int(pickup.get("dropped_by_player_id", 0)) == 1:
			dropped = pickup
			break
	assert_false(dropped.is_empty(), "starting relic dropped on hero death")
	if dropped.is_empty():
		return
	var relic_id: StringName = dropped.get("relic_id", &"") as StringName
	assert_eq(relic_id, &"relic.mana_crystal", "Stormcaller dropped Mana Crystal")
	var drop_position: Vector3 = dropped.get("position", Vector3.ZERO) as Vector3
	world.advance(14.7)
	assert_true(pings.is_empty(), "no ping before 15 s elapse")
	world.advance(0.5)
	assert_eq(pings.size(), 1, "ping emitted once after 15 s")
	if not pings.is_empty():
		assert_eq(int(pings[0].get("player_id", 0)), 1, "ping carries original owner")
		assert_eq(pings[0].get("relic_id", &""), relic_id, "ping carries relic id")
		assert_almost_eq(
			_planar(pings[0].get("position", Vector3.ZERO) as Vector3, drop_position),
			0.0, 0.05, "ping position matches drop"
		)
	world.advance(4.0)
	assert_eq(pings.size(), 1, "ping never repeats for the same pickup")
	assert_eq(
		SkirmishMinimap.COLOR_PING_RELIC, MinimapPingLayer.COLOR_PING_RELIC,
		"minimap exposes relic ping color"
	)
	assert_greater(
		SkirmishMinimap.PING_RELIC_DURATION, 0.0,
		"relic ping duration positive"
	)


func test_hud_parity_field_slots_passive_rows_and_hero_cooldowns() -> void:
	var world: SkirmishWorld = await _make_world({
		"territory_enabled": true,
		"player_hero_id": "hero.aurelith_dawnmarshal",
	})
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 4.0)
	assert_true(spot.is_finite(), "open build spot found")
	if not spot.is_finite():
		return
	var farm_spot: Vector3 = spot
	var farm: BuildingEntity = world._spawn_building(1, &"building.farm", farm_spot, true)
	world._spawn_building(1, &"building.field", farm_spot + Vector3(2.6, 0.0, 0.0), true)
	world._spawn_building(1, &"building.field", farm_spot + Vector3(0.0, 0.0, 2.6), true)
	assert_not_null(farm, "farm spawned")
	var market_spot: Vector3 = _find_open_spot(world, 4.0)
	if market_spot.is_finite():
		world._spawn_building(1, &"building.market", market_spot, true)
	var worker_spot: Vector3 = _find_open_spot(world, 2.0)
	var trader: SkirmishUnitEntity = (
		world._spawn_unit(1, &"unit.worker", worker_spot) if worker_spot.is_finite() else null
	)
	if trader != null:
		var trader_def: WorkerSpecializationDefinition = (
			SkirmishContentRegistry.get_worker_specialization_definition(&"worker.trader")
		)
		if trader_def != null:
			trader.apply_specialization(trader_def)
	var sites: Array[Dictionary] = world.get_capture_sites()
	if sites.is_empty():
		var defs: Array[CaptureSiteDefinition] = world._territory_service.get_definitions()
		var site_spot: Vector3 = _find_open_spot(world, 4.0)
		if not defs.is_empty() and site_spot.is_finite():
			world._territory_service.add_site(defs[0], site_spot, 0)
			sites = world.get_capture_sites()
	if not sites.is_empty():
		var site_id: StringName = sites[0].get("site_id", &"") as StringName
		world._territory_service._sites[site_id]["owner_team"] = world.get_player_team(1)
		world._territory_service._sites[site_id]["contested"] = false
		world._territory_service._sites[site_id]["capturing_team"] = 0
	world._invalidate_passive_income()
	var breakdown: Dictionary = world.get_passive_income_breakdown(1)
	var parity: Dictionary = HudParityRules.build_snapshot(world, 1)
	var fields: Array[Dictionary] = parity.get("field_slots", [] as Array[Dictionary]) as Array[Dictionary]
	assert_false(fields.is_empty(), "field aura row projected")
	if not fields.is_empty():
		var field_row: Dictionary = fields[0]
		assert_eq(int(field_row.get("active_slots", -1)), 2, "2 active Field slots")
		assert_eq(int(field_row.get("max_slots", 0)), 4, "max 4 slots")
		assert_almost_eq(float(field_row.get("multiplier", 0.0)), 1.5, 0.0001, "2 fields -> x1.5")
		assert_true(
			str(field_row.get("slot_text", "")).contains("2/4 slots"),
			"field slot text exposes active/max"
		)
	var food_lines: Array[String] = PassiveIncomeRules.format_hud_passive_lines(breakdown, &"food")
	var food_joined: String = "\n".join(food_lines)
	assert_true(food_joined.contains("Farm"), "food HUD tooltip lists Farm passive row")
	assert_true(food_joined.contains("2/4 slots"), "food HUD tooltip shows Field slots")
	assert_true(food_joined.contains("×1.50"), "food HUD tooltip shows Field multiplier")
	var gold_lines: Array[String] = PassiveIncomeRules.format_hud_passive_lines(breakdown, &"gold")
	var gold_joined: String = "\n".join(gold_lines)
	assert_true(gold_joined.contains("Market"), "gold HUD tooltip lists Market row")
	assert_true(gold_joined.contains("Sunstone"), "gold HUD tooltip lists Relic row")
	var passive_rows: Array[Dictionary] = parity.get("passive_rows", [] as Array[Dictionary]) as Array[Dictionary]
	var categories: Dictionary = {}
	for row: Dictionary in passive_rows:
		categories[row.get("category", &"")] = true
	assert_true(categories.has(&"market"), "market row classed")
	assert_true(categories.has(&"relic"), "relic row classed")
	assert_true(categories.has(&"site"), "site row classed")
	var site_row: Dictionary = {}
	for row: Dictionary in breakdown.get("rows", []) as Array:
		if (row as Dictionary).get("source_kind") == PassiveIncomeRules.SOURCE_KIND_SITE:
			site_row = row as Dictionary
			break
	if not site_row.is_empty():
		var site_kind: StringName = site_row.get("resource_kind", &"gold") as StringName
		var site_lines: Array[String] = PassiveIncomeRules.format_hud_passive_lines(breakdown, site_kind)
		var site_name: String = str(site_row.get("name", ""))
		assert_true(
			"\n".join(site_lines).contains(site_name),
			"site passive row appears in %s HUD tooltip" % String(site_kind)
		)
	var skill_result: Dictionary = world.request_hero_skill(1, &"ability.warhorse")
	assert_true(bool(skill_result.get("ok", false)), "hero skill started cooldown")
	var skills: Array[Dictionary] = world.get_hero_skills(1)
	var warhorse: Dictionary = {}
	for entry: Dictionary in skills:
		if entry.get("ability_id") == &"ability.warhorse":
			warhorse = entry
			break
	assert_false(warhorse.is_empty(), "Warhorse row present")
	if warhorse.is_empty():
		return
	var remaining: float = float(warhorse.get("cooldown_remaining", 0.0))
	assert_greater(remaining, 0.0, "server cooldown active")
	var skill_parity: Dictionary = HudParityRules.build_snapshot(world, 1)
	var skill_rows: Array[Dictionary] = skill_parity.get("hero_skills", [] as Array[Dictionary]) as Array[Dictionary]
	var parity_warhorse: Dictionary = {}
	for row: Dictionary in skill_rows:
		if row.get("ability_id") == &"ability.warhorse":
			parity_warhorse = row
			break
	assert_false(parity_warhorse.is_empty(), "parity skill row present")
	assert_almost_eq(
		float(parity_warhorse.get("cooldown_remaining", -1.0)), remaining, 0.0001,
		"HUD parity cooldown equals server cooldown"
	)
	assert_eq(
		parity_warhorse.get("badge"), HudParityRules.skill_badge_text(remaining),
		"cooldown badge matches remaining seconds"
	)
	var hero_view: RefCounted = HUD_HERO_VIEW_SCRIPT.new(null)
	var tile: Dictionary = hero_view.call("_build_hero_skill_tile", warhorse, false)
	assert_true(bool(tile.get("disabled", false)), "cooldown tile disabled")
	assert_eq(tile.get("badge"), parity_warhorse.get("badge"), "HUD tile badge matches parity")
	assert_true(str(tile.get("state_text", "")).contains("On cooldown"), "tile shows cooldown state")
	assert_almost_eq(
		float(tile.get("progress", -1.0)), -1.0, 0.0001,
		"cooldown tile progress slot unchanged"
	)


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
