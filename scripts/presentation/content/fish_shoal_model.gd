class_name FishShoalModel
extends RefCounted
## Procedural low-poly fish shoal resource model (`resource.fish`).
##
## Only the circling school of five realistic tapered fish is built — no water
## disc, ripples, splashes, lilies, reeds, pebbles or claim marker. Each fish
## uses [FishMeshBuilder] for a laterally compressed lofted body with dark back,
## bright flank and pale belly countershading, gill plate, lateral line, forked
## caudal fin, raked dorsal/anal/pelvic fins, paired pectoral fin pivots and
## inset glossy eyes.
##
## Animation pivots follow the convention consumed by [FishShoalAnimator]:
##   Fish0..Fish4 (root pivots with a `Tail` child each, optional pectoral pivots)
## Rest pose is grounded at y = 0 and stays inside a compact ~1.1 m shoal.
## The model's local y = 0 is the water surface plane in world space: in-world
## presentation shifts the visual root down by [constant SUBMERGE_DEPTH] so the
## whole school swims below the waterline at every animation phase.

const FISH_COUNT: int = 5
## Metres the visual root is lowered below the water surface for fish nodes.
## Keeps the highest animated fin below the surface while clearing the lakebed.
const SUBMERGE_DEPTH: float = 0.56
const SPECS: Array = [
	{
		"pos": Vector3(-0.42, 0.18, 0.27), "yaw": 122.0, "pitch": -2.0, "bank": 4.0, "length": 0.50,
		"colors": {
			"back": &"fish_blue", "flank": &"steel_light", "belly": &"cloth_white",
			"fin": &"cloth_navy", "fin_ray": &"steel_dark", "stripe": &"steel_blued",
			"iris": &"gold_bright", "pupil": &"steel_black", "gill": &"fish_blue",
		},
	},
	{
		"pos": Vector3(0.02, 0.30, 0.46), "yaw": 179.0, "pitch": 3.0, "bank": -4.0, "length": 0.54,
		"colors": {
			"back": &"steel_blued", "flank": &"steel_light", "belly": &"cloth_cream",
			"fin": &"steel_dark", "fin_ray": &"cloth_navy", "stripe": &"steel_blued",
			"iris": &"gold_bright", "pupil": &"soot", "gill": &"steel_blued",
		},
	},
	{
		"pos": Vector3(0.46, 0.24, 0.12), "yaw": -108.0, "pitch": -3.0, "bank": 5.0, "length": 0.52,
		"colors": {
			"back": &"cloth_navy", "flank": &"fish_blue", "belly": &"cloth_white",
			"fin": &"deep_teal", "fin_ray": &"cloth_navy", "stripe": &"steel_light",
			"iris": &"gold_bright", "pupil": &"soot", "gill": &"cloth_navy",
		},
	},
	{
		"pos": Vector3(0.36, 0.14, -0.34), "yaw": -48.0, "pitch": 2.0, "bank": -3.0, "length": 0.56,
		"colors": {
			"back": &"bronze", "flank": &"gold_bright", "belly": &"cloth_cream",
			"fin": &"gold_dark", "fin_ray": &"gold", "stripe": &"gold_dark",
			"iris": &"cloth_cream", "pupil": &"steel_black", "gill": &"gold_dark",
		},
	},
	{
		"pos": Vector3(-0.16, 0.22, -0.44), "yaw": 18.0, "pitch": -1.0, "bank": 3.0, "length": 0.44,
		"colors": {
			"back": &"deep_teal", "flank": &"steel_light", "belly": &"cloth_white",
			"fin": &"cloth_navy", "fin_ray": &"steel_dark", "stripe": &"steel_blued",
			"iris": &"gold_bright", "pupil": &"steel_black", "gill": &"deep_teal",
		},
	},
]


static func build() -> Node3D:
	var root := CharacterModelFactory._new_root("FishShoalResourceModel")
	for index: int in range(SPECS.size()):
		_build_fish(root, index, SPECS[index] as Dictionary)
	return root


## World-space offset applied by fish resource nodes / network views so the
## school sits fully beneath the water surface (node origin = water level).
static func get_submerge_offset() -> Vector3:
	return Vector3(0.0, -SUBMERGE_DEPTH, 0.0)


static func _build_fish(root: Node3D, index: int, spec: Dictionary) -> void:
	var fish := PlaceholderPalette.group(
		root, "Fish%d" % index,
		spec["pos"] as Vector3,
		Vector3(spec["bank"] as float, spec["yaw"] as float, spec["pitch"] as float)
	)
	FishMeshBuilder.build_fish(fish, float(spec["length"]), spec["colors"] as Dictionary)
