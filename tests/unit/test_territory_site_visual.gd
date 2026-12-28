extends "res://tests/framework/test_case.gd"
## Unit tests for the capture-area landmark building
## ([TerritorySiteModelFactory]), per-site visual ([TerritorySiteVisual]) and
## mirroring layer ([TerritorySiteVisualLayer]): model bounds/meshes/tint, no
## physics blockers, capture ring + progress arc, world-snapshot sync, flat
## network-mirror sync with ground projection, stale-site cleanup and pulse.

class FakeWorld extends Node:
	var sites: Array[Dictionary] = []

	func get_capture_sites() -> Array[Dictionary]:
		return sites


class FakeMirror extends RefCounted:
	var sites: Array[Dictionary] = []

	func get_sites() -> Array[Dictionary]:
		return sites


func _def(capture_radius: float = 5.0) -> CaptureSiteDefinition:
	var definition := CaptureSiteDefinition.new()
	definition.site_id = &"site.crossroads"
	definition.display_name = "Crossroads"
	definition.capture_radius = capture_radius
	return definition


func _collect_meshes(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		result.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		result.append_array(_collect_meshes(child))
	return result


func _aabb_of(node: Node3D) -> AABB:
	var meshes: Array[MeshInstance3D] = _collect_meshes(node)
	var combined := AABB()
	var first: bool = true
	for mesh_instance: MeshInstance3D in meshes:
		if mesh_instance.mesh == null:
			continue
		var box: AABB = mesh_instance.mesh.get_aabb()
		var xform: Transform3D = _transform_relative_to(mesh_instance, node)
		var transformed: AABB = _transform_aabb(xform, box)
		if first:
			combined = transformed
			first = false
		else:
			combined = combined.merge(transformed)
	return combined


func _transform_relative_to(node: Node3D, ancestor: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != ancestor:
		if current is Node3D:
			result = (current as Node3D).transform * result
		current = current.get_parent()
	return result


func _transform_aabb(xform: Transform3D, box: AABB) -> AABB:
	var corners: Array[Vector3] = [
		box.position,
		box.position + Vector3(box.size.x, 0.0, 0.0),
		box.position + Vector3(0.0, box.size.y, 0.0),
		box.position + Vector3(0.0, 0.0, box.size.z),
		box.position + Vector3(box.size.x, box.size.y, 0.0),
		box.position + Vector3(box.size.x, 0.0, box.size.z),
		box.position + Vector3(0.0, box.size.y, box.size.z),
		box.end,
	]
	var result := AABB(xform * corners[0], Vector3.ZERO)
	for corner: Vector3 in corners:
		result = result.expand(xform * corner)
	return result


func _count_named_prefix(node: Node, prefix: String) -> int:
	var total: int = 1 if String(node.name).begins_with(prefix) else 0
	for child: Node in node.get_children():
		total += _count_named_prefix(child, prefix)
	return total


func _has_physics_nodes(node: Node) -> bool:
	if node is CollisionObject3D or node is CollisionShape3D:
		return true
	for child: Node in node.get_children():
		if _has_physics_nodes(child):
			return true
	return false


func test_landmark_model_dimensions_meshes_tint_and_no_collision() -> void:
	var landmark: Node3D = TerritorySiteModelFactory.build_landmark()
	assert_not_null(landmark, "landmark builds")
	add_root_node(landmark)
	await get_scene_tree().process_frame
	var meshes: Array[MeshInstance3D] = _collect_meshes(landmark)
	assert_true(meshes.size() >= 20, "landmark is built from real low-poly meshes (%d)" % meshes.size())
	assert_not_null(landmark.find_child("Banner", true, false), "team banner mesh exists")
	assert_not_null(landmark.find_child("SpireGem", true, false), "spire gem exists")
	assert_not_null(landmark.find_child("BannerEmblem", true, false), "banner emblem exists")
	assert_eq(_count_named_prefix(landmark, "BrazierFlame"), 4, "four corner braziers")
	assert_true(landmark.find_child("SpireShaft", true, false) is MeshInstance3D, "obelisk spire shaft exists")
	assert_false(_has_physics_nodes(landmark), "landmark has no physics bodies or collision shapes")
	var bounds: AABB = _aabb_of(landmark)
	var height: float = bounds.end.y
	assert_true(height >= 3.0 and height <= 4.0, "landmark ~3.5 m tall (%.2f)" % height)
	assert_true(bounds.position.y >= -0.02 and bounds.position.y <= 0.05, "landmark grounded at y=0 (%.3f)" % bounds.position.y)
	var footprint: float = maxf(
		maxf(absf(bounds.position.x), absf(bounds.end.x)),
		maxf(absf(bounds.position.z), absf(bounds.end.z))
	)
	assert_true(footprint <= 1.6, "landmark fits a 1.6 m footprint radius (%.2f)" % footprint)
	assert_true(Vector2(bounds.get_center().x, bounds.get_center().z).length() < 0.35, "landmark is centred on its origin")
	# Team tint updates banner + emissive materials.
	var neutral_team: Color = TerritorySiteModelFactory.team_color(0)
	assert_eq(neutral_team, TerritorySiteModelFactory.NEUTRAL_COLOR, "neutral color is warm bronze-gold")
	assert_eq(TerritorySiteModelFactory.team_color(1), AccessibilityPalette.team_color(1), "team colors match accessibility palette")
	var team_material: StandardMaterial3D = landmark.get_meta("team_material") as StandardMaterial3D
	var glow_material: StandardMaterial3D = landmark.get_meta("glow_material") as StandardMaterial3D
	assert_eq(team_material.albedo_color, neutral_team, "landmark starts neutral")
	var blue: Color = TerritorySiteModelFactory.team_color(1)
	var blue_glow: Color = TerritorySiteModelFactory.team_glow(1)
	TerritorySiteModelFactory.apply_team_tint(landmark, blue, blue_glow)
	assert_eq(team_material.albedo_color, blue, "banner material takes team color")
	assert_eq(glow_material.albedo_color, blue_glow, "braziers/gem take team glow")
	assert_eq(glow_material.emission, blue_glow, "glow material emits team glow")
	assert_false(blue.is_equal_approx(neutral_team), "team tint differs from neutral")
	landmark.queue_free()
	await get_scene_tree().process_frame


func test_capture_ring_and_progress_arc() -> void:
	var ring: MeshInstance3D = TerritorySiteModelFactory.build_capture_ring(5.0)
	add_root_node(ring)
	assert_not_null(ring, "capture ring builds")
	var torus: TorusMesh = ring.mesh as TorusMesh
	assert_not_null(torus, "capture ring uses a torus")
	if torus != null:
		assert_almost_eq(torus.outer_radius, 5.0, 0.001, "ring outer radius equals capture radius")
		assert_almost_eq(torus.inner_radius, 4.8, 0.001, "ring thickness matches")
	var gold := Color(0.95, 0.8, 0.4, 1.0)
	TerritorySiteModelFactory.set_ring_color(ring, gold, 0.8)
	var ring_material: StandardMaterial3D = ring.get_meta("ring_material") as StandardMaterial3D
	assert_almost_eq(ring_material.albedo_color.r, gold.r, 0.001, "ring tint red channel")
	assert_almost_eq(ring_material.albedo_color.a, 0.8, 0.001, "ring alpha applied")
	assert_eq(ring.get_meta("ring_color"), gold, "ring color recorded")
	var progress: MeshInstance3D = TerritorySiteModelFactory.build_progress_ring(5.0)
	add_root_node(progress)
	var arc: ImmediateMesh = progress.mesh as ImmediateMesh
	assert_not_null(arc, "progress ring uses an ImmediateMesh")
	assert_eq(arc.get_surface_count(), 0, "progress arc starts empty")
	TerritorySiteModelFactory.update_progress_ring(progress, 5.0, 0.5, gold)
	assert_eq(arc.get_surface_count(), 1, "half progress draws one arc surface")
	assert_almost_eq(float(progress.get_meta("progress_value")), 0.5, 0.001, "progress recorded")
	var progress_material: StandardMaterial3D = progress.get_meta("progress_material") as StandardMaterial3D
	assert_almost_eq(progress_material.albedo_color.r, gold.r, 0.001, "progress arc tinted")
	TerritorySiteModelFactory.update_progress_ring(progress, 5.0, 0.0, gold)
	assert_eq(arc.get_surface_count(), 0, "zero progress clears the arc")
	TerritorySiteModelFactory.update_progress_ring(progress, 5.0, 2.5, gold)
	assert_almost_eq(float(progress.get_meta("progress_value")), 1.0, 0.001, "progress clamps to 1")
	assert_eq(arc.get_surface_count(), 1, "full progress draws the arc")


func test_site_visual_applies_state_colors_and_pulse() -> void:
	var visual := TerritorySiteVisual.new()
	add_root_node(visual)
	visual.configure(&"site.crossroads", 5.0, 10.0, 1.5, -4.0)
	await get_scene_tree().process_frame
	assert_eq(visual.position, Vector3(10.0, 1.5, -4.0), "visual positioned at world site")
	assert_eq(visual.get_site_id(), &"site.crossroads", "site id kept")
	assert_almost_eq(visual.get_capture_radius(), 5.0, 0.001, "capture radius kept")
	assert_not_null(visual.get_landmark(), "landmark child exists")
	assert_not_null(visual.get_capture_ring(), "capture ring child exists")
	assert_not_null(visual.get_progress_ring(), "progress ring child exists")
	assert_false(_has_physics_nodes(visual), "site visual adds no physics colliders")
	assert_eq(visual.get_owner_team(), 0, "starts neutral")
	assert_eq(visual.get_team_color(), TerritorySiteModelFactory.NEUTRAL_COLOR, "neutral tint")
	visual.apply_state(1, 1, 0.25, false)
	var blue: Color = AccessibilityPalette.team_color(1)
	assert_eq(visual.get_owner_team(), 1, "owner stored")
	assert_eq(visual.get_team_color(), blue, "owner team color applied")
	var landmark: Node3D = visual.get_landmark()
	var banner_material: StandardMaterial3D = landmark.get_meta("team_material") as StandardMaterial3D
	assert_eq(banner_material.albedo_color, blue, "banner re-tinted for owner")
	TerritorySiteModelFactory.update_progress_ring(visual.get_progress_ring(), 5.0, 0.25, blue)
	var arc: ImmediateMesh = visual.get_progress_ring().mesh as ImmediateMesh
	assert_true(arc.get_surface_count() >= 1, "progress arc visible")
	# Capturing team colors an unowned site; contested overrides the ring alert.
	visual.apply_state(0, 2, 0.6, true)
	var red: Color = AccessibilityPalette.team_color(2)
	assert_eq(visual.get_team_color(), red, "capturing team color when unowned")
	assert_true(visual.is_contested(), "contested flag stored")
	assert_almost_eq(visual.get_progress(), 0.6, 0.001, "progress stored")
	var ring: MeshInstance3D = visual.get_capture_ring()
	assert_eq(ring.get_meta("ring_color"), TerritorySiteModelFactory.CONTESTED_COLOR, "contested ring uses alert color")
	visual.advance(0.016, 0.0)
	var scale_a: float = ring.scale.x
	visual.advance(0.016, 0.25)
	var scale_b: float = ring.scale.x
	assert_true(absf(scale_a - scale_b) > 0.001, "contested ring pulses over time")
	visual.apply_state(2, 0, 0.0, false)
	assert_eq(visual.get_team_color(), red, "owner team 2 takes over")
	assert_eq(ring.get_meta("ring_color"), red, "owned ring uses team color")
	visual.queue_free()
	await get_scene_tree().process_frame


func test_visual_layer_syncs_world_snapshot_and_removes_stale() -> void:
	var world := FakeWorld.new()
	world.name = "FakeWorld"
	add_root_node(world)
	var definition: CaptureSiteDefinition = _def(5.0)
	world.sites = [
		{
			"site_id": &"site.crossroads", "definition": definition,
			"position": Vector3(-20.0, 1.0, 5.0), "owner_team": 0,
			"capturing_team": 0, "progress": 0.0, "contested": false,
		},
		{
			"site_id": &"site.river_ford", "definition": definition,
			"position": Vector3(25.0, 0.5, -18.0), "owner_team": 2,
			"capturing_team": 2, "progress": 1.0, "contested": false,
		},
	]
	var layer := TerritorySiteVisualLayer.new()
	layer.name = "TerritorySiteVisuals"
	add_root_node(layer)
	layer.sync_from_world(world)
	assert_eq(layer.get_site_visual_count(), 2, "one visual per world site")
	assert_eq(layer.get_build_count(), 2, "two visuals built")
	assert_eq(layer.get_removed_count(), 0, "nothing removed yet")
	assert_true(layer.has_site(&"site.crossroads"), "crossroads visual exists")
	var crossroads: TerritorySiteVisual = layer.get_site_visual(&"site.crossroads")
	assert_not_null(crossroads, "crossroads lookup works")
	if crossroads != null:
		assert_eq(crossroads.position, Vector3(-20.0, 1.0, 5.0), "visual position matches site")
		assert_almost_eq(crossroads.get_capture_radius(), 5.0, 0.001, "radius from definition")
		assert_eq(crossroads.get_owner_team(), 0, "crossroads neutral")
	var ford: TerritorySiteVisual = layer.get_site_visual(&"site.river_ford")
	assert_not_null(ford, "river ford visual exists")
	if ford != null:
		assert_eq(ford.get_owner_team(), 2, "river ford owner mirrored")
		assert_eq(ford.get_team_color(), AccessibilityPalette.team_color(2), "river ford color mirrored")
		assert_almost_eq(ford.get_progress(), 1.0, 0.001, "progress mirrored")
	assert_false(_has_physics_nodes(layer), "layer never adds collision shapes")
	var ford_ref: WeakRef = weakref(ford) if ford != null else null
	# Update state without rebuilding, then drop a stale site.
	world.sites = [
		{
			"site_id": &"site.crossroads", "definition": definition,
			"position": Vector3(-21.0, 1.2, 6.0), "owner_team": 1,
			"capturing_team": 1, "progress": 0.4, "contested": true,
		},
	]
	layer.sync_from_world(world)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(layer.get_site_visual_count(), 1, "stale site removed")
	assert_eq(layer.get_build_count(), 2, "existing visual reused (no rebuild)")
	assert_eq(layer.get_removed_count(), 1, "stale removal counted")
	assert_false(layer.has_site(&"site.river_ford"), "river ford gone from layer")
	assert_null(layer.get_site_visual(&"site.river_ford"), "river ford lookup empty")
	if ford_ref != null:
		assert_null(ford_ref.get_ref(), "stale visual node freed")
	assert_not_null(crossroads, "crossroads visual still valid")
	if crossroads != null and is_instance_valid(crossroads):
		assert_eq(crossroads.position, Vector3(-21.0, 1.2, 6.0), "live site moved to new position")
		assert_eq(crossroads.get_owner_team(), 1, "live owner updated")
		assert_true(crossroads.is_contested(), "live contested updated")
	layer.advance(0.5)
	assert_almost_eq(layer.get_elapsed_seconds(), 0.5, 0.001, "layer advances pulse clock")
	layer.set_pulse_enabled(false)
	layer.advance(0.5)
	assert_almost_eq(layer.get_elapsed_seconds(), 0.5, 0.001, "pulse can be paused")
	layer.set_pulse_enabled(true)
	layer.clear()
	await get_scene_tree().process_frame
	assert_eq(layer.get_site_visual_count(), 0, "clear removes every visual")
	world.queue_free()
	layer.queue_free()
	await get_scene_tree().process_frame


func test_visual_layer_mirrors_flat_rows_with_ground_provider() -> void:
	var mirror := FakeMirror.new()
	mirror.sites = [
		{
			"site_id": "site.crossroads", "x": 10.0, "y": 0.0, "z": -4.0,
			"owner_team": 2, "capturing_team": 0, "progress": 0.35, "contested": false,
		},
	]
	var layer := TerritorySiteVisualLayer.new()
	add_root_node(layer)
	var ground := func(_x: float, _z: float) -> float: return 1.25
	layer.sync_from_mirror(mirror, ground)
	assert_eq(layer.get_site_visual_count(), 1, "flat mirror row becomes one visual")
	var visual: TerritorySiteVisual = layer.get_site_visual(&"site.crossroads")
	assert_not_null(visual, "site resolved by site_id")
	if visual == null:
		return
	assert_eq(visual.position, Vector3(10.0, 1.25, -4.0), "ground provider projects y")
	assert_almost_eq(visual.get_capture_radius(), 5.0, 0.001, "registry radius used when mirror omits it")
	assert_eq(visual.get_owner_team(), 2, "mirror owner mirrored")
	assert_almost_eq(visual.get_progress(), 0.35, 0.001, "mirror progress mirrored")
	# A changed radius rebuilds that visual; a removed row frees it.
	mirror.sites = [
		{
			"site_id": "site.crossroads", "x": 12.0, "y": 0.0, "z": 2.0, "capture_radius": 6.5,
			"owner_team": 0, "capturing_team": 1, "progress": 0.1, "contested": true,
		},
	]
	var old_ref: WeakRef = weakref(visual)
	layer.sync_from_mirror(mirror, ground)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(layer.get_build_count(), 2, "radius change rebuilt the visual")
	assert_eq(layer.get_removed_count(), 1, "old visual removed")
	assert_null(old_ref.get_ref(), "old visual freed")
	var rebuilt: TerritorySiteVisual = layer.get_site_visual(&"site.crossroads")
	assert_not_null(rebuilt, "rebuilt visual exists")
	if rebuilt != null:
		assert_almost_eq(rebuilt.get_capture_radius(), 6.5, 0.001, "new radius applied")
		assert_eq(rebuilt.position, Vector3(12.0, 1.25, 2.0), "new position applied")
		assert_eq(rebuilt.get_capturing_team(), 1, "capturing team mirrored")
		assert_true(rebuilt.is_contested(), "contested mirrored")
	mirror.sites = []
	layer.sync_from_mirror(mirror, ground)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(layer.get_site_visual_count(), 0, "empty mirror clears all sites")
	layer.sync_from_mirror(null, ground)
	assert_eq(layer.get_site_visual_count(), 0, "null mirror is safe")
	layer.queue_free()
	await get_scene_tree().process_frame
