class_name InspectCharacterGuide
extends RefCounted
## Standalone, data-driven guide sections for unit and hero inspect pages.
##
## Adds explanatory sections: what command tiles and actions the character can
## use, where it is trained, how to counter it, and how to upgrade it. Every
## number comes from live definitions and registries; missing data is guarded.
## Returned sections keep the [InspectContentBuilder] shape
## `{id, title, rows: [{label, value, detail, cost}], note}` plus optional
## `chips` (short tile names) and per-row `tone` hints.

const SKILL_KEY_ACTIONS: Array[StringName] = [
	&"hero_skill_mount", &"hero_skill_mend", &"hero_skill_retinue", &"hero_skill_nation",
]
const SECTION_ACTIONS: String = "guide_actions"
const SECTION_TRAINING: String = "guide_training"
const SECTION_COUNTERS: String = "guide_counters"
const SECTION_COUNTER_TIPS: String = "guide_counter_tips"
const SECTION_UPGRADES: String = "guide_upgrades"
const TOP_COUNTER_COUNT: int = 5
const MAX_TAG_COUNTER_NAMES: int = 6


# --- Public API ---------------------------------------------------------------

## Guide sections for a unit inspect page, appended after the core sections.
static func build_unit_guide_sections(
	unit_id: StringName, definition: UnitDefinition, target: Dictionary = {}
) -> Array[Dictionary]:
	var resolved: UnitDefinition = definition
	if resolved == null:
		resolved = SkirmishContentRegistry.get_unit_definition(unit_id)
	if resolved == null:
		return []
	var resolved_id: StringName = unit_id if unit_id != &"" else resolved.unit_id
	var sections: Array[Dictionary] = []
	sections.append(_unit_actions_section(resolved_id, resolved, target))
	sections.append(_unit_training_section(resolved_id, resolved, target))
	sections.append(_counter_units_section(resolved_id, resolved, false))
	sections.append(_counter_tips_section(resolved_id, resolved, false, null))
	sections.append(InspectGuideFormat.build_unit_upgrades_section(resolved_id, resolved))
	return sections


## Guide sections for a hero inspect page, appended after the core sections.
static func build_hero_guide_sections(
	hero_id: StringName, definition: HeroDefinition, target: Dictionary = {}
) -> Array[Dictionary]:
	var resolved: HeroDefinition = definition
	if resolved == null:
		resolved = NationHeroCatalog.get_hero_definition(hero_id)
	if resolved == null:
		return []
	var resolved_id: StringName = hero_id if hero_id != &"" else resolved.hero_id
	var hero_view: UnitDefinition = SkirmishHeroRules.build_unit_definition(resolved)
	if hero_view == null:
		return []
	if not resolved.tags.is_empty():
		hero_view.tags = resolved.tags.duplicate()
	var sections: Array[Dictionary] = []
	sections.append(_hero_actions_section(resolved_id, resolved))
	sections.append(_counter_units_section(resolved_id, hero_view, true))
	sections.append(_counter_tips_section(resolved_id, hero_view, true, resolved))
	sections.append(InspectGuideFormat.build_hero_upgrades_section(resolved_id, resolved, hero_view))
	return sections


# --- Unit command tiles & actions ---------------------------------------------

static func _unit_actions_section(
	unit_id: StringName, definition: UnitDefinition, target: Dictionary
) -> Dictionary:
	var rows: Array[Dictionary] = []
	var chips: Array[String] = []
	if definition.role == &"worker":
		_append_worker_actions(rows, chips, definition)
	else:
		_append_military_actions(rows, chips, definition)
	var note: String = "Tiles and actions come from live command-menu rules. Right-click any command tile for its own full details."
	return InspectGuideFormat.section(SECTION_ACTIONS, "COMMAND TILES & ACTIONS", rows, note, chips)


static func _append_worker_actions(
	rows: Array[Dictionary], chips: Array[String], definition: UnitDefinition
) -> void:
	var carry_key: String = InspectGuideFormat.action_key(&"carry_sheep", "C")
	var stop_key: String = InspectGuideFormat.action_key(&"stop", "X")
	if definition.is_naval():
		rows.append(InspectGuideFormat.row(
			"Ship orders", "Move · Stop", "Right-click water to move; press %s to stop. Fishing Boats cannot construct, fight or specialize." % stop_key
		))
		rows.append(InspectGuideFormat.row(
			"Gather: fish", "Right-click a fish shoal",
			"Carries up to %d fish and delivers to a completed Dock. Only Fishing Boats can harvest fish." % definition.carry_capacity
		))
		rows.append(InspectGuideFormat.row(
			"Auto-attack", "Never (worker hull)", "Fishing Boats have no weapon and never auto-attack."
		))
		rows.append(InspectGuideFormat.row("Unload / drop-off", "Dock", "A completed Dock is the only food drop-off for Fishing Boats."))
		for chip: String in ["Move", "Stop", "Gather Fish", "Deliver to Dock"]:
			chips.append(chip)
		return
	rows.append(InspectGuideFormat.row(
		"Worker tabs", "Build · Worker",
		"Selecting this Worker opens the Build tab (building placement tiles) and the Worker tab (specialization and drill tiles)."
	))
	rows.append(InspectGuideFormat.row(
		"Gather: wood", "Trees, wood stacks, log piles",
		"Right-click a resource node to gather. Delivers to a completed Town Center or Resource Camp. Carry capacity %d · gather rate %s /s."
		% [definition.carry_capacity, InspectGuideFormat.fmt(definition.gather_rate)]
	))
	rows.append(InspectGuideFormat.row(
		"Gather: stone & gold", "Stone node, gold node",
		"Right-click a stone or gold node; delivers to a completed Town Center or Resource Camp."
	))
	rows.append(InspectGuideFormat.row(
		"Gather: food", "Berries, sheep, deer, boar, carcasses, Fields",
		"Delivers food to a completed Town Center, Resource Camp or Hunting Lodge. Plain right-click on a live sheep slaughters it; a live boar fights back."
	))
	rows.append(InspectGuideFormat.row(
		"Work Field", "Right-click an own ready Field",
		"Tends a completed Field until depleted. A depleted Field replants itself for wood after its renew timer once paid."
	))
	rows.append(InspectGuideFormat.row(
		"Carry sheep", "Press %s (or the Worker tab tile), then left-click a live sheep" % carry_key,
		"Picks up the sheep and carries it at reduced speed; move the Worker and it sets the sheep down on arrival. Stop or any other order drops it. Sheep themselves cannot be ordered."
	))
	rows.append(InspectGuideFormat.row(
		"Help build", "Right-click an own unfinished foundation",
		"Workers add build power to construction. Finished buildings cannot be repaired. Build power %s."
		% InspectGuideFormat.fmt(definition.build_power)
	))
	rows.append(InspectGuideFormat.row(
		"Move · Attack · Stop", "Right-click ground · Right-click enemy · %s" % stop_key,
		"Workers never auto-attack; an explicit right-click attack deals %s %s damage."
		% [InspectGuideFormat.fmt(definition.attack_damage), String(definition.damage_type).capitalize()]
	))
	var spec_names: Array[String] = []
	for raw_id: Variant in SkirmishContentRegistry.get_worker_specialization_ids():
		var spec: WorkerSpecializationDefinition = SkirmishContentRegistry.get_worker_specialization_definition(raw_id as StringName)
		if spec != null:
			spec_names.append(spec.display_name)
	rows.append(InspectGuideFormat.row(
		"Specialize tiles", InspectGuideFormat.text_or(", ".join(spec_names), "None"),
		"Worker tab: each tile specializes this Worker once, instantly and permanently. Fees, bonuses and drawbacks are listed under How to Upgrade & Improve."
	))
	rows.append(InspectGuideFormat.row(
		"Drill tiles", "Worker tab: drill at a completed military building",
		"Each drill tile converts this Worker into a soldier the host building trains: costs %d%% of the unit price (rounded up) and takes %d%% of its train time."
		% [int(roundf(SkirmishWorld.DRILL_COST_MULTIPLIER * 100.0)), int(roundf(SkirmishWorld.DRILL_TIME_MULTIPLIER * 100.0))]
	))
	for chip: String in ["Build", "Worker", "Specialize", "Drill"]:
		chips.append(chip)
	var building_rows: Array[Dictionary] = []
	for building_id: StringName in _sorted_buildable_building_ids():
		var building: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		if building == null:
			continue
		var cost: Dictionary = building.get_cost()
		var detail_parts: Array[String] = []
		var prereq_text: String = InspectGuideFormat.prerequisite_text(building)
		if prereq_text != "No prerequisites":
			detail_parts.append(prereq_text)
		if not building.role_summary.strip_edges().is_empty():
			detail_parts.append(building.role_summary.strip_edges())
		var owner: String = InspectContentFormat.owner_nation_name(building_id)
		if owner != "Shared":
			detail_parts.append("Unique to %s" % owner)
		building_rows.append(InspectGuideFormat.row(
			building.display_name,
			"Build tile · %s · %s" % [InspectGuideFormat.cost_text(cost), InspectContentFormat.unlock_age_text(building_id)],
			" · ".join(detail_parts), cost
		))
		chips.append(building.display_name)
	for row: Dictionary in building_rows:
		rows.append(row)


static func _append_military_actions(
	rows: Array[Dictionary], chips: Array[String], definition: UnitDefinition
) -> void:
	var stop_key: String = InspectGuideFormat.action_key(&"stop", "X")
	var attack_move_key: String = InspectGuideFormat.action_key(&"attack_move", "R")
	var patrol_key: String = InspectGuideFormat.action_key(&"patrol", "P")
	var queue_key: String = InspectGuideFormat.action_key(&"queue_order", "Shift")
	if definition.attack_damage <= 0.0:
		var unarmed_note: String = "This hull has no weapon and cannot attack."
		if definition.is_transport() or definition.tags.has(&"transport"):
			unarmed_note = "This transport is unarmed and non-siege: it cannot attack or break fortifications; it ferries land non-siege units."
		rows.append(InspectGuideFormat.row(
			"Unit orders", "Move · Patrol · Queue · Stop",
			"Right-click water to move; %s patrol, hold %s while ordering to queue, press %s to stop and clear the queue. %s"
			% [patrol_key, queue_key, stop_key, unarmed_note]
		))
		chips.append("Patrol")
		chips.append("Queue")
	else:
		rows.append(InspectGuideFormat.row(
			"Unit orders", "Move · Attack · Attack-move · Patrol · Queue · Stop",
			"Right-click ground to move, right-click an enemy to attack; %s attack-move, %s patrol (left-click ground, right-click/Esc cancels), hold %s to queue orders, press %s to stop and clear the queue."
			% [attack_move_key, patrol_key, queue_key, stop_key]
		))
		chips.append("Attack-move")
		chips.append("Patrol")
		chips.append("Queue")
	var auto_text: String = "On (match option)"
	var auto_detail: String = "Engages visible enemies within %s m vision and chases up to %sx vision before returning home." % [
		InspectGuideFormat.fmt(definition.vision_range), InspectGuideFormat.fmt(AutoAttackRules.LEASH_MULTIPLIER),
	]
	if definition.role == &"worker" or definition.attack_damage <= 0.0:
		auto_text = "Never"
		auto_detail = "This unit has no usable weapon for auto-attack."
	rows.append(InspectGuideFormat.row("Auto-attack", auto_text, auto_detail))
	var current_formation_label: String = InspectGuideFormat.formation_label(definition.preferred_formation)
	rows.append(InspectGuideFormat.row(
		"Preferred formation", current_formation_label,
		"Default formation used by multi-unit move, attack-move and patrol orders. Select several own units and open the HUD Orders tab to switch between Line, Column, Wedge and Loose; the formation tile updates the group's preference before issuing orders."
	))
	var bonus_text: String = _bonus_tag_text(definition)
	if bonus_text.is_empty():
		rows.append(InspectGuideFormat.row("Bonus targets", "None", "No tag bonus damage; this unit relies on its damage type against armor."))
	else:
		rows.append(InspectGuideFormat.row("Bonus targets", bonus_text, "Outgoing damage multiplier against defenders carrying these tags."))
	var ability_rows: Array[Dictionary] = []
	for ability_id: StringName in definition.ability_ids:
		var ability: AbilityDefinition = InspectContentFormat.load_ability(ability_id)
		if ability == null:
			continue
		ability_rows.append(InspectGuideFormat.row(
			ability.display_name, InspectGuideFormat.ability_summary(ability), ability.description
		))
	for ability_row: Dictionary in ability_rows:
		rows.append(ability_row)
	var has_special: bool = not ability_rows.is_empty() or definition.can_convert \
		or definition.trade_gold_per_second > 0.0 or definition.transport_capacity > 0 \
		or (definition.is_naval() and definition.gather_rate > 0.0)
	if definition.can_convert:
		rows.append(InspectGuideFormat.row(
			"Convert (right-click enemy unit)",
			"%s m range · %s s channel · %s s cooldown · %s s control" % [
				InspectGuideFormat.fmt(definition.conversion_range),
				InspectGuideFormat.fmt(definition.conversion_channel_seconds),
				InspectGuideFormat.fmt(definition.conversion_cooldown_seconds),
				InspectGuideFormat.fmt(definition.conversion_duration_seconds),
			],
			"Right-click an enemy land, non-worker, non-Priest unit with this Priest selected. An interrupted channel recovers for %s s; converted units revert when control expires."
			% InspectGuideFormat.fmt(definition.conversion_interrupt_cooldown_seconds)
		))
		chips.append("Convert")
		has_special = true
	if definition.trade_gold_per_second > 0.0:
		rows.append(InspectGuideFormat.row(
			"Trade income", "+%s gold /s while alive" % InspectGuideFormat.fmt(definition.trade_gold_per_second),
			"Passive gold income for every living Merchant Cog, paid only while its owner has a completed Market, Bazaar or Caravanserai; no trade route order is needed. " + PassiveIncomeRules.describe_condition(definition.trade_income_condition)
		))
		chips.append("Trade Income")
		has_special = true
	if definition.transport_capacity > 0 or definition.tags.has(&"transport"):
		var progression: Dictionary = InspectGuideFormat.transport_capacity_progression(definition)
		var upgrade_names: Array[String] = []
		var bonus_pairs: Array[Dictionary] = []
		for raw_tech_id: Variant in SkirmishContentRegistry.get_technology_ids():
			var tech: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(raw_tech_id as StringName)
			if tech != null and tech.transport_capacity_bonus > 0:
				bonus_pairs.append({"bonus": tech.transport_capacity_bonus, "name": tech.display_name})
		bonus_pairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["bonus"]) < int(b["bonus"]))
		for pair: Dictionary in bonus_pairs:
			upgrade_names.append(str(pair["name"]))
		rows.append(InspectGuideFormat.row(
			"Cargo & embark", "%d land units base (up to %d with upgrades)" % [int(progression["base"]), int(progression["max"])],
			InspectGuideFormat.transport_capacity_detail(definition, upgrade_names)
		))
		rows.append(InspectGuideFormat.row(
			"Landing", "Shore, Dock or ford",
			"Landing unloads the next embarked passenger with its saved health at a valid shore, own Dock or ford; an empty transport stays afloat and cannot unload."
		))
		chips.append("Embark")
		chips.append("Land")
		has_special = true
	if definition.is_naval() and definition.gather_rate > 0.0:
		rows.append(InspectGuideFormat.row(
			"Gather: fish", "Right-click a fish shoal",
			"Carries up to %d fish and delivers to a completed Dock." % definition.carry_capacity
		))
		chips.append("Gather Fish")
		has_special = true
	if not has_special:
		rows.append(InspectGuideFormat.row(
			"Special abilities", "None",
			"No active or aura ability is attached to this unit in data; it fights with its basic attack and orders."
		))
	chips.append("Move")
	if definition.attack_damage > 0.0:
		chips.append("Attack")
	chips.append("Stop")


static func _bonus_tag_text(definition: UnitDefinition) -> String:
	var parts: Array[String] = []
	for raw_tag: Variant in definition.bonus_damage_by_tag.keys():
		var tag: String = str(raw_tag)
		var multiplier: float = float(definition.bonus_damage_by_tag[raw_tag])
		if is_equal_approx(multiplier, 1.0):
			continue
		parts.append("%s ×%s" % [InspectGuideFormat.humanize_tag(tag), InspectGuideFormat.fmt(multiplier)])
	parts.sort()
	return ", ".join(parts)


static func _sorted_buildable_building_ids() -> Array[StringName]:
	var ids: Array[StringName] = SkirmishContentRegistry.get_buildable_building_ids()
	var order_index: Dictionary = {}
	for index: int in range(ids.size()):
		order_index[ids[index]] = index
	ids.sort_custom(func(a: StringName, b: StringName) -> bool:
		var age_a: int = InspectGuideFormat.age_order_for_item(a)
		var age_b: int = InspectGuideFormat.age_order_for_item(b)
		if age_a != age_b:
			return age_a < age_b
		return int(order_index.get(a, 0)) < int(order_index.get(b, 0))
	)
	return ids


# --- Training / how to get it -------------------------------------------------

static func _unit_training_section(
	unit_id: StringName, definition: UnitDefinition, target: Dictionary
) -> Dictionary:
	var rows: Array[Dictionary] = []
	var cost: Dictionary = InspectContentFormat.effective_cost(target, definition.get_cost())
	rows.append(InspectGuideFormat.row(
		"Cost", InspectGuideFormat.cost_text(cost),
		"Effective price for this match (nation Worker mix when provided)." if definition.is_worker() else "Paid once when the Train tile is clicked.",
		cost
	))
	rows.append(InspectGuideFormat.row(
		"Train time", "%s s" % InspectGuideFormat.fmt(definition.train_time_seconds),
		"Scaled by train time technologies and age perks (for example Conscription -20%)."
	))
	rows.append(InspectGuideFormat.row(
		"Population", str(definition.population_cost),
		"Population is reserved when training starts; Town Centers, Houses and ages raise the cap."
	))
	var hosts: Array[StringName] = _train_host_ids(unit_id)
	var host_names: Array[String] = []
	for host_id: StringName in hosts:
		host_names.append(InspectGuideFormat.building_name(host_id))
	rows.append(InspectGuideFormat.row(
		"Trained at", InspectGuideFormat.text_or(", ".join(host_names), "Not trained in buildings"),
		"Open the host building and use its Train tab. Right-click the unit tile there to reopen this page."
	))
	var unlock_age: String = InspectContentFormat.unlock_age_text(unit_id)
	var owner_nation: String = InspectContentFormat.owner_nation_name(unit_id)
	var nation_detail: String = "Shared unit available to every nation."
	if owner_nation != "Shared":
		nation_detail = "Nation-unique unit: only %s can build its host and train it." % owner_nation
	rows.append(InspectGuideFormat.row("Age & nation", "%s · %s" % [unlock_age, owner_nation], nation_detail))
	for host_id: StringName in hosts:
		var host: BuildingDefinition = SkirmishContentRegistry.get_building_definition(host_id)
		if host == null:
			continue
		var host_value: String = "Build %s · %s s · %s" % [
			InspectGuideFormat.cost_text(host.get_cost()), InspectGuideFormat.fmt(host.build_time_seconds),
			InspectContentFormat.unlock_age_text(host_id),
		]
		if not host.buildable:
			var sources: String = _upgrade_source_text(host_id)
			host_value = "Upgrade from %s · %s s" % [
				InspectGuideFormat.text_or(sources, "lower tier"), InspectGuideFormat.fmt(host.build_time_seconds),
			]
		var host_detail: String = "%s. %s" % [
			InspectGuideFormat.prerequisite_text(host), InspectGuideFormat.text_or(host.role_summary, "Training structure."),
		]
		rows.append(InspectGuideFormat.row("Host: %s" % host.display_name, host_value, host_detail))
	if unit_id == &"unit.worker":
		rows.append(InspectGuideFormat.row(
			"Worker cost rule", InspectGuideFormat.cost_text(cost),
			"Nation-specific Worker cost uses only wood and food; Worker never costs stone or gold. Shown above with resource icons."
		))
	if not definition.is_worker() and not definition.is_naval() and not hosts.is_empty():
		rows.append(InspectGuideFormat.row(
			"Drill route", "Worker tab · drill tile at %s" % ", ".join(host_names),
			"Converts an existing Worker into this unit at a completed host: %d%% of the cost (rounded up), %d%% of train time; consumes the Worker and returns carried resources."
			% [int(roundf(SkirmishWorld.DRILL_COST_MULTIPLIER * 100.0)), int(roundf(SkirmishWorld.DRILL_TIME_MULTIPLIER * 100.0))]
		))
	var note: String = "Host buildings must be alive and completed; prerequisites and the unlocking age are checked by the server before any resources are spent."
	return InspectGuideFormat.section(SECTION_TRAINING, "HOW TO GET & TRAIN", rows, note)


static func _train_host_ids(unit_id: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	for building_id: StringName in SkirmishContentRegistry.get_building_ids():
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		if definition != null and definition.trains.has(unit_id):
			ids.append(building_id)
	return ids


static func _upgrade_source_text(building_id: StringName) -> String:
	var names: Array[String] = []
	for source_id: StringName in SkirmishContentRegistry.get_building_ids():
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(source_id)
		if definition != null and definition.get_upgrade_target_ids().has(building_id):
			names.append(InspectGuideFormat.building_name(source_id))
	return ", ".join(names)


# --- Hero command tiles & actions ---------------------------------------------

static func _hero_actions_section(hero_id: StringName, hero: HeroDefinition) -> Dictionary:
	var rows: Array[Dictionary] = []
	var chips: Array[String] = []
	var skill_ids: Array[StringName] = HeroSkillRules.get_skill_ids_for_hero(hero_id)
	var skill_names: Array[String] = []
	for skill_id: StringName in skill_ids:
		var ability: AbilityDefinition = InspectContentFormat.load_ability(skill_id)
		if ability != null:
			skill_names.append(ability.display_name)
	rows.append(InspectGuideFormat.row(
		"Selected hero · Hero tab", InspectGuideFormat.text_or(", ".join(skill_names), "No skill tiles"),
		"Select your hero to open the Hero tab. Each skill tile fires on left-click; the same four slots are bound to the hero skill keys while the hero is alive."
	))
	for slot: int in range(skill_ids.size()):
		var skill_id: StringName = skill_ids[slot]
		var ability: AbilityDefinition = InspectContentFormat.load_ability(skill_id)
		if ability == null:
			rows.append(InspectGuideFormat.row(
				InspectGuideFormat.humanize_tag(String(skill_id).trim_prefix("ability.")), "Definition unavailable", ""
			))
			continue
		var key_label: String = "Slot %d" % (slot + 1)
		if slot < SKILL_KEY_ACTIONS.size():
			key_label = InspectGuideFormat.action_key(SKILL_KEY_ACTIONS[slot], "Slot %d" % (slot + 1))
		var summary: String = InspectGuideFormat.ability_summary(ability)
		var target_text: String = _ability_target_text(ability)
		var value: String = "%s · %s" % [key_label, InspectGuideFormat.text_or(summary, _ability_kind_text(ability))]
		if not target_text.is_empty():
			value = "%s · %s" % [value, target_text]
		rows.append(InspectGuideFormat.row(
			ability.display_name, value, InspectGuideFormat.text_or(ability.description, "Hero skill granted by the hero kit."), {}, InspectGuideFormat.TONE_POSITIVE
		))
		chips.append(ability.display_name)
	var mount_text: String = _hero_mount_text(hero_id)
	rows.append(InspectGuideFormat.row(
		"Warhorse mount", mount_text,
		"Toggle the Warhorse skill tile or its hotkey to summon or dismiss the warhorse. Death clears the mount; the hero rides again only after toggling."
	))
	chips.append("Mount / Dismount")
	if hero.has_ranged_attack():
		rows.append(InspectGuideFormat.row(
			"Ranged attack", "%s %s damage · %s m range · %s s interval · %s" % [
				InspectGuideFormat.fmt(hero.ranged_damage), String(hero.ranged_damage_type).capitalize(),
				InspectGuideFormat.fmt(hero.ranged_range), InspectGuideFormat.fmt(hero.ranged_interval),
				String(hero.ranged_projectile_kind).capitalize(),
			],
			"Hero mode: hold %s to aim with the reticle and press %s to loose. Projectile speed %s m/s · %s degree aim cone · DPS %.1f."
			% [
				InspectGuideFormat.action_key(&"hero_ranged_aim", "RMB"),
				InspectGuideFormat.action_key(&"hero_attack", "LMB"),
				InspectGuideFormat.fmt(hero.ranged_projectile_speed), InspectGuideFormat.fmt(hero.ranged_aim_cone_degrees),
				hero.ranged_damage / hero.ranged_interval if hero.ranged_interval > 0.0 else 0.0,
			]
		))
		chips.append("Aimed Shot")
	else:
		rows.append(InspectGuideFormat.row(
			"Ranged attack", "Melee only",
			"Hero mode: press %s in reach to strike with the melee cone; close the distance with movement or Warhorse." % InspectGuideFormat.action_key(&"hero_attack", "LMB")
		))
	rows.append(InspectGuideFormat.row(
		"Hero mode (%s)" % InspectGuideFormat.action_key(&"toggle_hero_mode", "T"),
		"WASD move · %s sprint ×%s · Mouse look · %s aim · %s shoot / strike · %s exit" % [
			InspectGuideFormat.action_key(&"hero_sprint", "Shift"), InspectGuideFormat.fmt(SkirmishHeroRules.HERO_SPRINT_MULTIPLIER),
			InspectGuideFormat.action_key(&"hero_ranged_aim", "RMB"), InspectGuideFormat.action_key(&"hero_attack", "LMB"),
			InspectGuideFormat.action_key(&"toggle_hero_mode", "T"),
		],
		"Third-person camera replaces the RTS rig: edge pan and selection are suspended; hero death, pause or match end exits automatically. Press Esc to leave without opening the pause menu."
	))
	chips.append("Hero Mode")
	rows.append(InspectGuideFormat.row(
		"RTS orders", "Move · Attack · Attack-move · Patrol · Queue · Stop",
		"Heroes remain selectable RTS units: right-click ground or an enemy, %s attack-move, %s patrol, hold %s to queue orders, press %s to stop, and auto-attack engages visible enemies within %s m vision."
		% [
			InspectGuideFormat.action_key(&"attack_move", "R"), InspectGuideFormat.action_key(&"patrol", "P"),
			InspectGuideFormat.action_key(&"queue_order", "Shift"), InspectGuideFormat.action_key(&"stop", "X"),
			InspectGuideFormat.fmt(hero.vision_range),
		]
	))
	if hero.has_command_aura():
		rows.append(InspectGuideFormat.row(
			"Command aura (passive)", "Radius %s m · +%s morale · ×%s damage" % [
				InspectGuideFormat.fmt(hero.command_aura_radius), InspectGuideFormat.fmt(hero.command_aura_morale_bonus),
				InspectGuideFormat.fmt(hero.command_aura_damage_multiplier),
			],
			"Strengthens nearby allied units (not the hero itself). Ancient Crown raises the aura radius by 15%."
		))
	var recall_cost: Dictionary = hero.get_recall_cost()
	rows.append(InspectGuideFormat.row(
		"Completed Town Center · Hero tab", "Recall tile · %s" % InspectGuideFormat.cost_text(recall_cost),
		"Available only while the hero is fallen. The Town Center pays the cost atomically and returns the hero beside it with full health; level and XP persist.",
		recall_cost
	))
	chips.append("Recall Hero")
	var note: String = "Hero skills fire from the Hero tab or their key slots; right-click any skill tile to inspect the ability."
	return InspectGuideFormat.section(SECTION_ACTIONS, "COMMAND TILES & ACTIONS", rows, note, chips)


static func _hero_mount_text(hero_id: StringName) -> String:
	var warhorse: AbilityDefinition = InspectContentFormat.load_ability(HeroSkillRules.ABILITY_WARHORSE)
	var multiplier: float = HeroSkillRules.resolve_mount_multiplier(warhorse)
	var percent: int = int(roundf((multiplier - 1.0) * 100.0))
	var cooldown_text: String = ""
	if warhorse != null and warhorse.cooldown > 0.0:
		cooldown_text = " · %s s toggle cooldown" % InspectGuideFormat.fmt(warhorse.cooldown)
	var granted: bool = HeroSkillRules.get_skill_ids_for_hero(hero_id).has(HeroSkillRules.ABILITY_WARHORSE)
	var prefix: String = "Warhorse skill tile" if granted else "Universal mount skill"
	return "%s · +%d%% move speed while mounted%s" % [prefix, percent, cooldown_text]


static func _ability_kind_text(ability: AbilityDefinition) -> String:
	if ability == null:
		return "Skill"
	if HeroSkillRules.get_skill_kind(ability) == HeroSkillRules.SKILL_KIND_TOGGLE:
		return "Toggle"
	return String(ability.kind).capitalize()


static func _ability_target_text(ability: AbilityDefinition) -> String:
	if ability == null:
		return ""
	var parts: Array[String] = []
	var type_label: String = String(ability.target_type).capitalize()
	var filter_label: String = String(ability.target_filter).capitalize()
	if ability.target_type == &"area" and not filter_label.is_empty():
		parts.append("%s (%s)" % [type_label, filter_label.to_lower()])
	elif ability.target_type == &"self":
		parts.append("Self")
	else:
		parts.append("%s (%s)" % [type_label, filter_label.to_lower()])
	if ability.radius > 0.0:
		parts.append("%s m radius" % InspectGuideFormat.fmt(ability.radius))
	if ability.secondary_radius > 0.0:
		parts.append("%s m inner radius" % InspectGuideFormat.fmt(ability.secondary_radius))
	if ability.cast_range > 0.0:
		parts.append("%s m cast range" % InspectGuideFormat.fmt(ability.cast_range))
	return " · ".join(parts)


# --- Counter unit ranking -----------------------------------------------------

static func _is_naval_def(definition: Variant) -> bool:
	if definition == null:
		return false
	var raw: Variant = definition.get("movement_domain") if definition is Object else null
	if raw is StringName or raw is String:
		return StringName(str(raw)) == &"naval"
	return DamageMatrix.read_armor_type(definition) == &"" and false


static func _rank_counters(target_id: StringName, target_def: Variant) -> Array[Dictionary]:
	var ranked: Array[Dictionary] = []
	var target_naval: bool = _is_naval_def(target_def)
	var target_defs: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	for raw_id: Variant in target_defs.keys():
		var candidate_id: StringName = raw_id as StringName
		if candidate_id == target_id:
			continue
		var attacker: UnitDefinition = target_defs[raw_id] as UnitDefinition
		if attacker == null or attacker.attack_damage <= 0.0:
			continue
		if attacker.role == &"worker":
			continue
		if attacker.is_naval() != target_naval:
			continue
		var breakdown: Dictionary = CounterRules.get_counter_multiplier(attacker, target_def)
		var matrix: float = float(breakdown.get("matrix_multiplier", 1.0))
		var tag_bonus: float = float(breakdown.get("tag_multiplier", 1.0))
		var naval_bonus: float = 1.0
		if target_naval and attacker.damage_multiplier_vs_naval > 1.0:
			naval_bonus = attacker.damage_multiplier_vs_naval
		var total: float = matrix * tag_bonus * naval_bonus
		var base_dps: float = attacker.attack_damage / attacker.attack_interval if attacker.attack_interval > 0.0 else 0.0
		ranked.append({
			"definition": attacker,
			"id": candidate_id,
			"name": InspectGuideFormat.unit_name(candidate_id),
			"multiplier": total,
			"matrix": matrix,
			"tag_bonus": tag_bonus,
			"naval_bonus": naval_bonus,
			"damage_type": DamageMatrix.read_damage_type(attacker),
			"armor_type": DamageMatrix.read_armor_type(target_def),
			"base_dps": base_dps,
			"score": base_dps * total,
		})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var mult_a: float = float(a.get("multiplier", 1.0))
		var mult_b: float = float(b.get("multiplier", 1.0))
		if not is_equal_approx(mult_a, mult_b):
			return mult_a > mult_b
		var score_a: float = float(a.get("score", 0.0))
		var score_b: float = float(b.get("score", 0.0))
		if not is_equal_approx(score_a, score_b):
			return score_a > score_b
		return String(a.get("id", &"")) < String(b.get("id", &""))
	)
	return ranked


static func _vulnerable_tag_text(target_def: Variant) -> String:
	var entries: Array[Dictionary] = []
	for raw_id: Variant in SkirmishContentRegistry.get_unit_definitions().keys():
		var attacker: UnitDefinition = SkirmishContentRegistry.get_unit_definition(raw_id as StringName)
		if attacker == null:
			continue
		var matched: Array[StringName] = CounterRules.get_matched_tags(attacker, target_def)
		if matched.is_empty():
			continue
		var bonus: float = CounterRules.compute_tag_bonus(attacker, target_def)
		if bonus <= 1.0:
			continue
		var tags_text: String = ", ".join(_humanize_tags(matched))
		entries.append({
			"name": InspectGuideFormat.unit_name(attacker.unit_id),
			"multiplier": bonus,
			"text": "%s ×%s (%s)" % [InspectGuideFormat.unit_name(attacker.unit_id), InspectGuideFormat.fmt(bonus), tags_text],
			"id": String(attacker.unit_id),
		})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var mult_a: float = float(a.get("multiplier", 1.0))
		var mult_b: float = float(b.get("multiplier", 1.0))
		if not is_equal_approx(mult_a, mult_b):
			return mult_a > mult_b
		return String(a.get("id", "")) < String(b.get("id", ""))
	)
	var parts: Array[String] = []
	for index: int in range(mini(entries.size(), MAX_TAG_COUNTER_NAMES)):
		parts.append(str(entries[index].get("text", "")))
	if entries.size() > MAX_TAG_COUNTER_NAMES:
		parts.append("and %d more unit types" % (entries.size() - MAX_TAG_COUNTER_NAMES))
	return ", ".join(parts)


static func _humanize_tags(tags: Array[StringName]) -> Array[String]:
	var out: Array[String] = []
	for tag: StringName in tags:
		out.append(InspectGuideFormat.humanize_tag(String(tag)))
	return out


static func _armor_damage_text(armor_type: StringName) -> String:
	var parts: Array[String] = []
	for damage_type: StringName in DamageMatrix.DAMAGE_TYPES:
		var multiplier: float = DamageMatrix.get_multiplier(damage_type, armor_type)
		parts.append("%s ×%s" % [String(damage_type).capitalize(), InspectGuideFormat.fmt(multiplier)])
	return ", ".join(parts)


static func _max_incoming_multiplier(armor_type: StringName) -> float:
	var best: float = 0.0
	for damage_type: StringName in DamageMatrix.DAMAGE_TYPES:
		best = maxf(best, DamageMatrix.get_multiplier(damage_type, armor_type))
	return best


static func _outgoing_profile_text(definition: Variant) -> String:
	var damage_type: StringName = DamageMatrix.read_damage_type(definition)
	var parts: Array[String] = []
	for armor_type: StringName in DamageMatrix.ARMOR_TYPES:
		var multiplier: float = DamageMatrix.get_multiplier(damage_type, armor_type)
		parts.append("%s ×%s" % [String(armor_type).capitalize(), InspectGuideFormat.fmt(multiplier)])
	return "%s damage: %s" % [String(damage_type).capitalize(), ", ".join(parts)]


static func _target_bonus_text(definition: Variant) -> String:
	if definition is UnitDefinition:
		return _bonus_tag_text(definition as UnitDefinition)
	return ""


# --- Counter units section ----------------------------------------------------

static func _counter_units_section(
	target_id: StringName, target_def: Variant, is_hero: bool
) -> Dictionary:
	var rows: Array[Dictionary] = []
	var armor_type: StringName = DamageMatrix.read_armor_type(target_def)
	var max_mult: float = _max_incoming_multiplier(armor_type)
	rows.append(InspectGuideFormat.row(
		"Armor profile", "%s armor" % String(armor_type).capitalize(),
		"Incoming damage multipliers: %s." % _armor_damage_text(armor_type),
		{}, InspectGuideFormat.TONE_WARNING if max_mult > 1.1 else ""
	))
	var tag_text: String = _vulnerable_tag_text(target_def)
	if tag_text.is_empty():
		tag_text = "No unit bonus-damage tag matches this unit's tags."
	rows.append(InspectGuideFormat.row("Vulnerable tags", tag_text.split(",")[0].strip_edges(), tag_text))
	var ranked: Array[Dictionary] = _rank_counters(target_id, target_def)
	var shown: int = 0
	for entry: Dictionary in ranked:
		if shown >= TOP_COUNTER_COUNT:
			break
		var attacker: UnitDefinition = entry.get("definition") as UnitDefinition
		var total: float = float(entry.get("multiplier", 1.0))
		var score: float = float(entry.get("score", 0.0))
		var breakdown: Array[String] = [
			"%s vs %s ×%s" % [
				String(entry.get("damage_type", &"slash")).capitalize(),
				String(entry.get("armor_type", &"light")).capitalize(),
				InspectGuideFormat.fmt(float(entry.get("matrix", 1.0))),
			],
		]
		var tag_bonus: float = float(entry.get("tag_bonus", 1.0))
		if not is_equal_approx(tag_bonus, 1.0):
			breakdown.append("tag bonus ×%s" % InspectGuideFormat.fmt(tag_bonus))
		var naval_bonus: float = float(entry.get("naval_bonus", 1.0))
		if not is_equal_approx(naval_bonus, 1.0):
			breakdown.append("vs naval ×%s" % InspectGuideFormat.fmt(naval_bonus))
		if attacker != null:
			breakdown.append("%s dmg / %s s" % [InspectGuideFormat.fmt(attacker.attack_damage), InspectGuideFormat.fmt(attacker.attack_interval)])
			var hosts: Array[String] = InspectGuideFormat.train_host_names(attacker.unit_id)
			if not hosts.is_empty():
				breakdown.append("Train at %s" % hosts[0])
			var owner: String = InspectContentFormat.owner_nation_name(attacker.unit_id)
			if owner != "Shared":
				breakdown.append("Unique to %s" % owner)
			breakdown.append(InspectGuideFormat.cost_text(attacker.get_cost()))
		var tone: String = InspectGuideFormat.TONE_POSITIVE if total >= CounterRules.STRONG_THRESHOLD else ""
		rows.append(InspectGuideFormat.row(
			str(entry.get("name", "")),
			"×%s total · %.1f effective DPS" % [InspectGuideFormat.fmt(total), score],
			" · ".join(breakdown), {}, tone
		))
		shown += 1
	if shown == 0:
		rows.append(InspectGuideFormat.row(
			"No direct counters", "No same-domain unit can attack this target",
			"Use abilities, towers or economic pressure; no land or naval unit matches its domain."
		))
	var note: String = "Top %d counters ranked by combined multiplier (damage type vs armor, tag bonuses, naval bonus), then base DPS. Hero and building counters are excluded; nation-unique units require that nation." % TOP_COUNTER_COUNT
	if is_hero:
		note = "Top %d unit counters against the hero's armor and tags, ranked by combined multiplier, then base DPS." % TOP_COUNTER_COUNT
	var target_tags: Array[StringName] = CounterRules.get_target_tags(target_def, {})
	if target_tags.has(&"light_infantry"):
		note += " Light infantry takes ×1.35 from Archer, Longbowman and Marksman; Crossbowman instead carries ×1.8 vs armored infantry."
	return InspectGuideFormat.section(SECTION_COUNTERS, "HOW TO COUNTER IT", rows, note)


# --- Counter play & defence ---------------------------------------------------

static func _counter_tips_section(
	target_id: StringName, target_def: Variant, is_hero: bool, hero: HeroDefinition
) -> Dictionary:
	var rows: Array[Dictionary] = []
	var armor_type: StringName = DamageMatrix.read_armor_type(target_def)
	var max_mult: float = _max_incoming_multiplier(armor_type)
	rows.append(InspectGuideFormat.row(
		"Armor & damage", "%s armor · worst incoming ×%s" % [String(armor_type).capitalize(), InspectGuideFormat.fmt(max_mult)],
		_armor_damage_text(armor_type) + ". Bring the damage type with the highest multiplier.",
		{}, InspectGuideFormat.TONE_WARNING if max_mult > 1.1 else ""
	))
	var ranked: Array[Dictionary] = _rank_counters(target_id, target_def)
	var weak_parts: Array[String] = []
	for index: int in range(mini(ranked.size(), 3)):
		var entry: Dictionary = ranked[index]
		weak_parts.append("%s ×%s" % [str(entry.get("name", "")), InspectGuideFormat.fmt(float(entry.get("multiplier", 1.0)))])
	rows.append(InspectGuideFormat.row(
		"Weak to", InspectGuideFormat.text_or(", ".join(weak_parts), "No direct unit counter"),
		"Concentrate these units on the target and keep them protected; see How to Counter It for the multiplier breakdown.",
		{}, InspectGuideFormat.TONE_POSITIVE
	))
	var bonus_text: String = _target_bonus_text(target_def)
	var strong_value: String = "No bonus-damage tags"
	if not bonus_text.is_empty():
		strong_value = bonus_text
	var ranged_add: String = ""
	if is_hero and hero != null and hero.has_ranged_attack():
		ranged_add = " Aimed shot: %s %s at %s m." % [
			InspectGuideFormat.fmt(hero.ranged_damage), String(hero.ranged_damage_type).capitalize(),
			InspectGuideFormat.fmt(hero.ranged_range),
		]
	rows.append(InspectGuideFormat.row(
		"Strong against", strong_value,
		_outgoing_profile_text(target_def) + "." + ranged_add
	))
	var atk_range: float = float(target_def.get("attack_range")) if target_def is Object else 0.0
	var move_speed: float = float(target_def.get("move_speed")) if target_def is Object else 0.0
	var vision: float = float(target_def.get("vision_range")) if target_def is Object else 0.0
	var role: StringName = StringName(str(target_def.get("role"))) if target_def is Object else &""
	var range_word: String = "Ranged" if atk_range >= 4.0 else "Melee"
	rows.append(InspectGuideFormat.row(
		"Range & speed", "%s %s m · %s m/s · %s m vision" % [
			range_word, InspectGuideFormat.fmt(atk_range), InspectGuideFormat.fmt(move_speed), InspectGuideFormat.fmt(vision),
		],
		_movement_tip(atk_range, move_speed, role)
	))
	if target_def is UnitDefinition:
		var target_unit: UnitDefinition = target_def as UnitDefinition
		if target_unit.role == &"worker":
			rows.append(InspectGuideFormat.row(
				"Raid with cavalry", "Cavalry, Scout, Outrider, Knight, Lancer",
				"Workers have low health (%s), never auto-attack and cannot fight back in groups; fast cavalry catches them in the open while spearmen screen your own base."
				% InspectGuideFormat.fmt(target_unit.max_health),
				{}, InspectGuideFormat.TONE_POSITIVE
			))
		_append_special_counter_rows(rows, target_unit)
	else:
		rows.append(InspectGuideFormat.row(
			"Conversion immunity", "Immune to Priest conversion",
			"Heroes cannot be converted by Priests; kill or interrupt the Priest instead."
		))
	if is_hero and hero != null:
		_append_hero_counter_rows(rows, hero)
	_append_defence_rows(rows, target_def, is_hero)
	var note: String = "Concrete counter play derived from damage types, tags, range, speed and live content data."
	return InspectGuideFormat.section(SECTION_COUNTER_TIPS, "COUNTER PLAY & DEFENCE", rows, note)


static func _movement_tip(attack_range: float, move_speed: float, role: StringName) -> String:
	if role == &"siege":
		return "Slow siege engine: flank with cavalry or fast melee and never let it sit behind a screen."
	if role == &"ranged":
		return "Outranges melee units: close the gap with cavalry or advance behind walls and towers."
	if role == &"worker":
		return "Low combat value: raid with fast units while its army is away."
	if role == &"support":
		return "Support unit: kill it first to remove enemy utility; it has no ranged reach."
	if role == &"naval":
		return "Naval only: fight it with warships; it cannot reach land targets."
	if attack_range >= 4.0:
		return "Ranged attacker: close the gap with cavalry, or outrange it with longer-ranged units."
	if move_speed >= 6.0:
		return "Fast flanker: screen your ranged units with spearmen or infantry and focus it down."
	return "Short reach: kite it with ranged units or fight it behind a wall or gate."


static func _append_special_counter_rows(rows: Array[Dictionary], definition: UnitDefinition) -> void:
	if definition.can_convert:
		rows.append(InspectGuideFormat.row(
			"Priest threat", "Converts one enemy land unit per channel",
			"Kill the Priest first or interrupt the %s s channel at %s m. Converted units revert after %s s and non-workers are not immune."
			% [
				InspectGuideFormat.fmt(definition.conversion_channel_seconds),
				InspectGuideFormat.fmt(definition.conversion_range),
				InspectGuideFormat.fmt(definition.conversion_duration_seconds),
			],
			{}, InspectGuideFormat.TONE_WARNING
		))
		return
	if ConversionRules.is_convertible_unit(definition):
		rows.append(InspectGuideFormat.row(
			"Conversion", "Convertible by an enemy Priest",
			"A Priest channeling for %s s within %s m takes control for %s s (cooldown %s s). Interrupt the Priest, stay beyond %s m or screen with workers/ships (immune)."
			% [
				InspectGuideFormat.fmt(_converter_channel(definition)),
				InspectGuideFormat.fmt(_converter_range(definition)),
				InspectGuideFormat.fmt(_converter_duration(definition)),
				InspectGuideFormat.fmt(_converter_cooldown(definition)),
				InspectGuideFormat.fmt(_converter_range(definition)),
			],
			{}, InspectGuideFormat.TONE_WARNING
		))
	else:
		rows.append(InspectGuideFormat.row(
			"Conversion immunity", "Immune to Priest conversion",
			"Workers, ships and Priests cannot be converted. Other land combat units can be converted during a Priest channel."
		))
	if definition.transport_capacity > 0 or definition.tags.has(&"transport"):
		rows.append(InspectGuideFormat.row(
			"Transport threat", "Carries %d land non-siege units" % TransportRules.get_base_capacity(definition),
			"Heroes, siege weapons and ships cannot board. Sink it before it lands troops; Ram Ship and Turtle Ship carry naval damage bonuses."
		))


static func _converter_unit() -> UnitDefinition:
	for raw_id: Variant in SkirmishContentRegistry.get_unit_definitions().keys():
		var candidate: UnitDefinition = SkirmishContentRegistry.get_unit_definition(raw_id as StringName)
		if candidate != null and candidate.can_convert:
			return candidate
	return null


static func _converter_channel(_definition: UnitDefinition) -> float:
	var converter: UnitDefinition = _converter_unit()
	return converter.conversion_channel_seconds if converter != null else 2.5


static func _converter_range(_definition: UnitDefinition) -> float:
	var converter: UnitDefinition = _converter_unit()
	return converter.conversion_range if converter != null else 7.0


static func _converter_duration(_definition: UnitDefinition) -> float:
	var converter: UnitDefinition = _converter_unit()
	return converter.conversion_duration_seconds if converter != null else 30.0


static func _converter_cooldown(_definition: UnitDefinition) -> float:
	var converter: UnitDefinition = _converter_unit()
	return converter.conversion_cooldown_seconds if converter != null else 15.0


static func _append_hero_counter_rows(rows: Array[Dictionary], hero: HeroDefinition) -> void:
	var skill_parts: Array[String] = []
	for skill_id: StringName in HeroSkillRules.get_skill_ids_for_hero(hero.hero_id):
		var ability: AbilityDefinition = InspectContentFormat.load_ability(skill_id)
		if ability != null and ability.cooldown > 0.0:
			skill_parts.append("%s %s s" % [ability.display_name, InspectGuideFormat.fmt(ability.cooldown)])
	rows.append(InspectGuideFormat.row(
		"Play around skills", InspectGuideFormat.text_or(", ".join(skill_parts), "No timed skills"),
		"Mend Allies heals the hero and nearby allies; Call Retinue calls up to %d nearby allied soldiers; Warhorse adds +45%% move speed and hero mode sprint adds ×%s. Burst the hero before heals come back up."
		% [HeroSkillRules.RETINUE_MAX_UNITS, InspectGuideFormat.fmt(SkirmishHeroRules.HERO_SPRINT_MULTIPLIER)]
	))
	rows.append(InspectGuideFormat.row(
		"Focus fire", "One unit with %s HP" % InspectGuideFormat.fmt(hero.max_health),
		"Concentrate ranged and bonus-tag counters on the hero, especially after ranged units are screened by infantry or spearmen."
	))
	rows.append(InspectGuideFormat.row(
		"Walls & chokepoints", "Stone walls and gates stop non-siege pursuit",
		"Fight behind walls, gates and towers; the hero must bring siege or a gate breach to reach protected units. Do not chase a mounted hero into open ground."
	))
	var recall_cost: Dictionary = hero.get_recall_cost()
	rows.append(InspectGuideFormat.row(
		"Death cost", "Recall %s · %d relic slots drop" % [InspectGuideFormat.cost_text(recall_cost), hero.relic_slots],
		"Killing the hero drops every equipped relic at the fall position and forces a paid recall at a completed Town Center. Level and XP persist across recall.",
		{}, InspectGuideFormat.TONE_POSITIVE
	))


static func _append_defence_rows(rows: Array[Dictionary], target_def: Variant, is_hero: bool) -> void:
	var tech_parts: Array[String] = []
	for tech_id: StringName in SkirmishContentRegistry.get_technology_ids():
		var tech: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(tech_id)
		if tech == null or not tech.has_effect("unit_health_multiplier"):
			continue
		var value: float = tech.get_effect_value("unit_health_multiplier")
		if value <= 1.0:
			continue
		tech_parts.append("%s %s" % [tech.display_name, InspectGuideFormat.pct(value)])
	rows.append(InspectGuideFormat.row(
		"Defend with upgrades", InspectGuideFormat.text_or(", ".join(tech_parts), "No health technologies"),
		"Unit health technologies apply to every soldier you own (Scale Armor, Chain Mail, Veteran Arms, Imperial Guard); stack armor/health before taking fights.",
		{}, InspectGuideFormat.TONE_POSITIVE
	))
	var siege_attacker: bool = SiegeRules.is_siege_attacker(target_def)
	if siege_attacker:
		rows.append(InspectGuideFormat.row(
			"Fortifications", "This unit can damage stone walls and gates",
			"Stone walls, reinforced walls, great walls and stone gates only take siege damage. Intercept siege engines with cavalry or fast melee before they reach the wall."
		))
	else:
		rows.append(InspectGuideFormat.row(
			"Fortifications", "Stone walls and gates block this unit",
			"Stone-tier walls and gates only take siege damage, so non-siege units cannot break them. Hide villagers and ranged units behind walls or a gate."
		))
	var tower_parts: Array[String] = []
	for building_id: StringName in SkirmishContentRegistry.get_building_ids():
		var building: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		if building == null or building.attack_damage <= 0.0:
			continue
		tower_parts.append("%s %s dmg / %s m" % [
			building.display_name, InspectGuideFormat.fmt(building.attack_damage), InspectGuideFormat.fmt(building.attack_range),
		])
	if not tower_parts.is_empty():
		rows.append(InspectGuideFormat.row(
			"Defensive towers", ", ".join(tower_parts),
			"Towers auto-attack enemies in range; upgrade Watchtower into Guard Tower, Ballista Tower or Grand Bastion where offered."
		))
	if is_hero:
		rows.append(InspectGuideFormat.row(
			"Hero mode limits", "Sprint ×%s · Mount +45%% speed" % InspectGuideFormat.fmt(SkirmishHeroRules.HERO_SPRINT_MULTIPLIER),
			"Hero mode disables RTS selection and edge pan while active; force the hero to dismount or fight in a chokepoint so mobility cannot disengage."
		))
