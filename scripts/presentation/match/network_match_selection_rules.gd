extends RefCounted
## Pure selection-id rules for [NetworkMatchInput] (line-budget split):
## own-entity validation, additive toggle, max selection cap and the shared
## box-select unit/building category rule.

const MAX_SELECTION: int = 64


## Returns the next sorted selection id list. Additive calls toggle each valid
## own id (duplicates in [param ids] are collapsed); the list is capped at
## [constant MAX_SELECTION].
static func apply_selection(
	current: Array[int], ids: Array, additive: bool, is_valid_own: Callable
) -> Array[int]:
	var next: Array[int] = []
	if additive:
		next.assign(current)
	var seen: Dictionary = {}
	for raw_id: Variant in ids:
		var entity_id: int = int(raw_id)
		if entity_id <= 0 or seen.has(entity_id):
			continue
		seen[entity_id] = true
		if not is_valid_own.is_valid() or not bool(is_valid_own.call(entity_id)):
			continue
		if additive and next.has(entity_id):
			next.erase(entity_id)
		elif not next.has(entity_id) and next.size() < MAX_SELECTION:
			next.append(entity_id)
	next.sort()
	return next


## Splits box-picked mirror ids into selected-own units/buildings by kind.
static func partition_own_box(ids: Array[int], mirror: NetworkMatchMirror) -> Dictionary:
	var own_units: Array[int] = []
	var own_buildings: Array[int] = []
	if mirror == null:
		return {"units": own_units, "buildings": own_buildings}
	for entity_id: int in ids:
		var entry: Dictionary = mirror.get_entity(entity_id)
		if entry.is_empty() or not mirror.is_own_owner(int(entry.get("owner", 0))):
			continue
		if StringName(String(entry.get("kind", &"unit"))) == &"unit":
			own_units.append(entity_id)
		else:
			own_buildings.append(entity_id)
	return {"units": own_units, "buildings": own_buildings}


## Box-select ids using the shared local/network category rule: own units win
## when boxed; own buildings are chosen when no own unit is boxed or additive.
static func choose_box_ids(
	ids: Array[int], mirror: NetworkMatchMirror, additive: bool
) -> Array[int]:
	var parts: Dictionary = partition_own_box(ids, mirror)
	var units: Array = parts.get("units", [] as Array[int]) as Array
	var buildings: Array = parts.get("buildings", [] as Array[int]) as Array
	var chosen: Array = SkirmishPicking.box_selection_candidates(units, buildings, additive)
	var result: Array[int] = []
	for raw_id: Variant in chosen:
		result.append(int(raw_id))
	return result
