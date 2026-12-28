class_name DedicatedRoomClientSnapshots
extends RefCounted
## Pure snapshot acceptance helpers for [DedicatedRoomClient] (keeps the room
## client file small and seat-agnostic). Accepts:
## - legacy full skirmish snapshots (`SkirmishSnapshot.parse`, kind "skirmish")
##   used for resume/reconnect/final results and stored as resume snapshots;
## - compact skirmish envelopes (`SkirmishSnapshot.parse_wire`, kind
##   "skirmish2"): header metadata is validated and summarized without keeping
##   the binary payload (the [SkirmishRoomClient] mirror owns chunk reassembly
##   and delta application for those frames).

const FORMAT_SKIRMISH: StringName = &"skirmish"
const FORMAT_SKIRMISH_COMPACT: StringName = &"skirmish2"

const SKIRMISH_COMPACT_SUMMARY_KEYS: Array[String] = [
	"kind", "seq", "tick", "elapsed", "viewer", "delta", "base_seq",
	"chunk_index", "chunk_count", "winner_player_id", "winner_team_id",
]


## Returns {format: StringName, seq: int, snapshot: Dictionary} or `{}` when
## the payload is malformed/unsupported.
static func parse(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var source: Dictionary = raw as Dictionary
	if SkirmishSnapshot.is_skirmish_snapshot(source):
		if String(source.get("kind", "")) == SkirmishSnapshot.KIND_COMPACT:
			var header: Dictionary = SkirmishWire.validate_envelope(source)
			if header.is_empty():
				return {}
			return {
				"format": FORMAT_SKIRMISH_COMPACT,
				"seq": int(header["seq"]),
				"snapshot": summarize_compact(header),
			}
		var parsed_skirmish: Dictionary = SkirmishSnapshot.parse(source)
		if parsed_skirmish.is_empty():
			return {}
		return {
			"format": FORMAT_SKIRMISH,
			"seq": int(parsed_skirmish["seq"]),
			"snapshot": parsed_skirmish,
		}
	return {}


## Small copy of validated compact header metadata (drops the binary payload).
static func summarize_compact(header: Dictionary) -> Dictionary:
	return {
		"kind": SkirmishSnapshot.KIND_COMPACT,
		"seq": int(header.get("seq", 0)),
		"tick": int(header.get("tick", 0)),
		"elapsed": float(header.get("elapsed", 0.0)),
		"viewer": int(header.get("viewer", 0)),
		"delta": bool(header.get("delta", false)),
		"base_seq": int(header.get("base_seq", 0)),
		"chunk_index": int(header.get("chunk_index", 0)),
		"chunk_count": int(header.get("chunk_count", 1)),
		"winner_player_id": int(header.get("winner_player", 0)),
		"winner_team_id": int(header.get("winner_team", 0)),
	}


## True for the full legacy skirmish format (resume/reconnect/final results).
static func is_full_skirmish(result: Dictionary) -> bool:
	return (result.get("format", &"") as StringName) == FORMAT_SKIRMISH


## True for compact per-tick skirmish envelopes.
static func is_compact_skirmish(result: Dictionary) -> bool:
	return (result.get("format", &"") as StringName) == FORMAT_SKIRMISH_COMPACT


## Seat bounds shared by skirmish room (1..8) reconnect/restore paths.
static func is_valid_seat(slot: int) -> bool:
	return slot >= 1 and slot <= MatchRoster.MAX_SLOTS


## Stable lowercase phase label for [DedicatedRoomClient.Phase] int values.
static func phase_name(phase_value: int) -> String:
	match phase_value:
		0: return "disconnected"
		1: return "connecting"
		2: return "connected"
		3: return "in_lobby"
		4: return "in_room"
		5: return "in_match"
		6: return "match_over"
		7: return "failed"
	return "unknown"
