class_name SkirmishErrorMessageService
extends RefCounted
## Player-facing failure/feedback text formatters for [SkirmishWorld].
##
## Keeps wording centralized for placement, lifecycle, upgrade, research, age,
## conversion, drill/specialization and hero-recall rejection reasons.

var _world: SkirmishWorld = null


func configure(world: SkirmishWorld) -> void:
	_world = world


## Public placement failure text for UI/placer feedback.
func get_placement_error_message(
	reason: StringName,
	building_id: StringName = &"",
	missing_prerequisites: Array[StringName] = []
) -> String:
	return _placement_error_message(reason, building_id, missing_prerequisites)


func _age_locked_message(item_id: StringName) -> String:
	var age: AgeDefinition = _world.get_unlocking_age_definition(item_id)
	if age != null:
		return "Requires %s." % age.display_name
	return "Requires a later age."


func _research_error_message(reason: StringName, tech_id: StringName) -> String:
	match reason:
		&"match_over":
			return "The match is over."
		&"not_owner":
			return "Only a match player can research."
		&"unknown_tech":
			return "Unknown technology."
		&"age_locked":
			return _age_locked_message(tech_id)
		&"already_researched":
			return "That technology is already researched."
		&"missing_prerequisite":
			return "Prerequisites are not met."
		&"missing_building":
			return "Required building is missing."
		&"research_in_progress":
			return "Another research is already in progress."
		&"not_enough_resources":
			return "Not enough resources to research."
	return "Cannot research that technology."


func _age_error_message(reason: StringName, player_id: int) -> String:
	match reason:
		&"match_over":
			return "The match is over."
		&"not_owner":
			return "Only a match player can advance age."
		&"max_age":
			return "Already in the final age."
		&"advancing":
			return "Already advancing to the next age."
		&"missing_building":
			var next_definition: AgeDefinition = _world.get_next_age_definition(player_id)
			if next_definition != null:
				var completed: Array[StringName] = _world._completed_building_ids(player_id)
				var names: PackedStringArray = PackedStringArray()
				for required_id: StringName in next_definition.required_buildings:
					if completed.has(required_id):
						continue
					var required_def: BuildingDefinition = _world.get_building_definition(required_id)
					names.append(required_def.display_name if required_def != null else String(required_id))
				var host_id: StringName = next_definition.host_building_id
				if (
					not String(host_id).strip_edges().is_empty()
					and not completed.has(host_id)
					and not next_definition.required_buildings.has(host_id)
				):
					var host_def: BuildingDefinition = _world.get_building_definition(host_id)
					names.append(host_def.display_name if host_def != null else String(host_id))
				if not names.is_empty():
					return "Requires completed %s." % ", ".join(names)
			return "Required buildings are missing."
		&"not_enough_resources":
			return "Not enough resources to advance age."
	return "Cannot advance age."


func _placement_error_message(
	reason: StringName,
	building_id: StringName = &"",
	missing_prerequisites: Array[StringName] = []
) -> String:
	match reason:
		&"unknown_building":
			return "Unknown building."
		&"out_of_bounds":
			return "Cannot build outside the battlefield."
		&"blocked":
			return "That spot is blocked."
		&"not_enough_resources":
			return "Not enough resources."
		&"not_buildable":
			return "That structure is upgrade-only; upgrade a lower tier instead."
		&"age_locked":
			return _age_locked_message(building_id)
		&"nation_locked":
			return "Not available to your nation."
		&"match_over":
			return "The match is over."
		&"invalid_terrain":
			return "Cannot build on water."
		&"mountain":
			return "Cannot build on a mountain."
		&"steep_slope":
			return "Cannot build on steep ground."
		&"no_water":
			return "This map has no water."
		&"needs_shore":
			return "Dock must be built on a shoreline."
		&"missing_prerequisite":
			var missing: Array[StringName] = missing_prerequisites
			if missing.is_empty():
				missing = _world.get_building_prerequisites(building_id)
			var names: PackedStringArray = PackedStringArray()
			for prerequisite_id: StringName in missing:
				var prerequisite_def: BuildingDefinition = _world.get_building_definition(prerequisite_id)
				names.append(prerequisite_def.display_name if prerequisite_def != null else String(prerequisite_id))
			if not names.is_empty():
				return "Requires %s." % ", ".join(names)
			return "Requires a prerequisite building."
	return "Cannot build there."


func _lifecycle_error_message(reason: StringName) -> String:
	match reason:
		&"match_over":
			return "The match is over."
		&"not_owner":
			return "Select your own building."
		&"already_constructed":
			return "That building is already completed."
		&"not_constructed":
			return "That building is still under construction."
		&"already_upgrading":
			return "That building is currently upgrading."
		&"not_upgrading":
			return "That building is not upgrading."
		&"empty_queue":
			return "Production queue is empty."
		&"invalid_index":
			return "No queued unit at that position."
		&"unknown_tech":
			return "Unknown technology."
		&"not_in_progress":
			return "That technology is not being researched."
		&"already_researched":
			return "That technology is already researched."
		&"full_health":
			return "That building is already at full health."
		&"repair_in_progress":
			return "That building is already being repaired."
		&"no_worker":
			return "Select at least one Worker."
		&"not_enough_resources":
			return "Not enough resources."
	return "Cannot do that right now."


func _upgrade_error_message(reason: StringName, target_id: StringName = &"") -> String:
	match reason:
		&"match_over":
			return "The match is over."
		&"not_owner":
			return "Select your own building."
		&"not_constructed":
			return "That building is still under construction."
		&"already_upgrading":
			return "That building is already upgrading."
		&"repair_in_progress":
			return "That building is being repaired."
		&"no_upgrade":
			return "That building cannot be upgraded."
		&"age_locked":
			return _age_locked_message(target_id)
		&"not_enough_resources":
			return "Not enough resources to upgrade."
		&"invalid_option":
			return "That upgrade is not available for this building."
		&"nation_locked":
			return "That upgrade is not available to your nation."
		&"upgrade_blocked":
			return "The upgraded building needs more room; clear nearby buildings or resources."
		&"out_of_bounds", &"invalid_terrain", &"mountain", &"steep_slope":
			return "The upgraded building does not fit here: %s" % _placement_error_message(reason, target_id)
		&"wall_endpoint":
			return "A wall line endpoint cannot become a gate; a wall must remain on both sides."
		&"wall_neighbor_missing":
			return "A gate needs two adjacent completed walls of the same type in a straight line."
		&"wall_pair_not_collinear":
			return "The adjacent wall is not collinear; gates need two walls in a straight line."
		&"wall_pair_not_owned":
			return "Both walls in the gate pair must be yours."
		&"wall_pair_not_same_tier":
			return "Both walls in the gate pair must be the same wall tier."
		&"wall_pair_incomplete":
			return "Both walls in the gate pair must be completed."
		&"wall_pair_busy":
			return "That wall is already part of another upgrade."
	return "Cannot upgrade that building."


func _specialization_error_message(reason: StringName) -> String:
	match reason:
		&"match_over":
			return "The match is over."
		&"not_owner":
			return "Select your own Worker."
		&"not_worker":
			return "Only Workers can be specialized."
		&"unknown_specialization":
			return "Unknown specialization."
		&"already_specialized":
			return "That Worker is already specialized."
		&"not_enough_resources":
			return "Not enough resources to specialize."
	return "Cannot specialize that Worker."


func _drill_error_message(reason: StringName, unit_id: StringName = &"") -> String:
	match reason:
		&"match_over":
			return "The match is over."
		&"not_owner":
			return "Select your own Worker and building."
		&"not_worker":
			return "Only Workers can enter drill."
		&"not_constructed":
			return "That building is still under construction."
		&"cannot_train":
			return "That building cannot drill this unit."
		&"age_locked":
			return _age_locked_message(unit_id)
		&"queue_full":
			return "Production queue is full."
		&"population_cap":
			return "Population cap reached."
		&"not_enough_resources":
			return "Not enough resources for drill."
	return "Cannot drill that unit."


func _conversion_failure_message(reason: StringName) -> String:
	match reason:
		ConversionRules.REASON_INVALID_PRIEST:
			return "No Priest selected for conversion."
		ConversionRules.REASON_NOT_OWNER:
			return "You do not control that Priest."
		ConversionRules.REASON_PRIEST_DEAD:
			return "That Priest is dead."
		ConversionRules.REASON_NOT_A_PRIEST:
			return "Only Priests can convert units."
		ConversionRules.REASON_PRIEST_CHANNELING:
			return "That Priest is already channeling a conversion."
		ConversionRules.REASON_COOLDOWN:
			return "Priest ability is on cooldown."
		ConversionRules.REASON_INVALID_TARGET:
			return "Select an enemy unit to convert."
		ConversionRules.REASON_TARGET_NOT_ENEMY:
			return "Priest cannot convert that unit."
		ConversionRules.REASON_TARGET_DEAD:
			return "Target is already dead."
		ConversionRules.REASON_TARGET_NOT_CONVERTIBLE:
			return "Priest cannot convert that unit."
		ConversionRules.REASON_TARGET_RESERVED, ConversionRules.REASON_TARGET_CONVERTED:
			return "That unit is already being converted."
		ConversionRules.REASON_OUT_OF_RANGE:
			return "Target out of range."
		_:
			return "Conversion failed."


func _conversion_cancel_message(reason: StringName) -> String:
	match reason:
		ConversionRules.REASON_TARGET_OUT_OF_RANGE:
			return "Conversion cancelled: target left range."
		ConversionRules.REASON_TARGET_DIED:
			return "Conversion cancelled: target died."
		ConversionRules.REASON_PRIEST_DIED:
			return "Conversion cancelled: priest died."
		ConversionRules.REASON_TARGET_OWNER_CHANGED:
			return "Conversion cancelled: target changed sides."
		ConversionRules.REASON_ORDER_CHANGED:
			return "Conversion cancelled."
		_:
			return "Conversion cancelled."


func _hero_recall_error_message(reason: StringName) -> String:
	match reason:
		&"heroes_disabled":
			return "Heroes are not enabled in this match."
		&"match_over":
			return "The match is over."
		&"eliminated":
			return "Your nation has been eliminated."
		&"hero_alive":
			return "Your hero is still alive."
		&"no_fallen_hero":
			return "Your hero has not fallen."
		&"recall_in_progress":
			return "Your hero is already being recalled."
		&"town_center_required":
			return "A completed Town Center is required to recall your hero."
		&"not_enough_resources":
			return "Not enough resources to recall your hero."
		&"no_space":
			return "No free space beside the Town Center to recall your hero."
	return "Cannot recall your hero right now."
