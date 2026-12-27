extends "res://tests/framework/test_case.gd"
## EventBus pub/sub contract: subscribe/unsubscribe/publish/clear/reset and
## the Agent 6 extensions (has_listeners, unsubscribe_all).

var _received: Array[Dictionary] = []


func after_each() -> void:
	EventBus.reset()
	_received.clear()


func _on_event(payload: Dictionary) -> void:
	_received.append(payload)


func test_reset_after_each_leaves_bus_empty() -> void:
	EventBus.clear()
	assert_eq(EventBus.get_topics().size(), 0)
	assert_eq(EventBus.get_published_count(), 0)


func test_subscribe_publish_and_unsubscribe() -> void:
	var callback: Callable = Callable(self, "_on_event")
	assert_true(EventBus.subscribe(&"combat_hit", callback))
	assert_false(EventBus.subscribe(&"combat_hit", callback), "duplicate subscriptions are ignored")
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 1)
	var delivered: int = EventBus.publish(&"combat_hit", {"damage": 12.5, "attacker_id": 1})
	assert_eq(delivered, 1)
	assert_eq(_received.size(), 1)
	assert_almost_eq(float(_received[0].get("damage", 0.0)), 12.5)
	assert_true(EventBus.unsubscribe(&"combat_hit", callback))
	assert_false(EventBus.unsubscribe(&"combat_hit", callback))
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 0)
	assert_eq(EventBus.publish(&"combat_hit", {"damage": 1.0}), 0)
	assert_eq(EventBus.get_published_count(), 2, "published count increments even without listeners")


func test_invalid_inputs_are_rejected() -> void:
	assert_false(EventBus.subscribe(&"", Callable(self, "_on_event")))
	assert_false(EventBus.subscribe(&"combat_hit", Callable()))
	assert_eq(EventBus.publish(&"", {"ignored": true}), 0)
	assert_eq(EventBus.publish(&"never_subscribed"), 0)
	assert_eq(EventBus.get_published_count(), 1)


func test_default_payload_is_empty_dictionary() -> void:
	EventBus.subscribe(&"season_changed", Callable(self, "_on_event"))
	EventBus.publish(&"season_changed")
	assert_eq(_received.size(), 1)
	assert_true(_received[0].is_empty())


func test_topics_are_sorted_and_clear_scoped() -> void:
	EventBus.subscribe(&"weather_changed", Callable(self, "_on_event"))
	EventBus.subscribe(&"combat_hit", Callable(self, "_on_event"))
	EventBus.subscribe(&"ability_cast", Callable(self, "_on_event"))
	assert_eq(str(EventBus.get_topics()), str([&"ability_cast", &"combat_hit", &"weather_changed"]))
	assert_true(EventBus.has_listeners(&"combat_hit"))
	assert_false(EventBus.has_listeners(&"unit_died"))
	EventBus.clear(&"combat_hit")
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 0)
	assert_eq(EventBus.get_listener_count(&"ability_cast"), 1)
	EventBus.clear()
	assert_eq(EventBus.get_topics().size(), 0)


func test_callback_can_unsubscribe_during_publish() -> void:
	var second: Callable = Callable(self, "_on_event")
	var first: Callable = Callable(self, "_unsubscribe_second").bind(second)
	EventBus.subscribe(&"combat_hit", first)
	EventBus.subscribe(&"combat_hit", second)
	var delivered: int = EventBus.publish(&"combat_hit", {"damage": 3.0})
	assert_eq(delivered, 2, "publish iterates a snapshot of listeners")
	assert_eq(_received.size(), 1, "second listener still receives the in-flight publish")
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 1)
	var second_delivered: int = EventBus.publish(&"combat_hit", {"damage": 4.0})
	assert_eq(second_delivered, 1, "removed listener no longer receives later publishes")
	assert_eq(_received.size(), 1)


func _unsubscribe_second(_payload: Dictionary, second: Callable) -> void:
	EventBus.unsubscribe(&"combat_hit", second)


func test_unsubscribe_all_removes_every_topic_registration() -> void:
	var shared: Callable = Callable(self, "_on_event")
	var other: Callable = Callable(self, "_other_record")
	EventBus.subscribe(&"combat_hit", shared)
	EventBus.subscribe(&"unit_died", shared)
	EventBus.subscribe(&"combat_hit", other)
	assert_eq(EventBus.unsubscribe_all(shared), 2)
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 1)
	assert_eq(EventBus.get_listener_count(&"unit_died"), 0)
	assert_eq(EventBus.unsubscribe_all(Callable()), 0)
	assert_eq(EventBus.unsubscribe_all(shared), 0)


func _other_record(_payload: Dictionary) -> void:
	pass


func test_reset_clears_listeners_and_counter() -> void:
	EventBus.subscribe(&"combat_hit", Callable(self, "_on_event"))
	EventBus.publish(&"combat_hit", {"damage": 1.0})
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 1)
	assert_eq(EventBus.get_published_count(), 1)
	EventBus.reset()
	assert_eq(EventBus.get_listener_count(&"combat_hit"), 0)
	assert_eq(EventBus.get_published_count(), 0)
	assert_eq(EventBus.get_topics().size(), 0)
