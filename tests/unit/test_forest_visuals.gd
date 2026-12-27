extends "res://tests/framework/test_case.gd"
## Pure presentation checks for ValleyForests (the non-colliding decorative
## forest builder). Uses a minimal MapDefinition so it stays independent of the
## generated-valley forest data fields.

const KNOWN_SPECIES: Array[StringName] = [&"pine", &"oak", &"birch", &"maple"]
const TREE_MIN_SPACING: float = 1.6
const CHOP_CLEARANCE: float = 1.6
const SPAWN_CLEARANCE: float = 4.2
# Detailed `resource.tree_*` species placeholders build 35-50 meshes each, so a
# zone (up to 16 trees + 3 saplings + floor/undergrowth/logs) can reach ~1.1k.
const MAX_NODES_PER_ZONE: int = 1200


func _make_definition() -> MapDefinition:
	var definition := MapDefinition.new()
	definition.map_id = &"map.forest_test"
	definition.display_name = "Forest Test Valley"
	definition.ground_size = Vector2(48.0, 44.0)
	definition.terrain_subdivisions = 12
	definition.terrain_hill_height = 1.5
	definition.terrain_seed = 317
	definition.spawn_position = Vector3(-8.0, 0.0, -6.0)
	definition.playable_bounds = Rect2(-22.0, -19.0, 44.0, 38.0)
	return definition


func _sample_zones() -> Array[Dictionary]:
	var zones: Array[Dictionary] = [
		{"center": Vector2(-12.0, -2.0), "radius": 5.0, "species": [&"pine", &"oak"], "theme": &"pine"},
		{"center": Vector2(12.0, 4.0), "radius": 5.5, "species": [&"oak", &"maple"], "theme": &"oak"},
		{"center": Vector2(0.0, 8.0), "radius": 4.8, "species": [&"birch", &"pine"], "theme": &"birch"},
	]
	return zones


func _new_holder() -> Node3D:
	var holder := Node3D.new()
	holder.name = "ForestTestHolder"
	add_root_node(holder)
	return holder


func _all_nodes(node: Node) -> Array[Node]:
	var out: Array[Node] = []
	for child: Node in node.get_children():
		out.append(child)
		out.append_array(_all_nodes(child))
	return out


func _nodes_named(node: Node, prefix: String) -> Array[Node]:
	var out: Array[Node] = []
	for candidate: Node in _all_nodes(node):
		if String(candidate.name).begins_with(prefix):
			out.append(candidate)
	return out


func _tree_nodes(zone: Node) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for candidate: Node in zone.get_children():
		if candidate is Node3D and String(candidate.name).begins_with("DecoTree_"):
			out.append(candidate as Node3D)
	return out


func _sapling_nodes(zone: Node) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for candidate: Node in zone.get_children():
		if candidate is Node3D and String(candidate.name).begins_with("Sapling_"):
			out.append(candidate as Node3D)
	return out


func _tree_xz(tree: Node3D) -> Vector2:
	if tree.has_meta("world_xz"):
		return tree.get_meta("world_xz") as Vector2
	return Vector2(tree.position.x, tree.position.z)


func _signature(node: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	# Godot auto-names unnamed children uniquely per run (@MeshInstance3D@123);
	# compare only the class for those so determinism checks structure, not ids.
	var node_name: String = String(node.name)
	if node_name.begins_with("@"):
		node_name = "@auto"
	parts.append("%s:%s" % [node_name, node.get_class()])
	if node is Node3D:
		var n3: Node3D = node as Node3D
		parts.append("%.3f,%.3f,%.3f|%.3f,%.3f,%.3f|%.3f,%.3f,%.3f" % [
			n3.position.x, n3.position.y, n3.position.z,
			n3.rotation.x, n3.rotation.y, n3.rotation.z,
			n3.scale.x, n3.scale.y, n3.scale.z,
		])
	if node.has_meta("species"):
		parts.append(String(node.get_meta("species")))
	for child: Node in node.get_children():
		parts.append("(%s)" % _signature(child))
	return " ".join(parts)


func _zone_signature(forests: Node3D) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for zone: Node in forests.get_children():
		out.append(_signature(zone))
	return out


func test_build_is_deterministic_named_and_reuses_container() -> void:
	var definition: MapDefinition = _make_definition()
	var zones: Array[Dictionary] = _sample_zones()
	var empty_chops: Array[Vector2] = []
	var holder_a: Node3D = _new_holder()
	var holder_b: Node3D = _new_holder()
	var forests_a: Node3D = ValleyForests.build(holder_a, definition, zones, empty_chops, 123, Callable())
	var forests_b: Node3D = ValleyForests.build(holder_b, definition, zones, empty_chops, 123, Callable())
	assert_not_null(forests_a, "build returns a container")
	assert_eq(String(forests_a.name), "Forests", "container is named Forests")
	assert_eq(forests_a.get_parent(), holder_a, "container is parented under the caller node")
	assert_eq(forests_b.get_parent(), holder_b, "second build parents under its own caller")
	var sig_a: PackedStringArray = _zone_signature(forests_a)
	var sig_b: PackedStringArray = _zone_signature(forests_b)
	assert_eq(sig_a.size(), 3, "three forest zones built")
	assert_eq(sig_a, sig_b, "two builds with the same seed are identical")
	assert_eq(int(forests_a.get_meta("zone_count")), 3, "zone_count meta recorded")
	for index: int in range(3):
		var zone: Node3D = forests_a.get_node_or_null("Forest_%d" % index) as Node3D
		assert_not_null(zone, "Forest_%d exists" % index)
		if zone == null:
			continue
		var trees: Array[Node3D] = _tree_nodes(zone)
		var saplings: Array[Node3D] = _sapling_nodes(zone)
		assert_greater(float(trees.size()), 9.0, "Forest_%d has at least 10 decorative trees" % index)
		assert_less_equal(float(trees.size()), 16.0, "Forest_%d has at most 16 decorative trees" % index)
		assert_greater(float(saplings.size()), 0.0, "Forest_%d feathers its edge with saplings" % index)
		assert_less_equal(float(saplings.size()), 3.0, "Forest_%d has at most 3 saplings" % index)
		var descendants: int = _all_nodes(zone).size()
		assert_less_equal(float(descendants), float(MAX_NODES_PER_ZONE), "Forest_%d keeps node count reasonable (%d)" % [index, descendants])
		var floors: Array[Node] = _nodes_named(zone, "Floor_")
		assert_greater(float(floors.size()), 3.0, "Forest_%d has mossy floor patches" % index)
		assert_less_equal(float(floors.size()), 8.0, "Forest_%d has at most 8 floor patches" % index)
		var undergrowth: Array[Node] = _nodes_named(zone, "Undergrowth_")
		assert_greater(float(undergrowth.size()), 5.0, "Forest_%d has edge undergrowth pieces" % index)
		var zone_center: Vector2 = zone.get_meta("center") as Vector2
		var zone_radius: float = float(zone.get_meta("radius"))
		for tree_index: int in range(trees.size()):
			var tree: Node3D = trees[tree_index]
			var tree_xz: Vector2 = _tree_xz(tree)
			assert_less_equal(tree_xz.distance_to(zone_center), zone_radius - 0.7 + 0.01, "tree stays inside the feathered radius")
			assert_almost_eq(tree.position.y, TerrainShape.height_at(definition, tree_xz.x, tree_xz.y) - 0.04, 0.001, "tree sits on the terrain height")
			assert_greater(float(String(tree.get_meta("species")).length()), 0.0, "tree records its species")
			assert_true(tree.get_child_count() >= 1, "tree carries a visual child")
			for other_index: int in range(tree_index + 1, trees.size()):
				var gap: float = tree_xz.distance_to(_tree_xz(trees[other_index]))
				assert_greater(gap, TREE_MIN_SPACING - 0.001, "decorative trees keep >= 1.6 m spacing")
	# Rebuilding into the same parent reuses the single Forests container.
	var forests_again: Node3D = ValleyForests.build(holder_a, definition, zones, empty_chops, 123, Callable())
	assert_eq(forests_again, forests_a, "existing Forests container is reused")
	assert_eq(holder_a.get_node_or_null("Forests"), forests_a, "container stays the same node")
	var forests_children: int = 0
	for child: Node in holder_a.get_children():
		if String(child.name) == "Forests":
			forests_children += 1
	assert_eq(forests_children, 1, "no duplicate Forests containers accumulate")
	assert_eq(_zone_signature(forests_again), sig_a, "rebuild is deterministic")
	# A different seed produces a different layout.
	var holder_c: Node3D = _new_holder()
	var forests_c: Node3D = ValleyForests.build(holder_c, definition, zones, empty_chops, 987, Callable())
	assert_true(_zone_signature(forests_c) != sig_a, "changing the seed changes placement")


func test_forests_contain_no_collision_physics_or_navigation_nodes() -> void:
	var definition: MapDefinition = _make_definition()
	var zones: Array[Dictionary] = _sample_zones()
	var empty_chops: Array[Vector2] = []
	var holder: Node3D = _new_holder()
	var forests: Node3D = ValleyForests.build(holder, definition, zones, empty_chops, 123, Callable())
	for node: Node in _all_nodes(forests):
		assert_false(node is CollisionObject3D, "%s is not a collision object" % String(node.name))
		assert_false(node is CollisionShape3D, "%s is not a collision shape" % String(node.name))
		assert_false(node is PhysicsBody3D, "%s is not a physics body" % String(node.name))
		assert_false(node is NavigationRegion3D, "%s is not a navigation region" % String(node.name))
		assert_false(node is NavigationAgent3D, "%s is not a navigation agent" % String(node.name))
		assert_false(node is NavigationObstacle3D, "%s is not a navigation obstacle" % String(node.name))
		for group_name: StringName in node.get_groups():
			assert_false(String(group_name).to_lower().contains("nav"), "%s stays out of navigation groups" % String(node.name))
	assert_eq(_all_nodes(forests).size() > 100, true, "forests actually built visual content")
	# Only visual node types are used.
	for node: Node in _all_nodes(forests):
		assert_true(node is Node3D, "%s is a Node3D visual" % String(node.name))
	# Decorative tree models stay neutral: no ribbon or ring wraps any trunk.
	for zone: Node in forests.get_children():
		var zone_3d: Node3D = zone as Node3D
		var tree_figs: Array[Node3D] = []
		tree_figs.append_array(_tree_nodes(zone_3d))
		tree_figs.append_array(_sapling_nodes(zone_3d))
		for tree: Node3D in tree_figs:
			for node: Node in _all_nodes(tree):
				assert_true(String(node.name) != "Ribbon" and String(node.name) != "RibbonRemnant", "decorative tree has no ribbon node (%s)" % String(node.name))
				if node is MeshInstance3D:
					var part: MeshInstance3D = node as MeshInstance3D
					assert_false(part.mesh is TorusMesh, "decorative tree has no torus band around its trunk")
					assert_true(part.material_override != null, "decorative tree part keeps a palette material")
					if part.material_override != null:
						assert_false(String(part.material_override.resource_name).begins_with("placeholder_team_blue"), "decorative tree carries no team-blue ribbon material")


func test_exclusions_choppables_spawns_bounds_and_water() -> void:
	var definition: MapDefinition = _make_definition()
	var zones: Array[Dictionary] = _sample_zones()
	var center0: Vector2 = zones[0]["center"] as Vector2
	var choppables: Array[Vector2] = [
		center0 + Vector2(0.4, -0.6), center0 + Vector2(-1.8, 1.0), center0 + Vector2(1.6, 1.6),
	]
	var holder: Node3D = _new_holder()
	var forests: Node3D = ValleyForests.build(holder, definition, zones, choppables, 321, Callable())
	var spawn_xz := Vector2(definition.spawn_position.x, definition.spawn_position.z)
	var bounds_center: Vector2 = definition.playable_bounds.position + definition.playable_bounds.size * 0.5
	var opposing_xz: Vector2 = bounds_center + (bounds_center - spawn_xz).normalized() * 5.0
	var total_trees: int = 0
	for node: Node in forests.get_children():
		var zone: Node3D = node as Node3D
		var trees: Array[Node3D] = _tree_nodes(zone)
		total_trees += trees.size()
		assert_greater(float(trees.size()), 9.0, "%s still reaches 10 trees around choppables" % String(zone.name))
		for tree: Node3D in trees:
			var tree_xz: Vector2 = _tree_xz(tree)
			for chop: Vector2 in choppables:
				assert_true(tree_xz.distance_to(chop) >= CHOP_CLEARANCE - 0.001, "trunk clears choppable by >= 1.6 m")
			assert_true(spawn_xz.distance_to(tree_xz) >= SPAWN_CLEARANCE - 0.001, "trunk clears the player spawn by >= 4.2 m")
			assert_true(opposing_xz.distance_to(tree_xz) >= SPAWN_CLEARANCE - 0.001, "trunk clears the opposing spawn by >= 4.2 m")
			assert_true(definition.playable_bounds.grow(-1.0).has_point(tree_xz), "trunk stays inside playable bounds inset")
	assert_greater(float(total_trees), 25.0, "zones still fill with trees")
	var edge_zones: Array[Dictionary] = [
		{"center": Vector2(20.0, 15.0), "radius": 5.0, "species": [&"oak", &"pine"], "theme": &"oak"},
		{"center": spawn_xz + Vector2(5.4, 0.0), "radius": 5.0, "species": [&"pine", &"oak"], "theme": &"pine"},
	]
	var empty_chops: Array[Vector2] = []
	var holder2: Node3D = _new_holder()
	var edge_forests: Node3D = ValleyForests.build(holder2, definition, edge_zones, empty_chops, 55, Callable())
	for node: Node in edge_forests.get_children():
		var zone: Node3D = node as Node3D
		var trees: Array[Node3D] = _tree_nodes(zone)
		assert_greater(float(trees.size()), 0.0, "%s places trees in the allowed area" % String(zone.name))
		for tree: Node3D in trees:
			var tree_xz: Vector2 = _tree_xz(tree)
			assert_true(definition.playable_bounds.grow(-1.0).has_point(tree_xz), "edge-zone trunk inside bounds inset")
			assert_true(spawn_xz.distance_to(tree_xz) >= SPAWN_CLEARANCE - 0.001, "spawn-overlapping zone keeps the clearing open")
			assert_true(opposing_xz.distance_to(tree_xz) >= SPAWN_CLEARANCE - 0.001, "opposing spawn clearing stays open")
	var water_calls: Dictionary = {"count": 0}
	var water_check := func(x: float, _z: float) -> bool:
		water_calls["count"] = int(water_calls["count"]) + 1
		return x < 0.0
	var holder3: Node3D = _new_holder()
	var water_forests: Node3D = ValleyForests.build(holder3, definition, zones, empty_chops, 321, water_check)
	assert_greater(float(int(water_calls["count"])), 0.0, "water_check callable is consulted")
	var west_zone: Node3D = water_forests.get_node("Forest_0") as Node3D
	assert_eq(_tree_nodes(west_zone).size(), 0, "zone fully inside water gets no trees")
	var east_count: int = 0
	for index: int in [1, 2]:
		var dry_zone: Node3D = water_forests.get_node("Forest_%d" % index) as Node3D
		var dry_trees: Array[Node3D] = _tree_nodes(dry_zone)
		east_count += dry_trees.size()
		assert_greater(float(dry_trees.size()), 0.0, "dry part of partially flooded zone still gets trees")
		for tree: Node3D in dry_trees:
			assert_true(_tree_xz(tree).x >= 0.0, "no trunk placed on the water side")
	assert_greater(float(east_count), 10.0, "dry zones fill with trees when water blocks half the map")


func test_empty_bad_zones_and_missing_species_fall_back_gracefully() -> void:
	var definition: MapDefinition = _make_definition()
	var holder: Node3D = _new_holder()
	var empty_zones: Array[Dictionary] = []
	var empty_chops: Array[Vector2] = []
	var empty_forests: Node3D = ValleyForests.build(holder, definition, empty_zones, empty_chops, 5, Callable())
	assert_not_null(empty_forests, "empty zone list still returns the container")
	assert_eq(empty_forests.get_child_count(), 0, "empty zone list creates no Forest_i children")
	var no_def: Node3D = ValleyForests.build(holder, null, _sample_zones(), empty_chops, 5, Callable())
	assert_not_null(no_def, "null definition returns the container")
	assert_eq(no_def.get_child_count(), 0, "null definition builds no zones")
	var detached: Node3D = ValleyForests.build(null, definition, _sample_zones(), empty_chops, 5, Callable())
	assert_not_null(detached, "null parent still returns a container")
	assert_eq(detached.get_child_count(), 3, "detached container holds all zones")
	detached.free()
	var bad_zones: Array[Dictionary] = [
		{},
		{"radius": 5.0, "species": [&"pine", &"oak"]},
		{"center": "not-a-position", "radius": 5.0},
		{"center": Vector2(5.0, 5.0), "radius": -2.0},
		{"center": Vector2(-12.0, -2.0), "species": [&"dragonwood", "Oak", 42], "theme": &"dragonwood"},
		{"center": Vector2(12.0, 4.0), "radius": 5.0, "species": [&"maple"]},
	]
	var holder_bad: Node3D = _new_holder()
	var bad_forests: Node3D = ValleyForests.build(holder_bad, definition, bad_zones, empty_chops, 77, Callable())
	assert_eq(bad_forests.get_child_count(), 2, "only zones with a valid center and radius are built")
	var fallback_zone: Node3D = bad_forests.get_node_or_null("Forest_4") as Node3D
	assert_not_null(fallback_zone, "zone keeps its original index name")
	if fallback_zone != null:
		var trees: Array[Node3D] = _tree_nodes(fallback_zone)
		assert_greater(float(trees.size()), 9.0, "missing-species zone still fills with fallback trees")
		assert_less_equal(float(trees.size()), 16.0, "fallback zone respects the tree cap")
		for tree: Node3D in trees:
			var species: StringName = StringName(String(tree.get_meta("species")))
			assert_true(KNOWN_SPECIES.has(species), "unknown species falls back to a known species")
			assert_true(tree.get_child_count() >= 1, "fallback tree has a visual child")
			assert_not_null(tree.get_child(0) as Node3D, "fallback tree visual is a Node3D")
	var single_zone: Node3D = bad_forests.get_node_or_null("Forest_5") as Node3D
	assert_not_null(single_zone, "single-species zone built")
	if single_zone != null:
		var seen: Dictionary = {}
		for tree: Node3D in _tree_nodes(single_zone):
			seen[String(tree.get_meta("species"))] = true
		assert_greater(float(seen.size()), 1.0, "single-species zone mixes in another species")
		assert_true(seen.has("maple"), "listed species stays primary")


func test_species_mix_floor_patches_and_undergrowth_detail() -> void:
	var definition: MapDefinition = _make_definition()
	var zones: Array[Dictionary] = _sample_zones()
	var empty_chops: Array[Vector2] = []
	var holder: Node3D = _new_holder()
	var forests: Node3D = ValleyForests.build(holder, definition, zones, empty_chops, 123, Callable())
	var all_species: Dictionary = {}
	var total_trees: int = 0
	for index: int in range(zones.size()):
		var zone: Node3D = forests.get_node("Forest_%d" % index) as Node3D
		var listed: Array = zones[index]["species"] as Array
		var theme: StringName = zones[index]["theme"] as StringName
		var counts: Dictionary = {}
		var listed_total: int = 0
		var trees: Array[Node3D] = _tree_nodes(zone)
		for tree: Node3D in trees:
			var species: StringName = StringName(String(tree.get_meta("species")))
			counts[species] = int(counts.get(species, 0)) + 1
			all_species[species] = true
			if listed.has(species):
				listed_total += 1
			var visual: Node3D = tree.get_child(0) as Node3D
			assert_not_null(visual, "tree has a visual child")
			if visual != null:
				assert_true(visual.scale.x >= 0.8 and visual.scale.x <= 1.12, "decorative tree scale within 0.8-1.12")
			total_trees += 1
		assert_true(counts.size() >= 2, "Forest_%d mixes at least two species" % index)
		assert_true(counts.has(theme), "Forest_%d uses its themed species" % index)
		assert_greater(float(int(counts.get(theme, 0))), float(trees.size()) * 0.45, "theme species dominates its zone")
		assert_true(trees.size() - listed_total <= 2, "at most 2 accent trees come from outside the zone list")
		for other_species: StringName in KNOWN_SPECIES:
			if not listed.has(other_species):
				assert_less_equal(float(int(counts.get(other_species, 0))), 2.0, "unlisted accent species capped at 2")
		for sapling: Node3D in _sapling_nodes(zone):
			var visual: Node3D = sapling.get_child(0) as Node3D
			assert_not_null(visual, "sapling has a visual child")
			if visual != null:
				assert_less_equal(visual.scale.x, 0.7, "sapling is smaller than a mature tree")
			assert_true(bool(sapling.get_meta("is_sapling")), "sapling meta recorded")
		var floors: Array[Node] = _nodes_named(zone, "Floor_")
		assert_true(floors.size() >= 4 and floors.size() <= 8, "Forest_%d has 4-8 floor patches" % index)
		for floor_node: Node in floors:
			var floor_instance: MeshInstance3D = floor_node as MeshInstance3D
			assert_not_null(floor_instance, "floor patch is a single MeshInstance3D")
			if floor_instance == null:
				continue
			assert_eq(floor_instance.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "floor patch casts no shadow")
			var material: StandardMaterial3D = floor_instance.material_override as StandardMaterial3D
			assert_not_null(material, "floor patch has an overlay material")
			if material != null:
				assert_eq(material.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA, "floor patch blends with alpha")
			var arrays: Array = floor_instance.mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			assert_greater(float(vertices.size()), 20.0, "floor patch has an irregular fan")
			assert_eq(colors.size(), vertices.size(), "floor patch carries vertex alpha")
			for vertex: Vector3 in vertices:
				var ground: float = TerrainShape.height_at(definition, vertex.x, vertex.z)
				assert_true(vertex.y > ground + 0.02 and vertex.y < ground + 0.1, "floor patch floats just above terrain without z-fighting")
			var min_alpha: float = 1.0
			var max_alpha: float = 0.0
			for color: Color in colors:
				min_alpha = minf(min_alpha, color.a)
				max_alpha = maxf(max_alpha, color.a)
			assert_almost_eq(min_alpha, 0.0, 0.01, "floor patch rim fades to transparent")
			assert_greater(max_alpha, 0.35, "floor patch centre is visibly darker")
		var undergrowth: Array[Node] = _nodes_named(zone, "Undergrowth_")
		var logs: int = 0
		var meshes: int = 0
		for piece: Node in undergrowth:
			if piece is MeshInstance3D:
				meshes += 1
			else:
				logs += 1
				assert_not_null(piece.get_node_or_null("Trunk"), "fallen log has a trunk mesh")
				assert_not_null(piece.get_node_or_null("MossPatch"), "fallen log carries moss")
		assert_true(logs >= 1 and logs <= 2, "Forest_%d has 1-2 fallen logs" % index)
		assert_greater(float(meshes), 5.0, "Forest_%d scatters ferns/bushes/mushrooms/rocks/flowers" % index)
	assert_eq(all_species.size(), 4, "all four tree species appear across the valley")
	assert_greater(float(total_trees), 29.0, "three zones together plant 30+ decorative trees")
