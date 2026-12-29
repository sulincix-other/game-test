extends RefCounted
## Deterministic 2D (XZ) KD-tree for nearest-point-distance queries in AI
## threat evaluation. Replaces O(enemy * own) planar scans in large battles
## with O((own + enemy) log own) queries while preserving exact distances.

var _x: PackedFloat64Array = PackedFloat64Array()
var _z: PackedFloat64Array = PackedFloat64Array()
var _left: PackedInt32Array = PackedInt32Array()
var _right: PackedInt32Array = PackedInt32Array()
var _axis: PackedByteArray = PackedByteArray()
var _min_x: PackedFloat64Array = PackedFloat64Array()
var _max_x: PackedFloat64Array = PackedFloat64Array()
var _min_z: PackedFloat64Array = PackedFloat64Array()
var _max_z: PackedFloat64Array = PackedFloat64Array()
var _orig: PackedInt32Array = PackedInt32Array()
var _root: int = -1
var _stack: Array[int] = []
const _SHUFFLE_SEED: int = 0x5EED


func build(positions: PackedVector3Array) -> void:
	_x.clear()
	_z.clear()
	_left.clear()
	_right.clear()
	_axis.clear()
	_min_x.clear()
	_max_x.clear()
	_min_z.clear()
	_max_z.clear()
	_orig.clear()
	_root = -1
	var count: int = positions.size()
	if count <= 0:
		return
	# Deterministic shuffle keeps alternating-axis insertion balanced even when
	# callers supply points in row/column order.
	var order: Array[int] = []
	order.resize(count)
	for index: int in range(count):
		order[index] = index
	var rng := RandomNumberGenerator.new()
	rng.seed = _SHUFFLE_SEED
	for index: int in range(count - 1, 0, -1):
		var swap_index: int = rng.randi_range(0, index)
		var hold: int = order[index]
		order[index] = order[swap_index]
		order[swap_index] = hold
	for order_index: int in range(count):
		var point: Vector3 = positions[order[order_index]]
		var node: int = _x.size()
		_x.append(point.x)
		_z.append(point.z)
		_left.append(-1)
		_right.append(-1)
		_axis.append(0)
		_min_x.append(point.x)
		_max_x.append(point.x)
		_min_z.append(point.z)
		_max_z.append(point.z)
		_orig.append(order[order_index])
		if _root < 0:
			_root = node
			continue
		var current: int = _root
		var depth: int = 0
		while true:
			if point.x < _min_x[current]: _min_x[current] = point.x
			elif point.x > _max_x[current]: _max_x[current] = point.x
			if point.z < _min_z[current]: _min_z[current] = point.z
			elif point.z > _max_z[current]: _max_z[current] = point.z
			var axis: int = depth & 1
			_axis[current] = axis
			var go_left: bool
			if axis == 0:
				go_left = point.x < _x[current]
			else:
				go_left = point.z < _z[current]
			if go_left:
				var left_child: int = _left[current]
				if left_child < 0:
					_left[current] = node
					break
				current = left_child
			else:
				var right_child: int = _right[current]
				if right_child < 0:
					_right[current] = node
					break
				current = right_child
			depth += 1


## Squared XZ distance from ([param qx], [param qz]) to the nearest indexed
## point (INF when the index is empty).
func nearest_distance_sq(qx: float, qz: float) -> float:
	if _root < 0:
		return INF
	_stack.clear()
	_stack.append(_root)
	var best_sq: float = INF
	while not _stack.is_empty():
		var node: int = _stack.pop_back()
		var bx: float = qx
		var min_x_value: float = _min_x[node]
		if bx < min_x_value:
			bx = min_x_value
		else:
			var max_x_value: float = _max_x[node]
			if bx > max_x_value:
				bx = max_x_value
		var bz: float = qz
		var min_z_value: float = _min_z[node]
		if bz < min_z_value:
			bz = min_z_value
		else:
			var max_z_value: float = _max_z[node]
			if bz > max_z_value:
				bz = max_z_value
		var bound_dx: float = qx - bx
		var bound_dz: float = qz - bz
		if bound_dx * bound_dx + bound_dz * bound_dz >= best_sq:
			continue
		var dx: float = qx - _x[node]
		var dz: float = qz - _z[node]
		var dsq: float = dx * dx + dz * dz
		if dsq < best_sq:
			best_sq = dsq
		var axis: int = _axis[node]
		var left_child: int = _left[node]
		var right_child: int = _right[node]
		var near_child: int
		var far_child: int
		if axis == 0:
			near_child = left_child if dx < 0.0 else right_child
			far_child = right_child if dx < 0.0 else left_child
		else:
			near_child = left_child if dz < 0.0 else right_child
			far_child = right_child if dz < 0.0 else left_child
		if far_child >= 0:
			_stack.append(far_child)
		if near_child >= 0:
			_stack.append(near_child)
	return best_sq


## Original index of the nearest indexed point (-1 when empty). Equal-distance
## ties prefer the lower original index (matches ordered full scans).
func nearest_index(qx: float, qz: float) -> int:
	if _root < 0:
		return -1
	_stack.clear()
	_stack.append(_root)
	var best_sq: float = INF
	var best_index: int = -1
	while not _stack.is_empty():
		var node: int = _stack.pop_back()
		var bx: float = qx
		var min_x_value: float = _min_x[node]
		if bx < min_x_value:
			bx = min_x_value
		else:
			var max_x_value: float = _max_x[node]
			if bx > max_x_value:
				bx = max_x_value
		var bz: float = qz
		var min_z_value: float = _min_z[node]
		if bz < min_z_value:
			bz = min_z_value
		else:
			var max_z_value: float = _max_z[node]
			if bz > max_z_value:
				bz = max_z_value
		var bound_dx: float = qx - bx
		var bound_dz: float = qz - bz
		if bound_dx * bound_dx + bound_dz * bound_dz > best_sq:
			continue
		var dx: float = qx - _x[node]
		var dz: float = qz - _z[node]
		var dsq: float = dx * dx + dz * dz
		var orig: int = _orig[node]
		if dsq < best_sq or (dsq == best_sq and (best_index < 0 or orig < best_index)):
			best_sq = dsq
			best_index = orig
		var axis: int = _axis[node]
		var left_child: int = _left[node]
		var right_child: int = _right[node]
		var near_child: int
		var far_child: int
		if axis == 0:
			near_child = left_child if dx < 0.0 else right_child
			far_child = right_child if dx < 0.0 else left_child
		else:
			near_child = left_child if dz < 0.0 else right_child
			far_child = right_child if dz < 0.0 else left_child
		if far_child >= 0:
			_stack.append(far_child)
		if near_child >= 0:
			_stack.append(near_child)
	return best_index
