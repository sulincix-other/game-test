class_name HeroRecallRules
extends RefCounted
## Pure Town Center hero-recall cost and cast-time formula.
##
## Recall_Gold = 60 + Hero_Level * 35
## Recall_Seconds = 12 + Hero_Level * 2
## Levels are clamped to the progression range (1..max) so malformed callers
## can never produce negative/zero costs or instant recalls.

const BASE_GOLD: int = 60
const GOLD_PER_LEVEL: int = 35
const BASE_SECONDS: float = 12.0
const SECONDS_PER_LEVEL: float = 2.0
const MIN_LEVEL: int = 1
const MAX_LEVEL: int = 10


static func normalize_level(level: int) -> int:
	return clampi(level, MIN_LEVEL, MAX_LEVEL)


static func recall_gold(level: int) -> int:
	return BASE_GOLD + normalize_level(level) * GOLD_PER_LEVEL


static func recall_seconds(level: int) -> float:
	return BASE_SECONDS + float(normalize_level(level)) * SECONDS_PER_LEVEL


static func recall_cost(level: int) -> Dictionary:
	return {"gold": recall_gold(level)}


## Compact HUD countdown label ("14s", "0s" when ready).
static func format_seconds(seconds: float) -> String:
	if not is_finite(seconds) or seconds <= 0.0:
		return "0s"
	return "%ds" % maxi(1, int(ceilf(seconds)))


## Fraction of the recall cast completed in 0..1.
static func recall_progress(total_seconds: float, remaining_seconds: float) -> float:
	if not is_finite(total_seconds) or total_seconds <= 0.0:
		return 1.0
	if not is_finite(remaining_seconds):
		return 0.0
	return clampf((total_seconds - remaining_seconds) / total_seconds, 0.0, 1.0)
