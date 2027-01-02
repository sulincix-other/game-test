class_name HeroRpgRules
extends RefCounted
## Pure, deterministic rules for skirmish hero RPG progression and relics.
##
## XP curve and level-up stat bonuses reuse [HeroProgression] so the authored
## [HeroDefinition] fields (`max_level`, `base_xp_to_level`,
## `xp_growth_multiplier`) stay the single source of truth. This class owns the
## XP source table, award validation, relic effect summary copy, pickup/channel
## constants, armor math and drop offset helpers so the world, HUD and tests
## share identical numbers.

# --- XP sources --------------------------------------------------------------
const SOURCE_KILL_UNIT: StringName = &"kill_unit"
const SOURCE_KILL_BUILDING: StringName = &"kill_building"
const SOURCE_SITE_CAPTURE: StringName = &"site_capture"
const SOURCE_OBJECTIVE: StringName = &"objective"

const XP_KILL_UNIT: int = 25
const XP_KILL_BUILDING: int = 60
const XP_SITE_CAPTURE: int = 50
const XP_OBJECTIVE: int = 75

## Canonical XP reward per source. Tests, world hooks and documentation read
## this table instead of duplicating magic numbers.
const XP_BY_SOURCE: Dictionary = {
	SOURCE_KILL_UNIT: XP_KILL_UNIT,
	SOURCE_KILL_BUILDING: XP_KILL_BUILDING,
	SOURCE_SITE_CAPTURE: XP_SITE_CAPTURE,
	SOURCE_OBJECTIVE: XP_OBJECTIVE,
}
## Allowed award sources; unknown/refund/cheat sources are rejected.
const VALID_SOURCES: Array[StringName] = [
	SOURCE_KILL_UNIT, SOURCE_KILL_BUILDING, SOURCE_SITE_CAPTURE, SOURCE_OBJECTIVE,
]
## Technical anti-cheat bound for a single [SkirmishHeroRpgService.award_hero_xp]
## call. Larger requests are rejected, never clamped, so callers fail loudly.
const MAX_XP_AWARD: int = 500

# --- Relics / pickups ---------------------------------------------------------
## Hero must be within this planar radius of a relic pickup to channel it.
const PICKUP_RADIUS: float = 2.5
## Seconds a living hero must remain in range before auto-equipping a relic.
const PICKUP_CHANNEL_SECONDS: float = 1.0
## Deterministic pickup placement keeps clear of every player spawn / hero
## spawn by at least this planar distance.
const PICKUP_MIN_SPAWN_DISTANCE: float = 12.0
## Minimum planar spacing between two relic pickups on the map.
const PICKUP_MIN_SPACING: float = 5.0
## AI heroes only divert to a relic site inside this safe radius of themselves.
const AI_RELIC_SEEK_RADIUS: float = 5.0
## Offset radius of dropped relics when a hero dies holding several relics.
const DROP_RING_RADIUS: float = 1.1
## Seconds after a relic drop before all minimaps receive its location ping.
const DROP_PING_DELAY_SECONDS: float = 15.0
const CHANNEL_EPSILON: float = 0.0001

# --- Relic effect keys / formatting ------------------------------------------
const BONUS_DISPLAY_ORDER: Array[String] = [
	"gold_income_multiplier",
	"move_speed_multiplier",
	"armor_multiplier",
	"building_health_multiplier",
	"hero_aura_radius_multiplier",
	"mana_per_second",
	"ranged_range_bonus",
	"lifesteal_fraction",
]
const BONUS_LABELS: Dictionary = {
	"gold_income_multiplier": "gold income",
	"move_speed_multiplier": "unit move speed",
	"armor_multiplier": "armor",
	"building_health_multiplier": "building health",
	"hero_aura_radius_multiplier": "command aura radius",
	"ranged_range_bonus": "ranged range",
	"lifesteal_fraction": "hero lifesteal",
	"mana_per_second": "mana per second",
}
const MULTIPLIER_KEYS: Array[String] = [
	"gold_income_multiplier", "move_speed_multiplier", "armor_multiplier",
	"building_health_multiplier", "hero_aura_radius_multiplier", "lifesteal_fraction",
]
const FLAT_KEYS: Array[String] = ["mana_per_second", "ranged_range_bonus"]

## Reason codes shared by the service/world public APIs.
const REASON_OK: StringName = &""
const REASON_HEROES_DISABLED: StringName = &"heroes_disabled"
const REASON_MATCH_OVER: StringName = &"match_over"
const REASON_ELIMINATED: StringName = &"eliminated"
const REASON_NO_HERO: StringName = &"no_hero"
const REASON_HERO_DEAD: StringName = &"hero_dead"
const REASON_INVALID_SOURCE: StringName = &"invalid_source"
const REASON_INVALID_AMOUNT: StringName = &"invalid_amount"
const REASON_MAX_LEVEL: StringName = &"max_level"
const REASON_UNKNOWN_PICKUP: StringName = &"unknown_pickup"
const REASON_TOO_FAR: StringName = &"too_far"
const REASON_INVALID_HERO: StringName = &"invalid_hero"
const REASON_RELIC_OWNED: StringName = &"relic_owned"
const REASON_SLOTS_FULL: StringName = &"relic_slots_full"
const REASON_UNKNOWN_RELIC: StringName = &"unknown_relic"

const HERO_ARMOR_MIN_DAMAGE_FRACTION: float = 0.25


## Default XP amount for [param source], or 0 for unknown sources.
static func get_xp_for_source(source: StringName) -> int:
	return int(XP_BY_SOURCE.get(source, 0))


## True when [param source] is an allowed XP award channel.
static func is_valid_source(source: StringName) -> bool:
	return VALID_SOURCES.has(source)


## Validates one award request. Returns [constant REASON_OK] or the failure code.
static func validate_award(amount: int, source: StringName) -> StringName:
	if not is_valid_source(source):
		return REASON_INVALID_SOURCE
	if amount <= 0 or amount > MAX_XP_AWARD:
		return REASON_INVALID_AMOUNT
	return REASON_OK


## XP table rows for inspect/documentation: `[{level, xp_to_next, cumulative}]`
## for each level of [param definition] (empty when unavailable).
static func build_xp_table(definition: HeroDefinition = null) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var max_level: int = HeroProgression.get_max_level_for(definition)
	for level: int in range(HeroProgression.MIN_LEVEL, max_level + 1):
		rows.append({
			"level": level,
			"xp_to_next": HeroProgression.get_xp_to_next_for_level(level, definition),
			"cumulative": HeroProgression.get_cumulative_xp_for(level, definition),
		})
	return rows


## Maps a relic armor multiplier bonus (+0.10 Armor) to incoming damage.
## A bonus of 0 leaves damage unchanged; invalid/negative values are neutral.
static func apply_relic_armor(amount: float, armor_multiplier_bonus: float) -> float:
	if not is_finite(amount) or amount <= 0.0:
		return 0.0
	var bonus: float = armor_multiplier_bonus if is_finite(armor_multiplier_bonus) and armor_multiplier_bonus > 0.0 else 0.0
	return amount / (1.0 + bonus)


## Flat hero level armor bonus: reduces incoming damage by [param armor_bonus]
## with a floor of [constant HERO_ARMOR_MIN_DAMAGE_FRACTION] of the original hit.
static func apply_hero_armor_bonus(amount: float, armor_bonus: float) -> float:
	if not is_finite(amount) or amount <= 0.0:
		return 0.0
	if not is_finite(armor_bonus) or armor_bonus <= 0.0:
		return amount
	return maxf(amount - armor_bonus, amount * HERO_ARMOR_MIN_DAMAGE_FRACTION)


## Formats one relic bonus key/value as UI copy, e.g. "+10% gold income".
static func describe_bonus(key: String, value: float) -> String:
	if not is_finite(value) or value <= 0.0:
		return ""
	if key == "mana_per_second":
		return "+%s mana per second" % format_number(value)
	if key == "ranged_range_bonus":
		return "+%s m ranged range" % format_number(value)
	if MULTIPLIER_KEYS.has(key):
		return "+%s%% %s" % [format_number(value * 100.0), String(BONUS_LABELS.get(key, key.replace("_", " ")))]
	var label: String = String(BONUS_LABELS.get(key, key.replace("_", " ")))
	return "+%s %s" % [format_number(value), label]


## Deterministic comma-separated summary of a relic bonus dictionary.
static func summarize_bonuses(bonuses: Dictionary) -> String:
	var parts: Array[String] = []
	for raw_key: Variant in bonuses.keys():
		var key: String = String(raw_key)
		if not BONUS_DISPLAY_ORDER.has(key):
			parts.append(describe_bonus(key, _as_float(bonuses[raw_key])))
	var ordered: Array[String] = []
	for key: String in BONUS_DISPLAY_ORDER:
		if not bonuses.has(key):
			continue
		var text: String = describe_bonus(key, _as_float(bonuses[key]))
		if not text.is_empty():
			ordered.append(text)
	for text: String in parts:
		if not text.is_empty():
			ordered.append(text)
	return ", ".join(ordered)


## Per-bonus rows for the inspect page: `[{key, value, text}]` in stable order.
static func describe_bonus_rows(bonuses: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var keys: Array[String] = []
	for key: String in BONUS_DISPLAY_ORDER:
		if bonuses.has(key):
			keys.append(key)
	for raw_key: Variant in bonuses.keys():
		var extra: String = String(raw_key)
		if not keys.has(extra):
			keys.append(extra)
	for key: String in keys:
		var amount: float = _as_float(bonuses[key])
		if amount <= 0.0:
			continue
		rows.append({"key": key, "value": amount, "text": describe_bonus(key, amount)})
	return rows


## Deterministic small-ring offsets (XZ) for dropping [param count] relics at a
## death position; the first relic drops at the exact death point.
static func get_drop_offsets(count: int) -> Array[Vector3]:
	var offsets: Array[Vector3] = []
	if count <= 0:
		return offsets
	offsets.append(Vector3.ZERO)
	for index: int in range(1, count):
		var angle: float = TAU * float(index - 1) / float(maxi(count - 1, 1))
		offsets.append(Vector3(cos(angle) * DROP_RING_RADIUS, 0.0, sin(angle) * DROP_RING_RADIUS))
	return offsets


## PQ helper: true when two positions are within planar [param radius] (Y ignored).
static func is_within_pickup_radius(a: Vector3, b: Vector3, radius: float = PICKUP_RADIUS) -> bool:
	if not (is_finite(a.x) and is_finite(a.z) and is_finite(b.x) and is_finite(b.z)):
		return false
	if not is_finite(radius) or radius <= 0.0:
		return false
	return planar_distance(a, b) <= radius + CHANNEL_EPSILON


## Planar XZ distance between [param a] and [param b].
static func planar_distance(a: Vector3, b: Vector3) -> float:
	if not (is_finite(a.x) and is_finite(a.z) and is_finite(b.x) and is_finite(b.z)):
		return INF
	return Vector2(a.x - b.x, a.z - b.z).length()


## World pickups to choose from: relic ids in deterministic alphabetical order.
static func sort_relic_ids(ids: Array) -> Array[StringName]:
	var sorted: Array[StringName] = []
	for raw: Variant in ids:
		if raw is StringName or raw is String:
			sorted.append(StringName(raw))
	sorted.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return sorted


## Compact numeric formatting: integers lose the decimal, others keep 2 places.
static func format_number(value: float) -> String:
	if not is_finite(value):
		return "0"
	var rounded: float = snappedf(value, 0.01)
	if is_equal_approx(rounded, round(rounded)):
		return str(int(round(rounded)))
	return str(rounded)


static func _as_float(raw: Variant) -> float:
	if raw is float or raw is int:
		return float(raw)
	return 0.0
