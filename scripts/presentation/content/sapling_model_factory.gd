class_name SaplingModelFactory
extends RefCounted
## Primitive-only species saplings for the tree-planting mechanic.
##
## Keys: resource.sapling_pine / _oak / _birch / _maple (+ generic resource.sapling).
## Saplings are intentionally low, thin and sparse (0.8-1.2 m) with a small
## protective grass/mulch collar so they read as newly planted and never
## collide visually with full trees. Rest on y = 0, face +Z.

const SAPLING_KEYS: Array[StringName] = [
	&"resource.sapling", &"resource.sapling_pine", &"resource.sapling_oak",
	&"resource.sapling_birch", &"resource.sapling_maple",
]


static func is_known_key(key: StringName) -> bool:
	return SAPLING_KEYS.has(key)


static func build(key: StringName) -> Node3D:
	match key:
		&"resource.sapling":
			return _build_generic_sapling()
		&"resource.sapling_pine":
			return _build_pine_sapling()
		&"resource.sapling_oak":
			return _build_oak_sapling()
		&"resource.sapling_birch":
			return _build_birch_sapling()
		&"resource.sapling_maple":
			return _build_maple_sapling()
		_:
			return null


static func _new_sapling(node_name: String) -> Node3D:
	var root := CharacterModelFactory._new_root(node_name)
	# Low mulch/grass collar and a simple stake tie make new plantings readable
	# at RTS zoom without looking like a solid tree trunk tile.
	PlaceholderPalette.cylinder(root, &"moss", 0.26, 0.34, 0.10, Vector3(0.0, 0.05, 0.0), Vector3.ZERO, 7, "PlantingCollar")
	PlaceholderPalette.cylinder(root, &"bark", 0.035, 0.06, 0.62, Vector3(0.0, 0.37, 0.0), Vector3.ZERO, 6, "SaplingTrunk")
	return root


static func _add_stake(root: Node3D, side: float = 1.0) -> void:
	PlaceholderPalette.cylinder(
		root, &"wood_light", 0.022, 0.028, 0.74,
		Vector3(0.14 * side, 0.37, 0.08 * side), Vector3(0.0, 0.0, 9.0 * side), 5, "Stake"
	)
	PlaceholderPalette.box(
		root, &"cut_wood", Vector3(0.30, 0.035, 0.035),
		Vector3(0.07 * side, 0.62, 0.04 * side), Vector3(0.0, 0.0, 9.0 * side), "StakeTie"
	)


static func _build_generic_sapling() -> Node3D:
	var root: Node3D = _new_sapling("SaplingModel")
	_add_stake(root, -1.0)
	PlaceholderPalette.sphere(root, &"leaf_green", 0.24, 0.30, Vector3(0.0, 0.84, 0.0), Vector3.ZERO, 7, 4, "LowerLeaves")
	PlaceholderPalette.sphere(root, &"forest_light", 0.18, 0.25, Vector3(0.12, 1.04, -0.04), Vector3.ZERO, 6, 3, "TopLeaves")
	return root


static func _build_pine_sapling() -> Node3D:
	var root: Node3D = _new_sapling("PineSaplingModel")
	_add_stake(root, -1.0)
	# Two tiny conical boughs.
	PlaceholderPalette.cylinder(root, &"pine_leaf_dark", 0.0, 0.30, 0.42, Vector3(0.0, 0.86, 0.0), Vector3.ZERO, 7, "LowerNeedles")
	PlaceholderPalette.cylinder(root, &"pine_leaf_light", 0.0, 0.21, 0.36, Vector3(0.0, 1.14, 0.0), Vector3.ZERO, 7, "TopNeedles")
	return root


static func _build_oak_sapling() -> Node3D:
	var root: Node3D = _new_sapling("OakSaplingModel")
	_add_stake(root, 1.0)
	PlaceholderPalette.sphere(root, &"oak_leaf_dark", 0.27, 0.34, Vector3(0.0, 0.78, 0.0), Vector3.ZERO, 7, 4, "LowerCrown")
	PlaceholderPalette.sphere(root, &"oak_leaf", 0.22, 0.30, Vector3(0.16, 0.96, 0.05), Vector3.ZERO, 7, 4, "SideCrown")
	PlaceholderPalette.sphere(root, &"oak_leaf_light", 0.19, 0.28, Vector3(-0.13, 1.04, -0.04), Vector3.ZERO, 6, 4, "TopCrown")
	return root


static func _build_birch_sapling() -> Node3D:
	var root: Node3D = _new_sapling("BirchSaplingModel")
	# Pale birch stem overrides the generic trunk with a taller, slender look.
	PlaceholderPalette.cylinder(root, &"birch_bark", 0.028, 0.045, 0.80, Vector3(0.0, 0.44, 0.0), Vector3.ZERO, 6, "BirchStem")
	_add_stake(root, -1.0)
	PlaceholderPalette.sphere(root, &"birch_leaf", 0.22, 0.28, Vector3(0.04, 0.98, 0.0), Vector3.ZERO, 6, 4, "LowerLeaves")
	PlaceholderPalette.sphere(root, &"birch_leaf_light", 0.17, 0.26, Vector3(-0.13, 1.16, 0.04), Vector3.ZERO, 6, 4, "TopLeaves")
	return root


static func _build_maple_sapling() -> Node3D:
	var root: Node3D = _new_sapling("MapleSaplingModel")
	_add_stake(root, 1.0)
	PlaceholderPalette.sphere(root, &"maple_orange", 0.25, 0.32, Vector3(0.0, 0.80, 0.0), Vector3.ZERO, 7, 4, "LowerCrown")
	PlaceholderPalette.sphere(root, &"maple_red", 0.20, 0.28, Vector3(-0.15, 0.99, 0.04), Vector3.ZERO, 6, 4, "SideCrown")
	PlaceholderPalette.sphere(root, &"maple_gold", 0.17, 0.26, Vector3(0.12, 1.08, -0.03), Vector3.ZERO, 6, 4, "TopCrown")
	return root
