class_name AdaptiveQualityGovernor
extends RefCounted
## Pure frame-time governor for presentation-only battle adaptation.
##
## Watches a smoothed frame time and returns a small presentation level:
##   0 FULL    — the user's persisted Low/Medium/High preset, untouched.
##   1 REDUCED — nonessential grounding blobs off + shorter sun shadow reach.
##   2 MINIMAL — additionally sun shadows / optional post-processing off and a
##               reduced 3D render scale (full 3D models and limb animations
##               stay enabled at every level).
## It never writes GameSettings and never alters gameplay truth; manual preset
## changes reset it. Hysteresis (slower to escalate than to recover) avoids
## quality flicker. Pure and deterministic so tests can feed synthetic frames.

const LEVEL_FULL: int = 0
const LEVEL_REDUCED: int = 1
const LEVEL_MINIMAL: int = 2
const LEVEL_MIN: int = LEVEL_FULL
const LEVEL_MAX: int = LEVEL_MINIMAL

## Deltas above this are loading stalls / debugger breaks, not gameplay frames;
## they are ignored so a single hitch cannot flip quality.
const IGNORE_FRAME_SECONDS: float = 0.5
## EMA weight per sample (~6-7 frames time constant at 30 fps; responsive but
## ignores one-frame spikes).
const SMOOTHING_ALPHA: float = 0.15
## Escalate when sustained average frame time is slower than 20 FPS.
const SLOW_FRAME_SECONDS: float = 1.0 / 20.0
## Recover only when sustained average frame time is faster than 45 FPS.
const RECOVER_FRAME_SECONDS: float = 1.0 / 45.0
## Sustained slow time before stepping down one level (prevents transient dips).
const SLOW_HOLD_SECONDS: float = 1.5
## Additional sustained slow time after REDUCED before stepping to MINIMAL
## (total ~5 s below 20 FPS: 1.5 s to REDUCED + 3.5 s to MINIMAL).
const SEVERE_HOLD_SECONDS: float = 3.5
## Sustained fast time before stepping back up one level.
const RECOVER_HOLD_SECONDS: float = 4.0
## 3D render scale multiplier applied to the preset scale at MINIMAL.
const ADAPTIVE_RENDER_SCALE_MULTIPLIER: float = 0.75
## Hard floor keeps silhouettes/animations readable on the weakest hardware.
const MIN_ADAPTIVE_RENDER_SCALE: float = 0.45
## Sun shadow reach multiplier at REDUCED (fewer shadow-map texels in use).
const ADAPTIVE_SHADOW_DISTANCE_SCALE: float = 0.6

var _level: int = LEVEL_FULL
var _smoothed_seconds: float = 0.0
var _has_sample: bool = false
var _slow_elapsed: float = 0.0
var _fast_elapsed: float = 0.0


## Feeds one frame delta and returns the current level. Level changes are
## applied by the caller with a cheap equality check on the previous value.
func sample(delta: float) -> int:
	if not is_finite(delta) or delta <= 0.0 or delta > IGNORE_FRAME_SECONDS:
		return _level
	if not _has_sample:
		_smoothed_seconds = delta
		_has_sample = true
	else:
		_smoothed_seconds = lerpf(_smoothed_seconds, delta, SMOOTHING_ALPHA)
	if _smoothed_seconds > SLOW_FRAME_SECONDS:
		_slow_elapsed += delta
		_fast_elapsed = 0.0
	elif _smoothed_seconds < RECOVER_FRAME_SECONDS:
		_fast_elapsed += delta
		_slow_elapsed = 0.0
	else:
		_slow_elapsed = 0.0
		_fast_elapsed = 0.0
	if _level == LEVEL_FULL and _slow_elapsed >= SLOW_HOLD_SECONDS:
		_set_level(LEVEL_REDUCED)
	elif _level == LEVEL_REDUCED and _slow_elapsed >= SEVERE_HOLD_SECONDS:
		_set_level(LEVEL_MINIMAL)
	elif _level > LEVEL_FULL and _fast_elapsed >= RECOVER_HOLD_SECONDS:
		_set_level(_level - 1)
	return _level


## Current adaptive level (0 FULL, 1 REDUCED, 2 MINIMAL).
func get_level() -> int:
	return _level


## Smoothed frame time in seconds (0 before the first valid sample).
func get_smoothed_frame_seconds() -> float:
	return _smoothed_seconds


## Resets to FULL and drops the running average (manual quality changes).
func reset() -> void:
	_level = LEVEL_FULL
	_smoothed_seconds = 0.0
	_has_sample = false
	_slow_elapsed = 0.0
	_fast_elapsed = 0.0


## Forces a level for deterministic tests/diagnostics; does not touch timers.
func force_level(level: int) -> void:
	_level = clampi(level, LEVEL_MIN, LEVEL_MAX)


## True when adaptive reduction is currently active (level above FULL).
func is_active() -> bool:
	return _level > LEVEL_FULL


## Effective 3D render scale for [param preset_scale] at [param level].
static func effective_render_scale(preset_scale: float, level: int) -> float:
	if clampi(level, LEVEL_MIN, LEVEL_MAX) >= LEVEL_MINIMAL:
		return maxf(MIN_ADAPTIVE_RENDER_SCALE, preset_scale * ADAPTIVE_RENDER_SCALE_MULTIPLIER)
	return preset_scale


func _set_level(level: int) -> void:
	_level = clampi(level, LEVEL_MIN, LEVEL_MAX)
	_slow_elapsed = 0.0
	_fast_elapsed = 0.0
