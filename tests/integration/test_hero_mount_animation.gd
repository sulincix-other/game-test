extends "res://tests/framework/test_case.gd"
## Headless integration tests for Warhorse mount animation in the real
## Skirmish match scene: mount transition, idle in RTS view, displacement-
## driven gait in RTS + hero mode, stop return-to-rest, turn lean, presenter
## rider lift/restore, dismount and death cleanup. Deterministic: the presenter
## runs with auto-process disabled and is advanced with fixed steps.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const DT: float = 1.0 / 60.0


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale")
	MatchSetupState.resolve_and_store(4242)
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Node3D = match_scene.get_world()
	if world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	await wait_physics_frames(4)
	return match_scene


func _advance_world(world: Node, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not bool(world.call("is_match_over")):
		var slice: float = minf(step, remaining)
		world.call("advance", slice)
		remaining -= slice


func _toggle_mount(world: Node) -> Dictionary:
	var raw: Variant = world.call("request_hero_toggle_mount", PLAYER)
	return raw as Dictionary if raw is Dictionary else {}


func _leg_nodes(animator: HeroMountAnimator) -> Array[Node3D]:
	var legs: Array[Node3D] = []
	for key: StringName in [&"leg_fl", &"leg_fr", &"leg_rl", &"leg_rr"]:
		var node: Node3D = animator.get_pivot(key)
		if node != null:
			legs.append(node)
	return legs


func _max_leg_abs(legs: Array[Node3D]) -> float:
	var peak: float = 0.0
	for leg: Node3D in legs:
		peak = maxf(peak, absf(leg.rotation.x))
	return peak


## Advances presenter idle frames and returns tail sway range plus leg peak.
func _idle_frames(presenter: HeroMountPresenter, animator: HeroMountAnimator, frames: int) -> Dictionary:
	var tail: Node3D = animator.get_pivot(&"tail")
	var neck: Node3D = animator.get_pivot(&"neck")
	var legs: Array[Node3D] = _leg_nodes(animator)
	var tail_values: Array[float] = []
	var neck_min: float = 0.0
	var neck_max: float = 0.0
	var leg_peak: float = 0.0
	for _i: int in range(frames):
		presenter.advance(DT)
		tail_values.append(tail.rotation.z)
		neck_min = minf(neck_min, neck.rotation.x)
		neck_max = maxf(neck_max, neck.rotation.x)
		leg_peak = maxf(leg_peak, _max_leg_abs(legs))
	return {"tails": tail_values, "neck": neck_max - neck_min, "leg_peak": leg_peak}


func _spread(values: Array) -> float:
	var lo: float = 0.0
	var hi: float = 0.0
	for raw: Variant in values:
		var value: float = float(raw)
		lo = minf(lo, value)
		hi = maxf(hi, value)
	return hi - lo


## Steps the hero through request_hero_move_input and advances the presenter.
func _drive(world: Node, hero: SkirmishUnitEntity, presenter: HeroMountPresenter, animator: HeroMountAnimator, direction: Vector3, look: Vector3, frames: int, sprint: bool, turn_rate: float = 0.0) -> Dictionary:
	var legs: Array[Node3D] = _leg_nodes(animator)
	var body: Node3D = animator.get_pivot(&"body")
	var gaits: Dictionary = {}
	var leg_peak: float = 0.0
	var bob_peak: float = 0.0
	var pitch_peak: float = 0.0
	var lean_peak: float = 0.0
	var base_yaw: float = SkirmishHeroRules.get_facing_yaw(look) if look != Vector3.ZERO else 0.0
	for index: int in range(frames):
		var use_look: Vector3 = look
		if turn_rate != 0.0:
			use_look = Vector3(sin(base_yaw + turn_rate * index * DT), 0.0, cos(base_yaw + turn_rate * index * DT))
		world.call("request_hero_move_input", PLAYER, hero.entity_id, direction, use_look, DT, sprint)
		presenter.advance(DT)
		gaits[String(animator.get_gait_name())] = true
		leg_peak = maxf(leg_peak, _max_leg_abs(legs))
		bob_peak = maxf(bob_peak, body.position.y)
		pitch_peak = maxf(pitch_peak, absf(body.rotation.x))
		lean_peak = maxf(lean_peak, absf(animator.get_turn_lean()))
	return {"gaits": gaits, "leg_peak": leg_peak, "bob_peak": bob_peak, "pitch_peak": pitch_peak, "lean_peak": lean_peak}


func test_mounted_hero_animates_in_rts_view_and_stops_at_rest() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var presenter: HeroMountPresenter = match_scene.get_hero_mount_presenter()
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(presenter)
	assert_not_null(hero)
	if presenter == null or hero == null:
		return
	presenter.set_auto_process(false)
	assert_false(presenter.is_auto_processing())
	assert_true(bool(_toggle_mount(world).get("ok", false)), "world mount toggle succeeds")
	var visual_root: Node3D = hero.call("get_visual_root") as Node3D
	var rider: Node3D = visual_root.get_child(0) as Node3D
	var horse: Node3D = presenter.get_horse(PLAYER)
	var animator: HeroMountAnimator = presenter.get_animator(PLAYER)
	assert_not_null(horse)
	assert_not_null(animator)
	if horse == null or animator == null:
		return
	assert_true(presenter.is_mounted(PLAYER))
	assert_almost_eq(rider.position.y, presenter.get_seat_lift(), 0.001, "rider lifted onto the saddle")
	assert_greater(float(PlaceholderPalette.count_meshes(horse)), 45.0, "rigged horse keeps its parts plus gripping rider legs")
	for leg_name: String in ["QuadLegFL", "QuadLegFR", "QuadLegRL", "QuadLegRR", "NeckHead", "TailPivot", "RiderLegLeft", "RiderLegRight"]:
		var pivot: Node3D = horse.find_child(leg_name, true, false) as Node3D
		assert_not_null(pivot, "%s pivot exists" % leg_name)
		if pivot != null and leg_name.begins_with("QuadLeg"):
			assert_true(pivot.get_child_count() >= 3, "%s carries upper/lower/hoof meshes" % leg_name)
	assert_true(animator.is_transition_active(), "mount starts the rear/hop/land transition")
	assert_eq(animator.get_transition_kind(), &"mount")
	var body: Node3D = animator.get_pivot(&"body")
	var mount_hop: float = 0.0
	for _i: int in range(18):
		presenter.advance(DT)
		mount_hop = maxf(mount_hop, body.position.y)
	assert_false(animator.is_transition_active(), "mount transition completes in ~0.25 s")
	assert_greater(mount_hop, 0.06, "mount hop visibly lifts the body")
	assert_almost_eq(body.rotation.x, 0.0, 0.001, "landed body pitch back at rest")
	var legs: Array[Node3D] = _leg_nodes(animator)
	assert_almost_eq(_max_leg_abs(legs), 0.0, 0.0001, "legs planted after the mount settle")
	assert_eq(animator.get_gait_name(), &"idle")
	# Idle in RTS view: tail/head move, legs stay planted, hero stays put.
	var hero_rest: Vector3 = hero.global_position
	var idle: Dictionary = _idle_frames(presenter, animator, 90)
	assert_greater(_spread(idle["tails"] as Array), 0.05, "idle tail sways in RTS view")
	assert_greater(float(idle["neck"]), 0.02, "idle head nods")
	assert_almost_eq(float(idle["leg_peak"]), 0.0, 0.0001, "no leg stride while standing still")
	assert_almost_eq(hero.global_position.x, hero_rest.x, 0.001, "animation never moves the hero")
	assert_almost_eq(hero.global_position.z, hero_rest.z, 0.001)
	# RTS movement (+Z): displacement drives the gait into canter.
	var start_pos: Vector3 = hero.global_position
	var run: Dictionary = _drive(world, hero, presenter, animator, Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, 1.0), 45, false)
	var moved: Vector3 = hero.global_position - start_pos
	moved.y = 0.0
	assert_greater(moved.length(), 2.0, "hero moved through the world during the drive")
	var gaits: Dictionary = run["gaits"] as Dictionary
	assert_true(gaits.has("canter"), "normal mounted speed reaches canter (gaits: %s)" % str(gaits.keys()))
	assert_true(gaits.has("walk") or gaits.has("trot"), "gait ramps through lower tiers from rest")
	assert_greater(float(run["leg_peak"]), 0.35, "horse legs visibly swing while the mounted hero moves")
	assert_greater(float(run["bob_peak"]), 0.02, "body bobs while cantering")
	assert_greater(float(run["pitch_peak"]), 0.008, "body pitches while cantering")
	assert_true(bool(world.call("is_hero_mounted", PLAYER)), "animation does not alter the authoritative mount state")
	# Stop: hero stands still -> gait decays to idle and legs return near rest.
	var stop_pos: Vector3 = hero.global_position
	for _i: int in range(60):
		presenter.advance(DT)
	assert_eq(animator.get_gait_name(), &"idle", "stopped horse idles")
	assert_true(_max_leg_abs(legs) < 0.03, "leg pivots return near rest when stopped (%.3f)" % _max_leg_abs(legs))
	assert_almost_eq(body.rotation.x, 0.0, 0.001, "body pitch settles after stop")
	assert_almost_eq(hero.global_position.x, stop_pos.x, 0.001)
	assert_almost_eq(rider.position.y, presenter.get_seat_lift(), 0.001, "rider lift stays stable through idle/gait/stop")
	assert_true(horse.get_parent() == visual_root, "horse stays parented under the hero VisualRoot")


func test_mounted_gallop_and_turn_lean_in_hero_mode_view() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var presenter: HeroMountPresenter = match_scene.get_hero_mount_presenter()
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(presenter)
	assert_not_null(controller)
	assert_not_null(hero)
	if presenter == null or controller == null or hero == null:
		return
	presenter.set_auto_process(false)
	assert_true(controller.enter_hero_mode(), "hero mode camera activates")
	assert_true(controller.is_hero_mode_active())
	assert_true(bool(_toggle_mount(world).get("ok", false)), "world mount toggle succeeds")
	assert_true(controller.is_hero_mode_active(), "mounting keeps hero mode active")
	var animator: HeroMountAnimator = presenter.get_animator(PLAYER)
	assert_not_null(animator)
	if animator == null:
		return
	for _i: int in range(18):
		presenter.advance(DT)
	assert_false(animator.is_transition_active(), "mount settle finishes before riding")
	var visual_root: Node3D = hero.call("get_visual_root") as Node3D
	var rider: Node3D = visual_root.get_child(0) as Node3D
	assert_almost_eq(rider.position.y, presenter.get_seat_lift(), 0.001, "rider stays lifted in hero mode")
	# Sprint forward relative to camera yaw: ratio ~1.35 -> gallop.
	var cam_yaw: float = controller.get_yaw_radians()
	var forward: Vector3 = SkirmishHeroRules.get_forward_from_yaw(cam_yaw)
	var start: Vector3 = hero.global_position
	var gallop: Dictionary = _drive(world, hero, presenter, animator, forward, forward, 50, true)
	var moved: Vector3 = hero.global_position - start
	moved.y = 0.0
	assert_greater(moved.length(), 4.0, "sprinting hero covers ground in hero mode")
	assert_true((gallop["gaits"] as Dictionary).has("gallop"), "sprint reaches gallop (gaits: %s)" % str((gallop["gaits"] as Dictionary).keys()))
	assert_greater(float(gallop["leg_peak"]), 0.70, "gallop legs swing widely")
	assert_greater(float(gallop["bob_peak"]), 0.04, "gallop bobs the body more than canter")
	assert_almost_eq(rider.position.y, presenter.get_seat_lift(), 0.001, "rider offset stays stable through gallop")
	# Turn while moving (camera/look sweeps ~5 rad/s): horse banks into the turn.
	var turn: Dictionary = _drive(world, hero, presenter, animator, forward, forward, 24, true, 5.2)
	assert_greater(float(turn["lean_peak"]), 0.06, "horse leans into a moving turn (%.3f)" % float(turn["lean_peak"]))
	assert_greater(absf(animator.get_turn_lean()), 0.03, "turn lean holds while the yaw keeps changing")
	assert_true(presenter.is_mounted(PLAYER))
	assert_true(controller.is_hero_mode_active())
	controller.set_controls_enabled(false)
	assert_false(controller.is_hero_mode_active(), "exiting hero mode leaves the horse mounted")
	assert_true(presenter.is_mounted(PLAYER), "RTS camera keeps the mount presenter active")


func test_dismount_and_death_remove_horse_and_stop_animation() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node = match_scene.get_world()
	var presenter: HeroMountPresenter = match_scene.get_hero_mount_presenter()
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(presenter)
	assert_not_null(hero)
	if presenter == null or hero == null:
		return
	presenter.set_auto_process(false)
	var visual_root: Node3D = hero.call("get_visual_root") as Node3D
	var rider: Node3D = visual_root.get_child(0) as Node3D
	assert_true(bool(_toggle_mount(world).get("ok", false)), "mount toggle succeeds")
	_advance_world(world, 2.2)
	var first_animator: HeroMountAnimator = presenter.get_animator(PLAYER)
	assert_not_null(first_animator)
	if first_animator == null:
		return
	var ride_dir: Vector3 = Vector3(1.0, 0.0, 0.35).normalized()
	for _i: int in range(30):
		world.call("request_hero_move_input", PLAYER, hero.entity_id, ride_dir, ride_dir, DT, true)
		presenter.advance(DT)
	assert_true(_max_leg_abs(_leg_nodes(first_animator)) > 0.3, "legs swing while galloping before dismount")
	# Dismount: horse node removed, rider restored, animator gone, advance is safe.
	assert_true(bool(_toggle_mount(world).get("ok", false)), "dismount toggle succeeds")
	assert_false(bool(world.call("is_hero_mounted", PLAYER)))
	assert_false(presenter.is_mounted(PLAYER), "presenter clears the mount")
	assert_null(presenter.get_horse(PLAYER), "horse node released on dismount")
	assert_null(presenter.get_animator(PLAYER), "animator released on dismount")
	assert_null(visual_root.get_node_or_null("MountHorse"), "mount node removed from VisualRoot")
	assert_almost_eq(rider.position.y, 0.0, 0.001, "rider lowered back to the ground")
	presenter.advance(0.5)
	presenter.sync_now()
	assert_null(presenter.get_animator(PLAYER), "no animation is created while unmounted")
	# Remount (after the toggle cooldown), gallop, then die mid-stride.
	_advance_world(world, 2.2)
	assert_true(bool(_toggle_mount(world).get("ok", false)), "remount toggle succeeds")
	_advance_world(world, 2.2)
	var second_animator: HeroMountAnimator = presenter.get_animator(PLAYER)
	assert_not_null(second_animator)
	assert_true(second_animator != first_animator, "remount binds a fresh animator")
	var second_horse: Node3D = presenter.get_horse(PLAYER)
	assert_not_null(second_horse)
	if second_animator == null or second_horse == null:
		return
	# Ride back along the same clear lane (reverse) so late frames cannot hit
	# an obstacle and silently fall back to walk.
	var saw_gallop: bool = false
	var gallop_leg_peak: float = 0.0
	for _i: int in range(40):
		world.call("request_hero_move_input", PLAYER, hero.entity_id, -ride_dir, -ride_dir, DT, true)
		presenter.advance(DT)
		saw_gallop = saw_gallop or second_animator.get_gait_name() == &"gallop"
		gallop_leg_peak = maxf(gallop_leg_peak, _max_leg_abs(_leg_nodes(second_animator)))
	assert_true(saw_gallop, "remounted sprint reaches gallop")
	assert_greater(gallop_leg_peak, 0.50, "gallop legs swing widely before death")
	world.call("_apply_damage_to_entity", hero, 100000.0)
	presenter.advance(DT)
	assert_false(presenter.is_mounted(PLAYER), "death clears the mount visual")
	assert_null(presenter.get_horse(PLAYER))
	assert_null(presenter.get_animator(PLAYER), "death stops and releases the animator")
	assert_true(second_horse.get_parent() == null, "dead hero's horse is detached from VisualRoot")
	var dead_leg: Node3D = second_animator.get_pivot(&"leg_fl")
	var dead_leg_rot: float = dead_leg.rotation.x if dead_leg != null else 0.0
	presenter.advance(0.5)
	assert_null(presenter.get_animator(PLAYER), "advance after death stays empty")
	if dead_leg != null:
		assert_almost_eq(dead_leg.rotation.x, dead_leg_rot, 0.0001, "released horse rig is no longer animated")
	if is_instance_valid(visual_root):
		assert_null(visual_root.get_node_or_null("MountHorse"), "dead hero has no horse node")
	# Paid recall spawns an unmounted hero with no stale animator; remount works.
	var cost: Dictionary = world.call("get_hero_recall_cost", PLAYER) as Dictionary
	var inventory: ResourceInventory = (world.get("_economies") as Dictionary).get(PLAYER) as ResourceInventory
	if inventory != null:
		for key: Variant in cost.keys():
			inventory.add(StringName(String(key)), int(cost[key]))
	var recall: Dictionary = world.call("request_recall_hero", PLAYER) as Dictionary
	assert_true(bool(recall.get("ok", false)), "paid recall succeeds")
	await wait_physics_frames(2)
	_advance_world(world, 2.2)
	var recalled: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(recalled)
	assert_false(presenter.is_mounted(PLAYER), "recalled hero starts unmounted")
	assert_null(presenter.get_animator(PLAYER))
	_advance_world(world, 2.2)
	assert_true(bool(_toggle_mount(world).get("ok", false)), "recalled hero can mount")
	presenter.sync_now()
	assert_true(presenter.is_mounted(PLAYER), "presenter shows the horse after recall")
	var third: HeroMountAnimator = presenter.get_animator(PLAYER)
	assert_not_null(third, "recalled remount gets a fresh animator")
	if third != null:
		assert_true(third.is_transition_active(), "recalled remount plays the mount transition")
