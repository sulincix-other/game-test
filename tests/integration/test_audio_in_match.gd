extends "res://tests/framework/test_case.gd"
## Headless integration: the audio layer lives inside a real SkirmishMatch.
## Verifies the AudioCueService owns MusicDirector + AmbienceDirector children
## on the right buses, match start state, pause-menu ducking/freezing, live
## world-signal cues/stings, result handling, detach cleanup and no leaked
## players after the match scene is freed.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1


func after_each() -> void:
	GameSettings.set_value(&"master_volume", 100)
	GameSettings.set_value(&"music_volume", 100)
	GameSettings.set_value(&"sfx_volume", 100)
	GameSettings.apply_to_engine()
	AudioSettingsApplier.reset_buses()
	AudioCueService.clear_stream_cache()
	MusicDirector.clear_stream_cache()
	AmbienceDirector.clear_stream_cache()
	ProceduralAudioSynth.clear_tables()
	EventBus.reset()


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	await wait_physics_frames(4)
	return match_scene


func _audio_service(match_scene: SkirmishMatch) -> AudioCueService:
	return match_scene.get_node_or_null("AudioCueService") as AudioCueService


func _count_players(node: Node) -> int:
	if not is_instance_valid(node):
		return 0
	var count: int = 0
	for child: Node in node.get_children():
		if child is AudioStreamPlayer:
			count += 1
		count += _count_players(child)
	return count


func test_match_audio_wiring_and_initial_state() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var service: AudioCueService = _audio_service(match_scene)
	assert_not_null(service, "SkirmishMatch hosts an AudioCueService")
	if service == null:
		return
	assert_true(service.has_directors(), "audio directors exist inside the match")
	var music: MusicDirector = service.get_music_director()
	var ambience: AmbienceDirector = service.get_ambience_director()
	assert_not_null(music)
	assert_not_null(ambience)
	assert_eq(music.get_parent(), service, "MusicDirector is a child of AudioCueService")
	assert_eq(ambience.get_parent(), service, "AmbienceDirector is a child of AudioCueService")
	assert_eq(service.get_node_or_null("MusicDirector"), music)
	assert_eq(service.get_node_or_null("AmbienceDirector"), ambience)
	assert_true(service.is_auto_processing(), "match enables audio auto-processing")
	assert_eq(music.get_mode(), MusicDirector.Mode.MATCH, "match starts in match music mode")
	assert_false(music.is_paused())
	assert_eq(music.get_mode_name(), "match")
	assert_eq(music.get_bus_name(), MusicDirector.BUS_MUSIC)
	assert_eq(ambience.get_bus_name(), AmbienceDirector.BUS_AMBIENCE)
	# Beds: calm + combat layers both playing, combat silent; ambience beds on SFX.
	var calm_player: AudioStreamPlayer = music.get_layer_player(&"calm")
	var combat_player: AudioStreamPlayer = music.get_layer_player(&"combat")
	assert_true(calm_player.playing, "calm bed plays during the match")
	assert_true(combat_player.playing, "combat bed is pre-rolled for seamless crossfades")
	assert_almost_eq(combat_player.volume_db, ProceduralAudioSynth.SILENCE_DB, 0.001, "combat layer starts silent")
	assert_almost_eq(music.get_combat_mix(), 0.0, 0.0001)
	assert_eq(calm_player.stream, MusicDirector.get_stream(MusicDirector.TRACK_CALM))
	assert_eq(combat_player.stream, MusicDirector.get_stream(MusicDirector.TRACK_COMBAT))
	for layer: StringName in [&"menu", &"calm", &"combat", &"sting"]:
		var player: AudioStreamPlayer = music.get_layer_player(layer)
		assert_eq(player.bus, &"Music", "%s player routed to Music bus" % String(layer))
	assert_true(ambience.is_active(), "ambience runs during the match")
	assert_almost_eq(ambience.get_target(AmbienceDirector.BED_WIND), 1.0, 0.0001, "wind is always on outdoors")
	var wind_player: AudioStreamPlayer = ambience.get_player(AmbienceDirector.BED_WIND)
	assert_not_null(wind_player)
	assert_eq(wind_player.bus, &"SFX", "ambience beds are routed to SFX")
	assert_true(wind_player.playing)
	assert_true(ambience.get_level(AmbienceDirector.BED_WIND) > 0.0, "wind fades in from match start")
	for bed_id: StringName in AmbienceDirector.BED_IDS:
		var bed_player: AudioStreamPlayer = ambience.get_player(bed_id)
		assert_eq(bed_player.bus, &"SFX", "%s bed routed to SFX" % String(bed_id))
	# World-derived ambience targets: starting settlement (town center) -> fire bed.
	var world: Variant = match_scene.get_world()
	var own_buildings: Array = world.call("get_buildings", PLAYER) as Array
	assert_true(own_buildings.size() >= 1, "skirmish match starts with an owned building")
	assert_greater(service.get_campfire_level(), 0.0, "owned buildings raise the campfire bed target")
	assert_almost_eq(ambience.get_target(AmbienceDirector.BED_FIRE), service.get_campfire_level(), 0.0001)
	assert_almost_eq(ambience.get_target(AmbienceDirector.BED_WATER), service.get_water_level(), 0.0001)
	# Buses exist and send to Master; match pools stay bounded.
	var music_index: int = AudioServer.get_bus_index(&"Music")
	var sfx_index: int = AudioServer.get_bus_index(&"SFX")
	assert_eq(AudioServer.get_bus_send(music_index), &"Master")
	assert_eq(AudioServer.get_bus_send(sfx_index), &"Master")
	assert_greater(float(_count_players(match_scene)), 0.0, "players are owned by the match subtree")
	assert_eq(_count_players(match_scene), _count_players(service), "audio players live under AudioCueService")


func test_pause_menu_freezes_and_ducks_audio_then_resumes() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var service: AudioCueService = _audio_service(match_scene)
	assert_not_null(service)
	if service == null:
		return
	var music: MusicDirector = service.get_music_director()
	var ambience: AmbienceDirector = service.get_ambience_director()
	assert_true(service.is_auto_processing())
	match_scene.open_pause_menu()
	await wait_physics_frames(2)
	assert_true(match_scene.is_menu_paused(), "pause menu opens")
	assert_false(service.is_auto_processing(), "pause menu freezes service auto-process")
	assert_true(music.is_paused(), "pause menu pauses the music director")
	assert_almost_eq(music.get_bed_gain(), MusicDirector.PAUSE_DUCK_GAIN, 0.0001, "music beds duck while paused")
	assert_almost_eq(ambience.get_duck_gain(), AmbienceDirector.PAUSE_DUCK_GAIN, 0.0001, "ambience ducks while paused")
	assert_true(music.is_paused() and ambience.is_paused())
	var frozen_clock: float = service.get_clock()
	var frozen_music_clock: float = music.get_clock()
	await wait_physics_frames(3)
	assert_almost_eq(service.get_clock(), frozen_clock, 0.0001, "service clock freezes while paused")
	assert_almost_eq(music.get_clock(), frozen_music_clock, 0.0001, "music clock freezes while paused")
	match_scene.close_pause_menu()
	await wait_physics_frames(2)
	assert_false(match_scene.is_menu_paused())
	assert_true(service.is_auto_processing(), "closing the pause menu resumes auto-process")
	assert_false(music.is_paused(), "music pause duck releases")
	assert_false(ambience.is_paused())
	service.advance(MusicDirector.PAUSE_DUCK_FADE_SECONDS + 0.2)
	assert_almost_eq(music.get_bed_gain(), 1.0, 0.0001, "music returns to full level after resume")
	assert_almost_eq(ambience.get_duck_gain(), 1.0, 0.0001, "ambience returns to full level after resume")
	# Settings survive a pause: muting the Music bus silences the beds immediately.
	GameSettings.set_value(&"music_volume", 0)
	GameSettings.apply_to_engine()
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Music")), "music slider 0 mutes match music")
	GameSettings.set_value(&"music_volume", 100)
	GameSettings.apply_to_engine()
	assert_false(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Music")))


func test_world_signals_drive_cues_sting_and_result_in_match() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var service: AudioCueService = _audio_service(match_scene)
	assert_not_null(service)
	if service == null:
		return
	var world: Variant = match_scene.get_world()
	var music: MusicDirector = service.get_music_director()
	# Age-up fanfare from the authoritative world signal.
	world.emit_signal(&"age_advanced", PLAYER, &"age.settlement", &"age.fortress")
	assert_eq(service.get_played_count(AudioCueService.CUE_AGE_ADVANCED), 1)
	assert_eq(music.get_active_sting(), MusicDirector.TRACK_AGE_UP, "age-up plays the fanfare")
	service.advance(4.0)
	assert_eq(music.get_active_sting(), &"", "fanfare never loops")
	# Research jingle.
	world.emit_signal(&"research_completed", PLAYER, &"tech.masonry")
	assert_eq(service.get_played_count(AudioCueService.CUE_RESEARCH_COMPLETED), 1)
	assert_eq(music.get_active_sting(), MusicDirector.TRACK_RESEARCH)
	service.advance(2.0)
	# Building completion + feedback deny from the live world.
	var own_buildings: Array = world.call("get_buildings", PLAYER) as Array
	if own_buildings.size() > 0:
		world.emit_signal(&"building_completed", own_buildings[0])
	assert_eq(service.get_played_count(AudioCueService.CUE_BUILDING_COMPLETED), 1)
	world.emit_signal(&"feedback", PLAYER, "Not enough wood.", true)
	assert_eq(service.get_played_count(AudioCueService.CUE_UI_DENY), 1)
	# Combat topic crossfades the combat layer in; quiet period fades it out.
	EventBus.publish(&"unit_died", {"position": Vector3.ZERO})
	service.advance(MusicDirector.COMBAT_FADE_IN_SECONDS + 0.1)
	assert_almost_eq(music.get_combat_mix(), 1.0, 0.001, "combat layer crossfades in on combat cues")
	assert_greater(music.get_combat_gain(), 0.3)
	service.advance(MusicDirector.COMBAT_HOLD_SECONDS + MusicDirector.COMBAT_FADE_OUT_SECONDS + 0.5)
	assert_almost_eq(music.get_combat_mix(), 0.0, 0.001, "combat layer fades back out after the quiet period")
	# Result: victory sting, beds stopped, result state, no repeat on second signal.
	world.emit_signal(&"match_ended", PLAYER)
	assert_true(service.is_result_handled())
	assert_eq(service.get_played_count(AudioCueService.CUE_VICTORY), 1)
	assert_eq(music.get_mode(), MusicDirector.Mode.RESULT)
	assert_eq(music.get_active_sting(), MusicDirector.TRACK_VICTORY)
	assert_false((music.get_layer_player(&"calm") as AudioStreamPlayer).playing, "match beds stop for the result sting")
	assert_false((music.get_layer_player(&"combat") as AudioStreamPlayer).playing)
	world.emit_signal(&"match_ended", 2)
	assert_eq(service.get_played_count(AudioCueService.CUE_DEFEAT), 0, "first result signal wins")
	assert_eq(music.get_active_sting(), MusicDirector.TRACK_VICTORY)


func test_detach_stops_audio_and_match_free_leaks_no_players() -> void:
	var players_before: int = _count_players(get_scene_tree().root)
	var match_scene: SkirmishMatch = await _spawn_match()
	var service: AudioCueService = _audio_service(match_scene)
	assert_not_null(service)
	if service == null:
		return
	var music: MusicDirector = service.get_music_director()
	var ambience: AmbienceDirector = service.get_ambience_director()
	var world: Variant = match_scene.get_world()
	var age_listeners_before: int = (world.get_signal_connection_list(&"age_advanced") as Array).size()
	assert_greater(float(_count_players(match_scene)), 0.0)
	service.detach()
	assert_eq(music.get_mode(), MusicDirector.Mode.SILENT, "detach stops music")
	assert_false(ambience.is_active(), "detach stops ambience")
	var age_listeners_after: int = (world.get_signal_connection_list(&"age_advanced") as Array).size()
	assert_eq(age_listeners_after, age_listeners_before - 1, "detach drops the service's world connections")
	var played_before: int = service.get_played_count()
	world.emit_signal(&"research_completed", PLAYER, &"tech.after_detach")
	EventBus.publish(&"combat_hit", {"damage": 1.0})
	assert_eq(service.get_played_count(), played_before, "detached service ignores world/event input")
	service.attach()
	assert_eq((world.get_signal_connection_list(&"age_advanced") as Array).size(), age_listeners_after, "re-attach does not duplicate world connections")
	# Freeing the whole match releases every audio player (no leaks).
	var weak_match: WeakRef = weakref(match_scene)
	var weak_service: WeakRef = weakref(service)
	var weak_player: WeakRef = weakref(music.get_layer_player(&"menu"))
	match_scene.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_null(weak_match.get_ref(), "match scene is freed")
	assert_null(weak_service.get_ref(), "AudioCueService is freed with the match")
	assert_null(weak_player.get_ref(), "Music player is freed with the match")
	assert_eq(_count_players(get_scene_tree().root), players_before, "no AudioStreamPlayer leaks after freeing the match")


func test_menu_music_controller_in_a_menu_node() -> void:
	var players_before: int = _count_players(get_scene_tree().root)
	var holder := Node.new()
	holder.name = "MenuHolder"
	add_root_node(holder)
	var controller := MenuMusicController.new()
	controller.name = MenuMusicController.NODE_NAME
	holder.add_child(controller)
	assert_true(controller.is_playing_menu_music(), "controller starts the menu theme")
	var director: MusicDirector = controller.get_music_director()
	assert_not_null(director)
	assert_eq(director.get_mode(), MusicDirector.Mode.MENU)
	assert_true(director.is_auto_processing())
	assert_eq(director.get_bus_name(), &"Music")
	var menu_player: AudioStreamPlayer = director.get_layer_player(&"menu")
	assert_true(menu_player.playing)
	assert_eq(menu_player.bus, &"Music")
	assert_eq(menu_player.stream, MusicDirector.get_stream(MusicDirector.TRACK_MENU))
	var clock_before: float = director.get_clock()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_greater(director.get_clock(), clock_before + 0.0, "menu theme advances with the scene tree")
	var weak_controller: WeakRef = weakref(controller)
	var weak_director: WeakRef = weakref(director)
	var weak_player: WeakRef = weakref(menu_player)
	holder.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_null(weak_controller.get_ref())
	assert_null(weak_director.get_ref())
	assert_null(weak_player.get_ref())
	assert_eq(_count_players(get_scene_tree().root), players_before, "menu theme leaves no leaked players")
