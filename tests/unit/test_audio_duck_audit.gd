extends "res://tests/framework/test_case.gd"
## Pause / result / menu duck audit: music + ambience duck, active SFX voices
## pause and resume cleanly, no stacked/overlapping music players, result
## stings release beds and ignore repeats, and live volume/mute settings apply
## to every bus without resetting player gains.

var _services: Array[AudioCueService] = []
var _holders: Array[Node] = []


func after_each() -> void:
	for service: AudioCueService in _services:
		if is_instance_valid(service):
			service.detach()
	_services.clear()
	for holder: Node in _holders:
		if is_instance_valid(holder) and holder.is_inside_tree():
			holder.queue_free()
	_holders.clear()
	GameSettings.set_value(&"master_volume", 100)
	GameSettings.set_value(&"music_volume", 100)
	GameSettings.set_value(&"sfx_volume", 100)
	GameSettings.apply_to_engine()
	AudioSettingsApplier.reset_buses()
	AudioCueCatalog.set_sampled_assets_enabled(true)
	AudioCueService.clear_stream_cache()
	MusicDirector.clear_stream_cache()
	AmbienceDirector.clear_stream_cache()
	ProceduralAudioSynth.clear_tables()
	EventBus.reset()


func _make_service() -> AudioCueService:
	var holder := Node.new()
	holder.name = "DuckAuditHolder"
	add_root_node(holder)
	_holders.append(holder)
	var service := AudioCueService.new()
	service.name = "AudioCueService"
	_services.append(service)
	holder.add_child(service)
	return service


func _count_players(node: Node, kind: int) -> int:
	if not is_instance_valid(node):
		return 0
	var count: int = 0
	for child: Node in node.get_children():
		if kind == 2 and child is AudioStreamPlayer:
			count += 1
		elif kind == 3 and child is AudioStreamPlayer3D:
			count += 1
		count += _count_players(child, kind)
	return count


func test_pause_ducks_music_ambience_and_pauses_sfx_then_restores() -> void:
	var service: AudioCueService = _make_service()
	service.set_auto_process(true)
	var music: MusicDirector = service.get_music_director()
	var ambience: AmbienceDirector = service.get_ambience_director()
	assert_true(service.play_cue(AudioCueService.CUE_UNDER_ATTACK), "long cue starts")
	var voice: AudioStreamPlayer = service.get_voice(0)
	assert_not_null(voice)
	assert_true(service.play_ui_deny(), "second SFX cue coexists")
	var ui_voice_index: int = int(service.get_history().back()["voice"])
	var ui_voice: AudioStreamPlayer = service.get_voice(ui_voice_index)
	assert_not_null(ui_voice)
	service.advance(0.05)
	assert_true(voice.playing and not voice.stream_paused)
	assert_true(ui_voice.playing and not ui_voice.stream_paused)
	var clock_before: float = service.get_clock()
	var music_clock_before: float = music.get_clock()
	service.set_auto_process(false)
	assert_true(music.is_paused() and ambience.is_paused(), "pause flags set on directors")
	assert_almost_eq(music.get_bed_gain(), MusicDirector.PAUSE_DUCK_GAIN, 0.0001, "music beds duck on pause")
	assert_almost_eq(ambience.get_duck_gain(), AmbienceDirector.PAUSE_DUCK_GAIN, 0.0001, "ambience ducks on pause")
	assert_true(voice.stream_paused, "active SFX voice pauses with the service")
	assert_true(ui_voice.stream_paused, "all active 2D voices pause")
	service._process(0.5)
	assert_almost_eq(service.get_clock(), clock_before, 0.0001, "paused service clock freezes")
	assert_almost_eq(music.get_clock(), music_clock_before, 0.0001, "paused music clock freezes")
	service.set_auto_process(true)
	assert_false(music.is_paused() or ambience.is_paused())
	assert_false(voice.stream_paused, "resuming unpauses active SFX voices")
	assert_false(ui_voice.stream_paused)
	service.advance(MusicDirector.PAUSE_DUCK_FADE_SECONDS + 0.1)
	assert_almost_eq(music.get_bed_gain(), 1.0, 0.0001, "music restores after resume")
	assert_almost_eq(ambience.get_duck_gain(), 1.0, 0.0001, "ambience restores after resume")
	service.advance(1.0)
	assert_eq(service.get_active_voice_count(), 0, "paused-then-resumed cues still expire")


func test_no_overlapping_music_players_across_transitions() -> void:
	var service: AudioCueService = _make_service()
	var music: MusicDirector = service.get_music_director()
	assert_eq(music.get_player_count(), 4)
	assert_eq(_count_players(service, 2), 4 + AmbienceDirector.BED_IDS.size(), "4 music players + 3 ambience 2D players before cues")
	# Repeated start calls never create extra players or stack loops.
	music.start_match_music()
	music.start_match_music()
	assert_eq(music.get_player_count(), 4)
	assert_eq(_count_players(service, 2), 4 + AmbienceDirector.BED_IDS.size())
	assert_eq(music.get_mode(), MusicDirector.Mode.MATCH)
	var calm_player: AudioStreamPlayer = music.get_layer_player(&"calm")
	var combat_player: AudioStreamPlayer = music.get_layer_player(&"combat")
	assert_true(calm_player.playing and combat_player.playing)
	# Re-triggering a jingle restarts the same sting voice (no stacking).
	assert_true(music.play_sting(MusicDirector.TRACK_RESEARCH))
	assert_true(music.play_sting(MusicDirector.TRACK_RESEARCH))
	assert_eq(music.get_player_count(), 4)
	assert_eq(_count_players(service, 2), 4 + AmbienceDirector.BED_IDS.size())
	service.advance(2.0)
	# Menu controller owns an independent director; stopping it leaves match untouched.
	var menu_holder := Node.new()
	menu_holder.name = "MenuHolder"
	add_root_node(menu_holder)
	_holders.append(menu_holder)
	var controller := MenuMusicController.new()
	controller.name = MenuMusicController.NODE_NAME
	menu_holder.add_child(controller)
	var menu_director: MusicDirector = controller.get_music_director()
	assert_eq(menu_director.get_mode(), MusicDirector.Mode.MENU)
	assert_eq(menu_director.get_player_count(), 4)
	assert_true((menu_director.get_layer_player(&"menu") as AudioStreamPlayer).playing)
	controller.stop_menu_music()
	assert_eq(menu_director.get_mode(), MusicDirector.Mode.SILENT)
	assert_eq(music.get_mode(), MusicDirector.Mode.MATCH, "stopping menu music never disturbs the match director")
	# Starting menu music on the same director stops the match beds instead of mixing.
	music.start_menu_music()
	assert_eq(music.get_mode(), MusicDirector.Mode.MENU)
	assert_true((music.get_layer_player(&"menu") as AudioStreamPlayer).playing)
	assert_false(calm_player.playing or combat_player.playing, "menu and match layers never overlap on one director")
	music.start_match_music()
	assert_eq(music.get_mode(), MusicDirector.Mode.MATCH)
	assert_false((music.get_layer_player(&"menu") as AudioStreamPlayer).playing)
	assert_eq(music.get_player_count(), 4)
	# Disable/enable restarts cleanly with the same fixed player set.
	service.set_enabled(false)
	assert_eq(music.get_mode(), MusicDirector.Mode.SILENT)
	service.set_enabled(true)
	assert_eq(music.get_mode(), MusicDirector.Mode.MATCH)
	assert_eq(music.get_player_count(), 4)
	assert_eq(_count_players(service, 2), 4 + AmbienceDirector.BED_IDS.size())


func test_result_sting_releases_beds_once_and_respects_pause_duck() -> void:
	var service: AudioCueService = _make_service()
	service.set_auto_process(true)
	var music: MusicDirector = service.get_music_director()
	var calm_player: AudioStreamPlayer = music.get_layer_player(&"calm")
	var combat_player: AudioStreamPlayer = music.get_layer_player(&"combat")
	service.register_combat_event(1.0)
	service.advance(MusicDirector.COMBAT_FADE_IN_SECONDS + 0.1)
	assert_greater(music.get_combat_mix(), 0.9)
	service.resolve_result(true)
	assert_true(service.is_result_handled())
	assert_eq(music.get_mode(), MusicDirector.Mode.RESULT)
	assert_eq(music.get_active_sting(), MusicDirector.TRACK_VICTORY)
	assert_false(calm_player.playing or combat_player.playing, "match beds stop for the result sting")
	assert_false(music.is_paused())
	service.set_auto_process(false)
	assert_true(music.is_paused())
	assert_almost_eq(music.get_bed_gain(), 1.0, 0.0001, "result sting is not part of the ducked beds")
	service.set_auto_process(true)
	var sting_player: AudioStreamPlayer = music.get_layer_player(&"sting")
	assert_true(sting_player.playing)
	service.advance(5.0)
	assert_false(sting_player.playing, "result sting plays once and stops")
	service.resolve_result(false)
	assert_eq(service.get_played_count(AudioCueService.CUE_DEFEAT), 0, "a resolved result never plays a second cue")
	assert_eq(music.get_active_sting(), &"")
	assert_false(music.is_music_active())


func test_live_volume_and_mute_apply_to_every_bus() -> void:
	var service: AudioCueService = _make_service()
	var music: MusicDirector = service.get_music_director()
	var ambience: AmbienceDirector = service.get_ambience_director()
	var music_index: int = AudioServer.get_bus_index(MusicDirector.BUS_MUSIC)
	var sfx_index: int = AudioServer.get_bus_index(AmbienceDirector.BUS_AMBIENCE)
	var master_index: int = AudioServer.get_bus_index(AudioSettingsApplier.BUS_MASTER)
	assert_true(music_index >= 0 and sfx_index >= 0 and master_index >= 0)
	for layer: StringName in [&"menu", &"calm", &"combat", &"sting"]:
		assert_eq(music.get_layer_player(layer).bus, &"Music")
	for bed_id: StringName in AmbienceDirector.BED_IDS:
		assert_eq(ambience.get_player(bed_id).bus, &"SFX")
	service.play_cue(AudioCueService.CUE_UNIT_DIED)
	var cue_voice: AudioStreamPlayer = service.get_voice(int(service.get_history().back()["voice"]))
	assert_not_null(cue_voice)
	assert_eq(cue_voice.bus, &"SFX", "pooled cue voices route through the SFX bus")
	GameSettings.set_value(&"music_volume", 0)
	GameSettings.set_value(&"sfx_volume", 50)
	GameSettings.set_value(&"master_volume", 100)
	GameSettings.apply_to_engine()
	assert_true(AudioServer.is_bus_mute(music_index), "music at 0% mutes Music bus")
	assert_false(AudioServer.is_bus_mute(sfx_index))
	assert_almost_eq(AudioServer.get_bus_volume_db(sfx_index), linear_to_db(0.5), 0.01, "SFX 50% -> -6 dB")
	assert_false(AudioServer.is_bus_mute(master_index))
	assert_greater(music.get_calm_gain(), 0.0, "player-level linear gains stay independent of bus faders")
	GameSettings.set_value(&"music_volume", 75)
	GameSettings.set_value(&"sfx_volume", 0)
	GameSettings.set_value(&"master_volume", 0)
	GameSettings.apply_to_engine()
	assert_almost_eq(AudioServer.get_bus_volume_db(music_index), linear_to_db(0.75), 0.01, "music 75% -> -2.5 dB")
	assert_true(AudioServer.is_bus_mute(sfx_index), "SFX 0% mutes cues + ambience")
	assert_true(AudioServer.is_bus_mute(master_index), "master 0% mutes everything")
	assert_eq(music.get_layer_player(&"calm").bus, &"Music", "bus routing never changes under mute")
	assert_eq(ambience.get_player(AmbienceDirector.BED_WIND).bus, &"SFX")
	assert_eq(cue_voice.bus, &"SFX")
	AudioSettingsApplier.reset_buses()
	assert_false(AudioServer.is_bus_mute(master_index) or AudioServer.is_bus_mute(music_index) or AudioServer.is_bus_mute(sfx_index))
