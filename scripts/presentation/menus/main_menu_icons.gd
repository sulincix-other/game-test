class_name MainMenuIcons
extends RefCounted
## Icon-first + trimmed-prose pass for [MainMenu], extracted so main_menu.gd
## stays within the 1000-line budget. Keeps every existing node name/id and
## only decorates buttons/tiles, shortens prose and moves long copy to tooltips.

const FEATURE_SPECS: Dictionary = {
	"FeatureEconomy": {"glyph": &"ui.resource_gold", "caption": "Gather & Build"},
	"FeatureAges": {"glyph": &"ui.age_crown", "caption": "Ages & Tech"},
	"FeatureArmy": {"glyph": &"ui.swords", "caption": "Army & Counters"},
	"FeatureNations": {"glyph": &"ui.flag", "caption": "Nations & Heroes"},
	"FeatureFog": {"glyph": &"ui.eye_off", "caption": "Fog & Stances"},
	"FeatureMap": {"glyph": &"ui.compass", "caption": "Test Valley"},
}
const SHORT_DESCRIPTION: String = "Gather · Build · Train · Conquer"
const LONG_DESCRIPTION: String = (
	"Build a settlement from nothing: chop forests for wood, mine stone and gold, farm food, "
	+ "raise camps and barracks, train an army and destroy the enemy Town Center. Play locally "
	+ "against the AI or go online in Multiplayer."
)
const SHORT_CAPTION: String = "Local lobby: play vs AI or watch AI vs AI · Multiplayer: online rooms."


static func apply(menu: Control) -> void:
	if menu == null:
		return
	_apply_top_bar(menu)
	_apply_primary_buttons(menu)
	_apply_header_copy(menu)
	_apply_feature_tiles(menu)


static func _apply_top_bar(menu: Control) -> void:
	var help_button: Button = menu.get_node_or_null(^"%HelpButton") as Button
	UiIconHelper.attach_button(help_button, &"ui.help", 22, "Help Codex")
	var settings_button: Button = menu.get_node_or_null(^"%SettingsButton") as Button
	if settings_button == null:
		settings_button = menu.get_node_or_null(^"PageMargin/Page/TopBar/SettingsButton") as Button
	UiIconHelper.attach_button(settings_button, &"ui.gear", 22, "Settings")
	var quit_button: Button = menu.get_node_or_null(^"%QuitButton") as Button
	UiIconHelper.attach_button(quit_button, &"ui.exit", 22, "Quit")
	for button: Button in [help_button, settings_button, quit_button]:
		if button != null and button.text.strip_edges().is_empty():
			button.text = String(button.get_meta(&"accessible_name", ""))


static func _apply_primary_buttons(menu: Control) -> void:
	var skirmish_button: Button = menu.get_node_or_null(^"%SkirmishButton") as Button
	UiIconHelper.attach_button(skirmish_button, &"ui.play", 34, "Skirmish lobby")
	if skirmish_button != null:
		skirmish_button.tooltip_text = "Open the local skirmish lobby: teams, nations, rules or Watch AI vs AI."
	var multiplayer_button: Button = menu.get_node_or_null(^"%MultiplayerButton") as Button
	UiIconHelper.attach_button(multiplayer_button, &"ui.players", 26, "Multiplayer")
	if multiplayer_button != null:
		multiplayer_button.tooltip_text = "Browse or host online skirmish rooms."


static func _apply_header_copy(menu: Control) -> void:
	var heading: Label = menu.get_node_or_null(^"PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishTopRow/SkirmishHeadingBox/SingleHeading") as Label
	if heading != null:
		heading.text = "Skirmish & AI vs AI"
	var description: Label = menu.get_node_or_null(^"PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishDescription") as Label
	if description != null:
		description.text = SHORT_DESCRIPTION
		description.tooltip_text = LONG_DESCRIPTION
		description.autowrap_mode = TextServer.AUTOWRAP_OFF
	var caption: Label = menu.get_node_or_null(^"PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishCaption") as Label
	if caption != null:
		caption.text = SHORT_CAPTION
		caption.tooltip_text = SHORT_CAPTION


static func _apply_feature_tiles(menu: Control) -> void:
	var grid: GridContainer = menu.get_node_or_null(^"PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishFeatureGrid") as GridContainer
	if grid == null:
		return
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	for child: Node in grid.get_children():
		var feature: HBoxContainer = child as HBoxContainer
		if feature == null or not FEATURE_SPECS.has(String(feature.name)):
			continue
		var spec: Dictionary = FEATURE_SPECS[String(feature.name)] as Dictionary
		var glyph: StringName = spec["glyph"] as StringName
		var caption_text: String = String(spec["caption"])
		var dot: Control = feature.get_node_or_null(^"Dot") as Control
		if dot != null:
			dot.visible = false
		var text_box: VBoxContainer = feature.get_node_or_null(^"Text") as VBoxContainer
		var title: Label = feature.get_node_or_null(^"Text/Title") as Label
		var detail: Label = feature.get_node_or_null(^"Text/Detail") as Label
		var long_copy: String = detail.text if detail != null else ""
		if detail != null:
			detail.visible = false
		if title != null:
			title.text = caption_text
			title.tooltip_text = long_copy
			title.mouse_filter = Control.MOUSE_FILTER_PASS
		feature.tooltip_text = long_copy
		feature.set_meta(&"ui_glyph", String(glyph))
		feature.set_meta(&"caption", caption_text)
		feature.mouse_filter = Control.MOUSE_FILTER_PASS
		if feature.get_node_or_null(^"Icon") == null:
			var icon: TextureRect = UiIconHelper.make_icon(glyph, 28)
			icon.name = "Icon"
			feature.add_child(icon)
			feature.move_child(icon, 0)
		if text_box != null:
			text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		feature.add_theme_constant_override("separation", 8)
		feature.custom_minimum_size = Vector2(0, 42)
