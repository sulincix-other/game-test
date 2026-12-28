extends "res://tests/framework/test_case.gd"
## Integration tests for enemy log/feedback visibility filtering on the real
## SkirmishMatch + SkirmishWorld composition:
## - enemy building completion / unit training never show a toast or log entry,
## - own completions/training keep showing and logging as before,
## - enemy-only EventBus combat events never enter the local combat log,
## - events involving the local player's units (enemy hitting us, our losses)
##   still appear, and global world events stay visible.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 4242, &"duel", {})
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish_match.tscn must load")
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	match_scene.get_camera_rig().edge_pan_enabled = false
	await wait_physics_frames(6)
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	return match_scene


func _first_building(world: Variant, player_id: int, building_id: StringName = &"") -> Variant:
	for building: Variant in world.call("get_buildings", player_id):
		if building == null or not is_instance_valid(building):
			continue
		if building_id == &"":
			return building
		var definition: Variant = building.call("get_definition")
		if definition != null and StringName(str(definition.get("building_id"))) == building_id:
			return building
	return null


func _first_unit(world: Variant, player_id: int, skip_id: int = 0) -> Variant:
	for unit: Variant in world.call("get_units", player_id):
		if unit == null or not is_instance_valid(unit):
			continue
		if skip_id > 0 and int(unit.get("entity_id")) == skip_id:
			continue
		return unit
	return null


func _log_text(hud: SkirmishHud) -> String:
	return "\n".join(hud.get_combat_log_entry_texts())


func _log_has(hud: SkirmishHud, needle: String) -> bool:
	for text: String in hud.get_combat_log_entry_texts():
		if text.contains(needle):
			return true
	return false


func _clear_log(match_scene: SkirmishMatch) -> void:
	var provider: CombatLogProvider = match_scene._combat_log_provider
	assert_not_null(provider, "combat log provider exists")
	if provider != null:
		provider.clear()
	match_scene._sync_combat_log()


func test_enemy_completion_and_training_never_toast_or_log() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var own_tc: Variant = _first_building(world, PLAYER, &"building.town_center")
	var enemy_tc: Variant = _first_building(world, ENEMY)
	var own_unit: Variant = _first_unit(world, PLAYER)
	var enemy_unit: Variant = _first_unit(world, ENEMY)
	assert_not_null(own_tc, "local Town Center exists")
	assert_not_null(enemy_tc, "enemy building exists")
	assert_not_null(own_unit, "local unit exists")
	assert_not_null(enemy_unit, "enemy unit exists")
	if own_tc == null or enemy_tc == null or own_unit == null or enemy_unit == null:
		return
	var enemy_building_name: String = str(enemy_tc.call("get_display_name"))
	var enemy_unit_name: String = str(enemy_unit.call("get_display_name"))
	var own_unit_name: String = str(own_unit.call("get_display_name"))
	_clear_log(match_scene)
	hud.show_feedback("", false)
	# Enemy building completion and unit training stay silent.
	match_scene._on_world_building_completed(enemy_tc)
	assert_false(hud.get_feedback_text().contains("%s completed." % enemy_building_name), "enemy completion shows no toast (%s)" % hud.get_feedback_text())
	assert_false(_log_has(hud, "%s completed." % enemy_building_name), "enemy completion is not logged (%s)" % _log_text(hud))
	match_scene._on_world_unit_trained(enemy_unit)
	assert_false(hud.get_feedback_text().contains("%s trained." % enemy_unit_name), "enemy training shows no toast (%s)" % hud.get_feedback_text())
	assert_false(_log_has(hud, "%s trained." % enemy_unit_name), "enemy training is not logged (%s)" % _log_text(hud))
	assert_false(_log_has(hud, "completed.") or _log_has(hud, "trained."), "no enemy completion/training lines entered the log")
	# Own completion and training keep their toast + log behavior.
	match_scene._on_world_building_completed(own_tc)
	assert_true(hud.get_feedback_text().contains("Town Center completed."), "own completion toast still shows (%s)" % hud.get_feedback_text())
	assert_true(_log_has(hud, "Town Center completed."), "own completion still logged")
	hud.show_feedback("", false)
	match_scene._on_world_unit_trained(own_unit)
	assert_true(hud.get_feedback_text().contains("%s trained." % own_unit_name), "own training toast still shows (%s)" % hud.get_feedback_text())
	assert_true(_log_has(hud, "%s trained." % own_unit_name), "own training still logged")
	# Freed/null payloads never toast and never crash.
	hud.show_feedback("", false)
	match_scene._on_world_building_completed(null)
	match_scene._on_world_unit_trained(null)
	assert_false(hud.get_feedback_text().contains("completed.") or hud.get_feedback_text().contains("trained."), "null payloads stay silent")


func test_event_bus_combat_events_are_filtered_by_owner() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var provider: CombatLogProvider = match_scene._combat_log_provider
	assert_not_null(provider, "provider exists")
	if provider == null:
		return
	assert_eq(provider.get_local_player_id(), PLAYER, "match configures the local player id on the provider")
	assert_true(provider.has_entity_owner_resolver(), "match configures the entity owner resolver")
	var own_tc: Variant = _first_building(world, PLAYER, &"building.town_center")
	var enemy_tc: Variant = _first_building(world, ENEMY)
	var own_unit: Variant = _first_unit(world, PLAYER)
	var enemy_unit: Variant = _first_unit(world, ENEMY)
	var enemy_attacker: Variant = _first_unit(world, ENEMY, int(enemy_unit.get("entity_id")) if enemy_unit != null else 0)
	if enemy_attacker == null:
		enemy_attacker = enemy_unit
	assert_not_null(own_tc, "local Town Center exists")
	assert_not_null(enemy_tc, "enemy building exists")
	assert_not_null(own_unit, "local unit exists")
	assert_not_null(enemy_unit, "enemy unit exists")
	assert_not_null(enemy_attacker, "second enemy unit exists")
	if own_tc == null or enemy_tc == null or own_unit == null or enemy_unit == null or enemy_attacker == null:
		return
	var own_id: int = int(own_unit.get("entity_id"))
	var enemy_id: int = int(enemy_unit.get("entity_id"))
	var enemy_b_id: int = int(enemy_attacker.get("entity_id"))
	var enemy_tc_id: int = int(enemy_tc.get("entity_id"))
	var enemy_name: String = str(enemy_unit.call("get_display_name"))
	_clear_log(match_scene)
	# Enemy vs enemy combat hit, enemy death, enemy ability cast: excluded.
	EventBus.publish(&"combat_hit", {
		"attacker_id": enemy_id, "target_id": enemy_b_id, "damage": 12.5,
		"target_owner_player_id": ENEMY, "target_kind": &"unit",
	})
	EventBus.publish(&"combat_hit", {
		"attacker_id": enemy_id, "target_id": enemy_tc_id, "damage": 4.0,
		"target_owner_player_id": ENEMY, "target_kind": &"building",
	})
	EventBus.publish(&"unit_died", {"entity_id": enemy_b_id, "owner_player_id": ENEMY, "kind": &"unit"})
	EventBus.publish(&"ability_cast", {"caster_id": enemy_id, "ability_id": &"ability.fireball", "target_id": enemy_b_id})
	EventBus.publish(&"unit_trained", {"player_id": ENEMY, "unit_id": &"unit.spearman", "entity_id": enemy_id})
	EventBus.publish(&"building_completed", {"player_id": ENEMY, "building_id": &"building.barracks", "entity_id": enemy_tc_id})
	match_scene._sync_combat_log()
	assert_eq(hud.get_combat_log_entry_texts().size(), 0, "enemy-only EventBus events never reach the HUD log (%s)" % _log_text(hud))
	# Enemy hits our unit (owner field): included.
	EventBus.publish(&"combat_hit", {
		"attacker_id": enemy_id, "target_id": own_id, "damage": 7.5,
		"target_owner_player_id": PLAYER, "target_kind": &"unit",
	})
	match_scene._sync_combat_log()
	assert_true(_log_has(hud, "hits Entity %d" % own_id), "enemy hitting our unit is logged (%s)" % _log_text(hud))
	assert_false(_log_has(hud, "hits Entity %d" % enemy_b_id), "enemy-vs-enemy hits stay hidden")
	# Enemy hits our unit through the owner resolver only (ability payload):
	EventBus.publish(&"combat_hit", {"attacker_id": enemy_id, "target_id": own_id, "damage": 9.5})
	match_scene._sync_combat_log()
	assert_true(_log_has(hud, "for 9.5 damage"), "resolver-only local hit is logged (%s)" % _log_text(hud))
	# Our unit dying stays visible; an enemy dying stays hidden.
	EventBus.publish(&"unit_died", {"entity_id": own_id, "owner_player_id": PLAYER, "kind": &"unit"})
	EventBus.publish(&"unit_died", {"entity_id": enemy_b_id, "owner_player_id": ENEMY, "kind": &"unit"})
	match_scene._sync_combat_log()
	assert_true(_log_has(hud, "Entity %d" % own_id) and _log_has(hud, "was lost"), "own unit loss is logged (%s)" % _log_text(hud))
	assert_false(_log_has(hud, "Entity %d" % enemy_b_id), "enemy unit loss is not logged (%s)" % _log_text(hud))
	# Unknown entity ids never match the local player.
	EventBus.publish(&"combat_hit", {"attacker_id": 999001, "target_id": 999002, "damage": 1.0})
	match_scene._sync_combat_log()
	assert_false(_log_has(hud, "999001"), "unknown entity hits are excluded")
	# Own events with a local player_id field are logged without the resolver.
	EventBus.publish(&"unit_trained", {"player_id": PLAYER, "unit_id": &"unit.militia", "entity_id": 999003})
	match_scene._sync_combat_log()
	assert_true(_log_has(hud, "Player %d trained unit.militia" % PLAYER), "own unit_trained event is logged (%s)" % _log_text(hud))
	# Global world events stay visible.
	EventBus.publish(&"weather_changed", {"weather_id": &"weather.rain", "season": &"autumn", "modifiers": {}})
	EventBus.publish(&"map_event_started", {"event_id": &"event_bandit_raid", "kind": &"raid", "position": Vector3(1.0, 0.0, 2.0)})
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	assert_true(_log_has(hud, "weather.rain"), "weather stays visible (%s)" % _log_text(hud))
	assert_true(_log_has(hud, "event_bandit_raid"), "map event stays visible (%s)" % _log_text(hud))
	assert_false(enemy_name.is_empty(), "enemy unit display name available")


func test_world_feedback_signal_filters_enemy_player_messages() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	_clear_log(match_scene)
	hud.show_feedback("", false)
	world.emit_signal(&"feedback", ENEMY, "Enemy Spearman trained.", false)
	assert_false(hud.get_feedback_text().contains("Enemy Spearman trained."), "enemy feedback never reaches the toast (%s)" % hud.get_feedback_text())
	assert_false(_log_has(hud, "Enemy Spearman trained."), "enemy feedback never reaches the log")
	world.emit_signal(&"feedback", 0, "World notice.", false)
	assert_true(hud.get_feedback_text().contains("World notice."), "ownerless world notice still shows (%s)" % hud.get_feedback_text())
	world.emit_signal(&"feedback", PLAYER, "Own notice.", false)
	assert_true(hud.get_feedback_text().contains("Own notice."), "local feedback shows (%s)" % hud.get_feedback_text())
	assert_true(_log_has(hud, "Own notice."), "local feedback is logged")
