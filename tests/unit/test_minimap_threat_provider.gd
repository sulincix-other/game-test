extends "res://tests/framework/test_case.gd"
## MinimapThreatProvider: subscriptions, normalized marker positions,
## severity/kind derivation, combat merging, caps, decay and cleanup.

const BOUNDS: Rect2 = Rect2(-20.0, -10.0, 40.0, 20.0)


func after_each() -> void:
	EventBus.reset()


func _provider(max_markers: int = 32) -> MinimapThreatProvider:
	return MinimapThreatProvider.new(BOUNDS, max_markers)


func test_subscribes_topics_and_detaches() -> void:
	var provider := _provider()
	assert_true(provider.is_attached())
	for topic: StringName in MinimapThreatProvider.SUBSCRIBED_TOPICS:
		assert_eq(EventBus.get_listener_count(topic), 1, "subscribed to %s" % String(topic))
	provider.attach()
	assert_eq(EventBus.get_listener_count(&"threat_updated"), 1, "attach is idempotent")
	provider.detach()
	provider.detach()
	assert_false(provider.is_attached())
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 0)
	EventBus.publish(&"map_event_started", {"event_id": &"event.x", "kind": &"raid", "position": Vector3.ZERO})
	assert_eq(provider.get_marker_count(), 0, "detached provider records nothing")
	provider.attach()
	EventBus.publish(&"map_event_started", {"event_id": &"event.x", "kind": &"raid", "position": Vector3.ZERO})
	assert_eq(provider.get_marker_count(), 1)
	provider.detach()


func test_bounds_normalization_and_clamping() -> void:
	var provider := _provider()
	assert_eq(provider.get_bounds(), BOUNDS)
	assert_eq(provider.normalize_position(Vector3(-20.0, 0.0, -10.0)), Vector2(0.0, 0.0))
	assert_eq(provider.normalize_position(Vector3(20.0, 5.0, 10.0)), Vector2(1.0, 1.0))
	assert_eq(provider.normalize_position(Vector3(0.0, 0.0, 0.0)), Vector2(0.5, 0.5))
	assert_eq(provider.normalize_position(Vector3(-999.0, 0.0, 999.0)), Vector2(0.0, 1.0), "out-of-bounds clamps to the edge")
	assert_eq(provider.normalize_position(Vector3(NAN, 0.0, 0.0)), Vector2.ZERO)
	provider.configure_bounds(Rect2(0.0, 0.0, 0.0, 0.0))
	assert_eq(provider.get_bounds(), MinimapThreatProvider.DEFAULT_BOUNDS, "invalid bounds keep defaults")
	provider.configure_bounds(BOUNDS)
	EventBus.publish(&"combat_hit", {"position": Vector3(0.0, 0.0, 0.0), "damage": 30.0})
	var marker: Dictionary = provider.get_markers()[0]
	assert_almost_eq(float(marker["x"]), 0.5, 0.0001)
	assert_almost_eq(float(marker["y"]), 0.5, 0.0001)
	assert_almost_eq(float(marker["world_x"]), 0.0, 0.0001)
	assert_almost_eq(float(marker["world_z"]), 0.0, 0.0001)
	assert_eq(marker["kind"], MinimapThreatProvider.KIND_COMBAT)
	provider.detach()


func test_threat_updated_markers_and_positionless_fallback() -> void:
	var provider := _provider()
	EventBus.publish(&"threat_updated", {"player_id": 1, "threat_level": 0.0, "threats": []})
	assert_eq(provider.get_marker_count(), 0, "zero threat creates no marker")
	assert_almost_eq(provider.get_last_threat_level(1), 0.0)
	EventBus.publish(&"threat_updated", {
		"player_id": 1, "threat_level": 0.75,
		"threats": [
			{"position": Vector3(-10.0, 0.0, -5.0), "severity": 0.9, "kind": &"raid", "label": "Raiders"},
			{"pos": Vector2(10.0, 5.0), "threat": 0.4},
			{"label": "No position entry"},
		],
	})
	var markers: Array[Dictionary] = provider.get_markers()
	assert_eq(markers.size(), 2, "positionless threat entries are skipped")
	assert_eq(markers[0]["kind"], MinimapThreatProvider.KIND_THREAT)
	assert_almost_eq(float(markers[0]["severity"]), 0.9, 0.001, "highest severity sorts first")
	assert_eq(String(markers[0]["label"]), "Raiders")
	assert_almost_eq(float(markers[0]["x"]), 0.25, 0.0001)
	assert_almost_eq(float(markers[0]["y"]), 0.25, 0.0001)
	assert_eq(int(markers[0]["owner_player_id"]), 1)
	assert_eq(markers[0]["source_topic"], &"threat_updated")
	assert_almost_eq(float(markers[1]["severity"]), 0.4, 0.001)
	assert_almost_eq(float(markers[1]["x"]), 0.75, 0.0001)
	assert_almost_eq(float(markers[1]["y"]), 0.75, 0.0001)
	assert_almost_eq(provider.get_last_threat_level(1), 0.75, 0.001)
	assert_almost_eq(provider.get_max_threat_level(), 0.75, 0.001)
	EventBus.publish(&"threat_updated", {"player_id": 1, "threat_level": 0.3, "position": Vector3(0.0, 0.0, 0.0)})
	assert_eq(provider.get_marker_count(), 3, "single threat with position adds one marker")
	assert_almost_eq(provider.get_last_threat_level(1), 0.3, 0.001)
	EventBus.publish(&"threat_updated", {"player_id": 2, "threat_level": 0.6, "threats": [{"position": Vector3(0.0, 0.0, 0.0), "threat_level": 0.6}]})
	assert_almost_eq(provider.get_max_threat_level(), 0.6, 0.001)
	EventBus.publish(&"threat_updated", {"player_id": 1, "threat_level": 0.0, "threats": []})
	assert_eq(provider.get_marker_count(), 1, "clearing player 1 threat removes only player 1 markers")
	assert_eq(int(provider.get_markers()[0]["owner_player_id"]), 2)
	EventBus.publish(&"threat_updated", {"player_id": 7, "threat_level": 0.5, "threats": []})
	assert_eq(provider.get_ignored_count(), 1, "positionless threat without fallback position is ignored")
	provider.detach()


func test_map_event_lifecycle() -> void:
	var provider := _provider()
	EventBus.publish(&"map_event_started", {
		"event_id": &"event.bandit_raid", "kind": &"raid", "position": Vector3(10.0, 0.0, 5.0),
		"payload": {"severity": 0.7, "duration": 6.0},
	})
	EventBus.publish(&"map_event_started", {"event_id": &"event.no_position", "kind": &"storm"})
	assert_eq(provider.get_marker_count(), 1, "event without position creates no marker")
	assert_eq(provider.get_ignored_count(), 1)
	var marker: Dictionary = provider.get_markers()[0]
	assert_eq(marker["kind"], MinimapThreatProvider.KIND_EVENT)
	assert_eq(marker["event_id"], &"event.bandit_raid")
	assert_eq(String(marker["label"]), "event.bandit_raid")
	assert_almost_eq(float(marker["severity"]), 0.7, 0.001)
	assert_almost_eq(float(marker["ttl"]), 6.0, 0.001)
	assert_almost_eq(float(marker["x"]), 0.75, 0.0001)
	assert_almost_eq(float(marker["y"]), 0.75, 0.0001)
	assert_eq(String(marker.get("event_kind", "")), "raid")
	EventBus.publish(&"map_event_started", {"event_id": &"event.caravan", "kind": &"trade", "position": Vector3(-10.0, 0.0, -5.0)})
	assert_eq(provider.get_marker_count(), 2)
	assert_almost_eq(float(provider.get_markers()[0]["severity"]), 0.85, 0.001, "default event severity")
	EventBus.publish(&"map_event_ended", {"event_id": &"event.bandit_raid"})
	assert_eq(provider.get_marker_count(), 1)
	assert_eq(provider.get_markers()[0]["event_id"], &"event.caravan")
	EventBus.publish(&"map_event_ended", {})
	assert_eq(provider.get_marker_count(), 1, "missing event id is ignored")
	EventBus.publish(&"map_event_started", {"event_id": &"event.huge", "kind": &"storm", "position": [0.0, 0.0, 0.0], "duration": 9999.0})
	var huge_ttl: float = 0.0
	for entry: Dictionary in provider.get_markers():
		if (entry["event_id"] as StringName) == &"event.huge":
			huge_ttl = float(entry["ttl"])
			assert_almost_eq(float(entry["x"]), 0.5, 0.0001, "array positions map x/z")
	assert_almost_eq(huge_ttl, MinimapThreatProvider.MAX_EVENT_TTL, 0.001, "event ttl is clamped")
	provider.detach()


func test_combat_hits_merge_in_same_cell_and_scale_severity() -> void:
	var provider := _provider()
	EventBus.publish(&"combat_hit", {"attacker_id": 1, "target_id": 2, "damage": 6.0})
	EventBus.publish(&"combat_hit", {"attacker_id": 1, "target_id": 2, "damage": 6.0, "target_position": Vector3(NAN, 0.0, 0.0)})
	assert_eq(provider.get_marker_count(), 0, "combat without a usable position creates no marker")
	assert_eq(provider.get_ignored_count(), 2)
	EventBus.publish(&"combat_hit", {"attacker_id": 1, "target_id": 2, "damage": 6.0, "position": Vector3(-10.0, 0.0, -5.0)})
	EventBus.publish(&"combat_hit", {"attacker_id": 1, "target_id": 2, "damage": 6.0, "world_position": Vector3(-10.0, 0.0, -5.0)})
	var markers: Array[Dictionary] = provider.get_markers()
	assert_eq(markers.size(), 1, "same-cell combat hits merge into one marker")
	var marker: Dictionary = markers[0]
	assert_eq(marker["kind"], MinimapThreatProvider.KIND_COMBAT)
	assert_eq(int(marker["hits"]), 2)
	assert_almost_eq(float(marker["severity"]), MinimapThreatProvider.MIN_COMBAT_SEVERITY, 0.001, "small damage clamps to minimum severity")
	EventBus.publish(&"combat_hit", {"attacker_id": 1, "target_id": 2, "damage": 120.0, "position": Vector3(-10.0, 0.0, -5.0), "world_position": Vector3(-10.0, 0.0, -5.0)})
	markers = provider.get_markers()
	assert_eq(markers.size(), 1)
	assert_almost_eq(float(markers[0]["base_severity"]), 1.0, 0.001, "high damage clamps to 1.0 and raises the merged severity")
	EventBus.publish(&"combat_hit", {"damage": 30.0, "pos": {"x": 10.0, "z": 5.0}})
	assert_eq(provider.get_marker_count(), 2, "different cells stay separate")
	var second_cell: Array[Dictionary] = provider.get_top_markers(2)
	assert_almost_eq(float(second_cell[0]["x"]), 0.25, 0.0001, "high-severity marker sorts first")
	assert_almost_eq(float(second_cell[1]["x"]), 0.75, 0.0001)
	EventBus.publish(&"combat_hit", {"damage": 30.0, "pos": [10.0, 0.0, 5.0], "severity": 0.55})
	var merged_second: Dictionary = provider.get_top_markers(2)[1]
	assert_eq(int(merged_second["hits"]), 2, "second cell merges again")
	assert_almost_eq(float(merged_second["base_severity"]), 0.55, 0.001, "explicit severity overrides damage scaling")
	provider.detach()


func test_decay_expiry_and_ttl_override() -> void:
	var provider := _provider()
	EventBus.publish(&"threat_updated", {"player_id": 1, "threat_level": 0.8, "threats": [{"position": Vector3(0.0, 0.0, 0.0), "severity": 0.8}]})
	EventBus.publish(&"combat_hit", {"damage": 60.0, "position": Vector3(10.0, 0.0, 5.0)})
	assert_eq(provider.get_marker_count(), 2)
	var threat_ttl: float = provider.get_ttl(MinimapThreatProvider.KIND_THREAT)
	provider.advance(threat_ttl * 0.5)
	var threat: Dictionary = provider.get_markers()[0]
	assert_eq(threat["kind"], MinimapThreatProvider.KIND_THREAT, "threat marker still alive at half-life")
	assert_almost_eq(float(threat["severity"]), 0.4, 0.02, "severity decays linearly")
	var combat_ttl: float = provider.get_ttl(MinimapThreatProvider.KIND_COMBAT)
	provider.advance(maxf(threat_ttl, combat_ttl))
	assert_eq(provider.get_marker_count(), 0, "expired markers are removed")
	provider.advance(-5.0)
	provider.advance(NAN)
	EventBus.publish(&"combat_hit", {"damage": 60.0, "position": Vector3(10.0, 0.0, 5.0)})
	provider.set_ttl(MinimapThreatProvider.KIND_COMBAT, 0.5)
	assert_almost_eq(provider.get_ttl(MinimapThreatProvider.KIND_COMBAT), 0.5, 0.001)
	provider.set_ttl(&"unknown_kind", 1.0)
	assert_almost_eq(provider.get_ttl(MinimapThreatProvider.KIND_COMBAT), 0.5, 0.001)
	provider.advance(0.25)
	assert_almost_eq(float(provider.get_markers()[0]["remaining"]), 0.25, 0.001, "ttl override updates live markers")
	provider.advance(0.3)
	assert_eq(provider.get_marker_count(), 0)
	provider.detach()


func test_marker_cap_drops_lowest_severity_and_reports_stats() -> void:
	var provider := _provider(3)
	assert_eq(provider.get_max_markers(), 3)
	EventBus.publish(&"combat_hit", {"damage": 60.0, "position": Vector3(-15.0, 0.0, -5.0)})
	EventBus.publish(&"combat_hit", {"damage": 12.0, "position": Vector3(-5.0, 0.0, -5.0)})
	EventBus.publish(&"combat_hit", {"damage": 36.0, "position": Vector3(5.0, 0.0, 5.0)})
	assert_eq(provider.get_marker_count(), 3)
	assert_eq(provider.get_dropped_count(), 0)
	EventBus.publish(&"combat_hit", {"damage": 48.0, "position": Vector3(15.0, 0.0, 5.0)})
	assert_eq(provider.get_marker_count(), 3, "cap is enforced")
	assert_eq(provider.get_dropped_count(), 1)
	var severities: Array[float] = []
	for marker: Dictionary in provider.get_markers():
		severities.append(float(marker["severity"]))
	assert_eq(severities.size(), 3)
	assert_true(severities.has(1.0) and severities.has(0.8) and severities.has(0.6), "lowest severity marker (0.2) was dropped")
	var top: Array[Dictionary] = provider.get_top_markers(2)
	assert_eq(top.size(), 2)
	assert_true(float(top[0]["severity"]) >= float(top[1]["severity"]))
	assert_eq(provider.get_top_markers(0).size(), 3)
	assert_eq(provider.get_top_markers(99).size(), 3)
	provider.set_max_markers(1)
	assert_eq(provider.get_marker_count(), 1)
	assert_almost_eq(float(provider.get_markers()[0]["severity"]), 1.0, 0.001)
	provider.set_max_markers(999)
	assert_eq(provider.get_max_markers(), MinimapThreatProvider.MAX_MAX_MARKERS)
	EventBus.publish(&"combat_hit", {"damage": 60.0, "position": Vector3(18.0, 0.0, 8.0)})
	provider.clear()
	assert_eq(provider.get_marker_count(), 0)
	assert_almost_eq(provider.get_max_threat_level(), 0.0)
	assert_true(provider.get_processed_count() > 0)


func test_marker_ids_stay_unique_across_clear() -> void:
	var provider := _provider()
	EventBus.publish(&"combat_hit", {"damage": 60.0, "position": Vector3(-15.0, 0.0, -5.0)})
	var first_id: int = int(provider.get_markers()[0]["id"])
	provider.clear()
	EventBus.publish(&"combat_hit", {"damage": 60.0, "position": Vector3(-15.0, 0.0, -5.0)})
	assert_greater(float(int(provider.get_markers()[0]["id"])), float(first_id))
	provider.detach()
