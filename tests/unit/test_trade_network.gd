extends "res://tests/framework/test_case.gd"
## Tests for TradeNetwork: market<->dock routes, supply/demand price
## fluctuation, buy/sell multipliers, trade pressure and EventBus publishing.

var _bus_payloads: Array[Dictionary] = []


func before_each() -> void:
	EventBus.reset()
	_bus_payloads.clear()
	EventBus.subscribe(&"trade_route_updated", func(payload: Dictionary) -> void: _bus_payloads.append(payload))


func after_each() -> void:
	EventBus.reset()


func test_register_route_requires_market_and_dock() -> void:
	var network := TradeNetwork.new()
	var market: Dictionary = _node(&"market_1", TradeNetwork.NODE_MARKET, Vector2(-4.0, 0.0), 1)
	var dock: Dictionary = _node(&"dock_1", TradeNetwork.NODE_DOCK, Vector2(6.0, 2.0), 1)
	assert_true(network.register_route(&"route.river_trade", market, dock, [&"gold", &"food"]), "market<->dock accepted")
	assert_true(network.has_route(&"route.river_trade"))
	assert_false(network.register_route(&"route.river_trade", market, dock), "duplicate route rejected")
	assert_false(network.register_route(&"route.bad_same", market, _node(&"market_2", TradeNetwork.NODE_MARKET, Vector2.ZERO, 2)), "market<->market rejected")
	assert_false(network.register_route(&"route.bad_kind", market, {"node_id": &"tower_1", "kind": &"tower"}), "unknown kind rejected")
	assert_false(network.register_route(&"", market, dock), "empty id rejected")
	assert_false(network.register_route(&"route.same_node", market, {"node_id": &"market_1", "kind": &"dock"}), "same node rejected")
	assert_eq(network.get_route_ids(), [&"route.river_trade"])
	assert_eq(network.get_goods(&"route.river_trade"), [&"gold", &"food"])
	var route: Dictionary = network.get_route(&"route.river_trade")
	assert_eq((route["origin"] as Dictionary)["kind"], &"market")
	assert_eq((route["destination"] as Dictionary)["kind"], &"dock")
	assert_true(network.is_route_open(&"route.river_trade"))
	assert_eq(_bus_payloads.size(), 1, "registration publishes trade_route_updated")
	assert_eq(_bus_payloads[0]["route_id"], &"route.river_trade")
	assert_eq(_bus_payloads[0]["event"], &"registered")
	assert_true((_bus_payloads[0]["goods"] as Array).has(&"gold"))


func test_default_goods_and_base_prices_quote_neutral_at_start() -> void:
	var network := TradeNetwork.new()
	var ok: bool = network.register_route(&"route.alpha", _market(), _dock())
	assert_true(ok)
	assert_eq(network.get_goods(&"route.alpha"), [&"gold", &"food"], "default goods")
	assert_almost_eq(network.get_price_multiplier(&"route.alpha"), 1.0, 0.0001, "fresh primary multiplier is 1.0")
	assert_almost_eq(network.get_price_multiplier(&"route.alpha", &"food"), 1.0, 0.0001)
	assert_almost_eq(network.get_good_price(&"route.alpha", &"gold"), 2.0, 0.0001, "gold base price 2.0")
	assert_almost_eq(network.get_good_price(&"route.alpha", &"food"), 1.2, 0.0001, "food base price 1.2")
	assert_almost_eq(network.get_buy_multiplier(&"route.alpha", &"gold"), 1.1, 0.0001, "buy includes +10% spread")
	assert_almost_eq(network.get_sell_multiplier(&"route.alpha", &"gold"), 0.9, 0.0001, "sell includes -10% spread")
	var buy_quote: Dictionary = network.quote_buy(&"route.alpha", &"gold", 3)
	assert_true(bool(buy_quote["ok"]))
	assert_almost_eq(float(buy_quote["unit_price"]), 2.2, 0.0001)
	assert_eq(buy_quote["total_cost"], 7, "ceil(2.2 * 3) = 7")
	var sell_quote: Dictionary = network.quote_sell(&"route.alpha", &"gold", 3)
	assert_true(bool(sell_quote["ok"]))
	assert_almost_eq(float(sell_quote["unit_price"]), 1.8, 0.0001)
	assert_eq(sell_quote["total_revenue"], 5, "floor(1.8 * 3) = 5")
	assert_true(float(sell_quote["unit_price"]) < float(buy_quote["unit_price"]), "no buy/sell arbitrage at neutral price")


func test_advance_fluctuates_prices_deterministically_and_publishes() -> void:
	var first := TradeNetwork.new()
	var second := TradeNetwork.new()
	first.configure({"seed": 777})
	second.configure({"seed": 777})
	first.register_route(&"route.river_trade", _market(), _dock(), [&"gold", &"food"])
	second.register_route(&"route.river_trade", _market(), _dock(), [&"gold", &"food"])
	var first_prices: Array[float] = []
	var second_prices: Array[float] = []
	for _step: int in range(20):
		first.advance(1.0)
		second.advance(1.0)
		first_prices.append(first.get_price_multiplier(&"route.river_trade"))
		second_prices.append(second.get_price_multiplier(&"route.river_trade"))
	assert_eq(first_prices, second_prices, "same seed yields identical price series")
	assert_almost_eq(first.get_elapsed(), 20.0, 0.0001)
	var minimum: float = first_prices.min()
	var maximum: float = first_prices.max()
	assert_greater(maximum - minimum, 0.02, "prices fluctuate over time")
	for value: float in first_prices:
		assert_true(value >= TradeNetwork.MIN_PRICE_MULTIPLIER - 0.0001 and value <= TradeNetwork.MAX_PRICE_MULTIPLIER + 0.0001, "multiplier clamped")
	var updated_payloads: int = 0
	for payload: Dictionary in _bus_payloads:
		if payload["event"] == &"updated":
			updated_payloads += 1
	assert_greater(float(updated_payloads), 0.0, "advance publishes updated prices")
	var last: Dictionary = _bus_payloads[_bus_payloads.size() - 1]
	assert_eq(last["route_id"], &"route.river_trade")
	assert_true(last.has("price_multiplier") and last.has("goods") and last.has("prices") and last.has("multipliers"))
	first.advance(0.0)
	first.advance(-2.0)
	assert_almost_eq(first.get_elapsed(), 20.0, 0.0001, "non-positive delta ignored")


func test_different_seeds_diverge() -> void:
	var first := TradeNetwork.new()
	var second := TradeNetwork.new()
	first.configure({"seed": 11})
	second.configure({"seed": 22})
	first.register_route(&"route.a", _market(), _dock(), [&"gold"])
	second.register_route(&"route.a", _market(), _dock(), [&"gold"])
	first.advance(7.0)
	second.advance(7.0)
	assert_true(absf(first.get_price_multiplier(&"route.a") - second.get_price_multiplier(&"route.a")) > 0.0001, "seeds shift phases")


func test_record_trade_pressure_moves_price() -> void:
	var network := TradeNetwork.new()
	network.register_route(&"route.alpha", _market(), _dock(), [&"gold", &"food"])
	var baseline_buy: float = network.get_buy_multiplier(&"route.alpha", &"gold")
	assert_true(network.record_trade(&"route.alpha", &"gold", 6, TradeNetwork.TRADE_BUY), "buy pressure accepted")
	var after_buy: float = network.get_buy_multiplier(&"route.alpha", &"gold")
	assert_greater(after_buy, baseline_buy, "buying raises demand and price")
	var state: Dictionary = network.get_good_state(&"route.alpha", &"gold")
	assert_greater(float(state["demand"]), 1.0)
	assert_almost_eq(network.get_price_multiplier(&"route.alpha", &"food"), 1.0, 0.0001, "other goods unaffected")
	assert_true(network.record_trade(&"route.alpha", &"gold", 6, TradeNetwork.TRADE_SELL), "sell pressure accepted")
	var after_sell: float = network.get_sell_multiplier(&"route.alpha", &"gold")
	assert_true(after_sell < after_buy, "selling raises supply and lowers price")
	assert_false(network.record_trade(&"route.alpha", &"gold", 0, TradeNetwork.TRADE_BUY), "zero quantity rejected")
	assert_false(network.record_trade(&"route.alpha", &"gold", 2, &"hold"), "unknown side rejected")
	assert_false(network.record_trade(&"route.alpha", &"wood", 2, TradeNetwork.TRADE_BUY), "unregistered good rejected")
	assert_false(network.record_trade(&"route.missing", &"gold", 2, TradeNetwork.TRADE_BUY), "unknown route rejected")
	var before_decay: float = network.get_price_multiplier(&"route.alpha", &"gold")
	network.advance(10.0)
	network.advance(10.0)
	var after_decay: float = network.get_price_multiplier(&"route.alpha", &"gold")
	assert_true(after_decay != before_decay, "shocks decay and waves move the price")


func test_route_open_state_and_price_bonus() -> void:
	var network := TradeNetwork.new()
	network.register_route(&"route.alpha", _market(), _dock(), [&"gold"])
	_bus_payloads.clear()
	assert_true(network.set_price_bonus(&"route.alpha", 1.15), "trade caravan bonus")
	assert_almost_eq(network.get_price_multiplier(&"route.alpha"), 1.15, 0.0001, "bonus scales multiplier")
	assert_eq(network.get_open_route_ids(), [&"route.alpha"])
	assert_true(network.set_route_open(&"route.alpha", false))
	assert_false(network.is_route_open(&"route.alpha"))
	assert_eq(network.get_open_route_ids().size(), 0)
	assert_false(bool(network.quote_buy(&"route.alpha", &"gold", 1)["ok"]), "closed route cannot be quoted")
	assert_false(bool(network.quote_sell(&"route.alpha", &"gold", 1)["ok"]))
	var published_count: int = _bus_payloads.size()
	network.advance(5.0)
	assert_eq(_bus_payloads.size(), published_count, "closed routes do not publish price updates")
	assert_false(bool(network.quote_buy(&"route.alpha", &"gold", 0)["ok"]), "zero quantity quote rejected")
	assert_false(bool(network.quote_buy(&"route.alpha", &"wood", 1)["ok"]), "unknown good quote rejected")
	assert_true(network.set_route_open(&"route.alpha", true))
	assert_true(bool(network.quote_buy(&"route.alpha", &"gold", 1)["ok"]), "reopened route quotes again")
	assert_false(network.set_price_bonus(&"route.alpha", 0.0))
	assert_false(network.set_price_bonus(&"route.missing", 1.1))
	assert_false(network.set_route_open(&"route.missing", true))
	var last_closed: bool = false
	for payload: Dictionary in _bus_payloads:
		if payload["route_id"] == &"route.alpha" and payload["event"] == &"closed":
			last_closed = true
	assert_true(last_closed, "closing publishes a trade_route_updated event")


func test_quotes_scale_with_price_multiplier_and_unknown_lookups_are_safe() -> void:
	var network := TradeNetwork.new()
	network.configure({"spread": 0.2})
	network.register_route(&"route.alpha", _market(), _dock(), [&"food"], {"base_prices": {&"food": 2.0}})
	assert_almost_eq(network.get_price_multiplier(&"route.alpha"), 1.0, 0.0001)
	assert_almost_eq(network.get_buy_multiplier(&"route.alpha"), 1.2, 0.0001, "configured spread 20%")
	assert_almost_eq(network.get_sell_multiplier(&"route.alpha"), 0.8, 0.0001)
	assert_almost_eq(network.get_good_price(&"route.alpha", &"food"), 2.0, 0.0001)
	var quote: Dictionary = network.quote_buy(&"route.alpha", &"", 2)
	assert_true(bool(quote["ok"]))
	assert_eq(quote["good"], &"food", "empty good resolves to primary good")
	assert_eq(quote["total_cost"], 5, "ceil(2.4 * 2) = 5")
	assert_almost_eq(network.get_price_multiplier(&"route.missing"), 1.0, 0.0001)
	assert_almost_eq(network.get_price_multiplier(&"route.alpha", &"wood"), 1.0, 0.0001, "unknown good falls back to 1.0")
	assert_almost_eq(network.get_good_price(&"route.missing", &"food"), 0.0, 0.0001)
	assert_eq(network.get_route(&"route.missing").size(), 0)
	assert_eq(network.get_goods(&"route.missing").size(), 0)
	assert_eq(network.get_good_state(&"route.missing", &"food").size(), 0)
	assert_false(network.has_route(&"route.missing"))
	assert_false(network.is_route_open(&"route.missing"))
	network.reset()
	assert_eq(network.get_route_ids().size(), 0)
	assert_almost_eq(network.get_elapsed(), 0.0, 0.0001)


func _node(node_id: StringName, kind: StringName, position: Vector2, player_id: int) -> Dictionary:
	return {"node_id": node_id, "kind": kind, "position": position, "player_id": player_id}


func _market() -> Dictionary:
	return _node(&"market_home", TradeNetwork.NODE_MARKET, Vector2(-2.0, 1.0), 1)


func _dock() -> Dictionary:
	return _node(&"dock_home", TradeNetwork.NODE_DOCK, Vector2(8.0, -3.0), 1)
