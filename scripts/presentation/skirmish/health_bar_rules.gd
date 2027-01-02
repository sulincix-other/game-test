class_name HealthBarRules
extends RefCounted
## Pure presentation rules for world-space entity health bars (Wars of Zurna).
##
## Decides WHEN a building or soldier needs a contextual health bar, how bars
## are ranked when many are visible, and the screen/world geometry used to
## draw them. Contains no scene-tree access and never mutates gameplay state:
## [WorldHealthBarLayer] feeds it read-only [Observation] snapshots polled from
## the authoritative world and renders the result.
##
## Visibility summary (see docs/integration/world_health_bars.md for matrix):
## - Buildings: under construction, upgrading, damaged, recently damaged
##   (3.0 s linger), or just completed (2.5 s linger). Full-health finished
##   buildings with no recent events stay clean even when selected (the HUD
##   selection card already shows their health).
## - Soldiers (non-worker units, including ships and enemy/allied heroes):
##   selected, attacking (attack task / attack cooldown), damaged, or within
##   4.0 s of the last attack/damage event. The local hero hides its bar while
##   hero mode is active (the hero overlay card shows health). Workers and
##   resource nodes/animals never get bars.

const KIND_UNIT: StringName = &"unit"
const KIND_BUILDING: StringName = &"building"
const ATTACK_TASK_ID: StringName = &"attack"

## A soldier keeps its bar this long after its last attack task / cooldown /
## damage event (covers post-fight fade-out and heal-to-full after a hit).
const UNIT_COMBAT_LINGER: float = 4.0
## A building keeps its bar this long after its last health drop (heal linger).
const BUILDING_DAMAGE_LINGER: float = 3.0
## A freshly completed building shows its bar this long even at full health.
const BUILDING_COMPLETE_LINGER: float = 2.5
## Ratio shortfall above which an entity counts as damaged (full health = 1.0).
const DAMAGED_EPSILON: float = 0.005
## Ratio drop required to register a new damage event between two polls.
const HEALTH_DROP_EPSILON: float = 0.0005
## Attack cooldown remaining above which the unit recently attacked.
const ATTACK_COOLDOWN_EPSILON: float = 0.001
## Fade timings (seconds). Keep short so bars feel responsive, never flickery.
const FADE_IN_SECONDS: float = 0.15
const FADE_OUT_SECONDS: float = 0.22
## Hard cap on simultaneously drawn bars (highest priority wins).
const MAX_VISIBLE_BARS: int = 64
## Off-screen anchors outside the viewport by more than this are not drawn.
const SCREEN_MARGIN: float = 28.0

## Bar pixel metrics. Height is the fill row; border wraps every row.
const BAR_BORDER_WIDTH: float = 2.0
const BAR_HEIGHT_NORMAL: float = 5.0
const BAR_HEIGHT_EMPHASIS: float = 7.0
const BAR_SECONDARY_HEIGHT: float = 3.0
const BAR_SECONDARY_GAP: float = 1.0

## Base pixel widths before camera-distance zoom scaling.
const UNIT_BAR_WIDTH: float = 38.0
const UNIT_LARGE_BAR_WIDTH: float = 44.0
const HERO_BAR_WIDTH: float = 46.0
const BUILDING_BAR_MIN_WIDTH: float = 56.0
const BUILDING_BAR_MAX_WIDTH: float = 84.0
## Camera-distance zoom mapping: closer camera -> slightly larger bars.
const ZOOM_NEAR_DISTANCE: float = 12.0
const ZOOM_FAR_DISTANCE: float = 60.0
const ZOOM_NEAR_SCALE: float = 1.15
const ZOOM_FAR_SCALE: float = 0.85
const UNIT_BAR_MIN_WIDTH: float = 26.0
const UNIT_BAR_MAX_WIDTH: float = 56.0
const BUILDING_BAR_MIN_SCALED_WIDTH: float = 48.0
const BUILDING_BAR_MAX_SCALED_WIDTH: float = 96.0

## World anchor heights in metres above the entity origin (terrain/water y).
## Tuned to the scaled placeholder visuals in [ModelScalePolicy]:
## - humanoid headgear tops ~1.5-2.0 m (spears/banners may reach higher)
## - mounted riders / siege engines ~2.2-3.0 m tall
## - heroes share the human 0.80x scale (~1.8-2.0 m body, mounted hero rises
##   on the warhorse to ~2.7 m)
## - ships per hull/mast key ~1.9-4.4 m top (see NAVAL_ANCHOR_HEIGHTS)
const UNIT_ANCHOR_HEIGHT: float = 2.1
const UNIT_LARGE_ANCHOR_HEIGHT: float = 2.95
const BEAST_ANCHOR_HEIGHT: float = 1.6
const NAVAL_ANCHOR_HEIGHT: float = 2.9
const HERO_ANCHOR_HEIGHT: float = UNIT_ANCHOR_HEIGHT
const HERO_MOUNTED_ANCHOR_HEIGHT: float = 2.7
## Per-key naval anchor heights above the waterline: scaled mast top plus
## ~0.2-0.4 m clearance (fishing boat 1.91 m top .. flagship 4.44 m top).
const NAVAL_ANCHOR_HEIGHTS: Dictionary = {
	&"unit.fishing_boat": 2.3,
	&"unit.scout_skiff": 2.6,
	&"unit.fire_ship": 2.6,
	&"unit.ram_ship": 2.8,
	&"unit.turtle_ship": 3.05,
	&"unit.transport_ship": 3.3,
	&"unit.war_galley": 3.4,
	&"unit.ballista_galley": 3.4,
	&"unit.merchant_cog": 3.7,
	&"unit.bombard_galleon": 4.45,
	&"unit.flagship": 4.63,
}
## Large-unit threshold on selection radius (mounted/siege >= 0.9, foot 0.55;
## naval radii 0.9-2.1 are matched by the naval branch before this check).
const LARGE_UNIT_RADIUS: float = 0.7
## Clearance above a building's measured visual top (metres) so the bar floats
## above the roof instead of crossing it in the RTS projection.
const BUILDING_VISUAL_MARGIN: float = 0.9
## Building fallback anchor when no visual AABB is available (metres).
const BUILDING_FALLBACK_BASE_HEIGHT: float = 2.6
const BUILDING_FALLBACK_PER_FOOTPRINT: float = 0.8
const BUILDING_MIN_ANCHOR_HEIGHT: float = 1.9
const BUILDING_MAX_ANCHOR_HEIGHT: float = 9.5
## Unit bar base width grows with radius above this reference (mounted/siege
## stay 44 px; capital ships reach ~53 px before zoom/clamp).
const UNIT_LARGE_BAR_WIDTH_REFERENCE_RADIUS: float = 1.0
const UNIT_RADIUS_BAR_WIDTH_GAIN: float = 8.0
const UNIT_LARGE_BAR_BASE_MAX: float = 56.0


## Read-only snapshot of one entity used to decide and size its bar.
class Observation:
	extends RefCounted

	var entity_id: int = 0
	var kind: StringName = KIND_UNIT
	var owner_player_id: int = 0
	var hostile: bool = false
	var alive: bool = true
	var visible_to_local: bool = true
	var health: float = 0.0
	var max_health: float = 1.0
	var health_ratio: float = 1.0
	## Seconds since the last ratio drop (large when never damaged).
	var elapsed_since_damage: float = 1000000.0
	## Seconds since last attack task / cooldown / damage event.
	var elapsed_since_combat: float = 1000000.0
	## Seconds since construction finished (large for pre-built entities).
	var elapsed_since_completed: float = 1000000.0
	var constructed: bool = true
	var construction_progress: float = 1.0
	var upgrade_progress: float = 0.0
	var selected: bool = false
	var in_attack_task: bool = false
	var attack_cooldown_active: bool = false
	var is_worker: bool = false
	var is_hero: bool = false
	var is_local_hero: bool = false
	var hero_mode_active: bool = false
	var selection_radius: float = 0.55
	var is_naval: bool = false
	## Unit visual identity used for scaled per-key anchor resolution.
	var model_key: StringName = &""
	var unit_role: StringName = &""
	var hero_mounted: bool = false
	## Cached priority score for ranking (set by WorldHealthBarLayer each observe).
	var priority: float = -1.0
	## True when the mass observer already computed [member priority] this cycle.
	var priority_ready: bool = false

	func duplicate_observation() -> Observation:
		var copy: Observation = Observation.new()
		copy.entity_id = entity_id
		copy.kind = kind
		copy.owner_player_id = owner_player_id
		copy.hostile = hostile
		copy.alive = alive
		copy.visible_to_local = visible_to_local
		copy.health = health
		copy.max_health = max_health
		copy.health_ratio = health_ratio
		copy.elapsed_since_damage = elapsed_since_damage
		copy.elapsed_since_combat = elapsed_since_combat
		copy.elapsed_since_completed = elapsed_since_completed
		copy.constructed = constructed
		copy.construction_progress = construction_progress
		copy.upgrade_progress = upgrade_progress
		copy.selected = selected
		copy.in_attack_task = in_attack_task
		copy.attack_cooldown_active = attack_cooldown_active
		copy.is_worker = is_worker
		copy.is_hero = is_hero
		copy.is_local_hero = is_local_hero
		copy.hero_mode_active = hero_mode_active
		copy.selection_radius = selection_radius
		copy.is_naval = is_naval
		copy.model_key = model_key
		copy.unit_role = unit_role
		copy.hero_mounted = hero_mounted
		return copy


# --- Visibility decisions -----------------------------------------------------

## True when [param obs] currently needs a contextual bar (ignoring fade/cap).
static func is_bar_needed(obs: Observation) -> bool:
	if obs == null or not obs.alive or not obs.visible_to_local:
		return false
	if obs.kind == KIND_BUILDING:
		return building_bar_needed(obs)
	if obs.kind == KIND_UNIT:
		return unit_bar_needed(obs)
	return false


## Buildings: construction site, in-place upgrade, damaged, recent damage, or
## freshly completed. Selection alone does not add a building bar.
static func building_bar_needed(obs: Observation) -> bool:
	if obs == null or not obs.alive or not obs.visible_to_local:
		return false
	if not obs.constructed or obs.construction_progress < 1.0 - 0.0001:
		return true
	if obs.upgrade_progress > 0.0:
		return true
	if is_damaged_ratio(obs.health_ratio):
		return true
	if obs.elapsed_since_damage <= BUILDING_DAMAGE_LINGER + 0.0001:
		return true
	if obs.elapsed_since_completed <= BUILDING_COMPLETE_LINGER + 0.0001:
		return true
	return false


## Soldiers: selected, attacking, damaged, or recently in combat/damaged.
## Workers (including fishing boats), local hero in hero mode and all
## non-combat entities are excluded.
static func unit_bar_needed(obs: Observation) -> bool:
	if obs == null or not obs.alive or not obs.visible_to_local:
		return false
	if obs.is_worker:
		return false
	if obs.is_local_hero and obs.hero_mode_active:
		return false
	if obs.selected:
		return true
	if obs.in_attack_task or obs.attack_cooldown_active:
		return true
	if obs.elapsed_since_combat <= UNIT_COMBAT_LINGER + 0.0001:
		return true
	if obs.elapsed_since_damage <= UNIT_COMBAT_LINGER + 0.0001:
		return true
	if is_damaged_ratio(obs.health_ratio):
		return true
	return false


## A ratio below full health by more than [constant DAMAGED_EPSILON].
static func is_damaged_ratio(health_ratio: float) -> bool:
	return health_ratio < 1.0 - DAMAGED_EPSILON


# --- Construction / upgrade secondary strip -----------------------------------

## Secondary progress strip kind: &"construction", &"upgrade" or &"" (none).
static func secondary_kind(obs: Observation) -> StringName:
	if obs == null or obs.kind != KIND_BUILDING:
		return &""
	var under_construction: bool = (
		not obs.constructed or obs.construction_progress < 1.0 - 0.0001
	)
	if under_construction:
		return &"construction"
	if obs.upgrade_progress > 0.0:
		return &"upgrade"
	return &""


## Progress in 0..1 for the secondary strip (0.0 when none applies).
static func secondary_progress(obs: Observation) -> float:
	if obs == null:
		return 0.0
	var kind: StringName = secondary_kind(obs)
	if kind == &"construction":
		return clampf(obs.construction_progress, 0.0, 1.0)
	if kind == &"upgrade":
		return clampf(obs.upgrade_progress, 0.0, 1.0)
	return 0.0


## Clamped health fill ratio in 0..1.
static func health_fill_ratio(obs: Observation) -> float:
	if obs == null:
		return 0.0
	if obs.max_health > 0.0 and is_finite(obs.max_health):
		return clampf(obs.health / obs.max_health, 0.0, 1.0)
	return clampf(obs.health_ratio, 0.0, 1.0)


# --- Priority + cap -----------------------------------------------------------

## Deterministic importance score (higher draws first and survives the cap).
## Selected/combat/construction units and buildings rank above lingering bars.
static func priority(obs: Observation) -> float:
	if not is_bar_needed(obs):
		return -1.0
	var damage: float = clampf(1.0 - health_fill_ratio(obs), 0.0, 1.0)
	var score: float = 0.0
	if obs.selected:
		score += 25.0
	if obs.kind == KIND_BUILDING:
		var secondary: StringName = secondary_kind(obs)
		if secondary == &"construction":
			score += 50.0
		elif secondary == &"upgrade":
			score += 46.0
		if damage > 0.0:
			score += 24.0 + damage * 40.0
		if obs.elapsed_since_damage <= BUILDING_DAMAGE_LINGER + 0.0001:
			score += 6.0 * _linger_fraction(obs.elapsed_since_damage, BUILDING_DAMAGE_LINGER)
		if obs.elapsed_since_completed <= BUILDING_COMPLETE_LINGER + 0.0001:
			score += 6.0 + 8.0 * _linger_fraction(
				obs.elapsed_since_completed, BUILDING_COMPLETE_LINGER
			)
		return score
	# Units.
	if obs.in_attack_task or obs.attack_cooldown_active:
		score += 30.0
	if damage > 0.0:
		score += 12.0 + damage * 28.0
	if obs.elapsed_since_combat <= UNIT_COMBAT_LINGER + 0.0001:
		score += 6.0 * _linger_fraction(obs.elapsed_since_combat, UNIT_COMBAT_LINGER)
	if obs.elapsed_since_damage <= UNIT_COMBAT_LINGER + 0.0001:
		score += 4.0 * _linger_fraction(obs.elapsed_since_damage, UNIT_COMBAT_LINGER)
	if obs.is_hero:
		score += 4.0
	return score


## Returns the highest-priority bars, at most [param max_bars], ordered by
## priority descending then entity id ascending (fully deterministic).
static func rank_observations(
	observations: Array[Observation],
	max_bars: int = MAX_VISIBLE_BARS
) -> Array[Observation]:
	var ranked: Array[Observation] = []
	for obs: Observation in observations:
		if obs != null and is_bar_needed(obs):
			ranked.append(obs)
	ranked.sort_custom(func(a: Observation, b: Observation) -> bool:
		var pa: float = priority(a)
		var pb: float = priority(b)
		if not is_equal_approx(pa, pb):
			return pa > pb
		return a.entity_id < b.entity_id
	)
	var limit: int = maxi(max_bars, 0)
	if ranked.size() > limit:
		ranked.resize(limit)
	return ranked


static func _linger_fraction(elapsed: float, linger: float) -> float:
	if linger <= 0.0:
		return 0.0
	return clampf(1.0 - elapsed / linger, 0.0, 1.0)


# --- Fade ---------------------------------------------------------------------

## Advances a fade alpha toward 1 (needed) or 0 (not needed) by [param delta].
static func fade_step(alpha: float, needed: bool, delta: float) -> float:
	var current: float = clampf(alpha, 0.0, 1.0)
	var step: float = maxf(delta, 0.0)
	if needed:
		if FADE_IN_SECONDS <= 0.0:
			return 1.0
		return minf(current + step / FADE_IN_SECONDS, 1.0)
	if FADE_OUT_SECONDS <= 0.0:
		return 0.0
	return maxf(current - step / FADE_OUT_SECONDS, 0.0)


# --- Geometry -----------------------------------------------------------------

## Camera-distance zoom factor applied to bar widths.
static func zoom_scale(camera_distance: float) -> float:
	if not is_finite(camera_distance):
		return 1.0
	var span: float = ZOOM_FAR_DISTANCE - ZOOM_NEAR_DISTANCE
	if span <= 0.0:
		return 1.0
	var t: float = clampf((camera_distance - ZOOM_NEAR_DISTANCE) / span, 0.0, 1.0)
	return lerpf(ZOOM_NEAR_SCALE, ZOOM_FAR_SCALE, t)


## Pixel width for a soldier bar (large units = radius >= 0.7, heroes wider,
## capital ships slightly wider than escorts).
static func unit_bar_width(selection_radius: float, is_hero: bool, zoom: float) -> float:
	var base: float = UNIT_BAR_WIDTH
	if is_hero:
		base = HERO_BAR_WIDTH
	elif selection_radius >= LARGE_UNIT_RADIUS:
		var radius_extra: float = maxf(
			selection_radius - UNIT_LARGE_BAR_WIDTH_REFERENCE_RADIUS, 0.0
		)
		base = clampf(
			UNIT_LARGE_BAR_WIDTH + radius_extra * UNIT_RADIUS_BAR_WIDTH_GAIN,
			UNIT_LARGE_BAR_WIDTH,
			UNIT_LARGE_BAR_BASE_MAX
		)
	return clampf(base * zoom, UNIT_BAR_MIN_WIDTH, UNIT_BAR_MAX_WIDTH)


## Pixel width for a building bar, driven by its footprint.
static func building_bar_width(footprint: Vector2, zoom: float) -> float:
	var foot: float = maxf(maxf(footprint.x, footprint.y), 0.0)
	var base: float = clampf(
		foot * 11.0 + 32.0, BUILDING_BAR_MIN_WIDTH, BUILDING_BAR_MAX_WIDTH
	)
	return clampf(base * zoom, BUILDING_BAR_MIN_SCALED_WIDTH, BUILDING_BAR_MAX_SCALED_WIDTH)


## Total bar height in pixels: border + health row + optional progress strip.
static func bar_height(emphasized: bool, has_secondary: bool) -> float:
	var primary: float = BAR_HEIGHT_EMPHASIS if emphasized else BAR_HEIGHT_NORMAL
	var total: float = BAR_BORDER_WIDTH * 2.0 + primary
	if has_secondary:
		total += BAR_SECONDARY_GAP + BAR_SECONDARY_HEIGHT
	return total


## Screen-space bar rectangle for an anchor point (bar sits above the anchor,
## horizontally centred on it).
static func bar_rect(anchor: Vector2, width: float, height: float) -> Rect2:
	return Rect2(anchor.x - width * 0.5, anchor.y - height, width, height)


## True while a projected anchor (with [param margin]) lies inside the viewport.
static func is_point_visible(
	screen_point: Vector2,
	viewport_size: Vector2,
	margin: float = SCREEN_MARGIN
) -> bool:
	if not is_finite(screen_point.x) or not is_finite(screen_point.y):
		return false
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return false
	return (
		screen_point.x >= -margin
		and screen_point.y >= -margin
		and screen_point.x <= viewport_size.x + margin
		and screen_point.y <= viewport_size.y + margin
	)


## World anchor height above a unit's origin (head height / above ship mast).
## [param model_key] and [param role] resolve scaled per-kind/per-ship heights;
## when absent, [param selection_radius] classifies large units as fallback.
static func unit_anchor_height(
	selection_radius: float,
	is_naval: bool,
	is_hero: bool,
	model_key: StringName = &"",
	role: StringName = &"",
	is_mounted: bool = false
) -> float:
	if is_hero or ModelScalePolicy.HERO_KEYS.has(model_key):
		if is_mounted or role == &"cavalry":
			return HERO_MOUNTED_ANCHOR_HEIGHT
		return HERO_ANCHOR_HEIGHT
	if is_naval or role == &"naval" or ModelScalePolicy.is_naval_key(model_key):
		if NAVAL_ANCHOR_HEIGHTS.has(model_key):
			return float(NAVAL_ANCHOR_HEIGHTS[model_key])
		return NAVAL_ANCHOR_HEIGHT
	if ModelScalePolicy.BEAST_KEYS.has(model_key):
		return BEAST_ANCHOR_HEIGHT
	if (
		ModelScalePolicy.MOUNTED_KEYS.has(model_key)
		or ModelScalePolicy.SIEGE_KEYS.has(model_key)
		or role == &"cavalry"
		or role == &"siege"
		or selection_radius >= LARGE_UNIT_RADIUS
	):
		return UNIT_LARGE_ANCHOR_HEIGHT
	return UNIT_ANCHOR_HEIGHT


## Building anchor height fallback derived from its footprint (no visual AABB).
static func building_fallback_anchor_height(footprint: Vector2) -> float:
	var foot: float = maxf(maxf(footprint.x, footprint.y), 0.0)
	return clampf(
		BUILDING_FALLBACK_BASE_HEIGHT + foot * BUILDING_FALLBACK_PER_FOOTPRINT,
		BUILDING_MIN_ANCHOR_HEIGHT,
		BUILDING_MAX_ANCHOR_HEIGHT
	)


## Clamped building anchor height from a measured visual top (metres + margin).
static func clamp_building_anchor_height(height: float) -> float:
	if not is_finite(height):
		return BUILDING_MIN_ANCHOR_HEIGHT
	return clampf(height, BUILDING_MIN_ANCHOR_HEIGHT, BUILDING_MAX_ANCHOR_HEIGHT)
