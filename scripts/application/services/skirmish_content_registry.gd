class_name SkirmishContentRegistry
extends RefCounted
## Loads and caches the authored skirmish unit/building definitions.
##
## Explicit file paths keep lookups deterministic and independent of directory
## listing behaviour in exported builds. Definitions are validated on load;
## invalid or missing entries are rejected with an error instead of being used.

const UNIT_FILES: Dictionary = {
	&"unit.worker": "res://data/units/worker.tres",
	&"unit.militia": "res://data/units/militia.tres",
	&"unit.swordsman": "res://data/units/swordsman.tres",
	&"unit.spearman": "res://data/units/spearman.tres",
	&"unit.archer": "res://data/units/archer.tres",
	&"unit.crossbowman": "res://data/units/crossbowman.tres",
	&"unit.cavalry": "res://data/units/cavalry.tres",
	&"unit.catapult": "res://data/units/catapult.tres",
	&"unit.healer": "res://data/units/healer.tres",
	&"unit.man_at_arms": "res://data/units/man_at_arms.tres",
	&"unit.halberdier": "res://data/units/halberdier.tres",
	&"unit.berserker": "res://data/units/berserker.tres",
	&"unit.skirmisher": "res://data/units/skirmisher.tres",
	&"unit.longbowman": "res://data/units/longbowman.tres",
	&"unit.scout": "res://data/units/scout.tres",
	&"unit.lancer": "res://data/units/lancer.tres",
	&"unit.war_hound": "res://data/units/war_hound.tres",
	&"unit.ballista": "res://data/units/ballista.tres",
	&"unit.banner_bearer": "res://data/units/banner_bearer.tres",
	&"unit.rogue": "res://data/units/rogue.tres",
	&"unit.mercenary": "res://data/units/mercenary.tres",
	&"unit.slinger": "res://data/units/slinger.tres",
	&"unit.horse_archer": "res://data/units/horse_archer.tres",
	&"unit.pikeman": "res://data/units/pikeman.tres",
	&"unit.marksman": "res://data/units/marksman.tres",
	&"unit.knight": "res://data/units/knight.tres",
	&"unit.royal_guard": "res://data/units/royal_guard.tres",
	&"unit.battle_mage": "res://data/units/battle_mage.tres",
	&"unit.alchemist": "res://data/units/alchemist.tres",
	&"unit.trebuchet": "res://data/units/trebuchet.tres",
	&"unit.battering_ram": "res://data/units/battering_ram.tres",
	&"unit.fire_thrower": "res://data/units/fire_thrower.tres",
	&"unit.paladin": "res://data/units/paladin.tres",
	&"unit.champion": "res://data/units/champion.tres",
	&"unit.fishing_boat": "res://data/units/fishing_boat.tres",
	&"unit.war_galley": "res://data/units/war_galley.tres",
	&"unit.ram_ship": "res://data/units/ram_ship.tres",
	&"unit.fire_ship": "res://data/units/fire_ship.tres",
	&"unit.flagship": "res://data/units/flagship.tres",
	&"unit.hunter": "res://data/units/hunter.tres",
	&"unit.axeman": "res://data/units/axeman.tres",
	&"unit.outrider": "res://data/units/outrider.tres",
	&"unit.foot_knight": "res://data/units/foot_knight.tres",
	&"unit.templar": "res://data/units/templar.tres",
	&"unit.cataphract": "res://data/units/cataphract.tres",
	&"unit.monk": "res://data/units/monk.tres",
	&"unit.war_priest": "res://data/units/war_priest.tres",
	&"unit.priest": "res://data/units/priest.tres",
	&"unit.scorpion": "res://data/units/scorpion.tres",
	&"unit.bombard": "res://data/units/bombard.tres",
	&"unit.assassin": "res://data/units/assassin.tres",
	&"unit.archmage": "res://data/units/archmage.tres",
	&"unit.dragoon": "res://data/units/dragoon.tres",
	&"unit.legionnaire": "res://data/units/legionnaire.tres",
	&"unit.warlord": "res://data/units/warlord.tres",
	# Ship expansion (shared naval units).
	&"unit.scout_skiff": "res://data/units/scout_skiff.tres",
	&"unit.merchant_cog": "res://data/units/merchant_cog.tres",
	&"unit.ballista_galley": "res://data/units/ballista_galley.tres",
	&"unit.turtle_ship": "res://data/units/turtle_ship.tres",
	&"unit.bombard_galleon": "res://data/units/bombard_galleon.tres",
	# Troop transport (naval carrier; siege weapons cannot board).
	&"unit.transport_ship": "res://data/units/transport_ship.tres",
	# Nation-unique units: unlocked through NationDefinition.unique_unlock_ages,
	# never through age unlock lists (see NationRegistry).
	&"unit.dawnblade": "res://data/units/dawnblade.tres",
	&"unit.luminarch": "res://data/units/luminarch.tres",
	&"unit.ironbreaker": "res://data/units/ironbreaker.tres",
	&"unit.runebreaker": "res://data/units/runebreaker.tres",
	&"unit.thornstalker": "res://data/units/thornstalker.tres",
	&"unit.stagrider": "res://data/units/stagrider.tres",
	&"unit.dune_lancer": "res://data/units/dune_lancer.tres",
	&"unit.sandcaller": "res://data/units/sandcaller.tres",
}

const BUILDING_FILES: Dictionary = {
	&"building.town_center": "res://data/buildings/town_center.tres",
	&"building.campfire": "res://data/buildings/campfire.tres",
	&"building.house": "res://data/buildings/house.tres",
	&"building.resource_camp": "res://data/buildings/resource_camp.tres",
	&"building.barracks": "res://data/buildings/barracks.tres",
	&"building.barracks_veteran": "res://data/buildings/barracks_veteran.tres",
	&"building.barracks_elite": "res://data/buildings/barracks_elite.tres",
	&"building.archery_range": "res://data/buildings/archery_range.tres",
	&"building.archery_range_veteran": "res://data/buildings/archery_range_veteran.tres",
	&"building.archery_range_elite": "res://data/buildings/archery_range_elite.tres",
	&"building.stable": "res://data/buildings/stable.tres",
	&"building.stable_veteran": "res://data/buildings/stable_veteran.tres",
	&"building.stable_elite": "res://data/buildings/stable_elite.tres",
	&"building.workshop": "res://data/buildings/workshop.tres",
	&"building.watchtower": "res://data/buildings/watchtower.tres",
	&"building.blacksmith": "res://data/buildings/blacksmith.tres",
	&"building.healing_shrine": "res://data/buildings/healing_shrine.tres",
	&"building.wooden_wall": "res://data/buildings/wooden_wall.tres",
	&"building.stone_wall": "res://data/buildings/stone_wall.tres",
	&"building.reinforced_wall": "res://data/buildings/reinforced_wall.tres",
	&"building.guard_tower": "res://data/buildings/guard_tower.tres",
	&"building.ballista_tower": "res://data/buildings/ballista_tower.tres",
	&"building.market": "res://data/buildings/market.tres",
	&"building.tavern": "res://data/buildings/tavern.tres",
	&"building.siege_foundry": "res://data/buildings/siege_foundry.tres",
	&"building.command_post": "res://data/buildings/command_post.tres",
	&"building.university": "res://data/buildings/university.tres",
	&"building.grand_bastion": "res://data/buildings/grand_bastion.tres",
	&"building.castle": "res://data/buildings/castle.tres",
	&"building.grand_castle": "res://data/buildings/grand_castle.tres",
	&"building.dock": "res://data/buildings/dock.tres",
	&"building.wooden_bridge": "res://data/buildings/wooden_bridge.tres",
	&"building.ditch": "res://data/buildings/ditch.tres",
	&"building.farm": "res://data/buildings/farm.tres",
	&"building.field": "res://data/buildings/field.tres",
	&"building.mill": "res://data/buildings/mill.tres",
	&"building.hunting_lodge": "res://data/buildings/hunting_lodge.tres",
	&"building.grand_armory": "res://data/buildings/grand_armory.tres",
	&"building.monastery": "res://data/buildings/monastery.tres",
	&"building.bazaar": "res://data/buildings/bazaar.tres",
	&"building.great_wall": "res://data/buildings/great_wall.tres",
	&"building.shipyard": "res://data/buildings/shipyard.tres",
	# Nation-unique buildings (unlocked through NationDefinition, not age lists).
	&"building.dawnspire_sanctum": "res://data/buildings/dawnspire_sanctum.tres",
	&"building.forgehold": "res://data/buildings/forgehold.tres",
	&"building.wardengrove_lodge": "res://data/buildings/wardengrove_lodge.tres",
	&"building.caravanserai": "res://data/buildings/caravanserai.tres",
	# Gates (wall conversions; never directly buildable).
	&"building.stone_gate": "res://data/buildings/stone_gate.tres",
	&"building.reinforced_gate": "res://data/buildings/reinforced_gate.tres",
	&"building.great_gate": "res://data/buildings/great_gate.tres",
}

const SPECIALIZATION_FILES: Dictionary = {
	&"worker.farmer": "res://data/worker_specializations/farmer.tres",
	&"worker.miner": "res://data/worker_specializations/miner.tres",
	&"worker.builder": "res://data/worker_specializations/builder.tres",
	&"worker.lumberjack": "res://data/worker_specializations/lumberjack.tres",
	&"worker.fisherman": "res://data/worker_specializations/fisherman.tres",
	&"worker.trader": "res://data/worker_specializations/trader.tres",
	&"worker.scholar": "res://data/worker_specializations/scholar.tres",
}

## Ages in progression order (ordered dict: first age first).
const AGE_FILES: Dictionary = {
	&"age.outpost": "res://data/ages/outpost.tres",
	&"age.feudal": "res://data/ages/feudal.tres",
	&"age.castle": "res://data/ages/castle.tres",
	&"age.imperial": "res://data/ages/imperial.tres",
}

## All authored technologies in deterministic unlock/tier order.
const TECHNOLOGY_FILES: Dictionary = {
	&"tech.agriculture": "res://data/technologies/agriculture.tres",
	&"tech.bronze_weapons": "res://data/technologies/bronze_weapons.tres",
	&"tech.fletching": "res://data/technologies/fletching.tres",
	&"tech.husbandry": "res://data/technologies/husbandry.tres",
	&"tech.masonry": "res://data/technologies/masonry.tres",
	&"tech.toolmaking": "res://data/technologies/toolmaking.tres",
	&"tech.iron_weapons": "res://data/technologies/iron_weapons.tres",
	&"tech.bodkin_arrow": "res://data/technologies/bodkin_arrow.tres",
	&"tech.scale_armor": "res://data/technologies/scale_armor.tres",
	&"tech.conscription": "res://data/technologies/conscription.tres",
	&"tech.castle_engineering": "res://data/technologies/castle_engineering.tres",
	&"tech.veteran_arms": "res://data/technologies/veteran_arms.tres",
	&"tech.volley_tactics": "res://data/technologies/volley_tactics.tres",
	&"tech.imperial_guard": "res://data/technologies/imperial_guard.tres",
	&"tech.imperial_logistics": "res://data/technologies/imperial_logistics.tres",
	&"tech.chain_mail": "res://data/technologies/chain_mail.tres",
	&"tech.hunting_tactics": "res://data/technologies/hunting_tactics.tres",
	&"tech.arms_mastery": "res://data/technologies/arms_mastery.tres",
	&"tech.engineering_corps": "res://data/technologies/engineering_corps.tres",
	&"tech.imperial_administration": "res://data/technologies/imperial_administration.tres",
	# Transport ship capacity upgrades (5 -> 8 -> 12).
	&"tech.reinforced_transports": "res://data/technologies/reinforced_transports.tres",
	&"tech.armored_transports": "res://data/technologies/armored_transports.tres",
}

static var _unit_cache: Dictionary = {}
static var _building_cache: Dictionary = {}
static var _specialization_cache: Dictionary = {}
static var _technology_cache: Dictionary = {}
static var _age_cache: Dictionary = {}
static var _building_family_cache: Dictionary = {}
static var _unlocked_ids_cache: Dictionary = {}
static var _unlocking_age_cache: Dictionary = {}


static func get_unit_definitions() -> Dictionary:
	if _unit_cache.is_empty():
		_unit_cache = _load_all(UNIT_FILES, "UnitDefinition")
	return _unit_cache


static func get_building_definitions() -> Dictionary:
	if _building_cache.is_empty():
		_building_cache = _load_all(BUILDING_FILES, "BuildingDefinition")
	return _building_cache


static func get_worker_specialization_definitions() -> Dictionary:
	if _specialization_cache.is_empty():
		_specialization_cache = _load_all(SPECIALIZATION_FILES, "WorkerSpecializationDefinition")
	return _specialization_cache


static func get_worker_specialization_definition(spec_id: StringName) -> WorkerSpecializationDefinition:
	return get_worker_specialization_definitions().get(spec_id) as WorkerSpecializationDefinition


static func get_worker_specialization_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for spec_id: StringName in SPECIALIZATION_FILES.keys():
		ids.append(spec_id)
	return ids


static func get_technology_definitions() -> Dictionary:
	if _technology_cache.is_empty():
		_technology_cache = _load_all(TECHNOLOGY_FILES, "TechnologyDefinition")
	return _technology_cache


## Gather multiplier for [param spec_id] on [param resource_kind] (1.0 unknown).
static func get_worker_gather_multiplier(spec_id: StringName, resource_kind: StringName) -> float:
	return SkirmishTechBonuses.get_worker_gather_multiplier(get_worker_specialization_definition(spec_id), resource_kind)


## Research speed multiplier for [param spec_id] (Scholar 1.25; 1.0 unknown).
static func get_worker_research_speed_multiplier(spec_id: StringName) -> float:
	return SkirmishTechBonuses.get_research_speed_multiplier(get_worker_specialization_definition(spec_id))


## Passive gold income multiplier for [param spec_id] (Trader 1.1; 1.0 unknown).
static func get_worker_gold_income_multiplier(spec_id: StringName) -> float:
	return SkirmishTechBonuses.get_gold_income_multiplier(get_worker_specialization_definition(spec_id))


## Trade bonus multiplier for [param spec_id] (Trader 1.15; 1.0 unknown).
static func get_worker_trade_bonus_multiplier(spec_id: StringName) -> float:
	return SkirmishTechBonuses.get_trade_bonus_multiplier(get_worker_specialization_definition(spec_id))


## Full sanitized modifier payload for [param spec_id], or empty when unknown.
static func get_worker_specialization_modifiers(spec_id: StringName) -> Dictionary:
	var definition: WorkerSpecializationDefinition = get_worker_specialization_definition(spec_id)
	if definition == null:
		return {}
	return SkirmishTechBonuses.resolve_worker_specialization(definition)


static func get_technology_definition(tech_id: StringName) -> TechnologyDefinition:
	return get_technology_definitions().get(tech_id) as TechnologyDefinition


static func get_technology_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for tech_id: StringName in TECHNOLOGY_FILES.keys():
		ids.append(tech_id)
	return ids


static func get_age_definitions() -> Dictionary:
	if _age_cache.is_empty():
		_age_cache = _load_all(AGE_FILES, "AgeDefinition")
	return _age_cache


static func get_age_definition(age_id: StringName) -> AgeDefinition:
	return get_age_definitions().get(age_id) as AgeDefinition


## Age ids ordered by [member AgeDefinition.order] ascending (AGE_FILES order
## breaks ties, e.g. when a definition failed validation and is absent).
static func get_age_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for age_id: StringName in AGE_FILES.keys():
		ids.append(age_id)
	var definitions: Dictionary = get_age_definitions()
	# Insertion sort keeps the authored AGE_FILES order for equal orders.
	for index: int in range(1, ids.size()):
		var cursor: int = index
		while cursor > 0 and _age_order_of(definitions, ids[cursor]) < _age_order_of(definitions, ids[cursor - 1]):
			var swap: StringName = ids[cursor - 1]
			ids[cursor - 1] = ids[cursor]
			ids[cursor] = swap
			cursor -= 1
	return ids


## Age whose unlock lists (units, buildings or technologies) contain [param item_id],
## or null when no age unlocks it.
static func get_unlocking_age_definition(item_id: StringName) -> AgeDefinition:
	if String(item_id).strip_edges().is_empty():
		return null
	if _unlocking_age_cache.has(item_id):
		return _unlocking_age_cache[item_id] as AgeDefinition
	var definitions: Dictionary = get_age_definitions()
	var resolved: AgeDefinition = null
	for age_id: StringName in get_age_ids():
		var definition: AgeDefinition = definitions.get(age_id) as AgeDefinition
		if definition == null:
			continue
		if (
			definition.unlocked_units.has(item_id)
			or definition.unlocked_buildings.has(item_id)
			or definition.unlocked_technologies.has(item_id)
		):
			resolved = definition
			break
	if resolved == null:
		# Nation-unique items resolve through their owning nation's unlock age.
		var nation_owner: NationDefinition = NationRegistry.get_item_owner_nation(item_id)
		if nation_owner != null:
			resolved = get_age_definition(nation_owner.get_unlock_age_id(item_id))
	_unlocking_age_cache[item_id] = resolved
	return resolved


## Cumulative unlocks for all ages with `order <= age_order`. Unknown orders
## yield empty lists.
static func get_unlocked_ids_up_to(age_order: int) -> Dictionary:
	if _unlocked_ids_cache.has(age_order):
		return _unlocked_ids_cache[age_order] as Dictionary
	var units: Array[StringName] = []
	var buildings: Array[StringName] = []
	var technologies: Array[StringName] = []
	var definitions: Dictionary = get_age_definitions()
	for age_id: StringName in get_age_ids():
		var definition: AgeDefinition = definitions.get(age_id) as AgeDefinition
		if definition == null or definition.order > age_order:
			continue
		units.append_array(definition.unlocked_units)
		buildings.append_array(definition.unlocked_buildings)
		technologies.append_array(definition.unlocked_technologies)
	var result: Dictionary = {"units": units, "buildings": buildings, "technologies": technologies}
	_unlocked_ids_cache[age_order] = result
	return result


static func get_unit_definition(unit_id: StringName) -> UnitDefinition:
	return get_unit_definitions().get(unit_id) as UnitDefinition


static func get_building_definition(building_id: StringName) -> BuildingDefinition:
	return get_building_definitions().get(building_id) as BuildingDefinition


static func get_building_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for building_id: StringName in BUILDING_FILES.keys():
		ids.append(building_id)
	return ids


## Buildable building ids in deterministic authored order (never includes
## upgrade-only structures).
static func get_buildable_building_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	var definitions: Dictionary = get_building_definitions()
	for building_id: StringName in BUILDING_FILES.keys():
		var definition: BuildingDefinition = definitions.get(building_id) as BuildingDefinition
		if definition != null and definition.buildable:
			ids.append(building_id)
	return ids


## Validates upgrade targets, cycles and reachability of upgrade-only entries.
static func get_building_upgrade_errors(definitions: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var graph: Dictionary = {}
	for building_id: StringName in definitions.keys():
		var definition: BuildingDefinition = definitions[building_id] as BuildingDefinition
		if definition == null:
			continue
		var targets: Array[StringName] = definition.get_upgrade_target_ids()
		graph[building_id] = targets
		if definition.is_gate and not targets.is_empty():
			errors.append("gate %s must not offer further upgrades." % String(building_id))
		for message: String in BuildingUpgradeRules.validate_overrides(definition):
			errors.append("%s: %s" % [String(building_id), message])
		for target_id: StringName in targets:
			if target_id == building_id:
				errors.append("%s upgrades to itself." % String(building_id))
				continue
			if not definitions.has(target_id):
				var label: String = "upgrades_to" if target_id == definition.upgrades_to else "upgrade_options"
				errors.append("%s %s unknown building '%s'." % [
					String(building_id), label, String(target_id),
				])
	# Cycle detection across every primary + extra option edge.
	for building_id: StringName in definitions.keys():
		var seen: Dictionary = {building_id: true}
		var reported: bool = false
		for first_target: StringName in graph.get(building_id, [] as Array[StringName]) as Array:
			var cursor: StringName = first_target
			var visited: Dictionary = seen.duplicate()
			while cursor != &"" and definitions.has(cursor) and not reported:
				if visited.has(cursor):
					errors.append("%s upgrade chain contains a cycle." % String(building_id))
					reported = true
					break
				visited[cursor] = true
				var cursor_targets: Array[StringName] = graph.get(cursor, [] as Array[StringName]) as Array[StringName]
				cursor = cursor_targets[0] if not cursor_targets.is_empty() else &""
	# Reachability through every upgrade option from buildable roots.
	var reachable: Dictionary = {}
	var queue: Array[StringName] = []
	for building_id: StringName in definitions.keys():
		var definition: BuildingDefinition = definitions[building_id] as BuildingDefinition
		if definition != null and definition.buildable:
			reachable[building_id] = true
			queue.append(building_id)
	while not queue.is_empty():
		var current: StringName = queue.pop_front()
		for target_id: StringName in graph.get(current, [] as Array[StringName]) as Array[StringName]:
			if reachable.has(target_id) or not definitions.has(target_id):
				continue
			reachable[target_id] = true
			queue.append(target_id)
	for building_id: StringName in definitions.keys():
		var definition: BuildingDefinition = definitions[building_id] as BuildingDefinition
		if definition != null and not definition.buildable and not reachable.has(building_id):
			errors.append("upgrade-only building %s is not reachable from a buildable building." % String(building_id))
	return errors

## Only buildable building allowed to declare no prerequisites (settlement root).
const ROOT_BUILDING_ID: StringName = &"building.town_center"


## Validates the construction prerequisite graph and unique role summaries:
## prerequisites must exist, be buildable, non-self and duplicate-free; the
## graph must be acyclic; only building.town_center may be a root and every other
## buildable building needs at least one prerequisite; prerequisites must not
## unlock later than their dependent; shared buildings may not require
## nation-unique buildings and nation-unique buildings may only require shared
## ones; every building needs a non-empty role_summary unique across buildings.
## Empty [param definitions] falls back to the loaded registry definitions.
static func get_building_prerequisite_errors(definitions: Dictionary = {}) -> PackedStringArray:
	var buildings: Dictionary = definitions if not definitions.is_empty() else get_building_definitions()
	var errors := PackedStringArray()
	var by_id: Dictionary = {}
	for raw_key: Variant in buildings.keys():
		var definition: BuildingDefinition = buildings[raw_key] as BuildingDefinition
		if definition == null:
			continue
		var lookup_id: StringName = definition.building_id if definition.building_id != &"" else StringName(String(raw_key))
		by_id[lookup_id] = definition
	var id_texts: Array[String] = []
	for raw_id: Variant in by_id.keys():
		id_texts.append(String(raw_id))
	id_texts.sort()
	if not by_id.has(ROOT_BUILDING_ID):
		errors.append("root building '%s' is missing." % String(ROOT_BUILDING_ID))
	var role_owners: Dictionary = {}
	for id_text: String in id_texts:
		var building_id: StringName = StringName(id_text)
		var definition: BuildingDefinition = by_id[building_id] as BuildingDefinition
		_validate_prerequisite_entries(building_id, definition, by_id, errors)
		_validate_role_summary(building_id, definition, role_owners, errors)
		if building_id == ROOT_BUILDING_ID:
			if not definition.buildable:
				errors.append("root building '%s' must be buildable." % id_text)
			if _non_empty_prerequisite_count(definition) > 0:
				errors.append("root building '%s' must not declare prerequisites." % id_text)
		elif definition.buildable and _non_empty_prerequisite_count(definition) == 0:
			errors.append("buildable building '%s' must declare at least one prerequisite; only '%s' may be a root." % [
				id_text, String(ROOT_BUILDING_ID),
			])
	var state: Dictionary = {}
	var stack: Array[StringName] = []
	var reported: Dictionary = {}
	for id_text: String in id_texts:
		var building_id: StringName = StringName(id_text)
		if int(state.get(building_id, 0)) == 0:
			_check_prerequisite_cycle(building_id, by_id, state, stack, reported, errors)
	return errors


static func _non_empty_prerequisite_count(definition: BuildingDefinition) -> int:
	var count: int = 0
	for raw_prerequisite: StringName in definition.prerequisite_buildings:
		if not String(raw_prerequisite).strip_edges().is_empty():
			count += 1
	return count


static func _validate_prerequisite_entries(
	building_id: StringName,
	definition: BuildingDefinition,
	by_id: Dictionary,
	errors: PackedStringArray
) -> void:
	var seen: Dictionary = {}
	var dependent_order: int = _building_unlock_age_order(building_id)
	var dependent_owner: NationDefinition = NationRegistry.get_item_owner_nation(building_id)
	for raw_prerequisite: StringName in definition.prerequisite_buildings:
		var prerequisite_id: StringName = StringName(String(raw_prerequisite).strip_edges())
		if String(prerequisite_id).is_empty():
			errors.append("%s has an empty prerequisite id." % String(building_id))
			continue
		if prerequisite_id == building_id:
			errors.append("%s lists itself as a prerequisite." % String(building_id))
			continue
		if seen.has(prerequisite_id):
			errors.append("%s lists duplicate prerequisite '%s'." % [String(building_id), String(prerequisite_id)])
			continue
		seen[prerequisite_id] = true
		var prerequisite_def: BuildingDefinition = by_id.get(prerequisite_id) as BuildingDefinition
		if prerequisite_def == null:
			errors.append("%s requires unknown building '%s'." % [String(building_id), String(prerequisite_id)])
			continue
		if not prerequisite_def.buildable:
			errors.append("%s requires upgrade-only building '%s'." % [String(building_id), String(prerequisite_id)])
		if NationRegistry.get_item_owner_nation(prerequisite_id) != null:
			if dependent_owner == null:
				errors.append("shared building %s must not require nation-unique building '%s'." % [
					String(building_id), String(prerequisite_id),
				])
			else:
				errors.append("nation-unique building %s may only require shared buildings, not '%s'." % [
					String(building_id), String(prerequisite_id),
				])
		var prerequisite_order: int = _building_unlock_age_order(prerequisite_id)
		if prerequisite_order > 0 and dependent_order > 0 and prerequisite_order > dependent_order:
			errors.append("%s unlocks at age order %d, before its prerequisite '%s' (age order %d)." % [
				String(building_id), dependent_order, String(prerequisite_id), prerequisite_order,
			])


## Age order in which [param building_id] unlocks (0 when no age resolves it).
## Nation-unique buildings resolve through their nation's unlock age; if that
## is unavailable the nation's earliest unique unlock age is used.
static func _building_unlock_age_order(building_id: StringName) -> int:
	var age_definition: AgeDefinition = get_unlocking_age_definition(building_id)
	if age_definition != null:
		return age_definition.order
	var owner_nation: NationDefinition = NationRegistry.get_item_owner_nation(building_id)
	if owner_nation == null:
		return 0
	var earliest_order: int = 0
	for unique_id: StringName in owner_nation.get_all_unique_ids():
		var unique_age: AgeDefinition = get_age_definition(owner_nation.get_unlock_age_id(unique_id))
		if unique_age != null and (earliest_order == 0 or unique_age.order < earliest_order):
			earliest_order = unique_age.order
	return earliest_order


static func _validate_role_summary(
	building_id: StringName,
	definition: BuildingDefinition,
	role_owners: Dictionary,
	errors: PackedStringArray
) -> void:
	var summary: String = definition.role_summary.strip_edges()
	if summary.is_empty():
		errors.append("%s has an empty role_summary." % String(building_id))
		return
	var normalized: String = summary.to_lower()
	if role_owners.has(normalized):
		errors.append("%s reuses the role_summary of '%s'." % [String(building_id), String(role_owners[normalized])])
		return
	role_owners[normalized] = building_id


static func _check_prerequisite_cycle(
	node_id: StringName,
	by_id: Dictionary,
	state: Dictionary,
	stack: Array[StringName],
	reported: Dictionary,
	errors: PackedStringArray
) -> void:
	state[node_id] = 1
	stack.append(node_id)
	var definition: BuildingDefinition = by_id.get(node_id) as BuildingDefinition
	if definition != null:
		for raw_prerequisite: StringName in definition.prerequisite_buildings:
			var prerequisite_id: StringName = StringName(String(raw_prerequisite).strip_edges())
			if prerequisite_id == node_id or not by_id.has(prerequisite_id):
				continue
			var prerequisite_state: int = int(state.get(prerequisite_id, 0))
			if prerequisite_state == 0:
				_check_prerequisite_cycle(prerequisite_id, by_id, state, stack, reported, errors)
			elif prerequisite_state == 1:
				var start_index: int = stack.find(prerequisite_id)
				if start_index < 0:
					continue
				var names: PackedStringArray = PackedStringArray()
				for index: int in range(start_index, stack.size()):
					names.append(String(stack[index]))
				names.append(String(prerequisite_id))
				var cycle_text: String = " -> ".join(names)
				if not reported.has(cycle_text):
					reported[cycle_text] = true
					errors.append("building prerequisite cycle: %s." % cycle_text)
	stack.pop_back()
	state[node_id] = 2


## Validates the tier metadata and every upgrade chain that enters a higher
## tier: tiered targets must be upgrade-only and prerequisite-free, each edge
## must step up exactly one tier, keep the base model key + footprint, and add
## units to [member BuildingDefinition.trains] without dropping lower-tier ones.
## Empty [param definitions] falls back to the loaded registry definitions.
static func get_building_tier_errors(definitions: Dictionary = {}) -> PackedStringArray:
	var buildings: Dictionary = definitions if not definitions.is_empty() else get_building_definitions()
	var errors := PackedStringArray()
	var id_texts: Array[String] = []
	for raw_id: Variant in buildings.keys():
		id_texts.append(String(raw_id))
	id_texts.sort()
	for id_text: String in id_texts:
		var definition: BuildingDefinition = buildings.get(StringName(id_text), buildings.get(id_text)) as BuildingDefinition
		if definition == null:
			continue
		var building_id: StringName = StringName(id_text)
		if definition.tier_level < BuildingDefinition.MIN_TIER_LEVEL or definition.tier_level > BuildingDefinition.MAX_TIER_LEVEL:
			errors.append("%s tier_level %d must be between %d and %d." % [
				id_text, definition.tier_level,
				BuildingDefinition.MIN_TIER_LEVEL, BuildingDefinition.MAX_TIER_LEVEL,
			])
			continue
		if definition.tier_level > BuildingDefinition.MIN_TIER_LEVEL:
			if definition.buildable:
				errors.append("%s tier %d must be upgrade-only (buildable = false)." % [id_text, definition.tier_level])
			if _non_empty_prerequisite_count(definition) > 0:
				errors.append("%s tier %d must not declare prerequisites." % [id_text, definition.tier_level])
		for target_id: StringName in definition.get_upgrade_target_ids():
			var target_def: BuildingDefinition = buildings.get(target_id) as BuildingDefinition
			if target_def == null:
				continue
			if target_def.tier_level <= BuildingDefinition.MIN_TIER_LEVEL:
				# Conversion edge (gate, tower, Command Post, Siege Foundry...):
				# model/footprint may change but no trained unit may be lost.
				if definition.tier_level > BuildingDefinition.MIN_TIER_LEVEL and target_def.buildable:
					errors.append("%s tier %d may only convert into upgrade-only structures, not %s." % [
						id_text, definition.tier_level, String(target_id),
					])
				for unit_id: StringName in definition.trains:
					if not target_def.trains.has(unit_id):
						errors.append("%s conversion %s must keep training %s." % [
							id_text, String(target_id), String(unit_id),
						])
				continue
			if (
				definition.tier_level <= BuildingDefinition.MIN_TIER_LEVEL
				and not definition.buildable
			):
				errors.append("%s is upgrade-only and cannot start a tier chain to %s." % [
					id_text, String(target_id),
				])
			if target_def.tier_level != definition.tier_level + 1:
				errors.append("%s (tier %d) must upgrade to tier %d, not %s (tier %d)." % [
					id_text, definition.tier_level, definition.tier_level + 1,
					String(target_id), target_def.tier_level,
				])
			if target_def.model_key != definition.model_key:
				errors.append("%s tier upgrade %s must keep model_key '%s'." % [
					id_text, String(target_id), String(definition.model_key),
				])
			if target_def.footprint != definition.footprint:
				errors.append("%s tier upgrade %s must keep footprint %s." % [
					id_text, String(target_id), str(definition.footprint),
				])
			if not _trains_extend(definition.trains, target_def.trains):
				errors.append("%s tier upgrade %s must retain all lower-tier trains and add new ones." % [
					id_text, String(target_id),
				])
	return errors


static func _trains_extend(lower: Array[StringName], higher: Array[StringName]) -> bool:
	if higher.size() <= lower.size():
		return false
	for index: int in range(lower.size()):
		if higher[index] != lower[index]:
			return false
	return true


## Building ids in the same in-place upgrade lineage as [param building_id]:
## itself plus every ancestor and descendant connected through any upgrade
## option ([member BuildingDefinition.upgrades_to] and [member
## BuildingDefinition.upgrade_options]) whose target is upgrade-only. Used so
## an upgraded/converted building keeps satisfying requirements phrased against
## its source (e.g. Forgehold still counts as a Blacksmith for age/tech checks).
## Edges into directly buildable targets (Stone Wall -> Watchtower) are not
## lineage: a standalone Watchtower never counts as a Stone Wall.
static func get_building_family_ids(building_id: StringName, definitions: Dictionary = {}) -> Array[StringName]:
	var use_cache: bool = definitions.is_empty()
	if use_cache and _building_family_cache.has(building_id):
		return _building_family_cache[building_id] as Array[StringName]
	var buildings: Dictionary = definitions if not definitions.is_empty() else get_building_definitions()
	var family: Array[StringName] = []
	if not buildings.has(building_id):
		return family
	var cached_family: Array[StringName] = _compute_building_family_ids(building_id, buildings)
	if use_cache and not cached_family.is_empty():
		_building_family_cache[building_id] = cached_family
	return cached_family


static func _compute_building_family_ids(
	building_id: StringName, buildings: Dictionary
) -> Array[StringName]:
	var children: Dictionary = {}
	var parents: Dictionary = {}
	for raw_id: Variant in buildings.keys():
		var definition: BuildingDefinition = buildings[raw_id] as BuildingDefinition
		if definition == null:
			continue
		for target_id: StringName in definition.get_upgrade_target_ids():
			var target_def: BuildingDefinition = buildings.get(target_id) as BuildingDefinition
			if target_def == null or target_def.buildable:
				continue
			(children.get_or_add(definition.building_id, [] as Array[StringName]) as Array[StringName]).append(target_id)
			(parents.get_or_add(target_id, [] as Array[StringName]) as Array[StringName]).append(definition.building_id)
	var family: Array[StringName] = [building_id]
	_append_lineage(building_id, parents, family)
	_append_lineage(building_id, children, family)
	return family


static func _append_lineage(start_id: StringName, edges: Dictionary, family: Array[StringName]) -> void:
	var queue: Array[StringName] = [start_id]
	var visited: Dictionary = {start_id: true}
	while not queue.is_empty():
		var current: StringName = queue.pop_front()
		for next_id: StringName in edges.get(current, [] as Array[StringName]) as Array[StringName]:
			if visited.has(next_id):
				continue
			visited[next_id] = true
			queue.append(next_id)
			if not family.has(next_id):
				family.append(next_id)


static func validate_building_tree() -> PackedStringArray:
	var definitions: Dictionary = get_building_definitions()
	var errors: PackedStringArray = get_building_upgrade_errors(definitions)
	errors.append_array(get_building_prerequisite_errors(definitions))
	errors.append_array(get_building_tier_errors(definitions))
	return errors


static func _age_order_of(definitions: Dictionary, age_id: StringName) -> int:
	var definition: AgeDefinition = definitions.get(age_id) as AgeDefinition
	if definition == null:
		return 0
	return definition.order


## Validates the age graph and cumulative unlock coverage. Empty arguments fall
## back to the loaded registry definitions. Checks: definition validity, key/id
## agreement, unique ids, contiguous orders 1..N, zero cost + no requirements
## for the first age, required buildings exist and are buildable, unlocked ids
## exist, and every unit/building/technology is unlocked by exactly one age.
static func get_age_validation_errors(
	age_definitions: Dictionary = {},
	unit_definitions: Dictionary = {},
	building_definitions: Dictionary = {},
	technology_definitions: Dictionary = {}
) -> PackedStringArray:
	var ages: Dictionary = age_definitions if not age_definitions.is_empty() else get_age_definitions()
	var units: Dictionary = unit_definitions if not unit_definitions.is_empty() else get_unit_definitions()
	var buildings: Dictionary = building_definitions if not building_definitions.is_empty() else get_building_definitions()
	var technologies: Dictionary = technology_definitions if not technology_definitions.is_empty() else get_technology_definitions()
	var errors: PackedStringArray = PackedStringArray()
	if ages.is_empty():
		errors.append("no age definitions are configured.")
		return errors

	var seen_ids: Dictionary = {}
	var order_to_id: Dictionary = {}
	var ordered: Array[AgeDefinition] = []
	for raw_key: Variant in ages.keys():
		var key_type: int = typeof(raw_key)
		var key_text: String = str(raw_key)
		var raw_definition: Variant = ages[raw_key]
		if not (raw_definition is AgeDefinition):
			errors.append("age '%s' is not an AgeDefinition." % key_text)
			continue
		var definition: AgeDefinition = raw_definition as AgeDefinition
		var id_text: String = String(definition.age_id)
		if String(definition.age_id).strip_edges().is_empty():
			errors.append("age '%s' has an empty age_id." % key_text)
		if (key_type == TYPE_STRING or key_type == TYPE_STRING_NAME) and String(raw_key) != id_text:
			errors.append("age key '%s' does not match age_id '%s'." % [key_text, id_text])
		if seen_ids.has(definition.age_id):
			errors.append("duplicate age id '%s'." % id_text)
		seen_ids[definition.age_id] = true
		for message: String in definition.validate():
			errors.append("age '%s': %s" % [id_text, message])
		if order_to_id.has(definition.order):
			errors.append("age '%s' shares order %d with '%s'." % [
				id_text, definition.order, String(order_to_id[definition.order]),
			])
		else:
			order_to_id[definition.order] = definition.age_id
		ordered.append(definition)

	# Insertion sort by order keeps input order for ties (already flagged above).
	for index: int in range(1, ordered.size()):
		var cursor: int = index
		while cursor > 0 and ordered[cursor].order < ordered[cursor - 1].order:
			var swap: AgeDefinition = ordered[cursor - 1]
			ordered[cursor - 1] = ordered[cursor]
			ordered[cursor] = swap
			cursor -= 1

	for index: int in range(ordered.size()):
		var definition: AgeDefinition = ordered[index]
		var id_text: String = String(definition.age_id)
		if definition.order != index + 1:
			errors.append("age orders must be contiguous starting at 1; expected order %d for '%s' but found %d." % [
				index + 1, id_text, definition.order,
			])
		if index == 0:
			if definition.advance_wood_cost != 0 or definition.advance_stone_cost != 0 or definition.advance_gold_cost != 0:
				errors.append("first age '%s' must have zero advance cost." % id_text)
			if not definition.required_buildings.is_empty():
				errors.append("first age '%s' must not require completed buildings." % id_text)
		for raw_required: StringName in definition.required_buildings:
			if String(raw_required).strip_edges().is_empty():
				continue
			var required_def: BuildingDefinition = buildings.get(raw_required) as BuildingDefinition
			if required_def == null:
				errors.append("age '%s' requires unknown building '%s'." % [id_text, String(raw_required)])
			elif not required_def.buildable:
				errors.append("age '%s' requires upgrade-only building '%s'." % [id_text, String(raw_required)])

	var unlock_owner: Dictionary = {}
	for definition: AgeDefinition in ordered:
		var id_text: String = String(definition.age_id)
		_check_age_unlocks("unit", definition.unlocked_units, units, id_text, unlock_owner, errors)
		_check_age_unlocks("building", definition.unlocked_buildings, buildings, id_text, unlock_owner, errors)
		_check_age_unlocks("technology", definition.unlocked_technologies, technologies, id_text, unlock_owner, errors)
	for unit_id: StringName in units.keys():
		if not unlock_owner.has(unit_id) and NationRegistry.get_item_owner_nation(unit_id) == null:
			errors.append("unit '%s' is not unlocked by any age." % String(unit_id))
	for building_id: StringName in buildings.keys():
		if not unlock_owner.has(building_id) and NationRegistry.get_item_owner_nation(building_id) == null:
			errors.append("building '%s' is not unlocked by any age." % String(building_id))
	for tech_id: StringName in technologies.keys():
		if not unlock_owner.has(tech_id):
			errors.append("technology '%s' is not unlocked by any age." % String(tech_id))
	# Nation-unique items unlock through their owning nation's unlock age, never
	# through a shared age list; flag any nation item that leaked into one.
	for raw_item: Variant in unlock_owner.keys():
		var claimed_id: StringName = StringName(raw_item)
		if NationRegistry.get_item_owner_nation(claimed_id) != null:
			errors.append("nation item '%s' must not be unlocked by age '%s'." % [
				String(claimed_id), String(unlock_owner[raw_item]),
			])
	return errors


## Validates the technology graph including registry reference integrity:
## unlocked_units/unlocked_buildings/required_building must resolve against the
## loaded unit/building registries, prerequisites must exist, tiers must order
## and no prerequisite cycles may exist. Empty args fall back to the registry.
static func get_technology_validation_errors(
	technology_definitions: Dictionary = {},
	unit_definitions: Dictionary = {},
	building_definitions: Dictionary = {}
) -> PackedStringArray:
	var technologies: Dictionary = technology_definitions if not technology_definitions.is_empty() else get_technology_definitions()
	var units: Dictionary = unit_definitions if not unit_definitions.is_empty() else get_unit_definitions()
	var buildings: Dictionary = building_definitions if not building_definitions.is_empty() else get_building_definitions()
	var tree: TechnologyTree = TechnologyTree.new(technologies)
	return tree.validate_tree({"units": units, "buildings": buildings})


static func validate_technology_graph() -> PackedStringArray:
	return get_technology_validation_errors()


static func validate_ages() -> PackedStringArray:
	return get_age_validation_errors()


static func _check_age_unlocks(
	label: String,
	item_ids: Array[StringName],
	definitions: Dictionary,
	age_id_text: String,
	unlock_owner: Dictionary,
	errors: PackedStringArray
) -> void:
	for item_id: StringName in item_ids:
		if String(item_id).strip_edges().is_empty():
			continue
		if unlock_owner.has(item_id):
			errors.append("%s '%s' is unlocked by both '%s' and '%s'." % [
				label, String(item_id), String(unlock_owner[item_id]), age_id_text,
			])
		else:
			unlock_owner[item_id] = age_id_text
		if not definitions.has(item_id):
			errors.append("age '%s' unlocks unknown %s '%s'." % [age_id_text, label, String(item_id)])


static func _load_all(paths: Dictionary, expected_class: String) -> Dictionary:
	var result: Dictionary = {}
	for id: StringName in paths.keys():
		var path: String = String(paths[id])
		var resource: Resource = null
		if ResourceLoader.exists(path):
			resource = load(path) as Resource
		if resource == null:
			push_error("SkirmishContentRegistry: missing %s at %s." % [expected_class, path])
			continue
		var errors: PackedStringArray = resource.call("validate") as PackedStringArray
		if not errors.is_empty():
			push_error("SkirmishContentRegistry: invalid %s at %s: %s" % [expected_class, path, "; ".join(errors)])
			continue
		var declared_id: StringName = _get_declared_id(resource, expected_class)
		if declared_id != id:
			push_error("SkirmishContentRegistry: id mismatch in %s (%s != %s)." % [path, String(declared_id), String(id)])
			continue
		result[id] = resource
	return result


static func _get_declared_id(resource: Resource, expected_class: String) -> StringName:
	match expected_class:
		"UnitDefinition":
			return StringName(resource.get("unit_id"))
		"BuildingDefinition":
			return StringName(resource.get("building_id"))
		"WorkerSpecializationDefinition":
			return StringName(resource.get("specialization_id"))
		"TechnologyDefinition":
			return StringName(resource.get("tech_id"))
		"AgeDefinition":
			return StringName(resource.get("age_id"))
	return &""
