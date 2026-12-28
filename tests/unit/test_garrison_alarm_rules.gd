extends "res://tests/framework/test_case.gd"
## Pure unit tests for GarrisonCatalog and GarrisonAlarmRules: catalog metadata,
## effective aura chaining, worker eligibility, deterministic capacity fill,
## danger radius / damage memory / 5 s calm auto-release and HUD formatting.

const TC: StringName = &"building.town_center"
const WATCH: StringName = &"building.watchtower"
const GUARD: StringName = &"building.guard_tower"
const BALLISTA: StringName = &"building.ballista_tower"
const BASTION: StringName = &"building.grand_bastion"
const BARRACKS: StringName = &"building.barracks"


class BuildingStub:
	extends RefCounted
	var entity_id: int = 1
	var owner_player_id: int = 1
	var building_id: StringName = &"building.town_center"
	var global_position: Vector3 = Vector3.ZERO
	var constructed: bool = true
	var alive: bool = true

	func get_definition() -> Dictionary:
		return {"building_id": building_id}

	func is_constructed() -> bool:
		return constructed

	func is_alive() -> bool:
		return alive


class WorkerStub:
	extends RefCounted
	var entity_id: int = 1
	var owner_player_id: int = 1
	var global_position: Vector3 = Vector3.ZERO
	var worker: bool = true
	var naval: bool = false
	var alive: bool = true
	var hero: bool = false

	func is_worker() -> bool:
		return worker

	func is_naval() -> bool:
		return naval

	func is_alive() -> bool:
		return alive


func _b(
	id: int,
	building_id: StringName,
	x: float,
	z: float = 0.0,
	owner: int = 1,
	constructed: bool = true,
	alive: bool = true
) -> Dictionary:
	return {
		"entity_id": id,
		"owner_player_id": owner,
		"building_id": building_id,
		"position": Vector3(x, 0.0, z),
		"constructed": constructed,
		"alive": alive,
	}


func _w(
	id: int,
	x: float,
	z: float = 0.0,
	owner: int = 1,
	worker: bool = true,
	alive: bool = true,
	naval: bool = false,
	hero: bool = false
) -> Dictionary:
	return {
		"entity_id": id,
		"owner_player_id": owner,
		"position": Vector3(x, 0.0, z),
		"is_worker": worker,
		"is_naval": naval,
		"alive": alive,
		"is_hero": hero,
	}


func _threat(id: int, x: float, z: float = 0.0, alive: bool = true) -> Dictionary:
	return {"entity_id": id, "position": Vector3(x, 0.0, z), "alive": alive}


func test_catalog_hosts_radii_capacities_and_audit() -> void:
	assert_true(GarrisonCatalog.is_host(TC), "Town Center hosts")
	assert_true(GarrisonCatalog.is_town_center(TC))
	assert_false(GarrisonCatalog.is_defensive_tower(TC), "Town Center is not a defensive tower")
	assert_true(GarrisonCatalog.is_defensive_tower(WATCH))
	assert_true(GarrisonCatalog.is_defensive_tower(GUARD))
	assert_true(GarrisonCatalog.is_defensive_tower(BALLISTA))
	assert_true(GarrisonCatalog.is_defensive_tower(BASTION), "Grand Bastion is a truly defensive tower")
	assert_false(GarrisonCatalog.is_host(BARRACKS), "Barracks is not a host")
	assert_false(GarrisonCatalog.is_defensive_tower(BARRACKS))
	assert_eq(GarrisonCatalog.get_aura_radius(TC), 12.0)
	assert_eq(GarrisonCatalog.get_capacity(TC), 10)
	assert_eq(GarrisonCatalog.get_aura_radius(WATCH), 7.0)
	assert_eq(GarrisonCatalog.get_capacity(WATCH), 4)
	assert_eq(GarrisonCatalog.get_aura_radius(GUARD), 8.0)
	assert_eq(GarrisonCatalog.get_capacity(GUARD), 6)
	assert_eq(GarrisonCatalog.get_aura_radius(BALLISTA), 8.0)
	assert_eq(GarrisonCatalog.get_capacity(BALLISTA), 6)
	assert_eq(GarrisonCatalog.get_aura_radius(BASTION), 9.0)
	assert_eq(GarrisonCatalog.get_capacity(BASTION), 8)
	assert_eq(GarrisonCatalog.get_aura_radius(BARRACKS), 0.0)
	assert_eq(GarrisonCatalog.get_capacity(BARRACKS), 0)
	assert_eq(GarrisonCatalog.get_display_name(WATCH), "Watchtower")
	assert_eq(GarrisonCatalog.get_entry(BARRACKS), {})
	assert_eq(GarrisonCatalog.get_host_ids().size(), 5, "Town Center + four defensive towers")
	assert_eq(GarrisonCatalog.get_defensive_tower_ids().size(), 4)
	assert_eq(GarrisonCatalog.get_entries().size(), 5)
	var copy: Array[StringName] = GarrisonCatalog.get_host_ids()
	copy.clear()
	assert_eq(GarrisonCatalog.get_host_ids().size(), 5, "host id list is returned as a copy")
	var entry: Dictionary = GarrisonCatalog.get_entry(TC)
	entry["capacity"] = 999
	assert_eq(GarrisonCatalog.get_capacity(TC), 10, "entry copies cannot corrupt catalogue")
	assert_eq(GarrisonCatalog.get_entry(WATCH).get("host_kind"), GarrisonCatalog.HOST_KIND_TOWER)


func test_single_town_center_aura_boundary_inclusive() -> void:
	var tc: Dictionary = _b(1, TC, 0.0)
	var cluster: Dictionary = GarrisonAlarmRules.resolve_aura_cluster(tc, [tc])
	assert_false(cluster.is_empty(), "valid TC resolves")
	assert_eq(int(cluster.get("anchor_id")), 1)
	assert_eq(int(cluster.get("owner_player_id")), 1)
	assert_eq(float(cluster.get("radius")), 12.0)
	assert_eq(float(cluster.get("effective_radius")), 12.0)
	assert_eq(float(cluster.get("anchor_radius")), 12.0)
	assert_eq((cluster.get("linked_tower_ids") as Array[int]).size(), 0)
	assert_eq((cluster.get("rings") as Array).size(), 1)
	assert_eq((cluster.get("centers") as Array[Vector3])[0], Vector3.ZERO)
	assert_true(GarrisonAlarmRules.is_point_in_effective_aura(tc, [tc], Vector3(12.0, 0.0, 0.0)), "east boundary inclusive")
	assert_true(GarrisonAlarmRules.is_point_in_effective_aura(tc, [tc], Vector3(0.0, 5.0, -12.0)), "south boundary inclusive, y ignored")
	assert_true(GarrisonAlarmRules.is_point_in_effective_aura(tc, [tc], Vector3(0.0, 0.0, 0.0)), "centre inside")
	assert_false(GarrisonAlarmRules.is_point_in_effective_aura(tc, [tc], Vector3(12.001, 0.0, 0.0)), "just outside")
	assert_false(GarrisonAlarmRules.is_point_in_effective_aura(tc, [tc], Vector3(8.5, 0.0, 8.5)), "diagonal beyond radius")
	assert_false(GarrisonAlarmRules.is_point_in_effective_aura(tc, [tc], Vector3(INF, 0.0, 0.0)), "non-finite point rejected")
	assert_eq(GarrisonAlarmRules.get_effective_aura_radius(tc, [tc]), 12.0)


func test_tower_inside_town_center_aura_expands_and_outside_does_not() -> void:
	var tc: Dictionary = _b(1, TC, 0.0)
	var inside: Dictionary = _b(2, WATCH, 10.0)
	var outside: Dictionary = _b(3, GUARD, 30.0)
	var cluster: Dictionary = GarrisonAlarmRules.resolve_aura_cluster(tc, [tc, inside, outside])
	assert_eq(cluster.get("linked_tower_ids"), [2] as Array[int], "only tower inside aura links")
	assert_eq((cluster.get("rings") as Array).size(), 2, "anchor ring + linked tower ring")
	assert_eq((cluster.get("host_ids") as Array[int]), [1, 2] as Array[int])
	assert_almost_eq(float(cluster.get("radius")), 17.0, 0.001, "reach = tower offset 10 + tower aura 7")
	assert_true(GarrisonAlarmRules.is_point_in_effective_aura(tc, [tc, inside, outside], Vector3(17.0, 0.0, 0.0)), "linked tower boundary inclusive")
	assert_true(GarrisonAlarmRules.is_point_in_effective_aura(tc, [tc, inside, outside], Vector3(16.9, 0.0, 0.0)))
	assert_false(GarrisonAlarmRules.is_point_in_effective_aura(tc, [tc, inside, outside], Vector3(17.1, 0.0, 0.0)), "beyond linked tower")
	assert_false(GarrisonAlarmRules.is_point_in_effective_aura(tc, [tc, inside, outside], Vector3(0.0, 0.0, 12.5)), "TC still stops at 12")
	var boundary: Dictionary = _b(4, WATCH, 12.0)
	var touching: Dictionary = GarrisonAlarmRules.resolve_aura_cluster(tc, [tc, boundary])
	assert_eq(touching.get("linked_tower_ids"), [4] as Array[int], "tower centre exactly on aura boundary links")
	var lonely_tc: Dictionary = _b(1, TC, 0.0)
	var far_tower: Dictionary = _b(2, WATCH, 12.5)
	var lonely: Dictionary = GarrisonAlarmRules.resolve_aura_cluster(lonely_tc, [lonely_tc, far_tower])
	assert_eq((lonely.get("linked_tower_ids") as Array[int]).size(), 0, "tower outside TC aura not linked")
	assert_eq(float(lonely.get("radius")), 12.0)
	assert_false(GarrisonAlarmRules.is_point_in_effective_aura(lonely_tc, [lonely_tc, far_tower], Vector3(15.0, 0.0, 0.0)))


func test_transitive_tower_chain_links_until_stable() -> void:
	var tc: Dictionary = _b(1, TC, 0.0)
	var tower_a: Dictionary = _b(20, WATCH, 10.0)
	var tower_b: Dictionary = _b(10, GUARD, 16.0)
	var tower_c: Dictionary = _b(30, BALLISTA, 23.5)
	var tower_d: Dictionary = _b(5, BASTION, 31.6)
	var all: Array = [tc, tower_a, tower_b, tower_c, tower_d]
	var cluster: Dictionary = GarrisonAlarmRules.resolve_aura_cluster(tc, all)
	assert_eq(cluster.get("linked_tower_ids"), [10, 20, 30] as Array[int], "sorted linked ids A -> B -> C, D outside")
	assert_eq((cluster.get("rings") as Array).size(), 4, "TC + three linked towers")
	assert_almost_eq(float(cluster.get("radius")), 31.5, 0.001, "farthest reach = ballista 23.5 + 8")
	assert_true(GarrisonAlarmRules.is_point_in_effective_aura(tc, all, Vector3(31.5, 0.0, 0.0)), "transitive end boundary inclusive")
	assert_false(GarrisonAlarmRules.is_point_in_effective_aura(tc, all, Vector3(31.6, 0.0, 0.0)), "unlinked bastion aura excluded")
	assert_false(GarrisonAlarmRules.is_point_in_effective_aura(tc, all, Vector3(0.0, 0.0, -20.0)), "chain only extends where towers stand")
	var rings: Array = cluster.get("rings") as Array
	assert_true(bool((rings[0] as Dictionary).get("is_anchor", false)), "anchor ring first")
	assert_eq((rings[1] as Dictionary).get("entity_id"), 10)
	assert_eq((rings[2] as Dictionary).get("building_id"), WATCH)
	assert_eq((rings[3] as Dictionary).get("building_id"), BALLISTA)


func test_tower_only_anchor_chains_towers_but_never_links_town_centers_or_enemies() -> void:
	var tower: Dictionary = _b(1, WATCH, 0.0)
	var guard: Dictionary = _b(2, GUARD, 6.0)
	var ballista: Dictionary = _b(3, BALLISTA, 13.5)
	var tc: Dictionary = _b(4, TC, 2.0)
	var enemy_tower: Dictionary = _b(5, GUARD, 3.0, 0.0, 2)
	var unbuilt: Dictionary = _b(6, WATCH, 2.0, 0.0, 1, false, true)
	var dead: Dictionary = _b(7, WATCH, 2.0, 2.0, 1, true, false)
	var buildings: Array = [tower, guard, ballista, tc, enemy_tower, unbuilt, dead]
	var cluster: Dictionary = GarrisonAlarmRules.resolve_aura_cluster(tower, buildings)
	assert_eq(cluster.get("linked_tower_ids"), [2, 3] as Array[int], "tower chain only; TC/enemy/unbuilt/dead excluded")
	assert_eq((cluster.get("rings") as Array).size(), 3)
	assert_almost_eq(float(cluster.get("radius")), 21.5, 0.001, "ballista 13.5 + 8")
	assert_true(GarrisonAlarmRules.is_point_in_effective_aura(tower, buildings, Vector3(20.0, 0.0, 0.0)), "ballista circle covers 20 m")
	var guard_cluster: Dictionary = GarrisonAlarmRules.resolve_aura_cluster(guard, buildings)
	assert_eq(guard_cluster.get("linked_tower_ids"), [1, 3] as Array[int], "guard aura links watchtower and ballista; TC/enemy/unbuilt/dead excluded")
	assert_eq((guard_cluster.get("rings") as Array).size(), 3)
	assert_almost_eq(float(guard_cluster.get("radius")), 15.5, 0.001, "ballista at 13.5 - guard 6 = 7.5 offset + 8")
	var tc_cluster: Dictionary = GarrisonAlarmRules.resolve_aura_cluster(tc, buildings)
	assert_eq(tc_cluster.get("linked_tower_ids"), [1, 2, 3] as Array[int], "TC links all own towers inside its 12 m aura and their chains")
	assert_true(GarrisonAlarmRules.resolve_aura_cluster(_b(9, BARRACKS, 0.0), buildings).is_empty(), "non-host anchor rejected")
	assert_true(GarrisonAlarmRules.is_point_in_effective_aura(tc, buildings, Vector3(2.0, 0.0, 0.0)))


func test_invalid_anchors_and_entity_adapters() -> void:
	assert_true(GarrisonAlarmRules.resolve_aura_cluster(_b(1, TC, 0.0, 0.0, 1, false), []).is_empty(), "unbuilt anchor rejected")
	assert_true(GarrisonAlarmRules.resolve_aura_cluster(_b(1, TC, 0.0, 0.0, 1, true, false), []).is_empty(), "dead anchor rejected")
	assert_true(GarrisonAlarmRules.resolve_aura_cluster({}, []).is_empty(), "empty record rejected")
	assert_eq(GarrisonAlarmRules.get_danger_radius(12.0), 14.0)
	var stub := BuildingStub.new()
	stub.entity_id = 11
	stub.owner_player_id = 3
	stub.building_id = TC
	stub.global_position = Vector3(4.0, 0.0, -2.0)
	var record: Dictionary = GarrisonAlarmRules.building_record_from_entity(stub)
	assert_eq(int(record.get("entity_id", 0)), 11)
	assert_eq(int(record.get("owner_player_id", 0)), 3)
	assert_eq(record.get("building_id"), TC)
	assert_eq(record.get("position"), Vector3(4.0, 0.0, -2.0))
	var cluster: Dictionary = GarrisonAlarmRules.resolve_aura_cluster(stub, [stub])
	assert_false(cluster.is_empty(), "duck-typed building entity works as anchor")
	assert_eq(float(cluster.get("radius")), 12.0)
	var worker := WorkerStub.new()
	worker.entity_id = 21
	worker.owner_player_id = 3
	worker.global_position = Vector3(5.0, 0.0, -2.0)
	assert_true(GarrisonAlarmRules.is_eligible_worker(worker, 3), "duck-typed worker entity eligible")
	assert_eq(GarrisonAlarmRules.workers_in_aura([worker], stub, [stub]), [21] as Array[int])


func test_worker_eligibility_inside_outside_types_and_linked_aura() -> void:
	var tc: Dictionary = _b(1, TC, 0.0)
	var tower: Dictionary = _b(2, WATCH, 10.0)
	var buildings: Array = [tc, tower]
	var workers: Array = [
		_w(30, 5.0, 0.0),                # own worker inside TC
		_w(10, 15.0, 0.0),               # own worker only inside linked watchtower aura
		_w(20, 12.0, 0.0),               # own worker on TC boundary
		_w(40, 25.0, 0.0),               # own worker outside every aura
		_w(50, 2.0, 0.0, 2),             # enemy worker inside
		_w(60, 2.0, 0.0, 1, false),      # own soldier/non-worker
		_w(70, 2.0, 0.0, 1, true, false), # dead own worker
		_w(80, 2.0, 0.0, 1, true, true, true),  # naval worker
		_w(90, 2.0, 0.0, 1, true, true, false, true), # hero flagged with worker role
		_w(30, 3.0, 0.0),                # duplicate id ignored
	]
	# Watchtower aura at x=10 radius 7 reaches x=17; point x=15 is outside the
	# TC's own 12 m circle but inside the linked watchtower aura.
	assert_true(GarrisonAlarmRules.is_point_in_effective_aura(tc, buildings, Vector3(15.0, 0.0, 0.0)))
	var ids: Array[int] = GarrisonAlarmRules.workers_in_aura(workers, tc, buildings)
	assert_eq(ids, [10, 20, 30] as Array[int], "only eligible own workers inside effective aura, sorted")
	var records: Array[Dictionary] = GarrisonAlarmRules.eligible_workers_in_aura(workers, tc, buildings)
	assert_eq(records.size(), 3)
	assert_eq(int(records[0].get("entity_id", 0)), 10, "sorted by entity id")
	assert_eq(records[1].get("position"), Vector3(12.0, 0.0, 0.0))
	var tower_only: Array[int] = GarrisonAlarmRules.workers_in_aura(workers, tower, buildings)
	assert_eq(tower_only, [10, 20, 30] as Array[int], "watchtower cluster still sees the same three workers in tower aura")
	assert_eq(GarrisonAlarmRules.workers_in_aura(workers, _b(9, BARRACKS, 0.0), buildings), [] as Array[int], "non-host has no workers")
	assert_eq(GarrisonAlarmRules.workers_in_aura(workers, _b(1, TC, 0.0, 0.0, 1, false), buildings), [] as Array[int], "unbuilt anchor empty")
	assert_false(GarrisonAlarmRules.is_eligible_worker(_w(1, 0.0, 0.0, 2), 1), "enemy owner rejected")
	assert_false(GarrisonAlarmRules.is_eligible_worker(_w(1, 0.0, 0.0, 1, true, true, true), 1), "naval rejected")
	assert_false(GarrisonAlarmRules.is_eligible_worker(_w(1, 0.0, 0.0, 1, true, true, false, true), 1), "hero rejected")
	assert_false(GarrisonAlarmRules.is_eligible_worker(_w(1, 0.0, 0.0, 1, false), 1), "non-worker rejected")
	assert_true(GarrisonAlarmRules.is_eligible_worker(_w(7, 3.0, 0.0), 1))


func test_capacity_fill_nearest_then_entity_id_and_overflow() -> void:
	var tc: Dictionary = _b(1, TC, 0.0)
	var workers: Array = []
	# 12 own workers inside the TC aura: distances 1..12 from the centre.
	for index: int in range(1, 13):
		workers.append(_w(100 + index, float(index), 0.0))
	# Add two equidistant workers at distance 2 to exercise the id tie-break.
	workers.append(_w(50, 2.0, 0.0))
	workers.append(_w(60, -2.0, 0.0))
	# Outside worker must never be planned.
	workers.append(_w(5, 40.0, 0.0))
	var plan: Dictionary = GarrisonAlarmRules.plan_garrison_fill([tc], workers, [tc])
	var by_host: Dictionary = plan.get("by_host", {}) as Dictionary
	var chosen: Array[int] = by_host.get(1, []) as Array[int]
	assert_eq(chosen.size(), 10, "Town Center capacity 10 respected")
	assert_eq(chosen, [101, 50, 60, 102, 103, 104, 105, 106, 107, 108] as Array[int], "nearest first, ties by entity_id")
	assert_eq(chosen[0], 101, "nearest 1 m worker first")
	assert_eq(chosen[1], 50, "distance 2 tie sorted by entity_id")
	assert_eq(chosen[2], 60, "distance 2 id 60 after 50")
	assert_eq(chosen[3], 102, "distance 2 id 102 after 50/60")
	assert_false(chosen.has(109), "distance 9 worker misses the ten slots")
	assert_false(chosen.has(111), "far worker 11 m overflows")
	assert_false(chosen.has(112), "far worker 12 m overflows")
	var in_aura: Array[int] = plan.get("in_aura", []) as Array[int]
	assert_eq(in_aura.size(), 14, "12 + 2 tie workers in aura; outside id 5 excluded")
	assert_eq((plan.get("overflow", []) as Array[int]).size(), 4, "14 in aura - 10 slots = 4 overflow")
	var overflow: Array[int] = plan.get("overflow", []) as Array[int]
	assert_eq(overflow, [109, 110, 111, 112] as Array[int], "overflow sorted ids")
	# Deterministic repeat.
	var again: Dictionary = GarrisonAlarmRules.plan_garrison_fill([tc], workers, [tc])
	assert_eq(((again.get("by_host", {}) as Dictionary).get(1, []) as Array[int]), chosen, "repeat plan identical")
	# Watchtower capacity 4.
	var watch: Dictionary = _b(2, WATCH, 0.0)
	var six: Array = []
	for index: int in range(1, 7):
		six.append(_w(index, float(index) * 0.5, 0.0))
	var watch_plan: Dictionary = GarrisonAlarmRules.plan_garrison_fill([watch], six, [watch])
	var watch_chosen: Array[int] = ((watch_plan.get("by_host", {}) as Dictionary).get(2, []) as Array[int])
	assert_eq(watch_chosen, [1, 2, 3, 4] as Array[int], "Watchtower capacity 4 keeps nearest four")
	assert_eq(watch_plan.get("overflow"), [5, 6] as Array[int])


func test_capacity_respects_occupied_overlap_and_full_hosts() -> void:
	var tc: Dictionary = _b(1, TC, 0.0)
	var watch: Dictionary = _b(2, WATCH, 3.0)
	var near_tc: Dictionary = _w(10, 1.0, 0.0)
	var near_watch: Dictionary = _w(11, 3.5, 0.0)
	# TC already holds 9 workers: only one free slot; lowest host id picks first (nearest to TC).
	var plan: Dictionary = GarrisonAlarmRules.plan_garrison_fill(
		[tc, watch], [near_watch, near_tc], [tc, watch], {1: 9}
	)
	var by_host: Dictionary = plan.get("by_host", {}) as Dictionary
	assert_eq(by_host.get(1, []) as Array[int], [10] as Array[int], "TC gets its last slot with nearest worker")
	assert_eq(by_host.get(2, []) as Array[int], [11] as Array[int], "worker refused by full TC is taken by watchtower")
	assert_eq(plan.get("overflow"), [] as Array[int], "no overflow when another host has room")
	# TC completely full: worker inside both auras flows to the watchtower.
	var full_plan: Dictionary = GarrisonAlarmRules.plan_garrison_fill(
		[tc, watch], [near_tc, near_watch], [tc, watch], {1: 10}
	)
	var full_by_host: Dictionary = full_plan.get("by_host", {}) as Dictionary
	assert_eq(full_by_host.get(1, []) as Array[int], [] as Array[int], "full TC shelters nobody new")
	assert_eq(full_by_host.get(2, []) as Array[int], [11, 10] as Array[int], "watchtower fills nearest first (id 11 closest)")
	# Both full: everyone remains in aura overflow and is left on the battlefield.
	var both_full: Dictionary = GarrisonAlarmRules.plan_garrison_fill(
		[tc, watch], [near_tc, near_watch], [tc, watch], {1: 10, 2: 4}
	)
	assert_eq((both_full.get("by_host", {}) as Dictionary).get(2, []) as Array[int], [] as Array[int])
	assert_eq(both_full.get("overflow"), [10, 11] as Array[int])
	# Host order is by entity_id ascending regardless of input order.
	var swapped_tc: Dictionary = _b(2, TC, 0.0)
	var swapped_watch: Dictionary = _b(1, WATCH, 3.0)
	var order_plan: Dictionary = GarrisonAlarmRules.plan_garrison_fill(
		[swapped_tc, swapped_watch], [near_tc, near_watch], [swapped_tc, swapped_watch], {}
	)
	var order_by_host: Dictionary = order_plan.get("by_host", {}) as Dictionary
	assert_eq(order_by_host.get(1, []) as Array[int], [11, 10] as Array[int], "lower-id watchtower (cap 4) fills first, nearest to it first")
	assert_eq(order_by_host.get(2, []) as Array[int], [] as Array[int], "TC receives nobody after watchtower took both")
	# Empty / invalid host list yields empty plan.
	assert_eq((GarrisonAlarmRules.plan_garrison_fill([], [near_tc], [tc]).get("in_aura", []) as Array[int]).size(), 0)
	assert_eq((GarrisonAlarmRules.plan_garrison_fill([tc], [], [tc]).get("overflow", []) as Array[int]).size(), 0)


func test_danger_radius_proximity_and_linked_aura_extension() -> void:
	assert_eq(GarrisonAlarmRules.get_danger_radius(0.0), 10.0, "minimum danger radius 10 m")
	assert_eq(GarrisonAlarmRules.get_danger_radius(7.0), 10.0, "watchtower aura 7 + 2 = 9 clamps to 10")
	assert_eq(GarrisonAlarmRules.get_danger_radius(8.0), 10.0, "tower aura 8 + 2 = 10")
	assert_eq(GarrisonAlarmRules.get_danger_radius(12.0), 14.0, "TC aura 12 + 2 = 14")
	assert_eq(GarrisonAlarmRules.get_danger_radius(17.0), 19.0, "TC with linked watchtower 17 + 2 = 19")
	assert_eq(GarrisonAlarmRules.get_danger_radius(-5.0), 10.0, "negative aura clamps")
	assert_eq(GarrisonAlarmRules.get_danger_radius(INF), 10.0, "non-finite aura clamps")
	var tc: Dictionary = _b(1, TC, 0.0)
	var tower: Dictionary = _b(2, WATCH, 10.0)
	var buildings: Array = [tc, tower]
	var threats: Array = [_threat(500, 14.0)]
	assert_true(GarrisonAlarmRules.host_is_threatened(tc, [tc], threats, 20.0, -1.0), "hostile at danger boundary 14 m (inclusive)")
	assert_false(GarrisonAlarmRules.host_is_threatened(tc, [tc], [_threat(500, 14.1)], 20.0, -1.0), "hostile just outside base danger radius")
	assert_true(GarrisonAlarmRules.host_is_threatened(tc, buildings, [_threat(500, 18.9)], 20.0, -1.0), "linked tower widens effective aura to 17 -> danger 19")
	assert_false(GarrisonAlarmRules.host_is_threatened(tc, buildings, [_threat(500, 19.1)], 20.0, -1.0), "beyond 19 m with linked tower")
	assert_false(GarrisonAlarmRules.host_is_threatened(tc, buildings, [_threat(500, 5.0, 0.0, false)], 20.0, -1.0), "dead hostile ignored")
	assert_false(GarrisonAlarmRules.host_is_threatened(tc, buildings, [], 20.0, -1.0), "empty threats safe")
	assert_false(GarrisonAlarmRules.host_is_threatened(_b(9, BARRACKS, 0.0), [], [_threat(500, 1.0)], 20.0, -1.0), "non-host never threatened")
	assert_eq(GarrisonAlarmRules.nearest_threat_distance(Vector3.ZERO, []), INF)
	assert_almost_eq(GarrisonAlarmRules.nearest_threat_distance(Vector3.ZERO, [_threat(1, 3.0, 4.0)]), 5.0, 0.001, "planar XZ distance")
	assert_true(GarrisonAlarmRules.has_hostile_within(Vector3.ZERO, [_threat(1, 3.0, 4.0)], 5.0), "radius boundary inclusive")


func test_damage_memory_three_seconds() -> void:
	assert_false(GarrisonAlarmRules.is_damage_memory_active(10.0, -1.0), "no damage recorded")
	assert_false(GarrisonAlarmRules.is_damage_memory_active(10.0, -0.5), "negative timestamp inactive")
	assert_true(GarrisonAlarmRules.is_damage_memory_active(10.0, 10.0), "fresh damage active")
	assert_true(GarrisonAlarmRules.is_damage_memory_active(12.9, 10.0), "2.9 s later still active")
	assert_true(GarrisonAlarmRules.is_damage_memory_active(13.0, 10.0), "exactly 3.0 s later active (within last 3 s)")
	assert_false(GarrisonAlarmRules.is_damage_memory_active(13.01, 10.0), "after 3.0 s memory expires")
	assert_false(GarrisonAlarmRules.is_damage_memory_active(INF, 10.0), "non-finite now inactive")
	var tc: Dictionary = _b(1, TC, 0.0)
	assert_true(GarrisonAlarmRules.host_is_threatened(tc, [tc], [], 13.0, 10.0), "recent damage threatens without visible enemy")
	assert_false(GarrisonAlarmRules.host_is_threatened(tc, [tc], [], 13.01, 10.0), "damage memory expires cleanly")
	var state: Dictionary = GarrisonAlarmRules.create_alarm_state()
	state = GarrisonAlarmRules.note_host_damage(state, 4.0)
	assert_eq(float(state.get("last_damage_time", -1.0)), 4.0, "damage timestamp stored")
	assert_false(bool(state.get("active", true)), "noting damage does not activate alarm")
	var ignored: Dictionary = GarrisonAlarmRules.note_host_damage(state, -3.0)
	assert_eq(float(ignored.get("last_damage_time", -1.0)), 4.0, "negative timestamp ignored")


func test_alarm_state_machine_danger_calm_and_auto_release() -> void:
	var fresh: Dictionary = GarrisonAlarmRules.create_alarm_state()
	assert_false(bool(fresh.get("active", true)))
	assert_false(bool(fresh.get("danger", true)))
	assert_eq(float(fresh.get("calm_remaining", -1.0)), 0.0)
	var active: Dictionary = GarrisonAlarmRules.activate_alarm(fresh, 0.0)
	assert_true(bool(active.get("active", false)))
	assert_false(bool(active.get("danger", true)), "danger evaluated on tick")
	assert_eq(float(active.get("calm_remaining", 0.0)), 5.0, "calm countdown starts at 5.0 s")
	# Threat keeps danger true and resets calm to 5.0.
	var step: Dictionary = GarrisonAlarmRules.step_alarm(active, 1.5, true)
	var danger_state: Dictionary = step.get("state", {}) as Dictionary
	assert_true(bool(danger_state.get("danger", false)))
	assert_true(bool(danger_state.get("active", false)))
	assert_false(bool(step.get("auto_released", true)))
	assert_eq(float(danger_state.get("calm_remaining", 0.0)), 5.0, "threat resets calm window")
	# Threat gone: danger clears, calm counts down.
	step = GarrisonAlarmRules.step_alarm(danger_state, 2.0, false)
	var calm_state: Dictionary = step.get("state", {}) as Dictionary
	assert_false(bool(calm_state.get("danger", true)), "danger clears once threat gone")
	assert_true(bool(calm_state.get("active", false)), "still active during calm grace")
	assert_almost_eq(float(calm_state.get("calm_remaining", 0.0)), 3.0, 0.001)
	assert_false(bool(step.get("auto_released", true)))
	# Threat returns before calm expires: resets to 5.0 again.
	step = GarrisonAlarmRules.step_alarm(calm_state, 1.0, true)
	var reset_state: Dictionary = step.get("state", {}) as Dictionary
	assert_true(bool(reset_state.get("danger", false)))
	assert_eq(float(reset_state.get("calm_remaining", 0.0)), 5.0, "returning threat resets calm")
	# Continuous 5.0 s without threat auto-releases.
	step = GarrisonAlarmRules.step_alarm(reset_state, 4.9, false)
	var almost: Dictionary = step.get("state", {}) as Dictionary
	assert_true(bool(almost.get("active", false)), "4.9 s calm still active")
	assert_almost_eq(float(almost.get("calm_remaining", 0.0)), 0.1, 0.001)
	assert_false(bool(step.get("auto_released", true)))
	step = GarrisonAlarmRules.step_alarm(almost, 0.1, false)
	var released: Dictionary = step.get("state", {}) as Dictionary
	assert_true(bool(step.get("auto_released", false)), "5.0 s calm triggers auto-release")
	assert_false(bool(released.get("active", true)), "auto-released alarm inactive")
	assert_false(bool(released.get("danger", true)))
	assert_eq(float(released.get("calm_remaining", -1.0)), 0.0)
	# No threat from activation: releases after 5.0 s.
	step = GarrisonAlarmRules.step_alarm(GarrisonAlarmRules.activate_alarm(fresh, 1.0), 4.99, false)
	assert_false(bool(step.get("auto_released", true)), "4.99 s just short")
	step = GarrisonAlarmRules.step_alarm((step.get("state", {}) as Dictionary), 0.01, false)
	assert_true(bool(step.get("auto_released", false)), "5.0 s from activation releases")
	# Inactive states ignore ticks and threats.
	var idle: Dictionary = GarrisonAlarmRules.step_alarm(fresh, 3.0, true)
	assert_false(bool(idle.get("auto_released", true)))
	assert_false(bool((idle.get("state", {}) as Dictionary).get("active", true)), "inactive alarm stays off")
	# Manual release is immediate and preserves damage memory.
	var damaged: Dictionary = GarrisonAlarmRules.note_host_damage(active, 7.0)
	var manually_released: Dictionary = GarrisonAlarmRules.release_alarm(damaged)
	assert_false(bool(manually_released.get("active", true)))
	assert_false(bool(manually_released.get("danger", true)))
	assert_eq(float(manually_released.get("calm_remaining", -1.0)), 0.0)
	assert_eq(float(manually_released.get("last_damage_time", -1.0)), 7.0, "damage memory survives release")
	# Non-finite / negative delta is treated as zero on an active threat-free alarm.
	var zero_step: Dictionary = GarrisonAlarmRules.step_alarm(GarrisonAlarmRules.activate_alarm(fresh), -2.0, false)
	assert_almost_eq(float((zero_step.get("state", {}) as Dictionary).get("calm_remaining", 0.0)), 5.0, 0.001)
	var nan_step: Dictionary = GarrisonAlarmRules.step_alarm(GarrisonAlarmRules.activate_alarm(fresh), NAN, false)
	assert_almost_eq(float((nan_step.get("state", {}) as Dictionary).get("calm_remaining", 0.0)), 5.0, 0.001)


func test_multiple_hosts_tick_independently_and_damage_timeline() -> void:
	var tc: Dictionary = _b(1, TC, 0.0)
	var tower: Dictionary = _b(2, GUARD, 20.0)
	var buildings: Array = [tc, tower]
	var tc_alarm: Dictionary = GarrisonAlarmRules.activate_alarm(GarrisonAlarmRules.create_alarm_state(), 10.0)
	var tower_alarm: Dictionary = GarrisonAlarmRules.activate_alarm(GarrisonAlarmRules.create_alarm_state(), 10.0)
	var now: float = 10.0
	var tick_delta: float = 1.0
	for tick: int in range(1, 7):
		now = 10.0 + float(tick) * tick_delta
		var tc_threat: bool = GarrisonAlarmRules.host_is_threatened(
			tc, buildings, [_threat(900, 5.0)], now, float(tc_alarm.get("last_damage_time", -1.0))
		)
		tc_alarm = (GarrisonAlarmRules.step_alarm(tc_alarm, tick_delta, tc_threat).get("state", {}) as Dictionary)
		var tower_threat: bool = GarrisonAlarmRules.host_is_threatened(
			tower, buildings, [_threat(901, 21.0)], now, float(tower_alarm.get("last_damage_time", -1.0))
		)
		tower_alarm = (GarrisonAlarmRules.step_alarm(tower_alarm, tick_delta, tower_threat).get("state", {}) as Dictionary)
	assert_true(bool(tc_alarm.get("active", false)), "threatened TC stays active")
	assert_true(bool(tc_alarm.get("danger", false)))
	assert_true(bool(tower_alarm.get("active", false)), "threatened tower stays active")
	assert_true(bool(tower_alarm.get("danger", false)))
	# Remove threats and record damage on the tower only; tower's 3 s damage memory
	# keeps it dangerous, then both release 5 s after the last danger tick.
	now = 17.0
	tower_alarm = GarrisonAlarmRules.note_host_damage(tower_alarm, now)
	for tick: int in range(1, 10):
		now = 17.0 + float(tick) * tick_delta
		var tc_threat: bool = GarrisonAlarmRules.host_is_threatened(tc, buildings, [], now, -1.0)
		tc_alarm = (GarrisonAlarmRules.step_alarm(tc_alarm, tick_delta, tc_threat).get("state", {}) as Dictionary)
		var tower_threat: bool = GarrisonAlarmRules.host_is_threatened(
			tower, buildings, [], now, float(tower_alarm.get("last_damage_time", -1.0))
		)
		tower_alarm = (GarrisonAlarmRules.step_alarm(tower_alarm, tick_delta, tower_threat).get("state", {}) as Dictionary)
		if tick == 1:
			assert_true(bool(tc_alarm.get("danger", true)) == false, "TC calm tick 1 clears danger flag")
			assert_true(bool(tc_alarm.get("active", false)), "TC still active after 1 calm second")
			assert_true(bool(tower_alarm.get("danger", false)), "tower damage memory keeps danger on tick 1")
		if tick == 3:
			assert_true(bool(tower_alarm.get("danger", false)), "damage at 17.0 still keeps danger at now 20.0 (elapsed 3.0 inclusive)")
			assert_true(bool(tower_alarm.get("active", false)))
		if tick == 4:
			assert_false(bool(tower_alarm.get("danger", true)), "damage memory expires after 3.0 s (now 21.0)")
			assert_true(bool(tower_alarm.get("active", false)), "tower enters calm grace on tick 4")
			assert_almost_eq(float(tower_alarm.get("calm_remaining", 0.0)), 4.0, 0.001, "one calm second has elapsed")
	# Timeline: damage at 17.0 keeps danger through now 20.0, then 5 calm seconds
	# (21..25) auto-release at tick 8 (now 25.0); tick 9 keeps it inactive.
	assert_false(bool(tc_alarm.get("active", true)), "TC auto-released after 5 calm seconds")
	assert_false(bool(tower_alarm.get("active", true)), "tower auto-released after damage memory + 5 calm seconds")


func test_formatting_helpers_and_tile_metadata() -> void:
	var off_state: Dictionary = {"active": false, "danger": false, "calm_remaining": 0.0, "capacity": 10, "worker_count": 0}
	assert_eq(GarrisonAlarmRules.format_hud_status(off_state), "Garrison 0 / 10 · Alarm off")
	var danger_state: Dictionary = {"active": true, "danger": true, "calm_remaining": 5.0, "capacity": 10, "worker_count": 4}
	assert_eq(GarrisonAlarmRules.format_hud_status(danger_state), "Garrison 4 / 10 · Alarm active · Danger")
	var calm_state: Dictionary = {"active": true, "danger": false, "calm_remaining": 3.2, "capacity": 6, "worker_count": 2}
	assert_eq(GarrisonAlarmRules.format_hud_status(calm_state), "Garrison 2 / 6 · Alarm active · Calm 3.2 s")
	assert_eq(GarrisonAlarmRules.format_tile_label(off_state), "Call Workers")
	assert_eq(GarrisonAlarmRules.format_tile_label(danger_state), "Dismiss Workers")
	assert_eq(GarrisonAlarmRules.get_tile_id(), "garrison_alarm")
	var tooltip: String = GarrisonAlarmRules.format_tooltip(danger_state, "G")
	assert_true(tooltip.contains("Dismiss Workers (G)"), "tooltip names action and hotkey")
	assert_true(tooltip.contains("Garrison 4 / 10 · Alarm active · Danger"), "tooltip includes status")
	assert_true(tooltip.contains("linked defensive tower auras included"), "tooltip explains linked tower auras")
	assert_true(tooltip.contains("up to 10"), "tooltip states capacity")
	assert_true(tooltip.contains("5.0 s"), "tooltip states calm window")
	assert_true(tooltip.contains("Currently sheltered: 4."), "tooltip states current occupancy")
	assert_eq(GarrisonAlarmRules.format_call_message(2, 7, 0), "Garrison alarm called: 7 worker(s) sheltered in 2 host(s).")
	assert_eq(GarrisonAlarmRules.format_call_message(1, 0, 3), "Garrison alarm dismissed: 3 worker(s) released.")
	assert_eq(GarrisonAlarmRules.format_inspect_summary(TC), "Town Center: aura 12 m, capacity 10 workers.")
	assert_eq(GarrisonAlarmRules.format_inspect_summary(GUARD), "Guard Tower: aura 8 m, capacity 6 workers.")
	assert_eq(GarrisonAlarmRules.format_inspect_summary(BARRACKS), "")
	assert_eq(GarrisonAlarmRules.REASON_OK, &"ok")
