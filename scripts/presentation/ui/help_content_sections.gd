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
			"Select your Workers and right-click trees, berry bushes, sheep, stone or gold. Workers carry the yield back to your Town Center."),
		HelpContentBuilder._row("2 · Build up", [], "Expand your camp",
			"Build a Resource Camp, House and Barracks. Your starting Town Center trains Workers and hosts age advances."),
		HelpContentBuilder._row("3 · Raise an army", [], "Train and counter",
			"Train Militia, Swordsmen, Spearmen, Archers and more. Check the Counters page to pick the right answer to the enemy roster."),
		HelpContentBuilder._row("4 · Take the field", [], "Hero action",
			"Your nation hero fights beside your army. Press %s for hero mode and %s for hero skills." % [
				HelpContentBuilder._join_or(hero_keys, "T"), HelpContentBuilder._join_or(skill_keys, "1"),
			]),
		HelpContentBuilder._row("5 · Win", [], "Destroy or outscore",
			"Destroy the enemy Town Center. When territory rules are enabled, capturing sites also scores toward victory."),
	]
	var quick_keys: Array[Dictionary] = [
		HelpContentBuilder._action_row("Right-click to move and gather", [&"command"],
			"Right-click ground to move; right-click a resource, enemy or foundation to gather, attack or help build."),
		HelpContentBuilder._action_row("Hero mode and skills", [&"toggle_hero_mode", &"hero_skill_mount", &"hero_skill_mend", &"hero_skill_retinue", &"hero_skill_nation"],
			"Toggle third-person hero mode and cast the four hero skills."),
		HelpContentBuilder._action_row("Help Codex", [&"toggle_help"], "Open this codex at any time in a match. Esc closes it."),
		HelpContentBuilder._action_row("Pause menu", [&"cancel_action"], "Cancel placement or open the pause menu to resume, restart or change settings."),
		HelpContentBuilder._action_row("Combat log", [&"toggle_combat_log"], "Open the combat log inside the command menu."),
	]
	(section["cards"] as Array[Dictionary]).append(
		HelpContentBuilder._card("Your first five minutes", steps)
	)
	(section["cards"] as Array[Dictionary]).append(
		HelpContentBuilder._card("Quick keys", quick_keys, "Key chips are read live from the current input bindings.")
	)
	var tips: Array[Dictionary] = [
		HelpContentBuilder._row("First-match tips", [], "Shown once",
			"A short tip card appears at the start of your first skirmish. Press Enter or click it to advance, or Esc to dismiss it. It does not repeat once completed."),
		HelpContentBuilder._row("Reading the HUD", [], "Top strip and bottom band",
			"The top strip shows the objective. The bottom band holds the minimap, your resources, the idle-worker button and the command menu for the current selection."),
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
		cards.append(HelpContentBuilder._card(String(group.get("name", "")), rows, String(group.get("note", ""))))
	return section


# --- Section: Economy ---------------------------------------------------------

static func _section_economy() -> Dictionary:
	var section: Dictionary = HelpContentBuilder._make_section(&"economy")
	var cards: Array[Dictionary] = section["cards"] as Array[Dictionary]
	var carry_keys: String = HelpContentBuilder.get_action_keys_text(&"carry_sheep", "Ctrl")

	var resource_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Wood", [], "Trees",
			"Chopped from trees. Every building, Farm, Field renewal and many repairs need wood."),
		HelpContentBuilder._row("Food", [], "Berries, sheep, game, fish, Farms, Fields",
			"Gathered from berry bushes, sheep, deer, boar and fish, or produced by Farms and Fields. Trains units and pays for age advances."),
		HelpContentBuilder._row("Stone", [], "Stone outcrops",
			"Mined from stone nodes. Fortifications, towers and Town Centers need it."),
		HelpContentBuilder._row("Gold", [], "Gold veins, Markets, trade and sites",
			"Mined from gold veins, or earned from Markets, Merchant Cogs and captured territory sites. Advanced units, technologies and later ages cost gold."),
		HelpContentBuilder._row("Population", [], "Town Centers, Houses and ages",
			"Each unit takes population. Town Centers and Houses raise the cap, and advancing ages adds more."),
	]
	cards.append(HelpContentBuilder._card("Resources", resource_rows))

	var gathering_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Gathering", [], "Right-click a resource",
			"Select Workers and right-click a tree, stone, gold node, berry bush, animal or carcass. Workers deliver to a completed Town Center or Resource Camp."),
		HelpContentBuilder._row("Sheep: slaughter", [], "Plain right-click",
			"Plain right-click on a live sheep orders Workers to slaughter it; the carcass then yields food."),
		HelpContentBuilder._row("Sheep: carry", HelpContentBuilder.get_action_keys(&"carry_sheep"), "Hold %s + right-click" % carry_keys,
			"Hold %s and right-click a live sheep to carry it instead of slaughtering it. The worker picks the sheep up and carries it at reduced speed; stop or retask the worker to drop it." % carry_keys),
		HelpContentBuilder._row("Hunting and fishing", [], "Deer, boar and fish",
			"Deer and boar are hunted like sheep. Only Fishing Boats, built at a Dock, can gather fish shoals."),
		HelpContentBuilder._row("Drop-offs", [], "Resource Camp",
			"Resource Camps accept wood, stone and gold and host economy research. Town Centers accept every resource."),
	]
	cards.append(HelpContentBuilder._card("Gathering & drop-offs", gathering_rows))

	var farm_rows: Array[Dictionary] = _economy_building_rows()
	cards.append(HelpContentBuilder._card("Farms, Fields & Trade", farm_rows,
		"Numbers come from the building and unit definitions in data/buildings and data/units."))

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
		rows.append(HelpContentBuilder._row(farm.display_name, [], "Passive food: %s per second" % HelpContentBuilder._format_number(farm.income_food_per_second),
			farm.role_summary))
	var field: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.field")
	if field != null:
		rows.append(HelpContentBuilder._row(field.display_name, [], "Capacity %d food · Renew %d wood" % [
			field.field_food_capacity, field.field_renew_wood_cost,
		], "%s Workers harvest the plot; when it runs dry it renews itself for wood." % field.role_summary))
	var market: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.market")
	if market != null:
		rows.append(HelpContentBuilder._row(market.display_name, [], "Passive gold: %s per second" % HelpContentBuilder._format_number(market.income_gold_per_second),
			market.role_summary))
	var bazaar: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.bazaar")
	if bazaar != null and market != null:
		rows.append(HelpContentBuilder._row(bazaar.display_name, [], "Market upgrade",
			"%s Passive gold: %s per second." % [bazaar.role_summary, HelpContentBuilder._format_number(bazaar.income_gold_per_second)]))
	var cog: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.merchant_cog")
	if cog != null and cog.trade_gold_per_second > 0.0:
		rows.append(HelpContentBuilder._row(cog.display_name, [], "Trade: %s gold per second" % HelpContentBuilder._format_number(cog.trade_gold_per_second),
			"A trade ship built at the Dock. Each living Merchant Cog adds %s gold per second to your income." % HelpContentBuilder._format_number(cog.trade_gold_per_second)))
	if rows.is_empty():
		rows.append(HelpContentBuilder._row("Farms and Markets", [], "Food and gold income",
			"Farms and Fields produce food, Markets and Merchant Cogs produce gold, and captured sites add more."))
	return rows

static func _section_ages() -> Dictionary:
	var section: Dictionary = HelpContentBuilder._make_section(&"ages")
	var cards: Array[Dictionary] = section["cards"] as Array[Dictionary]
	var ages: Array[Dictionary] = HelpContentBuilder.get_ages()

	var age_rows: Array[Dictionary] = []
	for age: Dictionary in ages:
		var detail: String = String(age.get("description", ""))
		var requirements: Array = age.get("required_building_names", []) as Array
		if not requirements.is_empty():
			detail += " Requires: %s." % ", ".join(PackedStringArray(requirements))
		age_rows.append(HelpContentBuilder._row(
			"%d · %s" % [int(age.get("order", 0)), String(age.get("display_name", ""))],
			[], String(age.get("value", "")), detail
		))
	cards.append(HelpContentBuilder._card("The four ages", age_rows,
		"Advance in order: Outpost, Feudal, Castle and Imperial. Costs and times come from data/ages."))

	var advance_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Where to advance", [], "Town Center",
			"Select your completed Town Center and open the Age tab in the command menu to see the next age, its cost and its requirements."),
		HelpContentBuilder._row("Requirements", [], "Buildings and cost",
			"Own the required buildings and pay the age cost. The advance runs on its own timer and completes automatically."),
		HelpContentBuilder._row("Perks", [], "Population and bonuses",
			"Each age grants its listed population bonus and combat, gathering or fortification multipliers, and unlocks new units, buildings and technologies."),
		HelpContentBuilder._row("Starting Age", [], "Chosen in Game Setup",
			"Game Setup lets you start a match in Outpost, Feudal, Castle or Imperial Age."),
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
			"Hold right mouse to aim, left-click to shoot with a ranged hero or strike in a melee cone. A strike that hits nothing shows a miss notice."
		),
		HelpContentBuilder._action_row(
			"Cast hero skills", [&"hero_skill_mount", &"hero_skill_mend", &"hero_skill_retinue", &"hero_skill_nation"],
			"The third-person skill bar and the Hero tab of your selected hero show cooldowns, target state and key hints."
		),
	]
	cards.append(HelpContentBuilder._card("Hero mode", mode_rows,
		"Every nation starts each skirmish with its own hero. Heroes count as normal selectable units in the RTS view and cost no population."))

	var skill_rows: Array[Dictionary] = []
	for entry: Dictionary in HelpContentBuilder.get_hero_skill_abilities():
		skill_rows.append(HelpContentBuilder._row(
			String(entry.get("display_name", "")), entry.get("keys", []) as Array,
			String(entry.get("summary", "")), String(entry.get("detail", ""))
		))
	cards.append(HelpContentBuilder._card("Hero skills: keys 1 to 4", skill_rows,
		"Skill names, descriptions, cooldowns and magnitudes are loaded from data/abilities."))

	cards.append(HelpContentBuilder._card("Nation heroes", HelpContentBuilder.get_hero_roster(),
		"Nation heroes and their nation skills come from data/nations, data/heroes and data/abilities."))

	var recall_cost_text: String = "150 gold + 100 food"
	for nation_id: StringName in NationRegistry.get_nation_ids():
		var hero: HeroDefinition = NationHeroCatalog.get_nation_hero_definition_by_id(nation_id)
		if hero != null:
			if hero.has_method("get_recall_cost"):
				var raw_recall: Variant = hero.call("get_recall_cost")
				if raw_recall is Dictionary:
					recall_cost_text = HelpContentBuilder.format_cost(raw_recall as Dictionary)
			break
	var progression_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Paid recall at the Town Center", [], recall_cost_text,
			"A fallen hero stays down until you pay to recall them at your completed Town Center. Select the Town Center and open the Hero tab, or confirm the recall prompt. The cost is charged once; if no free spot exists beside the Town Center it is refunded."),
		HelpContentBuilder._row("Hero health, speed and attack", [], "Listed per nation hero",
			"Each hero has its own health, movement speed, attack damage, melee or ranged profile and nation skill. Nation bonuses apply on top."),
		HelpContentBuilder._row("Levels, relics and XP", [], "Codex data only",
			"Hero data defines a maximum level of 10, three relic slots and a starting relic per hero (for example Sunstone or Aegis Shard). Experience gain and relic pickups are not yet active in skirmish matches."),
	]
	cards.append(HelpContentBuilder._card("Recall, levels & relics", progression_rows))

	var shared_rows: Array[Dictionary] = []
	for entry: Dictionary in HelpContentBuilder.get_shared_ability_abilities():
		shared_rows.append(HelpContentBuilder._row(
			String(entry.get("display_name", "")), [], String(entry.get("summary", "")),
			String(entry.get("detail", ""))
		))
	cards.append(HelpContentBuilder._card("Ability catalogue", shared_rows,
		"Shared ability definitions from data/abilities beyond the seven hero skills. Some are building or unit auras such as Campfire Warmth, Healing Aura and Command Aura."))
	return section

static func _section_map() -> Dictionary:
	var section: Dictionary = HelpContentBuilder._make_section(&"map")
	var cards: Array[Dictionary] = section["cards"] as Array[Dictionary]

	var fog_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Fog of War", [], "On by default in Game Setup",
			"Unexplored ground is black and explored ground that is out of sight is dimmed. Enemy units and neutral sites are hidden unless one of your units or buildings sees them."),
		HelpContentBuilder._row("Scouting", [], "Vision matters",
			"Send Scouts, heroes or fast units ahead to reveal terrain, resource nodes and enemy movements. Watchtowers and Campfires extend your vision."),
		HelpContentBuilder._row("Game Setup rule", [], "Fog, explored start",
			"Game Setup can turn Fog of War off or start the map explored, so you can learn the map layout without scouting first."),
	]
	cards.append(HelpContentBuilder._card("Fog of war & vision", fog_rows))

	var terrain_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Mountains", [], "Impassable",
			"Steep rock peaks block all land movement and building placement. Route armies around them and use them as natural walls."),
		HelpContentBuilder._row("Hills", [], "Walkable high ground",
			"Rolling hills and elevations are walkable and give clear sightlines across the valley. Units climb gentle slopes at normal speed."),
		HelpContentBuilder._row("Water & fords", [], "Land blocked, fords open",
			"Lakes, ponds and rivers block land units. Shallow fords across rivers are walkable and connect the map's land routes. Warships and Fishing Boats travel on open water."),
		HelpContentBuilder._row("Trees, rocks & resource nodes", [], "Block land movement",
			"Standing trees, stone, gold and other static resource nodes block land movement. Gather or deplete them to open a lane; felled logs keep blocking until harvested or cleared."),
		HelpContentBuilder._row("Walls & gates", [], "Wall lines, gate upgrades",
			"From the Feudal Age your Workers can drag wall lines (Wooden, Stone, Reinforced and Great Walls). Walls can be upgraded into matching gates that open for friendly units while blocking enemies."),
		HelpContentBuilder._row("Building placement", [], "Valid ground only",
			"Buildings cannot overlap water, mountains, resource nodes, other buildings or the map edge. The placement ghost turns red where a building cannot stand."),
	]
	cards.append(HelpContentBuilder._card("Terrain & obstacles", terrain_rows))

	cards.append(HelpContentBuilder._card("Territory capture sites", HelpContentBuilder.get_territory_sites(),
		"Stand land units inside a site ring to capture it. Workers and heroes count, and allies share progress. Territory scoring is enabled by the optional territory match rule."))
	return section


# --- Section: Victory & Match Flow --------------------------------------------

static func _section_victory() -> Dictionary:
	var section: Dictionary = HelpContentBuilder._make_section(&"victory")
	var cards: Array[Dictionary] = section["cards"] as Array[Dictionary]

	var win_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Destroy the enemy Town Center", [], "Primary objective",
			"The skirmish objective strip names this goal. Break the enemy settlement and eliminate its defenders to win the match."),
		HelpContentBuilder._row("Territory score (optional rule)", [], "Capture and hold sites",
			"When territory rules are enabled, every captured site adds score each second and pays resources to its owning team. The first team to reach the score target wins."),
		HelpContentBuilder._row("Time limit and sudden death (optional rule)", [], "Score decides",
			"When the time limit expires, the team with the highest score wins. A tie at the score target or at time enters sudden death: the next completed capture or score lead decides the match."),
	]
	cards.append(HelpContentBuilder._card("How to win", win_rows,
		"The server decides the winner and all clients see the same result overlay."))

	var flow_rows: Array[Dictionary] = [
		HelpContentBuilder._action_row("Pause and resume", [&"cancel_action"],
			"Esc cancels placement or closes the open panel; otherwise it opens the pause menu and pauses the battle. Resume returns to the match."),
		HelpContentBuilder._action_row("Help during a match", [&"toggle_help"],
			"Press F1 to open this Help Codex in a match; the battle pauses while it is open. Esc closes the codex."),
		HelpContentBuilder._action_row("Pause menu", [&"cancel_action"],
			"The pause menu holds Resume, Settings, Controls, Help, Restart Skirmish and Main Menu."),
		HelpContentBuilder._action_row("Restart skirmish", [&"restart_match"],
			"After the match ends, press Enter or use Restart Skirmish in the pause menu to start a fresh match."),
	]
	cards.append(HelpContentBuilder._card("Match flow & pause", flow_rows))

	var hud_rows: Array[Dictionary] = [
		HelpContentBuilder._row("Objective strip", [], "Top centre",
			"Shows the current match objective, such as destroying the enemy Town Center."),
		HelpContentBuilder._row("Resource column & idle workers", [], "Left of the minimap",
			"Shows wood, stone, gold, food and population. The button above it selects idle Workers; hover a resource for gathering details."),
		HelpContentBuilder._row("Command menu", [], "Bottom band",
			"Context actions for the current selection: build, train, research, age advances, upgrades, hero skills, recall, Worker specializations and the combat log."),
		HelpContentBuilder._row("Minimap", [], "Bottom left",
			"Shows terrain, your units and buildings, visible enemies and territory sites."),
		HelpContentBuilder._action_row("Combat log", [&"toggle_combat_log"],
			"Opens the combat log inside the command menu, newest entry first."),
	]
	cards.append(HelpContentBuilder._card("Reading the HUD", hud_rows))
	return section
