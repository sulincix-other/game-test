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
