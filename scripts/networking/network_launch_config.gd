class_name NetworkLaunchConfig
extends RefCounted
## Static launch intent handed from the main menu to the multiplayer match scene.
##
## `change_scene_to_file()` cannot pass arguments, so the menu writes the chosen
## mode/address/port here and the network match consumes it in `_ready()`. The
## values are intentionally plain presentation-layer boot parameters; they never
## carry gameplay authority or trusted player state.

const MODE_LOCAL_AI: StringName = &"local_ai"
const MODE_HOST: StringName = &"host"
const MODE_JOIN: StringName = &"join"
const DEFAULT_ADDRESS: String = "127.0.0.1"
const DEFAULT_PORT: int = 7000
const MIN_PORT: int = 1024
const MAX_PORT: int = 65535

static var mode: StringName = MODE_LOCAL_AI
static var address: String = DEFAULT_ADDRESS
static var port: int = DEFAULT_PORT


## Selects "host a LAN duel" (this process is the authoritative server + slot 1).
static func configure_host(p_port: int = DEFAULT_PORT) -> void:
	mode = MODE_HOST
	address = DEFAULT_ADDRESS
	port = sanitize_port(p_port)


## Selects "join a LAN duel" as slot 2.
static func configure_join(p_address: String = DEFAULT_ADDRESS, p_port: int = DEFAULT_PORT) -> void:
	mode = MODE_JOIN
	var trimmed_address: String = p_address.strip_edges()
	address = trimmed_address if not trimmed_address.is_empty() else DEFAULT_ADDRESS
	port = sanitize_port(p_port)


## Restores the neutral defaults (local single-player launch intent).
static func reset() -> void:
	mode = MODE_LOCAL_AI
	address = DEFAULT_ADDRESS
	port = DEFAULT_PORT


## Clamps out-of-range port values to the valid TCP/UDP port range.
static func sanitize_port(candidate: int) -> int:
	return clampi(candidate, MIN_PORT, MAX_PORT)
