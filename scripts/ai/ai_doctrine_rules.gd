class_name AiDoctrineRules
extends RefCounted
## Pure profile-driven AI doctrine and expansion budgets. Centralizes the
## human-like strategic differences between the authored AI profiles: opening
## build order, forward-base eagerness/caps, wall budgets and tower caps.
## No scene tree, world mutation or randomness: identical inputs always return
## identical output.

const PROFILE_RUSH: StringName = &"ai_profile.aggressive_rusher"
const PROFILE_TURTLE: StringName = &"ai_profile.turtle_defender"
const PROFILE_BOOMER: StringName = &"ai_profile.economic_boomer"
const PROFILE_NAVAL: StringName = &"ai_profile.naval_dominator"
const PROFILE_MAGIC: StringName = &"ai_profile.magic_arcane"

const CAMP_ID: StringName = &"building.resource_camp"
const BARRACKS_ID: StringName = &"building.barracks"
const MARKET_ID: StringName = &"building.market"
const FARM_ID: StringName = &"building.farm"
const ARCHERY_ID: StringName = &"building.archery_range"
const DOCK_ID: StringName = &"building.dock"
const BLACKSMITH_ID: StringName = &"building.blacksmith"
const SHRINE_ID: StringName = &"building.healing_shrine"
const UNIVERSITY_ID: StringName = &"building.university"

## Opening signatures kept after the universal Resource Camp anchor. The rush
## profile intentionally keeps only Resource Camp + Barracks here so its seeded
## role/water boosts and authored priorities drive the rest (legacy contract).
const RUSH_PREFIX: Array[StringName] = [CAMP_ID, BARRACKS_ID]
const BOOM_PREFIX: Array[StringName] = [CAMP_ID, MARKET_ID, FARM_ID, BARRACKS_ID]
const TURTLE_PREFIX: Array[StringName] = [CAMP_ID, BARRACKS_ID, ARCHERY_ID, SHRINE_ID]
const NAVAL_WATER_PREFIX: Array[StringName] = [CAMP_ID, DOCK_ID, BARRACKS_ID]
const NAVAL_LAND_PREFIX: Array[StringName] = [CAMP_ID, BARRACKS_ID, ARCHERY_ID]
const MAGIC_PREFIX: Array[StringName] = [
	CAMP_ID, BARRACKS_ID, BLACKSMITH_ID, SHRINE_ID, UNIVERSITY_ID,
]

const FORWARD_BASE_START_RUSH: float = 330.0
const FORWARD_BASE_START_TURTLE: float = 360.0
const FORWARD_BASE_START_BOOM: float = 270.0
const FORWARD_BASE_START_MAGIC: float = 285.0
const FORWARD_BASE_START_NAVAL: float = 360.0
const FORWARD_BASE_START_DEFAULT: float = 330.0

const MAX_TOWERS_DEFAULT: int = 2
const MAX_TOWERS_TURTLE: int = 4
const MAX_WALLS_TURTLE: int = 16
const MAX_WALLS_FORTIFIED: int = 8
const MAX_WALLS_SKIRMISH: int = 4
const WALL_TURTLE_START_AGE: int = 2
const WALL_CASTLE_START_AGE: int = 3
const LATE_EXPANSION_STOP_SECONDS: float = 600.0
const LARGE_MATCH_LATE_EXPANSION_STOP_SECONDS: float = 540.0


static func is_profile(profile: AiProfileDefinition, profile_id: StringName) -> bool:
	if profile == null:
		return false
	if profile.profile_id == profile_id:
		return true
	for raw_tag: StringName in profile.tags:
		if raw_tag == profile_id:
			return true
	return false


static func _profile_id(profile: AiProfileDefinition) -> StringName:
	return profile.profile_id if profile != null else &""


static func _has_defensive_tag(profile: AiProfileDefinition) -> bool:
	if profile == null:
		return false
	return profile.tags.has(&"turtle") or profile.tags.has(&"defensive")


static func _has_boom_tag(profile: AiProfileDefinition) -> bool:
	if profile == null:
		return false
	return profile.tags.has(&"boom") or profile.tags.has(&"economy")


## Profile opening signature (only ids present in [param plan_ids] survive).
static func opening_prefix(
	profile_id: StringName, has_water: bool, plan_ids: Array[StringName]
) -> Array[StringName]:
	var wanted: Array[StringName] = RUSH_PREFIX
	match profile_id:
		PROFILE_BOOMER:
			wanted = BOOM_PREFIX
		PROFILE_TURTLE:
			wanted = TURTLE_PREFIX
		PROFILE_NAVAL:
			wanted = NAVAL_WATER_PREFIX if has_water else NAVAL_LAND_PREFIX
		PROFILE_MAGIC:
			wanted = MAGIC_PREFIX
	var result: Array[StringName] = []
	for building_id: StringName in wanted:
		if plan_ids.has(building_id) and not result.has(building_id):
			result.append(building_id)
	return result


## Maximum simultaneous forward land bases (home excluded).
static func max_forward_bases(profile_id: StringName, profile: AiProfileDefinition = null) -> int:
	if profile_id == PROFILE_BOOMER or profile_id == PROFILE_MAGIC:
		return 2
	if profile != null and _has_boom_tag(profile) and profile.economy >= 0.85:
		return 2
	return 1


## Match-size forward-base cap: 5+ player matches keep at most one detached
## base per AI to bound route blockers and split-party slowdowns.
static func max_forward_bases_for_match(
	profile_id: StringName, profile: AiProfileDefinition, active_players: int
) -> int:
	var cap: int = max_forward_bases(profile_id, profile)
	if active_players >= 5:
		return mini(cap, 1)
	return cap


## Match-elapsed second when the profile first considers a forward base.
static func forward_base_start_seconds(
	profile_id: StringName, profile: AiProfileDefinition = null
) -> float:
	match profile_id:
		PROFILE_BOOMER:
			return FORWARD_BASE_START_BOOM
		PROFILE_MAGIC:
			return FORWARD_BASE_START_MAGIC
		PROFILE_TURTLE:
			return FORWARD_BASE_START_TURTLE
		PROFILE_NAVAL:
			return FORWARD_BASE_START_NAVAL
		PROFILE_RUSH:
			return FORWARD_BASE_START_RUSH
	if profile != null and _has_boom_tag(profile) and profile.economy >= 0.85:
		return FORWARD_BASE_START_BOOM
	return FORWARD_BASE_START_DEFAULT


## Maximum wall/gate segments the profile is willing to maintain at home.
static func max_wall_segments(
	profile_id: StringName, profile: AiProfileDefinition = null
) -> int:
	if profile_id == PROFILE_TURTLE:
		return MAX_WALLS_TURTLE
	if profile != null:
		if _has_defensive_tag(profile) or profile.defense >= 0.75:
			return MAX_WALLS_TURTLE
		if _has_boom_tag(profile) or profile.defense >= 0.45 or profile.economy >= 0.85:
			return MAX_WALLS_FORTIFIED
		return MAX_WALLS_SKIRMISH
	if profile_id == PROFILE_BOOMER or profile_id == PROFILE_MAGIC or profile_id == PROFILE_NAVAL:
		return MAX_WALLS_FORTIFIED
	return MAX_WALLS_SKIRMISH


## Match-size wall cap: 5+ player matches lower the per-AI ceiling to 10 so
## eight simultaneous wall networks cannot flood route blockers late game.
static func max_wall_segments_for_match(
	profile_id: StringName, profile: AiProfileDefinition, active_players: int
) -> int:
	var cap: int = max_wall_segments(profile_id, profile)
	if active_players >= 5:
		return mini(cap, 10)
	return cap


## Elapsed second after which forward-base/wall expansion stops. 5+ player
## matches freeze earlier (9:00 vs 10:00) to remove late route clutter.
static func late_expansion_stop_seconds(active_players: int) -> float:
	if active_players >= 5:
		return LARGE_MATCH_LATE_EXPANSION_STOP_SECONDS
	return LATE_EXPANSION_STOP_SECONDS


## First age order (2 = Feudal, 3 = Castle) at which the profile builds walls.
static func wall_start_age_order(
	profile_id: StringName, profile: AiProfileDefinition = null
) -> int:
	if (
		profile_id == PROFILE_TURTLE
		or (profile != null and (_has_defensive_tag(profile) or profile.defense >= 0.75))
	):
		return WALL_TURTLE_START_AGE
	return WALL_CASTLE_START_AGE


## Portion of the wall budget first spent on wooden palisades (before Castle
## stone/upgraded tiers fill the remainder).
static func wall_wooden_cap(
	profile_id: StringName, profile: AiProfileDefinition = null
) -> int:
	var max_segments: int = max_wall_segments(profile_id, profile)
	if max_segments > MAX_WALLS_FORTIFIED:
		return MAX_WALLS_FORTIFIED
	return mini(max_segments, 4)


## Defensive tower cap per profile (turtle commits to a deeper tower line).
static func max_towers(profile_id: StringName, profile: AiProfileDefinition = null) -> int:
	if (
		profile_id == PROFILE_TURTLE
		or (profile != null and (_has_defensive_tag(profile) or profile.defense >= 0.75))
	):
		return MAX_TOWERS_TURTLE
	return MAX_TOWERS_DEFAULT


## Wood reserve before a new Watchtower; turtle/defensive profiles prioritize
## towers earlier while other profiles keep the legacy 120-wood saving gate.
static func tower_min_wood(profile_id: StringName, profile: AiProfileDefinition = null) -> int:
	if (
		profile_id == PROFILE_TURTLE
		or (profile != null and (_has_defensive_tag(profile) or profile.defense >= 0.75))
	):
		return 30
	return 120


## Seeded build-plan ordering: doctrine opening -> authored priorities ->
## seeded role/water boosts -> deterministic shuffle of the remainder.
static func order_build_plan_ids(
	seed_value: int,
	profile_id: StringName,
	role_needs: Array[StringName],
	has_water: bool,
	plan_ids: Array[StringName],
	preferred_ids: Array[StringName],
	role_need_buildings: Dictionary
) -> Array[StringName]:
	var opening: Array[StringName] = opening_prefix(profile_id, has_water, plan_ids)
	var rest: Array[StringName] = []
	for building_id: StringName in plan_ids:
		if not opening.has(building_id):
			rest.append(building_id)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("wars.zurna.ai.build.%d.%s" % [seed_value, String(profile_id)])
	for index: int in range(rest.size() - 1, 0, -1):
		var swap_index: int = rng.randi_range(0, index)
		var tmp: StringName = rest[index]
		rest[index] = rest[swap_index]
		rest[swap_index] = tmp
	var preferred: Array[StringName] = []
	for raw_preferred: StringName in preferred_ids:
		if plan_ids.has(raw_preferred) and not opening.has(raw_preferred) and not preferred.has(raw_preferred):
			preferred.append(raw_preferred)
	for raw_preferred: StringName in preferred:
		rest.erase(raw_preferred)
	var boosted: Array[StringName] = []
	for role: StringName in role_needs:
		var hinted: Array = role_need_buildings.get(role, []) as Array
		for raw_id: Variant in hinted:
			var hinted_id: StringName = raw_id as StringName
			if rest.has(hinted_id) and not boosted.has(hinted_id) and not preferred.has(hinted_id):
				boosted.append(hinted_id)
	if has_water and rest.has(&"building.dock") and not boosted.has(&"building.dock"):
		boosted.append(&"building.dock")
	for raw_id: Variant in boosted:
		rest.erase(raw_id as StringName)
	var ordered: Array[StringName] = []
	ordered.append_array(opening)
	ordered.append_array(preferred)
	ordered.append_array(boosted)
	ordered.append_array(rest)
	return ordered


## Profile display label for diagnostics/probes.
static func doctrine_label(profile_id: StringName) -> String:
	match profile_id:
		PROFILE_RUSH:
			return "rush_pressure"
		PROFILE_BOOMER:
			return "boom_expand"
		PROFILE_TURTLE:
			return "fortify_wall"
		PROFILE_NAVAL:
			return "naval_dominance"
		PROFILE_MAGIC:
			return "arcane_expand"
	return "balanced"
