extends "res://tests/framework/test_case.gd"
## Pure headless tests for the shared command rate limiter.


# --- CommandRateLimiter --------------------------------------------------------

func test_rate_limiter_admits_budget_then_refills_with_sliding_window() -> void:
	var limiter := CommandRateLimiter.new()
	assert_eq(limiter.get_max_requests_per_second(), 20, "default budget is 20/s")
	assert_eq(limiter.get_window_seconds(), 1.0, "default window is 1s")
	for index: int in range(20):
		assert_true(limiter.allow(7, 0.0), "request %d inside budget must pass" % index)
	assert_false(limiter.allow(7, 0.0), "21st request in the same instant must be rejected")
	assert_eq(limiter.get_recent_count(7, 0.0), 20, "rejected request is not recorded")
	assert_false(limiter.allow(7, 0.999), "budget stays exhausted until the window rolls")
	assert_true(limiter.allow(7, 1.0), "the t=0.0 burst leaves the window at t=1.0")
	for index: int in range(19):
		assert_true(limiter.allow(7, 1.0 + 0.001 * float(index)), "remaining slot %d refills" % index)
	assert_false(limiter.allow(7, 1.0), "budget exhausted again")
	assert_false(limiter.allow(7, 1.05), "still exhausted shortly after")
	assert_true(limiter.allow(7, 2.0), "earliest refill expires one window after it was recorded")

	# Staggered requests free one slot each as the window slides.
	# Timestamps use exact binary fractions so the 1.0s window boundary is exact.
	var staggered := CommandRateLimiter.new(2, 1.0)
	assert_true(staggered.allow(3, 0.0))
	assert_true(staggered.allow(3, 0.5))
	assert_false(staggered.allow(3, 0.75), "both requests still inside the window")
	assert_true(staggered.allow(3, 1.0), "only the request at t=0.0 expired")
	assert_false(staggered.allow(3, 1.25), "the request at t=0.5 is still inside the window")
	assert_true(staggered.allow(3, 1.5), "the request at t=0.5 expired at t=1.5")


func test_rate_limiter_keys_are_independent_and_resettable() -> void:
	var limiter := CommandRateLimiter.new(2, 0.5)
	assert_true(limiter.allow(1, 10.0))
	assert_true(limiter.allow(1, 10.1))
	assert_false(limiter.allow(1, 10.2), "key 1 is exhausted")
	assert_true(limiter.allow(2, 10.2), "key 2 has its own budget")
	assert_true(limiter.allow(2, 10.2))
	assert_false(limiter.allow(2, 10.2))
	assert_true(limiter.allow(1, 10.6), "key 1 refills after its 0.5s window")
	limiter.reset(1)
	assert_true(limiter.allow(1, 10.6), "reset clears the key's history")
	limiter.clear()
	assert_eq(limiter.get_recent_count(2, 10.6), 0, "clear drops every key")


func test_rate_limiter_rejects_invalid_input_and_sanitizes_constructor() -> void:
	var limiter := CommandRateLimiter.new(0, -3.0)
	assert_eq(limiter.get_max_requests_per_second(), 1, "budget is clamped to at least 1")
	assert_eq(limiter.get_window_seconds(), CommandRateLimiter.DEFAULT_WINDOW_SECONDS, "invalid window falls back")
	assert_false(limiter.allow(1, NAN), "NaN clock is rejected")
	assert_false(limiter.allow(1, INF), "infinite clock is rejected")
	assert_false(limiter.allow(1, -INF), "negative infinite clock is rejected")
	assert_true(limiter.allow(1, 5.0), "finite clock still works after rejections")
	assert_false(limiter.allow(1, 5.5), "budget of 1 is enforced")
	assert_eq(limiter.get_recent_count(1, NAN), 0, "invalid clock reports zero recent requests")
