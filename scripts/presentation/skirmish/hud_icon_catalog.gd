class_name HudIconCatalog
extends RefCounted
## Key registry, prefix taxonomy and deterministic lookup helpers for the
## procedural HUD icons. Pure data/rules: no [Image] or texture access.

const PREFIX_UNIT: String = "unit."
const PREFIX_BUILDING: String = "building."
const PREFIX_ACTION: String = "action."
const PREFIX_ABILITY: String = "ability."
const PREFIX_RESOURCE: String = "resource."
const PREFIX_SPECIALIZATION: String = "specialization."
const PREFIX_WORKER: String = "worker."
const PREFIX_AGE: String = "age."
const PREFIX_TECH: String = "tech."
const PREFIX_STANCE: String = "stance."

const CATEGORY_UNIT: StringName = &"unit"
const CATEGORY_BUILDING: StringName = &"building"
const CATEGORY_ACTION: StringName = &"action"
const CATEGORY_RESOURCE: StringName = &"resource"
const CATEGORY_SPECIALIZATION: StringName = &"specialization"
const CATEGORY_WORKER: StringName = &"worker"
const CATEGORY_AGE: StringName = &"age"
const CATEGORY_TECH: StringName = &"tech"
const CATEGORY_STANCE: StringName = &"stance"
const CATEGORY_GENERIC: StringName = &"generic"


## Every authored content/action key with a dedicated procedural glyph.
## `tech.*` keys are always known (deterministic per-key emblem).
const KNOWN_KEYS: Array[StringName] = [
	# Units (land roster).
	&"unit.worker", &"unit.militia", &"unit.swordsman", &"unit.spearman",
	&"unit.halberdier", &"unit.berserker", &"unit.archer", &"unit.crossbowman",
	&"unit.skirmisher", &"unit.longbowman", &"unit.healer", &"unit.banner_bearer",
	&"unit.scout", &"unit.lancer", &"unit.cavalry", &"unit.war_hound",
	&"unit.catapult", &"unit.ballista", &"unit.man_at_arms",
	&"unit.rogue", &"unit.mercenary", &"unit.slinger", &"unit.horse_archer",
	&"unit.pikeman", &"unit.marksman", &"unit.knight", &"unit.royal_guard",
	&"unit.battle_mage", &"unit.alchemist", &"unit.trebuchet",
	&"unit.battering_ram", &"unit.fire_thrower", &"unit.paladin", &"unit.champion",
	# Naval units.
	&"unit.fishing_boat", &"unit.war_galley", &"unit.ram_ship",
	&"unit.fire_ship", &"unit.flagship",
	# Buildings.
	&"building.town_center", &"building.campfire", &"building.house", &"building.resource_camp", &"building.barracks",
	&"building.archery_range", &"building.stable", &"building.workshop",
	&"building.watchtower", &"building.guard_tower", &"building.ballista_tower",
	&"building.blacksmith", &"building.healing_shrine", &"building.wooden_wall",
	&"building.stone_wall", &"building.reinforced_wall",
	&"building.market", &"building.tavern", &"building.siege_foundry",
	&"building.command_post", &"building.university", &"building.grand_bastion",
	&"building.castle", &"building.grand_castle",
	&"building.dock", &"building.wooden_bridge", &"building.ditch",
	# Resources.
	&"resource.wood", &"resource.stone", &"resource.gold", &"resource.food",
	&"resource.population", &"resource.berry", &"resource.sheep",
	&"resource.deer", &"resource.boar", &"resource.fish",
	# Actions.
	&"action.build", &"action.train", &"action.drill", &"action.specialize",
	&"action.focus", &"action.stop", &"action.research", &"action.upgrade",
	&"action.upgrade_gate", &"action.upgrade_tower", &"action.recall_hero", &"action.hero",
	&"action.plant", &"action.demolish", &"action.carry_sheep", &"action.repair",
	&"action.worker_menu",
	# Hero skills (HeroSkillRules ids).
	&"ability.warhorse", &"ability.mend_allies", &"ability.call_retinue",
	&"ability.dawn_benediction", &"ability.sandstorm", &"ability.iron_oath",
	&"ability.hawkeye_volley",
	&"action.hud_toggle", &"action.log", &"action.help", &"action.prev",
	&"action.next", &"action.close", &"action.lock", &"action.chat", &"action.menu",
	# Worker specializations and stances.
	&"specialization.worker.farmer", &"specialization.worker.miner",
	&"specialization.worker.builder", &"specialization.worker.lumberjack",
	&"specialization.worker.fisherman", &"specialization.worker.trader",
	&"specialization.worker.scholar",
	&"stance.aggressive", &"stance.defend", &"stance.patrol",
	# Ages, worker role ids and progression (see data/ages, data/worker_specializations).
	&"age.outpost", &"age.feudal", &"age.castle", &"age.imperial",
	&"worker.farmer", &"worker.miner", &"worker.builder",
	&"worker.lumberjack", &"worker.fisherman", &"worker.trader", &"worker.scholar",
	# Roster expansion wave 2 (units and buildings landed with ages/techs).
	&"unit.hunter", &"unit.axeman", &"unit.outrider", &"unit.foot_knight",
	&"unit.templar", &"unit.cataphract", &"unit.monk", &"unit.war_priest",
	&"unit.scorpion", &"unit.bombard", &"unit.assassin", &"unit.archmage",
	&"unit.dragoon", &"unit.legionnaire", &"unit.warlord",
	&"building.farm", &"building.mill", &"building.hunting_lodge",
	&"building.grand_armory", &"building.monastery", &"building.bazaar",
	&"building.great_wall", &"building.shipyard",
	# Roster expansion wave 3 (naval line, nation rosters and nation buildings).
	&"unit.priest", &"unit.scout_skiff", &"unit.merchant_cog",
	&"unit.ballista_galley", &"unit.turtle_ship", &"unit.bombard_galleon",
	&"unit.transport_ship",
	&"unit.dawnblade", &"unit.luminarch", &"unit.ironbreaker",
	&"unit.runebreaker", &"unit.thornstalker", &"unit.stagrider",
	&"unit.dune_lancer", &"unit.sandcaller",
	&"building.field", &"building.dawnspire_sanctum", &"building.forgehold",
	&"building.wardengrove_lodge", &"building.caravanserai",
	# Building tier variants and wall gates.
	&"building.barracks_veteran", &"building.barracks_elite",
	&"building.archery_range_veteran", &"building.archery_range_elite",
	&"building.stable_veteran", &"building.stable_elite",
	&"building.stone_gate",
	&"building.reinforced_gate", &"building.great_gate",
]

## Worker-menu glyphs that must stay crisp 2D pictograms: they never resolve to
## a 3D prop thumbnail (a generic emblem or a look-alike worker model would hide
## their meaning). `specialization.*` keys are always glyph-only too.
const GLYPH_ONLY_KEYS: Array[StringName] = [
	&"action.plant", &"action.demolish", &"action.carry_sheep", &"action.repair",
	&"action.worker_menu", &"action.drill",
]

const TECH_ORDER: Array[String] = [
	"tech.agriculture", "tech.bronze_weapons", "tech.fletching", "tech.husbandry",
	"tech.masonry", "tech.toolmaking", "tech.iron_weapons", "tech.bodkin_arrow",
	"tech.scale_armor", "tech.conscription", "tech.castle_engineering", "tech.veteran_arms",
	"tech.volley_tactics", "tech.imperial_guard", "tech.imperial_logistics", "tech.chain_mail",
	"tech.hunting_tactics", "tech.arms_mastery", "tech.engineering_corps", "tech.imperial_administration",
]

static var _known_key_set: Dictionary = {}
static var _tech_index: Dictionary = {}


static func is_known_key(key: StringName) -> bool:
	var text: String = String(key)
	if _has_suffix(text, PREFIX_TECH) or _has_suffix(text, PREFIX_AGE) or _has_suffix(text, PREFIX_WORKER):
		return true
	return _known_keys().has(key)


## True when [param key] must always render as its 2D procedural glyph.
static func is_glyph_only(key: StringName) -> bool:
	return GLYPH_ONLY_KEYS.has(key) or String(key).begins_with(PREFIX_SPECIALIZATION)


## Classifies [param key] by its stable prefix so the renderer dispatches once
## instead of re-testing prefix strings in every lookup.
static func category_for(key: String) -> StringName:
	if key.begins_with(PREFIX_UNIT):
		return CATEGORY_UNIT
	if key.begins_with(PREFIX_BUILDING):
		return CATEGORY_BUILDING
	if key.begins_with(PREFIX_ACTION) or key.begins_with(PREFIX_ABILITY):
		return CATEGORY_ACTION
	if key.begins_with(PREFIX_RESOURCE):
		return CATEGORY_RESOURCE
	if key.begins_with(PREFIX_SPECIALIZATION):
		return CATEGORY_SPECIALIZATION
	if key.begins_with(PREFIX_WORKER):
		return CATEGORY_WORKER
	if key.begins_with(PREFIX_AGE):
		return CATEGORY_AGE
	if key.begins_with(PREFIX_TECH):
		return CATEGORY_TECH
	if key.begins_with(PREFIX_STANCE):
		return CATEGORY_STANCE
	return CATEGORY_GENERIC


## Deterministic per-tech emblem variant: authored index for known techs, or a
## stable hash-derived fallback for future/unknown tech ids.
static func tech_variant(key: String) -> int:
	var index: Variant = _tech_indices().get(key)
	if index != null:
		return int(index)
	return absi(key.hash())


static func _has_suffix(text: String, prefix: String) -> bool:
	return text.begins_with(prefix) and text.length() > prefix.length()


static func _known_keys() -> Dictionary:
	if _known_key_set.is_empty():
		for key: StringName in KNOWN_KEYS:
			_known_key_set[key] = true
	return _known_key_set


static func _tech_indices() -> Dictionary:
	if _tech_index.is_empty():
		for index: int in range(TECH_ORDER.size()):
			_tech_index[TECH_ORDER[index]] = index
	return _tech_index
