extends "res://tests/framework/test_case.gd"
## Integration tests for the capture-site landmark layer inside the local
## Skirmish match scene: the layer mirrors every authoritative capture site at
## its ground-projected position, shows one Claim Spire/ring/progress visual per
## site without physics blockers, and follows owner/capture changes driven by
## real units standing inside the capture radius.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const STEP: float = 0.25


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish_match.tscn loads")
	if packed == null:
		return null
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null:
		if world.has_method("set_match_options"):
			world.call("set_match_options", {"fog_of_war_enabled": false})
		if world.has_method("set_ai_enabled"):
			world.call("set_ai_enabled", false)
		if world.has_method("set_physics_process"):
			world.call("set_physics_process", false)
	await wait_physics_frames(4)
	await get_scene_tree().process_frame
	return match_scene


func _has_physics_nodes(node: Node) -> bool:
	if node is CollisionObject3D or node is CollisionShape3D:
		return true
	for child: Node in node.get_children():
		if _has_physics_nodes(child):
			return true
	return false


func _first_site_pos_with_fastest_capture(world: Variant) -> Dictionary:
	var sites: Array = world.call("get_capture_sites") as Array
	var best: Dictionary = {}
	var best_seconds: float = INF
	for raw_site: Variant in sites:
		var site: Dictionary = raw_site as Dictionary
		var definition: CaptureSiteDefinition = site.get("definition") as CaptureSiteDefinition
		var seconds: float = definition.capture_seconds if definition != null else 10.0
		if seconds < best_seconds:
			best_seconds = seconds
			best = site
	return best


func _place_first_unit_at(world: Variant, world_position: Vector3) -> Node3D:
	var units: Array = world.call("get_units", PLAYER) as Array
	if units.is_empty():
		return null
	var unit: Node3D = units[0] as Node3D
	var ground_callable: Callable = Callable(world, "_ground_height_at")
	var ground_y: float = 0.0
	if ground_callable.is_valid():
		ground_y = float(ground_callable.call(world_position.x, world_position.z))
	unit.global_position = Vector3(world_position.x, ground_y, world_position.z)
	if world.has_method("snap_unit_to_ground"):
		world.call("snap_unit_to_ground", unit)
	return unit


func test_match_layers_mirror_world_capture_sites_and_follow_capture() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var world: Variant = match_scene.get_world()
	assert_not_null(world, "match world exists")
	var layer: TerritorySiteVisualLayer = match_scene.get_territory_visuals()
	assert_not_null(layer, "match attaches TerritorySiteVisuals layer")
	if layer == null or world == null:
		return
	assert_true(world.call("is_territory_enabled"), "territory is enabled for local skirmish")
	var world_sites: Array = world.call("get_capture_sites") as Array
	assert_true(world_sites.size() >= 1, "world placed capture sites (%d)" % world_sites.size())
	assert_eq(layer.get_site_visual_count(), world_sites.size(), "one landmark per authoritative site")
	assert_false(_has_physics_nodes(layer), "capture landmark layer never adds collision shapes")
	assert_eq(layer.get_site_visual_count(), match_scene.find_children("Site_*", "", true, false).filter(
		func(node: Node) -> bool: return node is TerritorySiteVisual
	).size(), "visuals are discoverable in the scene tree")
	var bounds: Rect2 = world.call("get_bounds") as Rect2
	for raw_site: Variant in world_sites:
		var site: Dictionary = raw_site as Dictionary
		var site_id: StringName = site["site_id"] as StringName
		var site_pos: Vector3 = site["position"] as Vector3
		var visual: TerritorySiteVisual = layer.get_site_visual(site_id)
		assert_not_null(visual, "visual for %s exists" % String(site_id))
		if visual == null:
			continue
		assert_true(visual.position.distance_to(site_pos) < 0.05,
			"%s visual sits on its site (%.2f m delta)" % [String(site_id), visual.position.distance_to(site_pos)])
		assert_true(bounds.has_point(Vector2(site_pos.x, site_pos.z)), "%s site inside playable bounds" % String(site_id))
		assert_not_null(visual.get_landmark(), "%s landmark built" % String(site_id))
		assert_not_null(visual.get_capture_ring(), "%s capture ring built" % String(site_id))
		assert_not_null(visual.get_progress_ring(), "%s progress arc built" % String(site_id))
		var definition: CaptureSiteDefinition = site.get("definition") as CaptureSiteDefinition
		if definition != null:
			assert_almost_eq(visual.get_capture_radius(), definition.capture_radius, 0.01,
				"%s ring matches capture radius" % String(site_id))
		assert_eq(visual.get_owner_team(), 0, "%s starts neutral" % String(site_id))
	# Drive a real capture with a unit standing inside the site radius.
	var target: Dictionary = _first_site_pos_with_fastest_capture(world)
	assert_false(target.is_empty(), "a capture site definition exists")
	if target.is_empty():
		return
	var target_id: StringName = target["site_id"] as StringName
	var target_pos: Vector3 = target["position"] as Vector3
	var definition: CaptureSiteDefinition = target["definition"] as CaptureSiteDefinition
	var unit: Node3D = _place_first_unit_at(world, target_pos)
	assert_not_null(unit, "a player unit exists to capture")
	if unit == null:
		return
	var advance_callable: Callable = Callable(world, "advance")
	var half_time: float = definition.capture_seconds * 0.5
	var remaining: float = half_time
	while remaining > 0.0001:
		var slice: float = minf(STEP, remaining)
		advance_callable.call(slice)
		remaining -= slice
	layer.sync_from_world(world as Node)
	await get_scene_tree().process_frame
	var visual: TerritorySiteVisual = layer.get_site_visual(target_id)
	assert_not_null(visual, "target visual still exists mid-capture")
	if visual != null:
		assert_true(visual.get_progress() > 0.2, "mid-capture progress mirrored (%.2f)" % visual.get_progress())
		var arc: ImmediateMesh = visual.get_progress_ring().mesh as ImmediateMesh
		assert_true(arc.get_surface_count() >= 1, "progress arc visible during capture")
		assert_eq(visual.get_capturing_team(), 1, "capturing team mirrored")
	remaining = definition.capture_seconds * 0.6 + 1.0
	while remaining > 0.0001:
		var slice: float = minf(STEP, remaining)
		advance_callable.call(slice)
		remaining -= slice
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(int((world.call("get_capture_site", target_id) as Dictionary).get("owner_team", 0)), 1, "world captured the site for team 1")
	visual = layer.get_site_visual(target_id)
	assert_not_null(visual, "target visual present after capture")
	if visual != null:
		assert_eq(visual.get_owner_team(), 1, "landmark visual follows captured owner")
		assert_eq(visual.get_team_color(), AccessibilityPalette.team_color(1), "landmark adopts team 1 color")
		var landmark: Node3D = visual.get_landmark()
		var banner_material: StandardMaterial3D = landmark.get_meta("team_material") as StandardMaterial3D
		assert_eq(banner_material.albedo_color, AccessibilityPalette.team_color(1), "banner mesh re-tinted on capture")
		var ring: MeshInstance3D = visual.get_capture_ring()
		assert_eq(ring.get_meta("ring_color"), AccessibilityPalette.team_color(1), "capture ring re-tinted on capture")


func test_network_presenter_mirrors_sites_through_visual_layer() -> void:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	assert_not_null(map_scene, "test valley scene loads")
	if map_scene == null:
		return
	var map_node: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map_node)
	await get_scene_tree().process_frame
	var roster: MatchRoster = MatchRoster.create_lobby(1001, "Alpha", &"four")
	roster.set_slot_team(1, 1)
	roster.set_slot_team(2, 2)
	roster.resolve_names(4242)
	var mirror := NetworkMatchMirror.new()
	mirror.configure({
		"room_id": "room-visual-test",
		"roster": roster.to_dict(),
		"match_options": {"territory_enabled": true},
	}, 1)
	var presenter := NetworkMatchPresenter.new()
	presenter.name = "Presenter"
	add_root_node(presenter)
	await get_scene_tree().process_frame
	presenter.configure(map_node, null, mirror, 1)
	var accepted: Array[int] = mirror.apply_snapshot({
		"kind": "skirmish", "room_id": "room-visual-test", "seq": 1, "tick": 2, "elapsed": 0.2,
		"players": {}, "entities": [], "resources": [],
		"sites": [{
			"site_id": "site.crossroads", "x": 12.0, "z": -8.0,
			"owner_team": 0, "capturing_team": 2, "progress": 0.4, "contested": false,
		}],
	})
	assert_true(accepted is Array, "snapshot accepted by mirror")
	presenter.sync_from_mirror()
	var layer: TerritorySiteVisualLayer = presenter.get_territory_visuals()
	assert_not_null(layer, "presenter owns a site visual layer")
	if layer == null:
		return
	assert_eq(layer.get_site_visual_count(), 1, "mirror site creates one landmark")
	assert_eq(presenter.get_site_view_count(), 1, "presenter site view count delegates to layer")
	var visual: TerritorySiteVisual = layer.get_site_visual(&"site.crossroads")
	assert_not_null(visual, "crossroads landmark exists")
	if visual != null:
		var expected_y: float = map_node.get_ground_height(Vector3(12.0, 0.0, -8.0))
		assert_almost_eq(visual.position.x, 12.0, 0.01, "site x projected from mirror")
		assert_almost_eq(visual.position.z, -8.0, 0.01, "site z projected from mirror")
		assert_almost_eq(visual.position.y, expected_y, 0.05, "site grounded on map height")
		assert_almost_eq(visual.get_capture_radius(), 5.0, 0.01, "registry capture radius used")
		assert_eq(visual.get_capturing_team(), 2, "capturing team mirrored")
		assert_almost_eq(visual.get_progress(), 0.4, 0.01, "progress mirrored")
		assert_eq(visual.get_team_color(), AccessibilityPalette.team_color(2), "capturing team tint applied")
	presenter.advance(0.25)
	assert_almost_eq(layer.get_elapsed_seconds(), 0.25, 0.01, "presenter advances landmark pulse")
	presenter.clear_views()
	await get_scene_tree().process_frame
	assert_eq(presenter.get_site_view_count(), 0, "clear_views removes landmark visuals")
	presenter.queue_free()
	map_node.queue_free()
	await get_scene_tree().process_frame
