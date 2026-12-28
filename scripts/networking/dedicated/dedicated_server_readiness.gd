class_name DedicatedServerReadiness
extends RefCounted
## Atomic readiness-file publisher for [DedicatedServer] startup.
## Kept out of the server composition root so the launch/readiness I/O policy
## is isolated, bounded and unit-testable. The path comes from server operator
## config (`DedicatedServerConfig.ready_file`, already sanitized/clamped); it is
## never derived from client input.


## Writes `ready port=<p> max_rooms=<n>\n` to [param path] atomically (temp
## file + rename) and returns OK, or an error after logging context. Empty
## paths are a no-op success (readiness file disabled).
static func write_ready_file(path: String, port: int, max_rooms: int) -> Error:
	if path.is_empty():
		return OK
	var directory: String = path.get_base_dir()
	if not directory.is_empty():
		DirAccess.make_dir_recursive_absolute(directory)
	var temp_path: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		printerr("[dedicated] could not open ready file '%s' for writing" % temp_path)
		return ERR_CANT_OPEN
	file.store_string("ready port=%d max_rooms=%d\n" % [port, max_rooms])
	file.close()
	var rename_error: Error = DirAccess.rename_absolute(temp_path, path)
	if rename_error != OK:
		printerr("[dedicated] could not publish ready file '%s' (error %d)" % [path, int(rename_error)])
		return rename_error
	return OK
