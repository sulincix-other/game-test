extends "res://tests/framework/test_case.gd"
## Pure domain tests for the aimed hero ranged attack: HeroDefinition data,
## validation, aim sanitizing, aim-cone target scoring, projectile travel math
## and cooldown helpers (SkirmishHeroRangedRules).

const HERO_PATHS: Array[String] = [
	"res://data/heroes/knight.tres",
	"res://data/heroes/crimson_knight.tres",
	"res://data/heroes/ironvale_warden.tres",
	"res://data/heroes/thornwood_huntmaster.tres",
	"res://data/heroes/dunescar_sandblade.tres",
	"res://data/heroes/aurelith_dawnmarshal.tres",
	"res://data/heroes/vanguard.tres",
]
const KNIGHT_PATH: String = "res://data/heroes/knight.tres"


func test_all_seven_heroes_are_valid_and_have_ranged_enabled() -> void:
	var kinds: Dictionary = {}
	var intervals: Dictionary = {}
	var hero_ids: Dictionary = {}
	for path: String in HERO_PATHS:
		var hero: HeroDefinition = load(path) as HeroDefinition
		assert_not_null(hero, "%s loads as HeroDefinition" % path)
		if hero == null:
			continue
		assert_true(hero.is_valid(), "%s validates: %s" % [path, str(hero.validate())])
		assert_true(hero.has_ranged_attack(), "%s has ranged enabled" % path)
		assert_greater(hero.ranged_damage, 0.0, "%s ranged_damage > 0" % path)
		assert_greater(hero.ranged_range, 3.0, "%s ranged range exceeds melee reach" % path)
		assert_greater(hero.ranged_interval, 0.0, "%s interval > 0" % path)
		assert_greater(hero.ranged_projectile_speed, 0.0, "%s projectile speed > 0" % path)
		assert_true(
			hero.ranged_aim_cone_degrees > 0.0 and hero.ranged_aim_cone_degrees <= 90.0,
			"%s aim cone is sane" % path
		)
		assert_true(
			UnitDefinition.VALID_DAMAGE_TYPES.has(hero.ranged_damage_type),
			"%s ranged damage type valid" % path
		)
		assert_true(
			SkirmishHeroRangedRules.VALID_PROJECTILE_KINDS.has(hero.ranged_projectile_kind),
			"%s projectile kind valid" % path
		)
		assert_true(hero.attack_damage > 0.0, "%s melee damage stays intact" % path)
		hero_ids[hero.hero_id] = true
		kinds[hero.ranged_projectile_kind] = true
		intervals[hero.ranged_interval] = true
	assert_eq(hero_ids.size(), 7, "seven distinct heroes")
	assert_eq(kinds.size(), 4, "arrow, bolt, dagger and javelin are all represented")
	assert_eq(intervals.size(), 7, "each hero has a distinct ranged interval")


func test_archetype_tuning_matches_weapon_fantasy_and_keeps_melee() -> void:
	var knight: HeroDefinition = load(KNIGHT_PATH) as HeroDefinition
	assert_almost_eq(knight.attack_damage, 18.0, 0.001, "knight melee damage unchanged")
	assert_almost_eq(knight.attack_range, 1.9, 0.001, "knight melee range unchanged")
	assert_almost_eq(knight.ranged_damage, 34.0, 0.001, "knight ranged damage buffed by ~30%")
	assert_eq(knight.ranged_projectile_kind, &"bolt", "knight uses a heavy crossbow bolt")
	var huntmaster: HeroDefinition = load("res://data/heroes/thornwood_huntmaster.tres") as HeroDefinition
	assert_eq(huntmaster.ranged_projectile_kind, &"arrow", "huntmaster uses a longbow arrow")
	assert_almost_eq(huntmaster.attack_damage, 25.0, 0.001, "huntmaster melee damage unchanged")
	assert_greater(
		huntmaster.ranged_range, knight.ranged_range, "longbow outranges the heavy crossbow"
	)
	assert_greater(knight.ranged_damage, huntmaster.ranged_damage, "crossbow hits harder per shot")
	assert_greater(knight.ranged_interval, huntmaster.ranged_interval, "crossbow reloads slower")
	var sandblade: HeroDefinition = load("res://data/heroes/dunescar_sandblade.tres") as HeroDefinition
	assert_eq(sandblade.ranged_projectile_kind, &"dagger", "sandblade throws daggers")
	assert_almost_eq(sandblade.attack_damage, 30.0, 0.001, "sandblade melee unchanged")
	var dawnmarshal: HeroDefinition = load("res://data/heroes/aurelith_dawnmarshal.tres") as HeroDefinition
	assert_eq(dawnmarshal.ranged_projectile_kind, &"javelin", "dawnmarshal hurls javelins")
	assert_eq(dawnmarshal.damage_type, &"magic", "dawnmarshal melee damage school unchanged")
	assert_almost_eq(dawnmarshal.ranged_damage, 25.0, 0.001, "ranged damage buff")
	assert_almost_eq(huntmaster.ranged_damage, 31.0, 0.001, "huntmaster ranged damage buff")
	assert_greater(huntmaster.ranged_damage, huntmaster.attack_damage, "ranged attack outdamages huntmaster melee")


func test_validation_rejects_bad_ranged_profile() -> void:
	var base: HeroDefinition = _valid_definition()
	assert_true(base.is_valid(), "baseline ranged definition is valid")
	base.ranged_damage = -1.0
	_assert_has_error(base, "ranged_damage")
	base = _valid_definition()
	base.ranged_range = 0.0
	_assert_has_error(base, "ranged_range")
	base = _valid_definition()
	base.ranged_interval = 0.0
	_assert_has_error(base, "ranged_interval")
	base = _valid_definition()
	base.ranged_projectile_speed = -5.0
	_assert_has_error(base, "ranged_projectile_speed")
	base = _valid_definition()
	base.ranged_aim_cone_degrees = 181.0
	_assert_has_error(base, "ranged_aim_cone_degrees")
	base = _valid_definition()
	base.ranged_damage_type = &"laser"
	_assert_has_error(base, "ranged_damage_type")
	base = _valid_definition()
	base.ranged_projectile_kind = &"boulder"
	_assert_has_error(base, "ranged_projectile_kind")
	# Disabled ranged attack (0 damage) keeps legacy melee-only definitions valid.
	var melee_only: HeroDefinition = _valid_definition()
	melee_only.ranged_damage = 0.0
	melee_only.ranged_range = 0.0
	assert_true(melee_only.is_valid(), "ranged_damage = 0 disables ranged and skips profile checks")
	assert_false(melee_only.has_ranged_attack())
	assert_false(SkirmishHeroRangedRules.is_ranged_enabled(melee_only))
	assert_false(SkirmishHeroRangedRules.is_ranged_enabled(null))


func test_aim_direction_sanitize_flattens_and_rejects_degenerate_input() -> void:
	var aim: Vector3 = SkirmishHeroRangedRules.sanitize_aim_direction(Vector3(3.0, -9.0, 4.0))
	assert_almost_eq(aim.x, 0.6, 0.0001, "flattened and normalized x")
	assert_almost_eq(aim.y, 0.0, 0.0001, "pitch is dropped")
	assert_almost_eq(aim.z, 0.8, 0.0001, "flattened and normalized z")
	assert_almost_eq(aim.length(), 1.0, 0.0001, "unit length")
	assert_eq(SkirmishHeroRangedRules.sanitize_aim_direction(Vector3.ZERO), Vector3.ZERO)
	assert_eq(
		SkirmishHeroRangedRules.sanitize_aim_direction(Vector3(0.0, -1.0, 0.0)),
		Vector3.ZERO,
		"straight down camera look has no horizontal aim"
	)
	assert_eq(
		SkirmishHeroRangedRules.sanitize_aim_direction(Vector3(INF, 0.0, 1.0)), Vector3.ZERO,
		"non-finite x rejected"
	)


func test_aim_distance_sanitize() -> void:
	assert_almost_eq(SkirmishHeroRangedRules.sanitize_aim_distance(-1.0, 20.0), 20.0, 0.0001, "default uses range")
	assert_almost_eq(SkirmishHeroRangedRules.sanitize_aim_distance(0.0, 20.0), 20.0, 0.0001, "zero uses range")
	assert_almost_eq(SkirmishHeroRangedRules.sanitize_aim_distance(50.0, 20.0), 20.0, 0.0001, "clamped to range")
	assert_almost_eq(SkirmishHeroRangedRules.sanitize_aim_distance(8.0, 20.0), 8.0, 0.0001, "in-range kept")
	assert_almost_eq(SkirmishHeroRangedRules.sanitize_aim_distance(0.01, 20.0), 0.5, 0.0001, "tiny clamps up")
	assert_almost_eq(SkirmishHeroRangedRules.sanitize_aim_distance(5.0, 0.3), 0.3, 0.0001, "short range respected")
	assert_almost_eq(SkirmishHeroRangedRules.sanitize_aim_distance(5.0, 0.0), 0.0, 0.0001, "zero range yields zero")
	assert_almost_eq(SkirmishHeroRangedRules.sanitize_aim_distance(NAN, 12.0), 12.0, 0.0001, "NaN uses range")


func test_aim_cone_accepts_front_and_rejects_behind_and_out_of_range() -> void:
	var origin := Vector3(0.0, 0.0, 0.0)
	var aim := Vector3(0.0, 0.0, -1.0)
	assert_true(SkirmishHeroRangedRules.is_in_aim_cone(origin, aim, Vector3(0.0, 0.0, -10.0), 0.4, 12.0, 20.0), "dead ahead")
	assert_true(SkirmishHeroRangedRules.is_in_aim_cone(origin, aim, Vector3(1.0, 0.0, -10.0), 0.4, 12.0, 20.0), "5.7 deg inside 12 deg cone")
	assert_false(SkirmishHeroRangedRules.is_in_aim_cone(origin, aim, Vector3(3.0, 0.0, -10.0), 0.4, 12.0, 20.0), "16.7 deg outside cone")
	assert_false(SkirmishHeroRangedRules.is_in_aim_cone(origin, aim, Vector3(0.0, 0.0, 10.0), 0.4, 12.0, 20.0), "directly behind")
	assert_false(SkirmishHeroRangedRules.is_in_aim_cone(origin, aim, Vector3(0.0, 0.0, -20.5), 0.4, 12.0, 20.0), "beyond range")
	assert_true(SkirmishHeroRangedRules.is_in_aim_cone(origin, aim, Vector3(0.0, 0.0, -20.3), 0.4, 12.0, 20.0), "radius tolerance at edge")
	assert_false(SkirmishHeroRangedRules.is_in_aim_cone(origin, Vector3.ZERO, Vector3(0.0, 0.0, -5.0), 0.4, 12.0, 20.0), "zero aim never hits")
	# A wide building centre outside the cone still registers through its edge radius.
	assert_false(SkirmishHeroRangedRules.is_in_aim_cone(origin, aim, Vector3(2.5, 0.0, -8.0), 0.05, 12.0, 20.0), "centre outside cone without radius")
	assert_true(SkirmishHeroRangedRules.is_in_aim_cone(origin, aim, Vector3(2.5, 0.0, -8.0), 2.5, 12.0, 20.0), "wide footprint edge crosses aim")


func test_select_target_prefers_aim_line_then_distance_and_is_order_independent() -> void:
	var origin := Vector3.ZERO
	var aim := Vector3(0.0, 0.0, -1.0)
	var candidates: Array[Dictionary] = [
		{"entity_id": 5, "position": Vector3(0.0, 0.0, -6.0), "radius": 0.4},
		{"entity_id": 9, "position": Vector3(0.0, 0.0, -12.0), "radius": 0.4},
		{"entity_id": 7, "position": Vector3(1.8, 0.0, -8.0), "radius": 0.4},
		{"entity_id": 3, "position": Vector3(0.0, 0.0, 9.0), "radius": 0.4},
	]
	var picked: int = SkirmishHeroRangedRules.select_target(candidates, origin, aim, 20.0, 14.0)
	assert_eq(picked, 5, "on-line nearer target wins over farther on-line target and off-axis target")
	candidates.reverse()
	assert_eq(SkirmishHeroRangedRules.select_target(candidates, origin, aim, 20.0, 14.0), picked, "candidate order does not matter")
	assert_eq(SkirmishHeroRangedRules.select_target([], origin, aim, 20.0, 14.0), 0, "no candidates -> 0")
	var only_behind: Array[Dictionary] = [{"entity_id": 4, "position": Vector3(0.0, 0.0, 5.0), "radius": 0.4}]
	assert_eq(SkirmishHeroRangedRules.select_target(only_behind, origin, aim, 20.0, 14.0), 0, "behind target ignored")
	var only_far: Array[Dictionary] = [{"entity_id": 4, "position": Vector3(0.0, 0.0, -30.0), "radius": 0.4}]
	assert_eq(SkirmishHeroRangedRules.select_target(only_far, origin, aim, 20.0, 14.0), 0, "out of range target ignored")
	var same_angle: Array[Dictionary] = [
		{"entity_id": 11, "position": Vector3(3.0, 0.0, -30.0), "radius": 0.4},
		{"entity_id": 12, "position": Vector3(1.0, 0.0, -10.0), "radius": 0.4},
	]
	assert_eq(SkirmishHeroRangedRules.select_target(same_angle, origin, aim, 40.0, 20.0), 12, "tie on angle -> nearer wins")
	var tie: Array[Dictionary] = [
		{"entity_id": 20, "position": Vector3(0.0, 0.0, -10.0), "radius": 0.4},
		{"entity_id": 10, "position": Vector3(0.0, 0.0, -10.0), "radius": 0.4},
	]
	assert_eq(SkirmishHeroRangedRules.select_target(tie, origin, aim, 20.0, 14.0), 10, "full tie -> lowest entity id")


func test_shot_geometry_and_travel_math() -> void:
	var aim: Vector3 = SkirmishHeroRangedRules.sanitize_aim_direction(Vector3(0.0, -4.0, -2.0))
	var hero_pos := Vector3(2.0, 1.0, 3.0)
	var shot_origin: Vector3 = SkirmishHeroRangedRules.get_shot_origin(hero_pos, aim)
	assert_almost_eq(shot_origin.y, 1.0 + SkirmishHeroRangedRules.MUZZLE_HEIGHT, 0.0001, "muzzle height")
	assert_almost_eq(shot_origin.x, 2.0, 0.0001)
	assert_almost_eq(shot_origin.z, 3.0 - SkirmishHeroRangedRules.MUZZLE_FORWARD_OFFSET, 0.0001, "muzzle in front")
	var impact: Vector3 = SkirmishHeroRangedRules.compute_miss_impact(shot_origin, aim, 12.0)
	assert_almost_eq(SkirmishHeroRangedRules.planar_distance(shot_origin, impact), 12.0, 0.0001, "miss flies full distance")
	var target_impact: Vector3 = SkirmishHeroRangedRules.compute_target_impact(Vector3(5.0, 0.5, -2.0), 1.0)
	assert_eq(target_impact, Vector3(5.0, 1.5, -2.0), "target impact raised to chest height")
	var travel: float = SkirmishHeroRangedRules.compute_travel_time(24.0, 40.0)
	assert_almost_eq(travel, 0.6, 0.0001, "travel time = distance / speed")
	assert_almost_eq(SkirmishHeroRangedRules.compute_travel_time(10.0, 0.0), 0.0, 0.0001, "zero speed is instant")
	assert_almost_eq(SkirmishHeroRangedRules.compute_travel_time(-1.0, 10.0), 0.0, 0.0001, "negative distance is instant")
	var from := Vector3(0.0, 1.0, 0.0)
	var to := Vector3(0.0, 1.0, -30.0)
	assert_eq(SkirmishHeroRangedRules.compute_flight_position(from, to, 0.0, 1.0), from, "t=0 at origin")
	assert_eq(SkirmishHeroRangedRules.compute_flight_position(from, to, 0.5, 1.0), Vector3(0.0, 1.0, -15.0), "linear midpoint")
	assert_eq(SkirmishHeroRangedRules.compute_flight_position(from, to, 2.0, 1.0), to, "clamped at impact")
	var arc_mid: Vector3 = SkirmishHeroRangedRules.compute_flight_position(from, to, 0.5, 1.0, 1.2)
	assert_almost_eq(arc_mid.y, 2.2, 0.0001, "arc lift peaks at midpoint")
	assert_almost_eq(SkirmishHeroRangedRules.get_arc_height(&"arrow", from, to), 0.0, 0.0001, "arrows fly straight")
	assert_greater(SkirmishHeroRangedRules.get_arc_height(&"dagger", from, to), 0.0, "thrown daggers arc")
	assert_true(SkirmishHeroRangedRules.has_shot_arrived(0.5, 0.5), "arrival at travel time")
	assert_false(SkirmishHeroRangedRules.has_shot_arrived(0.49, 0.5), "not arrived early")
	assert_true(SkirmishHeroRangedRules.has_shot_arrived(0.0, 0.0), "zero travel arrives immediately")


func test_cooldown_helpers() -> void:
	assert_almost_eq(SkirmishHeroRangedRules.roll_cooldown(2.0, 0.5), 1.5, 0.0001)
	assert_almost_eq(SkirmishHeroRangedRules.roll_cooldown(0.2, 0.5), 0.0, 0.0001, "clamps at zero")
	assert_almost_eq(SkirmishHeroRangedRules.roll_cooldown(2.0, -1.0), 2.0, 0.0001, "negative delta ignored")
	assert_almost_eq(SkirmishHeroRangedRules.roll_cooldown(NAN, 0.5), 0.0, 0.0001, "NaN remaining becomes 0")
	assert_almost_eq(SkirmishHeroRangedRules.clamp_cooldown(-3.0), 0.0, 0.0001)
	assert_true(SkirmishHeroRangedRules.is_ready(0.0))
	assert_true(SkirmishHeroRangedRules.is_ready(-1.0))
	assert_false(SkirmishHeroRangedRules.is_ready(0.01))


func test_same_inputs_produce_identical_results() -> void:
	var candidates: Array[Dictionary] = [
		{"entity_id": 42, "position": Vector3(2.0, 0.0, -11.0), "radius": 1.2},
		{"entity_id": 41, "position": Vector3(-1.5, 0.0, -9.0), "radius": 0.4},
		{"entity_id": 40, "position": Vector3(0.5, 0.0, -7.0), "radius": 0.4},
	]
	var aim: Vector3 = SkirmishHeroRangedRules.sanitize_aim_direction(Vector3(0.1, 0.0, -1.0))
	var first: int = SkirmishHeroRangedRules.select_target(candidates, Vector3.ZERO, aim, 16.0, 10.0)
	for _i: int in range(5):
		assert_eq(SkirmishHeroRangedRules.select_target(candidates, Vector3.ZERO, aim, 16.0, 10.0), first, "stable target pick")
	var yaw_a: float = SkirmishHeroRangedRules.get_facing_yaw(Vector3(0.0, 0.0, 1.0))
	var yaw_b: float = SkirmishHeroRangedRules.get_facing_yaw(Vector3(0.0, 0.0, 1.0))
	assert_eq(yaw_a, yaw_b, "facing yaw deterministic")
	assert_almost_eq(yaw_a, SkirmishHeroRules.get_facing_yaw(Vector3(0.0, 0.0, 1.0)), 0.00001, "matches hero facing")


func _valid_definition() -> HeroDefinition:
	var definition := HeroDefinition.new()
	definition.hero_id = &"hero.test_ranged"
	definition.display_name = "Test Ranger"
	definition.max_health = 120.0
	definition.move_speed = 5.0
	definition.arrival_distance = 0.3
	definition.ranged_damage = 20.0
	definition.ranged_range = 18.0
	definition.ranged_interval = 1.2
	definition.ranged_projectile_speed = 36.0
	definition.ranged_aim_cone_degrees = 12.0
	definition.ranged_damage_type = &"pierce"
	definition.ranged_projectile_kind = &"arrow"
	return definition


func _assert_has_error(definition: HeroDefinition, expected_fragment: String) -> void:
	var errors: PackedStringArray = definition.validate()
	var found: bool = false
	for error: String in errors:
		if error.contains(expected_fragment):
			found = true
	assert_true(found, "expected validation error containing '%s', got %s" % [expected_fragment, str(errors)])
	assert_false(definition.is_valid())


class _StubRangedWorld extends Node:
	var live: bool = true
	var hero_definition: HeroDefinition = null
	var hero_unit: SkirmishUnitEntity = null

	func is_match_live() -> bool:
		return live

	func is_hero_unit(unit: SkirmishUnitEntity) -> bool:
		return unit != null and bool(unit.get_meta(&"is_hero", false))

	func get_player_hero_definition(_player_id: int) -> HeroDefinition:
		return hero_definition

	func get_entity_by_id(entity_id: int) -> Node3D:
		if hero_unit != null and hero_unit.entity_id == entity_id:
			return hero_unit
		return null


func test_service_rejects_inactive_match_and_disabled_ranged_attack() -> void:
	var stub := _StubRangedWorld.new()
	var service := HeroRangedAttackService.new()
	service.configure(stub)
	var unit := SkirmishUnitEntity.new()
	unit.entity_id = 77
	unit.owner_player_id = 3
	unit._state = UnitState.new(3, 100.0)  # owner 3, 100 max health
	unit.set_meta(&"is_hero", true)
	stub.hero_unit = unit
	stub.hero_definition = _valid_definition()
	stub.live = false
	var inactive: Dictionary = service.request_fire(3, 77, Vector3.RIGHT)
	assert_false(bool(inactive.get("ok", true)), "inactive match rejects fire")
	assert_eq(inactive.get("reason", &""), &"match_inactive")
	assert_eq(inactive.get("projectile_kind", &"x"), &"", "failure result carries empty kind")
	assert_eq(inactive.get("shot_id", -1), 0, "failure result carries no shot id")
	stub.live = true
	stub.hero_definition = _valid_definition()
	stub.hero_definition.ranged_damage = 0.0
	var disabled: Dictionary = service.request_fire(3, 77, Vector3.RIGHT)
	assert_false(bool(disabled.get("ok", true)), "ranged_damage = 0 disables the ability")
	assert_eq(disabled.get("reason", &""), &"ranged_disabled")
	assert_eq(service.get_active_shots().size(), 0, "no shot queued on rejection")
	stub.hero_definition = _valid_definition()
	var accepted: Dictionary = service.request_fire(3, 77, Vector3.RIGHT, 5.0)
	assert_true(bool(accepted.get("ok", false)), "enabled hero fires against a stub world")
	assert_eq(service.get_active_shots().size(), 1, "stub shot recorded in flight")
	var fired_shot: Dictionary = service.get_active_shots()[0]
	assert_false(fired_shot.has(HeroRangedAttackService.SHOT_SOURCE_KEY), "active shot copy hides the source node")
	var travel: float = float(accepted.get("travel_time", 0.0))
	service.tick(travel + 0.01)
	assert_eq(service.get_active_shots().size(), 0, "stub shot resolves after travel time without a world damage hook")
	service.reset()
	assert_eq(service.get_active_shots().size(), 0, "reset clears shots")
	assert_almost_eq(service.get_cooldown_remaining(77), 0.0, 0.0001, "reset clears cooldowns")
	unit.free()
	stub.free()
