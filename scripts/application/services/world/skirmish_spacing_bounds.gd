class_name SkirmishSpacingBounds
extends RefCounted
## Post-spacing bounds of living land / all units tracked by
## [SkirmishUnitSpacing]. Kept as a small helper so the spacing runtime stays
## within the script-size budget without duplicating bounds bookkeeping.

var land_valid: bool = false
var land_min_x: float = 0.0
var land_max_x: float = 0.0
var land_min_z: float = 0.0
var land_max_z: float = 0.0
var all_valid: bool = false
var all_min_x: float = 0.0
var all_max_x: float = 0.0
var all_min_z: float = 0.0
var all_max_z: float = 0.0


func reset() -> void:
	land_valid = false
	all_valid = false


func write(
	is_land: bool, count: int, shared_bounds: bool,
	lminx: float, lmaxx: float, lminz: float, lmaxz: float,
	aminx: float, amaxx: float, aminz: float, amaxz: float
) -> void:
	if is_land and count > 0:
		land_valid = true
		land_min_x = lminx
		land_max_x = lmaxx
		land_min_z = lminz
		land_max_z = lmaxz
	if all_valid or count > 0:
		all_valid = true
		if shared_bounds and is_land:
			all_min_x = lminx
			all_max_x = lmaxx
			all_min_z = lminz
			all_max_z = lmaxz
		else:
			all_min_x = aminx
			all_max_x = amaxx
			all_min_z = aminz
			all_max_z = amaxz


func include_all(px: float, pz: float) -> void:
	if not all_valid:
		all_valid = true
		all_min_x = px
		all_max_x = px
		all_min_z = pz
		all_max_z = pz
		return
	if px < all_min_x: all_min_x = px
	elif px > all_max_x: all_max_x = px
	if pz < all_min_z: all_min_z = pz
	elif pz > all_max_z: all_max_z = pz


func include_land(px: float, pz: float) -> void:
	if not land_valid:
		land_valid = true
		land_min_x = px
		land_max_x = px
		land_min_z = pz
		land_max_z = pz
		return
	if px < land_min_x: land_min_x = px
	elif px > land_max_x: land_max_x = px
	if pz < land_min_z: land_min_z = pz
	elif pz > land_max_z: land_max_z = pz


func include_channeling(px: float, pz: float) -> void:
	include_all(px, pz)
	include_land(px, pz)


func get_land_bounds() -> Rect2:
	if not land_valid:
		return Rect2()
	return Rect2(
		land_min_x, land_min_z,
		maxf(land_max_x - land_min_x, 0.0), maxf(land_max_z - land_min_z, 0.0)
	)


func get_all_bounds() -> Rect2:
	if not all_valid:
		return Rect2()
	return Rect2(
		all_min_x, all_min_z,
		maxf(all_max_x - all_min_x, 0.0), maxf(all_max_z - all_min_z, 0.0)
	)
