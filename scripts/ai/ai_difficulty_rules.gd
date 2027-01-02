class_name AiDifficultyRules
extends RefCounted
## Resolves the honour-free difficulty axes shared by AI profile resources and
## optional global [AiRuntimeConfig] overrides. Easy/Normal profiles scan
## threats slowly, balance workers at 75% efficiency, cast hero skills half the
## time, and skip retreat/repair; Hard/Brutal profiles scan every 1.5 s at full
## micro quality.

const DEFAULT_THREAT_SCAN_INTERVAL: float = 2.0
const DEFAULT_WORKER_BALANCE_EFFICIENCY: float = 1.0
const DEFAULT_HERO_SKILL_CHANCE: float = 1.0
const DEFAULT_RETREAT_ENABLED: bool = true
const DEFAULT_REPAIR_ENABLED: bool = true


static func threat_scan_interval(profile: AiProfileDefinition, config: AiRuntimeConfig = null) -> float:
	if config != null and not config.use_profile_difficulty_axes:
		return clampf(config.threat_scan_interval_seconds, 0.5, 10.0)
	if profile != null and is_finite(profile.threat_scan_interval):
		return clampf(profile.threat_scan_interval, 0.5, 10.0)
	return DEFAULT_THREAT_SCAN_INTERVAL


static func worker_balance_efficiency(profile: AiProfileDefinition, config: AiRuntimeConfig = null) -> float:
	if config != null and not config.use_profile_difficulty_axes:
		return clampf(config.worker_balance_efficiency, 0.0, 1.0)
	if profile != null and is_finite(profile.worker_balance_efficiency):
		return clampf(profile.worker_balance_efficiency, 0.0, 1.0)
	return DEFAULT_WORKER_BALANCE_EFFICIENCY


static func hero_skill_trigger_chance(profile: AiProfileDefinition, config: AiRuntimeConfig = null) -> float:
	if config != null and not config.use_profile_difficulty_axes:
		return clampf(config.hero_skill_trigger_chance, 0.0, 1.0)
	if profile != null and is_finite(profile.hero_skill_trigger_chance):
		return clampf(profile.hero_skill_trigger_chance, 0.0, 1.0)
	return DEFAULT_HERO_SKILL_CHANCE


static func retreat_enabled(profile: AiProfileDefinition, config: AiRuntimeConfig = null) -> bool:
	if config != null and not config.use_profile_difficulty_axes:
		return config.retreat_enabled
	if profile != null:
		return profile.retreat_enabled
	return DEFAULT_RETREAT_ENABLED


static func repair_enabled(profile: AiProfileDefinition, config: AiRuntimeConfig = null) -> bool:
	if config != null and not config.use_profile_difficulty_axes:
		return config.repair_enabled
	if profile != null:
		return profile.repair_enabled
	return DEFAULT_REPAIR_ENABLED
