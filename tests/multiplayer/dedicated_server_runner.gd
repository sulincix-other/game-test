extends SceneTree
## Headless server process for the skirmish room / network match cross-play
## transport tests (WebSocket TCP default, ENet UDP when `--transport=enet`).
##
## Loads the real `res://scenes/server/dedicated_server.tscn` and passes every
## user arg (`--port=`, `--max-rooms=`, `--ready-file=`, `--transport=`) through
## to DedicatedServerConfig. Prints `MARKER dedicated_ready port=<p>` and
## `MARKER dedicated_transport transport=<t>` once the listener is bound, then
## idles process frames until the shell kills the process (or
## MAX_LIFETIME_SECONDS elapses).

const SCENE_PATH: String = "res://scenes/server/dedicated_server.tscn"
const MAX_LIFETIME_SECONDS: float = 120.0

var _server: DedicatedServer = null


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	if packed == null:
		print("MARKER dedicated FAIL scene_load")
		quit(2)
		return
	_server = packed.instantiate() as DedicatedServer
	if _server == null:
		print("MARKER dedicated FAIL root_type")
		quit(2)
		return
	_server.name = "DedicatedServer"
	root.add_child(_server)
	await process_frame
	if not _server.is_listening():
		print("MARKER dedicated FAIL not_listening")
		quit(2)
		return
	print("MARKER dedicated_ready port=%d max_rooms=%d pid=%d" % [
		_server.get_server_port(),
		_server.get_config().max_rooms,
		OS.get_process_id(),
	])
	print("MARKER dedicated_transport transport=%s" % _server.get_transport())
	var started_msec: int = Time.get_ticks_msec()
	var last_report_msec: int = started_msec
	while true:
		await process_frame
		var now_msec: int = Time.get_ticks_msec()
		if now_msec - started_msec >= int(MAX_LIFETIME_SECONDS * 1000.0):
			break
		if now_msec - last_report_msec >= 1000:
			last_report_msec = now_msec
			if _server.get_simulation_count() > 0:
				print("MARKER dedicated_state sims=%d rooms=%d" % [
					_server.get_simulation_count(),
					_server.get_room_registry().get_room_count(),
				])
	print("MARKER dedicated FAIL lifetime_exceeded")
	quit(1)
