class_name TerrainNoiseLut
extends RefCounted
## Deterministic FastNoiseLite noise textures for the biome ground shader.
##
## Generates two small RGBA8 look-up textures per terrain seed and caches them:
##   biome  (128x128): R macro zones, G biome patches, B rocky ridges, A humidity
##   detail (64x64): R grain, G trail warp, B clumps, A fine speckle
## The fragment shader samples these textures (no per-pixel loops) so terrain
## colour transitions stay stable, cheap and Compatibility/WebGL safe.
## Pure data generation: no scene-tree, physics or gameplay state.

const BIOME_SIZE: int = 128
const DETAIL_SIZE: int = 64
const CACHE_LIMIT: int = 4

static var _cache: Dictionary = {}
static var _order: Array[int] = []


## Returns {"biome": Texture2D, "detail": Texture2D} for [param seed_value].
## Textures are generated once per seed and reused across rebuilds/rematches.
static func get_textures(seed_value: int) -> Dictionary:
	if _cache.has(seed_value):
		return _cache[seed_value] as Dictionary
	var biome_image: Image = _build_biome_image(seed_value)
	var detail_image: Image = _build_detail_image(seed_value)
	var textures: Dictionary = {
		"biome": ImageTexture.create_from_image(biome_image),
		"detail": ImageTexture.create_from_image(detail_image),
	}
	_cache[seed_value] = textures
	_order.append(seed_value)
	while _order.size() > CACHE_LIMIT:
		var oldest: int = _order.pop_front()
		_cache.erase(oldest)
	return textures


static func get_biome_texture(seed_value: int) -> Texture2D:
	return get_textures(seed_value).get("biome") as Texture2D


static func get_detail_texture(seed_value: int) -> Texture2D:
	return get_textures(seed_value).get("detail") as Texture2D


static func clear_cache() -> void:
	_cache.clear()
	_order.clear()


static func _build_biome_image(seed_value: int) -> Image:
	var macro: FastNoiseLite = _make_noise(
		seed_value * 31 + 101, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.012, 3, 0.5, false
	)
	var patches: FastNoiseLite = _make_noise(
		seed_value * 31 + 211, FastNoiseLite.TYPE_PERLIN, 0.022, 4, 0.55, true
	)
	var ridges: FastNoiseLite = _make_noise(
		seed_value * 31 + 307, FastNoiseLite.TYPE_SIMPLEX, 0.034, 3, 0.5, false
	)
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var humidity: FastNoiseLite = _make_noise(
		seed_value * 31 + 401, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.016, 3, 0.5, true
	)
	return _fill_image(BIOME_SIZE, [macro, patches, ridges, humidity], [1.0, 1.1, 1.15, 1.05])


static func _build_detail_image(seed_value: int) -> Image:
	var grain: FastNoiseLite = _make_noise(
		seed_value * 31 + 503, FastNoiseLite.TYPE_SIMPLEX, 0.085, 2, 0.5, false
	)
	var warp: FastNoiseLite = _make_noise(
		seed_value * 31 + 601, FastNoiseLite.TYPE_PERLIN, 0.045, 2, 0.5, true
	)
	var clumps: FastNoiseLite = _make_noise(
		seed_value * 31 + 701, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.060, 3, 0.55, false
	)
	clumps.fractal_type = FastNoiseLite.FRACTAL_PING_PONG
	var speckle: FastNoiseLite = _make_noise(
		seed_value * 31 + 809, FastNoiseLite.TYPE_VALUE, 0.140, 2, 0.5, false
	)
	return _fill_image(DETAIL_SIZE, [grain, warp, clumps, speckle], [1.6, 1.25, 1.7, 1.9])


static func _make_noise(seed_value: int, noise_type: int, frequency: float, octaves: int, gain: float, warp: bool) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = noise_type as FastNoiseLite.NoiseType
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.fractal_gain = gain
	noise.fractal_lacunarity = 2.0
	if warp:
		noise.domain_warp_enabled = true
		noise.domain_warp_amplitude = 28.0
		noise.domain_warp_frequency = 0.018
		noise.domain_warp_fractal_octaves = 2
	return noise


static func _fill_image(size: int, noises: Array[FastNoiseLite], contrasts: Array[float]) -> Image:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var channels: Array[PackedFloat32Array] = []
	for channel: int in range(4):
		var noise: FastNoiseLite = noises[channel]
		var contrast: float = float(contrasts[channel])
		var values := PackedFloat32Array()
		values.resize(size * size)
		var lo: float = INF
		var hi: float = -INF
		for y: int in range(size):
			for x: int in range(size):
				var v: float = noise.get_noise_2d(float(x), float(y)) * contrast
				values[y * size + x] = v
				lo = minf(lo, v)
				hi = maxf(hi, v)
		# Normalise each channel to 0..1 so shader thresholds stay predictable.
		var span: float = maxf(hi - lo, 0.0001)
		for i: int in range(values.size()):
			values[i] = (values[i] - lo) / span
		channels.append(values)
	for y: int in range(size):
		var row: int = y * size
		for x: int in range(size):
			var index: int = row + x
			image.set_pixel(x, y, Color(
				channels[0][index], channels[1][index], channels[2][index], channels[3][index]
			))
	return image
