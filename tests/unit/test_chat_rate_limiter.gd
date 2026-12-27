extends "res://tests/framework/test_case.gd"
## ChatRateLimiter: sliding window (3 / 3 s), minimum gap (0.35 s), retry-after
## hints, deterministic clock and bounded peer tracking.


func test_allows_burst_up_to_window_limit() -> void:
	var limiter := ChatRateLimiter.new()
	assert_eq(limiter.get_max_messages(), 3)
	assert_eq(limiter.get_window_ms(), 3000)
	assert_eq(limiter.get_min_interval_ms(), 350)
	assert_true(limiter.try_consume(7, 0))
	assert_false(limiter.try_consume(7, 100), "min interval blocks a fast second message")
	assert_true(limiter.try_consume(7, 350))
	assert_false(limiter.try_consume(7, 500))
	assert_true(limiter.try_consume(7, 700))
	assert_false(limiter.try_consume(7, 2000), "window is full after three messages")
	assert_eq(limiter.get_retry_after_ms(7, 2000), 1000)
	assert_true(limiter.try_consume(7, 3000), "first message leaves the window at 3000 ms")
	assert_true(limiter.try_consume(7, 3350))
	assert_true(limiter.try_consume(7, 3700))
	assert_false(limiter.try_consume(7, 4000))
	assert_eq(limiter.get_retry_after_ms(7, 4000), 2000, "oldest in-window message (3000 ms) frees a slot at 6000 ms")
	assert_true(limiter.try_consume(7, 6000))


func test_min_interval_retry_after_and_reject_does_not_record() -> void:
	var limiter := ChatRateLimiter.new()
	assert_eq(limiter.get_retry_after_ms(3, 100), 0)
	assert_true(limiter.try_consume(3, 100))
	assert_eq(limiter.get_retry_after_ms(3, 100), 350)
	assert_eq(limiter.get_retry_after_ms(3, 300), 150)
	assert_eq(limiter.get_retry_after_ms(3, 449), 1)
	assert_eq(limiter.get_retry_after_ms(3, 450), 0)
	assert_false(limiter.try_consume(3, 449))
	assert_true(limiter.try_consume(3, 450), "rejected attempts do not consume budget")


func test_peers_are_independent() -> void:
	var limiter := ChatRateLimiter.new()
	assert_true(limiter.try_consume(1, 1000))
	assert_true(limiter.try_consume(2, 1000))
	assert_true(limiter.try_consume(2, 1400))
	assert_false(limiter.try_consume(1, 1100))
	assert_eq(limiter.get_retry_after_ms(1, 1100), 250)
	limiter.reset_peer(1)
	assert_eq(limiter.get_retry_after_ms(1, 1100), 0)
	assert_true(limiter.try_consume(1, 1100))
	assert_eq(limiter.get_tracked_peer_count(), 2)


func test_configure_custom_budget_and_reset() -> void:
	var limiter := ChatRateLimiter.new()
	limiter.configure(1, 1.0, 0.0)
	assert_eq(limiter.get_max_messages(), 1)
	assert_eq(limiter.get_window_ms(), 1000)
	assert_eq(limiter.get_min_interval_ms(), 0)
	assert_true(limiter.try_consume(5, 0))
	assert_false(limiter.try_consume(5, 500))
	assert_eq(limiter.get_retry_after_ms(5, 500), 500)
	assert_true(limiter.try_consume(5, 1000))
	limiter.reset()
	assert_eq(limiter.get_tracked_peer_count(), 0)
	assert_true(limiter.try_consume(5, 1000))
	limiter.configure(0, -4.0, -2.0)
	assert_eq(limiter.get_max_messages(), 1, "non-positive budgets clamp to 1")
	assert_eq(limiter.get_window_ms(), 3000, "invalid window falls back to default")
	assert_eq(limiter.get_min_interval_ms(), 350, "invalid interval falls back to default")
	limiter.configure(99, 999.0, 999.0)
	assert_eq(limiter.get_max_messages(), ChatRateLimiter.MAX_MESSAGES_CEILING)
	assert_eq(limiter.get_window_ms(), int(ChatRateLimiter.MAX_WINDOW_SECONDS * 1000.0))
	assert_eq(limiter.get_min_interval_ms(), int(ChatRateLimiter.MAX_MIN_INTERVAL_SECONDS * 1000.0))


func test_tracked_peers_are_bounded_and_oldest_evicted() -> void:
	var limiter := ChatRateLimiter.new()
	for peer_id: int in range(1, ChatRateLimiter.MAX_TRACKED_PEERS + 1):
		assert_true(limiter.try_consume(peer_id, 100))
	assert_eq(limiter.get_tracked_peer_count(), ChatRateLimiter.MAX_TRACKED_PEERS)
	assert_true(limiter.try_consume(999, 100))
	assert_eq(limiter.get_tracked_peer_count(), ChatRateLimiter.MAX_TRACKED_PEERS)
	assert_eq(limiter.get_retry_after_ms(1, 100), 0, "oldest peer was evicted")
	assert_eq(limiter.get_retry_after_ms(2, 100), 350, "newer peers stay tracked")


func test_clock_jump_back_is_conservative() -> void:
	var limiter := ChatRateLimiter.new()
	assert_true(limiter.try_consume(4, 5000))
	assert_false(limiter.try_consume(4, 4000))
	assert_true(limiter.get_retry_after_ms(4, 4000) > 0)
	assert_true(limiter.try_consume(4, 5350))
