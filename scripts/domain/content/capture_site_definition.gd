class_name CaptureSiteDefinition
extends BaseResource
## Data-driven strategic capture site definition (P0-04 territory control).
##
## A site is a circular area on the map. A team captures it by keeping eligible
## living land units inside [member capture_radius] for [member capture_seconds]
## (single unit baseline; extra units up to [member max_capturers] speed it up
## linearly). Owned sites grant [member score_per_second] to the owning team and
## an optional [member wood_per_interval] / [member gold_per_interval] /
## [member food_per_interval] trickle every [member income_interval] seconds.
## Runtime state (owner, progress, contested flag) never lives on this shared
## definition — it belongs to [TerritoryService].

const POLICY_HOLD: StringName = &"hold"
const POLICY_DECAY: StringName = &"decay"
const POLICIES: Array[StringName] = [POLICY_HOLD, POLICY_DECAY]
const MIN_CAPTURE_RADIUS: float = 1.5
const MAX_CAPTURE_RADIUS: float = 12.0
const MIN_CAPTURE_SECONDS: float = 1.0
const MAX_CAPTURE_SECONDS: float = 120.0
const INCOME_KINDS: Array[StringName] = [&"wood", &"gold", &"food"]

## Stable identifier (e.g. &"site.crossroads"); never derived from display name.
@export var site_id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
## Horizontal capture radius in metres around the site centre.
@export_range(1.5, 12.0, 0.1) var capture_radius: float = 4.5
## Seconds for a single eligible unit to capture a neutral site.
@export_range(1.0, 120.0, 0.1) var capture_seconds: float = 10.0
## Contested policy: &"hold" freezes progress, &"decay" bleeds it at
## [member contested_decay_per_second] per second.
@export var contested_policy: StringName = POLICY_HOLD
## Progress (0..1 scale) lost per second while contested under &"decay".
@export_range(0.0, 1.0, 0.01) var contested_decay_per_second: float = 0.1
## Progress (0..1 scale) lost per second when an unfinished capture is
## abandoned or cleared by the owning team.
@export_range(0.0, 1.0, 0.01) var progress_decay_per_second: float = 0.15
## Maximum units per team counted toward capture speed (presence cap).
@export_range(1, 32, 1) var max_capturers: int = 4
## Score granted to the owning team each second.
@export_range(0.0, 50.0, 0.1) var score_per_second: float = 1.0
## Optional income trickle granted to every active player of the owning team.
@export_range(0, 1000, 1) var wood_per_interval: int = 0
@export_range(0, 1000, 1) var gold_per_interval: int = 0
@export_range(0, 1000, 1) var food_per_interval: int = 0
## Seconds between income payments.
@export_range(0.5, 300.0, 0.5) var income_interval: float = 10.0
## Deterministic placement order on the map (ascending, ties by site_id).
@export var order: int = 0


func get_resource_id() -> StringName:
	return site_id


func get_policy() -> StringName:
	return contested_policy if POLICIES.has(contested_policy) else POLICY_HOLD


func has_income() -> bool:
	return wood_per_interval > 0 or gold_per_interval > 0 or food_per_interval > 0


## Validated non-empty income payload, e.g. {"wood": 20, "gold": 0, "food": 10}.
func get_income_per_interval() -> Dictionary:
	return {
		"wood": maxi(wood_per_interval, 0),
		"gold": maxi(gold_per_interval, 0),
		"food": maxi(food_per_interval, 0),
	}


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	var id_text: String = String(site_id).strip_edges()
	if id_text.is_empty():
		errors.append("site_id must not be empty.")
	elif id_text != String(site_id):
		errors.append("site_id must not have leading or trailing whitespace.")
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty.")
	if not is_finite(capture_radius) or capture_radius < MIN_CAPTURE_RADIUS or capture_radius > MAX_CAPTURE_RADIUS:
		errors.append("capture_radius must be within %.1f..%.1f m." % [MIN_CAPTURE_RADIUS, MAX_CAPTURE_RADIUS])
	if not is_finite(capture_seconds) or capture_seconds < MIN_CAPTURE_SECONDS or capture_seconds > MAX_CAPTURE_SECONDS:
		errors.append("capture_seconds must be within %.1f..%.1f s." % [MIN_CAPTURE_SECONDS, MAX_CAPTURE_SECONDS])
	if not POLICIES.has(contested_policy):
		errors.append("contested_policy must be %s or %s." % [POLICY_HOLD, POLICY_DECAY])
	if not is_finite(contested_decay_per_second) or contested_decay_per_second < 0.0 or contested_decay_per_second > 1.0:
		errors.append("contested_decay_per_second must be within 0..1.")
	if not is_finite(progress_decay_per_second) or progress_decay_per_second < 0.0 or progress_decay_per_second > 1.0:
		errors.append("progress_decay_per_second must be within 0..1.")
	if max_capturers < 1 or max_capturers > 32:
		errors.append("max_capturers must be within 1..32.")
	if not is_finite(score_per_second) or score_per_second < 0.0 or score_per_second > 50.0:
		errors.append("score_per_second must be within 0..50.")
	if wood_per_interval < 0 or gold_per_interval < 0 or food_per_interval < 0:
		errors.append("income amounts must not be negative.")
	if not is_finite(income_interval) or income_interval < 0.5 or income_interval > 300.0:
		errors.append("income_interval must be within 0.5..300 s.")
	if has_income() and capture_radius <= 0.0:
		errors.append("income sites need a positive capture_radius.")
	if not has_valid_icon():
		errors.append("icon_path does not exist: %s" % icon_path)
	return errors
