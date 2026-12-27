extends "res://tests/framework/test_case.gd"
## Integration tests for wild animal (deer/boar) presentation: real
## ResourceNodeEntity nodes with pivoted frontier models, scripted behaviour
## getters and the SkirmishAnimationController's wild tracker alongside sheep.

const DEER_ID: int = 9101
const BOAR_ID: int = 9102
const SHEEP_ID: int = 9103


class ThreatStub:
	extends Node3D
	var alive: bool = true

	func is_alive() -> bool:
		return alive


class StubWorld:
	extends Node3D
	signal entity_spawned(entity: Node3D)
	signal entity_removed(entity_id: int)
	signal unit_trained(unit: Node3D)
	signal harvest_strike(node_id: int, kind: StringName, strike_kind: StringName, hits_done: int, hits_total: int, ground_pos: Vector3)
	var selectables: Array = []
	var resource_nodes: Array = []

	func get_selectables() -> Array:
		return selectables

	func get_resource_nodes() -> Array:
		return resource_nodes


class ScriptedWild:
	extends ResourceNodeEntity
	var scripted_mode: StringName = &"graze"
	var scripted_ratio: float = 0.0
	var scripted_moving: bool = false

	func get_behavior_mode() -> StringName:
		return scripted_mode

	func get_behavior_speed_ratio() -> float:
		return scripted_ratio

	func was_moving_this_tick() -> bool:
		return scripted_moving

	func advance_behavior(_delta: float, _units: Array, _map_context: Variant = null) -> int:
		return 0


class CountPulseWild:
	extends ScriptedWild
	var attack_pulses: int = 0

	func get_attack_pulse_count() -> int:
		return attack_pulses


class BoolPulseWild:
	extends ScriptedWild
	var pulse_flag: bool = false

	func get_attack_pulse() -> bool:
		return pulse_flag


class CountdownPulseWild:
	extends ScriptedWild
	var countdown: float = 1.4

	func get_attack_serial() -> float:
		return countdown


func _context() -> Dictionary:
	return {
		"bounds": Rect2(-100.0, -100.0, 200.0, 200.0),
		"is_dry": func(_x: float, _z: float) -> bool: return true,
	}


func _wild(kind: StringName, entity_id: int, pos: Vector3 = Vector3.ZERO) -> ResourceNodeEntity:
	var node := ResourceNodeEntity.new()
	node.position = pos
	node.setup_with_home(entity_id, kind, 150, pos)
	add_root_node(node)
	return node


func _scripted(kind: StringName, entity_id: int, pos: Vector3 = Vector3.ZERO, node_script: GDScript = null) -> ScriptedWild:
	var node: ScriptedWild
	if node_script != null:
		node = node_script.new() as ScriptedWild
	else:
		node = ScriptedWild.new()
	node.position = pos
	node.setup_with_home(entity_id, kind, 150, pos)
	add_root_node(node)
	return node


func _world_with(nodes: Array) -> StubWorld:
	var world := StubWorld.new()
	world.name = "WildPresentationStubWorld"
	add_root_node(world)
	world.selectables = nodes.duplicate()
	world.resource_nodes = nodes.duplicate()
	return world


func _controller_for(world: StubWorld) -> SkirmishAnimationController:
	var controller := SkirmishAnimationController.new()
	controller.name = "WildAnimations"
	controller.set_auto_process(false)
	add_root_node(controller)
	controller.configure(world)
	return controller


func _advance(controller: SkirmishAnimationController, seconds: float, step: float = 0.05) -> void:
	var elapsed: float = 0.0
	while elapsed < seconds - 0.000001:
		controller.advance(minf(step, seconds - elapsed))
		elapsed += step


func _pivot(node: Node, pivot_name: String) -> Node3D:
	return node.find_child(pivot_name, true, false) as Node3D


func _finite_snapshot(snapshot: Dictionary) -> bool:
	for key: String in snapshot.keys():
		var value: Variant = snapshot[key]
		if value is float and not is_finite(float(value)):
			return false
	return true


func test_controller_tracks_deer_and_boar_alongside_sheep_without_breaking_sheep_counts() -> void:
	var sheep: ResourceNodeEntity = _wild(&"sheep", SHEEP_ID, Vector3(-9.0, 0.0, 4.0))
	var deer: ResourceNodeEntity = _wild(&"deer", DEER_ID, Vector3(2.0, 0.0, 3.0))
	var boar: ResourceNodeEntity = _wild(&"boar", BOAR_ID, Vector3(-2.0, 0.0, -3.0))
	var world: StubWorld = _world_with([sheep, deer, boar])
	var controller: SkirmishAnimationController = _controller_for(world)
	assert_eq(controller.get_tracked_count(), 0, "resource nodes do not enter unit/building tracking")
	assert_eq(controller.get_tracked_animal_count(), 1, "sheep counter still counts sheep only")
	assert_eq(controller.get_tracked_wild_animal_count(), 2, "wild counter tracks deer and boar separately")
	var sheep_anim: SheepAnimator = controller.get_sheep_animator_for(SHEEP_ID)
	var deer_anim: WildAnimalAnimator = controller.get_wild_animal_animator_for(DEER_ID)
	var boar_anim: WildAnimalAnimator = controller.get_wild_animal_animator_for(BOAR_ID)
	assert_not_null(sheep_anim, "sheep still gets its animator")
	assert_not_null(deer_anim, "deer gets a wild animator")
	assert_not_null(boar_anim, "boar gets a wild animator")
	if sheep_anim == null or deer_anim == null or boar_anim == null:
		return
	assert_true(sheep_anim.is_bound(), "sheep animator bound to sheep pivots")
	assert_true(deer_anim.is_bound(), "deer animator bound to VisualRoot pivots")
	assert_true(boar_anim.is_bound(), "boar animator bound to VisualRoot pivots")
	assert_eq(deer_anim.get_kind(), &"deer", "deer animator kind")
	assert_eq(boar_anim.get_kind(), &"boar", "boar animator kind")
	assert_null(controller.get_wild_animal_animator_for(SHEEP_ID), "wild query ignores sheep")
	assert_null(controller.get_sheep_animator_for(DEER_ID), "sheep query ignores deer")
	assert_null(controller.get_sheep_animator_for(BOAR_ID), "sheep query ignores boar")
	# All three animators advance on the same controlled clock.
	_advance(controller, 1.2, 0.05)
	var sheep_snap: Dictionary = sheep_anim.get_pivot_snapshot()
	var deer_snap: Dictionary = deer_anim.get_pivot_snapshot()
	var boar_snap: Dictionary = boar_anim.get_pivot_snapshot()
	assert_eq(sheep_anim.get_mode(), &"graze", "sheep keeps grazing")
	assert_true(absf(float(sheep_snap["neck_pitch"])) > 0.01 or absf(float(sheep_snap["body_bob"])) > 0.001, "sheep pose still animates")
	assert_eq(deer_anim.get_mode(), &"graze", "idle deer defaults to graze mode")
	assert_eq(boar_anim.get_mode(), &"graze", "idle boar maps placeholder idle to rooting graze")
	assert_true(float(deer_snap["head_pitch"]) > 0.1, "deer graze lowers the head on the real model")
	assert_true(float(boar_snap["head_pitch"]) > 0.1, "boar graze roots with head low")
	assert_true(_finite_snapshot(deer_snap) and _finite_snapshot(boar_snap), "wild snapshots finite")
	var deer_body: Node3D = _pivot(deer.get_visual_root(), "body")
	assert_not_null(deer_body, "deer live model still exposes body pivot")
	assert_true(absf(deer_body.rotation.x) > 0.01, "deer body pivot actually posed")
	# Farm count queries stay stable after another refresh.
	controller.refresh_from_world()
	assert_eq(controller.get_tracked_animal_count(), 1, "sheep count stable after refresh")
	assert_eq(controller.get_tracked_wild_animal_count(), 2, "wild count stable after refresh")
	assert_eq(controller.get_wild_animal_animator_for(DEER_ID), deer_anim, "animator instance reused across refresh")


func test_real_deer_flee_ticks_drive_flee_gait_and_settle_back_to_graze() -> void:
	var deer: ResourceNodeEntity = _wild(&"deer", DEER_ID, Vector3.ZERO)
	var threat := ThreatStub.new()
	threat.position = Vector3(0.0, 0.0, 1.8)
	add_root_node(threat)
	var world: StubWorld = _world_with([deer])
	var controller: SkirmishAnimationController = _controller_for(world)
	var animator: WildAnimalAnimator = controller.get_wild_animal_animator_for(DEER_ID)
	assert_not_null(animator, "deer tracked")
	if animator == null:
		return
	var context: Dictionary = _context()
	var start_pos: Vector3 = deer.global_position
	var phase_start: float = float(animator.get_pivot_snapshot()["stride_phase"])
	var peak_leg: float = 0.0
	var peak_pitch: float = -99.0
	var saw_alert_mode: bool = false
	var saw_flee_mode: bool = false
	# Authoritative deer: 0.35 s alert, then 2.6 s of bolting away from the threat.
	for _tick_index: int in range(14):
		deer.advance_behavior(0.12, [threat], context)
		var before_controller: Vector3 = deer.global_position
		controller.advance(0.12)
		assert_true(deer.global_position.is_equal_approx(before_controller), "controller never moves the deer")
		var snap: Dictionary = animator.get_pivot_snapshot()
		if animator.get_mode() == &"alert":
			saw_alert_mode = true
		if animator.get_mode() == &"flee":
			saw_flee_mode = true
		peak_leg = maxf(peak_leg, absf(float(snap["leg_fl"])))
		peak_pitch = maxf(peak_pitch, float(snap["body_pitch"]))
	assert_true(saw_alert_mode, "threatened real deer alerts before bolting")
	assert_true(deer.global_position.distance_to(start_pos) > 1.0, "deer actually fled from the threat")
	assert_true(saw_flee_mode, "threatened real deer enters flee mode and drives the animator")
	assert_eq(animator.get_mode(), &"flee", "animator stays in flee while the deer is still bolting")
	var flee_snap: Dictionary = animator.get_pivot_snapshot()
	assert_true(bool(flee_snap["moving"]), "flee passes moving=true to the animator")
	assert_true(float(flee_snap["speed_ratio"]) > 1.0, "flee reads the real behaviour speed ratio")
	assert_true(peak_leg > 0.2, "deer flee bounds with large leg swings (peak %.2f)" % peak_leg)
	assert_true(peak_pitch > 0.1, "deer flee leans the body forward (peak %.2f)" % peak_pitch)
	var phase_flee: float = float(flee_snap["stride_phase"])
	assert_true(absf(wrapf(phase_flee - phase_start, -PI, PI)) > 0.3, "flee stride phase advanced while fleeing")
	# Threat leaves: deer finishes its flee timer, settles, then grazes in place.
	threat.position = Vector3(60.0, 0.0, 0.0)
	var grazing_ticks: int = 0
	for _settle_index: int in range(40):
		deer.advance_behavior(0.15, [threat], context)
		controller.advance(0.15)
		if deer.get_behavior_mode() == &"graze":
			grazing_ticks += 1
			if grazing_ticks >= 3:
				break
		else:
			grazing_ticks = 0
	assert_true(grazing_ticks >= 3, "deer finishes fleeing and settles into a graze rest")
	assert_eq(animator.get_mode(), &"graze", "stopped deer returns to graze")
	var stopped_snap: Dictionary = animator.get_pivot_snapshot()
	assert_false(bool(stopped_snap["moving"]), "stationary deer is not marked moving")
	var phase_stopped: float = float(stopped_snap["stride_phase"])
	# Once stopped the stride phase is frozen and legs settle back to standing.
	_advance(controller, 1.2, 0.05)
	var rested_snap: Dictionary = animator.get_pivot_snapshot()
	assert_almost_eq(float(rested_snap["stride_phase"]), phase_stopped, 0.0001, "stride phase freezes once deer stops")
	assert_almost_eq(float(rested_snap["leg_fl"]), 0.0, 0.01, "deer legs settle after stopping")
	# The graze cycle keeps lowering the head to the grass (look-around windows
	# lift it briefly, so sample a whole 9 s cycle instead of one instant).
	var graze_head_peak: float = -99.0
	for _graze_index: int in range(95):
		controller.advance(0.1)
		graze_head_peak = maxf(graze_head_peak, float(animator.get_pivot_snapshot()["head_pitch"]))
	assert_true(graze_head_peak > 0.3, "settled deer resumes head-down grazing (peak %.2f)" % graze_head_peak)


func test_real_boar_melee_pulse_drives_attack_lunge() -> void:
	var boar: ResourceNodeEntity = _wild(&"boar", BOAR_ID, Vector3.ZERO)
	var intruder := ThreatStub.new()
	intruder.position = Vector3(0.0, 0.0, 1.2)
	add_root_node(intruder)
	var world: StubWorld = _world_with([boar])
	var controller: SkirmishAnimationController = _controller_for(world)
	var animator: WildAnimalAnimator = controller.get_wild_animal_animator_for(BOAR_ID)
	assert_not_null(animator, "real boar tracked")
	if animator == null:
		return
	var context: Dictionary = _context()
	var peak_attack: float = 0.0
	var saw_attack_mode: bool = false
	var saw_pulse: bool = false
	# Boar turns on an intruder within reach and gores it every 1.4 s.
	for _tick_index: int in range(18):
		var start_pos: Vector3 = boar.global_position
		boar.advance_behavior(0.1, [intruder], context)
		controller.advance(0.1)
		assert_true(boar.global_position.is_equal_approx(start_pos), "controller never repositions the boar")
		if boar.get_attack_pulse_count() > 0:
			saw_pulse = true
		if animator.get_mode() == &"attack":
			saw_attack_mode = true
		peak_attack = maxf(peak_attack, float(animator.get_pivot_snapshot()["attack"]))
	assert_true(saw_attack_mode, "real boar melee mode reaches the animator as attack")
	assert_true(saw_pulse, "real boar gore incremented get_attack_pulse_count")
	assert_true(peak_attack > 0.1, "real boar gore pulse drives the tusk lunge (peak %.2f)" % peak_attack)
	assert_true(float(animator.get_pivot_snapshot()["head_pitch"]) > 0.1, "attacking boar keeps tusks lowered")


func test_scripted_boar_charge_alert_attack_and_return_drive_animator_modes() -> void:
	var boar: ScriptedWild = _scripted(&"boar", BOAR_ID, Vector3.ZERO, CountPulseWild)
	var world: StubWorld = _world_with([boar])
	var controller: SkirmishAnimationController = _controller_for(world)
	var animator: WildAnimalAnimator = controller.get_wild_animal_animator_for(BOAR_ID)
	assert_not_null(animator, "scripted boar tracked")
	if animator == null:
		return
	# Charge: moving, fast ratio, turning yaw and body shake.
	boar.scripted_mode = &"charge"
	boar.scripted_ratio = 1.6
	boar.scripted_moving = true
	var charge_leg_peak: float = 0.0
	var charge_pitch_peak: float = -99.0
	for _tick_index: int in range(16):
		boar.position += Vector3(0.0, 0.0, 0.2)
		boar.rotation.y += 0.06
		controller.advance(0.05)
		var snap: Dictionary = animator.get_pivot_snapshot()
		charge_leg_peak = maxf(charge_leg_peak, absf(float(snap["leg_fl"])))
		charge_pitch_peak = maxf(charge_pitch_peak, float(snap["body_pitch"]))
	assert_eq(animator.get_mode(), &"charge", "charge mode reaches animator")
	var charge_snap: Dictionary = animator.get_pivot_snapshot()
	assert_true(bool(charge_snap["moving"]), "charge moving flag set")
	assert_almost_eq(float(charge_snap["speed_ratio"]), 1.6, 0.001, "charge reads behaviour speed ratio")
	assert_true(charge_leg_peak > 0.2, "charge heavy gait swings legs (peak %.2f)" % charge_leg_peak)
	assert_true(charge_pitch_peak > 0.13, "charge leans forward hard (peak %.2f)" % charge_pitch_peak)
	assert_true(float(charge_snap["turn_lean"]) > 0.05, "yaw tracking feeds a turn lean while charging")
	# Alert: stationary tense pose with pawing leg.
	boar.scripted_mode = &"alert"
	boar.scripted_ratio = 0.0
	boar.scripted_moving = false
	_advance(controller, 0.6, 0.05)
	assert_eq(animator.get_mode(), &"alert", "alert mode reaches animator")
	var alert_snap: Dictionary = animator.get_pivot_snapshot()
	assert_false(bool(alert_snap["moving"]), "alert is stationary")
	assert_true(float(alert_snap["leg_fr"]) > 0.03, "alert paws without locomotion gait")
	assert_true(float(alert_snap["body_pitch"]) > 0.03, "alert holds a tense forward stance")
	# Attack: pulse counter triggers a short lunge, then decays.
	var count_boar: CountPulseWild = boar as CountPulseWild
	boar.scripted_mode = &"attack"
	count_boar.attack_pulses += 1
	controller.advance(0.05)
	assert_true(float(animator.get_pivot_snapshot()["attack"]) > 0.1, "pulse counter rise triggers lunge")
	_advance(controller, 0.45, 0.05)
	controller.advance(0.05)
	var spent_snap: Dictionary = animator.get_pivot_snapshot()
	assert_almost_eq(float(spent_snap["attack"]), 0.0, 0.02, "single counter pulse decays without re-triggering")
	count_boar.attack_pulses += 1
	controller.advance(0.05)
	assert_true(float(animator.get_pivot_snapshot()["attack"]) > 0.1, "next counter rise re-triggers lunge")
	_advance(controller, 0.6, 0.05)
	assert_almost_eq(float(animator.get_pivot_snapshot()["attack"]), 0.0, 0.02, "lunge decays again")
	# Returning: calm walk mode with a slower ratio.
	boar.scripted_mode = &"return"
	boar.scripted_ratio = 0.7
	boar.scripted_moving = true
	for _tick_index: int in range(10):
		boar.position += Vector3(0.0, 0.0, 0.12)
		controller.advance(0.05)
	assert_eq(animator.get_mode(), &"return", "return mode reaches animator")
	var return_snap: Dictionary = animator.get_pivot_snapshot()
	assert_true(bool(return_snap["moving"]), "return walks")
	assert_true(float(return_snap["head_pitch"]) < float(charge_snap["head_pitch"]), "return lifts head calmer than charge")
	assert_true(float(return_snap["body_pitch"]) < float(charge_snap["body_pitch"]), "return relaxes body lean")
	# Hit reaction: health drop and harvest strike both flinch briefly.
	var before_health: float = boar.get_health()
	assert_false(boar.apply_damage(1.0), "non-lethal damage keeps boar alive")
	assert_true(boar.get_health() < before_health, "health actually dropped")
	controller.advance(0.05)
	assert_true(float(animator.get_pivot_snapshot()["hit"]) > 0.02, "health drop triggers hit flinch")
	_advance(controller, 0.6, 0.05)
	assert_almost_eq(float(animator.get_pivot_snapshot()["hit"]), 0.0, 0.02, "hit flinch decays")
	world.harvest_strike.emit(BOAR_ID, &"boar", &"hunt", 1, 3, boar.global_position)
	controller.advance(0.05)
	assert_true(float(animator.get_pivot_snapshot()["hit"]) > 0.02, "harvest strike triggers hit flinch")
	_advance(controller, 0.6, 0.05)
	# Death: carcass mode leaves the animator static even though tracked.
	assert_true(boar.apply_damage(9999.0), "lethal damage enters carcass")
	assert_true(boar.is_carcass(), "boar is a carcass")
	_advance(controller, 0.5, 0.05)
	var carcass_anim: WildAnimalAnimator = controller.get_wild_animal_animator_for(BOAR_ID)
	assert_not_null(carcass_anim, "carcass record remains tracked while node is valid")
	if carcass_anim != null:
		assert_false(carcass_anim.is_bound(), "carcass fallback model has no pivots, animator unbound")
		assert_eq(carcass_anim.get_mode(), &"carcass", "unbound animator still reports carcass mode")
	assert_eq(controller.get_tracked_wild_animal_count(), 1, "carcass still counted while node valid")


func test_boolean_and_countdown_attack_getters_do_not_false_trigger() -> void:
	var flag_boar: BoolPulseWild = _scripted(&"boar", BOAR_ID, Vector3.ZERO, BoolPulseWild) as BoolPulseWild
	var flag_world: StubWorld = _world_with([flag_boar])
	var flag_controller: SkirmishAnimationController = _controller_for(flag_world)
	var flag_anim: WildAnimalAnimator = flag_controller.get_wild_animal_animator_for(BOAR_ID)
	assert_not_null(flag_anim, "bool pulse boar tracked")
	if flag_anim == null:
		return
	# Alert mode has no auto pulse cycle, isolating the boolean rising edge.
	flag_boar.scripted_mode = &"alert"
	flag_controller.advance(0.05)
	assert_almost_eq(float(flag_anim.get_pivot_snapshot()["attack"]), 0.0, 0.001, "alert mode has no attack without a pulse")
	flag_boar.pulse_flag = true
	flag_controller.advance(0.05)
	assert_true(float(flag_anim.get_pivot_snapshot()["attack"]) > 0.1, "false -> true bool pulse triggers lunge")
	_advance(flag_controller, 0.6, 0.05)
	var held: float = float(flag_anim.get_pivot_snapshot()["attack"])
	assert_true(held < 0.03, "held true flag does not retrigger every tick (%.3f)" % held)
	flag_boar.pulse_flag = false
	flag_controller.advance(0.05)
	flag_boar.pulse_flag = true
	flag_controller.advance(0.05)
	assert_true(float(flag_anim.get_pivot_snapshot()["attack"]) > 0.1, "new rising edge re-triggers lunge")
	# Falling countdown values are ignored (only rising counters are attack pulses).
	var timer_boar: CountdownPulseWild = _scripted(&"boar", BOAR_ID + 50, Vector3(5.0, 0.0, 0.0), CountdownPulseWild) as CountdownPulseWild
	var timer_world: StubWorld = _world_with([timer_boar])
	var timer_controller: SkirmishAnimationController = _controller_for(timer_world)
	var timer_anim: WildAnimalAnimator = timer_controller.get_wild_animal_animator_for(BOAR_ID + 50)
	assert_not_null(timer_anim, "countdown boar tracked")
	if timer_anim == null:
		return
	timer_boar.scripted_mode = &"alert"
	timer_controller.advance(0.05)
	for _tick_index: int in range(10):
		timer_boar.countdown = maxf(timer_boar.countdown - 0.1, 0.0)
		timer_controller.advance(0.05)
	assert_almost_eq(float(timer_anim.get_pivot_snapshot()["attack"]), 0.0, 0.01, "decreasing countdown never fires an attack pulse")


func test_alive_visual_rebuild_rebinds_and_removal_retires_wild_records() -> void:
	var sheep: ResourceNodeEntity = _wild(&"sheep", SHEEP_ID, Vector3(-6.0, 0.0, 2.0))
	var deer: ResourceNodeEntity = _wild(&"deer", DEER_ID, Vector3(1.0, 0.0, 1.0))
	var boar: ResourceNodeEntity = _wild(&"boar", BOAR_ID, Vector3(-1.0, 0.0, -1.0))
	var world: StubWorld = _world_with([sheep, deer, boar])
	var controller: SkirmishAnimationController = _controller_for(world)
	_advance(controller, 0.4, 0.05)
	var deer_anim: WildAnimalAnimator = controller.get_wild_animal_animator_for(DEER_ID)
	assert_not_null(deer_anim, "deer animator exists")
	if deer_anim == null:
		return
	assert_true(deer_anim.is_bound(), "deer animator bound before rebuild")
	var old_model: Node3D = deer.get_visual_root().get_child(0) as Node3D
	deer.call("_refresh_visual")
	var new_model: Node3D = deer.get_visual_root().get_child(0) as Node3D
	assert_true(new_model != null and new_model != old_model, "visual rebuild swaps the model subtree")
	assert_eq(controller.get_wild_animal_animator_for(DEER_ID), deer_anim, "rebuild keeps the same animator instance")
	assert_true(deer_anim.is_bound(), "visual_rebuilt signal rebinds the animator to the new pivoted model")
	var rebuilt_body: Node3D = _pivot(deer.get_visual_root(), "body")
	assert_not_null(rebuilt_body, "rebuilt deer model still has body pivot")
	_advance(controller, 0.5, 0.05)
	assert_true(rebuilt_body != null and absf(rebuilt_body.rotation.x) > 0.01, "rebuilt model animates again")
	# World entity_removed retires the wild record immediately; sheep untouched.
	world.selectables = [sheep, boar]
	world.resource_nodes = [sheep, boar]
	world.entity_removed.emit(DEER_ID)
	assert_eq(controller.get_tracked_wild_animal_count(), 1, "entity_removed retires only the deer")
	assert_null(controller.get_wild_animal_animator_for(DEER_ID), "removed deer animator query returns null")
	assert_eq(controller.get_tracked_animal_count(), 1, "sheep record unaffected by wild removal")
	assert_not_null(controller.get_sheep_animator_for(SHEEP_ID), "sheep animator still tracked")
	# A wild node freed without a signal is pruned on the next advance.
	world.selectables = [sheep]
	world.resource_nodes = [sheep]
	boar.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	controller.advance(0.05)
	assert_eq(controller.get_tracked_wild_animal_count(), 0, "freed boar record pruned on advance")
	assert_null(controller.get_wild_animal_animator_for(BOAR_ID), "freed boar animator query returns null")
	assert_eq(controller.get_tracked_animal_count(), 1, "sheep count still one after boar freed")
	# Detach clears wild and sheep records alike.
	controller.detach_all()
	assert_eq(controller.get_tracked_wild_animal_count(), 0, "detach clears wild tracker")
	assert_eq(controller.get_tracked_animal_count(), 0, "detach clears sheep records")


func test_visibility_provider_culls_wild_advances_and_syncs_baselines() -> void:
	var boar: CountPulseWild = _scripted(&"boar", BOAR_ID, Vector3.ZERO, CountPulseWild) as CountPulseWild
	var world: StubWorld = _world_with([boar])
	var gate: Dictionary = {"visible": false}
	var controller: SkirmishAnimationController = _controller_for(world)
	controller.set_visibility_provider(func(_center: Vector3, _radius: float) -> bool:
		return bool(gate["visible"])
	)
	var animator: WildAnimalAnimator = controller.get_wild_animal_animator_for(BOAR_ID)
	assert_not_null(animator, "hidden boar still tracked")
	if animator == null:
		return
	boar.scripted_mode = &"charge"
	boar.scripted_ratio = 1.6
	boar.scripted_moving = true
	for _tick_index: int in range(8):
		boar.position += Vector3(0.0, 0.0, 0.2)
		boar.rotation.y += 0.05
		controller.advance(0.05)
	var hidden_snap: Dictionary = animator.get_pivot_snapshot()
	assert_almost_eq(float(hidden_snap["leg_fl"]), 0.0, 0.0001, "culled boar does not animate legs")
	assert_almost_eq(float(hidden_snap["stride_phase"]), float(hidden_snap["stride_phase_offset"]), 0.0001, "culled boar does not advance stride")
	assert_almost_eq(float(hidden_snap["turn_lean"]), 0.0, 0.0001, "culled boar does not accumulate turn lean")
	assert_eq(animator.get_mode(), &"graze", "culled animator keeps its previous mode")
	# Changes while hidden are baselined, never replayed as pulses on reveal.
	assert_false(boar.apply_damage(1.0), "hidden damage non-lethal")
	boar.attack_pulses += 2
	controller.advance(0.05)
	boar.scripted_moving = false
	boar.scripted_mode = &"alert"
	gate["visible"] = true
	controller.advance(0.05)
	var revealed: Dictionary = animator.get_pivot_snapshot()
	assert_eq(animator.get_mode(), &"alert", "revealed boar resumes with current mode")
	assert_almost_eq(float(revealed["attack"]), 0.0, 0.001, "attack pulses from hidden time are not replayed")
	assert_almost_eq(float(revealed["hit"]), 0.0, 0.001, "damage from hidden time is not replayed")
	assert_almost_eq(float(revealed["stride_phase"]), float(hidden_snap["stride_phase"]), 0.0001, "no catch-up stride on reveal")
	assert_false(bool(revealed["moving"]), "no stale movement after reveal")
	# Visible again: new movement and pulses animate normally.
	boar.scripted_mode = &"charge"
	boar.scripted_ratio = 1.6
	boar.scripted_moving = true
	boar.attack_pulses += 1
	for _tick_index: int in range(6):
		boar.position += Vector3(0.0, 0.0, 0.2)
		controller.advance(0.05)
	var moving_snap: Dictionary = animator.get_pivot_snapshot()
	assert_eq(animator.get_mode(), &"charge", "visible boar charges again")
	assert_true(bool(moving_snap["moving"]), "visible boar moves again")
	assert_true(absf(float(moving_snap["stride_phase"]) - float(hidden_snap["stride_phase"])) > 0.3, "visible stride advances again")
	assert_true(float(moving_snap["attack"]) > 0.01 or float(moving_snap["leg_fl"]) > 0.05, "visible boar responds to new pulses/gait")
	# Clearing the provider propagates to the wild tracker and resumes advancing.
	gate["visible"] = false
	controller.advance(0.05)
	var before_clear: float = float(animator.get_pivot_snapshot()["stride_phase"])
	controller.clear_visibility_provider()
	boar.position += Vector3(0.0, 0.0, 0.2)
	controller.advance(0.05)
	assert_true(absf(float(animator.get_pivot_snapshot()["stride_phase"]) - before_clear) > 0.05, "clearing provider resumes wild animator")
