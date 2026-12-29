class_name BehaviorTreeLOD
extends RefCounted
## AI behavior LOD - reduce decision frequency for distant units.
## Near units (0-30m): full decisions every frame
## Mid units (30-80m): decisions every 2 frames
## Far units (80m+): decisions every 4-8 frames

class AIDecisionConfig:
	var distance_threshold: float
	var decision_interval: float  # Seconds between decisions
	var perception_radius: float  # How far they can see
	var attack_enabled: bool
	var movement_enabled: bool
	
	func _init(d: float, interval: float, perc: float, attack: bool, move: bool) -> void:
		distance_threshold = d
		decision_interval = interval
		perception_radius = perc
		attack_enabled = attack
		movement_enabled = move

var lod_configs: Array[AIDecisionConfig] = []
var entity_decision_timers: Dictionary = {}  # entity_id -> time_until_next_decision
var camera_position: Vector3 = Vector3.ZERO

func _init() -> void:
	# Configure AI decision LOD levels
	
	# LOD 2: Near (0-30m) - Full decisions every frame
	lod_configs.append(AIDecisionConfig.new(30.0, 0.0, 50.0, true, true))
	
	# LOD 1: Mid (30-80m) - Decisions every 0.5s
	lod_configs.append(AIDecisionConfig.new(80.0, 0.5, 40.0, true, true))
	
	# LOD 0: Far (80m+) - Decisions every 2s, reduced perception
	lod_configs.append(AIDecisionConfig.new(10000.0, 2.0, 25.0, false, true))

func get_ai_lod_level(distance: float) -> int:
	for i in range(lod_configs.size()):
		if distance < lod_configs[i].distance_threshold:
			return i
	return lod_configs.size() - 1

func should_make_decision(entity_id: int, delta: float) -> bool:
	# Check if entity should make a decision this frame
	if not entity_decision_timers.has(entity_id):
		entity_decision_timers[entity_id] = 0.0
		return true  # First time, always decide
	
	# Advance timer
	entity_decision_timers[entity_id] -= delta
	
	if entity_decision_timers[entity_id] <= 0.0:
		entity_decision_timers[entity_id] = 0.0  # Reset for next check
		return true  # Time for new decision
	
	return false

func get_decision_config(entity_id: int, position: Vector3, camera_pos: Vector3) -> AIDecisionConfig:
	var distance = camera_pos.distance_to(position)
	var lod_level = get_ai_lod_level(distance)
	var config = lod_configs[lod_level]
	
	# Reset timer with interval from config
	entity_decision_timers[entity_id] = config.decision_interval
	
	return config

func update_entity_ai(entity_id: int, position: Vector3, camera_pos: Vector3, delta: float) -> Dictionary:
	var should_decide = should_make_decision(entity_id, delta)
	var config = get_decision_config(entity_id, position, camera_pos)
	var distance = camera_pos.distance_to(position)
	
	return {
		"should_decide": should_decide,
		"lod_level": get_ai_lod_level(distance),
		"decision_interval": config.decision_interval,
		"perception_radius": config.perception_radius,
		"attack_enabled": config.attack_enabled,
		"movement_enabled": config.movement_enabled
	}

func get_lod_stats() -> Dictionary:
	var total_entities = entity_decision_timers.size()
	
	return {
		"total_entities": total_entities,
		"pending_decisions": entity_decision_timers.values().filter(func(t): return t <= 0.0).size()
	}

func clear_all() -> void:
	entity_decision_timers.clear()
