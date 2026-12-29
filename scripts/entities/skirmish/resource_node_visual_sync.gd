class_name ResourceNodeVisualSync
extends RefCounted
## Presentation-only visual helpers split out of [ResourceNodeEntity] to keep
## that script inside the line budget. Owns visual-root creation, carried-state
## offsets, owner team tint re-application and live colorblind palette refresh
## for resource nodes / owned sheep. Never mutates gameplay state.

## Creates the VisualRoot + selection indicator once and syncs carried visuals.
static func ensure_visuals(node: ResourceNodeEntity) -> void:
	if node == null:
		return
	if node._visual_root != null:
		# Position may have been assigned after setup(); re-sync variation once
		# the node is inside the tree (deterministic from quantized position).
		if node.is_inside_tree():
			_apply_resource_variation(node)
		return
	var root := Node3D.new()
	root.name = "VisualRoot"
	node.add_child(root)
	node._visual_root = root
	rebuild_model(node)
	node._last_cue_mode = AccessibilityPalette.get_active_mode()
	node._selection_indicator = SkirmishSelectionIndicator.create(
		node.get_selection_radius() * 0.8, 0.07
	)
	node.add_child(node._selection_indicator)
	sync_carried(node)
	AccessibilityModeWatcher.watch(Callable(node, "refresh_accessibility_visuals"))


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
		rebuild_model(node)
	if node._selection_indicator != null:
		SkirmishSelectionIndicator.apply_style(
			node._selection_indicator, node.get_selection_radius() * 0.8, 0.07, true, 1,
			node._last_cue_mode
		)
		node._selection_indicator.visible = node._selected and not node.is_carried()


## Applies the owner color on the model subtree; neutral nodes keep the default
## palette materials (restored by rebuilding on clear) and never gain a marker.
## Sheep drop the team ground disc entirely and instead show a live 3D
## player-colored neck ribbon that follows the NeckPivot animation.
static func apply_owner_tint(node: ResourceNodeEntity) -> void:
	if node == null:
		return
	var sheep: bool = node.resource_kind == &"sheep"
	if node._visual_root != null and node._owner_tint_active:
		TeamColorApplier.apply_to_model(
			node._visual_root, node._owner_color, node.get_selection_radius() + 0.1, false, 1.9,
			node.owner_player_id, 1, not sheep
		)
	if sheep:
		_sync_owner_ribbon(node)
	sync_carried(node)


## Shows/updates the owner ribbon for owned sheep or removes it for neutral /
## released sheep. Carried sheep keep the ribbon node hidden until dropped.
static func _sync_owner_ribbon(node: ResourceNodeEntity) -> void:
	if node == null or node._visual_root == null or node.resource_kind != &"sheep":
		return
	if node._owner_tint_active and node.owner_player_id > 0:
		var ribbon: Node3D = SheepModelBuilder.apply_owner_ribbon(
			node._visual_root, node._owner_color, not node.is_carried()
		)
		if ribbon != null:
			ribbon.visible = not node.is_carried()
	else:
		SheepModelBuilder.remove_owner_ribbon(node._visual_root)


## Keeps the visual offset, owner ground marker/neck ribbon and selection ring
## consistent with the carried state.
static func sync_carried(node: ResourceNodeEntity) -> void:
	if node == null:
		return
	var carried: bool = node.is_carried()
	node._visual_carried = carried and node._visual_root != null
	if node._visual_root != null:
		node._visual_root.position = LivestockRules.get_carry_visual_offset() if carried else _rest_visual_offset(node)
		var marker: MeshInstance3D = TeamColorApplier.get_base_marker(node._visual_root)
		if marker != null:
			marker.visible = not carried
		if node.resource_kind == &"sheep":
			var ribbon: Node3D = SheepModelBuilder.get_owner_ribbon(node._visual_root)
			if ribbon != null:
				ribbon.visible = (
					not carried and node._owner_tint_active and node.owner_player_id > 0
				)
	if node._selection_indicator != null:
		node._selection_indicator.visible = node._selected and not carried


## Rebuilds a node's visual subtree after a harvest/growth stage change.
static func refresh_visual(node: ResourceNodeEntity) -> void:
	if node == null or node._visual_root == null:
		return
	rebuild_model(node)


## Replaces the model subtree with the model matching the current kind/stage.
## Purely cosmetic; never mutates gameplay state.
static func rebuild_model(node: ResourceNodeEntity) -> void:
	if node == null or node._visual_root == null:
		return
	for child: Node in node._visual_root.get_children():
		node._visual_root.remove_child(child)
		child.queue_free()
	var model: Node3D = null
	var keys: Array[StringName] = []
	if node._stage == ResourceNodeEntity.STAGE_REGROWING:
		keys = []
	elif node._stage == ResourceNodeEntity.STAGE_CARCASS:
		keys = [node.get_model_key()]
	elif node.resource_kind == &"sapling":
		keys = [node.get_model_key(), &"resource.sapling"]
	elif node.resource_kind == &"tree":
		keys = [node.get_model_key(), &"resource.tree"]
	else:
		keys = [node.get_model_key()]
	for key: StringName in keys:
		if PlaceholderModelFactory.is_known_key(key):
			model = PlaceholderModelFactory.build_model(key)
			if model != null:
				break
	if model == null and node.resource_kind == &"sheep" and node._stage == ResourceNodeEntity.STAGE_CARCASS:
		# Rest-pose sheep carcass model instead of the generic fallback box.
		model = SheepModelBuilder.build_carcass()
	if model != null:
		node._visual_root.add_child(model)
		if not EnvironmentResourceBatcher.STATIC_KINDS.has(node.resource_kind):
			AnimatedResourceBatcher.batch_model(model, node.resource_kind)
	else:
		node._visual_root.add_child(ResourceNodeFallbackModel.build(node.resource_kind, node._stage))
	_apply_resource_variation(node)
	apply_owner_tint(node)
	node.visual_rebuilt.emit(node)


## Presentation-only deterministic yaw/scale/tone for trees and stone-type
## resource nodes; resets saplings/logs/stumps/regrowth to identity.
static func _apply_resource_variation(node: ResourceNodeEntity) -> void:
	if node == null or node._visual_root == null:
		return
	MapForestVisuals.apply_resource_variation(
		node._visual_root, node.resource_kind, node._stage, node.position, node.variant
	)


## Rest offset for the visual root: fish shoals sink below the water surface so
## the school never breaks the waterline from any animation phase; all other
## resources sit on their node origin.
static func _rest_visual_offset(node: ResourceNodeEntity) -> Vector3:
	if node != null and node.resource_kind == &"fish":
		return FishShoalModel.get_submerge_offset()
	return Vector3.ZERO
