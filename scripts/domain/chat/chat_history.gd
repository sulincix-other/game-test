class_name ChatHistory
extends RefCounted
## Bounded ring buffer of sanitized chat entries (max 60, oldest dropped).
##
## Used by the dedicated server room registry and by clients / offline
## skirmish. Entry ids are monotonically increasing; network history keeps
## server-assigned ids so a re-sent history snapshot never duplicates lines.

const MAX_RAW_ENTRIES: int = 240
const MAX_NEXT_ID: int = 1_000_000_000

var _entries: Array[Dictionary] = []
var _next_id: int = 1


## Stores a copy of [param entry]. Assigns the next id when the entry has no
## positive id; ignores unknown channels, empty text and duplicate ids.
## Returns the stored entry copy, or {} when ignored.
func add_entry(entry: Dictionary) -> Dictionary:
	var safe: Dictionary = ChatPolicy.sanitize_entry(entry)
	if safe.is_empty():
		return {}
	var entry_id: int = int(safe["id"])
	if entry_id > 0:
		if _find_index(entry_id) >= 0:
			return {}
		if entry_id >= _next_id:
			_next_id = entry_id + 1
	else:
		entry_id = _next_id
		_next_id += 1
		safe["id"] = entry_id
	_entries.append(safe.duplicate(true))
	_trim()
	return safe.duplicate(true)


## Stores an entry arriving in a network history payload: keeps the server id,
## dedupes by id, keeps entries sorted by id and caps at the ring size.
## Entries without a positive id fall back to a local id. Returns the stored
## copy or {} when ignored.
func append_sanitized(raw: Dictionary) -> Dictionary:
	var safe: Dictionary = ChatPolicy.sanitize_entry(raw)
	if safe.is_empty():
		return {}
	var entry_id: int = int(safe["id"])
	if entry_id > 0 and _find_index(entry_id) >= 0:
		return {}
	if entry_id <= 0:
		entry_id = _next_id
		safe["id"] = entry_id
	_next_id = maxi(_next_id, entry_id + 1)
	_entries.append(safe.duplicate(true))
	_sort_entries()
	_trim()
	return safe.duplicate(true)


## Merges a raw history array (e.g. from the server). Returns how many unseen
## entries were added. Non-dictionary items are skipped.
func merge_history(entries: Array) -> int:
	var added: int = 0
	var limit: int = mini(entries.size(), MAX_RAW_ENTRIES)
	for index: int in range(limit):
		var item: Variant = entries[index]
		if not (item is Dictionary):
			continue
		if not append_sanitized(item as Dictionary).is_empty():
			added += 1
	return added


## Copies of stored entries, oldest first. [param channel] filters by channel;
## empty means all channels.
func get_entries(channel: StringName = &"") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var filter: StringName = channel
	if filter == &"":
		for entry: Dictionary in _entries:
			result.append(entry.duplicate(true))
		return result
	var resolved: StringName = ChatPolicy.normalize_channel(channel)
	if resolved == &"":
		return result
	for entry: Dictionary in _entries:
		if entry["channel"] as StringName == resolved:
			result.append(entry.duplicate(true))
	return result


## Copies of entries deliverable to [param receiver_team] per
## [method ChatPolicy.should_deliver] (team lines only for the same team).
func get_entries_for_team(receiver_team: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in _entries:
		if ChatPolicy.should_deliver(entry, receiver_team):
			result.append(entry.duplicate(true))
	return result


func get_count() -> int:
	return _entries.size()


## Highest id currently stored, or 0 when empty.
func get_last_id() -> int:
	var highest: int = 0
	for entry: Dictionary in _entries:
		highest = maxi(highest, int(entry["id"]))
	return highest


## Empties the ring and restarts local id assignment at 1.
func clear() -> void:
	_entries.clear()
	_next_id = 1


## Serializes the ring: {next_id, entries}.
func to_dict() -> Dictionary:
	var copies: Array[Dictionary] = []
	for entry: Dictionary in _entries:
		copies.append(entry.duplicate(true))
	return {"next_id": _next_id, "entries": copies}


## Rebuilds a bounded history from untrusted data. Malformed items are skipped,
## entries are sanitized/deduped/sorted and the result never exceeds the ring.
static func from_dict(raw: Dictionary) -> ChatHistory:
	var history := ChatHistory.new()
	var raw_entries: Variant = raw.get("entries", [])
	if raw_entries is Array:
		history.merge_history(raw_entries as Array)
	var raw_next: Variant = raw.get("next_id", 1)
	var next_id: int = 1
	if raw_next is int or raw_next is float:
		var number: float = float(raw_next)
		if is_finite(number):
			next_id = clampi(int(number), 1, MAX_NEXT_ID)
	history._next_id = maxi(history._next_id, next_id)
	return history


func _trim() -> void:
	while _entries.size() > ChatPolicy.MAX_HISTORY_ENTRIES:
		_entries.remove_at(0)


func _sort_entries() -> void:
	_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["id"]) < int(b["id"])
	)


func _find_index(entry_id: int) -> int:
	for index: int in range(_entries.size()):
		if int(_entries[index]["id"]) == entry_id:
			return index
	return -1
