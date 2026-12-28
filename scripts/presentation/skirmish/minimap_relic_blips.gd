class_name MinimapRelicBlips
extends RefCounted
## Pure presentation helper: collects neutral relic pickup blips for the
## minimap from the world contract `get_relic_pickups()`. Kept separate so
## SkirmishMinimap stays within its script size budget.

const RELIC_BLIP_KIND: StringName = &"relic"


## Returns deterministic relic blips (empty when the world has no pickup API or
## every pickup is hidden by fog). Neutral pickups show once explored or
## currently visible, matching neutral resource blips.
static func collect_blips(world: Variant, local_player_id: int, world_to_map: Callable) -> Array[Dictionary]:
	var blips: Array[Dictionary] = []
	if world == null or not is_instance_valid(world) or not world.has_method("get_relic_pickups"):
		return blips
	var raw: Variant = world.call("get_relic_pickups")
	if not (raw is Array):
		return blips
	for raw_pickup: Variant in raw as Array:
		if not (raw_pickup is Dictionary):
			continue
		var pickup: Dictionary = raw_pickup as Dictionary
		var entity_id: int = int(pickup.get("entity_id", 0))
		if entity_id <= 0:
			continue
		var pos: Vector3 = _record_position(pickup)
		if not pos.is_finite():
			continue
		if not is_visible(world, local_player_id, pos):
			continue
		var map_pos: Variant = world_to_map.call(pos)
		var minimap_pos: Vector2 = map_pos as Vector2 if map_pos is Vector2 else Vector2.ZERO
		blips.append({
			"kind": RELIC_BLIP_KIND,
			"owner": 0,
			"friendly": false,
			"selected": false,
			"world_position": pos,
			"minimap_position": minimap_pos,
			"relic_id": StringName(str(pickup.get("relic_id", &""))),
			"relic_name": str(pickup.get("relic_name", "")),
			"entity_id": entity_id,
			"dropped": bool(pickup.get("dropped", false)),
			"cue_shape": "star",
		})
	return blips


## Fog-of-war rule for neutral pickups: shown while explored or currently
## visible; no fog API/fog disabled -> always shown.
static func is_visible(world: Variant, local_player_id: int, position: Vector3) -> bool:
	if world.has_method("is_fog_enabled"):
		var fog_raw: Variant = world.call("is_fog_enabled")
		if fog_raw is bool and not bool(fog_raw):
			return true
	if local_player_id <= 0:
		return true
	if world.has_method("is_position_explored_to"):
		var explored: Variant = world.call("is_position_explored_to", local_player_id, position)
		if explored is bool and bool(explored):
			return true
	if world.has_method("is_position_visible_to"):
		var visible_raw: Variant = world.call("is_position_visible_to", local_player_id, position)
		if visible_raw is bool:
			return bool(visible_raw)
	return true


static func _record_position(pickup: Dictionary) -> Vector3:
	var raw_pos: Variant = pickup.get("position", null)
	if raw_pos is Vector3:
		return raw_pos as Vector3
	return Vector3(float(pickup.get("x", 0.0)), 0.0, float(pickup.get("z", 0.0)))
