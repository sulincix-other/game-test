extends "res://tests/framework/test_case.gd"
## MAP-VERIFY (Part 2): independent AoE2-Arabia resource-scarcity verification
## across every registered archetype x size preset x one seed per biome.
##
## Layout labelling is derived from the deterministic section order of
## [MapResourceLayout.build] (each resource kind is emitted section by section):
##   non-ocean: zone trees -> stragglers -> berries -> sheep(near,far per spawn)
##              -> home piles(gold,stone per spawn) -> wood stacks -> deer+boar
##              -> contested neutral gold/stone -> extra clumps -> fish
##   ocean (has_ocean): zone trees -> stragglers -> contested neutral gold/stone
##              -> berries -> sheep -> home piles -> wood stacks -> deer+boar
##              -> extra clumps -> fish
## AoE2 Arabia-inspired density contract (MapBiomeProfile): 8 sheep per player
## (4 near in a square cluster + 2 far pairs of 2), 2 boars, one 6-bush berry
## patch, one 3-deer herd, 2 wood stacks, and multi-node mine clusters:
## 3-node home gold (700-900/node -> 2100-2700), 2-node home stone
## (550-700/node -> 1100-1400), 2-node contested gold (500-700/node) and
## 2-node contested stone (320-450/node). Stone total always stays below gold
## total. Multi-node shapes are verified independently of order with exact
## covers / geometry: berry patches are regular hexagons with side
## CLUSTER_LINK_SPACING (2.26 m), deer herds and 3-node gold clusters are
## equilateral triangles (2.26 m), near-sheep quadruples form a square with
## side 2.26 m, and 2-node stone/contested clusters and far sheep pairs are
## compact pairs within NODE_SPACING..CLUSTER_MAX_SPACING.
##
## Fairness bounds (measured over all archetypes/presets/seeds and documented
## in the assertions below):
## - every home gold/stone deposit, sheep, boar and deer node stays within
##   `MapBiomeProfile.spawn_home_limit(spawn) + 0.5` m of its spawn; berries
##   within `spawn_home_limit + 4.0` m (validator contract).
## - non-sea home gold mine clusters sit within base clearing + 11 m; sea
##   islets use their compressed coast limit instead.
## - per-spawn home distance spread `(max - min) / max` across spawns of one
##   map stays within fair bounds per kind (see FAIR_* constants).
## - contested neutral mine clusters sit on the mid-map ring: distance from
##   the centre within `[0.30, 1.55] * mid_ring +/- 2.7 m` where
##   `mid_ring = max(ring_radius * MapBiomeProfile.CONTESTED_RING_FRACTION, 5)`;
##   on sea maps they sit on an island disc at 0.42..0.74 of its radius.
## - spawn points: inside the 2.5 m playable inset, dry, outside ridge cores,
##   forest discs and 3 m resource clearance; spawn ring radius spread within
##   preset fair bounds; spawns reach centre/home/contested nodes on foot (sea:
##   each spawn reaches its own island home nodes; neutral-island contested is
##   naval-only by design).
## - trees AND wood stacks are 1x1-tile objects (TILE_SIZE 1.1 m): snapped to
##   tile centres, unique tile cells, >= 1.1 m between tile occupants, >= 2.0 m
##   from other resource nodes; wood stacks carry WOOD_STACK_AMOUNT 80..110,
##   compact blocking radius ~0.55 m and compact <= 1.15 m model.
##
## Note on the "contested neutral gold sites <= ceil(players / 2) + 1" target:
## contested gold/stone mine clusters follow the sublinear site count
## contested_gold_clusters(p) (p=2/4/6/8 -> 1/2/2/3) with 2 nodes per site,
## literally <= ceil(players / 2) + 1 and sublinear in player count.
##
## Note on regeneration: gold/stone/tree/wood/huntable stock is finite and has
## zero regrow seconds; berry bushes alone regrow after HarvestState.REGROW_SECONDS
## (AoE2 forage-bush behaviour, not scarcity-breaking).

const ARCHETYPES: Array[StringName] = [&"mainland", &"ponds", &"island", &"sea", &"oasis"]
## Seeds 1..4 map to meadow, swamp, desert, forest through biome_for_seed().
const SWEEP_SEEDS: Array[int] = [1]
const OTHER_SEED: int = 317
const BIOME_SEEDS: Array[int] = [1, 2, 3, 4]
const LINK: float = MapResourceLayout.CLUSTER_LINK_SPACING
const CLUSTER_TOL: float = 0.06
const HOME_GOLD_MAX_CLEARING_SLACK_NON_SEA: float = 11.0
const FAIR_GOLD_SPREAD: float = 0.45
const FAIR_STONE_SPREAD: float = 0.45
const FAIR_BERRY_SPREAD: float = 0.35
const FAIR_SHEEP_NEAR_SPREAD: float = 0.40
const FAIR_SHEEP_FAR_SPREAD: float = 0.30
const FAIR_DEER_SPREAD: float = 0.60
const FAIR_BOAR_SPREAD: float = 0.35
const DUEL_RADIUS_SPREAD_MAX: float = 0.12
const SPAWN_RADIUS_SPREAD_MAX: float = 0.22
const MIN_CLEARING_BUILD_SLOTS: int = 8
const MIN_TC_SLOTS_PER_SPAWN: int = 4
const FAIR_LANE_MIN_WIDTH: float = 6.0

static var _cache: Dictionary = {}
static var _cluster_cache: Dictionary = {}


func _entry(type_id: StringName, size_id: StringName, seed_value: int, count: int = -1) -> Dictionary:
	var cap: int = MapSizePreset.get_capacity(size_id)
	var players: int = cap if count <= 0 else clampi(count, 2, cap)
	var key: String = "%s|%s|%d|%d" % [String(type_id), String(size_id), players, seed_value]
	if _cache.has(key):
		return _cache[key] as Dictionary
	var definition: MapDefinition = MapGenerator.generate_for_match(seed_value, size_id, players, null, type_id)
	var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
	var entry: Dictionary = {"definition": definition, "layout": layout}
	_cache[key] = entry
	return entry


func _fresh(type_id: StringName, size_id: StringName, seed_value: int, count: int = -1) -> Dictionary:
	var cap: int = MapSizePreset.get_capacity(size_id)
	var players: int = cap if count <= 0 else clampi(count, 2, cap)
	var definition: MapDefinition = MapGenerator.generate_for_match(seed_value, size_id, players, null, type_id)
	return {"definition": definition, "layout": MapGenerator.build_resource_layout(definition)}


func _label(type_id: StringName, size_id: StringName, seed_value: int, players: int, definition: MapDefinition) -> String:
	return "%s/%s/p%d/seed=%d/biome=%s" % [String(type_id), String(size_id), players, seed_value, String(definition.biome)]


func _kind(layout: Array[Dictionary], kind: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in layout:
		if (entry["kind"] as StringName) == kind:
			out.append(entry)
	return out


func _pos(entry: Dictionary) -> Vector2:
	return entry["pos"] as Vector2


func _centroid(nodes: Array) -> Vector2:
	var sum := Vector2.ZERO
	for node: Variant in nodes:
		sum += (node as Dictionary)["pos"] as Vector2
	return sum / float(maxi(nodes.size(), 1))


func _max_distance(nodes: Array, point: Vector2) -> float:
	var farthest: float = 0.0
	for node: Variant in nodes:
		farthest = maxf(farthest, (((node as Dictionary)["pos"]) as Vector2).distance_to(point))
	return farthest


func _centroid_distance(nodes: Array, point: Vector2) -> float:
	return _centroid(nodes).distance_to(point)


func _min_node_distance(nodes: Array, point: Vector2) -> float:
	var nearest: float = INF
	for node: Variant in nodes:
		nearest = minf(nearest, (((node as Dictionary)["pos"]) as Vector2).distance_to(point))
	return nearest


# --- Geometric exact cover (order-independent pile detection) ---------------

func _cover_triples(nodes: Array[Dictionary], target: float, tol: float) -> Array:
	var n: int = nodes.size()
	var cands: Array = []
	for i: int in range(n):
		for j: int in range(i + 1, n):
			var dij: float = _pos(nodes[i]).distance_to(_pos(nodes[j]))
			if absf(dij - target) > tol:
				continue
			for k: int in range(j + 1, n):
				var dik: float = _pos(nodes[i]).distance_to(_pos(nodes[k]))
				var djk: float = _pos(nodes[j]).distance_to(_pos(nodes[k]))
				if absf(dik - target) <= tol and absf(djk - target) <= tol:
					var err: float = absf(dij - target) + absf(dik - target) + absf(djk - target)
					cands.append({"idx": [i, j, k], "err": err})
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["err"]) < float(b["err"]))
	return _exact_cover(n, cands)


func _cover_hexagons(nodes: Array[Dictionary], target: float, tol: float) -> Array:
	var n: int = nodes.size()
	var adj: Array = []
	adj.resize(n)
	for i: int in range(n):
		adj[i] = []
	for i: int in range(n):
		for j: int in range(i + 1, n):
			if absf(_pos(nodes[i]).distance_to(_pos(nodes[j])) - target) <= tol:
				(adj[i] as Array).append(j)
				(adj[j] as Array).append(i)
	var cands: Array = []
	var seen: Dictionary = {}
	for start: int in range(n):
		var stack: Array = [[start, [start]]]
		while not stack.is_empty():
			var top: Array = stack.pop_back()
			var current: int = int(top[0])
			var path: Array = top[1] as Array
			if path.size() == 6:
				var closing: float = _pos(nodes[current]).distance_to(_pos(nodes[start]))
				if absf(closing - target) <= tol:
					var sorted_idx: Array = path.duplicate()
					sorted_idx.sort()
					var key: String = str(sorted_idx)
					if not seen.has(key):
						seen[key] = true
						var centroid := Vector2.ZERO
						var points: Array[Vector2] = []
						for idx: int in path:
							points.append(_pos(nodes[int(idx)]))
							centroid += _pos(nodes[int(idx)])
						centroid /= 6.0
						var err: float = 0.0
						for step: int in range(6):
							var a: Vector2 = points[step]
							var b: Vector2 = points[(step + 1) % 6]
							err += absf(a.distance_to(b) - target)
						for point: Vector2 in points:
							err += absf(point.distance_to(centroid) - target) * 0.5
						cands.append({"idx": sorted_idx, "err": err})
				continue
			for next_idx: Variant in (adj[current] as Array):
				var nxt: int = int(next_idx)
				if nxt == start or path.has(nxt):
					continue
				var next_path: Array = path.duplicate()
				next_path.append(nxt)
				stack.append([nxt, next_path])
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["err"]) < float(b["err"]))
	return _exact_cover(n, cands)


func _exact_cover(n: int, cands: Array) -> Array:
	if n == 0:
		return []
	var by_node: Array = []
	by_node.resize(n)
	for i: int in range(n):
		by_node[i] = []
	for ci: int in range(cands.size()):
		for member: Variant in (cands[ci]["idx"] as Array):
			(by_node[int(member)] as Array).append(ci)
	var used: Array = []
	used.resize(n)
	var chosen: Array = []
	return _search_cover(used, chosen, by_node, cands)


func _search_cover(used: Array, chosen: Array, by_node: Array, cands: Array) -> Array:
	# Most-constrained-node-first exact cover; returns group list or [].
	var target: int = -1
	var best_avail: int = 1 << 30
	for i: int in range(used.size()):
		if used[i]:
			continue
		var avail: int = 0
		for ci: Variant in (by_node[i] as Array):
			var free: bool = true
			for member: Variant in (cands[int(ci)]["idx"] as Array):
				if used[int(member)]:
					free = false
					break
			if free:
				avail += 1
		if avail == 0:
			return []
		if avail < best_avail:
			best_avail = avail
			target = i
			if avail == 1:
				break
	if target < 0:
		return chosen.duplicate()
	for ci: Variant in (by_node[target] as Array):
		var idx: Array = cands[int(ci)]["idx"] as Array
		var free: bool = true
		for member: Variant in idx:
			if used[int(member)]:
				free = false
				break
		if not free:
			continue
		for member: Variant in idx:
			used[int(member)] = true
		chosen.append(idx)
		var result: Array = _search_cover(used, chosen, by_node, cands)
		if not result.is_empty():
			return result
		chosen.pop_back()
		for member: Variant in idx:
			used[int(member)] = false
	return []


func _groups_to_clusters(nodes: Array[Dictionary], groups: Array) -> Array:
	var clusters: Array = []
	for group: Variant in groups:
		var cluster: Array[Dictionary] = []
		for idx: Variant in (group as Array):
			cluster.append(nodes[int(idx)])
		clusters.append(cluster)
	clusters.sort_custom(func(a: Array, b: Array) -> bool: return _first_index(nodes, a) < _first_index(nodes, b))
	return clusters


func _first_index(nodes: Array[Dictionary], cluster: Array) -> int:
	var first_pos: Vector2 = _pos((cluster[0] as Dictionary))
	for i: int in range(nodes.size()):
		if _pos(nodes[i]) == first_pos:
			return i
	return nodes.size()


func _is_equilateral(nodes: Array, side: float, tol: float) -> bool:
	if nodes.size() != 3:
		return false
	var a: Vector2 = _pos(nodes[0] as Dictionary)
	var b: Vector2 = _pos(nodes[1] as Dictionary)
	var c: Vector2 = _pos(nodes[2] as Dictionary)
	return absf(a.distance_to(b) - side) <= tol and absf(b.distance_to(c) - side) <= tol and absf(a.distance_to(c) - side) <= tol


## 4-node square ring (near-sheep cluster): every node sits side/sqrt(2)
## from the centroid and the closest pair distance equals side.
func _is_square(nodes: Array, side: float, tol: float) -> bool:
	if nodes.size() != 4:
		return false
	var centroid := Vector2.ZERO
	for node: Variant in nodes:
		centroid += _pos(node as Dictionary)
	centroid /= 4.0
	var ring: float = side / sqrt(2.0)
	var min_gap: float = INF
	for i: int in range(4):
		var first: Vector2 = _pos(nodes[i] as Dictionary)
		if absf(first.distance_to(centroid) - ring) > tol:
			return false
		for j: int in range(i + 1, 4):
			min_gap = minf(min_gap, first.distance_to(_pos(nodes[j] as Dictionary)))
	return absf(min_gap - side) <= tol


func _is_compact_pair(nodes: Array) -> bool:
	if nodes.size() != 2:
		return false
	var gap: float = _pos(nodes[0] as Dictionary).distance_to(_pos(nodes[1] as Dictionary))
	return gap >= MapResourceLayout.NODE_SPACING - 0.02 and gap <= MapGenerator.CLUSTER_MAX_SPACING + 0.02


## Labels layout nodes into per-spawn home groups and contested groups using
## the deterministic section order of MapResourceLayout.build.
## Gold and stone are authored as multi-node mine clusters (MapBiomeProfile
## GOLD_HOME_CLUSTER=3, STONE_HOME_CLUSTER=2, CONTESTED_*_CLUSTER=2): home
## clusters come per spawn in slot order (after contested on ocean maps, before
## contested on land maps); contested neutral clusters sit on the mid-map ring.
## Berries (6-bush hexagon) and deer (3-herd) use exact geometric covers; sheep
## are 4-near + 2 far pairs per spawn, boars are 2 per spawn and wood 2 starter
## stacks per spawn. Returns {} when counts disagree.
func _labeled_piles(definition: MapDefinition, layout: Array[Dictionary]) -> Dictionary:
	var players: int = definition.get_spawn_count()
	var ocean: bool = definition.has_ocean()
	var gold_nodes: Array[Dictionary] = _kind(layout, &"gold")
	var gold_home_per: int = MapBiomeProfile.GOLD_HOME_CLUSTER
	var gold_cont_per: int = MapBiomeProfile.CONTESTED_GOLD_CLUSTER
	var gold_cont_nodes: int = MapBiomeProfile.contested_gold_clusters(players) * gold_cont_per
	var gold_home_nodes: int = players * gold_home_per
	if gold_nodes.size() != gold_home_nodes + gold_cont_nodes:
		return {}
	var stone_nodes: Array[Dictionary] = _kind(layout, &"stone")
	var stone_home_per: int = MapBiomeProfile.STONE_HOME_CLUSTER
	var stone_cont_per: int = MapBiomeProfile.CONTESTED_STONE_CLUSTER
	var stone_cont_nodes: int = MapBiomeProfile.contested_stone_clusters(players) * stone_cont_per
	var stone_home_nodes: int = players * stone_home_per
	if stone_nodes.size() != stone_home_nodes + stone_cont_nodes:
		return {}
	var home_gold_nodes: Array[Dictionary] = gold_nodes.slice(gold_cont_nodes) if ocean else gold_nodes.slice(0, gold_home_nodes)
	var cont_gold_nodes: Array[Dictionary] = gold_nodes.slice(0, gold_cont_nodes) if ocean else gold_nodes.slice(gold_home_nodes)
	var home_stone_nodes: Array[Dictionary] = stone_nodes.slice(stone_cont_nodes) if ocean else stone_nodes.slice(0, stone_home_nodes)
	var cont_stone_nodes: Array[Dictionary] = stone_nodes.slice(0, stone_cont_nodes) if ocean else stone_nodes.slice(stone_home_nodes)
	var berry_nodes: Array[Dictionary] = _kind(layout, &"berry")
	var berry_clusters: Array = _groups_to_clusters(berry_nodes, _cover_hexagons(berry_nodes, LINK, CLUSTER_TOL))
	var deer_nodes: Array[Dictionary] = _kind(layout, &"deer")
	var deer_clusters: Array = _groups_to_clusters(deer_nodes, _cover_triples(deer_nodes, LINK, CLUSTER_TOL))
	if berry_clusters.size() != players or deer_clusters.size() != players:
		return {}
	var sheep_nodes: Array[Dictionary] = _kind(layout, &"sheep")
	var boar_nodes: Array[Dictionary] = _kind(layout, &"boar")
	var wood_nodes: Array[Dictionary] = _kind(layout, &"wood")
	if sheep_nodes.size() != players * MapBiomeProfile.SHEEP_PER_PLAYER:
		return {}
	if boar_nodes.size() != players * MapBiomeProfile.BOARS_PER_PLAYER or wood_nodes.size() != players * MapBiomeProfile.WOOD_STACKS_PER_PLAYER:
		return {}
	var sheep_near: Array = []
	var sheep_far: Array = []
	var sheep_far_pairs: Array = []
	var wood: Array = []
	var per_spawn_sheep: int = MapBiomeProfile.SHEEP_PER_PLAYER
	for si: int in range(players):
		var base_sheep: int = si * per_spawn_sheep
		sheep_near.append(sheep_nodes.slice(base_sheep, base_sheep + MapBiomeProfile.SHEEP_NEAR_COUNT))
		var far_flat: Array = []
		var far_pairs: Array = []
		for pair_index: int in range(MapBiomeProfile.SHEEP_FAR_PAIRS):
			var pair_start: int = base_sheep + MapBiomeProfile.SHEEP_NEAR_COUNT + pair_index * MapBiomeProfile.SHEEP_FAR_PAIR_SIZE
			var pair: Array = sheep_nodes.slice(pair_start, pair_start + MapBiomeProfile.SHEEP_FAR_PAIR_SIZE)
			far_pairs.append(pair)
			for node: Variant in pair:
				far_flat.append(node)
		sheep_far.append(far_flat)
		sheep_far_pairs.append(far_pairs)
		wood.append(wood_nodes.slice(si * MapBiomeProfile.WOOD_STACKS_PER_PLAYER, (si + 1) * MapBiomeProfile.WOOD_STACKS_PER_PLAYER))
	return {
		"spawns": _spawns(definition),
		"home_gold": _group_nodes(home_gold_nodes, gold_home_per),
		"home_stone": _group_nodes(home_stone_nodes, stone_home_per),
		"contested_gold": _group_nodes(cont_gold_nodes, gold_cont_per),
		"contested_stone": _group_nodes(cont_stone_nodes, stone_cont_per),
		"berries": berry_clusters,
		"deer": deer_clusters,
		"sheep_near": sheep_near,
		"sheep_far": sheep_far,
		"sheep_far_pairs": sheep_far_pairs,
		"boar": _group_nodes(boar_nodes, MapBiomeProfile.BOARS_PER_PLAYER),
		"wood": wood,
	}


func _group_nodes(nodes: Array[Dictionary], per_group: int) -> Array:
	var groups: Array = []
	var size: int = maxi(per_group, 1)
	var index: int = 0
	while index + size <= nodes.size():
		var group: Array[Dictionary] = []
		for offset: int in range(size):
			group.append(nodes[index + offset])
		groups.append(group)
		index += size
	return groups


func _spawns(definition: MapDefinition) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for index: int in range(definition.get_spawn_count()):
		out.append(definition.get_spawn_xz(index))
	return out


# --- Tests ------------------------------------------------------------------

func test_cluster_geometry_and_counts_follow_aoe2_scarcity_contract() -> void:
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in MapSizePreset.all_ids():
			var players: int = MapSizePreset.get_capacity(size_id)
			for seed_value: int in SWEEP_SEEDS:
				var entry: Dictionary = _entry(type_id, size_id, seed_value)
				var definition: MapDefinition = entry["definition"] as MapDefinition
				var layout: Array[Dictionary] = entry["layout"] as Array[Dictionary]
				var label: String = _label(type_id, size_id, seed_value, players, definition)
				assert_eq(definition.validate(), PackedStringArray(), "%s definition validates" % label)
				var errors: PackedStringArray = MapGenerator.validate_multiplayer_definition(definition)
				assert_eq(errors, PackedStringArray(), "%s multiplayer validator: %s" % [label, str(errors)])
				assert_eq(definition.get_spawn_count(), players, "%s spawn count" % label)
				assert_eq(definition.player_capacity, players, "%s player capacity" % label)
				var expected: Dictionary = MapBiomeProfile.expected_counts(definition)
				assert_eq(layout.size(), MapResourceLayout.expected_total(expected), "%s layout total matches expected_total" % label)
				var counts: Dictionary = {}
				for item: Dictionary in layout:
					var kind: StringName = item["kind"] as StringName
					counts[kind] = int(counts.get(kind, 0)) + 1
				for kind: StringName in expected.keys():
					assert_eq(int(counts.get(kind, 0)), int(expected[kind]), "%s count %s matches profile" % [label, String(kind)])
				# Independent density arithmetic: multi-node home mine clusters per
				# player plus sublinear contested neutral mine clusters.
				var contested_gold_sites: int = MapBiomeProfile.contested_gold_clusters(players)
				var contested_stone_sites: int = MapBiomeProfile.contested_stone_clusters(players)
				assert_eq(int(counts.get(&"gold", 0)), players * MapBiomeProfile.GOLD_HOME_CLUSTER + contested_gold_sites * MapBiomeProfile.CONTESTED_GOLD_CLUSTER, "%s gold nodes = home clusters + contested neutral clusters" % label)
				assert_eq(int(counts.get(&"stone", 0)), players * MapBiomeProfile.STONE_HOME_CLUSTER + contested_stone_sites * MapBiomeProfile.CONTESTED_STONE_CLUSTER, "%s stone nodes = home clusters + contested neutral clusters" % label)
				assert_eq(int(counts.get(&"berry", 0)), players * MapBiomeProfile.BERRY_PATCH_SIZE, "%s one 6-bush patch per player" % label)
				assert_eq(int(counts.get(&"sheep", 0)), players * MapBiomeProfile.SHEEP_PER_PLAYER, "%s 8 sheep per player (4 near + 2 far pairs)" % label)
				assert_eq(int(counts.get(&"boar", 0)), players * MapBiomeProfile.BOARS_PER_PLAYER, "%s 2 boars per player" % label)
				assert_eq(int(counts.get(&"deer", 0)), players * MapBiomeProfile.DEER_HERD_SIZE, "%s one 3-deer herd per player" % label)
				assert_eq(int(counts.get(&"wood", 0)), players * MapBiomeProfile.WOOD_STACKS_PER_PLAYER, "%s two wood stacks per player" % label)
				assert_true(int(expected.get(&"fish", 0)) >= 1, "%s fish budget positive (expected_counts drives fish shoals)" % label)
				# Gold and stone use AoE2-style multi-node mine clusters.
				var gold_nodes: Array[Dictionary] = _kind(layout, &"gold")
				assert_eq(gold_nodes.size(), players * MapBiomeProfile.GOLD_HOME_CLUSTER + contested_gold_sites * MapBiomeProfile.CONTESTED_GOLD_CLUSTER, "%s gold deposit nodes" % label)
				var stone_nodes: Array[Dictionary] = _kind(layout, &"stone")
				assert_eq(stone_nodes.size(), players * MapBiomeProfile.STONE_HOME_CLUSTER + contested_stone_sites * MapBiomeProfile.CONTESTED_STONE_CLUSTER, "%s stone deposit nodes" % label)
				# Geometric multi-node shapes: berries (6-bush hexagon) and deer (3-herd).
				var berry_nodes: Array[Dictionary] = _kind(layout, &"berry")
				var berry_groups: Array = _cover_hexagons(berry_nodes, LINK, CLUSTER_TOL)
				assert_false(berry_groups.is_empty(), "%s every berry node belongs to a regular 6-bush hexagon" % label)
				assert_eq(berry_groups.size(), players, "%s exactly one six-bush patch per player" % label)
				for group: Variant in berry_groups:
					assert_eq((group as Array).size(), 6, "%s berry patch holds 6 bushes" % label)
				var deer_nodes: Array[Dictionary] = _kind(layout, &"deer")
				var deer_groups: Array = _cover_triples(deer_nodes, LINK, CLUSTER_TOL)
				assert_false(deer_groups.is_empty(), "%s deer nodes form 3-deer herds" % label)
				assert_eq(deer_groups.size(), players, "%s one 3-deer herd per spawn" % label)
				assert_eq(int(counts.get(&"deer", 0)) >= 3, true, "%s at least one 3-deer herd exists" % label)
				var piles: Dictionary = _labeled_piles(definition, layout)
				assert_false(piles.is_empty(), "%s labeled pile sections resolve" % label)
				if piles.is_empty():
					continue
				for si: int in range(players):
					assert_true(_is_square(piles["sheep_near"][si] as Array, LINK, CLUSTER_TOL), "%s near sheep p%d form a 4-node square cluster" % [label, si])
					var far_pairs: Array = piles["sheep_far_pairs"][si] as Array
					assert_eq(far_pairs.size(), MapBiomeProfile.SHEEP_FAR_PAIRS, "%s far sheep p%d has 2 pairs" % [label, si])
					for pair: Variant in far_pairs:
						assert_true(_is_compact_pair(pair as Array), "%s far sheep pair p%d is compact" % [label, si])
					assert_eq((piles["sheep_far"][si] as Array).size(), MapBiomeProfile.SHEEP_FAR_PAIRS * MapBiomeProfile.SHEEP_FAR_PAIR_SIZE, "%s far sheep p%d total" % [label, si])
					assert_eq((piles["boar"][si] as Array).size(), MapBiomeProfile.BOARS_PER_PLAYER, "%s boars p%d" % [label, si])
					assert_eq((piles["home_gold"][si] as Array).size(), MapBiomeProfile.GOLD_HOME_CLUSTER, "%s home gold cluster p%d" % [label, si])
					assert_true(_is_equilateral(piles["home_gold"][si] as Array, LINK, CLUSTER_TOL), "%s home gold p%d forms a 3-node pile" % [label, si])
					assert_true(_is_compact_pair(piles["home_stone"][si] as Array), "%s home stone p%d forms a 2-node pile" % [label, si])
					assert_eq((piles["wood"][si] as Array).size(), MapBiomeProfile.WOOD_STACKS_PER_PLAYER, "%s wood stacks p%d" % [label, si])
				for gold_cluster: Variant in piles["contested_gold"] as Array:
					assert_eq((gold_cluster as Array).size(), MapBiomeProfile.CONTESTED_GOLD_CLUSTER, "%s contested gold cluster node count" % label)
					assert_true(_is_compact_pair(gold_cluster as Array), "%s contested gold cluster is compact" % label)
				for stone_cluster: Variant in piles["contested_stone"] as Array:
					assert_eq((stone_cluster as Array).size(), MapBiomeProfile.CONTESTED_STONE_CLUSTER, "%s contested stone cluster node count" % label)
					assert_true(_is_compact_pair(stone_cluster as Array), "%s contested stone cluster is compact" % label)
				# Authored finite amount ranges per kind (gold/stone split checked below).
				_assert_amount_range(layout, &"tree", 0, 1000, label)
				_assert_amount_range(layout, &"wood", (MapBiomeProfile.WOOD_STACK_AMOUNT.x), MapBiomeProfile.WOOD_STACK_AMOUNT.y, label)
				_assert_amount_range(layout, &"berry", MapBiomeProfile.BERRY_AMOUNT.x, MapBiomeProfile.BERRY_AMOUNT.y, label)
				_assert_amount_range(layout, &"sheep", MapBiomeProfile.SHEEP_AMOUNT, MapBiomeProfile.SHEEP_AMOUNT, label)
				_assert_amount_range(layout, &"boar", MapBiomeProfile.BOAR_AMOUNT, MapBiomeProfile.BOAR_AMOUNT, label)
				_assert_amount_range(layout, &"deer", MapBiomeProfile.DEER_AMOUNT, MapBiomeProfile.DEER_AMOUNT, label)
				_assert_amount_range(layout, &"fish", MapBiomeProfile.FISH_AMOUNT, MapBiomeProfile.FISH_AMOUNT, label)
				for item: Dictionary in layout:
					assert_true(int(item["amount"]) > 0, "%s node amount positive" % label)
					assert_true(is_finite(_pos(item).x) and is_finite(_pos(item).y), "%s node position finite" % label)


func _assert_amount_range(layout: Array[Dictionary], kind: StringName, low: int, high: int, label: String) -> void:
	for item: Dictionary in _kind(layout, kind):
		var amount: int = int(item["amount"])
		if kind == &"tree":
			var variant: StringName = item.get("variant", &"") as StringName
			var bounds: Vector2i = MapGenerator.SPECIES_AMOUNTS.get(variant, Vector2i(-1, -1)) as Vector2i
			assert_true(bounds.x > 0 and amount >= bounds.x and amount <= bounds.y, "%s tree %s amount %d within species range" % [label, String(variant), amount])
		elif amount < low or amount > high:
			assert_true(false, "%s %s amount %d outside authored range %d..%d" % [label, String(kind), amount, low, high])


func test_home_resources_are_scarce_finite_piles_near_each_spawn() -> void:
	# AoE2 Arabia-inspired density contract (MapBiomeProfile): 8 sheep (4 near +
	# 2 far pairs), 2 boars, 6-bush berry patch, 3-deer herd, 2 wood stacks,
	# 3-node home gold (700-900/node), 2-node home stone (550-700/node), 2-node
	# contested gold (500-700/node) and stone (320-450/node) clusters; stone
	# always lower value than gold.
	assert_eq(MapBiomeProfile.SHEEP_PER_PLAYER, 8, "8 sheep per player (4 close + 2 pairs)")
	assert_eq(MapBiomeProfile.SHEEP_NEAR_COUNT, 4, "4 close sheep per player")
	assert_eq(MapBiomeProfile.SHEEP_FAR_PAIRS, 2, "2 far sheep pairs per player")
	assert_eq(MapBiomeProfile.BOARS_PER_PLAYER, 2, "2 boars per player")
	assert_eq(MapBiomeProfile.BERRY_PATCH_SIZE, 6, "6-bush berry patch per player")
	assert_eq(MapBiomeProfile.DEER_HERD_SIZE, 3, "3-deer herd per player (AoE2 Arabia herds 3-4)")
	assert_eq(MapBiomeProfile.GOLD_HOME_CLUSTER, 3, "home gold is a 3-node mine cluster per player")
	assert_eq(MapBiomeProfile.STONE_HOME_CLUSTER, 2, "home stone is a 2-node mine cluster per player")
	assert_eq(MapBiomeProfile.CONTESTED_GOLD_CLUSTER, 2, "contested gold is a 2-node mine cluster per neutral site")
	assert_eq(MapBiomeProfile.CONTESTED_STONE_CLUSTER, 2, "contested stone is a 2-node mine cluster per neutral site")
	assert_true(MapBiomeProfile.GOLD_HOME_AMOUNT.x * MapBiomeProfile.GOLD_HOME_CLUSTER > MapBiomeProfile.STONE_HOME_AMOUNT.y * MapBiomeProfile.STONE_HOME_CLUSTER, "home gold cluster richer than home stone cluster")
	assert_true(MapBiomeProfile.GOLD_CONTESTED_AMOUNT.x * MapBiomeProfile.CONTESTED_GOLD_CLUSTER > MapBiomeProfile.STONE_CONTESTED_AMOUNT.y * MapBiomeProfile.CONTESTED_STONE_CLUSTER, "contested gold cluster richer than contested stone cluster")
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in MapSizePreset.all_ids():
			var players: int = MapSizePreset.get_capacity(size_id)
			for seed_value: int in SWEEP_SEEDS:
				var entry: Dictionary = _entry(type_id, size_id, seed_value)
				var definition: MapDefinition = entry["definition"] as MapDefinition
				var layout: Array[Dictionary] = entry["layout"] as Array[Dictionary]
				var label: String = _label(type_id, size_id, seed_value, players, definition)
				var piles: Dictionary = _labeled_piles(definition, layout)
				assert_false(piles.is_empty(), "%s labeled pile sections resolve" % label)
				if piles.is_empty():
					continue
				var spawns: Array = piles["spawns"] as Array
				var gold_total: int = 0
				var stone_total: int = 0
				for cluster: Variant in (piles["contested_gold"] as Array):
					for node: Dictionary in (cluster as Array):
						gold_total += int(node["amount"])
				for cluster: Variant in (piles["contested_stone"] as Array):
					for node: Dictionary in (cluster as Array):
						stone_total += int(node["amount"])
				for si: int in range(players):
					var spawn: Vector2 = spawns[si] as Vector2
					var home_limit: float = MapBiomeProfile.spawn_home_limit(definition, spawn)
					var clearing: float = MapBiomeProfile.effective_clearing_radius(definition, spawn)
					var tag: String = "%s spawn=%d" % [label, si]
					# --- one 3-node home gold mine cluster per player
					var gold: Array = piles["home_gold"][si] as Array
					assert_eq(gold.size(), MapBiomeProfile.GOLD_HOME_CLUSTER, "%s home gold cluster node count" % tag)
					assert_true(_is_equilateral(gold, LINK, CLUSTER_TOL), "%s home gold cluster forms a 3-node pile" % tag)
					assert_true(_max_distance(gold, spawn) <= home_limit + 0.5, "%s home gold max node distance %.2f <= spawn_home_limit+0.5 (%.2f)" % [tag, _max_distance(gold, spawn), home_limit + 0.5])
					if type_id != &"sea":
						assert_true(_centroid_distance(gold, spawn) <= clearing + HOME_GOLD_MAX_CLEARING_SLACK_NON_SEA, "%s home gold centroid %.2f within clearing %.1f + %.1f (measured drift on cramped maps)" % [tag, _centroid_distance(gold, spawn), clearing, HOME_GOLD_MAX_CLEARING_SLACK_NON_SEA])
					var gold_stock: int = 0
					for node: Dictionary in gold:
						var amount: int = int(node["amount"])
						gold_stock += amount
						gold_total += amount
						assert_true(amount >= MapBiomeProfile.GOLD_HOME_AMOUNT.x and amount <= MapBiomeProfile.GOLD_HOME_AMOUNT.y, "%s home gold amount %d within %s" % [tag, amount, str(MapBiomeProfile.GOLD_HOME_AMOUNT)])
					var gold_bounds: Vector2i = MapBiomeProfile.GOLD_HOME_AMOUNT * MapBiomeProfile.GOLD_HOME_CLUSTER
					assert_true(gold_stock >= gold_bounds.x and gold_stock <= gold_bounds.y, "%s home gold stock %d finite within %d..%d" % [tag, gold_stock, gold_bounds.x, gold_bounds.y])
					# --- one 2-node home stone mine cluster per player, lower value than gold
					var stone: Array = piles["home_stone"][si] as Array
					assert_eq(stone.size(), MapBiomeProfile.STONE_HOME_CLUSTER, "%s home stone cluster node count" % tag)
					assert_true(_is_compact_pair(stone), "%s home stone cluster forms a 2-node pile" % tag)
					assert_true(_max_distance(stone, spawn) <= home_limit + 0.5, "%s home stone max node distance %.2f <= spawn_home_limit+0.5" % [tag, _max_distance(stone, spawn)])
					var stone_stock: int = 0
					for node: Dictionary in stone:
						var amount: int = int(node["amount"])
						stone_stock += amount
						stone_total += amount
						assert_true(amount >= MapBiomeProfile.STONE_HOME_AMOUNT.x and amount <= MapBiomeProfile.STONE_HOME_AMOUNT.y, "%s home stone amount %d within %s" % [tag, amount, str(MapBiomeProfile.STONE_HOME_AMOUNT)])
					assert_true(stone_stock < gold_stock, "%s home stone deposit value %d < home gold deposit value %d" % [tag, stone_stock, gold_stock])
					# --- exactly one six-bush berry patch
					var berry: Array = piles["berries"][si] as Array
					assert_eq(berry.size(), MapBiomeProfile.BERRY_PATCH_SIZE, "%s six-bush berry patch" % tag)
					assert_true(_max_distance(berry, spawn) <= home_limit + 4.0, "%s berry patch max node distance %.2f <= spawn_home_limit+4.0" % [tag, _max_distance(berry, spawn)])
					# --- 4 near sheep (AoE2 4 close sheep) + 2 far pairs of 2 sheep
					var near_sheep: Array = piles["sheep_near"][si] as Array
					var far_sheep: Array = piles["sheep_far"][si] as Array
					var far_pairs: Array = piles["sheep_far_pairs"][si] as Array
					assert_eq(near_sheep.size(), MapBiomeProfile.SHEEP_NEAR_COUNT, "%s near sheep count matches authored" % tag)
					assert_true(_is_square(near_sheep, LINK, CLUSTER_TOL), "%s near sheep form a 4-node square cluster" % tag)
					assert_eq(far_pairs.size(), MapBiomeProfile.SHEEP_FAR_PAIRS, "%s far sheep pair count" % tag)
					for pair: Variant in far_pairs:
						assert_true(_is_compact_pair(pair as Array), "%s far sheep pair is compact" % tag)
					assert_eq(far_sheep.size(), MapBiomeProfile.SHEEP_FAR_PAIRS * MapBiomeProfile.SHEEP_FAR_PAIR_SIZE, "%s far sheep count" % tag)
					assert_true(_max_distance(near_sheep, spawn) <= home_limit + 0.5, "%s near sheep max distance %.2f <= spawn_home_limit+0.5" % [tag, _max_distance(near_sheep, spawn)])
					assert_true(_max_distance(far_sheep, spawn) <= home_limit + 0.5, "%s far sheep max distance %.2f <= spawn_home_limit+0.5" % [tag, _max_distance(far_sheep, spawn)])
					for pair: Variant in far_pairs:
						var pair_distance: float = _centroid_distance(pair as Array, spawn)
						assert_true(pair_distance <= home_limit + 0.5, "%s far sheep pair distance %.2f <= spawn_home_limit+0.5" % [tag, pair_distance])
						assert_true(pair_distance >= clearing + 4.0, "%s far sheep pair sits beyond the near ring (%.2f >= clearing %.1f + 4.0)" % [tag, pair_distance, clearing])
					# --- two boars per player (AoE2 Arabia)
					var boars: Array = piles["boar"][si] as Array
					assert_eq(boars.size(), MapBiomeProfile.BOARS_PER_PLAYER, "%s boar count" % tag)
					for boar_node: Dictionary in boars:
						assert_true(_pos(boar_node).distance_to(spawn) <= home_limit + 0.5, "%s boar distance %.2f <= spawn_home_limit+0.5" % [tag, _pos(boar_node).distance_to(spawn)])
					# --- one 3-deer herd (at least one map-wide; authored one per spawn)
					var deer: Array = piles["deer"][si] as Array
					assert_eq(deer.size(), MapBiomeProfile.DEER_HERD_SIZE, "%s 3-deer herd" % tag)
					assert_true(_is_equilateral(deer, LINK, CLUSTER_TOL), "%s deer herd forms a tight 3-node cluster" % tag)
					assert_true(_max_distance(deer, spawn) <= home_limit + 0.5, "%s deer herd max distance %.2f <= spawn_home_limit+0.5" % [tag, _max_distance(deer, spawn)])
					# --- two wood starter stacks
					var wood: Array = piles["wood"][si] as Array
					var min_wood: float = minf(4.5, home_limit * 0.5)
					for stack: Dictionary in wood:
						var d: float = _pos(stack).distance_to(spawn)
						assert_true(d >= min_wood and d <= home_limit + 0.5, "%s wood stack distance %.2f within %.1f..%.1f" % [tag, d, min_wood, home_limit + 0.5])
						var amount: int = int(stack["amount"])
						assert_true(amount >= MapBiomeProfile.WOOD_STACK_AMOUNT.x and amount <= MapBiomeProfile.WOOD_STACK_AMOUNT.y, "%s wood amount %d within %s" % [tag, amount, str(MapBiomeProfile.WOOD_STACK_AMOUNT)])
				# --- finite stock totals (no per-player explosion, stone scarcer than gold)
				var gold_bounds: Vector2i = MapBiomeProfile.gold_stock_bounds(definition)
				var stone_bounds: Vector2i = MapBiomeProfile.stone_stock_bounds(definition)
				assert_true(gold_total >= gold_bounds.x and gold_total <= gold_bounds.y, "%s finite gold stock %d within %d..%d" % [label, gold_total, gold_bounds.x, gold_bounds.y])
				assert_true(stone_total >= stone_bounds.x and stone_total <= stone_bounds.y, "%s finite stone stock %d within %d..%d" % [label, stone_total, stone_bounds.x, stone_bounds.y])
				assert_true(stone_total < gold_total, "%s stone stock %d scarcer than gold %d" % [label, stone_total, gold_total])
	# --- no hidden regeneration: only berries regrow (AoE2 forage bushes).
	for kind: StringName in [&"gold", &"stone", &"tree", &"wood", &"sheep", &"boar", &"deer", &"fish"]:
		assert_eq(HarvestState.get_regrow_seconds(kind), 0.0, "%s never regrows or respawns" % String(kind))
	assert_true(HarvestState.get_regrow_seconds(&"berry") > 0.0, "berry bushes regrow after the documented timer (forage exception)")
	assert_true(HarvestState.get_regrow_seconds(&"berry") <= 120.0, "berry regrow stays short relative to a 8-15 minute match")


func test_contested_neutral_gold_is_sublinear_and_strategic() -> void:
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in MapSizePreset.all_ids():
			var players: int = MapSizePreset.get_capacity(size_id)
			for seed_value: int in SWEEP_SEEDS:
				var entry: Dictionary = _entry(type_id, size_id, seed_value)
				var definition: MapDefinition = entry["definition"] as MapDefinition
				var layout: Array[Dictionary] = entry["layout"] as Array[Dictionary]
				var label: String = _label(type_id, size_id, seed_value, players, definition)
				var piles: Dictionary = _labeled_piles(definition, layout)
				assert_false(piles.is_empty(), "%s labeled pile sections resolve" % label)
				if piles.is_empty():
					continue
				var contested_gold: Array = piles["contested_gold"] as Array
				var contested_stone: Array = piles["contested_stone"] as Array
				var gold_per_site: int = MapBiomeProfile.CONTESTED_GOLD_CLUSTER
				var stone_per_site: int = MapBiomeProfile.CONTESTED_STONE_CLUSTER
				var expected_gold_sites: int = MapBiomeProfile.contested_gold_clusters(players)
				var expected_stone_sites: int = MapBiomeProfile.contested_stone_clusters(players)
				var bulk_site_bound: int = int(ceil(float(players) / 2.0)) + 1
				# Single-node contested contract: SITES == NODES == sublinear profile.
				assert_eq(contested_gold.size(), expected_gold_sites, "%s contested gold sites follow sublinear profile" % label)
				assert_less_equal(float(contested_gold.size()), float(bulk_site_bound), "%s contested neutral gold SITES %d <= ceil(%d/2)+1" % [label, contested_gold.size(), players])
				assert_less_equal(float(contested_gold.size() * gold_per_site), float(bulk_site_bound * gold_per_site), "%s contested neutral gold NODES %d <= %d*(ceil(%d/2)+1)" % [label, contested_gold.size() * gold_per_site, gold_per_site, players])
				assert_less_equal(float(contested_gold.size()), float(players - 1), "%s contested gold is shared/sublinear, not per-player (%d sites < %d players)" % [label, contested_gold.size(), players])
				assert_less_equal(float(contested_gold.size() * gold_per_site), float(players * MapBiomeProfile.GOLD_HOME_CLUSTER - 1), "%s contested gold nodes fewer than home gold nodes" % label)
				assert_eq(contested_stone.size(), expected_stone_sites, "%s contested stone sites follow profile" % label)
				assert_less_equal(float(contested_stone.size()), float(contested_gold.size()), "%s contested stone sites <= contested gold sites" % label)
				var ring_radius: float = float(MapSizePreset.get_preset(size_id)["ring_radius"])
				var mid_ring: float = maxf(ring_radius * MapBiomeProfile.CONTESTED_RING_FRACTION, 5.0)
				var bounds: Rect2 = definition.playable_bounds
				var center: Vector2 = bounds.position + bounds.size * 0.5
				var spawns: Array = piles["spawns"] as Array
				for kind: StringName in [&"gold", &"stone"]:
					var clusters: Array = contested_gold if kind == &"gold" else contested_stone
					var amount_range: Vector2i = MapBiomeProfile.GOLD_CONTESTED_AMOUNT if kind == &"gold" else MapBiomeProfile.STONE_CONTESTED_AMOUNT
					for ci: int in range(clusters.size()):
						var cluster: Array = clusters[ci] as Array
						var tag: String = "%s contested %s pile=%d" % [label, String(kind), ci]
						assert_eq(cluster.size(), gold_per_site if kind == &"gold" else stone_per_site, "%s node count per contested site" % tag)
						for node: Dictionary in cluster:
							var amount: int = int(node["amount"])
							assert_true(amount >= amount_range.x and amount <= amount_range.y, "%s amount %d within contested range %s" % [tag, amount, str(amount_range)])
						var centroid: Vector2 = _centroid(cluster)
						for si: int in range(players):
							var spawn: Vector2 = spawns[si] as Vector2
							var clearing: float = MapBiomeProfile.effective_clearing_radius(definition, spawn)
							assert_true(_min_node_distance(cluster, spawn) >= clearing + 0.4, "%s stays outside spawn %d clearing (min node %.2f >= %.1f + 0.4)" % [tag, si, _min_node_distance(cluster, spawn), clearing])
						if type_id == &"sea":
							# Sea: contested stake island interiors at 0.42..0.74 of an island radius.
							var best_margin: float = INF
							for land_index: int in range(definition.land_centers.size()):
								var margin: float = centroid.distance_to(definition.land_centers[land_index]) - definition.land_radii[land_index] * 0.74
								best_margin = minf(best_margin, margin)
							assert_true(best_margin <= 2.7, "%s lies on a strategic island (margin %.2f <= 2.7)" % [tag, best_margin])
							assert_true(TerrainShape.is_land(definition, centroid.x, centroid.y), "%s centroid on dry island land" % tag)
						else:
							var distance: float = centroid.distance_to(center)
							var low: float = mid_ring * 0.30 - 2.7
							var high: float = mid_ring * 1.55 + 2.7
							assert_true(distance >= low and distance <= high, "%s centroid distance %.2f within strategic mid ring %.2f..%.2f (mid_ring=%.2f)" % [tag, distance, low, high, mid_ring])
					# At least the first contested pile of each kind should sit near the classic mid ring on open maps.
				if type_id != &"sea" and not contested_gold.is_empty():
					var nearest_gold: float = INF
					for cluster: Variant in contested_gold:
						nearest_gold = minf(nearest_gold, _centroid(cluster as Array).distance_to(center))
					assert_true(nearest_gold <= mid_ring * 1.25 + 2.7, "%s has a contested gold pile near the mid ring (%.2f <= %.2f)" % [label, nearest_gold, mid_ring * 1.25 + 2.7])


func test_home_resource_distances_are_fair_across_spawns() -> void:
	var fair_limits: Dictionary = {
		"home_gold": FAIR_GOLD_SPREAD,
		"home_stone": FAIR_STONE_SPREAD,
		"berries": FAIR_BERRY_SPREAD,
		"sheep_near": FAIR_SHEEP_NEAR_SPREAD,
		"sheep_far": FAIR_SHEEP_FAR_SPREAD,
		"deer": FAIR_DEER_SPREAD,
	}
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in MapSizePreset.all_ids():
			var players: int = MapSizePreset.get_capacity(size_id)
			for seed_value: int in SWEEP_SEEDS:
				var entry: Dictionary = _entry(type_id, size_id, seed_value)
				var definition: MapDefinition = entry["definition"] as MapDefinition
				var layout: Array[Dictionary] = entry["layout"] as Array[Dictionary]
				var label: String = _label(type_id, size_id, seed_value, players, definition)
				var piles: Dictionary = _labeled_piles(definition, layout)
				assert_false(piles.is_empty(), "%s labeled pile sections resolve" % label)
				if piles.is_empty():
					continue
				var spawns: Array = piles["spawns"] as Array
				for kind_key: String in fair_limits.keys():
					var distances: Array[float] = []
					var clusters: Array = piles[kind_key] as Array
					for si: int in range(players):
						var spawn: Vector2 = spawns[si] as Vector2
						var distance: float = 0.0
						if kind_key == "sheep_far":
							# 2 far pairs sit on opposing sides; average node distance
							# measures fair distance without cancelling out in a centroid.
							var far_total: float = 0.0
							for far_node: Variant in clusters[si] as Array:
								far_total += _pos(far_node as Dictionary).distance_to(spawn)
							distance = far_total / float(maxi((clusters[si] as Array).size(), 1))
						else:
							distance = _centroid_distance(clusters[si] as Array, spawn)
						assert_true(is_finite(distance), "%s %s p%d distance finite" % [label, kind_key, si])
						distances.append(distance)
					var spread: float = _relative_spread(distances)
					assert_true(spread <= float(fair_limits[kind_key]), "%s %s per-spawn centroid spread %.2f <= %.2f (distances=%s)" % [label, kind_key, spread, float(fair_limits[kind_key]), _fmt_distances(distances)])
				var boar_distances: Array[float] = []
				for si: int in range(players):
					var boar_group: Array = piles["boar"][si] as Array
					var total_boar_distance: float = 0.0
					for boar_node: Variant in boar_group:
						total_boar_distance += _pos(boar_node as Dictionary).distance_to(spawns[si] as Vector2)
					boar_distances.append(total_boar_distance / float(maxi(boar_group.size(), 1)))
				var boar_spread: float = _relative_spread(boar_distances)
				assert_true(boar_spread <= FAIR_BOAR_SPREAD, "%s boar per-spawn distance spread %.2f <= %.2f (distances=%s)" % [label, boar_spread, FAIR_BOAR_SPREAD, _fmt_distances(boar_distances)])
				# --- spawn ring fairness and spacing
				var bounds: Rect2 = definition.playable_bounds
				var center: Vector2 = bounds.position + bounds.size * 0.5
				var radii: Array[float] = []
				for si: int in range(players):
					radii.append((spawns[si] as Vector2).distance_to(center))
				var radius_spread: float = _relative_spread(radii)
				if players == 2:
					assert_true(radius_spread <= DUEL_RADIUS_SPREAD_MAX, "%s duel spawn ring radii fair: spread %.2f <= %.2f (radii=%s)" % [label, radius_spread, DUEL_RADIUS_SPREAD_MAX, _fmt_distances(radii)])
				else:
					assert_true(radius_spread <= SPAWN_RADIUS_SPREAD_MAX, "%s %d-player spawn ring radii fair: spread %.2f <= %.2f (radii=%s)" % [label, players, radius_spread, SPAWN_RADIUS_SPREAD_MAX, _fmt_distances(radii)])
				var min_pair: float = INF
				for a: int in range(players):
					for b: int in range(a + 1, players):
						min_pair = minf(min_pair, (spawns[a] as Vector2).distance_to(spawns[b] as Vector2))
				assert_true(min_pair >= 8.0, "%s spawn pair spacing %.2f >= 8.0" % [label, min_pair])
				if players == 2:
					var min_side: float = minf(bounds.size.x, bounds.size.y)
					var separation: float = (spawns[0] as Vector2).distance_to(spawns[1] as Vector2)
					assert_true(separation >= 14.0 and separation >= min_side * 0.35, "%s duel spawns well separated: %.1f >= max(14, %.1f)" % [label, separation, min_side * 0.35])


func _relative_spread(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var low: float = INF
	var high: float = 0.0
	for value: float in values:
		low = minf(low, value)
		high = maxf(high, value)
	return (high - low) / maxf(high, 0.001)


func _fmt_distances(values: Array[float]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for value: float in values:
		parts.append("%.1f" % value)
	return "[%s]" % ", ".join(parts)


func test_nodes_respect_terrain_water_bounds_and_spacing() -> void:
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in MapSizePreset.all_ids():
			var players: int = MapSizePreset.get_capacity(size_id)
			for seed_value: int in SWEEP_SEEDS:
				var entry: Dictionary = _entry(type_id, size_id, seed_value)
				var definition: MapDefinition = entry["definition"] as MapDefinition
				var layout: Array[Dictionary] = entry["layout"] as Array[Dictionary]
				var label: String = _label(type_id, size_id, seed_value, players, definition)
				_assert_archetype_water_shape(definition, type_id, size_id, label)
				var usable: Rect2 = definition.playable_bounds.grow(-MapResourceLayout.LAND_INSET)
				var spawns: Array[Vector2] = _spawns(definition)
				var positions: Array[Vector2] = []
				var tile_positions: Array[Vector2] = []
				var fish_count: int = 0
				for item: Dictionary in layout:
					var kind: StringName = item["kind"] as StringName
					var pos: Vector2 = _pos(item)
					positions.append(pos)
					assert_true(definition.playable_bounds.has_point(pos), "%s %s node inside playable bounds" % [label, String(kind)])
					if kind == &"fish":
						fish_count += 1
						assert_true(TerrainShape.is_naval_water(definition, pos.x, pos.y, 0.0), "%s fish in navigable still water (lake/pond/ocean)" % label)
						assert_false(TerrainShape.is_river(definition, pos.x, pos.y), "%s fish never in the river/creek" % label)
						if not definition.has_ocean() and not definition.has_ponds():
							assert_true(TerrainShape.is_lake(definition, pos.x, pos.y), "%s fish in the lake" % label)
						assert_false(TerrainShape.is_terrain_blocked(definition, pos.x, pos.y, 0.0), "%s fish never over a mountain" % label)
						assert_true(definition.playable_bounds.has_point(pos), "%s fish inside playable bounds" % label)
					else:
						assert_true(usable.has_point(pos), "%s %s node inside playable inset %.1f" % [label, String(kind), MapResourceLayout.LAND_INSET])
						assert_false(TerrainShape.is_water(definition, pos.x, pos.y, 0.0), "%s %s node on dry land (not water)" % [label, String(kind)])
						assert_false(TerrainShape.is_ford(definition, pos.x, pos.y), "%s %s node not on a ford" % [label, String(kind)])
						assert_false(TerrainShape.is_terrain_blocked(definition, pos.x, pos.y, 0.0), "%s %s node outside mountain cores" % [label, String(kind)])
						for ridge: Vector2 in definition.ridge_centers:
							assert_true(pos.distance_to(ridge) > definition.ridge_radius * 0.5, "%s %s node outside ridge core" % [label, String(kind)])
						for pass_point: Vector2 in definition.pass_points:
							assert_true(pos.distance_to(pass_point) >= 1.2 - 0.01, "%s %s node outside pass pinch" % [label, String(kind)])
					for spawn: Vector2 in spawns:
						assert_true(pos.distance_to(spawn) >= 3.0 - 0.02, "%s %s node keeps 3 m spawn clearance (%.2f)" % [label, String(kind), pos.distance_to(spawn)])
					if kind == &"tree" or kind == &"wood":
						# Trees AND wood stacks are 1x1-tile objects snapped to tile centres.
						tile_positions.append(pos)
						var snapped: Vector2 = MapBiomeProfile.tile_center(MapBiomeProfile.tile_cell(pos))
						assert_true(pos.distance_to(snapped) <= 0.001, "%s %s center %s snapped to 1x1 tile centre %s" % [label, String(kind), str(pos), str(snapped)])
				var expected_fish: int = int(MapBiomeProfile.expected_counts(definition).get(&"fish", 0))
				assert_eq(fish_count, expected_fish, "%s fish count matches expected_counts fish budget" % label)
				assert_true(fish_count >= 1, "%s every authored water map gets at least one fish node" % label)
				# --- no duplicate/overlapping nodes; every tree AND wood stack owns
				# one unique 1x1 tile cell (TILE_SIZE 1.1 m = House 2.2 m / 2): tile
				# occupants sit >= 1.1 m apart (tree-tree, tree-wood, wood-wood) and
				# keep >= 2.0 m from every non-tile resource node.
				var tile: float = _tree_tile_size()
				var min_non_tile_gap: float = INF
				var min_tile_gap: float = INF
				var min_mixed_gap: float = INF
				for first: int in range(positions.size()):
					var first_tile: bool = _is_tile_occupant(layout[first]["kind"] as StringName)
					for second: int in range(first + 1, positions.size()):
						var second_tile: bool = _is_tile_occupant(layout[second]["kind"] as StringName)
						var gap: float = positions[first].distance_to(positions[second])
						if first_tile and second_tile:
							min_tile_gap = minf(min_tile_gap, gap)
						elif not first_tile and not second_tile:
							min_non_tile_gap = minf(min_non_tile_gap, gap)
						else:
							min_mixed_gap = minf(min_mixed_gap, gap)
				assert_true(min_non_tile_gap >= MapResourceLayout.NODE_SPACING - 0.02, "%s non-tile node spacing %.3f >= %.2f (no overlapping resource nodes)" % [label, min_non_tile_gap, MapResourceLayout.NODE_SPACING])
				assert_true(min_tile_gap >= tile - 0.02, "%s tree/wood tile occupant spacing %.3f >= tile %.2f (each occupies one 1x1 tile)" % [label, min_tile_gap, tile])
				assert_true(min_mixed_gap >= MapResourceLayout.NODE_SPACING - 0.02, "%s tree/wood vs resource spacing %.3f >= %.2f (tile occupants keep 2 m clearance from other nodes)" % [label, min_mixed_gap, MapResourceLayout.NODE_SPACING])
				var occupied_cells: Dictionary = {}
				for item: Dictionary in layout:
					var kind_occ: StringName = item["kind"] as StringName
					if not _is_tile_occupant(kind_occ):
						continue
					var occ_pos: Vector2 = item["pos"] as Vector2
					var cell: Vector2i = MapBiomeProfile.tile_cell(occ_pos)
					assert_false(occupied_cells.has(cell), "%s 1x1 tile cell %s occupied twice (%s at %s and %s at %s)" % [label, str(cell), str(occupied_cells.get(cell, &"")), str(MapBiomeProfile.tile_center(cell)), String(kind_occ), str(occ_pos)])
					occupied_cells[cell] = kind_occ


## 1x1 tree tile footprint: House footprint 2.2 m / 2 = 1.1 m. Mirrors
## MapBiomeProfile.TILE_SIZE once exposed (asserted in
## test_tree_model_proportions_stay_aoe2_like).
const TREE_TILE_FALLBACK: float = 1.1


func _tree_tile_size() -> float:
	var constants: Dictionary = (MapBiomeProfile as Script).get_script_constant_map()
	return float(constants.get("TILE_SIZE", TREE_TILE_FALLBACK))


## 1x1-tile layout occupants: standing trees and wood stacks share the same
## tile lattice (unique cells, >= 1.1 m apart, >= 2.0 m from other nodes).
func _is_tile_occupant(kind: StringName) -> bool:
	return kind == &"tree" or kind == &"wood"


func _assert_archetype_water_shape(definition: MapDefinition, type_id: StringName, size_id: StringName, label: String) -> void:
	match type_id:
		&"mainland":
			assert_true(definition.water_radius > 0.0, "%s mainland authored lake present" % label)
			assert_true(definition.has_river(), "%s mainland authored river present" % label)
			assert_eq(definition.ford_points.size(), MapGenerator.ford_count_for_preset(size_id), "%s mainland ford count" % label)
		&"ponds", &"oasis":
			assert_eq(definition.water_radius, 0.0, "%s %s uses ponds, no main lake" % [label, String(type_id)])
			assert_true(definition.has_ponds(), "%s %s authored ponds present" % [label, String(type_id)])
			assert_false(definition.has_ocean(), "%s %s has no ocean" % [label, String(type_id)])
			var oasis: bool = type_id == &"oasis"
			assert_eq(definition.extra_water_centers.size(), MapArchetypeBuilder.pond_count_for(size_id, oasis), "%s %s pond count authored" % [label, String(type_id)])
			if definition.has_river():
				assert_true(definition.ford_points.size() >= 2, "%s %s creek comes with authored fords" % [label, String(type_id)])
			if oasis:
				assert_eq(definition.biome, &"desert", "%s oasis forces desert biome" % label)
		&"island", &"sea":
			assert_true(definition.has_ocean(), "%s %s authored ocean present" % [label, String(type_id)])
			assert_eq(definition.water_radius, 0.0, "%s %s uses ocean, no main lake" % [label, String(type_id)])
			assert_false(definition.has_ponds(), "%s %s has no extra ponds" % [label, String(type_id)])
			assert_false(definition.has_river(), "%s %s has no river" % [label, String(type_id)])
	if definition.has_river():
		assert_true(definition.ford_points.size() >= 2, "%s river has fords" % label)
		var half_width: float = definition.river_width * 0.5
		for ford: Vector2 in definition.ford_points:
			assert_true(TerrainShape.river_distance(definition, ford.x, ford.y) <= 0.05, "%s ford sits on river centerline" % label)
			assert_true(TerrainShape.is_ford(definition, ford.x, ford.y), "%s ford flag set" % label)
			assert_false(TerrainShape.is_water(definition, ford.x, ford.y, 0.0), "%s ford walkable" % label)
			assert_true(definition.river_width > 0.0 and half_width > 0.0, "%s river width positive" % label)


func test_layout_is_deterministic_pure_and_seed_sensitive() -> void:
	var fields: Array[StringName] = [
		&"spawn_points", &"spawn_position", &"opposing_spawn", &"water_center", &"water_radius",
		&"river_points", &"river_width", &"ford_points", &"extra_water_centers", &"extra_water_radii",
		&"land_centers", &"land_radii", &"ridge_centers", &"ridge_radius", &"ridge_height",
		&"pass_points", &"forest_centers", &"forest_radii", &"forest_themes", &"terrain_seed",
		&"biome", &"map_size_id", &"map_type_id", &"player_capacity",
	]
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in [MapSizePreset.ID_DUEL, MapSizePreset.ID_FOUR]:
			var players: int = MapSizePreset.get_capacity(size_id)
			var first_entry: Dictionary = _entry(type_id, size_id, SWEEP_SEEDS[0])
			var definition: MapDefinition = first_entry["definition"] as MapDefinition
			var layout: Array[Dictionary] = first_entry["layout"] as Array[Dictionary]
			var label: String = _label(type_id, size_id, SWEEP_SEEDS[0], players, definition)
			# Same seed twice -> identical definition fields and layout.
			var repeat: Dictionary = _fresh(type_id, size_id, SWEEP_SEEDS[0])
			var repeat_definition: MapDefinition = repeat["definition"] as MapDefinition
			for field: StringName in fields:
				assert_eq(definition.get(field), repeat_definition.get(field), "%s deterministic %s" % [label, String(field)])
			var repeat_layout: Array[Dictionary] = repeat["layout"] as Array[Dictionary]
			_assert_layout_equal(layout, repeat_layout, "%s deterministic layout" % label)
			# Pure rebuild from the definition alone; mutating a copy never leaks.
			var rebuilt: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
			assert_eq(rebuilt.size(), layout.size(), "%s rebuilt layout size" % label)
			rebuilt[0]["amount"] = -12345
			rebuilt[0]["pos"] = Vector2(999.0, 999.0)
			rebuilt.clear()
			var rebuilt_again: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
			_assert_layout_equal(layout, rebuilt_again, "%s layout rebuild is pure (no hidden state)" % label)
			# Different seed -> different layout and layout fields.
			var other_seed: int = OTHER_SEED
			var other_entry: Dictionary = _entry(type_id, size_id, other_seed)
			var other_definition: MapDefinition = other_entry["definition"] as MapDefinition
			var other_layout: Array[Dictionary] = other_entry["layout"] as Array[Dictionary]
			var differing: int = 0
			for field: StringName in [&"spawn_points", &"spawn_position", &"water_center", &"river_points", &"ford_points", &"extra_water_centers", &"land_radii", &"ridge_centers", &"forest_centers"]:
				if definition.get(field) != other_definition.get(field):
					differing += 1
			assert_true(differing >= 2, "%s seeds %d vs %d differ in >= 2 layout aspects (got %d)" % [label, SWEEP_SEEDS[0], other_seed, differing])
			assert_true(not _layouts_equal(layout, other_layout), "%s seeds %d vs %d produce different resource layouts" % [label, SWEEP_SEEDS[0], other_seed])


func _assert_layout_equal(first: Array[Dictionary], second: Array[Dictionary], message: String) -> void:
	assert_eq(first.size(), second.size(), "%s size" % message)
	if first.size() != second.size():
		return
	for index: int in range(first.size()):
		var a: Dictionary = first[index]
		var b: Dictionary = second[index]
		if a != b:
			assert_true(false, "%s entry %d differs: %s(%s,%d) vs %s(%s,%d)" % [message, index, String(a.get("kind", &"")), str(a.get("pos", Vector2.ZERO)), int(a.get("amount", 0)), String(b.get("kind", &"")), str(b.get("pos", Vector2.ZERO)), int(b.get("amount", 0))])
			return


func _layouts_equal(first: Array[Dictionary], second: Array[Dictionary]) -> bool:
	return first == second


## Biome tree density metric: choppable tree nodes per player and per 1000 m2
## of playable ground, averaged over the four biome seeds (meadow/swamp/desert/
## forest). Authored profiles: desert 13 (2 zones x 4 trees + 3 stragglers + 1
## two-tree clump = 2x2 oasis clumps per player), meadow 27, forest 46 (28 on
## cramped ocean archetypes), swamp 50 (28 on cramped ocean archetypes)
## trees/player. Asserted ordering per archetype x preset: desert <= 0.6 *
## meadow (desert << meadow), meadow < forest, forest <= swamp.
func test_biome_tree_density_and_species_proportions() -> void:
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in [MapSizePreset.ID_DUEL, MapSizePreset.ID_EIGHT]:
			var players: int = MapSizePreset.get_capacity(size_id)
			var per_player_by_biome: Dictionary = {}
			var density_by_biome: Dictionary = {}
			for seed_value: int in BIOME_SEEDS:
				var entry: Dictionary = _entry(type_id, size_id, seed_value)
				var definition: MapDefinition = entry["definition"] as MapDefinition
				var layout: Array[Dictionary] = entry["layout"] as Array[Dictionary]
				var label: String = _label(type_id, size_id, seed_value, players, definition)
				var biome: StringName = definition.biome
				if type_id == &"oasis":
					assert_eq(biome, &"desert", "%s oasis forces the desert biome" % label)
				else:
					assert_eq(biome, MapBiomeProfile.biome_for_seed(seed_value), "%s seed-driven biome" % label)
				assert_true(MapDefinition.BIOME_IDS.has(biome), "%s biome id valid" % label)
				var profile: Dictionary = MapBiomeProfile.tree_profile(biome, type_id)
				var zones: Array[Dictionary] = MapGenerator.get_forest_zones(definition)
				var expected_zones: int = MapBiomeProfile.expected_forest_zone_count(definition)
				assert_eq(definition.forest_centers.size(), expected_zones, "%s stored forest zones follow biome/neutral island contract" % label)
				assert_eq(zones.size(), expected_zones, "%s resolved forest zones follow biome/neutral island contract" % label)
				var trees: Array[Dictionary] = _kind(layout, &"tree")
				var expected_trees: int = int(MapBiomeProfile.expected_counts(definition)[&"tree"])
				assert_eq(trees.size(), expected_trees, "%s tree count follows biome profile (%s)" % [label, String(biome)])
				var tile: float = _tree_tile_size()
				var tree_cells: Dictionary = {}
				var tree_positions: Array[Vector2] = []
				for tree: Dictionary in trees:
					var variant: StringName = tree.get("variant", &"") as StringName
					assert_true(MapGenerator.SPECIES_ORDER.has(variant), "%s tree species %s authored" % [label, String(variant)])
					var amount_range: Vector2i = MapGenerator.SPECIES_AMOUNTS[variant] as Vector2i
					var amount: int = int(tree["amount"])
					assert_true(amount >= amount_range.x and amount <= amount_range.y, "%s tree amount %d within species range" % [label, amount])
					var tree_pos: Vector2 = _pos(tree)
					tree_positions.append(tree_pos)
					# Tile-grid placement: every tree is snapped to the centre of one
					# unique 1x1 tile cell (MapBiomeProfile.TILE_SIZE = 1.1 m).
					var tile_cell: Vector2i = MapBiomeProfile.tile_cell(tree_pos)
					var tile_center: Vector2 = MapBiomeProfile.tile_center(tile_cell)
					assert_true(tree_pos.distance_to(tile_center) <= 0.001, "%s tree at %s snapped to 1x1 tile centre %s (cell %s)" % [label, str(tree_pos), str(tile_center), str(tile_cell)])
					assert_false(tree_cells.has(tile_cell), "%s tree tile cell %s occupied twice (%s and %s)" % [label, str(tile_cell), str(MapBiomeProfile.tile_center(tile_cell)), str(tree_cells.get(tile_cell, Vector2.ZERO))])
					tree_cells[tile_cell] = tree
				var min_tree_gap: float = INF
				for first: int in range(tree_positions.size()):
					for second: int in range(first + 1, tree_positions.size()):
						min_tree_gap = minf(min_tree_gap, tree_positions[first].distance_to(tree_positions[second]))
				assert_true(min_tree_gap >= tile - 0.02, "%s tree centers keep >= one tile spacing (%.3f >= %.2f) across zones, stragglers and clumps" % [label, min_tree_gap, tile])
				var trees_per_zone: int = int(profile.get("trees_per_zone", MapResourceLayout.ZONE_TREES_PER_ZONE))
				var used_zone_cells: Dictionary = {}
				for zi: int in range(zones.size()):
					var zone_center: Vector2 = zones[zi]["center"] as Vector2
					var zone_radius: float = float(zones[zi]["radius"])
					var block: Dictionary = _find_zone_tile_block(tree_cells, zone_center, zone_radius, trees_per_zone)
					assert_false(block.is_empty(), "%s forest zone %d holds a compact %d-cell tile block fully inside its disc" % [label, zi, trees_per_zone])
					if block.is_empty():
						continue
					var authored_species: Array = zones[zi]["species"] as Array
					var primary: StringName = zones[zi]["theme"] as StringName
					assert_true(authored_species.size() >= 2, "%s forest zone %d mixes >= 2 species" % [label, zi])
					assert_true(authored_species.has(primary), "%s forest zone %d theme is authored in its species list" % [label, zi])
					var counts: Dictionary = {}
					for cell_variant: Variant in (block["cells"] as Array):
						var cell: Vector2i = cell_variant as Vector2i
						assert_false(used_zone_cells.has(cell), "%s zone %d tile cell %s already owned by another zone" % [label, zi, str(cell)])
						used_zone_cells[cell] = true
						var cell_entry: Dictionary = tree_cells[cell] as Dictionary
						var cell_variant_name: StringName = cell_entry.get("variant", &"") as StringName
						counts[cell_variant_name] = int(counts.get(cell_variant_name, 0)) + 1
					# Authored species mix per zone size (MapTreeLayout.species_sequence):
					# 8-tree woodline 5 primary + 2 secondary + 1 accent (accent falls
					# back to secondary -> 5+3 when the zone authors only 2 species);
					# 4-tree desert/oasis oasis clump 2 primary + 1 secondary + 1 accent
					# (accent fallback -> 2+2); pairs 1+1.
					var secondary: StringName = StringName(authored_species[1])
					assert_true(secondary != primary, "%s forest zone %d primary and secondary differ" % [label, zi])
					var has_accent: bool = authored_species.size() >= 3
					var accent: StringName = StringName(authored_species[2]) if has_accent else secondary
					var expected_species: Dictionary = {}
					if trees_per_zone == 8:
						expected_species[primary] = 5
						expected_species[secondary] = 2 if has_accent else 3
						if has_accent:
							expected_species[accent] = 1
					elif trees_per_zone == 4:
						expected_species[primary] = 2
						expected_species[secondary] = 1 if has_accent else 2
						if has_accent:
							expected_species[accent] = 1
					var zone_total: int = 0
					for species_value: Variant in counts.keys():
						zone_total += int(counts[species_value])
					assert_eq(zone_total, trees_per_zone, "%s forest zone %d holds %d trees" % [label, zi, trees_per_zone])
					if not expected_species.is_empty():
						for species_key: Variant in expected_species.keys():
							assert_eq(int(counts.get(species_key, 0)), int(expected_species[species_key]), "%s forest zone %d (per_zone=%d, species=%s) species %s count" % [label, zi, trees_per_zone, str(authored_species), String(species_key as StringName)])
					for species: Variant in counts.keys():
						assert_true(authored_species.has(species), "%s forest zone %d uses only its authored species (%s)" % [label, zi, String(species)])
					assert_eq(counts.size(), authored_species.size(), "%s forest zone %d realizes every authored species" % [label, zi])
				var outside_trees: int = tree_cells.size() - used_zone_cells.size()
				for cell_variant: Variant in tree_cells.keys():
					if used_zone_cells.has(cell_variant):
						continue
					var outside_pos: Vector2 = MapBiomeProfile.tile_center(cell_variant as Vector2i)
					for zi: int in range(zones.size()):
						var gap: float = outside_pos.distance_to(zones[zi]["center"] as Vector2) - float(zones[zi]["radius"])
						# _tree_cell_ok(avoid_zones) keeps stragglers/clumps outside radius - 0.3.
						assert_true(gap >= -0.3 - 0.05, "%s straggler/clump tile stays at/outside forest zone %d rim (gap %.2f >= -0.3)" % [label, zi, gap])
				var outside_per_player: int = int(profile["stragglers"])
				for clump_size: Variant in (profile["extra_clumps"] as Array):
					outside_per_player += int(clump_size)
				var wild_groves: int = MapBiomeProfile.wild_grove_count(definition, profile) * MapBiomeProfile.wild_grove_size(profile)
				assert_eq(outside_trees, outside_per_player * players + wild_groves, "%s straggler + scattered clump + wild grove tree budget matches profile" % label)
				assert_eq(expected_trees, expected_zones * trees_per_zone + outside_per_player * players + wild_groves, "%s profile arithmetic: zone trees + stragglers/clumps + wild groves" % label)
				var bounds: Rect2 = definition.playable_bounds
				var area_per_1000: float = (bounds.size.x * bounds.size.y) / 1000.0
				if not per_player_by_biome.has(biome):
					per_player_by_biome[biome] = [] as Array[float]
					density_by_biome[biome] = [] as Array[float]
				(per_player_by_biome[biome] as Array[float]).append(float(trees.size()) / float(players))
				(density_by_biome[biome] as Array[float]).append(float(trees.size()) / area_per_1000)
			if type_id == &"oasis":
				var oasis_def: MapDefinition = (_entry(&"oasis", size_id, BIOME_SEEDS[0]) as Dictionary)["definition"] as MapDefinition
				var oasis_profile: Dictionary = MapBiomeProfile.tree_profile(&"desert", &"oasis")
				var oasis_players: int = oasis_def.get_spawn_count()
				var oasis_wild_trees: int = MapBiomeProfile.wild_forest_zone_count(oasis_def, oasis_profile) * int(oasis_profile["trees_per_zone"]) + MapBiomeProfile.wild_grove_count(oasis_def, oasis_profile) * MapBiomeProfile.wild_grove_size(oasis_profile)
				var expected_oasis_desert: float = float(MapBiomeProfile.trees_per_player(oasis_profile)) + float(oasis_wild_trees) / float(maxi(oasis_players, 1))
				assert_almost_eq(_mean(per_player_by_biome[&"desert"] as Array[float]), expected_oasis_desert, 0.001, "oasis desert tree budget per player (expanded + wild groves/zones)")
				continue
			for required_biome: StringName in [&"meadow", &"forest", &"desert", &"swamp"]:
				assert_true(per_player_by_biome.has(required_biome), "%s/%s sweep reaches biome %s" % [String(type_id), String(size_id), String(required_biome)])
			if not (per_player_by_biome.has(&"meadow") and per_player_by_biome.has(&"forest") and per_player_by_biome.has(&"desert") and per_player_by_biome.has(&"swamp")):
				continue
			var desert: float = _mean(per_player_by_biome[&"desert"] as Array[float])
			var meadow: float = _mean(per_player_by_biome[&"meadow"] as Array[float])
			var forest: float = _mean(per_player_by_biome[&"forest"] as Array[float])
			var swamp: float = _mean(per_player_by_biome[&"swamp"] as Array[float])
			var scope: String = "%s/%s" % [String(type_id), String(size_id)]
			assert_true(desert <= meadow * 0.6, "%s desert trees/player %.1f << meadow %.1f (<= 0.6x)" % [scope, desert, meadow])
			assert_true(meadow < forest, "%s meadow trees/player %.1f < forest %.1f" % [scope, meadow, forest])
			assert_true(forest <= swamp + 0.001, "%s forest trees/player %.1f <= swamp %.1f" % [scope, forest, swamp])
			var d_desert: float = _mean(density_by_biome[&"desert"] as Array[float])
			var d_meadow: float = _mean(density_by_biome[&"meadow"] as Array[float])
			var d_forest: float = _mean(density_by_biome[&"forest"] as Array[float])
			var d_swamp: float = _mean(density_by_biome[&"swamp"] as Array[float])
			assert_true(d_desert <= d_meadow * 0.6, "%s desert density %.2f trees/1000m2 << meadow %.2f" % [scope, d_desert, d_meadow])
			assert_true(d_meadow < d_forest, "%s meadow density %.2f < forest %.2f trees/1000m2" % [scope, d_meadow, d_forest])
			assert_true(d_forest <= d_swamp + 0.001, "%s forest density %.2f <= swamp %.2f trees/1000m2" % [scope, d_forest, d_swamp])


## Finds the compact tile block authored for [param per_zone] trees (4 -> 2x2
## square desert/oasis clump; 8 -> 4x2 or rotated 2x4 woodline) whose every
## 1x1 cell corner sits inside the forest zone disc, closest to
## [param zone_center]. Shapes come from MapTreeLayout.tree_shape_offsets().
## Returns {"cells": Array[Vector2i], "distance": float} or {}.
func _find_zone_tile_block(tree_cells: Dictionary, zone_center: Vector2, zone_radius: float, per_zone: int) -> Dictionary:
	if per_zone <= 0:
		return {}
	var half: float = _tree_tile_size() * 0.5
	var corner_offsets: Array[Vector2] = [Vector2(-half, -half), Vector2(half, -half), Vector2(-half, half), Vector2(half, half)]
	var shapes: Array = []
	for variant: int in range(2):
		var offsets: Array[Vector2i] = MapTreeLayout.tree_shape_offsets(per_zone, variant)
		if offsets.size() == per_zone and not shapes.has(offsets):
			shapes.append(offsets)
	if shapes.is_empty():
		return {}
	var best_cells: Array = []
	var best_distance: float = INF
	var best_key: String = ""
	for cell_variant: Variant in tree_cells.keys():
		var anchor: Vector2i = cell_variant as Vector2i
		if MapBiomeProfile.tile_center(anchor).distance_to(zone_center) > zone_radius + 1.5:
			continue
		for offset_variant: Variant in shapes:
			var offsets: Array[Vector2i] = offset_variant as Array[Vector2i]
			var cells: Array = []
			var ok: bool = true
			var center_sum := Vector2.ZERO
			for offset: Vector2i in offsets:
				var cell: Vector2i = anchor + offset
				if not tree_cells.has(cell):
					ok = false
					break
				var center: Vector2 = MapBiomeProfile.tile_center(cell)
				for corner: Vector2 in corner_offsets:
					if (center + corner).distance_to(zone_center) > zone_radius + 0.02:
						ok = false
						break
				if not ok:
					break
				cells.append(cell)
				center_sum += center
			if not ok or cells.size() != per_zone:
				continue
			var block_center: Vector2 = center_sum / float(cells.size())
			var distance: float = block_center.distance_to(zone_center)
			var key_parts: PackedStringArray = PackedStringArray()
			for cell_variant2: Variant in cells:
				key_parts.append(str(cell_variant2 as Vector2i))
			key_parts.sort()
			var key: String = ",".join(key_parts)
			if distance < best_distance - 0.0001 or (absf(distance - best_distance) <= 0.0001 and (best_cells.is_empty() or key < best_key)):
				best_distance = distance
				best_cells = cells
				best_key = key
	if best_cells.is_empty():
		return {}
	return {"cells": best_cells, "distance": best_distance}


func _mean(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total: float = 0.0
	for value: float in values:
		total += value
	return total / float(values.size())


## Light model-data check only (no mesh builds): mature tree targets from
## ForestModelFactory stay AoE2 tile-scale: every tree occupies one 1x1 tile
## (TILE_SIZE 1.1 m = House 2.2 m / 2), stands 3.0-4.5 m tall (2.7-4.1 tiles)
## with a 1.6-2.6 m canopy (1.45-2.4 tiles, slight overhang like AoE2 sprites)
## instead of the old 8-9 m giants. Heavy bounds tests live in
## tests/unit/test_content_models.gd.
func test_tree_model_proportions_stay_aoe2_like() -> void:
	var biome_constants: Dictionary = (MapBiomeProfile as Script).get_script_constant_map()
	assert_true(biome_constants.has("TILE_SIZE"), "MapBiomeProfile exposes TILE_SIZE (1x1 tile footprint)")
	var tile: float = float(biome_constants.get("TILE_SIZE", TREE_TILE_FALLBACK))
	assert_almost_eq(tile, TREE_TILE_FALLBACK, 0.001, "TILE_SIZE matches House footprint 2.2 m / 2 = 1.1 m")
	# Plain float bounds (not Vector2, whose 32-bit components would round 2.6).
	var height_min: float = 3.0
	var height_max: float = 4.5
	var canopy_min: float = 1.6
	var canopy_max: float = 2.6
	var height_tiles_min: float = 2.5
	var height_tiles_max: float = 4.2
	var canopy_tiles_min: float = 1.4
	var canopy_tiles_max: float = 2.5
	var soldiers: Array[float] = [2.24, 2.26, 2.46]
	var keys: Array = ForestModelFactory.TREE_TARGET_HEIGHT.keys()
	assert_eq(keys.size(), 4, "four authored tree species targets")
	assert_eq(ForestModelFactory.TREE_TARGET_WIDTH.size(), keys.size(), "every tree species has a canopy width target")
	for key: Variant in keys:
		var tree_key: StringName = key as StringName
		var height: float = float(ForestModelFactory.TREE_TARGET_HEIGHT.get(tree_key, 0.0))
		var width: float = float(ForestModelFactory.TREE_TARGET_WIDTH.get(tree_key, 0.0))
		assert_true(height >= height_min and height <= height_max + 0.0001, "%s target height %.2f within AoE2 tile scale %.1f..%.1f m (not 8-9 m giants)" % [String(tree_key), height, height_min, height_max])
		assert_true(width >= canopy_min and width <= canopy_max + 0.0001, "%s target canopy width %.2f within %.1f..%.1f m" % [String(tree_key), width, canopy_min, canopy_max])
		assert_true(height > width, "%s stands taller (%.2f) than its canopy width (%.2f)" % [String(tree_key), height, width])
		var height_tiles: float = height / tile
		var canopy_tiles: float = width / tile
		assert_true(height_tiles >= height_tiles_min and height_tiles <= height_tiles_max + 0.0001, "%s height %.2f tiles within %.1f..%.1f" % [String(tree_key), height_tiles, height_tiles_min, height_tiles_max])
		assert_true(canopy_tiles >= canopy_tiles_min and canopy_tiles <= canopy_tiles_max + 0.0001, "%s canopy %.2f tiles within %.1f..%.1f (slight overhang of its tile)" % [String(tree_key), canopy_tiles, canopy_tiles_min, canopy_tiles_max])
		for soldier: float in soldiers:
			var height_ratio: float = height / soldier
			var canopy_ratio: float = width / soldier
			assert_true(height_ratio >= 1.2 and height_ratio <= 2.0, "%s height/soldier(%.2f) %.2f within 1.2..2.0 (AoE2 tile scale, was 3.1-4.1)" % [String(tree_key), soldier, height_ratio])
			assert_true(canopy_ratio >= 0.6 and canopy_ratio <= 1.2, "%s canopy/soldier(%.2f) %.2f within 0.6..1.2 (was 2.4-3.9)" % [String(tree_key), soldier, canopy_ratio])


func test_generation_performance_and_repeat_determinism() -> void:
	var started: int = Time.get_ticks_msec()
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in [MapSizePreset.ID_DUEL, MapSizePreset.ID_HUGE]:
			var tag: String = "%s/%s/seed=9001" % [String(type_id), String(size_id)]
			var t0: int = Time.get_ticks_msec()
			var first: Dictionary = _fresh(type_id, size_id, 9001)
			var elapsed_ms: int = Time.get_ticks_msec() - t0
			var definition: MapDefinition = first["definition"] as MapDefinition
			assert_true(definition.validate().is_empty(), "%s validates" % tag)
			assert_true(elapsed_ms <= 20000, "%s generated in %.2f s (budget 20 s; seconds, not minutes)" % [tag, float(elapsed_ms) / 1000.0])
			if size_id == MapSizePreset.ID_DUEL:
				var t1: int = Time.get_ticks_msec()
				var second: Dictionary = _fresh(type_id, size_id, 9001)
				var repeat_ms: int = Time.get_ticks_msec() - t1
				assert_true(repeat_ms <= 20000, "%s repeated generation in %.2f s (budget 20 s)" % [tag, float(repeat_ms) / 1000.0])
				var second_definition: MapDefinition = second["definition"] as MapDefinition
				for field: StringName in [&"spawn_points", &"water_center", &"water_radius", &"river_points", &"ford_points", &"extra_water_centers", &"land_centers", &"ridge_centers", &"forest_centers", &"biome", &"map_type_id", &"map_size_id"]:
					assert_eq(definition.get(field), second_definition.get(field), "%s repeat deterministic %s" % [tag, String(field)])
				_assert_layout_equal(first["layout"] as Array[Dictionary], second["layout"] as Array[Dictionary], "%s repeat deterministic layout" % tag)
	var total_ms: int = Time.get_ticks_msec() - started
	assert_true(total_ms <= 90000, "duel + huge generation for every archetype took %.1f s (budget 90 s)" % [float(total_ms) / 1000.0])


# --- Fish shoals (fishing-boat catchable in seas, lakes and ponds) ----------

## Fish shoal contract (MapBiomeProfile / MapFishLayout):
## - Budget = expected_counts(def)[fish] = fish_budget(def) =
##   max(1, min(fish_total(players, multiplier), fish_capacity(def))).
##   fish_total = max(FISH_MIN_TOTAL=6, home_shoals + contested_shoals) with
##   home_shoals = players + FISH_HOME_BONUS(1) and
##   contested_shoals = max(1, ceil((FISH_CONTESTED_BASE*2 + (players-1)/3) * mult)).
##   Raw totals without neutral islands: 6 / 9 / 12 / 16 / 17 for duel / four /
##   six / eight / huge; outer ocean maps add neutral-island shoals; small
##   lakes/ponds are capped by fish_capacity at the 4.5 m shoal spacing.
## - Layout entries carry role=&"home"|&"contested" and spawn=slot|-1:
##   exactly 1 home shoal per spawn (spawn index 0..home_slots-1), FISH_HOME_BONUS
##   shared home shoals (spawn -1) and the remaining contested shoals (spawn -1).
## - Every authored water body (lake; every pond; the ocean) holds >= 1 shoal;
##   every shoal sits in is_naval_water (>= FISH_NAV_MARGIN 0.75 m inside),
##   never in a river, never over a mountain, inside playable bounds, spaced
##   >= FISH_SPACING (4.5 m) from other fish and >= NODE_SPACING (2.0 m) from
##   land resource nodes, reachable by boat through connected navigable water
##   from a dockable shore cell (flood fill below).
const FISH_SPACING_MIN: float = 4.5
const FISH_MIN_TOTAL_EXPECTED: int = 6
## Home shoal proximity to its spawn: measured across archetypes/presets/seeds
## slack (= home fish distance to spawn - spawn distance to nearest water edge)
## max 9.3 m, shore distance max 9.28 m on ocean coasts / 4.30 m on lakes and
## ponds, fish_d / coast_d max 1.55. Documented fair bounds below.
const HOME_FISH_OFFSHORE_SLACK_MAX: float = 12.0
const HOME_FISH_SHORE_MAX_OCEAN: float = 12.0
const HOME_FISH_SHORE_MAX_LAND: float = 8.0
const HOME_FISH_RATIO_MAX: float = 1.65
const FAIR_HOME_FISH_RATIO_SPREAD: float = 0.45


func _pond_index_of(definition: MapDefinition, point: Vector2) -> int:
	var best_index: int = 0
	var best_normalized: float = INF
	for index: int in range(definition.extra_water_centers.size()):
		var normalized: float = point.distance_to(definition.extra_water_centers[index]) / maxf(definition.extra_water_radii[index], 0.1)
		if normalized < best_normalized:
			best_normalized = normalized
			best_index = index
	return best_index


## Fish count per authored major water body: [lake] / [each pond] / [ocean].
## Fish that do not sit in any authored body are not counted (callers assert
## the sum equals the total fish count).
func _fish_body_counts(definition: MapDefinition, fish: Array[Dictionary]) -> Array[int]:
	var counts: Array[int] = []
	if definition.has_ocean():
		counts.append(0)
		for node: Dictionary in fish:
			var p: Vector2 = _pos(node)
			if TerrainShape.is_ocean(definition, p.x, p.y, 0.0):
				counts[0] += 1
	elif definition.has_ponds():
		for _index: int in range(definition.extra_water_centers.size()):
			counts.append(0)
		for node: Dictionary in fish:
			var p: Vector2 = _pos(node)
			if TerrainShape.is_pond(definition, p.x, p.y, 0.0):
				counts[_pond_index_of(definition, p)] += 1
	elif definition.water_radius > 0.0:
		counts.append(0)
		for node: Dictionary in fish:
			var p: Vector2 = _pos(node)
			if TerrainShape.is_lake(definition, p.x, p.y, 0.0):
				counts[0] += 1
	return counts


## Water-only flood fill (1.0 m grid): reaches every navigable-water cell from
## a dockable shore cell (water cell 8-adjacent to dry walkable land). Returns
## per-fish reachability plus docking statistics.
func _fish_water_reachability(definition: MapDefinition, fish_positions: Array[Vector2]) -> Dictionary:
	var area: Rect2 = definition.playable_bounds.grow(-0.5)
	var step: float = 1.0
	var cols: int = int(floor(area.size.x / step)) + 1
	var rows: int = int(floor(area.size.y / step)) + 1
	var water := PackedByteArray()
	var land := PackedByteArray()
	water.resize(cols * rows)
	land.resize(cols * rows)
	for row: int in range(rows):
		var z: float = area.position.y + float(row) * step
		for col: int in range(cols):
			var x: float = area.position.x + float(col) * step
			var idx: int = row * cols + col
			if TerrainShape.is_naval_water(definition, x, z, 0.0):
				water[idx] = 1
			elif not TerrainShape.is_water(definition, x, z, 0.0) and not TerrainShape.is_terrain_blocked(definition, x, z, 0.0):
				land[idx] = 1
	var reachable := PackedByteArray()
	reachable.resize(cols * rows)
	var queue := PackedInt32Array()
	for row: int in range(rows):
		for col: int in range(cols):
			var idx: int = row * cols + col
			if water[idx] == 0:
				continue
			var touches_land: bool = false
			for dz: int in range(-1, 2):
				for dx: int in range(-1, 2):
					if dx == 0 and dz == 0:
						continue
					var nc: int = col + dx
					var nr: int = row + dz
					if nc < 0 or nr < 0 or nc >= cols or nr >= rows:
						continue
					if land[nr * cols + nc] != 0:
						touches_land = true
			if touches_land:
				reachable[idx] = 1
				queue.append(idx)
	var dockable_seeds: int = queue.size()
	var head: int = 0
	while head < queue.size():
		var idx: int = queue[head]
		head += 1
		var col: int = idx % cols
		var row: int = idx / cols
		for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nc: int = col + offset.x
			var nr: int = row + offset.y
			if nc < 0 or nr < 0 or nc >= cols or nr >= rows:
				continue
			var nidx: int = nr * cols + nc
			if water[nidx] == 0 or reachable[nidx] != 0:
				continue
			reachable[nidx] = 1
			queue.append(nidx)
	var fish_reachable: Array[bool] = []
	for pos: Vector2 in fish_positions:
		var base_col: int = clampi(int(round((pos.x - area.position.x) / step)), 0, cols - 1)
		var base_row: int = clampi(int(round((pos.y - area.position.y) / step)), 0, rows - 1)
		var ok: bool = false
		for radius: int in range(0, 3):
			for row: int in range(maxi(base_row - radius, 0), mini(base_row + radius + 1, rows)):
				for col: int in range(maxi(base_col - radius, 0), mini(base_col + radius + 1, cols)):
					if reachable[row * cols + col] != 0:
						ok = true
						break
				if ok:
					break
			if ok:
				break
		fish_reachable.append(ok)
	return {"fish_reachable": fish_reachable, "dockable_seeds": dockable_seeds, "reachable_water_cells": head}


func test_fish_shoals_populate_every_water_body_and_are_reachable_by_water() -> void:
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in MapSizePreset.all_ids():
			var players: int = MapSizePreset.get_capacity(size_id)
			var multiplier: float = float(MapSizePreset.get_preset(size_id)["resource_multiplier"])
			for seed_value: int in SWEEP_SEEDS:
				var entry: Dictionary = _entry(type_id, size_id, seed_value)
				var definition: MapDefinition = entry["definition"] as MapDefinition
				var layout: Array[Dictionary] = entry["layout"] as Array[Dictionary]
				var label: String = _label(type_id, size_id, seed_value, players, definition)
				var expected: Dictionary = MapBiomeProfile.expected_counts(definition)
				var expected_fish: int = int(expected.get(&"fish", 0))
				var fish: Array[Dictionary] = _kind(layout, &"fish")
				# --- budget comes from expected_counts / fish_budget (never hard-coded 3)
				assert_eq(fish.size(), expected_fish, "%s fish count matches expected_counts fish budget" % label)
				assert_eq(expected_fish, MapBiomeProfile.fish_budget(definition), "%s expected fish equals fish_budget" % label)
				var neutral_islands: int = MapBiomeProfile.neutral_island_count(definition)
				var raw_total: int = MapBiomeProfile.fish_total(players, multiplier, neutral_islands)
				assert_true(raw_total >= MapBiomeProfile.FISH_MIN_TOTAL, "%s raw fish_total %d >= FISH_MIN_TOTAL %d" % [label, raw_total, MapBiomeProfile.FISH_MIN_TOTAL])
				assert_true(expected_fish >= 1, "%s every authored water map gets at least one fish shoal" % label)
				if definition.has_ocean():
					assert_eq(expected_fish, raw_total, "%s ocean maps are never capacity-capped (fish == fish_total)" % label)
				else:
					assert_eq(expected_fish, maxi(1, mini(raw_total, MapBiomeProfile.fish_capacity(definition))), "%s inner-water maps cap budget by fish_capacity" % label)
				# --- role / spawn-slot budget
				var home_slots: int = mini(players, expected_fish)
				var expected_bonus: int = mini(MapBiomeProfile.FISH_HOME_BONUS, maxi(expected_fish - home_slots, 0))
				var expected_contested: int = expected_fish - home_slots - expected_bonus
				var per_spawn_home: Array[int] = []
				for _slot: int in range(players):
					per_spawn_home.append(0)
				var home_shared: int = 0
				var contested: int = 0
				var positions: Array[Vector2] = []
				for node: Dictionary in fish:
					var pos: Vector2 = _pos(node)
					positions.append(pos)
					var role: StringName = node.get("role", &"") as StringName
					var spawn_slot: int = int(node.get("spawn", -99))
					assert_eq(int(node["amount"]), MapBiomeProfile.FISH_AMOUNT, "%s fish amount %d" % [label, MapBiomeProfile.FISH_AMOUNT])
					if role == &"home" and spawn_slot >= 0 and spawn_slot < players:
						per_spawn_home[spawn_slot] += 1
					elif role == &"home" and spawn_slot == -1:
						home_shared += 1
					elif role == &"contested" and spawn_slot == -1:
						contested += 1
					else:
						assert_true(false, "%s fish has invalid role/spawn (%s, %d)" % [label, String(role), spawn_slot])
					# --- water / terrain placement
					assert_true(TerrainShape.is_naval_water(definition, pos.x, pos.y, 0.0), "%s fish sits in navigable still water (lake/pond/ocean)" % label)
					assert_true(TerrainShape.is_naval_water(definition, pos.x, pos.y, MapBiomeProfile.FISH_NAV_MARGIN - 0.01), "%s fish keeps %.2f m navigable-water margin from shore" % [label, MapBiomeProfile.FISH_NAV_MARGIN])
					assert_false(TerrainShape.is_river(definition, pos.x, pos.y), "%s fish never in the river/creek" % label)
					assert_false(TerrainShape.is_terrain_blocked(definition, pos.x, pos.y, 0.0), "%s fish never over a mountain core" % label)
					assert_true(definition.playable_bounds.has_point(pos), "%s fish inside playable bounds" % label)
					assert_true(definition.playable_bounds.grow(-(MapFishLayout.BOUNDS_INSET - 0.02)).has_point(pos), "%s fish inside playable bounds inset %.1f" % [label, MapFishLayout.BOUNDS_INSET])
				for slot: int in range(players):
					var want: int = 1 if slot < home_slots else 0
					assert_eq(per_spawn_home[slot], want, "%s spawn %d personal home fish shoal count" % [label, slot])
				assert_eq(home_shared, expected_bonus, "%s shared home-water fish shoal count" % label)
				assert_eq(contested, expected_contested, "%s contested fish shoal count" % label)
				# --- every authored major water body holds at least one shoal
				var body_counts: Array[int] = _fish_body_counts(definition, fish)
				assert_true(body_counts.size() >= 1, "%s authored water body list non-empty" % label)
				var body_sum: int = 0
				var min_body: int = 1 << 30
				for index: int in range(body_counts.size()):
					body_sum += body_counts[index]
					min_body = mini(min_body, body_counts[index])
					assert_true(body_counts[index] >= 1, "%s water body %d of %d holds >= 1 fish shoal (counts=%s)" % [label, index, body_counts.size(), str(body_counts)])
				assert_eq(body_sum, fish.size(), "%s every fish belongs to an authored water body (%s)" % [label, str(body_counts)])
				# --- spacing: fish-fish >= FISH_SPACING (4.5 m), fish-land node >= 2.0 m
				var min_fish_gap: float = INF
				for first: int in range(positions.size()):
					for second: int in range(first + 1, positions.size()):
						min_fish_gap = minf(min_fish_gap, positions[first].distance_to(positions[second]))
				assert_true(min_fish_gap >= FISH_SPACING_MIN - 0.02, "%s fish shoal spacing %.3f >= %.1f m" % [label, min_fish_gap, FISH_SPACING_MIN])
				assert_almost_eq(MapBiomeProfile.FISH_SPACING, FISH_SPACING_MIN, 0.001, "FISH_SPACING constant matches 4.5 m")
				assert_true(min_fish_gap >= 4.4, "%s fish shoals keep substantially wider spacing than the old 2.3 m packet spacing (min %.2f)" % [label, min_fish_gap])
				var min_land_gap: float = INF
				for item: Dictionary in layout:
					if (item["kind"] as StringName) == &"fish":
						continue
					var land_pos: Vector2 = _pos(item)
					for fish_pos: Vector2 in positions:
						min_land_gap = minf(min_land_gap, fish_pos.distance_to(land_pos))
				assert_true(min_land_gap >= MapResourceLayout.NODE_SPACING - 0.02, "%s fish keep %.1f m from land nodes (measured %.2f)" % [label, MapResourceLayout.NODE_SPACING, min_land_gap])
				# --- boat reachability: flood navigable water from dockable shore cells
				var reach: Dictionary = _fish_water_reachability(definition, positions)
				assert_true(int(reach["dockable_seeds"]) > 0, "%s navigable water touches dockable land shore (%d cells)" % [label, int(reach["dockable_seeds"])])
				var reachable_flags: Array = reach["fish_reachable"] as Array
				assert_eq(reachable_flags.size(), fish.size(), "%s reachability flags per fish" % label)
				for index: int in range(reachable_flags.size()):
					assert_true(bool(reachable_flags[index]), "%s fish %d at %s reachable by fishing boat from dockable shore" % [label, index, str(positions[index])])
				# --- fish layout determinism
				var rebuilt: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
				var rebuilt_fish: Array[Dictionary] = _kind(rebuilt, &"fish")
				assert_eq(rebuilt_fish.size(), fish.size(), "%s rebuilt fish count deterministic" % label)
				for index: int in range(mini(rebuilt_fish.size(), fish.size())):
					if rebuilt_fish[index] != fish[index]:
						assert_true(false, "%s rebuilt fish %d differs: %s vs %s" % [label, index, str(fish[index]), str(rebuilt_fish[index])])
						break


func test_fish_counts_scale_with_players_and_home_shoals_are_fair() -> void:
	# --- counts scale with player count on the same preset (eight: 2p vs 8p)
	for type_id: StringName in ARCHETYPES:
		var two_entry: Dictionary = _entry(type_id, &"eight", SWEEP_SEEDS[0], 2)
		var eight_entry: Dictionary = _entry(type_id, &"eight", SWEEP_SEEDS[0], 8)
		var two_def: MapDefinition = two_entry["definition"] as MapDefinition
		var eight_def: MapDefinition = eight_entry["definition"] as MapDefinition
		var two_fish: int = int(MapBiomeProfile.expected_counts(two_def)[&"fish"])
		var eight_fish: int = int(MapBiomeProfile.expected_counts(eight_def)[&"fish"])
		assert_true(eight_fish > two_fish, "%s eight preset: 8-player fish budget %d > 2-player fish budget %d" % [String(type_id), eight_fish, two_fish])
		assert_eq(_kind(two_entry["layout"] as Array[Dictionary], &"fish").size(), two_fish, "%s eight/2p fish nodes match 2p budget" % String(type_id))
		assert_eq(_kind(eight_entry["layout"] as Array[Dictionary], &"fish").size(), eight_fish, "%s eight/8p fish nodes match 8p budget" % String(type_id))
		assert_true(two_fish >= 1, "%s 2-player map still has fish" % String(type_id))
	# --- raw shoal budget (before water-capacity cap) is non-decreasing with
	# size preset at capacity and grows from duel to eight; the placed budget
	# equals fish_budget = min(raw, fish_capacity) so small lakes/ponds may cap
	# a larger preset below a smaller one depending on their random water radius.
	for type_id: StringName in ARCHETYPES:
		var previous_raw: int = -1
		var duel_raw: int = -1
		var four_raw: int = -1
		var eight_raw: int = -1
		var eight_budget: int = -1
		var duel_budget: int = -1
		for size_id: StringName in MapSizePreset.all_ids():
			var entry: Dictionary = _entry(type_id, size_id, SWEEP_SEEDS[0])
			var definition: MapDefinition = entry["definition"] as MapDefinition
			var players: int = definition.get_spawn_count()
			var multiplier: float = float(MapSizePreset.get_preset(size_id)["resource_multiplier"])
			var neutral_count: int = MapBiomeProfile.neutral_island_count(definition)
			var raw_total: int = MapBiomeProfile.fish_total(players, multiplier, neutral_count)
			var fish_budget: int = int(MapBiomeProfile.expected_counts(definition)[&"fish"])
			var label: String = _label(type_id, size_id, SWEEP_SEEDS[0], players, definition)
			if previous_raw >= 0:
				assert_true(raw_total >= previous_raw, "%s raw fish_total non-decreasing with size (%s: %d >= %d)" % [String(type_id), String(size_id), raw_total, previous_raw])
			previous_raw = raw_total
			assert_eq(fish_budget, MapBiomeProfile.fish_budget(definition), "%s expected fish equals fish_budget" % label)
			assert_true(fish_budget >= 1 and fish_budget <= raw_total, "%s fish budget %d within 1..raw_total %d" % [label, fish_budget, raw_total])
			if definition.has_ocean():
				assert_eq(fish_budget, raw_total, "%s ocean fish budget equals raw fish_total" % label)
			else:
				assert_eq(fish_budget, maxi(1, mini(raw_total, MapBiomeProfile.fish_capacity(definition))), "%s inner-water fish budget capped by fish_capacity" % label)
			match size_id:
				MapSizePreset.ID_DUEL:
					duel_raw = raw_total
					duel_budget = fish_budget
				MapSizePreset.ID_FOUR:
					four_raw = raw_total
				MapSizePreset.ID_EIGHT:
					eight_raw = raw_total
					eight_budget = fish_budget
			assert_eq(_kind(entry["layout"] as Array[Dictionary], &"fish").size(), fish_budget, "%s placed fish match budget" % label)
		assert_true(eight_raw > duel_raw, "%s eight raw fish_total %d > duel %d" % [String(type_id), eight_raw, duel_raw])
		assert_true(eight_raw > four_raw, "%s eight raw fish_total %d > four %d" % [String(type_id), eight_raw, four_raw])
		assert_true(eight_budget > duel_budget, "%s eight placed fish budget %d > duel %d" % [String(type_id), eight_budget, duel_budget])
	# --- home fish shoals: one per spawn, near the spawn's nearest dockable water
	# shore, and fair across spawns (fish_d / coast_d spread <= 0.45).
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in MapSizePreset.all_ids():
			var players: int = MapSizePreset.get_capacity(size_id)
			for seed_value: int in SWEEP_SEEDS:
				var entry: Dictionary = _entry(type_id, size_id, seed_value)
				var definition: MapDefinition = entry["definition"] as MapDefinition
				var layout: Array[Dictionary] = entry["layout"] as Array[Dictionary]
				var label: String = _label(type_id, size_id, seed_value, players, definition)
				var fish: Array[Dictionary] = _kind(layout, &"fish")
				var home_by_spawn: Dictionary = {}
				for node: Dictionary in fish:
					if (node.get("role", &"") as StringName) == &"home" and int(node.get("spawn", -1)) >= 0:
						home_by_spawn[int(node["spawn"])] = _pos(node)
				var ratios: Array[float] = []
				var ocean: bool = definition.has_ocean()
				for slot: int in range(players):
					var spawn: Vector2 = definition.get_spawn_xz(slot)
					var tag: String = "%s spawn=%d" % [label, slot]
					assert_true(home_by_spawn.has(slot), "%s has a personal home fish shoal" % tag)
					if not home_by_spawn.has(slot):
						continue
					var fish_pos: Vector2 = home_by_spawn[slot] as Vector2
					var coast_edge: Vector2 = TerrainShape.nearest_water_point(definition, spawn)
					var coast_distance: float = spawn.distance_to(coast_edge)
					assert_true(is_finite(coast_edge.x) and coast_distance > 0.1, "%s has a finite nearest dockable water shore distance (%.2f)" % [tag, coast_distance])
					var fish_distance: float = fish_pos.distance_to(spawn)
					var slack: float = fish_distance - coast_distance
					assert_true(slack >= -0.05, "%s home fish is not closer than the nearest water edge (slack %.2f)" % [tag, slack])
					assert_true(slack <= HOME_FISH_OFFSHORE_SLACK_MAX, "%s home fish sits within %.1f m of the spawn's nearest shore (slack %.2f <= %.1f)" % [tag, slack, HOME_FISH_OFFSHORE_SLACK_MAX, slack])
					var fish_edge: Vector2 = TerrainShape.nearest_water_point(definition, fish_pos)
					var shore_distance: float = fish_pos.distance_to(fish_edge)
					var shore_max: float = HOME_FISH_SHORE_MAX_OCEAN if ocean else HOME_FISH_SHORE_MAX_LAND
					assert_true(shore_distance <= shore_max, "%s home fish is a near-shore shoal (shore distance %.2f <= %.1f on %s water)" % [tag, shore_distance, shore_max, "ocean" if ocean else "lake/pond"])
					var ratio: float = fish_distance / maxf(coast_distance, 0.1)
					assert_true(ratio >= 0.95 and ratio <= HOME_FISH_RATIO_MAX, "%s home fish distance / coast distance %.2f within 0.95..%.2f" % [tag, ratio, HOME_FISH_RATIO_MAX])
					ratios.append(ratio)
				if ratios.size() == players and players > 1:
					var spread: float = _relative_spread(ratios)
					assert_true(spread <= FAIR_HOME_FISH_RATIO_SPREAD, "%s home fish per-spawn fairness spread %.2f <= %.2f (ratios=%s)" % [label, spread, FAIR_HOME_FISH_RATIO_SPREAD, _fmt_distances(ratios)])


## Wood stacks are 1x1-tile objects exactly like trees (TILE_SIZE 1.1 m):
## 2 stacks per player snapped to tile centres, each on its own tile cell (no
## shared cell with trees or other stacks), tree/wood centres >= 1.1 m apart,
## wood vs other resource nodes >= 2.0 m, compact blocking/pick radius ~0.55 m
## and a compact <= ~1.15 m model.
func test_wood_stacks_are_1x1_tile_objects_like_trees() -> void:
	var tile: float = _tree_tile_size()
	assert_almost_eq(tile, 1.1, 0.001, "TILE_SIZE is 1.1 m (House 2.2 m / 2)")
	assert_almost_eq(MapBiomeProfile.TREE_TILE_SIZE, tile, 0.001, "TREE_TILE_SIZE mirrors TILE_SIZE")
	# --- light data/model contract checks (no mesh builds)
	assert_true(NaturalObstacleRules.WOOD_RADIUS <= tile * 0.5 + 0.001, "wood blocking radius %.2f fits half a tile (%.2f)" % [NaturalObstacleRules.WOOD_RADIUS, tile * 0.5])
	assert_true(NaturalObstacleRules.WOOD_RADIUS >= 0.5, "wood blocking radius %.2f >= 0.5 m" % NaturalObstacleRules.WOOD_RADIUS)
	assert_almost_eq(NaturalObstacleRules.WOOD_RADIUS, NaturalObstacleRules.TREE_BLOCKING_RADIUS, 0.001, "wood and tree blocking radii match")
	var wood_pick: float = float(ResourceNodeEntity.SELECTION_RADII.get(&"wood", 0.0))
	assert_true(wood_pick >= 0.55 and wood_pick <= 0.65, "wood pick radius %.2f within 0.55..0.65" % wood_pick)
	assert_true(PlaceholderModelFactory.WOOD_STACK_FIT_EXTENT <= tile + 0.05, "wood stack model extent %.2f compact <= tile %.2f + 0.05" % [PlaceholderModelFactory.WOOD_STACK_FIT_EXTENT, tile])
	assert_true(PlaceholderModelFactory.WOOD_STACK_FIT_HEIGHT <= 1.2, "wood stack model height %.2f compact (<= 1.2 m)" % PlaceholderModelFactory.WOOD_STACK_FIT_HEIGHT)
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in MapSizePreset.all_ids():
			var players: int = MapSizePreset.get_capacity(size_id)
			for seed_value: int in SWEEP_SEEDS:
				var entry: Dictionary = _entry(type_id, size_id, seed_value)
				var definition: MapDefinition = entry["definition"] as MapDefinition
				var layout: Array[Dictionary] = entry["layout"] as Array[Dictionary]
				var label: String = _label(type_id, size_id, seed_value, players, definition)
				var wood: Array[Dictionary] = _kind(layout, &"wood")
				assert_eq(wood.size(), players * MapBiomeProfile.WOOD_STACKS_PER_PLAYER, "%s wood stack count = 2 per player" % label)
				assert_eq(_kind(layout, &"tree").size() + wood.size(), _count_tile_occupants(layout), "%s tile occupants are exactly trees + wood" % label)
				# --- snap, unique tile cell among trees + wood, amount range
				var occupied: Dictionary = {}
				var tile_positions: Array[Vector2] = []
				var wood_positions: Array[Vector2] = []
				for item: Dictionary in layout:
					var kind: StringName = item["kind"] as StringName
					if not _is_tile_occupant(kind):
						continue
					var pos: Vector2 = _pos(item)
					var cell: Vector2i = MapBiomeProfile.tile_cell(pos)
					var center: Vector2 = MapBiomeProfile.tile_center(cell)
					assert_true(pos.distance_to(center) <= 0.001, "%s %s at %s snapped to 1x1 tile centre %s" % [label, String(kind), str(pos), str(center)])
					assert_false(occupied.has(cell), "%s 1x1 tile cell %s shared by %s and %s" % [label, str(cell), String(occupied.get(cell, &"")), String(kind)])
					occupied[cell] = kind
					tile_positions.append(pos)
					if kind == &"wood":
						wood_positions.append(pos)
						var amount: int = int(item["amount"])
						assert_true(amount >= MapBiomeProfile.WOOD_STACK_AMOUNT.x and amount <= MapBiomeProfile.WOOD_STACK_AMOUNT.y, "%s wood amount %d within %s" % [label, amount, str(MapBiomeProfile.WOOD_STACK_AMOUNT)])
				# --- spacing: tree/wood centres >= 1.1 m; wood vs other nodes >= 2.0 m
				var min_tile_gap: float = INF
				for first: int in range(tile_positions.size()):
					for second: int in range(first + 1, tile_positions.size()):
						min_tile_gap = minf(min_tile_gap, tile_positions[first].distance_to(tile_positions[second]))
				assert_true(min_tile_gap >= tile - 0.02, "%s tree/wood centre spacing %.3f >= %.2f m" % [label, min_tile_gap, tile])
				var min_wood_other: float = INF
				for item: Dictionary in layout:
					var kind_other: StringName = item["kind"] as StringName
					if _is_tile_occupant(kind_other):
						continue
					var other_pos: Vector2 = _pos(item)
					for wood_pos: Vector2 in wood_positions:
						min_wood_other = minf(min_wood_other, wood_pos.distance_to(other_pos))
				assert_true(min_wood_other >= MapResourceLayout.NODE_SPACING - 0.02, "%s wood vs other resource spacing %.3f >= %.2f m" % [label, min_wood_other, MapResourceLayout.NODE_SPACING])
				# --- 2 starter stacks per spawn in slot order, inside the base band
				var spawns: Array[Vector2] = _spawns(definition)
				for slot: int in range(players):
					var spawn: Vector2 = spawns[slot]
					var home_limit: float = MapBiomeProfile.spawn_home_limit(definition, spawn)
					var min_wood: float = minf(4.5, home_limit * 0.5)
					for offset: int in range(MapBiomeProfile.WOOD_STACKS_PER_PLAYER):
						var stack_pos: Vector2 = _pos(wood[slot * MapBiomeProfile.WOOD_STACKS_PER_PLAYER + offset])
						var distance: float = stack_pos.distance_to(spawn)
						assert_true(distance >= min_wood and distance <= home_limit + 0.5, "%s wood stack %d of spawn %d distance %.2f within %.1f..%.1f" % [label, offset, slot, distance, min_wood, home_limit + 0.5])
				# --- determinism
				var rebuilt: Array[Dictionary] = _kind(MapGenerator.build_resource_layout(definition), &"wood")
				assert_eq(rebuilt.size(), wood.size(), "%s rebuilt wood count deterministic" % label)
				for index: int in range(mini(rebuilt.size(), wood.size())):
					if rebuilt[index] != wood[index]:
						assert_true(false, "%s rebuilt wood %d differs: %s vs %s" % [label, index, str(wood[index]), str(rebuilt[index])])
						break


func _count_tile_occupants(layout: Array[Dictionary]) -> int:
	var total: int = 0
	for item: Dictionary in layout:
		if _is_tile_occupant(item["kind"] as StringName):
			total += 1
	return total
