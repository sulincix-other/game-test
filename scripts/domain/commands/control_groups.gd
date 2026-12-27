class_name ControlGroups
extends RefCounted
## Pure, renderer-free control-group memory for one player (P1-07 prep).
##
## Groups are stored in a caller-owned Dictionary keyed by int group number
## 1..5 with `Array[int]` values of unit entity ids in recall order. Dead or
## invalid ids are pruned by [method get_alive_members]; recall itself always
## returns a defensive copy. All inputs are validated and bounded; helpers
## never touch scene nodes or world state.

const GROUP_COUNT: int = 5
const MIN_GROUP: int = 1
const MAX_GROUP: int = 5
const MAX_IDS_PER_GROUP: int = 64
const DOUBLE_TAP_WINDOW_SECONDS: float = 0.35
const TIME_EPSILON: float = 0.0001


## True when [param group] is an integer group number 1..5.
static func is_valid_group(group: int) -> bool:
	return group >= MIN_GROUP and group <= MAX_GROUP


## Returns a bounded, de-duplicated copy of [param ids] in original order.
## Non-positive ids are dropped; at most [param max_count] ids are kept.
static func sanitize_ids(ids: Array[int], max_count: int = MAX_IDS_PER_GROUP) -> Array[int]:
	var result: Array[int] = []
	if max_count <= 0:
		return result
	for raw_id: int in ids:
		if raw_id <= 0 or result.has(raw_id):
			continue
		result.append(raw_id)
		if result.size() >= max_count:
			break
	return result


## Ctrl+digit assignment: replaces the group with [param ids]. Rejects an
## invalid group or an empty selection without changing state.
static func assign(groups: Dictionary, group: int, ids: Array[int]) -> bool:
	if not is_valid_group(group):
		return false
	var clean: Array[int] = sanitize_ids(ids)
	if clean.is_empty():
		return false
	groups[group] = clean
	return true


## Shift+digit: appends ids not already in the group (bounded by
## [constant MAX_IDS_PER_GROUP]). Rejects invalid group / empty ids.
static func add_units(groups: Dictionary, group: int, ids: Array[int]) -> bool:
	if not is_valid_group(group):
		return false
	var clean: Array[int] = sanitize_ids(ids)
	if clean.is_empty():
		return false
	var members: Array[int] = sanitize_ids(recall(groups, group))
	for raw_id: int in clean:
		if members.has(raw_id):
			continue
		if members.size() >= MAX_IDS_PER_GROUP:
			break
		members.append(raw_id)
	groups[group] = members
	return true


## Shift+digit toggle-off: removes [param ids] from the group. An emptied
## group is erased. Returns true only when something was removed.
static func remove_units(groups: Dictionary, group: int, ids: Array[int]) -> bool:
	if not is_valid_group(group):
		return false
	var clean: Array[int] = sanitize_ids(ids)
	if clean.is_empty():
		return false
	var members: Array[int] = recall(groups, group)
	var remaining: Array[int] = []
	for raw_id: int in members:
		if not clean.has(raw_id):
			remaining.append(raw_id)
	if remaining.size() == members.size():
		return false
	if remaining.is_empty():
		groups.erase(group)
	else:
		groups[group] = remaining
	return true


## Returns a defensive copy of the group's ids ([] when unassigned/invalid).
static func recall(groups: Dictionary, group: int) -> Array[int]:
	if not is_valid_group(group) or not groups.has(group):
		return []
	var raw: Variant = groups[group]
	if not (raw is Array):
		return []
	var result: Array[int] = []
	for raw_id: Variant in raw as Array:
		if typeof(raw_id) == TYPE_INT and int(raw_id) > 0 and not result.has(int(raw_id)):
			result.append(int(raw_id))
		if result.size() >= MAX_IDS_PER_GROUP:
			break
	return result


## Selection prune: drops members not present in [param living_ids] (e.g. dead
## units or units lost to vision), stores the surviving list back, and returns
## it. An emptied group is erased. Invalid groups return [] unchanged.
static func get_alive_members(groups: Dictionary, group: int, living_ids: Array[int]) -> Array[int]:
	if not is_valid_group(group):
		return []
	var living: Array[int] = sanitize_ids(living_ids, MAX_IDS_PER_GROUP)
	var alive: Array[int] = []
	for raw_id: int in recall(groups, group):
		if living.has(raw_id):
			alive.append(raw_id)
	if alive.is_empty():
		groups.erase(group)
	else:
		groups[group] = alive
	return alive.duplicate()


## Removes a group; true when it existed.
static func clear_group(groups: Dictionary, group: int) -> bool:
	if not is_valid_group(group) or not groups.has(group):
		return false
	groups.erase(group)
	return true


## Removes every group entry (including malformed keys).
static func clear_all(groups: Dictionary) -> void:
	groups.clear()


## Double-tap detection for "recall then center camera". Timestamps must be
## finite and [param now] >= [param last_time]; first tap (negative/invalid
## last_time) returns false.
static func is_double_tap(
	last_time: float,
	now: float,
	window_seconds: float = DOUBLE_TAP_WINDOW_SECONDS
) -> bool:
	if not is_finite(last_time) or not is_finite(now) or not is_finite(window_seconds):
		return false
	if last_time < 0.0 or now < 0.0 or window_seconds <= 0.0:
		return false
	var elapsed: float = now - last_time
	if elapsed < -TIME_EPSILON:
		return false
	return elapsed <= window_seconds + TIME_EPSILON


## JSON/ENet-safe encoding: String(group) -> Array of positive ints, dropping
## invalid/duplicate entries and empty groups.
static func to_dict(groups: Dictionary) -> Dictionary:
	var encoded: Dictionary = {}
	for group: int in range(MIN_GROUP, MAX_GROUP + 1):
		var members: Array[int] = recall(groups, group)
		if members.is_empty():
			continue
		var raw_ids: Array[int] = []
		for member: int in members:
			raw_ids.append(member)
		encoded[str(group)] = raw_ids
	return encoded


## Rebuilds a sanitized groups dictionary from untrusted dictionary data.
static func from_dict(raw: Dictionary) -> Dictionary:
	var groups: Dictionary = {}
	for raw_key: Variant in raw.keys():
		var group: int = 0
		if typeof(raw_key) == TYPE_INT:
			group = int(raw_key)
		elif typeof(raw_key) == TYPE_STRING and String(raw_key).is_valid_int():
			group = int(String(raw_key))
		else:
			continue
		if not is_valid_group(group):
			continue
		var raw_value: Variant = raw[raw_key]
		if not (raw_value is Array):
			continue
		var ids: Array[int] = []
		for raw_id: Variant in raw_value as Array:
			if typeof(raw_id) == TYPE_INT and int(raw_id) > 0:
				ids.append(int(raw_id))
			elif typeof(raw_id) == TYPE_FLOAT:
				var number: float = float(raw_id)
				if is_finite(number) and is_equal_approx(number, roundf(number)) and number >= 1.0:
					ids.append(int(roundf(number)))
		var clean: Array[int] = sanitize_ids(ids)
		if not clean.is_empty():
			groups[group] = clean
	return groups
