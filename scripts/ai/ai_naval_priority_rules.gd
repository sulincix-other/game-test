class_name AiNavalPriorityRules
extends RefCounted
## Pure Tur 4 naval expansion rules: island/archipelago/sea maps or a home
## island with <50% resource/free-land share double naval build priority, extend
## dock coast scanning along 48 m of shoreline, and require an amphibious task
## force (1 transport + 4 soldiers + 1 worker/colonist) after Feudal before new
## land barracks/wall spending resumes.

const NAVAL_PRIORITY_MULTIPLIER: float = 2.0
const NAVAL_SHARE_THRESHOLD: float = 0.5
const DOCK_COAST_SCAN_RADIUS: float = 48.0
const TASK_FORCE_FIGHTERS: int = 4
const TASK_FORCE_WORKERS: int = 1
const TASK_FORCE_MIN_AGE_ORDER: int = 2
const TASK_FORCE_DOCK_COST_WOOD: int = 100


## True when the map itself is a naval archetype or the home island's
## resource/free-land share has fallen below 50%.
static func is_naval_priority(
	map_type_id: StringName,
	has_ocean: bool,
	land_count: int,
	home_share: float = 1.0
) -> bool:
	if map_type_id == &"island" or map_type_id == &"sea" or map_type_id == &"archipelago":
		return true
	if has_ocean and land_count >= 2:
		return true
	return is_finite(home_share) and home_share < NAVAL_SHARE_THRESHOLD


static func priority_multiplier(
	map_type_id: StringName,
	has_ocean: bool,
	land_count: int,
	home_share: float = 1.0
) -> float:
	return NAVAL_PRIORITY_MULTIPLIER if is_naval_priority(
		map_type_id, has_ocean, land_count, home_share
	) else 1.0


## Dock shoreline scan radius: 48 m along the coast (not just the small land
## building ring). Returns the larger of 48 m and the requested base radius.
static func dock_scan_radius(base_radius: float = 0.0) -> float:
	return maxf(DOCK_COAST_SCAN_RADIUS, base_radius if is_finite(base_radius) else 0.0)


## Mandatory task-force requirement active from Feudal until it has unloaded.
static func requires_task_force(
	age_order: int, is_naval_map: bool, launched: bool, has_town_center: bool
) -> bool:
	return (
		is_naval_map and has_town_center and not launched
		and age_order >= TASK_FORCE_MIN_AGE_ORDER
	)


## Land barracks/wall construction is frozen while the task force is pending
## (the first Barracks is still allowed when none exists so 4 soldiers can be
## trained at all; extra Barracks, walls, gates and towers wait).
static func blocks_land_building(
	building_id: StringName, own_barracks_family_count: int
) -> bool:
	var text: String = String(building_id)
	if (
		text.contains("wall") or text.contains("gate") or text.contains("tower")
		or text.contains("castle") or text.contains("armory")
	):
		return true
	if text.contains("barracks") or text.contains("command_post"):
		return own_barracks_family_count > 0
	if (
		text.contains("archery_range") or text.contains("stable")
		or text.contains("workshop") or text.contains("siege_foundry")
		or text.contains("blacksmith") or text.contains("forgehold")
		or text.contains("sanctum") or text.contains("monastery")
	):
		return true
	return false


## Task force passenger requirement: 4 soldiers + 1 worker/colonist.
static func task_force_manifest() -> Dictionary:
	return {
		"fighters": TASK_FORCE_FIGHTERS,
		"workers": TASK_FORCE_WORKERS,
		"total": TASK_FORCE_FIGHTERS + TASK_FORCE_WORKERS,
	}


static func has_complete_task_force(
	fighters_landed: int, workers_landed: int
) -> bool:
	return (
		fighters_landed >= TASK_FORCE_FIGHTERS
		and workers_landed >= TASK_FORCE_WORKERS
	)
