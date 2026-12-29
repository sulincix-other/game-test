class_name UiGlyphCatalog
extends RefCounted
## Pure registry for the shared menu/overlay procedural glyphs: stable glyph
## ids, short labels/tooltips and the compact icon legend groups used by Help.
## No textures or scene access here.

const GLYPH_KEYS: Array[StringName] = [
	&"ui.play", &"ui.eye", &"ui.eye_off", &"ui.robot", &"ui.person", &"ui.players",
	&"ui.shield", &"ui.flag", &"ui.map", &"ui.compass", &"ui.dice", &"ui.seed",
	&"ui.age_outpost", &"ui.age_feudal", &"ui.age_castle", &"ui.age_crown",
	&"ui.resource_wood", &"ui.resource_stone", &"ui.resource_gold", &"ui.resource_food", &"ui.coin",
	&"ui.gear", &"ui.help", &"ui.exit", &"ui.back", &"ui.chevron_right", &"ui.chevron_down",
	&"ui.close", &"ui.check", &"ui.cross", &"ui.swords", &"ui.territory", &"ui.music",
	&"ui.sound", &"ui.accessibility", &"ui.controls", &"ui.restart", &"ui.surrender",
	&"ui.lock", &"ui.chat", &"ui.menu", &"ui.camera", &"ui.hero_knight",
	&"ui.hero_ranger", &"ui.hero_rogue", &"ui.hero_commander", &"ui.hero_mage",
	&"ui.trait_good", &"ui.trait_bad",
]

const LABELS: Dictionary = {
	&"ui.play": "Start / Play",
	&"ui.eye": "Watch / Spectate",
	&"ui.eye_off": "Fog of War",
	&"ui.robot": "AI commander",
	&"ui.person": "Human player",
	&"ui.players": "Players / Multiplayer",
	&"ui.shield": "Team",
	&"ui.flag": "Nation / Flag",
	&"ui.map": "Map",
	&"ui.compass": "Map type",
	&"ui.dice": "Random",
	&"ui.seed": "Seed",
	&"ui.age_outpost": "Outpost Age",
	&"ui.age_feudal": "Feudal Age",
	&"ui.age_castle": "Castle Age",
	&"ui.age_crown": "Imperial Age",
	&"ui.resource_wood": "Wood",
	&"ui.resource_stone": "Stone",
	&"ui.resource_gold": "Gold",
	&"ui.resource_food": "Food",
	&"ui.coin": "Coin / Score",
	&"ui.gear": "Settings",
	&"ui.help": "Help",
	&"ui.exit": "Quit / Exit",
	&"ui.back": "Back",
	&"ui.chevron_right": "Next",
	&"ui.chevron_down": "More",
	&"ui.close": "Close",
	&"ui.check": "On / Confirm",
	&"ui.cross": "Off / Cancel",
	&"ui.swords": "Auto-attack / Combat",
	&"ui.territory": "Territory control",
	&"ui.music": "Music volume",
	&"ui.sound": "Sound volume",
	&"ui.accessibility": "Accessibility",
	&"ui.controls": "Controls",
	&"ui.restart": "Restart / Rematch",
	&"ui.surrender": "Surrender",
	&"ui.lock": "Locked / Locked rule",
	&"ui.chat": "Chat",
	&"ui.menu": "Main menu",
	&"ui.camera": "Camera",
	&"ui.hero_knight": "Knight",
	&"ui.hero_ranger": "Ranger",
	&"ui.hero_rogue": "Rogue",
	&"ui.hero_commander": "Commander",
	&"ui.hero_mage": "Mage",
	&"ui.trait_good": "Strength",
	&"ui.trait_bad": "Weakness",
}

const ALIASES: Dictionary = {
	&"ui.start": &"ui.play",
	&"ui.spectate": &"ui.eye",
	&"ui.fog": &"ui.eye_off",
	&"ui.ai": &"ui.robot",
	&"ui.human": &"ui.person",
	&"ui.team": &"ui.shield",
	&"ui.nation": &"ui.flag",
	&"ui.quit": &"ui.exit",
	&"ui.settings": &"ui.gear",
	&"ui.question": &"ui.help",
	&"ui.ok": &"ui.check",
	&"ui.on": &"ui.check",
	&"ui.off": &"ui.cross",
	&"ui.combat": &"ui.swords",
	&"ui.auto_attack": &"ui.swords",
}

const HERO_CLASS_ICONS: Dictionary = {
	&"knight": &"ui.hero_knight",
	&"ranger": &"ui.hero_ranger",
	&"rogue": &"ui.hero_rogue",
	&"commander": &"ui.hero_commander",
	&"mage": &"ui.hero_mage",
}

## Compact icon+label legend groups (used by HelpOverlay "Icon Legend").
const LEGEND_GROUPS: Array[Dictionary] = [
	{
		"id": &"resources",
		"title": "Resources",
		"items": [
			{"glyph": &"ui.resource_wood", "label": "Wood"},
			{"glyph": &"ui.resource_stone", "label": "Stone"},
			{"glyph": &"ui.resource_gold", "label": "Gold"},
			{"glyph": &"ui.resource_food", "label": "Food"},
			{"glyph": &"ui.coin", "label": "Score"},
		],
	},
	{
		"id": &"roles",
		"title": "Unit roles",
		"items": [
			{"glyph": &"hud:unit.militia", "label": "Infantry"},
			{"glyph": &"hud:unit.archer", "label": "Ranged"},
			{"glyph": &"hud:unit.cavalry", "label": "Cavalry"},
			{"glyph": &"hud:unit.catapult", "label": "Siege"},
			{"glyph": &"hud:unit.healer", "label": "Support"},
		],
	},
	{
		"id": &"commands",
		"title": "Commands",
		"items": [
			{"glyph": &"ui.controls", "label": "Move / select"},
			{"glyph": &"hud:action.build", "label": "Build"},
			{"glyph": &"hud:action.train", "label": "Train"},
			{"glyph": &"ui.swords", "label": "Attack"},
			{"glyph": &"ui.territory", "label": "Capture"},
		],
	},
	{
		"id": &"map",
		"title": "Map & rules",
		"items": [
			{"glyph": &"ui.eye_off", "label": "Fog of War"},
			{"glyph": &"ui.compass", "label": "Map type"},
			{"glyph": &"ui.eye", "label": "Vision"},
			{"glyph": &"ui.shield", "label": "Team"},
			{"glyph": &"ui.robot", "label": "AI"},
		],
	},
	{
		"id": &"stances",
		"title": "Stances",
		"items": [
			{"glyph": &"hud:stance.aggressive", "label": "Aggressive"},
			{"glyph": &"hud:stance.defend", "label": "Defend"},
			{"glyph": &"hud:stance.patrol", "label": "Patrol"},
		],
	},
	{
		"id": &"ages",
		"title": "Ages",
		"items": [
			{"glyph": &"ui.age_outpost", "label": "Outpost"},
			{"glyph": &"ui.age_feudal", "label": "Feudal"},
			{"glyph": &"ui.age_castle", "label": "Castle"},
			{"glyph": &"ui.age_crown", "label": "Imperial"},
		],
	},
]


static func resolve_key(key: StringName) -> StringName:
	if ALIASES.has(key):
		return ALIASES[key] as StringName
	return key


static func has_glyph(key: StringName) -> bool:
	var resolved: StringName = resolve_key(key)
	if String(resolved).begins_with("hud:"):
		return true
	return GLYPH_KEYS.has(resolved)


static func label_for(key: StringName) -> String:
	var resolved: StringName = resolve_key(key)
	return String(LABELS.get(resolved, String(resolved)))


static func icon_for_hero_class(hero_class: StringName) -> StringName:
	var key: StringName = StringName(String(hero_class).strip_edges().to_lower())
	if HERO_CLASS_ICONS.has(key):
		return HERO_CLASS_ICONS[key] as StringName
	return &"ui.hero_commander"


static func get_legend_groups() -> Array[Dictionary]:
	return LEGEND_GROUPS.duplicate(true)


static func get_all_keys() -> Array[StringName]:
	return GLYPH_KEYS.duplicate()
