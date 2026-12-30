class_name AiVariety
extends RefCounted
## Seeded behaviour variety for one AI: irregular timing, per-wave attack
## styles and stable target biases. All randomness comes from one RNG seeded by
## the match planning seed, so the same match replays identically while
## different matches, players and waves do not repeat the same pattern.

const STYLE_FRONTAL: StringName = &"frontal"
const STYLE_FLANK: StringName = &"flank"
const STYLE_RAID: StringName = &"raid"
const STYLE_SIEGE: StringName = &"siege"
const STYLE_WEIGHTS: Dictionary = {
	STYLE_FRONTAL: 0.34, STYLE_FLANK: 0.30, STYLE_RAID: 0.20, STYLE_SIEGE: 0.16,
}
## Max relative distance penalty a target may get from the wave bias.
const TARGET_BIAS: float = 0.30
## Player-wide bias so free-for-all waves do not always hit the neighbour.
const PLAYER_BIAS: float = 0.35
const FLANK_MIN_DISTANCE: float = 32.0
const FLANK_OFFSET_MIN: float = 12.0
const FLANK_OFFSET_MAX: float = 24.0

var wave_index: int = 0
var wave_style: StringName = STYLE_FRONTAL
var wave_force_offset: int = 0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _wave_salt: int = 0
var _style_weights: Dictionary = {}


func reset(seed_value: int) -> void:
	_rng = RandomNumberGenerator.new()
	_rng.seed = hash("wars.zurna.ai.variety.%d" % seed_value)
	wave_index = 0
	# Match personality: this AI leans toward some styles more than others.
	_style_weights.clear()
	for raw_style: Variant in STYLE_WEIGHTS.keys():
		_style_weights[raw_style] = float(STYLE_WEIGHTS[raw_style]) * _rng.randf_range(0.5, 1.6)
	roll_wave()


## [param base] scaled by a random factor within the given range.
func jitter(base: float, low: float, high: float) -> float:
	return base * _rng.randf_range(low, high)


func range_int(low: int, high: int) -> int:
	return _rng.randi_range(low, high)


func unit_roll() -> float:
	return _rng.randf()


## Rolls the style, force requirement and target bias of the next attack wave.
func roll_wave() -> void:
	wave_index += 1
	_wave_salt = _rng.randi()
	wave_force_offset = [-1, 0, 0, 1, 2][_rng.randi_range(0, 4)]
	var total: float = 0.0
	for raw_weight: Variant in _style_weights.values():
		total += float(raw_weight)
	var roll: float = _rng.randf() * total
	wave_style = STYLE_FRONTAL
	for raw_style: Variant in _style_weights.keys():
		roll -= float(_style_weights[raw_style])
		if roll <= 0.0:
			wave_style = raw_style as StringName
			break


## Distance multiplier (>= 1) for one target, constant during the current wave
## so re-evaluating targets never makes a squad flip between them.
func target_bias(entity_id: int, owner_player_id: int) -> float:
	return (
		(1.0 + TARGET_BIAS * _unit_hash(entity_id))
		* (1.0 + PLAYER_BIAS * _unit_hash(-owner_player_id - 1))
	)


func _unit_hash(value: int) -> float:
	return float(hash(Vector2i(value, _wave_salt)) & 0xffff) / 65535.0


## Off-axis staging point for a flanking wave, or Vector3.INF for direct waves.
func flank_point(from: Vector3, target: Vector3) -> Vector3:
	if wave_style != STYLE_FLANK or not from.is_finite() or not target.is_finite():
		return Vector3.INF
	var line := Vector2(target.x - from.x, target.z - from.z)
	if line.length() < FLANK_MIN_DISTANCE:
		return Vector3.INF
	var side: float = 1.0 if _rng.randf() < 0.5 else -1.0
	var offset: Vector2 = (
		line.normalized().orthogonal() * side * _rng.randf_range(FLANK_OFFSET_MIN, FLANK_OFFSET_MAX)
	)
	var along: float = _rng.randf_range(0.55, 0.75)
	return Vector3(from.x + line.x * along + offset.x, 0.0, from.z + line.y * along + offset.y)
