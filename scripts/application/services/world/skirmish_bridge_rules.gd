class_name SkirmishBridgeRules
extends RefCounted
## Flattened OBB/deck helpers shared by SkirmishWorldNavigation and
## SkirmishWorld for constructed wooden bridges. OBB stride 8 layout matches
## RouteBlockMask: cx, cz, hx, hz, cos, sin, extent_x, extent_z.

## Appends the rotated OBB of [param building] (grown by [param margin]) to
## [param flat].
static func append_building_obb(
	flat: PackedFloat32Array, building: BuildingEntity, margin: float = 0.0
) -> void:
	var footprint: Vector2 = (
		building.definition.footprint if building.definition != null else Vector2(2.2, 2.2)
	)
	var yaw: float = building.get_yaw()
	var angle: float = yaw if is_finite(yaw) else 0.0
	var c: float = cos(angle)
	var s: float = sin(angle)
	var half: Vector2 = Vector2(absf(footprint.x), absf(footprint.y)) * 0.5 + Vector2(margin, margin)
	var ac: float = absf(c)
	var as_: float = absf(s)
	flat.append(building.global_position.x)
	flat.append(building.global_position.z)
	flat.append(half.x)
	flat.append(half.y)
	flat.append(c)
	flat.append(s)
	flat.append(half.x * ac + half.y * as_)
	flat.append(half.x * as_ + half.y * ac)


## World Y of the walkable deck surface for the constructed bridge covering
## (x, z), or NAN when no deck OBB contains the point.
static func deck_y_at(
	deck_obbs: PackedFloat32Array, bridges: Array[BuildingEntity], x: float, z: float
) -> float:
	var total: int = deck_obbs.size()
	var index: int = 0
	for building: BuildingEntity in bridges:
		if index + 8 <= total and is_instance_valid(building):
			var cx: float = deck_obbs[index]
			var cz: float = deck_obbs[index + 1]
			var hx: float = deck_obbs[index + 2]
			var hz: float = deck_obbs[index + 3]
			var c: float = deck_obbs[index + 4]
			var s: float = deck_obbs[index + 5]
			var dx: float = x - cx
			var dz: float = z - cz
			var lx: float = dx * c - dz * s
			var lz: float = dx * s + dz * c
			if absf(lx) <= hx and absf(lz) <= hz:
				return building.global_position.y + WoodenBridgeModel.DECK_SURFACE_Y
		index += 8
	return NAN
