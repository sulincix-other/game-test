class_name UnitSelectionRadiusRules
extends RefCounted
## Pure selection-ring and picking radii (world metres) for skirmish units.
##
## Radii follow the scaled placeholder visuals from [ModelScalePolicy]:
## humanoids and heroes (same 0.80x body scale) share the compact 0.55 m ring,
## mounted riders and siege engines get a slightly larger footprint, and ships
## scale with their hull length so the selection ring encloses the vessel
## instead of sitting under its centre.
## Shared by local [SkirmishUnitEntity] visuals/picking and mirrored
## [NetworkEntityView] rings so both presentations agree.

const HUMANOID_RADIUS: float = 0.55
const HERO_RADIUS: float = HUMANOID_RADIUS
const MOUNTED_RADIUS: float = 0.9
const SIEGE_RADIUS: float = 1.0
const BEAST_RADIUS: float = 0.65
const NAVAL_FALLBACK_RADIUS: float = 1.2
const NAVAL_MIN_RADIUS: float = 0.9
const NAVAL_MAX_RADIUS: float = 2.2
## Mirrored network-view pick radius growth per metre of selection radius
## above the humanoid baseline (keeps big hulls/engines clickable).
const MIRROR_PICK_RADIUS_GAIN_PX: float = 14.0

## Per-key naval radius derived from the scaled hull length
## (2.64 m fishing boat -> 5.14 m flagship). Non-decreasing with hull length.
const NAVAL_RADII: Dictionary = {
	&"unit.fishing_boat": 0.9,
	&"unit.scout_skiff": 0.95,
	&"unit.fire_ship": 1.1,
	&"unit.ram_ship": 1.3,
	&"unit.merchant_cog": 1.35,
	&"unit.transport_ship": 1.45,
	&"unit.war_galley": 1.5,
	&"unit.turtle_ship": 1.65,
	&"unit.ballista_galley": 1.65,
	&"unit.bombard_galleon": 1.85,
	&"unit.flagship": 2.1,
}


## Selection/picking radius for one unit definition identity.
static func selection_radius_for(
	model_key: StringName,
	role: StringName = &"",
	is_naval: bool = false,
	is_hero: bool = false
) -> float:
	if is_naval or role == &"naval" or ModelScalePolicy.is_naval_key(model_key):
		if NAVAL_RADII.has(model_key):
			return clampf(
				float(NAVAL_RADII[model_key]), NAVAL_MIN_RADIUS, NAVAL_MAX_RADIUS
			)
		return NAVAL_FALLBACK_RADIUS
	if is_hero or ModelScalePolicy.HERO_KEYS.has(model_key):
		return HERO_RADIUS
	if ModelScalePolicy.MOUNTED_KEYS.has(model_key) or role == &"cavalry":
		return MOUNTED_RADIUS
	if ModelScalePolicy.SIEGE_KEYS.has(model_key) or role == &"siege":
		return SIEGE_RADIUS
	if ModelScalePolicy.BEAST_KEYS.has(model_key):
		return BEAST_RADIUS
	return HUMANOID_RADIUS


## Mirrored network-view pick radius in screen pixels, widened for large
## hulls/engines so picking matches the visible ring footprint.
static func mirror_pick_radius_px(selection_radius: float, base_px: float) -> float:
	var extra: float = maxf(selection_radius - HUMANOID_RADIUS, 0.0)
	return base_px + extra * MIRROR_PICK_RADIUS_GAIN_PX
