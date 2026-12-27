class_name IconPropFactory
extends RefCounted
## Builds primitive-only low-poly 3D icon props for command-menu tiles that have
## no dedicated world model: worker specializations (worker model + tool accent),
## ages (monument/banner/crown props), plus delegation to
## [IconPropEmblemFactory] for technologies, actions, stances and resources.
##
## Presentation only: every returned node is a fresh Node3D containing only
## Node3D pivots and MeshInstance3D primitives. Callers own and free them.

const TECH_PROP_KEYS: Array[StringName] = [
	&"tech.agriculture", &"tech.bronze_weapons", &"tech.fletching", &"tech.husbandry",
	&"tech.masonry", &"tech.toolmaking", &"tech.iron_weapons", &"tech.bodkin_arrow",
	&"tech.scale_armor", &"tech.conscription", &"tech.castle_engineering", &"tech.veteran_arms",
	&"tech.volley_tactics", &"tech.imperial_guard", &"tech.imperial_logistics", &"tech.chain_mail",
	&"tech.hunting_tactics", &"tech.arms_mastery", &"tech.engineering_corps",
	&"tech.imperial_administration",
]

const AGE_PROP_KEYS: Array[StringName] = [
	&"age.outpost", &"age.feudal", &"age.castle", &"age.imperial",
]

const WORKER_PROP_KEYS: Array[StringName] = [
	&"worker.farmer", &"worker.miner", &"worker.builder", &"worker.lumberjack",
	&"worker.fisherman", &"worker.trader", &"worker.scholar",
]

const ACTION_PROP_KEYS: Array[StringName] = [
	&"action.build", &"action.train", &"action.drill", &"action.specialize",
	&"action.focus", &"action.stop", &"action.research", &"action.upgrade",
	&"action.hud_toggle", &"action.log", &"action.help", &"action.prev",
	&"action.next", &"action.close", &"action.lock",
]

const STANCE_PROP_KEYS: Array[StringName] = [
	&"stance.aggressive", &"stance.defend", &"stance.patrol",
]

const RESOURCE_PROP_KEYS: Array[StringName] = [
	&"resource.wood", &"resource.stone", &"resource.gold", &"resource.food",
	&"resource.population", &"resource.berry", &"resource.sheep",
	&"resource.deer", &"resource.boar", &"resource.fish",
]


## Maps any icon key to a deterministic prop descriptor
## [code]{"prop": StringName, "variant": int}[/code]. Unknown keys resolve to a
## category-appropriate generic emblem so a rendered client never lacks a 3D icon.
static func resolve_prop(key: StringName) -> Dictionary:
	var text: String = String(key)
	if text.begins_with("tech."):
		if TECH_PROP_KEYS.has(key):
			return {"prop": key, "variant": 0}
		return {"prop": &"tech.generic", "variant": absi(text.hash())}
	if text.begins_with("age."):
		if AGE_PROP_KEYS.has(key):
			return {"prop": key, "variant": 0}
		return {"prop": &"age.generic", "variant": absi(text.hash())}
	if text.begins_with("specialization."):
		var worker_key: StringName = StringName(text.trim_prefix("specialization."))
		if WORKER_PROP_KEYS.has(worker_key):
			return {"prop": worker_key, "variant": 0}
		return {"prop": &"worker.generic", "variant": absi(text.hash())}
	if text.begins_with("worker."):
		if WORKER_PROP_KEYS.has(key):
			return {"prop": key, "variant": 0}
		return {"prop": &"worker.generic", "variant": absi(text.hash())}
	if text.begins_with("action."):
		if ACTION_PROP_KEYS.has(key):
			return {"prop": key, "variant": 0}
		return {"prop": &"action.generic", "variant": absi(text.hash())}
	if text.begins_with("stance."):
		if STANCE_PROP_KEYS.has(key):
			return {"prop": key, "variant": 0}
		return {"prop": &"stance.defend", "variant": absi(text.hash())}
	if text.begins_with("resource."):
		if RESOURCE_PROP_KEYS.has(key):
			return {"prop": key, "variant": 0}
		return {"prop": &"resource.generic", "variant": absi(text.hash())}
	return {"prop": &"generic", "variant": absi(text.hash())}


## True when [param key] is a category handled by this factory (never plain
## building/unit model keys).
static func handles_key(key: StringName) -> bool:
	var text: String = String(key)
	return text.begins_with("tech.") or text.begins_with("age.") \
		or text.begins_with("worker.") or text.begins_with("specialization.") \
		or text.begins_with("action.") or text.begins_with("stance.") \
		or text.begins_with("resource.")


## Builds the icon prop for [param prop_key] (as returned by [method resolve_prop]).
static func build(prop_key: StringName, variant: int = 0) -> Node3D:
	var text: String = String(prop_key)
	if text.begins_with("tech.") or text.begins_with("action.") \
			or text.begins_with("stance.") or text.begins_with("resource."):
		return IconPropEmblemFactory.build(prop_key, variant)
	if prop_key == &"age.outpost":
		return _build_age_outpost()
	if prop_key == &"age.feudal":
		return _build_age_feudal()
	if prop_key == &"age.castle":
		return _build_age_castle()
	if prop_key == &"age.imperial":
		return _build_age_imperial()
	if prop_key == &"age.generic":
		return _build_age_generic(variant)
	if prop_key == &"worker.generic":
		return _build_worker_prop(&"worker.builder", variant)
	return _build_worker_prop(prop_key, variant)


## Adds the shared low round display plinth used by emblem props.
static func add_pedestal(root: Node3D, radius: float = 0.58, height: float = 0.12, mat_id: StringName = &"stone_dark") -> Node3D:
	var base: Node3D = PlaceholderPalette.group(root, "Pedestal")
	PlaceholderPalette.cylinder(base, mat_id, radius * 0.94, radius, height, Vector3(0.0, height * 0.5, 0.0), Vector3.ZERO, 10, "BaseDisc")
	PlaceholderPalette.cylinder(base, &"gold_dark", radius * 0.80, radius * 0.84, height * 0.35, Vector3(0.0, height + height * 0.12, 0.0), Vector3.ZERO, 10, "BaseTrim")
	return base


static func _new_root(node_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	return root


static func _build_age_generic(variant: int) -> Node3D:
	match posmod(variant, 3):
		0:
			return _build_age_feudal()
		1:
			return _build_age_castle()
		_:
			return _build_age_imperial()


# --- Ages -------------------------------------------------------------------

static func _build_age_outpost() -> Node3D:
	var root: Node3D = _new_root("IconProp_age_outpost")
	add_pedestal(root, 0.62, 0.12, &"wood_dark")
	# Palisade watch post with a single frontier banner and a campfire.
	PlaceholderPalette.cylinder(root, &"wood", 0.07, 0.09, 1.55, Vector3(0.0, 0.90, -0.05), Vector3.ZERO, 6, "Post")
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.72, 0.10, 0.10), Vector3(0.0, 1.32, -0.05), Vector3.ZERO, "Crossbar")
	PlaceholderPalette.box(root, &"cloth_red", Vector3(0.46, 0.34, 0.05), Vector3(0.27, 1.44, -0.05), Vector3(0.0, 0.0, -4.0), "Banner")
	PlaceholderPalette.prism(root, &"cloth_red", Vector3(0.22, 0.24, 0.05), Vector3(0.61, 1.44, -0.05), Vector3(0.0, 0.0, -4.0), 0.0, "BannerTip")
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.10, 0.07), Vector3(0.25, 1.44, -0.01), Vector3.ZERO, "BannerStud")
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.05, 0.07, 0.62, Vector3(-0.42, 0.45, 0.30), Vector3(0.0, 0.0, -18.0), 5, "StakeL")
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.05, 0.07, 0.62, Vector3(0.42, 0.45, 0.30), Vector3(0.0, 0.0, 18.0), 5, "StakeR")
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.05, 0.06, 0.50, Vector3(0.0, 0.34, 0.40), Vector3(12.0, 0.0, 0.0), 5, "StakeMid")
	PlaceholderPalette.prism(root, &"ember_red", Vector3(0.36, 0.34, 0.30), Vector3(0.0, 0.40, 0.10), Vector3.ZERO, 0.5, "Flame")
	PlaceholderPalette.sphere(root, &"flame_yellow", 0.13, 0.26, Vector3(0.0, 0.42, 0.12), Vector3.ZERO, 6, 3, "FlameCore")
	return root


static func _build_age_feudal() -> Node3D:
	var root: Node3D = _new_root("IconProp_age_feudal")
	add_pedestal(root, 0.62, 0.12, &"stone_dark")
	# Stone keep tower with battlements and a blue-gold banner.
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.78, 1.18, 0.78), Vector3(0.0, 0.71, 0.0), Vector3.ZERO, "Keep")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.86, 0.14, 0.86), Vector3(0.0, 0.19, 0.0), Vector3.ZERO, "KeepPlinth")
	PlaceholderPalette.box(root, &"stone", Vector3(0.94, 0.16, 0.94), Vector3(0.0, 1.37, 0.0), Vector3.ZERO, "Parapet")
	for ix: int in range(3):
		for iz: int in range(3):
			if ix == 1 and iz == 1:
				continue
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.20, 0.22, 0.20),
				Vector3(-0.31 + 0.31 * float(ix), 1.54, -0.31 + 0.31 * float(iz)), Vector3.ZERO, "Merlon")
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.26, 0.44, 0.06), Vector3(0.0, 0.44, 0.40), Vector3.ZERO, "Gate")
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.34, 0.24, 0.05), Vector3(0.0, 1.02, 0.42), Vector3.ZERO, "Banner")
	PlaceholderPalette.sphere(root, &"gold_bright", 0.11, 0.22, Vector3(0.0, 1.02, 0.45), Vector3.ZERO, 6, 3, "BannerStar")
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.035, 0.04, 1.05, Vector3(0.36, 1.75, -0.20), Vector3.ZERO, 5, "FlagPole")
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.44, 0.30, 0.05), Vector3(0.58, 2.08, -0.20), Vector3.ZERO, "Flag")
	PlaceholderPalette.box(root, &"gold", Vector3(0.09, 0.09, 0.06), Vector3(0.40, 2.08, -0.16), Vector3.ZERO, "FlagStud")
	return root


static func _build_age_castle() -> Node3D:
	var root: Node3D = _new_root("IconProp_age_castle")
	add_pedestal(root, 0.66, 0.13, &"rock_dark")
	# Fortified gatehouse keep with four corner turrets and slate roofs.
	PlaceholderPalette.box(root, &"stone", Vector3(0.92, 1.22, 0.86), Vector3(0.0, 0.74, 0.0), Vector3.ZERO, "Keep")
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.02, 0.16, 0.96), Vector3(0.0, 1.38, 0.0), Vector3.ZERO, "Parapet")
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.52, 0.08), Vector3(0.0, 0.40, 0.44), Vector3.ZERO, "Gate")
	PlaceholderPalette.prism(root, &"stone_dark", Vector3(0.34, 0.20, 0.10), Vector3(0.0, 0.74, 0.44), Vector3.ZERO, 0.5, "Arch")
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			PlaceholderPalette.cylinder(root, &"stone_light", 0.19, 0.22, 1.55,
				Vector3(sx * 0.52, 0.90, sz * 0.48), Vector3.ZERO, 8, "Turret")
			PlaceholderPalette.cylinder(root, &"roof_slate", 0.0, 0.27, 0.40,
				Vector3(sx * 0.52, 1.88, sz * 0.48), Vector3.ZERO, 8, "TurretRoof")
			PlaceholderPalette.box(root, &"gold", Vector3(0.07, 0.07, 0.07),
				Vector3(sx * 0.52, 2.12, sz * 0.48), Vector3.ZERO, "Finial")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.20, 0.26, 0.06), Vector3(-0.34, 1.06, 0.44), Vector3.ZERO, "WindowL")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.20, 0.26, 0.06), Vector3(0.34, 1.06, 0.44), Vector3.ZERO, "WindowR")
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.035, 0.04, 0.80, Vector3(0.0, 1.86, -0.10), Vector3.ZERO, 5, "FlagPole")
	PlaceholderPalette.box(root, &"crimson", Vector3(0.44, 0.28, 0.05), Vector3(0.22, 2.14, -0.10), Vector3.ZERO, "Flag")
	PlaceholderPalette.box(root, &"gold", Vector3(0.09, 0.09, 0.06), Vector3(0.04, 2.14, -0.06), Vector3.ZERO, "FlagStud")
	return root


static func _build_age_imperial() -> Node3D:
	var root: Node3D = _new_root("IconProp_age_imperial")
	add_pedestal(root, 0.66, 0.13, &"stone_dark")
	# Marble plinth, crimson cushion and a tall imperial crown.
	PlaceholderPalette.box(root, &"plaster", Vector3(0.78, 0.36, 0.62), Vector3(0.0, 0.31, 0.0), Vector3.ZERO, "Plinth")
	PlaceholderPalette.box(root, &"gold", Vector3(0.84, 0.08, 0.68), Vector3(0.0, 0.50, 0.0), Vector3.ZERO, "PlinthTrim")
	PlaceholderPalette.sphere(root, &"crimson", 0.38, 0.28, Vector3(0.0, 0.57, 0.0), Vector3.ZERO, 8, 4, "Cushion")
	PlaceholderPalette.cylinder(root, &"gold", 0.40, 0.44, 0.30, Vector3(0.0, 0.86, 0.0), Vector3.ZERO, 10, "CrownBand")
	PlaceholderPalette.torus(root, &"gold_bright", 0.33, 0.45, Vector3(0.0, 1.00, 0.0), Vector3.ZERO, 10, 5, "CrownRim")
	for index: int in range(6):
		var angle: float = TAU * float(index) / 6.0
		var px: float = sin(angle) * 0.36
		var pz: float = cos(angle) * 0.36
		PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.16, 0.34, 0.10),
			Vector3(px, 1.22, pz), Vector3(0.0, rad_to_deg(angle), 0.0), 0.5, "Spike")
		PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.11,
			Vector3(px, 1.42, pz), Vector3.ZERO, 6, 3, "SpikeTip")
	PlaceholderPalette.sphere(root, &"crimson", 0.08, 0.16, Vector3(0.0, 0.88, 0.44), Vector3.ZERO, 6, 3, "FrontGem")
	PlaceholderPalette.sphere(root, &"team_blue", 0.07, 0.14, Vector3(0.41, 0.88, 0.0), Vector3.ZERO, 6, 3, "SideGem")
	PlaceholderPalette.sphere(root, &"royal_purple", 0.07, 0.14, Vector3(-0.41, 0.88, 0.0), Vector3.ZERO, 6, 3, "SideGemL")
	return root


# --- Worker specializations (real worker model + tool accent) ---------------

static func _build_worker_prop(worker_key: StringName, _variant: int) -> Node3D:
	var root: Node3D = _new_root("IconProp_%s" % String(worker_key).replace(".", "_"))
	add_pedestal(root, 0.66, 0.10, &"wood_dark")
	var worker: Node3D = PlaceholderModelFactory.build_character_model(&"unit.worker")
	if worker != null:
		worker.name = "WorkerModel"
		worker.position = Vector3(-0.22, 0.10, 0.0)
		worker.rotation_degrees = Vector3(0.0, -18.0, 0.0)
		worker.scale = Vector3(0.94, 0.94, 0.94)
		root.add_child(worker)
	var tool: Node3D = PlaceholderPalette.group(root, "ToolAccent")
	match worker_key:
		&"worker.farmer":
			_build_farmer_tool(tool)
		&"worker.miner":
			_build_miner_tool(tool)
		&"worker.lumberjack":
			_build_lumberjack_tool(tool)
		&"worker.fisherman":
			_build_fisherman_tool(tool)
		&"worker.trader":
			_build_trader_tool(tool)
		&"worker.scholar":
			_build_scholar_tool(tool)
		_:
			_build_builder_tool(tool)
	return root


static func _build_farmer_tool(tool: Node3D) -> void:
	# Pitchfork leaning beside a golden wheat sheaf.
	PlaceholderPalette.cylinder(tool, &"wood", 0.045, 0.05, 1.35, Vector3(0.52, 0.80, 0.10), Vector3(0.0, 0.0, -12.0), 5, "ForkShaft")
	PlaceholderPalette.box(tool, &"steel_light", Vector3(0.34, 0.07, 0.07), Vector3(0.66, 1.46, 0.10), Vector3(0.0, 0.0, -12.0), "ForkHead")
	for offset: float in [-0.14, 0.0, 0.14]:
		PlaceholderPalette.cylinder(tool, &"steel_light", 0.025, 0.04, 0.28,
			Vector3(0.66 + offset * 0.97, 1.58 + offset * 0.21, 0.10), Vector3(0.0, 0.0, -12.0), 5, "ForkTine")
	for index: int in range(4):
		var angle: float = TAU * float(index) / 4.0
		PlaceholderPalette.cylinder(tool, &"hay", 0.06, 0.07, 0.78,
			Vector3(-0.52 + cos(angle) * 0.09, 0.48, 0.30 + sin(angle) * 0.09),
			Vector3(sin(angle) * 9.0, 0.0, -cos(angle) * 9.0), 5, "WheatStalk")
		PlaceholderPalette.sphere(tool, &"gold_ore", 0.075, 0.16,
			Vector3(-0.52 + cos(angle) * 0.15, 0.92, 0.30 + sin(angle) * 0.15), Vector3.ZERO, 5, 3, "WheatHead")
	PlaceholderPalette.cylinder(tool, &"crimson", 0.16, 0.16, 0.10, Vector3(-0.52, 0.46, 0.30), Vector3.ZERO, 8, "SheafTie")


static func _build_miner_tool(tool: Node3D) -> void:
	# Pickaxe embedded in a glowing gold ore chunk.
	PlaceholderPalette.cylinder(tool, &"wood", 0.05, 0.055, 1.25, Vector3(0.56, 0.84, 0.06), Vector3(0.0, 0.0, -24.0), 5, "PickShaft")
	PlaceholderPalette.box(tool, &"steel_light", Vector3(0.62, 0.10, 0.10), Vector3(0.82, 1.44, 0.06), Vector3(0.0, 0.0, 24.0), "PickHead")
	PlaceholderPalette.prism(tool, &"steel", Vector3(0.14, 0.32, 0.10), Vector3(1.07, 1.30, 0.06), Vector3(0.0, 0.0, -66.0), 0.5, "PickPointR")
	PlaceholderPalette.prism(tool, &"steel", Vector3(0.14, 0.32, 0.10), Vector3(0.57, 1.56, 0.06), Vector3(0.0, 0.0, -66.0), 0.5, "PickPointL")
	PlaceholderPalette.sphere(tool, &"gold_ore", 0.26, 0.46, Vector3(-0.50, 0.32, 0.32), Vector3.ZERO, 6, 3, "OreChunk")
	PlaceholderPalette.sphere(tool, &"gold_ore_bright", 0.12, 0.22, Vector3(-0.36, 0.42, 0.44), Vector3.ZERO, 5, 3, "OreSpark")
	PlaceholderPalette.box(tool, &"rock_dark", Vector3(0.30, 0.22, 0.26), Vector3(-0.64, 0.20, 0.14), Vector3(0.0, 24.0, 0.0), "Rock")


static func _build_builder_tool(tool: Node3D) -> void:
	# Mason's hammer over a small stack of planks and a stone block.
	PlaceholderPalette.cylinder(tool, &"wood", 0.055, 0.06, 1.10, Vector3(0.58, 0.74, 0.06), Vector3(0.0, 0.0, -16.0), 5, "HammerHandle")
	PlaceholderPalette.box(tool, &"steel_light", Vector3(0.46, 0.22, 0.22), Vector3(0.74, 1.28, 0.06), Vector3(0.0, 0.0, -16.0), "HammerHead")
	PlaceholderPalette.box(tool, &"wood_light", Vector3(0.52, 0.10, 0.34), Vector3(-0.48, 0.21, 0.26), Vector3(0.0, 10.0, 0.0), "PlankA")
	PlaceholderPalette.box(tool, &"plank", Vector3(0.48, 0.10, 0.32), Vector3(-0.50, 0.31, 0.28), Vector3(0.0, -8.0, 0.0), "PlankB")
	PlaceholderPalette.box(tool, &"stone_light", Vector3(0.34, 0.26, 0.30), Vector3(-0.46, 0.49, 0.26), Vector3(0.0, 14.0, 0.0), "Brick")


static func _build_lumberjack_tool(tool: Node3D) -> void:
	# Felling axe resting on a cut log.
	PlaceholderPalette.cylinder(tool, &"wood", 0.05, 0.055, 1.30, Vector3(0.58, 0.82, 0.06), Vector3(0.0, 0.0, -18.0), 5, "AxeHandle")
	PlaceholderPalette.box(tool, &"steel_light", Vector3(0.42, 0.30, 0.08), Vector3(0.78, 1.36, 0.06), Vector3(0.0, 0.0, -18.0), "AxeHead")
	PlaceholderPalette.prism(tool, &"steel", Vector3(0.30, 0.34, 0.07), Vector3(1.00, 1.31, 0.06), Vector3(0.0, 0.0, -108.0), 0.35, "AxeEdge")
	PlaceholderPalette.cylinder(tool, &"bark", 0.24, 0.24, 0.72, Vector3(-0.46, 0.34, 0.28), Vector3(0.0, 0.0, 90.0), 8, "Log")
	PlaceholderPalette.cylinder(tool, &"log_end", 0.20, 0.20, 0.05, Vector3(-0.46, 0.34, 0.645), Vector3(90.0, 0.0, 0.0), 8, "LogEnd")
	PlaceholderPalette.cylinder(tool, &"bark", 0.19, 0.19, 0.62, Vector3(-0.46, 0.62, 0.20), Vector3(0.0, 0.0, 90.0), 8, "LogTop")


static func _build_fisherman_tool(tool: Node3D) -> void:
	# Fishing rod with line and a bucket.
	PlaceholderPalette.cylinder(tool, &"wood_light", 0.035, 0.045, 1.50, Vector3(0.52, 0.86, 0.06), Vector3(0.0, 0.0, 20.0), 5, "Rod")
	PlaceholderPalette.box(tool, &"rope", Vector3(0.025, 0.72, 0.025), Vector3(0.82, 1.02, 0.06), Vector3(0.0, 0.0, 0.0), "Line")
	PlaceholderPalette.sphere(tool, &"fish_blue", 0.13, 0.24, Vector3(0.82, 0.66, 0.06), Vector3(0.0, 0.0, 20.0), 6, 3, "Catch")
	PlaceholderPalette.cylinder(tool, &"wood", 0.22, 0.17, 0.42, Vector3(-0.48, 0.31, 0.30), Vector3.ZERO, 8, "Bucket")
	PlaceholderPalette.torus(tool, &"steel_dark", 0.17, 0.23, Vector3(-0.48, 0.52, 0.30), Vector3.ZERO, 8, 4, "BucketRim")
	PlaceholderPalette.torus(tool, &"rope", 0.15, 0.20, Vector3(-0.48, 0.74, 0.30), Vector3(90.0, 0.0, 0.0), 8, 4, "BucketHandle")


static func _build_trader_tool(tool: Node3D) -> void:
	# Coin stack beside a trade crate.
	PlaceholderPalette.box(tool, &"wood", Vector3(0.46, 0.40, 0.42), Vector3(0.56, 0.30, 0.14), Vector3(0.0, -14.0, 0.0), "Crate")
	PlaceholderPalette.box(tool, &"wood_dark", Vector3(0.50, 0.08, 0.46), Vector3(0.56, 0.51, 0.14), Vector3(0.0, -14.0, 0.0), "CrateLid")
	PlaceholderPalette.box(tool, &"gold_dark", Vector3(0.10, 0.42, 0.44), Vector3(0.56, 0.30, 0.14), Vector3(0.0, -14.0, 0.0), "CrateStrap")
	for index: int in range(5):
		PlaceholderPalette.cylinder(tool, &"gold_bright" if index % 2 == 0 else &"gold",
			0.16, 0.16, 0.06, Vector3(-0.48, 0.16 + 0.06 * float(index), 0.30), Vector3.ZERO, 10, "Coin")
	PlaceholderPalette.sphere(tool, &"gold_ore_bright", 0.10, 0.20, Vector3(-0.48, 0.56, 0.30), Vector3.ZERO, 6, 3, "CoinGlint")


static func _build_scholar_tool(tool: Node3D) -> void:
	# Open tome on a lectern with a rolled scroll.
	PlaceholderPalette.cylinder(tool, &"wood_dark", 0.07, 0.09, 0.78, Vector3(0.56, 0.49, 0.04), Vector3.ZERO, 6, "Stand")
	PlaceholderPalette.box(tool, &"wood", Vector3(0.62, 0.08, 0.42), Vector3(0.56, 0.90, 0.04), Vector3(0.0, 0.0, -14.0), "Lectern")
	PlaceholderPalette.box(tool, &"crimson", Vector3(0.50, 0.08, 0.38), Vector3(0.56, 0.98, 0.04), Vector3(0.0, 0.0, -14.0), "BookCover")
	PlaceholderPalette.box(tool, &"cloth_cream", Vector3(0.22, 0.07, 0.34), Vector3(0.45, 1.02, 0.04), Vector3(0.0, 0.0, -14.0), "PageL")
	PlaceholderPalette.box(tool, &"cloth_white", Vector3(0.22, 0.07, 0.34), Vector3(0.67, 1.02, 0.04), Vector3(0.0, 0.0, -14.0), "PageR")
	PlaceholderPalette.cylinder(tool, &"cloth_cream", 0.11, 0.11, 0.52, Vector3(-0.48, 0.24, 0.32), Vector3(0.0, 0.0, 90.0), 8, "Scroll")
	PlaceholderPalette.cylinder(tool, &"gold", 0.12, 0.12, 0.06, Vector3(-0.48, 0.24, 0.60), Vector3(90.0, 0.0, 0.0), 8, "ScrollCap")
	PlaceholderPalette.sphere(tool, &"team_blue", 0.08, 0.16, Vector3(-0.48, 0.38, 0.40), Vector3.ZERO, 6, 3, "Seal")
