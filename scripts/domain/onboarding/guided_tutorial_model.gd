class_name GuidedTutorialModel
extends RefCounted
## Pure, deterministic step tracker for the optional guided first-match tutorial.
##
## Presentation-only domain logic: the model never reads the scene tree, the
## world or the file system. Callers feed plain snapshot dictionaries (built by
## the match adapter from authoritative getters) into [method apply_snapshot];
## the model latches completed steps, cascades through steps that are already
## satisfied and reports what changed. It never grants rewards, spends
## resources or alters gameplay rules.
##
## Steps are filtered from [constant STEP_CATALOG] by the sanitized match
## options (`heroes_enabled`, `territory_enabled`). An optional
## `is_multiplayer` option swaps in online-safe copy without changing step ids,
## predicates or counts. Step copy is English and contains no ellipsis
## abbreviations.

const STEP_SELECT_WORKER: StringName = &"select_worker"
const STEP_GATHER_WOOD: StringName = &"gather_wood"
const STEP_BUILD_HOUSE: StringName = &"build_house"
const STEP_BUILD_BARRACKS: StringName = &"build_barracks"
const STEP_ADVANCE_FEUDAL: StringName = &"advance_feudal"
const STEP_UPGRADE_BARRACKS: StringName = &"upgrade_barracks"
const STEP_TRAIN_MILITARY: StringName = &"train_military"
const STEP_HERO_SKILL: StringName = &"hero_skill"
const STEP_CAPTURE_SITE: StringName = &"capture_site"
const STEP_WIN_MATCH: StringName = &"win_match"
const STEP_DESTROY_TOWN_CENTER: StringName = &"destroy_town_center"

const WOOD_TARGET: int = 20
const FEUDAL_FOOD_TARGET: int = 250
const FEUDAL_AGE_RANK: int = 2
const VETERAN_BARRACKS_TIER: int = 2
const OPTION_HEROES: String = "heroes_enabled"
const OPTION_TERRITORY: String = "territory_enabled"
const OPTION_MULTIPLAYER: String = "is_multiplayer"

## Snapshot keys read by predicates/progress (all optional and sanitized):
## selected_worker_count:int, wood_gathered:int, wood_carried:int,
## completed_buildings:Array[String], current_age_id:String, food:int,
## barracks_tier:int, military_trained:int, hero_skill_used:bool,
## hero_mounted:bool, sites_owned:int, site_capture_progress:float,
## match_won:bool. Negative or malformed values never move progress backwards.
const AGE_RANKS: Dictionary = {
	&"age.outpost": 1,
	&"age.feudal": 2,
	&"age.castle": 3,
	&"age.imperial": 4,
}

## Full ordered catalog. `requires` / `forbids` name boolean match options;
## steps whose requirements are not met are filtered out at construction.
const STEP_CATALOG: Array[Dictionary] = [
	{
		"id": &"select_worker",
		"title": "Select a Worker",
		"instruction": "Left-click one of your Workers or drag a box around them.",
		"hint": "Workers gather resources, construct buildings and repair them.",
		"progress_label": "Workers selected",
		"target": 1,
		"predicate": &"selected_worker",
		"predicate_arg": 0,
		"progress": &"selected_workers",
		"requires": [],
		"forbids": [],
	},
	{
		"id": &"gather_wood",
		"title": "Gather 20 Wood",
		"instruction": "With a Worker selected, right-click a tree. Workers carry the wood back to your Town Center.",
		"hint": "Wood pays for Houses, Barracks and repairs. More Workers gather faster.",
		"progress_label": "Wood gathered",
		"target": WOOD_TARGET,
		"predicate": &"wood_gathered",
		"predicate_arg": 0,
		"progress": &"wood",
		"requires": [],
		"forbids": [],
	},
	{
		"id": &"build_house",
		"title": "Build a House",
		"instruction": "Select a Worker, pick House in the build menu and place it on open ground.",
		"hint": "Houses raise your population cap so you can field a larger army.",
		"progress_label": "",
		"target": 1,
		"predicate": &"building_completed",
		"predicate_arg": &"building.house",
		"progress": &"none",
		"requires": [],
		"forbids": [],
	},
	{
		"id": &"build_barracks",
		"title": "Build a Barracks",
		"instruction": "Place a Barracks on open ground near your Town Center. Workers finish it in 20 seconds.",
		"hint": "The Barracks trains melee infantry and hosts infantry upgrades.",
		"progress_label": "",
		"target": 1,
		"predicate": &"building_completed",
		"predicate_arg": &"building.barracks",
		"progress": &"none",
		"requires": [],
		"forbids": [],
	},
	{
		"id": &"advance_feudal",
		"title": "Advance to Feudal Age",
		"instruction": "Select your Town Center, open the Age tab and advance to Feudal Age for 250 food.",
		"hint": "Feudal Age adds population, faster gathering and unlocks Veteran buildings.",
		"progress_label": "Food stockpile",
		"target": FEUDAL_FOOD_TARGET,
		"predicate": &"age_rank",
		"predicate_arg": FEUDAL_AGE_RANK,
		"progress": &"food",
		"requires": [],
		"forbids": [],
	},
	{
		"id": &"upgrade_barracks",
		"title": "Upgrade to Veteran Barracks",
		"instruction": "Select your completed Barracks and press the Upgrade button to Veteran Barracks.",
		"hint": "Veteran Barracks unlocks Swordsmen, Pikemen and Berserkers.",
		"progress_label": "",
		"target": 1,
		"predicate": &"barracks_tier",
		"predicate_arg": VETERAN_BARRACKS_TIER,
		"progress": &"none",
		"requires": [],
		"forbids": [],
	},
	{
		"id": &"train_military",
		"title": "Train a Military Unit",
		"instruction": "Select a completed Barracks and train any unit, such as a Militia.",
		"hint": "Armies need a mix of units. Check the Counters page in the Help Codex.",
		"progress_label": "",
		"target": 1,
		"predicate": &"military_trained",
		"predicate_arg": 0,
		"progress": &"none",
		"requires": [],
		"forbids": [],
	},
	{
		"id": &"hero_skill",
		"title": "Use a Hero Skill",
		"instruction": "Select your hero and use Warhorse to mount up, or press a hero skill key.",
		"hint": "Warhorse mounts your hero. Other hero skills heal, summon or strike.",
		"progress_label": "",
		"target": 1,
		"predicate": &"hero_skill",
		"predicate_arg": 0,
		"progress": &"none",
		"requires": ["heroes_enabled"],
		"forbids": [],
	},
	{
		"id": &"capture_site",
		"title": "Capture a Territory Site",
		"instruction": "Move your hero or army to a capture site and hold it until the ring fills.",
		"hint": "Owned sites add score and income, but do not win the match. Watch for enemy contests.",
		"progress_label": "Capture progress",
		"target": 1,
		"predicate": &"site_captured",
		"predicate_arg": 0,
		"progress": &"capture_progress",
		"requires": ["territory_enabled"],
		"forbids": [],
	},
	{
		"id": &"win_match",
		"title": "Win the Match",
		"instruction": "Destroy the enemy Town Center and eliminate their forces to claim victory.",
		"hint": "Victory comes only from combat. Keep your Town Center safe.",
		"progress_label": "",
		"target": 1,
		"predicate": &"match_won",
		"predicate_arg": 0,
		"progress": &"none",
		"requires": ["territory_enabled"],
		"forbids": [],
	},
	{
		"id": &"destroy_town_center",
		"title": "Destroy the Enemy Town Center",
		"instruction": "Attack with your hero and army, then destroy the enemy Town Center to win.",
		"hint": "Right-click an enemy to attack. The match ends when a Town Center falls.",
		"progress_label": "",
		"target": 1,
		"predicate": &"match_won",
		"predicate_arg": 0,
		"progress": &"none",
		"requires": [],
		"forbids": ["territory_enabled"],
	},
]

## Online-only copy overrides. The guided tutorial panel itself is local
## Skirmish only, but the model stays truthful if a caller requests online copy:
## orders are server-confirmed and victory/rematches use the shared result flow.
const MULTIPLAYER_STEP_OVERRIDES: Dictionary = {
	&"gather_wood": {
		"hint": "Wood pays for Houses, Barracks and repairs. More Workers gather faster. Online, gather orders are confirmed by the dedicated server.",
	},
	&"train_military": {
		"instruction": "Select a completed Barracks and request any unit, such as a Militia; the dedicated server confirms the queue.",
	},
	&"capture_site": {
		"hint": "Owned sites add score and income, but do not win the match. Watch for enemy contests. Online, only the dedicated server decides site ownership.",
	},
	&"win_match": {
		"hint": "Victory comes only from combat. Keep your Town Center safe. Online, the dedicated server confirms the match result.",
	},
	&"destroy_town_center": {
		"hint": "Right-click an enemy to attack. The match ends when a Town Center falls. Online, the result panel shows the server-confirmed winner and offers a rematch when available.",
	},
}

var _options: Dictionary = {}
var _steps: Array[Dictionary] = []
var _completed: Dictionary = {}
var _current_index: int = 0
var _skipped: bool = false
var _finished: bool = false


func _init(options: Dictionary = {}) -> void:
	_options = sanitize_options(options)
	_steps = _build_steps(_options)
	_finished = _steps.is_empty()


# --- Static option helpers ----------------------------------------------------

## Normalizes the two boolean match options the tutorial adapts to. Unknown or
## malformed values fall back to true (Hero and Territory steps included). An
## optional boolean [constant OPTION_MULTIPLAYER] is kept only when supplied so
## the legacy local option dictionary keeps its exact shape.
static func sanitize_options(options: Dictionary) -> Dictionary:
	var clean: Dictionary = {OPTION_HEROES: true, OPTION_TERRITORY: true}
	for key: String in [OPTION_HEROES, OPTION_TERRITORY]:
		var raw: Variant = _raw_option(options, key)
		if raw is bool:
			clean[key] = bool(raw)
	if _has_option_key(options, OPTION_MULTIPLAYER):
		var online: Variant = _raw_option(options, OPTION_MULTIPLAYER)
		if online is bool:
			clean[OPTION_MULTIPLAYER] = bool(online)
	return clean


## True when [param options] explicitly request online copy.
static func is_multiplayer_options(options: Dictionary) -> bool:
	var raw: Variant = _raw_option(options, OPTION_MULTIPLAYER)
	return raw is bool and bool(raw)


## Total entries in [constant STEP_CATALOG], before option filtering.
static func get_catalog_step_count() -> int:
	return STEP_CATALOG.size()


## Number of steps enabled by [param options] without constructing a model.
static func get_enabled_step_count(options: Dictionary = {}) -> int:
	return _build_steps(sanitize_options(options)).size()


## Alias of [method get_enabled_step_count] for count-resync callers.
static func get_step_count_for_options(options: Dictionary = {}) -> int:
	return get_enabled_step_count(options)


## Smallest filtered step count across the Heroes/Territory option combinations.
static func get_min_enabled_step_count() -> int:
	var counts: Array[int] = _all_option_step_counts()
	var lowest: int = counts[0] if not counts.is_empty() else 0
	for count: int in counts:
		lowest = mini(lowest, count)
	return lowest


## Largest filtered step count across the Heroes/Territory option combinations.
static func get_max_enabled_step_count() -> int:
	var counts: Array[int] = _all_option_step_counts()
	var highest: int = 0
	for count: int in counts:
		highest = maxi(highest, count)
	return highest


## Ordered step ids for [param options] without constructing a model.
static func get_step_ids(options: Dictionary = {}) -> Array[StringName]:
	var ids: Array[StringName] = []
	for step: Dictionary in _build_steps(sanitize_options(options)):
		ids.append(step.get("id", &"") as StringName)
	return ids


static func _build_steps(options: Dictionary) -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	var online: bool = bool(options.get(OPTION_MULTIPLAYER, false))
	for raw_step: Dictionary in STEP_CATALOG:
		if not _step_matches_options(raw_step, options):
			continue
		var step: Dictionary = raw_step.duplicate(true)
		if step.get("predicate", &"") == &"wood_gathered":
			step["target"] = WOOD_TARGET
		elif step.get("predicate", &"") == &"age_rank":
			step["target"] = FEUDAL_FOOD_TARGET
			step["predicate_arg"] = FEUDAL_AGE_RANK
		elif step.get("predicate", &"") == &"barracks_tier":
			step["target"] = 1
			step["predicate_arg"] = VETERAN_BARRACKS_TIER
		if online:
			var override: Variant = MULTIPLAYER_STEP_OVERRIDES.get(step.get("id", &""))
			if override is Dictionary:
				for key: Variant in (override as Dictionary).keys():
					step[key] = (override as Dictionary)[key]
		steps.append(step)
	return steps


static func _all_option_step_counts() -> Array[int]:
	var counts: Array[int] = []
	for heroes_enabled: bool in [true, false]:
		for territory_enabled: bool in [true, false]:
			counts.append(get_enabled_step_count({
				OPTION_HEROES: heroes_enabled,
				OPTION_TERRITORY: territory_enabled,
			}))
	return counts


static func _has_option_key(options: Dictionary, key: String) -> bool:
	return options.has(key) or options.has(StringName(key))


static func _raw_option(options: Dictionary, key: String) -> Variant:
	if options.has(key):
		return options[key]
	if options.has(StringName(key)):
		return options[StringName(key)]
	return null


static func _step_matches_options(step: Dictionary, options: Dictionary) -> bool:
	for required: Variant in step.get("requires", []) as Array:
		if not bool(options.get(str(required), false)):
			return false
	for forbidden: Variant in step.get("forbids", []) as Array:
		if bool(options.get(str(forbidden), false)):
			return false
	return true


# --- Public state -------------------------------------------------------------

func get_options() -> Dictionary:
	return _options.duplicate(true)


## True when this model was constructed with `is_multiplayer = true`.
func is_multiplayer() -> bool:
	return bool(_options.get(OPTION_MULTIPLAYER, false))


func get_steps() -> Array[Dictionary]:
	return _steps.duplicate(true)


func get_step_count() -> int:
	return _steps.size()


func get_total_steps() -> int:
	return _steps.size()


## Zero-based index of the current step; equals [method get_step_count] once
## every step is complete (or the model is finished/skipped).
func get_current_index() -> int:
	return _current_index


func get_current_step() -> Dictionary:
	if _current_index < 0 or _current_index >= _steps.size():
		return {}
	return (_steps[_current_index] as Dictionary).duplicate(true)


func get_current_step_id() -> StringName:
	var step: Dictionary = get_current_step()
	if step.is_empty():
		return &""
	return step.get("id", &"") as StringName


func get_completed_count() -> int:
	return clampi(_current_index, 0, _steps.size())


func get_completed_step_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for index: int in range(get_completed_count()):
		ids.append((_steps[index] as Dictionary).get("id", &"") as StringName)
	return ids


func is_step_completed(step_id: StringName) -> bool:
	return _completed.has(step_id)


func get_progress_fraction() -> float:
	if _steps.is_empty():
		return 0.0
	return float(get_completed_count()) / float(_steps.size())


func is_skipped() -> bool:
	return _skipped


func is_completed() -> bool:
	return not _skipped and not _steps.is_empty() and _current_index >= _steps.size()


## True when the tutorial is over, either because every step was completed or
## because the player skipped it.
func is_finished() -> bool:
	return _finished


## Marks the whole tutorial as skipped. Completed steps are kept so a later
## [method resume] continues from the same step. Returns false when the
## tutorial was already skipped or fully completed.
func skip() -> bool:
	if _skipped or is_completed():
		return false
	_skipped = true
	_finished = true
	return true


## Clears a skip so snapshot tracking continues from the kept step index.
func resume() -> bool:
	if not _skipped:
		return false
	_skipped = false
	_finished = _steps.is_empty() or _current_index >= _steps.size()
	return true


## Marks every step complete (used when the profile already finished the
## tutorial in an earlier match and the panel is reopened to show the completed
## card). Never rewards anything.
func complete_all() -> void:
	_completed.clear()
	for step: Dictionary in _steps:
		_completed[step.get("id", &"") as StringName] = true
	_current_index = _steps.size()
	_skipped = false
	_finished = true


## Resets completion, skip state and index for a fresh replay with the same
## match options.
func restart() -> void:
	_completed.clear()
	_current_index = 0
	_skipped = false
	_finished = _steps.is_empty()


# --- Snapshot evaluation ------------------------------------------------------

## Feeds one plain world snapshot. Returns a deterministic result dictionary:
## completed_now (ids completed by this call, in order), advanced, step_changed,
## newly_finished, finished, skipped, completed, current_index, current_step_id,
## completed_count, total_steps. Completed steps never regress; steps that are
## already satisfied cascade in one call (out-of-order actions are accepted).
func apply_snapshot(snapshot: Dictionary) -> Dictionary:
	if _finished or _skipped:
		return _make_result([] as Array[StringName], false)
	var completed_now: Array[StringName] = []
	while _current_index < _steps.size():
		var step: Dictionary = _steps[_current_index] as Dictionary
		if not _predicate_met(step, snapshot):
			break
		var step_id: StringName = step.get("id", &"") as StringName
		_completed[step_id] = true
		completed_now.append(step_id)
		_current_index += 1
	var was_finished: bool = _finished
	if _current_index >= _steps.size():
		_finished = true
	return _make_result(completed_now, _finished and not was_finished)


## Read-only view of the current step for panel rendering: a copy of the step
## plus 1-based `number`, `total` and a `progress` dictionary
## {visible, value, target, ratio, text}. Empty when finished or skipped.
func get_step_view(snapshot: Dictionary = {}) -> Dictionary:
	if _finished or _skipped or _current_index < 0 or _current_index >= _steps.size():
		return {}
	var step: Dictionary = _steps[_current_index] as Dictionary
	var view: Dictionary = step.duplicate(true)
	view["number"] = _current_index + 1
	view["total"] = _steps.size()
	view["progress"] = _build_progress(step, snapshot)
	return view


# --- Private helpers ----------------------------------------------------------

func _make_result(completed_now: Array[StringName], newly_finished: bool) -> Dictionary:
	return {
		"completed_now": completed_now,
		"advanced": completed_now.size(),
		"step_changed": not completed_now.is_empty(),
		"newly_finished": newly_finished,
		"finished": _finished,
		"skipped": _skipped,
		"completed": is_completed(),
		"current_index": _current_index,
		"current_step_id": get_current_step_id(),
		"completed_count": get_completed_count(),
		"total_steps": _steps.size(),
	}


static func _predicate_met(step: Dictionary, snapshot: Dictionary) -> bool:
	var target: int = maxi(int(step.get("target", 1)), 1)
	match StringName(step.get("predicate", &"")):
		&"selected_worker":
			return _snapshot_int(snapshot, "selected_worker_count") >= target
		&"wood_gathered":
			var wood: int = maxi(
				_snapshot_int(snapshot, "wood_gathered"),
				_snapshot_int(snapshot, "wood_carried")
			)
			return wood >= target
		&"building_completed":
			var wanted: String = str(step.get("predicate_arg", ""))
			return _snapshot_strings(snapshot, "completed_buildings").has(wanted)
		&"age_rank":
			var wanted_rank: int = maxi(int(step.get("predicate_arg", 0)), 1)
			return _age_rank(str(snapshot.get("current_age_id", ""))) >= wanted_rank
		&"barracks_tier":
			var wanted_tier: int = maxi(int(step.get("predicate_arg", 0)), 1)
			return _snapshot_int(snapshot, "barracks_tier") >= wanted_tier
		&"military_trained":
			return _snapshot_int(snapshot, "military_trained") >= target
		&"hero_skill":
			return (
				_snapshot_bool(snapshot, "hero_skill_used")
				or _snapshot_bool(snapshot, "hero_mounted")
			)
		&"site_captured":
			return _snapshot_int(snapshot, "sites_owned") >= target
		&"match_won":
			return _snapshot_bool(snapshot, "match_won")
	return false


static func _build_progress(step: Dictionary, snapshot: Dictionary) -> Dictionary:
	var target: int = maxi(int(step.get("target", 1)), 1)
	var satisfied: bool = _predicate_met(step, snapshot)
	match StringName(step.get("progress", &"none")):
		&"selected_workers":
			var selected: int = mini(_snapshot_int(snapshot, "selected_worker_count"), target)
			return {
				"visible": true,
				"value": selected,
				"target": target,
				"ratio": float(selected) / float(target),
				"text": "%d / %d selected" % [selected, target],
			}
		&"wood":
			var wood: int = mini(
				maxi(_snapshot_int(snapshot, "wood_gathered"), _snapshot_int(snapshot, "wood_carried")),
				target
			)
			return {
				"visible": true,
				"value": wood,
				"target": target,
				"ratio": float(wood) / float(target),
				"text": "%d / %d wood" % [wood, target],
			}
		&"food":
			var food: int = mini(_snapshot_int(snapshot, "food"), target)
			var food_ratio: float = 1.0 if satisfied else float(food) / float(target)
			return {
				"visible": true,
				"value": target if satisfied else food,
				"target": target,
				"ratio": food_ratio,
				"text": "%d / %d food" % [food, target],
			}
		&"capture_progress":
			var progress: float = clampf(_snapshot_float(snapshot, "site_capture_progress"), 0.0, 1.0)
			if satisfied:
				progress = 1.0
			var percent: int = int(round(progress * 100.0))
			return {
				"visible": true,
				"value": percent,
				"target": 100,
				"ratio": progress,
				"text": "%d%% captured" % percent,
			}
	return {"visible": false, "value": 0, "target": target, "ratio": 0.0, "text": ""}


static func _age_rank(age_id: String) -> int:
	var normalized: String = age_id.strip_edges().to_lower()
	if normalized.is_empty():
		return 1
	for key: Variant in AGE_RANKS.keys():
		if String(key).to_lower() == normalized:
			return int(AGE_RANKS[key])
	return 1


static func _snapshot_int(snapshot: Dictionary, key: String) -> int:
	var raw: Variant = snapshot.get(key, 0)
	if typeof(raw) == TYPE_INT:
		return maxi(int(raw), 0)
	if typeof(raw) == TYPE_FLOAT:
		var number: float = float(raw)
		if not is_finite(number):
			return 0
		return maxi(int(number), 0)
	return 0


static func _snapshot_float(snapshot: Dictionary, key: String) -> float:
	var raw: Variant = snapshot.get(key, 0.0)
	if typeof(raw) == TYPE_FLOAT:
		var number: float = float(raw)
		return number if is_finite(number) else 0.0
	if typeof(raw) == TYPE_INT:
		return float(int(raw))
	return 0.0


static func _snapshot_bool(snapshot: Dictionary, key: String) -> bool:
	var raw: Variant = snapshot.get(key, false)
	return raw is bool and bool(raw)


static func _snapshot_strings(snapshot: Dictionary, key: String) -> Array[String]:
	var result: Array[String] = []
	var raw: Variant = snapshot.get(key, [])
	if raw is Array:
		for item: Variant in raw as Array:
			if typeof(item) == TYPE_STRING or typeof(item) == TYPE_STRING_NAME:
				result.append(str(item))
	return result
