extends RefCounted
## Chunk-indexed eviction helpers and reachable-destination resolution for
## [SkirmishWorldNavigation]. Extracted to keep the navigation facade inside
## the script size budget; behavior and cache keys stay identical.

static func clear_generic_route_cache(
	cache: Dictionary, chunk_index: Dictionary, key_chunks: Dictionary
) -> void:
	cache.clear()
	chunk_index.clear()
	key_chunks.clear()


static func clear_reachable_cache(
	cache: Dictionary, chunk_index: Dictionary, key_chunks: Dictionary
) -> void:
	cache.clear()
	chunk_index.clear()
	key_chunks.clear()


static func chunk_range(rect: Rect2) -> Vector4i:
	var inv: float = 1.0 / SkirmishMoveRouteCache.CHUNK_SIZE
	return Vector4i(
		floori(rect.position.x * inv), floori(rect.position.y * inv),
		floori(rect.end.x * inv), floori(rect.end.y * inv)
	)


static func chunk_candidates(chunk_index: Dictionary, rect: Rect2) -> Dictionary:
	var candidates: Dictionary = {}
	if chunk_index.is_empty() or not rect.has_area():
		return candidates
	var bounds: Vector4i = chunk_range(rect)
	for cz: int in range(bounds.y, bounds.w + 1):
		for cx: int in range(bounds.x, bounds.z + 1):
			var slot: Variant = chunk_index.get(Vector2i(cx, cz))
			if slot is Dictionary:
				for raw_key: Variant in (slot as Dictionary).keys():
					candidates[raw_key] = true
	return candidates


static func register_chunk_key(
	chunk_index: Dictionary, key_chunks: Dictionary, cache_key: Variant,
	chunks: Array[Vector2i]
) -> void:
	unregister_chunk_key(chunk_index, key_chunks, cache_key)
	key_chunks[cache_key] = chunks
	for chunk: Vector2i in chunks:
		var slot: Variant = chunk_index.get(chunk)
		if not (slot is Dictionary):
			slot = {}
			chunk_index[chunk] = slot
		(slot as Dictionary)[cache_key] = true


static func unregister_chunk_key(
	chunk_index: Dictionary, key_chunks: Dictionary, cache_key: Variant
) -> void:
	var raw_chunks: Variant = key_chunks.get(cache_key)
	if raw_chunks is Array:
		for chunk: Vector2i in raw_chunks as Array[Vector2i]:
			var slot: Variant = chunk_index.get(chunk)
			if slot is Dictionary:
				(slot as Dictionary).erase(cache_key)
				if (slot as Dictionary).is_empty():
					chunk_index.erase(chunk)
	key_chunks.erase(cache_key)


## Evicts cached destination resolutions whose requested or resolved point lies
## inside (or within unit-radius clearance of) [param rect]. Resolutions far
## from a localized blocking change stay valid.
static func filter_reachable_cache_rect(
	cache: Dictionary, chunk_index: Dictionary, key_chunks: Dictionary, rect: Rect2
) -> void:
	if cache.is_empty():
		return
	var padded: Rect2 = rect.grow(SkirmishWorld.UNIT_BODY_RADIUS + 4.0)
	var doomed: Array = []
	for raw_key: Variant in chunk_candidates(chunk_index, padded).keys():
		var key: Vector4i = raw_key as Vector4i
		if not cache.has(key):
			continue
		var desired := Vector2(float(key.x), float(key.y)) / 1000.0
		var raw_resolved: Variant = cache[key]
		var resolved: Vector2 = desired
		if raw_resolved is Vector3:
			var resolved3: Vector3 = raw_resolved as Vector3
			resolved = Vector2(resolved3.x, resolved3.z)
		if padded.has_point(desired) or padded.has_point(resolved):
			doomed.append(key)
	for key2: Variant in doomed:
		cache.erase(key2)
		unregister_chunk_key(chunk_index, key_chunks, key2)


## Evicts generic cached paths crossing [param rect], keeping far ones warm.
static func filter_path_cache_rect(
	cache: Dictionary, chunk_index: Dictionary, key_chunks: Dictionary, rect: Rect2
) -> void:
	if cache.is_empty():
		return
	var doomed: Array = []
	for raw_key: Variant in chunk_candidates(chunk_index, rect).keys():
		if not cache.has(raw_key):
			continue
		var key: Vector4i = raw_key as Vector4i
		var from := Vector2(float(key.x), float(key.y)) / 4.0
		var to := Vector2(float(key.z), float(key.w)) / 4.0
		var raw_path: Variant = cache[raw_key]
		if raw_path is Array and SkirmishMoveRouteCache.path_hits_rect(
			from, to, raw_path as Array, rect
		):
			doomed.append(raw_key)
	for key2: Variant in doomed:
		cache.erase(key2)
		unregister_chunk_key(chunk_index, key_chunks, key2)


## Resolves [param desired_xz] to the nearest reachable point for a body of
## [param unit_radius] in [param domain]. Inside water/wall/building/natural
## obstacle/mountain/outside bounds is clamped by deterministic ring search
## (0.4 m steps) and, if still blocked, the planner's nearest passable cell.
static func resolve_reachable_destination(
	nav: SkirmishWorldNavigation,
	from_xz: Vector2,
	desired_xz: Vector2,
	unit_radius: float = SkirmishWorld.UNIT_BODY_RADIUS,
	domain: StringName = &"land"
) -> Vector3:
	var radius: float = maxf(unit_radius, 0.0)
	var desired: Vector2 = nav.clamp_xz_to_bounds(
		desired_xz, SkirmishWorld.MOVE_BOUNDS_INSET
	)
	var cache_key := Vector4i(
		roundi(desired.x * 1000.0), roundi(desired.y * 1000.0),
		roundi(radius * 1000.0), 0 if domain == &"land" else (1 if domain == &"naval" else 2)
	)
	var cache: Dictionary = nav._reachable_destination_cache
	var cached: Variant = cache.get(cache_key)
	if cached is Vector3:
		return cached as Vector3
	var resolved: Vector3 = Vector3(desired.x, 0.0, desired.y)
	if not nav._is_reachable_point(desired.x, desired.y, radius, domain):
		var found: bool = false
		for ring_index: int in range(1, 25):
			var ring_radius: float = float(ring_index) * 0.4
			var steps: int = 12
			for step: int in range(steps):
				var angle: float = TAU * float(step) / float(steps)
				var candidate := Vector2(
					desired.x + cos(angle) * ring_radius,
					desired.y + sin(angle) * ring_radius
				)
				if not nav._is_reachable_point(candidate.x, candidate.y, radius, domain):
					continue
				resolved = Vector3(candidate.x, 0.0, candidate.y)
				found = true
				break
			if found:
				break
		# Bounded grid fallback: nearest passable cell center to the desired point.
		if not found and nav._world.get_bounds().size.x > 0.0:
			var planner: RoutePlanner = nav._get_route_planner(radius, domain)
			var cell: Vector2i = planner.nearest_passable_cell(
				planner.world_to_cell(desired), 48
			)
			if cell.x >= 0:
				var cell_point: Vector2 = planner.cell_to_world(cell)
				if nav._is_reachable_point(cell_point.x, cell_point.y, radius, domain):
					resolved = Vector3(cell_point.x, 0.0, cell_point.y)
	if cache.size() >= 512:
		clear_reachable_cache(
			cache, nav._reachable_cache_chunks, nav._reachable_key_chunks
		)
	cache[cache_key] = resolved
	var desired_chunk := Vector2i(
		floori(desired.x / SkirmishMoveRouteCache.CHUNK_SIZE),
		floori(desired.y / SkirmishMoveRouteCache.CHUNK_SIZE)
	)
	var resolved_chunk := Vector2i(
		floori(resolved.x / SkirmishMoveRouteCache.CHUNK_SIZE),
		floori(resolved.z / SkirmishMoveRouteCache.CHUNK_SIZE)
	)
	var chunks: Array[Vector2i] = [desired_chunk]
	if resolved_chunk != desired_chunk:
		chunks.append(resolved_chunk)
	register_chunk_key(
		nav._reachable_cache_chunks, nav._reachable_key_chunks, cache_key, chunks
	)
	return resolved
