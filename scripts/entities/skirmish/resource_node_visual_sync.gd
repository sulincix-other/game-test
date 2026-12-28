class_name ResourceNodeVisualSync
extends RefCounted
## Presentation-only visual helpers split out of [ResourceNodeEntity] to keep
## that script inside the line budget. Owns visual-root creation, carried-state
## offsets, owner team tint re-application and live colorblind palette refresh
## for resource nodes / owned sheep. Never mutates gameplay state.

## Creates the VisualRoot + selection indicator once and syncs carried visuals.
static func ensure_visuals(node: ResourceNodeEntity) -> void:
	if node == null or node._visual_root != null:
		return
	var root := Node3D.new()
	root.name = "VisualRoot"
	node.add_child(root)
	node._visual_root = root
	node._rebuild_model()
	node._last_cue_mode = AccessibilityPalette.get_active_mode()
	node._selection_indicator = SkirmishSelectionIndicator.create(
		node.get_selection_radius() * 0.8, 0.07
	)
	node.add_child(node._selection_indicator)
	sync_carried(node)


## Watches the colorblind palette setting so owned-sheep tints, ground emblems
## and the selection ring pattern refresh live without restarting the match.
static func tick(node: ResourceNodeEntity) -> void:
	if node == null:
		return
	var mode: int = AccessibilityPalette.get_active_mode()
	if mode != node._last_cue_mode:
		refresh_accessibility(node)


## Re-applies owner team palette color (owned sheep) and the non-color
## selection ring cue for the active colorblind mode. Safe to call repeatedly.
static func refresh_accessibility(node: ResourceNodeEntity) -> void:
	if node == null:
		return
	node._last_cue_mode = AccessibilityPalette.get_active_mode()
	if (
		node._visual_root != null and node._owner_tint_active and node.owner_player_id > 0
		and node._owner_color_is_team
	):
		node._owner_color = TeamColors.get_team_color(node.owner_player_id)
		node._rebuild_model()
	if node._selection_indicator != null:
		SkirmishSelectionIndicator.apply_style(
			node._selection_indicator, node.get_selection_radius() * 0.8, 0.07, true, 1,
			node._last_cue_mode
		)
		node._selection_indicator.visible = node._selected and not node.is_carried()


## Applies the owner color on the model subtree; neutral nodes keep the default
## palette materials (restored by rebuilding on clear) and never gain a marker.
static func apply_owner_tint(node: ResourceNodeEntity) -> void:
	if node == null:
		return
	if node._visual_root != null and node._owner_tint_active:
		TeamColorApplier.apply_to_model(
			node._visual_root, node._owner_color, node.get_selection_radius() + 0.1, false, 1.9,
			node.owner_player_id
		)
	sync_carried(node)


## Keeps the visual offset, owner ground marker and selection ring consistent
## with the carried state.
static func sync_carried(node: ResourceNodeEntity) -> void:
	if node == null:
		return
	var carried: bool = node.is_carried()
	node._visual_carried = carried and node._visual_root != null
	if node._visual_root != null:
		node._visual_root.position = LivestockRules.get_carry_visual_offset() if carried else Vector3.ZERO
		var marker: MeshInstance3D = TeamColorApplier.get_base_marker(node._visual_root)
		if marker != null:
			marker.visible = not carried
	if node._selection_indicator != null:
		node._selection_indicator.visible = node._selected and not carried
