class_name CombatLogProvider
extends RefCounted
## Event-driven combat/feed log for HUD panels.
##
## Subscribes to the EventBus catalogue topics (combat, abilities, heroes,
## weather/world, map events, army and custom `combat_log` messages), formats
## them into short display strings and keeps the newest entries in a bounded
## ring buffer. Read-only presentation: it never publishes or mutates state.

const CATEGORY_COMBAT: StringName = &"combat"
const CATEGORY_ABILITY: StringName = &"ability"
const CATEGORY_HERO: StringName = &"hero"
const CATEGORY_WORLD: StringName = &"world"
const CATEGORY_EVENT: StringName = &"event"
const CATEGORY_ARMY: StringName = &"army"
const CATEGORY_GENERAL: StringName = &"general"
const CATEGORIES: Array[StringName] = [
	CATEGORY_COMBAT, CATEGORY_ABILITY, CATEGORY_HERO, CATEGORY_WORLD,
	CATEGORY_EVENT, CATEGORY_ARMY, CATEGORY_GENERAL,
]
const DEFAULT_CAPACITY: int = 64
const MAX_CAPACITY: int = 512
const TOPIC_CATEGORIES: Dictionary = {
	&"combat_hit": CATEGORY_COMBAT,
	&"unit_died": CATEGORY_COMBAT,
	&"counter_hint": CATEGORY_COMBAT,
	&"ability_cast": CATEGORY_ABILITY,
	&"ability_effect": CATEGORY_ABILITY,
	&"morale_changed": CATEGORY_ABILITY,
	&"unit_routed": CATEGORY_ABILITY,
	&"formation_changed": CATEGORY_ABILITY,
	&"hero_xp_gained": CATEGORY_HERO,
	&"hero_leveled_up": CATEGORY_HERO,
	&"relic_acquired": CATEGORY_HERO,
	&"weather_changed": CATEGORY_WORLD,
	&"season_changed": CATEGORY_WORLD,
	&"terrain_effect_applied": CATEGORY_WORLD,
	&"trade_route_updated": CATEGORY_WORLD,
	&"diplomacy_changed": CATEGORY_WORLD,
	&"map_event_started": CATEGORY_EVENT,
	&"map_event_ended": CATEGORY_EVENT,
	&"unit_trained": CATEGORY_ARMY,
	&"building_completed": CATEGORY_ARMY,
	&"combat_log": CATEGORY_GENERAL,
}
const SUBSCRIBED_TOPICS: Array[StringName] = [
	&"combat_hit", &"unit_died", &"counter_hint", &"ability_cast", &"ability_effect",
	&"morale_changed", &"unit_routed", &"formation_changed", &"hero_xp_gained",
	&"hero_leveled_up", &"relic_acquired", &"weather_changed", &"season_changed",
	&"terrain_effect_applied", &"trade_route_updated", &"diplomacy_changed",
	&"map_event_started", &"map_event_ended", &"unit_trained", &"building_completed",
	&"combat_log",
]
const ENTITY_KEYS: Array[String] = ["entity_id", "target_id", "unit_id", "hero_id", "caster_id", "attacker_id", "player_id"]
## World-wide topics with no owner: always visible once a viewer filter is
## active, and the entity owner resolver is never called for them.
const GLOBAL_TOPICS: Array[StringName] = [
	&"weather_changed", &"season_changed", &"map_event_started", &"map_event_ended",
	&"trade_route_updated", &"diplomacy_changed",
]
## Payload keys that name the owning player of the event or its participants.
## Any of these equal to the configured local player id includes the event.
const OWNER_PLAYER_KEYS: Array[String] = [
	"player_id", "owner_player_id", "target_owner_player_id", "attacker_player_id",
	"caster_player_id", "killer_player_id", "to_player_id", "from_player_id",
	"converter_player_id", "source_player_id",
]
## Payload keys that reference an entity id resolved to its owner at event
## time through the configured resolver. Any local-owned entity includes the
## event (for `combat_hit` that means attacker OR target; for `unit_died` the
## dead unit or its killer).
const OWNER_ENTITY_KEYS: Array[String] = [
	"attacker_id", "target_id", "entity_id", "unit_id", "hero_id", "caster_id",
	"source_id", "priest_id", "killer_id", "killer_entity_id", "shooter_id",
	"actor_id", "converter_id", "building_entity_id",
]

var _capacity: int = DEFAULT_CAPACITY
var _entries: Array[Dictionary] = []
var _subscriptions: Array[Dictionary] = []
var _sequence: int = 0
var _clock: float = 0.0
var _attached: bool = false
var _local_player_id: int = 0
var _entity_owner_resolver: Callable = Callable()
var _event_visibility_filter: Callable = Callable()


func _init(capacity: int = DEFAULT_CAPACITY) -> void:
	_capacity = clampi(capacity, 1, MAX_CAPACITY)
	attach()


## Re-subscribes to the EventBus topics (idempotent).
func attach() -> void:
	if _attached:
		return
	for topic: StringName in SUBSCRIBED_TOPICS:
		var callback: Callable = Callable(self, "_on_topic_event").bind(topic)
		if EventBus.subscribe(topic, callback):
			_subscriptions.append({"topic": topic, "callback": callback})
	_attached = true


## Unsubscribes from every topic. Safe to call multiple times.
func detach() -> void:
	for entry: Dictionary in _subscriptions:
		EventBus.unsubscribe(entry["topic"] as StringName, entry["callback"] as Callable)
	_subscriptions.clear()
	_attached = false


func is_attached() -> bool:
	return _attached


## Advances the provider's display clock (used for entry timestamps).
func advance(delta: float) -> void:
	if delta > 0.0 and is_finite(delta):
		_clock += delta


## Appends a manual entry (also used by `combat_log` topic payloads).
func add_entry(text: String, category: StringName = CATEGORY_GENERAL, entity_id: int = 0) -> Dictionary:
	var clean_text: String = text.strip_edges()
	if clean_text.is_empty():
		return {}
	var resolved_category: StringName = category if CATEGORIES.has(category) else CATEGORY_GENERAL
	_sequence += 1
	var entry: Dictionary = {
		"sequence": _sequence, "topic": &"manual", "category": resolved_category,
		"text": clean_text, "entity_id": entity_id, "time": _clock,
	}
	_entries.append(entry)
	_trim()
	return entry.duplicate(true)


## Entries oldest -> newest, optionally filtered. Filter keys: `categories`
## (Array or single StringName), `topics` (Array), `entity_id` (int > 0),
## `text_contains` (String), `since_sequence` (int).
func get_entries(filter: Dictionary = {}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in _entries:
		if _matches(entry, filter):
			result.append(entry.duplicate(true))
	return result


## Newest [param count] matching entries, oldest -> newest.
func get_recent(count: int, filter: Dictionary = {}) -> Array[Dictionary]:
	var matching: Array[Dictionary] = get_entries(filter)
	var wanted: int = maxi(count, 0)
	if matching.size() <= wanted:
		return matching
	var tail: Array[Dictionary] = []
	for index: int in range(matching.size() - wanted, matching.size()):
		tail.append(matching[index])
	return tail


func get_last_entry(filter: Dictionary = {}) -> Dictionary:
	var matching: Array[Dictionary] = get_entries(filter)
	if matching.is_empty():
		return {}
	return matching[matching.size() - 1]


func clear() -> void:
	_entries.clear()


func get_count() -> int:
	return _entries.size()


func get_capacity() -> int:
	return _capacity


func set_capacity(capacity: int) -> void:
	_capacity = clampi(capacity, 1, MAX_CAPACITY)
	_trim()


## Total entries ever recorded (sequence counter, survives clear()).
func get_sequence_count() -> int:
	return _sequence


# --- Optional viewer visibility filter (opt-in; default off) ------------------

## Enables the built-in ownership visibility filter for [param player_id]
## (must be > 0); pass 0 to disable it and restore the unfiltered default.
## Only events that concern the local player or true global world topics are
## stored; enemy/neutral-only events and events whose ownership cannot be
## determined are dropped on arrival (before formatting and before the ring
## buffer, so sequence numbers only advance for visible entries).
func set_local_player_id(player_id: int) -> void:
	_local_player_id = maxi(player_id, 0)


func get_local_player_id() -> int:
	return _local_player_id


## Callable(entity_id: int) -> int returning the owning player id of a live
## entity at event time, or <= 0 / -1 when unknown/freed. Resolved lazily for
## player-scoped topics carrying numeric entity ids; never called for global
## topics or when an owner field already matches the local player. Pass an
## empty Callable to clear.
func set_entity_owner_resolver(resolver: Callable) -> void:
	_entity_owner_resolver = resolver


func has_entity_owner_resolver() -> bool:
	return _entity_owner_resolver.is_valid()


## Optional extra predicate `(topic: StringName, payload: Dictionary) -> bool`
## applied after the built-in ownership check; returning false drops the
## event. Pass an empty Callable to clear. Manual [method add_entry] calls are
## never filtered.
func set_event_visibility_filter(filter: Callable) -> void:
	_event_visibility_filter = filter


func is_visibility_filter_enabled() -> bool:
	return _local_player_id > 0 or _event_visibility_filter.is_valid()


## True when an arriving [param topic]/[param payload] event may be stored and
## shown to the configured viewer. With no local player id and no custom
## filter every event is included (backward-compatible default).
func should_include_event(topic: StringName, payload: Dictionary) -> bool:
	if _local_player_id > 0 and not _passes_ownership_filter(topic, payload):
		return false
	if _event_visibility_filter.is_valid():
		return bool(_event_visibility_filter.call(topic, payload))
	return true


func _passes_ownership_filter(topic: StringName, payload: Dictionary) -> bool:
	var data: Dictionary = payload if payload != null else {}
	if GLOBAL_TOPICS.has(topic):
		return true
	if topic == &"terrain_effect_applied" and not _has_numeric_entity_ref(data):
		return true
	if topic == &"combat_log" and not _has_owner_field(data) and not _has_numeric_entity_ref(data):
		return true
	for key: String in OWNER_PLAYER_KEYS:
		var raw_owner: Variant = data.get(key, null)
		if (raw_owner is int or raw_owner is float) and not (raw_owner is bool):
			if int(raw_owner) == _local_player_id:
				return true
	if not _entity_owner_resolver.is_valid():
		return false
	for key: String in OWNER_ENTITY_KEYS:
		var raw_id: Variant = data.get(key, null)
		if not (raw_id is int or raw_id is float) or raw_id is bool:
			continue
		var entity_id: int = int(raw_id)
		if entity_id <= 0:
			continue
		var resolved: Variant = _entity_owner_resolver.call(entity_id)
		if (resolved is int or resolved is float) and not (resolved is bool) and int(resolved) == _local_player_id:
			return true
	return false


static func _has_owner_field(data: Dictionary) -> bool:
	for key: String in OWNER_PLAYER_KEYS:
		if data.has(key):
			return true
	return false


static func _has_numeric_entity_ref(data: Dictionary) -> bool:
	for key: String in OWNER_ENTITY_KEYS:
		var raw_id: Variant = data.get(key, null)
		if (raw_id is int or raw_id is float) and not (raw_id is bool) and int(raw_id) > 0:
			return true
	return false


## Display clock in seconds (advanced by [method advance]).
func get_clock() -> float:
	return _clock


## Formats a single EventBus event without storing it. Empty `text` means the
## payload was ignored (empty custom message).
static func format_event(topic: StringName, payload: Dictionary) -> Dictionary:
	var data: Dictionary = payload if payload != null else {}
	var category: StringName = TOPIC_CATEGORIES.get(topic, CATEGORY_GENERAL) as StringName
	var entity_id: int = _extract_entity_id(data)
	var text: String = ""
	match topic:
		&"combat_hit":
			var attacker: int = _int_field(data, "attacker_id", 0)
			var target: int = _int_field(data, "target_id", 0)
			var damage: float = _float_field(data, "damage", 0.0)
			var suffix: String = ""
			var matrix: float = _float_field(data, "matrix_multiplier", 1.0)
			var tag: float = _float_field(data, "tag_multiplier", 1.0)
			if not is_equal_approx(matrix, 1.0) or not is_equal_approx(tag, 1.0):
				suffix = " (x%.2f)" % (matrix * tag)
			var ability_id: StringName = StringName(data.get("ability_id", &""))
			if ability_id != &"":
				suffix += " [%s]" % String(ability_id)
			text = "Entity %d hits Entity %d for %s damage%s" % [attacker, target, _num(damage), suffix]
		&"unit_died":
			var dead_id: int = _int_field(data, "entity_id", 0)
			var owner_id: int = _int_field(data, "owner_player_id", 0)
			var kind: String = String(data.get("kind", "unit")).strip_edges()
			text = "Entity %d (%s, player %d) was lost" % [dead_id, kind if not kind.is_empty() else "unit", owner_id]
		&"counter_hint":
			var hint_text: String = String(data.get("text", "")).strip_edges()
			text = hint_text if not hint_text.is_empty() else "Counter x%.2f" % _float_field(data, "multiplier", 1.0)
		&"ability_cast":
			text = "Entity %d cast %s%s" % [
				_int_field(data, "caster_id", 0), _name_field(data, "ability_id", "ability"),
				_target_suffix(data),
			]
		&"ability_effect":
			var amount: float = _float_field(data, "amount", 0.0)
			text = "%s effect '%s'%s for %s" % [
				_name_field(data, "ability_id", "Ability"), String(data.get("effect", "effect")),
				_target_suffix(data), _num(amount),
			]
		&"morale_changed":
			text = "Unit %d morale %s (%s)" % [
				_int_field(data, "unit_id", 0), _num(_float_field(data, "morale", 0.0)),
				String(data.get("state", "steady")),
			]
		&"unit_routed":
			text = "Unit %d routed (player %d)" % [_int_field(data, "unit_id", 0), _int_field(data, "owner_player_id", 0)]
		&"formation_changed":
			text = "Player %d formation: %s" % [_int_field(data, "player_id", 0), String(data.get("formation", "line"))]
		&"hero_xp_gained":
			text = "Hero %d gained %s XP (total %s)" % [
				_int_field(data, "hero_id", 0), _num(_float_field(data, "amount", 0.0)),
				_num(_float_field(data, "total_xp", 0.0)),
			]
		&"hero_leveled_up":
			text = "Hero %d reached level %d" % [_int_field(data, "hero_id", 0), _int_field(data, "level", 1)]
		&"relic_acquired":
			text = "Hero %d acquired %s%s" % [
				_int_field(data, "hero_id", 0), _name_field(data, "relic_id", "relic"),
				_player_suffix(data),
			]
		&"weather_changed":
			var season: String = String(data.get("season", "")).strip_edges()
			text = "Weather: %s%s" % [_name_field(data, "weather_id", "clear"), (" (season %s)" % season) if season != "" else ""]
		&"season_changed":
			text = "Season changed to %s (#%d)" % [String(data.get("season", "season")), _int_field(data, "index", 0)]
		&"terrain_effect_applied":
			text = "Entity %d terrain effect %s x%.2f" % [
				_int_field(data, "entity_id", 0), String(data.get("effect", "effect")), _float_field(data, "multiplier", 1.0),
			]
		&"trade_route_updated":
			text = "Trade route %s price x%.2f" % [
				_name_field(data, "route_id", "route"), _float_field(data, "price_multiplier", 1.0),
			]
		&"diplomacy_changed":
			text = "Player %d -> player %d: %s" % [
				_int_field(data, "player_id", 0), _int_field(data, "other_player_id", 0), String(data.get("state", "neutral")),
			]
		&"map_event_started":
			var position_text: String = _position_suffix(data)
			text = "Event %s started (%s)%s" % [
				_name_field(data, "event_id", "event"), String(data.get("kind", "event")), position_text,
			]
		&"map_event_ended":
			text = "Event %s ended" % _name_field(data, "event_id", "event")
		&"unit_trained":
			text = "Player %d trained %s" % [_int_field(data, "player_id", 0), _name_field(data, "unit_id", "unit")]
		&"building_completed":
			text = "Player %d completed %s" % [_int_field(data, "player_id", 0), _name_field(data, "building_id", "building")]
		&"combat_log":
			text = String(data.get("text", "")).strip_edges()
			var custom_category: StringName = StringName(data.get("category", &""))
			if CATEGORIES.has(custom_category):
				category = custom_category
		_:
			text = "%s event" % String(topic)
	return {"text": text, "category": category, "entity_id": entity_id}


func _on_topic_event(payload: Dictionary, topic: StringName) -> void:
	if not should_include_event(topic, payload):
		return
	var formatted: Dictionary = format_event(topic, payload)
	if String(formatted.get("text", "")).is_empty():
		return
	_sequence += 1
	_entries.append({
		"sequence": _sequence, "topic": topic, "category": formatted["category"],
		"text": formatted["text"], "entity_id": formatted["entity_id"], "time": _clock,
	})
	_trim()


func _trim() -> void:
	while _entries.size() > _capacity:
		_entries.remove_at(0)


func _matches(entry: Dictionary, filter: Dictionary) -> bool:
	if filter.is_empty():
		return true
	if filter.has("categories"):
		var raw_categories: Variant = filter["categories"]
		var allowed: Array = []
		if raw_categories is Array:
			allowed = raw_categories as Array
		elif raw_categories is StringName or raw_categories is String:
			allowed = [raw_categories]
		if not allowed.is_empty():
			var found: bool = false
			for candidate: Variant in allowed:
				if StringName(candidate) == (entry["category"] as StringName):
					found = true
					break
			if not found:
				return false
	if filter.has("topics"):
		var raw_topics: Variant = filter["topics"]
		var topic_list: Array = (raw_topics as Array) if raw_topics is Array else [raw_topics]
		if not topic_list.is_empty():
			var topic_found: bool = false
			for candidate: Variant in topic_list:
				if StringName(candidate) == (entry["topic"] as StringName):
					topic_found = true
					break
			if not topic_found:
				return false
	if filter.has("entity_id"):
		var wanted_entity: int = int(filter["entity_id"])
		if wanted_entity > 0 and int(entry["entity_id"]) != wanted_entity:
			return false
	if filter.has("since_sequence"):
		if int(entry["sequence"]) <= int(filter["since_sequence"]):
			return false
	if filter.has("text_contains"):
		var needle: String = String(filter["text_contains"]).strip_edges().to_lower()
		if not needle.is_empty() and not String(entry["text"]).to_lower().contains(needle):
			return false
	return true


static func _extract_entity_id(data: Dictionary) -> int:
	for key: String in ENTITY_KEYS:
		var value: Variant = data.get(key, null)
		if (value is int or value is float) and not (value is bool):
			var numeric: int = int(value)
			if numeric != 0:
				return numeric
	return 0


static func _int_field(data: Dictionary, key: String, fallback: int) -> int:
	var value: Variant = data.get(key, null)
	if value is int or value is float:
		return int(value)
	return fallback


static func _float_field(data: Dictionary, key: String, fallback: float) -> float:
	var value: Variant = data.get(key, null)
	if value is int or value is float:
		return float(value)
	return fallback


static func _name_field(data: Dictionary, key: String, fallback: String) -> String:
	var value: Variant = data.get(key, null)
	if value == null:
		return fallback
	var text: String = String(value).strip_edges()
	return text if not text.is_empty() else fallback


static func _target_suffix(data: Dictionary) -> String:
	var target_id: Variant = data.get("target_id", null)
	if (target_id is int or target_id is float) and not (target_id is bool) and int(target_id) != 0:
		return " on entity %d" % int(target_id)
	if target_id is Vector3:
		var vec3: Vector3 = target_id as Vector3
		return " at (%.0f, %.0f)" % [vec3.x, vec3.z]
	if target_id is Vector2:
		var vec2: Vector2 = target_id as Vector2
		return " at (%.0f, %.0f)" % [vec2.x, vec2.y]
	return ""


static func _player_suffix(data: Dictionary) -> String:
	var player_id: Variant = data.get("player_id", null)
	if (player_id is int or player_id is float) and not (player_id is bool) and int(player_id) != 0:
		return " (player %d)" % int(player_id)
	return ""


static func _position_suffix(data: Dictionary) -> String:
	var position: Variant = data.get("position", data.get("world_position", null))
	if position is Vector3:
		var vec3: Vector3 = position as Vector3
		return " at (%.0f, %.0f)" % [vec3.x, vec3.z]
	if position is Vector2:
		var vec2: Vector2 = position as Vector2
		return " at (%.0f, %.0f)" % [vec2.x, vec2.y]
	return ""


static func _num(value: float) -> String:
	if is_nan(value) or is_inf(value):
		return "0"
	if is_equal_approx(value, round(value)):
		return "%d" % int(round(value))
	return "%.1f" % value

