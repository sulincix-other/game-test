class_name NationSelectIcons
extends RefCounted
## Icon-first pass for [NationSelect], extracted to keep nation_select.gd under
## the 1000-line budget. Decorates buttons/headers, hero picker buttons and
## trims verbose helper prose while preserving node names and test-visible text.

const HERO_BUTTON_ICON: int = 18


static func apply(select: Control) -> void:
	if select == null:
		return
	var start_button: Button = select.call("get_start_button") as Button
	UiIconHelper.attach_button(start_button, &"ui.play", 22, "Start Skirmish")
	if start_button != null:
		_primary_icon_tint(start_button)
	var back_button: Button = select.call("get_back_button") as Button
	UiIconHelper.attach_button(back_button, &"ui.back", 20, "Back to Menu")
	if back_button != null:
		back_button.text = "Back"
		_primary_icon_tint(back_button)
	var setup_button: Button = select.call("get_game_setup_button") as Button
	UiIconHelper.attach_button(setup_button, &"ui.gear", 17, "Game Setup — map, rules, AI profile")
	if setup_button != null:
		setup_button.text = "Setup"
		setup_button.tooltip_text = "Game Setup — map type, rules, starting age/resources, AI profile."
	var seed_roll: Button = select.call("get_seed_roll_button") as Button
	UiIconHelper.attach_button(seed_roll, &"ui.dice", 16, "Roll random seed")
	if seed_roll != null:
		seed_roll.text = "Roll"
	_apply_header_copy(select)
	_apply_enemy_row(select)
	_apply_detail_headers(select)


static func _primary_icon_tint(button: Button) -> void:
	if button == null:
		return
	for color_key: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		button.add_theme_color_override(color_key, Color(0.09, 0.08, 0.055, 1.0))


static func _apply_header_copy(select: Control) -> void:
	var subtitle: Label = select.get_node_or_null(^"PageMargin/Page/Header/HeaderText/SubtitleLabel") as Label
	if subtitle != null:
		subtitle.text = "Pick a nation or let fate decide."
		subtitle.tooltip_text = "Each nation brings a unique building, two unique units and its own traits and hero."
	var hint: Label = select.get_node_or_null(^"PageMargin/Page/TopBar/TopHintLabel") as Label
	if hint != null:
		hint.text = "Esc — Back"
	var caption: Label = select.get_node_or_null(^"PageMargin/Page/Header/StartSettings/StartSettingsHeader/StartSettingsCaption") as Label
	if caption != null:
		caption.text = "MATCH SETUP"


static func _apply_enemy_row(select: Control) -> void:
	var title: Label = select.get_node_or_null(^"PageMargin/Page/EnemyPanel/EnemyMargin/EnemyRow/EnemyTitle") as Label
	if title == null:
		return
	title.text = "AI Opponent"
	var row: Control = title.get_parent() as Control
	if row == null or row.get_node_or_null(^"EnemyTitleIcon") != null:
		return
	var icon: TextureRect = UiIconHelper.make_icon(&"ui.robot", 18)
	icon.name = "EnemyTitleIcon"
	row.add_child(icon)
	row.move_child(icon, title.get_index())


static func _apply_detail_headers(select: Control) -> void:
	var strengths: Label = select.get_node_or_null(^"PageMargin/Page/Body/DetailPanel/DetailMargin/DetailColumn/DetailNationInfo/StrengthsHeader") as Label
	if strengths != null:
		strengths.text = "▲ STRENGTHS"
		strengths.tooltip_text = "Nation strengths"
	var weaknesses: Label = select.get_node_or_null(^"PageMargin/Page/Body/DetailPanel/DetailMargin/DetailColumn/DetailNationInfo/WeaknessesHeader") as Label
	if weaknesses != null:
		weaknesses.text = "▼ WEAKNESSES"
		weaknesses.tooltip_text = "Nation weaknesses"
	var roster: Label = select.get_node_or_null(^"PageMargin/Page/Body/DetailPanel/DetailMargin/DetailColumn/DetailNationInfo/RosterHeader") as Label
	if roster != null:
		roster.text = "UNIQUE ROSTER"


## Adds the hero class glyph to a hero picker button without changing its
## two-line display-name + class text (asserted by hero selection tests).
static func decorate_hero_button(button: Button, hero_class: StringName) -> void:
	if button == null:
		return
	var glyph: StringName = UiGlyphCatalog.icon_for_hero_class(hero_class)
	UiIconHelper.attach_button(button, glyph, HERO_BUTTON_ICON, button.text)
	button.custom_minimum_size = Vector2(0, 40)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true


static func decorate_auto_button(button: Button) -> void:
	if button == null:
		return
	UiIconHelper.attach_button(button, &"ui.dice", 12, "Nation Default")
	button.text = "Default"
	button.tooltip_text = "Nation Default — follow your nation's own hero."
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("h_separation", 3)
	button.custom_minimum_size = Vector2(82, 26)


static func hero_icon_glyph(hero_class: StringName) -> StringName:
	return UiGlyphCatalog.icon_for_hero_class(hero_class)


static func trait_glyph_for_color(color: Color) -> StringName:
	return &"ui.trait_good" if color.g >= color.r else &"ui.trait_bad"
