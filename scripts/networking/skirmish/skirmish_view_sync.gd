class_name SkirmishViewSync
extends RefCounted
## Server-side per-viewer snapshot sync: fog-filtered canonical states, acked
## delta baselines, periodic keyframes, bounded resource streaming and chunked
## compact frames.
##
## Protocol:
## - every viewer starts with `needs_keyframe = true`; the first frame (and any
##   frame after a resync/reconnect/periodic interval) is a FULL keyframe;
## - delta frames are always computed against the viewer's last acknowledged
##   state (`acked_seq`), so losing intermediate frames never requires replay:
##   one received delta from any cached base sequence catches the client up;
## - the viewer acknowledges applied sequences; an ack for a sequence that is
##   no longer in the per-viewer history forces the next frame to be a keyframe;
## - resource nodes are streamed as idempotent upserts/removals relative to what
##   the server has sent this viewer, capped per frame and swept round-robin so
##   an occasional lost snapshot self-heals.

const HISTORY_SIZE: int = 48
const KEYFRAME_INTERVAL: int = 20
const MAX_UNACKED_FRAMES: int = 10
const RES_UPSERTS_KEYFRAME: int = 16
const RES_UPSERTS_DELTA: int = 8
const RES_REMOVALS_PER_FRAME: int = 8
const RES_SWEEP_PER_FRAME: int = 2

var _viewers: Dictionary = {}   # slot -> viewer record


## Resets all per-viewer sync state (new match, shutdown).
func reset() -> void:
	_viewers.clear()


func has_viewer(slot: int) -> bool:
	return _viewers.has(slot)


## Forgets everything sent to [param slot]: next frame is a full keyframe and
## resource nodes are streamed again (reconnect/resume/late join).
func reset_viewer(slot: int) -> void:
	_viewers.erase(slot)


## Forces the next frame for [param slot] to be a full keyframe.
func request_keyframe(slot: int) -> void:
	if slot <= 0:
		return
	var viewer: Dictionary = _ensure_viewer(slot)
	viewer["needs_keyframe"] = true


func request_keyframe_all() -> void:
	for raw_slot: Variant in _viewers.keys():
		(_viewers[raw_slot] as Dictionary)["needs_keyframe"] = true


## Records a client acknowledgement. Future deltas use the acknowledged state
## as their baseline; out-of-range acks are ignored.
func handle_ack(slot: int, seq: int) -> bool:
	if slot <= 0 or seq <= 0 or not _viewers.has(slot):
		return false
	var viewer: Dictionary = _viewers[slot] as Dictionary
	if seq > int(viewer["last_sent_seq"]) or seq <= int(viewer["acked_seq"]):
		return false
	var history: Dictionary = viewer["history"] as Dictionary
	if history.has(seq):
		viewer["acked_seq"] = seq
		viewer["acked_state"] = history[seq]
		return true
	# The acknowledged sequence fell out of the ring (or is unknown): force the
	# next frame to be a keyframe instead of guessing a baseline.
	viewer["acked_seq"] = seq
	viewer["acked_state"] = {}
	viewer["needs_keyframe"] = true
	return true


## Client asked for a keyframe (missing delta baseline after packet loss).
func handle_resync(slot: int) -> void:
	if slot <= 0:
		return
	var viewer: Dictionary = _ensure_viewer(slot)
	viewer["needs_keyframe"] = true


## Seeds the viewer from a legacy full snapshot (resume/final) so the next
## compact frame is a keyframe and resources stream again.
func seed_legacy_state(slot: int, seq: int, state: Dictionary) -> void:
	reset_viewer(slot)
	var viewer: Dictionary = _ensure_viewer(slot)
	viewer["needs_keyframe"] = true
	viewer["last_sent_seq"] = seq
	_store_history(viewer, seq, state)


## Builds per-slot envelope lists for one streamed snapshot sequence.
## Returns {slot: Array[Dictionary]} for every slot in [param viewer_slots].
func build_frames(
	seq: int, tick: int, elapsed: float, world: SkirmishWorld, roster: MatchRoster,
	viewer_slots: Array[int], winner_player: int, winner_team: int, has_winner: bool,
	shared_context: Dictionary = {}
) -> Dictionary:
	var frames_by_slot: Dictionary = {}
	var shared: Dictionary = shared_context if not shared_context.is_empty() \
		else SkirmishInterest.build_shared_context(world, roster)
	for slot: int in viewer_slots:
		if slot <= 0:
			continue
		var frames: Array[Dictionary] = _build_slot_frames(
			slot, seq, tick, elapsed, world, roster, winner_player, winner_team, has_winner, shared
		)
		if not frames.is_empty():
			frames_by_slot[slot] = frames
	return frames_by_slot


func _build_slot_frames(
	slot: int, seq: int, tick: int, elapsed: float, world: SkirmishWorld,
	roster: MatchRoster, winner_player: int, winner_team: int, has_winner: bool,
	shared: Dictionary = {}
) -> Array[Dictionary]:
	var viewer: Dictionary = _ensure_viewer(slot)
	var state: Dictionary = SkirmishInterest.build_state(world, roster, slot, shared)
	var force_full: bool = _should_keyframe(viewer, seq)
	var base_state: Dictionary = {} if force_full else (viewer["acked_state"] as Dictionary)
	var base_seq: int = 0 if force_full else int(viewer["acked_seq"])
	if not force_full and base_state.is_empty():
		force_full = true
		base_seq = 0
	var territory: bool = world.is_territory_enabled()
	var meta: Dictionary = {
		"seq": seq, "tick": tick, "elapsed": elapsed, "viewer": slot,
		"base_seq": base_seq, "winner_player": winner_player,
		"winner_team": winner_team, "has_winner": has_winner, "territory": territory,
	}
	_fill_resource_ops(viewer, world, slot, state, meta, force_full, shared)
	var envelopes: Array[Dictionary] = SkirmishWire.encode(meta, state, base_state)
	if envelopes.is_empty() and not force_full:
		# Delta unexpectedly oversized: fall back to a keyframe.
		force_full = true
		meta["base_seq"] = 0
		_fill_resource_ops(viewer, world, slot, state, meta, true, shared)
		envelopes = SkirmishWire.encode(meta, state, {})
	if envelopes.is_empty():
		return envelopes
	viewer["last_sent_seq"] = seq
	if force_full:
		viewer["last_keyframe_seq"] = seq
		viewer["needs_keyframe"] = false
		viewer["keyframes_sent"] = int(viewer["keyframes_sent"]) + 1
	else:
		viewer["deltas_sent"] = int(viewer["deltas_sent"]) + 1
	viewer["frames_sent"] = int(viewer["frames_sent"]) + envelopes.size()
	viewer["last_frame_bytes"] = SkirmishWire.MAX_FRAME_BYTES + 80
	_store_history(viewer, seq, state)
	return envelopes


func _should_keyframe(viewer: Dictionary, seq: int) -> bool:
	if bool(viewer["needs_keyframe"]):
		return true
	if (viewer["acked_state"] as Dictionary).is_empty():
		return true
	if seq - int(viewer["last_keyframe_seq"]) >= KEYFRAME_INTERVAL:
		return true
	if int(viewer["last_sent_seq"]) > 0 and seq - int(viewer["acked_seq"]) > MAX_UNACKED_FRAMES:
		return true
	return false


func _ensure_viewer(slot: int) -> Dictionary:
	if _viewers.has(slot):
		return _viewers[slot] as Dictionary
	var viewer: Dictionary = {
		"needs_keyframe": true, "acked_seq": 0, "acked_state": {},
		"history": {}, "history_order": [] as Array[int],
		"last_sent_seq": 0, "last_keyframe_seq": -KEYFRAME_INTERVAL,
		"res_sent": {}, "res_cursor": 0,
		"frames_sent": 0, "keyframes_sent": 0, "deltas_sent": 0,
	}
	_viewers[slot] = viewer
	return viewer


func _store_history(viewer: Dictionary, seq: int, state: Dictionary) -> void:
	var history: Dictionary = viewer["history"] as Dictionary
	var order: Array = viewer["history_order"] as Array
	if not history.has(seq):
		order.append(seq)
	history[seq] = state
	while order.size() > HISTORY_SIZE:
		var oldest: int = int(order.pop_front())
		history.erase(oldest)


# --- Resource streaming ---------------------------------------------------------

func _fill_resource_ops(
	viewer: Dictionary, world: SkirmishWorld, slot: int, state: Dictionary,
	meta: Dictionary, keyframe: bool, shared: Dictionary = {}
) -> void:
	var allowed: Array[Dictionary] = SkirmishInterest.collect_resource_records(world, slot, shared)
	var sent: Dictionary = viewer["res_sent"] as Dictionary
	var sent_empty: bool = sent.is_empty()
	var allowed_by_id: Dictionary = {}
	var changed: Array[Dictionary] = []
	for record: Dictionary in allowed:
		var record_id: int = int(record["id"])
		if not sent_empty:
			allowed_by_id[record_id] = true
			if not sent.has(record_id) or not _resource_equal(sent[record_id] as Dictionary, record):
				changed.append(record)
		else:
			changed.append(record)
	# 1. Removals: nodes previously sent that are no longer allowed/alive.
	var removals: Array[int] = []
	if not sent_empty:
		var removal_ids: Array[int] = []
		for raw_id: Variant in sent.keys():
			var rid: int = int(raw_id)
			if not allowed_by_id.has(rid):
				removal_ids.append(rid)
		removal_ids.sort()
		for rid: int in removal_ids:
			if removals.size() >= RES_REMOVALS_PER_FRAME:
				break
			removals.append(rid)
			sent.erase(rid)
	# 2. Changed/new upserts, nearest viewer anchors first (deterministic tie).
	# Nearest-anchor distance is computed once per record (decorate/sort) so the
	# comparator never rescans all anchors for every comparison.
	var cap: int = RES_UPSERTS_KEYFRAME if keyframe else RES_UPSERTS_DELTA
	var upserts: Array[Dictionary] = []
	var included: Dictionary = {}
	if not changed.is_empty():
		if changed.size() > 1:
			var anchors: PackedVector3Array = _anchor_positions(state)
			var ranked: Array[Dictionary] = []
			for record: Dictionary in changed:
				ranked.append({
					"record": record,
					"id": int(record["id"]),
					"distance": _nearest_distance_sq(record, anchors),
				})
			ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var da: float = float(a["distance"])
				var db: float = float(b["distance"])
				if absf(da - db) > 0.0001:
					return da < db
				return int(a["id"]) < int(b["id"])
			)
			for entry: Dictionary in ranked:
				if upserts.size() >= cap:
					break
				_append_resource_upsert(entry["record"] as Dictionary, upserts, included, sent)
		else:
			_append_resource_upsert(changed[0], upserts, included, sent)
	# 3. Round-robin sweep of already-sent nodes (self-heals a lost snapshot).
	if not allowed.is_empty() and upserts.size() < cap:
		var cursor: int = int(viewer["res_cursor"]) % allowed.size()
		var scanned: int = 0
		var swept: int = 0
		while scanned < allowed.size() and swept < RES_SWEEP_PER_FRAME and upserts.size() < cap:
			var record: Dictionary = allowed[(cursor + scanned) % allowed.size()] as Dictionary
			scanned += 1
			var rid: int = int(record["id"])
			if included.has(rid) or not sent.has(rid):
				continue
			upserts.append(record)
			included[rid] = true
			swept += 1
		viewer["res_cursor"] = (cursor + scanned) % allowed.size()
	meta["resource_upserts"] = upserts
	meta["resource_removals"] = removals


func _append_resource_upsert(
	record: Dictionary, upserts: Array[Dictionary], included: Dictionary, sent: Dictionary
) -> void:
	var rid: int = int(record["id"])
	upserts.append(record)
	included[rid] = true
	sent[rid] = record


func _anchor_positions(state: Dictionary) -> PackedVector3Array:
	var anchors: PackedVector3Array = PackedVector3Array()
	for entry: Dictionary in (state.get("entities", {}) as Dictionary).values():
		anchors.append(Vector3(float(entry["x"]), 0.0, float(entry["z"])))
	return anchors


func _nearest_distance_sq(record: Dictionary, anchors: PackedVector3Array) -> float:
	if anchors.is_empty():
		return 0.0
	var rx: float = float(record["x"])
	var rz: float = float(record["z"])
	var best: float = INF
	for anchor: Vector3 in anchors:
		var dx: float = rx - anchor.x
		var dz: float = rz - anchor.z
		var d: float = dx * dx + dz * dz
		if d < best:
			best = d
	return best


func _resource_equal(a: Dictionary, b: Dictionary) -> bool:
	for key: String in ["kind", "x", "y", "z", "remaining", "owner", "carried"]:
		if a.get(key) != b.get(key):
			return false
	return true


## Test/diagnostic counters for one viewer (empty when unknown).
func get_stats(slot: int) -> Dictionary:
	if not _viewers.has(slot):
		return {}
	var viewer: Dictionary = _viewers[slot] as Dictionary
	return {
		"acked_seq": int(viewer["acked_seq"]), "last_sent_seq": int(viewer["last_sent_seq"]),
		"needs_keyframe": bool(viewer["needs_keyframe"]),
		"keyframes_sent": int(viewer["keyframes_sent"]),
		"deltas_sent": int(viewer["deltas_sent"]),
		"frames_sent": int(viewer["frames_sent"]),
		"resource_nodes_sent": (viewer["res_sent"] as Dictionary).size(),
	}
