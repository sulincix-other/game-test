class_name MapForestDensity
extends RefCounted
## Deterministic seeded 2D Perlin-noise fBm macro forest density field.
##
## Shapes organic forest regions for [MapTreeLayout]: higher values mark dense
## woodland cores (smaller Poisson spacing), values near the biome threshold
## mark soft edges where eligibility/probability falls off smoothly. Combines
## map-seeded fBm, forest-zone boosts (home woodlines, wild woodlands), biome
## identity (desert sparser, forest/swamp denser), spawn-clearing and central
## plain suppression. Map coordinates are normalized by a map-size-scaled
## feature wavelength so density stays comparable across presets.

const OCTAVES: int = 4
const LACUNARITY: float = 2.0
const GAIN: float = 0.5
const FEATURE_MIN: float = 26.0
const FEATURE_FRACTION: float = 0.55
const EDGE_BAND: float = 0.075
const INTERIOR_SPAN: float = 0.16
const GRID_STEP_MIN: float = 2.2
const GRID_STEP_MAX: float = 3.6
const VISUAL_SEED_TEXT: String = "zurna.forest.coherent.v1"

const BIOME_THRESHOLD: Dictionary = {
	&"meadow": 0.55, &"forest": 0.515, &"swamp": 0.498, &"desert": 0.588,
}
const BIOME_ZONE_BOOST: Dictionary = {
	&"meadow": 0.26, &"forest": 0.30, &"swamp": 0.32, &"desert": 0.19,
}
const BIOME_EDGE_SPAN: Dictionary = {
	&"meadow": 0.16, &"forest": 0.17, &"swamp": 0.17, &"desert": 0.13,
}
const GRADIENTS: Array[Vector2] = [
	Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0),
	Vector2(0.70710678, 0.70710678), Vector2(-0.70710678, 0.70710678),
	Vector2(0.70710678, -0.70710678), Vector2(-0.70710678, -0.70710678),
]

static var _visual_perm: PackedInt32Array = PackedInt32Array()


## Precomputed bilinearly sampled density grid for one map layout.
class DensityField:
	extends RefCounted
	var origin: Vector2 = Vector2.ZERO
	var step: float = 3.0
	var cols: int = 0
	var rows: int = 0
	var feature: float = 32.0
	var threshold: float = 0.55
	var interior_span: float = 0.16
	var edge_band: float = 0.075
	var noise_grid: PackedFloat32Array = PackedFloat32Array()
	var density_grid: PackedFloat32Array = PackedFloat32Array()

	func _sample_grid(grid: PackedFloat32Array, point: Vector2) -> float:
		var fx: float = (point.x - origin.x) / step
		var fy: float = (point.y - origin.y) / step
		var x0: int = clampi(int(floor(fx)), 0, cols - 1)
		var y0: int = clampi(int(floor(fy)), 0, rows - 1)
		var x1: int = mini(x0 + 1, cols - 1)
		var y1: int = mini(y0 + 1, rows - 1)
		var tx: float = clampf(fx - float(x0), 0.0, 1.0)
		var ty: float = clampf(fy - float(y0), 0.0, 1.0)
		var v00: float = grid[y0 * cols + x0]
		var v10: float = grid[y0 * cols + x1]
		var v01: float = grid[y1 * cols + x0]
		var v11: float = grid[y1 * cols + x1]
		return lerpf(lerpf(v00, v10, tx), lerpf(v01, v11, tx), ty)

	## Raw Perlin fBm value in [0, 1] at [param point].
	func sample_noise(point: Vector2) -> float:
		return _sample_grid(noise_grid, point)

	## Combined macro density (noise + zone boosts - clearing suppression).
	func sample_density(point: Vector2) -> float:
		return _sample_grid(density_grid, point)

	## Smooth 0..1 eligibility ramp: 0 below threshold-band, 1 above +band.
	func edge_probability(point: Vector2) -> float:
		var value: float = sample_density(point)
		return smoothstep(threshold - edge_band, threshold + edge_band, value)

	## Inverse-density occupancy weight: 1 in dense interior, 0 at soft edge.
	func interior_factor(point: Vector2) -> float:
		var value: float = sample_density(point)
		return smoothstep(threshold - edge_band, threshold + interior_span, value)

	## True when [param point] lies at or above the sparse macro threshold.
	func is_eligible(point: Vector2) -> bool:
		return sample_density(point) >= threshold - edge_band


## Builds the density field for [param definition] and [param zones].
static func build_field(definition: MapDefinition, zones: Array[Dictionary]) -> DensityField:
	var field := DensityField.new()
	var bounds: Rect2 = definition.playable_bounds
	var short_side: float = minf(bounds.size.x, bounds.size.y)
	field.feature = maxf(FEATURE_MIN, short_side * FEATURE_FRACTION)
	field.step = clampf(short_side / 44.0, GRID_STEP_MIN, GRID_STEP_MAX)
	field.origin = bounds.position
	field.cols = maxi(1, int(ceil(bounds.size.x / field.step)) + 1)
	field.rows = maxi(1, int(ceil(bounds.size.y / field.step)) + 1)
	var biome: StringName = MapBiomeProfile.normalize_biome(definition.biome)
	field.threshold = float(BIOME_THRESHOLD.get(biome, 0.55))
	field.interior_span = float(BIOME_EDGE_SPAN.get(biome, 0.16))
	var boost_scale: float = float(BIOME_ZONE_BOOST.get(biome, 0.26))
	var perm: PackedInt32Array = _build_perm(hash([
		"bannerfall.forest_density.v1", definition.terrain_seed, definition.map_size_id,
		definition.map_type_id, definition.biome, definition.spawn_points,
	]))
	var count: int = field.cols * field.rows
	var noise_vals := PackedFloat32Array()
	noise_vals.resize(count)
	var density_vals := PackedFloat32Array()
	density_vals.resize(count)
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var spawn_count: int = definition.get_spawn_count()
	var spawns: Array[Vector2] = []
	var clears: Array[float] = []
	for spawn_index: int in range(spawn_count):
		var spawn: Vector2 = definition.get_spawn_xz(spawn_index)
		spawns.append(spawn)
		clears.append(MapBiomeProfile.effective_clearing_radius(definition, spawn))
	var island_plain: bool = String(definition.map_type_id) == "island"
	var fscale: float = 1.0 / field.feature
	for row: int in range(field.rows):
		var z: float = field.origin.y + float(row) * field.step
		for col: int in range(field.cols):
			var x: float = field.origin.x + float(col) * field.step
			var raw: float = fbm_seeded(perm, x * fscale + 17.3, z * fscale - 9.1, OCTAVES)
			noise_vals[row * field.cols + col] = raw
			var point := Vector2(x, z)
			var density: float = raw
			for zone: Dictionary in zones:
				var zone_center: Vector2 = zone["center"] as Vector2
				var radius: float = maxf(float(zone.get("radius", 5.0)), 1.0)
				var distance: float = point.distance_to(zone_center)
				var outer: float = radius + 3.2
				var inner: float = radius * 0.45
				if distance < outer:
					var t: float = clampf((outer - distance) / maxf(outer - inner, 0.5), 0.0, 1.0)
					density += boost_scale * t * t * (3.0 - 2.0 * t)
			for spawn_index2: int in range(spawn_count):
				var spawn_distance: float = point.distance_to(spawns[spawn_index2])
				var cut: float = clears[spawn_index2] + 2.5
				if spawn_distance < cut:
					var st: float = clampf(1.0 - spawn_distance / maxf(cut, 0.5), 0.0, 1.0)
					density -= 0.30 * st * st * (3.0 - 2.0 * st)
			# Soft suppression toward the central plain on land maps (island
			# central plain is a hard mask in the layout).
			if not island_plain and plain_radius > 0.0:
				var cd: float = point.distance_to(center)
				if cd < plain_radius + 3.0:
					var pt: float = clampf(1.0 - cd / maxf(plain_radius + 3.0, 0.5), 0.0, 1.0)
					density -= 0.24 * pt * pt * (3.0 - 2.0 * pt)
			density_vals[row * field.cols + col] = clampf(density, 0.0, 1.0)
	field.noise_grid = noise_vals
	field.density_grid = density_vals
	return field


## Adaptive Poisson minimum spacing for a tree at [param point]: dense interior
## woodland uses [param r_dense], soft low-density edges fall off up to
## [param r_edge] with a small deterministic Perlin wobble.
static func tree_radius(field: DensityField, point: Vector2, r_dense: float, r_edge: float) -> float:
	var interior: float = field.interior_factor(point)
	var radius: float = lerpf(r_edge, r_dense, interior)
	var wobble: float = (field.sample_noise(point) - 0.5) * 0.22
	return clampf(radius + wobble, r_dense, r_edge)


# --- Seeded Perlin fBm -------------------------------------------------------

static func _build_perm(seed_value: int) -> PackedInt32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var base := PackedInt32Array()
	base.resize(256)
	for index: int in range(256):
		base[index] = index
	for index2: int in range(255, 0, -1):
		var swap_index: int = rng.randi_range(0, index2)
		var temp: int = base[index2]
		base[index2] = base[swap_index]
		base[swap_index] = temp
	var perm := PackedInt32Array()
	perm.resize(512)
	for index3: int in range(512):
		perm[index3] = base[index3 & 255]
	return perm


static func _fade(t: float) -> float:
	return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)


static func _grad_dot(hash_value: int, x: float, y: float) -> float:
	var gradient: Vector2 = GRADIENTS[hash_value & 7]
	return gradient.x * x + gradient.y * y


## Single-octave 2D Perlin noise normalized to [0, 1].
static func perlin2(perm: PackedInt32Array, x: float, y: float) -> float:
	var xi: int = int(floor(x))
	var yi: int = int(floor(y))
	var xf: float = x - float(xi)
	var yf: float = y - float(yi)
	var xi_wrap: int = xi & 255
	var yi_wrap: int = yi & 255
	var u: float = _fade(xf)
	var v: float = _fade(yf)
	var aa: int = perm[perm[xi_wrap] + yi_wrap]
	var ab: int = perm[perm[xi_wrap] + yi_wrap + 1]
	var ba: int = perm[perm[xi_wrap + 1] + yi_wrap]
	var bb: int = perm[perm[xi_wrap + 1] + yi_wrap + 1]
	var x1: float = lerpf(_grad_dot(aa, xf, yf), _grad_dot(ba, xf - 1.0, yf), u)
	var x2: float = lerpf(_grad_dot(ab, xf, yf - 1.0), _grad_dot(bb, xf - 1.0, yf - 1.0), u)
	var raw: float = lerpf(x1, x2, v) * 1.41421356
	return clampf(0.5 + 0.5 * raw, 0.0, 1.0)


## Multi-octave fBm normalized to [0, 1].
static func fbm_seeded(perm: PackedInt32Array, x: float, y: float, octaves: int = OCTAVES) -> float:
	var total: float = 0.0
	var amplitude: float = 1.0
	var weight: float = 0.0
	var frequency: float = 1.0
	for octave: int in range(maxi(octaves, 1)):
		total += perlin2(perm, x * frequency + float(octave) * 13.7, y * frequency - float(octave) * 7.9) * amplitude
		weight += amplitude
		amplitude *= GAIN
		frequency *= LACUNARITY
	return clampf(total / maxf(weight, 0.0001), 0.0, 1.0)


## World-space coherent Perlin value [0, 1] with a fixed project seed, used for
## deterministic presentation variation (tree scale) independent of the map
## seed so local entities, layout metadata and network views agree.
static func visual_value(x: float, y: float) -> float:
	if _visual_perm.is_empty():
		_visual_perm = _build_perm(hash(VISUAL_SEED_TEXT))
	return fbm_seeded(_visual_perm, x, y, 3)


static func biome_threshold(biome: StringName) -> float:
	return float(BIOME_THRESHOLD.get(MapBiomeProfile.normalize_biome(biome), 0.55))
