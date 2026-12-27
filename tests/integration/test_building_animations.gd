extends "res://tests/framework/test_case.gd"
## Integration checks for ambient building animations through the real
## SkirmishMatch -> SkirmishWorld -> SkirmishAnimationController stack.
## Advances world + controller explicitly (no real sleeps, AI disabled).

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1


func _spawn_match() -> SkirmishMatch:
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	var controller: SkirmishAnimationController = match_scene.get_animation_controller()
	if controller != null:
		controller.set_auto_process(false)
	await wait_physics_frames(3)
	return match_scene


func _home_building(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	var fallback: BuildingEntity = null
	for building: BuildingEntity in world.get_buildings(player_id):
		if building == null or building.definition == null:
			continue
		if building.definition.building_id == &"building.town_center":
			return building
		if building.definition.building_id == &"building.campfire":
			fallback = building
	return fallback


func _step(world: SkirmishWorld, controller: SkirmishAnimationController, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0001:
		var slice: float = minf(step, remaining)
		world.advance(slice)
		controller.advance(slice)
		remaining -= slice


func test_constructed_buildings_animate_sites_rest_and_culling_skips() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: SkirmishWorld = match_scene.get_world() as SkirmishWorld
	var controller: SkirmishAnimationController = match_scene.get_animation_controller()
	assert_not_null(world, "world exists")
	assert_not_null(controller, "animation controller exists")
	if world == null or controller == null:
		return
	world.set_match_options({"fog_of_war_enabled": false})
	var ambient: BuildingAmbientAnimator = controller.get_ambient_animator()
	assert_not_null(ambient, "controller exposes its ambient animator")
	if ambient == null:
		return
	# Existing home buildings are registered as soon as the controller tracks them.
	controller.refresh_from_world()
	var home: BuildingEntity = _home_building(world, PLAYER)
	assert_not_null(home, "player home building exists")
	if home == null:
		return
	var home_id: int = home.entity_id
	assert_true(ambient.has_entity(home_id), "home building model is registered with the ambient animator")
	assert_true(ambient.is_entity_active(home_id), "constructed home building starts active")
	var home_model: Node3D = home.get_primary_model()
	assert_eq(ambient.get_model_root(home_id), home_model, "ambient animator drives the building primary model")

	# --- Town center banners sway -------------------------------------------------
	if home.definition.building_id == &"building.town_center":
		var banner: Node3D = home_model.find_child("HangingBanner", true, false) as Node3D
		assert_not_null(banner, "town center has a HangingBanner group")
		if banner != null:
			var banner_before: Vector3 = banner.rotation
			_step(world, controller, 0.6)
			assert_true(not banner.rotation.is_equal_approx(banner_before), "town center banner sways after advancing")
			assert_true(StringName(banner.get_meta(&"ambient_motion", &"")) == &"sway_z", "banner uses sway_z metadata")
		var beacon_flame: Node3D = home_model.find_child("AmbientFlame", true, false) as Node3D
		assert_not_null(beacon_flame, "town center beacon decorator exists")
		var smoke_or_beacon_ok: bool = beacon_flame != null and StringName(beacon_flame.get_meta(&"ambient_motion", &"")) == &"pulse"
		assert_true(smoke_or_beacon_ok, "town center beacon flame pulses")

	# --- Constructed mill sails rotate ---------------------------------------------
	var center: Vector3 = home.global_position
	# Mill is upgrade/contract-only (definition.buildable = false), so the test
	# spawns it directly through the world helper on open ground near home.
	var mill_pos: Vector3 = center + Vector3(12.0, 0.0, 0.0)
	var mill: BuildingEntity = world._spawn_building(PLAYER, &"building.mill", mill_pos, true)
	assert_not_null(mill, "mill spawned")
	if mill == null:
		return
	controller.refresh_from_world()
	var mill_id: int = mill.entity_id
	assert_true(ambient.has_entity(mill_id), "constructed mill registered automatically")
	var mill_model: Node3D = mill.get_primary_model()
	var sail: Node3D = mill_model.find_child("Sail0", true, false) as Node3D
	assert_not_null(sail, "mill Sail0 node found on the live model")
	if sail == null:
		return
	var sails_z0: Array[float] = []
	for index: int in range(4):
		sails_z0.append((mill_model.find_child("Sail%d" % index, true, false) as Node3D).rotation.z)
	_step(world, controller, 0.5)
	for index: int in range(4):
		var sail_i: Node3D = mill_model.find_child("Sail%d" % index, true, false) as Node3D
		assert_almost_eq(sail_i.rotation.z - sails_z0[index], 0.55 * 0.5, 0.0005, "constructed mill Sail%d rotates around Z" % index)

	# --- Unfinished site has zero motion until completion ----------------------------
	var workshop_pos: Vector3 = center + Vector3(0.0, 0.0, 12.0)
	var site: BuildingEntity = world._spawn_building(PLAYER, &"building.workshop", workshop_pos, false)
	assert_not_null(site, "unfinished workshop site spawned")
	if site == null:
		return
	controller.refresh_from_world()
	var site_id: int = site.entity_id
	assert_true(ambient.has_entity(site_id), "unfinished site is registered (for later completion)")
	assert_eq(ambient.is_entity_active(site_id), false, "unfinished site is inactive")
	var site_model: Node3D = site.get_primary_model()
	var cog: Node3D = site_model.find_child("Cogwheel", true, false) as Node3D
	assert_not_null(cog, "workshop Cogwheel node found")
	if cog == null:
		return
	var cog_rest: Vector3 = cog.rotation
	var site_root_scale_before: Vector3 = site.get_visual_root().scale
	assert_eq(site_root_scale_before, Vector3.ONE, "unfinished site root is full scale ONE")
	_step(world, controller, 1.0)
	assert_true(cog.rotation.is_equal_approx(cog_rest), "unfinished site has zero ambient motion")
	assert_eq(site.get_visual_root().scale, Vector3.ONE, "ambient animator never scales the construction VisualRoot")
	assert_eq(ambient.is_entity_active(site_id), false, "unfinished site stays inactive after advance")
	# Finishing construction lets the same registration start animating.
	site.advance_construction(10.0)
	assert_true(site.is_constructed(), "site completes construction")
	_step(world, controller, 0.5)
	assert_eq(ambient.is_entity_active(site_id), true, "completed workshop becomes active")
	assert_true(not cog.rotation.is_equal_approx(cog_rest), "completed workshop Cogwheel spins")

	# --- Culling / hiding skips and restores rest pose -------------------------------
	var provider_visible: Array[bool] = [false]
	controller.set_visibility_provider(func(_center: Vector3, _radius: float) -> bool: return provider_visible[0])
	_step(world, controller, 0.1)
	assert_eq(ambient.is_entity_active(mill_id), false, "culled mill is marked inactive")
	var culled_sails: Array[Vector3] = []
	for index: int in range(4):
		culled_sails.append((mill_model.find_child("Sail%d" % index, true, false) as Node3D).rotation)
	_step(world, controller, 0.5)
	for index: int in range(4):
		var sail_c: Node3D = mill_model.find_child("Sail%d" % index, true, false) as Node3D
		assert_true(sail_c.rotation.is_equal_approx(culled_sails[index]), "culled mill Sail%d frozen at rest" % index)
	provider_visible[0] = true
	_step(world, controller, 0.5)
	assert_eq(ambient.is_entity_active(mill_id), true, "visible mill resumes after culling")
	var sail_resumed: Node3D = mill_model.find_child("Sail0", true, false) as Node3D
	assert_true(not sail_resumed.rotation.is_equal_approx(culled_sails[0]), "mill sails resume rotating after culling")
	controller.clear_visibility_provider()
	# Hidden building (visible = false) is skipped by the rendered check.
	mill.visible = false
	_step(world, controller, 0.1)
	assert_eq(ambient.is_entity_active(mill_id), false, "hidden mill is marked inactive")
	var hidden_rot: Vector3 = sail_resumed.rotation
	_step(world, controller, 0.4)
	assert_true(sail_resumed.rotation.is_equal_approx(hidden_rot), "hidden mill holds its pose")
	mill.visible = true
	_step(world, controller, 0.1)
	assert_eq(ambient.is_entity_active(mill_id), true, "unhidden mill resumes")

	# --- Destroyed / unregistered building stops and restores rest --------------------
	var sail_before_destroy: Vector3 = sail_resumed.rotation
	mill.get_state().apply_damage(999999.0)
	assert_eq(ambient.has_entity(mill_id), false, "destroyed mill is unregistered immediately")
	assert_true(sail_resumed.rotation.is_equal_approx(Vector3(0.0, 0.0, deg_to_rad(-22.0))), "destroyed mill sails restored to factory rest")
	assert_true(not sail_before_destroy.is_equal_approx(sail_resumed.rotation), "mill had rotated before destruction")
	_step(world, controller, 0.5)
	assert_eq(ambient.has_entity(mill_id), false, "destroyed mill stays unregistered")
	assert_eq(ambient.has_entity(site_id), true, "unrelated workshop stays registered")
	# detach_all / re-configure restores rest poses and re-registers.
	controller.detach_all()
	assert_eq(ambient.get_registered_count(), 0, "detach_all clears ambient registrations")
	controller.configure(world)
	controller.refresh_from_world()
	assert_true(ambient.has_entity(home_id), "re-configure re-registers the home building")
