class_name HelpContentSections
extends RefCounted
## Section builders for the [HelpOverlay] codex.
##
## Split from [HelpContentBuilder] to keep both scripts comfortably inside the
## 1000-line maintainability budget. Pure presentation: every string is built
## from live registries, authored data or InputMap labels via
## [HelpContentBuilder]; nothing here mutates gameplay state.


static func build(section_id: StringName) -> Dictionary:
	match section_id:
		&"start":
			return _section_start()
		&"controls":
			return _section_controls()
		&"economy":
			return _section_economy()
		&"ages":
			return _section_ages()
		&"counters":
			return _section_counters()
		&"heroes":
			return _section_heroes()
		&"map":
			return _section_map()
		&"victory":
			return _section_victory()
	return _section_start()


# --- Section: Start Here ------------------------------------------------------

static func _section_start() -> Dictionary:
	var section: Dictionary = HelpContentBuilder._make_section(&"start")
	var hero_keys: Array[String] = HelpContentBuilder.get_action_keys(&"toggle_hero_mode")
	var skill_keys: Array[String] = HelpContentBuilder.get_action_keys(&"hero_skill_mount")
	var steps: Array[Dictionary] = [
		HelpContentBuilder._row("1 · Gather", [], "Workers first",
			"Select your Workers and right-click 1×1-tile trees, compact wood stacks, gold or stone mine nodes, berries, sheep, deer or boar. Workers carry the yield to your Town Center or Resource Camp; Fishing Boats bring fish to a Dock."),
		HelpContentBuilder._row("2 · Build up", [], "Expand your camp",
			"Build a Resource Camp, House and Barracks. Your starting Town Center trains Workers and hosts age advances. Completed buildings are solid and block unit movement."),
		HelpContentBuilder._row("3 · Raise an army", [], "Train and counter",
			"Train Militia, Swordsmen, Spearmen, Archers and more. Check the Counters page to pick the right answer to the enemy roster."),
		HelpContentBuilder._row("4 · Take the field", [], "Hero action",
			"Your nation hero fights beside your army. Press %s for hero mode and %s for hero skills; Warhorse mounts or dismisses your horse." % [
				HelpContentBuilder._join_or(hero_keys, "T"), HelpContentBuilder._join_or(skill_keys, "1"),
			]),
		HelpContentBuilder._row("5 · Win", [], "Win by combat only",
			"Destroy the enemy Town Center and eliminate their forces. Territory sites give resources and score, but never end the match."),
	]
	var quick_keys: Array[Dictionary] = [
		HelpContentBuilder._action_row("Right-click to move and gather", [&"command"],
			"Right-click ground to move; right-click a resource, enemy or foundation to gather, attack or help build."),
		HelpContentBuilder._action_row("Hero mode and skills", [&"toggle_hero_mode", &"hero_skill_mount", &"hero_skill_mend", &"hero_skill_retinue", &"hero_skill_nation"],
			"Toggle third-person hero mode and cast the %d hero skills." % HelpContentBuilder.get_hero_skill_slot_count()),
		HelpContentBuilder._action_row("Help Codex", [&"toggle_help"],
			"Open this codex at any time in a match. Esc closes it; local Skirmish pauses while it is open and online matches keep running on the server."),
		HelpContentBuilder._action_row("Pause menu", [&"cancel_action"],
			"Cancel placement or open the pause menu to resume, restart a local skirmish or change settings; online matches keep running and hide Restart."),
		HelpContentBuilder._action_row("Combat log", [&"toggle_combat_log"], "Open the combat log inside the command menu."),
	]
	(section["cards"] as Array[Dictionary]).append(
		HelpContentBuilder._card("Your first five minutes", steps)
	)
	(section["cards"] as Array[Dictionary]).append(
		HelpContentBuilder._card("Quick keys", quick_keys, "Key chips are read live from the current input bindings.")
	)
	var tutorial_min: int = GuidedTutorialModel.get_min_enabled_step_count()
	var tutorial_max: int = GuidedTutorialModel.get_max_enabled_step_count()
	var step_text: String = "up to %d steps" % tutorial_max
	if tutorial_min < tutorial_max:
		step_text = "up to %d steps (%d to %d depending on Heroes and Territory rules)" % [tutorial_max, tutorial_min, tutorial_max]
	var tips: Array[Dictionary] = [
		HelpContentBuilder._row("Game modes", [], "Local Skirmish or online Multiplayer",
			"Skirmish opens the local lobby: seats, teams, nations, rules or Watch AI vs AI. Multiplayer opens the online room browser and lobby; the dedicated server owns the match. The Icon Legend page shows every symbol with a short label."),
		HelpContentBuilder._row("First-match tips", [], "Shown once",
			"A short tip card appears at the start of your first match, local or online. Press Enter or click it to advance, or Esc to dismiss it. It does not repeat once completed."),
		HelpContentBuilder._row("Guided tutorial", [], "Step card on the right",
			"Your first local Skirmish opens a Guided Tutorial card below the top-right bar. It tracks %s from selecting a Worker to winning the match, adapting when Heroes or Territory are disabled. Press Hide to collapse it to a chip, Skip to stop tracking and keep a small Tutorial chip that reopens it, or complete every step and the card closes itself. The tutorial is local Skirmish only and never changes resources or rules. Online matches do not show the Guided Tutorial card." % step_text),
		HelpContentBuilder._row("Multiplayer online", [], "Dedicated server",
			"Online rooms run on a dedicated server that owns movement, combat, resources and victory. The pause menu does not pause the simulation; it offers Surrender when available and hides Restart Skirmish. Main Menu leaves the room. Use chat, including /t team chat, to coordinate, and ready for a rematch from the result panel after the match."),
		HelpContentBuilder._action_row("Help during a match", [&"toggle_help"],
			"Press %s to open this Help Codex at any time. In local Skirmish the battle pauses while it is open; online matches keep running on the dedicated server. Esc closes it." % HelpContentBuilder.get_action_keys_text(&"toggle_help", "F1")),
		HelpContentBuilder._row("Reading the HUD", [], "Top strip and bottom band",
			"The top strip shows the objective. The bottom band holds the minimap, your resources, the idle-worker button and the command menu for the current selection. Contextual health bars appear in the world only when needed."),
		HelpContentBuilder._row("Inspecting tiles and cards", [], "Right-click",
			"Right-click any command-menu tile, the selection card or a hero or building card to open the full-screen inspect page with its role, costs, stats and effects. Esc or Close returns to the match."),
	]
	(section["cards"] as Array[Dictionary]).append(HelpContentBuilder._card("Onboarding", tips))
	return section


# --- Section: Controls --------------------------------------------------------

static func _section_controls() -> Dictionary:
	var section: Dictionary = HelpContentBuilder._make_section(&"controls")
	var cards: Array[Dictionary] = section["cards"] as Array[Dictionary]
	for group: Dictionary in HelpContentBuilder.get_controls_groups():
		var rows: Array[Dictionary] = []
		for raw_row: Variant in group.get("rows", []) as Array:
			rows.append((raw_row as Dictionary).duplicate(true) as Dictionary)
		if String(group.get("name", "")) == "SELECTION & ORDERS":
			rows.append(HelpContentBuilder._action_row("Garrison alarm", [&"garrison_alarm"],
				"Call own Workers inside a Town Center (12 m / 10) or defensive tower (Watchtower 7 m / 4, Guard Tower 8 m / 6, Ballista Tower 8 m / 6, Grand Bastion 9 m / 8) effective aura into shelter; press again to dismiss. Linked defensive tower auras inside the aura are included; auto-release after 5.0 s calm. Auras are shown only while a host is selected."))
		cards.append(HelpContentBuilder._card(String(group.get("name", "")), rows, String(group.get("note", ""))))
	return section


# --- Section: Economy ---------------------------------------------------------

static func _section_economy() -> Dictionary:
	var section: Dictionary = HelpContentBuilder._make_section(&"economy")
	var cards: Array[Dictionary] = section["cards"] as Array[Dictionary]
	var carry_keys: String = HelpContentBuilder.get_action_keys_text(&"carry_sheep", "C")

	var resource_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Wood", [], "1×1 trees & wood stacks",
			"Chop standing trees (one 1×1 tile each) or compact wood stacks (also on 1×1 tiles). Every building, Farm, Field renewal and many repairs need wood."),
		HelpContentBuilder._row("Food", [], "Berries, sheep, game, fish, Farms, Fields",
			"Gathered from berry bushes, sheep, deer, boar and fish, or produced by Farms and Fields. Trains units and pays for age advances."),
		HelpContentBuilder._row("Stone", [], "Home cluster (2 nodes)",
			"Each player gets a 2-node home stone mine cluster near their clearing (about 1,100-1,400 stone total), plus 2-node contested stone clusters on the mid-map ring. Mine the nodes with Workers."),
		HelpContentBuilder._row("Gold", [], "Home cluster (3 nodes)",
			"Each player gets a 3-node home gold mine cluster near their clearing (about 2,100-2,700 gold total), plus 2-node contested gold clusters on the mid-map ring. Mine the nodes with Workers; Markets, Merchant Cogs and captured sites add gold income."),
		HelpContentBuilder._row("Population", [], "Town Centers, Houses and ages",
			"Each unit takes population. Town Centers and Houses raise the cap, and advancing ages adds more."),
	]
	cards.append(HelpContentBuilder._card("Resources", resource_rows,
		"Gold and stone use compact AoE2-style mine clusters (3-node home gold, 2-node home stone and 2-node contested clusters) with finite stock."))

	var tile_text: String = HelpContentBuilder.get_tile_size_text()
	var gathering_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Gathering", [], "Right-click a resource",
			"Select Workers and right-click a tree, wood stack, stone node, gold node, berry bush, animal or carcass. Workers deliver to a completed Town Center or Resource Camp."),
		HelpContentBuilder._row("Trees & wood stacks", [], "1×1 tiles, block movement",
			"Each tree occupies one 1×1 tile (%s m) and cannot be walked through. Compact wood stacks sit on their own 1×1 tile cells and block too. Felled trees leave a log pile that keeps blocking until harvested." % tile_text),
		HelpContentBuilder._row("Planting saplings", [], "Worker tab · %s" % HelpContentBuilder.format_cost(TreePlantingRules.get_cost()),
			"Select a Worker, open the Worker tab, press Plant Sapling and click valid open ground; the nearest selected Worker walks there and spends %s on arrival. The sapling is neutral and walk-through, grows for %s (%d s), then becomes a harvestable tree any player can chop. Stop or retask the Worker to cancel free; the per-player cap is %d active saplings." % [
				HelpContentBuilder.format_cost(TreePlantingRules.get_cost()),
				TreePlantingRules.format_duration(TreePlantingRules.GROW_SECONDS),
				int(TreePlantingRules.GROW_SECONDS),
				TreePlantingRules.MAX_SAPLINGS_PER_PLAYER,
			]),
		HelpContentBuilder._row("Sheep: slaughter", [], "Plain right-click",
			"Plain right-click on a live sheep orders Workers to slaughter it; the carcass then yields food."),
		HelpContentBuilder._row("Sheep: carry", HelpContentBuilder.get_action_keys(&"carry_sheep"), "%s, then left-click a sheep" % carry_keys,
			"Select Workers, press %s (or the Carry Sheep tile in the Worker tab) and left-click a live sheep. The nearest Worker picks it up and carries it at reduced speed; move him and he sets the sheep down on arrival, or stop/retask him to drop it. Sheep cannot be ordered directly." % carry_keys),
		HelpContentBuilder._row("Deer: graze and bolt", [], "Wild herd animal",
			"Deer graze and wander around their home. A land unit approaching or a hit startles them: they freeze briefly, then bolt away, and nearby deer in the herd startle too. A bolting deer settles at a new home. Hunt them with soldiers or Workers for food."),
		HelpContentBuilder._row("Boar: enrage and charge", [], "Wild animal, can be lured",
			"Boar root and graze, and gore anything that steps within reach. When attacked or damaged they enrage, charge their attacker and keep goring until the target escapes, dies or the aggro timer runs out, then return home without healing. Hit a boar and back off to lure and kite it into waiting units."),
		HelpContentBuilder._row("Fishing", [], "Fishing Boats from a Dock",
			"Fish shoals appear in lakes, ponds, oasis pools and open sea or ocean water (not rivers). Only Fishing Boats, trained at a Dock, can catch them; land Workers and soldiers cannot. The Dock is their food drop-off."),
		HelpContentBuilder._row("Drop-offs", [], "Town Center, Resource Camp, Dock",
			"Resource Camps accept wood, stone and gold and host economy research. Town Centers accept every resource. Docks accept food from Fishing Boats."),
		HelpContentBuilder._row("Depleted nodes", [], "Automatic retarget",
			"When a gather node runs out, its Workers automatically switch to the nearest reachable same-kind node and a toast confirms the retarget. If no valid node remains they go idle, the idle-worker button highlights the count, and a toast names the depleted resource."),
		HelpContentBuilder._row("Troop transports", [], "Embark / land by right-click",
			"Select land units (no siege weapons or heroes) and right-click your own ship: the cursor and HUD hint show embark, and eligible units board in selection order up to free cargo slots. Select a ship carrying passengers and right-click a valid shore, own Dock or ford to land the next passenger. Cargo capacity starts at 5 and Dock technologies raise it."),
	]
	cards.append(HelpContentBuilder._card("Gathering & drop-offs", gathering_rows))

	var farm_rows: Array[Dictionary] = _economy_building_rows()
	cards.append(HelpContentBuilder._card("Farms, Fields & Trade", farm_rows,
		"Numbers come from the building and unit definitions in data/buildings and data/units."))
	cards.append(HelpContentBuilder._card("Passive income conditions", _passive_income_condition_rows(),
		"Every passive resource source has an enforced condition: when it is not met the source pays 0/s and player multipliers apply only to active base income."))

	var spec_rows: Array[Dictionary] = []
	var specs: Dictionary = SkirmishContentRegistry.get_worker_specialization_definitions()
	for spec_id: StringName in SkirmishContentRegistry.get_worker_specialization_ids():
		var spec: WorkerSpecializationDefinition = specs.get(spec_id) as WorkerSpecializationDefinition
		if spec == null:
			continue
		var cost_text: String = HelpContentBuilder.format_cost(spec.get_cost()) if spec.has_cost() else "Free"
		spec_rows.append(HelpContentBuilder._row(
			spec.display_name,
			[],
			"Cost: %s" % cost_text,
			"%s Bonus: %s. Drawback: %s." % [
				spec.description, spec.get_bonus_summary(), spec.get_drawback_summary(),
			]
		))
	cards.append(HelpContentBuilder._card("Worker specializations", spec_rows,
		"Select one of your Workers and open the Worker tab in the command menu to specialize. Every specialization has a fee and a drawback."))
	return section


static func _economy_building_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var farm: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.farm")
	if farm != null:
		rows.append(HelpContentBuilder._row(farm.display_name, [], "Passive food: %s per second (needs own Fields)" % HelpContentBuilder._format_number(farm.income_food_per_second),
			"%s %s" % [farm.role_summary, PassiveIncomeRules.describe_condition(farm.income_condition_kind, {
				"aura_radius": farm.income_field_aura_radius, "bonus_per_extra": farm.income_field_bonus_per_extra,
				"max_fields": farm.income_field_max_fields,
			})]))
	var mill: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.mill")
	if mill != null:
		rows.append(HelpContentBuilder._row(mill.display_name, [], "Passive food: %s per second (needs own Fields)" % HelpContentBuilder._format_number(mill.income_food_per_second),
			"%s %s" % [mill.role_summary, PassiveIncomeRules.describe_condition(mill.income_condition_kind, {
				"aura_radius": mill.income_field_aura_radius, "bonus_per_extra": mill.income_field_bonus_per_extra,
				"max_fields": mill.income_field_max_fields,
			})]))
	var field: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.field")
	if field != null:
		rows.append(HelpContentBuilder._row(field.display_name, [], "Capacity %d food · Renew %d wood" % [
			field.field_food_capacity, field.field_renew_wood_cost,
		], "%s Workers harvest the plot; when it runs dry it renews itself for wood only while its owner can afford the wood cost." % field.role_summary))
	var market: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.market")
	if market != null:
		rows.append(HelpContentBuilder._row(market.display_name, [], "Passive gold: %s per second (needs trade network)" % HelpContentBuilder._format_number(market.income_gold_per_second),
			"%s %s" % [market.role_summary, PassiveIncomeRules.describe_condition(market.income_condition_kind)]))
	var bazaar: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.bazaar")
	if bazaar != null and market != null:
		rows.append(HelpContentBuilder._row(bazaar.display_name, [], "Market upgrade",
			"%s Passive gold: %s per second (needs trade network). %s" % [
				bazaar.role_summary, HelpContentBuilder._format_number(bazaar.income_gold_per_second),
				PassiveIncomeRules.describe_condition(bazaar.income_condition_kind),
			]))
	var cog: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.merchant_cog")
	if cog != null and cog.trade_gold_per_second > 0.0:
		rows.append(HelpContentBuilder._row(cog.display_name, [], "Trade: %s gold per second (needs trade hub)" % HelpContentBuilder._format_number(cog.trade_gold_per_second),
			"A trade ship built at the Dock. Each living Merchant Cog adds %s gold per second only while you own a completed Market, Bazaar or Caravanserai." % HelpContentBuilder._format_number(cog.trade_gold_per_second)))
	if rows.is_empty():
		rows.append(HelpContentBuilder._row("Farms and Markets", [], "Food and gold income",
			"Farms and Fields produce food, Markets and Merchant Cogs produce gold, and captured sites add more."))
	return rows


static func _passive_income_condition_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	rows.append(HelpContentBuilder._row("Farm & Mill", [], "Field aura (8 m)",
		"Need at least 1 own completed Field within 8 m; 0 Fields = 0 food/s, 1 Field = base (Farm 0.35, Mill 0.6), each extra Field adds +50% up to 4 Fields (max x2.5: Farm 0.875, Mill 1.5). Enemy, unbuilt, dead or out-of-aura Fields do not count; one Field can support overlapping auras."))
	rows.append(HelpContentBuilder._row("Market / Bazaar / Caravanserai", [], "Trade network",
		"Pay gold (0.25 / 0.5 / 0.3 per second) only while you have at least 1 own living Trader worker or Merchant Cog; otherwise 0 gold/s."))
	rows.append(HelpContentBuilder._row("Merchant Cog", [], "Trade hub",
		"Pays 0.35 gold per second only while you own at least 1 completed Market, Bazaar or Caravanserai; otherwise 0 gold/s."))
	rows.append(HelpContentBuilder._row("Shipyard", [], "Fishing fleet",
		"Pays 0.3 food per second only while you have at least 1 own living Fishing Boat; otherwise 0 food/s."))
	rows.append(HelpContentBuilder._row("Captured sites", [], "Owned and uncontested",
		"%s only while owned by your team, your team is alive and the site is not contested. A contested site pauses its payout." % HelpContentBuilder.get_capture_site_income_summary()))
	rows.append(HelpContentBuilder._row("Sunstone / Mana Crystal", [], "Living hero equipped",
		"Sunstone (+10% gold income) and Mana Crystal (+1 mana per second) work only while a living hero carries the relic; relics drop on hero death and stop paying until recovered and equipped again."))
	rows.append(HelpContentBuilder._row("Field", [], "Wood to replant",
		"Not a passive trickle: workers harvest its 150 food capacity. Auto-replant spends 20 wood only when the owner can afford it."))
	rows.append(HelpContentBuilder._row("Multipliers", [], "Active base only",
		"Nation, age, technology, Trader (+10% gold) and relic multipliers scale only active base income; inactive sources pay 0."))
	return rows

static func _section_ages() -> Dictionary:
	var section: Dictionary = HelpContentBuilder._make_section(&"ages")
	var cards: Array[Dictionary] = section["cards"] as Array[Dictionary]
	var ages: Array[Dictionary] = HelpContentBuilder.get_ages()

	var age_rows: Array[Dictionary] = []
	var age_short_names: Array[String] = []
	var age_display_names: Array[String] = []
	for age: Dictionary in ages:
		var display_name: String = String(age.get("display_name", ""))
		age_display_names.append(display_name)
		age_short_names.append(display_name.replace(" Age", ""))
		var detail: String = String(age.get("description", ""))
		var requirements: Array = age.get("required_building_names", []) as Array
		if not requirements.is_empty():
			detail += " Requires: %s." % ", ".join(PackedStringArray(requirements))
		age_rows.append(HelpContentBuilder._row(
			"%d · %s" % [int(age.get("order", 0)), display_name],
			[], String(age.get("value", "")), detail
		))
	var age_count: int = ages.size()
	var age_noun: String = "age" if age_count == 1 else "ages"
	cards.append(HelpContentBuilder._card("The %d %s" % [age_count, age_noun], age_rows,
		"Advance in order: %s. Costs and times come from data/ages." % HelpContentBuilder._join_words(age_short_names, "and")))

	var advance_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Where to advance", [], "Town Center",
			"Select your completed Town Center and open the Age tab in the command menu to see the next age, its cost and its requirements."),
		HelpContentBuilder._row("Requirements", [], "Buildings and cost",
			"Own the required buildings and pay the age cost. The advance runs on its own timer and completes automatically."),
		HelpContentBuilder._row("Perks", [], "Population and bonuses",
			"Each age grants its listed population bonus and combat, gathering or fortification multipliers, and unlocks new units, buildings and technologies."),
		HelpContentBuilder._row("Starting Age", [], "Chosen in Game Setup",
			"Game Setup lets you start a match in %s." % HelpContentBuilder._join_words(age_display_names, "or")),
	]
	cards.append(HelpContentBuilder._card("Advancing at the Town Center", advance_rows))

	var roster_rows: Array[Dictionary] = []
	for age: Dictionary in ages:
		var age_name: String = String(age.get("display_name", ""))
		roster_rows.append(HelpContentBuilder._row(
			"%s · Units" % age_name, [], "%d units" % int(age.get("unit_count", 0)),
			", ".join(PackedStringArray(age.get("unlocked_unit_names", []) as Array)) if int(age.get("unit_count", 0)) > 0 else "No new units."
		))
		roster_rows.append(HelpContentBuilder._row(
			"%s · Buildings" % age_name, [], "%d buildings" % int(age.get("building_count", 0)),
			", ".join(PackedStringArray(age.get("unlocked_building_names", []) as Array)) if int(age.get("building_count", 0)) > 0 else "No new buildings."
		))
		roster_rows.append(HelpContentBuilder._row(
			"%s · Technologies" % age_name, [], "%d technologies" % int(age.get("tech_count", 0)),
			", ".join(PackedStringArray(age.get("unlocked_tech_names", []) as Array)) if int(age.get("tech_count", 0)) > 0 else "No new technologies."
		))
	cards.append(HelpContentBuilder._card("Unlocks by age", roster_rows,
		"Nation-unique units and buildings unlock through their own nation ages and are listed under Heroes & Abilities and in Nation Select."))

	var tech_rows: Array[Dictionary] = []
	for tech: Dictionary in HelpContentBuilder.get_technologies():
		var label: String = String(tech.get("display_name", ""))
		var age_name: String = String(tech.get("age_name", ""))
		if not age_name.is_empty():
			label = "%s (%s)" % [label, age_name]
		tech_rows.append(HelpContentBuilder._row(label, [], String(tech.get("value", "")), String(tech.get("detail", ""))))
	cards.append(HelpContentBuilder._card("Technologies in the codex", tech_rows,
		"Technologies are researched in the Age or Research tab of the hosting building. Descriptions and tiers come from data/technologies."))
	return section

static func _section_counters() -> Dictionary:
	var section: Dictionary = HelpContentBuilder._make_section(&"counters")
	var cards: Array[Dictionary] = section["cards"] as Array[Dictionary]
	cards.append(HelpContentBuilder._card("Soft counters at a glance", HelpContentBuilder.get_counter_rows(),
		"Multipliers are calculated live from bonus_damage_by_tag and the damage-type matrix. Counters are soft: positioning, numbers, upgrades and terrain still decide fights."))
	cards.append(HelpContentBuilder._card("Damage type vs armor type", HelpContentBuilder.get_damage_matrix_rows(),
		"Rows are attack damage types, columns are defender armor types. Values come from DamageMatrix."))
	var rule_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Tag bonuses", [], "bonus_damage_by_tag",
			"Unit data can list bonus multipliers against defender tags. A Spearman deals ×1.5 against cavalry; a Crossbowman deals ×1.8 against armored infantry."),
		HelpContentBuilder._row("Damage vs armor", [], "DamageMatrix",
			"Every attack has a damage type and every defender an armor type. Their multiplier is shown in the matrix above."),
		HelpContentBuilder._row("Total hit", [], "Base × matrix × tag × bonuses",
			"Base damage is multiplied by the damage-type matrix, then tag bonuses, then any ability, aura, age or nation bonus."),
		HelpContentBuilder._row("Siege and walls", [], "Siege role",
			"Siege units and siege damage crack fortifications. Non-siege attackers are weak against walls, so bring Catapults, Battering Rams or a Siege Workshop before assaulting a fortified camp."),
	]
	cards.append(HelpContentBuilder._card("How counters work", rule_rows))
	return section

static func _section_heroes() -> Dictionary:
	var section: Dictionary = HelpContentBuilder._make_section(&"heroes")
	var cards: Array[Dictionary] = section["cards"] as Array[Dictionary]

	var mode_rows: Array[Dictionary] = [
		HelpContentBuilder._action_row(
			"Toggle hero mode", [&"toggle_hero_mode"],
			"Enter third-person hero mode, or press again to return to the RTS view. Esc also leaves hero mode without opening the pause menu."
		),
		HelpContentBuilder._action_row(
			"Move and sprint", [&"camera_pan_up", &"hero_sprint"],
			"WASD or arrow keys move the hero relative to the camera. Hold Shift to sprint. Mouse look steers the camera and the wheel zooms."
		),
		HelpContentBuilder._action_row(
			"Aim and shoot / strike", [&"hero_ranged_aim", &"hero_attack"],
			"Ranged heroes: hold right mouse to aim (an amber reticle tracks the target) and left-click to shoot. Melee heroes: left-click to strike in a cone. A strike that hits nothing shows a miss notice."
		),
		HelpContentBuilder._action_row(
			"Warhorse mount / dismount", [&"hero_skill_mount"],
			"Summons or dismisses the hero's animated warhorse. While mounted the horse walks, trots, canters or gallops with the hero's speed and movement speed is %d%% higher; press the key again to dismount. The Hero tab and third-person skill bar show the current mount state." % int(roundf((HeroSkillRules.resolve_mount_multiplier(null) - 1.0) * 100.0))
		),
		HelpContentBuilder._action_row(
			"Cast hero skills", [&"hero_skill_mount", &"hero_skill_mend", &"hero_skill_retinue", &"hero_skill_nation"],
			"Use the third-person skill bar keys while in hero mode, or click the Hero tab of your selected hero. Both show cooldowns, target state and key hints."
		),
	]
	cards.append(HelpContentBuilder._card("Hero mode", mode_rows,
		"Every nation starts each skirmish with its own hero next to its Town Center. Heroes count as normal selectable units in the RTS view and cost no population."))

	var skill_rows: Array[Dictionary] = []
	for entry: Dictionary in HelpContentBuilder.get_hero_skill_abilities():
		skill_rows.append(HelpContentBuilder._row(
			String(entry.get("display_name", "")), entry.get("keys", []) as Array,
			String(entry.get("summary", "")), String(entry.get("detail", ""))
		))
	var skill_slot_count: int = HelpContentBuilder.get_hero_skill_slot_count()
	var skills_note: String = "Skill 1 is Warhorse (mount/dismount, animated horse, +45% mounted speed from data/abilities)"
	if skill_slot_count > 1:
		skills_note += "; skills 2 to %d are Mend Allies, Call Retinue and your nation skill" % skill_slot_count
	skills_note += ". Names, descriptions, cooldowns and magnitudes are loaded from data/abilities."
	cards.append(HelpContentBuilder._card("Hero skills: keys 1 to %d" % skill_slot_count, skill_rows, skills_note))

	cards.append(HelpContentBuilder._card("Nation heroes", HelpContentBuilder.get_hero_roster(),
		"Nation heroes and their nation skills come from data/nations, data/heroes and data/abilities."))

	var recall_cost_text: String = "150 gold + 100 food"
	for nation_id: StringName in NationRegistry.get_nation_ids():
		var hero: HeroDefinition = NationHeroCatalog.get_nation_hero_definition_by_id(nation_id)
		if hero != null:
			var recall_cost: Dictionary = hero.get_recall_cost()
			if not recall_cost.is_empty():
				recall_cost_text = HelpContentBuilder.format_cost(recall_cost)
			break
	var max_hero_level: int = 0
	var min_relic_slots: int = -1
	var max_relic_slots: int = 0
	for hero_id: StringName in NationHeroCatalog.get_hero_ids():
		var hero_def: HeroDefinition = NationHeroCatalog.get_hero_definition(hero_id)
		if hero_def == null:
			continue
		max_hero_level = maxi(max_hero_level, hero_def.max_level)
		if min_relic_slots < 0 or hero_def.relic_slots < min_relic_slots:
			min_relic_slots = hero_def.relic_slots
		max_relic_slots = maxi(max_relic_slots, hero_def.relic_slots)
	var level_text: String = ""
	if max_hero_level > 0:
		level_text = " up to level %d" % max_hero_level
	var slots_text: String = "relic slots per hero"
	if max_relic_slots > 0:
		if min_relic_slots == max_relic_slots:
			slots_text = "%d relic slots per hero" % max_relic_slots
		else:
			slots_text = "%d to %d relic slots depending on the hero" % [min_relic_slots, max_relic_slots]
	var progression_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Paid recall at the Town Center", [], recall_cost_text,
			"A fallen hero stays down until you pay to recall them at your completed Town Center. Select the Town Center and open the Hero tab, or confirm the recall prompt. The cost is charged once; if no free spot exists beside the Town Center it is refunded."),
		HelpContentBuilder._row("Hero health, speed and attack", [], "Listed per nation hero",
			"Each hero has its own health, movement speed, attack damage, melee or ranged profile and nation skill. Nation bonuses apply on top."),
		HelpContentBuilder._row("Levels, relics and XP", [], "Live in skirmish",
			"Heroes earn XP from unit and building kills, captured sites and objective bonuses. Level-ups grant stat bonuses and unlock class abilities%s. Each hero starts with a starting relic and has %s; map and temple relic pickups are live in skirmish and equip when a living hero channels them. Owned relics drop at the hero's fall position on death and can be recovered by any living hero." % [level_text, slots_text]),
	]
	cards.append(HelpContentBuilder._card("Recall, levels & relics", progression_rows))

	var shared_rows: Array[Dictionary] = []
	for entry: Dictionary in HelpContentBuilder.get_shared_ability_abilities():
		shared_rows.append(HelpContentBuilder._row(
			String(entry.get("display_name", "")), [], String(entry.get("summary", "")),
			String(entry.get("detail", ""))
		))
	cards.append(HelpContentBuilder._card("Ability catalogue", shared_rows,
		"Shared ability definitions from data/abilities beyond the %d hero skills. This card lists %d shared abilities; some are building or unit auras such as Campfire Warmth, Healing Aura and Command Aura." % [
			HelpContentBuilder.get_hero_skill_count(), HelpContentBuilder.get_shared_ability_count(),
		]))
	return section


static func _section_map() -> Dictionary:
	var section: Dictionary = HelpContentBuilder._make_section(&"map")
	var cards: Array[Dictionary] = section["cards"] as Array[Dictionary]

	var tile_text: String = HelpContentBuilder.get_tile_size_text()
	var fog_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Unexplored ground", [], "Pure black",
			"Areas no unit or building has ever seen are pure black: terrain, scenery, resources and units are all hidden. Move a unit or building's vision into unexplored cells to explore them."),
		HelpContentBuilder._row("Explored ground", [], "Dimmed, static details stay visible",
			"Ground you have explored but do not currently see is dimmed by the fog veil. Static scenery (trees, rocks, props) and neutral static resources (trees, wood stacks, stone, gold, fish shoals) stay visible dimmed and can still be selected and gathered."),
		HelpContentBuilder._row("Enemies & wild animals", [], "Only in current vision",
			"Enemy units, live wild animals and enemy buildings are hidden outside your current vision; an enemy building you have seen leaves a last-seen ghost until the area is scouted again."),
		HelpContentBuilder._row("Scouting", [], "Vision matters",
			"Send Scouts, heroes or fast units into the black to explore terrain, resources and enemy movements. Watchtowers and Campfires extend your vision."),
		HelpContentBuilder._row("Game Setup rule", [], "Fog, explored start",
			"Game Setup can turn Fog of War off or start the map explored, so you can learn the map layout without scouting first."),
	]
	cards.append(HelpContentBuilder._card("Fog of war & vision", fog_rows))

	var terrain_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Mountains", [], "Impassable",
			"Steep rock peaks block all land movement and building placement. Route armies around them and use them as natural walls."),
		HelpContentBuilder._row("Hills", [], "Walkable high ground",
			"Rolling hills are walkable, buildable high ground: units path over them and buildings can stand on their slopes. Use them as scenic high ground beside contested resources."),
		HelpContentBuilder._row("Water & fords", [], "Land blocked, fords, bridges and filled ditches open",
			"Lakes, ponds and rivers block land units. Shallow fords across rivers are walkable and connect the map's land routes, and Wooden Bridges let land units walk across water. Filled ditches connected to a water edge are navigable by ships. Fish shoals live in lakes, ponds, oasis pools and open sea or ocean water, never rivers; ships and Fishing Boats travel open water."),
		HelpContentBuilder._row("Trees, wood stacks & resource nodes", [], "Block land movement",
			"Each standing tree occupies one 1×1 tile (%s m) and blocks land movement. Compact wood stacks sit on unique 1×1 tile cells and block too, as do stone and gold mine nodes, berry bushes, logs and other static resource nodes. Gather or deplete them to open a lane; felled logs keep blocking until harvested." % tile_text),
		HelpContentBuilder._row("Buildings are solid", [], "Completed land buildings block",
			"Completed land buildings are solid obstacles: land units cannot walk through them and paths route around their footprint. Construction sites, Fields, Docks and Shipyards do not block land units."),
		HelpContentBuilder._row("Walls, gates & towers", [], "Free-angle wall lines, wall/tower auto-snap, 2.2 m stone+ walls",
			"From the Feudal Age your Workers can place walls and gates freely at any position and angle (no tile grid): hold right mouse and drag (or mouse wheel) to rotate single placement, and left-drag draws a gap-free free-angle wall line. Walls, gates and defensive towers (Watchtower, Guard Tower, Ballista Tower, Grand Bastion — all 2.2 m square like stone+ walls) snap flush to each other: walls and gates snap to tower ends and perpendicular faces, towers snap to wall/gate ends and faces, and drag-line endpoints also snap to nearby walls and towers. Wooden walls stay 1.1 m wide and have no gate upgrade. Stone, Reinforced and Great walls are 2.2 m wide and can each be upgraded into their matching gate (Stone, Reinforced and Great Gates). A gate is two wall widths wide (4.4 m): upgrading an interior wall forms the gate together with its adjacent wall (both walls become the single gate), so wall-line endpoints cannot become gates. Walls can seal against trees and natural obstacles. Walls and closed gates block all land units; friendly units approaching open a gate automatically, then it closes once they pass. Enemies cannot trigger a gate. Stone and higher walls and gates can only be damaged by siege units, and breached walls leave permanent passage."),
		HelpContentBuilder._row("Ditches", [], "Drag-dig lines, fill from water, bridge over",
			"Ditches are drag-dug as free-angle lines just like walls: mouse wheel or hold right-drag rotates a single ditch segment and dragging chains ditch segments end-to-end. A dry ditch blocks land units. A ditch started at a water edge fills with water, and ships can sail through filled connected ditches. A Wooden Bridge can be built over a ditch so land units walk across it while ships pass through the water below."),
		HelpContentBuilder._row("Wooden bridges", [], "Water, land or over ditches, freely rotated, chainable",
			"Wooden Bridges can be built on water, on land or over a ditch, place freely without tile snapping at any angle (hold right-drag or mouse wheel rotates), can be drag-chained end-to-end like walls into a bridge line, and are walkable so land units can cross rivers, lakes, ponds and ditches."),
		HelpContentBuilder._row("Building placement & rotation", [], "Free placement · hold right mouse + drag, Shift+Q/E or wheel to rotate · tap right-click cancels",
			"Every building places freely at the exact cursor position with free yaw — there is no tile grid for any structure. While placing any building, press and hold right mouse and drag horizontally to rotate the preview continuously around the building; releasing right mouse keeps the rotated preview, while a right-click tap without dragging (or Esc) cancels placement. Shift+Q/E turns the preview in 15° steps, and the mouse wheel rotates 15° per step (5° with Shift) as a precision alternative. Buildings still cannot overlap water, mountains, resource nodes, other buildings or the map edge. Walls, gates and defensive towers near each other snap and align flush (including wall-line endpoints); wall/gate drags draw a free-angle line, walls can seal against trees and natural obstacles, and Wooden Bridges can be drag-chained end-to-end like walls. The placement ghost and its rotated footprint plate update live and turn red where a building cannot stand."),
	]
	cards.append(HelpContentBuilder._card("Terrain & obstacles", terrain_rows))

	cards.append(HelpContentBuilder._card("Territory capture sites", HelpContentBuilder.get_territory_sites(),
		"Stand land units inside a site ring to capture it. Workers and heroes count, and allies share progress. Captured sites pay resources and score, but victory is decided only by combat."))
	return section


# --- Section: Victory & Match Flow --------------------------------------------

static func _section_victory() -> Dictionary:
	var section: Dictionary = HelpContentBuilder._make_section(&"victory")
	var cards: Array[Dictionary] = section["cards"] as Array[Dictionary]

	var win_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Destroy the enemy Town Center", [], "Primary objective",
			"The skirmish objective strip names this goal. Break the enemy settlement and eliminate its defenders to win the match."),
		HelpContentBuilder._row("Territory score (optional rule)", [], "Resources and score only",
			"When territory rules are enabled, every captured site adds score each second and pays resources to its owning team. Sites never end the match: victory comes only from defeating the enemy."),
		HelpContentBuilder._row("Unlimited matches", [], "No match clock or sudden death",
			"Matches have no time limit and never end on a clock or on score; the HUD shows elapsed time only. There is no sudden death. Only combat elimination decides the winner."),
	]
	cards.append(HelpContentBuilder._card("How to win", win_rows,
		"The server decides the winner and all clients see the same result overlay."))

	var flow_rows: Array[Dictionary] = [
		HelpContentBuilder._action_row("Pause and resume", [&"cancel_action"],
			"Esc cancels placement or closes the open panel; otherwise it opens the pause menu. In local Skirmish the battle pauses; online matches keep running on the dedicated server while the menu is open. Resume returns to the match."),
		HelpContentBuilder._action_row("Help during a match", [&"toggle_help"],
			"Press %s to open this Help Codex in a match. In local Skirmish the battle pauses while it is open; online matches keep running on the dedicated server. Esc closes the codex. Rebind the Help key in Settings, Controls." % HelpContentBuilder.get_action_keys_text(&"toggle_help", "F1")),
		HelpContentBuilder._action_row("Pause menu", [&"cancel_action"],
			"In local Skirmish the pause menu holds Resume, Settings, Controls, Help, Restart Skirmish and Main Menu. Online it hides Restart Skirmish, offers Surrender when available and Main Menu leaves the room; the server simulation keeps running."),
		HelpContentBuilder._action_row("Restart skirmish", [&"restart_match"],
			"Local Skirmish: after the match ends, press Enter or use Restart Skirmish in the pause menu to start a fresh match. Online: use Ready for Rematch on the result panel when the room offers a rematch; Restart Skirmish is hidden."),
	]
	cards.append(HelpContentBuilder._card("Match flow & pause", flow_rows))

	var hud_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Objective strip", [], "Top centre",
			"Shows the current match objective, such as destroying the enemy Town Center."),
		HelpContentBuilder._row("Resource column & idle workers", [], "Left of the minimap",
			"Shows wood, stone, gold, food and population. The button above it selects idle Workers; hover a resource for gathering details."),
		HelpContentBuilder._row("Command menu", [], "Bottom band",
			"Context actions for the current selection: build, train, research, age advances, upgrades, hero skills, recall, Worker specializations and the combat log."),
		HelpContentBuilder._row("Inspect a tile or card", [], "Right-click",
			"Right-click a command-menu tile or the selection card to open a full-screen page with the unit, hero, building, technology, age, ability or Worker specialization details. Esc closes it first."),
		HelpContentBuilder._row("Minimap", [], "Bottom left",
			"Shows terrain, your units and buildings, visible enemies and territory sites."),
		HelpContentBuilder._row("World health bars", [], "Contextual, only when needed",
			"Bars appear above buildings while under construction, upgrading, damaged or just completed, and above soldiers that are selected, fighting, damaged or recently in combat. Full-health idle buildings stay clean; Workers, resource nodes and animals never show bars. The local hero's bar hides in hero mode because the hero card shows its health."),
		HelpContentBuilder._action_row("Combat log", [&"toggle_combat_log"],
			"Opens the combat log inside the command menu, newest entry first."),
		HelpContentBuilder._row("Stances & morale", [], "Orders tab / selection card",
			"Selecting a military unit exposes an Orders tab with Aggressive, Defend and Patrol stance tiles (the cycle key changes stance too). When the morale rule is enabled the selection card shows Steady, Shaken or Routed state with the morale bar value; routed units fall back to recover and report it in a toast."),
	]
	cards.append(HelpContentBuilder._card("Reading the HUD", hud_rows))
	return section
