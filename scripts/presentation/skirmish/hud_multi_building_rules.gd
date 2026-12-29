extends RefCounted
## Pure presentation rules for multi-building HUD selection and merged command
## menus. No world/node access: callers pass plain descriptor dictionaries so
## the same merge/title/tile logic is shared by local and network HUDs and is
## testable headless.

const FEATURE_ORDER: Array[String] = [
	"Trains", "Research", "Upgrades", "Age", "Hero Recall", "Garrison",
]
const CATEGORY_ORDER: Array[String] = ["Military", "Economy", "Support"]


static func _stable_sorted(entries: Array) -> Array[Dictionary]:
	var sorted: Array[Dictionary] = []
	for raw: Variant in entries:
		if raw is Dictionary:
			sorted.append((raw as Dictionary).duplicate(true))
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var aid: int = int(a.get("entity_id", 0))
		var bid: int = int(b.get("entity_id", 0))
		if aid != bid:
			return aid < bid
		return str(a.get("building_id", "")) < str(b.get("building_id", ""))
	)
	return sorted


static func _entry_id(entry: Dictionary) -> int:
	return int(entry.get("entity_id", 0))


static func _entry_type(entry: Dictionary) -> StringName:
	return StringName(str(entry.get("building_id", &"")))


static func _entry_name(entry: Dictionary) -> String:
	var name: String = str(entry.get("display_name", "")).strip_edges()
	if not name.is_empty():
		return name
	return String(_entry_type(entry))


static func _entry_constructed(entry: Dictionary) -> bool:
	return bool(entry.get("constructed", true))


## Builds grouped chips (one per building type, ordered by primary building
## then sorted type id), a readable title such as "Barracks ×2 · Archery Range"
## and the rich selection context consumed by the command menu.
static func build_selection_context(entries: Array, local_player_id: int = 1) -> Dictionary:
	var sorted: Array[Dictionary] = _stable_sorted(entries)
	var ids: Array[int] = []
	var types: Array[StringName] = []
	var unique_types: Array[StringName] = []
	var ids_by_type: Dictionary = {}
	var primary_entity_id: int = 0
	var primary_building_id: StringName = &""
	var primary_name: String = ""
	var primary_constructed: bool = true
	var primary_progress: float = 0.0
	var total_current: float = 0.0
	var total_max: float = 0.0
	var feature_seen: Dictionary = {}
	var category_counts: Dictionary = {}
	var category_first: Dictionary = {}
	var tooltip_lines: Array[String] = []
	for index: int in range(sorted.size()):
		var entry: Dictionary = sorted[index]
		var entity_id: int = _entry_id(entry)
		var building_id: StringName = _entry_type(entry)
		var name: String = _entry_name(entry)
		if index == 0:
			primary_entity_id = entity_id
			primary_building_id = building_id
			primary_name = name
			primary_constructed = _entry_constructed(entry)
			primary_progress = clampf(float(entry.get("build_progress", 0.0)), 0.0, 1.0)
		ids.append(entity_id)
		types.append(building_id)
		if building_id != &"" and not unique_types.has(building_id):
			unique_types.append(building_id)
		var type_key: String = String(building_id)
		if not ids_by_type.has(type_key):
			ids_by_type[type_key] = {"building_id": building_id, "name": name, "count": 0}
		(ids_by_type[type_key] as Dictionary)["count"] = int(
			(ids_by_type[type_key] as Dictionary).get("count", 0)
		) + 1
		total_current += float(entry.get("hp_current", 0.0))
		total_max += float(entry.get("hp_max", 0.0))
		for raw_feature: Variant in entry.get("features", []) as Array:
			var feature: String = str(raw_feature).strip_edges()
			if not feature.is_empty():
				feature_seen[feature] = true
		var category: String = str(entry.get("category", "Support")).strip_edges()
		if category.is_empty():
			category = "Support"
		if not category_first.has(category):
			category_first[category] = category_counts.size()
		category_counts[category] = int(category_counts.get(category, 0)) + 1
		var state_text: String = "HP %d/%d" % [
			int(round(float(entry.get("hp_current", 0.0)))),
			int(round(float(entry.get("hp_max", 0.0)))),
		]
		if not _entry_constructed(entry):
			state_text = "under construction %d%%" % int(
				round(clampf(float(entry.get("build_progress", 0.0)), 0.0, 1.0) * 100.0)
			)
		tooltip_lines.append("%s #%d (%s)" % [name, entity_id, state_text])
	var chips: Array[Dictionary] = []
	# Primary type first, then remaining types sorted by id for a stable header.
	var type_order: Array[StringName] = []
	if primary_building_id != &"":
		type_order.append(primary_building_id)
	var remaining_types: Array[StringName] = unique_types.duplicate()
	remaining_types.sort_custom(func(a: StringName, b: StringName) -> bool:
		return String(a) < String(b)
	)
	for building_id: StringName in remaining_types:
		if not type_order.has(building_id):
			type_order.append(building_id)
	for building_id: StringName in type_order:
		var row: Dictionary = ids_by_type.get(String(building_id), {}) as Dictionary
		var count: int = int(row.get("count", 0))
		if count <= 0:
			continue
		chips.append({
			"building_id": building_id,
			"unit_id": building_id,
			"icon_key": building_id,
			"label": str(row.get("name", String(building_id))),
			"count": count,
		})
	var title: String = format_group_title(chips)
	var group_summary: String = format_group_summary(chips)
	var feature_labels: Array[String] = []
	for feature: String in FEATURE_ORDER:
		if feature_seen.has(feature):
			feature_labels.append(feature)
	for raw_feature: Variant in feature_seen.keys():
		var extra_feature: String = str(raw_feature)
		if not feature_labels.has(extra_feature):
			feature_labels.append(extra_feature)
	var category_parts: Array[String] = []
	for category: String in CATEGORY_ORDER:
		if category_counts.has(category):
			category_parts.append("%s ×%d" % [category, int(category_counts[category])])
	for raw_category: Variant in category_counts.keys():
		var extra_category: String = str(raw_category)
		if CATEGORY_ORDER.has(extra_category):
			continue
		category_parts.append("%s ×%d" % [extra_category, int(category_counts[extra_category])])
	var status_first: String = "%d buildings  ·  %s" % [sorted.size(), group_summary]
	if not category_parts.is_empty():
		status_first = "%s  ·  %s" % [status_first, ", ".join(category_parts)]
	var status_second: String = (
		"Features: %s" % ", ".join(feature_labels)
		if not feature_labels.is_empty() else "No building commands available"
	)
	var status_third: String = "Train/Research orders apply to matching buildings · Upgrade targets one building"
	var status: String = "%s\n%s\n%s" % [status_first, status_second, status_third]
	var status_tooltip: String = "%s\n%s" % [status, "\n".join(tooltip_lines)]
	var ids_text: Array[String] = []
	for entity_id: int in ids:
		ids_text.append(str(entity_id))
	var type_keys: Array[String] = []
	for building_id: StringName in unique_types:
		type_keys.append(String(building_id))
	type_keys.sort()
	var context_key: String = "buildings:%s:%s" % [",".join(ids_text), ",".join(type_keys)]
	var icon_key: StringName = primary_building_id
	if unique_types.size() != 1:
		icon_key = &"action.build"
	if icon_key == &"":
		icon_key = &"action.focus"
	var context: Dictionary = {
		"empty": false,
		"kind": "buildings",
		"owner": "own",
		"multi_building": true,
		"context_key": context_key,
		"entity_id": primary_entity_id,
		"primary_entity_id": primary_entity_id,
		"primary_building_id": primary_building_id,
		"building_ids": ids,
		"building_types": types,
		"selected_building_count": sorted.size(),
		"constructed_building_ids": _constructed_ids(sorted),
		"icon_key": icon_key,
		"kicker": "Your Buildings",
		"title": title if not title.is_empty() else "Buildings",
		"name": primary_name,
		"hp_current": total_current,
		"hp_max": total_max,
		"health_text": "HP %s" % SkirmishHudFormat.format_health(total_current, total_max),
		"status": status,
		"status_tooltip": status_tooltip,
		"has_own_worker": false,
		"building_id": primary_building_id,
		"building_entity_id": primary_entity_id,
		"constructed": primary_constructed,
		"build_progress": primary_progress,
		"chips": chips.duplicate(true),
		"chips_overflow": 0,
		"show_focus": true,
		"features": feature_labels,
		"category_counts": category_counts,
		"local_player_id": local_player_id,
	}
	return {"context": context, "chips": chips, "overflow": 0}


static func _constructed_ids(sorted: Array[Dictionary]) -> Array[int]:
	var ids: Array[int] = []
	for entry: Dictionary in sorted:
		if _entry_constructed(entry):
			ids.append(_entry_id(entry))
	return ids


static func format_group_title(chips: Array) -> String:
	var parts: Array[String] = []
	for raw: Variant in chips:
		if not (raw is Dictionary):
			continue
		var chip: Dictionary = raw as Dictionary
		var label: String = str(chip.get("label", "")).strip_edges()
		if label.is_empty():
			label = String(chip.get("building_id", "Building"))
		var count: int = int(chip.get("count", 1))
		parts.append("%s ×%d" % [label, count] if count > 1 else label)
	return " · ".join(parts)


static func format_group_summary(chips: Array) -> String:
	var parts: Array[String] = []
	for raw: Variant in chips:
		if not (raw is Dictionary):
			continue
		var chip: Dictionary = raw as Dictionary
		var label: String = str(chip.get("label", "")).strip_edges()
		if label.is_empty():
			label = String(chip.get("building_id", "Building"))
		var count: int = int(chip.get("count", 1))
		parts.append("%d %s" % [count, label])
	return ", ".join(parts)


## Union of trainable unit ids across constructed selected buildings, in
## stable (sorted entity id, definition trains order) deterministic order.
static func merge_train_unit_ids(entries: Array) -> Array[StringName]:
	var merged: Array[StringName] = []
	for entry: Dictionary in _stable_sorted(entries):
		if not _entry_constructed(entry):
			continue
		var raw_units: Variant = entry.get("unit_ids", [])
		if not (raw_units is Array):
			continue
		for raw_unit: Variant in raw_units as Array:
			var unit_id: StringName = StringName(str(raw_unit))
			if unit_id != &"" and not merged.has(unit_id):
				merged.append(unit_id)
	return merged


## Sorted entity ids of constructed selected buildings that train [param unit_id].
static func train_owner_entity_ids(unit_id: StringName, entries: Array) -> Array[int]:
	var owners: Array[int] = []
	if unit_id == &"":
		return owners
	for entry: Dictionary in _stable_sorted(entries):
		if not _entry_constructed(entry):
			continue
		var raw_units: Variant = entry.get("unit_ids", [])
		if not (raw_units is Array):
			continue
		for raw_unit: Variant in raw_units as Array:
			if StringName(str(raw_unit)) == unit_id:
				owners.append(_entry_id(entry))
				break
	return owners


## Union of tech ids hosted by constructed selected buildings, deduped in
## stable (sorted entity id, building tech order) deterministic order.
static func merge_tech_ids(entries: Array) -> Array[StringName]:
	var merged: Array[StringName] = []
	for entry: Dictionary in _stable_sorted(entries):
		if not _entry_constructed(entry):
			continue
		var raw_techs: Variant = entry.get("tech_ids", [])
		if not (raw_techs is Array):
			continue
		for raw_tech: Variant in raw_techs as Array:
			var tech_id: StringName = StringName(str(raw_tech))
			if tech_id != &"" and not merged.has(tech_id):
				merged.append(tech_id)
	return merged


## Union of upgrade options across constructed selected buildings. Each tile
## keeps one specific owner building (`building_entity_id`); duplicate targets
## collapse to one tile, preferring an available owner, then the first sorted
## entity id, so pressing never broadcasts to several buildings.
static func merge_upgrade_entries(entries: Array) -> Array[Dictionary]:
	var merged: Array[Dictionary] = []
	var index_by_key: Dictionary = {}
	for entry: Dictionary in _stable_sorted(entries):
		if not _entry_constructed(entry):
			continue
		var owner_id: int = _entry_id(entry)
		var owner_type: StringName = _entry_type(entry)
		var owner_name: String = _entry_name(entry)
		var owner_upgrading: bool = bool(entry.get("upgrading", false))
		var owner_progress: float = clampf(float(entry.get("upgrade_progress", 0.0)), 0.0, 1.0)
		var owner_target: StringName = StringName(str(entry.get("active_target_id", &"")))
		var raw_options: Variant = entry.get("options", [])
		if not (raw_options is Array):
			continue
		for raw_option: Variant in raw_options as Array:
			if not (raw_option is Dictionary):
				continue
			var option: Dictionary = (raw_option as Dictionary).duplicate(true)
			var target_name: String = str(option.get("name", option.get("display_name", ""))).strip_edges()
			var target_id: StringName = StringName(str(option.get("target_id", &"")))
			var option_id: StringName = StringName(str(option.get("option_id", &"")))
			if target_name.is_empty() and target_id != &"":
				target_name = String(target_id)
			if target_name.is_empty():
				continue
			if bool(entry.get("upgrading", false)) and owner_target != &"" and target_id == owner_target:
				option["available"] = false
				if StringName(str(option.get("reason", &""))) == &"":
					option["reason"] = &"already_upgrading"
			option["name"] = target_name
			option["target_id"] = target_id
			option["option_id"] = option_id if option_id != &"" else target_id
			option["building_entity_id"] = owner_id
			option["owner_building_id"] = owner_type
			option["owner_building_name"] = owner_name
			option["owner_upgrading"] = owner_upgrading
			option["owner_upgrade_progress"] = owner_progress
			option["owner_active_target_id"] = owner_target
			var key: String = str(target_id).strip_edges()
			if key.is_empty():
				key = str(option.get("option_id", "")).strip_edges()
			if key.is_empty():
				key = target_name.to_lower()
			if index_by_key.has(key):
				var existing_index: int = int(index_by_key[key])
				var existing: Dictionary = merged[existing_index]
				var existing_available: bool = bool(existing.get("available", true))
				var new_available: bool = bool(option.get("available", true))
				if not existing_available and new_available:
					merged[existing_index] = option
				continue
			index_by_key[key] = merged.size()
			merged.append(option)
	return merged


## Summarizes per-building production queues for one unit tile: any eligible
## building with a free queue slot keeps the tile trainable; active/queued
## badges aggregate across every eligible building.
static func summarize_train_queues(
	unit_id: StringName, queues: Array, queue_limit: int
) -> Dictionary:
	var result: Dictionary = {
		"any_room": false,
		"active_entity_id": 0,
		"active_progress": 0.0,
		"queued_count": 0,
	}
	if unit_id == &"":
		return result
	var limit: int = maxi(queue_limit, 1)
	for raw_queue: Variant in queues:
		if not (raw_queue is Dictionary):
			continue
		var queue_entry: Dictionary = raw_queue as Dictionary
		var raw_entries: Variant = queue_entry.get("queue", [])
		var entries: Array = raw_entries as Array if raw_entries is Array else []
		if entries.size() < limit:
			result["any_room"] = true
		for raw_item: Variant in entries:
			var item_unit: StringName = &""
			if raw_item is Dictionary:
				item_unit = StringName(str((raw_item as Dictionary).get("unit_id", &"")))
			else:
				item_unit = StringName(str(raw_item))
			if item_unit == unit_id:
				result["queued_count"] = int(result.get("queued_count", 0)) + 1
		if int(result.get("active_entity_id", 0)) <= 0 and not entries.is_empty():
			var first_unit: StringName = &""
			var first: Variant = entries[0]
			if first is Dictionary:
				first_unit = StringName(str((first as Dictionary).get("unit_id", &"")))
			else:
				first_unit = StringName(str(first))
			if first_unit == unit_id:
				result["active_entity_id"] = int(queue_entry.get("entity_id", 0))
				result["active_progress"] = clampf(float(queue_entry.get("progress", 0.0)), 0.0, 1.0)
	return result


## Feature list for one own building descriptor (used for selection status).
static func features_for_descriptor(
	has_trains: bool, has_techs: bool, has_upgrades: bool, is_age_host: bool,
	has_hero_recall: bool, is_garrison_host: bool, constructed: bool
) -> Array[String]:
	var features: Array[String] = []
	if not constructed:
		return features
	if has_trains:
		features.append("Trains")
	if has_techs:
		features.append("Research")
	if has_upgrades:
		features.append("Upgrades")
	if is_age_host:
		features.append("Age")
	if has_hero_recall:
		features.append("Hero Recall")
	if is_garrison_host:
		features.append("Garrison")
	return features


static func category_for_building(
	has_trains: bool, has_techs: bool, _has_upgrades: bool, is_economy: bool
) -> String:
	if has_trains:
		return "Military"
	if has_techs:
		return "Support"
	if is_economy:
		return "Economy"
	return "Support"


static func _def_number(definition: Variant, key: String) -> float:
	if definition is Dictionary:
		var raw: Variant = (definition as Dictionary).get(key, 0.0)
		if raw is int or raw is float:
			return float(raw)
		return 0.0
	if definition == null or not (definition is Object) or not is_instance_valid(definition as Object):
		return 0.0
	var value: Variant = (definition as Object).get(key)
	if value is int or value is float:
		return float(value)
	return 0.0


static func is_economy_definition(definition: Variant) -> bool:
	if _def_number(definition, "field_food_capacity") > 0.0:
		return true
	if _def_number(definition, "income_gold_per_second") > 0.0:
		return true
	if _def_number(definition, "income_food_per_second") > 0.0:
		return true
	var raw_dropoffs: Variant = null
	if definition is Dictionary:
		raw_dropoffs = (definition as Dictionary).get("dropoff_kinds")
	elif definition != null and definition is Object and is_instance_valid(definition as Object):
		raw_dropoffs = (definition as Object).get("dropoff_kinds")
	if raw_dropoffs is Array and not (raw_dropoffs as Array).is_empty():
		return true
	return false
