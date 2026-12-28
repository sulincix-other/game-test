extends "res://tests/framework/test_case.gd"
## Event -> cue matrix audit: mapping completeness, generator/stream/voice
## availability, orphan detection, rate limiting under bursts, world signal
## hooks for every key gameplay event, and result/rematch reset semantics.

const REQUIRED_MATRIX_KEYS: Array[StringName] = [
	&"selection", &"order_ack", &"building_placed", &"building_completed", &"building_destroyed",
	&"unit_trained", &"research_started", &"research_completed", &"age_advance_started",
	&"age_advanced", &"attack_hit", &"unit_died", &"wall_breached", &"gate_changed",
	&"site_captured", &"hero_skill", &"hero_mount", &"hero_recall", &"hero_level_up",
	&"feedback_error", &"ui_click", &"match_victory", &"match_defeat",
]

var _services: Array[AudioCueService] = []


func after_each() -> void:
	for service: AudioCueService in _services:
		if is_instance_valid(service):
			service.detach()
			if not service.is_inside_tree():
				service.free()
	_services.clear()
	AudioCueCatalog.set_sampled_assets_enabled(true)
	AudioCueService.clear_stream_cache()
	MusicDirector.clear_stream_cache()
	AmbienceDirector.clear_stream_cache()
	ProceduralAudioSynth.clear_tables()
	EventBus.reset()


func _make_service(in_tree: bool = true) -> AudioCueService:
	var service := AudioCueService.new()
	_services.append(service)
	if in_tree:
		add_root_node(service)
	return service


func test_matrix_mapping_completeness_and_no_orphans() -> void:
	assert_eq(AudioCueService.TOPIC_TO_CUE.size(), AudioCueService.SUBSCRIBED_TOPICS.size())
	assert_eq(AudioCueService.TOPIC_TO_CUE.size(), AudioCueService.get_known_cue_ids().size(), "one cue id per topic")
	for key: StringName in REQUIRED_MATRIX_KEYS:
		assert_true(AudioCueService.EVENT_MATRIX.has(key), "matrix covers key event %s" % String(key))
		var cue_id: StringName = AudioCueService.EVENT_MATRIX.get(key, &"") as StringName
		assert_true(AudioCueService.get_known_cue_ids().has(cue_id), "%s maps to a known cue" % String(key))
		var definition: Dictionary = AudioCueService.get_cue_definition(cue_id)
		assert_false(definition.is_empty(), "%s has a generator definition" % String(cue_id))
		var topic: StringName = definition.get("topic", &"") as StringName
		assert_eq(AudioCueService.get_cue_id_for_topic(topic), cue_id, "%s round-trips through its topic" % String(cue_id))
		assert_true(AudioCueService.SUBSCRIBED_TOPICS.has(topic), "%s topic is subscribed" % String(cue_id))
	for topic: StringName in AudioCueService.SUBSCRIBED_TOPICS:
		var cue_id: StringName = AudioCueService.get_cue_id_for_topic(topic)
		assert_true(cue_id != &"", "subscribed topic %s maps to a cue" % String(topic))
		assert_eq(AudioCueService.TOPIC_TO_CUE.get(topic, &""), cue_id)
		var definition: Dictionary = AudioCueService.get_cue_definition(cue_id)
		assert_eq(definition.get("topic", &""), topic, "definition of %s points back to topic" % String(cue_id))
		assert_true(definition.has("waveform") and definition.has("frequency") and definition.has("duration"))
		assert_true(float(definition.get("rate_limit", 0.0)) >= 0.0)
	for raw_cue: Variant in AudioCueService.TOPIC_TO_CUE.values():
		assert_true(AudioCueService.EVENT_MATRIX.values().has(raw_cue) or AudioCueService.get_known_cue_ids().has(raw_cue as StringName), "cue %s is reachable" % String(raw_cue))
	# Every cue has a sampled WAV asset (with synth fallback) and plays on a valid voice.
	var service: AudioCueService = _make_service()
	for cue_id: StringName in AudioCueService.get_known_cue_ids():
		var asset_path: String = AudioCueCatalog.get_cue_asset_path(cue_id)
		assert_false(asset_path.is_empty(), "%s has a sampled asset path" % String(cue_id))
		assert_true(ResourceLoader.exists(asset_path), "%s asset exists" % String(cue_id))
		var raw_stream: AudioStream = service.get_stream(cue_id)
		assert_true(raw_stream is AudioStreamWAV, "stream generated/loaded for %s" % String(cue_id))
		var stream: AudioStreamWAV = raw_stream as AudioStreamWAV
		assert_not_null(stream, "stream generated/loaded for %s" % String(cue_id))
		if stream != null:
			assert_eq(stream.resource_path, asset_path, "%s stream is the sampled WAV" % String(cue_id))
			assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_DISABLED, "%s never loops" % String(cue_id))
			assert_true(stream.data.size() >= 2, "%s has PCM bytes" % String(cue_id))
			var metrics: Dictionary = ProceduralAudioSynth.measure_stream(stream)
			assert_greater(float(metrics["rms"]), 0.005, "%s is audible" % String(cue_id))
		assert_true(service.play_cue(cue_id), "%s plays" % String(cue_id))
		var entry: Dictionary = service.get_history().back()
		assert_eq(entry.get("cue_id", &""), cue_id)
		var voice_index: int = int(entry.get("voice", -1))
		assert_true(voice_index >= 0 and voice_index < AudioCueService.POOL_SIZE, "%s uses a pooled voice" % String(cue_id))
		var voice: AudioStreamPlayer = service.get_voice(voice_index)
		assert_not_null(voice, "%s has a non-null player" % String(cue_id))
		if voice != null:
			assert_eq(voice.stream, stream, "%s voice carries its stream" % String(cue_id))
	assert_not_null(service.get_positional_pool(), "positional pool exists alongside the 2D voices")


func test_rate_limiting_prevents_spam_and_pool_stays_bounded() -> void:
	var service: AudioCueService = _make_service()
	assert_true(service.play_selection_changed(), "first selection cue plays")
	for _index: int in range(12):
		assert_false(service.play_selection_changed(), "rapid selection changes are suppressed")
	assert_eq(service.get_played_count(AudioCueService.CUE_UNIT_SELECTED), 1)
	assert_eq(service.get_suppressed_count(AudioCueService.CUE_UNIT_SELECTED), 12)
	var cooldown: float = float(AudioCueService.get_cue_definition(AudioCueService.CUE_UNIT_SELECTED)["rate_limit"])
	assert_greater(cooldown, 0.0)
	service.advance(cooldown + 0.01)
	assert_true(service.play_selection_changed(), "selection cue returns after its cooldown")
	assert_eq(service.get_played_count(AudioCueService.CUE_UNIT_SELECTED), 2)
	# Order ack, UI click, UI deny, combat hit/death bursts.
	for _index: int in range(10):
		service.play_order_ack()
	assert_eq(service.get_played_count(AudioCueService.CUE_ORDER_ACK), 1, "order ack burst collapses to one cue")
	for _index: int in range(20):
		service.play_ui_click()
	assert_eq(service.get_played_count(AudioCueService.CUE_UI_CLICK), 1, "UI click burst collapses")
	assert_true(service.play_ui_deny())
	assert_false(service.play_ui_deny(), "deny cue throttled")
	service.advance(AudioCueService.DENY_COOLDOWN + 0.02)
	assert_true(service.play_ui_deny(), "deny returns after cooldown")
	for _index: int in range(25):
		EventBus.publish(&"combat_hit", {"damage": 4.0, "position": Vector3.ZERO})
	assert_eq(service.get_played_count(AudioCueService.CUE_COMBAT_HIT), 1, "combat hit burst collapses to one cue")
	assert_greater(float(service.get_suppressed_count(AudioCueService.CUE_COMBAT_HIT)), 0.0)
	for _index: int in range(15):
		EventBus.publish(&"unit_died", {"position": Vector3.ZERO})
	assert_eq(service.get_played_count(AudioCueService.CUE_UNIT_DIED), 1, "death burst collapses to one cue")
	assert_less_equal(float(service.get_voice_count()), float(AudioCueService.POOL_SIZE), "pool never grows past its cap")
	var combat_cooldown: float = float(AudioCueService.get_cue_definition(AudioCueService.CUE_COMBAT_HIT)["rate_limit"])
	for _index: int in range(20):
		service.advance(combat_cooldown + 0.01)
		EventBus.publish(&"combat_hit", {"damage": 4.0})
	assert_eq(service.get_played_count(AudioCueService.CUE_COMBAT_HIT), 21, "sustained spaced hits each play")
	assert_less_equal(float(service.get_active_voice_count()), float(AudioCueService.POOL_SIZE))


func test_world_event_hooks_cover_gameplay_events() -> void:
	var host := FakeAudioHost.new()
	host.name = "FakeMatrixHost"
	add_root_node(host)
	var world: FakeMatrixWorld = host.world
	world.set_team(1, 1)
	world.set_team(2, 2)
	var service := AudioCueService.new()
	service.name = "AudioCueService"
	_services.append(service)
	host.add_child(service)
	var music: MusicDirector = service.get_music_director()
	var camp := FakeMatrixEntity.new()
	camp.entity_id = 50
	camp.owner_player_id = 1
	camp.definition = {"building_id": &"building.campfire"}
	camp.position = Vector3(3.0, 0.0, 4.0)
	world.add_child(camp)
	world.entities[50] = camp
	world.buildings = [camp]
	world.hero = FakeMatrixEntity.new()
	world.hero.entity_id = 60
	world.hero.owner_player_id = 1
	world.hero.position = Vector3(1.0, 0.0, 2.0)
	world.add_child(world.hero)
	# Research + age start/complete.
	world.research_started.emit(2, &"tech.enemy")
	assert_eq(service.get_played_count(AudioCueService.CUE_RESEARCH_STARTED), 0, "enemy research start ignored")
	world.research_started.emit(1, &"tech.masonry")
	assert_eq(service.get_played_count(AudioCueService.CUE_RESEARCH_STARTED), 1)
	world.age_advance_started.emit(1, &"age.fortress")
	assert_eq(service.get_played_count(AudioCueService.CUE_AGE_STARTED), 1)
	world.research_completed.emit(1, &"tech.masonry")
	assert_eq(service.get_played_count(AudioCueService.CUE_RESEARCH_COMPLETED), 1)
	assert_eq(music.get_active_sting(), MusicDirector.TRACK_RESEARCH)
	service.advance(2.0)
	world.age_advanced.emit(1, &"age.outpost", &"age.fortress")
	assert_eq(service.get_played_count(AudioCueService.CUE_AGE_ADVANCED), 1)
	assert_eq(music.get_active_sting(), MusicDirector.TRACK_AGE_UP)
	service.advance(4.0)
	# Unit trained ownership filter + position.
	var unit := FakeMatrixEntity.new()
	unit.entity_id = 70
	unit.owner_player_id = 1
	unit.constructed = true
	unit.position = Vector3(6.0, 0.0, 7.0)
	world.add_child(unit)
	world.unit_trained.emit(unit)
	var enemy_unit := FakeMatrixEntity.new()
	enemy_unit.entity_id = 71
	enemy_unit.owner_player_id = 2
	enemy_unit.position = Vector3(20.0, 0.0, 20.0)
	world.add_child(enemy_unit)
	world.unit_trained.emit(enemy_unit)
	assert_eq(service.get_played_count(AudioCueService.CUE_UNIT_TRAINED), 1, "own trained unit plays the cue")
	var trained_entry: Dictionary = service.get_history().back()
	assert_eq(trained_entry.get("cue_id", &""), AudioCueService.CUE_UNIT_TRAINED)
	assert_almost_eq((trained_entry.get("position", Vector3.ZERO) as Vector3).x, 6.0, 0.001)
	# Gate transitions: opening ignored, open/closed for own gate only.
	var gate := FakeMatrixEntity.new()
	gate.entity_id = 80
	gate.owner_player_id = 1
	gate.position = Vector3(9.0, 0.0, 1.0)
	world.add_child(gate)
	world.entities[80] = gate
	world.gate_state_changed.emit(80, &"closed", &"opening")
	assert_eq(service.get_played_count(AudioCueService.CUE_GATE_CHANGED), 0, "transient gate opening is quiet")
	world.gate_state_changed.emit(80, &"opening", &"open")
	assert_eq(service.get_played_count(AudioCueService.CUE_GATE_CHANGED), 1)
	var gate_entry: Dictionary = service.get_history().back()
	assert_almost_eq((gate_entry.get("position", Vector3.ZERO) as Vector3).x, 9.0, 0.001)
	world.gate_state_changed.emit(80, &"open", &"closing")
	assert_eq(service.get_played_count(AudioCueService.CUE_GATE_CHANGED), 1)
	service.advance(0.4)
	world.gate_state_changed.emit(80, &"closing", &"closed")
	assert_eq(service.get_played_count(AudioCueService.CUE_GATE_CHANGED), 2)
	# Hero skill / mount / recall.
	world.hero_skill_used.emit({"player_id": 1, "ability_id": &"ability.warhorse", "origin": Vector3(2.0, 0.0, 3.0)})
	assert_eq(service.get_played_count(AudioCueService.CUE_HERO_SKILL), 1)
	world.hero_skill_used.emit({"player_id": 2, "ability_id": &"ability.warhorse"})
	assert_eq(service.get_played_count(AudioCueService.CUE_HERO_SKILL), 1, "enemy hero skill ignored")
	service.advance(MusicDirector.COMBAT_FADE_IN_SECONDS + 0.1)
	assert_greater(music.get_combat_mix(), 0.5, "hero skills drive combat music")
	world.hero_mount_changed.emit(1, true)
	assert_eq(service.get_played_count(AudioCueService.CUE_HERO_MOUNT), 1)
	world.hero_spawned.emit(1, world.hero)
	assert_eq(service.get_played_count(AudioCueService.CUE_HERO_RECALL), 1)
	# Building placed + destroyed via tracked building removal.
	var site := FakeMatrixEntity.new()
	site.entity_id = 90
	site.owner_player_id = 1
	site.constructed = false
	site.definition = {"building_id": &"building.barracks"}
	site.position = Vector3(11.0, 0.0, 5.0)
	world.add_child(site)
	world.entities[90] = site
	world.entity_spawned.emit(site)
	assert_eq(service.get_played_count(AudioCueService.CUE_BUILDING_PLACED), 1)
	world.buildings = [camp, site]
	service.advance(AudioCueService.STATE_POLL_INTERVAL + 0.05)
	world.entity_removed.emit(90)
	assert_eq(service.get_played_count(AudioCueService.CUE_BUILDING_DESTROYED), 1, "tracked building removal plays destruction cue")
	var destroyed_entry: Dictionary = service.get_history().back()
	assert_eq(destroyed_entry.get("cue_id", &""), AudioCueService.CUE_BUILDING_DESTROYED)
	assert_almost_eq((destroyed_entry.get("position", Vector3.ZERO) as Vector3).x, 11.0, 0.001)
	world.entity_removed.emit(999)
	assert_eq(service.get_played_count(AudioCueService.CUE_BUILDING_DESTROYED), 1, "unknown removal is not a building destruction")
	# Wall breach through the shared EventBus topic.
	EventBus.publish(&"wall_breached", {"entity_id": 80, "position": Vector3(9.0, 0.0, 1.0)})
	assert_eq(service.get_played_count(AudioCueService.CUE_WALL_BREACHED), 1)
	EventBus.publish(&"wall_breached", {"entity_id": 80, "position": Vector3(9.0, 0.0, 1.0)})
	assert_eq(service.get_played_count(AudioCueService.CUE_WALL_BREACHED), 1, "wall breach cue rate-limited")
	# Capture + feedback error throttle.
	world.capture_site_owner_changed.emit(&"site.a", 1, 1)
	assert_eq(service.get_played_count(AudioCueService.CUE_SITE_CAPTURED), 1)
	world.capture_site_owner_changed.emit(&"site.b", 2, 2)
	assert_eq(service.get_played_count(AudioCueService.CUE_SITE_CAPTURED), 1, "enemy capture ignored")
	world.feedback.emit(1, "Not enough wood.", true)
	world.feedback.emit(1, "Not enough stone.", true)
	assert_eq(service.get_played_count(AudioCueService.CUE_UI_DENY), 1, "feedback errors throttle to one deny cue")


func test_local_player_override_result_and_rematch_reset() -> void:
	var host := FakeAudioHost.new()
	host.name = "FakeSecondSeatHost"
	add_root_node(host)
	var world: FakeMatrixWorld = host.world
	world.set_team(1, 1)
	world.set_team(2, 2)
	var service := AudioCueService.new()
	service.name = "AudioCueService"
	_services.append(service)
	host.add_child(service)
	service.set_local_player_id(2)
	assert_eq(service.get_local_player_id(), 2)
	world.research_started.emit(1, &"tech.enemy")
	assert_eq(service.get_played_count(AudioCueService.CUE_RESEARCH_STARTED), 0, "seat 1 events ignored for local seat 2")
	world.research_started.emit(2, &"tech.masonry")
	assert_eq(service.get_played_count(AudioCueService.CUE_RESEARCH_STARTED), 1, "seat 2 events accepted")
	service.resolve_result(false)
	assert_true(service.is_result_handled())
	assert_eq(service.get_played_count(AudioCueService.CUE_DEFEAT), 1)
	var music: MusicDirector = service.get_music_director()
	assert_eq(music.get_mode(), MusicDirector.Mode.RESULT)
	assert_eq(music.get_active_sting(), MusicDirector.TRACK_DEFEAT)
	service.resolve_result(true)
	assert_eq(service.get_played_count(AudioCueService.CUE_VICTORY), 0, "first result wins")
	service.reset_for_new_match()
	assert_false(service.is_result_handled(), "rematch reset clears the resolved result")
	assert_eq(music.get_mode(), MusicDirector.Mode.MATCH, "rematch reset restarts match music")
	assert_true(service.get_ambience_director().is_active(), "rematch reset restarts ambience")
	service.resolve_result(true)
	assert_eq(service.get_played_count(AudioCueService.CUE_VICTORY), 1)
	assert_eq(music.get_active_sting(), MusicDirector.TRACK_VICTORY)


func test_ui_buttons_are_bound_and_emit_click_cue() -> void:
	var first_button := Button.new()
	first_button.name = "ExistingButton"
	first_button.text = "OK"
	add_root_node(first_button)
	var service: AudioCueService = _make_service()
	assert_true(service.get_bound_ui_button_count() >= 1, "existing buttons are bound on ready")
	first_button.pressed.emit()
	assert_eq(service.get_played_count(AudioCueService.CUE_UI_CLICK), 1, "UI button press plays the click cue")
	first_button.pressed.emit()
	assert_eq(service.get_played_count(AudioCueService.CUE_UI_CLICK), 1, "rapid UI button press is rate-limited")
	service.advance(0.05)
	var second_button := Button.new()
	second_button.name = "LateButton"
	second_button.text = "Late"
	add_root_node(second_button)
	assert_true(service.get_bound_ui_button_count() >= 2, "buttons added after ready are bound")
	second_button.pressed.emit()
	assert_eq(service.get_played_count(AudioCueService.CUE_UI_CLICK), 2, "new button press plays the click cue")
	service.detach()
	assert_eq(service.get_bound_ui_button_count(), 0, "detach unbinds UI buttons")
	service.advance(0.05)
	first_button.pressed.emit()
	second_button.pressed.emit()
	assert_eq(service.get_played_count(AudioCueService.CUE_UI_CLICK), 2, "detached service ignores button presses")


class FakeMatrixEntity:
	extends Node3D
	var entity_id: int = 0
	var owner_player_id: int = 1
	var definition: Dictionary = {}
	var constructed: bool = true

	func is_constructed() -> bool:
		return constructed


class FakeMatrixWorld:
	extends Node
	signal age_advanced(player_id: int, previous_age_id: StringName, new_age_id: StringName)
	signal age_advance_started(player_id: int, target_age_id: StringName)
	signal research_started(player_id: int, tech_id: StringName)
	signal research_completed(player_id: int, tech_id: StringName)
	signal building_completed(building: Variant)
	signal entity_spawned(entity: Variant)
	signal entity_removed(entity_id: int)
	signal unit_trained(unit: Variant)
	signal gate_state_changed(gate_entity_id: int, previous_state: StringName, new_state: StringName)
	signal hero_skill_used(payload: Dictionary)
	signal hero_mount_changed(player_id: int, mounted: bool)
	signal hero_spawned(player_id: int, hero: Variant)
	signal capture_site_owner_changed(site_id: StringName, owner_team: int, capturing_team: int)
	signal feedback(player_id: int, message: String, is_error: bool)
	signal match_ended(winner_player_id: int)
	signal hero_died(player_id: int, hero_id: StringName)
	signal player_eliminated(player_id: int)

	var buildings: Array = []
	var entities: Dictionary = {}
	var teams: Dictionary = {}
	var hero: FakeMatrixEntity = null
	var map_type: StringName = &"mainland"

	func add_building(entity: FakeMatrixEntity) -> void:
		buildings.append(entity)
		entities[entity.entity_id] = entity

	func set_team(player_id: int, team_id: int) -> void:
		teams[player_id] = team_id

	func get_buildings(_player_id: int) -> Array:
		return buildings

	func get_entity_by_id(entity_id: int) -> Variant:
		return entities.get(entity_id, null)

	func get_active_player_ids() -> Array[int]:
		var ids: Array[int] = []
		for key: Variant in teams.keys():
			ids.append(int(key))
		return ids

	func get_player_team(player_id: int) -> int:
		return int(teams.get(player_id, player_id))

	func get_hero_unit(_player_id: int) -> Variant:
		return hero

	func get_map_definition() -> Variant:
		return null


class FakeAudioHost:
	extends Node
	var world: FakeMatrixWorld = FakeMatrixWorld.new()

	func _init() -> void:
		world.name = "FakeMatrixWorld"
		add_child(world)

	func get_world() -> Variant:
		return world
