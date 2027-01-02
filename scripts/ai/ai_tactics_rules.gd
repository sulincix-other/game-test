class_name AiTacticsRules
extends RefCounted
## Pure, deterministic tactical helpers shared by [SkirmishAiController] and
## tests: morale/retreat snapshots, combat stance mapping, capture-site contest
## selection, repair/cancel triage and island-crossing detection. No scene tree,
## world mutation or randomness; identical inputs always return identical output.

const DEFAULT_MIN_CONTEST_AGE_ORDER: int = 2
const DEFAULT_CONTEST_SAFETY_THRESHOLD: float = 0.5
const DEFAULT_SITE_SQUAD_SIZE: int = 3
const DEFAULT_DEFEND_LEASH_RADIUS: float = 24.0
## Owned uncontested sites are guard posts; ranked alongside neutral contests so
## a captured site is held instead of emptying on the next decision tick.
const SITE_HOLD_PRIORITY: float = 3.5
## Sticky bonus for the current site mission: another site must be better by
## more than this margin before the squad switches (prevents priority thrash).
const SITE_STICKY_MARGIN: float = 0.75
## Once home defense commits it stays until threat drops below this fraction of
## the profile threshold (hysteresis against threat jitter around the cutoff).
const HOME_DEFENSE_RELEASE_FACTOR: float = 0.5
## Radius around a site where guards engage nearby hostiles without leaving
## the site defense (capture radius multiplier, clamped by minimum).
const SITE_GUARD_ENGAGE_FACTOR: float = 2.0
const SITE_GUARD_ENGAGE_MIN_RADIUS: float = 9.0
const REPAIR_HEALTH_THRESHOLD: float = 0.8
const CANCEL_CONSTRUCTION_HEALTH_RATIO: float = 0.75
const CANCEL_PRODUCTION_HEALTH_RATIO: float = 0.35
## Muster/cohesion/assault-slot thresholds (Tur 2 AI tactics package).
const MUSTER_POWER_RATIO: float = 0.75
const COHESIVE_LEAD_DISTANCE: float = 4.5
const COHESIVE_FALLBACK_SPEED: float = 2.0
const ASSAULT_SLOT_DISTANCE: float = 14.0
const ASSAULT_FRONT_STANDOFF: float = 3.0
const ASSAULT_REAR_OFFSET: float = 4.5
const ASSAULT_SLOT_SPACING: float = 1.8
## Local power-ratio retreat and hero emergency thresholds.
const POWER_RETREAT_THRESHOLD: float = 0.65
const RETREAT_TOWER_RADIUS: float = 25.0
const HERO_RETREAT_HEALTH_RATIO: float = 0.25
const HERO_RELIC_RETREAT_HEALTH_RATIO: float = 0.40

const KEY_REPAIR_BUILDINGS: Array[StringName] = [
	&"building.town_center", &"building.barracks", &"building.archery_range",
	&"building.stable", &"building.workshop", &"building.dock", &"building.shipyard",
	&"building.monastery", &"building.blacksmith",
]


## Summarizes own-army morale/health/cohesion from entries shaped
## `{morale?, health_ratio?, state?}`. When `morale_enabled` is false (legacy
## worlds) morale reports 100 and routed count 0 so profile retreat thresholds
## never fire on disabled rules.
static func summarize_army(entries: Array, morale_enabled: bool) -> Dictionary:
	var count: int = 0
	var morale_sum: float = 0.0
	var health_sum: float = 0.0
	var routed: int = 0
	for raw: Variant in entries:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw as Dictionary
		count += 1
		health_sum += clampf(float(entry.get("health_ratio", 1.0)), 0.0, 1.0)
		if not morale_enabled:
			morale_sum += 100.0
			continue
		var morale_value: float = float(entry.get("morale", MoraleRules.DEFAULT_MORALE))
		morale_value = clampf(morale_value, 0.0, 100.0)
		morale_sum += morale_value
		var state: StringName = entry.get("state", &"") as StringName
		if state == MoraleRules.STATE_ROUTED or morale_value <= MoraleRules.ROUT_THRESHOLD:
			routed += 1
	if count <= 0:
		return {
			"unit_count": 0, "average_morale": 100.0, "health_ratio": 1.0,
			"routed_count": 0, "routed_ratio": 0.0, "morale_enabled": morale_enabled,
		}
	return {
		"unit_count": count,
		"average_morale": morale_sum / float(count),
		"health_ratio": health_sum / float(count),
		"routed_count": routed,
		"routed_ratio": float(routed) / float(count),
		"morale_enabled": morale_enabled,
	}


## True when morale rules are enabled and the army is at/below the profile's
## retreat morale threshold or has lost cohesion (half or more routed).
static func should_morale_retreat(
	profile: AiProfileDefinition, summary: Dictionary, morale_enabled: bool
) -> bool:
	if not morale_enabled or profile == null:
		return false
	if int(summary.get("unit_count", 0)) <= 0:
		return false
	var average: float = float(summary.get("average_morale", 100.0))
	var routed_ratio: float = float(summary.get("routed_ratio", 0.0))
	if routed_ratio >= 0.5:
		return true
	if average <= profile.retreat_morale_threshold:
		return true
	return average <= profile.retreat_morale_threshold + 10.0 and int(summary.get("routed_count", 0)) > 0


## Maps a planner stance (`attack`/`defend`/`retreat`/`build_up`) to the shared
## combat stance constant. Home threat always overrides to defend.
static func resolve_combat_stance(planner_stance: StringName, under_home_threat: bool) -> StringName:
	if under_home_threat:
		return CombatStance.DEFEND
	if planner_stance == StrategicPlanner.STANCE_ATTACK:
		return CombatStance.AGGRESSIVE
	return CombatStance.DEFEND


## Index of the ocean land disc containing [param position], or -1 when the
## position is not on any configured island (or the map has no ocean discs).
static func island_index_at(definition: MapDefinition, position: Vector3) -> int:
	if definition == null or not definition.has_ocean():
		return -1
	if not position.is_finite():
		return -1
	var best_index: int = -1
	var best_ratio: float = INF
	var count: int = mini(definition.land_centers.size(), definition.land_radii.size())
	for index: int in range(count):
		var center: Vector2 = definition.land_centers[index]
		var radius: float = definition.land_radii[index]
		if radius <= 0.0:
			continue
		var distance: float = Vector2(position.x - center.x, position.z - center.y).length()
		var ratio: float = distance / radius
		if ratio <= 1.05 and ratio < best_ratio:
			best_ratio = ratio
			best_index = index
	return best_index


## Island whose shoreline is relatively closest to [param position]. Unlike
## [method island_index_at] it also resolves units standing on the outer beach.
static func nearest_island_index(definition: MapDefinition, position: Vector3) -> int:
	if definition == null or not definition.has_ocean() or not position.is_finite():
		return -1
	var best_index: int = -1
	var best_ratio: float = INF
	for index: int in range(mini(definition.land_centers.size(), definition.land_radii.size())):
		var radius: float = definition.land_radii[index]
		if radius <= 0.0:
			continue
		var center: Vector2 = definition.land_centers[index]
		var ratio: float = Vector2(position.x - center.x, position.z - center.y).length() / radius
		if ratio < best_ratio:
			best_ratio = ratio
			best_index = index
	return best_index


## True when own and target positions sit on different ocean islands, so land
## units need a naval transport crossing (Dock + transport ship) to reach the
## enemy HQ. Always false on non-ocean maps and shared-main-island maps.
static func requires_naval_crossing(
	definition: MapDefinition, own_position: Vector3, target_position: Vector3
) -> bool:
	if definition == null or not definition.has_ocean():
		return false
	var own_index: int = island_index_at(definition, own_position)
	var target_index: int = island_index_at(definition, target_position)
	return own_index >= 0 and target_index >= 0 and own_index != target_index


## Priority (0 = skip) for contesting a capture site snapshot. Owned uncontested
## sites are ignored; enemy-contested own sites and enemy capturing progress
## rank highest, then hostile-owned, then neutral.
static func site_contest_priority(site: Dictionary, own_team: int) -> float:
	var owner: int = int(site.get("owner_team", 0))
	var capturing: int = int(site.get("capturing_team", 0))
	var contested: bool = bool(site.get("contested", false))
	if owner == own_team and own_team > 0 and not contested and capturing != 0 and capturing != own_team:
		return 5.0
	if owner == own_team and own_team > 0 and not contested:
		return 0.0
	if contested and capturing != 0 and capturing != own_team:
		return 5.0
	if owner != 0 and owner != own_team:
		return 4.0
	if capturing != 0 and capturing != own_team:
		return 4.5
	if owner == own_team and contested:
		return 4.0
	return 3.0


## Deterministically chooses one capture site to contest after [param age_order]
## reaches Feudal when safe (not retreating, home threat below threshold).
## Returns `{}` when no site should be contested, else
## `{site_id, position, priority, distance}`.
static func select_contest_site(
	sites: Array,
	own_team: int,
	own_position: Vector3,
	age_order: int,
	home_threat: float,
	retreating: bool,
	min_age_order: int = DEFAULT_MIN_CONTEST_AGE_ORDER,
	safety_threshold: float = DEFAULT_CONTEST_SAFETY_THRESHOLD
) -> Dictionary:
	if sites.is_empty() or retreating or age_order < min_age_order:
		return {}
	if home_threat >= safety_threshold or not own_position.is_finite():
		return {}
	var best: Dictionary = {}
	var best_priority: float = 0.0
	var best_distance: float = INF
	for raw: Variant in sites:
		if not (raw is Dictionary):
			continue
		var site: Dictionary = raw as Dictionary
		var raw_position: Variant = site.get("position", null)
		if not (raw_position is Vector3):
			continue
		var position: Vector3 = raw_position as Vector3
		if not position.is_finite():
			continue
		var priority: float = site_contest_priority(site, own_team)
		if priority <= 0.0:
			continue
		var distance: float = Vector2(own_position.x - position.x, own_position.z - position.z).length()
		var site_id: StringName = StringName(String(site.get("site_id", &"")))
		var better: bool = false
		if best.is_empty():
			better = true
		elif priority > best_priority + 0.0001:
			better = true
		elif absf(priority - best_priority) <= 0.0001 and distance < best_distance - 0.0001:
			better = true
		elif (
			absf(priority - best_priority) <= 0.0001
			and absf(distance - best_distance) <= 0.0001
			and String(site_id) < String(best.get("site_id", &""))
		):
			better = true
		if better:
			best_priority = priority
			best_distance = distance
			best = {
				"site_id": site_id, "position": position,
				"priority": priority, "distance": distance,
			}
	return best


## Base mission priority for a site including owned guard posts. Returns 0 when
## the site needs no action (e.g. invalid owner/team). Owned uncontested safe
## sites score [constant SITE_HOLD_PRIORITY]; contested/enemy/neutral sites use
## [method site_contest_priority].
static func site_mission_priority(site: Dictionary, own_team: int) -> float:
	var contest_priority: float = site_contest_priority(site, own_team)
	if contest_priority > 0.0:
		return contest_priority
	var owner: int = int(site.get("owner_team", 0))
	var capturing: int = int(site.get("capturing_team", 0))
	var contested: bool = bool(site.get("contested", false))
	if own_team > 0 and owner == own_team and not contested and (capturing == 0 or capturing == own_team):
		return SITE_HOLD_PRIORITY
	return 0.0


## Mission label for a site snapshot: `hold` (owned/safe guard post), `defend`
## (owned but contested/enemy-capturing) or `contest` (neutral/hostile).
static func site_mission_mode(site: Dictionary, own_team: int) -> StringName:
	var owner: int = int(site.get("owner_team", 0))
	var capturing: int = int(site.get("capturing_team", 0))
	var contested: bool = bool(site.get("contested", false))
	if own_team > 0 and owner == own_team:
		if contested or (capturing != 0 and capturing != own_team):
			return &"defend"
		return &"hold"
	return &"contest"


## Deterministic site mission selection combining enemy/neutral contests with
## owned-site guard posts. [param current_site_id] receives the sticky bonus so
## small threat/priority changes do not swap the squad between sites or abandon
## a captured site. Returns `{}` when no mission applies, else
## `{site_id, position, priority, effective_priority, mode, distance}`.
static func select_site_mission(
	sites: Array,
	own_team: int,
	origin: Vector3,
	age_order: int,
	home_threat: float,
	retreating: bool,
	current_site_id: StringName = &"",
	min_age_order: int = DEFAULT_MIN_CONTEST_AGE_ORDER,
	safety_threshold: float = DEFAULT_CONTEST_SAFETY_THRESHOLD,
	hold_owned: bool = true
) -> Dictionary:
	if sites.is_empty() or retreating or age_order < min_age_order:
		return {}
	if home_threat >= safety_threshold or not origin.is_finite():
		return {}
	var best: Dictionary = {}
	var best_effective: float = -INF
	var best_distance: float = INF
	for raw: Variant in sites:
		if not (raw is Dictionary):
			continue
		var site: Dictionary = raw as Dictionary
		var raw_position: Variant = site.get("position", null)
		if not (raw_position is Vector3):
			continue
		var position: Vector3 = raw_position as Vector3
		if not position.is_finite():
			continue
		var priority: float = site_mission_priority(site, own_team)
		if priority <= 0.0:
			continue
		var mode: StringName = site_mission_mode(site, own_team)
		if not hold_owned and mode == &"hold":
			continue
		var site_id: StringName = StringName(String(site.get("site_id", &"")))
		var distance: float = Vector2(origin.x - position.x, origin.z - position.z).length()
		var effective: float = priority + (SITE_STICKY_MARGIN if site_id == current_site_id else 0.0)
		var better: bool = false
		if best.is_empty():
			better = true
		elif effective > best_effective + 0.0001:
			better = true
		elif absf(effective - best_effective) <= 0.0001 and distance < best_distance - 0.0001:
			better = true
		elif (
			absf(effective - best_effective) <= 0.0001
			and absf(distance - best_distance) <= 0.0001
			and String(site_id) < String(best.get("site_id", &""))
		):
			better = true
		if better:
			best_effective = effective
			best_distance = distance
			best = {
				"site_id": site_id, "position": position, "priority": priority,
				"effective_priority": effective, "mode": mode, "distance": distance,
			}
	return best


## Radius within which site guards hold position instead of repathing, and the
## radius for engaging nearby hostiles from the site post.
static func site_hold_radius(capture_radius: float) -> float:
	return maxf(capture_radius, 0.5) * 0.6


static func site_guard_engage_radius(capture_radius: float) -> float:
	return maxf(maxf(capture_radius, 0.5) * SITE_GUARD_ENGAGE_FACTOR, SITE_GUARD_ENGAGE_MIN_RADIUS)


## Home defense hysteresis: requires a real home-area hotspot (never a phantom
## recall from global threat near a distant capture site). Once committed, keeps
## defending until the hotspot clears or threat falls below the release floor.
static func should_hold_home_defense(
	planned_defend: bool,
	hotspot_present: bool,
	home_threat_level: float,
	defend_threshold: float,
	currently_defending: bool
) -> bool:
	if not hotspot_present:
		return false
	var threshold: float = maxf(defend_threshold, 0.0)
	if currently_defending:
		return (
			home_threat_level >= threshold * HOME_DEFENSE_RELEASE_FACTOR
			or (planned_defend and home_threat_level >= threshold)
		)
	# Entry is driven by the home-area hotspot threat, never by global threat
	# from a distant fight or a tiny hotspot near home.
	return home_threat_level >= threshold


## True when a previous attack target was destroyed and the controller should
## re-acquire/order the next target immediately instead of waiting for the
## regular attack cadence. Retreat, home defense and planner retreat skip it.
static func should_retarget_after_target_lost(
	previous_target_id: int,
	target_destroyed: bool,
	retreating: bool,
	home_defending: bool,
	plan_retreat: bool
) -> bool:
	if previous_target_id <= 0 or not target_destroyed:
		return false
	if retreating or home_defending or plan_retreat:
		return false
	return true


## Picks a damaged own building to repair from snapshots shaped
## `{entity_id, building_id, health_ratio, repairing?, priority?, cost?}`.
## Only runs when [param safe] (no imminent home threat) and the repair cost is
## affordable from [param resources]. Highest priority first, then lowest health
## ratio, then lowest entity id (deterministic).
static func pick_repair_target(candidates: Array, resources: Dictionary, safe: bool) -> Dictionary:
	if not safe:
		return {}
	var best: Dictionary = {}
	var best_priority: float = -INF
	var best_health: float = INF
	for raw: Variant in candidates:
		if not (raw is Dictionary):
			continue
		var candidate: Dictionary = raw as Dictionary
		if bool(candidate.get("repairing", false)):
			continue
		var health_ratio: float = clampf(float(candidate.get("health_ratio", 1.0)), 0.0, 1.0)
		if health_ratio <= 0.001 or health_ratio >= REPAIR_HEALTH_THRESHOLD:
			continue
		var raw_cost: Variant = candidate.get("cost", null)
		if raw_cost is Dictionary and not can_afford(raw_cost as Dictionary, resources):
			continue
		var building_id: StringName = StringName(String(candidate.get("building_id", &"")))
		var priority: float = float(candidate.get("priority", _repair_priority(building_id)))
		var entity_id: int = int(candidate.get("entity_id", 0))
		var better: bool = false
		if best.is_empty():
			better = true
		elif priority > best_priority + 0.0001:
			better = true
		elif absf(priority - best_priority) <= 0.0001 and health_ratio < best_health - 0.0001:
			better = true
		elif (
			absf(priority - best_priority) <= 0.0001
			and absf(health_ratio - best_health) <= 0.0001
			and entity_id < int(best.get("entity_id", 0))
		):
			better = true
		if better:
			best_priority = priority
			best_health = health_ratio
			best = candidate
	return best


## True when an unfinished non-Town-Center construction site is being attacked
## by hostile military; canceling refunds the full placement cost.
static func should_cancel_construction(
	building_id: StringName,
	constructed: bool,
	health_ratio: float,
	enemy_military_near: int,
	upgrading: bool = false
) -> bool:
	if constructed or upgrading or building_id == &"building.town_center":
		return false
	if enemy_military_near <= 0:
		return false
	return clampf(health_ratio, 0.0, 1.0) <= CANCEL_CONSTRUCTION_HEALTH_RATIO


## True when an endangered production building should have one queued entry
## canceled to preserve its refund before the structure falls.
static func should_cancel_production(
	constructed: bool,
	health_ratio: float,
	enemy_military_near: int,
	queue_length: int
) -> bool:
	if not constructed or queue_length <= 0 or enemy_military_near <= 0:
		return false
	return clampf(health_ratio, 0.0, 1.0) <= CANCEL_PRODUCTION_HEALTH_RATIO


const BATTLE_BLOCK_SPAN: int = 3


## Registers an own position in the fine spatial grid and the coarse 3x3 block
## occupancy mask used by [method battle_contact] to reject empty regions fast.
static func add_battle_position(
	battle_grid: Dictionary,
	battle_blocks: Dictionary,
	point: Vector3,
	cell_size: float,
) -> void:
	var cell_x: int = int(floor(point.x / cell_size))
	var cell_z: int = int(floor(point.z / cell_size))
	var cell_key: int = (cell_x & 0xffff) | ((cell_z & 0xffff) << 16)
	var bucket: Variant = battle_grid.get(cell_key)
	if bucket == null:
		bucket = [] as Array[Vector3]
		battle_grid[cell_key] = bucket
	(bucket as Array[Vector3]).append(point)
	var local_x: int = posmod(cell_x, BATTLE_BLOCK_SPAN)
	var local_z: int = posmod(cell_z, BATTLE_BLOCK_SPAN)
	var block_x: int = (cell_x - local_x) / BATTLE_BLOCK_SPAN
	var block_z: int = (cell_z - local_z) / BATTLE_BLOCK_SPAN
	var block_key: int = (block_x & 0xffff) | ((block_z & 0xffff) << 16)
	var bit: int = 1 << (local_x + BATTLE_BLOCK_SPAN * local_z)
	var existing: int = int(battle_blocks.get(block_key, 0))
	if (existing & bit) == 0:
		battle_blocks[block_key] = existing | bit


## True when any own position stored in [param battle_grid] lies within
## [param contact_sq] of [param point]. Callers choose cell_size <= radius/sqrt(2)
## so a non-empty same-cell bucket is guaranteed inside the contact radius.
## Misses consult a coarse block mask (blocks span 3 cells, > 2*radius for that
## cell size) so at most 4 block lookups reject empty regions before any fine
## cell bucket is touched.
static func battle_contact(
	battle_grid: Dictionary,
	battle_blocks: Dictionary,
	point: Vector3,
	cell_size: float,
	contact_sq: float,
) -> bool:
	if battle_grid.is_empty() or cell_size <= 0.0:
		return false
	var cell_x: int = int(floor(point.x / cell_size))
	var cell_z: int = int(floor(point.z / cell_size))
	var same_key: int = (cell_x & 0xffff) | ((cell_z & 0xffff) << 16)
	if battle_grid.has(same_key):
		return true
	var radius: float = sqrt(contact_sq)
	var fx_min: int = int(floor((point.x - radius) / cell_size))
	var fx_max: int = int(floor((point.x + radius) / cell_size))
	var fz_min: int = int(floor((point.z - radius) / cell_size))
	var fz_max: int = int(floor((point.z + radius) / cell_size))
	var bx_min: int = floori(float(fx_min) / float(BATTLE_BLOCK_SPAN))
	var bx_max: int = floori(float(fx_max) / float(BATTLE_BLOCK_SPAN))
	var bz_min: int = floori(float(fz_min) / float(BATTLE_BLOCK_SPAN))
	var bz_max: int = floori(float(fz_max) / float(BATTLE_BLOCK_SPAN))
	for bz: int in range(bz_min, bz_max + 1):
		var block_base_z: int = bz * BATTLE_BLOCK_SPAN
		var iz_start: int = maxi(fz_min, block_base_z)
		var iz_end: int = mini(fz_max, block_base_z + BATTLE_BLOCK_SPAN - 1)
		for bx: int in range(bx_min, bx_max + 1):
			var block_key: int = (bx & 0xffff) | ((bz & 0xffff) << 16)
			var mask: int = int(battle_blocks.get(block_key, 0))
			if mask == 0:
				continue
			var block_base_x: int = bx * BATTLE_BLOCK_SPAN
			var ix_start: int = maxi(fx_min, block_base_x)
			var ix_end: int = mini(fx_max, block_base_x + BATTLE_BLOCK_SPAN - 1)
			for iz: int in range(iz_start, iz_end + 1):
				var min_z: float = float(iz) * cell_size
				var rect_dz: float = 0.0
				if point.z < min_z:
					rect_dz = min_z - point.z
				elif point.z > min_z + cell_size:
					rect_dz = point.z - (min_z + cell_size)
				var dz_sq: float = rect_dz * rect_dz
				if dz_sq > contact_sq:
					continue
				var bit_z: int = BATTLE_BLOCK_SPAN * posmod(iz, BATTLE_BLOCK_SPAN)
				var row_key: int = (iz & 0xffff) << 16
				for ix: int in range(ix_start, ix_end + 1):
					var bit: int = 1 << (posmod(ix, BATTLE_BLOCK_SPAN) + bit_z)
					if (mask & bit) == 0:
						continue
					var bucket: Variant = battle_grid.get(row_key | (ix & 0xffff))
					if bucket == null:
						continue
					var min_x: float = float(ix) * cell_size
					var rect_dx: float = 0.0
					if point.x < min_x:
						rect_dx = min_x - point.x
					elif point.x > min_x + cell_size:
						rect_dx = point.x - (min_x + cell_size)
					if rect_dx * rect_dx + dz_sq > contact_sq:
						continue
					for own_pos: Vector3 in bucket as Array[Vector3]:
						var ox: float = own_pos.x - point.x
						var oz: float = own_pos.z - point.z
						if ox * ox + oz * oz <= contact_sq:
							return true
	return false


## Home defense point: the hotspot itself when it lies within the defend leash
## of home, otherwise the home position.
static func pick_defend_point(
	home_position: Vector3, hotspot_position: Vector3, max_leash: float = DEFAULT_DEFEND_LEASH_RADIUS
) -> Vector3:
	if not home_position.is_finite():
		return hotspot_position if hotspot_position.is_finite() else Vector3.ZERO
	if not hotspot_position.is_finite():
		return home_position
	var distance: float = Vector2(
		hotspot_position.x - home_position.x, hotspot_position.z - home_position.z
	).length()
	if distance <= maxf(max_leash, 0.0):
		return hotspot_position
	return home_position


## Number of fighters to detach for site contest duty (bounded deterministic).
static func site_squad_size(
	fighter_count: int, max_size: int = DEFAULT_SITE_SQUAD_SIZE
) -> int:
	return clampi(fighter_count, 0, maxi(max_size, 1))


## Resource-cost affordability covering wood/stone/gold/food/iron/mana keys.
static func can_afford(cost: Dictionary, resources: Dictionary) -> bool:
	for raw_kind: Variant in cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		var needed: int = maxi(int(cost[raw_kind]), 0)
		if needed <= 0:
			continue
		if int(resources.get(kind, resources.get(String(kind), 0))) < needed:
			return false
	return true


static func _repair_priority(building_id: StringName) -> float:
	if building_id == &"building.town_center":
		return 100.0
	if KEY_REPAIR_BUILDINGS.has(building_id):
		return 60.0
	return 20.0

## --- Muster / cohesive advance / assault slots --------------------------------

## True while an attack task force must keep gathering: below 75% of its
## target power and not cancelled by an active base defence.
static func should_hold_muster(
	group_power: float, target_power: float, base_under_attack: bool
) -> bool:
	if base_under_attack:
		return false
	if not is_finite(group_power) or not is_finite(target_power) or target_power <= 0.0:
		return false
	return group_power < target_power * MUSTER_POWER_RATIO


## Slowest positive movement speed in [param entries] (`{move_speed}`).
static func group_speed_cap(entries: Array) -> float:
	var slowest: float = INF
	for raw: Variant in entries:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw as Dictionary
		var speed: float = float(entry.get("move_speed", 0.0))
		if is_finite(speed) and speed > 0.0 and speed < slowest:
			slowest = speed
	return slowest if slowest < INF else COHESIVE_FALLBACK_SPEED


## Cohesive advance selection: the fastest units wait whenever they are more
## than [param lead_distance] (scaled by speed ratio) ahead of the group's
## rearmost member, so the formation advances at the slowest unit's pace.
## Entries: `{entity_id, position, move_speed}`. Returns sorted entity ids.
static func cohesive_marchers(
	entries: Array, target_position: Vector3, lead_distance: float = COHESIVE_LEAD_DISTANCE,
	max_cluster_gap: float = 25.0
) -> Array[int]:
	var valid: Array[Dictionary] = []
	for raw: Variant in entries:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw as Dictionary
		var position: Variant = entry.get("position", null)
		if not (position is Vector3) or not (position as Vector3).is_finite():
			continue
		if int(entry.get("entity_id", 0)) <= 0:
			continue
		valid.append(entry)
	if valid.is_empty():
		return []
	var slowest: float = group_speed_cap(valid)
	# Sort by distance to target ascending and split into clusters separated by
	# more than max_cluster_gap (e.g. reinforcements still walking from home do
	# not freeze the frontline squad while they catch up).
	var rows: Array[Dictionary] = []
	for entry: Dictionary in valid:
		var position2: Vector3 = entry["position"] as Vector3
		var distance: float = Vector2(
			position2.x - target_position.x, position2.z - target_position.z
		).length()
		rows.append({
			"entity_id": int(entry["entity_id"]),
			"distance": distance,
			"speed": maxf(float(entry.get("move_speed", slowest)), 0.01),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: float = float(a["distance"])
		var db: float = float(b["distance"])
		if absf(da - db) > 0.0001:
			return da < db
		return int(a["entity_id"]) < int(b["entity_id"])
	)
	var movers: Array[int] = []
	var cluster_start: int = 0
	while cluster_start < rows.size():
		var cluster_end: int = cluster_start + 1
		while (
			cluster_end < rows.size()
			and float(rows[cluster_end]["distance"]) - float(rows[cluster_end - 1]["distance"])
				<= max_cluster_gap
		):
			cluster_end += 1
		var cluster_farthest: float = float(rows[cluster_end - 1]["distance"])
		for index: int in range(cluster_start, cluster_end):
			var row: Dictionary = rows[index]
			var speed: float = maxf(float(row["speed"]), 0.01)
			var slowest_speed: float = maxf(slowest, 0.01)
			# Only genuinely faster units are throttled; equal-speed formations
			# all advance together (prevents one blocked unit freezing peers).
			if speed <= slowest_speed * 1.05:
				movers.append(int(row["entity_id"]))
				continue
			var ratio: float = clampf(speed / slowest_speed, 1.0, 2.0)
			var allowed_lead: float = maxf(lead_distance, 0.0) * ratio
			if float(row["distance"]) >= cluster_farthest - allowed_lead - 0.001:
				movers.append(int(row["entity_id"]))
		cluster_start = cluster_end
	movers.sort()
	return movers


## Two-layer assault slot plan when a wave is within 14 m of its target:
## melee roles take the front rank, ranged/siege/support stand 4.5 m behind.
## Entries: `{entity_id, role}`. Facing points from the group toward the target.
static func assault_slots(
	entries: Array,
	target_position: Vector3,
	facing: Vector3,
	front_standoff: float = ASSAULT_FRONT_STANDOFF,
	rear_offset: float = ASSAULT_REAR_OFFSET,
	spacing: float = ASSAULT_SLOT_SPACING
) -> Dictionary:
	var result: Dictionary = {}
	if not target_position.is_finite() or entries.is_empty():
		return result
	var forward: Vector3 = Vector3(facing.x, 0.0, facing.z)
	if forward.length_squared() <= 0.000001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var right: Vector3 = Vector3(-forward.z, 0.0, forward.x)
	var front_center: Vector3 = target_position - forward * maxf(front_standoff, 0.0)
	var rear_center: Vector3 = front_center - forward * maxf(rear_offset, 0.0)
	var front_ids: Array[int] = []
	var rear_ids: Array[int] = []
	for raw: Variant in entries:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw as Dictionary
		var entity_id: int = int(entry.get("entity_id", 0))
		if entity_id <= 0:
			continue
		var role: StringName = StringName(String(entry.get("role", &"infantry")))
		var is_rear: bool = role == &"ranged" or role == &"siege" or role == &"support"
		if is_rear:
			rear_ids.append(entity_id)
		else:
			front_ids.append(entity_id)
	front_ids.sort()
	rear_ids.sort()
	for index: int in range(front_ids.size()):
		var lateral: float = (float(index) - float(front_ids.size() - 1) * 0.5) * maxf(spacing, 0.1)
		result[front_ids[index]] = front_center + right * lateral
	for index2: int in range(rear_ids.size()):
		var lateral2: float = (float(index2) - float(rear_ids.size() - 1) * 0.5) * maxf(spacing, 0.1)
		result[rear_ids[index2]] = rear_center + right * lateral2
	return result


## --- Local power-ratio retreat / hero emergency -------------------------------

## Sum of active combat power (health * DPS) for entries shaped
## `{health, attack_damage, attack_interval}`. Non-finite/negative ignored.
static func combat_power(entries: Array) -> float:
	var total: float = 0.0
	for raw: Variant in entries:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw as Dictionary
		var health: float = float(entry.get("health", 0.0))
		var damage: float = float(entry.get("attack_damage", 0.0))
		var interval: float = float(entry.get("attack_interval", 1.0))
		if not is_finite(health) or health <= 0.0:
			continue
		if not is_finite(damage) or damage <= 0.0:
			continue
		var dps: float = damage / maxf(interval if is_finite(interval) and interval > 0.0 else 1.0, 0.01)
		total += health * dps
	return total


static func local_power_ratio(own_entries: Array, enemy_entries: Array) -> float:
	var own_power: float = combat_power(own_entries)
	var enemy_power: float = combat_power(enemy_entries)
	if enemy_power <= 0.0:
		return 0.0 if own_power <= 0.0 else INF
	return own_power / enemy_power


## Local retreat: power ratio < 0.65 and a friendly tower/Town Center within
## 25 m, only for profiles with retreat enabled.
static func should_local_power_retreat(
	own_entries: Array,
	enemy_entries: Array,
	friendly_shelter_near: bool,
	retreat_enabled: bool
) -> bool:
	if not retreat_enabled or not friendly_shelter_near:
		return false
	if own_entries.is_empty() or enemy_entries.is_empty():
		return false
	return local_power_ratio(own_entries, enemy_entries) < POWER_RETREAT_THRESHOLD


## Nearest completed friendly Watchtower/Town Center within [param radius] of
## [param position]. Entries: `{entity_id?, building_id, position, alive?,
## constructed?, definition?}`. Returns `{}` when none is inside the radius.
static func pick_retreat_shelter(
	buildings: Array, position: Vector3, radius: float = RETREAT_TOWER_RADIUS
) -> Dictionary:
	if not position.is_finite():
		return {}
	var best: Dictionary = {}
	var best_distance: float = INF
	for raw: Variant in buildings:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw as Dictionary
		if bool(entry.get("alive", true)) == false or bool(entry.get("constructed", true)) == false:
			continue
		var building_id: StringName = StringName(String(entry.get("building_id", &"")))
		var is_shelter: bool = building_id == &"building.town_center" or String(building_id).contains("tower")
		if not is_shelter:
			continue
		var raw_position: Variant = entry.get("position", null)
		if not (raw_position is Vector3) or not (raw_position as Vector3).is_finite():
			continue
		var target: Vector3 = raw_position as Vector3
		var distance: float = Vector2(position.x - target.x, position.z - target.z).length()
		if distance > maxf(radius, 0.0):
			continue
		var entity_id: int = int(entry.get("entity_id", 0))
		if (
			best.is_empty() or distance < best_distance - 0.0001
			or (absf(distance - best_distance) <= 0.0001 and entity_id < int(best.get("entity_id", 0)))
		):
			best = entry.duplicate()
			best["distance"] = distance
			best_distance = distance
	return best


static func hero_emergency_threshold(has_relic: bool) -> float:
	return HERO_RELIC_RETREAT_HEALTH_RATIO if has_relic else HERO_RETREAT_HEALTH_RATIO


## True when the hero should automatically cast Mend or retreat (health below
## 25%, or below 40% while carrying a relic).
static func should_hero_emergency(health_ratio: float, has_relic: bool) -> bool:
	if not is_finite(health_ratio) or health_ratio <= 0.0:
		return false
	return health_ratio < hero_emergency_threshold(has_relic)
