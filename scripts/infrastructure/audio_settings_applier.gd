class_name AudioSettingsApplier
extends RefCounted
## Applies persisted 0..100 volume settings from [GameSettings] to the audio
## buses Master, Music and SFX.
##
## Buses are created on demand (sent to Master) so a fresh project/headless
## test run without an authored bus layout still has working volume controls.
## Values are stored as linear percentages; AudioServer receives dB (-80 dB at
## 0%, muted) and 0 dB at 100%. Pure static API; safe in headless runs.

const BUS_MASTER: StringName = &"Master"
const BUS_MUSIC: StringName = &"Music"
const BUS_SFX: StringName = &"SFX"

const KEY_TO_BUS: Dictionary = {
	&"master_volume": &"Master",
	&"music_volume": &"Music",
	&"sfx_volume": &"SFX",
}

const MANAGED_BUSES: Array[StringName] = [&"Master", &"Music", &"SFX"]


## Ensures the Music and SFX buses exist (created if absent, sent to Master)
## and returns true when all managed buses are available.
static func ensure_buses() -> bool:
	for bus_name: StringName in [BUS_MUSIC, BUS_SFX]:
		var index: int = AudioServer.get_bus_index(bus_name)
		if index == -1:
			AudioServer.add_bus()
			index = AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, BUS_MASTER)
	return AudioServer.get_bus_index(BUS_MASTER) != -1


## Applies a settings snapshot dictionary containing master/music/sfx keys.
## Missing or non-numeric entries are ignored (existing bus values stay).
static func apply_values(values: Dictionary) -> void:
	if not ensure_buses():
		return
	for key: StringName in KEY_TO_BUS.keys():
		if not values.has(key):
			continue
		var volume: Variant = values[key]
		if typeof(volume) != TYPE_INT and typeof(volume) != TYPE_FLOAT:
			continue
		apply_bus_volume(KEY_TO_BUS[key] as StringName, int(volume))


## Applies one 0..100 volume to the named bus. Clamps and rounds the value.
static func apply_bus_volume(bus_name: StringName, volume_0_100: int) -> void:
	if not ensure_buses():
		return
	var index: int = AudioServer.get_bus_index(bus_name)
	if index == -1:
		return
	var clamped: int = clampi(volume_0_100, GameSettings.VOLUME_MIN, GameSettings.VOLUME_MAX)
	if clamped <= 0:
		AudioServer.set_bus_mute(index, true)
		AudioServer.set_bus_volume_db(index, -80.0)
		return
	AudioServer.set_bus_mute(index, false)
	AudioServer.set_bus_volume_db(index, linear_to_db(float(clamped) / 100.0))


## Returns the stored linear volume (0..100) for a managed bus.
static func get_bus_volume(bus_name: StringName) -> int:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index == -1:
		return 0
	if AudioServer.is_bus_mute(index):
		return 0
	return clampi(int(roundf(db_to_linear(AudioServer.get_bus_volume_db(index)) * 100.0)), 0, 100)


## Resets the managed buses to 100% (unmuted, 0 dB).
static func reset_buses() -> void:
	if not ensure_buses():
		return
	for bus_name: StringName in MANAGED_BUSES:
		apply_bus_volume(bus_name, 100)
