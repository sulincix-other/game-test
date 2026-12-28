class_name FishShoalModel
extends RefCounted
## Primitive-only fish shoal resource model (`resource.fish`).
##
## Only the circling school of five tapered fish is built — no water disc,
## ripples, splashes, lilies, reeds, pebbles or claim marker. Each fish has
## forked tails, dorsal and pectoral fins, pale bellies, back stripes and eyes.
## Animation pivots follow the convention consumed by [FishShoalAnimator]:
##   Fish0..Fish4 (root pivots with a `Tail` child each)
## Rest pose is grounded at y = 0 and stays inside a compact ~0.9 m shoal.

const FISH_COUNT: int = 5
const SPECS: Array = [
	{"pos": Vector3(-0.373, 0.24, 0.233), "yaw": 122.0, "pitch": 24.0, "bank": 8.0, "scale": 0.94,
		"body": &"fish_blue", "belly": &"cloth_cream", "stripe": &"steel_light", "fin": &"cloth_navy"},
	{"pos": Vector3(-0.015, 0.32, 0.420), "yaw": 178.0, "pitch": 36.0, "bank": -6.0, "scale": 1.04,
		"body": &"steel_light", "belly": &"cloth_white", "stripe": &"water_light", "fin": &"fish_blue"},
	{"pos": Vector3(0.409, 0.25, 0.133), "yaw": -108.0, "pitch": -20.0, "bank": -10.0, "scale": 0.90,
		"body": &"cloth_navy", "belly": &"water_light", "stripe": &"fish_blue", "fin": &"steel_light"},
	{"pos": Vector3(0.334, 0.13, -0.301), "yaw": -48.0, "pitch": -32.0, "bank": 12.0, "scale": 0.98,
		"body": &"gold_bright", "belly": &"cloth_cream", "stripe": &"gold", "fin": &"gold_dark"},
	{"pos": Vector3(-0.127, 0.18, -0.390), "yaw": 18.0, "pitch": 16.0, "bank": -5.0, "scale": 0.80,
		"body": &"water_light", "belly": &"cloth_white", "stripe": &"fish_blue", "fin": &"cloth_navy"},
]


static func build() -> Node3D:
	var root := CharacterModelFactory._new_root("FishShoalResourceModel")
	for index: int in range(SPECS.size()):
		_build_fish(root, index, SPECS[index] as Dictionary)
	return root


static func _build_fish(root: Node3D, index: int, spec: Dictionary) -> void:
	var fish := PlaceholderPalette.group(root, "Fish%d" % index,
		spec["pos"] as Vector3, Vector3(spec["bank"] as float, spec["yaw"] as float, spec["pitch"] as float))
	var scale_value: float = float(spec["scale"])
	fish.scale = Vector3(scale_value, scale_value, scale_value)
	var body_mat: StringName = spec["body"] as StringName
	var belly_mat: StringName = spec["belly"] as StringName
	var stripe_mat: StringName = spec["stripe"] as StringName
	var fin_mat: StringName = spec["fin"] as StringName
	# Tapered boat-shaped torso: main ellipsoid, forward head, pale belly bulge
	# and narrow tail peduncle (all along local +X = nose).
	PlaceholderPalette.sphere(fish, body_mat, 0.085, 0.38, Vector3(-0.02, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 9, 5, "Body")
	PlaceholderPalette.sphere(fish, body_mat, 0.082, 0.22, Vector3(0.105, 0.005, 0.0), Vector3(0.0, 0.0, 90.0), 8, 4, "Head")
	PlaceholderPalette.sphere(fish, belly_mat, 0.060, 0.26, Vector3(0.0, -0.045, 0.0), Vector3(0.0, 0.0, 90.0), 8, 4, "Belly")
	PlaceholderPalette.sphere(fish, stripe_mat, 0.042, 0.28, Vector3(-0.03, 0.062, 0.0), Vector3(0.0, 0.0, 90.0), 7, 3, "BackStripe")
	PlaceholderPalette.sphere(fish, body_mat, 0.045, 0.17, Vector3(-0.185, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 6, 3, "Peduncle")
	# Forked tail on its own pivot so the animator can flutter it around Y.
	var tail := PlaceholderPalette.group(fish, "Tail", Vector3(-0.195, 0.0, 0.0))
	PlaceholderPalette.prism(tail, fin_mat, Vector3(0.105, 0.175, 0.028), Vector3(-0.08, 0.058, 0.0), Vector3(0.0, 0.0, -124.0), 0.5, "TailUpper")
	PlaceholderPalette.prism(tail, fin_mat, Vector3(0.105, 0.175, 0.028), Vector3(-0.08, -0.058, 0.0), Vector3(0.0, 0.0, -56.0), 0.5, "TailLower")
	PlaceholderPalette.sphere(tail, fin_mat, 0.036, 0.085, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 5, 2, "TailBase")
	# Dorsal fin with a slight backward rake, plus paired pectoral side fins.
	PlaceholderPalette.prism(fish, fin_mat, Vector3(0.10, 0.14, 0.024), Vector3(-0.015, 0.13, 0.0), Vector3(0.0, 0.0, 20.0), 0.5, "DorsalFin")
	PlaceholderPalette.prism(fish, fin_mat, Vector3(0.060, 0.095, 0.016), Vector3(0.065, -0.030, 0.062), Vector3(40.0, 0.0, 122.0), 0.5, "PectoralFinR")
	PlaceholderPalette.prism(fish, fin_mat, Vector3(0.060, 0.095, 0.016), Vector3(0.065, -0.030, -0.062), Vector3(-40.0, 0.0, 122.0), 0.5, "PectoralFinL")
	# Paired white eyes with dark pupils and a small mouth notch at the nose.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(fish, &"cloth_white", 0.027, 0.054, Vector3(0.145, 0.035, side * 0.066), Vector3.ZERO, 6, 3, "Eye")
		PlaceholderPalette.sphere(fish, &"soot", 0.014, 0.028, Vector3(0.158, 0.035, side * 0.079), Vector3.ZERO, 5, 2, "Pupil")
	PlaceholderPalette.box(fish, &"soot", Vector3(0.022, 0.014, 0.055), Vector3(0.204, -0.028, 0.0), Vector3.ZERO, "Mouth")
