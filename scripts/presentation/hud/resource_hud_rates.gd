class_name ResourceHudRates
extends RefCounted
## Pure presentation model for the minimap-side resource column.
##
## Owns three pieces of state-free or self-contained logic:
## 1. A rolling-window production rate measured from wallet snapshots. Only
##    positive deltas count as production, so spending never lowers the number;
##    passive income lands in the same wallet deltas as worker deliveries.
## 2. Worker-per-resource classification (gathering vs delivering) read through
##    SkirmishWorld public APIs (get_units, get_resource_node_by_id,
##    get_building_by_id).
## 3. Tooltip and idle-worker button copy formatting.
##
## Nothing here mutates gameplay state or touches scene nodes, so every rule is
## unit-testable without a running match.

const RESOURCE_ORDER: Array[StringName] = [&"wood", &"stone", &"gold", &"food"]
const RESOURCE_LABELS: Dictionary = {
	&"wood": "Wood",
	&"stone": "Stone",
	&"gold": "Gold",
	&"food": "Food",
}
const GATHERING: StringName = &"gathering"
const DELIVERING: StringName = &"delivering"
const TOTAL: StringName = &"total"
const ACTIVITY_NONE: StringName = &""

## Rolling window used to smooth deliveries into a per-minute figure.
const RATE_WINDOW_SECONDS: float = 30.0
## Shortest divisor for the rate window so the first delivery is not spiked
## towards infinity while the match is still young.
const MIN_RATE_SPAN_SECONDS: float = 5.0

const IDLE_TOOLTIP_TEXT: String = "Select idle worker (.) — Shift+click selects all idle workers"
const IDLE_BUTTON_PREFIX: String = "Idle workers: "

var _events: Dictionary = {}
var _last_wallet: Dictionary = {}
var _first_sample: Dictionary = {}


func _init() -> void:
	reset()


## Clears every sample, event and timestamp (e.g. when a fresh match starts).
func reset() -> void:
	_events.clear()
	_last_wallet.clear()
	_first_sample.clear()
	for kind: StringName in RESOURCE_ORDER:
		var list: Array[Vector2] = []
		_events[kind] = list


# --- Rolling production rate ------------------------------------------------

## Records a wallet snapshot at [param now_seconds]. Only keys present in
## [param wallet] are sampled, so the HUD can feed wood/stone/gold and food
## independently. Negative deltas (spending) are ignored; positive deltas are
## stored as produced amounts inside the rolling window.
func sample_wallet(now_seconds: float, wallet: Dictionary) -> void:
	var now: float = maxf(now_seconds, 0.0)
	for kind: StringName in RESOURCE_ORDER:
		if not wallet.has(kind):
			continue
		var value: int = maxi(int(wallet[kind]), 0)
		if not _last_wallet.has(kind):
			_last_wallet[kind] = value
			_first_sample[kind] = now
			continue
		var delta: int = value - int(_last_wallet[kind])
		_last_wallet[kind] = value
		if delta > 0:
			var events: Array[Vector2] = _events[kind] as Array[Vector2]
			events.append(Vector2(now, float(delta)))
		_prune(kind, now)


## Convenience wrapper for sampling a single resource value.
func sample_resource(now_seconds: float, kind: StringName, value: int) -> void:
	if not RESOURCE_LABELS.has(kind):
		return
	sample_wallet(now_seconds, {kind: value})


## Unrounded production rate for [param kind] in resource units per minute at
## [param now_seconds]. Zero before the first positive delta or when the window
## holds no production.
func get_rate_per_minute(kind: StringName, now_seconds: float) -> float:
	if not RESOURCE_LABELS.has(kind):
		return 0.0
	var now: float = maxf(now_seconds, 0.0)
	_prune(kind, now)
	var events: Array[Vector2] = _events.get(kind, []) as Array[Vector2]
	if events.is_empty():
		return 0.0
	var first: float = float(_first_sample.get(kind, now))
	var span: float = clampf(now - first, MIN_RATE_SPAN_SECONDS, RATE_WINDOW_SECONDS)
	if span <= 0.0:
		return 0.0
	var total: float = 0.0
	for event: Vector2 in events:
		total += event.y
	return total / span * 60.0


## Rounded per-minute production for every column resource.
func get_rounded_rates(now_seconds: float) -> Dictionary:
	var rates: Dictionary = {}
	for kind: StringName in RESOURCE_ORDER:
		rates[kind] = roundi(maxf(get_rate_per_minute(kind, now_seconds), 0.0))
	return rates


func _prune(kind: StringName, now_seconds: float) -> void:
	if not _events.has(kind):
		return
	var events: Array[Vector2] = _events[kind] as Array[Vector2]
	var cutoff: float = now_seconds - RATE_WINDOW_SECONDS
	var kept: Array[Vector2] = []
	for event: Vector2 in events:
		if event.x >= cutoff:
			kept.append(event)
	if kept.size() != events.size():
		_events[kind] = kept


# --- Tooltip / button copy --------------------------------------------------

static func format_rate_per_minute(rate_per_minute: float) -> String:
	return "+%d / min" % roundi(maxf(rate_per_minute, 0.0))


## "Wood — +124 / min · 4 workers (3 gathering, 1 delivering)" or
## "Wood — +0 / min · no workers gathering" when no worker is assigned.
## Optional [param passive_lines] (from PassiveIncomeRules.format_hud_passive_lines)
## append one condition/status line per passive source below the worker summary.
static func format_tooltip(
	kind: StringName, rate_per_minute: float, worker_counts: Dictionary,
	passive_lines: Array[String] = []
) -> String:
	var label: String = str(RESOURCE_LABELS.get(kind, String(kind).capitalize()))
	var raw_counts: Variant = worker_counts.get(kind, {})
	var counts: Dictionary = raw_counts as Dictionary if raw_counts is Dictionary else {}
	var gathering: int = maxi(int(counts.get(GATHERING, 0)), 0)
	var delivering: int = maxi(int(counts.get(DELIVERING, 0)), 0)
	var total: int = maxi(int(counts.get(TOTAL, gathering + delivering)), gathering + delivering)
	var has_passive: bool = false
	for raw_line: String in passive_lines:
		if not raw_line.strip_edges().is_empty():
			has_passive = true
			break
	# Without passive source lines the compact legacy line stays unchanged. With
	# passive lines below, the head names the worker-gathering component so it
	# never reads as if the resource produces nothing.
	var head: String = (
		"%s — Gathering: %s" % [label, format_rate_per_minute(rate_per_minute)]
		if has_passive
		else "%s — %s" % [label, format_rate_per_minute(rate_per_minute)]
	)
	var body: String = (
		"%s (no workers gathering)" % head
		if has_passive
		else "%s · no workers gathering" % head
	)
	if total > 0:
		var noun: String = "worker" if total == 1 else "workers"
		var separator: String = " · " if not has_passive else " · "
		body = "%s%s%d %s (%d gathering, %d delivering)" % [head, separator, total, noun, gathering, delivering]
	if not has_passive:
		return body
	var lines: PackedStringArray = PackedStringArray()
	lines.append(body)
	for raw_line: String in passive_lines:
		var line: String = raw_line.strip_edges()
		if not line.is_empty():
			lines.append(line)
	return "\n".join(lines)


static func format_idle_button(idle_count: int) -> String:
	return "%s%d" % [IDLE_BUTTON_PREFIX, maxi(idle_count, 0)]


# --- Worker-per-resource classification -------------------------------------

## Maps raw harvest/carry kinds onto the four column resources. Iron and any
## unknown kind return an empty StringName (not shown in the column).
static func normalize_resource_kind(raw_kind: StringName) -> StringName:
	match raw_kind:
		&"wood", &"logs", &"tree", &"wood_stack":
			return &"wood"
		&"stone", &"gold":
			return raw_kind
		&"food", &"berry", &"sheep", &"deer", &"boar", &"fish", &"field":
			return &"food"
		_:
			return &""


## Classifies one worker entity into {"resource": StringName, "activity": StringName}.
## Resource is one of wood/stone/gold/food (or empty when the worker is idle,
## moving, building or gathering an untracked kind). Activity is "gathering"
## while assigned to harvest/tend and "delivering" while hauling cargo back.
static func classify_worker(unit: Variant, world: Variant) -> Dictionary:
	var empty: Dictionary = {"resource": &"", "activity": ACTIVITY_NONE}
	if not _is_valid_object(unit):
		return empty
	if not unit.has_method("is_worker") or not unit.has_method("get_task"):
		return empty
	if not bool(unit.call("is_worker")):
		return empty
	var task: StringName = _call_name(unit, "get_task")
	if task == &"carry":
		return {"resource": &"food", "activity": DELIVERING}
	if task != &"gather" and task != &"deliver":
		return empty
	var carried: StringName = normalize_resource_kind(_call_name(unit, "get_carried_kind"))
	var target: StringName = _target_resource_kind(unit, world)
	if task == &"gather":
		var gathered: StringName = target if target != &"" else carried
		if gathered == &"":
			return empty
		var phase: StringName = _call_name(unit, "get_gather_phase")
		var activity: StringName = DELIVERING if phase == &"to_dropoff" else GATHERING
		return {"resource": gathered, "activity": activity}
	var delivered: StringName = carried if carried != &"" else target
	if delivered == &"":
		return empty
	return {"resource": delivered, "activity": DELIVERING}


## Counts own workers per resource and activity:
## {&"wood": {&"gathering": int, &"delivering": int, &"total": int}, ...}.
static func collect_worker_counts(world: Variant, player_id: int) -> Dictionary:
	var counts: Dictionary = empty_worker_counts()
	if not _is_valid_object(world) or not world.has_method("get_units"):
		return counts
	var raw_units: Variant = world.call("get_units", player_id)
	if not (raw_units is Array):
		return counts
	for raw_unit: Variant in raw_units as Array:
		if not _is_valid_object(raw_unit):
			continue
		var unit: Variant = raw_unit
		if int(unit.get("owner_player_id")) != player_id:
			continue
		var info: Dictionary = classify_worker(unit, world)
		var kind: StringName = info.get("resource", &"") as StringName
		var activity: StringName = info.get("activity", ACTIVITY_NONE) as StringName
		if not counts.has(kind) or activity == ACTIVITY_NONE:
			continue
		var entry: Dictionary = counts[kind] as Dictionary
		if activity == GATHERING:
			entry[GATHERING] = int(entry[GATHERING]) + 1
		elif activity == DELIVERING:
			entry[DELIVERING] = int(entry[DELIVERING]) + 1
		entry[TOTAL] = int(entry[GATHERING]) + int(entry[DELIVERING])
		counts[kind] = entry
	return counts


static func empty_worker_counts() -> Dictionary:
	var counts: Dictionary = {}
	for kind: StringName in RESOURCE_ORDER:
		counts[kind] = {GATHERING: 0, DELIVERING: 0, TOTAL: 0}
	return counts


## Idle worker count derived from the world when no input controller API is
## available. Uses the same idle rule as the selection hotkeys.
static func count_idle_workers(world: Variant, player_id: int) -> int:
	if not _is_valid_object(world) or not world.has_method("get_units"):
		return 0
	var raw_units: Variant = world.call("get_units", player_id)
	if not (raw_units is Array):
		return 0
	return SkirmishSelectionHotkeys.collect_idle_worker_ids(raw_units as Array, player_id).size()


static func _target_resource_kind(unit: Variant, world: Variant) -> StringName:
	if not _is_valid_object(world) or not unit.has_method("get_task_target_id"):
		return &""
	var target_id: int = int(unit.call("get_task_target_id"))
	if target_id <= 0:
		return &""
	if world.has_method("get_resource_node_by_id"):
		var node: Variant = world.call("get_resource_node_by_id", target_id)
		if _is_valid_object(node) and node.has_method("get_gathered_kind"):
			var node_kind: StringName = normalize_resource_kind(StringName(node.call("get_gathered_kind")))
			if node_kind != &"":
				return node_kind
	if world.has_method("get_building_by_id"):
		var building: Variant = world.call("get_building_by_id", target_id)
		if _is_valid_object(building) and building.has_method("is_field") and bool(building.call("is_field")):
			return &"food"
	return &""


static func _call_name(unit: Variant, method_name: StringName) -> StringName:
	if not unit.has_method(method_name):
		return &""
	var raw: Variant = unit.call(method_name)
	if raw is StringName:
		return raw as StringName
	if raw is String:
		return StringName(raw as String)
	return &""


static func _is_valid_object(value: Variant) -> bool:
	if value == null:
		return false
	if typeof(value) != TYPE_OBJECT:
		return false
	return is_instance_valid(value)
