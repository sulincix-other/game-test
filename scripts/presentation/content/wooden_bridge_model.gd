class_name WoodenBridgeModel
extends RefCounted
## Low-poly neutral wooden bridge buildable over water or land (ownerless).
## Deck spans local X (2.2 m) with planks, cross-beams, piles reaching below
## the waterline and low rope rails; no team colors or gameplay state.
## Top plank surface sits at y = 0.1975 (0.16 + 0.075 / 2); land units stand on
## the shared gameplay deck height defined here.

## Deck walking surface height above the building anchor (top plank ~0.1975).
const DECK_SURFACE_Y: float = 0.2
## Small passable margin around the 1.1 m wide deck so a unit body fits and
## routing cells do not clip the rotated bridge corners.
const DECK_WALK_MARGIN: float = 0.2


static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "WoodenBridgeModel"
	# Deck planks across the walkway (span X, walk direction Z).
	for index: int in range(6):
		var x: float = -0.9 + 0.36 * float(index)
		PlaceholderPalette.box(root, &"plank_light" if index % 2 == 0 else &"plank", Vector3(0.32, 0.075, 1.0), Vector3(x, 0.16, 0.0), Vector3.ZERO, "Plank_%02d" % index)
	# Longitudinal stringers under the deck.
	for z_side: float in [-0.34, 0.0, 0.34]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(2.15, 0.12, 0.11), Vector3(0.0, 0.065, z_side), Vector3.ZERO, "Stringer")
	# Support piles descending below the waterline at both ends.
	for x_side: float in [-0.86, 0.0, 0.86]:
		for z_side: float in [-0.42, 0.42]:
			PlaceholderPalette.cylinder(root, &"wood_dark", 0.075, 0.095, 0.78, Vector3(x_side, -0.22, z_side), Vector3.ZERO, 6, "Pile")
	# Low side rails with rope lashings (no owner banners/team colors).
	for z_side: float in [-0.47, 0.47]:
		for x_side: float in [-0.88, 0.0, 0.88]:
			PlaceholderPalette.cylinder(root, &"wood", 0.032, 0.038, 0.46, Vector3(x_side, 0.36, z_side), Vector3.ZERO, 5, "RailPost")
			PlaceholderPalette.sphere(root, &"rope", 0.04, 0.08, Vector3(x_side, 0.58, z_side), Vector3.ZERO, 5, 2, "RailCap")
		PlaceholderPalette.box(root, &"wood_light", Vector3(1.95, 0.055, 0.055), Vector3(0.0, 0.53, z_side), Vector3.ZERO, "HandRail")
		PlaceholderPalette.box(root, &"rope", Vector3(1.86, 0.028, 0.03), Vector3(0.0, 0.41, z_side), Vector3.ZERO, "RopeLine")
	# End kerbs make the pier readable from the RTS camera.
	for x_side: float in [-1.04, 1.04]:
		PlaceholderPalette.box(root, &"wood", Vector3(0.12, 0.14, 1.02), Vector3(x_side, 0.13, 0.0), Vector3.ZERO, "EndBeam")
	return root
