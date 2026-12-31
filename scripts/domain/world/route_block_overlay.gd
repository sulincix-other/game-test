class_name RouteBlockOverlay
extends RefCounted
## Cell-index overlay caches for [RouteBlockMask] OBB / bridge / ditch layers.
##
## Rebuilding the full-grid byte arrays per blocker version is expensive when
## only natural obstacles change (tree felling). These helpers precompute the
## integer cell lists once per layer geometry so subsequent versions only copy
## the base grid and stamp the cached indices (exact same cells/flags).

const OBB_STRIDE: int = 8
const PASSABLE: int = 1
const BLOCKED: int = 2


static func build_obb_cache(mask: Variant, obb_flat: PackedFloat32Array) -> Dictionary:
	var active_cells := PackedInt32Array()
	var blocked_cells := PackedInt32Array()
	var buckets: Dictionary = {}
	var obb_count: int = obb_flat.size() / OBB_STRIDE
	var cols: int = mask._cols
	var rows: int = mask._rows
	var origin: Vector2 = mask._origin
	var cell_size: float = mask._cell_size
	var radius: float = mask._radius
	for i: int in range(obb_count):
		var base: int = i * OBB_STRIDE
		var cx: float = obb_flat[base]
		var cz: float = obb_flat[base + 1]
		var ext_x: float = obb_flat[base + 6]
		var ext_z: float = obb_flat[base + 7]
		var b: Vector4i = mask._spatial_cell_range(
			cx - ext_x - radius, cz - ext_z - radius,
			cx + ext_x + radius, cz + ext_z + radius
		)
		for cz_i: int in range(b.y, b.w + 1):
			for cx_i: int in range(b.x, b.z + 1):
				var key: int = mask._spatial_key(cx_i, cz_i)
				var bucket: Array = buckets.get(key, []) as Array
				if not buckets.has(key):
					buckets[key] = bucket
				bucket.append(i)
		var c0: int = maxi(0, floori((cx - ext_x - radius - origin.x) / cell_size))
		var c1: int = mini(cols - 1, floori((cx + ext_x + radius - origin.x) / cell_size))
		var r0: int = maxi(0, floori((cz - ext_z - radius - origin.y) / cell_size))
		var r1: int = mini(rows - 1, floori((cz + ext_z + radius - origin.y) / cell_size))
		if c0 > c1 or r0 > r1:
			continue
		var a0: int = maxi(0, c0 - 1)
		var a1: int = mini(cols - 1, c1 + 1)
		var ar0: int = maxi(0, r0 - 1)
		var ar1: int = mini(rows - 1, r1 + 1)
		for row: int in range(ar0, ar1 + 1):
			var row_base: int = row * cols
			for col: int in range(a0, a1 + 1):
				active_cells.append(row_base + col)
		for row: int in range(r0, r1 + 1):
			var z: float = mask._cell_center_z(row)
			var row_base2: int = row * cols
			for col: int in range(c0, c1 + 1):
				if mask._obb_overlaps_in(obb_flat, base, mask._cell_center_x(col), z, radius):
					blocked_cells.append(row_base2 + col)
	return {"active": active_cells, "blocked": blocked_cells, "buckets": buckets}


static func build_bridge_cache(
	mask: Variant, bridge_obbs: PackedFloat32Array
) -> Dictionary:
	var active_cells := PackedInt32Array()
	var carve_cells := PackedInt32Array()
	var buckets: Dictionary = {}
	var cols: int = mask._cols
	var rows: int = mask._rows
	var origin: Vector2 = mask._origin
	var cell_size: float = mask._cell_size
	var radius: float = mask._radius
	var bridge_count: int = bridge_obbs.size() / OBB_STRIDE
	for i: int in range(bridge_count):
		var base: int = i * OBB_STRIDE
		var bx: float = bridge_obbs[base]
		var bz: float = bridge_obbs[base + 1]
		var bext_x: float = bridge_obbs[base + 6]
		var bext_z: float = bridge_obbs[base + 7]
		var bb: Vector4i = mask._spatial_cell_range(
			bx - bext_x, bz - bext_z, bx + bext_x, bz + bext_z
		)
		for bcz: int in range(bb.y, bb.w + 1):
			for bcx: int in range(bb.x, bb.z + 1):
				var bkey: int = mask._spatial_key(bcx, bcz)
				var bbucket: Array = buckets.get(bkey, []) as Array
				if not buckets.has(bkey):
					buckets[bkey] = bbucket
				bbucket.append(i)
		var c0: int = maxi(0, floori((bx - bext_x - origin.x) / cell_size))
		var c1: int = mini(cols - 1, floori((bx + bext_x - origin.x) / cell_size))
		var r0: int = maxi(0, floori((bz - bext_z - origin.y) / cell_size))
		var r1: int = mini(rows - 1, floori((bz + bext_z - origin.y) / cell_size))
		for row: int in range(r0, r1 + 1):
			var row_base: int = row * cols
			var cz: float = mask._cell_center_z(row)
			for col: int in range(c0, c1 + 1):
				if mask._obb_overlaps_in(bridge_obbs, base, mask._cell_center_x(col), cz, radius):
					active_cells.append(row_base + col)
					carve_cells.append(row_base + col)
	return {"active": active_cells, "carve": carve_cells, "buckets": buckets}


static func build_ditch_cache(
	mask: Variant, ditch_obbs: PackedFloat32Array
) -> Dictionary:
	var active_cells := PackedInt32Array()
	var carve_cells := PackedInt32Array()
	var buckets: Dictionary = {}
	var cols: int = mask._cols
	var rows: int = mask._rows
	var origin: Vector2 = mask._origin
	var cell_size: float = mask._cell_size
	var ditch_count: int = ditch_obbs.size() / OBB_STRIDE
	for i: int in range(ditch_count):
		var dbase: int = i * OBB_STRIDE
		var dcx: float = ditch_obbs[dbase]
		var dcz: float = ditch_obbs[dbase + 1]
		var dext_x: float = ditch_obbs[dbase + 6]
		var dext_z: float = ditch_obbs[dbase + 7]
		var db: Vector4i = mask._spatial_cell_range(
			dcx - dext_x, dcz - dext_z, dcx + dext_x, dcz + dext_z
		)
		for dcz_i: int in range(db.y, db.w + 1):
			for dcx_i: int in range(db.x, db.z + 1):
				var dkey: int = mask._spatial_key(dcx_i, dcz_i)
				var dbucket: Array = buckets.get(dkey, []) as Array
				if not buckets.has(dkey):
					buckets[dkey] = dbucket
				dbucket.append(i)
		var dc0: int = maxi(0, floori((dcx - dext_x - origin.x) / cell_size))
		var dc1: int = mini(cols - 1, floori((dcx + dext_x - origin.x) / cell_size))
		var dr0: int = maxi(0, floori((dcz - dext_z - origin.y) / cell_size))
		var dr1: int = mini(rows - 1, floori((dcz + dext_z - origin.y) / cell_size))
		for drow: int in range(dr0, dr1 + 1):
			var drow_base: int = drow * cols
			var dcz_center: float = mask._cell_center_z(drow)
			for dcol: int in range(dc0, dc1 + 1):
				if mask._obb_overlaps_in(ditch_obbs, dbase, mask._cell_center_x(dcol), dcz_center, 0.0):
					active_cells.append(drow_base + dcol)
					carve_cells.append(drow_base + dcol)
	return {"active": active_cells, "carve": carve_cells, "buckets": buckets}
