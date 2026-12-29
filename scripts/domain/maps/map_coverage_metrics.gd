class_name MapCoverageMetrics
extends RefCounted
## Deterministic coverage/density metrics and tree-aware passability audits
## shared by the map validator and the density wave report.

const TILE_SIZE: float = MapBiomeProfile.TILE_SIZE
const GAP_SAMPLE_DIVISOR: float = 44.0
const GAP_MIN_STEP: float = 3.0
const MIN_SPAWN_COMPONENT_TILES: int = 30
const MIN_RESOURCE_COMPONENT_TILES: int = 12


## Largest-empty-radius / node coverage metrics over dry land samples.
## `gap_max` = largest distance from any dry land sample to the nearest
## non-fish node; `gap_max_outer` excludes the central battle plain;
## `cover8`/`cover12` = fraction of dry land samples within 8 / 12 m of a node.
static func gap_metrics(definition: MapDefinition, layout: Array[Dictionary]) -> Dictionary:
	if definition == null or layout.is_empty():
		return {
			"gap_max": 0.0, "gap_max_outer": 0.0, "gap_mean": 0.0,
			"cover8": 0.0, "cover12": 0.0, "land_cells": 0, "step": 0.0,
		}
	var bounds: Rect2 = definition.playable_bounds
	var nodes: Array[Vector2] = []
	for entry: Dictionary in layout:
		if (entry["kind"] as StringName) != &"fish":
			nodes.append(entry["pos"] as Vector2)
	var step: float = maxf(GAP_MIN_STEP, maxf(bounds.size.x, bounds.size.y) / GAP_SAMPLE_DIVISOR)
	var cols: int = maxi(int(floor(bounds.size.x / step)), 1)
	var rows: int = maxi(int(floor(bounds.size.y / step)), 1)
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var land_cells: int = 0
	var cover8: int = 0
	var cover12: int = 0
	var gap_max: float = 0.0
	var gap_max_outer: float = 0.0
	var gap_sum: float = 0.0
	for row: int in range(rows):
		var z: float = bounds.position.y + (float(row) + 0.5) * step
		for col: int in range(cols):
			var x: float = bounds.position.x + (float(col) + 0.5) * step
			if TerrainShape.is_water(definition, x, z, 0.0):
				continue
			if TerrainShape.is_terrain_blocked(definition, x, z, 0.0):
				continue
			var point := Vector2(x, z)
			land_cells += 1
			var nearest: float = INF
			for node: Vector2 in nodes:
				var distance: float = point.distance_to(node)
				if distance < nearest:
					nearest = distance
			if nearest <= 8.0:
				cover8 += 1
			if nearest <= 12.0:
				cover12 += 1
			if nearest > gap_max:
				gap_max = nearest
			if point.distance_to(center) > plain_radius and nearest > gap_max_outer:
				gap_max_outer = nearest
			gap_sum += nearest
	var inv: float = 1.0 / float(maxi(land_cells, 1))
	return {
		"gap_max": gap_max,
		"gap_max_outer": gap_max_outer,
		"gap_mean": gap_sum * inv,
		"cover8": float(cover8) * inv,
		"cover12": float(cover12) * inv,
		"land_cells": land_cells,
		"step": step,
	}


## Dry-land tree-aware connectivity audit. Tile grid on the 1.1 m tree cell
## lattice: water/mountains/ridges and every tree/wood stack tile block
## movement. Land maps require every spawn, the central plain and every land
## resource node to stay in the spawn component; ocean maps require every
## spawn and land resource node to keep a viable free component (no sealed
## pocket) without weakening existing terrain connectivity/open-space rules.
static func tree_connectivity_errors(definition: MapDefinition, layout: Array[Dictionary]) -> PackedStringArray:
	var errors := PackedStringArray()
	if definition == null or layout.is_empty():
		return errors
	var bounds: Rect2 = definition.playable_bounds
	var usable: Rect2 = bounds.grow(-1.0)
	if usable.size.x <= TILE_SIZE or usable.size.y <= TILE_SIZE:
		return errors
	var lo: Vector2i = MapBiomeProfile.tile_cell(usable.position)
	var hi: Vector2i = MapBiomeProfile.tile_cell(usable.end)
	var cols: int = hi.x - lo.x + 1
	var rows: int = hi.y - lo.y + 1
	var blocked := PackedByteArray()
	blocked.resize(cols * rows)
	var terrain_only := PackedByteArray()
	terrain_only.resize(cols * rows)
	var occupied: Dictionary = {}
	for entry: Dictionary in layout:
		var kind: StringName = entry["kind"] as StringName
		if kind == &"tree" or kind == &"wood":
			occupied[MapBiomeProfile.tile_cell(entry["pos"] as Vector2)] = true
	for row: int in range(rows):
		var cell_z: int = lo.y + row
		for col: int in range(cols):
			var cell_x: int = lo.x + col
			var center: Vector2 = MapBiomeProfile.tile_center(Vector2i(cell_x, cell_z))
			var terrain_block: bool = _tile_terrain_blocked(definition, center)
			var idx: int = row * cols + col
			terrain_only[idx] = 1 if terrain_block else 0
			blocked[idx] = 1 if (terrain_block or occupied.has(Vector2i(cell_x, cell_z))) else 0
	var spawn_cells: Array[int] = []
	for spawn_index: int in range(definition.get_spawn_count()):
		var spawn: Vector2 = definition.get_spawn_xz(spawn_index)
		var cell: int = _nearest_free_tile(blocked, lo, cols, rows, spawn, 4)
		if cell < 0:
			errors.append("tree-connectivity: spawn %d has no free tile around it." % (spawn_index + 1))
			return errors
		spawn_cells.append(cell)
	var labels := PackedInt32Array()
	labels.resize(cols * rows)
	labels.fill(-1)
	var sizes := PackedInt32Array()
	var component_count: int = _label_components(blocked, cols, rows, labels, sizes)
	var terrain_labels := PackedInt32Array()
	terrain_labels.resize(cols * rows)
	terrain_labels.fill(-1)
	var terrain_sizes := PackedInt32Array()
	_label_components(terrain_only, cols, rows, terrain_labels, terrain_sizes)
	var main_label: int = labels[spawn_cells[0]]
	if definition.has_ocean():
		for spawn_index: int in range(spawn_cells.size()):
			var spawn_label: int = labels[spawn_cells[spawn_index]]
			if spawn_label < 0 or sizes[spawn_label] < MIN_SPAWN_COMPONENT_TILES:
				errors.append("tree-connectivity: spawn %d free component is sealed or too small." % (spawn_index + 1))
		for entry: Dictionary in layout:
			var kind2: StringName = entry["kind"] as StringName
			if kind2 == &"fish" or kind2 == &"tree" or kind2 == &"wood":
				continue
			var node_cell: int = _nearest_free_tile(blocked, lo, cols, rows, entry["pos"] as Vector2, 3)
			if node_cell < 0 or sizes[labels[node_cell]] < MIN_RESOURCE_COMPONENT_TILES:
				errors.append("tree-connectivity: %s node is sealed off from open land." % String(kind2))
				return errors
		return errors
	for spawn_index: int in range(1, spawn_cells.size()):
		if labels[spawn_cells[spawn_index]] != main_label:
			errors.append("tree-connectivity: spawn %d is sealed off from spawn 1 by trees/terrain." % (spawn_index + 1))
			return errors
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var center_cell: int = _nearest_free_tile(blocked, lo, cols, rows, center, 4)
	if center_cell < 0 or labels[center_cell] != main_label:
		errors.append("tree-connectivity: central plain is sealed off from the spawns.")
	var main_terrain: int = terrain_labels[spawn_cells[0]]
	if main_terrain >= 0 and main_label >= 0:
		var terrain_area: int = terrain_sizes[main_terrain]
		var tree_area: int = sizes[main_label]
		if float(tree_area) < float(terrain_area) * 0.55:
			errors.append("tree-connectivity: trees/terrain seal too much walkable land (%.0f%% remains)." % (100.0 * float(tree_area) / float(maxi(terrain_area, 1))))
	for entry2: Dictionary in layout:
		var kind3: StringName = entry2["kind"] as StringName
		if kind3 == &"fish" or kind3 == &"tree" or kind3 == &"wood":
			continue
		var cell3: int = _nearest_free_tile(blocked, lo, cols, rows, entry2["pos"] as Vector2, 3)
		if cell3 < 0 or labels[cell3] != main_label:
			errors.append("tree-connectivity: %s node is sealed off from the spawn network." % String(kind3))
			return errors
	return errors


static func _tile_terrain_blocked(definition: MapDefinition, center: Vector2) -> bool:
	if TerrainShape.is_ford(definition, center.x, center.y):
		return false
	if TerrainShape.is_water(definition, center.x, center.y, 0.0):
		return true
	if TerrainShape.is_terrain_blocked(definition, center.x, center.y, 0.0):
		return true
	for ridge: Vector2 in definition.ridge_centers:
		if center.distance_to(ridge) <= definition.ridge_radius * 0.5:
			return true
	return false


static func _nearest_free_tile(blocked: PackedByteArray, lo: Vector2i, cols: int, rows: int, point: Vector2, max_ring: int) -> int:
	var base: Vector2i = MapBiomeProfile.tile_cell(point)
	var base_col: int = clampi(base.x - lo.x, 0, cols - 1)
	var base_row: int = clampi(base.y - lo.y, 0, rows - 1)
	for radius: int in range(0, max_ring + 1):
		for row: int in range(maxi(base_row - radius, 0), mini(base_row + radius + 1, rows)):
			for col: int in range(maxi(base_col - radius, 0), mini(base_col + radius + 1, cols)):
				var idx: int = row * cols + col
				if blocked[idx] == 0:
					return idx
	return -1


static func _label_components(
	blocked: PackedByteArray, cols: int, rows: int, labels: PackedInt32Array, sizes: PackedInt32Array
) -> int:
	var count: int = 0
	var queue := PackedInt32Array()
	for start: int in range(blocked.size()):
		if blocked[start] != 0 or labels[start] != -1:
			continue
		var label: int = count
		count += 1
		var size: int = 0
		queue.clear()
		queue.append(start)
		labels[start] = label
		var head: int = 0
		while head < queue.size():
			var idx: int = queue[head]
			head += 1
			size += 1
			var col: int = idx % cols
			var row: int = idx / cols
			if col > 0:
				var left: int = idx - 1
				if blocked[left] == 0 and labels[left] == -1:
					labels[left] = label
					queue.append(left)
			if col < cols - 1:
				var right: int = idx + 1
				if blocked[right] == 0 and labels[right] == -1:
					labels[right] = label
					queue.append(right)
			if row > 0:
				var up: int = idx - cols
				if blocked[up] == 0 and labels[up] == -1:
					labels[up] = label
					queue.append(up)
			if row < rows - 1:
				var down: int = idx + cols
				if blocked[down] == 0 and labels[down] == -1:
					labels[down] = label
					queue.append(down)
		sizes.append(size)
	return count
