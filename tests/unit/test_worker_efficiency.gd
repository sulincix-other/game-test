extends "res://tests/framework/test_case.gd"
## Unit tests for worker efficiency/fatigue mechanics.


func test_efficiency_starts_at_maximum() -> void:
	var rules := WorkerEfficiencyRules.new()
	var efficiency: float = rules.tick_worker_efficiency(1001, 0.5, SkirmishUnitEntity.TASK_GATHER)
	assert_almost_eq(efficiency, WorkerEfficiencyRules.MAX_EFFICIENCY, 0.001)


func test_efficiency_remains_high_before_onset() -> void:
	var rules := WorkerEfficiencyRules.new()
	var efficiency: float
	
	# Tick up to just before onset (15 seconds)
	for tick: int in range(14):
		efficiency = rules.tick_worker_efficiency(1001, 1.0, SkirmishUnitEntity.TASK_GATHER)
	
	assert_almost_eq(efficiency, WorkerEfficiencyRules.MAX_EFFICIENCY, 0.001)


func test_efficiency_degrades_after_onset() -> void:
	var rules := WorkerEfficiencyRules.new()
	var efficiency: float
	
	# Tick to onset (15 seconds)
	for tick: int in range(15):
		efficiency = rules.tick_worker_efficiency(1001, 1.0, SkirmishUnitEntity.TASK_GATHER)
	assert_almost_eq(efficiency, WorkerEfficiencyRules.MAX_EFFICIENCY, 0.001)
	
	# Tick past onset (20 seconds total)
	for tick: int in range(5):
		efficiency = rules.tick_worker_efficiency(1001, 1.0, SkirmishUnitEntity.TASK_GATHER)
	
	# Efficiency should be degrading
	assert_less_equal(efficiency, WorkerEfficiencyRules.MAX_EFFICIENCY - 0.001)
	assert_greater(efficiency, WorkerEfficiencyRules.MIN_EFFICIENCY)


func test_efficiency_reaches_minimum_at_max_fatigue() -> void:
	var rules := WorkerEfficiencyRules.new()
	
	# Tick for 60+ seconds (max fatigue)
	for tick: int in range(61):
		var efficiency: float = rules.tick_worker_efficiency(1001, 1.0, SkirmishUnitEntity.TASK_GATHER)
	
	# Final efficiency should be at minimum (allow small tolerance for floating point)
	var final_efficiency: float = rules.tick_worker_efficiency(1001, 0.1, SkirmishUnitEntity.TASK_GATHER)
	assert_almost_eq(final_efficiency, WorkerEfficiencyRules.MIN_EFFICIENCY, 0.01)


func test_task_change_resets_fatigue() -> void:
	var rules := WorkerEfficiencyRules.new()
	
	# Gather for 20 seconds (past onset)
	for tick: int in range(20):
		rules.tick_worker_efficiency(1001, 1.0, SkirmishUnitEntity.TASK_GATHER)
	
	# Switch to idle (should reset)
	var efficiency: float = rules.tick_worker_efficiency(1001, 1.0, SkirmishUnitEntity.TASK_IDLE)
	assert_almost_eq(efficiency, WorkerEfficiencyRules.MAX_EFFICIENCY, 0.001)


func test_efficiency_state_is_retrievable() -> void:
	var rules := WorkerEfficiencyRules.new()
	
	# Gather for 30 seconds
	for tick: int in range(30):
		rules.tick_worker_efficiency(1001, 1.0, SkirmishUnitEntity.TASK_GATHER)
	
	# One more tick to get the final state
	rules.tick_worker_efficiency(1001, 1.0, SkirmishUnitEntity.TASK_GATHER)
	
	var state: Dictionary = rules.get_worker_fatigue_state(1001)
	assert_true("fatigue_time" in state)
	assert_true("efficiency" in state)
	assert_almost_eq(state["fatigue_time"], 30.0, 1.5)
	assert_less_equal(state["efficiency"], WorkerEfficiencyRules.MAX_EFFICIENCY - 0.001)


func test_multiple_workers_independent_fatigue() -> void:
	var rules := WorkerEfficiencyRules.new()
	
	# Worker 1001 gathers for 30 seconds
	for tick: int in range(30):
		rules.tick_worker_efficiency(1001, 1.0, SkirmishUnitEntity.TASK_GATHER)
	
	# Worker 1002 is fresh
	var efficiency_1001: float = rules.tick_worker_efficiency(1001, 1.0, SkirmishUnitEntity.TASK_GATHER)
	var efficiency_1002: float = rules.tick_worker_efficiency(1002, 1.0, SkirmishUnitEntity.TASK_GATHER)
	
	assert_less_equal(efficiency_1001, WorkerEfficiencyRules.MAX_EFFICIENCY - 0.001)
	assert_almost_eq(efficiency_1002, WorkerEfficiencyRules.MAX_EFFICIENCY, 0.001)


func test_reset_clears_fatigue() -> void:
	var rules := WorkerEfficiencyRules.new()
	
	# Gather for 30 seconds
	for tick: int in range(30):
		rules.tick_worker_efficiency(1001, 1.0, SkirmishUnitEntity.TASK_GATHER)
	
	# Reset
	rules.reset_worker_fatigue(1001)
	
	# Should be fresh now
	var efficiency: float = rules.tick_worker_efficiency(1001, 1.0, SkirmishUnitEntity.TASK_GATHER)
	assert_almost_eq(efficiency, WorkerEfficiencyRules.MAX_EFFICIENCY, 0.001)
