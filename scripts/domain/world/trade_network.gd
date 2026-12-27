class_name TradeNetwork
extends RefCounted
## Dynamic market <-> dock trade routes with supply/demand price fluctuation.
##
## Each route links one `market` node and one `dock` node and trades a list of
## goods. Price multipliers start neutral (1.0, so a fresh route trades at its
## base price times any route bonus), oscillate deterministically from phases
## derived from the network seed, and react to recorded trades (buying raises
## demand -> higher price; selling raises supply -> lower price). Every state
## change publishes `trade_route_updated` on [EventBus]:
## `{route_id, price_multiplier, goods, prices, multipliers, open, event, ...}`.

signal route_updated(route_id: StringName, price_multiplier: float, goods: Array[StringName])

const NODE_MARKET: StringName = &"market"
const NODE_DOCK: StringName = &"dock"
const VALID_NODE_KINDS: Array[StringName] = [&"market", &"dock"]
const DEFAULT_GOODS: Array[StringName] = [&"gold", &"food"]
const DEFAULT_BASE_PRICES: Dictionary = {
	&"wood": 1.0, &"stone": 1.2, &"food": 1.2, &"gold": 2.0, &"iron": 2.4, &"mana": 3.0,
}
const DEFAULT_BASE_PRICE: float = 1.0
const DEFAULT_SEED: int = 1337
const DEFAULT_CYCLE_SECONDS: float = 40.0
const WAVE_AMPLITUDE: float = 0.22
const SHOCK_PER_UNIT: float = 0.05
const MAX_ABS_SHOCK: float = 0.8
const SHOCK_HALF_LIFE_SECONDS: float = 18.0
const MIN_SUPPLY_DEMAND: float = 0.4
const MAX_SUPPLY_DEMAND: float = 2.2
const MIN_PRICE_MULTIPLIER: float = 0.6
const MAX_PRICE_MULTIPLIER: float = 1.8
const DEFAULT_SPREAD: float = 0.1
const PRICE_PUBLISH_EPSILON: float = 0.005
const MAX_GOODS_PER_ROUTE: int = 8
const TRADE_BUY: StringName = &"buy"
const TRADE_SELL: StringName = &"sell"
const TWO_PI: float = TAU

var _seed: int = DEFAULT_SEED
var _cycle_seconds: float = DEFAULT_CYCLE_SECONDS
var _spread: float = DEFAULT_SPREAD
var _publish_to_bus: bool = true
var _elapsed: float = 0.0
var _routes: Dictionary = {}
var _price_bonus_by_good: Dictionary = {}


## Options: seed, cycle_seconds, spread, publish_to_event_bus.
func configure(options: Dictionary = {}) -> void:
	_seed = int(options.get("seed", DEFAULT_SEED))
	_cycle_seconds = maxf(float(options.get("cycle_seconds", DEFAULT_CYCLE_SECONDS)), 1.0)
	_spread = clampf(float(options.get("spread", DEFAULT_SPREAD)), 0.0, 0.5)
	_publish_to_bus = bool(options.get("publish_to_event_bus", true))


func reset() -> void:
	_elapsed = 0.0
	_routes.clear()
	_price_bonus_by_good.clear()


## Registers a route between a market and a dock. [param origin] / [param destination]
## are Dictionaries `{node_id, kind, position, player_id}` (kind `market`|`dock`).
## Options: base_prices (good -> float), price_bonus (float, default 1.0), open (bool).
func register_route(
	route_id: StringName,
	origin: Dictionary,
	destination: Dictionary,
	goods: Array = [],
	options: Dictionary = {}
) -> bool:
	if route_id == &"" or _routes.has(route_id):
		return false
	var origin_node: Dictionary = _normalize_node(origin)
	var destination_node: Dictionary = _normalize_node(destination)
	if origin_node.is_empty() or destination_node.is_empty():
		return false
	if origin_node["kind"] == destination_node["kind"]:
		return false
	if origin_node["node_id"] == destination_node["node_id"]:
		return false
	var good_list: Array[StringName] = _normalize_goods(goods)
	if good_list.is_empty():
		return false
	var base_prices: Dictionary = options.get("base_prices", {}) as Dictionary
	var good_states: Dictionary = {}
	for good: StringName in good_list:
		var base_price: float = maxf(float(base_prices.get(good, DEFAULT_BASE_PRICES.get(good, DEFAULT_BASE_PRICE))), 0.01)
		var rng := RandomNumberGenerator.new()
		rng.seed = _seed ^ int(String(route_id).hash()) ^ (int(String(good).hash()) * 31)
		var omega: float = TWO_PI / _cycle_seconds
		good_states[good] = {
			"base_price": base_price,
			"supply_phase": rng.randf_range(0.0, TWO_PI),
			"demand_phase": rng.randf_range(0.0, TWO_PI),
			"supply_speed": omega * rng.randf_range(0.8, 1.25),
			"demand_speed": omega * rng.randf_range(0.7, 1.15),
			"supply_shock": 0.0,
			"demand_shock": 0.0,
			"supply": 1.0,
			"demand": 1.0,
			"multiplier": 1.0,
			"price": base_price,
		}
	_routes[route_id] = {
		"route_id": route_id,
		"origin": origin_node,
		"destination": destination_node,
		"goods": good_list,
		"open": bool(options.get("open", true)),
		"price_bonus": maxf(float(options.get("price_bonus", 1.0)), 0.0),
		"good_states": good_states,
		"last_published": 1.0,
	}
	_recompute_route(route_id)
	_publish_route(route_id, &"registered", true)
	return true


## Advances supply/demand evolution and publishes changed route prices.
func advance(delta: float) -> int:
	if delta <= 0.0 or _routes.is_empty():
		return 0
	_elapsed += delta
	var decay: float = exp(-delta * log(2.0) / maxf(SHOCK_HALF_LIFE_SECONDS, 0.01))
	var published: int = 0
	for route_id: StringName in get_route_ids():
		var route: Dictionary = _routes[route_id] as Dictionary
		if not bool(route["open"]):
			continue
		var states: Dictionary = route["good_states"] as Dictionary
		for good: StringName in states.keys():
			var state: Dictionary = states[good] as Dictionary
			state["supply_shock"] = float(state["supply_shock"]) * decay
			state["demand_shock"] = float(state["demand_shock"]) * decay
		var before: float = float(route["last_published"])
		_recompute_route(route_id)
		if absf(_primary_multiplier(route_id) - before) > PRICE_PUBLISH_EPSILON:
			_publish_route(route_id, &"updated", true)
			published += 1
	return published


## Records a buy (demand up) or sell (supply up) pressure on a route good.
func record_trade(route_id: StringName, good: StringName, quantity: int, side: StringName) -> bool:
	if quantity <= 0 or not _routes.has(route_id):
		return false
	if side != TRADE_BUY and side != TRADE_SELL:
		return false
	var state: Variant = _good_state(route_id, good)
	if state == null:
		return false
	var good_state: Dictionary = state as Dictionary
	var push: float = clampf(float(quantity) * SHOCK_PER_UNIT, 0.0, MAX_ABS_SHOCK)
	if side == TRADE_BUY:
		good_state["demand_shock"] = clampf(float(good_state["demand_shock"]) + push, -MAX_ABS_SHOCK, MAX_ABS_SHOCK)
	else:
		good_state["supply_shock"] = clampf(float(good_state["supply_shock"]) + push, -MAX_ABS_SHOCK, MAX_ABS_SHOCK)
	_recompute_route(route_id)
	_publish_route(route_id, side, true)
	return true


func set_route_open(route_id: StringName, open: bool) -> bool:
	if not _routes.has(route_id):
		return false
	var route: Dictionary = _routes[route_id] as Dictionary
	if bool(route["open"]) == open:
		return true
	route["open"] = open
	_recompute_route(route_id)
	_publish_route(route_id, &"opened" if open else &"closed", true)
	return true


func set_price_bonus(route_id: StringName, bonus: float = 1.0, good: StringName = &"") -> bool:
	if not _routes.has(route_id) or not is_finite(bonus) or bonus <= 0.0:
		return false
	var route: Dictionary = _routes[route_id] as Dictionary
	if good == &"" or not (route["goods"] as Array).has(good):
		route["price_bonus"] = bonus
	else:
		_price_bonus_by_good[route_id] = {good: bonus}
	_recompute_route(route_id)
	_publish_route(route_id, &"bonus", true)
	return true


func has_route(route_id: StringName) -> bool:
	return _routes.has(route_id)


func is_route_open(route_id: StringName) -> bool:
	if not _routes.has(route_id):
		return false
	return bool((_routes[route_id] as Dictionary)["open"])


func get_route_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for key: Variant in _routes.keys():
		ids.append(StringName(key))
	ids.sort_custom(func(a: StringName, b: StringName) -> bool:
		return String(a) < String(b)
	)
	return ids


func get_open_route_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for route_id: StringName in get_route_ids():
		if is_route_open(route_id):
			ids.append(route_id)
	return ids


func get_goods(route_id: StringName) -> Array[StringName]:
	var goods: Array[StringName] = []
	if not _routes.has(route_id):
		return goods
	for good: Variant in (_routes[route_id] as Dictionary)["goods"] as Array:
		goods.append(StringName(good))
	return goods


## Raw price per unit for [param good] (base price x multiplier).
func get_good_price(route_id: StringName, good: StringName) -> float:
	var state: Variant = _good_state(route_id, good)
	return float((state as Dictionary)["price"]) if state != null else 0.0


## Price multiplier relative to base (clamped to 0.6..1.8, includes route bonus).
func get_price_multiplier(route_id: StringName, good: StringName = &"") -> float:
	if not _routes.has(route_id):
		return 1.0
	var resolved: StringName = _resolve_good(route_id, good)
	return float((_good_state(route_id, resolved) as Dictionary)["multiplier"]) if resolved != &"" else 1.0


## Multiplier applied when a player buys [param good] (price x (1 + spread)).
func get_buy_multiplier(route_id: StringName, good: StringName = &"") -> float:
	var multiplier: float = get_price_multiplier(route_id, good)
	return clampf(multiplier * (1.0 + _spread), MIN_PRICE_MULTIPLIER, MAX_PRICE_MULTIPLIER * (1.0 + _spread))


## Multiplier applied when a player sells [param good] (price x (1 - spread)).
func get_sell_multiplier(route_id: StringName, good: StringName = &"") -> float:
	var multiplier: float = get_price_multiplier(route_id, good)
	return clampf(multiplier * (1.0 - _spread), MIN_PRICE_MULTIPLIER * (1.0 - _spread), MAX_PRICE_MULTIPLIER)


## Quote for buying [param quantity] units: `{ok, unit_price, total_cost, ...}`.
func quote_buy(route_id: StringName, good: StringName, quantity: int = 1) -> Dictionary:
	return _quote(route_id, good, quantity, true)


## Quote for selling [param quantity] units: `{ok, unit_price, total_revenue, ...}`.
func quote_sell(route_id: StringName, good: StringName, quantity: int = 1) -> Dictionary:
	return _quote(route_id, good, quantity, false)


func get_route(route_id: StringName) -> Dictionary:
	if not _routes.has(route_id):
		return {}
	return (_routes[route_id] as Dictionary).duplicate(true)


func get_good_state(route_id: StringName, good: StringName) -> Dictionary:
	var state: Variant = _good_state(route_id, good)
	return (state as Dictionary).duplicate() if state != null else {}


func get_elapsed() -> float:
	return _elapsed


func _normalize_node(raw: Dictionary) -> Dictionary:
	var kind: StringName = StringName(raw.get("kind", &""))
	if not VALID_NODE_KINDS.has(kind):
		return {}
	var node_id: StringName = StringName(raw.get("node_id", raw.get("id", &"")))
	if node_id == &"":
		return {}
	var position: Vector2 = Vector2.ZERO
	var raw_position: Variant = raw.get("position", Vector2.ZERO)
	if raw_position is Vector3:
		position = Vector2((raw_position as Vector3).x, (raw_position as Vector3).z)
	elif raw_position is Vector2:
		position = raw_position as Vector2
	return {
		"node_id": node_id,
		"kind": kind,
		"position": position,
		"player_id": int(raw.get("player_id", 0)),
	}


func _normalize_goods(goods: Array) -> Array[StringName]:
	var source: Array = goods if not goods.is_empty() else DEFAULT_GOODS
	var result: Array[StringName] = []
	for entry: Variant in source:
		var good: StringName = StringName(entry)
		if good == &"" or result.has(good):
			continue
		result.append(good)
		if result.size() >= MAX_GOODS_PER_ROUTE:
			break
	return result


func _resolve_good(route_id: StringName, good: StringName) -> StringName:
	if not _routes.has(route_id):
		return &""
	var goods: Array = (_routes[route_id] as Dictionary)["goods"] as Array
	if good == &"" and not goods.is_empty():
		return StringName(goods[0])
	return good if goods.has(good) else &""


func _good_state(route_id: StringName, good: StringName) -> Variant:
	if not _routes.has(route_id):
		return null
	var states: Dictionary = (_routes[route_id] as Dictionary)["good_states"] as Dictionary
	return states.get(good, null)


func _recompute_route(route_id: StringName) -> void:
	var route: Dictionary = _routes[route_id] as Dictionary
	var bonus: float = float(route["price_bonus"])
	var good_bonus: Variant = _price_bonus_by_good.get(route_id, null)
	var states: Dictionary = route["good_states"] as Dictionary
	for good: StringName in states.keys():
		var state: Dictionary = states[good] as Dictionary
		var supply_wave: float = WAVE_AMPLITUDE * (
			sin(float(state["supply_phase"]) + _elapsed * float(state["supply_speed"]))
			- sin(float(state["supply_phase"]))
		)
		var demand_wave: float = WAVE_AMPLITUDE * (
			sin(float(state["demand_phase"]) + _elapsed * float(state["demand_speed"]))
			- sin(float(state["demand_phase"]))
		)
		var supply: float = clampf(1.0 + supply_wave + float(state["supply_shock"]), MIN_SUPPLY_DEMAND, MAX_SUPPLY_DEMAND)
		var demand: float = clampf(1.0 + demand_wave + float(state["demand_shock"]), MIN_SUPPLY_DEMAND, MAX_SUPPLY_DEMAND)
		var effective_bonus: float = bonus
		if good_bonus is Dictionary:
			effective_bonus *= float((good_bonus as Dictionary).get(good, 1.0))
		var multiplier: float = clampf((demand / supply) * effective_bonus, MIN_PRICE_MULTIPLIER, MAX_PRICE_MULTIPLIER)
		state["supply"] = supply
		state["demand"] = demand
		state["multiplier"] = multiplier
		state["price"] = float(state["base_price"]) * multiplier


func _primary_multiplier(route_id: StringName) -> float:
	if not _routes.has(route_id):
		return 1.0
	var goods: Array = (_routes[route_id] as Dictionary)["goods"] as Array
	if goods.is_empty():
		return 1.0
	var state: Variant = _good_state(route_id, StringName(goods[0]))
	return float((state as Dictionary)["multiplier"]) if state != null else 1.0


func _quote(route_id: StringName, good: StringName, quantity: int, is_buy: bool) -> Dictionary:
	var resolved: StringName = _resolve_good(route_id, good)
	if resolved == &"" or quantity <= 0 or not is_route_open(route_id):
		return {"ok": false, "route_id": route_id, "good": resolved, "quantity": maxi(quantity, 0),
			"unit_price": 0.0, "total_cost": 0, "total_revenue": 0}
	var multiplier: float = get_buy_multiplier(route_id, resolved) if is_buy else get_sell_multiplier(route_id, resolved)
	var base_price: float = float((_good_state(route_id, resolved) as Dictionary)["base_price"])
	var unit_price: float = base_price * multiplier
	return {
		"ok": true,
		"route_id": route_id,
		"good": resolved,
		"quantity": quantity,
		"unit_price": unit_price,
		"total_cost": int(ceil(unit_price * float(quantity))) if is_buy else 0,
		"total_revenue": int(floor(unit_price * float(quantity))) if not is_buy else 0,
		"multiplier": multiplier,
	}


func _publish_route(route_id: StringName, event_name: StringName, force: bool) -> void:
	var route: Dictionary = _routes[route_id] as Dictionary
	var goods: Array[StringName] = get_goods(route_id)
	var multipliers: Dictionary = {}
	var prices: Dictionary = {}
	var states: Dictionary = route["good_states"] as Dictionary
	for good: StringName in goods:
		var state: Dictionary = states[good] as Dictionary
		multipliers[String(good)] = float(state["multiplier"])
		prices[String(good)] = float(state["price"])
	var primary: float = _primary_multiplier(route_id)
	if not force and absf(primary - float(route["last_published"])) <= PRICE_PUBLISH_EPSILON:
		return
	route["last_published"] = primary
	route_updated.emit(route_id, primary, goods)
	if _publish_to_bus:
		EventBus.publish(&"trade_route_updated", {
			"route_id": route_id,
			"price_multiplier": primary,
			"goods": goods,
			"multipliers": multipliers,
			"prices": prices,
			"open": bool(route["open"]),
			"event": event_name,
			"origin": (route["origin"] as Dictionary)["node_id"],
			"destination": (route["destination"] as Dictionary)["node_id"],
		})
