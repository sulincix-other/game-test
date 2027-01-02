extends "res://tests/framework/test_case.gd"
## Tur 4: 3-second top HUD banner + audio cue when Weather or Map Event starts.

const HUD_SCENE_PATH: String = "res://scenes/ui/skirmish_hud.tscn"


func after_each() -> void:
	EventBus.reset()


func test_weather_and_map_event_banner_text_helpers() -> void:
	assert_eq(
		HudWorldEventBanner.message_for_topic(&"weather_changed", {"weather_id": &"weather.clear"}),
		"", "clear weather shows no banner"
	)
	var weather_text: String = HudWorldEventBanner.message_for_topic(
		&"weather_changed",
		{"weather_id": &"weather.rain", "season": &"season.spring"}
	)
	assert_true(weather_text.contains("Rain"), "weather banner uses Rain display name")
	assert_true(weather_text.contains("Spring"), "weather banner includes season name")
	var event_text: String = HudWorldEventBanner.message_for_topic(
		&"map_event_started",
		{"event_id": &"event.bandit_raid", "kind": &"bandit_raid"}
	)
	assert_true(event_text.contains("Bandit Raid"), "map event banner uses Bandit Raid")
	assert_eq(HudWorldEventBanner.DURATION_SECONDS, 3.0, "banner lasts 3 seconds")
	assert_eq(
		AudioCueCatalog.TOPIC_TO_CUE.get(&"weather_changed"),
		AudioCueCatalog.CUE_WEATHER_CHANGED,
		"weather topic maps to weather audio cue"
	)
	assert_eq(
		AudioCueCatalog.TOPIC_TO_CUE.get(&"map_event_started"),
		AudioCueCatalog.CUE_MAP_EVENT_STARTED,
		"map event topic maps to event audio cue"
	)
	assert_true(AudioCueCatalog.SUBSCRIBED_TOPICS.has(&"weather_changed"))
	assert_true(AudioCueCatalog.SUBSCRIBED_TOPICS.has(&"map_event_started"))


func test_hud_shows_3s_banner_and_audio_service_plays_cues() -> void:
	EventBus.reset()
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	assert_not_null(packed, "HUD scene loads")
	if packed == null:
		return
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	var audio: AudioCueService = AudioCueService.new()
	add_root_node(audio)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	EventBus.publish(&"weather_changed", {
		"weather_id": &"weather.rain", "season": &"season.spring",
	})
	assert_true(hud.is_world_event_banner_visible(), "weather change shows top banner")
	assert_true(hud.get_world_event_banner_text().contains("Rain"), "banner names Rain")
	assert_almost_eq(hud.get_world_event_banner_remaining(), 3.0, 0.1, "3 s timer starts")
	assert_greater(
		audio.get_played_count(AudioCueService.CUE_WEATHER_CHANGED), 0.0,
		"weather sound cue played"
	)
	hud.advance_world_event_banner(2.9)
	assert_true(hud.is_world_event_banner_visible(), "banner still visible at 2.9 s")
	hud.advance_world_event_banner(0.2)
	assert_false(hud.is_world_event_banner_visible(), "banner hides after 3 s")
	assert_eq(hud.get_world_event_banner_text(), "", "banner text cleared")
	EventBus.publish(&"map_event_started", {
		"event_id": &"event.bandit_raid", "kind": &"bandit_raid",
	})
	assert_true(hud.is_world_event_banner_visible(), "map event shows top banner")
	assert_true(hud.get_world_event_banner_text().contains("Bandit Raid"), "banner names event")
	assert_greater(
		audio.get_played_count(AudioCueService.CUE_MAP_EVENT_STARTED), 0.0,
		"map event sound cue played"
	)
	await cleanup_root_nodes()
