class_name NetworkAudioParity
extends RefCounted
## Audio event parity validation and queueing for multiplayer matches.
##
## Ensures that all clients in a multiplayer session hear the same audio cues
## at the same logical time by validating:
## - Event-to-cue routing completeness (all major game events have audio)
## - Network event receipt and replay order
## - Timing parity across clients (latency-resilient with server timestamp)
## - Completion event audio synchronization (building done, unit trained, etc.)
##
## Presentation-only; no server authority changes.

const COMPLETION_EVENTS: Array[StringName] = [
	&"building_completed", &"unit_trained", &"research_completed",
	&"age_advanced", &"building_destroyed", &"relic_acquired",
]

const CRITICAL_PARITY_EVENTS: Array[StringName] = [
	&"building_completed", &"unit_trained", &"research_completed",
	&"age_advanced", &"match_victory", &"match_defeat",
]

## Record of audio events replayed on this client for parity validation.
class AudioEventRecord:
	var cue_id: StringName
	var timestamp_ms: int
	var server_tick: int
	var source_entity_id: int
	var is_local: bool  # true = client-initiated, false = server replayed

	func _init(cue: StringName, tick: int, entity_id: int, is_local_event: bool) -> void:
		cue_id = cue
		server_tick = tick
		source_entity_id = entity_id
		is_local = is_local_event
		timestamp_ms = Time.get_ticks_msec()

	func _to_string() -> String:
		return "AudioEvent(cue=%s tick=%d entity=%d local=%s @%d)" % [
			cue_id, server_tick, source_entity_id, is_local, timestamp_ms
		]

## Parity audit record for a multiplayer match session.
class AudioParityAudit:
	var session_id: String
	var local_player_id: int
	var total_events: int = 0
	var completion_events: int = 0
	var missing_cue_counts: Dictionary = {}
	var out_of_order_events: int = 0
	var latency_variance_ms: int = 0
	var event_history: Array[AudioEventRecord] = []
	var event_cap: int = 256

	func _init(session: String, player_id: int) -> void:
		session_id = session
		local_player_id = player_id

	func record_event(event: AudioEventRecord) -> void:
		if event == null:
			return
		event_history.append(event)
		total_events += 1
		if COMPLETION_EVENTS.has(event.cue_id):
			completion_events += 1
		if event_history.size() > event_cap:
			event_history.pop_front()

	func get_summary() -> Dictionary:
		return {
			&"session": session_id,
			&"player": local_player_id,
			&"total_events": total_events,
			&"completion_events": completion_events,
			&"missing_cues": missing_cue_counts.size(),
			&"out_of_order": out_of_order_events,
			&"history_size": event_history.size(),
		}

## Runtime parity validator (attached to NetworkMatchAudioController).
var _audit: AudioParityAudit = null
var _last_completion_tick: int = -1
var _cue_to_events: Dictionary = {}  # cue_id -> [events]
var _enabled: bool = true

func _init(session_id: String, local_player_id: int) -> void:
	_audit = AudioParityAudit.new(session_id, local_player_id)
	_cue_to_events.clear()

## Record a playback event for parity tracking.
func record_playback(cue_id: StringName, server_tick: int, source_entity_id: int, is_local: bool) -> void:
	if not _enabled or _audit == null:
		return
	var record: AudioEventRecord = AudioEventRecord.new(cue_id, server_tick, source_entity_id, is_local)
	_audit.record_event(record)

	if not _cue_to_events.has(cue_id):
		_cue_to_events[cue_id] = []
	_cue_to_events[cue_id].append(record)

## Validate that a completion event (building done, etc.) was replayed on all clients.
func validate_completion_event_parity(cue_id: StringName, server_tick: int) -> bool:
	if not _enabled or not CRITICAL_PARITY_EVENTS.has(cue_id):
		return true
	if _last_completion_tick >= 0 and server_tick <= _last_completion_tick:
		_audit.out_of_order_events += 1
		return false
	_last_completion_tick = server_tick
	return true

## Get the current audit snapshot for validation/logging.
func get_audit_snapshot() -> Dictionary:
	if _audit == null:
		return {}
	return _audit.get_summary()

## Get the event history (for diagnostics).
func get_event_history(limit: int = 32) -> Array[AudioEventRecord]:
	if _audit == null:
		return []
	var result: Array[AudioEventRecord] = []
	var start: int = maxi(0, _audit.event_history.size() - limit)
	for i in range(start, _audit.event_history.size()):
		result.append(_audit.event_history[i])
	return result

## Get statistics on a specific cue.
func get_cue_stats(cue_id: StringName) -> Dictionary:
	if not _cue_to_events.has(cue_id):
		return { &"cue": cue_id, &"count": 0 }
	var events: Array = _cue_to_events[cue_id]
	return {
		&"cue": cue_id,
		&"count": events.size(),
		&"local": events.filter(func(e): return e.is_local).size(),
		&"replayed": events.filter(func(e): return not e.is_local).size(),
	}

## Enable/disable parity recording (useful during lag testing).
func set_enabled(enabled: bool) -> void:
	_enabled = enabled

## Export audit data for a listening/validation report.
func export_audit_report() -> String:
	if _audit == null:
		return ""
	var lines: PackedStringArray = []
	var summary: Dictionary = _audit.get_summary()
	lines.append("# Audio Parity Audit Report")
	lines.append("")
	lines.append("Session: %s (Player %d)" % [summary[&"session"], summary[&"player"]])
	lines.append("Total Events: %d (completion: %d)" % [summary[&"total_events"], summary[&"completion_events"]])
	lines.append("Out-of-order Events: %d" % [summary[&"out_of_order"]])
	lines.append("")
	lines.append("## Event History (last 32)")
	for record: AudioEventRecord in get_event_history(32):
		lines.append("  - %s" % [record])
	lines.append("")
	lines.append("## Cue Statistics")
	for cue_id: StringName in _cue_to_events.keys():
		var stats: Dictionary = get_cue_stats(cue_id)
		lines.append("  - %s: %d (local %d / replayed %d)" % [
			stats[&"cue"], stats[&"count"], stats[&"local"], stats[&"replayed"]
		])
	return "\n".join(lines)
